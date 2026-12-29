# Lines: 0 -> 208.
# FILE: certification/task21/verify.py | 2026-12-29 ET | New independent oracle; no production changes.
"""Task 17 read-only rules oracle for existing complete browser journals.
No game or database writes. Inputs retained from Task 15/16 browser regression.
"""
from collections import Counter, defaultdict
import itertools, json, sys
from pathlib import Path

SEATS=("AI2","AI3","YOU")
SUITS="SHDC"
RANKS=("2","3","4","5","6","7","8","9","10","J","Q","K","A")
DECK={r+s for r in RANKS[1:] for s in SUITS}|{"2C","BJ","LJ"}
rank=lambda c: 15 if c=="LJ" else 16 if c=="BJ" else RANKS.index(c[:-1])+2
def suit(c,trump): return trump if c in ("BJ","LJ") else c[-1]
def clockwise(start): return SEATS[SEATS.index(start):]+SEATS[:SEATS.index(start)]
def quota_map(dealer,mode): return dict(zip(clockwise(dealer),(7,6,4) if mode=="CLASSIC" else (9,5,3)))
def queue(previous):
    order=clockwise(previous["Dealer"])
    e={p["SeatID"]:p["PlucksEarned"] for p in previous["Players"]}
    a={p["SeatID"]:p["PlucksAgainst"] for p in previous["Players"]}
    result=[]
    for p in sorted(order,key=lambda q:-e[q]):
        for v in sorted(order,key=lambda q:-a[q]):
            n=min(e[p],a[v]);result.extend([(p,v)]*n);e[p]-=n;a[v]-=n
    return result

