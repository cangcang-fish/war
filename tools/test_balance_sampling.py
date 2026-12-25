"""Deterministic case generation, map blocks and mirrored sampling checks."""
from collections import Counter
import copy
import itertools
import random
import unittest

from run_balance import SIDES, GAME, balanced_draw, case_list, load
from paired_metrics import check_pairs, match_campaigns, paired_interval


class SamplingTests(unittest.TestCase):
    def test_uniform_draw_even_when_deck_rolls_over(self):
        r=random.Random(3847)
        for n in (8,16,20,32):
            deck=list(range(n))
            for take in (1,3,5,8):
                left=[]
                hist=Counter({k:0 for k in deck})
                for _ in range(141):
                    crowd=balanced_draw(r,left,deck,take)
                    self.assertEqual(len(set(crowd)),take)
                    hist.update(crowd)
                    self.assertLessEqual(max(hist.values())-min(hist.values()),1)
        with self.assertRaises(ValueError): balanced_draw(r,[],deck,35)

    def test_kings(self):
        batch=case_list('kings',5921464,119,100)
        self.assertEqual(119*6,len(batch))
        for offset in range(0,len(batch),6):
            team=batch[offset]['armies'][0]
            for case in batch[offset:offset+6]:
                for army in case['armies']:
                    self.assertEqual(team[:-1],army[:-1])
                    self.assertEqual(team[-1][1],army[-1][1])
                    self.assertEqual(len(set(y for x,y in army)),len(army))
                    if case['formation']: self.assertEqual(3,army[-1][1]%8)

    def test_budget(self):
        roster={u['id']:u for u in load(GAME/'data/baseline/units.json')}
        rows=case_list('budget',72345,128,100)
        self.assertEqual(rows,case_list('budget',72345,128,100))
        for t in range(1,5):
            for f in (0,1):
                for j in (0,1):
                    seen=Counter({k:0 for k,u in roster.items() if u['tier']==t+j})
                    for q in rows:
                        if (q['tier'],q['formation'])!=(t,f): continue
                        team=q['armies'][j]
                        seen.update(k for k,_ in team)
                        self.assertEqual(q['budget'],sum(roster[k]['price'] for k,p in team))
                        self.assertEqual(len(team),len({k for k,p in team}))
                        self.assertTrue(all(roster[k]['tier']==t+j for k,p in team))
                        if f:
                            self.assertEqual(min(6,len(team)),sum(p%8==3 for k,p in team))
                    self.assertLessEqual(max(seen.values())-min(seen.values()),1)
                    self.assertGreater(min(seen.values()),0)

    def test_regional_opponents_and_orientations(self):
        for n in (2,3,4):
            rows=case_list('regional'+str(n),5389471,12,100)
            counts=Counter((q['seats'][:n],q['first']) for q in rows)
            expected={(''.join(seq),first) for seq in itertools.permutations(SIDES,n) for first in range(n)}
            self.assertEqual(set(counts),expected)
            self.assertEqual(set(counts.values()),{12 if n==2 else 2})
            for variant in range(4):
                subset=[q['seats'] for q in rows if q['map_seed']%4==variant and q['first']==0]
                for seat in range(n):
                    self.assertEqual(len(set(s[seat] for s in subset)),4)
                if n==4:
                    for race in SIDES:
                        opposite=[s[(s.index(race)+2)%4] for s in subset]
                        self.assertEqual(Counter(opposite),{r:4 for r in SIDES if r!=race})

    def test_region_cluster_and_outcomes(self):
        for players,per_map in [(2,24),(3,12),(4,16)]:
            a=case_list(f'regional{players}',3571,8,100)
            for i,q in enumerate(a):
                q['winner']=[0,-1,1,-1][i%4]
                q['variant']=q['rep']%4
            b=copy.deepcopy(a)
            for i,q in enumerate(b): q['winner']=[1,0,-1,-1][i%4]
            self.assertEqual(len(a),8*per_map)
            out=match_campaigns(a,b)
            for key in ['trial_only','control_only','neither','flipped','finished_both']:
                self.assertEqual(len(a)//4,out[key])
            self.assertEqual(out['done']['delta'],0.)
            self.assertEqual(out['done']['games'],len(a))
            self.assertEqual(out['done']['n'],8)
            for race in SIDES:
                self.assertEqual(out[race]['games'],len(a)*players//4)
                self.assertEqual(out[race]['n'],8)
            for key in ['topology','players','map_seed','map_version','first','site_id','limit']:
                bad=copy.deepcopy(b)
                bad[-1][key]='invalid'
                with self.assertRaisesRegex(ValueError,key): check_pairs(a,bad)

    def test_no_observations(self):
        self.assertEqual(paired_interval([]),dict(n=0,delta=None,interval=None))
        self.assertEqual(paired_interval([(0,.1,.1)])['interval'],None)

    def test_neutral_peers(self):
        roster={u['id']:u for u in load(GAME/'data/units.json')}
        extra=load(GAME/'data/neutrals.json')['units']
        cases=case_list('neutral',7722021,64,100)
        self.assertEqual(len(cases),11*64)
        for u in extra:
            peers=Counter({k:0 for k,z in roster.items() if z['price']==u['price']
                          and z['tier']==u['tier'] and (z['range']>=2)==(u['range']>=2)})
            seen=set()
            for q in cases:
                a,b=q['armies']
                if a[0][0]!=u['id']: continue
                self.assertEqual(a[0][1],b[0][1])
                self.assertEqual(a[1:],b[1:])
                self.assertIn(b[0][0],peers)
                peers[b[0][0]]+=1
                seen.add((b[0],*sorted(b[1:])))
            self.assertEqual(len(seen),64)
            self.assertLessEqual(max(peers.values())-min(peers.values()),1)


if __name__=='__main__':
    unittest.main()
