"""Damped per-unit and per-role refinements based only on named training sets."""
from balance_stats import ROSTER, SIDES, GAME, load, cases, get_unit, mixed, mean, pretty, quality
from calibrate import clamp
import argparse
import copy
import json
import math


def refine(profile,duels,swap=None,team=None,stage=2,roles=False):
    base=copy.deepcopy(profile)
    defs=base['units']
    # Log-power correction. Do not drive individual counters to a 50% matchup.
    for code,u in ROSTER.items():
        d=duels[code]
        current=defs.get(code,{})
        hp=current.get('hp',u['hp'])
        atk=current.get('atk',u['atk'])
        residual=.27*(.5-d['score'])-.21*d['margin']
        if stage>=3:
            residual*=.72
        if swap:
            s=swap[code]
            # Identical companions cut through single-legion specialization.
            # Shrink noisy swap results towards the overall tier.
            sw=(.5-s['score'])*(.23 if stage>=3 else .12)-.12*s['margin']
            if roles:
                family=[v for k,v in swap.items() if k[:2]==code[:2]]
                prior=.23*(.50-mean(v['score'] for v in family))-.12*mean(v['margin'] for v in family)
                sw=.5*(sw+prior)
            residual+=sw*s['pairs']/(s['pairs']+12)
        if team:
            f=team['teams'][code[0]]
            residual+=.10*(.50-f['plain'])-.06*f['margin']
        shift=clamp(residual,.133 if stage==2 else .08)
        hp_weight=0.0 if code=='H11' else (.78 if atk<10 else .54)
        # Rounding low attack values to whole damage points makes HP the finer knob.
        h=round(hp*math.exp(hp_weight*shift))
        a=round(atk*math.exp((1-hp_weight)*shift),2)
        if h!=u['hp']: current['hp']=h
        else: current.pop('hp',None)
        if a!=u['atk']: current['atk']=a
        else: current.pop('atk',None)
        if roles and stage==3:
            # These front-line troops did well alone but could not reach a target
            # through supporting units. Keep changes well under one soldier radius.
            gains={'O5':.045,'H6':.025,'U5':.025,'E3':.02,'H3':-.015}
            if code[:2] in gains:
                current['range']=round(current.get('range',u['range'])+gains[code[:2]],3)
                if gains[code[:2]]>0:
                    current['atk']=round(current.get('atk',u['atk'])*.982,2)
        if current: defs[code]=current
        else: defs.pop(code,None)
    if team:
        for side in SIDES:
            f=team['teams'][side]
            effect=clamp(.40*(f['plain']-f['kings'])+.18*(.50-f['kings']),.12)
            key=side+'K'
            fields=defs.get(key,{})
            fields['damage']=round(fields.get('damage',1.0)*math.exp(effect),4)
            defs[key]=fields
    base['name']=f"第八阶段 · 校准 {stage}"
    return base


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('duels')
    ap.add_argument('source')
    ap.add_argument('dest')
    ap.add_argument('--stage',type=int,default=2)
    ap.add_argument('--swap')
    ap.add_argument('--mixed')
    ap.add_argument('--roles',action='store_true')
    args=ap.parse_args()
    path=GAME/'data/profiles'
    profile=load(path/(args.source+'.json'))
    duels=get_unit(cases(args.duels))
    swap=get_unit(cases(args.swap)) if args.swap else None
    team=mixed(cases(args.mixed)) if args.mixed else None
    tuned=refine(profile,duels,swap,team,args.stage,args.roles)
    dest=path/(args.dest+'.json')
    if dest.exists() and load(dest)!=tuned: raise FileExistsError(dest)
    dest.write_text(json.dumps(tuned,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    print('Trained on',args.duels,pretty(quality(duels)))
    print('Generated',dest.name,len(tuned['units']),'overrides')