def verify(j):
    coverage=Counter()
    earned=Counter(); against=Counter(); trick_totals=Counter()
    dealer=j["InitialDealer"]
    picks=j["InitialPick"]
    assert picks and len(set(picks.values()))==3
    best=min(picks,key=lambda k:rank(picks[k]))
    assert best.upper()==dealer and len([c for c in picks.values() if rank(c)==rank(picks[best])])==1
    prior=None
    for n,h in enumerate(j["Hands"],1):
        assert h["Completed"] and h["HandNumber"]==n and h["Dealer"]==dealer
        assert len(h["InitialHands"])==3 and all(len(x)==17 for x in h["InitialHands"])
        assert set(itertools.chain.from_iterable(h["InitialHands"]))==DECK
        hands={s:list(cards) for s,cards in zip(SEATS,h["InitialHands"])}
        quotas=quota_map(dealer,j["GameMode"])
        assert h["Quotas"]==[quotas[s] for s in SEATS]
        assert h["IsTiebreakerHand"]==(j["GameType"]=="arena" and max(against.values(),default=0)>=j["GameThreshold"])
        expected=queue(prior) if prior else []
        assert [(x["Plucker"],x["Pluckee"]) for x in h["Plucks"]]==expected
        used=defaultdict(set)
        for k,x in enumerate(h["Plucks"],1):
            p,v,c=x["Plucker"],x["Pluckee"],x["RequestedSuit"]
            assert x["SourceHandNumber"]==n-1 and x["ExchangeNumber"]==k
            remaining={a[-1] for a in hands[p] if a not in ("BJ","LJ")}-used[p,v]
            if c is None:
                assert not remaining and x["Result"]=="no_legal_suit"
            else:
                assert c in remaining
                used[p,v].add(c)
                lows=[a for a in hands[p] if a not in ("BJ","LJ") and a[-1]==c]
                highs=[a for a in hands[v] if a not in ("BJ","LJ") and a[-1]==c]
                if not highs:
                    assert x["Result"]=="recipient_void" and x["CardSurrendered"] is None and x["CardReturned"] is None
                else:
                    low=min(lows,key=rank);high=max(highs,key=rank)
                    assert x["Result"]=="success" and (x["CardSurrendered"],x["CardReturned"])==(low,high)
                    hands[p].remove(low);hands[v].remove(high);hands[p].append(high);hands[v].append(low)
            coverage["exchange_"+x["Result"]]+=1
        assert [set(hands[s]) for s in SEATS]==[set(cards) for cards in h["PostPluckHands"]]
        assert all(len(x)==17 for x in hands.values()) and set(itertools.chain.from_iterable(hands.values()))==DECK
        trump=h["TrumpSuit"]; assert trump in SUITS
        leader=next(s for s in SEATS if "2C" in hands[s]);assert leader==h["OpeningLeader"]
        isopen=trump=="C"; winners=Counter()
        assert len(h["Tricks"])==17
        for no,t in enumerate(h["Tricks"],1):
            assert t["TrickNumber"]==no and t["LeadingPlayer"]==leader and t["TrumpOpenBefore"]==isopen and t["TrumpSuit"]==trump
            plays=t["Plays"]; assert len(plays)==3
            lead=suit(plays[0]["Card"],trump);assert lead==t["LeadSuit"]
            for idx,(p,s) in enumerate(zip(plays,clockwise(leader)),1):
                c=p["Card"];hand=hands[s];assert p["SeatID"]==s and p["PlayNumber"]==idx and c in hand
                if no==1 and idx==1:
                    legal=["2C"];coverage["opening_2C"]+=1
                elif idx==1:
                    legal=[a for a in hand if suit(a,trump)!=trump] or hand if not isopen else hand
                    if not isopen:coverage["closed_trump_lead"]+=1
                else:
                    legal=[a for a in hand if suit(a,trump)==lead] or hand
                    coverage["follow_suit" if all(suit(a,trump)==lead for a in legal) else "void_discard"]+=1
                assert c in legal and p["LegalCardCount"]==len(legal)
                if c in ("BJ","LJ"):coverage["joker_plays"]+=1
                # Track exact legal set before removal.
                hands[s].remove(c)
                isopen=isopen or suit(c,trump)==trump
                coverage["plays"]+=1
            candidates=[p for p in plays if suit(p["Card"],trump)==trump] or [p for p in plays if suit(p["Card"],trump)==lead]
            winner=max(candidates,key=lambda p:rank(p["Card"]))
            assert t["WinningPlayer"]==winner["SeatID"] and t["WinningCard"]==winner["Card"] and t["TrumpOpenAfter"]==isopen
            leader=winner["SeatID"];winners[leader]+=1
            coverage["tricks"]+=1
        assert all(len(x)==0 for x in hands.values()) and sum(winners.values())==17
        for p in h["Players"]:
            s=p["SeatID"];q=quotas[s];w=winners[s];diff=w-q
            assert p["Quota"]==q and p["TricksWon"]==w and p["TricksVsQuota"]==diff
            assert p["PlucksEarned"]==max(diff,0) and p["PlucksAgainst"]==max(-diff,0)
            earned[s]+=p["PlucksEarned"];against[s]+=p["PlucksAgainst"];trick_totals[s]+=w
            if j["GameType"]=="arena":
                assert (p["CumulativeEarned"],p["CumulativeAgainst"],p["CumulativeNetScore"])==(earned[s],against[s],earned[s]-against[s])
        assert sum(earned.values())==sum(against.values())
        if j["GameType"]=="arena":
            scores={s:earned[s]-against[s] for s in SEATS}
            leaders=[s for s in SEATS if scores[s]==max(scores.values())]
            stop=max(against.values())>=j["GameThreshold"] and len(leaders)==1
            assert not stop or n==len(j["Hands"])
            if n==len(j["Hands"]) and j["GameStatus"]=="completed":
                assert stop and j["WinningSeatID"]==leaders[0]
        prior=h;dealer=clockwise(dealer)[1];coverage["hands"]+=1
    assert j["TotalHands"]==coverage["hands"] and j["CompletedHandTricks"]==coverage["tricks"]
    for p in j["Players"]:
        s=p["SeatID"]
        assert p["TricksWon"]==trick_totals[s] and p["PlucksEarned"]==earned[s] and p["PlucksAgainst"]==against[s]
    return coverage


