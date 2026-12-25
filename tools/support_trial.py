"""Select a limited set of training corrections, then test on fresh training cases.

The published holdout is never opened here. A roster is frozen once before
the first input and a trial will not mix different seeds or solvers.
"""
import argparse
from copy import deepcopy

from balance_stats import ROSTER, cases, get_unit, pretty, summary
from paired_metrics import check_pairs
from scale_tiers import get, save
import run_balance as rb
import validate_release as vr


TRAINING = {'swap': (72, 5773211), 'duel': (3, 6721037),
            'mixed': (100, 184129), 'kings': (48, 992441), 'neutral': (36, 6392011)}


def loss(sample, unit):
    d, s = (group[unit] for group in sample)
    return (.6*(d['score']-.5)**2 + .4*(s['score']-.5)**2
            + .12*(d['margin']**2+s['margin']**2))


def select():
    before, after = get('beta4'), get('beta5')
    sample = []
    for key in ('duel', 'swap'):
        old, new = [cases(prefix+'_'+key) for prefix in ('s7','s8')]
        check_pairs(old, new)
        sample.append((get_unit(old), get_unit(new)))
    a, b = zip(*sample)
    result = deepcopy(before)
    result['name'] = '第八阶段 · 单团与友军复测'
    changed = []
    for code in ROSTER:
        # Preserve established stats when improvement is small, single-unit
        # results drift too far, or remaining-value difference worsens.
        if (loss(a,code)-loss(b,code) <= .004 or abs(b[0][code]['score']-.5) >= .13
                or abs(b[1][code]['margin']) > abs(a[1][code]['margin'])+.005):
            continue
        replacement = after['units'].get(code, {})
        if replacement == before['units'].get(code, {}):
            continue
        result['units'][code] = deepcopy(replacement)
        changed.append(code)
    for k, base in ROSTER.items():
        if not base['next']:
            continue
        other = base['next']
        x = {**base, **result['units'].get(k,{})}
        y = {**ROSTER[other], **result['units'].get(other,{})}
        if any(y[z] < x[z] for z in ('hp','atk')):
            raise ValueError('Inverted upgrade: '+k)
    return result, changed


def run(prefix, jobs, modes, pair):
    specs = {key: dict(mode=key, rounds=n, seed=seed) for key,(n,seed) in TRAINING.items()}
    root = vr.source_dir(prefix)
    source = None
    for profile in pair:
        source, _ = rb.snapshot(root, profile)
    for mode in modes:
        rows = []
        for profile in pair:
            name = '_'.join([prefix,mode,profile])
            args = argparse.Namespace(name=name,profile=profile,jobs=jobs,cap=150,godot=None,**specs[mode])
            rb.run(args,source=source)
            results = cases(name)
            vr.check_battles(results)
            rows.append(results)
            stats = summary(results)
            print(name, pretty(stats), flush=True)
            if stats['timeouts']:
                raise ValueError('Unresolved training combat in '+name)
        check_pairs(*rows)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--create', help='New profile identifier to write, for the paired s7 and s8 training runs')
    parser.add_argument('--trial', help='Training run prefix')
    parser.add_argument('--profiles',nargs=2,default=['beta4','beta6'])
    parser.add_argument('--modes',nargs='+',choices=TRAINING,default=list(TRAINING))
    parser.add_argument('--jobs',type=int,choices=range(1,13),default=4)
    args = parser.parse_args()
    if args.create:
        spec, changed = select()
        save(args.create, spec)
        print('Adjusted',len(changed),changed)
    if args.trial:
        run(args.trial, args.jobs, args.modes, args.profiles)
    if not args.create and not args.trial:
        parser.error('Use --create or --trial')
