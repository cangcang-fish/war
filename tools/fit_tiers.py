"""Estimate a price-neutral HP/attack ladder from matched budget experiments."""
import argparse
from math import exp, log
from balance_stats import cases, higher_tier, mean, pretty
from scale_tiers import apply, get, save


def fit(control,experiment,trial=(1,1.18,1.34,1.49,1.68)):
    a=cases(control)
    b=cases(experiment)
    assert len(a)==len(b) and all(x['armies']==y['armies'] for x,y in zip(a,b))
    x=higher_tier(a)['higher']
    y=higher_tier(b)['higher']
    scales=[1]
    for i in range(1,5):
        # A 50/50 outcome AND zero gold-weighted surviving health margin.
        # The latter is less discontinuous than counting wins in a small sample.
        factors=[]
        for field,target in [('score',.5),('margin',0.)]:
            lows,highs=x[i][field],y[i][field]
            if highs<=lows: raise ValueError(f'Non-monotone response on tier {i}')
            factors.append((target-lows)/(highs-lows))
        weight=max(0.,min(1.,.35*factors[0]+.65*factors[1]))
        scales.append(round(scales[-1]*exp(log(trial[i]/trial[i-1])*weight),3))
    return scales


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('out')
    args=parser.parse_args()
    factors=fit('s3_budget','tier_a')
    cfg=apply(get('alpha2'),factors)
    cfg['name']='第八阶段 · 等额招募 B'
    save(args.out,cfg)
    print(factors)
