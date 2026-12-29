// Task 22 | 2026-12-29 12:35 EST | Restore human pluck chooser visibility after an AI exchange, including saved games. Lines: 3003 -> 3006. Rules, timers, scores and layout unchanged.
// Task 19A | 2026-12-29 10:15 EST | Desktop display metadata only, existing engine rules and event handlers unchanged. Lines: 2993 -> 3003.
// TASK 15 | 2026-12-29 05:00 EST | js/demo2.js
// Individual timing from accepted actions; preserves all rules, AI, scoring and appearance.
// Old lines: 2978; new lines: 2993; difference: +15.
// Existing historical change log retained below.
/*
=========================================================
FILE: docs/js/demo2.js
CHANGE DATE: 2026-12-28 19:50:01 EST (-0500)
ACTION: Arena recovery | full file replacement
BASELINE: 26d4353b (Task 14; Arena unchanged since Task 10)
FIX: Add display-only rank/suit metadata and setup-phase CSS hook for readable card faces.
UNTOUCHED: Every game rule, deck, AI decision, score, threshold, journal, timer, save, resume, Back and click handler.
LINE COUNT: Old: 2955 | New: 2978 | Difference: +23
=========================================================
*/
// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-27 15:59:18 EST (UTC-0500)
// ACTION: Full file replacement | Task 10, Arena scoring display
// BASELINE: 9f285430 (Task 9 verified main)
// ISSUE / ROOT CAUSE:
// Cumulative gameTotals were only visible in the game-over modal.
// FIX:
// Render fixed seat rows from the canonical cumulative scores; distinguish
// lead, tie, threshold extension and winner. Use the same net format in the modal.
// LINE COUNT:
// Old: 2884
// New: 2955
// Difference: +71 (scoreboard feature and audit header).
// UNTOUCHED:
// All scoring calculations, hand completion, pluck priority, rules, AI, session persistence and statistics.
// =========================================================

// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-27 15:54:03 EST (UTC-0500)
// ACTION: Full file replacement | Task 9, Player statistics and game history
// BASELINE: 0cd7318c (Task 8 verified main)
// ISSUE / ROOT CAUSE:
// Arena cumulative scores and resolved trick log were transient.
// FIX:
// Record validated dealer, deal, trump, pluck, trick, hand and match facts.
// Archive final results using the canonical engine score.
// LINE COUNT:
// Old: 2855
// New: 2884
// Difference: +29 (statistics feature and audit header).
// UNTOUCHED:
// Rules, AI decisions, timer logic, card positions and score formulas.
// =========================================================

// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-27 15:09:42 EST (UTC-0500)
// ACTION: Full file replacement | Task 7, Game Management
// BASELINE: f87f2f30 (Task 6 verified main)
// ISSUE / ROOT CAUSE:
// Native gameplay callbacks could continue after blur, and Arena had no
// persistent session.
// FIX:
// Replace timeout callbacks with named, resumable jobs. Save all match
// state, completed/current tricks, pluck history and settings. Integrate
// timer, pause, reset confirmation and recovery.
// LINE COUNT:
// Old: 2841
// New: 2855
// Difference: +14 (named scheduler replaces old timer callbacks; added state adapter and audit header).
// UNTOUCHED:
// Deck, quotas, legal play, AI strategy, dealer rotation,
// pluck/scoring/tiebreak logic.
// =========================================================

// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-27 14:50:38 EST (UTC-0500)
// ACTION: Full file replacement | High Stakes Pluck, Task 6
// BASELINE: 18fc96d8 (Task 5 verified main)
// ISSUE / ROOT CAUSE:
// Quotas were hardcoded to 7-6-4, so the 9-5-3 variant could
// not be selected or carried through dealer rotations.
//
// FIX:
// Offer Classic (7-6-4) and High Stakes (9-5-3) before play.
// Classic is the initial default; reset retains the selected mode.
// Lock the selector once play begins; identify the mode in the HUD.
// Apply the selected quota set in dealer-left-right order on every
// hand, including any Arena tiebreaker hands.
// Preserve existing dealer pick phase guards.
//
// LINE COUNT:
// Old: 2736
// New: 2841
// Difference: +105 (mode controls, quota mapping and audit header).
//
// UNTOUCHED:
// All HTML/CSS, deck, trump, legal card play, trick resolution,
// pluck rules, AI strategy, dealer rotation, Task 5 tie-breaking,
// match thresholds, and existing timer behavior. No page redesign.
// =========================================================

// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-26 14:56:52 EST (UTC-0500)
// ACTION: Full file replacement | Pluck Rules Recovery, Task 5
// BASELINE: 355e78fc (Task 4 verified main)
// ISSUE / ROOT CAUSE:
// Repeated dealer-pick cards; pluck order interleaved victims;
// opponent-hand lookahead and repeated suits distorted blind plucks;
// overlapping pluck actions could advance the queue prematurely;
// tied match leaders were selected using secondary criteria.
//
// FIX:
// Single dealer-pick deck; complete each victim's plucks in order.
// Dealer-first/leftward tie priority retained for plucks.
// Blind choices for humans and AI, including lost void attempts;
// one attempted suit per ordered player pair per hand.
// Guard stale pluck controls and serialize existing pluck timers.
// At the threshold, tied highest differentials continue complete
// hands with all three seats, normal rotation, and cumulative totals.
//
// LINE COUNT:
// Old: 2712
// New: 2736
// Difference: +24 (rule guards, targeted logic and audit header).
//
// UNTOUCHED:
// All HTML/CSS, Practice markup, Task 3 Back/trick protections,
// deck composition, 7-6-4 quotas, trump/follow-suit/trick rules,
// match limit choices, non-pluck AI strategy and layout.
// =========================================================

// =========================================================
// FILE: docs/js/demo2.js
// CHANGE DATE: 2026-12-26 13:32:09 EST (UTC-0500)
// ACTION: Full file replacement | Arena Recovery, Task 3
// BASELINE: 7a46c88e (engine), 0a53e05b (Arena HTML)
//
// ISSUE:
// Back restored a trick but froze when an AI was the restored
// leader. A fourth card could be played before trick resolution.
//
// ROOT CAUSE:
// Back canceled the active AI timer without scheduling a new turn.
// Card entry did not enforce phase, turn, one play per player,
// maximum three cards, or protection against stale click handlers.
// Queued engine/advance/next-hand timers were not tracked.
//
// FIX:
// - Restart the engine after restoring the current trick.
// - Validate ALL card plays before mutating any hand or turn.
// - Disable invalid/out-of-turn card buttons and reject stale clicks.
// - Prevent duplicate resolution and block plays during resolution.
// - Track and cancel PLAY-phase timers when resetting or restoring.
// - Display RESOLVING TRICK instead of an actionable turn when full.
//
// LINE COUNT:
// Old: 2635
// New: 2712
// Difference: +77 (turn protection and timer tracking added).
//
// UNTOUCHED:
// All HTML, CSS and Practice files; deck, pick/dealer order, quotas,
// trump and follow-suit rules, pluck rules, AI strategy, scoring,
// match thresholds, game-over and completed-trick review rules.
// Non-PLAY phase timing and existing pick behavior remain unchanged.
// =========================================================

