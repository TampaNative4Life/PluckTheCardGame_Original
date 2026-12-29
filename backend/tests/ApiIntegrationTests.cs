// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 223 -> 225. Gameplay engines and CSS unchanged.
// Task 16 | Run authenticated local Arena synchronization in existing isolated Chromium profile.
// Task 14 | Add real-browser account tests after existing Task 13 checks.
// Existing integration assertions are unchanged.
using System.Diagnostics;
using System.Net;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Pluck.Api.Data;
using Pluck.Api.Auth;

namespace Pluck.Api.Tests;

internal static class ApiIntegrationTests
{
    private static void Assert(bool condition, string test)
    {
        if (!condition) throw new InvalidOperationException("FAIL " + test);
        Console.WriteLine("PASS " + test);
    }

    public static async Task RunAsync(PluckRepository repo, string instance, string login, int port, string key,RecoveryMail mail)
    {
        using var limit = new CancellationTokenSource(TimeSpan.FromMinutes(8));
        var ct = limit.Token;
        var url = $"http://127.0.0.1:{port}";
        using var http = new HttpClient { BaseAddress = new Uri(url), Timeout = TimeSpan.FromSeconds(100) };
        async Task<string> Fixture(string name) =>
            await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "tests", "fixtures", name + ".json"), ct);
        async Task<(HttpStatusCode Code, string Text)> Send(string path, string body, string? suppliedKey = null,
            string contentType = "application/json", string? origin = null, string? host = null)
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, path)
            { Content = new StringContent(body, Encoding.UTF8, contentType) };
            if (suppliedKey is not null) request.Headers.Add("X-Pluck-Operator-Key", suppliedKey);
            if (origin is not null) request.Headers.Add("Origin", origin);
            if (host is not null) request.Headers.Host = host;
            using var result = await http.SendAsync(request, ct);
            return (result.StatusCode, await result.Content.ReadAsStringAsync(ct));
        }
        string Mutate(string json, Action<JsonNode> change)
        {
            var node = JsonNode.Parse(json)!; change(node); return node.ToJsonString();
        }

        using var health = await http.GetAsync("/health", ct);
        Assert(health.StatusCode == HttpStatusCode.OK &&
            (await health.Content.ReadAsStringAsync(ct)).Contains("\"ready\""), "HTTP health and restricted SQL identity");
        var classic = await Fixture("classic");
        var practice = await Fixture("practice");
        var preview = "/api/v1/matches/preview";
        var import = "/api/v1/matches/import";
        Assert((await Send(import, classic)).Code == HttpStatusCode.Unauthorized, "missing operator key rejected");
        Assert((await Send(import, classic, new string('0', 64))).Code == HttpStatusCode.Unauthorized, "wrong operator key rejected");
        Assert((await Send(import, classic, key, origin: "https://untrusted.example")).Code == HttpStatusCode.Forbidden, "cross-origin import rejected");
        Assert((await Send(import, classic, key, host: "evil.example:" + port)).Code == HttpStatusCode.Forbidden, "nonlocal Host rejected");
        Assert((await Send(preview, classic, key, "text/plain")).Code == HttpStatusCode.UnsupportedMediaType, "non-JSON media type rejected");
        Assert((await Send(preview, "{broken", key)).Code == HttpStatusCode.BadRequest, "malformed JSON rejected");
        Assert((await Send(preview, "[]", key)).Code == HttpStatusCode.BadRequest, "nonobject JSON rejected");
        foreach (var name in new[] { "classic", "high", "practice", "abandoned", "partial" })
        {
            var journal = await Fixture(name);
            var p = await Send(preview, journal, key);
            Assert(p.Code == HttpStatusCode.OK && p.Text.Contains("\"PREVIEW_OK\""), "preview " + name);
            var applied = await Send(import, journal, key);
            Assert(applied.Code == HttpStatusCode.Created && applied.Text.Contains("\"IMPORTED\""), "transactional HTTP import " + name);
            p = await Send(preview, journal, key);
            Assert(p.Code == HttpStatusCode.OK && p.Text.Contains("\"PREVIEW_OK\""), "rollback " + name);
        }
        var bad = new (string Name, Action<JsonNode> Edit)[]
        {
            ("rank escalation", n => n["RankEligible"] = true),
            ("player identity", n => n["Players"]![2]!["PlayerID"] = 202),
            ("wrong quota", n => n["Hands"]![0]!["Quotas"]![0] = 8),
            ("wrong card", n => n["Hands"]![0]!["Tricks"]![0]!["Plays"]![0]!["Card"] = "ZZ"),
            ("wrong score", n => n["Players"]![0]!["PlucksEarned"] = 999),
            ("negative clock", n => n["Pauses"]![0]!["ActiveMs"] = -1)
        };
        foreach (var item in bad)
            Assert((await Send(import, Mutate(classic, item.Edit), key)).Code == HttpStatusCode.UnprocessableEntity,
                "rejected " + item.Name);
        await repo.VerifyAtomicRetryAsync(classic,
            Mutate(classic, n => n["Pauses"]![0]!["Reason"] = "manual"), ct);
        Assert(true, "atomic duplicate/conflict and final rollback");
        // A separate repository using a nonexistent local instance verifies the
        // connection failure path without disturbing the live instance.
        try
        {
            await new PluckRepository("PLUCK13MISSING", login, true).CheckAsync(ct);
            throw new InvalidOperationException("Unexpected connection to nonexistent SQL instance.");
        }
        catch (Microsoft.Data.SqlClient.SqlException) { Assert(true, "database connection failure safely caught"); }
        await BrowserAsync(url, key, practice, ct,mail);
        Console.WriteLine("TASK13_TESTS_PASSED");
    }

    internal static async Task RunSyncBrowserAsync(int port,RecoveryMail mail)
    {
        using var limit=new CancellationTokenSource(TimeSpan.FromMinutes(4));
        await BrowserAsync($"http://127.0.0.1:{port}", "", "", limit.Token,mail,true);
    }

    private static async Task BrowserAsync(string url, string key, string journal, CancellationToken ct,RecoveryMail mail,bool syncOnly=false)
    {
        // Real Chromium browser, isolated profile, loopback-only DevTools.
        var chrome = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            "Google", "Chrome", "Application", "chrome.exe");
        var edge = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
            "Microsoft", "Edge", "Application", "msedge.exe");
        var browser = File.Exists(chrome) ? chrome : edge;
        if (!File.Exists(browser)) throw new InvalidOperationException("No installed Chromium browser for integration test.");
        var profile = Path.Combine(Path.GetTempPath(), "PluckApiBrowser-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(profile);
        using var process = new Process { StartInfo = new ProcessStartInfo(browser) { UseShellExecute = false, CreateNoWindow = true } };
        foreach (var arg in new[] { "--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check",
            "--remote-debugging-address=127.0.0.1", "--remote-debugging-port=0", "--log-level=3",
            "--user-data-dir=" + profile, url + (syncOnly ? "/account.html" : "/api-test.html") })
            process.StartInfo.ArgumentList.Add(arg);
        try
        {
            if (!process.Start()) throw new InvalidOperationException("Browser could not start.");
            using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
            string? wsUrl = null;
            for (var i = 0; i < 100 && wsUrl is null; i++)
            {
                ct.ThrowIfCancellationRequested();
                var portFile = Path.Combine(profile, "DevToolsActivePort");
                if (File.Exists(portFile))
                {
                    try
                    {
                        var lines = await File.ReadAllLinesAsync(portFile, ct);
                        var targets = JsonNode.Parse(await http.GetStringAsync($"http://127.0.0.1:{lines[0]}/json/list", ct))!.AsArray();
                        wsUrl = targets.FirstOrDefault(t => t?["type"]?.GetValue<string>() == "page" &&
                            t["url"]?.GetValue<string>()?.StartsWith(url, StringComparison.Ordinal) == true)?["webSocketDebuggerUrl"]?.GetValue<string>();
                    }
                    catch (Exception ex) when (ex is IOException or HttpRequestException or JsonException or IndexOutOfRangeException) { }
                }
                if (wsUrl is null) await Task.Delay(200, ct);
            }
            if (wsUrl is null) throw new InvalidOperationException("Chromium DevTools did not become ready.");
            using var ws = new ClientWebSocket();
            await ws.ConnectAsync(new Uri(wsUrl), ct);
            int id = 0;
            async Task<JsonNode?> DevTools(string method, object parameters)
            {
                var call = ++id;
                var payload = JsonSerializer.SerializeToUtf8Bytes(new
                { id = call, method, @params = parameters });
                await ws.SendAsync(new ArraySegment<byte>(payload), WebSocketMessageType.Text, true, ct);
                while (true)
                {
                    using var ms = new MemoryStream();
                    var buffer = new byte[65536];
                    WebSocketReceiveResult chunk;
                    do
                    {
                        chunk = await ws.ReceiveAsync(new ArraySegment<byte>(buffer), ct);
                        if (chunk.MessageType == WebSocketMessageType.Close) throw new InvalidOperationException("Browser closed.");
                        ms.Write(buffer, 0, chunk.Count);
                    } while (!chunk.EndOfMessage);
                    var result = JsonNode.Parse(ms.ToArray());
                    if (result?["id"]?.GetValue<int>() != call) continue;
                    if (result["error"] is not null)
                        throw new InvalidOperationException("DevTools "+method+" failed: "+result["error"]?["message"]?.GetValue<string>());
                    if (result["result"]?["exceptionDetails"] is not null)
                        throw new InvalidOperationException("Browser evaluation failed.");
                    return result["result"];
                }
            }
            async Task<JsonNode?> Eval(string expression)
                => (await DevTools("Runtime.evaluate",new { expression, returnByValue = true, awaitPromise = true }))?["result"]?["value"];
            // Task 16 browser runs as a scheduled restricted service in a
            // noninteractive Windows session. Emulate an active tab for the
            // pause/resume scenario, not automatic blur certification.
            if(syncOnly)
            {
                await DevTools("Page.enable",new {});
                await DevTools("Page.bringToFront",new {});
                await DevTools("Emulation.setFocusEmulationEnabled",new { enabled=true });
                // Deterministic deal for the integration scenario; the original
                // browser engine remains unchanged outside this test profile.
                await DevTools("Page.addScriptToEvaluateOnNewDocument",new { source="(()=>{let seed=10; Math.random=()=>((seed=(Math.imul(1664525,seed)+1013904223)>>>0)/4294967296);})()" });
                // Navigate through DevTools, not a timer in a document that
                // may still be loading. This is a real browser navigation.
                var nav=await DevTools("Page.navigate",new { url=url+"/account.html" });
                if(nav?["errorText"] is not null)
                    throw new InvalidOperationException("Account navigation failed: "+nav["errorText"]!.GetValue<string>());
            }
            async Task<bool> WaitFor(string expression)
            {
                for (int i = 0; i < 100; i++)
                {
                    try
                    {
                        if ((await Eval(expression))?.GetValue<bool>() == true) return true;
                    }
                    catch(InvalidOperationException ex) when (ex.Message.Contains("Cannot find context",StringComparison.OrdinalIgnoreCase)
                        || ex.Message.Contains("Execution context was destroyed",StringComparison.OrdinalIgnoreCase))
                    { /* Navigation can briefly replace the evaluation context. */ }
                    await Task.Delay(200, ct);
                }
                if(syncOnly)
                    Console.WriteLine("BROWSER_WAIT_TIMEOUT: "+(await Eval("JSON.stringify({path:location.pathname,title:document.title,ready:document.readyState,focus:document.hasFocus(),status:document.getElementById('sessionSaveStatus')?.textContent||null,dialog:document.getElementById('sessionDialog')?.open||false})"))?.GetValue<string>());
                return false;
            }
            if(syncOnly){await SyncIntegrationTests.VerifyBrowserAsync(Eval,WaitFor,url,mail);return;}
            Assert(await WaitFor("document.readyState==='complete' && !!document.getElementById('health')"), "browser page loaded");
            await Eval("document.getElementById('health').click(); true");
            Assert(await WaitFor("document.getElementById('health-result').textContent.includes('HTTP 200: ready')"), "browser health request");
            await Eval("document.getElementById('key').value=" + JsonSerializer.Serialize(key) +
                ";document.getElementById('journal').value=" + JsonSerializer.Serialize(journal) +
                ";document.getElementById('preview').click();true");
            Assert(await WaitFor("document.getElementById('result').textContent.includes('HTTP 200: PREVIEW_OK')"), "browser journal preview through SQL Server");
            await AuthIntegrationTests.VerifyBrowserAsync(Eval,WaitFor,url,mail);
        }
        finally
        {
            if (!process.HasExited) { process.Kill(entireProcessTree: true); await process.WaitForExitAsync(CancellationToken.None); }
            try { Directory.Delete(profile, true); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }
}
