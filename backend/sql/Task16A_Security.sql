-- Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 0 -> 281. Gameplay engines and CSS unchanged.
-- Task 16A | 2026-12-29 ET | Additive account security, UTC, no existing object replaced.
-- SQLCMD Apply=0 preview; Apply=1 commit after isolated fixture checks.
:ON ERROR EXIT
USE PluckGame;
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF '$(Apply)' NOT IN ('0','1') OR IS_SRVROLEMEMBER('sysadmin')<>1 OR @@TRANCOUNT<>0 THROW 51610,'Invalid migration context.',1;
IF OBJECT_ID('dbo.PluckLoginGuard') IS NOT NULL OR OBJECT_ID('dbo.PluckSecurityHistory') IS NOT NULL OR OBJECT_ID('dbo.PluckEmailProof') IS NOT NULL OR OBJECT_ID('dbo.PluckRecoveryTokens') IS NOT NULL OR OBJECT_ID('dbo.PluckPendingRegistration') IS NOT NULL THROW 51610,'Security objects already exist; do not overwrite.',1;
IF OBJECT_ID('dbo.usp_SyncPluckMatch') IS NULL OR OBJECT_ID('dbo.usp_AuthChangePassword') IS NULL THROW 51610,'Task 16 prerequisite missing.',1;
BEGIN TRANSACTION;
SELECT * INTO #UsersBefore FROM dbo.PluckUsers WITH (TABLOCKX,HOLDLOCK);
SELECT * INTO #TitlesBefore FROM dbo.PlayerEliteTitles WITH (TABLOCKX,HOLDLOCK);
SELECT * INTO #HistoryBefore FROM dbo.PlayerEliteTitleHistory WITH (TABLOCKX,HOLDLOCK);
SELECT object_id,HASHBYTES('SHA2_256',definition) AS DefinitionHash INTO #ModulesBefore FROM sys.sql_modules;
CREATE TABLE dbo.PluckLoginGuard(
 PlayerID int NOT NULL PRIMARY KEY REFERENCES dbo.PluckUsers(PlayerID),
 Failures tinyint NOT NULL CHECK(Failures BETWEEN 0 AND 5),
 LockedUntilUtc datetime2(3) NULL
);
CREATE TABLE dbo.PluckSecurityHistory(
 SecurityEventID bigint IDENTITY PRIMARY KEY,
 PlayerID int NOT NULL REFERENCES dbo.PluckUsers(PlayerID),
 EventType varchar(24) NOT NULL CHECK(EventType IN ('LoginFailed','LoginLocked','LoginSucceeded','PasswordChanged','PasswordReset','EmailVerified')),
 OccurredAtUtc datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_PluckSecurityHistory_Player ON dbo.PluckSecurityHistory(PlayerID,OccurredAtUtc);
CREATE TABLE dbo.PluckEmailProof(
 PlayerID int NOT NULL PRIMARY KEY REFERENCES dbo.PluckUsers(PlayerID),
 Email varchar(120) NOT NULL,
 VerifiedAtUtc datetime2(3) NOT NULL
);
CREATE TABLE dbo.PluckPendingRegistration(
 TokenHash binary(32) NOT NULL PRIMARY KEY,
 Username varchar(40) NOT NULL,
 Email varchar(120) NOT NULL UNIQUE,
 FirstName varchar(50) NOT NULL,
 LastName varchar(50) NOT NULL,
 BirthDate date NOT NULL,
 ZipCode varchar(10) NOT NULL,
 IssuedAtUtc datetime2(3) NOT NULL,
 ExpiresAtUtc datetime2(3) NOT NULL
);
CREATE TABLE dbo.PluckRecoveryTokens(
 TokenHash binary(32) NOT NULL PRIMARY KEY,
 PlayerID int NOT NULL REFERENCES dbo.PluckUsers(PlayerID),
 Purpose varchar(8) NOT NULL CHECK(Purpose IN ('verify','reset')),
 Email varchar(120) NOT NULL,
 CredentialHash binary(32) NOT NULL,
 IssuedAtUtc datetime2(3) NOT NULL,
 ExpiresAtUtc datetime2(3) NOT NULL,
 CONSTRAINT UQ_PluckRecoveryTokens_PlayerPurpose UNIQUE(PlayerID,Purpose)
);
GO
-- Account row lock serializes all login and change-password attempts, including concurrent browsers.
CREATE PROCEDURE dbo.usp_AuthAttempt16A
 @PlayerID int,@PasswordHash varchar(255),@Verified bit,@TokenHash binary(32),@NewPasswordHash varchar(255)=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END,@now datetime2(3)=SYSUTCDATETIME(),@fail tinyint=0,@locked datetime2(3),@reset bit,@result int=0;
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  SELECT @reset=PasswordResetRequired FROM dbo.PluckUsers WITH(UPDLOCK,HOLDLOCK)
  WHERE PlayerID=@PlayerID AND IsActive=1 AND HASHBYTES('SHA2_256',PasswordHash)=HASHBYTES('SHA2_256',@PasswordHash);
  IF @reset IS NOT NULL
  BEGIN
   SET @now=SYSUTCDATETIME();
   SELECT @fail=Failures,@locked=LockedUntilUtc FROM dbo.PluckLoginGuard WITH(UPDLOCK,HOLDLOCK) WHERE PlayerID=@PlayerID;
   IF @locked IS NULL OR @locked<=@now
   BEGIN
    IF @locked IS NOT NULL SET @fail=0;
    IF @Verified=0
    BEGIN
     SET @fail=@fail+1;
     SET @locked=CASE WHEN @fail>=5 THEN DATEADD(minute,5,@now) ELSE NULL END;
     UPDATE dbo.PluckLoginGuard SET Failures=@fail,LockedUntilUtc=@locked WHERE PlayerID=@PlayerID;
     IF @@ROWCOUNT=0 INSERT dbo.PluckLoginGuard VALUES(@PlayerID,@fail,@locked);
     INSERT dbo.PluckSecurityHistory(PlayerID,EventType) VALUES(@PlayerID,'LoginFailed');
     IF @fail=5 INSERT dbo.PluckSecurityHistory(PlayerID,EventType) VALUES(@PlayerID,'LoginLocked');
    END
    ELSE IF @NewPasswordHash IS NULL AND @reset=1 SET @result=2;
    ELSE
    BEGIN
     DECLARE @ok table(Created bit);
     IF @NewPasswordHash IS NULL
      INSERT @ok EXEC dbo.usp_AuthCreateSession @PlayerID,@PasswordHash,@TokenHash;
     ELSE
      INSERT @ok EXEC dbo.usp_AuthChangePassword @PlayerID,@PasswordHash,@NewPasswordHash;
     IF EXISTS(SELECT 1 FROM @ok WHERE Created=1)
     BEGIN
      DELETE dbo.PluckLoginGuard WHERE PlayerID=@PlayerID;
      IF @NewPasswordHash IS NOT NULL DELETE dbo.PluckRecoveryTokens WHERE PlayerID=@PlayerID;
      INSERT dbo.PluckSecurityHistory(PlayerID,EventType) VALUES(@PlayerID,CASE WHEN @NewPasswordHash IS NULL THEN 'LoginSucceeded' ELSE 'PasswordChanged' END);
      SET @result=1;
     END;
    END;
   END;
  END;
  IF @own=1 COMMIT TRANSACTION;
  SELECT @result;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
-- Issue only to the stored address; reset requires prior proof. Never return raw tokens from SQL.
CREATE PROCEDURE dbo.usp_RecoveryIssue16A
 @PlayerID int=NULL,@Username varchar(40)=NULL,@Purpose varchar(8),@TokenHash binary(32)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END,@now datetime2(3)=SYSUTCDATETIME(),@email varchar(120),@credential binary(32),@id int;
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  SELECT @id=PlayerID,@email=Email,@credential=HASHBYTES('SHA2_256',PasswordHash)
   FROM dbo.PluckUsers WITH(UPDLOCK,HOLDLOCK)
   WHERE IsActive=1 AND ((@Purpose='verify' AND PlayerID=@PlayerID) OR (@Purpose='reset' AND Username=@Username));
  IF @id IS NOT NULL AND @email IS NOT NULL AND
   (@Purpose='verify' OR EXISTS(SELECT 1 FROM dbo.PluckEmailProof WHERE PlayerID=@id AND Email=@email))
   AND NOT EXISTS(SELECT 1 FROM dbo.PluckRecoveryTokens WHERE PlayerID=@id AND Purpose=@Purpose AND IssuedAtUtc>DATEADD(minute,-1,@now))
  BEGIN
   DELETE dbo.PluckRecoveryTokens WHERE PlayerID=@id AND Purpose=@Purpose;
   INSERT dbo.PluckRecoveryTokens VALUES(@TokenHash,@id,@Purpose,@email,@credential,@now,DATEADD(minute,15,@now));
  END
  ELSE SET @email=NULL;
  IF @own=1 COMMIT TRANSACTION;
  SELECT @email;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
CREATE PROCEDURE dbo.usp_RecoveryRedeem16A
 @TokenHash binary(32),@Purpose varchar(8),@NewPasswordHash varchar(255)=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END,@now datetime2(3)=SYSUTCDATETIME(),@id int,@email varchar(120),@credential binary(32),@result bit=0;
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  SELECT @id=PlayerID FROM dbo.PluckRecoveryTokens WHERE TokenHash=@TokenHash AND Purpose=@Purpose;
  -- Keep the same lock ordering as issuance and login: user, then recovery row.
  SELECT @email=Email,@credential=HASHBYTES('SHA2_256',PasswordHash) FROM dbo.PluckUsers WITH(UPDLOCK,HOLDLOCK) WHERE PlayerID=@id AND IsActive=1;
  IF @email IS NOT NULL AND EXISTS(SELECT 1 FROM dbo.PluckRecoveryTokens WITH(UPDLOCK,HOLDLOCK)
     WHERE TokenHash=@TokenHash AND PlayerID=@id AND Purpose=@Purpose AND ExpiresAtUtc>@now AND Email=@email AND CredentialHash=@credential)
  BEGIN
   IF @Purpose='verify'
   BEGIN
    UPDATE dbo.PluckEmailProof SET Email=@email,VerifiedAtUtc=@now WHERE PlayerID=@id;
    IF @@ROWCOUNT=0 INSERT dbo.PluckEmailProof VALUES(@id,@email,@now);
    DELETE dbo.PluckRecoveryTokens WHERE TokenHash=@TokenHash;
    INSERT dbo.PluckSecurityHistory(PlayerID,EventType) VALUES(@id,'EmailVerified');
    SET @result=1;
   END
   ELSE IF @Purpose='reset' AND @NewPasswordHash LIKE 'pbkdf2-sha256$600000$%' AND EXISTS(SELECT 1 FROM dbo.PluckEmailProof WHERE PlayerID=@id AND Email=@email)
   BEGIN
    UPDATE dbo.PluckUsers SET PasswordHash=@NewPasswordHash,PasswordResetRequired=0 WHERE PlayerID=@id;
    DELETE dbo.PluckAuthSessions WHERE PlayerID=@id;
    DELETE dbo.PluckLoginGuard WHERE PlayerID=@id;
    DELETE dbo.PluckRecoveryTokens WHERE PlayerID=@id;
    INSERT dbo.PluckSecurityHistory(PlayerID,EventType) VALUES(@id,'PasswordReset');
    SET @result=1;
   END;
  END;
  IF @own=1 COMMIT TRANSACTION;
  SELECT @result;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
-- No PluckUsers row or credential exists before the email holder confirms.
CREATE PROCEDURE dbo.usp_RegistrationRequest16A
 @Username varchar(40),@Email varchar(120),@FirstName varchar(50),@LastName varchar(50),@BirthDate date,@ZipCode varchar(10),@TokenHash binary(32)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END,@now datetime2(3)=SYSUTCDATETIME(),@send varchar(120)=NULL;
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  IF NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE Username=@Username OR Email=@Email)
   AND NOT EXISTS(SELECT 1 FROM dbo.PluckPendingRegistration WITH(UPDLOCK,HOLDLOCK) WHERE Email=@Email AND IssuedAtUtc>DATEADD(minute,-1,@now))
  BEGIN
   DELETE dbo.PluckPendingRegistration WHERE Email=@Email OR ExpiresAtUtc<=@now;
   INSERT dbo.PluckPendingRegistration VALUES(@TokenHash,@Username,@Email,@FirstName,@LastName,@BirthDate,@ZipCode,@now,DATEADD(minute,15,@now));
   SET @send=@Email;
  END;
  IF @own=1 COMMIT TRANSACTION;
  SELECT @send;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