document.addEventListener("DOMContentLoaded", () => {
  "use strict";

  // ---------- helpers ----------
  const $ = (id) => document.getElementById(id);
  const setText = (el, txt) => { if (el) el.textContent = txt; };
  const show = (el, on = true) => { if (el) el.style.display = on ? "" : "none"; };

  function msg(txt) {
    if (msgEl) {
      msgEl.style.display = txt ? "block" : "none";
      msgEl.textContent = txt || "";
    }
  }

  function fail(txt) {
    console.error("[Demo2]", txt);
    msg(`ERROR: ${txt}`);
  }

  // ---------- DOM ----------
  const msgEl              = $("msg");
  const youHandEl          = $("youHand");
  const trickSlotsEl       = $("trickSlots");
  const resetBtn           = $("resetBtn");
  const backTrickBtn       = $("backTrickBtn");
  const reviewDealBtn      = $("reviewDealBtn");

  const trumpLabelEl       = $("trumpLabel");
  const booksSummaryEl     = $("booksSummary");
  const phaseValEl         = $("phaseVal");
  const dealerValEl        = $("dealerVal");
  const trickNumEl         = $("trickNum");
  const trickMaxEl         = $("trickMax");
  const turnBannerEl       = $("turnBanner");

  const pickPanelEl        = $("pickPanel");
  const pickBtn            = $("pickBtn");
  const pickOkBtn          = $("pickOkBtn");
  const pickReBtn          = $("pickReBtn");
  const pickStatusEl       = $("pickStatus");
  const pickAI2El          = $("pickAI2");
  const pickAI3El          = $("pickAI3");
  const pickYOUEl          = $("pickYOU");

  const trumpPanelEl       = $("trumpPanel");
  const trumpStatusEl      = $("trumpStatus");

  const pluckPanelEl       = $("pluckPanel");
  const pluckStatusEl      = $("pluckStatus");
  const pluckChoicesEl     = $("pluckChoices");
  const pluckNextBtn       = $("pluckNextBtn");

  const pluckEventPanelEl  = $("pluckEventPanel");
  const pluckEventCardEl   = $("pluckEventCard");
  const pluckEventTitleEl  = $("pluckEventTitle");
  const pluckEventGiveEl   = $("pluckEventGive");
  const pluckEventTakeEl   = $("pluckEventTake");
  const pluckEventImpactEl = $("pluckEventImpact");

  const ai2HandEl          = $("ai2Hand");
  const ai3HandEl          = $("ai3Hand");
  const ai2QuotaEl         = $("ai2Quota");
  const ai3QuotaEl         = $("ai3Quota");
  const youQuotaEl         = $("youQuota");
  const ai2TricksEl        = $("ai2Tricks");
  const ai3TricksEl        = $("ai3Tricks");
  const youTricksEl        = $("youTricks");

  const gameLen8Btn         = $("gameLen8");
  const gameLen10Btn        = $("gameLen10");
  const gameLen12Btn        = $("gameLen12");
  const gameLengthHintEl    = $("gameLengthHint");

  const matchScoreThresholdEl = $("matchScoreThreshold");
  const matchScoreStatusEl = $("matchScoreStatus");
  const matchScoreCells = ["AI2", "AI3", "YOU"].map(id => ({
    row: $("matchScoreRow" + id),
    earned: $("matchScoreEarned" + id),
    against: $("matchScoreAgainst" + id),
    net: $("matchScoreNet" + id)
  }));

  const gameOverModalEl     = $("gameOverModal");
  const gameOverThresholdEl = $("gameOverThreshold");
  const gameOverBodyEl      = $("gameOverBody");
  const gameOverFooterEl    = $("gameOverFooter");
  const newGameBtn          = $("newGameBtn");

  let aiDifficultyWrapEl    = null;
  let aiDifficultyHintEl    = null;
  let aiEasyBtn             = null;
  let aiNormalBtn           = null;
  let aiHardBtn             = null;

  const required = [
    ["youHand", youHandEl],
    ["trickSlots", trickSlotsEl],
    ["pickBtn", pickBtn],
    ["pickOkBtn", pickOkBtn],
    ["pickReBtn", pickReBtn],
    ["pickStatus", pickStatusEl],
    ["pickAI2", pickAI2El],
    ["pickAI3", pickAI3El],
    ["pickYOU", pickYOUEl],
    ["pickPanel", pickPanelEl],
    ["trumpPanel", trumpPanelEl],
    ["trumpStatus", trumpStatusEl],
    ["pluckPanel", pluckPanelEl],
    ["pluckStatus", pluckStatusEl],
    ["pluckChoices", pluckChoicesEl],
    ["pluckNextBtn", pluckNextBtn],
    ["pluckEventPanel", pluckEventPanelEl],
    ["pluckEventCard", pluckEventCardEl],
    ["pluckEventTitle", pluckEventTitleEl],
    ["pluckEventGive", pluckEventGiveEl],
    ["pluckEventTake", pluckEventTakeEl],
    ["pluckEventImpact", pluckEventImpactEl],
    ["trumpLabel", trumpLabelEl],
    ["booksSummary", booksSummaryEl],
    ["phaseVal", phaseValEl],
    ["dealerVal", dealerValEl],
    ["backTrickBtn", backTrickBtn]
  ];

  const missing = required.filter(([, el]) => !el).map(([name]) => name);
  if (missing.length) {
    fail(`Missing required DOM ids: ${missing.join(", ")}`);
    return;
  }

  // ---------- constants ----------
  const TOTAL_TRICKS = 17;
  const SUITS = ["S", "H", "D", "C"];
  const BRBR = ["S", "H", "C", "D"];
  const RANKS_NO_2 = ["3","4","5","6","7","8","9","10","J","Q","K","A"];
  const RANK_VALUE = {
    "2": 2, "3": 3, "4": 4, "5": 5, "6": 6, "7": 7,
    "8": 8, "9": 9, "10": 10, "J": 11, "Q": 12, "K": 13, "A": 14
  };

  const CARD_BIG_JOKER = "BJ";
  const CARD_LITTLE_JOKER = "LJ";
  const CARD_OPEN_LEAD = "2C";
  const ENDGAME_TRICK_THRESHOLD = 5;

  const AI_DELAY = 240;
  const RESOLVE_DELAY = 260;
  const BETWEEN_TRICKS = 240;
  const PLUCK_EVENT_DELAY = 1200;

  // ---------- difficulty ----------
  let AI_DIFFICULTY = "NORMAL";

  function aiProfile() {
    if (AI_DIFFICULTY === "EASY") {
      return {
        urgencyAggression: 0.75,
        leadStrengthBias: 0.80,
        cheapestWinnerBias: 0.65,
        pluckValueWeight: 0.70,
        trumpValueWeight: 0.75,
        trumpOpenBias: 0.70,
        preserveTrumpBias: 1.10,
        endgameBias: 0.75,
        winnerSteeringBias: 0.70,
        randomness: 0.22
      };
    }

    if (AI_DIFFICULTY === "HARD") {
      return {
        urgencyAggression: 1.30,
        leadStrengthBias: 1.20,
        cheapestWinnerBias: 1.25,
        pluckValueWeight: 1.25,
        trumpValueWeight: 1.20,
        trumpOpenBias: 1.20,
        preserveTrumpBias: 0.90,
        endgameBias: 1.35,
        winnerSteeringBias: 1.30,
        randomness: 0.00
      };
    }

    return {
      urgencyAggression: 1.00,
      leadStrengthBias: 1.00,
      cheapestWinnerBias: 1.00,
      pluckValueWeight: 1.00,
      trumpValueWeight: 1.00,
      trumpOpenBias: 1.00,
      preserveTrumpBias: 1.00,
      endgameBias: 1.00,
      winnerSteeringBias: 1.00,
      randomness: 0.08
    };
  }

  function aiNoise(scale = 10) {
    const profile = aiProfile();
    if (!profile.randomness) return 0;
    return (Math.random() - 0.5) * scale * profile.randomness;
  }

  function updateDifficultyUI() {
    const btns = [aiEasyBtn, aiNormalBtn, aiHardBtn].filter(Boolean);

    for (const btn of btns) {
      const isActive = btn.dataset.aiDifficulty === AI_DIFFICULTY;
      btn.classList.toggle("activeLength", isActive);
      btn.classList.toggle("btn-secondary", !isActive);
      btn.disabled = phase !== "PICK_DEALER";
    }

    if (aiDifficultyHintEl) {
      aiDifficultyHintEl.textContent = `AI Difficulty: ${AI_DIFFICULTY}`;
    }
  }

  function setAIDifficulty(level) {
    if (!["EASY", "NORMAL", "HARD"].includes(level)) return;
    if (!session.canAct() || phase !== "PICK_DEALER") return;
    AI_DIFFICULTY = level;
    updateDifficultyUI();
  }

  function createDifficultyControls() {
    if (aiDifficultyWrapEl) return;

    const host = gameLengthHintEl?.parentElement || pickPanelEl;
    if (!host) return;

    aiDifficultyWrapEl = document.createElement("div");
    aiDifficultyWrapEl.id = "aiDifficultyWrap";
    aiDifficultyWrapEl.style.marginTop = "12px";
    aiDifficultyWrapEl.style.display = "flex";
    aiDifficultyWrapEl.style.flexDirection = "column";
    aiDifficultyWrapEl.style.gap = "8px";

    const title = document.createElement("div");
    title.textContent = "AI Difficulty";
    title.style.fontWeight = "700";
    title.style.letterSpacing = ".04em";

    const row = document.createElement("div");
    row.style.display = "flex";
    row.style.flexWrap = "wrap";
    row.style.gap = "8px";

    aiEasyBtn = document.createElement("button");
    aiEasyBtn.type = "button";
    aiEasyBtn.className = "btn gameLengthBtn";
    aiEasyBtn.dataset.aiDifficulty = "EASY";
    aiEasyBtn.textContent = "Easy";

    aiNormalBtn = document.createElement("button");
    aiNormalBtn.type = "button";
    aiNormalBtn.className = "btn gameLengthBtn";
    aiNormalBtn.dataset.aiDifficulty = "NORMAL";
    aiNormalBtn.textContent = "Normal";

    aiHardBtn = document.createElement("button");
    aiHardBtn.type = "button";
    aiHardBtn.className = "btn gameLengthBtn";
    aiHardBtn.dataset.aiDifficulty = "HARD";
    aiHardBtn.textContent = "Hard";

    aiDifficultyHintEl = document.createElement("div");
    aiDifficultyHintEl.id = "aiDifficultyHint";
    aiDifficultyHintEl.style.opacity = ".9";
    aiDifficultyHintEl.style.fontSize = ".95rem";

    row.appendChild(aiEasyBtn);
    row.appendChild(aiNormalBtn);
    row.appendChild(aiHardBtn);

    aiDifficultyWrapEl.appendChild(title);
    aiDifficultyWrapEl.appendChild(row);
    aiDifficultyWrapEl.appendChild(aiDifficultyHintEl);

    if (gameLengthHintEl && gameLengthHintEl.parentElement === host) {
      gameLengthHintEl.insertAdjacentElement("afterend", aiDifficultyWrapEl);
    } else {
      host.appendChild(aiDifficultyWrapEl);
    }

    aiEasyBtn.addEventListener("click", () => setAIDifficulty("EASY"));
    aiNormalBtn.addEventListener("click", () => setAIDifficulty("NORMAL"));
    aiHardBtn.addEventListener("click", () => setAIDifficulty("HARD"));

    updateDifficultyUI();
  }

  // ---------- game state ----------
  // Quotas are ordered by seat relative to the dealer: dealer, left, right.
  const QUOTA_MODES = Object.freeze({
    CLASSIC: Object.freeze({ label: "Classic", quotas: Object.freeze([7, 6, 4]) }),
    HIGH_STAKES: Object.freeze({ label: "High Stakes", quotas: Object.freeze([9, 5, 3]) })
  });
  let quotaMode = "CLASSIC";
  let handNumber = 0;
  const quotaModeButtons = [];

  const players = [
    { id: "AI2", hand: [], tricks: 0, quota: 7, plucksEarned: 0, plucksSuffered: 0 },
    { id: "AI3", hand: [], tricks: 0, quota: 6, plucksEarned: 0, plucksSuffered: 0 },
    { id: "YOU", hand: [], tricks: 0, quota: 4, plucksEarned: 0, plucksSuffered: 0 }
  ];

  let dealerIndex = null;
  let phase = "PICK_DEALER";
  let trumpSuit = null;
  let trumpOpen = false;
  let trick = [];
  let leadSuit = null;
  let trickNumber = 0;
  let turnIndex = 0;
  let firstHandDone = false;
  let pendingPlucks = null;
  let pluckQueue = [];
  let activePluck = null;
  let pluckSuitUsedByPair = new Map();
  let engineBusy = false;
  let isBound = false;
  let lastDealtDeck = null;
  let statisticalInitialPick = null;
  let pluckEventBusy = false;
  let lastPluckEvent = null;
  let currentTrickSnapshot = null;
  let completedTrickLog = [];

  function clearPendingAIAction() {
    session.clear();
    pluckEventBusy = false;
    engineBusy = false;
  }

  function cloneHands() {
    return players.map(p => p.hand.slice());
  }

  function cloneTrick() {
    return trick.map(t => ({ playerIndex: t.playerIndex, cardStr: t.cardStr }));
  }

  function saveCurrentTrickSnapshot() {
    currentTrickSnapshot = {
      hands: cloneHands(),
      tricksWon: players.map(p => p.tricks),
      turnIndex,
      leadSuit,
      trumpOpen,
      trick: cloneTrick(),
      trickNumber
    };
    updateBackButton();
  }

  function clearCurrentTrickSnapshot() {
    currentTrickSnapshot = null;
    updateBackButton();
  }

  function canBackCurrentTrick() {
    return !session.paused && phase === "PLAY" &&
      !gameOverTriggered &&
      currentTrickSnapshot &&
      trick.length > 0;
  }

  function updateBackButton() {
    if (!backTrickBtn) return;
    backTrickBtn.disabled = !canBackCurrentTrick();
  }

  function restoreCurrentTrick() {
    if (!session.canAct()) return;
    if (!canBackCurrentTrick()) {
      msg("Nothing to go back to.");
      renderAll();
      return;
    }

    clearPendingAIAction();
    session.record("undoTrick");

    for (let i = 0; i < 3; i++) {
      players[i].hand = currentTrickSnapshot.hands[i].slice();
      players[i].tricks = currentTrickSnapshot.tricksWon[i];
    }

    turnIndex = currentTrickSnapshot.turnIndex;
    leadSuit = currentTrickSnapshot.leadSuit;
    trumpOpen = currentTrickSnapshot.trumpOpen;
    trick = currentTrickSnapshot.trick.map(t => ({
      playerIndex: t.playerIndex,
      cardStr: t.cardStr
    }));
    trickNumber = currentTrickSnapshot.trickNumber;

    msg("Back successful. Current trick restored.");
    renderAll();

    // The restored lead may belong to an AI. Restart its turn;
    // the engine waits without playing if the lead belongs to YOU.
    engineKick();
  }

  // ---------- match state ----------
  let GAME_THRESHOLD = 10;
  let gameOverTriggered = false;

  const gameTotals = [
    { earned: 0, against: 0 },
    { earned: 0, against: 0 },
    { earned: 0, against: 0 }
  ];

  function resetMatchTotals() {
    for (let i = 0; i < 3; i++) {
      gameTotals[i].earned = 0;
      gameTotals[i].against = 0;
    }
    gameOverTriggered = false;
  }

  function playerDiff(pi) {
    return gameTotals[pi].earned - gameTotals[pi].against;
  }

  // Display only: the existing gameTotals and playerDiff are authoritative.
  function matchPlayerName(pi) {
    return players[pi].id === "YOU" ? "Romando Sr" : players[pi].id;
  }

  function formatMatchNet(pi) {
    const net = playerDiff(pi);
    return net > 0 ? `+${net}` : String(net);
  }

  function renderMatchScoreboard() {
    const scored = firstHandDone || gameOverTriggered;
    const best = Math.max(...gameTotals.map((_, i) => playerDiff(i)));
    const leaders = [2, 0, 1].filter(i => playerDiff(i) === best);
    const thresholdReached = gameTotals.some(p => p.against >= GAME_THRESHOLD);
    const tied = leaders.length > 1;

    // The rows are fixed by seat; never mutate the engine or persisted totals.
    matchScoreCells.forEach((cell, i) => {
      const net = playerDiff(i);
      setText(cell.earned, String(gameTotals[i].earned));
      setText(cell.against, String(gameTotals[i].against));
      setText(cell.net, formatMatchNet(i));
      if (cell.net) {
        cell.net.classList.toggle("matchNetPositive", net > 0);
        cell.net.classList.toggle("matchNetNegative", net < 0);
      }
      if (cell.row) cell.row.classList.toggle("matchScoreLeader", scored && leaders.length < 3 && leaders.includes(i));
    });

    let status = "No completed hands yet.";
    if (scored) {
      const names = leaders.map(matchPlayerName).join(", ");
      if (gameOverTriggered) status = `Winner: ${names}.`;
      else if (tied && thresholdReached) status = `Tied for lead: ${names}. Threshold reached. Another full hand required.`;
      else if (tied) status = `Tied for lead: ${leaders.length === 3 ? "all three players" : names}.`;
      else status = `Leader: ${names}.`;
    }
    // The status is announced only when its actual text changes.
    if (matchScoreStatusEl && matchScoreStatusEl.textContent !== status) setText(matchScoreStatusEl, status);
  }

  function setGameThreshold(threshold) {
    GAME_THRESHOLD = threshold;
    setText(matchScoreThresholdEl, `Threshold: ${GAME_THRESHOLD} against`);

    const btns = [gameLen8Btn, gameLen10Btn, gameLen12Btn].filter(Boolean);
    for (const btn of btns) {
      const isActive = Number(btn.dataset.threshold) === threshold;
      btn.classList.toggle("activeLength", isActive);
      btn.classList.toggle("btn-secondary", !isActive);
    }

    if (gameLengthHintEl) {
      gameLengthHintEl.textContent = `Game ends when a player reaches ${GAME_THRESHOLD} plucks against and there is an outright winner. Ties play another hand.`;
    }
  }

  function getWinnerIndex() {
    const bestDiff = Math.max(...gameTotals.map((_, i) => playerDiff(i)));
    const leaders = [0, 1, 2].filter(i => playerDiff(i) === bestDiff);
    return leaders.length === 1 ? leaders[0] : null;
  }

  function showGameOver(winnerIndex, thresholdPlayers) {
    gameOverTriggered = true;
    clearPendingAIAction();
    phase = "GAME_OVER";
    clearCurrentTrickSnapshot();
    renderAll();

    show(pickPanelEl, false);
    show(pluckPanelEl, false);
    show(trumpPanelEl, false);
    hidePluckEvent();
    const historySaved = session.finish({ winner: winnerIndex, thresholdPlayers, totals: gameTotals });
    const historyNotice = historySaved ? "" : " Game history could not be saved. Check browser storage.";

    const thresholdNames = thresholdPlayers.map(matchPlayerName).join(", ");

    if (!gameOverModalEl || !gameOverBodyEl || !gameOverFooterEl || !gameOverThresholdEl) {
      msg(
        `Game Over. Threshold reached by: ${thresholdNames}. ` +
        `Winner: ${matchPlayerName(winnerIndex)}.${historyNotice}`
      );
      return;
    }

    gameOverThresholdEl.textContent = `Threshold: ${GAME_THRESHOLD} Plucks Against`;
    gameOverBodyEl.innerHTML = "";

    const winnerLine = document.createElement("div");
    winnerLine.className = "winnerLine";
    winnerLine.textContent = `WINNER: ${matchPlayerName(winnerIndex)}`;
    gameOverBodyEl.appendChild(winnerLine);

    for (const i of [2, 0, 1]) {
      const out = i !== winnerIndex && thresholdPlayers.includes(i);
      const row = document.createElement("div");
      row.className = "playerRow" + (out ? " loser" : "");

      const name = document.createElement("div");
      name.className = "playerName";
      name.textContent = matchPlayerName(i) + (out ? " OUT" : "");

      const stats = document.createElement("div");
      stats.className = "playerStats";
      stats.textContent =
        `Earned: ${gameTotals[i].earned} • Against: ${gameTotals[i].against} • Net: ${formatMatchNet(i)}`;

      row.appendChild(name);
      row.appendChild(stats);
      gameOverBodyEl.appendChild(row);
    }

    gameOverFooterEl.textContent =
      `Threshold reached: ${thresholdNames}. Winner: ${matchPlayerName(winnerIndex)}.${historyNotice}`;

    gameOverModalEl.style.display = "flex";
  }

  function checkGameOver() {
    const thresholdPlayers = [0, 1, 2].filter(i => gameTotals[i].against >= GAME_THRESHOLD);
    if (!thresholdPlayers.length) return false;
    const winnerIndex = getWinnerIndex();
    // All three remain at the table when the highest differential ties.
    // Totals are cumulative, so the threshold remains reached until an
    // entire additional hand produces one outright leader.
    if (winnerIndex === null) return false;
    showGameOver(winnerIndex, thresholdPlayers);
    return true;
  }

  // ---------- position helpers ----------
  function leftOf(i)  { return (i + 1) % 3; }
  function rightOf(i) { return (i + 2) % 3; }

  function phaseDisplay(p) {
    if (p === "PICK_DEALER") return "PICK DEALER";
    if (p === "TRUMP_PICK") return "TRUMP";
    if (p === "GAME_OVER") return "GAME OVER";
    return p.replaceAll("_", " ");
  }

  function suitName(s) {
    return s === "S" ? "Spades" :
           s === "H" ? "Hearts" :
           s === "D" ? "Diamonds" : "Clubs";
  }

  function suitSymbol(s) {
    return s === "S" ? "♠" :
           s === "H" ? "♥" :
           s === "D" ? "♦" : "♣";
  }

  function isRedSuit(s) {
    return s === "H" || s === "D";
  }

  function isJoker(cs) {
    return cs === CARD_BIG_JOKER || cs === CARD_LITTLE_JOKER;
  }

  function parseCard(cs) {
    if (cs === CARD_BIG_JOKER) {
      return { kind: "JOKER", rank: "BJ", suit: null, value: 1000 };
    }
    if (cs === CARD_LITTLE_JOKER) {
      return { kind: "JOKER", rank: "LJ", suit: null, value: 900 };
    }
    const suit = cs.slice(-1);
    const rank = cs.slice(0, cs.length - 1);
    return { kind: "NORMAL", rank, suit, value: RANK_VALUE[rank] || 0 };
  }

  function makeDeck51() {
    const deck = [];
    for (const s of SUITS) {
      for (const r of RANKS_NO_2) deck.push(r + s);
    }
    deck.push("2C");
    deck.push(CARD_BIG_JOKER);
    deck.push(CARD_LITTLE_JOKER);
    return deck;
  }

  function shuffle(arr) {
    const a = arr.slice();

    for (let pass = 0; pass < 3; pass++) {
      for (let i = a.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [a[i], a[j]] = [a[j], a[i]];
      }

      const cutMin = 8;
      const cutMax = a.length - 8;
      const cutPoint = Math.floor(Math.random() * (cutMax - cutMin + 1)) + cutMin;
      const top = a.slice(0, cutPoint);
      const bottom = a.slice(cutPoint);
      a.length = 0;
      a.push(...bottom, ...top);
    }

    return a;
  }

  function countSamePositions(deckA, deckB) {
    if (!deckA || !deckB || deckA.length !== deckB.length) return 0;

    let same = 0;
    for (let i = 0; i < deckA.length; i++) {
      if (deckA[i] === deckB[i]) same++;
    }
    return same;
  }

  function countSameSeatCards(deckA, deckB) {
    if (!deckA || !deckB || deckA.length !== deckB.length) return 0;

    let sameSeat = 0;

    for (let i = 0; i < deckA.length; i++) {
      const samePlayerSlot = i % 3;
      for (let j = i; j < deckB.length; j += 3) {
        if ((j % 3) !== samePlayerSlot) continue;
        if (deckA[i] === deckB[j]) {
          sameSeat++;
          break;
        }
      }
    }

    return sameSeat;
  }

  function buildShuffledDeck51() {
    let bestDeck = null;
    let bestScore = Number.POSITIVE_INFINITY;

    for (let attempt = 0; attempt < 8; attempt++) {
      const candidate = shuffle(makeDeck51());

      if (!lastDealtDeck) {
        return candidate;
      }

      const samePositions = countSamePositions(candidate, lastDealtDeck);
      const sameSeatCards = countSameSeatCards(candidate, lastDealtDeck);
      const score = (samePositions * 10) + sameSeatCards;

      if (samePositions <= 2 && sameSeatCards <= 8) {
        return candidate;
      }

      if (score < bestScore) {
        bestScore = score;
        bestDeck = candidate;
      }
    }

    return bestDeck || shuffle(makeDeck51());
  }

  function cardSuitForFollow(cs) {
    if (isJoker(cs)) return trumpSuit || null;
    return cs.slice(-1);
  }

  function isTrumpCard(cs) {
    if (!trumpSuit) return false;
    if (isJoker(cs)) return true;
    return cs.slice(-1) === trumpSuit;
  }

  function cardPower(cs) {
    if (cs === CARD_BIG_JOKER) return 1000000;
    if (cs === CARD_LITTLE_JOKER) return 900000;
    const c = parseCard(cs);
    if (isTrumpCard(cs)) return 10000 + c.value;
    return c.value;
  }

  // ---------- pluck event helpers ----------
  function formatCardForDisplay(cardStr) {
    if (!cardStr) return "";
    if (cardStr === CARD_BIG_JOKER) return "Big Joker";
    if (cardStr === CARD_LITTLE_JOKER) return "Little Joker";
    const suit = cardStr.slice(-1);
    const rank = cardStr.slice(0, -1);
    return `${rank}${suitSymbol(suit)}`;
  }

  function clearPluckEventCardSuit() {
    if (!pluckEventCardEl) return;
    pluckEventCardEl.classList.remove(
      "pluck-suit-S",
      "pluck-suit-H",
      "pluck-suit-D",
      "pluck-suit-C",
      "pluck-suit-none"
    );
  }

  function hidePluckEvent() {
    lastPluckEvent = null;
    clearPluckEventCardSuit();
    show(pluckEventPanelEl, false);
    setText(pluckEventTitleEl, "");
    setText(pluckEventGiveEl, "");
    setText(pluckEventTakeEl, "");
    setText(pluckEventImpactEl, "");
  }

  function showPluckEvent(data) {
    lastPluckEvent = { ...data };
    if (!pluckEventPanelEl) return;

    clearPluckEventCardSuit();
    pluckEventCardEl.classList.add(`pluck-suit-${data.suit || "none"}`);

    setText(pluckEventTitleEl, data.title || "Pluck Event");
    setText(pluckEventGiveEl, data.give || "");
    setText(pluckEventTakeEl, data.take || "");
    setText(pluckEventImpactEl, data.impact || "");

    show(pluckEventPanelEl, true);
  }

  function buildPluckEventData(pluckerI, pluckeeI, suit, res) {
    const pluckerId = players[pluckerI].id;
    const pluckeeId = players[pluckeeI].id;
    const userInvolved = pluckerI === 2 || pluckeeI === 2;

    if (!res.ok) {
      return {
        suit: suit || "none",
        title: userInvolved
          ? (pluckerI === 2 ? `Your pluck on ${pluckeeId} failed` : `${pluckerId} could not pluck you`)
          : `${pluckerId} could not pluck ${pluckeeId}`,
        give: "",
        take: "",
        impact: res.reason || "No exchange completed."
      };
    }

    if (pluckerI === 2) {
      return {
        suit,
        title: `You plucked ${pluckeeId}`,
        give: `You sent: ${formatCardForDisplay(res.giveLow)}`,
        take: `You took: ${formatCardForDisplay(res.takeHigh)}`,
        impact: `Impact: You improved ${suitName(suit)}.`
      };
    }

    if (pluckeeI === 2) {
      return {
        suit,
        title: `${pluckerId} plucked you`,
        give: `You lost: ${formatCardForDisplay(res.takeHigh)}`,
        take: `You received: ${formatCardForDisplay(res.giveLow)}`,
        impact: `Impact: You lost strength in ${suitName(suit)}.`
      };
    }

    return {
      suit,
      title: `${pluckerId} plucked ${pluckeeId}`,
      give: `Suit used: ${suitName(suit)}`,
      take: `Cards exchanged: hidden`,
      impact: `Impact: ${suitName(suit)} changed hands.`
    };
  }

  function scheduleAIPluck(delay) {
    if (phase !== "PLUCK" || gameOverTriggered || pluckEventBusy ||
        session.has("pluck") || !pluckQueue.length ||
        pluckQueue[0].pluckerIndex === 2) return;
    session.schedule("pluck", delay, "AI");
  }

  function completePluckResolution(pluckerI, pluckeeI, suit, res) {
    session.record("pluck", { from: pluckerI, to: pluckeeI, suit, result: res });
    // A completed exchange is never replayed after a pause or reload.
    session.cancel("pluck");
    pluckEventBusy = true;
    msg(composeMsg(describePluckResult(pluckerI, pluckeeI, res)));
    showPluckEvent(buildPluckEventData(pluckerI, pluckeeI, suit, res));
    session.schedule("pluck", PLUCK_EVENT_DELAY, "FINISH");
    renderAll();
  }

  function finishPluckResolution() {
    pluckEventBusy = false;
    if (phase !== "PLUCK" || gameOverTriggered) return;
    if (!pluckQueue.length) {
      hidePluckEvent();
      toTrumpPick();
      renderAll();
      if (phase === "PLAY") engineKick();
      return;
    }
    renderAll();
    scheduleAIPluck(140);
  }

  function schedulePhaseTransition(expectedPhase, nextPhase, delay) {
    session.schedule("phase", delay, { expectedPhase, nextPhase });
  }

  // ---------- pluck messaging ----------
  function getYourRemainingPluckCounts() {
    const counts = new Map();
    for (const item of pluckQueue) {
      if (item.pluckerIndex !== 2) continue;
      const victimId = players[item.pluckeeIndex].id;
      counts.set(victimId, (counts.get(victimId) || 0) + 1);
    }
    return counts;
  }

  function formatYourRemainingPluckSummary() {
    const counts = getYourRemainingPluckCounts();
    let total = 0;
    for (const count of counts.values()) total += count;

    if (total === 0) return "";

    const parts = [];
    for (const [playerId, count] of counts.entries()) {
      parts.push(`${playerId} owes ${count}`);
    }

    return `Your plucks: ${total}. ${parts.join(", ")}.`;
  }

  function composeMsg(base) {
    const summary = formatYourRemainingPluckSummary();
    if (!summary) return base;
    if (!base) return summary;
    return `${base} ${summary}`;
  }

  function describePluckResult(pluckerI, pluckeeI, res) {
    const pluckerId = players[pluckerI].id;
    const pluckeeId = players[pluckeeI].id;

    if (!res.ok) {
      if (pluckerI === 2) {
        return `Your pluck against ${pluckeeId} failed: ${res.reason}`;
      }
      if (pluckeeI === 2) {
        return `${pluckerId} could not pluck you: ${res.reason}`;
      }
      return `${pluckerId} could not pluck ${pluckeeId}.`;
    }

    if (pluckerI === 2) {
      return `You plucked ${pluckeeId}. Gave ${res.giveLow}, received ${res.takeHigh}.`;
    }

    if (pluckeeI === 2) {
      return `${pluckerId} plucked you. You gave ${res.takeHigh}, received ${res.giveLow}.`;
    }

    return `${pluckerId} plucked ${pluckeeId}.`;
  }

  // Card presentation metadata only; card identifiers and play logic are unchanged.
  function decorateArenaCard(el, cardStr) {
    const joker = isJoker(cardStr);
    el.dataset.cardRank = joker ? cardStr : cardStr.slice(0, -1);
    el.dataset.cardSuit = joker ? "JOKER" : suitSymbol(cardStr.slice(-1));
    if (joker) el.classList.add("arenaJoker", cardStr === CARD_BIG_JOKER ? "bigJoker" : "littleJoker");
  }

  // ---------- rendering helpers ----------
  function makeMiniCard(cardStr, disabled = false) {
    const el = document.createElement("button");
    el.type = "button";
    el.className = "cardFaceMini" + (disabled ? " disabled" : "");
    decorateArenaCard(el, cardStr);

    if (cardStr === CARD_BIG_JOKER || cardStr === CARD_LITTLE_JOKER) {
      el.textContent = cardStr;
      return el;
    }

    const suit = cardStr.slice(-1);
    const rank = cardStr.slice(0, -1);
    el.classList.add(isRedSuit(suit) ? "red" : "black");
    el.textContent = `${rank}${suitSymbol(suit)}`;
    return el;
  }

  function makeCardBack() {
    const el = document.createElement("div");
    el.className = "cardBack";
    return el;
  }

  function suitOrderForHand() {
    if (trumpSuit) return [trumpSuit, ...BRBR.filter(s => s !== trumpSuit)];
    return BRBR.slice();
  }

  function sortHandForDisplay(hand) {
    const suitOrder = suitOrderForHand();
    const rankOrder = { "A":14,"K":13,"Q":12,"J":11,"10":10,"9":9,"8":8,"7":7,"6":6,"5":5,"4":4,"3":3,"2":2 };

    function suitGroup(s) {
      return suitOrder.indexOf(s) === -1 ? 99 : suitOrder.indexOf(s);
    }

    function key(cs) {
      if (cs === CARD_BIG_JOKER) return { a:0, b:0, c:0 };
      if (cs === CARD_LITTLE_JOKER) return { a:0, b:1, c:0 };
      const suit = cs.slice(-1);
      const rank = cs.slice(0, -1);
      const sg = 1 + suitGroup(suit);
      const rv = rankOrder[rank] ?? 0;
      return { a: sg, b: 0, c: (100 - rv) };
    }

    return hand.slice().sort((x, y) => {
      const a = key(x), b = key(y);
      if (a.a !== b.a) return a.a - b.a;
      if (a.b !== b.b) return a.b - b.b;
      return a.c - b.c;
    });
  }

  function renderPickCard(slotEl, cardStr) {
    if (!slotEl) return;
    slotEl.innerHTML = "";
    if (!cardStr) {
      slotEl.textContent = "(none)";
      return;
    }
    slotEl.appendChild(makeMiniCard(cardStr, true));
  }

  function renderHUD() {
    // Only controls which existing sections are visible before the first deal.
    document.body.dataset.arenaPhase = phase;
    renderMatchScoreboard();
    setText(trumpLabelEl, trumpSuit ? `${trumpSuit} (${suitName(trumpSuit)})` : "(not set)");
    setText(booksSummaryEl, `YOU ${players[2].tricks} • AI2 ${players[0].tricks} • AI3 ${players[1].tricks}`);
    setText(phaseValEl, phaseDisplay(phase));
    setText(dealerValEl, dealerIndex === null ? "(not set)" : players[dealerIndex].id);

    if (ai2QuotaEl) setText(ai2QuotaEl, String(players[0].quota));
    if (ai3QuotaEl) setText(ai3QuotaEl, String(players[1].quota));
    if (youQuotaEl) setText(youQuotaEl, String(players[2].quota));

    if (ai2TricksEl) setText(ai2TricksEl, String(players[0].tricks));
    if (ai3TricksEl) setText(ai3TricksEl, String(players[1].tricks));
    if (youTricksEl) setText(youTricksEl, String(players[2].tricks));

    if (trickNumEl) setText(trickNumEl, String(trickNumber));
    if (trickMaxEl) setText(trickMaxEl, String(TOTAL_TRICKS));

    if (turnBannerEl) {
      const who = phase === "PLAY"
        ? (trick.length === 3 ? "RESOLVING TRICK" :
          (currentTrickSnapshot === null ? "HAND COMPLETE" :
          (turnIndex === 2 ? "YOUR TURN" : `${players[turnIndex].id} TURN`)))
        : phase === "GAME_OVER"
          ? "MATCH COMPLETE"
          : "—";
      turnBannerEl.textContent = `Phase: ${phaseDisplay(phase)} • ${who} • Trick ${trickNumber}/${TOTAL_TRICKS} • ${quotaModeLabel()}`;

      // Task 19A: desktop presentation only; never changes the engine state.
      setText($("arenaDesktopTurnLabel"), phase === "PLAY" ? who : phaseDisplay(phase));
      setText($("arenaDesktopModeLabel"), quotaModeLabel());
      setText($("arenaDesktopTrumpLabel"), trumpSuit ? `${suitSymbol(trumpSuit)} ${suitName(trumpSuit)}` : "(not set)");
      setText($("arenaDesktopHint"), phase === "PLAY" && who === "YOUR TURN" && leadSuit
        ? `Follow suit: ${suitName(leadSuit)} if able.` : "");
      document.body.dataset.arenaDealer = dealerIndex === null ? "" : players[dealerIndex].id;
      document.body.dataset.arenaTurn = phase === "PLAY" ? who : "";
    }

    updateBackButton();
    updateDifficultyUI();
    updateQuotaModeUI();
  }

  function renderAIHands() {
    if (ai2HandEl) {
      ai2HandEl.innerHTML = "";
      players[0].hand.forEach(() => ai2HandEl.appendChild(makeCardBack()));
    }
    if (ai3HandEl) {
      ai3HandEl.innerHTML = "";
      players[1].hand.forEach(() => ai3HandEl.appendChild(makeCardBack()));
    }
  }

  function renderTrick() {
    trickSlotsEl.innerHTML = "";

    if (!trick.length) {
      const h = document.createElement("div");
      h.className = "slotHint";
      h.textContent = "(empty)";
      trickSlotsEl.appendChild(h);
      return;
    }

    const order = [0, 1, 2];
    for (const pi of order) {
      const wrap = document.createElement("div");
      wrap.className = "trickSlotWrap";

      const lab = document.createElement("div");
      lab.className = "trickSlotLabel";
      lab.textContent = players[pi].id;

      const found = trick.find(t => t.playerIndex === pi);
      if (found) {
        const mini = document.createElement("div");
        mini.className = "trickMini";
        decorateArenaCard(mini, found.cardStr);
        if (!isJoker(found.cardStr)) {
          const s = found.cardStr.slice(-1);
          mini.classList.add(isRedSuit(s) ? "red" : "black");
          mini.textContent = `${found.cardStr.slice(0,-1)}${suitSymbol(s)}`;
        } else {
          mini.textContent = found.cardStr;
        }
        wrap.appendChild(lab);
        wrap.appendChild(mini);
      } else {
        const empty = document.createElement("div");
        empty.className = "trickMini";
        empty.style.opacity = ".35";
        empty.textContent = "—";
        wrap.appendChild(lab);
        wrap.appendChild(empty);
      }

      trickSlotsEl.appendChild(wrap);
    }
  }

  function legalCardsFor(pi) {
    const hand = players[pi].hand;

    if (trickNumber === 1 && trick.length === 0 && hand.includes(CARD_OPEN_LEAD)) {
      return hand.map((c,i) => ({ c, i })).filter(x => x.c === CARD_OPEN_LEAD).map(x => x.i);
    }

    if (trick.length === 0 && !trumpOpen && trumpSuit) {
      const nonTrumpIdx = hand
        .map((c,i) => ({ c, i }))
        .filter(x => !isTrumpCard(x.c))
        .map(x => x.i);
      if (nonTrumpIdx.length) return nonTrumpIdx;
      return hand.map((_,i) => i);
    }

    if (trick.length > 0) {
      const suited = hand
        .map((c,i) => ({ c, i }))
        .filter(x => cardSuitForFollow(x.c) === leadSuit)
        .map(x => x.i);
      return suited.length ? suited : hand.map((_,i) => i);
    }

    return hand.map((_,i) => i);
  }

  function illegalReason(pi, cardStr) {
    if (trickNumber === 1 && trick.length === 0 && players[pi].hand.includes(CARD_OPEN_LEAD)) {
      if (cardStr !== CARD_OPEN_LEAD) return "First lead must be 2C.";
    }
    if (trick.length === 0 && !trumpOpen && trumpSuit) {
      if (isTrumpCard(cardStr) && hasNonTrump(pi)) return "Trump is not open. Lead non-trump.";
    }
    if (trick.length > 0) {
      const must = leadSuit;
      const hasSuit = players[pi].hand.some(c => cardSuitForFollow(c) === must);
      if (hasSuit && cardSuitForFollow(cardStr) !== must) return `You must follow suit: ${must}.`;
    }
    return "That play is not allowed.";
  }

  function canPlayTurn(pi) {
    return !session.paused && phase === "PLAY" &&
      !gameOverTriggered &&
      currentTrickSnapshot !== null &&
      !session.has("advance") &&
      !session.has("next") &&
      trick.length < 3 &&
      turnIndex === pi &&
      !trick.some(t => t.playerIndex === pi);
  }

  function renderHand() {
    youHandEl.innerHTML = "";

    const displayHand = sortHandForDisplay(players[2].hand);
    const mapped = [];
    const used = new Set();

    for (const cardStr of displayHand) {
      for (let i = 0; i < players[2].hand.length; i++) {
        if (used.has(i)) continue;
        if (players[2].hand[i] === cardStr) {
          mapped.push({ cardStr, realIdx: i });
          used.add(i);
          break;
        }
      }
    }

    const yourTurn = canPlayTurn(2);
    const legal = yourTurn ? legalCardsFor(2) : [];

    for (const item of mapped) {
      const mayPlay = yourTurn && legal.includes(item.realIdx);
      const visuallyDisabled = (phase === "PLAY" && turnIndex === 2) && !mayPlay;
      const cardEl = makeMiniCard(item.cardStr, visuallyDisabled);
      cardEl.disabled = !mayPlay;

      if (mayPlay) {
        cardEl.addEventListener("click", () => {
          // Ignore a queued click from an earlier rendering or trick.
          if (!session.canAct() || !canPlayTurn(2) || !youHandEl.contains(cardEl)) return;
          if (players[2].hand[item.realIdx] !== item.cardStr) return;

          const legalNow = legalCardsFor(2);
          if (!legalNow.includes(item.realIdx)) {
            msg(illegalReason(2, item.cardStr));
            return;
          }

          if (playCard(2, item.realIdx)) { engineKick(); session.checkpoint(); }
        }, { once: true });
      }

      youHandEl.appendChild(cardEl);
    }
  }

  function renderTrumpStatus() {
    if (trumpSuit) {
      trumpStatusEl.textContent = `Trump set: ${suitName(trumpSuit)}.`;
    } else if (dealerIndex !== null) {
      trumpStatusEl.textContent = `Dealer (${players[dealerIndex].id}) selects trump.`;
    } else {
      trumpStatusEl.textContent = "";
    }
  }

  function renderPluckStatus() {
    pluckChoicesEl.innerHTML = "";

    if (pluckEventBusy) {
      pluckStatusEl.textContent = "Resolving pluck...";
      pluckNextBtn.disabled = true;
      return;
    }

    if (!pluckQueue.length && !activePluck) {
      pluckStatusEl.textContent = "No plucks to process.";
      pluckNextBtn.disabled = true;
      return;
    }

    if (!activePluck) activePluck = pluckQueue[0];

    const pluckerI = activePluck.pluckerIndex;
    const pluckeeI = activePluck.pluckeeIndex;
    const suits = availablePluckSuits(pluckerI, pluckeeI);
    const yourSummary = formatYourRemainingPluckSummary();
    const entry = activePluck;

    if (pluckerI === 2) {
      // A resolved AI exchange must not cover the next human's suit controls.
      if (lastPluckEvent) hidePluckEvent();
      pluckNextBtn.disabled = true;
      pluckStatusEl.textContent = yourSummary
        ? `You are plucking ${players[pluckeeI].id}. Choose a suit. A failed attempt is lost. ${yourSummary}`
        : `You are plucking ${players[pluckeeI].id}. Choose a suit. A failed attempt is lost.`;

      if (!suits.length) {
        const b = document.createElement("button");
        b.className = "btn";
        b.type = "button";
        b.textContent = "No suit available, skip";
        b.addEventListener("click", () => {
          if (!session.canAct() || phase !== "PLUCK" || pluckEventBusy || activePluck !== entry ||
              pluckQueue[0] !== entry || !pluckChoicesEl.contains(b)) return;
          const res = { ok:false, reason:`You had no unused suit to pluck. Pluck lost.` };
          pluckQueue.shift();
          activePluck = null;
          completePluckResolution(pluckerI, pluckeeI, null, res);
          session.checkpoint();
        }, { once: true });
        pluckChoicesEl.appendChild(b);
        return;
      }

      for (const s of suits) {
        const give = lowestOfSuitNonJoker(pluckerI, s);
        const b = document.createElement("button");
        b.className = "btn";
        b.type = "button";
        b.textContent = `${suitName(s)} • Give ${give}`;
        b.addEventListener("click", () => {
          if (!session.canAct() || phase !== "PLUCK" || pluckEventBusy || activePluck !== entry ||
              pluckQueue[0] !== entry || !pluckChoicesEl.contains(b) ||
              !availablePluckSuits(pluckerI, pluckeeI).includes(s)) return;
          const res = attemptPluck(pluckerI, pluckeeI, s);
          pluckQueue.shift();
          activePluck = null;
          completePluckResolution(pluckerI, pluckeeI, s, res);
          session.checkpoint();
        }, { once: true });
        pluckChoicesEl.appendChild(b);
      }
      return;
    }

    pluckNextBtn.disabled = false;
    pluckStatusEl.textContent = `${players[pluckerI].id} is plucking ${players[pluckeeI].id}.`;
  }

  function renderAll() {
    renderHUD();
    renderAIHands();
    renderTrick();
    renderHand();
    renderTrumpStatus();
    if (phase === "PLUCK") renderPluckStatus();
  }

  // ---------- pick ----------
  function drawDealerCards() {
    // One shuffled deck, without replacement. Preserve the existing
    // non-joker dealer-pick convention and lowest-rank tiebreak rule.
    const deck = shuffle(makeDeck51()).filter(c => !isJoker(c));
    return { ai2: deck.pop(), ai3: deck.pop(), you: deck.pop() };
  }

  function pickRankValue(cardStr) {
    if (cardStr === CARD_BIG_JOKER) return 100;
    if (cardStr === CARD_LITTLE_JOKER) return 99;
    const p = parseCard(cardStr);
    if (p.rank === "2") return 2;
    return p.value;
  }

  function clearPickUI() {
    statisticalInitialPick = null;
    renderPickCard(pickAI2El, null);
    renderPickCard(pickAI3El, null);
    renderPickCard(pickYOUEl, null);
    setText(pickStatusEl, "Click Pick to choose dealer.");
    pickOkBtn.disabled = true;
    pickReBtn.disabled = true;
    pickBtn.disabled = false;
    setDealer(null);
  }

  function doPick() {
    const picks = drawDealerCards();
    statisticalInitialPick = null;

    renderPickCard(pickAI2El, picks.ai2);
    renderPickCard(pickAI3El, picks.ai3);
    renderPickCard(pickYOUEl, picks.you);

    const vals = [
      { pi:0, v:pickRankValue(picks.ai2) },
      { pi:1, v:pickRankValue(picks.ai3) },
      { pi:2, v:pickRankValue(picks.you) }
    ].sort((a,b) => a.v - b.v);

    const lowestV = vals[0].v;
    const tied = vals.filter(x => x.v === lowestV);

    if (tied.length > 1) {
      setText(pickStatusEl, "Tie for lowest. Click Re-Pick.");
      pickOkBtn.disabled = true;
      pickReBtn.disabled = false;
      setDealer(null);
      return;
    }

    setDealer(vals[0].pi);
    statisticalInitialPick = picks;
    setText(pickStatusEl, `Dealer selected: ${players[dealerIndex].id}. Click OK.`);
    pickOkBtn.disabled = false;
    pickReBtn.disabled = true;
  }

  // ---------- dealer / quotas ----------
  function setDealer(i) {
    dealerIndex = i;
    applyQuotasForDealer();
    setText(dealerValEl, i === null ? "(not set)" : players[i].id);
  }

  function applyQuotasForDealer() {
    const [dealerQuota, leftQuota, rightQuota] = QUOTA_MODES[quotaMode].quotas;
    // Before a dealer is drawn, show the selected quota set provisionally.
    const dealer = dealerIndex ?? 0;
    players[dealer].quota = dealerQuota;
    players[leftOf(dealer)].quota = leftQuota;
    players[rightOf(dealer)].quota = rightQuota;
  }

  function quotaModeLabel() {
    const mode = QUOTA_MODES[quotaMode];
    return `${mode.label} (${mode.quotas.join("-")})`;
  }

  function updateQuotaModeUI() {
    for (const btn of quotaModeButtons) {
      const selected = btn.dataset.quotaMode === quotaMode;
      btn.disabled = phase !== "PICK_DEALER";
      btn.setAttribute("aria-pressed", String(selected));
      btn.classList.toggle("btn-secondary", !selected);
      // Match the existing gold selection treatment without changing CSS.
      btn.style.background = selected ? "linear-gradient(145deg, #d4b254, #b7923b)" : "";
      btn.style.color = selected ? "#101624" : "";
    }
  }

  function setQuotaMode(mode) {
    if (!session.canAct() || phase !== "PICK_DEALER" || !Object.hasOwn(QUOTA_MODES, mode)) return;
    quotaMode = mode;
    applyQuotasForDealer();
    renderAll();
  }

  function createQuotaModeControls() {
    if (quotaModeButtons.length) return;
    const pickRow = pickBtn?.parentElement;
    const host = pickRow?.parentElement || pickPanelEl;
    if (!host) return;

    const wrap = document.createElement("div");
    wrap.id = "quotaModeWrap";
    wrap.style.marginTop = "12px";
    const title = document.createElement("div");
    title.textContent = "Game Mode";
    title.style.fontWeight = "700";
    const row = document.createElement("div");
    row.style.display = "flex";
    row.style.flexWrap = "wrap";
    row.style.gap = "8px";
    row.style.marginTop = "8px";

    for (const [key, mode] of Object.entries(QUOTA_MODES)) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.id = key === "CLASSIC" ? "quotaClassicBtn" : "quotaHighStakesBtn";
      btn.className = "btn btn-secondary";
      btn.dataset.quotaMode = key;
      btn.textContent = `${mode.label} (${mode.quotas.join("-")})`;
      btn.addEventListener("click", () => setQuotaMode(key));
      quotaModeButtons.push(btn);
      row.appendChild(btn);
    }
    wrap.appendChild(title);
    wrap.appendChild(row);
    if (pickRow && pickRow.parentElement === host) {
      pickRow.insertAdjacentElement("beforebegin", wrap);
    } else {
      host.appendChild(wrap);
    }
    updateQuotaModeUI();
  }

  function rotateDealerLeft() {
    dealerIndex = leftOf(dealerIndex);
    applyQuotasForDealer();
    setDealer(dealerIndex);
  }

  // ---------- hand setup ----------
  function resetHandState() {
    trick = [];
    leadSuit = null;
    trickNumber = 0;
    trumpSuit = null;
    trumpOpen = false;
    turnIndex = 0;

    players.forEach(p => {
      p.hand = [];
      p.tricks = 0;
      p.plucksEarned = 0;
      p.plucksSuffered = 0;
    });

    pluckQueue = [];
    activePluck = null;
    pluckSuitUsedByPair = new Map();
    completedTrickLog = [];
    clearPendingAIAction();
    clearCurrentTrickSnapshot();
    hidePluckEvent();
  }

  function dealHand() {
    resetHandState();
    applyQuotasForDealer();

    const deck = buildShuffledDeck51();
    lastDealtDeck = deck.slice();

    for (let i = 0; i < TOTAL_TRICKS; i++) {
      players[0].hand.push(deck.pop());
      players[1].hand.push(deck.pop());
      players[2].hand.push(deck.pop());
    }
  }

  // ---------- plucks ----------
  function computePlucksEarnedSuffered() {
    for (const p of players) {
      p.plucksEarned = Math.max(0, p.tricks - p.quota);
      p.plucksSuffered = Math.max(0, p.quota - p.tricks);
    }
  }

  function pluckerOrder() {
    const tie = [dealerIndex, leftOf(dealerIndex), rightOf(dealerIndex)];
    return [0,1,2].slice().sort((a,b) => {
      const da = players[a].plucksEarned, db = players[b].plucksEarned;
      if (db !== da) return db - da;
      return tie.indexOf(a) - tie.indexOf(b);
    }).filter(i => players[i].plucksEarned > 0);
  }

  function victimOrder() {
    const tie = [dealerIndex, leftOf(dealerIndex), rightOf(dealerIndex)];
    return [0,1,2].slice().sort((a,b) => {
      const da = players[a].plucksSuffered, db = players[b].plucksSuffered;
      if (db !== da) return db - da;
      return tie.indexOf(a) - tie.indexOf(b);
    }).filter(i => players[i].plucksSuffered > 0);
  }

  function buildPluckQueue() {
    const q = [];
    const pluckers = pluckerOrder();
    const victims = victimOrder();
    const earned = new Map(pluckers.map(i => [i, players[i].plucksEarned]));
    const suffered = new Map(victims.map(i => [i, players[i].plucksSuffered]));

    // Both orders are fixed by entitlement/deficit, then dealer-left.
    // Complete the current victim's assigned plucks before moving on.
    for (const plucker of pluckers) {
      for (const victim of victims) {
        while ((earned.get(plucker) || 0) > 0 && (suffered.get(victim) || 0) > 0) {
          q.push({ pluckerIndex: plucker, pluckeeIndex: victim });
          earned.set(plucker, earned.get(plucker) - 1);
          suffered.set(victim, suffered.get(victim) - 1);
        }
      }
    }
    return q;
  }

  function pairKey(a,b) {
    return `${a}-${b}`;
  }

  function lowestOfSuitNonJoker(pi, suit) {
    const cards = players[pi].hand.filter(c => !isJoker(c) && c.slice(-1) === suit);
    if (!cards.length) return null;
    cards.sort((a,b) => (RANK_VALUE[a.slice(0,-1)] || 99) - (RANK_VALUE[b.slice(0,-1)] || 99));
    return cards[0];
  }

  function highestOfSuitNonJoker(pi, suit) {
    const cards = players[pi].hand.filter(c => !isJoker(c) && c.slice(-1) === suit);
    if (!cards.length) return null;
    cards.sort((a,b) => (RANK_VALUE[b.slice(0,-1)] || 0) - (RANK_VALUE[a.slice(0,-1)] || 0));
    return cards[0];
  }

  function removeFromHand(pi, cardStr) {
    const idx = players[pi].hand.indexOf(cardStr);
    if (idx >= 0) players[pi].hand.splice(idx, 1);
  }

  function usedSuitSet(pluckerI, pluckeeI) {
    const k = pairKey(pluckerI, pluckeeI);
    if (!pluckSuitUsedByPair.has(k)) {
      pluckSuitUsedByPair.set(k, new Set());
    }
    return pluckSuitUsedByPair.get(k);
  }

  function computeLegalPluckSuitsForUsedSet(pluckerI, usedSet) {
    // The list reveals only the plucker's own cards and spent attempts.
    return SUITS.filter(s => !usedSet.has(s) && lowestOfSuitNonJoker(pluckerI, s));
  }

  function availablePluckSuits(pluckerI, pluckeeI) {
    return computeLegalPluckSuitsForUsedSet(pluckerI, usedSuitSet(pluckerI, pluckeeI));
  }

  function attemptPluck(pluckerI, pluckeeI, suit) {
    const used = usedSuitSet(pluckerI, pluckeeI);
    if (!SUITS.includes(suit) || used.has(suit)) {
      return { ok:false, reason:"Invalid or already attempted suit." };
    }
    const giveLow = lowestOfSuitNonJoker(pluckerI, suit);
    if (!giveLow) return { ok:false, reason:`Plucker has no ${suit}.` };

    // Mark the attempt before looking at the recipient's hidden cards.
    // A void is a lost pluck; failed attempts cannot be retried.
    used.add(suit);
    const takeHigh = highestOfSuitNonJoker(pluckeeI, suit);
    if (!takeHigh) return { ok:false, reason:`Victim has no ${suit} to return. Pluck lost.` };

    removeFromHand(pluckerI, giveLow);
    removeFromHand(pluckeeI, takeHigh);
    players[pluckerI].hand.push(takeHigh);
    players[pluckeeI].hand.push(giveLow);
    return { ok:true, giveLow, takeHigh };
  }

  // ---------- AI pluck helpers ----------
  function normalCardValue(cardStr) {
    if (!cardStr || isJoker(cardStr)) return 0;
    return RANK_VALUE[cardStr.slice(0, -1)] || 0;
  }

  function suitCountNonJoker(pi, suit) {
    return players[pi].hand.filter(c => !isJoker(c) && c.slice(-1) === suit).length;
  }

  function aiPluckSuitScore(pluckerI, suit) {
    const profile = aiProfile();

    const giveLow = lowestOfSuitNonJoker(pluckerI, suit);
    if (!giveLow) return Number.NEGATIVE_INFINITY;

    const need = players[pluckerI].quota - players[pluckerI].tricks;
    const giveVal = normalCardValue(giveLow);
    // Retain the existing weighted strategy, but estimate a possible
    // return using only cards not in the AI's own hand. Never inspect
    // a specific victim's cards before choosing a suit.
    const ownHand = new Set(players[pluckerI].hand);
    const possibleReturns = makeDeck51().filter(c =>
      !isJoker(c) && c.slice(-1) === suit && !ownHand.has(c));
    const takeVal = Math.max(0, ...possibleReturns.map(normalCardValue));
    const ownSuitCount = suitCountNonJoker(pluckerI, suit);

    let score = 0;

    score += (takeVal - giveVal) * 12;

    if (takeVal >= 14) score += 16;
    else if (takeVal >= 13) score += 12;
    else if (takeVal >= 12) score += 9;
    else if (takeVal >= 11) score += 6;

    if (giveVal <= 4) score += 4;
    else if (giveVal <= 6) score += 2;

    if (need > 0) {
      score += ownSuitCount * 2;
      if (takeVal >= 11) score += 4;
    }

    if (need <= 0) {
      score -= ownSuitCount * 2;
    }

    score *= profile.pluckValueWeight;
    score += aiNoise(10);

    return score;
  }

  function aiBestPluckSuit(pluckerI, suits) {
    let bestSuit = suits[0];
    let bestScore = Number.NEGATIVE_INFINITY;

    for (const suit of suits) {
      const score = aiPluckSuitScore(pluckerI, suit);
      if (score > bestScore) {
        bestScore = score;
        bestSuit = suit;
      }
    }

    return bestSuit;
  }

  function runOnePluck() {
    if (!session.canAct() || phase !== "PLUCK" || gameOverTriggered || pluckEventBusy) return;
    if (!pluckQueue.length) return;
    if (!activePluck) activePluck = pluckQueue[0];

    const pluckerI = activePluck.pluckerIndex;
    const pluckeeI = activePluck.pluckeeIndex;
    const suits = availablePluckSuits(pluckerI, pluckeeI);

    // Humans, including those with no unused suit, confirm their own choice.
    if (pluckerI === 2) {
      renderAll();
      return;
    }

    if (!suits.length) {
      const res = {
        ok: false,
        reason: pluckeeI === 2
          ? `${players[pluckerI].id} had no legal suit to pluck from you.`
          : `${players[pluckerI].id} had no legal suit to use.`
      };

      pluckQueue.shift();
      activePluck = null;
      completePluckResolution(pluckerI, pluckeeI, null, res);
      return;
    }

    const bestSuit = aiBestPluckSuit(pluckerI, suits);
    const res = attemptPluck(pluckerI, pluckeeI, bestSuit);

    pluckQueue.shift();
    activePluck = null;
    completePluckResolution(pluckerI, pluckeeI, bestSuit, res);
  }

  // ---------- trump ----------
  function suitCardsNonJoker(pi, suit) {
    return players[pi].hand
      .filter(c => !isJoker(c) && c.slice(-1) === suit)
      .map(c => ({ cardStr: c, value: RANK_VALUE[c.slice(0, -1)] || 0 }))
      .sort((a, b) => b.value - a.value);
  }

  function countJokersInHand(pi) {
    return players[pi].hand.filter(isJoker).length;
  }

  function countShortSideSuits(pi, trumpSuitCandidate) {
    let count = 0;
    for (const s of SUITS) {
      if (s === trumpSuitCandidate) continue;
      const n = suitCountNonJoker(pi, s);
      if (n <= 1) count += 1;
    }
    return count;
  }

  function trumpSuitControlScore(cards) {
    let score = 0;
    const values = cards.map(c => c.value);

    if (values.includes(14)) score += 18;
    if (values.includes(13)) score += 13;
    if (values.includes(12)) score += 9;
    if (values.includes(11)) score += 6;
    if (values.includes(10)) score += 3;

    if (values.length >= 2 && values[0] >= 14 && values[1] >= 13) score += 12;
    if (values.length >= 2 && values[0] >= 13 && values[1] >= 12) score += 7;
    if (values.length >= 3 && values[0] >= 12 && values[1] >= 11 && values[2] >= 10) score += 6;

    return score;
  }

  function trumpSuitFillerPenalty(cards) {
    let penalty = 0;
    for (const c of cards) {
      if (c.value <= 5) penalty += 2;
      else if (c.value <= 7) penalty += 1;
    }
    return penalty;
  }

  function suitLengthScore(length) {
    if (length === 0) return -40;
    if (length === 1) return -8;
    if (length === 2) return 4;
    if (length === 3) return 11;
    if (length === 4) return 19;
    if (length === 5) return 26;
    return 32 + ((length - 6) * 4);
  }

  function jokerSynergyScore(jokerCount, length, topValue) {
    let score = 0;
    if (jokerCount === 0) return 0;

    score += jokerCount * 8;

    if (length >= 3) score += jokerCount * 6;
    if (length >= 4) score += jokerCount * 8;
    if (topValue >= 13) score += jokerCount * 5;
    if (topValue >= 14) score += jokerCount * 3;

    return score;
  }

  function quotaTrumpBias(need, length, topValue) {
    let score = 0;

    if (need > 0) {
      score += length * 2;
      if (topValue >= 13) score += 6;
      if (topValue >= 14) score += 4;
    } else {
      if (length >= 5 && topValue < 12) score -= 5;
      if (length === 2 && topValue >= 14) score += 4;
    }

    return score;
  }

  function evaluateTrumpSuit(pi, suit) {
    const profile = aiProfile();

    const cards = suitCardsNonJoker(pi, suit);
    const length = cards.length;
    const jokerCount = countJokersInHand(pi);
    const need = players[pi].quota - players[pi].tricks;
    const topValue = cards.length ? cards[0].value : 0;
    const shortSideCount = countShortSideSuits(pi, suit);

    let score = 0;

    score += suitLengthScore(length);
    score += trumpSuitControlScore(cards);
    score -= trumpSuitFillerPenalty(cards);
    score += jokerSynergyScore(jokerCount, length, topValue);
    score += quotaTrumpBias(need, length, topValue);
    score += shortSideCount * 3;

    if (length >= 3 && topValue >= 12) score += 5;

    score *= profile.trumpValueWeight;
    score += aiNoise(8);

    return score;
  }

  function chooseTrumpFromOwnHand(pi) {
    let bestSuit = "H";
    let bestScore = Number.NEGATIVE_INFINITY;

    for (const suit of SUITS) {
      const score = evaluateTrumpSuit(pi, suit);
      if (score > bestScore) {
        bestScore = score;
        bestSuit = suit;
      }
    }

    return bestSuit;
  }

  function setTrump(suit) {
    trumpSuit = suit;
    session.record("trump", { trump: suit, seat: dealerIndex });
    trumpOpen = trumpSuit === "C";
    clearPendingAIAction();
    clearCurrentTrickSnapshot();
    renderAll();
  }

  // ---------- play ----------
  function hasNonTrump(pi) {
    return players[pi].hand.some(c => !isTrumpCard(c));
  }

  function setLeadSuitFromFirst(cardStr) {
    leadSuit = cardSuitForFollow(cardStr);
  }

  function updateTrumpOpen(cardStr) {
    if (!trumpOpen && isTrumpCard(cardStr)) trumpOpen = true;
  }

  function playCard(pi, handIdx) {
    // Validate both human and AI plays at the engine boundary,
    // before any cards or turn state can be changed.
    if (!session.canAct() || !canPlayTurn(pi)) return false;
    if (!Number.isInteger(handIdx) ||
        handIdx < 0 || handIdx >= players[pi].hand.length ||
        !legalCardsFor(pi).includes(handIdx)) return false;

    if (trick.length === 0) {
      saveCurrentTrickSnapshot();
    }

    const legalCount = legalCardsFor(pi).length;
    const cardStr = players[pi].hand.splice(handIdx, 1)[0];

    if (trick.length === 0) setLeadSuitFromFirst(cardStr);

    session.record("cardAccepted", { seat: pi, card: cardStr, legalCount });
    trick.push({ playerIndex: pi, cardStr });
    updateTrumpOpen(cardStr);

    turnIndex = (turnIndex + 1) % 3;
    renderAll();
    return true;
  }

  function evaluateTrickWinner() {
    const anyTrump = trick.some(t => isTrumpCard(t.cardStr));
    if (anyTrump) {
      let bestPi = trick[0].playerIndex;
      let bestP = -1;
      for (const t of trick) {
        if (!isTrumpCard(t.cardStr)) continue;
        const p = cardPower(t.cardStr);
        if (p > bestP) {
          bestP = p;
          bestPi = t.playerIndex;
        }
      }
      return bestPi;
    }

    let bestPi = trick[0].playerIndex;
    let bestV = -1;
    for (const t of trick) {
      if (cardSuitForFollow(t.cardStr) !== leadSuit) continue;
      const v = parseCard(t.cardStr).value;
      if (v > bestV) {
        bestV = v;
        bestPi = t.playerIndex;
      }
    }
    return bestPi;
  }

  // ---------- AI quota helpers ----------
  function tricksRemainingForPlayer(pi) {
    return players[pi].hand.length;
  }

  function aiPlayerNeed(pi) {
    return players[pi].quota - players[pi].tricks;
  }

  function aiIsEndgame(pi) {
    return tricksRemainingForPlayer(pi) <= ENDGAME_TRICK_THRESHOLD;
  }

  function aiEndgameMode(pi) {
    const need = aiPlayerNeed(pi);
    const remaining = tricksRemainingForPlayer(pi);

    if (need > remaining) return "DEAD_SHORT";
    if (need === remaining && remaining > 0) return "MUST_WIN_ALL";
    if (need === remaining - 1 && remaining > 1) return "MISS_ONLY_ONE";
    if (need === 1) return "NEED_ONE";
    if (need > 1) return "NEED_SOME";
    if (need === 0) return "EXACT";
    return "OVER";
  }

  function aiCandidateWinsTrick(pi, cardStr) {
    const temp = trick.concat([{ playerIndex: pi, cardStr }]);
    const anyTrump = temp.some(t => isTrumpCard(t.cardStr));

    if (anyTrump) {
      let bestPi = temp[0].playerIndex;
      let bestP = -1;
      for (const t of temp) {
        if (!isTrumpCard(t.cardStr)) continue;
        const pow = cardPower(t.cardStr);
        if (pow > bestP) {
          bestP = pow;
          bestPi = t.playerIndex;
        }
      }
      return bestPi === pi;
    }

    let bestPi = temp[0].playerIndex;
    let bestV = -1;
    for (const t of temp) {
      if (cardSuitForFollow(t.cardStr) !== leadSuit) continue;
      const v = parseCard(t.cardStr).value;
      if (v > bestV) {
        bestV = v;
        bestPi = t.playerIndex;
      }
    }
    return bestPi === pi;
  }

  function aiWinningChoices(pi, legal, hand) {
    const wins = [];
    for (const idx of legal) {
      const c = hand[idx];
      if (aiCandidateWinsTrick(pi, c)) {
        wins.push({
          idx,
          cardStr: c,
          power: cardPower(c),
          isTrump: isTrumpCard(c),
          isJoker: isJoker(c)
        });
      }
    }
    return wins;
  }

  function aiCheapestWinnerIndex(pi, legal, hand) {
    const wins = aiWinningChoices(pi, legal, hand);
    if (!wins.length) return null;

    wins.sort((a, b) => {
      if (a.isTrump !== b.isTrump) return a.isTrump ? 1 : -1;
      if (a.isJoker !== b.isJoker) return a.isJoker ? 1 : -1;
      return a.power - b.power;
    });

    return wins[0].idx;
  }

  function aiStrongestWinnerIndex(pi, legal, hand) {
    const wins = aiWinningChoices(pi, legal, hand);
    if (!wins.length) return null;

    wins.sort((a, b) => b.power - a.power);
    return wins[0].idx;
  }

  function aiLowestPressureIndex(legal, hand) {
    const profile = aiProfile();

    let best = legal[0];
    let bestScore = Infinity;

    for (const idx of legal) {
      const c = hand[idx];
      let score = cardPower(c);

      if (isTrumpCard(c)) score += 10000 * profile.preserveTrumpBias;
      if (isJoker(c)) score += 50000;

      if (!trumpOpen && isTrumpCard(c)) score += 6000 * profile.preserveTrumpBias;

      score += aiNoise(6);

      if (score < bestScore) {
        bestScore = score;
        best = idx;
      }
    }

    return best;
  }

  function aiHighestLoserIndex(pi, legal, hand) {
    let best = null;
    let bestPower = -1;

    for (const idx of legal) {
      const c = hand[idx];
      if (aiCandidateWinsTrick(pi, c)) continue;
      const power = cardPower(c);
      if (power > bestPower) {
        bestPower = power;
        best = idx;
      }
    }

    return best;
  }

  function aiLeadPreferenceScore(c, need, remainingAfterThis) {
    const profile = aiProfile();

    let score = cardPower(c);

    if (isTrumpCard(c)) score += 4000;
    if (isJoker(c)) score += 20000;

    if (need > remainingAfterThis * profile.urgencyAggression) {
      score -= cardPower(c) * 2 * profile.leadStrengthBias;
    }

    score += aiNoise(6);

    return score;
  }

  function aiBestLeadIndex(pi, legal, hand, need) {
    const profile = aiProfile();
    const remainingAfterThis = tricksRemainingForPlayer(pi) - 1;
    const mode = aiEndgameMode(pi);

    if (aiIsEndgame(pi)) {
      if (mode === "MUST_WIN_ALL" || mode === "DEAD_SHORT") {
        let best = legal[0];
        let bestPower = -1;
        for (const idx of legal) {
          const p = cardPower(hand[idx]) + aiNoise(4);
          if (p > bestPower) {
            bestPower = p;
            best = idx;
          }
        }
        return best;
      }

      if (mode === "NEED_ONE" || mode === "NEED_SOME" || mode === "MISS_ONLY_ONE") {
        let best = legal[0];
        let bestScore = Infinity;
        for (const idx of legal) {
          const c = hand[idx];
          let score = aiLeadPreferenceScore(c, need, remainingAfterThis);
          score -= 14 * profile.endgameBias;
          if (score < bestScore) {
            bestScore = score;
            best = idx;
          }
        }
        return best;
      }

      if (mode === "EXACT") {
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "OVER") {
        const bleed = aiHighestLoserIndex(pi, legal, hand);
        if (bleed !== null) return bleed;
        return aiLowestPressureIndex(legal, hand);
      }
    }

    if (need > remainingAfterThis * profile.urgencyAggression) {
      let best = legal[0];
      let bestPower = -1;
      for (const idx of legal) {
        const p = cardPower(hand[idx]) + aiNoise(4);
        if (p > bestPower) {
          bestPower = p;
          best = idx;
        }
      }
      return best;
    }

    if (need > 0) {
      let best = legal[0];
      let bestScore = Infinity;
      for (const idx of legal) {
        const c = hand[idx];
        const score = aiLeadPreferenceScore(c, need, remainingAfterThis);
        if (score < bestScore) {
          bestScore = score;
          best = idx;
        }
      }
      return best;
    }

    return aiLowestPressureIndex(legal, hand);
  }

  function aiChooseTrumpOpenIndex(pi, legal, hand, need, remainingAfterThis) {
    const profile = aiProfile();

    const hasLeadSuit = players[pi].hand.some(c => cardSuitForFollow(c) === leadSuit);
    if (hasLeadSuit) return null;

    const trumpLegal = legal.filter(idx => isTrumpCard(hand[idx]));
    const nonTrumpLegal = legal.filter(idx => !isTrumpCard(hand[idx]));

    if (!trumpLegal.length) {
      if (nonTrumpLegal.length) return aiLowestPressureIndex(nonTrumpLegal, hand);
      return null;
    }

    const strongestTrumpWinner = aiStrongestWinnerIndex(pi, trumpLegal, hand);
    const cheapestTrumpWinner = aiCheapestWinnerIndex(pi, trumpLegal, hand);

    if (need > remainingAfterThis * profile.urgencyAggression && strongestTrumpWinner !== null) {
      return strongestTrumpWinner;
    }

    if (need > 0 && cheapestTrumpWinner !== null) {
      if (Math.random() < profile.trumpOpenBias || AI_DIFFICULTY === "HARD") {
        return cheapestTrumpWinner;
      }
    }

    if (nonTrumpLegal.length) {
      return aiLowestPressureIndex(nonTrumpLegal, hand);
    }

    if (cheapestTrumpWinner !== null) {
      return cheapestTrumpWinner;
    }

    return aiLowestPressureIndex(legal, hand);
  }

  function aiResolveWinnerForTempTrick(tempTrick) {
    const anyTrump = tempTrick.some(t => isTrumpCard(t.cardStr));

    if (anyTrump) {
      let bestPi = tempTrick[0].playerIndex;
      let bestP = -1;
      for (const t of tempTrick) {
        if (!isTrumpCard(t.cardStr)) continue;
        const p = cardPower(t.cardStr);
        if (p > bestP) {
          bestP = p;
          bestPi = t.playerIndex;
        }
      }
      return bestPi;
    }

    const tempLeadSuit = cardSuitForFollow(tempTrick[0].cardStr);
    let bestPi = tempTrick[0].playerIndex;
    let bestV = -1;
    for (const t of tempTrick) {
      if (cardSuitForFollow(t.cardStr) !== tempLeadSuit) continue;
      const v = parseCard(t.cardStr).value;
      if (v > bestV) {
        bestV = v;
        bestPi = t.playerIndex;
      }
    }
    return bestPi;
  }

  function aiWinnerSteeringScore(selfPi, winnerPi, idx, hand) {
    const profile = aiProfile();
    const selfMode = aiEndgameMode(selfPi);
    const selfNeed = aiPlayerNeed(selfPi);
    const winnerNeed = aiPlayerNeed(winnerPi);
    const cardStr = hand[idx];

    let score = 0;

    if (winnerPi === selfPi) {
      if (selfMode === "MUST_WIN_ALL") score += 220;
      else if (selfMode === "MISS_ONLY_ONE") score += 120;
      else if (selfMode === "NEED_ONE") score += 170;
      else if (selfMode === "NEED_SOME") score += 140;
      else if (selfMode === "EXACT") score -= 180;
      else if (selfMode === "OVER") score -= 220;
      else if (selfMode === "DEAD_SHORT") score += 70;
    } else {
      if (selfNeed <= 0) {
        if (winnerNeed > 0) score += 90;
        if (winnerNeed === 0) score += 20;
        if (winnerNeed < 0) score -= 50;
      } else {
        if (winnerNeed > 0) score -= 20;
      }
    }

    if (isJoker(cardStr)) score -= 60;
    if (isTrumpCard(cardStr)) score -= 18;
    score -= normalCardValue(cardStr) * 1.5;

    score *= profile.winnerSteeringBias;
    score += aiNoise(4);

    return score;
  }

  function aiBestLastToActIndex(pi, legal, hand) {
    let bestIdx = legal[0];
    let bestScore = Number.NEGATIVE_INFINITY;

    for (const idx of legal) {
      const temp = trick.concat([{ playerIndex: pi, cardStr: hand[idx] }]);
      const winnerPi = aiResolveWinnerForTempTrick(temp);
      let score = aiWinnerSteeringScore(pi, winnerPi, idx, hand);

      if (winnerPi === pi) {
        const mode = aiEndgameMode(pi);
        if (mode === "NEED_ONE" || mode === "NEED_SOME" || mode === "MISS_ONLY_ONE" || mode === "MUST_WIN_ALL") {
          score += 40;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestIdx = idx;
      }
    }

    return bestIdx;
  }

  function aiChooseIndex(pi) {
    const profile = aiProfile();

    const legal = legalCardsFor(pi);
    const hand = players[pi].hand;
    const need = players[pi].quota - players[pi].tricks;
    const remainingNow = tricksRemainingForPlayer(pi);
    const remainingAfterThis = remainingNow - 1;
    const mode = aiEndgameMode(pi);
    const endgame = aiIsEndgame(pi);

    if (trick.length === 0) {
      return aiBestLeadIndex(pi, legal, hand, need);
    }

    if (endgame && trick.length === 2) {
      return aiBestLastToActIndex(pi, legal, hand);
    }

    if (!trumpOpen) {
      const openChoice = aiChooseTrumpOpenIndex(pi, legal, hand, need, remainingAfterThis);
      if (openChoice !== null) return openChoice;
    }

    const strongestWinner = aiStrongestWinnerIndex(pi, legal, hand);
    const cheapestWinner = aiCheapestWinnerIndex(pi, legal, hand);
    const highestLoser = aiHighestLoserIndex(pi, legal, hand);

    if (endgame) {
      if (mode === "MUST_WIN_ALL") {
        if (strongestWinner !== null) return strongestWinner;
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "DEAD_SHORT") {
        if (strongestWinner !== null) return strongestWinner;
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "MISS_ONLY_ONE") {
        if (strongestWinner !== null && remainingAfterThis <= need) return strongestWinner;
        if (cheapestWinner !== null) return cheapestWinner;
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "NEED_ONE") {
        if (remainingAfterThis === 0 && strongestWinner !== null) return strongestWinner;
        if (cheapestWinner !== null) return cheapestWinner;
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "NEED_SOME") {
        if (need > remainingAfterThis * profile.urgencyAggression && strongestWinner !== null) {
          return strongestWinner;
        }
        if (cheapestWinner !== null) {
          return cheapestWinner;
        }
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "EXACT") {
        if (highestLoser !== null) return highestLoser;
        return aiLowestPressureIndex(legal, hand);
      }

      if (mode === "OVER") {
        if (highestLoser !== null) return highestLoser;
        return aiLowestPressureIndex(legal, hand);
      }
    }

    if (need > remainingAfterThis * profile.urgencyAggression && strongestWinner !== null) {
      return strongestWinner;
    }

    if (need > 0 && cheapestWinner !== null) {
      if (AI_DIFFICULTY === "EASY" && Math.random() < 0.18 && legal.length > 1) {
        return aiLowestPressureIndex(legal, hand);
      }
      return cheapestWinner;
    }

    if (need === 0) {
      if (highestLoser !== null) return highestLoser;
      return aiLowestPressureIndex(legal, hand);
    }

    if (need < 0) {
      if (highestLoser !== null) return highestLoser;
      return aiLowestPressureIndex(legal, hand);
    }

    return aiLowestPressureIndex(legal, hand);
  }

  // ---------- phase transitions ----------
  function toDeal() {
    if (gameOverTriggered) return;

    clearPendingAIAction();
    phase = "DEAL";
    handNumber += 1;
    clearCurrentTrickSnapshot();
    hidePluckEvent();
    setText(phaseValEl, phaseDisplay(phase));
    const tiedMatch = gameTotals.some(p => p.against >= GAME_THRESHOLD) && getWinnerIndex() === null;
    msg(tiedMatch ? "Match tied. Dealing another full hand." : "Dealing...");
    dealHand();
    session.record("hand", { number: handNumber, dealer: dealerIndex, players, tiebreak: tiedMatch });
    renderAll();

    if (firstHandDone && pendingPlucks && pendingPlucks.length) {
      pluckQueue = pendingPlucks.slice();
      pendingPlucks = null;
      activePluck = null;
      schedulePhaseTransition("DEAL", "PLUCK", 60);
    } else {
      pendingPlucks = null;
      schedulePhaseTransition("DEAL", "TRUMP_PICK", 60);
    }
  }

  function toPluck() {
    if (gameOverTriggered) return;

    clearPendingAIAction();
    phase = "PLUCK";
    clearCurrentTrickSnapshot();
    setText(phaseValEl, phaseDisplay(phase));
    show(pickPanelEl, false);
    show(pluckPanelEl, true);
    show(trumpPanelEl, false);
    msg(composeMsg("Pluck phase."));
    renderAll();

    scheduleAIPluck(350);
  }

  function toTrumpPick() {
    if (gameOverTriggered) return;

    clearPendingAIAction();
    phase = "TRUMP_PICK";
    clearCurrentTrickSnapshot();
    hidePluckEvent();
    setText(phaseValEl, phaseDisplay(phase));
    show(pickPanelEl, false);
    show(pluckPanelEl, false);
    show(trumpPanelEl, true);
    renderAll();

    if (dealerIndex !== 2) {
      session.record("decision", { kind: "trump", seat: dealerIndex });
      const suit = chooseTrumpFromOwnHand(dealerIndex);
      setTrump(suit);
      msg(`${players[dealerIndex].id} selected trump: ${suitName(suit)}.`);
      schedulePhaseTransition("TRUMP_PICK", "PLAY", 120);
    } else {
      msg("You are dealer. Choose trump.");
    }
  }

  function toPlay() {
    if (gameOverTriggered) return;

    clearPendingAIAction();
    phase = "PLAY";
    clearCurrentTrickSnapshot();
    hidePluckEvent();
    setText(phaseValEl, phaseDisplay(phase));
    show(pickPanelEl, false);
    show(pluckPanelEl, false);
    show(trumpPanelEl, false);

    trick = [];
    leadSuit = null;
    trickNumber = 1;

    let whoHas2C = 0;
    for (let pi = 0; pi < 3; pi++) {
      if (players[pi].hand.includes(CARD_OPEN_LEAD)) {
        whoHas2C = pi;
        break;
      }
    }
    turnIndex = whoHas2C;
    session.record("play", { trump: trumpSuit, leader: turnIndex, players });

    saveCurrentTrickSnapshot();
    msg("Play begins.");
    renderAll();
  }

  function endOfHand() {
    clearPendingAIAction();
    clearCurrentTrickSnapshot();
    computePlucksEarnedSuffered();

    for (let i = 0; i < 3; i++) {
      gameTotals[i].earned += players[i].plucksEarned;
      gameTotals[i].against += players[i].plucksSuffered;
    }

    session.record("handComplete", { number: handNumber, dealer: dealerIndex, trump: trumpSuit, players, totals: gameTotals });
    if (checkGameOver()) return;

    pendingPlucks = buildPluckQueue();
    firstHandDone = true;

    const summary =
      `Hand complete. YOU ${players[2].tricks}/${players[2].quota} • ` +
      `AI2 ${players[0].tricks}/${players[0].quota} • ` +
      `AI3 ${players[1].tricks}/${players[1].quota}.`;

    const tiedMatch = gameTotals.some(p => p.against >= GAME_THRESHOLD) && getWinnerIndex() === null;
    msg(tiedMatch ? `${summary} Match tied. All three players continue for another full hand.` : summary);
    renderAll();

    session.schedule("next", 1000);
  }

  function resolveTrick() {
    if (phase !== "PLAY" || gameOverTriggered ||
        currentTrickSnapshot === null || trick.length !== 3 ||
        new Set(trick.map(t => t.playerIndex)).size !== 3) return;

    // A resolved trick cannot be restored or scored a second time.
    clearCurrentTrickSnapshot();

    const winner = evaluateTrickWinner();

    completedTrickLog.push({
      trickNumber,
      winner: players[winner].id,
      cards: cloneTrick()
    });

    players[winner].tricks += 1;
    session.record("trick", { number: trickNumber, cards: trick, winner, lead: leadSuit, trump: trumpSuit, open: trumpOpen });

    msg(`${players[winner].id} wins the trick.`);
    renderAll();

    session.schedule("advance", BETWEEN_TRICKS, winner);
  }

  // ---------- engine ----------
  function engineStep() {
    if (!session.canAct() || gameOverTriggered || phase !== "PLAY" ||
        currentTrickSnapshot === null || engineBusy ||
        session.has("advance") || session.has("next")) return;
    engineBusy = true;

    try {
      if (trick.length === 3) {
        session.schedule("resolve", RESOLVE_DELAY);
        return;
      }
      if (turnIndex !== 2) {
        session.schedule("ai", AI_DELAY, turnIndex);
        return;
      }
      engineBusy = false;
    } catch (e) {
      engineBusy = false;
      fail(`Engine crashed: ${e?.message || e}`);
    }
  }

  function engineKick() {
    if (!session.canAct() || gameOverTriggered || phase !== "PLAY" ||
        currentTrickSnapshot === null || engineBusy ||
        session.has("kick") || session.has("advance") || session.has("next")) return;
    session.schedule("kick", 0);
  }

  function runSessionAction(name, data) {
    switch (name) {
      case "phase":
        if (phase !== data.expectedPhase || gameOverTriggered) return;
        if (data.nextPhase === "PLUCK") toPluck();
        else if (data.nextPhase === "TRUMP_PICK") toTrumpPick();
        else if (data.nextPhase === "PLAY") { toPlay(); engineKick(); }
        renderAll();
        break;
      case "pluck":
        if (data === "AI") runOnePluck();
        else if (data === "FINISH") finishPluckResolution();
        break;
      case "next":
        if (gameOverTriggered || phase !== "PLAY") return;
        rotateDealerLeft();
        toDeal();
        engineKick();
        break;
      case "advance":
        if (gameOverTriggered || phase !== "PLAY") return;
        trick = [];
        leadSuit = null;
        turnIndex = data;
        if (players.every(p => p.hand.length === 0)) { endOfHand(); return; }
        trickNumber += 1;
        saveCurrentTrickSnapshot();
        renderAll();
        engineKick();
        break;
      case "resolve":
        if (!gameOverTriggered && phase === "PLAY" &&
            trick.length === 3 && currentTrickSnapshot !== null) resolveTrick();
        engineBusy = false;
        break;
      case "ai":
        if (gameOverTriggered || phase !== "PLAY" || !canPlayTurn(data)) {
          engineBusy = false;
          return;
        }
        const idx = aiChooseIndex(data);
        const played = playCard(data, idx);
        engineBusy = false;
        if (played) engineKick();
        else fail(`Invalid AI play rejected for ${players[data].id}.`);
        break;
      case "kick":
        engineStep();
        break;
    }
  }

  // ---------- reset ----------
  function resetToPick() {
    clearPendingAIAction();
    handNumber = 0;
    lastDealtDeck = null;
    firstHandDone = false;
    pendingPlucks = null;
    pluckQueue = [];
    activePluck = null;
    trumpSuit = null;
    trumpOpen = false;
    trick = [];
    leadSuit = null;
    trickNumber = 0;
    turnIndex = 0;
    dealerIndex = null;
    phase = "PICK_DEALER";
    engineBusy = false;
    pluckSuitUsedByPair = new Map();
    completedTrickLog = [];

    clearCurrentTrickSnapshot();
    resetMatchTotals();

    players.forEach(p => {
      p.hand = [];
      p.tricks = 0;
      p.plucksEarned = 0;
      p.plucksSuffered = 0;
    });

    hidePluckEvent();
    clearPickUI();
    show(pickPanelEl, true);
    show(pluckPanelEl, false);
    show(trumpPanelEl, false);
    if (gameOverModalEl) gameOverModalEl.style.display = "none";

    setText(phaseValEl, phaseDisplay(phase));
    setText(trickNumEl, "0");
    setText(trickMaxEl, String(TOTAL_TRICKS));
    msg("Pick dealer to begin.");
    renderAll();
  }

  function reviewCurrentDeal() {
    if (!completedTrickLog.length) {
      msg("No completed tricks to review yet.");
      return;
    }

    const last = completedTrickLog[completedTrickLog.length - 1];
    const cards = last.cards
      .map(t => `${players[t.playerIndex].id}: ${formatCardForDisplay(t.cardStr)}`)
      .join(" • ");

    msg(`Last completed trick ${last.trickNumber}. Winner: ${last.winner}. ${cards}`);
  }

  // ---------- events ----------
  function bindOnce() {
    if (isBound) return;
    isBound = true;

    createDifficultyControls();
    createQuotaModeControls();

    document.querySelectorAll(".gameLengthBtn").forEach(btn => {
      if (btn.dataset.aiDifficulty) return;
      btn.addEventListener("click", () => {
        if (!session.canAct() || phase !== "PICK_DEALER") return;
        const value = parseInt(btn.dataset.threshold, 10);
        if (!Number.isFinite(value)) return;
        setGameThreshold(value);
      });
    });

    pickBtn.addEventListener("click", () => {
      if (!session.canAct() || phase !== "PICK_DEALER") return;
      doPick();
      renderAll();
    });

    pickReBtn.addEventListener("click", () => {
      if (!session.canAct() || phase !== "PICK_DEALER") return;
      doPick();
      renderAll();
    });

    pickOkBtn.addEventListener("click", () => {
      if (phase !== "PICK_DEALER") return;
      if (dealerIndex === null) {
        setText(pickStatusEl, "No dealer set. Pick again.");
        return;
      }

      if (!session.start({ mode: quotaMode, threshold: GAME_THRESHOLD, difficulty: AI_DIFFICULTY, dealer: dealerIndex, pick: statisticalInitialPick })) return;
      applyQuotasForDealer();
      setDealer(dealerIndex);

      pickOkBtn.disabled = true;
      pickReBtn.disabled = true;
      pickBtn.disabled = true;

      msg(`Dealer set to ${players[dealerIndex].id}. Starting hand 1.`);
      renderAll();

      toDeal();
      engineKick();
      session.checkpoint();
    });

    pluckNextBtn.addEventListener("click", () => {
      if (!session.canAct() || phase !== "PLUCK") return;
      runOnePluck();
      renderAll();
      session.checkpoint();
    });

    trumpPanelEl.querySelectorAll("button[data-trump]").forEach(btn => {
      btn.addEventListener("click", () => {
        if (!session.canAct() || phase !== "TRUMP_PICK") return;
        if (dealerIndex !== 2) return;
        if (trumpSuit) return;

        const s = btn.getAttribute("data-trump");
        if (!SUITS.includes(s)) return;

        setTrump(s);
        setText(trumpStatusEl, `Trump set: ${suitName(s)}.`);
        msg(`You selected trump: ${suitName(s)}.`);
        schedulePhaseTransition("TRUMP_PICK", "PLAY", 150);
        session.checkpoint();
      });
    });

    if (resetBtn) {
      resetBtn.addEventListener("click", () => {
        session.requestNew();
      });
    }

    if (backTrickBtn) {
      backTrickBtn.addEventListener("click", () => {
        session.act(restoreCurrentTrick);
      });
    }

    if (reviewDealBtn) {
      reviewDealBtn.addEventListener("click", () => {
        session.act(reviewCurrentDeal);
      });
    }

    if (newGameBtn) {
      newGameBtn.addEventListener("click", () => {
        session.requestNew();
      });
    }
  }

  // ---------- Task 7: serializable game/session adapter ----------
  function captureSessionState() {
    return {
      handNumber, quotaMode, dealerIndex, phase, firstHandDone, trumpSuit, trumpOpen,
      trickNumber, turnIndex, leadSuit, trick, players: players.map(p => ({ ...p, hand: p.hand.slice() })),
      pendingPlucks, pluckQueue, activePluck: activePluck !== null,
      usedSuits: Array.from(pluckSuitUsedByPair, ([key, suits]) => [key, [...suits]]),
      message: msgEl?.textContent || "",
      threshold: GAME_THRESHOLD, difficulty: AI_DIFFICULTY, gameTotals,
      lastDealtDeck, currentTrickSnapshot, completedTrickLog, lastPluckEvent, pluckEventBusy
    };
  }

  function restoreSessionState(s) {
    handNumber = s.handNumber;
    quotaMode = s.quotaMode;
    dealerIndex = s.dealerIndex;
    firstHandDone = s.firstHandDone;
    trumpSuit = s.trumpSuit;
    trumpOpen = s.trumpOpen;
    trickNumber = s.trickNumber;
    turnIndex = s.turnIndex;
    leadSuit = s.leadSuit;
    trick = s.trick;
    s.players.forEach((p, i) => Object.assign(players[i], p));
    pendingPlucks = s.pendingPlucks;
    pluckQueue = s.pluckQueue;
    activePluck = s.activePluck ? pluckQueue[0] : null;
    pluckSuitUsedByPair = new Map(s.usedSuits.map(([key, suits]) => [key, new Set(suits)]));
    engineBusy = session.has("ai") || session.has("resolve");
    pickBtn.disabled = pickReBtn.disabled = pickOkBtn.disabled = true;
    phase = s.phase;
    gameOverTriggered = false;
    setGameThreshold(s.threshold);
    AI_DIFFICULTY = s.difficulty;
    s.gameTotals.forEach((p, i) => Object.assign(gameTotals[i], p));
    lastDealtDeck = s.lastDealtDeck;
    currentTrickSnapshot = s.currentTrickSnapshot;
    completedTrickLog = s.completedTrickLog;
    pluckEventBusy = s.pluckEventBusy;
    if (s.lastPluckEvent) showPluckEvent(s.lastPluckEvent); else hidePluckEvent();
    show(pickPanelEl, false);
    show(pluckPanelEl, phase === "PLUCK");
    show(trumpPanelEl, phase === "TRUMP_PICK");
    show(gameOverModalEl, false);
    msg(s.message);
    renderAll();
  }

  const session = window.PluckGameSession.create({
    kind: "arena",
    jobNames: ["phase", "pluck", "next", "advance", "resolve", "ai", "kick"],
    capture: captureSessionState,
    decision: () => {
      if (phase === "TRUMP_PICK" && !trumpSuit) return { kind: "trump", seat: dealerIndex };
      if (phase === "PLUCK" && pluckQueue.length && !pluckEventBusy)
        return { kind: "pluck", seat: pluckQueue[0].pluckerIndex };
      if (phase === "PLAY" && canPlayTurn(turnIndex)) return { kind: "card", seat: turnIndex };
      return null;
    },
    validate: (state, jobs) => window.PluckGameSession.validate(state, jobs, makeDeck51(), QUOTA_MODES, true),
    restore: restoreSessionState,
    run: runSessionAction,
    render: renderAll,
    reset: resetToPick,
    summary: () => `${quotaModeLabel()} • Hand ${handNumber} • Trick ${Math.min(trickNumber, TOTAL_TRICKS)}/${TOTAL_TRICKS}`
  });

  // ---------- boot ----------
  function boot() {
    bindOnce();
    firstHandDone = false;
    pendingPlucks = null;
    pluckQueue = [];
    activePluck = null;
    trumpSuit = null;
    trumpOpen = false;
    trick = [];
    leadSuit = null;
    trickNumber = 0;
    turnIndex = 0;
    completedTrickLog = [];
    clearPendingAIAction();
    clearCurrentTrickSnapshot();
    resetMatchTotals();

    players.forEach(p => {
      p.hand = [];
      p.tricks = 0;
      p.plucksEarned = 0;
      p.plucksSuffered = 0;
    });

    phase = "PICK_DEALER";
    setText(trickNumEl, "0");
    setText(trickMaxEl, String(TOTAL_TRICKS));
    hidePluckEvent();
    clearPickUI();
    show(pickPanelEl, true);
    show(pluckPanelEl, false);
    show(trumpPanelEl, false);
    if (gameOverModalEl) gameOverModalEl.style.display = "none";
    setGameThreshold(10);
    setText(phaseValEl, phaseDisplay(phase));
    msg("Pick dealer to begin.");
    renderAll();
    session.boot();
  }

  boot();
});
