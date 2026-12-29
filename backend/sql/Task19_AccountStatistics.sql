-- FILE: backend/sql/Task19_AccountStatistics.sql
-- TASK 19 | 2026-12-29 09:10 EST | New full file | Old lines: 0; new lines: 184.
-- ISSUE: Legacy career/rank views use PluckGames and PluckGamePlayers, not current journals.
-- FIX: Add account-bound terminal history and lifetime summaries by game type and quota mode.
-- UNTOUCHED: All existing tables, views, procedures, constraints, permissions, titles,
--            user records, game engine, timers, Arena layout, ranking and eligibility rules.
-- SQLCMD -v Apply19=0 previews and rolls back; Apply19=1 commits only the two new views.
:ON ERROR EXIT
USE PluckGame;
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF '$(Apply19)' NOT IN ('0','1') OR IS_SRVROLEMEMBER('sysadmin')<>1 OR @@TRANCOUNT<>0
    THROW 51900,'Specify Apply19=0 or 1 as administrator with no open transaction.',1;
IF OBJECT_ID('dbo.vw_PluckAccountMatchHistory') IS NOT NULL
 OR OBJECT_ID('dbo.vw_PluckAccountLifetimeByMode') IS NOT NULL
    THROW 51900,'Task 19 views already exist; do not replace them.',1;
IF OBJECT_ID('dbo.vw_PluckPlayerTimingByMatch','V') IS NULL
 OR OBJECT_ID('dbo.PluckSyncGames','U') IS NULL
    THROW 51900,'Task 15 and 16 prerequisites missing.',1;
BEGIN TRANSACTION;
SELECT object_id,name,type,modify_date INTO #ObjectsBefore
FROM sys.objects WHERE is_ms_shipped=0 AND type IN('U','V','P','TR','FN','IF','TF');
SELECT object_id,HASHBYTES('SHA2_256',definition) AS DefinitionHash INTO #ModulesBefore FROM sys.sql_modules;
-- Use exact COUNT_BIG, not sys.partitions' approximate metadata row counts.
CREATE TABLE #RowsBefore(ObjectID int PRIMARY KEY,Records bigint NOT NULL);
DECLARE @oid int,@table nvarchar(517),@countSql nvarchar(max),@records bigint;
DECLARE tables_before CURSOR LOCAL FAST_FORWARD FOR
SELECT object_id,QUOTENAME(OBJECT_SCHEMA_NAME(object_id))+N'.'+QUOTENAME(name)
FROM #ObjectsBefore WHERE type='U';
OPEN tables_before;
FETCH NEXT FROM tables_before INTO @oid,@table;
WHILE @@FETCH_STATUS=0
BEGIN
    SET @countSql=N'SELECT @n=COUNT_BIG(*) FROM '+@table;
    EXEC sys.sp_executesql @countSql,N'@n bigint OUTPUT',@n=@records OUTPUT;
    INSERT #RowsBefore VALUES(@oid,@records);
    FETCH NEXT FROM tables_before INTO @oid,@table;
END;
CLOSE tables_before;
DEALLOCATE tables_before;
SELECT * INTO #TitleBefore FROM dbo.PlayerEliteTitles;
SELECT * INTO #TitleHistoryBefore FROM dbo.PlayerEliteTitleHistory;
SELECT * INTO #UserBefore FROM dbo.PluckUsers;
IF NOT EXISTS(SELECT 1 FROM #TitleBefore WHERE PlayerID=202 AND IsFounderSeat=1 AND IsActive=1
 AND ProtectedUntilDate=DATETIME2FROMPARTS(2036,4,11,11,14,51,0,0))
    THROW 51900,'Founder baseline differs.',1;
