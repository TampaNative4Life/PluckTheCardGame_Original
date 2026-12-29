-- Task 15 | 2026-12-29 EST | Add individual player timing without altering existing objects or rows.
-- Only nullable new columns and new objects. Existing V1 importer remains unchanged.
USE [PluckGame];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF DB_NAME() <> N'PluckGame' THROW 51500,'Unexpected database.',1;
IF OBJECT_ID('dbo.usp_ImportPluckMatchJsonV2','P') IS NOT NULL THROW 51500,'Task 15 already installed; inspect state instead of overwriting.',1;
ALTER TABLE dbo.PluckMatches ADD TimingCoverage varchar(11) COLLATE Latin1_General_100_BIN2 NULL
    CONSTRAINT CK_PlMatches_TimingCoverage CHECK (TimingCoverage IN ('complete','partial','unavailable'));
ALTER TABLE dbo.PluckHands ADD TimingCoverage varchar(11) COLLATE Latin1_General_100_BIN2 NULL
    CONSTRAINT CK_PlHands_TimingCoverage CHECK (TimingCoverage IN ('complete','partial','unavailable')),
    TrumpDecisionStartedActiveMs bigint NULL, TrumpDecisionEndedActiveMs bigint NULL,
    TrumpDecisionMs AS (TrumpDecisionEndedActiveMs-TrumpDecisionStartedActiveMs);
GO
ALTER TABLE dbo.PluckHands ADD CONSTRAINT CK_PlHands_TrumpTiming CHECK
 ((TrumpDecisionStartedActiveMs IS NULL AND TrumpDecisionEndedActiveMs IS NULL) OR
  (TrumpDecisionStartedActiveMs IS NOT NULL AND TrumpDecisionEndedActiveMs IS NOT NULL AND
   TrumpDecisionStartedActiveMs>=0 AND TrumpDecisionEndedActiveMs>=TrumpDecisionStartedActiveMs));
ALTER TABLE dbo.PluckTrickPlays ADD LegalCardCount tinyint NULL
    CONSTRAINT CK_PlTrickPlays_LegalCount CHECK (LegalCardCount BETWEEN 1 AND 17);
