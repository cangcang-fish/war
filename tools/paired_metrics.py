"""Paired stage-eight diagnostics. Only the Godot runner generates outcomes."""
from collections import Counter, defaultdict
from pathlib import Path
import itertools
import math
import statistics as st

from balance_stats import (ROSTER, RACES, SIDES, mean, median, mixed, get_unit, quality, scored,
                           load, war, summary, percentile, higher_tier, wilson)
from run_balance import WAR_MODES
from war_audit import audit


def attributes(profile,folder):
    config=load(folder/'profiles'/(profile+'.json'))
    prefix=folder/'baseline' if profile=='original' else folder
    base=load(prefix/'units.json')+load(prefix/'kings.json')
    result={}
    for unit in base:
        data={**unit,**config['units'].get(unit['id'],{})}
        data['damage']=config.get('damage',1.)*data.get('damage',1.)
        result[unit['id']]=data
    return result


def check_pairs(first,second):
    if len(first)!=len(second): raise ValueError('different sample sizes')
    for x,y in zip(first,second):
        for key in ('mode','key','seed','seats','tier','armies','rep','kings','formation','limit',
                    'budget','players','topology','map_version','map_seed','map_id','site_id','first','attempt',
                    'variant','n','rules_id'):
            if x.get(key)!=y.get(key): raise ValueError(f'{x["key"]} differs at {key}')


def paired_interval(items):
    """Stratified paired mean contrast with sampling variance at the block level.

    Each observation is (stratum, control score, intervention score). This never
    uses the two sides of a mirrored battle as independent observations.
    """
    groups=defaultdict(list)
    for key,a,b in items: groups[key].append(b-a)
    n=len(items)
    if not n: return dict(n=0,delta=None,interval=None)
    dif=mean(b-a for key,a,b in items)
    variance=0.
    for vector in groups.values():
        if len(vector)<2: return dict(n=n,delta=dif,interval=None)
        variance+=st.variance(vector)*len(vector)/(n*n)
    width=1.96*math.sqrt(variance)
    return dict(n=n,delta=dif,interval=[max(-1.,dif-width),min(1.,dif+width)])


def matched_team_blocks(control,trial):
    """Cluster the six race combinations sharing each repetition."""
    diff={c:defaultdict(list) for c in SIDES}
    for q,r in zip(control,trial):
        x,_,t=scored(q)
        y,_,u=scored(r)
        if min(len(t),len(u))<2: continue
        index=-1 if q['mode']=='kings' else 0
        a,b=[army[index][0][0] for army in q['armies']]
        key=(q['rep'],q['kings'],q['formation'])
        diff[a][key].append((x,y))
        diff[b][key].append((1-x,1-y))
    out={}
    for race,blocks in diff.items():
        samples=[]
        for (rep,king,formation),group in blocks.items():
            if len(group)!=3: continue
            samples.append(((king,formation),mean(z[0] for z in group),mean(z[1] for z in group)))
        out[race]=paired_interval(samples)
    return out


def campaign_detail(rows):
    stats=war(rows)
    clustered=any('topology' in q for q in rows)
    extra=audit(rows)
    n=len(rows)
    stats['audit']=extra
    stats['median_rounds_capped']=median(q['round'] for q in rows)
    stats['completion_share']=stats['finished']/max(1,n)
    stats['completion_ci']=None if clustered else wilson(stats['finished'],n)
    stats['no_tier_v']=sum(q['five']<0 for q in rows)
    stats['last_turns']=percentile([q['round'] for q in rows if q['result']=='unified'],.9)
    stats['corners']=[dict(wins=w,rate=w/max(1,n),ci=None if clustered else wilson(w,n)) for w in stats['corner_wins']]
    stats['total_income']=sum(sum(q['income']) for q in rows)
    stats['total_supply']=sum(sum(q['supply']) for q in rows)
    stats['total_recruit']=sum(sum(z[1] for z in q['economy']) for q in rows if 'economy' in q)
    stats['total_upgrade']=sum(sum(z[2] for z in q['economy']) for q in rows if 'economy' in q)
    stats['total_site']=sum(sum(q.get('site_fees',[])) for q in rows)
    stats['stationed']=sum(sum(z[3] for z in q['economy']) for q in rows if 'economy' in q)
    stats['total_played']=sum(q['battle_ticks'] for q in rows)/20
    totals=Counter()
    uses=Counter()
    for q in rows:
        totals.update(q['purchases'])
        uses.update(q['used'])
    stats['purchases']=dict(totals)
    stats['deployments']=dict(uses)
    stats['attack_matrix']=[[sum(1 for q in rows for t in q['trace']
                                     if t[2]>=0 and q['seats'][t[1]]==a and q['seats'][t[2]]==b)
                              for b in SIDES] for a in SIDES]
    # N01 to N11 are a separate roster. The last digit does not encode rank.
    for label,table in [('deployed',uses),('purchased',totals)]:
        stats[label+'_tiers']=[sum(v for k,v in table.items() if k in ROSTER and ROSTER[k]['tier']==t)
                                for t in range(1,6)]
        stats[label+'_neutrals']=sum(v for k,v in table.items() if k.startswith('N'))
    stats['no_neutral_median']=median(t[5]/20 for q in rows for t in q['trace'] if t[2]>=0)
    stats['neutral_median']=median(t[5]/20 for q in rows for t in q['trace'] if t[2]<0)
    stats['ties']=sum(q['draws'] for q in rows)
    return stats


