"""Trial a trade between durability and damage using training samples only.

Estimate the value of a role from units in its own line, reducing the influence
of any one lucky opponent pool. Keep the roster, promotion tree, price,
abilities, speed class and AI identical to the parent for an isolated trial.
"""
import argparse
import copy
import math
from balance_stats import ROSTER, cases, get_unit, mean
from scale_tiers import get, save


def clamp(x, limit):
    return max(-limit,min(limit,x))


def signal(row):
    return row['score']-.5+.55*row['margin']


def line_shrunk(values,code,weight):
    role=mean(signal(v) for k,v in values.items() if k[:2]==code[:2])
    return signal(values[code])*weight+role*(1-weight)


def fit(base='beta4',prefix='s7',amount=1.):
    if not 0<amount<=1.25: raise ValueError(amount)
    parent=get(base)
    spec=copy.deepcopy(parent)
    spec['name']='支援与正面交锋 · 训练'
    duel=get_unit(cases(prefix+'_duel'))
    swap=get_unit(cases(prefix+'_swap'))
    if set(duel)!=set(ROSTER) or set(duel)!=set(swap): raise ValueError('Incomplete roster')
    for k,raw in ROSTER.items():
        u={**raw,**parent['units'].get(k,{})}
        solo=line_shrunk(duel,k,.7)
        assisted=line_shrunk(swap,k,.3)
        # A back-line damage dealer spends less time exposed in a mixed army.
        # A fast melee attacker often arrives before its own allies. Test the
        # same exchange of attack for health in both situations.
        power=clamp(-.068*solo-.054*assisted,.013)
        gap=assisted-solo
        armor_trade=0.
        if u['range']>=2 and gap>.045:
            armor_trade=clamp(.39*(gap-.035),.085)
        elif u['range']<2 and u['speed']>=.8 and assisted<-.05:
            armor_trade=clamp(-.30*assisted,.081)
        elif u['range']<2 and assisted<-.06:
            armor_trade=clamp(-.17*assisted,.040)
        if u['tier']==1: armor_trade*=.55
        if k=='H11': continue
        if armor_trade==0 and max(abs(solo),abs(assisted))<.085: continue
        # Low base attacks are quantised to integer damage. Put most of a
        # small net power correction into HP rather than chasing a cutoff.
        mix=.79 if u['atk']<13 else .5
        hp=round(u['hp']*math.exp(amount*(armor_trade+mix*power)))
        atk=round(u['atk']*math.exp(amount*(-armor_trade+(1-mix)*power)),2)
        entry=spec['units'].setdefault(k,{})
        for attr,v in [('hp',hp),('atk',atk)]:
            if v==raw[attr]: entry.pop(attr,None)
            else: entry[attr]=v
        if not entry: del spec['units'][k]
    for code,raw in ROSTER.items():
        if not raw['next']: continue
        nxt=raw['next']
        lower={**raw,**spec['units'].get(code,{})}
        upper={**ROSTER[nxt],**spec['units'].get(nxt,{})}
        if any(upper[k]<lower[k] for k in ('hp','atk')):
            raise ValueError('Inverted upgrade: '+code)
    return spec


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('dest')
    p.add_argument('--base',default='beta4')
    p.add_argument('--prefix',default='s7')
    p.add_argument('--amount',type=float,default=1.)
    args=vars(p.parse_args())
    dest=args.pop('dest')
    save(dest,fit(**args))
