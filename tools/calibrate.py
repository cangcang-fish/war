"""Derive a bounded numerical candidate from training reports. Production adoption is separate."""
import argparse
import json
import math
import statistics as st
from pathlib import Path
from balance_stats import ROSTER, cases, get_unit, mean, mixed, quality, pretty, GAME, SIDES, load


def clamp(v,limit):
    return max(-limit,min(limit,v))


def create_first(data):
    # One step on log power. Remaining card value distinguishes narrow wins from blowouts.
    # Within-tier centring avoids gratis inflation of all higher tiers.
    rec={}
    margins={code:(.49*(.50-d['score'])-.37*d['margin']) for code,d in data.items()}
    for code,u in ROSTER.items():
        route=code[:2]
        tier=code[-1]
        x=margins[code]
        siblings=[v for key,v in margins.items() if key[:2]==route]
        x=.85*x+.15*mean(siblings)
        if tier=='5':
            x=.65*x+.35*mean(siblings)
        fields={}
        # Slightly enlarge the engagement envelope for dense, short-reach chasers.
        if route in ('U5','E3'):
            fields['range']=.25
            x-=.11
        m=clamp(x,.30)
        if abs(m)>.016:
            hp_shift=0 if code=='H11' else m*.34
            hp=round(u['hp']*math.exp(hp_shift))
            atk=round(u['atk']*math.exp(m-hp_shift),2)
            if hp!=u['hp']: fields['hp']=hp
            if atk!=u['atk']: fields['atk']=atk
        if fields: rec[code]=fields
    return {'name':'第八阶段 · 校准一','damage':.76,'units':rec,'ai':{}}


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('duel')
    ap.add_argument('profile')
    args=ap.parse_args()
    data=get_unit(cases(args.duel))
    if set(data)!=set(ROSTER): raise ValueError('Incomplete roster')
    profile=create_first(data)
    out=GAME/'data'/'profiles'/(args.profile+'.json')
    if out.exists() and load(out)!=profile: raise FileExistsError(out)
    out.write_text(json.dumps(profile,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    print('trained with',args.duel,pretty(quality(data)))
    print('generated',len(profile['units']),'overrides in',out.name)
