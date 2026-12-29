-- Task 14 | 2026-12-28 | Additive local authentication schema.
-- sqlcmd -S <local instance> -E -d PluckGame -b -i this-file -v Apply=0
-- Apply=0 previews and rolls back. Apply=1 commits only after all checks.
-- No existing table, view or procedure is altered. No real user is updated.
:ON ERROR EXIT
USE PluckGame;
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF '$(Apply)' NOT IN ('0','1') THROW 51140,'Specify Apply=0 or Apply=1.',1;
IF IS_SRVROLEMEMBER('sysadmin')<>1 THROW 51140,'Existing SQL administrator required.',1;
IF @@TRANCOUNT<>0 THROW 51140,'Unexpected transaction.',1;
BEGIN TRANSACTION;
IF OBJECT_ID('dbo.PluckAuthSessions') IS NOT NULL
 OR EXISTS(SELECT 1 FROM sys.objects WHERE name IN
 ('usp_AuthLookup','usp_AuthCreateSession','usp_AuthGetSession','usp_AuthRevokeSession','usp_AuthChangePassword','trg_PluckUsers_AuthRevoke'))
 THROW 51140,'Auth objects already exist; do not overwrite.',1;
IF OBJECT_ID('dbo.usp_ImportPluckMatchJson','P') IS NULL
 OR OBJECT_ID('dbo.usp_RegisterUser','P') IS NULL
 OR NOT EXISTS(SELECT 1 FROM dbo.PlayerEliteTitles WHERE PlayerID=202 AND EliteTitleID=2 AND IsFounderSeat=1 AND IsActive=1)
 THROW 51140,'Required Task 12 and founder baseline missing.',1;
SELECT * INTO #UsersBefore FROM dbo.PluckUsers WITH (TABLOCKX,HOLDLOCK);
SELECT * INTO #TitlesBefore FROM dbo.PlayerEliteTitles WITH (TABLOCKX,HOLDLOCK);
SELECT * INTO #TitleHistoryBefore FROM dbo.PlayerEliteTitleHistory WITH (TABLOCKX,HOLDLOCK);
SELECT object_id,name,type,modify_date INTO #ObjectsBefore FROM sys.objects WHERE is_ms_shipped=0 AND type IN ('U','V','P');
-- SQL Server updates PluckUsers.modify_date when a trigger is attached.
-- Verify its column/index/constraint structure separately.
SELECT column_id,name,system_type_id,user_type_id,max_length,precision,scale,is_nullable,is_identity,is_computed,collation_name,default_object_id INTO #UserColumnsBefore FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PluckUsers');
SELECT index_id,name,type,is_unique,is_primary_key,is_unique_constraint,is_disabled,has_filter,filter_definition INTO #UserIndexesBefore FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.PluckUsers');
SELECT object_id,name,type,modify_date INTO #UserConstraintsBefore FROM sys.objects WHERE parent_object_id=OBJECT_ID('dbo.PluckUsers') AND type IN ('C','D','F','PK','UQ');
SELECT object_id,HASHBYTES('SHA2_256',definition) AS DefinitionHash INTO #ModulesBefore
FROM sys.sql_modules WHERE object_id IN (SELECT object_id FROM #ObjectsBefore);
CREATE TABLE dbo.PluckAuthSessions(
    TokenHash binary(32) NOT NULL CONSTRAINT PK_PluckAuthSessions PRIMARY KEY,
    PlayerID int NOT NULL CONSTRAINT FK_PluckAuthSessions_Player REFERENCES dbo.PluckUsers(PlayerID),
    CredentialHash binary(32) NOT NULL,
    CreatedAtUtc datetime2(3) NOT NULL,
    ExpiresAtUtc datetime2(3) NOT NULL,
    CONSTRAINT CK_PluckAuthSessions_Expiry CHECK (ExpiresAtUtc>CreatedAtUtc)
);
CREATE INDEX IX_PluckAuthSessions_PlayerExpiry ON dbo.PluckAuthSessions(PlayerID,ExpiresAtUtc);
GO
CREATE PROCEDURE dbo.usp_AuthLookup @Username varchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SELECT PlayerID,Username,PasswordHash,PasswordResetRequired
 FROM dbo.PluckUsers WHERE Username=@Username AND IsActive=1;
END;
GO
CREATE PROCEDURE dbo.usp_AuthCreateSession
    @PlayerID int,@PasswordHash varchar(255),@TokenHash binary(32)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END;
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  DECLARE @now datetime2(3)=SYSUTCDATETIME();
  -- Exact credential fingerprint prevents case-insensitive hash comparison.
  IF NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WITH(UPDLOCK,HOLDLOCK)
      WHERE PlayerID=@PlayerID AND IsActive=1 AND PasswordResetRequired=0
      AND HASHBYTES('SHA2_256',PasswordHash)=HASHBYTES('SHA2_256',@PasswordHash))
  BEGIN
   IF @own=1 COMMIT TRANSACTION;
   SELECT CONVERT(bit,0) AS Created;
   RETURN;
  END;
  DELETE FROM dbo.PluckAuthSessions WHERE PlayerID=@PlayerID AND ExpiresAtUtc<=@now;
  INSERT dbo.PluckAuthSessions(TokenHash,PlayerID,CredentialHash,CreatedAtUtc,ExpiresAtUtc)
  VALUES(@TokenHash,@PlayerID,HASHBYTES('SHA2_256',@PasswordHash),@now,DATEADD(hour,8,@now));
  UPDATE dbo.PluckUsers SET LastLoginDate=GETDATE() WHERE PlayerID=@PlayerID;
  IF @own=1 COMMIT TRANSACTION;
  SELECT CONVERT(bit,1) AS Created;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
