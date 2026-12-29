// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 49 -> 53. Gameplay engines and CSS unchanged.
// Task 16 | 2026-12-29 EST | Same-origin, authenticated sync only.
// Existing operator endpoints and loopback restriction remain unchanged.
using System.Text.Json;
using System.Threading.RateLimiting;
using Microsoft.Data.SqlClient;
using Pluck.Api.Auth;
namespace Pluck.Api.Sync;

internal static class SyncEndpoints
{
    private static IResult Error(int status,string code) => Results.Json(new{error=code},statusCode:status);
    public static void Map(WebApplication app,AuthRepository auth,PlayAccess playAccess)
    {
        var limiter=new ConcurrencyLimiter(new ConcurrencyLimiterOptions{PermitLimit=2,QueueLimit=0});
        app.Lifetime.ApplicationStopped.Register(limiter.Dispose);
        app.MapPost("/api/v1/sync/matches",async (HttpContext ctx,CancellationToken ct)=>
        {
            if(!AuthEndpoints.SameOrigin(ctx.Request))return Error(403,"origin_required");
            if(AuthEndpoints.SessionHash(ctx.Request) is not { } token)return Error(401,"not_authenticated");
            if(!ctx.Request.HasJsonContentType()||ctx.Request.Headers.ContainsKey("Content-Encoding"))return Error(415,"unsupported_media_type");
            if(ctx.Request.ContentLength>10*1024*1024)return Error(413,"payload_too_large");
            using var lease=limiter.AttemptAcquire(1);
            if(!lease.IsAcquired)return Error(429,"try_later");
            try
            {
                using var doc=await JsonDocument.ParseAsync(ctx.Request.Body,new JsonDocumentOptions{MaxDepth=64},ct);
                var root=doc.RootElement;
                if(root.ValueKind!=JsonValueKind.Object || root.EnumerateObject().Count()!=3 ||
                   root.EnumerateObject().Select(x=>x.Name).Distinct(StringComparer.Ordinal).Count()!=3 ||
                   !root.TryGetProperty("revision",out var rev)||rev.ValueKind!=JsonValueKind.Number||!rev.TryGetInt32(out int revision)||revision<=0||
                   !root.TryGetProperty("expectedPlayerId",out var owner)||owner.ValueKind!=JsonValueKind.Number||!owner.TryGetInt32(out int player)||player<=0||
                   !root.TryGetProperty("journal",out var journal)||journal.ValueKind!=JsonValueKind.Object||
                   !journal.TryGetProperty("SchemaVersion",out var version)||version.ValueKind!=JsonValueKind.Number||!version.TryGetInt32(out int schema)||schema!=2||
                   !journal.TryGetProperty("GameID",out var id)||id.ValueKind!=JsonValueKind.String||id.GetString() is not {Length:>0 and <=200} gameId)
                    return Error(400,"invalid_envelope");
                var identity=await auth.GetSessionAsync(token,ct);
                if(identity is null||identity.PlayerId!=player)return Error(401,"not_authenticated");
                if(!journal.TryGetProperty("GameType",out var kind)||kind.ValueKind!=JsonValueKind.String||!playAccess.Valid(kind.GetString(),player,gameId))return Error(403,"admission_required");
                var result=await auth.SyncAsync(token,player,revision,journal.GetRawText(),ct);
                return Results.Json(new{status=result.Status,revision,gameId,matchId=result.MatchID?.ToString(System.Globalization.CultureInfo.InvariantCulture)});
            }
            catch(JsonException){return Error(400,"invalid_json");}
            catch(BadHttpRequestException ex) when(ex.StatusCode==413){return Error(413,"payload_too_large");}
            catch(SqlException ex) when(ex.Number==51601){return Error(401,"not_authenticated");}
            catch(SqlException ex) when(ex.Number==51602){return Error(409,"sync_conflict");}
            catch(SqlException ex) when(ex.Number is 51012 or 245 or 8114 or 8115 or 241 or 242 or 2628 or 8152 or 13609){return Error(422,"invalid_journal");}
            catch(SqlException){return Error(503,"database_unavailable");}
            catch(InvalidOperationException){return Error(503,"database_unavailable");}
            finally{System.Security.Cryptography.CryptographicOperations.ZeroMemory(token);}
        });
    }
}
