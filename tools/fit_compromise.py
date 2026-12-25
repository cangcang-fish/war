"""Interpolate two measured rosters, correcting small residuals on training data.

The two batches must be paired within each mode. No release seed is used.
The final game only reads the resulting static JSON, not this estimator.
"""
import argparse
import copy
import math

from balance_stats import GAME, ROSTER, SIDES, cases, get_unit, mixed, higher_tier, mean, load
from scale_tiers import get, save
from paired_metrics import check_pairs


def bound(x,a,b):
    return min(b,max(a,x))


def power(row):
    return row['score']-.5+.5*row['margin']


def lerp(a,b,t):
    return (1-t)*a+t*b


def choose_step(prior,penalty,pairs):
    # Minimise squared residuals about zero, penalising extremes that rely
    # on tiny between-run differences. Each row contains two gaps and a weight.
    numerator=penalty*prior
    denominator=penalty
    for a,b,weight in pairs:
        numerator-=weight*a*(b-a)
        denominator+=weight*(b-a)**2
    return bound(numerator/denominator,.04,.96)


def train(first='s5',second='s6',defense='guard_i'):
    data={}
    for m,analyse in [('duel',get_unit),('swap',get_unit),('mix',mixed),('budget',higher_tier),('king',mixed)]:
        rows=[cases(n+'_'+m) for n in (first,second)]
        check_pairs(*rows)
        if any(b[0]<0 for batch in rows for q in batch for b in q['b']):
            raise ValueError('Timeout in training samples')
        data[m]=[analyse(r) for r in rows]
    names=[load(GAME.parent/'bench'/f'{r}_duel'/'manifest.json')['profile'] for r in (first,second)]
    configs=[get(n) for n in names]
    base=copy.deepcopy(configs[0])
    base['name']='第八阶段 · 同阶与混编折中'
    base['ai']=get(defense)['ai']
    assert all(set(rows)==set(ROSTER) for rows in data['duel']+data['swap'])
    assert configs[0].get('damage')==configs[1].get('damage')
    team={}
    for r in SIDES:
        teams=[row['teams'][r] for row in data['mix']]
        team[r]=choose_step(.48,.004,[(power(teams[0]),power(teams[1]),.9),
            (teams[0]['plain']-.5,teams[1]['plain']-.5,.4)])
        kings=[row['teams'][r] for row in data['king']]
        step=choose_step(.5,.005,[(power(kings[0]),power(kings[1]),1),
            (teams[0]['kings']-teams[0]['plain'],teams[1]['kings']-teams[1]['plain'],.35)])
        for attr in ['hp','atk']:
            a,b=[cfg['units'][r+'K'][attr] for cfg in configs]
            base['units'][r+'K'][attr]=round(lerp(a,b,step),0 if attr=='hp' else 2)
            if attr=='hp': base['units'][r+'K'][attr]=int(base['units'][r+'K'][attr])
    ladder=[0.]
    for t in range(1,5):
        budget=[power(row['higher'][t]) for row in data['budget']]
        ladder.append(ladder[-1]+bound(-.075*mean(budget),-.009,.009))
    print('profiles',names,'faction interpolation',team,'tier correction',ladder)
    for code,u in ROSTER.items():
        gap=[power(r[code]) for r in data['duel']]
        support=[.48*power(r[code])+.52*mean(power(q) for k,q in r.items() if k[:2]==code[:2])
                 for r in data['swap']]
        prior=team[code[0]]
        step=choose_step(prior,.018,[(*gap,1.),(*support,.34)])
        shape=lerp(*gap,step)
        help_gap=lerp(*support,step)
        # Avoid chasing individual high-variance, small support samples.
        residual=bound(-.126*shape-.047*help_gap,-.022,.022)
        focus=0 if code=='H11' else (.75 if u['atk']<=12 else .56)
        stat1,stat2=[{**u,**cfg['units'].get(code,{})} for cfg in configs]
        attrs=base['units'].setdefault(code,{})
        for name,weight in [('hp',focus),('atk',1-focus),('range',0.),('speed',0.)]:
            old,new=stat1[name],stat2[name]
            value=lerp(old,new,step)
            if name in ('hp','atk'):
                value*=math.exp(residual*weight+ladder[u['tier']-1])
            value=round(value) if name=='hp' else round(value,2 if name=='atk' else 3)
            if value==u[name]: attrs.pop(name,None)
            else: attrs[name]=value
        if not attrs: del base['units'][code]
    for code,u in ROSTER.items():
        if not u['next']: continue
        v={**u,**base['units'].get(code,{})}
        n={**ROSTER[u['next']],**base['units'].get(u['next'],{})}
        if v['hp']>n['hp'] or v['atk']>n['atk']: raise ValueError('Reversed upgrade '+code)
    return base


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('dest')
    ap.add_argument('--first',default='s5')
    ap.add_argument('--second',default='s6')
    ap.add_argument('--defense',default='guard_i')
    args=ap.parse_args()
    save(args.dest,train(args.first,args.second,args.defense))