CREATE PROCEDURE dbo.usp_AuthGetSession @TokenHash binary(32)
AS
BEGIN
 SET NOCOUNT ON;
 SELECT u.PlayerID,u.Username
 FROM dbo.PluckAuthSessions s JOIN dbo.PluckUsers u ON u.PlayerID=s.PlayerID
 WHERE s.TokenHash=@TokenHash AND s.ExpiresAtUtc>SYSUTCDATETIME()
 AND u.IsActive=1 AND u.PasswordResetRequired=0
 AND s.CredentialHash=HASHBYTES('SHA2_256',u.PasswordHash);
END;
GO
CREATE PROCEDURE dbo.usp_AuthRevokeSession @TokenHash binary(32)
AS
BEGIN
 SET NOCOUNT ON;
 DELETE FROM dbo.PluckAuthSessions WHERE TokenHash=@TokenHash;
END;
GO
CREATE PROCEDURE dbo.usp_AuthChangePassword
 @PlayerID int,@OldPasswordHash varchar(255),@NewPasswordHash varchar(255)
AS
BEGIN
 SET NOCOUNT ON;
 IF @NewPasswordHash NOT LIKE 'pbkdf2-sha256$600000$%' THROW 51141,'Unsupported password format.',1;
 UPDATE dbo.PluckUsers
 SET PasswordHash=@NewPasswordHash,PasswordResetRequired=0
 WHERE PlayerID=@PlayerID AND IsActive=1
 AND HASHBYTES('SHA2_256',PasswordHash)=HASHBYTES('SHA2_256',@OldPasswordHash);
 SELECT CONVERT(bit,CASE WHEN @@ROWCOUNT=1 THEN 1 ELSE 0 END) AS Changed;
