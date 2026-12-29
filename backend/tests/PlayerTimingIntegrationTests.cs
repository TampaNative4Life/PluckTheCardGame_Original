// Task 15 | 2026-12-29 EST | Real browser v2 fixture, HTTP rejection, rollback and retry.
using System.Net;
using System.Text;
using System.Text.Json.Nodes;
using Pluck.Api.Data;

namespace Pluck.Api.Tests;

internal static class PlayerTimingIntegrationTests
{
    public static async Task RunAsync(PluckRepository repo, int port, string key)
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(3));
        var ct = timeout.Token;
        using var http = new HttpClient { BaseAddress = new Uri($"http://127.0.0.1:{port}"), Timeout = TimeSpan.FromSeconds(90) };
        async Task<string> Fixture(string name) =>
            await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory,"tests","fixtures",name+".json"),ct);
        async Task<HttpStatusCode> Send(string route,string data)
        {
            using var msg = new HttpRequestMessage(HttpMethod.Post,"/api/v1/matches/"+route)
            { Content = new StringContent(data,Encoding.UTF8,"application/json") };
            msg.Headers.Add("X-Pluck-Operator-Key",key);
            using var res = await http.SendAsync(msg,ct);
            if (res.StatusCode is not (HttpStatusCode.OK or HttpStatusCode.Created or HttpStatusCode.UnprocessableEntity))
                throw new InvalidOperationException("Unexpected timing HTTP result: "+res.StatusCode);
            return res.StatusCode;
        }
        static string Mutate(string data,Action<JsonNode> change)
        {
            var node=JsonNode.Parse(data)!;change(node);return node.ToJsonString();
        }
        static void Check(bool ok,string name)
        {
            if(!ok) throw new InvalidOperationException("FAIL "+name);
            Console.WriteLine("PASS "+name);
        }
        var names=new[]{"task15-arena-classic","task15-arena-high_stakes","task15-practice-classic","task15-practice-high_stakes"};
        foreach(var name in names)
        {
            var data=await Fixture(name);
            Check(await Send("preview",data)==HttpStatusCode.OK,"v2 preview "+name);
            Check(await Send("import",data)==HttpStatusCode.Created,"v2 transactional import "+name);
            Check(await Send("preview",data)==HttpStatusCode.OK,"v2 rollback "+name);
        }
        var classic=await Fixture(names[0]);
        var invalids=new (string,Action<JsonNode>)[]
        {
            ("negative decision",j=>j["Hands"]![0]!["Tricks"]![0]!["Plays"]![0]!["TurnStartedActiveMs"]=-1),
            ("reverse interval",j=>j["Hands"]![0]!["Tricks"]![0]!["Plays"]![0]!["CardPlayedActiveMs"]=-1),
            ("false forced count",j=>j["Hands"]![0]!["Tricks"]![0]!["Plays"]![0]!["LegalCardCount"]=2),
            ("incomplete claimed complete",j=>j["Hands"]![0]!["Tricks"]![0]!["Plays"]![0]!["TurnStartedActiveMs"]=null),
            ("client rank",j=>j["RankEligible"]=true),
            ("client identity",j=>j["Players"]![2]!["PlayerID"]=202),
            ("unknown timing key",j=>j["Hands"]![0]!["ForgedTiming"]=42)
        };
        foreach(var (name,change) in invalids)
            Check(await Send("preview",Mutate(classic,change))==HttpStatusCode.UnprocessableEntity,"v2 rejected "+name);
        // Change only a valid duration without changing the match ID; if a
        // nonzero interval is present it remains valid but conflicts.
        var conflict=Mutate(classic,j=>{
            var plays=j["Hands"]!.AsArray().SelectMany(h=>h!["Tricks"]!.AsArray())
                .SelectMany(t=>t!["Plays"]!.AsArray());
            var play=plays.First(p=>p!["CardPlayedActiveMs"]!.GetValue<long>()>p["TurnStartedActiveMs"]!.GetValue<long>())!;
            play["TurnStartedActiveMs"]=play["TurnStartedActiveMs"]!.GetValue<long>()+1;
        });
        await repo.VerifyAtomicRetryAsync(classic,conflict,ct);
        Console.WriteLine("PASS v2 exact retry, timing conflict and rollback");
    }
}
