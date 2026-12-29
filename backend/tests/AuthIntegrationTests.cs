// Task 14 | Real HTTP and Chromium tests. All auth writes use one rollback transaction.
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Pluck.Api.Auth;
namespace Pluck.Api.Tests;

internal static class AuthIntegrationTests
{
    private static void Assert(bool condition,string test)
    {
        if(!condition)throw new InvalidOperationException("FAIL "+test);
        Console.WriteLine("PASS "+test);
    }
    public static async Task RunAsync(int port)
    {
        var password="Fixture-only-12!"+Guid.NewGuid().ToString("N");
        var replacement="Replacement-12!"+Guid.NewGuid().ToString("N");
        var hash=PasswordCodec.Encode(password);
        Assert(hash!=PasswordCodec.Encode(password) && PasswordCodec.Verify(password,hash) &&
            !PasswordCodec.Verify(replacement,hash) && !PasswordCodec.Verify(password,"unsupported-legacy-hash"),"salted password hashes and legacy rejection");
        using var handler=new HttpClientHandler{UseCookies=false};
        using var http=new HttpClient(handler){BaseAddress=new Uri($"http://127.0.0.1:{port}"),Timeout=TimeSpan.FromSeconds(60)};
        var origin=http.BaseAddress!.GetLeftPart(UriPartial.Authority);
        var username="T14_"+Guid.NewGuid().ToString("N");
        var email=username+"@example.invalid";
        object Registration(string user,string mail,string pwd)=>new{
            username=user,email=mail,password=pwd,firstName="Test",lastName="Fixture",birthDate="1990-01-01",zipCode="00000"};
        async Task<(HttpStatusCode Status,string Text,string? Cookie,string? CookieHeader)> Send(string path,object? body=null,string? cookie=null,string? from=null)
        {
            using var request=new HttpRequestMessage(body is null?HttpMethod.Get:HttpMethod.Post,path);
            if(body is not null){request.Content=new StringContent(JsonSerializer.Serialize(body),Encoding.UTF8,"application/json");request.Headers.Add("Origin",from??origin);}
            if(cookie is not null)request.Headers.Add("Cookie",cookie);
            using var response=await http.SendAsync(request);
            string? header=response.Headers.TryGetValues("Set-Cookie",out var values)?values.FirstOrDefault():null;
            return(response.StatusCode,await response.Content.ReadAsStringAsync(),header?.Split(';')[0],header);
        }
        const string root="/api/v1/auth/";
        Assert((await Send(root+"me")).Status==HttpStatusCode.Unauthorized,"anonymous identity denied");
        Assert((await Send(root+"register",Registration(username,email,password),from:"https://untrusted.example")).Status==HttpStatusCode.Forbidden,"cross-origin registration denied");
        Assert((await Send(root+"register",Registration(username,email,"short"))).Status==HttpStatusCode.BadRequest,"weak password rejected");
        var forged=JsonNode.Parse(JsonSerializer.Serialize(Registration(username,email,password)))!;
        forged["playerId"]=202;
        Assert((await Send(root+"register",forged)).Status==HttpStatusCode.BadRequest,"client supplied founder ID rejected");
        var registered=await Send(root+"register",Registration(username,email,password));
        Assert(registered.Status==HttpStatusCode.Created && registered.Text.Contains(username) &&
            !registered.Text.Contains(password) && !registered.Text.Contains(email),"registration returns identity only");
        int id=JsonNode.Parse(registered.Text)!["playerId"]!.GetValue<int>();
        Assert(id>0 && id!=202,"database generated permanent player identity");
        Assert((await Send(root+"register",Registration(username,email,password))).Status==HttpStatusCode.Conflict,"duplicate username rejected");
        Assert((await Send(root+"register",Registration("T14_"+Guid.NewGuid().ToString("N"),email,password))).Status==HttpStatusCode.Conflict,"duplicate email rejected");
        Assert((await Send(root+"login",new{username,password="Wrong-password!"})).Status==HttpStatusCode.Unauthorized,"wrong password rejected");
        Assert((await Send(root+"login",new{username="T14_"+Guid.NewGuid().ToString("N"),password})).Status==HttpStatusCode.Unauthorized,"unknown user rejected");
        var logged=await Send(root+"login",new{username,password});
        Assert(logged.Status==HttpStatusCode.OK && logged.CookieHeader is not null &&
            logged.CookieHeader.Contains("httponly",StringComparison.OrdinalIgnoreCase) &&
            logged.CookieHeader.Contains("secure",StringComparison.OrdinalIgnoreCase) &&
            logged.CookieHeader.Contains("samesite=strict",StringComparison.OrdinalIgnoreCase),"login secure session cookie");
        string session=logged.Cookie!;
        var me=await Send(root+"me",cookie:session);
        Assert(me.Status==HttpStatusCode.OK && JsonNode.Parse(me.Text)!["playerId"]!.GetValue<int>()==id,"authenticated permanent identity");
        var second=await Send(root+"login",new{username,password},cookie:session);
        Assert(second.Status==HttpStatusCode.OK && second.Cookie!=session,"login rotates cookie");
        Assert((await Send(root+"me",cookie:session)).Status==HttpStatusCode.Unauthorized,"previous cookie revoked");
        session=second.Cookie!;
        var other=await Send(root+"login",new{username,password});
        Assert(other.Status==HttpStatusCode.OK,"second device session");
        Assert((await Send("/api/v1/matches/import",new{},cookie:session)).Status==HttpStatusCode.Unauthorized,"player session cannot use operator import");
        Assert((await Send(root+"change-password",new{username,currentPassword="Incorrect-password",newPassword=replacement},cookie:session)).Status==HttpStatusCode.Unauthorized,"unauthorized password change rejected");
        Assert((await Send(root+"change-password",new{username,currentPassword=password,newPassword=replacement},cookie:session)).Status==HttpStatusCode.OK,"verified password change");
        Assert((await Send(root+"me",cookie:session)).Status==HttpStatusCode.Unauthorized &&
            (await Send(root+"me",cookie:other.Cookie)).Status==HttpStatusCode.Unauthorized,"password change revokes all sessions");
        Assert((await Send(root+"login",new{username,password})).Status==HttpStatusCode.Unauthorized,"old password revoked");
        var changed=await Send(root+"login",new{username,password=replacement});
        Assert(changed.Status==HttpStatusCode.OK,"new password authenticates");
        Assert((await Send(root+"logout",new{},cookie:changed.Cookie,from:"https://untrusted.example")).Status==HttpStatusCode.Forbidden,"cross-origin logout rejected");
        Assert((await Send(root+"logout",new{},cookie:changed.Cookie)).Status==HttpStatusCode.OK &&
            (await Send(root+"me",cookie:changed.Cookie)).Status==HttpStatusCode.Unauthorized,"server-side logout and replay rejection");
    }

