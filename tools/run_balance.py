"""Run resumable, mirrored Godot simulations in independent, headless worker processes.
Results consist of immutable inputs and paired outcomes. These are not simulated in Python.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import csv
import hashlib
import itertools
import json
import os
from pathlib import Path
import random
import shutil
import subprocess
import sys
import time

ROOT=Path(__file__).resolve().parents[1]
GAME=ROOT/'game'
RUNS=ROOT/'bench'
SIDES="HOUE"
MAP_MODES=('legacy20','formula20','example24','continent')
REGIONAL_MODES=('regional2','regional3','regional4')
WAR_MODES=('fixed','rotate',*MAP_MODES,*REGIONAL_MODES)
ALL_SEATS=list(map(''.join,itertools.permutations(SIDES)))


def load(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def encode(o):
    return json.dumps(o, ensure_ascii=False, sort_keys=True, separators=(',',':'))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def slot(rng,band=0):
    if band==1: return 8*rng.randrange(1,5)+3
    if band==2: return 8*rng.randrange(1,5)+1
    return 8*rng.randrange(6)+rng.randint(1,3)


def balanced_draw(rng,remaining,deck,count):
    """Finish each random permutation before reusing any card.

    At a permutation boundary, move repeats from the current draw behind
    eligible cards. Every prefix has per-card exposure counts within one.
    """
    if not 0<count<=len(deck): raise ValueError('invalid draw size')
    hand=[]
    while len(hand)<count:
        if not remaining:
            remaining.extend(deck)
            rng.shuffle(remaining)
            remaining.sort(key=lambda c:c not in hand)
        hand.append(remaining.pop())
    return hand


def regional_layouts(players,rep):
    """Balance neighbours as well as positions over twelve independent boards."""
    if players==2:
        return [a+b+''.join(c for c in SIDES if c not in (a,b))
                for a,b in itertools.permutations(SIDES,2)]
    if players not in (3,4): raise ValueError('Expected two to four players')
    # Three ways to partition the four corners into opposite pairs. Cross
    # all three with each road variant, then alternate clockwise orientation.
    base=('HOUE','HUOE','HOEU')[(rep//4)%3]
    if (rep%4+rep//4)%2: base=base[:1]+base[:0:-1]
    return [base[j:]+base[:j] for j in range(4)]


def case_list(mode,seed,rounds,cap,source=None):
    r=random.Random(seed)
    units=load((source or GAME)/'data/baseline/units.json')
    tiers={t:sorted(x['id'] for x in units if x['tier']==t) for t in range(1,6)}
    defs={x['id']:x for x in units}
    places=[y*8+x for y in range(6) for x in (1,2,3)]
    cases=[]

    def add(i,armies,**params):
        for army in armies:
            assert len(set(k for code,k in army))==len(army)
        cases.append(dict(mode=mode,rep=i,key=f"{mode}-{len(cases):06d}",armies=armies,**params))

    if mode=='duel':
        for i in range(rounds):
            for t,codes in tiers.items():
                for a,b in itertools.combinations(codes,2):
                    # stratify opening range, vary row offset and which side leads
                    if i%3==0:
                        row=r.randrange(1,5)
                        x=row*8+3
                        y=(row+r.choice([-1,0,0,1]))*8+3
                    elif i%3==1:
                        x,y=slot(r,2),slot(r,2)
                    else:
                        x,y=slot(r),slot(r)
                    if r.getrandbits(1): x,y=y,x
                    add(i,[[(a,x)],[(b,y)]],tier=t)
    elif mode=='swap':
        # Equal-cost lineup substitutions with shared support troops at identical spots.
        for i in range(rounds):
            for t,roster in tiers.items():
                deck=roster[:]
                r.shuffle(deck)
                for a,b in zip(deck[::2],deck[1::2]):
                    positions=r.sample(places,3)
                    support=[]
                    for k in positions[1:]:
                        support.append((r.choice(tiers[r.randint(max(1,t-1),min(5,t+1))]),k))
                    add(i,[[(a,positions[0])]+support,[(b,positions[0])]+support],tier=t)
    elif mode=='neutral':
        # Only replace the first card with a peer of the same tier, price
        # and range class. Shared support and positions stay identical.
        wildlife=load((source or GAME)/'data/neutrals.json')['units']
        decks={}
        seen=set()
        for i in range(rounds):
            for wild in wildlife:
                code,t=wild['id'],wild['tier']
                peers=[k for k in tiers[t] if defs[k]['price']==wild['price']
                       and (wild['range']>=2)==(defs[k]['range']>=2)]
                peer=balanced_draw(r,decks.setdefault(code,[]),peers,1)[0]
                while True:
                    pos=r.sample(places,3)
                    helpers=[(r.choice(tiers[r.randint(max(1,t-1),min(5,t+1))]),k) for k in pos[1:]]
                    identity=(code,peer,pos[0],*sorted(helpers))
                    if identity not in seen: break
                seen.add(identity)
                add(i,[[(code,pos[0])]+helpers,[(peer,pos[0])]+helpers],tier=t)
    elif mode=='promotion':
        # Direct upgrade vs predecessor on the same lane. Costs differ by design.
        for i in range(rounds):
            for old,u in sorted(defs.items()):
                if not u['next']: continue
                origin=slot(r,(i+1)%3)
                add(i,[[(old,origin)],[(u['next'],origin)]],tier=u['tier'])
    elif mode=='budget':
        # The least common multiple gives the smallest exactly equal-cost forces.
        import math
        pools={}
        for i in range(rounds):
            for t in range(1,5):
                price=[defs[tiers[t+j][0]]['price'] for j in range(2)]
                coins=math.lcm(*price)
                formations=[]
                pool=places[:]
                r.shuffle(pool)
                if i%2: pool.sort(key=lambda p:-(p%8))
                for j in range(2):
                    count=coins//price[j]
                    assert count<=len(pool)
                    deck=balanced_draw(r,pools.setdefault((t,i%2,j),[]),tiers[t+j],count)
                    formations.append(list(zip(deck,pool[:count])))
                add(i,formations,tier=t,budget=coins,formation=i%2)
    elif mode=='kings':
        # Hold the army, current HP, costs, slots and reserves constant.
        # One complete block compares every pair of kings on that same board.
        for i in range(rounds):
            count=r.randint(4,7)
            levels=r.choices([1,2,3,4,5],weights=[16,32,32,20,8],k=count)
            line=[r.choice(tiers[t]) for t in levels]
            if i%2:
                # Lock the king's front slot even if a random sample would
                # otherwise miss the front column entirely.
                royal=r.choice([p for p in places if p%8==3])
                pos=r.sample([p for p in places if p!=royal],count)+[royal]
            else:
                pos=r.sample(places,count+1)
            shared=list(zip(line,pos[:-1]))
            for left,right in itertools.combinations(SIDES,2):
                add(i,[shared+[(left+'K',pos[-1])],shared+[(right+'K',pos[-1])]],
                    kings=True,formation=i%2)
    elif mode=='mixed':
        decks={}
        for i in range(rounds):
            for left,right in itertools.combinations(SIDES,2):
                count=r.randint(4,7)
                levels=r.choices([1,2,3,4,5],weights=[16,32,32,20,8],k=count)
                with_king=i%2==0
                armies=[]
                for side in [left,right]:
                    codes=[]
                    for level in levels:
                        key=(side,level)
                        if not decks.get(key):
                            decks[key]=[c for c in tiers[level] if c.startswith(side)]
                            r.shuffle(decks[key])
                        codes.append(decks[key].pop())
                    if with_king: codes.append(side+'K')
                    if (i//2)%2:
                        # structured deployment: melee starts in front. Other half is uniform.
                        available=places[:]
                        r.shuffle(available)
                        army=[]
                        for code in codes:
                            ranged=defs.get(code,{'range':3 if code[0] in 'EU' else .3})['range']>=2
                            k=min(available,key=lambda p: abs(p%8-(1 if ranged else 3)))
                            available.remove(k)
                            army.append((code,k))
                    else:
                        army=list(zip(codes,r.sample(places,len(codes))))
                    armies.append(army)
                add(i,armies,kings=with_king,formation=(i//2)%2)
    elif mode in MAP_MODES or mode in REGIONAL_MODES:
        # A block is one independently drawn AI seed and board, crossed with all
        # four cyclic relabelings and all four opening seats. Four consecutive
        # boards cover every road option exactly once. Preserve the same AI
        # seeds across the income and fixed/variable topology control arms.
        # Reserve the full 12-board draw even for short control arms so the
        # first 16-game blocks match the 192-game continental arm.
        boards=r.sample(range(2**28),max(12,rounds))[:rounds]
        for i,base in enumerate(boards):
            map_seed=base*4+i%4
            ai_seed=r.randrange(1,2**30)
            if mode in REGIONAL_MODES:
                players=int(mode[-1])
                for seats in regional_layouts(players,i):
                    for first in range(players):
                        cases.append(dict(key=f"{mode}-{len(cases):06d}",mode='war',rep=i,topology=mode,
                                          players=players,map_seed=map_seed,seats=seats,first=first,
                                          seed=ai_seed,limit=cap))
                continue
            for shift in range(4):
                for first in range(4):
                    cases.append(dict(key=f"{mode}-{len(cases):06d}",mode='war',rep=i,topology=mode,
                                      map_seed=map_seed if mode in ('example24','continent') else 0,
                                      seats=SIDES[shift:]+SIDES[:shift],first=first,seed=ai_seed,limit=cap))
    elif mode in ('fixed','rotate'):
        for i in range(rounds):
            layouts=[SIDES] if mode=='fixed' else ALL_SEATS[:]
            r.shuffle(layouts)
            for seats in layouts:
                cases.append(dict(key=f"{mode}-{len(cases):06d}",mode='war',rep=i,
                                  seats=seats,seed=r.randrange(1,2**30),limit=cap))
    return cases


def snapshot(work,preset,source=None):
    # Each experiment copies only its simulator, data and batch entry point. Never load art.
    project=work/'sim'
    base=source or GAME
    files=[*sorted((base/'core').rglob('*.gd')),*sorted((base/'data/baseline').glob('*.json')),
           *sorted((base/'data/maps').glob('*.json')),
           *sorted((base/'data').glob('neutrals.json')),
           *(base/'data'/name for name in ['units.json','battle.json','world.json','kings.json']),
           base/'data/profiles'/f'{preset}.json',base/'data/profiles/original.json',
           base/'tests/balance/runner.gd']
    hashes={}
    for f in files:
        asset=f.relative_to(base)
        out=project/asset
        out.parent.mkdir(parents=True,exist_ok=True)
        data=f.read_bytes()
        hashes[asset.as_posix()]=digest(data)
        if out.exists() and out.read_bytes()!=data:
            raise RuntimeError(f'{asset} changed. Use a new run name rather than mixing results.')
        if not out.exists(): out.write_bytes(data)
    (project/'data/active.json').write_text('{"profile":"original"}')
    (project/'project.godot').write_text('config_version=5\n[application]\nconfig/name="LegionBench"\n[threading]\nworker_pool/max_threads=1\n')
    return project,hashes


def read_completed(work):
    done={}
    for path in sorted(work.glob('batch*.out')):
        with path.open(encoding='utf-8') as f:
            for line in f:
                if not line.endswith('\n'): continue
                data=json.loads(line)
                if data['key'] in done and done[data['key']]!=data:
                    raise ValueError("Non-deterministic result: "+data['key'])
                done[data['key']]=data
    return done


def invoke(bin,project,work,preset,number,batch):
    prefix=work/f"batch{number:04d}"
    src=prefix.with_suffix('.in')
    dst=prefix.with_suffix('.out')
    src.write_text(''.join(encode(c)+'\n' for c in batch),encoding='utf-8')
    logfile=prefix.with_suffix('.log')
    profile=work/f'worker{number:04d}'
    profile.mkdir(exist_ok=True)
    cmd=[str(bin),'--headless','--path',str(project),'--log-file',str(logfile),
         '--quit-after','3','--script','res://tests/balance/runner.gd','--',preset,str(src),str(dst)]
    flags=(subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS) if sys.platform=='win32' else 0
    with prefix.with_suffix('.stdout').open('wb') as console:
        exitcode=subprocess.call(cmd,stdout=console,stderr=subprocess.STDOUT,creationflags=flags,
                                env={**os.environ,'APPDATA':str(profile)},cwd=project,timeout=72000)
    log=logfile.read_text(encoding='utf-8',errors='replace') if logfile.exists() else ''
    unexpected=any(x.startswith('ERROR:') and 'Failed to read the root certificate store' not in x for x in log.splitlines())
    if exitcode or unexpected or 'SCRIPT ERROR' in log or f'Completed {len(batch)} rows' not in log:
        raise RuntimeError(f'Batch {number} failed: {log[:1300]}')
    return len(batch)


def tasks_partition(tasks,jobs,mode):
    if mode in WAR_MODES and len(tasks)>=jobs*4:
        return [tasks[j:j+3] for j in range(0,len(tasks),3)]
    return [tasks[j::jobs] for j in range(jobs)]


def run(args,case_override=None,source=None):
    if not args.name.replace('-','').replace('_','').isalnum(): raise ValueError('Use a simple run name')
    if not args.profile.isidentifier(): raise ValueError(args.profile)
    work=RUNS/args.name
    work.mkdir(exist_ok=True,parents=True)
    project,hashes=snapshot(work,args.profile,source)
    cases=case_list(args.mode,args.seed,args.rounds,args.cap,source) if case_override is None else case_override
    if not cases or len(set(c['key'] for c in cases))!=len(cases):
        raise ValueError('The case list must be non-empty with unique keys')
    inputs=''.join(encode(c)+'\n' for c in cases)
    meta={'mode':args.mode,'seed':args.seed,'rounds':args.rounds,'profile':args.profile,'cap':args.cap,
          'cases':len(cases),'hashes':hashes,'inputs_sha256':digest(inputs.encode())}
    if (work/'manifest.json').exists() and load(work/'manifest.json')!=meta:
        raise ValueError('Do not overwrite an existing run with different inputs')
    (work/'manifest.json').write_text(encode(meta),encoding='utf-8')
    (work/'cases.jsonl').write_text(inputs,encoding='utf-8')
    keys=read_completed(work)
    tasks=[c for c in cases if c['key'] not in keys]
    jobs=min(len(tasks),args.jobs)
    if jobs:
        binary=Path(args.godot).resolve() if args.godot else next((ROOT/'.work/godot441').glob('*console.exe'))
        n=max([int(p.stem[5:]) for p in work.glob('batch*.in')]+[-1])+1
        random.Random(args.seed).shuffle(tasks)
        print(work.name, len(cases),'cases',len(tasks),'pending',jobs,'workers',flush=True)
        start=time.monotonic()
        # A difficult siege can dominate a worker for minutes. Dynamically share
        # small campaign chunks; each process still uses its own output and user directory.
        segments=tasks_partition(tasks,jobs,args.mode)
        done_count=0
        with ThreadPoolExecutor(jobs) as ex:
            futures=[ex.submit(invoke,binary,project,work,args.profile,n+j,segment) for j,segment in enumerate(segments)]
            for f in as_completed(futures):
                done_count+=f.result()
                print('completed',done_count,'/',len(tasks),'elapsed',int(time.monotonic()-start),flush=True)
    keys=read_completed(work)
    if set(keys)!={c['key'] for c in cases}: raise RuntimeError("Missing or unknown case")
    with (work/'results.jsonl').open('w',encoding='utf-8') as f:
        for c in cases: f.write(encode({**c,**keys[c['key']]})+'\n')
    print('DONE',work.name, len(keys),flush=True)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('name')
    parser.add_argument('mode',choices=['duel','swap','mixed','kings','promotion','budget','neutral',*WAR_MODES])
    parser.add_argument('--seed',type=int,default=20261225)
    parser.add_argument('--profile',default='original')
    parser.add_argument('--rounds',type=int,default=1)
    parser.add_argument('--jobs',type=int,default=3)
    parser.add_argument('--cap',type=int)
    parser.add_argument('--godot')
    args=parser.parse_args()
    if args.cap is None: args.cap=100 if args.mode in MAP_MODES+REGIONAL_MODES else 150
    if not 1<=args.jobs<=12 or args.rounds<1 or not 1<=args.cap<=1000: parser.error('invalid limits')
    run(args)


if __name__=='__main__':
    main()