GO
-- Terminal records only. A valid account-bound synchronization record and YOU
-- association must both exist. Anonymous operator imports and all guest games
-- are excluded. Staged in-progress games do not inflate historical counts.
CREATE VIEW dbo.vw_PluckAccountMatchHistory
AS
SELECT v.MatchID,s.ClientGameID,v.PlayerID,
       m.StartDateTime,m.EndDateTime,s.UpdatedAtUtc AS SynchronizedAtUtc,
       m.ServerVerifiedAtUtc,v.GameType,v.GameMode,v.GameStatus,v.GameThreshold,v.AIDifficulty,v.RankEligible,
       v.StatisticsCoverage,v.TimingCoverage,v.TotalHands,v.WinFlag,v.FinishPosition,
       v.TotalQuota,v.TricksWon,v.QuotasMet,v.QuotasExceeded,v.QuotasMissed,
       v.DealerCount,v.LeftCount,v.RightCount,v.PlucksEarned,v.PlucksAgainst,v.NetScore,
       v.PlucksAttempted,v.PlucksSuccessful,v.PlucksFailed,v.PlucksNoLegalSuit,v.PlucksUnused,
       v.PluckSuccessPct,v.QuotaSuccessPct,
       v.ObservedCardPlays,v.TimedCardPlays,v.ObservedTricksWon,v.ObservedTricksLost,
       v.TricksLed,v.TricksWonLeading,v.TricksWonFollowing,v.ForcedPlays,v.ChoicePlays,v.UnknownLegalCount,
       v.CardDecisionMs,v.CardDecisionAvgMs,v.CardDecisionMinMs,v.CardDecisionMaxMs,
       v.TimedForcedPlays,v.ForcedDecisionMs,v.ForcedDecisionAvgMs,
       v.TimedChoicePlays,v.ChoiceDecisionMs,v.ChoiceDecisionAvgMs,
       v.PlucksTargeted,v.PlucksSufferedActual,v.TimedPlucks,v.PluckDecisionMs,
       v.PluckDecisionAvgMs,v.PluckDecisionMinMs,v.PluckDecisionMaxMs,
       v.TrumpSelections,v.TimedTrumpSelections,v.TrumpDecisionMs,v.TrumpDecisionAvgMs,
       v.KnownDecisionMs,v.ActiveParticipationMs,v.ActivePlayMs,v.ElapsedSeconds,v.PauseCount,
       v.ObservedManualPauses,v.TimedManualPauses,v.KnownManualPauseMs
FROM dbo.PluckSyncGames s
JOIN dbo.PluckMatches m ON m.MatchID=s.MatchID AND m.GameType=s.GameType AND m.ClientGameID=s.ClientGameID
JOIN dbo.vw_PluckPlayerTimingByMatch v ON v.MatchID=m.MatchID AND v.PlayerID=s.PlayerID
WHERE v.SeatID='YOU' AND v.PlayerType='human'
  AND v.GameStatus IN('completed','abandoned') AND s.GameStatus=v.GameStatus;
