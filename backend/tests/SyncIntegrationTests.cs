// Task 16 | Real HTTP sync tests, using the existing auth rollback transaction.
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
namespace Pluck.Api.Tests;

internal static class SyncIntegrationTests
{
    private static void Check(bool ok,string name)
    {if(!ok)throw new InvalidOperationException("FAIL "+name);Console.WriteLine("PASS "+name);}
    public static async Task RunAsync(int port)
    {
        using var handler=new HttpClientHandler{UseCookies=false};
        using var http=new HttpClient(handler){BaseAddress=new Uri($"http://127.0.0.1:{port}"),Timeout=TimeSpan.FromSeconds(95)};
        var origin=http.BaseAddress!.GetLeftPart(UriPartial.Authority);
        async Task<(HttpStatusCode Code,JsonNode? Body,string? Cookie)> Send(string path,object? data,string? cookie=null,string? from=null)
        {
            using var q=new HttpRequestMessage(HttpMethod.Post,path){Content=new StringContent(JsonSerializer.Serialize(data),Encoding.UTF8,"application/json")};
            q.Headers.Add("Origin",from??origin);
            if(cookie is not null)q.Headers.Add("Cookie",cookie);
            using var r=await http.SendAsync(q);
            // The global same-origin middleware deliberately responds with an
            // empty 403. Require JSON on every other response; do not hide
            // unexpected server errors or bypass the actual status assertion.
            string body=await r.Content.ReadAsStringAsync();
            var json=r.StatusCode==HttpStatusCode.Forbidden && body.Length==0
                ? null : JsonNode.Parse(body);
            var token=r.Headers.TryGetValues("Set-Cookie",out var values)?values.FirstOrDefault()?.Split(';')[0]:null;
            return(r.StatusCode,json,token);
        }
        async Task<(int Id,string Cookie)> Account()
        {
            string username="T16_"+Guid.NewGuid().ToString("N"),password="Fixture-Task16-12!"+Guid.NewGuid().ToString("N");
            var register=await Send("/api/v1/auth/register",new{username,password,email=username+"@example.invalid",firstName="Test",lastName="Fixture",birthDate="1990-01-01",zipCode="00000"});
            Check(register.Code==HttpStatusCode.Created,"sync test account created");
            var login=await Send("/api/v1/auth/login",new{username,password});
            Check(login.Code==HttpStatusCode.OK&&login.Cookie is not null,"sync test account authenticated");
            return(register.Body!["playerId"]!.GetValue<int>(),login.Cookie!);
        }
        async Task<JsonNode> Fixture(string name)=>JsonNode.Parse(await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory,"tests","fixtures",name+".json")))!;
        var a=await Account();var b=await Account();
        const string route="/api/v1/sync/matches";
        Task<(HttpStatusCode Code,JsonNode? Body,string? Cookie)> Sync(JsonNode journal,int revision,int expected,string? cookie=null,string? from=null)=>
            Send(route,new{revision,expectedPlayerId=expected,journal},cookie,from);
        var classic=await Fixture("task15-arena-classic");
        Check((await Sync(classic,1,a.Id)).Code==HttpStatusCode.Unauthorized,"anonymous sync denied");
        Check((await Sync(classic,1,a.Id,a.Cookie,"https://untrusted.example")).Code==HttpStatusCode.Forbidden,"cross-origin sync denied");
        Check((await Sync(classic,1,202,a.Cookie)).Code==HttpStatusCode.Unauthorized,"forged founder association denied");
        var forged=classic.DeepClone();forged["Players"]![2]!["PlayerID"]=202;
        Check((await Sync(forged,1,a.Id,a.Cookie)).Code==HttpStatusCode.UnprocessableEntity,"client identity rejected");
        forged=classic.DeepClone();forged["RankEligible"]=true;
        Check((await Sync(forged,1,a.Id,a.Cookie)).Code==HttpStatusCode.UnprocessableEntity,"client ranking rejected");
        var first=await Sync(classic,1,a.Id,a.Cookie);
        Check(first.Code==HttpStatusCode.OK&&first.Body!["status"]!.GetValue<string>()=="SYNCED"&&first.Body["matchId"] is not null,"completed Arena synchronized");
        var retry=await Sync(classic,1,a.Id,a.Cookie);
        Check(retry.Code==HttpStatusCode.OK&&retry.Body!["status"]!.GetValue<string>()=="DUPLICATE"&&retry.Body["matchId"]!.GetValue<string>()==first.Body!["matchId"]!.GetValue<string>(),"lost acknowledgement retry is idempotent");
        Check((await Sync(classic,1,b.Id,b.Cookie)).Code==HttpStatusCode.Conflict,"other player cannot claim game");
        Check((await Sync(classic,2,a.Id,a.Cookie)).Code==HttpStatusCode.Conflict,"finalized game immutable");
        var high=await Fixture("task15-arena-high_stakes");
        Check((await Sync(high,1,a.Id,a.Cookie)).Code==HttpStatusCode.OK,"High Stakes completed synchronized");
        foreach(string mode in new[]{"classic","high_stakes"})
        {
            var practice=await Fixture("task15-practice-"+mode);
            var p=await Sync(practice,1,a.Id,a.Cookie);
            Check(p.Code==HttpStatusCode.OK&&p.Body!["matchId"] is null,"Practice progress staged "+mode);
            var changed=practice.DeepClone();
            long ms=changed["ActivePlayMs"]!.GetValue<long>()+1;
            changed["ActivePlayMs"]=ms;changed["ActivePlaySeconds"]=ms/1000m;
            changed["ElapsedSeconds"]=Math.Max(ms/1000m,changed["ElapsedSeconds"]!.GetValue<decimal>());
            Check((await Sync(changed,1,a.Id,a.Cookie)).Code==HttpStatusCode.Conflict,"changed same revision rejected "+mode);
            Check((await Sync(changed,3,a.Id,a.Cookie)).Code==HttpStatusCode.OK,"new progress revision accepted "+mode);
            Check((await Sync(practice,2,a.Id,a.Cookie)).Code==HttpStatusCode.Conflict,"stale unseen revision rejected "+mode);
            Check((await Sync(practice,1,a.Id,a.Cookie)).Body!["status"]!.GetValue<string>()=="DUPLICATE","older known receipt acknowledged "+mode);
            var final=changed.DeepClone();final["GameStatus"]="abandoned";
            final["EndDateTime"]=DateTimeOffset.Parse(final["StartDateTime"]!.GetValue<string>()).AddMilliseconds(ms+10000).ToString("yyyy-MM-ddTHH:mm:ss.fffZ");
            final["ElapsedSeconds"]=(ms+10000)/1000m;
            var ended=await Sync(final,4,a.Id,a.Cookie);
            Check(ended.Code==HttpStatusCode.OK&&ended.Body!["matchId"] is not null,"Practice abandoned normalized "+mode);
            Check((await Sync(final,4,a.Id,a.Cookie)).Body!["status"]!.GetValue<string>()=="DUPLICATE","terminal practice retry "+mode);
        }
        Check((await Send("/api/v1/auth/logout",new{},a.Cookie)).Code==HttpStatusCode.OK,"sync player logout");
        Check((await Sync(classic,1,a.Id,a.Cookie)).Code==HttpStatusCode.Unauthorized,"revoked session cannot retry sync");
        Console.WriteLine("TASK16_HTTP_TESTS_PASSED");
    }

    internal static async Task VerifyBrowserAsync(Func<string,Task<JsonNode?>> eval,Func<string,Task<bool>> wait,string url)
    {
        string user="T16_"+Guid.NewGuid().ToString("N"),pwd="Browser-sync-12!"+Guid.NewGuid().ToString("N");
        string j(string x)=>JsonSerializer.Serialize(x);
        // BrowserAsync uses Page.navigate so an initial-document timer
        // cannot vanish during Chromium startup.
        Check(await wait("location.pathname==='/account.html' && document.readyState==='complete' && !!document.getElementById('register-form') && document.hasFocus()"),"sync browser account page");
        await eval("(()=>{const f=document.getElementById('register-form');document.getElementById('register-section').open=true;"
            +"f.elements.username.value="+j(user)+";f.elements.email.value="+j(user+"@example.invalid")
            +";f.elements.firstName.value='Test';f.elements.lastName.value='Sync';f.elements.birthDate.value='1990-01-01';f.elements.zipCode.value='00000';f.elements.password.value="+j(pwd)+";document.getElementById('register').click();return true})()");
        Check(await wait("document.getElementById('notice').textContent.includes('Account created.')"),"sync browser registration");
        await eval("document.getElementById('login-user').value="+j(user)+";document.getElementById('login-password').value="+j(pwd)+";document.getElementById('login').click();true");
        Check(await wait("!document.getElementById('signed-in').hidden"),"sync browser login");
        await eval("setTimeout(()=>document.querySelector('a[href=\"/play/demo2.html\"]').click(),100);true");
        await Task.Delay(900);
        Check(await wait("!!window.PluckGameSync && !!document.getElementById('pickBtn')"),"local Arena assets loaded");
        Check(await wait("document.getElementById('sessionSaveStatus').textContent.includes('Signed in for local synchronization') || window.PluckGameSync.status('arena',null).includes('Signed in')"),"sync account loaded");
        await eval("document.getElementById('gameLen8').click();true");
        for(int i=0;i<20;i++)
        {
            if((await eval("!document.getElementById('pickOkBtn').disabled"))?.GetValue<bool>()==true)break;
            await eval("document.getElementById('pickBtn').click();true");
        }
        Check((await eval("!document.getElementById('pickOkBtn').disabled"))?.GetValue<bool>()==true,"sync dealer pick");
        await eval("document.getElementById('pickOkBtn').click();true");
        for(int i=0;i<100;i++)
        {
            if((await eval("!!document.querySelector('#youHand button:not(:disabled)')"))?.GetValue<bool>()==true)break;
            await eval("(()=>{const p=document.getElementById('trumpPanel');if(p.getClientRects().length&&document.getElementById('dealerVal').textContent==='YOU')p.querySelector('[data-trump=C]').click();return true})()");
            await Task.Delay(200);
        }
        Check(await wait("!!document.querySelector('#youHand button:not(:disabled)')"),"sync legal card ready");
        await eval("document.querySelector('#youHand button:not(:disabled)').click();true");
        Check(await wait("JSON.parse(localStorage.getItem('pluck.session.v1.arena')).stats.CurrentHand.Tricks.length>=1"),"sync real card trick");
        await eval("document.getElementById('sessionPauseBtn').click();true");
        Check(await wait("(()=>{const s=JSON.parse(localStorage.getItem('pluck.session.v1.arena'));return !!s&&window.PluckGameSync.status('arena',s.sessionId).includes('synchronized')})()"),"sync real browser pause and SQL acknowledgement");
        await eval("setTimeout(()=>location.reload(),100);true");
        await Task.Delay(900);
        Check(await wait("document.getElementById('sessionDialog').open"),"sync reload preserves saved Arena");
        string game=(await eval("JSON.parse(localStorage.getItem('pluck.session.v1.arena')).sessionId"))!.GetValue<string>();
        await eval("document.getElementById('sessionResumeBtn').click();true");
        Check(await wait("!!document.querySelector('#youHand button:not(:disabled)')"),"sync resumed legal turn");
        await eval("document.querySelector('#youHand button:not(:disabled)').click();true");
        Check(await wait("JSON.parse(localStorage.getItem('pluck.session.v1.arena')).stats.CurrentHand.Tricks.length>=2"),"sync resumed second trick");
        await eval("document.getElementById('sessionPauseBtn').click();true");
        Check(await wait("window.PluckGameSync.status('arena',"+j(game)+").includes('synchronized')"),"sync revised pause acknowledged");
        await eval("document.getElementById('sessionNewBtn').click();true");
        await eval("document.getElementById('sessionNewBtn').click();true");
        Check(await wait("PluckGameStats.readRecord('arena',"+j(game)+")?.GameStatus==='abandoned'"),"sync confirmed discard archived");
        Check(await wait("PluckGameSync.status('arena',"+j(game)+").includes('synchronized')"),"sync abandoned game normalized through browser");
        Console.WriteLine("TASK16_BROWSER_TESTS_PASSED");
    }
}
