// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 187 -> 240. Gameplay engines and CSS unchanged.
// Task 16 | Add authenticated journal synchronization with existing rollback test gate.
// Task 14 | 2026-12-28 | Parameterized account/session operations.
// Uses the Task 13 restricted SQL connection. Test requests share one rollback transaction.
using System.Data;
using Microsoft.Data.SqlClient;
using Pluck.Api.Data;
namespace Pluck.Api.Auth;

internal sealed record PlayerIdentity(int PlayerId, string Username);
internal sealed record Credential(int PlayerId, string Username, string PasswordHash, bool ResetRequired);
internal sealed record SyncResult(string Status,long? MatchID);
internal sealed record Registration(string Username,string Email,string FirstName,string LastName,DateTime BirthDate,string ZipCode);

internal sealed class AuthRepository(PluckRepository repository, bool testRollback) : IAsyncDisposable
{
    private readonly SemaphoreSlim gate = new(1,1);
    private SqlConnection? testConnection;
    private SqlTransaction? testTransaction;
    private async Task<T> Run<T>(Func<SqlConnection,SqlTransaction?,Task<T>> operation, CancellationToken ct)
    {
        if (!testRollback)
        {
            await using var connection = await repository.OpenRestrictedAsync(ct);
            return await operation(connection,null);
        }
        await gate.WaitAsync(ct);
        try
        {
            if (testConnection is null)
            {
                testConnection = await repository.OpenRestrictedAsync(ct);
                testTransaction = (SqlTransaction)await testConnection.BeginTransactionAsync(ct);
            }
            return await operation(testConnection!,testTransaction);
        }
        finally { gate.Release(); }
    }
    private static SqlCommand Command(SqlConnection connection,SqlTransaction? transaction,string proc)
    {
        var command=connection.CreateCommand();
        command.Transaction=transaction;
        command.CommandType=CommandType.StoredProcedure;
        command.CommandText=proc;
        command.CommandTimeout=15;
        return command;
    }
    private static void Text(SqlCommand c,string name,int size,string value) =>
        c.Parameters.Add(name,SqlDbType.VarChar,size).Value=value;
    private static void Token(SqlCommand c,byte[] tokenHash) =>
        c.Parameters.Add("@TokenHash",SqlDbType.Binary,32).Value=tokenHash;

    public async Task CheckAsync(CancellationToken ct)
    {
        await using var connection=await repository.OpenRestrictedAsync(ct);
        await using var c=connection.CreateCommand();
        c.CommandText="""
             SELECT CASE WHEN
               HAS_PERMS_BY_NAME('dbo.usp_RegisterUser','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthLookup','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthCreateSession','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthGetSession','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthRevokeSession','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthChangePassword','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_AuthAttempt16A','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_RecoveryIssue16A','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_RecoveryRedeem16A','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_RegistrationRequest16A','OBJECT','EXECUTE')=1
               AND HAS_PERMS_BY_NAME('dbo.usp_RegistrationConfirm16A','OBJECT','EXECUTE')=1
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckPendingRegistration','OBJECT','SELECT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckLoginGuard','OBJECT','SELECT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckRecoveryTokens','OBJECT','SELECT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckEmailProof','OBJECT','UPDATE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSecurityHistory','OBJECT','INSERT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckAuthSessions','OBJECT','SELECT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckAuthSessions','OBJECT','INSERT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckAuthSessions','OBJECT','UPDATE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckAuthSessions','OBJECT','DELETE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckUsers','OBJECT','INSERT'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckUsers','OBJECT','UPDATE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckUsers','OBJECT','DELETE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.usp_AdminResetPassword','OBJECT','EXECUTE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.usp_DeactivateUser','OBJECT','EXECUTE'),0)=0
               AND COALESCE(HAS_PERMS_BY_NAME('dbo.usp_ReactivateUser','OBJECT','EXECUTE'),0)=0
               THEN 1 ELSE 0 END;
             """;
        c.CommandTimeout=5;
        if (await c.ExecuteScalarAsync(ct) is not 1)
            throw new InvalidOperationException("Restricted authentication grants are not ready.");
    }

