"""Synthetic §25 blocks with known results. No engine or external batch needed."""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

if __package__:
    from . import reinforcement_report as rr
else:
    import reinforcement_report as rr


def digest(data):
    return sha256(data).hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value), encoding="utf-8")


def plan(race):
    codes = ("12", "22", "13", "23", "43", "63")
    return [[race+code, slot, 2 if i < 2 else 0] for i, (code, slot) in enumerate(zip(codes, rr.SLOTS))]


def game(profile, sample, flip, policy, formations, timeout):
    deploy, reserve = policy == "deploy", policy == "reserve"
    # Deploy and replace split wins, reserve draws in the first direction
    # only for original. In the second direction reserve ends exactly at 8 s.
    winner = 2 if reserve and profile == "original" and flip == 0 else flip
    seconds = (8 if flip else 40) if reserve else 80
    if timeout:
        winner, seconds = -1, 300
    events = []
    for i in range(2):
        code, slot, xp = formations[flip][i]
        card, planned, _ = formations[flip][i+4]
        due = 0 if deploy else (8 + 8*i)*20
        status = "accepted"
        if reserve and flip:
            status = "ended_early"
        elif policy == "replace" and i == 1:
            status = "rejected" if flip else "target_changed"
        accepted = status == "accepted"
        replaced = accepted and policy == "replace"
        final = 2 if flip == 0 and (deploy or replaced) else 0
        event = dict(old_code=code, old_slot=slot, old_xp=xp, old_start=10, old_id=i+1,
                     card=card, planned_slot=planned, price=240, due=due, status=status,
                     tick=-1, old_live=None, old_end_live=final, old_end_fought=True,
                     entered=accepted, fought=accepted, replaced=replaced,
                     old_promoted=None if timeout else bool(final and not replaced),
                     lost_promotion=bool(final) if not timeout and replaced else None)
        if status != "ended_early":
            target = slot if policy == "replace" else planned if deploy else 50+i
            expected = i+1 if policy == "replace" else -1
            live = 0 if status == "target_changed" else 10 if deploy else (2 if flip else 4)
            event.update(drop_slot=target, tick=due, expected=expected, old_live=live,
                         old_fought=not deploy, owner=-1 if status == "target_changed" else expected)
        if accepted:
            event.update(spawn_slot=slot if replaced else planned, new_id=11+i)
        events.append(event)
    return dict(sample=sample, seed=0, profile=profile, flip=flip, policy=policy, budget=1280,
                formations=formations, hz=20, ticks=seconds*20, seconds=seconds, events=events,
                winner=winner, left_live=6 if winner in (-1, 0) else 0, right_live=6 if winner in (-1, 1) else 0,
                unused_value=240*sum(not e["entered"] for e in events),
                promotions=None if timeout else (2 if deploy and flip == 0 else 0))


def expected_results(profile, timeouts):
    # Explicit summaries keep this fixture independent of both analyzers.
    d = dict(policy="deploy", games=4, wins=2, losses=2, draws=0, timeouts=0, win_rate=.5, score=.5,
             median_seconds=80, within_60_180=4, mean_left_live=3, mean_right_live=3,
             paired_games=4, wins_lost=0, wins_gained=0, attempts=8, drops=8, rejected=0,
             ended_early=0, entered=8, fought=8, mean_card_value=480, mean_late_value=0,
             replacements=0, median_old_live=None, old_xp_replaced=0, promotions=4, settled_swaps=0,
             lost_promotions=0, matched_swaps=0, promoted_in_deploy=0)
    r = dict(d, policy="reserve", median_seconds=24, within_60_180=0, attempts=4, drops=4,
             entered=4, fought=4, ended_early=4, mean_card_value=240, mean_late_value=240, promotions=0)
    if profile == "original":
        r.update(wins=0, draws=2, win_rate=0, score=.25, mean_left_live=0, wins_lost=2)
    n = 4-timeouts
    s = dict(d, policy="replace", losses=2-timeouts, timeouts=timeouts, within_60_180=n,
             mean_left_live=12/n, mean_right_live=(2-timeouts)*6/n, paired_games=n,
             drops=4, rejected=4, entered=4, fought=4, mean_card_value=240, mean_late_value=240,
             replacements=4, median_old_live=3, old_xp_replaced=8, promotions=0, settled_swaps=n,
             lost_promotions=2, matched_swaps=n, promoted_in_deploy=2)
    return [d, r, s]