    internal static async Task VerifyBrowserAsync(Func<string,Task<JsonNode?>> eval,
        Func<string,Task<bool>> wait,string url)
    {
        var username="T14_"+Guid.NewGuid().ToString("N");
        var password="Browser-test-12!"+Guid.NewGuid().ToString("N");
        string j(string value)=>JsonSerializer.Serialize(value);
        await eval("setTimeout(()=>location.assign("+j(url+"/account.html")+"),100);true");
        await Task.Delay(900);
        Assert(await wait("document.readyState==='complete' && !!document.getElementById('register-form')"),"browser account page loaded");
        await eval("(()=>{const f=document.getElementById('register-form');document.getElementById('register-section').open=true;"
            +"f.elements.username.value="+j(username)+";f.elements.email.value="+j(username+"@example.invalid")
            +";f.elements.firstName.value='Test';f.elements.lastName.value='Browser';f.elements.birthDate.value='1990-01-01';f.elements.zipCode.value='00000';"
            +"f.elements.password.value="+j(password)+";document.getElementById('register').click();return true})()");
        Assert(await wait("document.getElementById('notice').textContent.includes('Account created.')"),"browser registration");
        await eval("document.getElementById('login-user').value="+j(username)+";document.getElementById('login-password').value="+j(password)+";document.getElementById('login').click();true");
        Assert(await wait("!document.getElementById('signed-in').hidden && document.getElementById('player').textContent.includes("+j(username)+")"),"browser signed in");
        Assert(await wait(" (async()=> (await fetch('/api/v1/auth/me')).status===200)()"),"real browser session cookie accepted");
        Assert(await wait("!document.cookie.includes('PluckSession')"),"session inaccessible to browser JavaScript");
        await eval("setTimeout(()=>location.reload(),100);true");
        await Task.Delay(900);
        Assert(await wait("!document.getElementById('signed-in').hidden && document.getElementById('player').textContent.includes("+j(username)+")"),"browser session survives reload");
        await eval("document.getElementById('logout').click();true");
        Assert(await wait("document.getElementById('notice').textContent==='Signed out.'"),"browser sign out");
        Assert(await wait(" (async()=> (await fetch('/api/v1/auth/me')).status===401)()"),"browser session revoked");
    }
}