GO
-- No ranking policy changes. Completed Arena matches alone determine Arena
-- wins/losses; abandoned matches and Practice are never counted as wins/losses.
-- Completed hands and observed actions of terminal sessions are still useful
-- learning statistics. Practice has no match winner. Unknown values remain NULL
-- where no observations exist; coverage counts identify incomplete journals.
-- The existing ranking/career/elite views are intentionally untouched.
CREATE VIEW dbo.vw_PluckAccountLifetimeByMode
AS
WITH Totals AS
(
 SELECT PlayerID,GameType,GameMode,
   COUNT_BIG(*) TerminalSessions,
   COUNT_BIG(CASE WHEN GameType='arena' AND GameStatus='completed' THEN 1 END) CompletedArenaMatches,
   COUNT_BIG(CASE WHEN GameType='arena' AND GameStatus='abandoned' THEN 1 END) AbandonedArenaMatches,
   COUNT_BIG(CASE WHEN GameType='practice' THEN 1 END) PracticeSessions,
   COUNT_BIG(CASE WHEN GameType='arena' AND GameStatus='completed' AND WinFlag=1 THEN 1 END) ArenaWins,
   COUNT_BIG(CASE WHEN GameType='arena' AND GameStatus='completed' AND WinFlag=0 THEN 1 END) ArenaLosses,
   COUNT_BIG(CASE WHEN RankEligible=1 THEN 1 END) RankEligibleMatches,
   COUNT_BIG(CASE WHEN StatisticsCoverage='complete' THEN 1 END) CompleteStatisticsSessions,
   COUNT_BIG(CASE WHEN TimingCoverage='complete' THEN 1 END) CompleteTimingSessions,
   SUM(CONVERT(bigint,TotalHands)) CompletedHands,
   SUM(CONVERT(bigint,TotalQuota)) KnownTotalQuota,
   SUM(CONVERT(bigint,TricksWon)) KnownCompletedHandTricksWon,
   SUM(CONVERT(bigint,QuotasMet)) KnownQuotasMet,
   SUM(CONVERT(bigint,QuotasExceeded)) KnownQuotasExceeded,
   SUM(CONVERT(bigint,QuotasMissed)) KnownQuotasMissed,
   SUM(CONVERT(bigint,PlucksEarned)) KnownPlucksEarned,
   SUM(CONVERT(bigint,PlucksAgainst)) KnownPlucksAgainst,
   SUM(CONVERT(bigint,NetScore)) KnownNetScore,
   SUM(CONVERT(bigint,PlucksAttempted)) KnownPlucksAttempted,
   SUM(CONVERT(bigint,PlucksSuccessful)) KnownPlucksSuccessful,
   SUM(CONVERT(bigint,PlucksFailed)) KnownPlucksFailed,
   SUM(CONVERT(bigint,PlucksNoLegalSuit)) KnownPlucksNoLegalSuit,
   SUM(CONVERT(bigint,PlucksUnused)) KnownPlucksUnused,
   SUM(CONVERT(bigint,DealerCount)) KnownDealerCount,
   SUM(LeftCount) ObservedLeftCount,SUM(RightCount) ObservedRightCount,
   SUM(ObservedCardPlays) ObservedCardPlays,SUM(TimedCardPlays) TimedCardPlays,
   SUM(ObservedTricksWon) ObservedTricksWon,SUM(ObservedTricksLost) ObservedTricksLost,
   SUM(TricksLed) TricksLed,SUM(TricksWonLeading) TricksWonLeading,SUM(TricksWonFollowing) TricksWonFollowing,
   SUM(ForcedPlays) ForcedPlays,SUM(ChoicePlays) ChoicePlays,SUM(UnknownLegalCount) UnknownLegalCount,
   SUM(CardDecisionMs) KnownCardDecisionMs,MIN(CardDecisionMinMs) CardDecisionMinMs,MAX(CardDecisionMaxMs) CardDecisionMaxMs,
   SUM(TimedForcedPlays) TimedForcedPlays,SUM(ForcedDecisionMs) KnownForcedDecisionMs,
   SUM(TimedChoicePlays) TimedChoicePlays,SUM(ChoiceDecisionMs) KnownChoiceDecisionMs,
   SUM(PlucksTargeted) PlucksTargeted,SUM(PlucksSufferedActual) PlucksSufferedActual,
   SUM(TimedPlucks) TimedPlucks,SUM(PluckDecisionMs) KnownPluckDecisionMs,
   MIN(PluckDecisionMinMs) PluckDecisionMinMs,MAX(PluckDecisionMaxMs) PluckDecisionMaxMs,
   SUM(TrumpSelections) TrumpSelections,SUM(TimedTrumpSelections) TimedTrumpSelections,
   SUM(TrumpDecisionMs) KnownTrumpDecisionMs,SUM(KnownDecisionMs) KnownDecisionMs,
   CASE WHEN COUNT_BIG(*)=COUNT_BIG(ActiveParticipationMs) THEN SUM(ActiveParticipationMs) END ActiveParticipationMs,
   SUM(ActivePlayMs) ActivePlayMs,SUM(ElapsedSeconds) KnownElapsedSeconds,
   SUM(CONVERT(bigint,PauseCount)) KnownPauseCount,SUM(ObservedManualPauses) ObservedManualPauses,
   SUM(TimedManualPauses) TimedManualPauses,SUM(KnownManualPauseMs) KnownManualPauseMs
 FROM dbo.vw_PluckAccountMatchHistory
 GROUP BY PlayerID,GameType,GameMode
)
SELECT t.*,
 CAST(100.0*ArenaWins/NULLIF(CompletedArenaMatches,0) AS decimal(7,3)) ArenaWinRatePct,
 CAST(100.0*KnownPlucksSuccessful/NULLIF(KnownPlucksAttempted,0) AS decimal(7,3)) KnownPluckSuccessPct,
 CAST(100.0*(KnownQuotasMet+KnownQuotasExceeded)/NULLIF(KnownQuotasMet+KnownQuotasExceeded+KnownQuotasMissed,0) AS decimal(7,3)) KnownQuotaSuccessPct,
 CAST(CONVERT(decimal(28,3),KnownCardDecisionMs)/NULLIF(TimedCardPlays,0) AS decimal(20,3)) CardDecisionAvgMs,
 CAST(CONVERT(decimal(28,3),KnownForcedDecisionMs)/NULLIF(TimedForcedPlays,0) AS decimal(20,3)) ForcedDecisionAvgMs,
 CAST(CONVERT(decimal(28,3),KnownChoiceDecisionMs)/NULLIF(TimedChoicePlays,0) AS decimal(20,3)) ChoiceDecisionAvgMs,
 CAST(CONVERT(decimal(28,3),KnownPluckDecisionMs)/NULLIF(TimedPlucks,0) AS decimal(20,3)) PluckDecisionAvgMs,
 CAST(CONVERT(decimal(28,3),KnownTrumpDecisionMs)/NULLIF(TimedTrumpSelections,0) AS decimal(20,3)) TrumpDecisionAvgMs