END;
GO
-- Add a narrowly scoped trigger to revoke sessions if an existing admin
-- procedure changes a password, reset status or active status.
-- Ordinary last-login and profile updates do not revoke sessions.
CREATE TRIGGER dbo.trg_PluckUsers_AuthRevoke ON dbo.PluckUsers AFTER UPDATE
AS
BEGIN
 SET NOCOUNT ON;
 IF NOT (UPDATE(PasswordHash) OR UPDATE(IsActive) OR UPDATE(PasswordResetRequired)) RETURN;
 DELETE s FROM dbo.PluckAuthSessions s
 JOIN inserted i ON s.PlayerID=i.PlayerID JOIN deleted d ON d.PlayerID=i.PlayerID
 WHERE i.IsActive<>d.IsActive OR i.PasswordResetRequired<>d.PasswordResetRequired
 OR HASHBYTES('SHA2_256',i.PasswordHash)<>HASHBYTES('SHA2_256',d.PasswordHash);
END;
GO
DECLARE @service sysname=CONVERT(sysname,SERVERPROPERTY('MachineName'))+N'\PluckApiService';
IF USER_ID(@service) IS NULL THROW 51140,'Task 13 service principal missing.',1;
DECLARE @grant nvarchar(max)=
 N'GRANT EXECUTE ON OBJECT::dbo.usp_RegisterUser TO '+QUOTENAME(@service)+N';'+
 N'GRANT EXECUTE ON OBJECT::dbo.usp_AuthLookup TO '+QUOTENAME(@service)+N';'+
 N'GRANT EXECUTE ON OBJECT::dbo.usp_AuthCreateSession TO '+QUOTENAME(@service)+N';'+
 N'GRANT EXECUTE ON OBJECT::dbo.usp_AuthGetSession TO '+QUOTENAME(@service)+N';'+
 N'GRANT EXECUTE ON OBJECT::dbo.usp_AuthRevokeSession TO '+QUOTENAME(@service)+N';'+
 N'GRANT EXECUTE ON OBJECT::dbo.usp_AuthChangePassword TO '+QUOTENAME(@service)+N';';
