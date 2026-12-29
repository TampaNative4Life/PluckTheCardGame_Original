// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 184 -> 247. Gameplay engines and CSS unchanged.
// Task 16 | Share existing session-cookie and same-origin validation with sync route.
// Task 14 | Local-only registration, login, logout, identity and password change.
// No ranking, match persistence, game timer or game-page integration.
using System.Globalization;
using System.Net.Mail;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;
using System.Threading.RateLimiting;
using Microsoft.Data.SqlClient;
namespace Pluck.Api.Auth;

internal static partial class AuthEndpoints
{
    private const string CookieName="__Host-PluckSession";
    private const int MaxBody=16384;
    private static readonly JsonSerializerOptions JsonOptions=new(JsonSerializerDefaults.Web)
    { UnmappedMemberHandling=JsonUnmappedMemberHandling.Disallow };
    private static readonly Regex UserName=new(@"\A[A-Za-z0-9_]{3,40}\z",RegexOptions.CultureInvariant);
    private static readonly Regex Name=new(@"\A[A-Za-z][A-Za-z .'-]{0,49}\z",RegexOptions.CultureInvariant);
    private static readonly Regex Zip=new(@"\A[A-Za-z0-9][A-Za-z0-9 -]{0,9}\z",RegexOptions.CultureInvariant);
    private sealed record RegisterBody(string? Username,string? Email,string? FirstName,
        string? LastName,string? BirthDate,string? ZipCode);
    private sealed record LoginBody(string? Username,string? Password);
    private sealed record ChangeBody(string? Username,string? CurrentPassword,string? NewPassword);
    private sealed record EmptyBody();
    private sealed record RecoveryRequest(string? Username);
    private sealed record RecoveryRedeem(string? Token,string? NewPassword);
    private static byte[] RecoveryHash(string? value)
    {
        if(value is not {Length:64})throw Bad("Invalid or expired recovery link.");
        try{return SHA256.HashData(Convert.FromHexString(value));}
        catch(FormatException){throw Bad("Invalid or expired recovery link.");}
    }
    private sealed class AuthProblem(int status,string code,string message):Exception(message)
    {
        public int Status {get;}=status;
        public string Code {get;}=code;
    }
    private static IResult Error(int status,string code,string message)=>Results.Json(new{error=code,message},statusCode:status);
    private static AuthProblem Bad(string message)=>new(400,"invalid_input",message);
    private static AuthProblem Unauthorized()=>new(401,"invalid_credentials","Invalid credentials or temporary login lock. After five failed attempts, wait five minutes.");
    internal static bool SameOrigin(HttpRequest request) =>
        request.Headers.TryGetValue("Origin",out var v) && v.Count==1 &&
        string.Equals(v[0],$"http://{request.Host}",StringComparison.OrdinalIgnoreCase);
    private static async Task<T> Body<T>(HttpContext ctx,CancellationToken ct) where T:class
    {
        if(!SameOrigin(ctx.Request)) throw new AuthProblem(403,"origin_required","Same-origin request required.");
        if(!ctx.Request.HasJsonContentType() || ctx.Request.Headers.ContainsKey("Content-Encoding"))
            throw new AuthProblem(415,"unsupported_media_type","Send uncompressed JSON.");
        if(ctx.Request.ContentLength>MaxBody) throw new AuthProblem(413,"body_too_large","Account request too large.");
        using var stream=new MemoryStream();
        byte[] buffer=new byte[4096];
        int count;
        while((count=await ctx.Request.Body.ReadAsync(buffer,ct))>0)
        {
            if(stream.Length+count>MaxBody) throw new AuthProblem(413,"body_too_large","Account request too large.");
            stream.Write(buffer,0,count);
        }
        try
        {
            var body=JsonSerializer.Deserialize<T>(stream.ToArray(),JsonOptions);
            return body??throw Bad("JSON object required.");
        }
        catch(JsonException){throw Bad("Invalid account JSON.");}
        finally { CryptographicOperations.ZeroMemory(buffer); }
    }
    private static string ValidUser(string? user)
    {
        if(user is null || !UserName.IsMatch(user)) throw Bad("Username must contain 3 to 40 letters, digits or underscores.");
        return user;
    }
    private static string ValidPassword(string? password,bool newPassword)
    {
        if(newPassword ? !PasswordCodec.ValidNew(password) : password is not {Length:>=1 and <=128})
            throw Bad("Use a password of 12 to 128 characters.");
        return password!;
    }
    private static Registration Validate(RegisterBody body)
    {
        string user=ValidUser(body.Username);
        if(body.FirstName is null || !Name.IsMatch(body.FirstName) ||
            body.LastName is null || !Name.IsMatch(body.LastName))
            throw Bad("Enter valid first and last names, up to 50 characters.");
        if(body.ZipCode is null || !Zip.IsMatch(body.ZipCode)) throw Bad("Enter a valid postal code, up to 10 characters.");
        if(body.Email is null || body.Email.Length>120 || body.Email.Any(c=>c<32||c>126) ||
            !MailAddress.TryCreate(body.Email,out var email) || email.Address!=body.Email)
            throw Bad("Enter a valid email address.");
        if(!DateTime.TryParseExact(body.BirthDate,"yyyy-MM-dd",CultureInfo.InvariantCulture,DateTimeStyles.None,out var date)
            || date>DateTime.Today || date<DateTime.Today.AddYears(-150))
            throw Bad("Enter a valid birth date.");
        return new(user,body.Email,body.FirstName,body.LastName,date,body.ZipCode);
    }

