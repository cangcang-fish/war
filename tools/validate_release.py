"""Paired, independently seeded stage 8 evaluation with resumption.
Example: python tools/validate_release.py verify --modes mixed duel --jobs 4
"""
import argparse
from run_balance import ROOT, RUNS, WAR_MODES, load, run
from balance_stats import cases, summary, pretty
from war_audit import audit
import json

SPEC=load(ROOT/'tools/validation.json')


def run_name(prefix,mode,profile):
    return f'{prefix}_{mode}_{profile}'


def execute(prefix,mode,profile,jobs,engine=None):
    p=SPEC[mode]
    name=run_name(prefix,mode,profile)
    args=argparse.Namespace(name=name,mode=mode,profile=profile,rounds=p['rounds'],cap=p.get('cap',150),
                            seed=p['seed'],jobs=jobs,godot=engine)
    run(args)
    records=cases(name)
    if mode in WAR_MODES:
        audit(records)
    else:
        n=sum(b[0]<0 for r in records for b in r['b'])
        if n: print('Note:',n,'timed out. Exclude affected pairs from quality scores.')
    print('Checked',name,len(records),flush=True)
    return name


def paired(prefix,mode,profile,require_same_core=True):
    names=[run_name(prefix,mode,x) for x in ('original',profile)]
    inputs=[load(RUNS/name/'manifest.json') for name in names]
    if inputs[0]['inputs_sha256']!=inputs[1]['inputs_sha256']: raise ValueError('Unmatched cases '+mode)
    for spec,prof in zip(inputs,['original',profile]):
        if spec['profile']!=prof or spec['mode']!=mode or any(spec[key]!=value for key,value in SPEC[mode].items()):
            raise ValueError('Wrong test plan '+mode)
    if require_same_core:
        for path,h in inputs[0]['hashes'].items():
            if inputs[1]['hashes'].get(path)!=h: raise ValueError('Code changed across arms '+path)
    data=[cases(n) for n in names]
    for a,b in zip(*data,strict=True):
        for key in ['key','rep','armies','kings','formation','seats','limit','seed','tier','budget','first','map_seed','map_id','site_id','attempt','variant','n','rules_id']:
            if a.get(key)!=b.get(key): raise ValueError('Unpaired '+str((mode,a['key'],key)))
    return data


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('prefix')
    ap.add_argument('--modes',choices=SPEC,nargs='+',default=list(SPEC))
    ap.add_argument('--profile',default='v1')
    ap.add_argument('--arm',choices=['original','candidate','both'],default='both')
    ap.add_argument('--jobs',type=int,default=3)
    ap.add_argument('--godot')
    opts=ap.parse_args()
    if not 1<=opts.jobs<=12: ap.error('Use 1 to 12 workers')
    for mode in opts.modes:
        if opts.arm in ('original','both'):
            execute(opts.prefix,mode,'original',opts.jobs,opts.godot)
        if opts.arm in ('candidate','both'):
            execute(opts.prefix,mode,opts.profile,opts.jobs,opts.godot)
        if opts.arm=='both':
            data=paired(opts.prefix,mode,opts.profile)
            print(json.dumps([pretty(summary(x)) for x in data],ensure_ascii=False),flush=True)
