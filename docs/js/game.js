// TASK 15 | 2026-12-29 05:00 EST | js/game.js
// Individual timing from accepted actions; preserves all rules, AI, scoring and appearance.
// Old lines: 1423; new lines: 1439; difference: +16.
// Existing historical change log retained below.
// =========================================================
// FILE: docs/js/game.js
// CHANGE DATE: 2026-12-27 15:54:03 EST (UTC-0500)
// ACTION: Full file replacement | Task 9, Player statistics and game history
// BASELINE: 0cd7318c (Task 8 verified main)
// ISSUE / ROOT CAUSE:
// Practice completed hands were overwritten on the next deal.
// FIX:
// Record resolved tricks, exchanges and hand results before dealer rotation.
// Keep Practice records separate from completed Arena matches.
// LINE COUNT:
// Old: 1396
// New: 1423
// Difference: +27 (statistics feature and audit header).
// UNTOUCHED:
// Rules, AI choices, Practice controls, existing layout and scoring.
// =========================================================

// =========================================================
// FILE: docs/js/game.js
// CHANGE DATE: 2026-12-27 15:24:08 EST (UTC-0500)
// ACTION: Full file replacement | Task 7A, Practice corrections
// BASELINE: f1aee4de (Task 7 verified main)
// ISSUE / ROOT CAUSE:
// The original dealer draw was rendered only into the DOM and absent
// from the saved state. Narrow layout buried session controls.
// FIX:
// Capture and restore validated original draw metadata; show an honest
// fallback for older saves and preserve dealer rotation and reset. Move
// the same session controls between desktop and sticky narrow dock.
// LINE COUNT:
// Old: 1320
// New: 1396
// Difference: +76 (targeted correction and audit header).
// UNTOUCHED:
// Game rules, both game modes, AI, timer/session manager, Arena engine.
// =========================================================

// =========================================================
// FILE: docs/js/game.js
// CHANGE DATE: 2026-12-27 15:09:42 EST (UTC-0500)
// ACTION: Full file replacement | Task 7, Game Management
// BASELINE: f87f2f30 (Task 6 verified main)
// ISSUE / ROOT CAUSE:
// Practice timers were untracked; stale callbacks could mutate a reset or
// restored hand.
// FIX:
// Use named session continuations; guard stale/illegal card input and double
// trick resolution. Save the exact practice state, timer, pluck history and
// selected mode.
// LINE COUNT:
// Old: 1205
// New: 1320
// Difference: +115 (named scheduler replaces old timer callbacks; added state adapter and audit header).
// UNTOUCHED:
// Classic and High Stakes quotas, deal, dealer rotation, pluck/trump/follow-
// suit rules and AI strategy.
// =========================================================

// =========================================================
// FILE: docs/js/game.js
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
// Guard Practice pick callbacks against stale mid-game clicks.
//
// LINE COUNT:
// Old: 1099
// New: 1205
// Difference: +106 (mode controls, quota mapping and audit header).
//
// UNTOUCHED:
// All HTML/CSS, deck, trump, legal card play, trick resolution,
// pluck rules, AI strategy, dealer rotation, Task 5 tie-breaking,
// match thresholds, and existing timer behavior. No page redesign.
// =========================================================

// =========================================================
// FILE: docs/js/game.js
// CHANGE DATE: 2026-12-26 14:56:52 EST (UTC-0500)
// ACTION: Full file replacement | Pluck Rules Recovery, Task 5
// BASELINE: 355e78fc (Task 4 verified main)
// ISSUE / ROOT CAUSE:
// Separate dealer-pick decks allowed duplicate draws; dealer
// rotated right; pluck queue interleaved victims; the exchange
// boundary did not itself reject repeated attempts.
//
// FIX:
// Draw three distinct cards from one shuffled deck; rotate left.
// Complete a victim's plucks before moving on; preserve dealer-left
// priority for equal pluck amounts. Protect one attempted suit
// per ordered player pair per hand, including failed void attempts.
// Validate stale human pluck controls and report exchange results.
//
// LINE COUNT:
// Old: 1054
// New: 1099
// Difference: +45 (rule guards, targeted logic and audit header).
//
// UNTOUCHED:
// All HTML/CSS, deck composition, 7-6-4 quotas, trump/follow-suit,
// trick play and AI strategy. Practice remains open-ended training;
// Arena alone implements match thresholds and match tiebreakers.
// =========================================================

// Pluck Web Demo v21 RESTORE (FULL REPLACEMENT)
// Stable engine (no freezes), card faces, sorting (jokers first, trump suit first, then black/red order).