CREATE PROCEDURE dbo.usp_RegistrationConfirm16A @TokenHash binary(32),@PasswordHash varchar(255)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END,@u varchar(40),@email varchar(120),@first varchar(50),@last varchar(50),@birth date,@zip varchar(10);
 DECLARE @reg table(PlayerID int,Username varchar(40),Email varchar(120),FirstName varchar(50),LastName varchar(50),BirthDate varchar(10),ZipCode varchar(10),DateCreated varchar(10));
 BEGIN TRY
  IF @own=1 BEGIN TRANSACTION;
  SELECT @u=Username,@email=Email,@first=FirstName,@last=LastName,@birth=BirthDate,@zip=ZipCode
  FROM dbo.PluckPendingRegistration WITH(UPDLOCK,HOLDLOCK) WHERE TokenHash=@TokenHash AND ExpiresAtUtc>SYSUTCDATETIME();
  IF @u IS NOT NULL AND @PasswordHash LIKE 'pbkdf2-sha256$600000$%' AND NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE Username=@u OR Email=@email)
  BEGIN
   INSERT @reg EXEC dbo.usp_RegisterUser @u,@PasswordHash,@email,@first,@last,@birth,@zip,0;
   INSERT dbo.PluckEmailProof SELECT PlayerID,@email,SYSUTCDATETIME() FROM @reg;
   INSERT dbo.PluckSecurityHistory(PlayerID,EventType) SELECT PlayerID,'EmailVerified' FROM @reg;
   DELETE dbo.PluckPendingRegistration WHERE TokenHash=@TokenHash;
  END;
  IF @own=1 COMMIT TRANSACTION;
  SELECT PlayerID,Username FROM @reg;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH
