"""Re-run capped campaigns from their frozen simulator. No extra games in denominators."""
import argparse
from collections import Counter
import json
from pathlib import Path

import run_balance as rb


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read_lines(path):
    return [json.loads(s) for s in path.read_text(encoding='utf-8').splitlines()]


def select(folder, cap):
    meta=rb.load(folder/'manifest.json')
    require(meta['mode'] in (*rb.MAP_MODES,*rb.REGIONAL_MODES),'Expected versioned campaign run')
    require(meta['cap']<cap<=1000,'Set a longer numerical horizon')
    for name,sha in meta['hashes'].items():
        path=(folder/'sim'/name).resolve()
        require(path.is_relative_to((folder/'sim').resolve()) and rb.digest(path.read_bytes())==sha,'Altered simulator '+name)
    src=folder/'cases.jsonl'
    require(rb.digest(src.read_text(encoding='utf-8').encode())==meta['inputs_sha256'],'Input digest')
    cases=read_lines(src)
    rows=read_lines(folder/'results.jsonl')
    require(len(rows)==len(cases)==meta['cases'],'Missing cases')
    selected=[]
    completed=rb.read_completed(folder)
    for item,row in zip(cases,rows):
        key=item['key']
        require(item['limit']==meta['cap'] and key in completed and row=={**item,**completed[key]},key+' merged data')
        if row['result']=='round_limit':
            require(row['round']==item['limit'] and row['winner']==-1,key+' bad cap')
            selected.append({**item,'limit':cap})
    return meta,rows,selected


def compare_prefix(old,new):
    for k in ('key','seed','seats','first','map_seed','n','map_id','map_version','site_id','variant','attempt','rules_id'):
        require(old[k]==new[k],f"{old['key']} differs at {k}")
    require(new['round']>old['limit'],'Did not extend campaign')
    for k in ('history','trace','supply_history','dead'):
        prefix=new[k][:old['limit']] if k=='supply_history' else [
            entry for entry in new[k] if (entry['cycle'] if k=='history' else entry[0])<=old['limit']]
        require(old[k]==prefix,f"{old['key']} differs at {k}")


def extend(source,name,cap,jobs,godot=None):
    for token in (source,name):
        require(token.replace('-','').replace('_','').isalnum(),'Use simple run names')
    require(name!=source and 1<=jobs<=12,'Name or jobs')
    folder=rb.RUNS/source
    meta,rows,selected=select(folder,cap)
    by_key={}
    if selected:
        engine=godot
        # Formal runs use their frozen Godot engine as well.
        if (folder/'release.json').exists():
            import validate_release as vr
            release=rb.load(folder/'release.json')
            suffix=f"_{meta['mode']}_{meta['profile']}"
            require(source.endswith(suffix),'Release source name')
            root=vr.source_dir(source.removesuffix(suffix))
            plan=rb.load(root/'plan.json')
            lock=vr.verify_lock(root,plan['plan'],plan['candidate'],godot)
            require(release==vr.binding(root,meta['mode'],meta['profile']),'Wrong release binding')
            vr.inspect_arm(root,lock,folder,meta['mode'],meta['profile'],vr.frozen_cases(root,lock,meta['mode']))
            engine=root/'engine'/lock['executable']
        args=argparse.Namespace(name=name,profile=meta['profile'],seed=meta['seed'],mode=meta['mode'],
                                rounds=meta['rounds'],cap=cap,jobs=jobs,godot=engine)
        rb.run(args,case_override=selected,source=folder/'sim')
        out=rb.RUNS/name
        require(rb.load(out/'manifest.json')['hashes']==meta['hashes'],'Simulation hashes differ')
        by_key={r['key']:r for r in read_lines(out/'results.jsonl')}
        require(set(by_key)=={r['key'] for r in selected},'Extension case keys')
    for row in rows:
        if row['key'] in by_key:
            compare_prefix(row,by_key[row['key']])
    revised=[by_key.get(r['key'],r) for r in rows]
    wins=Counter(r['seats'][r['winner']] for r in revised if r['winner']>=0)
    info=dict(source=source,old_limit=meta['cap'],new_limit=cap,original_n=len(rows),
              selected=len(by_key),prefix_verified=len(by_key),newly_unified=sum(r['winner']>=0 for r in by_key.values()),
              unfinished=len(rows)-sum(wins.values()),wins=wins,
              reasons=Counter(r['result'] for r in revised),resolved_rounds=[r['round'] for r in by_key.values() if r['winner']>=0])
    if selected:
        (rb.RUNS/name/'extension.json').write_text(rb.encode(info)+'\n',encoding='utf-8')
    print(info,flush=True)
    return info


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source')
    p.add_argument('name')
    p.add_argument('--cap',type=int,default=180)
    p.add_argument('--jobs',type=int,default=2)
    p.add_argument('--godot',type=Path)
    extend(**vars(p.parse_args()))
