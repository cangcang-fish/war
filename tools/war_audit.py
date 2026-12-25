"""Siege-level numerical checks for settlement, seat pressure and repeated marches."""
from collections import Counter
import argparse
from balance_stats import cases, SIDES, mean, median, pretty, war
import json


def audit(rows):
    first = Counter()
    early = Counter()
    fallen = Counter()
    attacks = Counter()
    defenses = Counter()
    holdings = Counter()
    rival_attacks = Counter()
    repeats = Counter()
    pressures = Counter()
    outcomes = Counter()
    same_front = []
    early_pressure = []
    war_minutes = {c:[] for c in SIDES}
    fights = {c:[] for c in SIDES}
    players=rows[0].get('players',4) if rows else 4
    for q in rows:
        assert players==q.get('players',4) and 2<=players<=4
        n=q.get('n',len(q['map']))
        assert len(q['map'])==n and n>0 and all(-1<=owner<players for owner in q['map'])
        assert len(q['trace'])==q['fights']
        if q['result']=='unified':
            assert 0<=q['winner']<players and q['map'].count(q['winner'])==n
        else:
            assert q['winner']==-1
        if 'history' in q:
            h=q['history']
            assert len(h)==q['round']==len(q['supply_history'])
            assert [entry['lands'] for entry in h[:5]]==q['first_five_rounds']
            assert (q['first_v'][0] if q['first_v'] else -1)==q['five']
            if q['first_v']: assert 0<=q['first_v'][1]<n and 0<=q['first_v'][2]<players
            for i,entry in enumerate(h):
                assert entry['cycle']==i+1 and sum(entry['lands'])<=n
                for seat in range(players):
                    count=entry['lands'][seat]
                    assert 0<=entry['five'][seat]<=count and entry['threat'][seat]>=0
                    assert entry['net'][seat]==count-(h[i-3]['lands'][seat] if i>=3 else 1)
        assert q['result'] in ('round_limit','unified','battle_timeout')
        if q['winner']!=-1: assert len(q['dead'])==players-1
        last = {}
        interaction = [0]*players
        ticks = [0]*players
        start = {}
        by_pair = Counter()
        streak = [0]*players
        same = 0
        foe = [0]*players
        for row in q['trace']:
            turn,a,d,city,outcome,tick,left,right=row[:8]
            assert 0<=city<n and 0<=a<players and -1<=d<players and a!=d
            assert outcome in (0,1,2) and tick>=0
            if outcome==0: assert right==0 and left>0
            if outcome==1: assert left==0 and right>0
            if outcome==2: assert left==right==0
            race=q['seats'][a]
            interaction[a]+=1
            ticks[a]+=tick
            attacks[race]+=1
            outcomes['total']+=1
            if (a,city) in last and turn-last[a,city]<=4:
                repeats[race]+=1
                streak[a]+=1
                same=max(same,streak[a])
            else: streak[a]=0
            last[a,city]=turn
            if d<0:
                outcomes['neutral']+=1
                continue
            other=q['seats'][d]
            rival_attacks[race]+=1
            defenses[other]+=1
            interaction[d]+=1
            ticks[d]+=tick
            outcomes['siege']+=1
            if outcome:
                holdings[other]+=1
                outcomes['held']+=1
            if len(row)>=13:
                outcomes['known']+=1
                outcomes['kings']+=row[12]
                outcomes['unopposed']+=int(row[11]==0)
                outcomes['overdouble']+=int(row[8]>2*row[9])
            if turn<=20:
                early[other]+=1
                outcomes['first20']+=1
                outcomes['held20']+=int(outcome>0)
                foe[d]+=1
                pressures[race+other]+=1
                by_pair[a,d]+=1
            if a not in start:
                start[a]=turn
                first[race+other]+=1
        if q['dead']: fallen[q['seats'][q['dead'][0][1]]]+=1
        if q['result']!='battle_timeout': assert sum(t[5] for t in q['trace'])==q['battle_ticks']
        for seat,race in enumerate(q['seats'][:players]):
            war_minutes[race].append(ticks[seat]/1200)
            fights[race].append(interaction[seat])
        if 'economy' in q and q['result']=='unified':
            assert sum(int(row[4]) for row in q['economy'])==sum(t[2]>=0 for t in q['trace'])
            assert sum(int(row[5]) for row in q['economy'])==sum(t[2]>=0 and t[4]!=0 for t in q['trace'])
        same_front.append(same)
        early_pressure.append(foe)
    def even(counter):
        return {s:counter[s] for s in SIDES}
    return dict(campaigns=len(rows),counts=dict(outcomes),first_target=dict(first),first_20_targets=dict(pressures),
                siege_hold=outcomes['held']/max(1,outcomes['siege']),early_hold=outcomes['held20']/max(1,outcomes['first20']),
                repeated_within_4=sum(repeats.values())/max(1,sum(attacks.values())),
                repeat_streak_median=median(same_front),repeat_streak_max=max(same_front,default=0),
                attacks=even(attacks),non_neutral=even(rival_attacks),first_elimination=even(fallen),
                defenses=even(defenses),early_defense=even(early),holds=even(holdings),repeats=even(repeats),
                mean_first20_defenses_by_seat=[mean(f[i] for f in early_pressure) for i in range(players)],
                median_fights={c:median(fights[c]) for c in SIDES},
                median_sim_minutes={c:median(war_minutes[c]) for c in SIDES})


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('runs',nargs='+')
    parser.add_argument('--detail',action='store_true')
    args=parser.parse_args()
    for name in args.runs:
        rows=cases(name,partial=True)
        if not rows: continue
        data=pretty(audit(rows))
        if args.detail: print(name,json.dumps(data,ensure_ascii=False))
        else:
            print(name, len(rows), 'wins by seat',war(rows)['corner_wins'],'holds',data['siege_hold'],
                  'early',data['early_hold'],'repeated',data['repeated_within_4'],'max loop',data['repeat_streak_max'],
                  'pressure',data['mean_first20_defenses_by_seat'],'sim min',data['median_sim_minutes'])
