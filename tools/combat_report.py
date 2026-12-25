"""Matched mirrored battle results for the first release. No combat is approximated here."""
from collections import Counter, defaultdict
import json
from balance_stats import ROSTER, SIDES, mean, scored, get_unit, quality, mixed
from paired_metrics import (check_pairs, matched_team_blocks, attributes, battle_detail,
                            paired_interval, per_unit)
import run_balance as rb
import validate_release as vr


def matched(control,trial):
    """Reject both halves and both profiles when a mirrored pair contains a timeout."""
    check_pairs(control,trial)
    c,t=[],[]
    skipped=[]
    for x,y in zip(control,trial):
        if any(a[0]<0 for a in x['b']+y['b']):
            skipped.append(x['key'])
        else:
            c.append(x)
            t.append(y)
    return c,t,skipped


def paired_unit_changes(control,trial,mode):
    # Every row contains two mirrored outcomes. Different lane bands are
    # intentionally stratified for duels, with repeated draws per opponent.
    rows=defaultdict(list)
    for x,y in zip(control,trial):
        a,b=[army[0][0] for army in x['armies']]
        old=scored(x)[0]
        new=scored(y)[0]
        key=x['rep']%3 if mode=='duel' else 0
        rows[a].append(((key,b) if mode=='duel' else 0,old,new))
        rows[b].append(((key,a) if mode=='duel' else 0,1-old,1-new))
    return {key:paired_interval(values) for key,values in rows.items()}


def presentation(rows,definitions):
    stats=battle_detail(rows)
    mode=rows[0]['mode']
    outcomes=Counter(b[0] for q in rows for b in q['b'])
    stats['left_wins']=outcomes[0]
    stats['right_wins']=outcomes[1]
    stats['orientation_sensitive']=sum(q['b'][0][0]==q['b'][1][0] and q['b'][0][0] in [0,1] for q in rows)
    if mode in ('mixed','kings'):
        stats['formations']={}
        for idx in (0,1):
            group=[q for q in rows if q['formation']==idx]
            if group:
                stats['formations'][idx]={k:t['score'] for k,t in mixed(group)['teams'].items()}
    if mode in ('duel','swap'):
        units=get_unit(rows)
        stats['by_type']={}
        for key,fn in [('melee',lambda u:u['range']<2),('ranged',lambda u:u['range']>=2)]:
            group=[t for k,t in units.items() if fn(definitions[k])]
            stats['by_type'][key]=dict(n=len(group),mean_score=mean(t['score'] for t in group))
        stats['tiers']={i:quality({k:v for k,v in units.items() if ROSTER[k]['tier']==i}) for i in range(1,6)}
    if mode=='promotion':
        paths=defaultdict(list)
        for r in rows:
            lower,higher=[army[0][0] for army in r['armies']]
            if definitions[lower]['next']!=higher: raise ValueError('Incorrect upgrade')
            paths[lower].append(1-scored(r)[0])
        stats['upgrade_score']={k:mean(v) for k,v in paths.items()}
    return stats


def units_report(data,defs):
    rows=per_unit(data['duel'],data['swap'],defs)
    duels=paired_unit_changes(*data['duel'],'duel')
    swaps=paired_unit_changes(*data['swap'],'swap')
    for item in rows:
        code=item['id']
        item['paired']={'duel':duels[code],'support':swaps[code]}
        for arm in item['arms']:
            arm['flag']=[k for k in ('duel','support') if not .3<=arm[k]['score']<=.7]
    return rows


def summarise(raw,defs):
    if set(raw)!=set(vr.BATTLES): raise ValueError('Expected six battle families and the separate neutral sample')
    results={}
    keep={}
    for mode,(control,trial) in raw.items():
        a,b,skipped=matched(control,trial)
        if not a: raise ValueError('No matched pairs in '+mode)
        keep[mode]=a,b
        info=dict(planned=len(control)*2,matched=len(a)*2,excluded=skipped,
                  timeouts=[sum(g[0]<0 for q in rows for g in q['b']) for rows in (control,trial)],
                  original=presentation(a,defs[0]),candidate=presentation(b,defs[1]))
        if mode in ('mixed','kings'):
            info['paired']=matched_team_blocks(a,b)
        if mode=='budget':
            info['paired']={t:paired_interval([(x['rep']%2,1-scored(x)[0],1-scored(y)[0])
                                             for x,y in zip(a,b) if x['tier']==t]) for t in range(1,5)}
        if mode=='neutral':
            groups=defaultdict(list)
            for x,y in zip(a,b):
                groups[x['armies'][0][0][0]].append((x['armies'][1][0][0],scored(x)[0],scored(y)[0]))
            info['paired']={code:paired_interval(samples) for code,samples in sorted(groups.items())}
        results[mode]=info
    units=units_report(keep,defs)
    results['all']=dict(planned=sum(results[k]['planned'] for k in vr.BATTLES),
                        matched=sum(results[k]['matched'] for k in vr.BATTLES),
                        core_planned=sum(results[k]['planned'] for k in vr.BATTLES if k!='neutral'),
                        timeouts=[sum(results[k]['timeouts'][j] for k in vr.BATTLES) for j in range(2)])
    results['units']=units
    results['kings_stats']={r:[{k:d[r+'K'][k] for k in ['name','hp','atk','armor','speed','range','interval','damage']}
                                for d in defs] for r in SIDES}
    return results


def collect(prefix,profile='v1',plan=vr.SPEC):
    source=vr.source_dir(prefix)/'sim'/'data'
    # Do not silently use a different roster from the mutable working tree.
    if ROSTER!={u['id']:u for u in rb.load(source/'baseline/units.json')}:
        raise ValueError('Frozen and analysis rosters differ')
    defs=[attributes(p,source) for p in ('original',profile)]
    raw={mode:vr.paired(prefix,mode,profile,plan=plan) for mode in vr.BATTLES}
    result=summarise(raw,defs)
    for mode in vr.BATTLES:
        result[mode]['seed']=plan[mode]['seed']
        result[mode]['rounds']=plan[mode]['rounds']
    return result


if __name__=='__main__':
    import argparse
    cli=argparse.ArgumentParser()
    cli.add_argument('prefix')
    cli.add_argument('--profile',default='v1')
    result=collect(**vars(cli.parse_args()))
    print(json.dumps(result,ensure_ascii=False,separators=(',',':'),allow_nan=False))
