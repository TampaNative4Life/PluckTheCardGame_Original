// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 177 -> 186. Gameplay engines and CSS unchanged.
// Task 16 | Authenticated local sync and same-origin game assets, no public listener.
// Task 15 | 2026-12-29 EST | Add timing-journal regression suite; unchanged local API permissions.
// Task 14 | 2026-12-28 | Add isolated player authentication routes and tests.
// Task 13 operator/import routes, local listener, identity and public game files unchanged.
using System.Net;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;
using Pluck.Api.Data;
using Pluck.Api.Auth;
using Pluck.Api.Tests;
using Pluck.Api.Sync;

var selfTest = args.Length == 1 && args[0] == "--self-test";
if (args.Length > 0 && !selfTest) throw new InvalidOperationException("Unexpected command-line arguments.");
var basePath = AppContext.BaseDirectory;
var builder = WebApplication.CreateBuilder(new WebApplicationOptions
{
    Args = [],
    ContentRootPath = basePath,
    WebRootPath = Path.Combine(basePath, "wwwroot")
});
builder.Configuration.AddJsonFile("appsettings.Local.json", optional: true, reloadOnChange: false);
var instance = builder.Configuration["Pluck:SqlInstance"] ?? throw new InvalidOperationException("SQL instance missing.");
if (!Regex.IsMatch(instance, "^[A-Za-z0-9_]{1,16}$"))
    throw new InvalidOperationException("Only a local SQL Server named instance is supported.");
var expectedLogin = Environment.MachineName + "\\PluckApiService";
using (var identity = WindowsIdentity.GetCurrent())
{
    if (!string.Equals(identity.Name, expectedLogin, StringComparison.OrdinalIgnoreCase) ||
        new WindowsPrincipal(identity).IsInRole(WindowsBuiltInRole.Administrator))
        throw new InvalidOperationException("Run only as the non-administrator PluckApiService Windows account.");
}
var port = selfTest ? 5179 : builder.Configuration.GetValue("Pluck:Port", 5178);
if (port is < 1024 or > 65535 || (!selfTest && port == 5179)) throw new InvalidOperationException("Invalid API port.");
var keyPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "PluckApi", "config", "operator.key");
var operatorKey = selfTest ? Convert.ToHexString(RandomNumberGenerator.GetBytes(32)) : File.ReadAllText(keyPath).Trim();
if (!Regex.IsMatch(operatorKey, "^[A-Fa-f0-9]{64}$")) throw new InvalidOperationException("A 256-bit local operator key is required.");
var expectedKey = Encoding.UTF8.GetBytes(operatorKey);
const long maxBodyBytes = 10 * 1024 * 1024;
builder.WebHost.ConfigureKestrel(options =>
{
    options.Listen(IPAddress.Loopback, port);
    options.Limits.MaxRequestBodySize = maxBodyBytes;
    options.Limits.RequestHeadersTimeout = TimeSpan.FromSeconds(10);
    options.AddServerHeader = false;
});
var repo = new PluckRepository(instance, expectedLogin, selfTest);
await using var auth = new AuthRepository(repo,selfTest);
var app = builder.Build();
var playAccess = new PlayAccess(expectedKey);
app.Use(async (ctx, next) =>
{
    ctx.Response.Headers["Cache-Control"] = "no-store";
    ctx.Response.Headers["X-Content-Type-Options"] = "nosniff";
    ctx.Response.Headers["X-Frame-Options"] = "DENY";
    ctx.Response.Headers["Referrer-Policy"] = "no-referrer";
    // Only the local game requires the original inline styles and two exact
    // Leave Arena handlers. Account/API pages keep their original strict CSP.
    ctx.Response.Headers["Content-Security-Policy"] = (ctx.Request.Path.StartsWithSegments("/play") || ctx.Request.Path.StartsWithSegments("/real"))
        ? "default-src 'none'; script-src 'self'; script-src-attr 'unsafe-hashes' 'sha256-HYUk9Bs8e0BZyEl4ihzwcjRR4PJYZ6CbS58bMfgepfU='; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
        : "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'";
    if (ctx.Connection.RemoteIpAddress is not { } ip || !IPAddress.IsLoopback(ip) ||
        ctx.Request.Host.Port != port ||
        !(ctx.Request.Host.Host.Equals("127.0.0.1", StringComparison.OrdinalIgnoreCase) ||
          ctx.Request.Host.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase)))
    {
        ctx.Response.StatusCode = 403;
        return;
    }
    if (ctx.Request.Headers.TryGetValue("Origin", out var origin) &&
        (origin.Count != 1 || !string.Equals(origin[0], $"http://{ctx.Request.Host}", StringComparison.OrdinalIgnoreCase)))
    {
        ctx.Response.StatusCode = 403;
        return;
    }
    await next(ctx);
});
app.Use(async (ctx,next)=>{
    if(ctx.Request.Path.Equals("/play/real-arena.html",StringComparison.OrdinalIgnoreCase)){ctx.Response.Redirect("/account.html");return;}
    await next(ctx);
});
app.UseDefaultFiles();
app.UseStaticFiles();

