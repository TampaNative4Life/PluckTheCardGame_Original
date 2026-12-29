// TASK 15 | 2026-12-29 05:00 EST | js/game-stats.js
// Individual timing from accepted actions; preserves all rules, AI, scoring and appearance.
// Old lines: 335; new lines: 429; difference: +94.
// Existing historical change log retained below.
// =========================================================
// FILE: docs/js/game-stats.js
// CHANGE DATE: 2026-12-27 15:54:03 EST (UTC-0500)
// ACTION: New shared file | Task 9, Player statistics and game history
// BASELINE: 0cd7318c (Task 8 verified main)
// ISSUE / ROOT CAUSE:
// Completed games had no durable statistics or transaction journal.
// FIX:
// Versioned game/hand/trick/pluck events, separate Practice results,
// validation, partial legacy recovery, and independently keyed local history.
// LINE COUNT:
// Old: 0
// New: 335
// Difference: +335 (statistics feature and audit header).
// UNTOUCHED:
// Gameplay rules, scoring, AI and layout. No SQL or ranking changes.
// =========================================================

(function () {
  "use strict";

  // Local, versioned event journal. A GameID is the existing session ID.
  // Seat IDs are not authenticated database PlayerIDs. Practice never has a
  // match winner. No ranking or network operation is performed here.
  const SCHEMA = 2;
  const PREFIX = "pluck.stats.v1.";
  const SEATS = ["AI2", "AI3", "YOU"];
  const SUITS = ["S", "H", "D", "C"];
  const DECK = new Set([...SUITS.flatMap(s => ["3","4","5","6","7","8","9","10","J","Q","K","A"].map(r => r + s)), "2C", "BJ", "LJ"]);
  const copy = value => JSON.parse(JSON.stringify(value));
  const iso = () => new Date().toISOString();
  const ms = n => Math.max(0, Math.round(n));
  const sum = values => values.reduce((a, b) => a + b, 0);
  const keyFor = (kind, id) => PREFIX + kind + "." + id;
  const terminal = r => r.GameStatus === "completed" || r.GameStatus === "abandoned";
  const seat = i => Number.isInteger(i) && i >= 0 && i < 3;
  const requireFact = (condition, message) => { if (!condition) throw new Error(message); };

  function readRecord(kind, id) {
    const raw = window.localStorage.getItem(keyFor(kind, id));
    return raw === null ? null : JSON.parse(raw);
  }

  // One atomic, independently keyed record; no shared array read/modify/write.
  // Never overwrite a terminal result on reload or a stale tab retry.
  function persist(record) {
    const key = keyFor(record.GameType, record.GameID);
    const previous = readRecord(record.GameType, record.GameID);
    if (previous && terminal(previous)) return previous;
    if (previous && previous.TotalHands > record.TotalHands) return previous;
    window.localStorage.setItem(key, JSON.stringify(record));
    return record;
  }

  // History is intentionally not added to the game UI in Task 9.
  // A subsequent database/export task can read these versioned records.
  function list() {
    const records = [];
    for (let i = 0; i < window.localStorage.length; i++) {
      const key = window.localStorage.key(i);
      if (!key || !key.startsWith(PREFIX)) continue;
      const raw = window.localStorage.getItem(key);
      if (raw !== null) records.push(JSON.parse(raw));
    }
    return records.sort((a,b) => (a.StartDateTime || "").localeCompare(b.StartDateTime || ""));
  }

  function start(kind, id, meta, partial = false) {
    return {
      SchemaVersion: SCHEMA, EngineVersion: "task15", GameID: id,
      GameMode: meta.mode, GameType: kind, GameStatus: "in_progress",
      GameThreshold: kind === "arena" ? meta.threshold : null,
      AIDifficulty: kind === "arena" ? meta.difficulty : null,
      InitialDealer: partial ? null : SEATS[meta.dealer],
      InitialPick: meta.pick ? copy(meta.pick) : null,
      StartDateTime: partial ? null : iso(), EndDateTime: null,
      StatisticsCoverage: partial ? "partial" : "complete",
      PartialReason: partial ? "Game began before Task 9 or statistics checkpoint unavailable." : null,
      Pauses: [], Hands: [], CurrentHand: null,
      RankEligible: false, // Local AI and Practice records are not authoritative ranked data.
      // Earlier completed hands may have no event-level data in a legacy save.
      PriorCompletedHands: 0, PriorArenaTotals: null, OpenDecision: null, PendingPlays: [], LegacyOpenDecision: false
    };
  }

  function beginHand(j, data, elapsed) {
    requireFact(j.CurrentHand === null && Number.isInteger(data.number) && data.number > 0 && seat(data.dealer), "invalid hand start");
    const hands = data.players.map(p => p.hand.slice());
    requireFact(hands.length === 3 && hands.every(h => h.length === 17) &&
      hands.flat().every(c => DECK.has(c)) && new Set(hands.flat()).size === 51, "invalid initial deal");
    j.CurrentHand = {
      GameID: j.GameID, HandNumber: data.number, Dealer: SEATS[data.dealer],
      IsTiebreakerHand: !!data.tiebreak, TrumpSuit: null, OpeningLeader: null,
      StartDateTime: iso(), StartActiveMs: ms(elapsed), EndDateTime: null, ActivePlayMs: null,
      StatisticsCoverage: "complete", InitialHands: hands, PostPluckHands: null,
      Quotas: data.players.map(p => p.quota), Plucks: [], Tricks: [], Players: null, PriorResolvedTricks: 0,
      TrumpOpen: null, Completed: false, TrumpDecisionStartedActiveMs: null, TrumpDecisionEndedActiveMs: null
    };
  }

  function openPlay(j, data) {
    const h = j.CurrentHand;
    requireFact(h && SUITS.includes(data.trump) && seat(data.leader), "invalid opening");
    h.TrumpSuit = data.trump;
    h.OpeningLeader = SEATS[data.leader];
    h.TrumpOpen = data.trump === "C";
    h.PostPluckHands = data.players.map(p => p.hand.slice());
  }

  function pluck(j, data, elapsed) {
    const h = j.CurrentHand;
    requireFact(h && seat(data.from) && seat(data.to) && data.from !== data.to && h.HandNumber > 1 &&
      (data.suit === null || SUITS.includes(data.suit)), "invalid pluck event");
    requireFact(h.Plucks.length < 17, "too many pluck events");
    const result = data.result;
    requireFact(!result.ok || (data.suit && DECK.has(result.giveLow) && DECK.has(result.takeHigh) &&
      result.giveLow.endsWith(data.suit) && result.takeHigh.endsWith(data.suit) && result.giveLow !== result.takeHigh), "invalid exchange cards");
    requireFact(data.suit === null || !h.Plucks.some(p => p.Plucker === SEATS[data.from] &&
      p.Pluckee === SEATS[data.to] && p.RequestedSuit === data.suit), "duplicate suit attempt");
    h.Plucks.push({
      GameID: j.GameID, HandNumber: h.HandNumber, SourceHandNumber: h.HandNumber - 1,
      ExchangeNumber: h.Plucks.length + 1, Plucker: SEATS[data.from], Pluckee: SEATS[data.to],
      RequestedSuit: data.suit, CardSurrendered: result.ok ? result.giveLow : null,
      CardReturned: result.ok ? result.takeHigh : null,
      Result: result.ok ? "success" : data.suit === null ? "no_legal_suit" :
        result.reason?.includes("Victim has no") ? "recipient_void" : "failed",
      Reason: result.ok ? null : result.reason, ActiveMs: ms(elapsed),
      ...takeDecision(j, "pluck", data.from, elapsed, "DecisionStartedActiveMs", "DecisionEndedActiveMs")
    });
  }

  function resolve(j, data, elapsed) {
    const h = j.CurrentHand;
    requireFact(h && seat(data.winner) && Number.isInteger(data.number) && data.number >= 1 && data.number <= 17 &&
      data.cards.length === 3 && new Set(data.cards.map(c => c.playerIndex)).size === 3 &&
      data.cards.every(c => seat(c.playerIndex) && DECK.has(c.cardStr)), "invalid resolved trick");
    const expected = h.Tricks.length ? h.Tricks.at(-1).TrickNumber + 1 : 1;
    requireFact(data.number === expected || (h.StatisticsCoverage === "partial" && h.Tricks.length === 0), "nonsequential resolved trick");
    const oldCards = h.Tricks.flatMap(t => t.Plays.map(p => p.Card));
    requireFact(new Set([...oldCards, ...data.cards.map(c => c.cardStr)]).size === oldCards.length + 3, "duplicate resolved card");
    h.TrumpSuit = data.trump;
    h.Tricks.push({
      GameID: j.GameID, HandNumber: h.HandNumber, TrickNumber: data.number,
      LeadingPlayer: SEATS[data.cards[0].playerIndex], LeadSuit: data.lead, TrumpSuit: data.trump,
      TrumpOpenBefore: h.TrumpOpen, TrumpOpenAfter: data.open,
      Plays: data.cards.map((c, i) => {
        const pending = j.PendingPlays.find(p => p.SeatID === SEATS[c.playerIndex] && p.Card === c.cardStr);
        return { PlayNumber: i + 1, SeatID: SEATS[c.playerIndex], Card: c.cardStr,
          TurnStartedActiveMs: pending?.TurnStartedActiveMs ?? null,
          CardPlayedActiveMs: pending?.CardPlayedActiveMs ?? null,
          LegalCardCount: pending?.LegalCardCount ?? null };
      }),
      WinningPlayer: SEATS[data.winner], WinningCard: data.cards.find(c => c.playerIndex === data.winner).cardStr,
      ActiveMs: ms(elapsed)
    });
    h.TrumpOpen = data.open;
    j.PendingPlays = [];
  }

  function completeHand(j, data, elapsed) {
    const h = j.CurrentHand;
    requireFact(h && h.HandNumber === data.number && seat(data.dealer), "missing completed hand");
    const ps = data.players;
    requireFact(ps.length === 3 && sum(ps.map(p => p.quota)) === 17 && sum(ps.map(p => p.tricks)) === 17 &&
      ps.every(p => p.plucksEarned === Math.max(0,p.tricks-p.quota) && p.plucksSuffered === Math.max(0,p.quota-p.tricks)),
      "hand scores do not reconcile");
    if (h.StatisticsCoverage === "complete") {
      requireFact(h.Tricks.length === 17 && new Set(h.Tricks.flatMap(t => t.Plays.map(p => p.Card))).size === 51 &&
        ps.every((p,i) => p.tricks === h.Tricks.filter(t => t.WinningPlayer === SEATS[i]).length),
        "trick history does not reconcile");
    }
    h.Players = ps.map((p,i) => ({
      GameID: j.GameID, HandNumber: h.HandNumber, SeatID: SEATS[i], PlayerID: null,
      DealerPosition: ["dealer","left","right"][(i-data.dealer+3)%3],
      Quota: p.quota, TricksWon: p.tricks, TricksVsQuota: p.tricks-p.quota,
      PlucksEarned: p.plucksEarned, PlucksAgainst: p.plucksSuffered,
      CumulativeEarned: data.totals ? data.totals[i].earned : null,
      CumulativeAgainst: data.totals ? data.totals[i].against : null,
      CumulativeNetScore: data.totals ? data.totals[i].earned-data.totals[i].against : null
    }));
    h.Dealer = SEATS[data.dealer];
    h.TrumpSuit = data.trump;
    h.EndDateTime = iso();
    h.ActivePlayMs = h.StartActiveMs === null ? null : ms(elapsed)-h.StartActiveMs;
    h.Completed = true;
    j.Hands.push(h);
    j.CurrentHand = null;
  }

  function legacy(kind, record) {
    const s = record.state, next = record.jobs.some(job => job.name === "next");
    const j = start(kind, record.sessionId, {mode:s.quotaMode, threshold:s.threshold,
      difficulty:s.difficulty, pick:s.initialPick}, true);
    j.PriorCompletedHands = s.handNumber - (next ? 0 : 1);
    j.PriorArenaTotals = kind === "arena" ? copy(s.gameTotals) : null;
    if (!next) {
      // The saved engine is still valid. Keep missing history unknown.
      j.CurrentHand = {
        GameID:j.GameID, HandNumber:s.handNumber, Dealer:SEATS[s.dealerIndex],
        IsTiebreakerHand: null, TrumpSuit:s.trumpSuit, OpeningLeader:null,
        StartDateTime:null, StartActiveMs:null, EndDateTime:null, ActivePlayMs:null,
        StatisticsCoverage:"partial", InitialHands:null, PostPluckHands:null,
        Quotas:s.players.map(p=>p.quota), Plucks:[], Tricks:[], Players:null,
        PriorResolvedTricks:sum(s.players.map(p=>p.tricks)),
        TrumpOpen:null, Completed:false, TrumpDecisionStartedActiveMs:null, TrumpDecisionEndedActiveMs:null
      };
    }
    j.LegacyOpenDecision = true;
    return j;
  }

  function validHand(h, id, number, complete) {
    if (!h || h.GameID !== id || h.HandNumber !== number || h.Completed !== complete ||
        !SEATS.includes(h.Dealer) || !["complete","partial"].includes(h.StatisticsCoverage) ||
        !Array.isArray(h.Quotas) || h.Quotas.length !== 3 || sum(h.Quotas) !== 17 ||
        !Array.isArray(h.Tricks) || h.Tricks.length > 17 || !Array.isArray(h.Plucks) || h.Plucks.length > 17) return false;
    const dealt = hands => Array.isArray(hands) && hands.length === 3 &&
      hands.every(cards => Array.isArray(cards) && cards.length === 17) &&
      new Set(hands.flat()).size === 51 && hands.flat().every(c => DECK.has(c));
    if (h.StatisticsCoverage === "complete" &&
        (!dealt(h.InitialHands) || (complete && !dealt(h.PostPluckHands)))) return false;
    let last = h.PriorResolvedTricks || 0;
    const played = [];
    for (const t of h.Tricks) {
      if (!t || t.GameID !== id || t.HandNumber !== number || t.TrickNumber !== ++last ||
          !Array.isArray(t.Plays) || t.Plays.length !== 3 ||
          new Set(t.Plays.map(p => p.SeatID)).size !== 3 ||
          !t.Plays.every((p,i) => p.PlayNumber === i+1 && SEATS.includes(p.SeatID) && DECK.has(p.Card)) ||
          !t.Plays.some(p => p.SeatID === t.WinningPlayer && p.Card === t.WinningCard) ||
          !SUITS.includes(t.TrumpSuit) || !SUITS.includes(t.LeadSuit)) return false;
      played.push(...t.Plays.map(p => p.Card));
    }
    if (new Set(played).size !== played.length) return false;
    for (const [i,p] of h.Plucks.entries()) {
      if (!p || p.GameID !== id || p.HandNumber !== number || p.ExchangeNumber !== i+1 ||
          !SEATS.includes(p.Plucker) || !SEATS.includes(p.Pluckee) || p.Plucker === p.Pluckee ||
          !["success","recipient_void","no_legal_suit","failed"].includes(p.Result) ||
          !(p.RequestedSuit === null || SUITS.includes(p.RequestedSuit))) return false;
      if (p.Result === "success" && (!DECK.has(p.CardSurrendered) || !DECK.has(p.CardReturned) ||
          !p.CardSurrendered.endsWith(p.RequestedSuit) || !p.CardReturned.endsWith(p.RequestedSuit))) return false;
    }
    if (!complete) return h.Players === null;
    if (!Array.isArray(h.Players) || h.Players.length !== 3 ||
        sum(h.Players.map(p=>p.TricksWon)) !== 17 ||
        !h.Players.every((p,i) => p.GameID === id && p.HandNumber === number && p.SeatID === SEATS[i] &&
          p.Quota === h.Quotas[i] && Number.isInteger(p.TricksWon) && p.TricksWon >= 0 &&
          p.TricksVsQuota === p.TricksWon-p.Quota &&
          p.PlucksEarned === Math.max(0,p.TricksVsQuota) && p.PlucksAgainst === Math.max(0,-p.TricksVsQuota))) return false;
    return h.StatisticsCoverage === "partial" || (last === 17 && h.Players.every(p =>
      h.Tricks.filter(t => t.WinningPlayer === p.SeatID).length === p.TricksWon));
  }

  // Check journal identity/shape and live hand consistency independently of
  // gameplay. Corrupt or pre-Task-9 metadata cannot block a valid game save.
  function restore(kind, record) {
    try {
      const j = record.stats;
      requireFact(j && [1, SCHEMA].includes(j.SchemaVersion) && j.GameID === record.sessionId && j.GameType === kind &&
        j.GameMode === record.state.quotaMode && j.GameStatus === "in_progress" &&
        ["complete","partial"].includes(j.StatisticsCoverage) && Array.isArray(j.Hands) && Array.isArray(j.Pauses) &&
        Number.isInteger(j.PriorCompletedHands) && j.PriorCompletedHands >= 0 &&
        j.Hands.every((h,i) => validHand(h,j.GameID,j.PriorCompletedHands+i+1,true)) &&
        j.Pauses.every(p => p && typeof p.Reason === "string" && Number.isFinite(p.ActiveMs) && p.ActiveMs >= 0),
        "invalid stats checkpoint");
      const s = record.state, next = record.jobs.some(job => job.name === "next");
      requireFact(j.PriorCompletedHands+j.Hands.length === s.handNumber-(next?0:1), "hand checkpoint mismatch");
      if (next) requireFact(j.CurrentHand === null, "completed hand still open");
      else {
        const h = j.CurrentHand;
        requireFact(validHand(h,j.GameID,s.handNumber,false) &&
          (h.PriorResolvedTricks || 0)+h.Tricks.length === sum(s.players.map(p=>p.tricks)), "live trick checkpoint mismatch");
      }
      const saved = copy(j);
      if (saved.SchemaVersion === 1) upgrade(saved);
      // Internal checkpoint-only fields are not in the exported journal.
      if (!Array.isArray(saved.PendingPlays)) saved.PendingPlays = [];
      saved.PendingPlays = saved.PendingPlays.filter(p => record.state.trick.some(c =>
        p.SeatID === SEATS[c.playerIndex] && p.Card === c.cardStr));
      return saved;
    } catch (_) { return legacy(kind, record); }
  }

  // Compute counts only from observed hand/transaction events. Null means
  // unavailable (legacy save), not zero. Engine cumulative totals are the
  // authoritative Arena score, including its last hand.
  function snapshot(j, status, elapsed, final = null) {
    const r = copy(j);
    delete r.OpenDecision;
    delete r.PendingPlays;
    delete r.LegacyOpenDecision;
    const hs = [...r.Hands, ...(r.CurrentHand ? [r.CurrentHand] : [])];
    for (const h of hs) h.TimingCoverage = handCoverage(h);
    const complete = r.StatisticsCoverage === "complete" && hs.every(h => h.TimingCoverage === "complete")
      && r.Pauses.every(p => p.ResumedAt !== null || (p === r.Pauses.at(-1) && status !== "completed" && p.ActiveMs === ms(elapsed)));
    const any = hs.some(h => h.TimingCoverage !== "unavailable") || r.Pauses.some(p => p.ResumedAt !== null);
    r.TimingCoverage = complete ? "complete" : any ? "partial" : "unavailable";
    r.GameStatus = status;
    r.EndDateTime = status === "in_progress" ? null : iso();
    r.ActivePlayMs = ms(elapsed);
    r.ActivePlaySeconds = r.ActivePlayMs / 1000;
    r.ElapsedSeconds = r.StartDateTime ? Math.max(r.ActivePlaySeconds,
      (Date.parse(r.EndDateTime || iso())-Date.parse(r.StartDateTime))/1000) : null;
    r.PauseCount = j.StatisticsCoverage === "complete" ? j.Pauses.length : null;
    r.TotalHands = j.PriorCompletedHands+j.Hands.length;
    r.CompletedHandTricks = r.TotalHands*17;
    r.TotalTricks = r.CompletedHandTricks + (j.CurrentHand ? (j.CurrentHand.PriorResolvedTricks || 0)+j.CurrentHand.Tricks.length : 0);
    r.TiebreakerHands = j.GameType === "arena" ? (j.StatisticsCoverage === "complete" ?
      j.Hands.filter(h=>h.IsTiebreakerHand).length : null) : 0;
    r.WinningSeatID = status === "completed" && j.GameType === "arena" ? SEATS[final?.winner] || null : null;
    r.WinningPlayerID = null; // No authenticated accounts yet.
    r.ThresholdReachedSeats = r.WinningSeatID ? (final.thresholdPlayers || []).map(i=>SEATS[i]) : [];
    const exchanges = [...j.Hands, ...(j.CurrentHand?[j.CurrentHand]:[])].flatMap(h=>h.Plucks);
    const full = j.StatisticsCoverage === "complete";
    const handFactsKnown = j.PriorCompletedHands === 0;
    const totals = final?.totals || (j.GameType === "arena" ?
      j.Hands.at(-1)?.Players.map(p=>({earned:p.CumulativeEarned,against:p.CumulativeAgainst})) || j.PriorArenaTotals : null);
    r.Players = SEATS.map((id,i) => {
      const hands = j.Hands.map(h=>h.Players[i]);
      const count = predicate => hands.filter(predicate).length;
      const total = field => sum(hands.map(p=>p[field]));
      const events = exchanges.filter(p=>p.Plucker===id);
      const earned = totals ? totals[i].earned : handFactsKnown ? total("PlucksEarned") : null;
      const against = totals ? totals[i].against : handFactsKnown ? total("PlucksAgainst") : null;
      const diff = earned === null || against === null ? null : earned-against;
      return {
        GameID:j.GameID, SeatID:id, PlayerID:null, PlayerType:i===2?"human":"ai", PlayerPosition:i,
        TotalQuota:handFactsKnown?total("Quota"):null, TricksWon:handFactsKnown?total("TricksWon"):null,
        TricksVsQuota:diff, QuotasMet:handFactsKnown?count(p=>p.TricksVsQuota===0):null,
        QuotasExceeded:handFactsKnown?count(p=>p.TricksVsQuota>0):null,
        QuotasMissed:handFactsKnown?count(p=>p.TricksVsQuota<0):null,
        PlucksEarned:earned, PlucksAgainst:against,
        PlucksAttempted:full?events.filter(p=>p.RequestedSuit!==null).length:null,
        PlucksSuccessful:full?events.filter(p=>p.Result==="success").length:null,
        PlucksFailed:full?events.filter(p=>p.RequestedSuit!==null&&p.Result!=="success").length:null,
        PlucksNoLegalSuit:full?events.filter(p=>p.Result==="no_legal_suit").length:null,
        PlucksUnused:full&&earned!==null?earned-events.length:null,
        NetScore:diff, DealerCount:handFactsKnown?count(p=>p.DealerPosition==="dealer"):null,
        WinFlag:r.WinningSeatID?id===r.WinningSeatID:null,
        FinishPosition:r.WinningSeatID&&totals?1+totals.filter(p=>p.earned-p.against>diff).length:null
      };
    });
    return r;
  }

  // An open opportunity is keyed by type and seat. Its monotonic start is
  // frozen in the existing saved journal. An old in-flight opportunity is unknown.
  function openDecision(j, data, elapsed) {
    if (!data || !j.CurrentHand || !seat(data.seat)) {
      j.OpenDecision = null;
      j.LegacyOpenDecision = false;
      return;
    }
    if (j.OpenDecision?.kind === data.kind && j.OpenDecision?.seat === data.seat) return;
    j.OpenDecision = { ...data, start: j.LegacyOpenDecision ? null : ms(elapsed) };
    j.LegacyOpenDecision = false;
  }
  function takeDecision(j, kind, seatIndex, elapsed, startKey, endKey) {
    const d = j.OpenDecision;
    const start = d?.kind === kind && d?.seat === seatIndex ? d.start : null;
    j.OpenDecision = null;
    j.LegacyOpenDecision = false;
    return { [startKey]: Number.isSafeInteger(start) && start >= 0 && start <= ms(elapsed) ? start : null,
      [endKey]: Number.isSafeInteger(start) && start >= 0 && start <= ms(elapsed) ? ms(elapsed) : null };
  }
  function upgrade(j) {
    j.SchemaVersion = SCHEMA;
    j.EngineVersion = "task15";
    j.OpenDecision = null;
    j.PendingPlays = [];
    j.LegacyOpenDecision = true;
    for (const h of [...j.Hands, ...(j.CurrentHand ? [j.CurrentHand] : [])]) {
      h.TrumpDecisionStartedActiveMs = h.TrumpDecisionEndedActiveMs = null;
      for (const p of h.Plucks) p.DecisionStartedActiveMs = p.DecisionEndedActiveMs = null;
      for (const t of h.Tricks) for (const p of t.Plays) {
        p.TurnStartedActiveMs = p.CardPlayedActiveMs = p.LegalCardCount = null;
      }
    }
    for (const p of j.Pauses) p.PausedBySeatID = p.ResumedAt = p.ResumedActiveMs = null;
  }
  function handCoverage(h) {
    const facts = [...h.Plucks.map(p => p.DecisionStartedActiveMs),
      ...h.Tricks.flatMap(t => t.Plays.map(p => p.TurnStartedActiveMs))];
    if (h.TrumpSuit) facts.push(h.TrumpDecisionStartedActiveMs);
    if (h.StatisticsCoverage === "complete" && facts.every(Number.isSafeInteger) &&
        h.Tricks.every(t => t.Plays.every(p => Number.isSafeInteger(p.LegalCardCount)))) return "complete";
    return facts.some(Number.isSafeInteger) ? "partial" : "unavailable";
  }

  function apply(j, event, data, elapsed) {
    if (!j) return;
    switch(event) {
      case "hand": j.OpenDecision = null; j.PendingPlays = []; j.LegacyOpenDecision = false; beginHand(j,data,elapsed); break;
      case "decision": case "decisionSync": openDecision(j,data,elapsed); break;
      case "cardAccepted":
        j.PendingPlays.push({ SeatID: SEATS[data.seat], Card: data.card, LegalCardCount: data.legalCount,
          ...takeDecision(j, "card", data.seat, elapsed, "TurnStartedActiveMs", "CardPlayedActiveMs") });
        break;
      case "undoTrick": j.PendingPlays = []; j.OpenDecision = null; j.LegacyOpenDecision = false; break;
      case "trump":
        if (j.CurrentHand && SUITS.includes(data.trump)) {
          j.CurrentHand.TrumpSuit = data.trump;
          Object.assign(j.CurrentHand, takeDecision(j, "trump", data.seat, elapsed,
            "TrumpDecisionStartedActiveMs", "TrumpDecisionEndedActiveMs"));
        }
        break;
      case "play": openPlay(j,data); break;
      case "pluck": pluck(j,data,elapsed); break;
      case "trick": resolve(j,data,elapsed); break;
      case "handComplete": completeHand(j,data,elapsed); break;
      case "pause": j.Pauses.push({Reason:data.reason, At:iso(), ActiveMs:ms(elapsed),
        PausedBySeatID:data.manual ? "YOU" : null, ResumedAt:null, ResumedActiveMs:null}); break;
      case "resume": {
        const p = j.Pauses.at(-1);
        // Only pair a genuine pause with its resume. Legacy historical pauses
        // are intentionally left unknown unless the active clock is identical.
        if (p && p.ResumedAt === null && p.ActiveMs === ms(elapsed)) {
          p.ResumedAt = iso(); p.ResumedActiveMs = ms(elapsed);
        }
        break;
      }
    }
  }

  window.PluckGameStats = Object.freeze({start, restore, apply, snapshot, persist, readRecord, list, terminal});
})();