def fixture(folder, profile, timeouts=0):
    plans = {i: [plan(c) for c in races] for i, races in enumerate(("HO", "HE"))}
    units = [dict(id=g[0], count=10, tier=int(g[0][2]), price=160 if g[2] else 240)
             for race in "HOUE" for g in plan(race)]
    hashes = {}
    for name in rr.COMMON | {f"data/profiles/{profile}.json", "project.godot", "data/active.json"}:
        path = folder/"sim"/name
        value = {"profile": "original"} if name == "data/active.json" else {"ticks": 20}
        write(path, units if name.endswith("units.json") else value)
        if name not in ("project.godot", "data/active.json"):
            hashes[name] = digest(path.read_bytes())
    (folder/"godot.log").write_text(f"Godot Engine v4.4.1\nCompleted 12 reinforcement policy battles for {profile}\n")
    meta = dict(profile=profile, samples=2, seed=0, hashes=hashes, analyzer_sha256=digest(b"analyzer"),
                engine_sha256={"game_console.exe": digest(b"entry"), "game.exe": digest(b"engine")},
                formations_sha256=digest(json.dumps(plans).encode()), results=expected_results(profile, timeouts))
    rows = [game(profile, i, f, p, plans[i], p == "replace" and f and i < timeouts)
            for i in plans for f in (0, 1) for p in rr.POLICIES]
    publish(folder, meta, rows)
    return meta, rows


def publish(folder, meta, rows):
    raw = "".join(json.dumps(r)+"\n" for r in rows).encode()
    (folder/"games.jsonl").write_bytes(raw)
    write(folder/"summary.json", dict(meta, games_sha256=digest(raw)))


