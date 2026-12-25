"""Synthetic report checks. These tests never open release prefixes or run Godot."""
from dataclasses import replace
import json
from types import SimpleNamespace
import unittest
from unittest.mock import patch

if __package__:
    from . import campaign_report as report
    from . import test_continent_audit as old, test_regional_audit as new
else:
    import campaign_report as report
    import test_continent_audit as old
    import test_regional_audit as new

ca, ra = report.ca, report.ra


def sample(p=4, blocks=1, repeat=False, won=False, profile="original", cap=2, varied=False):
    meta, cases = new.design(p, blocks, cap=cap, varied=varied)
    meta.update(seed=12 if repeat else 11, profile=profile, hashes={"core/world.gd": "same"})
    rows = []
    for c in cases:
        if repeat:
            c["seed"] += 10000
            c["map_seed"] += 10000
        rows.append(new.outcome(c, new.conquest(c, 0) if won else None))
    batch = ra.assemble(profile + str(repeat), meta, ra.plan(meta, cases), rows, True)
    batch.snapshot_verified = True
    return batch


def control(mode, focus=False):
    meta, cases = old.design(blocks=1, mode=mode, cap=22)
    outputs = [old.outcome(c, scenario="focus" if focus else "idle") for c in cases]
    return ca.assemble(mode, meta, ca.plan(meta, cases), outputs, True)