IResult Error(int status, string code, string message) =>
    Results.Json(new { error = code, message }, statusCode: status);

bool Authorized(HttpRequest request)
{
    if (!request.Headers.TryGetValue("X-Pluck-Operator-Key", out var supplied) || supplied.Count != 1 ||
        supplied[0] is not { Length: 64 } value) return false;
    return CryptographicOperations.FixedTimeEquals(expectedKey, Encoding.UTF8.GetBytes(value));
}

async Task<IResult> Health(CancellationToken ct)
{
    try
    {
        await repo.CheckAsync(ct);
        await auth.CheckAsync(ct);
        await auth.CheckSyncAsync(ct);
        return Results.Json(new { status = "ready" });
    }
    catch (Exception ex) when (ex is SqlException or InvalidOperationException)
    {
        return Error(503, "database_unavailable", "Database connection or restricted identity is unavailable.");
    }
}

async Task<IResult> Import(HttpRequest request, bool apply, CancellationToken ct)
{
    if (!Authorized(request)) return Error(401, "unauthorized", "A valid local operator key is required.");
    if (!request.HasJsonContentType() || request.Headers.ContainsKey("Content-Encoding"))
        return Error(415, "unsupported_media_type", "Send uncompressed application/json.");
    if (request.ContentLength > maxBodyBytes) return Error(413, "payload_too_large", "Journal exceeds the 10 MiB limit.");
    string json;
    try
    {
        using var document = await JsonDocument.ParseAsync(request.Body,
            new JsonDocumentOptions { MaxDepth = 64 }, ct);
        if (document.RootElement.ValueKind != JsonValueKind.Object)
            return Error(400, "invalid_json", "A journal JSON object is required.");
        json = document.RootElement.GetRawText();
    }
    catch (JsonException) { return Error(400, "invalid_json", "Malformed journal JSON."); }
    catch (BadHttpRequestException ex) when (ex.StatusCode == 413)
    { return Error(413, "payload_too_large", "Journal exceeds the 10 MiB limit."); }

    try
    {
        var result = await repo.ImportAsync(json, apply, ct);
        // Avoid JavaScript precision loss for SQL bigint identities.
        return Results.Json(new { status = result.Status, matchId = result.MatchId?.ToString(System.Globalization.CultureInfo.InvariantCulture) },
            statusCode: result.Status == "IMPORTED" ? 201 : 200);
    }
    catch (SqlException ex) when (ex.Number == 51012)
    {
        if (ex.Message.StartsWith("Conflicting existing snapshot:", StringComparison.Ordinal))
            return Error(409, "snapshot_conflict", "This game already has a different imported snapshot.");
        return Error(422, "invalid_journal", "Journal did not pass the game and timing validation rules.");
    }
    catch (SqlException ex) when (ex.Number is 245 or 8114 or 8115 or 241 or 242 or 2628 or 8152 or 13609)
    { return Error(422, "invalid_journal", "Journal contains an invalid or overflowing field."); }
    catch (SqlException) { return Error(503, "database_unavailable", "Database operation failed or is unavailable."); }
    catch (InvalidOperationException) { return Error(503, "database_unavailable", "Restricted database operation is unavailable."); }
}

app.MapGet("/health", Health);
app.MapPost("/api/v1/matches/preview", (HttpRequest request, CancellationToken ct) => Import(request, false, ct));
app.MapPost("/api/v1/matches/import", (HttpRequest request, CancellationToken ct) => Import(request, true, ct));
app.MapGet("/", () => Results.Redirect("/api-test.html"));
await using var recoveryMail=new RecoveryMail(selfTest,port);
AuthEndpoints.Map(app,auth,recoveryMail,selfTest);
playAccess.Map(app,auth);
SyncEndpoints.Map(app,auth,playAccess);

if (selfTest)
{
    await app.StartAsync();
    try {
        await ApiIntegrationTests.RunAsync(repo, instance, expectedLogin, port, operatorKey,recoveryMail);
        await PlayerTimingIntegrationTests.RunAsync(repo, port, operatorKey);
        await AuthIntegrationTests.RunAsync(port,recoveryMail);
        await SyncIntegrationTests.RunAsync(port,recoveryMail);
        await ApiIntegrationTests.RunSyncBrowserAsync(port,recoveryMail);
        await auth.FinishTestAsync();
        Console.WriteLine("TASK14_TESTS_PASSED");
        Console.WriteLine("TASK15_TESTS_PASSED");
        Console.WriteLine("TASK16_TESTS_PASSED");
        Console.WriteLine("TASK16A_TESTS_PASSED");
    }
    finally { await app.StopAsync(); await app.DisposeAsync(); }
}
else
{
    // Check the identity and connection before the listener starts accepting requests.
    await repo.CheckAsync(CancellationToken.None);
    await auth.CheckAsync(CancellationToken.None);
    await auth.CheckSyncAsync(CancellationToken.None);
    await app.RunAsync();
}