(function () {
  "use strict";

  // ---------- helpers ----------
  const $ = (id) => document.getElementById(id);
  const on = (el, evt, fn) => el && el.addEventListener(evt, fn);
  const setText = (el, txt) => { if (el) el.textContent = txt; };

  function msg(txt) { setText($("msg"), txt); }
  function err(txt) { setText($("msg"), "ERROR: " + txt); console.error("[Pluck]", txt); }

  window.addEventListener("error", (e) => err(e?.message || "Unknown JS error"));

  // ---------- required DOM ----------
  const handEl = $("hand");
  const trickEl = $("trick");
  const resetBtn = $("resetBtn");
  if (!handEl || !trickEl || !resetBtn) {
  err("Missing required elements: hand, trick, resetBtn");
  return;
}
// ---------- optional DOM ----------
  const ai2HandEl = $("ai2Hand");
  const ai3HandEl = $("ai3Hand");

  const phaseLabelEl = $("phaseLabel");
  const trumpLabelEl = $("trumpLabel");
  const trumpOpenLabelEl = $("trumpOpenLabel");
  const turnBannerEl = $("turnBanner");

  const ai2TricksEl = $("ai2Tricks");
  const ai3TricksEl = $("ai3Tricks");
  const youTricksEl = $("youTricks");

  const ai2QuotaEl = $("ai2Quota");
  const ai3QuotaEl = $("ai3Quota");
  const youQuotaEl = $("youQuota");

  const trickNumEl = $("trickNum");
  const trickMaxEl = $("trickMax");

  const dealerLabelEl = $("dealerLabel");
  const dealerBannerEl = $("dealerBanner");

  const pDeal = $("pDeal");
  const pPluck = $("pPluck");
  const pTrump = $("pTrump");
  const pPlay = $("pPlay");

  const pluckPanelEl = $("pluckPanel");
  const pluckStatusEl = $("pluckStatus");
  const pluckChoicesEl = $("pluckChoices");
  const pluckNextBtn = $("pluckNextBtn");

  const trumpPanelEl = $("trumpPanel");
  const trumpStatusEl = $("trumpStatus");

  // Initial pick UI
  const pickBtn = $("pickBtn");
  const pickOkBtn = $("pickOkBtn");
  const pickReBtn = $("pickReBtn");
  const pickStatusEl = $("pickStatus");
  const pickAI2El = $("pickAI2");
  const pickAI3El = $("pickAI3");
  const pickYOUEl = $("pickYOU");

  const trumpAceSlotEl = $("trumpAceSlot");

  // ---------- constants ----------
  const TOTAL_TRICKS = 17;
  const SUITS = ["S", "H", "D", "C"];

  // black/red alternation order baseline: Spades(black), Hearts(red), Clubs(black), Diamonds(red)
  const BRBR = ["S", "H", "C", "D"];

  // 51 card deck: 3-A of each suit (48) + 2C + BJ + LJ
  const RANKS_NO_2 = ["3","4","5","6","7","8","9","10","J","Q","K","A"];
  const RANK_VALUE = { "3":3,"4":4,"5":5,"6":6,"7":7,"8":8,"9":9,"10":10,"J":11,"Q":12,"K":13,"A":14, "2":2 };

  const CARD_BIG_JOKER = "BJ";
  const CARD_LITTLE_JOKER = "LJ";
  const CARD_OPEN_LEAD = "2C";

  // Timing
  const AI_DELAY = 260;
  const RESOLVE_DELAY = 280;
  const BETWEEN_TRICKS = 240;

  // ---------- card utils ----------
  function suitName(s) { return s==="S"?"Spades":s==="H"?"Hearts":s==="D"?"Diamonds":"Clubs"; }
  function suitSymbol(s){ return s==="S"?"♠":s==="H"?"♥":s==="D"?"♦":"♣"; }
  function isRedSuit(s){ return s==="H" || s==="D"; }
  function isJoker(cs) { return cs === CARD_BIG_JOKER || cs === CARD_LITTLE_JOKER; }

  function makeDeck51() {
    const deck = [];
    for (const s of SUITS) for (const r of RANKS_NO_2) deck.push(r + s);
    deck.push("2C");
    deck.push(CARD_BIG_JOKER);
    deck.push(CARD_LITTLE_JOKER);
    return deck;
  }

  function shuffle(a) {
    for (let i=a.length-1;i>0;i--) {
      const j = Math.floor(Math.random()*(i+1));
      [a[i],a[j]] = [a[j],a[i]];
    }
    return a;
  }

  function parseCard(cs) {
    if (cs === CARD_BIG_JOKER) return { kind:"JOKER", rank:"BJ", suit:null, value: 1000 };
    if (cs === CARD_LITTLE_JOKER) return { kind:"JOKER", rank:"LJ", suit:null, value: 900 };
    const suit = cs.slice(-1);
    const rank = cs.slice(0, cs.length-1);
    return { kind:"NORMAL", rank, suit, value: RANK_VALUE[rank] || 0 };
  }

  function cardSuitForFollow(cs, trumpSuit) {
    if (isJoker(cs)) return trumpSuit || null;
    return cs.slice(-1);
  }

  function isTrumpCard(cs, trumpSuit) {
    if (!trumpSuit) return false;
    if (isJoker(cs)) return true;
    return cs.slice(-1) === trumpSuit;
  }

  // ---------- UI card face ----------
  function makeCardFace(cardStr, disabled=false, extraClass="") {
    const el = document.createElement("div");
    el.className = "cardFace" + (disabled ? " disabled" : "") + (extraClass ? (" " + extraClass) : "");

    if (cardStr === CARD_BIG_JOKER || cardStr === CARD_LITTLE_JOKER) {
      el.classList.add("joker");
      const tl = document.createElement("div");
      tl.className = "corner tl";
      tl.textContent = (cardStr === CARD_BIG_JOKER ? "BJ" : "LJ");
      const br = document.createElement("div");
      br.className = "corner br";
      br.textContent = (cardStr === CARD_BIG_JOKER ? "BJ" : "LJ");
      const mid = document.createElement("div");
      mid.className = "suitBig";
      mid.textContent = "🃏";
      const tag = document.createElement("div");
      tag.className = "jokerTag";
      tag.textContent = (cardStr === CARD_BIG_JOKER ? "BIG JOKER" : "LITTLE JOKER");
      el.appendChild(tl); el.appendChild(br); el.appendChild(mid); el.appendChild(tag);
      return el;
    }

    const suit = cardStr.slice(-1);
    const rank = cardStr.slice(0, cardStr.length-1);
    const colorClass = isRedSuit(suit) ? "red" : "black";
    const sym = suitSymbol(suit);

    const tl = document.createElement("div");
    tl.className = `corner tl ${colorClass}`;
    tl.innerHTML = `${rank}<br>${sym}`;

    const br = document.createElement("div");
    br.className = `corner br ${colorClass}`;
    br.innerHTML = `${rank}<br>${sym}`;

    const mid = document.createElement("div");
    mid.className = `suitBig ${colorClass}`;
    mid.textContent = sym;

    el.appendChild(tl); el.appendChild(br); el.appendChild(mid);
    return el;
  }

  // ---------- game model ----------
  // 0=AI2, 1=AI3, 2=YOU
  // Quotas are ordered by seat relative to the dealer: dealer, left, right.
  const QUOTA_MODES = Object.freeze({
    CLASSIC: Object.freeze({ label: "Classic", quotas: Object.freeze([7, 6, 4]) }),
    HIGH_STAKES: Object.freeze({ label: "High Stakes", quotas: Object.freeze([9, 5, 3]) })
  });
  let quotaMode = "CLASSIC";
  let handNumber = 0;
  const quotaModeButtons = [];

  const players = [
    { id:"AI2", hand:[], tricks:0, quota:7, plucksEarned:0, plucksSuffered:0 },
    { id:"AI3", hand:[], tricks:0, quota:6, plucksEarned:0, plucksSuffered:0 },
    { id:"YOU", hand:[], tricks:0, quota:4, plucksEarned:0, plucksSuffered:0 }
  ];

  function leftOf(i){ return (i+1)%3; }
  function rightOf(i){ return (i+2)%3; }

  let dealerIndex = null;
  let initialPick = null; // Display-only record of the successful original draw.
  let firstHandDone = false;

  // phases: PICK_DEALER -> DEAL -> (PLUCK?) -> TRUMP_PICK -> PLAY
  let phase = "PICK_DEALER";

  // play state
  let trumpSuit = null;
  let trumpOpen = false;

  let trick = [];      // {playerIndex, cardStr}
  let leadSuit = null;
  let trickNumber = 0;

  let turnIndex = 0;

  // pluck state
  let pendingPlucks = null;
  let pluckQueue = [];
  let activePluck = null;
  let pluckSuitUsedByPair = new Map(); // "plucker-pluckee" -> Set(suits)

  // engine lock
  let engineBusy = false;

  function setPhase(newPhase){
    phase = newPhase;
    setText(phaseLabelEl, newPhase);

    [pDeal,pPluck,pTrump,pPlay].forEach(x => x && x.classList.remove("activeChip"));
    if (newPhase === "DEAL") pDeal && pDeal.classList.add("activeChip");
    if (newPhase === "PLUCK") pPluck && pPluck.classList.add("activeChip");
    if (newPhase === "TRUMP_PICK") pTrump && pTrump.classList.add("activeChip");
    if (newPhase === "PLAY") pPlay && pPlay.classList.add("activeChip");

    if (pluckPanelEl) pluckPanelEl.style.display = (newPhase === "PLUCK") ? "block" : "none";
    if (trumpPanelEl) trumpPanelEl.style.display = (newPhase === "TRUMP_PICK") ? "block" : "none";
  }

  function updateDealerLabels(){
    applyQuotasForDealer();
    const txt = (dealerIndex === null) ? "(not set)" : players[dealerIndex].id;
    setText(dealerLabelEl, txt);
    setText(dealerBannerEl, txt);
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
    render();
  }

  function createQuotaModeControls() {
    if (quotaModeButtons.length) return;
    const pickRow = pickBtn?.parentElement;
    const host = pickRow?.parentElement || $("pickArea");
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

  function rotateDealerLeft(){
    dealerIndex = leftOf(dealerIndex);
    applyQuotasForDealer();
    updateDealerLabels();
  }

  // ---------- sorting (your requirement) ----------
  function suitOrderForHand(){
    if (trumpSuit) return [trumpSuit, ...BRBR.filter(s => s !== trumpSuit)];
    return BRBR.slice();
  }

  function sortHandForDisplay(hand){
    const suitOrder = suitOrderForHand();
    const rankOrder = { "A":14,"K":13,"Q":12,"J":11,"10":10,"9":9,"8":8,"7":7,"6":6,"5":5,"4":4,"3":3,"2":2 };

    function suitGroup(s){ return suitOrder.indexOf(s) === -1 ? 99 : suitOrder.indexOf(s); }

    function key(cs){
      if (cs === CARD_BIG_JOKER) return { a:0, b:0, c:0 };
      if (cs === CARD_LITTLE_JOKER) return { a:0, b:1, c:0 };
      const suit = cs.slice(-1);
      const rank = cs.slice(0, cs.length-1);
      const sg = 1 + suitGroup(suit);
      const rv = rankOrder[rank] ?? 0;
      return { a: sg, b: 0, c: (100 - rv) }; // high ranks first
    }

    return hand.slice().sort((x,y)=>{
      const a = key(x), b = key(y);
      if (a.a !== b.a) return a.a - b.a;
      if (a.b !== b.b) return a.b - b.b;
      return a.c - b.c;
    });
  }

  // ---------- rendering ----------
  function renderTrumpAce(){
    if (!trumpAceSlotEl) return;
    trumpAceSlotEl.innerHTML = "";
    if (!trumpSuit) { trumpAceSlotEl.textContent = "(none)"; return; }
    trumpAceSlotEl.appendChild(makeCardFace("A" + trumpSuit, true));
  }

  function highlightTrumpButton(){
    if (!trumpPanelEl) return;
    const btns = trumpPanelEl.querySelectorAll("button[data-trump]");
    btns.forEach(b => {
      const s = b.getAttribute("data-trump");
      b.classList.toggle("selected", !!trumpSuit && s === trumpSuit);
    });
  }

  function render(){
    setText(trumpLabelEl, trumpSuit ? `${trumpSuit} (${suitName(trumpSuit)})` : "(not picked)");
    setText(trumpOpenLabelEl, trumpOpen ? "Yes" : "No");

    setText(ai2QuotaEl, String(players[0].quota));
    setText(ai3QuotaEl, String(players[1].quota));
    setText(youQuotaEl, String(players[2].quota));

    setText(ai2TricksEl, String(players[0].tricks));
    setText(ai3TricksEl, String(players[1].tricks));
    setText(youTricksEl, String(players[2].tricks));

    setText(trickNumEl, String(trickNumber));
    setText(trickMaxEl, String(TOTAL_TRICKS));

    if (ai2HandEl) ai2HandEl.textContent = players[0].hand.map(()=> "🂠").join(" ");
    if (ai3HandEl) ai3HandEl.textContent = players[1].hand.map(()=> "🂠").join(" ");

    const whoTurn = (phase === "PLAY")
      ? (turnIndex === 2 ? "YOUR TURN" : `${players[turnIndex].id} TURN`)
      : "—";
    const leadTxt = leadSuit ? `${leadSuit} (${suitName(leadSuit)})` : "(none)";
    setText(turnBannerEl, `Phase: ${phase} • ${whoTurn} • Lead suit: ${leadTxt} • Trump: ${trumpSuit || "(none)"} • Dealer: ${dealerIndex===null?"(none)":players[dealerIndex].id} • ${quotaModeLabel()}`);
    updateQuotaModeUI();

    // YOUR HAND
    handEl.innerHTML = "";
    const displayHand = sortHandForDisplay(players[2].hand);

    let legal = [];
    if (canPlayTurn(2)) legal = legalCardsFor(2);

    for (const card of displayHand) {
      const realIdx = players[2].hand.indexOf(card); // ok for demo (unique strings most of the time)
      const playable = canPlayTurn(2);
      const disabled = !playable || !legal.includes(realIdx);

      const face = makeCardFace(card, disabled);

      face.addEventListener("pointerdown", (e) => {
        e.preventDefault();
        if (disabled) return;
        if (!session.canAct() || !canPlayTurn(2) || !handEl.contains(face) || players[2].hand[realIdx] !== card) return;

        const legalNow = legalCardsFor(2);
        if (!legalNow.includes(realIdx)) { msg(illegalReason(2, card)); return; }

        if (playCard(2, realIdx)) { engineKick(); session.checkpoint(); }
      }, { passive:false });

      handEl.appendChild(face);
    }

    // TRICK
    trickEl.innerHTML = "";
    if (!trick.length) {
      trickEl.textContent = "(empty)";
    } else {
      for (const t of trick) {
        const wrap = document.createElement("div");
        wrap.className = "trickSeat";

        const label = document.createElement("div");
        label.className = "trickLabel";
        label.textContent = players[t.playerIndex].id;

        const face = makeCardFace(t.cardStr, true, "trickCard");
        face.style.cursor = "default";

        wrap.appendChild(label);
        wrap.appendChild(face);
        trickEl.appendChild(wrap);
      }
    }

    renderTrumpAce();
    highlightTrumpButton();

    if (phase === "PLUCK") renderPluckStatus();
    if (phase === "TRUMP_PICK") renderTrumpStatus();
  }

  // ---------- initial pick ----------
  function drawDealerCards() {
    // One shuffled deck, without replacement. Preserve the existing
    // non-joker dealer-pick convention and lowest-rank tiebreak rule.
    const deck = shuffle(makeDeck51()).filter(c => !isJoker(c));
    return { ai2: deck.pop(), ai3: deck.pop(), you: deck.pop() };
  }

  function pickRankValue(cardStr){
    if (cardStr === CARD_BIG_JOKER) return 100;
    if (cardStr === CARD_LITTLE_JOKER) return 99;
    const p = parseCard(cardStr);
    if (p.rank === "2") return 2;
    return p.value;
  }

  function clearPickUI(){
    initialPick = null;
    if (pickAI2El) pickAI2El.textContent = "(none)";
    if (pickAI3El) pickAI3El.textContent = "(none)";
    if (pickYOUEl) pickYOUEl.textContent = "(none)";
    setText(pickStatusEl, "Click “Pick”.");
    if (pickOkBtn) pickOkBtn.disabled = true;
    if (pickReBtn) pickReBtn.disabled = true;
    if (pickBtn) pickBtn.disabled = false;
    dealerIndex = null;
    updateDealerLabels();
  }

  // The original dealer draw is presentation metadata, separate from the
  // current rotating dealer and from the 51 cards in each dealt hand.
  function renderInitialPick(picks, missing = "(none)") {
    for (const [slot, key] of [[pickAI2El, "ai2"], [pickAI3El, "ai3"], [pickYOUEl, "you"]]) {
      if (!slot) continue;
      slot.textContent = picks ? "" : missing;
      if (picks) slot.appendChild(makeCardFace(picks[key], true));
    }
  }

  function recoverInitialPick(picks) {
    if (!picks || typeof picks !== "object") return null;
    const cards = [picks.ai2, picks.ai3, picks.you];
    const deck = makeDeck51();
    if (new Set(cards).size !== 3 || !cards.every(c => deck.includes(c) && !isJoker(c))) return null;
    const values = cards.map(pickRankValue);
    if (values.filter(v => v === Math.min(...values)).length !== 1) return null;
    return { ai2: cards[0], ai3: cards[1], you: cards[2] };
  }

  function renderStartedPick() {
    renderInitialPick(initialPick, "(unavailable)");
    if (!initialPick) {
      setText(pickStatusEl, "Game started. Original pick cards unavailable for this saved game.");
      return;
    }
    const values = [initialPick.ai2, initialPick.ai3, initialPick.you].map(pickRankValue);
    const originalDealer = values.indexOf(Math.min(...values));
    setText(pickStatusEl, `Initial dealer: ${players[originalDealer].id}. Game started.`);
  }

  function doPick(){
    const picks = drawDealerCards();
    initialPick = null;
    renderInitialPick(picks);

    const vals = [
      { pi:0, v: pickRankValue(picks.ai2) },
      { pi:1, v: pickRankValue(picks.ai3) },
      { pi:2, v: pickRankValue(picks.you) }
    ].sort((a,b)=>a.v-b.v);

    const lowestV = vals[0].v;
    const tied = vals.filter(x => x.v === lowestV);

    if (tied.length > 1) {
      setText(pickStatusEl, "Tie for lowest. Click Re-Pick.");
      if (pickOkBtn) pickOkBtn.disabled = true;
      if (pickReBtn) pickReBtn.disabled = false;
      dealerIndex = null;
      updateDealerLabels();
      return;
    }

    dealerIndex = vals[0].pi;
    initialPick = picks;
    updateDealerLabels();
    setText(pickStatusEl, `Dealer will be ${players[dealerIndex].id}. Click OK.`);
    if (pickOkBtn) pickOkBtn.disabled = false;
    if (pickReBtn) pickReBtn.disabled = true;
  }

  // ---------- deal / hand setup ----------
  function resetHandState(){
    trick = [];
    leadSuit = null;
    trickNumber = 0;

    trumpSuit = null;
    trumpOpen = false;

    turnIndex = 0;

    players.forEach(p => { p.hand = []; p.tricks = 0; p.plucksEarned = 0; p.plucksSuffered = 0; });
    pluckQueue = [];
    activePluck = null;
    pluckSuitUsedByPair = new Map();
  }

  function dealHand(){
    resetHandState();
    applyQuotasForDealer();

    const deck = shuffle(makeDeck51());
    for (let i=0; i<TOTAL_TRICKS; i++){
      players[0].hand.push(deck.pop());
      players[1].hand.push(deck.pop());
      players[2].hand.push(deck.pop());
    }
  }

  // ---------- plucks (hand 2 onward) ----------
  function computePlucksEarnedSuffered(){
    for (const p of players) {
      p.plucksEarned = Math.max(0, p.tricks - p.quota);
      p.plucksSuffered = Math.max(0, p.quota - p.tricks);
    }
  }

  function pluckerOrder(){
    const tie = [dealerIndex, leftOf(dealerIndex), rightOf(dealerIndex)];
    return [0,1,2].slice().sort((a,b)=>{
      const da = players[a].plucksEarned, db = players[b].plucksEarned;
      if (db !== da) return db - da;
      return tie.indexOf(a) - tie.indexOf(b);
    }).filter(i => players[i].plucksEarned > 0);
  }

  function victimOrder(){
    const tie = [dealerIndex, leftOf(dealerIndex), rightOf(dealerIndex)];
    return [0,1,2].slice().sort((a,b)=>{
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

  function pairKey(a,b){ return `${a}-${b}`; }

  function lowestOfSuitNonJoker(pi, suit){
    const cards = players[pi].hand.filter(c => !isJoker(c) && c.slice(-1) === suit);
    if (!cards.length) return null;
    cards.sort((a,b)=> (RANK_VALUE[a.slice(0,-1)]||99) - (RANK_VALUE[b.slice(0,-1)]||99));
    return cards[0];
  }

  function highestOfSuitNonJoker(pi, suit){
    const cards = players[pi].hand.filter(c => !isJoker(c) && c.slice(-1) === suit);
    if (!cards.length) return null;
    cards.sort((a,b)=> (RANK_VALUE[b.slice(0,-1)]||0) - (RANK_VALUE[a.slice(0,-1)]||0));
    return cards[0];
  }

  function removeFromHand(pi, cardStr){
    const idx = players[pi].hand.indexOf(cardStr);
    if (idx >= 0) players[pi].hand.splice(idx, 1);
  }

  function usedSuitSet(pluckerI, pluckeeI){
    const k = pairKey(pluckerI, pluckeeI);
    if (!pluckSuitUsedByPair.has(k)) pluckSuitUsedByPair.set(k, new Set());
    return pluckSuitUsedByPair.get(k);
  }

  function availablePluckSuits(pluckerI, pluckeeI){
    const used = usedSuitSet(pluckerI, pluckeeI);
    const suits = [];
    for (const s of SUITS){
      if (used.has(s)) continue;
      if (!lowestOfSuitNonJoker(pluckerI, s)) continue;
      suits.push(s);
    }
    return suits;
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

  function renderPluckStatus(){
    if (!pluckStatusEl || !pluckChoicesEl || !pluckNextBtn) return;
    pluckChoicesEl.innerHTML = "";

    if (!pluckQueue.length){
      pluckStatusEl.textContent = "No plucks to process.";
      pluckNextBtn.disabled = true;
      return;
    }

    if (!activePluck) activePluck = pluckQueue[0];

    const pluckerI = activePluck.pluckerIndex;
    const pluckeeI = activePluck.pluckeeIndex;
    const suits = availablePluckSuits(pluckerI, pluckeeI);
    const entry = activePluck;

    if (pluckerI === 2){
      pluckNextBtn.disabled = true;
      pluckStatusEl.textContent = `You are plucking ${players[pluckeeI].id}. Choose a suit. Failed suit = LOST.`;

      if (!suits.length){
        const b = document.createElement("button");
        b.className = "btn";
        b.textContent = "No suit available (Skip)";
        b.onclick = () => {
          if (!session.canAct() || phase !== "PLUCK" || activePluck !== entry ||
              pluckQueue[0] !== entry || !pluckChoicesEl.contains(b)) return;
          session.record("pluck", { from: pluckerI, to: pluckeeI, suit: null, result: { ok: false, reason: "No unused suit available." } });
          msg("No unused suit available. Pluck lost.");
          pluckQueue.shift();
          activePluck = null;
          if (!pluckQueue.length) toTrumpPick();
          render();
          session.checkpoint();
        };
        pluckChoicesEl.appendChild(b);
        return;
      }

      for (const s of suits){
        const give = lowestOfSuitNonJoker(pluckerI, s);
        const b = document.createElement("button");
        b.className = "btn";
        b.textContent = `${suitName(s)} • Give: ${give}`;
        b.onclick = () => {
          if (!session.canAct() || phase !== "PLUCK" || activePluck !== entry ||
              pluckQueue[0] !== entry || !pluckChoicesEl.contains(b) ||
              !availablePluckSuits(pluckerI, pluckeeI).includes(s)) return;
          const res = attemptPluck(pluckerI, pluckeeI, s);
          session.record("pluck", { from: pluckerI, to: pluckeeI, suit: s, result: res });
          msg(res.ok
            ? `Plucked ${suitName(s)}: gave ${res.giveLow}, received ${res.takeHigh}.`
            : `FAILED ${suitName(s)} (${res.reason})`);

          pluckQueue.shift();
          activePluck = null;
          if (!pluckQueue.length) toTrumpPick();
          render();
          session.checkpoint();
        };
        pluckChoicesEl.appendChild(b);
      }
      return;
    }

    pluckNextBtn.disabled = false;
    pluckStatusEl.textContent = `${players[pluckerI].id} is plucking ${players[pluckeeI].id}. Click “Run Next Pluck”.`;
  }

  function runOnePluck(){
    if (!session.canAct() || phase !== "PLUCK") return;
    if (!pluckQueue.length) return;
    if (!activePluck) activePluck = pluckQueue[0];

    const pluckerI = activePluck.pluckerIndex;
    const pluckeeI = activePluck.pluckeeIndex;
    const suits = availablePluckSuits(pluckerI, pluckeeI);

    if (pluckerI === 2){ render(); return; }
    // Practice AI plucking is user-triggered; pre-click waiting is not AI time.
    session.record("decision", { kind: "pluck", seat: pluckerI });

    if (!suits.length){
      session.record("pluck", { from: pluckerI, to: pluckeeI, suit: null, result: { ok: false, reason: "No unused suit available." } });
      msg(`${players[pluckerI].id} had no unused suit. Pluck lost.`);
      pluckQueue.shift();
      activePluck = null;
      if (!pluckQueue.length) toTrumpPick();
      render();
      return;
    }

    // AI picks suit: cheapest give card
    let bestSuit = suits[0], bestVal = 999;
    for (const s of suits){
      const give = lowestOfSuitNonJoker(pluckerI, s);
      const v = give ? (RANK_VALUE[give.slice(0,-1)]||99) : 99;
      if (v < bestVal){ bestVal = v; bestSuit = s; }
    }

    const res = attemptPluck(pluckerI, pluckeeI, bestSuit);
    session.record("pluck", { from: pluckerI, to: pluckeeI, suit: bestSuit, result: res });
    // As in Arena, AI-versus-AI exchange cards remain private.
    if (pluckeeI === 2) {
      msg(res.ok
        ? `${players[pluckerI].id} plucked you: gave ${res.takeHigh}, received ${res.giveLow}.`
        : `${players[pluckerI].id} failed to pluck you. Pluck lost.`);
    } else {
      msg(`${players[pluckerI].id} ${res.ok ? "plucked" : "failed to pluck"} ${players[pluckeeI].id}.`);
    }

    pluckQueue.shift();
    activePluck = null;
    if (!pluckQueue.length) toTrumpPick();
    render();
  }

  // ---------- trump pick ----------
  function chooseTrumpFromOwnHand(pi){
    const suitScore = { S:0, H:0, D:0, C:0 };
    for (const c of players[pi].hand){
      if (isJoker(c)){ SUITS.forEach(s=>suitScore[s]+=6); continue; }
      const suit = c.slice(-1);
      const rank = c.slice(0,-1);
      const v = RANK_VALUE[rank] || 0;
      suitScore[suit] += 2;
      if (v >= 11) suitScore[suit] += (v-10)*2;
      else suitScore[suit] += Math.max(0, v-6)*0.5;
    }
    let best = "H", bestS = -999;
    for (const s of SUITS){
      if (suitScore[s] > bestS){ bestS = suitScore[s]; best = s; }
    }
    return best;
  }

  function setTrump(suit){
    trumpSuit = suit;
    session.record("trump", { trump: suit, seat: dealerIndex });
    trumpOpen = (trumpSuit === "C"); // your rule
    renderTrumpAce();
    highlightTrumpButton();
  }

  function renderTrumpStatus(){
    if (!trumpStatusEl) return;
    if (trumpSuit){
      trumpStatusEl.textContent = `Trump set: ${suitName(trumpSuit)}.`;
      return;
    }
    trumpStatusEl.textContent = `Dealer (${players[dealerIndex].id}) selects trump.`;
  }

  function wireTrumpButtons(){
    if (!trumpPanelEl) return;
    const btns = trumpPanelEl.querySelectorAll("button[data-trump]");
    btns.forEach(b => {
      b.onclick = () => {
        if (!session.canAct() || phase !== "TRUMP_PICK") return;
        if (trumpSuit) return;
        if (dealerIndex !== 2) return; // only YOU click if YOU are dealer
        const suit = b.getAttribute("data-trump");
        if (!SUITS.includes(suit)) return;

        setTrump(suit);
        msg(`You selected trump: ${suitName(suit)}.`);
        toPlay();
        render();
        engineKick();
        session.checkpoint();
      };
    });
  }

  // ---------- play rules ----------
  function hasNonTrump(pi){
    return players[pi].hand.some(c => !isTrumpCard(c, trumpSuit));
  }

  function illegalReason(pi, cardStr){
    if (trickNumber === 1 && trick.length === 0 && players[pi].hand.includes(CARD_OPEN_LEAD)){
      if (cardStr !== CARD_OPEN_LEAD) return "First lead must be 2C.";
    }
    if (trick.length === 0 && !trumpOpen && trumpSuit){
      if (isTrumpCard(cardStr, trumpSuit) && hasNonTrump(pi)) return "Trump is not open. Lead non-trump.";
    }
    if (trick.length > 0){
      const must = leadSuit;
      const hasSuit = players[pi].hand.some(c => cardSuitForFollow(c, trumpSuit) === must);
      if (hasSuit && cardSuitForFollow(cardStr, trumpSuit) !== must) return `You must follow suit: ${must}.`;
    }
    return "That play is not allowed.";
  }

  function legalCardsFor(pi){
    const hand = players[pi].hand;

    if (trickNumber === 1 && trick.length === 0 && hand.includes(CARD_OPEN_LEAD)){
      return hand.map((c,i)=>({c,i})).filter(x=>x.c===CARD_OPEN_LEAD).map(x=>x.i);
    }
    if (trick.length === 0 && !trumpOpen && trumpSuit){
      const nonTrumpIdx = hand.map((c,i)=>({c,i})).filter(x=>!isTrumpCard(x.c,trumpSuit)).map(x=>x.i);
      if (nonTrumpIdx.length) return nonTrumpIdx;
      return hand.map((_,i)=>i);
    }
    if (trick.length > 0){
      const suited = hand.map((c,i)=>({c,i})).filter(x=>cardSuitForFollow(x.c,trumpSuit)===leadSuit).map(x=>x.i);
      return suited.length ? suited : hand.map((_,i)=>i);
    }
    return hand.map((_,i)=>i);
  }

  function setLeadSuitFromFirst(cardStr){
    leadSuit = cardSuitForFollow(cardStr, trumpSuit);
  }

  function updateTrumpOpen(cardStr){
    if (!trumpOpen && isTrumpCard(cardStr, trumpSuit)) trumpOpen = true;
  }

  function cardPower(cardStr){
    if (cardStr === CARD_BIG_JOKER) return 1000000;
    if (cardStr === CARD_LITTLE_JOKER) return 900000;
    const c = parseCard(cardStr);
    if (isTrumpCard(cardStr, trumpSuit)) return 10000 + c.value;
    return c.value;
  }

  function evaluateTrickWinner(){
    const anyTrump = trick.some(t => isTrumpCard(t.cardStr, trumpSuit));
    if (anyTrump){
      let bestPi = trick[0].playerIndex;
      let bestP = -1;
      for (const t of trick){
        if (!isTrumpCard(t.cardStr, trumpSuit)) continue;
        const p = cardPower(t.cardStr);
        if (p > bestP){ bestP = p; bestPi = t.playerIndex; }
      }
      return bestPi;
    }
    let bestPi = trick[0].playerIndex;
    let bestV = -1;
    for (const t of trick){
      if (cardSuitForFollow(t.cardStr, trumpSuit) !== leadSuit) continue;
      const v = parseCard(t.cardStr).value;
      if (v > bestV){ bestV = v; bestPi = t.playerIndex; }
    }
    return bestPi;
  }

  // Prevent a stale player/AI action from changing a paused, completed,
  // or already resolving trick. The existing legal-card rules are unchanged.
  function canPlayTurn(pi) {
    return !session.paused && phase === "PLAY" && !session.has("advance") &&
      !session.has("next") && turnIndex === pi && trick.length < 3 &&
      !trick.some(t => t.playerIndex === pi);
  }

  function playCard(pi, handIdx){
    if (!session.canAct() || !canPlayTurn(pi) || !Number.isInteger(handIdx) ||
        !legalCardsFor(pi).includes(handIdx)) return false;
    const legalCount = legalCardsFor(pi).length;
    const cardStr = players[pi].hand.splice(handIdx, 1)[0];
    if (!cardStr) return false;

    if (trick.length === 0) setLeadSuitFromFirst(cardStr);
    session.record("cardAccepted", { seat: pi, card: cardStr, legalCount });
    trick.push({ playerIndex: pi, cardStr });
    updateTrumpOpen(cardStr);

    turnIndex = (turnIndex + 1) % 3;
    render();
    return true;
  }

  // AI: tries to win if needs tricks, else dump low
  function aiChooseIndex(pi){
    const legal = legalCardsFor(pi);
    const hand = players[pi].hand;
    const need = players[pi].quota - players[pi].tricks;

    if (trick.length === 0){
      let best = legal[0], bestScore = -999999;
      for (const idx of legal){
        const c = hand[idx];
        const p = cardPower(c);
        const score = (need > 0) ? p : -p;
        if (score > bestScore){ bestScore = score; best = idx; }
      }
      return best;
    }

    // try to win if need
    let winBest = null, winBestP = -1;
    for (const idx of legal){
      const c = hand[idx];
      const temp = trick.concat([{ playerIndex: pi, cardStr: c }]);
      const anyTrump = temp.some(t=>isTrumpCard(t.cardStr,trumpSuit));

      let wouldWin = false;
      if (anyTrump){
        let bestPi = temp[0].playerIndex, bestP=-1;
        for (const t of temp){
          if (!isTrumpCard(t.cardStr,trumpSuit)) continue;
          const pow = cardPower(t.cardStr);
          if (pow>bestP){ bestP=pow; bestPi=t.playerIndex; }
        }
        wouldWin = (bestPi===pi);
      } else {
        let bestPi = temp[0].playerIndex, bestV=-1;
        for (const t of temp){
          if (cardSuitForFollow(t.cardStr,trumpSuit)!==leadSuit) continue;
          const v = parseCard(t.cardStr).value;
          if (v>bestV){ bestV=v; bestPi=t.playerIndex; }
        }
        wouldWin = (bestPi===pi);
      }

      if (wouldWin){
        const pow = cardPower(c);
        if (pow > winBestP){ winBestP = pow; winBest = idx; }
      }
    }

    if (need > 0 && winBest !== null) return winBest;

    // dump lowest power legal
    let low = legal[0], lowP = 99999999;
    for (const idx of legal){
      const p = cardPower(hand[idx]);
      if (p < lowP){ lowP = p; low = idx; }
    }
    return low;
  }

  // ---------- engine ----------
  function toDeal(){
    session.clear();
    engineBusy = false;
    setPhase("DEAL");
    handNumber += 1;
    msg("Dealing...");
    dealHand();
    session.record("hand", { number: handNumber, dealer: dealerIndex, players, tiebreak: false });

    // From hand 2 onward, apply pending plucks
    if (firstHandDone && pendingPlucks && pendingPlucks.length){
      pluckQueue = pendingPlucks.slice();
      pendingPlucks = null;
      activePluck = null;
      session.schedule("phase", 60, { expectedPhase: "DEAL", nextPhase: "PLUCK" });
    } else {
      pendingPlucks = null;
      session.schedule("phase", 60, { expectedPhase: "DEAL", nextPhase: "TRUMP_PICK" });
    }

    render();
  }

  function toPluck(){
    setPhase("PLUCK");
    msg("Pluck phase.");
    render();
  }

  function toTrumpPick(){
    setPhase("TRUMP_PICK");
    const caller = dealerIndex;

    if (caller !== 2){
      session.record("decision", { kind: "trump", seat: caller });
      const suit = chooseTrumpFromOwnHand(caller);
      setTrump(suit);
      msg(`${players[caller].id} selected trump: ${suitName(suit)}.`);
      session.schedule("phase", 120, { expectedPhase: "TRUMP_PICK", nextPhase: "PLAY" });
    } else {
      msg("You are dealer. Pick trump.");
    }
    render();
  }

  function toPlay(){
    setPhase("PLAY");
    trick = [];
    leadSuit = null;
    trickNumber = 1;

    // Trick 1 leader is whoever has 2C
    let whoHas2C = 0;
    for (let pi=0; pi<3; pi++){
      if (players[pi].hand.includes(CARD_OPEN_LEAD)){ whoHas2C = pi; break; }
    }
    turnIndex = whoHas2C;
    session.record("play", { trump: trumpSuit, leader: turnIndex, players });

    msg("Play begins.");
    render();
  }

  function endOfHand(){
    computePlucksEarnedSuffered();
    session.record("handComplete", { number: handNumber, dealer: dealerIndex, trump: trumpSuit, players });
    pendingPlucks = buildPluckQueue();
    firstHandDone = true;

    rotateDealerLeft();
    msg("Hand complete. Dealing next hand...");
    render();

    session.schedule("next", 650);
  }

  function resolveTrick(){
    if (phase !== "PLAY" || trick.length !== 3 || session.has("advance") ||
        new Set(trick.map(t => t.playerIndex)).size !== 3) return;
    const winner = evaluateTrickWinner();
    players[winner].tricks += 1;
    session.record("trick", { number: trickNumber, cards: trick, winner, lead: leadSuit, trump: trumpSuit, open: trumpOpen });

    msg(`${players[winner].id} wins the trick.`);
    render();

    session.schedule("advance", BETWEEN_TRICKS, winner);
  }

  function engineStep(){
    if (!session.canAct() || phase !== "PLAY" || engineBusy ||
        session.has("advance") || session.has("next")) return;
    engineBusy = true;

    try {
      if (trick.length === 3){
        session.schedule("resolve", RESOLVE_DELAY);
        return;
      }
      if (turnIndex !== 2){
        session.schedule("ai", AI_DELAY, turnIndex);
        return;
      }
      engineBusy = false;
    } catch (e){
      engineBusy = false;
      err("Engine crashed: " + (e?.message || e));
    }
  }

  function engineKick(){
    if (!session.canAct() || phase !== "PLAY" || engineBusy ||
        session.has("kick") || session.has("advance") || session.has("next")) return;
    session.schedule("kick", 0);
  }

  function runSessionAction(name, data) {
    switch (name) {
      case "phase":
        if (phase !== data.expectedPhase) return;
        if (data.nextPhase === "PLUCK") toPluck();
        else if (data.nextPhase === "TRUMP_PICK") toTrumpPick();
        else if (data.nextPhase === "PLAY") { toPlay(); engineKick(); }
        render();
        break;
      case "next":
        if (phase !== "PLAY") return;
        toDeal();
        engineKick();
        break;
      case "advance":
        if (phase !== "PLAY") return;
        trick = [];
        leadSuit = null;
        turnIndex = data;
        trickNumber += 1;
        if (players.every(p => p.hand.length === 0)){ endOfHand(); return; }
        render();
        engineKick();
        break;
      case "resolve":
        if (phase === "PLAY") resolveTrick();
        engineBusy = false;
        break;
      case "ai":
        if (phase !== "PLAY" || !canPlayTurn(data)){ engineBusy = false; return; }
        const idx = aiChooseIndex(data);
        const played = playCard(data, idx);
        engineBusy = false;
        if (played) engineKick();
        break;
      case "kick":
        engineStep();
        break;
    }
  }

  // ---------- events ----------
  function resetToPick() {
    session.clear();
    engineBusy = false;
    handNumber = 0;
    trick = [];
    leadSuit = null;
    trickNumber = 0;
    turnIndex = 0;
    trumpOpen = false;
    pluckSuitUsedByPair = new Map();
    firstHandDone = false;
    pendingPlucks = null;
    pluckQueue = [];
    activePluck = null;

    trumpSuit = null;
    trumpOpen = false;

    players.forEach(p => { p.hand=[]; p.tricks=0; p.plucksEarned=0; p.plucksSuffered=0; });

    dealerIndex = null;
    updateDealerLabels();
    clearPickUI();

    setPhase("PICK_DEALER");
    msg("Reset. Pick dealer to begin.");
    render();
  }

  on(resetBtn, "click", () => session.requestNew());
  on(pluckNextBtn, "click", () => session.act(runOnePluck));

  if (pickBtn) pickBtn.onclick = () => { if (!session.canAct() || phase !== "PICK_DEALER") return; doPick(); render(); };
  if (pickReBtn) pickReBtn.onclick = () => { if (!session.canAct() || phase !== "PICK_DEALER") return; doPick(); render(); };

  if (pickOkBtn) {
    pickOkBtn.onclick = () => {
      if (phase !== "PICK_DEALER") return;
      if (dealerIndex === null){
        setText(pickStatusEl, "No dealer set. Pick again.");
        return;
      }
      if (!session.start({ mode: quotaMode, dealer: dealerIndex, pick: initialPick })) return;
      applyQuotasForDealer();
      updateDealerLabels();

      pickOkBtn.disabled = true;
      pickReBtn.disabled = true;
      pickBtn.disabled = true;
      renderStartedPick();

      msg(`Dealer set to ${players[dealerIndex].id}. Starting hand 1 (no pluck).`);
      render();

      toDeal();
      engineKick();
      session.checkpoint();
    };
  }

  // ---------- Task 7: serializable game/session adapter ----------
  function captureSessionState() {
    return {
      handNumber, quotaMode, dealerIndex, phase, firstHandDone, trumpSuit, trumpOpen,
      initialPick: initialPick ? { ...initialPick } : null,
      trickNumber, turnIndex, leadSuit, trick, players: players.map(p => ({ ...p, hand: p.hand.slice() })),
      pendingPlucks, pluckQueue, activePluck: activePluck !== null,
      usedSuits: Array.from(pluckSuitUsedByPair, ([key, suits]) => [key, [...suits]]),
      message: $("msg")?.textContent || "",
    };
  }

  function restoreSessionState(s) {
    handNumber = s.handNumber;
    quotaMode = s.quotaMode;
    dealerIndex = s.dealerIndex;
    // Older Task 7 saves lack this optional display field. Never invent cards
    // or invalidate an otherwise recoverable game just for missing metadata.
    initialPick = recoverInitialPick(s.initialPick);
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
    renderStartedPick();
    setPhase(s.phase);
    updateDealerLabels();
    msg(s.message);
    render();
  }

  const session = window.PluckGameSession.create({
    kind: "practice",
    jobNames: ["phase", "next", "advance", "resolve", "ai", "kick"],
    capture: captureSessionState,
    decision: () => {
      if (phase === "TRUMP_PICK" && !trumpSuit) return { kind: "trump", seat: dealerIndex };
      if (phase === "PLUCK" && pluckQueue.length && pluckQueue[0].pluckerIndex === 2)
        return { kind: "pluck", seat: pluckQueue[0].pluckerIndex };
      if (phase === "PLAY" && canPlayTurn(turnIndex)) return { kind: "card", seat: turnIndex };
      return null;
    },
    validate: (state, jobs) => window.PluckGameSession.validate(state, jobs, makeDeck51(), QUOTA_MODES, false),
    restore: restoreSessionState,
    run: runSessionAction,
    render: render,
    reset: resetToPick,
    summary: () => `${quotaModeLabel()} • Hand ${handNumber} • Trick ${Math.min(trickNumber, TOTAL_TRICKS)}/${TOTAL_TRICKS}`
  });

  wireTrumpButtons();

  // Relocate the same controls, not copies, across the existing layout
  // breakpoint. The sticky header keeps Pause reachable during scrolling.
  function wirePracticeSessionDock() {
    const controls = $("practiceSessionControls");
    const home = $("practiceSessionHome");
    const dock = $("practiceSessionDock");
    if (!controls || !home || !dock || !window.matchMedia) return;
    const narrow = window.matchMedia("(max-width: 980px)");
    const place = () => {
      const target = narrow.matches ? dock : home;
      if (controls.parentElement !== target) target.appendChild(controls);
      dock.hidden = !narrow.matches;
    };
    place();
    narrow.addEventListener("change", place);
  }

  // ---------- boot ----------
  wirePracticeSessionDock();
  createQuotaModeControls();
  clearPickUI();
  setPhase("PICK_DEALER");
  msg("Pick dealer to begin.");
  render();
  session.boot();

})();
