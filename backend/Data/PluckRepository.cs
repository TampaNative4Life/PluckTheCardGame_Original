// Task 15 | 2026-12-29 EST | Dispatch validated journal v2 to its own procedure; preserve v1.
// Task 14 | Expose checked connection to the isolated authentication repository.
// Task 13 match import and SQL identity checks remain unchanged.
using System.Data;
using System.Text.Json;
using Microsoft.Data.SqlClient;

namespace Pluck.Api.Data;

internal sealed record ImportResult(string Status, long? MatchId);

internal sealed class PluckRepository(string instance, string expectedLogin, bool testRollback = false)
{
    // The only supported deployment is the local SQL Server named instance.
    // Shared-memory transport never opens a TCP SQL connection.
    private readonly string connectionString = new SqlConnectionStringBuilder
    {
        DataSource = $"lpc:{Environment.MachineName}\\{instance}",
        InitialCatalog = "PluckGame",
        IntegratedSecurity = true,
        Encrypt = SqlConnectionEncryptOption.Mandatory,
        TrustServerCertificate = true, // local shared-memory only, never remote SQL
        ConnectTimeout = 5,
        ApplicationName = "Pluck.Api",
        Pooling = true
    }.ConnectionString;

    internal async Task<SqlConnection> OpenRestrictedAsync(CancellationToken ct)
    {
        var connection = new SqlConnection(connectionString);
        try
        {
            await connection.OpenAsync(ct);
            // Fail closed if a privileged identity is accidentally used.
            await using var command = connection.CreateCommand();
            command.CommandText = """
                SELECT SUSER_SNAME(), DB_NAME(), COALESCE(IS_SRVROLEMEMBER('sysadmin'),1),
                    COALESCE(IS_MEMBER('db_owner'),1),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.usp_ImportPluckMatchJson','OBJECT','EXECUTE'),0),
                    COALESCE(HAS_PERMS_BY_NAME(NULL,NULL,'CONTROL SERVER'),1),
                    COALESCE(HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CONTROL'),1),
                    COALESCE(HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','ALTER'),1),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.PluckUsers','OBJECT','SELECT'),0),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.PluckMatches','OBJECT','INSERT'),0),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.PluckMatches','OBJECT','UPDATE'),0),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.PluckMatches','OBJECT','DELETE'),0),
                    COALESCE(HAS_PERMS_BY_NAME('dbo.usp_ImportPluckMatchJsonV2','OBJECT','EXECUTE'),0);
                """;
            command.CommandTimeout = 5;
            await using var reader = await command.ExecuteReaderAsync(ct);
            if (!await reader.ReadAsync(ct) ||
                !string.Equals(reader.GetString(0), expectedLogin, StringComparison.OrdinalIgnoreCase) ||
                reader.GetString(1) != "PluckGame" ||
                reader.GetInt32(2) != 0 || reader.GetInt32(3) != 0 || reader.GetInt32(4) != 1 ||
                Enumerable.Range(5, 7).Any(i => reader.GetInt32(i) != 0) || reader.GetInt32(12) != 1)
                throw new InvalidOperationException("Restricted SQL identity verification failed.");
            return connection;
        }
        catch
        {
            await connection.DisposeAsync();
            throw;
        }
    }

    public async Task CheckAsync(CancellationToken ct)
    {
        await using var connection = await OpenRestrictedAsync(ct);
    }

    private static async Task<ImportResult> CallProcedureAsync(
        SqlConnection connection, SqlTransaction? tx, string json, bool apply, CancellationToken ct)
    {
        await using var command = connection.CreateCommand();
        command.Transaction = tx;
        command.CommandType = CommandType.StoredProcedure;
        // Application chooses one fixed stored procedure. No client-supplied
        // procedure name, SQL text, identity or ranking claim is trusted.
        using var document = JsonDocument.Parse(json);
        var v2 = document.RootElement.TryGetProperty("SchemaVersion", out var schema)
            && schema.ValueKind == JsonValueKind.Number && schema.TryGetInt32(out var version) && version == 2;
        command.CommandText = v2 ? "dbo.usp_ImportPluckMatchJsonV2" : "dbo.usp_ImportPluckMatchJson";
        command.CommandTimeout = 90;
        command.Parameters.Add("@Payload", SqlDbType.NVarChar, -1).Value = json;
        command.Parameters.Add("@Apply", SqlDbType.Bit).Value = apply;
        var id = command.Parameters.Add("@MatchID", SqlDbType.BigInt);
        id.Direction = ParameterDirection.Output;
        var status = command.Parameters.Add("@ImportStatus", SqlDbType.VarChar, 20);
        status.Direction = ParameterDirection.Output;
        await command.ExecuteNonQueryAsync(ct);
        var state = status.Value as string;
        var matchId = id.Value is long value ? value : (long?)null;
        if ((state == "PREVIEW_OK" && !apply && matchId is null) ||
            (state == "IMPORTED" && apply && matchId is > 0) ||
            (state == "DUPLICATE" && matchId is > 0))
            return new ImportResult(state, matchId);
        throw new InvalidOperationException("Unexpected ingestion result.");
    }

    public async Task<ImportResult> ImportAsync(string json, bool apply, CancellationToken ct)
    {
        await using var connection = await OpenRestrictedAsync(ct);
        // Only the command-line integration test constructs a rollback repository.
        // No HTTP request or production setting can turn this on/off.
        if (testRollback && apply)
        {
            await using var tx = (SqlTransaction)await connection.BeginTransactionAsync(ct);
            try { return await CallProcedureAsync(connection, tx, json, true, ct); }
            finally { await tx.RollbackAsync(CancellationToken.None); }
        }
        return await CallProcedureAsync(connection, null, json, apply, ct);
    }

    // Exercise exact retries and conflicting snapshots inside one transaction.
    // Never called by any HTTP endpoint.
    internal async Task VerifyAtomicRetryAsync(string valid, string conflict, CancellationToken ct)
    {
        if (!testRollback) throw new InvalidOperationException("Test-only operation.");
        await using var connection = await OpenRestrictedAsync(ct);
        await using var tx = (SqlTransaction)await connection.BeginTransactionAsync(ct);
        try
        {
            var first = await CallProcedureAsync(connection, tx, valid, true, ct);
            var second = await CallProcedureAsync(connection, tx, valid, true, ct);
            if (first.Status != "IMPORTED" || second.Status != "DUPLICATE" || first.MatchId != second.MatchId)
                throw new InvalidOperationException("Exact duplicate did not resolve to the same match.");
            try
            {
                await CallProcedureAsync(connection, tx, conflict, true, ct);
                throw new InvalidOperationException("Conflicting snapshot was not rejected.");
            }
            catch (SqlException ex) when (ex.Number == 51012 &&
                ex.Message.StartsWith("Conflicting existing snapshot:", StringComparison.Ordinal)) { }
        }
        finally { await tx.RollbackAsync(CancellationToken.None); }
        var after = await CallProcedureAsync(connection, null, valid, false, ct);
        if (after.Status != "PREVIEW_OK") throw new InvalidOperationException("Rollback left a match behind.");
    }
}