def check_timing(j,full=True):
 assert j['SchemaVersion']==2 and not j['RankEligible']
 if full:assert j['TimingCoverage']=='complete',j['TimingCoverage']
 prior=0;total=0
 for h in j['Hands']+([j['CurrentHand']] if j['CurrentHand'] else []):
  if h['Completed']:
   assert len(h['Tricks'])==17 and all(sum(p['SeatID']==seat for t in h['Tricks'] for p in t['Plays'])==17 for seat in ['YOU','AI2','AI3'])
  events=[(p['DecisionStartedActiveMs'],p['DecisionEndedActiveMs']) for p in h['Plucks']]
  if h['TrumpSuit']:events.append((h['TrumpDecisionStartedActiveMs'],h['TrumpDecisionEndedActiveMs']))
  for t in h['Tricks']:
   for p in t['Plays']:
    a,b,c=p['TurnStartedActiveMs'],p['CardPlayedActiveMs'],p['LegalCardCount']
    if full: assert a is not None and b is not None and c is not None,(h['HandNumber'],t['TrickNumber'],p)
    if c is not None:
     assert 1<=c<=18-t['TrickNumber']
     if t['TrickNumber']==1 and p['PlayNumber']==1:assert c==1
    if b is not None:assert b<=t['ActiveMs']
    events.append((a,b))
  for a,b in events:
   if a is None or b is None:assert not full;continue
   assert prior<=a<=b<=j['ActivePlayMs'],(h['HandNumber'],prior,a,b,j['ActivePlayMs'])
   prior=b;total+=b-a
 assert total<=j['ActivePlayMs']


def check_player_aggregates(j):
    from datetime import datetime
    hs=j["Hands"]; game_id=j["GameID"]
    assert j["CurrentHand"] is None and j["PriorCompletedHands"]==0 and j["StatisticsCoverage"]=="complete"
    assert j["TotalHands"]==len(hs) and j["TotalTricks"]==17*len(hs) and j["TiebreakerHands"]==sum(h["IsTiebreakerHand"] for h in hs)
    assert j["PauseCount"]==len(j["Pauses"]) and j["ActivePlaySeconds"]==j["ActivePlayMs"]/1000
    start=datetime.fromisoformat(j["StartDateTime"].replace("Z","+00:00"))
    end=datetime.fromisoformat(j["EndDateTime"].replace("Z","+00:00"))
    assert abs(j["ElapsedSeconds"]-max(j["ActivePlaySeconds"],(end-start).total_seconds()))<.001
    all_exchanges=[x for h in hs for x in h["Plucks"]]
    scores={seat:sum(h["Players"][i]["TricksWon"]-h["Players"][i]["Quota"] for h in hs) for i,seat in enumerate(SEATS)}
    against={seat:sum(max(0,h["Players"][i]["Quota"]-h["Players"][i]["TricksWon"]) for h in hs) for i,seat in enumerate(SEATS)}
    assert j["ThresholdReachedSeats"]==[seat for seat in SEATS if against[seat]>=j["GameThreshold"]]
    assert [p["SeatID"] for p in j["Players"]]==list(SEATS)
    for i,seat in enumerate(SEATS):
        p=j["Players"][i]
        facts=[h["Players"][i] for h in hs]
        for h,f in zip(hs,facts):
            assert f["GameID"]==game_id and f["HandNumber"]==h["HandNumber"] and f["SeatID"]==seat and f["PlayerID"] is None
            assert f["DealerPosition"]==("dealer","left","right")[(i-SEATS.index(h["Dealer"]))%3]
        diffs=[f["TricksWon"]-f["Quota"] for f in facts]
        earned=sum(max(0,d) for d in diffs)
        exchanges=[x for x in all_exchanges if x["Plucker"]==seat]
        expected={"GameID":game_id,"SeatID":seat,"PlayerID":None,"PlayerType":"human" if seat=="YOU" else "ai","PlayerPosition":i,
          "TotalQuota":sum(f["Quota"] for f in facts),"TricksWon":sum(f["TricksWon"] for f in facts),"TricksVsQuota":scores[seat],
          "QuotasMet":sum(d==0 for d in diffs),"QuotasExceeded":sum(d>0 for d in diffs),"QuotasMissed":sum(d<0 for d in diffs),
          "PlucksEarned":earned,"PlucksAgainst":against[seat],"PlucksAttempted":sum(x["RequestedSuit"] is not None for x in exchanges),
          "PlucksSuccessful":sum(x["Result"]=="success" for x in exchanges),"PlucksFailed":sum(x["RequestedSuit"] is not None and x["Result"]!="success" for x in exchanges),
          "PlucksNoLegalSuit":sum(x["Result"]=="no_legal_suit" for x in exchanges),"PlucksUnused":earned-len(exchanges),
          "NetScore":scores[seat],"DealerCount":sum(h["Dealer"]==seat for h in hs),"WinFlag":j["WinningSeatID"]==seat,
          "FinishPosition":1+sum(score>scores[seat] for score in scores.values())}
        assert p==expected,(game_id,seat,{k:(p.get(k),v) for k,v in expected.items() if p.get(k)!=v})

