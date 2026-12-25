"""Shrink coordinated balance changes using training batches only.
Each card keeps its price, role, effect, tier and promotion chain. Never insert
race-dependent or opponent-dependent bonuses into the battle solver.
"""
import argparse
from math import exp
from balance_stats import ROSTER, SIDES, cases, get_unit, mixed, mean, higher_tier
from scale_tiers import get, save


def clip(x,bound):
    return max(-bound,min(x,bound))


def gap(row):
    return row['score']-.5 + .6*row['margin']


def model(name='beta2', series='s5', amount=1.0):
    spec=get(name)
    duel=get_unit(cases(series+'_duel'))
    support=get_unit(cases(series+'_swap'))
    teams=mixed(cases(series+'_mix'))['teams']
    kings=mixed(cases(series+'_king'))['teams']
    budgets=higher_tier(cases(series+'_budget'))['higher']
    assert set(duel)==set(support)==set(ROSTER)
    ladder=[0.]
    for tier in range(1,5):
        higher=budgets[tier]
        adjustment=.064*(higher['score']-.5)+.09*higher['margin']
        ladder.append(ladder[-1]-clip(adjustment,.014))
    for code,base in ROSTER.items():
        u={**base,**spec['units'].get(code,{})}
        solo=gap(duel[code])
        help_gap=gap(support[code])
        peers=mean(gap(row) for k,row in support.items() if k[:2]==code[:2])
        # One individual substitution only samples 28 opposing forms. Blend
        # with the same role across tiers before considering a correction.
        squad=.48*help_gap+.52*peers
        team=teams[code[0]]
        combined=.5*team['plain']+.5*team['score']-.5+.45*team['margin']
        shift=clip(-.137*solo-.088*squad-.215*combined,.038)
        # Move a little ranged damage into survivability if support is strong
        # but the unsupported card is weak. Melee pairs instead get first
        # contact slightly later and a little more room to swing in a crowd.
        trade=0.
        change={}
        if u['range']>=2.:
            trade=clip(.24*(squad-solo),.061)
        elif squad<-.06 and solo>0:
            crowd=clip(solo-squad,.26)
            if u['range']<.31:
                change['range']=round(u['range']+.04*crowd*amount,3)
                shift-=.055*crowd
            if u['speed']>=.8:
                change['speed']=round(max(.801,u['speed']*(1-.225*crowd*amount)),3)
                trade=.09*crowd
        if code=='H11':
            dh=0.
        else:
            dh=shift*(.72 if u['atk']<11 else .5)+trade
        scale=ladder[u['tier']-1]
        change['hp']=round(u['hp']*exp(amount*(dh+scale)))
        change['atk']=round(u['atk']*exp(amount*(shift-dh+scale)),2)
        attributes={**spec['units'].get(code,{}),**change}
        attributes={k:v for k,v in attributes.items() if base.get(k)!=v}
        if attributes: spec['units'][code]=attributes
        else: spec['units'].pop(code,None)
    for race in SIDES:
        g=kings[race]
        f=teams[race]
        # Separate the king-only matched test from the faction lineups.
        delta=clip(-.14*gap(g)-.16*(f['kings']-f['plain']),.025)
        leader=spec['units'][race+'K']
        leader['atk']=round(leader['atk']*exp(amount*delta),2)
    spec['name']='第八阶段 · 同阶与混编复调'
    print('Log tier changes', [round(s*amount,4) for s in ladder])
    return spec


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('dest')
    ap.add_argument('--base',default='beta2')
    ap.add_argument('--series',default='s5')
    ap.add_argument('--amount',type=float,default=1.)
    a=ap.parse_args()
    if not 0<a.amount<=1.: ap.error('Use a positive step up to one')
    save(a.dest,model(a.base,a.series,a.amount))
