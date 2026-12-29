// Task 16A | 2026-12-29 ET | Security gates, verified registration, recovery and lockout | Lines: 646 -> 664. Gameplay engines and CSS unchanged.
// TASK 16 | 2026-12-29 EST | Durable local synchronization hooks only.
// Original gameplay, timing, session storage keys and public layout unchanged.
// Old lines: 635; new lines: 646; diff: +11.
// TASK 15 | 2026-12-29 05:00 EST | js/game-session.js
// Individual timing from accepted actions; preserves all rules, AI, scoring and appearance.
// Old lines: 624; new lines: 635; difference: +11.
// Existing historical change log retained below.
// =========================================================
// FILE: docs/js/game-session.js
// CHANGE DATE: 2026-12-27 15:54:03 EST (UTC-0500)
// ACTION: Full file replacement | Task 9, Player statistics and game history
// BASELINE: 0cd7318c (Task 8 verified main)
// ISSUE / ROOT CAUSE:
// Session checkpoints did not retain statistics or completed results.
// FIX:
// Share the GameID and active timer with the statistics journal; checkpoint
// statistics, archive results before clearing the game, and report storage failures.
// LINE COUNT:
// Old: 498
// New: 624
// Difference: +126 (statistics feature and audit header).
// UNTOUCHED:
// Named continuation scheduler, gameplay rules, AI, and original timer semantics.
// =========================================================

// =========================================================
// FILE: docs/js/game-session.js
// CHANGE DATE: 2026-12-27 15:09:42 EST (UTC-0500)
// ACTION: New shared file | Task 7, Game Management
// BASELINE: f87f2f30 (Task 6 verified main)
// ISSUE / ROOT CAUSE:
// Neither engine measured active time or maintained an unfinished game
// across focus loss or reload.
// FIX:
// Shared active clock, suspend/resume, named timer continuation, validated
// versioned storage, conflict protection, confirmed discard, final time and
// focus/page lifecycle handling.
// LINE COUNT:
// Old: 0
// New: 498
// Difference: +498 (new session feature and audit header).
// UNTOUCHED:
// No gameplay rules or AI decision logic in this module.
// =========================================================

