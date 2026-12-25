"""Synthetic runner records. No solver, installed game or completed run required."""
from copy import deepcopy
from collections import Counter
from io import BytesIO
import json
import unittest
from unittest.mock import Mock

if __package__:
    from . import continent_audit as audit
else:
    import continent_audit as audit


def design(blocks=1, mode="continent", cap=100):
    meta = dict(seed=123, mode=mode, rounds=blocks, cap=cap, cases=16 * blocks, profile="test")
    cases = [dict(key=f"{mode}-{i}-{s}-{f}", rep=i, mode="war", topology=mode,
                  seats=s, first=f, map_seed=0 if mode in audit.LEGACY else 400 + i,
                  seed=888 + i, limit=cap)
             for i in range(blocks) for s, f in sorted(audit.CELLS)]
    return meta, cases


def outcome(case, winner=-1, scenario="idle"):
    """Make small internally consistent traces, without modeling AI or combat."""
    mode = case["topology"]
    legacy = mode in audit.LEGACY
    starts = [0, 4, 19, 15] if legacy else [0, 6, 12, 18]
    owners = [-1] * (20 if legacy else 24)
    for s, city in enumerate(starts):
        owners[city] = s
    attempt = int(mode == "continent")
    road = "legacy" if legacy else audit.ROADS[case["map_seed"] % 4] if attempt else "AB"
    rules = {"legacy20": "legacy-120", "formula20": "control-20-150-80"}.get(mode, "continent-150-80")
    result = "unified" if winner >= 0 else "battle_timeout" if scenario == "timeout" else "round_limit"
    targets = [i for i, owner in enumerate(owners) if owner != winner]
    end = len(targets) if winner >= 0 else (0 if scenario == "timeout" else case["limit"])
    v = [3, starts[winner], winner] if winner >= 0 else []
    history, supply, trace, dead = [], [], [], []
    costs, defenses, holds = [0] * 4, [0] * 4, [0] * 4
    order = [(case["first"] + j) % 4 for j in range(4)]
    stale = longest = 0

    def attack(side, city, outcome=0):
        d = owners[city]
        if d >= 0:
            defenses[d] += 1
            holds[d] += outcome != 0
        cost = 10 + side
        costs[side] += cost
        trace.append([turn, side, d, city, outcome, 20, int(outcome == 0), int(outcome == 1),
                      600, 310, 4, 2, 0, 1, cost, 100, 0])
        if not outcome:
            owners[city] = side
            if d >= 0 and d not in owners:
                dead.append([turn, d])

    for turn in range(1, max(end, 1) + 1):
        if winner >= 0:
            attack(winner, targets[turn - 1])
        elif scenario == "focus" and turn in (1, 21):
            attack(order[0], starts[order[2]], 1)
            attack(order[1], starts[order[2]], 2)
        elif scenario == "loop" and turn <= 11:
            attack(order[0], 1 if turn % 2 else 2)
            attack(order[1], 2 if turn % 2 else 1)
        elif scenario == "timeout":
            attack(order[0], 1)
            break
        lands = [owners.count(i) for i in range(4)]
        base = history[-3]["lands"] if turn > 3 else [1] * 4
        stale = stale + 1 if history and history[-1]["lands"] == lands else 0
        longest = max(longest, stale)
        history.append(dict(cycle=turn, lands=lands, threat=[0] * 4,
                            five=[int(i == winner and turn >= 3) for i in range(4)],
                            net=[a - b for a, b in zip(lands, base)]))
        supply.append(costs.copy())
    return dict(key=case["key"], n=len(owners), map=owners, map_version=int(not legacy),
                attempt=attempt, variant=road, rules_id=rules,
                map_id=f"{case['map_seed'] if attempt else 0:016x}",
                round=end, result=result, winner=winner, history=history, trace=trace, fights=len(trace),
                draws=sum(t[4] == 2 for t in trace), battle_ticks=len(trace) * 20, dead=dead,
                first_five_rounds=[h["lands"] for h in history[:5]], first_v=v, five=3 if v else -1,
                stale=longest, supply_history=supply, supply=costs, income=[1000] * 4,
                economy=[[1300 - costs[i], 0, 0, 0, defenses[i], holds[i]] for i in range(4)])


def batch(blocks, mode="continent", won=True):
    meta, cases = design(blocks, mode)
    rows = []
    for case in reversed(cases):
        second = (case["first"] + 1) % 4
        winner = second if won and case["seats"][second] == "H" else -1
        rows.append(outcome(case, winner))
    return audit.assemble(mode, meta, audit.plan(meta, cases), rows, True)