EXEC sys.sp_executesql @grant;
-- Exercise live database objects in a nested savepoint. No test row persists.
SAVE TRANSACTION Task14Fixture;
DECLARE @suffix varchar(32)=REPLACE(CONVERT(varchar(36),NEWID()),'-','');
DECLARE @username varchar(40)='T14_'+@suffix;
DECLARE @email varchar(120)=@username+'@example.invalid';
DECLARE @hash varchar(255)='pbkdf2-sha256$600000$SQL_TEST_ONLY_OLD';
DECLARE @newhash varchar(255)='pbkdf2-sha256$600000$SQL_TEST_ONLY_NEW';
DECLARE @token binary(32)=CONVERT(binary(32),HASHBYTES('SHA2_256',@suffix));
DECLARE @res table(PlayerID int,Username varchar(40),Email varchar(120),FirstName varchar(50),LastName varchar(50),BirthDate varchar(10),ZipCode varchar(10),DateCreated varchar(10));
INSERT @res EXEC dbo.usp_RegisterUser @username,@hash,@email,'Test','Fixture','19900101','00000',0;
DECLARE @id int=(SELECT PlayerID FROM @res);
IF @id IS NULL OR @id=202 THROW 51142,'Registration identity failed.',1;
DECLARE @created table(Created bit);
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@hash,@token;
IF NOT EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'Session creation failed.',1;
DECLARE @session table(PlayerID int,Username varchar(40));
INSERT @session EXEC dbo.usp_AuthGetSession @token;
IF NOT EXISTS(SELECT 1 FROM @session WHERE PlayerID=@id AND Username=@username) THROW 51142,'Session lookup failed.',1;
-- Expiry enforced by the query, even before cleanup.
UPDATE dbo.PluckAuthSessions SET CreatedAtUtc=DATEADD(hour,-10,SYSUTCDATETIME()),ExpiresAtUtc=DATEADD(hour,-1,SYSUTCDATETIME()) WHERE TokenHash=@token;
DELETE @session;
INSERT @session EXEC dbo.usp_AuthGetSession @token;
IF EXISTS(SELECT 1 FROM @session) THROW 51142,'Expired session accepted.',1;
DELETE @created;
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@hash,@token;
IF NOT EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'Expired session cleanup failed.',1;
-- Deactivation invalidates even if reactivated before expiry.
UPDATE dbo.PluckUsers SET IsActive=0 WHERE PlayerID=@id;
UPDATE dbo.PluckUsers SET IsActive=1 WHERE PlayerID=@id;
IF EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) THROW 51142,'Inactive session retained.',1;
DELETE @created;
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@hash,@token;
IF NOT EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'Session restart failed.',1;
UPDATE dbo.PluckUsers SET PasswordResetRequired=1 WHERE PlayerID=@id;
IF EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) THROW 51142,'Reset did not revoke session.',1;
DELETE @created;
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@hash,@token;
IF EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'Forced-reset account gained session.',1;
DECLARE @changed table(Changed bit);
INSERT @changed EXEC dbo.usp_AuthChangePassword @id,@hash,@newhash;
IF NOT EXISTS(SELECT 1 FROM @changed WHERE Changed=1) THROW 51142,'Password change failed.',1;
DELETE @created;
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@hash,@token;
IF EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'Old credential accepted.',1;
DELETE @created;
INSERT @created EXEC dbo.usp_AuthCreateSession @id,@newhash,@token;
IF NOT EXISTS(SELECT 1 FROM @created WHERE Created=1) THROW 51142,'New credential failed.',1;
EXEC dbo.usp_AuthRevokeSession @token;
IF EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) THROW 51142,'Logout failed.',1;
ROLLBACK TRANSACTION Task14Fixture;
-- Verify every preexisting user and title/history row exactly, plus unchanged definitions.
IF EXISTS(SELECT * FROM dbo.PluckUsers EXCEPT SELECT * FROM #UsersBefore)
 OR EXISTS(SELECT * FROM #UsersBefore EXCEPT SELECT * FROM dbo.PluckUsers)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitles EXCEPT SELECT * FROM #TitlesBefore)
 OR EXISTS(SELECT * FROM #TitlesBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitles)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitleHistory EXCEPT SELECT * FROM #TitleHistoryBefore)
 OR EXISTS(SELECT * FROM #TitleHistoryBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitleHistory)
 OR EXISTS(SELECT * FROM dbo.PluckAuthSessions)
 OR EXISTS(SELECT object_id,name,type FROM #ObjectsBefore EXCEPT SELECT object_id,name,type FROM sys.objects)
 OR EXISTS(SELECT object_id,name,type,modify_date FROM #ObjectsBefore WHERE name<>'PluckUsers' EXCEPT SELECT object_id,name,type,modify_date FROM sys.objects)
 OR EXISTS(SELECT * FROM #UserColumnsBefore EXCEPT SELECT column_id,name,system_type_id,user_type_id,max_length,precision,scale,is_nullable,is_identity,is_computed,collation_name,default_object_id FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PluckUsers'))
 OR EXISTS(SELECT * FROM #UserIndexesBefore EXCEPT SELECT index_id,name,type,is_unique,is_primary_key,is_unique_constraint,is_disabled,has_filter,filter_definition FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.PluckUsers'))
 OR EXISTS(SELECT * FROM #UserConstraintsBefore EXCEPT SELECT object_id,name,type,modify_date FROM sys.objects WHERE parent_object_id=OBJECT_ID('dbo.PluckUsers') AND type IN ('C','D','F','PK','UQ'))
 OR EXISTS(SELECT object_id,DefinitionHash FROM #ModulesBefore EXCEPT SELECT object_id,HASHBYTES('SHA2_256',definition) FROM sys.sql_modules)
 THROW 51142,'Baseline verification failed.',1;
SELECT 'PASS: registration, session creation, expiry, deactivation, forced reset, password change, logout, rollback, baseline' AS Verification;
IF '$(Apply)'='1'
BEGIN
 COMMIT TRANSACTION;
 SELECT 'TASK14_SCHEMA_COMMITTED' AS Status;
END
ELSE
BEGIN
 ROLLBACK TRANSACTION;
 SELECT 'TASK14_SCHEMA_PREVIEW_PASSED' AS Status;
END;
GO