    public Task<PlayerIdentity> RegisterAsync(Registration item,string passwordHash,CancellationToken ct) =>
        Run(async (db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_RegisterUser");
            Text(c,"@Username",40,item.Username);Text(c,"@PasswordHash",255,passwordHash);
            Text(c,"@Email",120,item.Email); Text(c,"@FirstName",50,item.FirstName);
            Text(c,"@LastName",50,item.LastName);Text(c,"@ZipCode",10,item.ZipCode);
            c.Parameters.Add("@BirthDate",SqlDbType.Date).Value=item.BirthDate;
            c.Parameters.Add("@ProfileVisible",SqlDbType.Bit).Value=false;
            await using var r=await c.ExecuteReaderAsync(ct);
            if (!await r.ReadAsync(ct)) throw new InvalidOperationException("No new player identity returned.");
            return new PlayerIdentity(r.GetInt32(0),r.GetString(1));
        },ct);

    public Task<Credential?> LookupAsync(string user,CancellationToken ct) =>
        Run<Credential?>(async (db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthLookup");Text(c,"@Username",40,user);
            await using var r=await c.ExecuteReaderAsync(ct);
            return await r.ReadAsync(ct)?new Credential(r.GetInt32(0),r.GetString(1),r.GetString(2),r.GetBoolean(3)):null;
        },ct);