class ContinentAudit(unittest.TestCase):
    def test_crossing_and_denominators(self):
        d = audit.report(batch(12), draws=80, boards=True)
        self.assertTrue(d["screening_192"])
        self.assertEqual(d["results"], dict(unified=48, round_limit=144, battle_timeout=0))
        self.assertEqual(d["race"]["H"]["rate"], .25)
        self.assertEqual(d["order"]["2"]["wins"], 48)
        self.assertEqual(d["seat"]["SW"]["wins"], 12)
        self.assertEqual(d["seat"]["NW"]["ci95"], [1/16, 1/16])
        self.assertEqual(d["first_v"], dict(absent=144, round_p50=3))
        self.assertEqual(d["race"]["H"]["first_v"], 48)
        self.assertEqual(d["first_five_n"], [192] * 5)
        self.assertEqual(d["race"]["H"]["lands"], [1.25, 1.5, 1.75, 2, 2.25])
        self.assertEqual(d["bootstrap"]["strata"], dict.fromkeys(audit.ROADS, 3))
        self.assertEqual(d["roads"]["BX"]["n"], 48)
        self.assertEqual(len(d["boards"]), 12)
        json.dumps(d, allow_nan=False)

    def test_invalid_design(self):
        for field, value in (("seed", 1), ("seats", "HUOE"), ("first", 1), ("map_seed", 0)):
            with self.subTest(field=field), self.assertRaises(ValueError):
                meta, cases = design()
                cases[0][field] = value
                audit.plan(meta, cases)
        meta, cases = design(4)
        for c in cases[:16]:
            c["map_seed"] = 405  # unique, but generates a second XY and no AB
        tasks = audit.plan(meta, cases)
        with self.assertRaisesRegex(ValueError, "unbalanced"):
            audit.assemble("bad", meta, tasks, map(outcome, cases[::16]), False)

    def test_case_and_board_checks(self):
        meta, cases = design()
        tasks = audit.plan(meta, cases)
        x, y = map(outcome, cases[:2])
        for bad in (x, dict(y, key="unknown"), dict(y, first=0), dict(y, map_id="changed"),
                    dict(y, variant="BX"), dict(y, winner=0), dict(y, round=99)):
            with self.subTest(error=bad["key"]), self.assertRaises(ValueError):
                audit.assemble("bad", meta, tasks, [x, bad], False)

    def test_unmerged_incomplete_and_timeout(self):
        meta, cases = design()
        tasks = audit.plan(meta, cases)
        rows = [outcome(c, scenario=s) for c, s in zip(cases, ("timeout", "focus", "loop", "idle"))]
        b = audit.assemble("partial", meta, tasks, rows, False)
        d = audit.report(b)
        self.assertFalse(d["complete"])
        self.assertIsNone(d["bootstrap"])
        self.assertEqual((d["n"], d["expected"]), (4, 16))
        self.assertEqual(d["results"]["battle_timeout"], 1)
        self.assertEqual(d["first_five_n"], [3] * 5)
        self.assertEqual(d["early"]["focused_seat_rounds"], 1)
        self.assertEqual(d["events"]["loop"]["n"], 1)
        self.assertEqual(d["events"]["periodic"]["n"], 1)
        self.assertEqual(d["exchanges"]["repeat_flips"], 18)
        ex = d["exchanges"]["examples"][0]
        self.assertEqual(ex["rounds"], [2, 11])
        self.assertEqual(ex["period"], 2)
        self.assertEqual(ex["supply_range"], 10)
        self.assertEqual(sum(n for _, n in ex["conquests"]), 20)
        empty = audit.report(audit.assemble("none", meta, tasks, [], False))
        self.assertIsNone(empty["seat"]["NE"]["rate"])
        self.assertIsNone(empty["first_v"]["round_p50"])
        file = Mock()
        file.open.return_value = BytesIO(b'{"x":1}\n{"y":"\xe9')
        self.assertEqual(list(audit.records(file, live=True)), [dict(x=1)])

    def test_targeted_retest(self):
        meta, cases = design(12)
        selected = cases[7::16]
        meta["cases"] = len(selected)
        with self.assertRaisesRegex(ValueError, "incomplete design"):
            audit.plan(meta, selected)
        b = audit.assemble("targeted", meta, audit.plan(meta, selected, subset=True),
                           map(outcome, selected), True)
        d = audit.report(b, boards=True)
        self.assertTrue(d["merged"] and d["subset"])
        self.assertFalse(d["complete"] or d["screening_192"])
        self.assertEqual((d["n"], d["expected"], d["complete_blocks"]), (12, 12, 0))
        self.assertIsNone(audit.paired(b, b)["bootstrap"])

    def test_periodic_conquests_with_fluctuating_counts(self):
        # Two castles exchanged on separate rounds. The idle phase belongs to the pattern.
        period = [[(1, 0, 3)], [(0, 1, 9)], [], [(0, 1, 3)], [(1, 0, 9)]]
        self.assertEqual(audit.periodic([[(3, 1, 4)]] + period * 3), (2, 16, 5))
        self.assertIsNone(audit.periodic(period * 2))
        self.assertIsNone(audit.periodic([[]] * 100))

    def test_sites_and_fees(self):
        meta, cases = design(2, "example24")
        tasks = audit.plan(meta, cases)
        rows = [dict(outcome(c), site_id=f"{c['rep']:016x}", site_fees=[80, 0, 0, 0]) for c in cases]
        for row in rows:
            row["economy"][0][0] -= 80
        a = audit.assemble("a", meta, tasks, rows, True)
        self.assertEqual(audit.paired(a, a, draws=0)["site_ids_checked"], 2)
        b = audit.assemble("b", meta, tasks, [dict(row, site_id="b" * 16) for row in rows], True)
        with self.assertRaisesRegex(ValueError, "site_id"):
            audit.paired(a, b)
        with self.assertRaisesRegex(ValueError, "within block"):
            audit.assemble("bad", meta, tasks, [dict(rows[0], site_id="a" * 16), rows[1]], False)
        with self.assertRaisesRegex(ValueError, "ledger"):
            audit.assemble("bad", meta, tasks, [dict(rows[0], site_fees=[0] * 4)], False)
        self.assertEqual(audit.paired(a, batch(2), contrast=True)["site_ids_checked"], 0)

    def test_stratified_resampling(self):
        groups = {"AB": [Counter(unified=16), Counter()], "AY": [Counter(unified=16)] * 2}
        _, intervals = audit.bootstrap(groups, 250, 123)
        self.assertEqual(intervals["unified"], [.5, 1.0])
        self.assertEqual(intervals, audit.bootstrap(groups, 250, 123)[1])

    def test_replay(self):
        meta, cases = design()
        q = {**cases[0], **outcome(cases[0], 0)}
        for corrupt in (lambda r: r["trace"][0].__setitem__(2, 3),
                        lambda r: r["trace"][0].__setitem__(14, 300),
                        lambda r: r["history"][10]["net"].__setitem__(0, 100),
                        lambda r: r["first_v"].__setitem__(2, 3),
                        lambda r: r["map"].__setitem__(0, -1),
                        lambda r: r["economy"][0].__setitem__(0, 0)):
            invalid = deepcopy(q)
            corrupt(invalid)
            with self.assertRaises(ValueError):
                audit.inspect(invalid)

    def test_paired_deltas_and_controls(self):
        a, b = batch(8), batch(8, won=False)
        d = audit.paired(a, b, draws=40)
        self.assertEqual(d["lost_unified"], 32)
        self.assertEqual(d["metrics"]["race_H"]["ci95"], [-.25, -.25])
        self.assertEqual(d["metrics"]["unified"]["delta"], -.25)
        self.assertEqual(audit.paired(a, a, draws=40)["metrics"]["unified"]["ci95"], [0, 0])
        legacy, formula = batch(3, "legacy20"), batch(3, "formula20")
        self.assertTrue(audit.paired(legacy, formula, contrast=True, draws=10)["same_board"])
        with self.assertRaises(ValueError):
            audit.paired(legacy, formula)
        example = batch(3, "example24")
        d = audit.paired(example, a, contrast=True)
        self.assertEqual((d["n"], d["unpaired_planned"]), (48, [0, 80]))
        self.assertIsNone(d["bootstrap"])  # one random map in each represented stratum
        b.boards[0] = b.boards[0]._replace(map_id="bad")
        with self.assertRaisesRegex(ValueError, "map_id"):
            audit.paired(a, b)
        example.tasks[0, "HOUE", 0]["seed"] += 1
        with self.assertRaisesRegex(ValueError, "seed"):
            audit.paired(example, a, contrast=True)


if __name__ == "__main__":
    unittest.main()
