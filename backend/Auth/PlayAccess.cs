// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 0 -> 88. Gameplay engines and CSS unchanged.
// Task 16A | 2026-12-29 ET | Server-gated game pages and player-bound admissions.
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.RateLimiting;
using Microsoft.Data.SqlClient;
namespace Pluck.Api.Auth;

internal sealed class PlayAccess(byte[] operatorKey)
{
    private readonly byte[] key=HMACSHA256.HashData(operatorKey,Encoding.UTF8.GetBytes("Pluck/ArenaAdmission/v1"));
    private static readonly Regex Ticket=new(@"\Aa16a-[a-f0-9]{32}-[a-f0-9]{64}\z",RegexOptions.CultureInvariant);
    private static bool Kind(string? kind)=>kind is "arena" or "practice";
    private byte[] Sign(string kind,int player,string nonce)=>HMACSHA256.HashData(key,
        Encoding.UTF8.GetBytes(kind+"\n"+player.ToString(CultureInfo.InvariantCulture)+"\n"+nonce));
    private string Issue(string kind,int player)
    {
        string nonce=Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(16));
        return "a16a-"+nonce+"-"+Convert.ToHexStringLower(Sign(kind,player,nonce));
    }
    internal bool Valid(string? kind,int player,string? ticket)=>
        Kind(kind)&&player>0&&ticket is not null&&Ticket.IsMatch(ticket)&&
        CryptographicOperations.FixedTimeEquals(Sign(kind!,player,ticket.Substring(5,32)),Convert.FromHexString(ticket[38..]));
    private static IResult Error(int status,string code)=>Results.Json(new{error=code},statusCode:status);
    private static async Task<PlayerIdentity?> Identity(HttpContext ctx,AuthRepository auth,CancellationToken ct)
    {
        if(AuthEndpoints.SessionHash(ctx.Request) is not {} hash)return null;
        try{return await auth.GetSessionAsync(hash,ct);}
        finally{CryptographicOperations.ZeroMemory(hash);}
    }
    public void Map(WebApplication app,AuthRepository auth)
    {
        var budget=new FixedWindowRateLimiter(new FixedWindowRateLimiterOptions{
            PermitLimit=120,Window=TimeSpan.FromMinutes(1),AutoReplenishment=true,QueueLimit=0});
        app.Lifetime.ApplicationStopped.Register(budget.Dispose);
        app.MapMethods("/real/{page}",["GET","HEAD"],async (string page,HttpContext ctx,CancellationToken ct)=>
        {
            if(page=="index.html")return Results.Redirect("/account.html");
            if(page is "rules.html" or "learn-pluck.html" or "about.html")return Results.Redirect("/play/"+page);
            if(page is not ("demo2.html" or "game.html"))return Results.NotFound();
            try
            {
                var player=await Identity(ctx,auth,ct);
                if(player is null)return Results.Redirect("/account.html");
                string source=await File.ReadAllTextAsync(Path.Combine(app.Environment.WebRootPath,"play",page),ct);
                string html=source.Replace("</head>","<meta name=\"pluck-player-id\" content=\""+player.PlayerId.ToString(CultureInfo.InvariantCulture)+"\">\n</head>",StringComparison.Ordinal)
                    .Replace("src=\"js/","src=\"/play/js/",StringComparison.Ordinal)
                    .Replace("src=\"images/","src=\"/play/images/",StringComparison.Ordinal)
                    .Replace("href=\"css/","href=\"/play/css/",StringComparison.Ordinal)
                    .Replace(">Test Arena</a>",">Real Players Arena</a>",StringComparison.Ordinal)
                    .Replace("<title>Test Arena</title>","<title>Real Players Arena</title>",StringComparison.Ordinal);
                return Results.Content(html,"text/html; charset=utf-8");
            }
            catch(Exception ex) when(ex is SqlException or InvalidOperationException or IOException)
            {return Error(503,"play_unavailable");}
        });
        foreach(string action in new[]{"admit","check"})
        {
            app.MapPost("/api/v1/play/"+action,async (HttpContext ctx,CancellationToken ct)=>
            {
                if(!AuthEndpoints.SameOrigin(ctx.Request))return Error(403,"origin_required");
                if(!ctx.Request.HasJsonContentType()||ctx.Request.Headers.ContainsKey("Content-Encoding"))return Error(415,"invalid_content");
                if(ctx.Request.ContentLength is null or >1024)return Error(413,"invalid_length");
                using var lease=budget.AttemptAcquire(1);
                if(!lease.IsAcquired)return Error(429,"try_later");
                try
                {
                    var player=await Identity(ctx,auth,ct);
                    if(player is null)return Error(401,"not_authenticated");
                    using var doc=await JsonDocument.ParseAsync(ctx.Request.Body,cancellationToken:ct);
                    var root=doc.RootElement;
                    if(root.ValueKind!=JsonValueKind.Object||!root.TryGetProperty("gameType",out var g)||g.ValueKind!=JsonValueKind.String||!Kind(g.GetString()))
                        return Error(400,"invalid_game");
                    string kind=g.GetString()!;
                    if(action=="admit")return Results.Json(new{gameId=Issue(kind,player.PlayerId),playerId=player.PlayerId},statusCode:201);
                    if(!root.TryGetProperty("gameId",out var id)||id.ValueKind!=JsonValueKind.String||!Valid(kind,player.PlayerId,id.GetString()))
                        return Error(403,"admission_required");
                    return Results.Json(new{playerId=player.PlayerId});
                }
                catch(JsonException){return Error(400,"invalid_json");}
                catch(Exception ex) when(ex is SqlException or InvalidOperationException){return Error(503,"play_unavailable");}
            });
        }
    }
}
