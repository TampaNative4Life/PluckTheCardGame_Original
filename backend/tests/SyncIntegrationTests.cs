// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 139 -> 197. Gameplay engines and CSS unchanged.
// Task 16 | Real HTTP sync tests, using the existing auth rollback transaction.
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Pluck.Api.Auth;
namespace Pluck.Api.Tests;

internal static class SyncIntegrationTests
{
    private static void Check(bool ok,string name)
    {if(!ok)throw new InvalidOperationException("FAIL "+name);Console.WriteLine("PASS "+name);}
    public static async Task RunAsync(int port,RecoveryMail mail)
    {
        using var handler=new HttpClientHandler{UseCookies=false,AllowAutoRedirect=false};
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
            var register=await Send("/api/v1/auth/register",new{username,email=username+"@example.invalid",firstName="Test",lastName="Fixture",birthDate="1990-01-01",zipCode="00000"});
            Check(register.Code==HttpStatusCode.Accepted,"sync signup pending");
            var proof=mail.TestToken(username+"@example.invalid","register")??throw new InvalidOperationException("Missing test email.");
            register=await Send("/api/v1/auth/register-confirm",new{token=proof,newPassword=password});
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
        async Task<JsonNode> Admit(JsonNode journal,(int Id,string Cookie) player)
        {
            var issue=await Send("/api/v1/play/admit",new{gameType=journal["GameType"]!.GetValue<string>()},player.Cookie);
            Check(issue.Code==HttpStatusCode.Created,"server admission issued");
            string id=issue.Body!["gameId"]!.GetValue<string>();
            void Replace(JsonNode? n){
                if(n is JsonObject o){if(o.ContainsKey("GameID"))o["GameID"]=id;foreach(var entry in o.ToArray())Replace(entry.Value);}
                else if(n is JsonArray arr)foreach(var entry in arr)Replace(entry);
            }
            Replace(journal);return journal;
        }
        async Task<(HttpStatusCode Status,string Html,string? Location)> Page(string path,string? cookie=null)
        {
            using var req=new HttpRequestMessage(HttpMethod.Get,path);
            if(cookie is not null)req.Headers.Add("Cookie",cookie);
            using var response=await http.SendAsync(req);
            return(response.StatusCode,await response.Content.ReadAsStringAsync(),response.Headers.Location?.ToString());
        }
        var denied=await Page("/real/demo2.html");
        Check(denied.Status==HttpStatusCode.Redirect&&denied.Location=="/account.html","anonymous direct real Arena denied");
        Check((await Page("/real/game.html")).Status==HttpStatusCode.Redirect,"anonymous account Practice denied");
        Check((await Page("/real/demo2.html","__Host-PluckSession="+new string('0',64))).Status==HttpStatusCode.Redirect,"invalid session denied");
        Check((await Page("/play/demo2.html")).Html.Contains("<title>Test Arena</title>"),"guest Test Arena accessible");
        var allowed=await Page("/real/demo2.html",a.Cookie);
        Check(allowed.Status==HttpStatusCode.OK&&allowed.Html.Contains("Real Players Arena")&&allowed.Html.Contains("pluck-player-id"),"authenticated real Arena accessible");
        Check((await Send("/api/v1/play/admit",new{gameType="arena"})).Code==HttpStatusCode.Unauthorized,"guest admission denied");
        Check((await Send("/api/v1/play/admit",new{gameType="arena"},a.Cookie,"https://untrusted.example")).Code==HttpStatusCode.Forbidden,"cross-origin admission denied");
        var classic=await Fixture("task15-arena-classic");
        Check((await Sync(classic,1,a.Id,a.Cookie)).Code==HttpStatusCode.Forbidden,"unsigned guest journal denied");
        classic=await Admit(classic,a);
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
        Check((await Sync(classic,1,b.Id,b.Cookie)).Code==HttpStatusCode.Forbidden,"other player cannot claim game");
        Check((await Sync(classic,2,a.Id,a.Cookie)).Code==HttpStatusCode.Conflict,"finalized game immutable");
        var high=await Admit(await Fixture("task15-arena-high_stakes"),a);
        Check((await Sync(high,1,a.Id,a.Cookie)).Code==HttpStatusCode.OK,"High Stakes completed synchronized");
        foreach(string mode in new[]{"classic","high_stakes"})
        {
            var practice=await Admit(await Fixture("task15-practice-"+mode),a);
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
        Check((await Page("/real/demo2.html",a.Cookie)).Status==HttpStatusCode.Redirect,"logout revokes direct access");
        Console.WriteLine("TASK16_HTTP_TESTS_PASSED");
        Console.WriteLine("TASK16A_ACCESS_TESTS_PASSED");
    }

    internal static async Task VerifyBrowserAsync(Func<string,Task<JsonNode?>> eval,Func<string,Task<bool>> wait,string url,RecoveryMail mail)
    {
        string user="T16_"+Guid.NewGuid().ToString("N"),pwd="Browser-sync-12!"+Guid.NewGuid().ToString("N");
        string j(string x)=>JsonSerializer.Serialize(x);
        // BrowserAsync uses Page.navigate so an initial-document timer
        // cannot vanish during Chromium startup.
        Check(await wait("location.pathname==='/account.html' && document.readyState==='complete' && !!document.getElementById('register-form') && document.hasFocus()"),"sync browser account page");
        await eval("(()=>{const f=document.getElementById('register-form');document.getElementById('register-section').open=true;"
            +"f.elements.username.value="+j(user)+";f.elements.email.value="+j(user+"@example.invalid")
            +";f.elements.firstName.value='Test';f.elements.lastName.value='Sync';f.elements.birthDate.value='1990-01-01';f.elements.zipCode.value='00000';document.getElementById('register').click();return true})()");
        Check(await wait("document.getElementById('notice').textContent.includes('check your email')"),"sync browser pending registration");
        string proof=mail.TestToken(user+"@example.invalid","register")??throw new InvalidOperationException("Missing browser email.");
        await eval("setTimeout(()=>location.assign("+j(url+"/account.html#register="+proof)+"),100);true");
        await Task.Delay(300);await eval("setTimeout(()=>location.reload(),100);true");await Task.Delay(700);
        Check(await wait("!document.getElementById('email-action').hidden"),"sync email verification form");
        await eval("document.getElementById('email-action-form').elements.newPassword.value="+j(pwd)+";document.getElementById('email-action-submit').click();true");
        Check(await wait("document.getElementById('notice').textContent.includes('Account created.')"),"sync verified registration");
        await eval("document.getElementById('login-user').value="+j(user)+";document.getElementById('login-password').value="+j(pwd)+";document.getElementById('login').click();true");
        Check(await wait("!document.getElementById('signed-in').hidden"),"sync browser login");
        await eval("setTimeout(()=>location.assign("+j(url+"/play/demo2.html")+"),100);true");await Task.Delay(900);
        Check(await wait("location.pathname==='/play/demo2.html' && !window.PluckGameSync && !!document.getElementById('pickBtn')"),"signed-in player still gets guest-only Test Arena through public route");
        await eval("document.getElementById('gameLen8').click();true");
        for(int i=0;i<20;i++){
            if((await eval("!document.getElementById('pickOkBtn').disabled"))?.GetValue<bool>()==true)break;
            await eval("document.getElementById('pickBtn').click();true");
        }
        await eval("document.getElementById('pickOkBtn').click();true");
        Check(await wait("!!localStorage.getItem('pluck.session.v1.arena')"),"test game saved only in guest slot");
        string guestId=(await eval("JSON.parse(localStorage.getItem('pluck.session.v1.arena')).sessionId"))!.GetValue<string>();
        await eval("setTimeout(()=>location.assign("+j(url+"/account.html")+"),100);true");await Task.Delay(900);
        Check(await wait("!document.getElementById('signed-in').hidden"),"return to authenticated account");
        await eval("setTimeout(()=>document.querySelector('a[href=\"/real/demo2.html\"]').click(),100);true");
        await Task.Delay(900);
        Check(await wait("!!window.PluckGameSync && window.PluckGameSync.ready() && !!document.getElementById('pickBtn')"),"local Arena assets loaded");
        Check(await wait("!document.getElementById('sessionDialog').open && JSON.parse(localStorage.getItem('pluck.session.v1.arena')).sessionId==="+j(guestId)),"guest save not promoted or discarded");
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
        Check(await wait("JSON.parse(localStorage.getItem('pluck.session.v1.real.'+PluckGameSync.playerId+'.arena')).stats.CurrentHand.Tricks.length>=1"),"sync real card trick");
        await eval("document.getElementById('sessionPauseBtn').click();true");
        Check(await wait("(()=>{const s=JSON.parse(localStorage.getItem('pluck.session.v1.real.'+PluckGameSync.playerId+'.arena'));return !!s&&window.PluckGameSync.status('arena',s.sessionId).includes('synchronized')})()"),"sync real browser pause and SQL acknowledgement");
        await eval("setTimeout(()=>location.reload(),100);true");
        await Task.Delay(900);
        Check(await wait("document.getElementById('sessionDialog').open"),"sync reload preserves saved Arena");
        string game=(await eval("JSON.parse(localStorage.getItem('pluck.session.v1.real.'+PluckGameSync.playerId+'.arena')).sessionId"))!.GetValue<string>();
        await eval("document.getElementById('sessionResumeBtn').click();true");
        Check(await wait("!!document.querySelector('#youHand button:not(:disabled)')"),"sync resumed legal turn");
        await eval("document.querySelector('#youHand button:not(:disabled)').click();true");
        Check(await wait("JSON.parse(localStorage.getItem('pluck.session.v1.real.'+PluckGameSync.playerId+'.arena')).stats.CurrentHand.Tricks.length>=2"),"sync resumed second trick");
        await eval("document.getElementById('sessionPauseBtn').click();true");
        Check(await wait("window.PluckGameSync.status('arena',"+j(game)+").includes('synchronized')"),"sync revised pause acknowledged");
        await eval("document.getElementById('sessionNewBtn').click();true");
        await eval("document.getElementById('sessionNewBtn').click();true");
        Check(await wait("PluckGameStats.readRecord('arena',"+j(game)+")?.GameStatus==='abandoned'"),"sync confirmed discard archived");
        Check(await wait("PluckGameSync.status('arena',"+j(game)+").includes('synchronized')"),"sync abandoned game normalized through browser");
        await eval("setTimeout(async()=>{await fetch('/api/v1/auth/logout',{method:'POST',headers:{'Content-Type':'application/json'},body:'{}'});},100);true");
        Check(await wait("location.pathname==='/account.html' && document.readyState==='complete'"),"real Arena exits on session revocation");
        Console.WriteLine("TASK16_BROWSER_TESTS_PASSED");
        Console.WriteLine("TASK16A_BROWSER_TESTS_PASSED");
    }
}
