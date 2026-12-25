import copy
import unittest
from extend_campaign import compare_prefix


class Extensions(unittest.TestCase):
    def setUp(self):
        self.base=dict(key='capped',seed=777,seats='HUOE',first=1,map_seed=9,n=48,map_id='board',map_version=2,
                       site_id='sites',variant='AF',attempt=1,rules_id='rules',limit=2,round=2,
                       history=[dict(cycle=1),dict(cycle=2)],trace=[[1,0],[1,1],[2,1]],supply_history=[[1],[2]],dead=[])
        self.extended=copy.deepcopy(self.base)
        self.extended.update(limit=4,round=3,dead=[[3,0]])
        self.extended['trace'].append([3,1])
        self.extended['history'].append(dict(cycle=3))
        self.extended['supply_history'].append([3])

    def test_longer_preserves_prior(self):
        compare_prefix(self.base,self.extended)

    def test_reroll_or_different_horizon(self):
        for k,v in [('seed',773),('site_id','new'),('first',0),('round',2),('variant','EF')]:
            with self.subTest(name=k),self.assertRaises(ValueError):
                compare_prefix(self.base,{**self.extended,k:v})

    def test_altered_early_events(self):
        for k,v in [('dead',[[2,0]]),('history',[dict(cycle=2)]),('supply_history',[[1],[9],[3]]),
                    ('trace',[[1,0],[1,1],[2,1],[2,3]])]:
            with self.subTest(name=k),self.assertRaisesRegex(ValueError,k):
                compare_prefix(self.base,{**self.extended,k:v})


if __name__=='__main__':
    unittest.main()