def match_campaigns(a,b):
    check_pairs(a,b)
    def wins(q,r):
        if r=='done': return int(q['winner']!=-1)
        return int(q['winner']==q['seats'].index(r))
    result={}
    for race in list(SIDES)+['done']:
        blocks=defaultdict(list)
        for x,y in zip(a,b):
            if race!='done' and race not in x['seats'][:x.get('players',4)]: continue
            if 'topology' in x:
                key=(x.get('variant',''),x['rep'],x['seed'],x['map_seed'])
            else:
                key=(x['seats'],x['key'])
            blocks[key].append((wins(x,race),wins(y,race)))
        if len({len(v) for v in blocks.values()})>1:
            raise ValueError('Incomplete campaign blocks. Use --partial in the map audit.')
        result[race]=paired_interval([(key[0],mean(i for i,_ in pairs),mean(j for _,j in pairs))
                                      for key,pairs in blocks.items()])
        result[race]['games']=sum(map(len,blocks.values()))
    result['flipped']=sum(min(q['winner'],r['winner'])>=0 and q['winner']!=r['winner'] for q,r in zip(a,b))
    result['control_only']=sum(q['winner']>=0 and r['winner']<0 for q,r in zip(a,b))
    result['trial_only']=sum(q['winner']<0 and r['winner']>=0 for q,r in zip(a,b))
    result['neither']=sum(q['winner']<0 and r['winner']<0 for q,r in zip(a,b))
    result['finished_both']=sum(q['winner']>=0 and r['winner']>=0 for q,r in zip(a,b))
    return result


def battle_detail(rows):
    stats=summary(rows)
    played=[b for q in rows for b in q['b'] if b[0]>=0]
    stats['pairs']=len(rows)
    stats['excluded_pairs']=sum(any(b[0]<0 for b in q['b']) for q in rows)
    stats['played_games']=len(played)
    stats['left_rate']=mean(b[0]==0 for b in played)
    stats['time_p50']=median(b[1]/20 for b in played)
    stats['mean_alive']=mean(b[2]+b[3] for b in played)
    if rows[0]['mode']=='duel':
        data=get_unit(rows)
        stats['tiers']={i:quality({k:v for k,v in data.items() if int(k[2])==i}) for i in range(1,6)}
    if rows[0]['mode']=='mixed':
        groups=defaultdict(list)
        for q in rows: groups[(int(q['kings']),q['formation'])].append(q)
        stats['segments']={f'{k[0]}-{k[1]}':{race:z['score'] for race,z in mixed(v)['teams'].items()}
                           for k,v in sorted(groups.items())}
    if rows[0]['mode']=='budget':
        stats['segments']={f:higher_tier([q for q in rows if q['rep']%2==f])['higher'] for f in (0,1)}
    return stats


def per_unit(duel,swap,profiles):
    d=[get_unit(x) for x in duel]
    s=[get_unit(x) for x in swap]
    if any(set(data)!=set(ROSTER) for data in d+s): raise ValueError('One or more forms were never played')
    band=[]
    for sample in duel:
        band.append([get_unit([q for q in sample if q['rep']%3==i]) for i in range(3)])
    profiles=list(profiles)
    units=[]
    for code,u in sorted(ROSTER.items()):
        item={k:u[k] for k in ('id','name','line','race','role','tier','price','count','skill','behavior','next')}
        item['arms']=[]
        for i,defs in enumerate(profiles):
            w=d[i][code]
            z=s[i][code]
            ops=sorted(w['opponents_score'].items(),key=lambda t:(t[1],t[0]))
            values={k:defs[code][k] for k in ('hp','atk','armor','interval','speed','range','damage')}
            item['arms'].append(dict(stats=values,duel={k:v for k,v in w.items() if k!='opponents_score'},
                     support={k:v for k,v in z.items() if k!='opponents_score'},
                     band=[sample[code]['score'] for sample in band[i]],
                     strongest=ops[-1],weakest=ops[0],opponents=dict(ops)))
        units.append(item)
    return units


def analyse(data,profiles):
    results={}
    for mode,(a,b) in data.items():
        check_pairs(a,b)
        details=campaign_detail if mode in WAR_MODES else battle_detail
        result={'old':details(a),'new':details(b)}
        if mode in WAR_MODES:
            result['paired']=match_campaigns(a,b)
        elif mode in ['mixed','kings']:
            result['paired']=matched_team_blocks(a,b)
        elif mode=='budget':
            result['paired']={}
            for t in range(1,5):
                result['paired'][t]=paired_interval([(x['rep']%2,1-scored(x)[0],1-scored(y)[0]) for x,y in zip(a,b)
                    if x['tier']==t and len(scored(x)[2])==2 and len(scored(y)[2])==2])
        results[mode]=result
    if 'duel' in data and 'swap' in data:
        results['units']=per_unit(data['duel'],data['swap'],profiles)
    return results
