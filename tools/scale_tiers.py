"""Layer equal-budget tier corrections, king overrides and campaign tuning.
Only the requested independent profile is created. No base file is replaced.
"""
import argparse
import json
import copy
from balance_stats import GAME,ROSTER,SIDES,load

PROFILES=GAME/'data/profiles'


def get(name):
    if not name.isidentifier(): raise ValueError(name)
    return load(PROFILES/(name+'.json'))


def save(name,spec):
    if not name.isidentifier() or name=='original': raise ValueError(name)
    path=PROFILES/(name+'.json')
    if path.exists() and load(path)!=spec: raise FileExistsError(path)
    path.write_text(json.dumps(spec,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')


def apply(base,scales,kings=None,ai=None):
    result=copy.deepcopy(base)
    if len(scales)!=5 or not all(.4<x<3 for x in scales): raise ValueError(scales)
    for key,original in ROSTER.items():
        attrs=result['units'].get(key,{})
        ratio=scales[original['tier']-1]
        for name in ['hp','atk']:
            v=attrs.get(name,original[name])*ratio
            v=round(v) if name=='hp' else round(v,2)
            if v!=original[name]: attrs[name]=v
            else: attrs.pop(name,None)
        if attrs: result['units'][key]=attrs
    if kings:
        for side in SIDES:
            key=side+'K'
            if key in kings['units']: result['units'][key]=copy.deepcopy(kings['units'][key])
            else: result['units'].pop(key,None)
    if ai: result['ai']=copy.deepcopy(ai['ai'])
    return result


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('source')
    parser.add_argument('dest')
    parser.add_argument('--name')
    parser.add_argument('--scales',type=float,nargs=5,default=[1,1,1,1,1])
    parser.add_argument('--kings')
    parser.add_argument('--ai')
    args=parser.parse_args()
    spec=apply(get(args.source),args.scales,get(args.kings) if args.kings else None,get(args.ai) if args.ai else None)
    spec['name']=args.name or args.dest
    save(args.dest,spec)
    print(args.dest, 'scaled HP and ATK', args.scales, 'royal stats',args.kings,'AI',args.ai)