(function () {
  "use strict";

  const SCHEMA = 1;
  const MAX_DELAY = 60000;
  const HEARTBEAT_MS = 250;
  const CHECKPOINT_MS = 5000;
  const copy = value => JSON.parse(JSON.stringify(value));
  const now = () => performance.now();

  function format(ms) {
    const seconds = Math.floor(Math.max(0, ms) / 1000);
    return [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, seconds % 60]
      .map(n => String(n).padStart(2, "0")).join(":");
  }

  function validate(s, jobs, deck, modes, arena) {
    const int = (v, min, max = Number.MAX_SAFE_INTEGER) => Number.isSafeInteger(v) && v >= min && v <= max;
    const seat = v => int(v, 0, 2);
    const suit = v => ["S", "H", "D", "C"].includes(v);
    const validDeck = new Set(deck);
    const card = v => validDeck.has(v);
    const unique = a => new Set(a).size === a.length;
    const cards = (a, max = 17) => Array.isArray(a) && a.length <= max && a.every(card) && unique(a);
    const trickCards = a => Array.isArray(a) && a.length <= 3 &&
      a.every(t => t && seat(t.playerIndex) && card(t.cardStr)) &&
      unique(a.map(t => t.playerIndex)) && unique(a.map(t => t.cardStr));
    const queue = q => Array.isArray(q) && q.length <= 17 &&
      q.every(x => x && seat(x.pluckerIndex) && seat(x.pluckeeIndex) && x.pluckerIndex !== x.pluckeeIndex);
    if (!s || !Object.hasOwn(modes, s.quotaMode) || !seat(s.dealerIndex) ||
        !["DEAL", "PLUCK", "TRUMP_PICK", "PLAY"].includes(s.phase) ||
        !int(s.handNumber, 1) || !seat(s.turnIndex) ||
        !int(s.trickNumber, 0, arena ? 17 : 18) ||
        typeof s.firstHandDone !== "boolean" || typeof s.trumpOpen !== "boolean" ||
        !(s.trumpSuit === null || suit(s.trumpSuit)) || !(s.leadSuit === null || suit(s.leadSuit)) ||
        !trickCards(s.trick) || !Array.isArray(s.players) || s.players.length !== 3 ||
        typeof s.message !== "string" || typeof s.activePluck !== "boolean" ||
        !queue(s.pluckQueue) || !(s.pendingPlucks === null || queue(s.pendingPlucks)) ||
        (s.activePluck && !s.pluckQueue.length) || !Array.isArray(s.usedSuits) || s.usedSuits.length > 6 ||
        !s.usedSuits.every(x => Array.isArray(x) && x.length === 2 && /^[012]-[012]$/.test(x[0]) &&
          x[0][0] !== x[0][2] && Array.isArray(x[1]) && x[1].length <= 4 && x[1].every(suit) && unique(x[1])) ||
        !unique(s.usedSuits.map(x => x[0]))) return false;
    const q = modes[s.quotaMode].quotas;
    if (!s.players.every((p, i) => p && p.id === ["AI2", "AI3", "YOU"][i] && cards(p.hand) &&
        int(p.tricks, 0, 17) && int(p.plucksEarned, 0, 17) && int(p.plucksSuffered, 0, 17) &&
        p.quota === q[(i - s.dealerIndex + 3) % 3])) return false;
    const live = [...s.players.flatMap(p => p.hand), ...s.trick.map(t => t.cardStr)];
    if (!unique(live) || live.length > 51) return false;
    const job = jobs[0], name = job?.name, data = job?.data;
    const won = s.players.reduce((n, p) => n + p.tricks, 0);
    if (won > 17) return false;
    if (s.phase !== "PLAY") {
      if (won !== 0 || live.length !== 51 || s.trick.length !== 0 || s.trickNumber !== 0) return false;
      if (s.phase === "DEAL" && !(name === "phase" && data?.expectedPhase === "DEAL" &&
           data.nextPhase === (s.pluckQueue.length ? "PLUCK" : "TRUMP_PICK") && s.trumpSuit === null)) return false;
      if (s.phase === "PLUCK") {
        if (s.trumpSuit !== null) return false;
        if (arena) {
          if (s.pluckEventBusy) { if (name !== "pluck" || data !== "FINISH") return false; }
          else if (s.pluckQueue[0]?.pluckerIndex === 2) { if (job) return false; }
          else if (!s.pluckQueue.length || name !== "pluck" || data !== "AI") return false;
        } else if (job || !s.pluckQueue.length) return false;
      }
      if (s.phase === "TRUMP_PICK") {
        if (s.trumpSuit === null) { if (s.dealerIndex !== 2 || job) return false; }
        else if (name !== "phase" || data?.expectedPhase !== "TRUMP_PICK" || data.nextPhase !== "PLAY") return false;
      }
    } else {
      if (!suit(s.trumpSuit) || !int(s.trickNumber, 1, arena ? 17 : 18)) return false;
      if (name === "next") {
        if (live.length || won !== 17 || s.trick.length || data !== null) return false;
      } else {
        if (s.trickNumber > 17 || live.length !== 51 - (s.trickNumber - 1) * 3) return false;
        if (name === "advance") {
          if (s.trick.length !== 3 || !seat(data) || won !== s.trickNumber) return false;
        } else {
          if (won !== s.trickNumber - 1) return false;
          if (name === "resolve") { if (s.trick.length !== 3 || data !== null) return false; }
          else if (name === "ai") { if (s.trick.length >= 3 || data !== s.turnIndex || data === 2) return false; }
          else if (name === "kick") { if (data !== null) return false; }
          else if (job || s.turnIndex !== 2 || s.trick.length >= 3) return false;
        }
      }
    }
    if (arena) {
      if (![8, 10, 12].includes(s.threshold) || !["EASY", "NORMAL", "HARD"].includes(s.difficulty) ||
          !Array.isArray(s.gameTotals) || s.gameTotals.length !== 3 ||
          !s.gameTotals.every(p => p && int(p.earned, 0) && int(p.against, 0)) ||
          !cards(s.lastDealtDeck, 51) || s.lastDealtDeck.length !== 51 ||
          typeof s.pluckEventBusy !== "boolean" ||
          !(s.lastPluckEvent === null || (s.lastPluckEvent && ["S", "H", "D", "C", "none", null].includes(s.lastPluckEvent.suit) &&
            ["title", "give", "take", "impact"].every(k => typeof s.lastPluckEvent[k] === "string"))) ||
          !Array.isArray(s.completedTrickLog) || s.completedTrickLog.length > 17 ||
          !s.completedTrickLog.every((t, i) => t && t.trickNumber === i + 1 &&
            ["AI2", "AI3", "YOU"].includes(t.winner) && trickCards(t.cards) && t.cards.length === 3) ||
          s.completedTrickLog.length !== won) return false;
      const snap = s.currentTrickSnapshot;
      if (s.phase !== "PLAY" || name === "next" || name === "advance") {
        if (snap !== null) return false;
      } else {
        if (!snap || !Array.isArray(snap.hands) || snap.hands.length !== 3 || !snap.hands.every(h => cards(h)) ||
            !unique(snap.hands.flat()) || !Array.isArray(snap.tricksWon) || snap.tricksWon.length !== 3 ||
            !snap.tricksWon.every(v => int(v, 0, 17)) ||
            !seat(snap.turnIndex) || !(snap.leadSuit === null || suit(snap.leadSuit)) ||
            typeof snap.trumpOpen !== "boolean" || !trickCards(snap.trick) ||
            snap.trickNumber !== s.trickNumber) return false;
      }
      // The completed trick remains on the table during the advance delay.
      const history = name === "advance" ? s.completedTrickLog.slice(0, -1) : s.completedTrickLog;
      const historical = history.flatMap(t => t.cards.map(c => c.cardStr));
      if (!unique([...historical, ...live]) || historical.length + live.length !== 51) return false;
      if (s.pluckEventBusy !== (s.phase === "PLUCK" && name === "pluck" && data === "FINISH")) return false;
    }
    return true;
  }

  function create(adapter) {
    const realPage=location.pathname.startsWith("/real/");
    const syncAPI=window.PluckGameSync;
    const key = "pluck.session.v1." + (realPage?"real."+(syncAPI?.playerId||"unavailable")+".":"") + adapter.kind;
    const accessAllowed=()=>!realPage||!!syncAPI?.accessValid();
    const el = id => document.getElementById(id);
    const clock = el("sessionClock");
    const pauseBtn = el("sessionPauseBtn");
    const status = el("sessionSaveStatus");
    const dialog = el("sessionDialog");
    const heading = el("sessionDialogTitle");
    const detail = el("sessionDialogDetail");
    const time = el("sessionDialogClock");
    const resumeBtn = el("sessionResumeBtn");
    const newBtn = el("sessionNewBtn");
    const cancelBtn = el("sessionCancelDiscardBtn");
    const writer = window.crypto?.randomUUID?.() || String(Date.now()) + ":" + String(now()) + ":" + String(Math.random());

    let active = false, paused = false, finished = false, conflict = false, invalid = false;
    let elapsed = 0, startedAt = null, pulse = null, lastCheckpoint = 0;
    let expectedRaw = null, storageAvailable = true, sessionId = null, revision = 0;
    let confirmingDiscard = false, discardRaw = null, reason = "", warning = "";
    const jobs = new Map();
    const statsAPI = window.PluckGameStats;
    const syncBound = () => syncAPI?.owns(adapter.kind, sessionId);
    let stats = null, statsWarning = "", archiveWarning = "", practiceArchiveDirty = false;
    const pendingHistory = new Map();

    function record(event, data) {
      if (!stats || !active) return;
      try {
        statsAPI.apply(stats, event, data, elapsedMs());
        if (event === "handComplete" && (adapter.kind === "practice" || syncBound())) practiceArchiveDirty = true;
      } catch (_) {
        // A data collection problem must never change a card, score or turn.
        stats.StatisticsCoverage = "partial";
        stats.PartialReason = "A statistics event could not be validated.";
        if (stats.CurrentHand) stats.CurrentHand.StatisticsCoverage = "partial";
        statsWarning = "Some game statistics are unavailable.";
      }
    }

    function saveHistory(result) {
      if (!result) return true;
      try {
        statsAPI.persist(result);
        if (syncAPI?.owns(result.GameType, result.GameID)) syncAPI.notify(result.GameType, result.GameID);
        pendingHistory.delete(result.GameID);
        archiveWarning = pendingHistory.size ? "Some game history is not saved." : "";
        return true;
      } catch (_) {
        pendingHistory.set(result.GameID, result);
        archiveWarning = "Game history could not be saved. Browser storage may be full or unavailable.";
        updateClock();
        return false;
      }
    }

    function retryHistory() {
      for (const item of [...pendingHistory.values()]) saveHistory(item);
    }

    function archive(status, final = null) {
      if (!stats) return true;
      try { return saveHistory(statsAPI.snapshot(stats, status, elapsedMs(), final)); }
      catch (_) {
        statsWarning = "Game history could not be validated or saved.";
        updateClock();
        return false;
      }
    }

    function discardArchive(raw) {
      // A confirmed discard of another tab's save must use THAT save,
      // not the older tab's in-memory state or a completed match.
      if (raw !== null && raw !== expectedRaw) {
        const latest = decode(raw);
        if (latest) {
          try {
            const journal = statsAPI.restore(adapter.kind, latest);
            return saveHistory(statsAPI.snapshot(journal, "abandoned", latest.elapsedMs));
          } catch (_) { statsWarning = "Discarded game history unavailable."; return false; }
        }
        return true;
      }
      return !active || finished || archive("abandoned");
    }

    function elapsedMs() {
      return elapsed + (startedAt === null ? 0 : Math.max(0, now() - startedAt));
    }

    function updateClock() {
      const value = format(elapsedMs());
      clock.textContent = value;
      time.textContent = value;
      const finalClock = el("sessionFinalClock");
      if (finalClock) finalClock.textContent = value;
      pauseBtn.disabled = !active || paused || finished;
      status.textContent = [warning, statsWarning, archiveWarning, (syncAPI?.status(adapter.kind, sessionId) || (realPage?"Account access unavailable.":"Test play only. No account statistics."))].filter(Boolean).join(" ");
    }

    function storageFailed() {
      storageAvailable = false;
      warning = "Game is in memory only. Browser saving is unavailable.";
      updateClock();
    }

    function read() {
      if (!storageAvailable) return null;
      try { return window.localStorage.getItem(key); }
      catch (_) { storageFailed(); return null; }
    }

    function stopClock() {
      elapsed = elapsedMs();
      startedAt = null;
      if (pulse !== null) clearInterval(pulse);
      pulse = null;
      updateClock();
    }

    function startClock() {
      if (startedAt !== null) return;
      startedAt = now();
      lastCheckpoint = now();
      pulse = setInterval(() => {
        if (active && !paused && !finished) {
          if (!accessAllowed()) { pause("Account verification required."); return; }
          if (!foreground()) { pause("The screen lost focus."); return; }
          updateClock();
          if (now() - lastCheckpoint >= CHECKPOINT_MS) checkpoint();
        }
      }, HEARTBEAT_MS);
      updateClock();
    }

    function foreground() {
      return document.visibilityState !== "hidden" && document.hasFocus();
    }

    function remaining(job) {
      return job.handle === null ? job.remaining : Math.max(0, job.due - now());
    }

    function freezeJobs() {
      for (const job of jobs.values()) {
        job.remaining = remaining(job);
        if (job.handle !== null) clearTimeout(job.handle);
        job.handle = null;
      }
    }

    function clear() {
      for (const job of jobs.values()) if (job.handle !== null) clearTimeout(job.handle);
      jobs.clear();
    }

    function cancel(name) {
      const job = jobs.get(name);
      if (job?.handle !== null && job?.handle !== undefined) clearTimeout(job.handle);
      jobs.delete(name);
    }

    function arm(job) {
      if (paused || job.handle !== null) return;
      job.due = now() + job.remaining;
      const handle = setTimeout(() => {
        if (jobs.get(job.name) !== job || job.handle !== handle) return;
        // Blur/pagehide events can arrive late; recheck focus and save ownership
        // before the engine mutates any cards or scores.
        if (!canAct()) return;
        jobs.delete(job.name);
        job.handle = null;
        adapter.run(job.name, job.data);
        checkpoint();
      }, job.remaining);
      job.handle = handle;
    }

    function schedule(name, delay, data = null) {
      if (!adapter.jobNames.includes(name)) throw new Error("Unknown session action: " + name);
      cancel(name);
      const job = { name, data: copy(data), remaining: delay, due: 0, handle: null };
      jobs.set(name, job);
      arm(job);
    }

    function jobList() {
      return Array.from(jobs.values(), job => ({ name: job.name, data: copy(job.data), remaining: remaining(job) }));
    }

    function showDialog() {
      updateClock();
      heading.textContent = confirmingDiscard ? "Discard saved game?" : invalid ? "Saved game unavailable" : "Game Paused";
      const summary = active && !invalid ? adapter.summary() : "";
      detail.textContent = confirmingDiscard
        ? "Starting a new game permanently discards the unfinished game on this device."
        : [reason, summary, warning, statsWarning, archiveWarning, (syncAPI?.status(adapter.kind, sessionId) || (realPage?"Account access unavailable.":"Test play only. No account statistics."))].filter(Boolean).join(" ");
      resumeBtn.textContent = conflict ? "Resume Latest Saved Game" : "Resume Game";
      resumeBtn.disabled = invalid || (!active && !conflict) || confirmingDiscard;
      newBtn.textContent = confirmingDiscard ? "Discard and Start New Game" : "Start New Game";
      cancelBtn.hidden = !confirmingDiscard;
      if (!dialog.open) dialog.showModal();
    }

    function closeDialog() {
      confirmingDiscard = false;
      if (dialog.open) dialog.close();
    }

    function conflictPause() {
      const wasRunning = active && !paused && !finished;
      paused = true;
      conflict = true;
      invalid = false;
      confirmingDiscard = false;
      reason = "Another tab changed this saved game. Resume the latest save or start a new game.";
      freezeJobs();
      stopClock();
      if (wasRunning) record("pause", { reason });
      showDialog();
    }

    function currentSaveMatches() {
      if (!storageAvailable) return true;
      const raw = read();
      if (!storageAvailable || raw === expectedRaw) return true;
      conflictPause();
      return false;
    }

    function checkpoint() {
      if (!active || finished || conflict || invalid) return;
      // At the end of an accepted transition, the next legal action is available.
      // Repeated checkpoints do not reset the open decision; paused time is frozen.
      if (!paused && stats) record("decisionSync", adapter.decision?.() || null);
      if (!storageAvailable) {
        if (practiceArchiveDirty && archive("in_progress")) practiceArchiveDirty = false;
        return;
      }
      if (!currentSaveMatches()) return;
      const savedCheckpoint = {
        schema: SCHEMA, kind: adapter.kind, sessionId, revision: revision + 1,
        writer, savedAt: Date.now(), elapsedMs: elapsedMs(),
        state: adapter.capture(), jobs: jobList(), stats
      };
      try {
        const raw = JSON.stringify(savedCheckpoint);
        window.localStorage.setItem(key, raw);
        expectedRaw = raw;
        revision = savedCheckpoint.revision;
        lastCheckpoint = now();
      } catch (_) { storageFailed(); }
      if (practiceArchiveDirty && archive("in_progress")) practiceArchiveDirty = false;
    }

    function pause(message = "You paused the game.") {
      if (!active || paused || finished) return;
      paused = true;
      confirmingDiscard = false;
      reason = message;
      freezeJobs();
      stopClock();
      record("pause", { reason: message, manual: message === "You paused the game." });
      checkpoint();
      if (syncBound() && !conflict && !invalid && (stats?.CurrentHand || stats?.Hands.length)) archive("in_progress");
      showDialog();
    }

    function canAct() {
      if (!accessAllowed()) { if(active&&!paused)pause("Account verification required."); return false; }
      if (paused || finished) return false;
      if (active && !foreground()) {
        pause("The screen lost focus.");
        return false;
      }
      return !active || currentSaveMatches();
    }

    function act(fn) {
      if (!canAct()) return;
      fn();
      checkpoint();
    }

    function decode(raw) {
      try {
        const record = JSON.parse(raw);
        if (!record || record.schema !== SCHEMA || record.kind !== adapter.kind ||
            typeof record.sessionId !== "string" || !record.sessionId ||
            (realPage ? !syncAPI?.owns(adapter.kind,record.sessionId) : record.sessionId.startsWith("a16a-")) ||
            !Number.isSafeInteger(record.revision) || record.revision < 1 ||
            !Number.isFinite(record.elapsedMs) || record.elapsedMs < 0 ||
            !Array.isArray(record.jobs) || record.jobs.length > 1 ||
            record.jobs.some(job => !job || !adapter.jobNames.includes(job.name) ||
              !Number.isFinite(job.remaining) || job.remaining < 0 || job.remaining > MAX_DELAY) ||
            !adapter.validate(record.state, record.jobs)) return null;
        return record;
      } catch (_) { return null; }
    }

    function restoreRecord(raw, message) {
      clear();
      stopClock();
      expectedRaw = raw;
      conflict = false;
      confirmingDiscard = false;
      finished = false;
      let record = decode(raw);
      if (record) {
        try {
          const existing = statsAPI.readRecord(adapter.kind, record.sessionId);
          if (existing && statsAPI.terminal(existing)) record = null;
        } catch (_) { /* Storage unavailable: retain valid gameplay recovery. */ }
      }
      paused = true;
      if (!record) {
        invalid = true;
        active = false;
        elapsed = 0;
        reason = "The save is missing, damaged or incompatible. The game was not restarted automatically.";
        showDialog();
        return false;
      }
      invalid = false;
      active = true;
      elapsed = record.elapsedMs;
      sessionId = record.sessionId;
      revision = record.revision;
      stats = statsAPI.restore(adapter.kind, record);
      // A normal pagehide already records a pause. For crash recovery the start
      // is unknown; do not backdate or invent a pause event.
      if (record.stats?.SchemaVersion !== 2) stats.LegacyOpenDecision = true;
      statsWarning = stats.StatisticsCoverage === "partial" ? "Earlier game statistics are incomplete." : "";
      practiceArchiveDirty = (adapter.kind === "practice" || syncBound()) && stats.Hands.length > 0;
      // Set the named continuation before rebuilding the game controls.
      for (const job of record.jobs) schedule(job.name, job.remaining, job.data);
      adapter.restore(record.state);
      reason = message;
      showDialog();
      return true;
    }

    function boot() {
      const raw = read();
      expectedRaw = raw;
      // Archive is written first. If a crash leaves a stale unfinished
      // checkpoint behind, do not replay an already archived terminal game.
      if (raw !== null) {
        const saved = decode(raw);
        if (saved) {
          try {
            const existing = statsAPI.readRecord(adapter.kind, saved.sessionId);
            if (existing && statsAPI.terminal(existing)) {
              if (read() === raw) { window.localStorage.removeItem(key); expectedRaw = null; }
              updateClock();
              return;
            }
          } catch (_) { /* Normal session recovery remains available. */ }
        }
        restoreRecord(raw, "Your last game is saved.");
      } else updateClock();
    }

    function start(meta) {
      if (active || paused || !foreground() || !currentSaveMatches() || !accessAllowed()) return false;
      const admitted=realPage?syncAPI?.takeAdmission(adapter.kind):null;
      if(realPage&&!admitted){updateClock();return false;}
      active = true;
      finished = false;
      elapsed = 0;
      revision = 0;
      sessionId = admitted || (writer + ":" + Date.now());
      retryHistory();
      stats = statsAPI.start(adapter.kind, sessionId, meta);
      statsWarning = "";
      practiceArchiveDirty = false;
      startClock();
      return true;
    }

    let resuming=false;
    async function resume() {
      if (!paused || confirmingDiscard || invalid || !foreground() || resuming) return;
      if (conflict || !currentSaveMatches()) {
        const raw = read();
        if (!restoreRecord(raw, "The latest saved game was loaded.")) return;
      }
      if (!active) return;
      if(realPage){
        if(!syncAPI)return;
        const id=sessionId,raw=expectedRaw;
        resuming=true;
        let allowed=false;
        try{allowed=await syncAPI.authorize(adapter.kind,id);}finally{resuming=false;}
        if(!allowed||!paused||sessionId!==id||expectedRaw!==raw||!currentSaveMatches()||!foreground())return;
      }
      paused = false;
      closeDialog();
      record("resume");
      startClock();
      // Claim the latest save before letting any scheduled action run.
      checkpoint();
      if (paused) return;
      adapter.render();
      for (const job of jobs.values()) arm(job);
      updateClock();
    }

    function discard() {
      retryHistory();
      const raw = read();
      discardArchive(raw);
      if (storageAvailable) {
        // Explicit confirmation is required even if another tab owns the save.
        try { window.localStorage.removeItem(key); expectedRaw = null; }
        catch (_) { storageFailed(); }
      }
      clear();
      stopClock();
      active = paused = finished = conflict = invalid = false;
      elapsed = 0;
      revision = 0;
      sessionId = null;
      stats = null;
      practiceArchiveDirty = false;
      closeDialog();
      adapter.reset();
      updateClock();
    }

    function requestNew() {
      if(!accessAllowed())return;
      if (!active && !paused) {
        if (currentSaveMatches()) discard();
        return;
      }
      if (!paused) pause("Your game is paused.");
      if (confirmingDiscard) {
        if (storageAvailable && read() !== discardRaw) {
          conflictPause();
          reason = "The save changed during confirmation. Review the latest game before discarding it.";
          showDialog();
          return;
        }
        discard();
        return;
      }
      discardRaw = read();
      confirmingDiscard = true;
      showDialog();
    }

    function finish(final) {
      stopClock();
      clear();
      retryHistory();
      // The result must be archived before removing the unfinished save.
      // If storage refuses it, keep the last valid checkpoint for recovery.
      const ownsSave = !storageAvailable || currentSaveMatches();
      const archived = ownsSave && archive("completed", final);
      if (storageAvailable && archived && ownsSave) {
        try { window.localStorage.removeItem(key); expectedRaw = null; }
        catch (_) { storageFailed(); }
      }
      active = paused = false;
      finished = true;
      closeDialog();
      updateClock();
      return archived;
    }

    if (syncAPI) window.addEventListener("pluck-sync-status", () => {
      if (!accessAllowed() && active && !paused) pause("Account verification required.");
      if (paused && dialog.open) showDialog(); else updateClock();
    });
    pauseBtn.addEventListener("click", () => pause());
    resumeBtn.addEventListener("click", resume);
    newBtn.addEventListener("click", requestNew);
    cancelBtn.addEventListener("click", () => { confirmingDiscard = false; showDialog(); });
    dialog.addEventListener("cancel", e => e.preventDefault());
    document.addEventListener("visibilitychange", () => {
      if (document.visibilityState === "hidden") pause("The screen lost focus.");
    });
    window.addEventListener("blur", () => pause("The screen lost focus."));
    window.addEventListener("pagehide", () => pause("You left the game."));
    window.addEventListener("pageshow", () => { if (paused) showDialog(); });
    window.addEventListener("focus", () => { if (paused) showDialog(); });
    window.addEventListener("storage", e => {
      if ((e.key === key || e.key === null) && storageAvailable && read() !== expectedRaw) conflictPause();
    });

    return {
      boot, start, pause, resume, requestNew, finish, checkpoint, canAct, act, record,
      schedule, cancel, clear, has: name => jobs.has(name), jobList, elapsedMs,
      get paused() { return paused; }, get active() { return active; }
    };
  }

  window.PluckGameSession = Object.freeze({ create, format, validate });
})();
