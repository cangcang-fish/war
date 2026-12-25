"""Compute by-unit and campaign metrics; mirrors are one paired observation."""
import argparse
from collections import Counter,defaultdict
from pathlib import Path
import csv
import itertools
import json
import math
import statistics as st
from run_balance import GAME,RUNS,SIDES,load,read_completed

ROSTER={x['id']:x for x in load(GAME/'data/baseline/units.json')}
RACES=dict(zip(SIDES,['人类','兽人','亡灵','精灵']))


def cases(path,partial=False):
    if not isinstance(path,Path): path=RUNS/path
    if (path/'results.jsonl').exists():
        with (path/'results.jsonl').open(encoding='utf-8') as f:
            return [json.loads(line) for line in f]
    if not partial: raise ValueError(f'{path} incomplete')
    tasks={v['key']:v for v in (json.loads(line) for line in (path/'cases.jsonl').read_text(encoding='utf-8').splitlines())}
    return [{**tasks[k],**row} for k,row in read_completed(path).items()]


def mean(seq, default=0.0):
    vals=list(seq)
    return st.fmean(vals) if vals else default


def median(seq,default=0.0):
    vals=list(seq)
    return st.median(vals) if vals else default


def wilson(n,total):
    if not total: return [0,1]
    z=1.95996398454
    p=n/total
    d=1+z*z/total
    center=(p+z*z/(2*total))/d
    width=z*math.sqrt(p*(1-p)/total+z*z/(4*total**2))/d
    return max(0.,center-width),min(1.,center+width)


def scored(pair):
    """Return mean score, remaining-value margin and times for the ORIGINAL first team."""
    w=[]
    margin=[]
    times=[]
    for flip,b in enumerate(pair['b']):
        if b[0]<0: continue
        w.append(.5 if b[0]==2 else float(b[0]==flip))
        margin.append((b[4+flip]-b[5-flip])/10000)
        times.append(b[1]/20.)
    return mean(w,.5),mean(margin),times


def get_unit(rows):
    m=defaultdict(list)
    for q in rows:
        assert q['mode'] in ('duel','swap')
        w,e,t=scored(q)
        if len(t)!=2: continue
        a,b=[army[0][0] for army in q['armies']]
        assert a[2]==b[2] and a!=b
        m[a].append((b,w,e,mean(t)))
        m[b].append((a,1-w,-e,mean(t)))
    data={}
    for code,items in m.items():
        grouped=defaultdict(list)
        for op,s,e,t in items: grouped[op].append((s,e))
        by_op={op:mean(v[0] for v in vals) for op,vals in grouped.items()}
        rates=list(by_op.values())
        n=len(rates)
        score=mean(x[1] for x in items)
        value=mean(x[2] for x in items)
        data[code]=dict(pairs=len(items),opponents=n,score=score,margin=value,
            uncertainty=st.stdev(rates)/math.sqrt(n) if n>1 else .5,
            seconds=median(x[3] for x in items),
            close=mean(x[1] for x in items if ROSTER[x[0]]['range']<2),
            ranged=mean(x[1] for x in items if ROSTER[x[0]]['range']>=2),
            opponents_score=by_op)
    return data


def quality(data):
    wins=[u['score'] for u in data.values()]
    if not wins: return {}
    return {'forms':len(wins),'mean_abs_gap':mean(abs(s-.5) for s in wins),
            'rms_gap':math.sqrt(mean((s-.5)**2 for s in wins)),
            'min':min(wins),'max':max(wins),'outside_30_70':sum(s<.3 or s>.7 for s in wins),
            'outside_20_80':sum(s<.2 or s>.8 for s in wins),
            'by_faction':{race:mean(u['score'] for c,u in data.items() if c[0]==race) for race in SIDES}}


def mixed(rows):
    teams={r:[] for r in SIDES}
    times=[]
    live=[]
    left=0
    disagree=0
    for q in rows:
        assert q['mode'] in ('mixed','kings')
        w,e,t=scored(q)
        if len(t)!=2: continue
        index=-1 if q['mode']=='kings' else 0
        a,b=[army[index][0][0] for army in q['armies']]
        teams[a].append((b,w,e,q['kings'],q['formation']))
        teams[b].append((a,1-w,-e,q['kings'],q['formation']))
        times+=t
        left+=sum(v[0]==0 for v in q['b'])
        disagree+=int(q['b'][0][0]==q['b'][1][0]!=2)
        live.extend(v[2]+v[3] for v in q['b'])
    factions={}
    for side,items in teams.items():
        factions[side]=dict(pairs=len(items),score=mean(x[1] for x in items),margin=mean(x[2] for x in items),
            kings=mean(x[1] for x in items if x[3]),plain=mean(x[1] for x in items if not x[3]),
            organized=mean(x[1] for x in items if x[4]),random=mean(x[1] for x in items if not x[4]),
            vs={other:mean(x[1] for x in items if x[0]==other) for other in SIDES if side!=other})
    return dict(teams=factions,played=len(times),left_wins=left,mirror_splits=disagree,
                median=median(times),p10=percentile(times,.1),p90=percentile(times,.9),
                in_target=mean(60<=s<=180 for s in times),mean_live=mean(live))


def percentile(items,p):
    if not items: return 0
    v=sorted(items)
    return v[int((len(v)-1)*p)]


