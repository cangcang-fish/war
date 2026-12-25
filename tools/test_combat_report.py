"""The reporting fixtures are synthetic. No frozen release output is read."""
import copy
import json
import unittest

import combat_report as cr
import run_balance as rb
from paired_metrics import attributes


LEFT = [0, 1800, 1, 0, 4000, 0]
RIGHT = [1, 1600, 0, 1, 0, 5000]
TIE = [2, 1500, 0, 0, 0, 0]
TIMEOUT = [-1, 6000, 1, 1, 300, 2000]


def fixtures(mode, rounds=1, results=(LEFT, RIGHT)):
    items = rb.case_list(mode, 11112321, rounds, 100)
    return [dict(x, b=list(results)) for x in items]


class CombatReportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.defs = attributes('original', rb.GAME/'data')

    def test_both_versions_and_directions_excluded(self):
        base = fixtures('swap')[:4]
        trial = copy.deepcopy(base)
        base[1]['b'][1] = TIMEOUT
        trial[2]['b'][0] = TIMEOUT
        base[3]['b'][0] = trial[3]['b'][1] = TIMEOUT
        a, b, skipped = cr.matched(base, trial)
        self.assertEqual(a, [base[0]])
        self.assertEqual(b, [trial[0]])
        self.assertEqual(skipped, [row['key'] for row in base[1:]])

    def test_reject_army_or_case_mismatch(self):
        rows = fixtures('mixed')[:3]
        other = copy.deepcopy(rows)
        other[0]['armies'][0].reverse()
        with self.assertRaisesRegex(ValueError, 'armies'):
            cr.matched(rows, other)
        with self.assertRaisesRegex(ValueError, 'key'):
            cr.matched(rows, rows[::-1])

    def test_one_pair_is_one_observation(self):
        old = fixtures('duel')[:1]
        new = [dict(old[0], b=[TIE, LEFT])]
        a, b = (side[0][0] for side in old[0]['armies'])
        result = cr.paired_unit_changes(old, new, 'duel')
        self.assertEqual(result[a], dict(n=1, delta=-.75, interval=None))
        self.assertEqual(result[b], dict(n=1, delta=.75, interval=None))

    def test_side_bias_and_draws_are_independent(self):
        games = fixtures('mixed')[:4]
        games[1]['b'] = [RIGHT, RIGHT]
        games[2]['b'] = [LEFT, LEFT]
        games[3]['b'] = [TIE, TIE]
        res = cr.presentation(games, self.defs)
        self.assertEqual((res['left_wins'], res['right_wins'], res['draws']), (3, 3, 2))
        self.assertEqual((res['orientation_sensitive'], res['pairs']), (2, 4))
        self.assertEqual(res['time_p50'], 80.)

    def test_wrong_promotion_is_detected(self):
        games = fixtures('promotion')
        self.assertEqual(len(cr.presentation(games, self.defs)['upgrade_score']), 76)
        games[0]['armies'].reverse()
        with self.assertRaisesRegex(ValueError, 'upgrade'):
            cr.presentation(games, self.defs)

    def test_synthetic_full_coverage_and_neutral_separation(self):
        samples = {}
        for mode in cr.vr.BATTLES:
            data = fixtures(mode, 3 if mode == 'duel' else 2, (TIE, TIE))
            cr.vr.check_battles(data)
            samples[mode] = data, copy.deepcopy(data)
        samples['neutral'][1][0]['b'] = [LEFT, RIGHT]
        res = cr.summarise(samples, [self.defs, self.defs])
        self.assertEqual(len(res['units']), 108)
        self.assertEqual(res['all']['planned']-res['all']['core_planned'], 44)
        self.assertEqual(res['all']['matched'], res['all']['planned'])
        self.assertEqual(res['neutral']['candidate']['forms'], 11)
        self.assertEqual(res['neutral']['paired']['N01']['delta'], .25)
        self.assertEqual(res['promotion']['original']['higher'][1]['score'], .5)
        for u in res['units']:
            self.assertEqual(u['arms'][0]['band'], [.5] * 3)
            self.assertFalse(u['arms'][1]['flag'])
            self.assertEqual(u['paired']['support'], dict(n=2, delta=0., interval=[0., 0.]))
        json.dumps(res, allow_nan=False)

    def test_incomplete_modes_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Expected'):
            cr.summarise({}, [self.defs, self.defs])


if __name__ == '__main__':
    unittest.main()
