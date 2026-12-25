"""Run the calibration inputs on a single frozen simulation. Never uses release seeds."""
import argparse
from balance_stats import cases, summary, pretty
from run_balance import run
from validate_release import freeze


TRAIN={
    'mix':   ('mixed',80,90224),
    'duel':  ('duel',3,41523),
    'swap':  ('swap',28,438919),
    'king':  ('kings',40,26418),
    'budget':('budget',64,9022),
    'promo': ('promotion',3,5412),
}


def series(prefix,profile,jobs=3,engine=None,modes=None):
    spec={key:dict(mode=mode,rounds=rounds,seed=seed) for key,(mode,rounds,seed) in TRAIN.items()}
    frozen=freeze(prefix,profile,spec)
    for key in modes or spec:
        name=prefix+'_'+key
        args=argparse.Namespace(name=name,profile=profile,jobs=jobs,cap=150,godot=engine,**spec[key])
        run(args,source=frozen)
        stats=summary(cases(name))
        print(name,pretty(stats),flush=True)
        if stats['timeouts']: raise ValueError('Unresolved combat '+name)


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('prefix')
    p.add_argument('profile')
    p.add_argument('--jobs',type=int,choices=range(1,13),default=3)
    p.add_argument('--engine')
    p.add_argument('--modes',nargs='+',choices=TRAIN)
    series(**vars(p.parse_args()))