class CampaignReport(unittest.TestCase):
    def test_all_modes_and_paired_map_bootstrap(self):
        # Each primary map has trial - control = +1. Each repeat map has -1.
        # A row-level resample would produce falsely narrow intervals, while
        # stratifying by plan as well as road would collapse them to zero.
        large = {prefix: [sample(4, 12, prefix == "b", won, profile, cap=100, varied=True)
                          for won, profile in ((prefix == "b", "original"), (prefix == "a", "v1"))]
                 for prefix in ("a", "b")}

        def arms(prefix, mode, profile, plan):
            self.assertIn(mode, plan)
            self.assertEqual(profile, "v1")
            if mode == "regional4":
                return large[prefix]
            self.assertEqual(prefix, "a")
            if mode in ra.MODES:
                return [sample(ra.MODES[mode], profile=p) for p in ("original", "v1")]
            return [control(mode), control(mode)]

        lock = dict(hashes={"core/world.gd": "same"}, engine_hashes={"binary": "same"},
                    executable="binary", generator_sha256="same")
        with patch.object(report.release, "verify_lock", return_value=lock), \
                patch.object(report.release, "arms", side_effect=arms) as read:
            result = report.collect("a", "b", draws=300)
        self.assertEqual(read.call_count, 8)
        self.assertEqual(set(result), {*report.MODES, "regional4_repeat", "regional4_combined"})
        d = result["regional4_combined"]
        self.assertEqual(d["paired"]["n"], 384)
        self.assertEqual(d["paired"]["gained_unified"], 192)
        self.assertEqual(d["paired"]["lost_unified"], 192)
        self.assertEqual(d["paired"]["site_ids_checked"], 24)
        self.assertEqual(d["paired"]["bootstrap"]["strata"], dict.fromkeys(ra.ROADS, 6))
        self.assertTrue(d["paired"]["bootstrap"]["paired"])
        self.assertEqual(d["paired"]["pve"]["n"], 96)
        self.assertEqual(d["paired"]["pve"]["delta"], 0)
        ci = d["paired"]["metrics"]["unified"]["ci95"]
        self.assertEqual(ci, d["paired"]["pve"]["ci95"])
        self.assertLess(ci[0], -.2)
        self.assertGreater(ci[1], .2)
        for arm in ("original", "candidate"):
            r = d[arm]
            self.assertEqual((r["n"], r["complete_blocks"]), (384, 24))
            self.assertEqual(r["planned_active_layouts"], 24)
            self.assertEqual(r["seeds"], [11, 12])
            self.assertIsNone(r["seed"])
            self.assertEqual(r["race"]["E"]["wins"], 48)
            self.assertEqual(r["pve"]["results"]["unified"], 48)
            self.assertEqual(r["pressure"]["first_elimination"]["absent"], 192)
            self.assertEqual(r["economy"]["income"], sum(result[k][arm]["economy"]["income"]
                             for k in ("regional4", "regional4_repeat")))
        self.assertTrue(all(item["control"].startswith("primary/") for item in d["paired"]["examples"]))
        self.assertFalse(any("/" in g.row["key"] for pair in large.values() for b in pair for g in b.games.values()))
        json.dumps(result, allow_nan=False)
        d["candidate"]["race"]["U"]["wins"] += 1
        with self.assertRaisesRegex(ValueError, "combined"):
            report.check_totals(result["regional4"], result["regional4_repeat"], d)

    def test_reject_mixed_rotation_plans(self):
        fixed, varied = [[sample(blocks=12, repeat=repeat, cap=1, varied=mode)
                          for repeat in (False, True)] for mode in (False, True)]
        legacy = report.combine(*fixed)
        self.assertEqual(ra.report(legacy, draws=0)["planned_active_layouts"], 4)
        for first, second in ((fixed, varied), (varied, fixed)):
            with self.assertRaisesRegex(ValueError, "rotation plans"):
                report.combine(first[0], second[1])

    def test_reject_reuse(self):
        a, b = sample(), sample(repeat=True)
        with self.assertRaisesRegex(ValueError, "seed"):
            report.combine(a, a)
        for field in ("map_seed", "seed"):
            edits = {k: {**v, field: a.tasks[k][field]} for k, v in b.tasks.items()}
            with self.assertRaisesRegex(ValueError, field):
                report.combine(a, replace(b, tasks=edits))
        with self.assertRaisesRegex(ValueError, "streams"):
            report.combine(a, replace(b, meta={**b.meta, "seed": a.tasks[0, "HOUE", 0]["map_seed"]}))
        same_board = {0: b.boards[0]._replace(map_id=a.boards[0].map_id)}
        with self.assertRaisesRegex(ValueError, "map_id"):
            report.combine(a, replace(b, boards=same_board))
        with self.assertRaisesRegex(ValueError, "hashes"):
            report.combine(a, replace(b, meta={**b.meta, "hashes": {"core/world.gd": "other"}}))
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            report.combine(a, replace(b, merged=False))
        with self.assertRaisesRegex(ValueError, "complete"):
            report.summarize(a, replace(b, merged=False), 10)

    def test_reject_mismatched_lock_before_loading_results(self):
        lock = dict(hashes={"core/world.gd": "same"}, engine_hashes={"binary": "same"},
                    executable="binary", generator_sha256="same")
        for key in lock:
            with self.subTest(field=key), patch.object(report.release, "verify_lock",
                    side_effect=[lock, {**lock, key: "different"}]), patch.object(report.release, "arms") as read:
                with self.assertRaisesRegex(ValueError, key):
                    report.collect("a", "b")
                read.assert_not_called()
        with self.assertRaisesRegex(ValueError, "distinct"):
            report.collect("test", "TEST")

    def test_opening_participation(self):
        for p, n, appearances in ((2, 12, 6), (3, 4, 3), (4, 4, 4)):
            a = sample(p)
            r = report.summarize(a, a, 0)
            x = r["original"]["pve"]
            self.assertEqual(x["n"], n)
            self.assertEqual(x["race"]["O"]["n"], appearances)
            self.assertEqual(sum(d["n"] for d in x["race"].values()), n * p)
            self.assertEqual(x["results"]["round_limit"], n)
            self.assertIsNone(x["ci95"])
            self.assertIsNone(r["paired"]["pve"]["ci95"])
            self.assertIsNone(r["original"]["pressure"]["by_order"]["1"]["lands20_mean"])

    def test_attacks_and_ties(self):
        a = control("continent", True)
        data = report.summarize(a, a, 0)["original"]
        pressure = data["pressure"]
        self.assertEqual(pressure["most_attacked"]["order"], ["3"])
        self.assertEqual(pressure["most_attacked"]["seat"], list(ca.SEATS))
        self.assertEqual(pressure["by_order"]["3"]["received"], 32)
        self.assertEqual(pressure["by_order"]["3"]["focused"], 16)
        self.assertEqual(pressure["by_order"]["3"]["lands20_mean"], 1)
        self.assertEqual(pressure["first_elimination"]["absent"], 16)
        self.assertEqual(data["pve"]["n"], 4)
        self.assertEqual(data["economy"]["defenses"], 64)

    def test_remote_defense(self):
        def hit(r, enemy=1, troops=4, king=0, aid=0, gold=540, loss=0):
            return [r, 0, enemy, 1, loss, 100, 0, 1, 600, 510, 6, troops, king, aid, 13, 110, gold]

        trace = [hit(10, enemy=-1), hit(12, king=1), hit(13, troops=18), hit(75), hit(76, gold=539),
                 hit(77, troops=18, aid=1), hit(79, loss=1)]
        q = dict(trace=trace, result="round_limit", round=100, dead=[[50, 2], [79, 3]], players=4)
        r = report.remote([SimpleNamespace(row=q)])
        self.assertEqual(r["all"]["eligible"], 4)
        self.assertEqual(r["all"]["cash_no_aid"], 2)
        self.assertEqual(r["all"]["three_plus_min"], 1)
        self.assertEqual(r["all"]["lost"], 1)
        self.assertEqual(r["all"]["games"], 1)
        self.assertEqual(r["all"]["rate"], .5)
        self.assertEqual(r["round_limit_last25"]["eligible"], 3)
        self.assertEqual(r["round_limit_last25"]["cash_no_aid"], 1)
        self.assertIsNone(r["unified"]["rate"])


if __name__ == "__main__":
    unittest.main()