import os,tempfile,hashlib,time
root=Path(os.environ.get("PLUCK_CERT_OUTPUT", str(Path(tempfile.gettempdir())/"pluck-cert21")))
root.mkdir(parents=True,exist_ok=True)
mode_totals=defaultdict(Counter); seeds=defaultdict(set); ids=set(); game_digests=set(); samples={}; start=time.monotonic()
for f in sys.argv[1:]:
    for ln in Path(f).open():
        r=json.loads(ln);j=r['journal'];mode=j['GameMode']
        assert j['GameStatus']=='completed' and j['GameType']=='arena' and j['RankEligible'] is False
        assert r['seed'] not in seeds[mode] and j['GameID'] not in ids
        seeds[mode].add(r['seed']);ids.add(j['GameID'])
        digest=hashlib.sha256(json.dumps([j['InitialPick'],[h['InitialHands'] for h in j['Hands']]],sort_keys=True).encode()).hexdigest()
        assert digest not in game_digests,(mode,r['seed'],'duplicate deal sequence')
        game_digests.add(digest)
        try:
            cov=verify(j);check_timing(j);check_player_aggregates(j)
        except Exception as e:
            print('FAIL',f,mode,r['seed'],j['GameID'],flush=True);raise
        cov['matches']=1;cov['match_players']=len(j['Players']);cov['hand_players']=3*j['TotalHands'];cov['tiebreak_hands']=sum(h['IsTiebreakerHand'] for h in j['Hands']);cov['threshold_'+str(j['GameThreshold'])]=1;cov['difficulty_'+r['difficulty']]=1
        cov['total_active_ms']=j['ActivePlayMs']
        mode_totals[mode].update(cov)
        # Deterministic representative fixtures for SQL record reconciliation:
        key=(mode,j['GameThreshold'],r['difficulty'],bool(cov['tiebreak_hands']))
        if key not in samples:samples[key]=j
summary={'modes':{k:dict(v) for k,v in mode_totals.items()},'unique_ids':len(ids),'unique_deal_sequences':len(game_digests),'duration_seconds':round(time.monotonic()-start,2)}
if len(ids)==2000:
    assert all(mode_totals[m]['matches']==1000 for m in ['CLASSIC','HIGH_STAKES'])
    summary['pass']=True
    (root/'stress_summary.json').write_text(json.dumps(summary,indent=2))
    (root/'sql_samples.json').write_text(json.dumps(list(samples.values()),separators=(',',':')))
print(json.dumps(summary,indent=2))
