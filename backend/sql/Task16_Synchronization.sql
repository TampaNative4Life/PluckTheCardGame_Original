-- Task 16 | 2026-12-29 EST | Add authenticated revision staging and receipts.
-- Only new objects/grants. Existing v1/v2 importers and data are preserved.
-- SQLCMD -v Apply16=0 previews and rolls back; Apply16=1 commits schema.
:ON ERROR EXIT
USE PluckGame;
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
IF '$(Apply16)' NOT IN ('0','1') THROW 51600,'Specify Apply16=0 or 1.',1;
IF IS_SRVROLEMEMBER('sysadmin')<>1 OR @@TRANCOUNT<>0 THROW 51600,'Administrator and clean transaction required.',1;
BEGIN TRANSACTION;
IF OBJECT_ID('dbo.PluckSyncGames') IS NOT NULL OR OBJECT_ID('dbo.PluckSyncReceipts') IS NOT NULL
 OR OBJECT_ID('dbo.usp_SyncPluckMatch') IS NOT NULL THROW 51600,'Sync objects already exist.',1;
IF OBJECT_ID('dbo.usp_ImportPluckMatchJsonV2','P') IS NULL OR OBJECT_ID('dbo.PluckAuthSessions','U') IS NULL
 THROW 51600,'Task 14/15 prerequisites missing.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.PlayerEliteTitles WHERE PlayerID=202 AND IsFounderSeat=1 AND IsActive=1
 AND ProtectedUntilDate=DATETIME2FROMPARTS(2036,4,11,11,14,51,0,0)) THROW 51600,'Founder baseline mismatch.',1;
SELECT object_id,name,type,modify_date INTO #ObjectsBefore FROM sys.objects WHERE is_ms_shipped=0 AND type IN ('U','V','P','TR');
-- Foreign keys on new tables update referenced tables' modify_date;
-- verify existing columns, indexes and constraints instead of that timestamp.
SELECT object_id,column_id,name,system_type_id,user_type_id,max_length,precision,scale,is_nullable,is_identity,is_computed,collation_name,default_object_id
 INTO #ColumnsBefore FROM sys.columns WHERE object_id IN(SELECT object_id FROM #ObjectsBefore);
SELECT object_id,index_id,name,type,is_unique,is_primary_key,is_unique_constraint,is_disabled,has_filter,filter_definition
 INTO #IndexesBefore FROM sys.indexes WHERE object_id IN(SELECT object_id FROM #ObjectsBefore);