class MatchedReport(unittest.TestCase):
    def setUp(self):
        scratch = TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.a, self.b = (Path(scratch.name) / arm for arm in ("base", "new"))
        fixture(self.a, "original")
        self.meta, self.rows = fixture(self.b, "trial", 1)

    def collect(self):
        return rr.collect(self.a, self.b)

    def test_matched_effects(self):
        report = self.collect()
        self.assertEqual(json.loads(json.dumps(report, allow_nan=False)), report)
        self.assertEqual((report["samples"], report["games_per_policy"]), (2, 4))
        effect = report["paired"]["reserve"]
        self.assertEqual((effect["matched_pairs"], effect["improved_pairs"]), (2, 2))
        self.assertEqual((effect["score_delta"], effect["win_rate_delta"]), (.25, .5))
        self.assertEqual(report["paired_vs_deploy"]["reserve"]["score_delta"], .25)
        first = report["original"]["vs_deploy"]["reserve"]
        self.assertEqual((first["score_delta"], first["mean_consumed_value_delta"]), (-.25, -240))
        self.assertEqual(first["mean_seconds_delta"], -56)

    def test_events_and_promotion_denominators(self):
        policies = self.collect()["candidate"]["policies"]
        p = policies["replace"]
        self.assertEqual((p["target_changed"], p["other_rejections"], p["unused_cards"]), (2, 2, 4))
        self.assertEqual((p["old_live_replaced"], p["old_start_replaced"], p["old_end_live"]), (12, 40, 4))
        self.assertEqual((p["old_xp_replaced"], p["promotions"], p["lost_promotions"]), (8, 0, 2))
        self.assertEqual((p["replacements"], p["settled_swaps"], p["lost_promotion_rate"]), (4, 3, 2/3))
        self.assertEqual((p["matched_swaps"], p["promoted_in_deploy"]), (3, 2))
        r = policies["reserve"]
        self.assertEqual((r["ended_early"], r["attempts"], r["rejected"]), (4, 4, 0))
        self.assertEqual((r["mean_fielded_value"], r["mean_unused_value"]), (1040, 240))
        self.assertIsNone(r["lost_promotion_rate"])

    def test_timeout_removes_both_directions_only_where_needed(self):
        report = self.collect()
        for section in (report["paired"], report["candidate"]["vs_deploy"], report["paired_vs_deploy"]):
            result = section["replace"]
            self.assertEqual((result["matched_pairs"], result["excluded_samples"]), (1, [0]))
        self.assertEqual(report["paired"]["deploy"]["matched_pairs"], 2)
        self.assertEqual(report["candidate"]["policies"]["replace"]["timeouts"], 1)
        fixture(self.b, "trial", 2)
        empty = self.collect()["paired"]["replace"]
        self.assertEqual(empty["matched_pairs"], 0)
        self.assertIsNone(empty["score_delta"])

    def test_opposing_direction_changes_cancel_inside_sample(self):
        # Reverse the second deployment pair. There is one directional win
        # and one loss relative to original, but the sample effect is zero.
        for i, winner in ((6, 1), (9, 0)):
            row = self.rows[i]
            row.update(winner=winner, left_live=6*(1-winner), right_live=6*winner, promotions=2*(1-winner))
            for event in row["events"]:
                event.update(old_end_live=2*(1-winner), old_promoted=not winner)
        self.meta["results"][1].update(wins_gained=1, wins_lost=1)
        self.meta["results"][2].update(wins_gained=1, wins_lost=1)
        publish(self.b, self.meta, self.rows)
        paired = self.collect()["paired"]["deploy"]
        self.assertEqual((paired["improved_pairs"], paired["tied_pairs"], paired["declined_pairs"]), (0, 2, 0))
        self.assertEqual(paired["score_delta"], 0)

    def test_reject_missing_or_different_provenance(self):
        with self.assertRaises(ValueError):
            rr.collect(self.a, self.a)
        fields = ["engine_sha256", "games_sha256", "analyzer_sha256", "formations_sha256", "hashes"]
        for field in fields:
            with self.subTest(missing=field):
                meta = json.loads((self.b/"summary.json").read_bytes())
                meta.pop(field)
                write(self.b/"summary.json", meta)
                with self.assertRaises(ValueError):
                    self.collect()
                publish(self.b, self.meta, self.rows)
        for field, value in (
            ("engine_sha256", {"game_console.exe": digest(b"entry")}),
            ("engine_sha256", {"game_console.exe": digest(b"entry"), "game.exe": digest(b"diff")}),
            ("analyzer_sha256", digest(b"diff")), ("formations_sha256", digest(b"diff")),
            ("samples", 3), ("seed", 1), ("seed", False)
        ):
            with self.subTest(field=field, value=value):
                publish(self.b, dict(self.meta, **{field: value}), self.rows)
                with self.assertRaises(ValueError):
                    self.collect()

    def test_changed_bytes_and_self_consistent_but_different_core(self):
        with (self.b/"games.jsonl").open("ab") as stream:
            stream.write(b" ")
        with self.assertRaisesRegex(ValueError, "games.jsonl"):
            self.collect()
        publish(self.b, self.meta, self.rows)
        name = "core/board.gd"
        file = self.b/"sim"/name
        file.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "Changed snapshot"):
            self.collect()
        self.meta["hashes"][name] = digest(file.read_bytes())
        publish(self.b, self.meta, self.rows)
        with self.assertRaisesRegex(ValueError, "Different simulator"):
            self.collect()

    def test_reject_incomplete_mislabeled_or_altered_blocks(self):
        for label, change in (
            ("missing", lambda rows: rows.pop()),
            ("duplicate", lambda rows: rows.__setitem__(4, rows[3])),
            ("same flip", lambda rows: rows[3].update(flip=0)),
            ("seed", lambda rows: rows[0].update(seed=1)),
            ("cost", lambda rows: rows[2].update(budget=1200)),
            ("formation", lambda rows: rows[4]["formations"][0][2].__setitem__(1, 10)),
            ("time", lambda rows: rows[1].update(seconds=1)),
            ("time limit", lambda rows: rows[5].update(ticks=20, seconds=1)),
            ("hand balance", lambda rows: rows[2].update(unused_value=0)),
            ("promotion", lambda rows: rows[0].update(promotions=0)),
            ("survivors", lambda rows: rows[0].update(left_live=999)),
            ("boolean", lambda rows: rows[0].update(winner=False)),
        ):
            with self.subTest(label=label):
                rows = deepcopy(self.rows)
                change(rows)
                publish(self.b, self.meta, rows)
                with self.assertRaises(ValueError):
                    self.collect()

    def test_reject_corrupt_events_even_with_recomputed_digest(self):
        for index, order, changes in (
            (2, 0, {"old_xp": 1}), (2, 0, {"old_live": 0}), (2, 0, {"lost_promotion": False}),
            (2, 1, {"owner": 2}), (1, 0, {"price": 160}), (1, 0, {"spawn_slot": 11}),
            (1, 1, {"new_id": 11}), (2, 0, {"tick": 159}), (4, 0, {"entered": True}),
            (5, 0, {"lost_promotion": False}), (1, 1, {"card": "N11"})
        ):
            with self.subTest(event=(index, order), change=changes):
                rows = deepcopy(self.rows)
                rows[index]["events"][order].update(changes)
                publish(self.b, self.meta, rows)
                with self.assertRaises(ValueError):
                    self.collect()

    def test_reject_stale_summary_and_script_failure(self):
        meta = deepcopy(self.meta)
        meta["results"][2]["lost_promotions"] += 1
        publish(self.b, meta, self.rows)
        with self.assertRaisesRegex(ValueError, "lost_promotions"):
            self.collect()
        publish(self.b, self.meta, self.rows)
        with (self.b/"godot.log").open("a") as stream:
            stream.write("SCRIPT ERROR: failed assertion\n")
        with self.assertRaisesRegex(ValueError, "Godot"):
            self.collect()


if __name__ == "__main__":
    unittest.main()
