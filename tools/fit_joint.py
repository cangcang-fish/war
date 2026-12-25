"""Select a damped per-form correction from the paired training experiments.

The opposing units and formation vary. Never fit separate head-to-head bonuses.
Use both the standalone legion and the identical-support substitutions. Round
only the stored base HP, ATK and range, never the estimated score.
"""
import argparse
import copy
import json
import math
from balance_stats import ROSTER, cases, get_unit, mixed, mean, pretty
from fit_tiers import fit
from scale_tiers import get, apply, save
from paired_metrics import check_pairs


def clamp(x,low,high):
    return max(low,min(high,x))


def role_score(data,code):
    family=[v for k,v in data.items() if k[:2]==code[:2]]
    def utility(v):
        return (v['score']-.5)+.65*v['margin']
    # The small substitution set is noisier than the exhaustive same-tier set.
    return .55*utility(data[code])+.45*mean(utility(i) for i in family)


def skill_score(data,code):
    v=data[code]
    return v['score']-.5+.50*v['margin']


def joint_score(a,b,s,t):
    # Shrink toward a modest step when the two training scores disagree.
    # A cross-over in both metrics can justify an intermediate value.
    prior=.39
    reg=.015
    db=b-a
    ds=t-s
    raw=(prior*reg-a*db-.38*s*ds)/(reg+db*db+.38*ds*ds)
    step=clamp(raw,0.,.92)
    duel=a+db*step
    swap=s+ds*step
    correction=clamp(-.15*duel-.064*swap,-.028,.028)
    return step,correction


def blend(source,trial,pre,post,sw0,sw1):
    result=copy.deepcopy(source)
    units=result['units']
    steps={}
    for code,definition in ROSTER.items():
        a,b=[skill_score(d,code) for d in (pre,post)]
        s,t=[role_score(d,code) for d in (sw0,sw1)]
        step,corr=joint_score(a,b,s,t)
        steps[code]=[step,corr]
        old={**definition,**source['units'].get(code,{})}
        new={**definition,**trial['units'].get(code,{})}
        focus=0 if code=='H11' else (.83 if old['atk']<=12 else .60)
        attrs=units.get(code,{})
        for key,power in [('hp',focus),('atk',1-focus),('range',0.)]:
            value=old[key]*math.exp(math.log(new[key]/old[key])*step+corr*power)
            if key=='hp': value=round(value)
            else: value=round(value,3 if key=='range' else 2)
            if value!=definition[key]: attrs[key]=value
            else: attrs.pop(key,None)
        if attrs: units[code]=attrs
        else: units.pop(code,None)
    return result,steps


def train():
    d=[cases(x) for x in ['s3_duel','s4_duel']]
    s=[cases(x) for x in ['s3_swap','s4_swap']]
    check_pairs(*d)
    check_pairs(*s)
    raw,steps=blend(get('alpha2'),get('alpha3'),*[get_unit(x) for x in d+s])
    scales=fit('s3_budget','tier_a')
    print('Tier scale',scales,'median family adjustment',pretty(mean(t[0] for t in steps.values())))
    return raw,scales


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('out')
    parser.add_argument('--ai',default='guard_e')
    parser.add_argument('--kings',default='king_b')
    args=parser.parse_args()
    raw,scales=train()
    spec=apply(raw,scales,get(args.kings),get(args.ai))
    spec['name']='第八阶段 · 联合校准'
    save(args.out,spec)
    print('Trained on s3/4 duel and swap, s3_budget, tier_a. Output',args.out)