GO
CREATE PROCEDURE dbo.usp_ImportPluckMatchJsonV2
    @Payload nvarchar(max),
    @Apply bit = 0,
    @MatchID bigint = NULL OUTPUT,
    @ImportStatus varchar(20) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET ANSI_NULLS ON;
    SET ANSI_PADDING ON;
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET NUMERIC_ROUNDABORT OFF;
    SET XACT_ABORT OFF;
    SET @MatchID=NULL;
    SET @ImportStatus=NULL;
    DECLARE @OwnTransaction bit=0, @Savepoint bit=0;
    BEGIN TRY
    IF @Apply IS NULL OR @Payload IS NULL OR DATALENGTH(@Payload)>20000000 OR ISJSON(@Payload)<>1 OR LEFT(LTRIM(@Payload),1)<>'{'
    BEGIN
        THROW 51012, 'Expected a journal v2 JSON object, maximum 10 MB characters.', 1;
    END;
    SELECT @Payload AS Doc INTO #RootJson;
    -- Validate shape, types, required properties, and lengths before conversion: M.
    -- Task 15: reject unknown and duplicate keys in #RootJson.
    IF EXISTS (SELECT 1 FROM #RootJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'SchemaVersion',N'EngineVersion',N'GameID',N'GameMode',N'GameType',N'GameStatus',N'GameThreshold',N'AIDifficulty',N'InitialDealer',N'InitialPick',N'StartDateTime',N'EndDateTime',N'StatisticsCoverage',N'PartialReason',N'Pauses',N'Hands',N'CurrentHand',N'RankEligible',N'PriorCompletedHands',N'PriorArenaTotals',N'ActivePlayMs',N'ActivePlaySeconds',N'ElapsedSeconds',N'PauseCount',N'TotalHands',N'CompletedHandTricks',N'TotalTricks',N'TiebreakerHands',N'WinningSeatID',N'WinningPlayerID',N'ThresholdReachedSeats',N'Players',N'TimingCoverage'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #RootJson AS j
        CROSS JOIN (VALUES
            (N'SchemaVersion',2,0,0),
            (N'EngineVersion',1,0,32),
            (N'GameID',1,0,200),
            (N'GameMode',1,0,16),
            (N'GameType',1,0,8),
            (N'GameStatus',1,0,12),
            (N'GameThreshold',2,1,0),
            (N'AIDifficulty',1,1,8),
            (N'InitialDealer',1,1,3),
            (N'InitialPick',5,1,0),
            (N'StartDateTime',1,1,0),
            (N'EndDateTime',1,1,0),
            (N'StatisticsCoverage',1,0,8),
            (N'PartialReason',1,1,400),
            (N'Pauses',4,0,0),
            (N'Hands',4,0,0),
            (N'CurrentHand',5,1,0),
            (N'RankEligible',3,0,0),
            (N'PriorCompletedHands',2,0,0),
            (N'PriorArenaTotals',4,1,0),
            (N'ActivePlayMs',2,0,0),
            (N'ActivePlaySeconds',2,0,0),
            (N'ElapsedSeconds',2,1,0),
            (N'PauseCount',2,1,0),
            (N'TotalHands',2,0,0),
            (N'CompletedHandTricks',2,0,0),
            (N'TotalTricks',2,0,0),
            (N'TiebreakerHands',2,1,0),
            (N'WinningSeatID',1,1,3),
            (N'WinningPlayerID',0,0,0),
            (N'ThresholdReachedSeats',4,0,0),
            (N'Players',4,0,0),
            (N'TimingCoverage',1,0,11)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid M JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #RootJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'SchemaVersion',N'GameThreshold',N'PriorCompletedHands',N'ActivePlayMs',N'PauseCount',N'TotalHands',N'CompletedHandTricks',N'TotalTricks',N'TiebreakerHands')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing M number.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #RootJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'StartDateTime',N'EndDateTime')
          AND a.[type]<>0 AND (DATALENGTH(a.[value])<>48 OR RIGHT(a.[value],1)<>'Z'
          OR TRY_CONVERT(datetimeoffset(3),a.[value],127) IS NULL))
    BEGIN
        THROW 51012, 'Invalid M UTC timestamp.', 1;
    END;
    SELECT v.[SchemaVersion] AS [SchemaVersion], v.[EngineVersion] COLLATE Latin1_General_100_BIN2 AS [EngineVersion], v.[GameID] COLLATE Latin1_General_100_BIN2 AS [ClientGameID], v.[GameMode] COLLATE Latin1_General_100_BIN2 AS [GameMode], v.[GameType] COLLATE Latin1_General_100_BIN2 AS [GameType], v.[GameStatus] COLLATE Latin1_General_100_BIN2 AS [GameStatus], v.[GameThreshold] AS [GameThreshold], v.[AIDifficulty] COLLATE Latin1_General_100_BIN2 AS [AIDifficulty], v.[InitialDealer] COLLATE Latin1_General_100_BIN2 AS [InitialDealerSeatID], v.[InitialPick] AS [InitialPick], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[StartDateTime],127)) AS [StartDateTime], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[EndDateTime],127)) AS [EndDateTime], v.[StatisticsCoverage] COLLATE Latin1_General_100_BIN2 AS [StatisticsCoverage], v.[PartialReason] COLLATE Latin1_General_100_BIN2 AS [PartialReason], v.[Pauses] AS [Pauses], v.[Hands] AS [Hands], v.[CurrentHand] AS [CurrentHand], v.[RankEligible] AS [RankEligible], v.[PriorCompletedHands] AS [PriorCompletedHands], v.[PriorArenaTotals] AS [PriorArenaTotals], v.[ActivePlayMs] AS [ActivePlayMs], v.[ActivePlaySeconds] AS [ActivePlaySeconds], v.[ElapsedSeconds] AS [ElapsedSeconds], v.[PauseCount] AS [PauseCount], v.[TotalHands] AS [TotalHands], v.[CompletedHandTricks] AS [CompletedHandTricks], v.[TotalTricks] AS [TotalTricks], v.[TiebreakerHands] AS [TiebreakerHands], v.[WinningSeatID] COLLATE Latin1_General_100_BIN2 AS [WinningSeatID], v.[WinningPlayerID] AS [WinningPlayerID], v.[ThresholdReachedSeats] AS [ThresholdReachedSeats], v.[Players] AS [Players], v.[TimingCoverage] COLLATE Latin1_General_100_BIN2 AS [TimingCoverage]
    INTO #M FROM #RootJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [SchemaVersion] int, [EngineVersion] nvarchar(32), [GameID] nvarchar(200), [GameMode] nvarchar(16), [GameType] nvarchar(8), [GameStatus] nvarchar(12), [GameThreshold] int, [AIDifficulty] nvarchar(8), [InitialDealer] nvarchar(3), [InitialPick] nvarchar(max) AS JSON, [StartDateTime] nvarchar(40), [EndDateTime] nvarchar(40), [StatisticsCoverage] nvarchar(8), [PartialReason] nvarchar(400), [Pauses] nvarchar(max) AS JSON, [Hands] nvarchar(max) AS JSON, [CurrentHand] nvarchar(max) AS JSON, [RankEligible] bit, [PriorCompletedHands] int, [PriorArenaTotals] nvarchar(max) AS JSON, [ActivePlayMs] bigint, [ActivePlaySeconds] decimal(19,3), [ElapsedSeconds] decimal(19,3), [PauseCount] int, [TotalHands] int, [CompletedHandTricks] bigint, [TotalTricks] bigint, [TiebreakerHands] int, [WinningSeatID] nvarchar(3), [WinningPlayerID] nvarchar(max), [ThresholdReachedSeats] nvarchar(max) AS JSON, [Players] nvarchar(max) AS JSON, [TimingCoverage] nvarchar(11)
    ) v;
    IF EXISTS (SELECT 1 FROM #M WHERE SchemaVersion<>2 OR EngineVersion<>'task15' OR LEN(ClientGameID)=0
      OR GameMode NOT IN ('CLASSIC','HIGH_STAKES') OR GameType NOT IN ('arena','practice')
      OR GameStatus NOT IN ('in_progress','completed','abandoned') OR RankEligible<>0
      OR StatisticsCoverage NOT IN ('complete','partial')
      OR (GameType='arena' AND (GameThreshold IS NULL OR GameThreshold NOT IN (8,10,12) OR AIDifficulty IS NULL OR AIDifficulty NOT IN ('EASY','NORMAL','HARD')))
      OR (GameType='practice' AND (GameThreshold IS NOT NULL OR AIDifficulty IS NOT NULL OR GameStatus='completed' OR PriorArenaTotals IS NOT NULL OR TiebreakerHands IS NULL OR TiebreakerHands<>0))
      OR (GameStatus='in_progress' AND EndDateTime IS NOT NULL) OR (GameStatus<>'in_progress' AND EndDateTime IS NULL)
      OR (GameStatus='completed' AND (WinningSeatID IS NULL OR CurrentHand IS NOT NULL))
      OR (GameStatus<>'completed' AND WinningSeatID IS NOT NULL)
      OR (StatisticsCoverage='complete' AND (PriorCompletedHands<>0 OR PartialReason IS NOT NULL OR StartDateTime IS NULL OR InitialDealerSeatID IS NULL OR PauseCount IS NULL))
      OR (StatisticsCoverage='partial' AND (PartialReason IS NULL OR PauseCount IS NOT NULL OR (GameType='arena' AND TiebreakerHands IS NOT NULL)))
      OR ActivePlayMs<0 OR ActivePlaySeconds*1000<>ActivePlayMs OR (ElapsedSeconds IS NOT NULL AND ElapsedSeconds<ActivePlaySeconds)
      OR (StartDateTime IS NULL AND ElapsedSeconds IS NOT NULL) OR (StartDateTime IS NOT NULL AND ElapsedSeconds IS NULL)
      OR EndDateTime<StartDateTime OR PriorCompletedHands<0 OR TotalHands<PriorCompletedHands OR TotalHands>100000
      OR CompletedHandTricks<>CONVERT(bigint,TotalHands)*17 OR TotalTricks NOT BETWEEN CompletedHandTricks AND CompletedHandTricks+17)
    BEGIN
        THROW 51012, 'Invalid match metadata, timing, identity or status.', 1;
    END;
    CREATE TABLE #Seats (SeatID nvarchar(3) COLLATE Latin1_General_100_BIN2 PRIMARY KEY, Pos int NOT NULL);
    INSERT #Seats VALUES (N'AI2',0),(N'AI3',1),(N'YOU',2);
    CREATE TABLE #Deck (CardCode nvarchar(3) COLLATE Latin1_General_100_BIN2 PRIMARY KEY, Suit nvarchar(1) COLLATE Latin1_General_100_BIN2, RankValue int);
    INSERT #Deck SELECT CONCAT(r.RankCode,s.Suit),s.Suit,r.RankValue FROM
      (VALUES('3',3),('4',4),('5',5),('6',6),('7',7),('8',8),('9',9),('10',10),('J',11),('Q',12),('K',13),('A',14)) r(RankCode,RankValue)
      CROSS JOIN (VALUES('S'),('H'),('D'),('C')) s(Suit);
    INSERT #Deck VALUES ('2C','C',2),('BJ',NULL,16),('LJ',NULL,15);
    SELECT a.[value] Doc, CONVERT(int,a.[key])+1 Ord INTO #HandJson FROM #M CROSS APPLY OPENJSON(Hands) a WHERE a.[type]=5
    UNION ALL SELECT CurrentHand,TotalHands-PriorCompletedHands+1 FROM #M WHERE CurrentHand IS NOT NULL;
    IF (SELECT COUNT(*) FROM #HandJson)<>(SELECT COUNT(*) FROM #M CROSS APPLY OPENJSON(Hands))+(SELECT COUNT(*) FROM #M WHERE CurrentHand IS NOT NULL)
    BEGIN
        THROW 51012, 'Hands must be objects.', 1;
    END;
    -- Validate shape, types, required properties, and lengths before conversion: H.
    -- Task 15: reject unknown and duplicate keys in #HandJson.
    IF EXISTS (SELECT 1 FROM #HandJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'GameID',N'HandNumber',N'Dealer',N'IsTiebreakerHand',N'TrumpSuit',N'OpeningLeader',N'StartDateTime',N'StartActiveMs',N'EndDateTime',N'ActivePlayMs',N'StatisticsCoverage',N'PriorResolvedTricks',N'TrumpOpen',N'Completed',N'InitialHands',N'PostPluckHands',N'Quotas',N'Plucks',N'Tricks',N'Players',N'TimingCoverage',N'TrumpDecisionStartedActiveMs',N'TrumpDecisionEndedActiveMs'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #HandJson AS j
        CROSS JOIN (VALUES
            (N'GameID',1,0,200),
            (N'HandNumber',2,0,0),
            (N'Dealer',1,0,3),
            (N'IsTiebreakerHand',3,1,0),
            (N'TrumpSuit',1,1,1),
            (N'OpeningLeader',1,1,3),
            (N'StartDateTime',1,1,0),
            (N'StartActiveMs',2,1,0),
            (N'EndDateTime',1,1,0),
            (N'ActivePlayMs',2,1,0),
            (N'StatisticsCoverage',1,0,8),
            (N'PriorResolvedTricks',2,0,0),
            (N'TrumpOpen',3,1,0),
            (N'Completed',3,0,0),
            (N'InitialHands',4,1,0),
            (N'PostPluckHands',4,1,0),
            (N'Quotas',4,0,0),
            (N'Plucks',4,0,0),
            (N'Tricks',4,0,0),
            (N'Players',4,1,0),
            (N'TimingCoverage',1,0,11),
            (N'TrumpDecisionStartedActiveMs',2,1,0),
            (N'TrumpDecisionEndedActiveMs',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid H JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #HandJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'HandNumber',N'StartActiveMs',N'ActivePlayMs',N'PriorResolvedTricks',N'TrumpDecisionStartedActiveMs',N'TrumpDecisionEndedActiveMs')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing H number.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #HandJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'StartDateTime',N'EndDateTime')
          AND a.[type]<>0 AND (DATALENGTH(a.[value])<>48 OR RIGHT(a.[value],1)<>'Z'
          OR TRY_CONVERT(datetimeoffset(3),a.[value],127) IS NULL))
    BEGIN
        THROW 51012, 'Invalid H UTC timestamp.', 1;
    END;
    SELECT j.Ord,v.[GameID] COLLATE Latin1_General_100_BIN2 AS [GameID], v.[HandNumber] AS [HandNumber], v.[Dealer] COLLATE Latin1_General_100_BIN2 AS [DealerSeatID], v.[IsTiebreakerHand] AS [IsTiebreakerHand], v.[TrumpSuit] COLLATE Latin1_General_100_BIN2 AS [TrumpSuit], v.[OpeningLeader] COLLATE Latin1_General_100_BIN2 AS [OpeningLeaderSeatID], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[StartDateTime],127)) AS [StartDateTime], v.[StartActiveMs] AS [StartActiveMs], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[EndDateTime],127)) AS [EndDateTime], v.[ActivePlayMs] AS [ActivePlayMs], v.[StatisticsCoverage] COLLATE Latin1_General_100_BIN2 AS [StatisticsCoverage], v.[PriorResolvedTricks] AS [PriorResolvedTricks], v.[TrumpOpen] AS [TrumpOpen], v.[Completed] AS [Completed], v.[InitialHands] AS [InitialHands], v.[PostPluckHands] AS [PostPluckHands], v.[Quotas] AS [Quotas], v.[Plucks] AS [Plucks], v.[Tricks] AS [Tricks], v.[Players] AS [Players], v.[TimingCoverage] COLLATE Latin1_General_100_BIN2 AS [TimingCoverage], v.[TrumpDecisionStartedActiveMs] AS [TrumpDecisionStartedActiveMs], v.[TrumpDecisionEndedActiveMs] AS [TrumpDecisionEndedActiveMs]
    INTO #H FROM #HandJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [GameID] nvarchar(200), [HandNumber] int, [Dealer] nvarchar(3), [IsTiebreakerHand] bit, [TrumpSuit] nvarchar(1), [OpeningLeader] nvarchar(3), [StartDateTime] nvarchar(40), [StartActiveMs] bigint, [EndDateTime] nvarchar(40), [ActivePlayMs] bigint, [StatisticsCoverage] nvarchar(8), [PriorResolvedTricks] int, [TrumpOpen] bit, [Completed] bit, [InitialHands] nvarchar(max) AS JSON, [PostPluckHands] nvarchar(max) AS JSON, [Quotas] nvarchar(max) AS JSON, [Plucks] nvarchar(max) AS JSON, [Tricks] nvarchar(max) AS JSON, [Players] nvarchar(max) AS JSON, [TimingCoverage] nvarchar(11), [TrumpDecisionStartedActiveMs] bigint, [TrumpDecisionEndedActiveMs] bigint
    ) v;
    IF EXISTS (SELECT 1 FROM #H h CROSS JOIN #M m WHERE h.GameID<>m.ClientGameID OR h.HandNumber<>m.PriorCompletedHands+h.Ord
      OR h.Completed<>CASE WHEN h.HandNumber<=m.TotalHands THEN 1 ELSE 0 END
      OR h.StatisticsCoverage NOT IN ('complete','partial') OR h.DealerSeatID NOT IN (SELECT SeatID FROM #Seats)
      OR (h.StatisticsCoverage='complete' AND (h.InitialHands IS NULL OR h.StartDateTime IS NULL OR h.StartActiveMs IS NULL OR h.IsTiebreakerHand IS NULL OR h.PriorResolvedTricks<>0))
      OR (m.StatisticsCoverage='complete' AND h.StatisticsCoverage<>'complete')
      OR (h.Completed=1 AND (h.TrumpSuit IS NULL OR h.EndDateTime IS NULL OR h.Players IS NULL OR (h.StatisticsCoverage='complete' AND (h.PostPluckHands IS NULL OR h.ActivePlayMs IS NULL))))
      OR (h.Completed=0 AND (h.EndDateTime IS NOT NULL OR h.Players IS NOT NULL OR h.ActivePlayMs IS NOT NULL))
      OR h.PriorResolvedTricks NOT BETWEEN 0 AND 17 OR h.StartActiveMs<0 OR h.StartActiveMs>m.ActivePlayMs
      OR h.ActivePlayMs<0 OR h.StartActiveMs+h.ActivePlayMs>m.ActivePlayMs
      OR h.StartDateTime<m.StartDateTime OR h.EndDateTime<h.StartDateTime OR h.EndDateTime>m.EndDateTime
      OR (h.TrumpSuit IS NOT NULL AND h.TrumpSuit NOT IN ('S','H','D','C'))
      OR (h.PostPluckHands IS NOT NULL AND (h.TrumpSuit IS NULL OR h.OpeningLeaderSeatID IS NULL OR h.TrumpOpen IS NULL))
      OR (m.GameType='practice' AND h.IsTiebreakerHand=1))
      OR (SELECT COUNT(*) FROM #H WHERE Completed=1)<>(SELECT TotalHands-PriorCompletedHands FROM #M)
      OR EXISTS (SELECT 1 FROM #H a JOIN #H b ON b.HandNumber=a.HandNumber+1 JOIN #Seats s ON s.SeatID=a.DealerSeatID JOIN #Seats t ON t.SeatID=b.DealerSeatID WHERE t.Pos<>(s.Pos+1)%3 OR b.StartActiveMs<a.StartActiveMs+a.ActivePlayMs OR b.StartDateTime<a.EndDateTime)
      OR EXISTS (SELECT 1 FROM #H h CROSS JOIN #M m WHERE h.HandNumber=1 AND m.InitialDealerSeatID IS NOT NULL AND h.DealerSeatID<>m.InitialDealerSeatID)
    BEGIN
        THROW 51012, 'Invalid hand sequence, dealer, coverage or timing.', 1;
    END;
    SELECT h.HandNumber,s.SeatID,s.Pos,
       CASE (s.Pos-d.Pos+3)%3 WHEN 0 THEN 'dealer' WHEN 1 THEN 'left' ELSE 'right' END COLLATE Latin1_General_100_BIN2 DealerPosition,
       CASE (s.Pos-d.Pos+3)%3 WHEN 0 THEN CASE m.GameMode WHEN 'CLASSIC' THEN 7 ELSE 9 END
            WHEN 1 THEN CASE m.GameMode WHEN 'CLASSIC' THEN 6 ELSE 5 END ELSE CASE m.GameMode WHEN 'CLASSIC' THEN 4 ELSE 3 END END Quota
    INTO #Q FROM #H h CROSS JOIN #M m CROSS JOIN #Seats s JOIN #Seats d ON d.SeatID=h.DealerSeatID;
    IF EXISTS (SELECT 1 FROM #H h WHERE (SELECT COUNT(*) FROM OPENJSON(h.Quotas))<>3)
     OR EXISTS (SELECT 1 FROM #H h CROSS APPLY OPENJSON(h.Quotas) a LEFT JOIN #Q q ON q.HandNumber=h.HandNumber AND q.Pos=TRY_CONVERT(int,a.[key]) WHERE q.SeatID IS NULL OR a.[type]<>2 OR a.[value]<>CONVERT(nvarchar(10),q.Quota))
    BEGIN
        THROW 51012, 'Quota does not match mode and dealer.', 1;
    END;
    SELECT h.HandNumber AS ParentHand,CONVERT(int,a.[key]) AS Pos,a.[value] Doc INTO #HPJson FROM #H h CROSS APPLY OPENJSON(h.Players) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: HPActual.
    -- Task 15: reject unknown and duplicate keys in #HPJson.
    IF EXISTS (SELECT 1 FROM #HPJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'GameID',N'HandNumber',N'SeatID',N'PlayerID',N'DealerPosition',N'Quota',N'TricksWon',N'TricksVsQuota',N'PlucksEarned',N'PlucksAgainst',N'CumulativeEarned',N'CumulativeAgainst',N'CumulativeNetScore'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #HPJson AS j
        CROSS JOIN (VALUES
            (N'GameID',1,0,200),
            (N'HandNumber',2,0,0),
            (N'SeatID',1,0,3),
            (N'PlayerID',0,0,0),
            (N'DealerPosition',1,0,6),
            (N'Quota',2,0,0),
            (N'TricksWon',2,0,0),
            (N'TricksVsQuota',2,0,0),
            (N'PlucksEarned',2,0,0),
            (N'PlucksAgainst',2,0,0),
            (N'CumulativeEarned',2,1,0),
            (N'CumulativeAgainst',2,1,0),
            (N'CumulativeNetScore',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid HPActual JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #HPJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'HandNumber',N'Quota',N'TricksWon',N'TricksVsQuota',N'PlucksEarned',N'PlucksAgainst',N'CumulativeEarned',N'CumulativeAgainst',N'CumulativeNetScore')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing HPActual number.', 1;
    END;
    SELECT j.ParentHand,j.Pos,v.[GameID] COLLATE Latin1_General_100_BIN2 AS [GameID], v.[HandNumber] AS [HandNumber], v.[SeatID] COLLATE Latin1_General_100_BIN2 AS [SeatID], v.[PlayerID] AS [PlayerID], v.[DealerPosition] COLLATE Latin1_General_100_BIN2 AS [DealerPosition], v.[Quota] AS [Quota], v.[TricksWon] AS [TricksWon], v.[TricksVsQuota] AS [TricksVsQuota], v.[PlucksEarned] AS [PlucksEarned], v.[PlucksAgainst] AS [PlucksAgainst], v.[CumulativeEarned] AS [CumulativeEarned], v.[CumulativeAgainst] AS [CumulativeAgainst], v.[CumulativeNetScore] AS [CumulativeNetScore]
    INTO #HPActual FROM #HPJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [GameID] nvarchar(200), [HandNumber] int, [SeatID] nvarchar(3), [PlayerID] nvarchar(max), [DealerPosition] nvarchar(6), [Quota] int, [TricksWon] int, [TricksVsQuota] int, [PlucksEarned] int, [PlucksAgainst] int, [CumulativeEarned] int, [CumulativeAgainst] int, [CumulativeNetScore] int
    ) v;
    IF EXISTS (SELECT 1 FROM #H h WHERE h.Completed=1 AND ((SELECT COUNT(*) FROM OPENJSON(h.Players))<>3 OR (SELECT COUNT(*) FROM #HPActual a WHERE a.ParentHand=h.HandNumber)<>3))
      OR EXISTS (SELECT 1 FROM #HPActual a CROSS JOIN #M m LEFT JOIN #Q q ON q.HandNumber=a.ParentHand AND q.Pos=a.Pos
        WHERE q.SeatID IS NULL OR a.HandNumber<>a.ParentHand OR a.GameID<>m.ClientGameID OR a.SeatID<>q.SeatID OR a.Quota<>q.Quota OR a.DealerPosition<>q.DealerPosition
         OR a.TricksWon NOT BETWEEN 0 AND 17 OR a.TricksVsQuota<>a.TricksWon-a.Quota
         OR a.PlucksEarned<>CASE WHEN a.TricksWon>a.Quota THEN a.TricksWon-a.Quota ELSE 0 END
         OR a.PlucksAgainst<>CASE WHEN a.TricksWon<a.Quota THEN a.Quota-a.TricksWon ELSE 0 END
         OR (m.GameType='arena' AND (a.CumulativeEarned IS NULL OR a.CumulativeAgainst IS NULL OR a.CumulativeNetScore IS NULL OR a.CumulativeNetScore<>a.CumulativeEarned-a.CumulativeAgainst))
         OR (m.GameType='practice' AND (a.CumulativeEarned IS NOT NULL OR a.CumulativeAgainst IS NOT NULL OR a.CumulativeNetScore IS NOT NULL)))
      OR EXISTS (SELECT 1 FROM #HPActual GROUP BY HandNumber HAVING SUM(TricksWon)<>17)
    BEGIN
        THROW 51012, 'Invalid completed hand scores or seat identity.', 1;
    END;
    SELECT q.HandNumber,q.SeatID,q.DealerPosition,q.Quota,a.TricksWon,a.CumulativeEarned,a.CumulativeAgainst,
        a.PlucksEarned,a.PlucksAgainst,a.TricksVsQuota
    INTO #HP FROM #Q q LEFT JOIN #HPActual a ON a.HandNumber=q.HandNumber AND a.SeatID=q.SeatID;
    SELECT h.HandNumber ParentHand,CONVERT(int,a.[key])+1 Ord,a.[value] Doc INTO #TrickJson FROM #H h CROSS APPLY OPENJSON(h.Tricks) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: T.
    -- Task 15: reject unknown and duplicate keys in #TrickJson.
    IF EXISTS (SELECT 1 FROM #TrickJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'GameID',N'HandNumber',N'TrickNumber',N'LeadingPlayer',N'LeadSuit',N'TrumpSuit',N'TrumpOpenBefore',N'TrumpOpenAfter',N'WinningPlayer',N'WinningCard',N'ActiveMs',N'Plays'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #TrickJson AS j
        CROSS JOIN (VALUES
            (N'GameID',1,0,200),
            (N'HandNumber',2,0,0),
            (N'TrickNumber',2,0,0),
            (N'LeadingPlayer',1,0,3),
            (N'LeadSuit',1,0,1),
            (N'TrumpSuit',1,0,1),
            (N'TrumpOpenBefore',3,1,0),
            (N'TrumpOpenAfter',3,0,0),
            (N'WinningPlayer',1,0,3),
            (N'WinningCard',1,0,3),
            (N'ActiveMs',2,0,0),
            (N'Plays',4,0,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid T JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #TrickJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'HandNumber',N'TrickNumber',N'ActiveMs')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing T number.', 1;
    END;
    SELECT j.ParentHand,j.Ord,v.[GameID] COLLATE Latin1_General_100_BIN2 AS [GameID], v.[HandNumber] AS [HandNumber], v.[TrickNumber] AS [TrickNumber], v.[LeadingPlayer] COLLATE Latin1_General_100_BIN2 AS [LeadingSeatID], v.[LeadSuit] COLLATE Latin1_General_100_BIN2 AS [LeadSuit], v.[TrumpSuit] COLLATE Latin1_General_100_BIN2 AS [TrumpSuit], v.[TrumpOpenBefore] AS [TrumpOpenBefore], v.[TrumpOpenAfter] AS [TrumpOpenAfter], v.[WinningPlayer] COLLATE Latin1_General_100_BIN2 AS [WinningSeatID], v.[WinningCard] COLLATE Latin1_General_100_BIN2 AS [WinningCard], v.[ActiveMs] AS [ActiveMs], v.[Plays] AS [Plays]
    INTO #T FROM #TrickJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [GameID] nvarchar(200), [HandNumber] int, [TrickNumber] int, [LeadingPlayer] nvarchar(3), [LeadSuit] nvarchar(1), [TrumpSuit] nvarchar(1), [TrumpOpenBefore] bit, [TrumpOpenAfter] bit, [WinningPlayer] nvarchar(3), [WinningCard] nvarchar(3), [ActiveMs] bigint, [Plays] nvarchar(max) AS JSON
    ) v;
    IF EXISTS (SELECT 1 FROM #H h WHERE (SELECT COUNT(*) FROM OPENJSON(h.Tricks))<>(SELECT COUNT(*) FROM #T t WHERE t.ParentHand=h.HandNumber)
      OR h.PriorResolvedTricks+(SELECT COUNT(*) FROM #T t WHERE t.ParentHand=h.HandNumber)>17
      OR (h.Completed=1 AND h.PriorResolvedTricks+(SELECT COUNT(*) FROM #T t WHERE t.ParentHand=h.HandNumber)<>17))
      OR EXISTS (SELECT 1 FROM #T t JOIN #H h ON h.HandNumber=t.ParentHand CROSS JOIN #M m
      WHERE t.GameID<>m.ClientGameID OR t.HandNumber<>h.HandNumber OR t.TrickNumber<>h.PriorResolvedTricks+t.Ord OR t.TrickNumber NOT BETWEEN 1 AND 17
      OR t.TrumpSuit<>h.TrumpSuit OR h.TrumpSuit IS NULL OR t.LeadSuit NOT IN ('S','H','D','C')
      OR t.ActiveMs<0 OR t.ActiveMs>m.ActivePlayMs OR t.ActiveMs<h.StartActiveMs OR t.ActiveMs>h.StartActiveMs+h.ActivePlayMs
      OR (h.StatisticsCoverage='complete' AND (t.TrumpOpenBefore IS NULL OR h.PostPluckHands IS NULL))
      OR (t.TrickNumber=1 AND h.OpeningLeaderSeatID IS NOT NULL AND t.LeadingSeatID<>h.OpeningLeaderSeatID)
      OR (t.TrickNumber=1 AND t.TrumpOpenBefore<>CASE WHEN t.TrumpSuit='C' THEN 1 ELSE 0 END))
      OR EXISTS (SELECT 1 FROM #T a JOIN #T b ON a.HandNumber=b.HandNumber AND b.TrickNumber=a.TrickNumber+1
      WHERE b.LeadingSeatID<>a.WinningSeatID OR b.TrumpOpenBefore IS NULL OR b.TrumpOpenBefore<>a.TrumpOpenAfter OR b.ActiveMs<a.ActiveMs)
      OR EXISTS (SELECT 1 FROM #H h CROSS APPLY (SELECT TOP(1) TrumpOpenAfter FROM #T t WHERE t.HandNumber=h.HandNumber ORDER BY TrickNumber DESC) t WHERE h.TrumpOpen IS NULL OR h.TrumpOpen<>t.TrumpOpenAfter)
    BEGIN
        THROW 51012, 'Trick sequence, leadership, trump state or active clock is inconsistent.', 1;
    END;
    SELECT t.HandNumber ParentHand,t.TrickNumber ParentTrick,CONVERT(int,a.[key])+1 Ord,a.[value] Doc INTO #PlayJson FROM #T t CROSS APPLY OPENJSON(t.Plays) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: TP.
    -- Task 15: reject unknown and duplicate keys in #PlayJson.
    IF EXISTS (SELECT 1 FROM #PlayJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'PlayNumber',N'SeatID',N'Card',N'TurnStartedActiveMs',N'CardPlayedActiveMs',N'LegalCardCount'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #PlayJson AS j
        CROSS JOIN (VALUES
            (N'PlayNumber',2,0,0),
            (N'SeatID',1,0,3),
            (N'Card',1,0,3),
            (N'TurnStartedActiveMs',2,1,0),
            (N'CardPlayedActiveMs',2,1,0),
            (N'LegalCardCount',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid TP JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #PlayJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'PlayNumber',N'TurnStartedActiveMs',N'CardPlayedActiveMs',N'LegalCardCount')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing TP number.', 1;
    END;
    SELECT j.ParentHand AS HandNumber,j.ParentTrick AS TrickNumber,j.Ord,v.[PlayNumber] AS [PlayNumber], v.[SeatID] COLLATE Latin1_General_100_BIN2 AS [SeatID], v.[Card] COLLATE Latin1_General_100_BIN2 AS [CardCode], v.[TurnStartedActiveMs] AS [TurnStartedActiveMs], v.[CardPlayedActiveMs] AS [CardPlayedActiveMs], v.[LegalCardCount] AS [LegalCardCount]
    INTO #TP FROM #PlayJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [PlayNumber] int, [SeatID] nvarchar(3), [Card] nvarchar(3), [TurnStartedActiveMs] bigint, [CardPlayedActiveMs] bigint, [LegalCardCount] int
    ) v;
    IF EXISTS (SELECT 1 FROM #T t WHERE (SELECT COUNT(*) FROM OPENJSON(t.Plays))<>3 OR (SELECT COUNT(*) FROM #TP p WHERE p.HandNumber=t.HandNumber AND p.TrickNumber=t.TrickNumber)<>3)
      OR EXISTS (SELECT 1 FROM #TP p JOIN #T t ON t.HandNumber=p.HandNumber AND t.TrickNumber=p.TrickNumber
        LEFT JOIN #Seats s ON s.SeatID=p.SeatID LEFT JOIN #Seats l ON l.SeatID=t.LeadingSeatID LEFT JOIN #Deck d ON d.CardCode=p.CardCode
        WHERE p.PlayNumber<>p.Ord OR s.Pos IS NULL OR l.Pos IS NULL OR s.Pos<>(l.Pos+p.PlayNumber-1)%3 OR d.CardCode IS NULL
        OR (p.PlayNumber=1 AND (COALESCE(d.Suit,t.TrumpSuit)<>t.LeadSuit OR (t.TrickNumber=1 AND p.CardCode<>'2C'))))
      OR EXISTS (SELECT 1 FROM #TP GROUP BY HandNumber,CardCode HAVING COUNT(*)>1)
      OR EXISTS (SELECT 1 FROM #T t CROSS APPLY(
          SELECT TOP(1) p.SeatID,p.CardCode FROM #TP p JOIN #Deck d ON d.CardCode=p.CardCode
          WHERE p.HandNumber=t.HandNumber AND p.TrickNumber=t.TrickNumber
          ORDER BY CASE WHEN d.Suit IS NULL OR d.Suit=t.TrumpSuit THEN 100+d.RankValue WHEN d.Suit=t.LeadSuit THEN d.RankValue ELSE 0 END DESC
        ) w WHERE t.WinningSeatID<>w.SeatID OR t.WinningCard<>w.CardCode
        OR ((t.TrumpOpenBefore=1 OR EXISTS(SELECT 1 FROM #TP p JOIN #Deck d ON d.CardCode=p.CardCode WHERE p.HandNumber=t.HandNumber AND p.TrickNumber=t.TrickNumber AND (d.Suit IS NULL OR d.Suit=t.TrumpSuit))) AND t.TrumpOpenAfter<>1)
        OR (t.TrumpOpenBefore=0 AND NOT EXISTS(SELECT 1 FROM #TP p JOIN #Deck d ON d.CardCode=p.CardCode WHERE p.HandNumber=t.HandNumber AND p.TrickNumber=t.TrickNumber AND (d.Suit IS NULL OR d.Suit=t.TrumpSuit)) AND t.TrumpOpenAfter<>0))
      OR EXISTS (SELECT 1 FROM #HP a JOIN #H h ON h.HandNumber=a.HandNumber CROSS APPLY (SELECT COUNT(*) n FROM #T t WHERE t.HandNumber=a.HandNumber AND t.WinningSeatID=a.SeatID) c
        WHERE h.Completed=1 AND (a.TricksWon<c.n OR a.TricksWon>c.n+h.PriorResolvedTricks))
    BEGIN
        THROW 51012, 'Invalid card, play order, trick winner or hand trick total.', 1;
    END;
    SELECT h.HandNumber ParentHand,CONVERT(int,a.[key])+1 Ord,a.[value] Doc INTO #ExchangeJson FROM #H h CROSS APPLY OPENJSON(h.Plucks) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: X.
    -- Task 15: reject unknown and duplicate keys in #ExchangeJson.
    IF EXISTS (SELECT 1 FROM #ExchangeJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'GameID',N'HandNumber',N'SourceHandNumber',N'ExchangeNumber',N'Plucker',N'Pluckee',N'RequestedSuit',N'CardSurrendered',N'CardReturned',N'Result',N'Reason',N'ActiveMs',N'DecisionStartedActiveMs',N'DecisionEndedActiveMs'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #ExchangeJson AS j
        CROSS JOIN (VALUES
            (N'GameID',1,0,200),
            (N'HandNumber',2,0,0),
            (N'SourceHandNumber',2,0,0),
            (N'ExchangeNumber',2,0,0),
            (N'Plucker',1,0,3),
            (N'Pluckee',1,0,3),
            (N'RequestedSuit',1,1,1),
            (N'CardSurrendered',1,1,3),
            (N'CardReturned',1,1,3),
            (N'Result',1,0,16),
            (N'Reason',1,1,400),
            (N'ActiveMs',2,0,0),
            (N'DecisionStartedActiveMs',2,1,0),
            (N'DecisionEndedActiveMs',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid X JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #ExchangeJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'HandNumber',N'SourceHandNumber',N'ExchangeNumber',N'ActiveMs',N'DecisionStartedActiveMs',N'DecisionEndedActiveMs')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing X number.', 1;
    END;
    SELECT j.ParentHand,j.Ord,v.[GameID] COLLATE Latin1_General_100_BIN2 AS [GameID], v.[HandNumber] AS [HandNumber], v.[SourceHandNumber] AS [SourceHandNumber], v.[ExchangeNumber] AS [ExchangeNumber], v.[Plucker] COLLATE Latin1_General_100_BIN2 AS [PluckerSeatID], v.[Pluckee] COLLATE Latin1_General_100_BIN2 AS [PluckeeSeatID], v.[RequestedSuit] COLLATE Latin1_General_100_BIN2 AS [RequestedSuit], v.[CardSurrendered] COLLATE Latin1_General_100_BIN2 AS [CardSurrendered], v.[CardReturned] COLLATE Latin1_General_100_BIN2 AS [CardReturned], v.[Result] COLLATE Latin1_General_100_BIN2 AS [Result], v.[Reason] COLLATE Latin1_General_100_BIN2 AS [Reason], v.[ActiveMs] AS [ActiveMs], v.[DecisionStartedActiveMs] AS [DecisionStartedActiveMs], v.[DecisionEndedActiveMs] AS [DecisionEndedActiveMs]
    INTO #X FROM #ExchangeJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [GameID] nvarchar(200), [HandNumber] int, [SourceHandNumber] int, [ExchangeNumber] int, [Plucker] nvarchar(3), [Pluckee] nvarchar(3), [RequestedSuit] nvarchar(1), [CardSurrendered] nvarchar(3), [CardReturned] nvarchar(3), [Result] nvarchar(16), [Reason] nvarchar(400), [ActiveMs] bigint, [DecisionStartedActiveMs] bigint, [DecisionEndedActiveMs] bigint
    ) v;
    IF EXISTS (SELECT 1 FROM #H h WHERE (SELECT COUNT(*) FROM OPENJSON(h.Plucks))<>(SELECT COUNT(*) FROM #X x WHERE x.ParentHand=h.HandNumber))
      OR EXISTS (SELECT 1 FROM #X x JOIN #H h ON h.HandNumber=x.ParentHand CROSS JOIN #M m
        WHERE x.GameID<>m.ClientGameID OR x.HandNumber<>h.HandNumber OR x.HandNumber<=1 OR x.SourceHandNumber<>x.HandNumber-1 OR x.ExchangeNumber<>x.Ord OR x.ExchangeNumber NOT BETWEEN 1 AND 17
        OR x.PluckerSeatID NOT IN (SELECT SeatID FROM #Seats) OR x.PluckeeSeatID NOT IN (SELECT SeatID FROM #Seats) OR x.PluckerSeatID=x.PluckeeSeatID
        OR x.Result NOT IN ('success','recipient_void','failed','no_legal_suit') OR x.ActiveMs<0 OR x.ActiveMs>m.ActivePlayMs OR x.ActiveMs<h.StartActiveMs OR x.ActiveMs>h.StartActiveMs+h.ActivePlayMs
        OR (x.RequestedSuit IS NOT NULL AND x.RequestedSuit NOT IN ('S','H','D','C'))
        OR (x.Result='success' AND (x.RequestedSuit IS NULL OR x.CardSurrendered IS NULL OR x.CardReturned IS NULL OR x.CardSurrendered=x.CardReturned OR x.Reason IS NOT NULL
            OR NOT EXISTS(SELECT 1 FROM #Deck d WHERE d.CardCode=x.CardSurrendered AND d.Suit=x.RequestedSuit)
            OR NOT EXISTS(SELECT 1 FROM #Deck d WHERE d.CardCode=x.CardReturned AND d.Suit=x.RequestedSuit)))
        OR (x.Result<>'success' AND (x.CardSurrendered IS NOT NULL OR x.CardReturned IS NOT NULL OR x.Reason IS NULL
            OR (x.Result='no_legal_suit' AND x.RequestedSuit IS NOT NULL) OR (x.Result<>'no_legal_suit' AND x.RequestedSuit IS NULL)))
        OR EXISTS(SELECT 1 FROM #T t WHERE t.HandNumber=x.HandNumber AND t.ActiveMs<x.ActiveMs))
      OR EXISTS (SELECT 1 FROM #X WHERE RequestedSuit IS NOT NULL GROUP BY HandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit HAVING COUNT(*)>1)
      OR EXISTS (SELECT 1 FROM #X a JOIN #X b ON a.HandNumber=b.HandNumber AND b.ExchangeNumber=a.ExchangeNumber+1 WHERE b.ActiveMs<a.ActiveMs)
    BEGIN
        THROW 51012, 'Invalid exchange number, cards, outcome or timing.', 1;
    END;
    SELECT h.HandNumber,st.CardStage,st.Doc INTO #Snapshot FROM #H h CROSS APPLY (VALUES('initial',h.InitialHands),('post_pluck',h.PostPluckHands)) st(CardStage,Doc) WHERE st.Doc IS NOT NULL;
    SELECT sn.HandNumber,sn.CardStage,s.SeatID,a.[value] Doc INTO #CardArrays FROM #Snapshot sn CROSS APPLY OPENJSON(sn.Doc) a JOIN #Seats s ON s.Pos=TRY_CONVERT(int,a.[key]) WHERE a.[type]=4;
    SELECT ca.HandNumber,ca.CardStage COLLATE Latin1_General_100_BIN2 CardStage,ca.SeatID,CONVERT(int,a.[key])+1 CardPosition,a.[value] COLLATE Latin1_General_100_BIN2 CardCode
    INTO #C FROM #CardArrays ca CROSS APPLY OPENJSON(ca.Doc) a WHERE a.[type]=1;
    IF EXISTS (SELECT 1 FROM #Snapshot s WHERE (SELECT COUNT(*) FROM OPENJSON(s.Doc))<>3 OR (SELECT COUNT(*) FROM #CardArrays a WHERE a.HandNumber=s.HandNumber AND a.CardStage=s.CardStage)<>3)
      OR EXISTS (SELECT 1 FROM #CardArrays a WHERE (SELECT COUNT(*) FROM OPENJSON(a.Doc))<>17 OR (SELECT COUNT(*) FROM #C c WHERE c.HandNumber=a.HandNumber AND c.CardStage=a.CardStage COLLATE Latin1_General_100_BIN2 AND c.SeatID=a.SeatID)<>17)
      OR EXISTS (SELECT 1 FROM #C c WHERE NOT EXISTS (SELECT 1 FROM #Deck d WHERE d.CardCode=c.CardCode AND DATALENGTH(d.CardCode)=DATALENGTH(c.CardCode)))
      OR EXISTS (SELECT 1 FROM #C GROUP BY HandNumber,CardStage,CardCode HAVING COUNT(*)>1)
      OR EXISTS (SELECT 1 FROM #H h JOIN #C c ON c.HandNumber=h.HandNumber AND c.CardStage='post_pluck' AND c.CardCode='2C' WHERE h.OpeningLeaderSeatID IS NULL OR c.SeatID<>h.OpeningLeaderSeatID)
    BEGIN
        THROW 51012, 'Invalid deck snapshot or opening leader.', 1;
    END;
    -- Reconstruct entitlement queue from each observed previous hand.
    SELECT h.HandNumber,a.SeatID PluckerSeatID,b.SeatID PluckeeSeatID,
      a.PlucksEarned,b.PlucksAgainst,
      ROW_NUMBER() OVER(PARTITION BY h.HandNumber ORDER BY a.PlucksEarned DESC,(sa.Pos-sd.Pos+3)%3,b.PlucksAgainst DESC,(sb.Pos-sd.Pos+3)%3) PairOrder
    INTO #Pairs FROM #H h JOIN #H prev ON prev.HandNumber=h.HandNumber-1
      JOIN #HP a ON a.HandNumber=prev.HandNumber AND a.PlucksEarned>0
      JOIN #HP b ON b.HandNumber=prev.HandNumber AND b.PlucksAgainst>0
      JOIN #Seats sa ON sa.SeatID=a.SeatID JOIN #Seats sb ON sb.SeatID=b.SeatID JOIN #Seats sd ON sd.SeatID=prev.DealerSeatID;
    CREATE TABLE #Queue(HandNumber int, ExchangeNumber int, PluckerSeatID nvarchar(3) COLLATE Latin1_General_100_BIN2, PluckeeSeatID nvarchar(3) COLLATE Latin1_General_100_BIN2);
    DECLARE @h int,@i int,@a nvarchar(3),@b nvarchar(3),@earned int,@against int,@n int;
    DECLARE pair_cursor CURSOR LOCAL FAST_FORWARD FOR SELECT HandNumber,PluckerSeatID,PluckeeSeatID,PlucksEarned,PlucksAgainst FROM #Pairs ORDER BY HandNumber,PairOrder;
    OPEN pair_cursor;
    FETCH NEXT FROM pair_cursor INTO @h,@a,@b,@earned,@against;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SELECT @earned=@earned-COUNT(*) FROM #Queue WHERE HandNumber=@h AND PluckerSeatID=@a;
        SELECT @against=@against-COUNT(*) FROM #Queue WHERE HandNumber=@h AND PluckeeSeatID=@b;
        WHILE @earned>0 AND @against>0
        BEGIN
            SELECT @n=COUNT(*)+1 FROM #Queue WHERE HandNumber=@h;
            INSERT #Queue VALUES(@h,@n,@a,@b);
            SET @earned-=1; SET @against-=1;
        END;
        FETCH NEXT FROM pair_cursor INTO @h,@a,@b,@earned,@against;
    END;
    CLOSE pair_cursor; DEALLOCATE pair_cursor;
    IF EXISTS (SELECT 1 FROM #X x JOIN #H prior ON prior.HandNumber=x.HandNumber-1
      WHERE NOT EXISTS(SELECT 1 FROM #Queue q WHERE q.HandNumber=x.HandNumber AND q.ExchangeNumber=x.ExchangeNumber AND q.PluckerSeatID=x.PluckerSeatID AND q.PluckeeSeatID=x.PluckeeSeatID))
      OR EXISTS (SELECT 1 FROM #H h JOIN #H prior ON prior.HandNumber=h.HandNumber-1 WHERE h.PostPluckHands IS NOT NULL AND (SELECT COUNT(*) FROM #Queue q WHERE q.HandNumber=h.HandNumber)<>(SELECT COUNT(*) FROM #X x WHERE x.HandNumber=h.HandNumber))
    BEGIN
        THROW 51012, 'Exchange order or prior-hand entitlement is invalid.', 1;
    END;
    -- Replay recorded exchanges and resolved plays. No reconstruction of unavailable legacy cards.
    SELECT HandNumber,CardCode,SeatID INTO #Ownership FROM #C WHERE CardStage='initial';
    DECLARE @s nvarchar(1),@give nvarchar(3),@take nvarchar(3),@result nvarchar(16),@low nvarchar(3),@high nvarchar(3);
    DECLARE x_cursor CURSOR LOCAL FAST_FORWARD FOR
      SELECT HandNumber,ExchangeNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result FROM #X ORDER BY HandNumber,ExchangeNumber;
    OPEN x_cursor; FETCH NEXT FROM x_cursor INTO @h,@i,@a,@b,@s,@give,@take,@result;
    WHILE @@FETCH_STATUS=0
    BEGIN
      IF EXISTS(SELECT 1 FROM #Snapshot WHERE HandNumber=@h AND CardStage='initial')
      BEGIN
        SET @low=NULL; SET @high=NULL;
        SELECT TOP(1) @low=o.CardCode FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND d.Suit=@s COLLATE Latin1_General_100_BIN2 ORDER BY d.RankValue;
        SELECT TOP(1) @high=o.CardCode FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@b COLLATE Latin1_General_100_BIN2 AND d.Suit=@s COLLATE Latin1_General_100_BIN2 ORDER BY d.RankValue DESC;
        IF (@result='success' AND (@low IS NULL OR @high IS NULL OR @give<>@low OR @take<>@high))
           OR (@result='recipient_void' AND (@low IS NULL OR @high IS NOT NULL))
           OR (@result='failed' AND @low IS NOT NULL)
           OR (@result='no_legal_suit' AND EXISTS(SELECT 1 FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND d.Suit IS NOT NULL
             AND NOT EXISTS(SELECT 1 FROM #X x WHERE x.HandNumber=@h AND x.ExchangeNumber<@i AND x.PluckerSeatID=@a COLLATE Latin1_General_100_BIN2 AND x.PluckeeSeatID=@b COLLATE Latin1_General_100_BIN2 AND x.RequestedSuit=d.Suit)))
        BEGIN
          THROW 51012,'Pluck replay does not match actual card ownership.',1;
        END;
        IF @result='success'
          UPDATE #Ownership SET SeatID=CASE WHEN CardCode=@give COLLATE Latin1_General_100_BIN2 THEN @b ELSE @a END
            WHERE HandNumber=@h AND CardCode IN (@give COLLATE Latin1_General_100_BIN2,@take COLLATE Latin1_General_100_BIN2);
      END;
      FETCH NEXT FROM x_cursor INTO @h,@i,@a,@b,@s,@give,@take,@result;
    END;
    CLOSE x_cursor; DEALLOCATE x_cursor;
    IF EXISTS(SELECT 1 FROM #Ownership o JOIN #Snapshot sn ON sn.HandNumber=o.HandNumber AND sn.CardStage='post_pluck'
      WHERE NOT EXISTS(SELECT 1 FROM #C c WHERE c.HandNumber=o.HandNumber AND c.CardStage='post_pluck' AND c.CardCode=o.CardCode AND c.SeatID=o.SeatID))
    BEGIN
        THROW 51012, 'Post-pluck snapshot does not match replay.', 1;
    END;
    DELETE FROM #Ownership;
    INSERT #Ownership SELECT HandNumber,CardCode,SeatID FROM #C WHERE CardStage='post_pluck';
    DECLARE @tr int,@play int,@card nvarchar(3),@trump nvarchar(1),@lead nvarchar(1),@open bit,@eff nvarchar(1);
    DECLARE play_cursor CURSOR LOCAL FAST_FORWARD FOR
      SELECT p.HandNumber,p.TrickNumber,p.PlayNumber,p.SeatID,p.CardCode,t.TrumpSuit,t.LeadSuit,t.TrumpOpenBefore,COALESCE(d.Suit,t.TrumpSuit)
      FROM #TP p JOIN #T t ON t.HandNumber=p.HandNumber AND t.TrickNumber=p.TrickNumber JOIN #Deck d ON d.CardCode=p.CardCode
      ORDER BY p.HandNumber,p.TrickNumber,p.PlayNumber;
    OPEN play_cursor; FETCH NEXT FROM play_cursor INTO @h,@tr,@play,@a,@card,@trump,@lead,@open,@eff;
    WHILE @@FETCH_STATUS=0
    BEGIN
      IF EXISTS(SELECT 1 FROM #Snapshot WHERE HandNumber=@h AND CardStage='post_pluck')
      BEGIN
        IF NOT EXISTS(SELECT 1 FROM #Ownership WHERE HandNumber=@h AND SeatID=@a COLLATE Latin1_General_100_BIN2 AND CardCode=@card COLLATE Latin1_General_100_BIN2)
          OR (@play>1 AND @eff<>@lead AND EXISTS(SELECT 1 FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND COALESCE(d.Suit,@trump COLLATE Latin1_General_100_BIN2)=@lead COLLATE Latin1_General_100_BIN2))
          OR (@play=1 AND @tr>1 AND @open=0 AND @eff=@trump AND EXISTS(SELECT 1 FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND d.Suit<>@trump COLLATE Latin1_General_100_BIN2))
        BEGIN
          THROW 51012,'Illegal card play: ownership, follow suit or unopened trump.',1;
        END;
        DECLARE @legal int;
        SELECT @legal=COUNT(*) FROM #Ownership WHERE HandNumber=@h AND SeatID=@a COLLATE Latin1_General_100_BIN2;
        IF @play=1 AND @tr=1 SET @legal=1;
        ELSE IF @play=1 AND @open=0 AND EXISTS(SELECT 1 FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND d.Suit<>@trump COLLATE Latin1_General_100_BIN2)
          SELECT @legal=COUNT(*) FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND d.Suit<>@trump COLLATE Latin1_General_100_BIN2;
        ELSE IF @play>1 AND EXISTS(SELECT 1 FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND COALESCE(d.Suit,@trump COLLATE Latin1_General_100_BIN2)=@lead COLLATE Latin1_General_100_BIN2)
          SELECT @legal=COUNT(*) FROM #Ownership o JOIN #Deck d ON d.CardCode=o.CardCode WHERE o.HandNumber=@h AND o.SeatID=@a COLLATE Latin1_General_100_BIN2 AND COALESCE(d.Suit,@trump COLLATE Latin1_General_100_BIN2)=@lead COLLATE Latin1_General_100_BIN2;
        IF EXISTS (SELECT 1 FROM #TP WHERE HandNumber=@h AND TrickNumber=@tr AND PlayNumber=@play AND LegalCardCount<>@legal)
          THROW 51012,'Legal card count does not match replay.',1;
        DELETE #Ownership WHERE HandNumber=@h AND CardCode=@card COLLATE Latin1_General_100_BIN2;
      END;
      FETCH NEXT FROM play_cursor INTO @h,@tr,@play,@a,@card,@trump,@lead,@open,@eff;
    END;
    CLOSE play_cursor; DEALLOCATE play_cursor;
    SELECT a.[value] Doc,CONVERT(int,a.[key]) Pos INTO #PriorJson FROM #M CROSS APPLY OPENJSON(PriorArenaTotals) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: Prior.
    -- Task 15: reject unknown and duplicate keys in #PriorJson.
    IF EXISTS (SELECT 1 FROM #PriorJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'earned',N'against'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #PriorJson AS j
        CROSS JOIN (VALUES
            (N'earned',2,0,0),
            (N'against',2,0,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid Prior JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #PriorJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'earned',N'against')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing Prior number.', 1;
    END;
    SELECT j.Pos,v.[earned] AS [PriorEarned], v.[against] AS [PriorAgainst]
    INTO #Prior FROM #PriorJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [earned] int, [against] int
    ) v;
    IF EXISTS(SELECT 1 FROM #M m WHERE m.PriorArenaTotals IS NOT NULL AND ((SELECT COUNT(*) FROM OPENJSON(m.PriorArenaTotals))<>3 OR (SELECT COUNT(*) FROM #Prior)<>3))
      OR EXISTS(SELECT 1 FROM #Prior WHERE PriorEarned<0 OR PriorAgainst<0)
      OR (SELECT COALESCE(SUM(PriorEarned-PriorAgainst),0) FROM #Prior)<>0
      OR EXISTS(SELECT 1 FROM #M WHERE GameType='arena' AND PriorCompletedHands>0 AND PriorArenaTotals IS NULL)
    BEGIN
        THROW 51012, 'Invalid prior Arena totals.', 1;
    END;
    SELECT a.[value] Doc,CONVERT(int,a.[key]) Pos INTO #PlayerJson FROM #M CROSS APPLY OPENJSON(Players) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: P.
    -- Task 15: reject unknown and duplicate keys in #PlayerJson.
    IF EXISTS (SELECT 1 FROM #PlayerJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'GameID',N'SeatID',N'PlayerID',N'PlayerType',N'PlayerPosition',N'TotalQuota',N'TricksWon',N'TricksVsQuota',N'QuotasMet',N'QuotasExceeded',N'QuotasMissed',N'PlucksEarned',N'PlucksAgainst',N'PlucksAttempted',N'PlucksSuccessful',N'PlucksFailed',N'PlucksNoLegalSuit',N'PlucksUnused',N'NetScore',N'DealerCount',N'WinFlag',N'FinishPosition'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #PlayerJson AS j
        CROSS JOIN (VALUES
            (N'GameID',1,0,200),
            (N'SeatID',1,0,3),
            (N'PlayerID',0,0,0),
            (N'PlayerType',1,0,5),
            (N'PlayerPosition',2,0,0),
            (N'TotalQuota',2,1,0),
            (N'TricksWon',2,1,0),
            (N'TricksVsQuota',2,1,0),
            (N'QuotasMet',2,1,0),
            (N'QuotasExceeded',2,1,0),
            (N'QuotasMissed',2,1,0),
            (N'PlucksEarned',2,1,0),
            (N'PlucksAgainst',2,1,0),
            (N'PlucksAttempted',2,1,0),
            (N'PlucksSuccessful',2,1,0),
            (N'PlucksFailed',2,1,0),
            (N'PlucksNoLegalSuit',2,1,0),
            (N'PlucksUnused',2,1,0),
            (N'NetScore',2,1,0),
            (N'DealerCount',2,1,0),
            (N'WinFlag',3,1,0),
            (N'FinishPosition',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid P JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #PlayerJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'PlayerPosition',N'TotalQuota',N'TricksWon',N'TricksVsQuota',N'QuotasMet',N'QuotasExceeded',N'QuotasMissed',N'PlucksEarned',N'PlucksAgainst',N'PlucksAttempted',N'PlucksSuccessful',N'PlucksFailed',N'PlucksNoLegalSuit',N'PlucksUnused',N'NetScore',N'DealerCount',N'FinishPosition')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing P number.', 1;
    END;
    SELECT j.Pos,v.[GameID] COLLATE Latin1_General_100_BIN2 AS [GameID], v.[SeatID] COLLATE Latin1_General_100_BIN2 AS [SeatID], v.[PlayerID] AS [PlayerID], v.[PlayerType] COLLATE Latin1_General_100_BIN2 AS [PlayerType], v.[PlayerPosition] AS [PlayerPosition], v.[TotalQuota] AS [TotalQuota], v.[TricksWon] AS [TricksWon], v.[TricksVsQuota] AS [TricksVsQuota], v.[QuotasMet] AS [QuotasMet], v.[QuotasExceeded] AS [QuotasExceeded], v.[QuotasMissed] AS [QuotasMissed], v.[PlucksEarned] AS [PlucksEarned], v.[PlucksAgainst] AS [PlucksAgainst], v.[PlucksAttempted] AS [PlucksAttempted], v.[PlucksSuccessful] AS [PlucksSuccessful], v.[PlucksFailed] AS [PlucksFailed], v.[PlucksNoLegalSuit] AS [PlucksNoLegalSuit], v.[PlucksUnused] AS [PlucksUnused], v.[NetScore] AS [NetScore], v.[DealerCount] AS [DealerCount], v.[WinFlag] AS [WinFlag], v.[FinishPosition] AS [FinishPosition]
    INTO #P FROM #PlayerJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [GameID] nvarchar(200), [SeatID] nvarchar(3), [PlayerID] nvarchar(max), [PlayerType] nvarchar(5), [PlayerPosition] int, [TotalQuota] int, [TricksWon] int, [TricksVsQuota] int, [QuotasMet] int, [QuotasExceeded] int, [QuotasMissed] int, [PlucksEarned] int, [PlucksAgainst] int, [PlucksAttempted] int, [PlucksSuccessful] int, [PlucksFailed] int, [PlucksNoLegalSuit] int, [PlucksUnused] int, [NetScore] int, [DealerCount] int, [WinFlag] bit, [FinishPosition] int
    ) v;
    IF (SELECT COUNT(*) FROM #PlayerJson)<>3 OR (SELECT COUNT(*) FROM #M CROSS APPLY OPENJSON(Players))<>3
        OR EXISTS(SELECT 1 FROM #P p CROSS JOIN #M m LEFT JOIN #Seats s ON s.Pos=p.Pos
           WHERE p.GameID<>m.ClientGameID OR s.SeatID IS NULL OR p.SeatID<>s.SeatID OR p.PlayerPosition<>p.Pos OR p.PlayerType<>CASE WHEN p.Pos=2 THEN 'human' ELSE 'ai' END)
        OR EXISTS(SELECT 1 FROM #M m CROSS APPLY OPENJSON(m.ThresholdReachedSeats) a WHERE a.[type]<>1 OR a.[value] COLLATE Latin1_General_100_BIN2 NOT IN(SELECT SeatID FROM #Seats))
        OR EXISTS(SELECT 1 FROM #M m CROSS APPLY OPENJSON(m.ThresholdReachedSeats) a GROUP BY a.[value] COLLATE Latin1_General_100_BIN2 HAVING COUNT(*)>1)
    BEGIN
        THROW 51012, 'Invalid match seats, unauthenticated identity or threshold seats.', 1;
    END;
    -- Recalculate cumulative scores; use explicitly supplied prior totals only for legacy data.
    SELECT hp.HandNumber,hp.SeatID,
      COALESCE(pr.PriorEarned,0)+SUM(hp.PlucksEarned) OVER(PARTITION BY hp.SeatID ORDER BY hp.HandNumber ROWS UNBOUNDED PRECEDING) Earned,
      COALESCE(pr.PriorAgainst,0)+SUM(hp.PlucksAgainst) OVER(PARTITION BY hp.SeatID ORDER BY hp.HandNumber ROWS UNBOUNDED PRECEDING) Against
    INTO #Running FROM #HP hp JOIN #Seats s ON s.SeatID=hp.SeatID LEFT JOIN #Prior pr ON pr.Pos=s.Pos
    WHERE hp.TricksWon IS NOT NULL;
    IF EXISTS(SELECT 1 FROM #Running r JOIN #HP hp ON hp.HandNumber=r.HandNumber AND hp.SeatID=r.SeatID CROSS JOIN #M m WHERE m.GameType='arena' AND (r.Earned<>hp.CumulativeEarned OR r.Against<>hp.CumulativeAgainst))
    BEGIN
        THROW 51012, 'Cumulative hand score does not reconcile.', 1;
    END;
    SELECT r.HandNumber,MAX(r.Against) MaxAgainst,MAX(r.Earned-r.Against) MaxNet INTO #Ends FROM #Running r GROUP BY r.HandNumber;
    ALTER TABLE #Ends ADD Leaders int NULL;
    UPDATE e SET Leaders=(SELECT COUNT(*) FROM #Running r WHERE r.HandNumber=e.HandNumber AND r.Earned-r.Against=e.MaxNet) FROM #Ends e;
    IF EXISTS(SELECT 1 FROM #Ends e CROSS JOIN #M m WHERE m.GameType='arena' AND e.MaxAgainst>=m.GameThreshold AND e.Leaders=1 AND (e.HandNumber<m.TotalHands OR m.CurrentHand IS NOT NULL OR m.GameStatus<>'completed'))
      OR EXISTS(SELECT 1 FROM #H h JOIN #Ends e ON e.HandNumber=h.HandNumber-1 CROSS JOIN #M m
        WHERE m.GameType='arena' AND (h.IsTiebreakerHand IS NULL OR h.IsTiebreakerHand<>CASE WHEN e.MaxAgainst>=m.GameThreshold AND e.Leaders>1 THEN 1 ELSE 0 END))
      OR EXISTS(SELECT 1 FROM #H h WHERE h.HandNumber=1 AND h.IsTiebreakerHand=1)
    BEGIN
        THROW 51012, 'Match continued after terminal win or incorrect tiebreak flag.', 1;
    END;
    SELECT s.SeatID, s.Pos, pr.PriorEarned,pr.PriorAgainst,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.TotalQuota,0) END TotalQuota,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.TricksWon,0) END TricksWon,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.QuotasMet,0) END QuotasMet,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.QuotasExceeded,0) END QuotasExceeded,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.QuotasMissed,0) END QuotasMissed,
      CASE WHEN m.PriorCompletedHands=0 THEN COALESCE(f.DealerCount,0) END DealerCount,
      CASE WHEN m.GameType='arena' THEN COALESCE(pr.PriorEarned,0)+COALESCE(f.Earned,0) WHEN m.PriorCompletedHands=0 THEN COALESCE(f.Earned,0) END PlucksEarned,
      CASE WHEN m.GameType='arena' THEN COALESCE(pr.PriorAgainst,0)+COALESCE(f.Against,0) WHEN m.PriorCompletedHands=0 THEN COALESCE(f.Against,0) END PlucksAgainst,
      CASE WHEN m.StatisticsCoverage='complete' THEN COALESCE(x.Attempts,0) END PlucksAttempted,
      CASE WHEN m.StatisticsCoverage='complete' THEN COALESCE(x.Successes,0) END PlucksSuccessful,
      CASE WHEN m.StatisticsCoverage='complete' THEN COALESCE(x.Failures,0) END PlucksFailed,
      CASE WHEN m.StatisticsCoverage='complete' THEN COALESCE(x.NoLegal,0) END PlucksNoLegalSuit,
      CASE WHEN m.StatisticsCoverage='complete' THEN COALESCE(f.Earned,0)-COALESCE(x.Events,0) END PlucksUnused,
      CONVERT(bit,CASE WHEN m.WinningSeatID IS NOT NULL THEN CASE WHEN m.WinningSeatID=s.SeatID THEN 1 ELSE 0 END END) WinFlag,
      CONVERT(bit,CASE WHEN m.WinningSeatID IS NOT NULL AND COALESCE(pr.PriorAgainst,0)+COALESCE(f.Against,0)>=m.GameThreshold THEN 1 ELSE 0 END) ThresholdReached
    INTO #Expected FROM #Seats s CROSS JOIN #M m LEFT JOIN #Prior pr ON pr.Pos=s.Pos
    OUTER APPLY (SELECT SUM(Quota) TotalQuota,SUM(TricksWon) TricksWon,SUM(PlucksEarned) Earned,SUM(PlucksAgainst) Against,
        SUM(CASE WHEN TricksVsQuota=0 THEN 1 ELSE 0 END) QuotasMet,SUM(CASE WHEN TricksVsQuota>0 THEN 1 ELSE 0 END) QuotasExceeded,
        SUM(CASE WHEN TricksVsQuota<0 THEN 1 ELSE 0 END) QuotasMissed,SUM(CASE WHEN DealerPosition='dealer' THEN 1 ELSE 0 END) DealerCount
        FROM #HP hp WHERE hp.SeatID=s.SeatID AND hp.TricksWon IS NOT NULL) f
    OUTER APPLY (SELECT COUNT(*) Events,SUM(CASE WHEN RequestedSuit IS NOT NULL THEN 1 ELSE 0 END) Attempts,
        SUM(CASE WHEN Result='success' THEN 1 ELSE 0 END) Successes,SUM(CASE WHEN RequestedSuit IS NOT NULL AND Result<>'success' THEN 1 ELSE 0 END) Failures,
        SUM(CASE WHEN Result='no_legal_suit' THEN 1 ELSE 0 END) NoLegal FROM #X xe WHERE xe.PluckerSeatID=s.SeatID) x;
    ALTER TABLE #Expected ADD NetScore int NULL,FinishPosition int NULL;
    UPDATE #Expected SET NetScore=PlucksEarned-PlucksAgainst;
    UPDATE e SET FinishPosition=CASE WHEN e.WinFlag IS NOT NULL THEN 1+(SELECT COUNT(*) FROM #Expected b WHERE b.NetScore>e.NetScore) END FROM #Expected e;
    IF EXISTS(SELECT SeatID,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,DealerCount,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,WinFlag,NetScore,FinishPosition FROM #P EXCEPT SELECT SeatID,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,DealerCount,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,WinFlag,NetScore,FinishPosition FROM #Expected)
      OR EXISTS(SELECT 1 FROM #P WHERE ISNULL(TricksVsQuota,-2147483648)<>ISNULL(NetScore,-2147483648))
      OR EXISTS(SELECT 1 FROM #Expected WHERE PlucksUnused<0)
      OR EXISTS(SELECT 1 FROM #M m WHERE m.WinningSeatID IS NOT NULL AND ((SELECT COUNT(*) FROM #Expected WHERE FinishPosition=1)<>1 OR NOT EXISTS(SELECT 1 FROM #Expected WHERE SeatID=m.WinningSeatID AND FinishPosition=1) OR NOT EXISTS(SELECT 1 FROM #Expected WHERE ThresholdReached=1)))
      OR EXISTS(SELECT SeatID FROM #Expected WHERE ThresholdReached=1 EXCEPT SELECT a.[value] COLLATE Latin1_General_100_BIN2 FROM #M CROSS APPLY OPENJSON(ThresholdReachedSeats) a)
      OR EXISTS(SELECT a.[value] COLLATE Latin1_General_100_BIN2 FROM #M CROSS APPLY OPENJSON(ThresholdReachedSeats) a EXCEPT SELECT SeatID FROM #Expected WHERE ThresholdReached=1)
    BEGIN
        THROW 51012, 'Match aggregate scores, winner or threshold seats disagree with hands.', 1;
    END;
    ALTER TABLE #P ADD PriorEarned int NULL,PriorAgainst int NULL,ThresholdReached bit NULL;
    UPDATE p SET PriorEarned=e.PriorEarned,PriorAgainst=e.PriorAgainst,ThresholdReached=e.ThresholdReached FROM #P p JOIN #Expected e ON e.SeatID=p.SeatID;
    SELECT a.[value] Doc,CONVERT(int,a.[key])+1 PauseNumber INTO #PauseJson FROM #M CROSS APPLY OPENJSON(Pauses) a WHERE a.[type]=5;
    -- Validate shape, types, required properties, and lengths before conversion: Pause.
    -- Task 15: reject unknown and duplicate keys in #PauseJson.
    IF EXISTS (SELECT 1 FROM #PauseJson j CROSS APPLY OPENJSON(j.Doc) a WHERE a.[key] COLLATE Latin1_General_100_BIN2 NOT IN (N'Reason',N'At',N'ActiveMs',N'PausedBySeatID',N'ResumedAt',N'ResumedActiveMs'))
        THROW 51012,'Unknown journal field.',1;
    IF EXISTS (
        SELECT 1 FROM #PauseJson AS j
        CROSS JOIN (VALUES
            (N'Reason',1,0,400),
            (N'At',1,0,0),
            (N'ActiveMs',2,0,0),
            (N'PausedBySeatID',1,1,3),
            (N'ResumedAt',1,1,0),
            (N'ResumedActiveMs',2,1,0)
        ) AS expected(FieldName, JsonType, Nullable, MaxChars)
        OUTER APPLY (SELECT COUNT(*) AS N, MIN([type]) AS T, MAX(COALESCE(DATALENGTH([value]),0)) AS L
                     FROM OPENJSON(j.Doc) WHERE [key] COLLATE Latin1_General_100_BIN2 = expected.FieldName COLLATE Latin1_General_100_BIN2) AS a
        WHERE a.N<>1 OR (a.T<>expected.JsonType AND NOT(a.T=0 AND expected.Nullable=1))
           OR (expected.MaxChars>0 AND a.L>2*expected.MaxChars)
    )
    BEGIN
        THROW 51012, 'Invalid Pause JSON fields, types or length.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #PauseJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'ActiveMs',N'ResumedActiveMs')
          AND a.[type]<>0 AND (a.[value] LIKE '%[^0-9-]%' OR TRY_CONVERT(bigint,a.[value]) IS NULL))
    BEGIN
        THROW 51012, 'Noninteger or overflowing Pause number.', 1;
    END;
    IF EXISTS (SELECT 1 FROM #PauseJson j CROSS APPLY OPENJSON(j.Doc) a
        WHERE a.[key] COLLATE Latin1_General_100_BIN2 IN (N'At',N'ResumedAt')
          AND a.[type]<>0 AND (DATALENGTH(a.[value])<>48 OR RIGHT(a.[value],1)<>'Z'
          OR TRY_CONVERT(datetimeoffset(3),a.[value],127) IS NULL))
    BEGIN
        THROW 51012, 'Invalid Pause UTC timestamp.', 1;
    END;
    SELECT j.PauseNumber,v.[Reason] COLLATE Latin1_General_100_BIN2 AS [Reason], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[At],127)) AS [PausedDateTime], v.[ActiveMs] AS [ActiveMs], v.[PausedBySeatID] COLLATE Latin1_General_100_BIN2 AS [PausedBySeatID], CONVERT(datetime2(3),CONVERT(datetimeoffset(3),v.[ResumedAt],127)) AS [ResumedDateTime], v.[ResumedActiveMs] AS [ResumedActiveMs]
    INTO #Pause FROM #PauseJson j
    CROSS APPLY OPENJSON(j.Doc) WITH (
        [Reason] nvarchar(400), [At] nvarchar(40), [ActiveMs] bigint, [PausedBySeatID] nvarchar(3), [ResumedAt] nvarchar(40), [ResumedActiveMs] bigint
    ) v;
    IF (SELECT COUNT(*) FROM #Pause)<>(SELECT COUNT(*) FROM #M CROSS APPLY OPENJSON(Pauses))
      OR EXISTS(SELECT 1 FROM #Pause p CROSS JOIN #M m WHERE LEN(p.Reason)=0 OR p.ActiveMs<0 OR p.ActiveMs>m.ActivePlayMs OR p.PausedDateTime<m.StartDateTime OR p.PausedDateTime>m.EndDateTime)
      OR EXISTS(SELECT 1 FROM #Pause p JOIN #Pause q ON q.PauseNumber=p.PauseNumber+1 WHERE q.ActiveMs<p.ActiveMs OR q.PausedDateTime<p.PausedDateTime)
      OR EXISTS(SELECT 1 FROM #M m WHERE (m.StatisticsCoverage='complete' AND m.PauseCount<>(SELECT COUNT(*) FROM #Pause)) OR
        m.TotalTricks<>m.CompletedHandTricks+COALESCE((SELECT SUM(h.PriorResolvedTricks) FROM #H h WHERE h.Completed=0),0)+(SELECT COUNT(*) FROM #T t JOIN #H h ON h.HandNumber=t.HandNumber WHERE h.Completed=0)
        OR (m.GameType='arena' AND m.StatisticsCoverage='complete' AND (m.TiebreakerHands IS NULL OR m.TiebreakerHands<>(SELECT COUNT(*) FROM #H WHERE Completed=1 AND IsTiebreakerHand=1)))
        OR (m.EndDateTime IS NOT NULL AND m.StartDateTime IS NOT NULL AND m.ElapsedSeconds<>CASE WHEN DATEDIFF_BIG(millisecond,m.StartDateTime,m.EndDateTime)>m.ActivePlayMs THEN DATEDIFF_BIG(millisecond,m.StartDateTime,m.EndDateTime)/1000.0 ELSE m.ActivePlaySeconds END))
    BEGIN
        THROW 51012, 'Pause history, elapsed time or match counts disagree.', 1;
    END;
    SELECT s.SeatID,a.[value] COLLATE Latin1_General_100_BIN2 CardCode INTO #Pick FROM #M CROSS APPLY OPENJSON(InitialPick) a JOIN #Seats s ON LOWER(s.SeatID)=a.[key] COLLATE Latin1_General_100_BIN2 WHERE a.[type]=1;
    IF EXISTS(SELECT 1 FROM #M m WHERE m.InitialPick IS NOT NULL AND ((SELECT COUNT(*) FROM OPENJSON(m.InitialPick))<>3 OR (SELECT COUNT(*) FROM #Pick)<>3))
      OR EXISTS(SELECT 1 FROM #Pick p LEFT JOIN #Deck d ON d.CardCode=p.CardCode WHERE d.Suit IS NULL OR DATALENGTH(d.CardCode)<>DATALENGTH(p.CardCode))
      OR EXISTS(SELECT 1 FROM #Pick GROUP BY SeatID HAVING COUNT(*)>1)
      OR EXISTS(SELECT 1 FROM #Pick GROUP BY CardCode HAVING COUNT(*)>1)
      OR EXISTS(SELECT 1 FROM #M m JOIN #Pick p ON p.SeatID=m.InitialDealerSeatID JOIN #Deck d ON d.CardCode=p.CardCode
        WHERE EXISTS(SELECT 1 FROM #Pick q JOIN #Deck e ON e.CardCode=q.CardCode WHERE q.SeatID<>p.SeatID AND e.RankValue<=d.RankValue))
      OR EXISTS(SELECT 1 FROM #M m WHERE m.InitialDealerSeatID IS NOT NULL AND m.InitialDealerSeatID NOT IN(SELECT SeatID FROM #Seats))
    BEGIN
        THROW 51012, 'Invalid original dealer draw.', 1;
    END;
    -- Timing metadata comes from a client journal, not a trusted player identity.
    -- Require paired timestamps, bounded intervals, and explicit coverage.
    IF EXISTS (SELECT 1 FROM #M WHERE TimingCoverage NOT IN ('complete','partial','unavailable') OR ActivePlayMs>9007199254740991)
       OR EXISTS(SELECT 1 FROM #H h CROSS JOIN #M m WHERE h.TimingCoverage NOT IN ('complete','partial','unavailable')
          OR (h.TrumpDecisionStartedActiveMs IS NULL AND h.TrumpDecisionEndedActiveMs IS NOT NULL)
          OR (h.TrumpDecisionStartedActiveMs IS NOT NULL AND h.TrumpDecisionEndedActiveMs IS NULL)
          OR (h.TrumpDecisionStartedActiveMs IS NOT NULL AND h.TrumpSuit IS NULL)
          OR h.TrumpDecisionStartedActiveMs<COALESCE(h.StartActiveMs,0)
          OR h.TrumpDecisionEndedActiveMs<h.TrumpDecisionStartedActiveMs
          OR h.TrumpDecisionEndedActiveMs>COALESCE(h.StartActiveMs+h.ActivePlayMs,m.ActivePlayMs))
       OR EXISTS(SELECT 1 FROM #TP p JOIN #H h ON h.HandNumber=p.HandNumber JOIN #T t ON t.HandNumber=p.HandNumber AND t.TrickNumber=p.TrickNumber
          WHERE (p.TurnStartedActiveMs IS NULL AND p.CardPlayedActiveMs IS NOT NULL)
          OR (p.TurnStartedActiveMs IS NOT NULL AND p.CardPlayedActiveMs IS NULL)
          OR p.TurnStartedActiveMs<COALESCE(h.StartActiveMs,0) OR p.CardPlayedActiveMs<p.TurnStartedActiveMs
          OR p.CardPlayedActiveMs>t.ActiveMs
          OR p.LegalCardCount NOT BETWEEN 1 AND 18-p.TrickNumber
          OR (p.TrickNumber=1 AND p.PlayNumber=1 AND p.LegalCardCount<>1))
       OR EXISTS(SELECT 1 FROM #X x JOIN #H h ON h.HandNumber=x.HandNumber
          WHERE (x.DecisionStartedActiveMs IS NULL AND x.DecisionEndedActiveMs IS NOT NULL)
          OR (x.DecisionStartedActiveMs IS NOT NULL AND x.DecisionEndedActiveMs IS NULL)
          OR x.DecisionStartedActiveMs<COALESCE(h.StartActiveMs,0)
          OR x.DecisionEndedActiveMs<x.DecisionStartedActiveMs OR x.DecisionEndedActiveMs<>x.ActiveMs)
       OR EXISTS(SELECT 1 FROM #Pause p CROSS JOIN #M m
          WHERE (p.PausedBySeatID IS NOT NULL AND (p.PausedBySeatID<>'YOU' OR p.Reason<>N'You paused the game.'))
          OR (p.ResumedDateTime IS NULL AND p.ResumedActiveMs IS NOT NULL)
          OR (p.ResumedDateTime IS NOT NULL AND p.ResumedActiveMs IS NULL)
          OR p.ResumedActiveMs<>p.ActiveMs OR p.ResumedDateTime<p.PausedDateTime OR p.ResumedDateTime>m.EndDateTime)
       OR EXISTS(SELECT 1 FROM #Pause p JOIN #Pause q ON q.PauseNumber=p.PauseNumber+1 WHERE p.ResumedDateTime>q.PausedDateTime)
       THROW 51012,'Invalid Task 15 timing, legal card count or pause information.',1;

    -- Resolved plays and settled plucks are canonical. The incomplete trick and
    -- voided/undone actions never become false resolved events.
    SELECT x.HandNumber,x.PluckerSeatID SeatID,0 Stage,CONVERT(int,x.ExchangeNumber) Seq,
           x.DecisionStartedActiveMs Started,x.DecisionEndedActiveMs Ended,x.ActiveMs Anchor
    INTO #Decision FROM #X x
    UNION ALL SELECT h.HandNumber,h.DealerSeatID,1,0,h.TrumpDecisionStartedActiveMs,h.TrumpDecisionEndedActiveMs,h.TrumpDecisionEndedActiveMs FROM #H h WHERE h.TrumpSuit IS NOT NULL
    UNION ALL SELECT p.HandNumber,p.SeatID,2,p.TrickNumber*3+p.PlayNumber,p.TurnStartedActiveMs,p.CardPlayedActiveMs,
           CASE WHEN p.PlayNumber=3 THEN t.ActiveMs ELSE p.CardPlayedActiveMs END
      FROM #TP p JOIN #T t ON t.HandNumber=p.HandNumber AND t.TrickNumber=p.TrickNumber;
    IF EXISTS(SELECT 1 FROM
        (SELECT *,MAX(Anchor) OVER(ORDER BY HandNumber,Stage,Seq ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) PriorEnd
         FROM #Decision) d WHERE d.Started<d.PriorEnd)
       THROW 51012,'Overlapping or out-of-order decision intervals.',1;

    -- Timing completeness is independent of scoring/statistics completeness.
    IF EXISTS(SELECT 1 FROM #H h WHERE h.TimingCoverage <>
      CASE WHEN h.StatisticsCoverage='complete'
           AND NOT EXISTS(SELECT 1 FROM #Decision d WHERE d.HandNumber=h.HandNumber AND d.Started IS NULL)
           AND NOT EXISTS(SELECT 1 FROM #TP p WHERE p.HandNumber=h.HandNumber AND p.LegalCardCount IS NULL) THEN 'complete'
           WHEN EXISTS(SELECT 1 FROM #Decision d WHERE d.HandNumber=h.HandNumber AND d.Started IS NOT NULL) THEN 'partial'
           ELSE 'unavailable' END)
       OR EXISTS(SELECT 1 FROM #M m WHERE m.TimingCoverage <>
        CASE WHEN m.StatisticsCoverage='complete' AND NOT EXISTS(SELECT 1 FROM #H WHERE TimingCoverage<>'complete')
             AND NOT EXISTS(SELECT 1 FROM #Pause p WHERE p.ResumedDateTime IS NULL AND (p.PauseNumber<(SELECT MAX(PauseNumber) FROM #Pause) OR m.GameStatus='completed' OR p.ActiveMs<>m.ActivePlayMs)) THEN 'complete'
             WHEN EXISTS(SELECT 1 FROM #H WHERE TimingCoverage<>'unavailable') OR EXISTS(SELECT 1 FROM #Pause WHERE ResumedDateTime IS NOT NULL) THEN 'partial'
             ELSE 'unavailable' END)
       THROW 51012,'Timing coverage does not match observed facts.',1;

    -- Complete sums count only accepted final decisions (no animation, pause,
    -- or time spent on undone cards). Partial coverage stays NULL.
    ALTER TABLE #HP ADD ActiveParticipationMs bigint NULL;
    UPDATE hp SET ActiveParticipationMs=CASE WHEN h.TimingCoverage='complete' THEN COALESCE(a.KnownMs,0) END
      FROM #HP hp JOIN #H h ON h.HandNumber=hp.HandNumber
      OUTER APPLY(SELECT SUM(d.Ended-d.Started) KnownMs FROM #Decision d WHERE d.HandNumber=hp.HandNumber AND d.SeatID=hp.SeatID) a;
    ALTER TABLE #P ADD ActiveParticipationMs bigint NULL;
    UPDATE p SET ActiveParticipationMs=CASE WHEN m.TimingCoverage='complete' THEN COALESCE(a.KnownMs,0) END
      FROM #P p CROSS JOIN #M m OUTER APPLY(SELECT SUM(d.Ended-d.Started) KnownMs FROM #Decision d WHERE d.SeatID=p.SeatID) a;

    -- Validate before opening a write transaction. Existing snapshots are immutable.
    IF @@TRANCOUNT=0
    BEGIN
      BEGIN TRANSACTION;
      SET @OwnTransaction=1;
    END
    ELSE
    BEGIN
      SAVE TRANSACTION PluckImport15;
      SET @Savepoint=1;
    END;
    SELECT @MatchID=m.MatchID FROM dbo.PluckMatches m WITH(UPDLOCK,HOLDLOCK)
      JOIN #M j ON m.GameType=j.GameType AND m.ClientGameID=j.ClientGameID;
    IF @MatchID IS NOT NULL
    BEGIN
    IF EXISTS(SELECT ClientGameID,SchemaVersion,EngineVersion,GameType,GameMode,GameStatus,GameThreshold,AIDifficulty,InitialDealerSeatID,WinningSeatID,StartDateTime,EndDateTime,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason,PriorCompletedHands,RankEligible,TimingCoverage FROM #M EXCEPT SELECT ClientGameID,SchemaVersion,EngineVersion COLLATE Latin1_General_100_BIN2,GameType,GameMode,GameStatus,GameThreshold,AIDifficulty,InitialDealerSeatID,WinningSeatID,StartDateTime,EndDateTime,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason COLLATE Latin1_General_100_BIN2,PriorCompletedHands,RankEligible,TimingCoverage FROM dbo.PluckMatches WHERE MatchID=@MatchID)
      OR EXISTS(SELECT ClientGameID,SchemaVersion,EngineVersion COLLATE Latin1_General_100_BIN2,GameType,GameMode,GameStatus,GameThreshold,AIDifficulty,InitialDealerSeatID,WinningSeatID,StartDateTime,EndDateTime,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason COLLATE Latin1_General_100_BIN2,PriorCompletedHands,RankEligible,TimingCoverage FROM dbo.PluckMatches WHERE MatchID=@MatchID EXCEPT SELECT ClientGameID,SchemaVersion,EngineVersion,GameType,GameMode,GameStatus,GameThreshold,AIDifficulty,InitialDealerSeatID,WinningSeatID,StartDateTime,EndDateTime,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason,PriorCompletedHands,RankEligible,TimingCoverage FROM #M)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckMatches.', 1;
    END;
    IF EXISTS(SELECT SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs FROM #P EXCEPT SELECT SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs FROM dbo.PluckMatchPlayers WHERE MatchID=@MatchID)
      OR EXISTS(SELECT SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs FROM dbo.PluckMatchPlayers WHERE MatchID=@MatchID EXCEPT SELECT SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs FROM #P)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckMatchPlayers.', 1;
    END;
    IF EXISTS(SELECT HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs FROM #H EXCEPT SELECT HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs FROM dbo.PluckHands WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs FROM dbo.PluckHands WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs FROM #H)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckHands.', 1;
    END;
    IF EXISTS(SELECT HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs FROM #HP EXCEPT SELECT HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs FROM dbo.PluckHandPlayers WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs FROM dbo.PluckHandPlayers WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs FROM #HP)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckHandPlayers.', 1;
    END;
    IF EXISTS(SELECT HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs FROM #T EXCEPT SELECT HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs FROM dbo.PluckTricks WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs FROM dbo.PluckTricks WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs FROM #T)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckTricks.', 1;
    END;
    IF EXISTS(SELECT HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount FROM #TP EXCEPT SELECT HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount FROM dbo.PluckTrickPlays WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount FROM dbo.PluckTrickPlays WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount FROM #TP)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckTrickPlays.', 1;
    END;
    IF EXISTS(SELECT HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs FROM #X EXCEPT SELECT HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason COLLATE Latin1_General_100_BIN2,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs FROM dbo.PluckExchanges WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason COLLATE Latin1_General_100_BIN2,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs FROM dbo.PluckExchanges WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs FROM #X)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckExchanges.', 1;
    END;
    IF EXISTS(SELECT HandNumber,CardStage,CardCode,SeatID,CardPosition FROM #C EXCEPT SELECT HandNumber,CardStage,CardCode,SeatID,CardPosition FROM dbo.PluckHandCards WHERE MatchID=@MatchID)
      OR EXISTS(SELECT HandNumber,CardStage,CardCode,SeatID,CardPosition FROM dbo.PluckHandCards WHERE MatchID=@MatchID EXCEPT SELECT HandNumber,CardStage,CardCode,SeatID,CardPosition FROM #C)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckHandCards.', 1;
    END;
    IF EXISTS(SELECT PauseNumber,Reason,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs FROM #Pause EXCEPT SELECT PauseNumber,Reason COLLATE Latin1_General_100_BIN2,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs FROM dbo.PluckMatchPauses WHERE MatchID=@MatchID)
      OR EXISTS(SELECT PauseNumber,Reason COLLATE Latin1_General_100_BIN2,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs FROM dbo.PluckMatchPauses WHERE MatchID=@MatchID EXCEPT SELECT PauseNumber,Reason,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs FROM #Pause)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckMatchPauses.', 1;
    END;
    IF EXISTS(SELECT SeatID,CardCode FROM #Pick EXCEPT SELECT SeatID,CardCode FROM dbo.PluckMatchInitialPick WHERE MatchID=@MatchID)
      OR EXISTS(SELECT SeatID,CardCode FROM dbo.PluckMatchInitialPick WHERE MatchID=@MatchID EXCEPT SELECT SeatID,CardCode FROM #Pick)
    BEGIN
        THROW 51012, 'Conflicting existing snapshot: PluckMatchInitialPick.', 1;
    END;
      SET @ImportStatus='DUPLICATE';
      IF @OwnTransaction=1 COMMIT TRANSACTION;
      SELECT @ImportStatus ImportStatus,@MatchID MatchID;
      RETURN 0;
    END;
    IF @Apply=0
    BEGIN
      IF @OwnTransaction=1 ROLLBACK TRANSACTION;
      ELSE ROLLBACK TRANSACTION PluckImport15;
      SET @ImportStatus='PREVIEW_OK';
      SELECT @ImportStatus ImportStatus,@MatchID MatchID;
      RETURN 0;
    END;
    INSERT dbo.PluckMatches (ClientGameID,SchemaVersion,EngineVersion,GameType,GameMode,GameStatus,GameThreshold,AIDifficulty,InitialDealerSeatID,WinningSeatID,StartDateTime,EndDateTime,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason,PriorCompletedHands,RankEligible,TimingCoverage) SELECT ClientGameID,SchemaVersion,EngineVersion,GameType,GameMode,'in_progress',GameThreshold,AIDifficulty,NULL,NULL,StartDateTime,NULL,ActivePlayMs,ElapsedSeconds,PauseCount,TotalHands,TotalTricks,TiebreakerHands,StatisticsCoverage,PartialReason,PriorCompletedHands,RankEligible,TimingCoverage FROM #M;
    SET @MatchID=CONVERT(bigint,SCOPE_IDENTITY());
    INSERT dbo.PluckMatchPlayers (MatchID,SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs) SELECT @MatchID,SeatID,PlayerType,PlayerPosition,TotalQuota,TricksWon,QuotasMet,QuotasExceeded,QuotasMissed,PlucksEarned,PlucksAgainst,PlucksAttempted,PlucksSuccessful,PlucksFailed,PlucksNoLegalSuit,PlucksUnused,DealerCount,PriorEarned,PriorAgainst,WinFlag,FinishPosition,ThresholdReached,ActiveParticipationMs FROM #P;
    INSERT dbo.PluckHands (MatchID,HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs) SELECT @MatchID,HandNumber,DealerSeatID,IsTiebreakerHand,TrumpSuit,OpeningLeaderSeatID,StartDateTime,StartActiveMs,EndDateTime,ActivePlayMs,StatisticsCoverage,PriorResolvedTricks,TrumpOpen,Completed,TimingCoverage,TrumpDecisionStartedActiveMs,TrumpDecisionEndedActiveMs FROM #H;
    INSERT dbo.PluckHandPlayers (MatchID,HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs) SELECT @MatchID,HandNumber,SeatID,DealerPosition,Quota,TricksWon,CumulativeEarned,CumulativeAgainst,ActiveParticipationMs FROM #HP;
    INSERT dbo.PluckTricks (MatchID,HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs) SELECT @MatchID,HandNumber,TrickNumber,LeadingSeatID,LeadSuit,TrumpSuit,TrumpOpenBefore,TrumpOpenAfter,WinningSeatID,WinningCard,ActiveMs FROM #T;
    INSERT dbo.PluckTrickPlays (MatchID,HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount) SELECT @MatchID,HandNumber,TrickNumber,PlayNumber,SeatID,CardCode,TurnStartedActiveMs,CardPlayedActiveMs,LegalCardCount FROM #TP;
    INSERT dbo.PluckExchanges (MatchID,HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs) SELECT @MatchID,HandNumber,ExchangeNumber,SourceHandNumber,PluckerSeatID,PluckeeSeatID,RequestedSuit,CardSurrendered,CardReturned,Result,Reason,ActiveMs,DecisionStartedActiveMs,DecisionEndedActiveMs FROM #X;
    INSERT dbo.PluckHandCards (MatchID,HandNumber,CardStage,CardCode,SeatID,CardPosition) SELECT @MatchID,HandNumber,CardStage,CardCode,SeatID,CardPosition FROM #C;
    INSERT dbo.PluckMatchPauses (MatchID,PauseNumber,Reason,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs) SELECT @MatchID,PauseNumber,Reason,PausedDateTime,ActiveMs,PausedBySeatID,ResumedDateTime,ResumedActiveMs FROM #Pause;
    INSERT dbo.PluckMatchInitialPick (MatchID,SeatID,CardCode) SELECT @MatchID,SeatID,CardCode FROM #Pick;
    UPDATE m SET GameStatus=j.GameStatus,InitialDealerSeatID=j.InitialDealerSeatID,WinningSeatID=j.WinningSeatID,EndDateTime=j.EndDateTime
      FROM dbo.PluckMatches m CROSS JOIN #M j WHERE m.MatchID=@MatchID;
    IF @OwnTransaction=1 COMMIT TRANSACTION;
    SET @ImportStatus='IMPORTED';
    SELECT @ImportStatus ImportStatus,@MatchID MatchID;
    RETURN 0;
    END TRY
    BEGIN CATCH
      IF @OwnTransaction=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
      ELSE IF @Savepoint=1 AND XACT_STATE()=1 ROLLBACK TRANSACTION PluckImport15;
      SET @MatchID=NULL;
      SET @ImportStatus='REJECTED';
      THROW;
    END CATCH;
END;
GO
CREATE VIEW dbo.vw_PluckPlayerTimingByHand
AS
SELECT hp.MatchID,hp.HandNumber,hp.SeatID,mp.PlayerID,mp.PlayerType,m.GameType,m.GameMode,m.GameStatus,m.GameThreshold,m.AIDifficulty,
       h.Completed,h.StatisticsCoverage,COALESCE(h.TimingCoverage,'unavailable') TimingCoverage,
       hp.DealerPosition,hp.Quota,hp.TricksWon,hp.TricksVsQuota,hp.PlucksEarned,hp.PlucksAgainst,
       hp.CumulativeEarned,hp.CumulativeAgainst,hp.CumulativeNetScore,
       c.ObservedCardPlays,c.TimedCardPlays,c.ObservedTricksWon,c.ObservedCardPlays-c.ObservedTricksWon ObservedTricksLost,
       c.TricksLed,c.TricksWonLeading,c.TricksWonFollowing,c.ForcedPlays,c.ChoicePlays,c.UnknownLegalCount,
       c.CardDecisionMs,c.CardDecisionAvgMs,c.CardDecisionMinMs,c.CardDecisionMaxMs,
       c.TimedForcedPlays,c.ForcedDecisionMs,c.ForcedDecisionAvgMs,c.TimedChoicePlays,c.ChoiceDecisionMs,c.ChoiceDecisionAvgMs,
       x.PlucksAttempted,x.PlucksSuccessful,x.PlucksFailed,x.PlucksNoLegalSuit,x.TimedPlucks,x.PluckDecisionMs,x.PluckDecisionAvgMs,x.PluckDecisionMinMs,x.PluckDecisionMaxMs,
       y.PlucksTargeted,y.PlucksSufferedActual,
       CASE WHEN h.DealerSeatID=hp.SeatID THEN h.TrumpSuit END TrumpSelected,
       CASE WHEN h.DealerSeatID=hp.SeatID THEN h.TrumpDecisionMs END TrumpDecisionMs,
       CASE WHEN h.DealerSeatID=hp.SeatID AND h.TrumpDecisionMs IS NOT NULL THEN 1 ELSE 0 END TimedTrumpSelections,
       CASE WHEN c.TimedCardPlays+x.TimedPlucks+CASE WHEN h.DealerSeatID=hp.SeatID AND h.TrumpDecisionMs IS NOT NULL THEN 1 ELSE 0 END=0
         THEN NULL ELSE COALESCE(c.CardDecisionMs,0)+COALESCE(x.PluckDecisionMs,0)+COALESCE(CASE WHEN h.DealerSeatID=hp.SeatID THEN h.TrumpDecisionMs END,0) END KnownDecisionMs,
       hp.ActiveParticipationMs,h.ActivePlayMs HandActivePlayMs
FROM dbo.PluckHandPlayers hp JOIN dbo.PluckHands h ON h.MatchID=hp.MatchID AND h.HandNumber=hp.HandNumber
JOIN dbo.PluckMatchPlayers mp ON mp.MatchID=hp.MatchID AND mp.SeatID=hp.SeatID
JOIN dbo.PluckMatches m ON m.MatchID=hp.MatchID
OUTER APPLY(SELECT COUNT_BIG(*) ObservedCardPlays,COUNT_BIG(p.DecisionMs) TimedCardPlays,
  COUNT_BIG(CASE WHEN t.WinningSeatID=p.SeatID THEN 1 END) ObservedTricksWon,
  COUNT_BIG(CASE WHEN p.PlayNumber=1 THEN 1 END) TricksLed,
  COUNT_BIG(CASE WHEN p.PlayNumber=1 AND t.WinningSeatID=p.SeatID THEN 1 END) TricksWonLeading,
  COUNT_BIG(CASE WHEN p.PlayNumber>1 AND t.WinningSeatID=p.SeatID THEN 1 END) TricksWonFollowing,
  COUNT_BIG(CASE WHEN p.LegalCardCount=1 THEN 1 END) ForcedPlays,
  COUNT_BIG(CASE WHEN p.LegalCardCount>1 THEN 1 END) ChoicePlays,
  COUNT_BIG(CASE WHEN p.LegalCardCount IS NULL THEN 1 END) UnknownLegalCount,
  SUM(p.DecisionMs) CardDecisionMs,AVG(CONVERT(decimal(20,3),p.DecisionMs)) CardDecisionAvgMs,MIN(p.DecisionMs) CardDecisionMinMs,MAX(p.DecisionMs) CardDecisionMaxMs,
  COUNT_BIG(CASE WHEN p.LegalCardCount=1 THEN p.DecisionMs END) TimedForcedPlays,
  SUM(CASE WHEN p.LegalCardCount=1 THEN p.DecisionMs END) ForcedDecisionMs,
  AVG(CASE WHEN p.LegalCardCount=1 THEN CONVERT(decimal(20,3),p.DecisionMs) END) ForcedDecisionAvgMs,
  COUNT_BIG(CASE WHEN p.LegalCardCount>1 THEN p.DecisionMs END) TimedChoicePlays,
  SUM(CASE WHEN p.LegalCardCount>1 THEN p.DecisionMs END) ChoiceDecisionMs,
  AVG(CASE WHEN p.LegalCardCount>1 THEN CONVERT(decimal(20,3),p.DecisionMs) END) ChoiceDecisionAvgMs
  FROM dbo.PluckTrickPlays p JOIN dbo.PluckTricks t ON t.MatchID=p.MatchID AND t.HandNumber=p.HandNumber AND t.TrickNumber=p.TrickNumber
  WHERE p.MatchID=hp.MatchID AND p.HandNumber=hp.HandNumber AND p.SeatID=hp.SeatID) c
OUTER APPLY(SELECT COUNT_BIG(CASE WHEN RequestedSuit IS NOT NULL THEN 1 END) PlucksAttempted,
  COUNT_BIG(CASE WHEN Result='success' THEN 1 END) PlucksSuccessful,
  COUNT_BIG(CASE WHEN RequestedSuit IS NOT NULL AND Result<>'success' THEN 1 END) PlucksFailed,
  COUNT_BIG(CASE WHEN Result='no_legal_suit' THEN 1 END) PlucksNoLegalSuit,
  COUNT_BIG(DecisionMs) TimedPlucks,SUM(DecisionMs) PluckDecisionMs,AVG(CONVERT(decimal(20,3),DecisionMs)) PluckDecisionAvgMs,
  MIN(DecisionMs) PluckDecisionMinMs,MAX(DecisionMs) PluckDecisionMaxMs
  FROM dbo.PluckExchanges WHERE MatchID=hp.MatchID AND HandNumber=hp.HandNumber AND PluckerSeatID=hp.SeatID) x
OUTER APPLY(SELECT COUNT_BIG(*) PlucksTargeted,COUNT_BIG(CASE WHEN Result='success' THEN 1 END) PlucksSufferedActual
 FROM dbo.PluckExchanges WHERE MatchID=hp.MatchID AND HandNumber=hp.HandNumber AND PluckeeSeatID=hp.SeatID) y;
GO
CREATE VIEW dbo.vw_PluckPlayerTimingByMatch
AS
SELECT p.MatchID,p.SeatID,p.PlayerID,p.PlayerType,m.GameType,m.GameMode,m.GameStatus,m.GameThreshold,m.AIDifficulty,m.RankEligible,
       m.StatisticsCoverage,COALESCE(m.TimingCoverage,'unavailable') TimingCoverage,m.TotalHands,
       p.WinFlag,p.FinishPosition,p.TotalQuota,p.TricksWon,p.QuotasMet,p.QuotasExceeded,p.QuotasMissed,
       p.DealerCount,a.LeftCount,a.RightCount,p.PlucksEarned,p.PlucksAgainst,p.NetScore,
       p.PlucksAttempted,p.PlucksSuccessful,p.PlucksFailed,p.PlucksNoLegalSuit,p.PlucksUnused,
       CAST(100.0*p.PlucksSuccessful/NULLIF(p.PlucksAttempted,0) AS decimal(7,3)) PluckSuccessPct,
       CAST(100.0*(CONVERT(bigint,p.QuotasMet)+p.QuotasExceeded)/NULLIF(CONVERT(bigint,p.QuotasMet)+p.QuotasExceeded+p.QuotasMissed,0) AS decimal(7,3)) QuotaSuccessPct,
       a.ObservedCardPlays,a.TimedCardPlays,a.ObservedTricksWon,a.ObservedTricksLost,a.TricksLed,a.TricksWonLeading,a.TricksWonFollowing,
       a.ForcedPlays,a.ChoicePlays,a.UnknownLegalCount,a.CardDecisionMs,
       CAST(CONVERT(decimal(20,3),a.CardDecisionMs)/NULLIF(a.TimedCardPlays,0) AS decimal(20,3)) CardDecisionAvgMs,
       a.CardDecisionMinMs,a.CardDecisionMaxMs,a.TimedForcedPlays,a.ForcedDecisionMs,
       CAST(CONVERT(decimal(20,3),a.ForcedDecisionMs)/NULLIF(a.TimedForcedPlays,0) AS decimal(20,3)) ForcedDecisionAvgMs,
       a.TimedChoicePlays,a.ChoiceDecisionMs,
       CAST(CONVERT(decimal(20,3),a.ChoiceDecisionMs)/NULLIF(a.TimedChoicePlays,0) AS decimal(20,3)) ChoiceDecisionAvgMs,
       a.PlucksTargeted,a.PlucksSufferedActual,a.TimedPlucks,a.PluckDecisionMs,
       CAST(CONVERT(decimal(20,3),a.PluckDecisionMs)/NULLIF(a.TimedPlucks,0) AS decimal(20,3)) PluckDecisionAvgMs,
       a.PluckDecisionMinMs,a.PluckDecisionMaxMs,a.TrumpSelections,a.TimedTrumpSelections,a.TrumpDecisionMs,
       CAST(CONVERT(decimal(20,3),a.TrumpDecisionMs)/NULLIF(a.TimedTrumpSelections,0) AS decimal(20,3)) TrumpDecisionAvgMs,
       a.KnownDecisionMs,p.ActiveParticipationMs,m.ActivePlayMs,m.ElapsedSeconds,m.PauseCount,
       pauses.ObservedManualPauses,pauses.TimedManualPauses,pauses.KnownManualPauseMs
FROM dbo.PluckMatchPlayers p JOIN dbo.PluckMatches m ON m.MatchID=p.MatchID
OUTER APPLY(SELECT
  COUNT_BIG(CASE WHEN Completed=1 AND DealerPosition='left' THEN 1 END) LeftCount,
  COUNT_BIG(CASE WHEN Completed=1 AND DealerPosition='right' THEN 1 END) RightCount,
  COALESCE(SUM(ObservedCardPlays),0) ObservedCardPlays,COALESCE(SUM(TimedCardPlays),0) TimedCardPlays,
  COALESCE(SUM(ObservedTricksWon),0) ObservedTricksWon,COALESCE(SUM(ObservedTricksLost),0) ObservedTricksLost,
  COALESCE(SUM(TricksLed),0) TricksLed,COALESCE(SUM(TricksWonLeading),0) TricksWonLeading,COALESCE(SUM(TricksWonFollowing),0) TricksWonFollowing,
  COALESCE(SUM(ForcedPlays),0) ForcedPlays,COALESCE(SUM(ChoicePlays),0) ChoicePlays,COALESCE(SUM(UnknownLegalCount),0) UnknownLegalCount,
  SUM(CardDecisionMs) CardDecisionMs,MIN(CardDecisionMinMs) CardDecisionMinMs,MAX(CardDecisionMaxMs) CardDecisionMaxMs,
  COALESCE(SUM(TimedForcedPlays),0) TimedForcedPlays,SUM(ForcedDecisionMs) ForcedDecisionMs,
  COALESCE(SUM(TimedChoicePlays),0) TimedChoicePlays,SUM(ChoiceDecisionMs) ChoiceDecisionMs,
  COALESCE(SUM(PlucksTargeted),0) PlucksTargeted,COALESCE(SUM(PlucksSufferedActual),0) PlucksSufferedActual,
  COALESCE(SUM(TimedPlucks),0) TimedPlucks,SUM(PluckDecisionMs) PluckDecisionMs,
  MIN(PluckDecisionMinMs) PluckDecisionMinMs,MAX(PluckDecisionMaxMs) PluckDecisionMaxMs,
  COUNT_BIG(TrumpSelected) TrumpSelections,COALESCE(SUM(TimedTrumpSelections),0) TimedTrumpSelections,SUM(TrumpDecisionMs) TrumpDecisionMs,
  SUM(KnownDecisionMs) KnownDecisionMs
  FROM dbo.vw_PluckPlayerTimingByHand WHERE MatchID=p.MatchID AND SeatID=p.SeatID) a
OUTER APPLY(SELECT COUNT_BIG(*) ObservedManualPauses,COUNT_BIG(ResumedDateTime) TimedManualPauses,
  SUM(DATEDIFF_BIG(millisecond,PausedDateTime,ResumedDateTime)) KnownManualPauseMs
  FROM dbo.PluckMatchPauses WHERE MatchID=p.MatchID AND PausedBySeatID=p.SeatID) pauses;

GO
DECLARE @principal sysname=CAST(SERVERPROPERTY('MachineName') AS nvarchar(128))+N'\PluckApiService';
IF DATABASE_PRINCIPAL_ID(@principal) IS NULL THROW 51500,'Task 13 restricted principal missing.',1;
DECLARE @grant nvarchar(400)=N'GRANT EXECUTE ON dbo.usp_ImportPluckMatchJsonV2 TO '+QUOTENAME(@principal);
EXEC sys.sp_executesql @grant;
GO
-- SQLCMD mode required. Default preview unless an explicit variable is supplied.
IF '$(Apply15)'='1' BEGIN COMMIT TRANSACTION; SELECT 'TASK15_SCHEMA_COMMITTED' AS Result; END
ELSE BEGIN ROLLBACK TRANSACTION; SELECT 'TASK15_SCHEMA_PREVIEW_ROLLED_BACK' AS Result; END;
GO