    internal static byte[]? SessionHash(HttpRequest request)
    {
        if(!request.Cookies.TryGetValue(CookieName,out string? raw) || raw is not {Length:64}) return null;
        try { return SHA256.HashData(Convert.FromHexString(raw)); }
        catch(FormatException){return null;}
    }
    private static CookieOptions CookieSettings()=>new()
    {HttpOnly=true,Secure=true,SameSite=SameSiteMode.Strict,Path="/",IsEssential=true};
    private static void ClearCookie(HttpContext ctx)=>ctx.Response.Cookies.Delete(CookieName,CookieSettings());

    private static async Task<IResult> Safe(Func<Task<IResult>> operation)
    {
        try{return await operation();}
        catch(AuthProblem ex){return Error(ex.Status,ex.Code,ex.Message);}
        catch(SqlException ex) when(ex.Number is 50001 or 50002 or 2601 or 2627)
        {return Error(409,"account_unavailable","Registration could not be completed with those details.");}
        catch(SqlException){return Error(503,"database_unavailable","Account service unavailable.");}
        catch(InvalidOperationException){return Error(503,"database_unavailable","Account service unavailable.");}
    }
    public static void Map(WebApplication app,AuthRepository repo,RecoveryMail mail,bool selfTest)
    {
        // Bounded local request budget and hash concurrency. Public deployment
        // requires a separate distributed throttling/TLS design.
        var budget=new FixedWindowRateLimiter(new FixedWindowRateLimiterOptions{
            PermitLimit=selfTest?300:30,Window=TimeSpan.FromMinutes(1),AutoReplenishment=true,QueueLimit=0});
        var hashes=new SemaphoreSlim(2,2);
        app.Lifetime.ApplicationStopped.Register(()=>{budget.Dispose();hashes.Dispose();});
        async Task<IResult> WithHash(Func<Task<IResult>> operation,CancellationToken ct)
        {
            using var lease=budget.AttemptAcquire(1);
            if(!lease.IsAcquired||!await hashes.WaitAsync(0,ct)) return Error(429,"try_later","Too many account requests. Try again shortly.");
            try{return await operation();}
            finally{hashes.Release();}
        }
        app.MapPost("/api/v1/auth/register",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
        {
            var body=await Body<RegisterBody>(ctx,ct);
            var item=Validate(body);
            if(!mail.Available)return Error(503,"registration_unavailable","Email verification is not configured.");
            using var lease=budget.AttemptAcquire(1);
            if(!lease.IsAcquired)return Error(429,"try_later","Try again shortly.");
            byte[] token=RandomNumberGenerator.GetBytes(32);
            try{
                string? address=await repo.RequestRegistrationAsync(item,SHA256.HashData(token),ct);
                if(address is not null)mail.Queue(address,"register",Convert.ToHexString(token));
                return Results.Json(new{status="verification_required"},statusCode:202);
            }finally{CryptographicOperations.ZeroMemory(token);}
        }));
        app.MapPost("/api/v1/auth/register-confirm",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>{
            var body=await Body<RecoveryRedeem>(ctx,ct);
            if(!mail.Available)return Error(503,"registration_unavailable","Email verification is not configured.");
            byte[] hash=RecoveryHash(body.Token);
            try{
                return await WithHash(async()=>{
                    var identity=await repo.ConfirmRegistrationAsync(hash,PasswordCodec.Encode(ValidPassword(body.NewPassword,true)),ct);
                    if(identity is null)return Error(400,"invalid_verification","Invalid, used or expired registration link.");
                    return Results.Json(identity,statusCode:201);
                },ct);
            }finally{CryptographicOperations.ZeroMemory(hash);}
        }));
        app.MapPost("/api/v1/auth/login",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
        {
            var body=await Body<LoginBody>(ctx,ct);
            string user=ValidUser(body.Username),password=ValidPassword(body.Password,false);
            return await WithHash(async()=>
            {
                var credential=await repo.LookupAsync(user,ct);
                bool verified=PasswordCodec.Verify(password,credential?.PasswordHash);
                if(credential is null)throw Unauthorized();
                byte[] token=RandomNumberGenerator.GetBytes(32);
                try
                {
                    int result=await repo.AttemptAsync(credential,verified,SHA256.HashData(token),null,ct);
                    if(result==2)throw new AuthProblem(403,"password_change_required","Change your temporary password before signing in.");
                    if(result!=1)throw Unauthorized();
                    if(SessionHash(ctx.Request) is { } old) await repo.RevokeAsync(old,ct);
                    ctx.Response.Cookies.Append(CookieName,Convert.ToHexString(token),CookieSettings());
                    return Results.Json(new PlayerIdentity(credential.PlayerId,credential.Username));
                }
                finally { CryptographicOperations.ZeroMemory(token); }
            },ct);
        }));
        app.MapGet("/api/v1/auth/me",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
        {
            var hash=SessionHash(ctx.Request);
            if(hash is null || await repo.GetSessionAsync(hash,ct) is not { } player)
                return Error(401,"not_authenticated","Sign in first.");
            return Results.Json(player);
        }));
        app.MapPost("/api/v1/auth/logout",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
        {
            await Body<EmptyBody>(ctx,ct);
            if(SessionHash(ctx.Request) is { } hash) await repo.RevokeAsync(hash,ct);
            ClearCookie(ctx);
            return Results.Json(new{status="signed_out"});
        }));
        app.MapPost("/api/v1/auth/change-password",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
        {
            var body=await Body<ChangeBody>(ctx,ct);
            string user=ValidUser(body.Username),current=ValidPassword(body.CurrentPassword,false),replacement=ValidPassword(body.NewPassword,true);
            if(current==replacement) throw Bad("Choose a different new password.");
            return await WithHash(async()=>
            {
                var credential=await repo.LookupAsync(user,ct);
                bool verified=PasswordCodec.Verify(current,credential?.PasswordHash);
                if(credential is null)throw Unauthorized();
                if(await repo.AttemptAsync(credential,verified,new byte[32],verified?PasswordCodec.Encode(replacement):null,ct)!=1)throw Unauthorized();
                if(SessionHash(ctx.Request) is { } old) await repo.RevokeAsync(old,ct);
                ClearCookie(ctx);
                return Results.Json(new{status="password_changed",signInRequired=true});
            },ct);
        }));
        app.MapGet("/api/v1/auth/recovery-status",()=>Results.Json(new{available=mail.Available}));
        foreach(string purpose in new[]{"verify","reset"})
        {
            app.MapPost("/api/v1/auth/"+purpose+"-request",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
            {
                var body=await Body<RecoveryRequest>(ctx,ct);
                if(!mail.Available)return Error(503,"recovery_unavailable","Email delivery is not configured.");
                using var lease=budget.AttemptAcquire(1);
                if(!lease.IsAcquired)return Error(429,"try_later","Try again shortly.");
                int? player=null;string? username=null;
                if(purpose=="verify"){
                    if(SessionHash(ctx.Request) is not {} hash||await repo.GetSessionAsync(hash,ct) is not {} identity)
                        return Error(401,"not_authenticated","Sign in first.");
                    player=identity.PlayerId;
                }else username=ValidUser(body.Username);
                byte[] token=RandomNumberGenerator.GetBytes(32);
                try{
                    string? email=await repo.IssueRecoveryAsync(player,username,purpose,SHA256.HashData(token),ct);
                    if(email is not null)mail.Queue(email,purpose,Convert.ToHexString(token));
                    return Results.Json(new{status="request_received"});
                }finally{CryptographicOperations.ZeroMemory(token);}
            }));
            app.MapPost("/api/v1/auth/"+purpose+"-redeem",(HttpContext ctx,CancellationToken ct)=>Safe(async()=>
            {
                var body=await Body<RecoveryRedeem>(ctx,ct);
                if(!mail.Available)return Error(503,"recovery_unavailable","Email delivery is not configured.");
                byte[] hash=RecoveryHash(body.Token);
                try{
                    return await WithHash(async()=>{
                        string? replacement=purpose=="reset"?PasswordCodec.Encode(ValidPassword(body.NewPassword,true)):null;
                        if(!await repo.RedeemRecoveryAsync(purpose,hash,replacement,ct))return Error(400,"invalid_recovery","Invalid or expired recovery link.");
                        if(purpose=="reset")ClearCookie(ctx);
                        return Results.Json(new{status=purpose=="reset"?"password_reset":"email_verified"});
                    },ct);
                }finally{CryptographicOperations.ZeroMemory(hash);}
            }));
        }
    }
}