END;
GO
DECLARE @service sysname=CONVERT(sysname,SERVERPROPERTY('MachineName'))+N'\PluckApiService';
IF USER_ID(@service) IS NULL THROW 51610,'Restricted service missing.',1;
DECLARE @grant nvarchar(max)=N'GRANT EXECUTE ON dbo.usp_AuthAttempt16A TO '+QUOTENAME(@service)+N'; GRANT EXECUTE ON dbo.usp_RecoveryIssue16A TO '+QUOTENAME(@service)+N'; GRANT EXECUTE ON dbo.usp_RecoveryRedeem16A TO '+QUOTENAME(@service)+N'; GRANT EXECUTE ON dbo.usp_RegistrationRequest16A TO '+QUOTENAME(@service)+N'; GRANT EXECUTE ON dbo.usp_RegistrationConfirm16A TO '+QUOTENAME(@service)+N';';
EXEC sys.sp_executesql @grant;
-- Confirm row preservation, prior module definitions, and SQL-only fixture semantics.
SAVE TRANSACTION Fixture16A;
DECLARE @u varchar(40)='T16A_'+REPLACE(CONVERT(varchar(36),NEWID()),'-',''),@mail varchar(120),@h varchar(255)='pbkdf2-sha256$600000$TEST_OLD',@new varchar(255)='pbkdf2-sha256$600000$TEST_NEW',@id int;
SET @mail=@u+'@example.invalid';
-- Do not nest INSERT EXEC: the login guard calls the prior session procedure internally.
EXEC dbo.usp_RegisterUser @u,@h,@mail,'Test','Fixture','19900101','00000',0;
SELECT @id=PlayerID FROM dbo.PluckUsers WHERE Username=@u;
DECLARE @token binary(32)=HASHBYTES('SHA2_256','fixture session'),@proof binary(32)=HASHBYTES('SHA2_256','fixture proof'),@reset binary(32)=HASHBYTES('SHA2_256','fixture reset');
DECLARE @i int=0;
WHILE @i<5 BEGIN EXEC dbo.usp_AuthAttempt16A @id,@h,0,@token; SET @i=@i+1; END;
IF NOT EXISTS(SELECT 1 FROM dbo.PluckLoginGuard WHERE PlayerID=@id AND Failures=5 AND DATEDIFF(second,SYSUTCDATETIME(),LockedUntilUtc) BETWEEN 295 AND 300) THROW 51611,'Fifth failure did not lock.',1;
EXEC dbo.usp_AuthAttempt16A @id,@h,1,@token;
IF EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) THROW 51611,'Locked login accepted.',1;
UPDATE dbo.PluckLoginGuard SET LockedUntilUtc=DATEADD(second,-1,SYSUTCDATETIME()) WHERE PlayerID=@id;
EXEC dbo.usp_AuthAttempt16A @id,@h,1,@token;
IF NOT EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) OR EXISTS(SELECT 1 FROM dbo.PluckLoginGuard WHERE PlayerID=@id) THROW 51611,'Expiry or counter reset failed.',1;
EXEC dbo.usp_RecoveryIssue16A NULL,@u,'reset',@reset;
IF EXISTS(SELECT 1 FROM dbo.PluckRecoveryTokens WHERE PlayerID=@id) THROW 51611,'Unverified recovery accepted.',1;
EXEC dbo.usp_RecoveryIssue16A @id,NULL,'verify',@proof;
EXEC dbo.usp_RecoveryRedeem16A @proof,'verify';
IF NOT EXISTS(SELECT 1 FROM dbo.PluckEmailProof WHERE PlayerID=@id) THROW 51611,'Email proof failed.',1;
EXEC dbo.usp_RecoveryIssue16A NULL,@u,'reset',@reset;
EXEC dbo.usp_RecoveryRedeem16A @reset,'reset',@new;
IF EXISTS(SELECT 1 FROM dbo.PluckAuthSessions WHERE PlayerID=@id) OR EXISTS(SELECT 1 FROM dbo.PluckRecoveryTokens WHERE PlayerID=@id) OR NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE PlayerID=@id AND PasswordHash=@new) THROW 51611,'Reset failed.',1;
EXEC dbo.usp_RecoveryRedeem16A @reset,'reset',@h;
IF NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE PlayerID=@id AND PasswordHash=@new) THROW 51611,'Consumed reset token reused.',1;
DECLARE @pendingUser varchar(40)='T16V_'+REPLACE(CONVERT(varchar(36),NEWID()),'-',''),@pendingEmail varchar(120),@pendingToken binary(32)=HASHBYTES('SHA2_256','fixture signup');
SET @pendingEmail=@pendingUser+'@example.invalid';
EXEC dbo.usp_RegistrationRequest16A @pendingUser,@pendingEmail,'Test','Pending','19900101','00000',@pendingToken;
IF EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE Username=@pendingUser) THROW 51611,'Unverified player record created.',1;
EXEC dbo.usp_RegistrationConfirm16A @pendingToken,@new;
IF NOT EXISTS(SELECT 1 FROM dbo.PluckUsers u JOIN dbo.PluckEmailProof p ON u.PlayerID=p.PlayerID WHERE u.Username=@pendingUser AND p.Email=@pendingEmail) THROW 51611,'Verified account creation failed.',1;
IF EXISTS(SELECT 1 FROM dbo.PluckPendingRegistration WHERE TokenHash=@pendingToken) THROW 51611,'Registration token not consumed.',1;
EXEC dbo.usp_RegistrationConfirm16A @pendingToken,@h;
IF EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE Username=@pendingUser AND PasswordHash=@h) THROW 51611,'Registration replay changed account.',1;
ROLLBACK TRANSACTION Fixture16A;
IF EXISTS(SELECT * FROM dbo.PluckUsers EXCEPT SELECT * FROM #UsersBefore)
 OR EXISTS(SELECT * FROM #UsersBefore EXCEPT SELECT * FROM dbo.PluckUsers)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitles EXCEPT SELECT * FROM #TitlesBefore)
 OR EXISTS(SELECT * FROM #TitlesBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitles)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitleHistory EXCEPT SELECT * FROM #HistoryBefore)
 OR EXISTS(SELECT * FROM #HistoryBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitleHistory)
 OR EXISTS(SELECT * FROM dbo.PluckLoginGuard) OR EXISTS(SELECT * FROM dbo.PluckSecurityHistory) OR EXISTS(SELECT * FROM dbo.PluckEmailProof) OR EXISTS(SELECT * FROM dbo.PluckRecoveryTokens) OR EXISTS(SELECT * FROM dbo.PluckPendingRegistration)
 OR EXISTS(SELECT * FROM #ModulesBefore EXCEPT SELECT object_id,HASHBYTES('SHA2_256',definition) FROM sys.sql_modules)
 THROW 51611,'Existing database baseline changed.',1;
IF '$(Apply)'='1' BEGIN COMMIT TRANSACTION; SELECT 'TASK16A_SCHEMA_COMMITTED'; END
ELSE BEGIN ROLLBACK TRANSACTION; SELECT 'TASK16A_SCHEMA_PREVIEW_PASSED'; END;
GO
