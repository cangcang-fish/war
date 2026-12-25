"""Regression check for engine-only optimisations against frozen numerical runs."""
import argparse
import json
from pathlib import Path
import random
from run_balance import ROOT,RUNS,snapshot,invoke,read_completed,load
from balance_stats import cases


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('source')
    ap.add_argument('dest')
    ap.add_argument('--samples',type=int,default=80)
    ap.add_argument('--godot',type=Path,default=next((ROOT/'.work/godot441').glob('*console.exe')))
    args=ap.parse_args()
    work=ROOT/'.work/s8'/args.dest
    preset=load(RUNS/args.source/'manifest.json')['profile']
    project,_=snapshot(work,preset)
    rows=cases(args.source,partial=True)
    sample=random.Random(2026).sample(rows,min(args.samples,len(rows)))
    expected={q['key']:q.pop('b') for q in sample}
    invoke(args.godot,project,work,preset,0,sample)
    data=read_completed(work)
    wrong=[k for k in expected if expected[k]!=data[k]['b']]
    print('Mirrored checks',len(sample),'different',len(wrong),wrong[:5])
    if wrong:
        print('Example',expected[wrong[0]],data[wrong[0]])
        raise SystemExit(1)


if __name__=='__main__': main()
