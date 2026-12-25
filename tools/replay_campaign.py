"""Replay identical inputs under one or more current presets on a single simulator snapshot.

Useful for regression probes, never report intentionally selected campaigns as a
balanced screen. Profiles and code are frozen before running the first case.
"""
import argparse
import json
import run_balance as batch
from balance_stats import cases, war
from war_audit import audit


def replay(name,source,profiles,indices,jobs,godot=None):
    if not all(key.replace('-','').replace('_','').isalnum() for key in (source,name)):
        raise ValueError('Use plain batch names')
    if not profiles or not all(p.isidentifier() for p in profiles): raise ValueError(profiles)
    src=batch.RUNS/source
    spec=batch.load(src/'manifest.json')
    if spec['mode'] not in batch.WAR_MODES: raise ValueError('Expected a campaign batch')
    inputs=(src/'cases.jsonl').read_text(encoding='utf-8')
    if batch.digest(inputs.encode())!=spec['inputs_sha256']: raise ValueError('Corrupt inputs')
    all_rows=[json.loads(s) for s in inputs.splitlines()]
    if len(set(indices))!=len(indices) or not all(0<=i<len(all_rows) for i in indices):
        raise ValueError('Invalid trial indices')
    selected=[all_rows[i] for i in indices] if indices else all_rows
    folder=batch.RUNS/(name+'_source')
    folder.mkdir(parents=True,exist_ok=True)
    meta={'source':source,'indices':indices,'profiles':profiles,'sha':spec['inputs_sha256']}
    config=folder/'replay.json'
    if config.exists() and batch.load(config)!=meta: raise ValueError('Changed experiment')
    if not config.exists():
        for preset in profiles: batch.snapshot(folder,preset)
        config.write_text(batch.encode(meta),encoding='utf-8')
    root=batch.GAME
    try:
        batch.GAME=folder/'sim'
        for preset in profiles:
            args=argparse.Namespace(name=name+'_'+preset,mode=spec['mode'],seed=spec['seed'],
                profile=preset,rounds=spec['rounds'],cap=spec['cap'],jobs=jobs,godot=godot)
            batch.run(args,selected)
            rows=cases(args.name)
            metrics=audit(rows)
            print('Selected regression cases',args.name,'finished',war(rows)['finished'],'of',len(rows),
                  'hold rate',round(metrics['siege_hold'],4),'longest exchange',metrics['repeat_streak_max'],flush=True)
    finally:
        batch.GAME=root


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('name')
    parser.add_argument('source')
    parser.add_argument('profiles',nargs='+')
    parser.add_argument('--indices',nargs='+',type=int,default=[])
    parser.add_argument('--jobs',type=int,default=2,choices=range(1,13))
    parser.add_argument('--godot')
    options=parser.parse_args()
    replay(**vars(options))