def war(rows):
    n=len(rows)
    # Repeated seats and openings on one board are dependent. The regional
    # and continental audits estimate uncertainty at the whole-board level.
    clustered=any('topology' in q for q in rows)
    won=Counter()
    players=rows[0].get('players',4) if rows else 4
    appearances=Counter()
    decided=Counter()
    pos=Counter()
    deaths=Counter()
    table=defaultdict(Counter)
    counter=Counter()
    for q in rows:
        assert len(q['map'])==q.get('n',len(q['map']))>0
        if q['winner']!=-1:
            assert q['result']=='unified' and len(set(q['map']))==1 and q['map'][0]==q['winner']
            won[q['seats'][q['winner']]]+=1
            pos[q['winner']]+=1
        if q['dead']: deaths[q['seats'][q['dead'][0][1]]]+=1
        assert q.get('players',4)==players
        for seat,race in enumerate(q['seats'][:players]):
            appearances[race]+=1
            decided[race]+=int(q['winner']>=0)
            table[race,seat]['n']+=1
            table[race,seat]['win']+=int(q['winner']==seat)
        counter.update(q['purchases'])
    done=sum(won.values())
    return dict(n=n,finished=done,unfinished=n-done,reasons=dict(Counter(q['result'] for q in rows)),
        median_rounds=median(q['round'] for q in rows if q['winner']!=-1),
        median_first_v=median(q['five'] for q in rows if q['five']>0),
        median_stale=median(q['stale'] for q in rows),p90_stale=percentile([q['stale'] for q in rows],.9),
        fights=sum(q['fights'] for q in rows),avg_fights=mean(q['fights'] for q in rows),
        first_elimination=dict(deaths),mean_allies=mean(q['ally'] for q in rows),mean_betrayals=mean(q['betray'] for q in rows),
        supply_ratio=sum(sum(q['supply']) for q in rows)/max(1,sum(sum(q['income']) for q in rows)),
        purchased_forms=len(counter),most_purchased=counter.most_common(8),
        factions={r:dict(wins=won[r],n=appearances[r],rate=won[r]/appearances[r] if appearances[r] else None,
                            closed_rate=won[r]/decided[r] if decided[r] else None,
                            ci=None if clustered or not appearances[r] else wilson(won[r],appearances[r]),
                            seats=[[table[r,i]['win'],table[r,i]['n']] for i in range(players)]) for r in SIDES},
        corner_wins=[pos[i] for i in range(players)])


def higher_tier(rows):
    levels=defaultdict(list)
    shapes=defaultdict(list)
    for q in rows:
        s,e,t=scored(q)
        if len(t)!=2: continue
        levels[q['tier']].append((1-s,-e))
        if q['mode']=='promotion': shapes[q['armies'][1][0][0]].append(1-s)
    out={'higher':{k:dict(pairs=len(v),score=mean(w[0] for w in v),margin=mean(w[1] for w in v))
                   for k,v in sorted(levels.items())}}
    if shapes:
        out['upgrades']=len(shapes)
        out['non_winning']={k:mean(v) for k,v in shapes.items() if mean(v)<=.5}
    return out


def neutral(rows):
    """The neutral army always occupies input index zero, including its mirror."""
    values=defaultdict(list)
    for row in rows:
        score,margin,times=scored(row)
        if len(times)!=2: continue
        code=row['armies'][0][0][0]
        values[code].append((score,margin,mean(times)))
    return dict(forms=len(values),score=mean(s for v in values.values() for s,m,t in v),
                ordinary=mean(s for c,v in values.items() if c!='N11' for s,m,t in v),
                units={c:dict(pairs=len(v),score=mean(s for s,m,t in v),margin=mean(m for s,m,t in v),
                              seconds=median(t for s,m,t in v)) for c,v in sorted(values.items())})


def summary(rows):
    if not rows: return {}
    mode=rows[0]['mode']
    if mode=='war': return war(rows)
    stats=dict(n=2*len(rows),timeouts=sum(b[0]<0 for q in rows for b in q['b']),
               draws=sum(b[0]==2 for q in rows for b in q['b']))
    if mode in ('mixed','kings'): stats.update(mixed(rows))
    elif mode in ('promotion','budget'): stats.update(higher_tier(rows))
    elif mode=='neutral': stats.update(neutral(rows))
    else: stats.update(quality(get_unit(rows)))
    return stats


def pretty(o):
    if isinstance(o,dict): return {k:pretty(v) for k,v in o.items()}
    if isinstance(o,float): return round(o,4)
    if isinstance(o,(tuple,list)): return [pretty(x) for x in o]
    return o


def write_csv(path,header,records):
    with path.open('w',newline='',encoding='utf-8-sig') as f:
        w=csv.writer(f)
        w.writerow(header)
        for row in records: w.writerow(pretty(row))


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('run',nargs='+')
    ap.add_argument('--units',action='store_true')
    args=ap.parse_args()
    for repo in args.run:
        rows=cases(repo,partial=True)
        print(repo,json.dumps(pretty(summary(rows)),ensure_ascii=False))
        if args.units and rows and rows[0]['mode'] in ('duel','swap'):
            data=get_unit(rows)
            for code in sorted(data,key=lambda k:data[k]['score']):
                d=data[code]
                print(code,ROSTER[code]['name'],d['pairs'], round(d['score'],3), round(d['margin'],3))