    public Task<string?> RequestRegistrationAsync(Registration item,byte[] token,CancellationToken ct)=>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_RegistrationRequest16A");
            Text(c,"@Username",40,item.Username);Text(c,"@Email",120,item.Email);Text(c,"@FirstName",50,item.FirstName);
            Text(c,"@LastName",50,item.LastName);Text(c,"@ZipCode",10,item.ZipCode);
            c.Parameters.Add("@BirthDate",SqlDbType.Date).Value=item.BirthDate;Token(c,token);
            return await c.ExecuteScalarAsync(ct) as string;
        },ct);
    public Task<PlayerIdentity?> ConfirmRegistrationAsync(byte[] token,string password,CancellationToken ct)=>
        Run<PlayerIdentity?>(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_RegistrationConfirm16A");Token(c,token);Text(c,"@PasswordHash",255,password);
            await using var r=await c.ExecuteReaderAsync(ct);
            return await r.ReadAsync(ct)?new PlayerIdentity(r.GetInt32(0),r.GetString(1)):null;
        },ct);
    public Task<int> AttemptAsync(Credential item,bool verified,byte[] tokenHash,string? replacement,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthAttempt16A");
            c.Parameters.Add("@PlayerID",SqlDbType.Int).Value=item.PlayerId;
            Text(c,"@PasswordHash",255,item.PasswordHash);
            c.Parameters.Add("@Verified",SqlDbType.Bit).Value=verified;
            Token(c,tokenHash);
            c.Parameters.Add("@NewPasswordHash",SqlDbType.VarChar,255).Value=(object?)replacement??DBNull.Value;
            return (int)(await c.ExecuteScalarAsync(ct)??0);
        },ct);

    public Task<string?> IssueRecoveryAsync(int? player,string? username,string purpose,byte[] token,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_RecoveryIssue16A");
            c.Parameters.Add("@PlayerID",SqlDbType.Int).Value=(object?)player??DBNull.Value;
            c.Parameters.Add("@Username",SqlDbType.VarChar,40).Value=(object?)username??DBNull.Value;
            Text(c,"@Purpose",8,purpose);Token(c,token);
            return await c.ExecuteScalarAsync(ct) as string;
        },ct);

    public Task<bool> RedeemRecoveryAsync(string purpose,byte[] token,string? password,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_RecoveryRedeem16A");
            Text(c,"@Purpose",8,purpose);Token(c,token);
            c.Parameters.Add("@NewPasswordHash",SqlDbType.VarChar,255).Value=(object?)password??DBNull.Value;
            return await c.ExecuteScalarAsync(ct) is true;
        },ct);

    public Task<bool> CreateSessionAsync(Credential user,byte[] tokenHash,CancellationToken ct) =>
        Run(async (db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthCreateSession");
            c.Parameters.Add("@PlayerID",SqlDbType.Int).Value=user.PlayerId;Text(c,"@PasswordHash",255,user.PasswordHash);
            Token(c,tokenHash);
            return await c.ExecuteScalarAsync(ct) is true;
        },ct);

    public Task<PlayerIdentity?> GetSessionAsync(byte[] tokenHash,CancellationToken ct) =>
        Run<PlayerIdentity?>(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthGetSession");Token(c,tokenHash);
            await using var r=await c.ExecuteReaderAsync(ct);
            return await r.ReadAsync(ct)?new PlayerIdentity(r.GetInt32(0),r.GetString(1)):null;
        },ct);

    public Task RevokeAsync(byte[] tokenHash,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthRevokeSession");Token(c,tokenHash);
            await c.ExecuteNonQueryAsync(ct);return true;
        },ct);

    public Task<bool> ChangePasswordAsync(Credential user,string replacement,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_AuthChangePassword");c.Parameters.Add("@PlayerID",SqlDbType.Int).Value=user.PlayerId;
            Text(c,"@OldPasswordHash",255,user.PasswordHash);Text(c,"@NewPasswordHash",255,replacement);
            return await c.ExecuteScalarAsync(ct) is true;
        },ct);

    // Task 16: reuse the authentication test transaction so no fixture persists.
    public Task<SyncResult> SyncAsync(byte[] token,int expectedPlayer,int revision,string payload,CancellationToken ct) =>
        Run(async(db,tx)=>{
            await using var c=Command(db,tx,"dbo.usp_SyncPluckMatch");
            c.CommandTimeout=90;
            Token(c,token);
            c.Parameters.Add("@ExpectedPlayerID",SqlDbType.Int).Value=expectedPlayer;
            c.Parameters.Add("@Revision",SqlDbType.Int).Value=revision;
            c.Parameters.Add("@Payload",SqlDbType.NVarChar,-1).Value=payload;
            var match=c.Parameters.Add("@MatchID",SqlDbType.BigInt);match.Direction=ParameterDirection.Output;
            var status=c.Parameters.Add("@SyncStatus",SqlDbType.VarChar,20);status.Direction=ParameterDirection.Output;
            await c.ExecuteNonQueryAsync(ct);
            var value=status.Value as string;
            if(value is not ("SYNCED" or "DUPLICATE"))throw new InvalidOperationException("Unexpected sync result.");
            return new SyncResult(value,match.Value is long id?id:null);
        },ct);

    public async Task CheckSyncAsync(CancellationToken ct)
    {
        await using var db=await repository.OpenRestrictedAsync(ct);
        await using var c=db.CreateCommand();
        c.CommandText="""
            SELECT CASE WHEN HAS_PERMS_BY_NAME('dbo.usp_SyncPluckMatch','OBJECT','EXECUTE')=1
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncGames','OBJECT','SELECT'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncGames','OBJECT','INSERT'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncGames','OBJECT','UPDATE'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncGames','OBJECT','DELETE'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncReceipts','OBJECT','SELECT'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncReceipts','OBJECT','INSERT'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncReceipts','OBJECT','UPDATE'),0)=0
              AND COALESCE(HAS_PERMS_BY_NAME('dbo.PluckSyncReceipts','OBJECT','DELETE'),0)=0
              THEN 1 ELSE 0 END;
            """;
        c.CommandTimeout=5;
        if(await c.ExecuteScalarAsync(ct) is not 1)throw new InvalidOperationException("Restricted sync grants not ready.");
    }

    public async Task FinishTestAsync()
    {
        try
        {
            if(testTransaction is not null)
            {
                await testTransaction.RollbackAsync(CancellationToken.None);
                await testTransaction.DisposeAsync();
                testTransaction=null;
            }
        }
        finally
        {
            if(testConnection is not null) { await testConnection.DisposeAsync(); testConnection=null; }
        }
    }
    public async ValueTask DisposeAsync()
    {
        try { await FinishTestAsync(); }
        finally { gate.Dispose(); }
    }
}