FROM Totals t;
GO
-- Verify every prior object/module and the row-count and founder baselines.
CREATE TABLE #RowsAfter(ObjectID int PRIMARY KEY,Records bigint NOT NULL);
DECLARE @oid int,@table nvarchar(517),@countSql nvarchar(max),@records bigint;
DECLARE tables_after CURSOR LOCAL FAST_FORWARD FOR
SELECT object_id,QUOTENAME(OBJECT_SCHEMA_NAME(object_id))+N'.'+QUOTENAME(name)
FROM #ObjectsBefore WHERE type='U';
OPEN tables_after;
FETCH NEXT FROM tables_after INTO @oid,@table;
WHILE @@FETCH_STATUS=0
BEGIN
    SET @countSql=N'SELECT @n=COUNT_BIG(*) FROM '+@table;
    EXEC sys.sp_executesql @countSql,N'@n bigint OUTPUT',@n=@records OUTPUT;
    INSERT #RowsAfter VALUES(@oid,@records);
    FETCH NEXT FROM tables_after INTO @oid,@table;
END;
CLOSE tables_after;
DEALLOCATE tables_after;
IF EXISTS(SELECT * FROM #ObjectsBefore EXCEPT SELECT object_id,name,type,modify_date FROM sys.objects)
 OR EXISTS(SELECT * FROM #ModulesBefore EXCEPT SELECT object_id,HASHBYTES('SHA2_256',definition) FROM sys.sql_modules)
 OR EXISTS(SELECT * FROM #RowsBefore EXCEPT SELECT * FROM #RowsAfter)
 OR EXISTS(SELECT * FROM #UserBefore EXCEPT SELECT * FROM dbo.PluckUsers)
 OR EXISTS(SELECT * FROM dbo.PluckUsers EXCEPT SELECT * FROM #UserBefore)
 OR EXISTS(SELECT * FROM #TitleBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitles)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitles EXCEPT SELECT * FROM #TitleBefore)
 OR EXISTS(SELECT * FROM #TitleHistoryBefore EXCEPT SELECT * FROM dbo.PlayerEliteTitleHistory)
 OR EXISTS(SELECT * FROM dbo.PlayerEliteTitleHistory EXCEPT SELECT * FROM #TitleHistoryBefore)
 THROW 51900,'Existing object, user or title changed.',1;
-- No permissions are granted to the web service or guests. The views are DBA
-- reporting sources until a later explicitly approved account statistics UI/API.
IF '$(Apply19)'='1'
BEGIN
    COMMIT TRANSACTION;
    SELECT 'TASK19_SCHEMA_COMMITTED' Status;
END
ELSE
BEGIN
    ROLLBACK TRANSACTION;
    SELECT 'TASK19_SCHEMA_PREVIEW_ROLLED_BACK' Status;
END;
GO
