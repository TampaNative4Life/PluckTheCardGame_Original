// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 0 -> 65. Gameplay engines and CSS unchanged.
// Task 16A | 2026-12-29 ET | Optional STARTTLS delivery. Never expose link in API responses or logs.
using System.Collections.Concurrent;
using System.Net;
using System.Net.Mail;
using System.Text.Json;
using System.Threading.Channels;
namespace Pluck.Api.Auth;
internal sealed class RecoveryMail : IAsyncDisposable
{
    private sealed record Settings(string Host,int Port,string From,string? Username,string? Password);
    private sealed record Message(string Email,string Purpose,string Token);
    private readonly Settings? settings;
    private readonly bool test;
    private readonly int port;
    private readonly CancellationTokenSource stop=new();
    private readonly Channel<Message> queue=Channel.CreateBounded<Message>(new BoundedChannelOptions(50){FullMode=BoundedChannelFullMode.DropWrite,SingleReader=true});
    private readonly ConcurrentDictionary<string,string> captured=new();
    private readonly Task worker;
    public bool Available=>test||settings is not null;
    public RecoveryMail(bool selfTest,int listenerPort)
    {
        test=selfTest;port=listenerPort;
        if(!test){
            // External admin-managed config; no credentials committed or accepted by browser.
            string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),"PluckApi","config","recovery.json");
            if(File.Exists(path)){
                try{
                    var item=JsonSerializer.Deserialize<Settings>(File.ReadAllText(path),new JsonSerializerOptions(JsonSerializerDefaults.Web));
                    if(item is not null&&!string.IsNullOrWhiteSpace(item.Host)&&item.Port is 587 or 25&&MailAddress.TryCreate(item.From,out _)&&
                       (string.IsNullOrEmpty(item.Username)==string.IsNullOrEmpty(item.Password)))settings=item;
                }catch(Exception ex) when(ex is IOException or JsonException or UnauthorizedAccessException){}
            }
        }
        worker=Task.Run(Deliver);
    }
    public void Queue(string email,string purpose,string token)
    {
        if(test){captured[email+"|"+purpose]=token;return;}
        if(settings is not null)queue.Writer.TryWrite(new Message(email,purpose,token));
    }
    internal string? TestToken(string email,string purpose)=>test&&captured.TryRemove(email+"|"+purpose,out var token)?token:null;
    private async Task Deliver()
    {
        try{
            await foreach(var item in queue.Reader.ReadAllAsync(stop.Token)){
                if(settings is null)continue;
                try{
                    using var smtp=new SmtpClient(settings.Host,settings.Port){EnableSsl=true,UseDefaultCredentials=false};
                    if(settings.Username is not null)smtp.Credentials=new NetworkCredential(settings.Username,settings.Password);
                    using var message=new MailMessage(settings.From,item.Email){
                        Subject=item.Purpose=="register"?"Confirm your Pluck registration":item.Purpose=="verify"?"Verify your Pluck email":"Reset your Pluck password",
                        Body="Open this link on the computer running Pluck within 15 minutes. It can be used once. If you did not request this, ignore this message.\n\nhttp://127.0.0.1:"+port+"/account.html#"+item.Purpose+"="+item.Token
                    };
                    using var timeout=CancellationTokenSource.CreateLinkedTokenSource(stop.Token);
                    timeout.CancelAfter(TimeSpan.FromSeconds(20));
                    await smtp.SendMailAsync(message,timeout.Token);
                }catch(Exception ex) when(ex is SmtpException or InvalidOperationException or FormatException or OperationCanceledException){
                    Console.Error.WriteLine("Pluck recovery email delivery failed.");
                }
            }
        }catch(OperationCanceledException){}
    }
    public async ValueTask DisposeAsync(){queue.Writer.TryComplete();await stop.CancelAsync();await worker;stop.Dispose();}
}