SELECT object_id,parent_object_id,name,type,modify_date INTO #ConstraintsBefore FROM sys.objects
 WHERE parent_object_id IN(SELECT object_id FROM #ObjectsBefore) AND type IN('C','D','F','PK','UQ');
SELECT object_id,HASHBYTES('SHA2_256',definition) DefinitionHash INTO #ModulesBefore
 FROM sys.sql_modules WHERE object_id IN(SELECT object_id FROM #ObjectsBefore);
SELECT object_id,SUM(rows) Records INTO #RowsBefore FROM sys.partitions
 WHERE object_id IN(SELECT object_id FROM #ObjectsBefore WHERE type='U') AND index_id IN(0,1) GROUP BY object_id;
CREATE TABLE dbo.PluckSyncGames(
 GameType varchar(8) COLLATE Latin1_General_100_BIN2 NOT NULL,
 ClientGameID nvarchar(200) COLLATE Latin1_General_100_BIN2 NOT NULL,
 PlayerID int NOT NULL REFERENCES dbo.PluckUsers(PlayerID),
 LatestRevision int NOT NULL CHECK(LatestRevision>0),
 LatestHash binary(32) NOT NULL,
 LatestPayload nvarchar(max) NOT NULL CHECK(ISJSON(LatestPayload)=1),
 GameStatus varchar(12) COLLATE Latin1_General_100_BIN2 NOT NULL CHECK(GameStatus IN('in_progress','completed','abandoned')),
 MatchID bigint NULL REFERENCES dbo.PluckMatches(MatchID),
 UpdatedAtUtc datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
 CONSTRAINT PK_PlSyncGames PRIMARY KEY(GameType,ClientGameID),
 CONSTRAINT CK_PlSyncGames_Match CHECK((GameStatus='in_progress' AND MatchID IS NULL) OR (GameStatus<>'in_progress' AND MatchID IS NOT NULL))
);
CREATE INDEX IX_PlSyncGames_Player ON dbo.PluckSyncGames(PlayerID,UpdatedAtUtc);
CREATE UNIQUE INDEX UX_PlSyncGames_Match ON dbo.PluckSyncGames(MatchID) WHERE MatchID IS NOT NULL;
CREATE TABLE dbo.PluckSyncReceipts(
 GameType varchar(8) COLLATE Latin1_General_100_BIN2 NOT NULL,
 ClientGameID nvarchar(200) COLLATE Latin1_General_100_BIN2 NOT NULL,
 Revision int NOT NULL CHECK(Revision>0),
 PayloadHash binary(32) NOT NULL,
 AcceptedAtUtc datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
 CONSTRAINT PK_PlSyncReceipts PRIMARY KEY(GameType,ClientGameID,Revision),
 CONSTRAINT FK_PlSyncReceipts_Game FOREIGN KEY(GameType,ClientGameID) REFERENCES dbo.PluckSyncGames(GameType,ClientGameID)
);
GO
CREATE PROCEDURE dbo.usp_SyncPluckMatch
 @TokenHash binary(32), @ExpectedPlayerID int, @Revision int, @Payload nvarchar(max),
 @MatchID bigint OUTPUT, @SyncStatus varchar(20) OUTPUT
AS
BEGIN
 SET NOCOUNT ON;
 SET ANSI_NULLS ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON; SET ARITHABORT ON;
 SET CONCAT_NULL_YIELDS_NULL ON; SET NUMERIC_ROUNDABORT OFF;
 SET XACT_ABORT OFF;
 SET @MatchID=NULL; SET @SyncStatus=NULL;
 DECLARE @own bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END, @saved bit=0;
 DECLARE @player int,@owner int,@previous int,@old nvarchar(max),@oldStatus varchar(12),@receipt binary(32),
         @digest binary(32),@game nvarchar(200),@kind varchar(8),@status varchar(12),@import varchar(20),@existing bigint;
 BEGIN TRY
  IF @Revision IS NULL OR @Revision<=0 OR @ExpectedPlayerID IS NULL OR @ExpectedPlayerID<=0 OR @Payload IS NULL
   OR DATALENGTH(@Payload)>20000000 OR ISJSON(@Payload)<>1 OR ISNULL(JSON_VALUE(@Payload,'$.SchemaVersion'),'')<>'2'
   OR JSON_VALUE(@Payload,'$.GameType') COLLATE Latin1_General_100_BIN2 NOT IN('arena','practice')
   OR JSON_VALUE(@Payload,'$.GameStatus') COLLATE Latin1_General_100_BIN2 NOT IN('in_progress','completed','abandoned')
   OR JSON_VALUE(@Payload,'$.GameID') IS NULL OR LEN(JSON_VALUE(@Payload,'$.GameID')) NOT BETWEEN 1 AND 200
   THROW 51012,'Invalid synchronization journal.',1;
  SELECT @game=JSON_VALUE(@Payload,'$.GameID'),@kind=JSON_VALUE(@Payload,'$.GameType'),@status=JSON_VALUE(@Payload,'$.GameStatus'),
         @digest=HASHBYTES('SHA2_256',@Payload);
  IF @game IS NULL OR @kind IS NULL OR @status IS NULL THROW 51012,'Missing sync identity.',1;
  IF @own=1 BEGIN TRANSACTION;
  ELSE BEGIN SAVE TRANSACTION PluckSync16; SET @saved=1; END;
  -- The expected player is a client-side account-switch guard only.
  -- Ownership is resolved from the current valid SQL session atomically.
  SELECT @player=u.PlayerID FROM dbo.PluckAuthSessions s WITH(UPDLOCK,HOLDLOCK)
    JOIN dbo.PluckUsers u WITH(UPDLOCK,HOLDLOCK) ON u.PlayerID=s.PlayerID
    WHERE s.TokenHash=@TokenHash AND s.ExpiresAtUtc>SYSUTCDATETIME() AND u.IsActive=1 AND u.PasswordResetRequired=0
    AND s.CredentialHash=HASHBYTES('SHA2_256',u.PasswordHash);
  IF @player IS NULL OR @player<>@ExpectedPlayerID THROW 51601,'Authentication required.',1;
  SELECT @owner=PlayerID,@previous=LatestRevision,@old=LatestPayload,@oldStatus=GameStatus,@MatchID=MatchID
   FROM dbo.PluckSyncGames WITH(UPDLOCK,HOLDLOCK) WHERE GameType=@kind AND ClientGameID=@game;
  IF @owner IS NOT NULL AND @owner<>@player THROW 51602,'Sync ownership conflict.',1;
  SELECT @receipt=PayloadHash FROM dbo.PluckSyncReceipts WHERE GameType=@kind AND ClientGameID=@game AND Revision=@Revision;
  IF @receipt IS NOT NULL
  BEGIN
   IF @receipt<>@digest THROW 51602,'Conflicting revision.',1;
   SET @SyncStatus='DUPLICATE';
   IF @own=1 COMMIT TRANSACTION;
   RETURN;
  END;
  IF @previous IS NOT NULL AND (@Revision<=@previous OR @oldStatus<>'in_progress') THROW 51602,'Stale or finalized revision.',1;
  -- The operator import is immutable and not claimable by a player.
  SELECT @existing=MatchID FROM dbo.PluckMatches WITH(UPDLOCK,HOLDLOCK) WHERE GameType=@kind AND ClientGameID=@game;
  IF @existing IS NOT NULL THROW 51602,'Existing imported game cannot be claimed.',1;
  -- Use the exact existing v2 validator before retaining anything. For terminal
  -- results, normalize in the same transaction and attach YOU server-side.
  DECLARE @apply bit=CASE WHEN @status='in_progress' THEN 0 ELSE 1 END;
  EXEC dbo.usp_ImportPluckMatchJsonV2 @Payload,@apply,@MatchID OUTPUT,@import OUTPUT;
  IF (@apply=0 AND (@import<>'PREVIEW_OK' OR @MatchID IS NOT NULL))
     OR (@apply=1 AND (@import<>'IMPORTED' OR @MatchID IS NULL)) THROW 51602,'Unexpected import status.',1;
  IF @old IS NOT NULL
  BEGIN
   -- Completed hands and resolved events are immutable. The open hand can
   -- acquire more legal events; an unresolved play was never archived.
   IF EXISTS(SELECT 1 FROM (VALUES('GameMode'),('GameThreshold'),('AIDifficulty'),('InitialDealer'),('StartDateTime'),('PriorCompletedHands')) d(k)
     WHERE ISNULL(JSON_VALUE(@old,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2<>ISNULL(JSON_VALUE(@Payload,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2)
    OR ISNULL(JSON_QUERY(@old,'$.InitialPick'),N'~') COLLATE Latin1_General_100_BIN2<>ISNULL(JSON_QUERY(@Payload,'$.InitialPick'),N'~') COLLATE Latin1_General_100_BIN2
    OR (JSON_VALUE(@old,'$.StatisticsCoverage')='partial' AND JSON_VALUE(@Payload,'$.StatisticsCoverage')<>'partial')
    OR TRY_CONVERT(bigint,JSON_VALUE(@Payload,'$.ActivePlayMs'))<TRY_CONVERT(bigint,JSON_VALUE(@old,'$.ActivePlayMs'))
    OR TRY_CONVERT(bigint,JSON_VALUE(@Payload,'$.TotalTricks'))<TRY_CONVERT(bigint,JSON_VALUE(@old,'$.TotalTricks'))
    OR TRY_CONVERT(int,JSON_VALUE(@Payload,'$.TotalHands'))<TRY_CONVERT(int,JSON_VALUE(@old,'$.TotalHands'))
    THROW 51602,'History cannot regress.',1;
   IF EXISTS(SELECT 1 FROM OPENJSON(@old,'$.Hands') a LEFT JOIN OPENJSON(@Payload,'$.Hands') b ON a.[key]=b.[key]
     WHERE b.[key] IS NULL OR a.value COLLATE Latin1_General_100_BIN2<>b.value COLLATE Latin1_General_100_BIN2)
    THROW 51602,'Completed hand changed.',1;
   DECLARE @oh nvarchar(max)=JSON_QUERY(@old,'$.CurrentHand'),@nh nvarchar(max);
   IF @oh IS NOT NULL
   BEGIN
    SELECT @nh=value FROM OPENJSON(@Payload,'$.Hands') WHERE JSON_VALUE(value,'$.HandNumber')=JSON_VALUE(@oh,'$.HandNumber');
    IF @nh IS NULL AND JSON_VALUE(@oh,'$.HandNumber')=JSON_VALUE(@Payload,'$.CurrentHand.HandNumber') SET @nh=JSON_QUERY(@Payload,'$.CurrentHand');
    IF @nh IS NULL THROW 51602,'Open hand removed.',1;
    IF EXISTS(SELECT 1 FROM (VALUES('Dealer'),('StartDateTime'),('StartActiveMs'),('PriorResolvedTricks')) d(k)
         WHERE ISNULL(JSON_VALUE(@oh,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2<>ISNULL(JSON_VALUE(@nh,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2)
       OR EXISTS(SELECT 1 FROM (VALUES('InitialHands'),('Quotas'),('PostPluckHands')) d(k) WHERE JSON_QUERY(@oh,'$.'+d.k) IS NOT NULL
         AND ISNULL(JSON_QUERY(@nh,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2<>JSON_QUERY(@oh,'$.'+d.k) COLLATE Latin1_General_100_BIN2)
       OR EXISTS(SELECT 1 FROM (VALUES('TrumpSuit'),('TrumpDecisionStartedActiveMs'),('TrumpDecisionEndedActiveMs'),('OpeningLeader')) d(k)
         WHERE JSON_VALUE(@oh,'$.'+d.k) IS NOT NULL AND ISNULL(JSON_VALUE(@nh,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2<>JSON_VALUE(@oh,'$.'+d.k) COLLATE Latin1_General_100_BIN2)
       OR EXISTS(SELECT 1 FROM OPENJSON(@oh,'$.Tricks') a LEFT JOIN OPENJSON(@nh,'$.Tricks') b ON a.[key]=b.[key]
         WHERE b.[key] IS NULL OR a.value COLLATE Latin1_General_100_BIN2<>b.value COLLATE Latin1_General_100_BIN2)
       OR EXISTS(SELECT 1 FROM OPENJSON(@oh,'$.Plucks') a LEFT JOIN OPENJSON(@nh,'$.Plucks') b ON a.[key]=b.[key]
         WHERE b.[key] IS NULL OR a.value COLLATE Latin1_General_100_BIN2<>b.value COLLATE Latin1_General_100_BIN2)
       THROW 51602,'Resolved hand events changed.',1;
   END;
   IF EXISTS(SELECT 1 FROM OPENJSON(@old,'$.Pauses') a LEFT JOIN OPENJSON(@Payload,'$.Pauses') b ON a.[key]=b.[key]
       WHERE b.[key] IS NULL OR EXISTS(SELECT 1 FROM (VALUES('Reason'),('At'),('ActiveMs'),('PausedBySeatID')) d(k)
        WHERE ISNULL(JSON_VALUE(a.value,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2<>ISNULL(JSON_VALUE(b.value,'$.'+d.k),N'~') COLLATE Latin1_General_100_BIN2)
       OR (JSON_VALUE(a.value,'$.ResumedAt') IS NOT NULL AND a.value COLLATE Latin1_General_100_BIN2<>b.value COLLATE Latin1_General_100_BIN2))
      THROW 51602,'Pause history changed.',1;
  END;
  IF @apply=1
  BEGIN
   UPDATE dbo.PluckMatchPlayers SET PlayerID=@player WHERE MatchID=@MatchID AND SeatID='YOU' AND PlayerType='human' AND PlayerID IS NULL;
   IF @@ROWCOUNT<>1 OR EXISTS(SELECT 1 FROM dbo.PluckMatches WHERE MatchID=@MatchID AND RankEligible<>0)
    THROW 51602,'Invalid synchronized account binding.',1;
  END;
  IF @owner IS NULL
   INSERT dbo.PluckSyncGames(GameType,ClientGameID,PlayerID,LatestRevision,LatestHash,LatestPayload,GameStatus,MatchID)
    VALUES(@kind,@game,@player,@Revision,@digest,@Payload,@status,@MatchID);
  ELSE
   UPDATE dbo.PluckSyncGames SET LatestRevision=@Revision,LatestHash=@digest,LatestPayload=@Payload,GameStatus=@status,MatchID=@MatchID,UpdatedAtUtc=SYSUTCDATETIME()
    WHERE GameType=@kind AND ClientGameID=@game;
  INSERT dbo.PluckSyncReceipts(GameType,ClientGameID,Revision,PayloadHash) VALUES(@kind,@game,@Revision,@digest);
  SET @SyncStatus='SYNCED';
  IF @own=1 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @own=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
  ELSE IF @saved=1 AND XACT_STATE()=1 ROLLBACK TRANSACTION PluckSync16;
  SET @MatchID=NULL; SET @SyncStatus=NULL;
  THROW;
 END CATCH;
END;
GO
DECLARE @service sysname=CONVERT(sysname,SERVERPROPERTY('MachineName'))+N'\PluckApiService';
IF USER_ID(@service) IS NULL THROW 51600,'Restricted service user missing.',1;
DECLARE @grant nvarchar(400)=N'GRANT EXECUTE ON dbo.usp_SyncPluckMatch TO '+QUOTENAME(@service);
EXEC sys.sp_executesql @grant;
IF EXISTS(SELECT object_id,name,type FROM #ObjectsBefore EXCEPT SELECT object_id,name,type FROM sys.objects)
 OR EXISTS(SELECT object_id,name,type,modify_date FROM #ObjectsBefore WHERE name NOT IN('PluckUsers','PluckMatches') EXCEPT SELECT object_id,name,type,modify_date FROM sys.objects)
 OR EXISTS(SELECT * FROM #ColumnsBefore EXCEPT SELECT object_id,column_id,name,system_type_id,user_type_id,max_length,precision,scale,is_nullable,is_identity,is_computed,collation_name,default_object_id FROM sys.columns)
 OR EXISTS(SELECT * FROM #IndexesBefore EXCEPT SELECT object_id,index_id,name,type,is_unique,is_primary_key,is_unique_constraint,is_disabled,has_filter,filter_definition FROM sys.indexes)
 OR EXISTS(SELECT * FROM #ConstraintsBefore EXCEPT SELECT object_id,parent_object_id,name,type,modify_date FROM sys.objects)
 OR EXISTS(SELECT object_id,DefinitionHash FROM #ModulesBefore EXCEPT SELECT object_id,HASHBYTES('SHA2_256',definition) FROM sys.sql_modules)
 OR EXISTS(SELECT object_id,Records FROM #RowsBefore EXCEPT SELECT object_id,SUM(rows) FROM sys.partitions WHERE index_id IN(0,1) GROUP BY object_id)
 THROW 51600,'Existing database object or row baseline changed.',1;
IF EXISTS(SELECT 1 FROM dbo.PluckSyncGames) OR EXISTS(SELECT 1 FROM dbo.PluckSyncReceipts) THROW 51600,'Unexpected synchronization rows.',1;
IF '$(Apply16)'='1' BEGIN COMMIT TRANSACTION; SELECT 'TASK16_SCHEMA_COMMITTED' AS Status; END
ELSE BEGIN ROLLBACK TRANSACTION; SELECT 'TASK16_SCHEMA_PREVIEW_PASSED' AS Status; END;
GO
