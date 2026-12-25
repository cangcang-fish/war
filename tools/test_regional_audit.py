"""Synthetic rows in runner.gd format. No Godot process or external fixtures."""
from collections import Counter, deque
from copy import deepcopy
import hashlib
import itertools
import json
from pathlib import Path
import unittest
from unittest.mock import patch

if __package__:
    from . import regional_audit as ra
    from .run_balance import regional_layouts
else:
    import regional_audit as ra
    from run_balance import regional_layouts


def design(p=2, blocks=1, cap=100, varied=False):
    races = "HOUE"
    if p == 2:
        seats = [a + b + "".join(x for x in races if x not in (a, b)) for a, b in itertools.permutations(races, 2)]
    else:
        seats = ["HOUE", "OUEH", "UEHO", "EHOU"]
    mode = f"regional{p}"
    cases = []
    for i in range(blocks):
        block = regional_layouts(p, i) if varied else seats
        for layout, first in itertools.product(block, range(p)):
            cases.append(dict(key=f"{mode}-{len(cases):06d}", mode="war", rep=i, topology=mode, players=p,
                              map_seed=400 + i, first=first, seed=2700 + i, seats=layout, limit=cap))
    meta = dict(mode=mode, cap=cap, profile="test", seed=1200, rounds=blocks, cases=len(cases))
    return meta, cases


def conquest(c, actor):
    """Reach every city, allowing up to two friendly moves per non-combat turn."""
    p = c["players"]
    links = ra.graph(p, tuple(ra.ROADS)[c["map_seed"] % 4])
    king = actor * 12
    owned = {king}
    actions = {}
    turn = 0
    while len(owned) < len(links):
        q = deque([(king, 0)])
        seen = {king}
        while q:
            k, dist = q.popleft()
            for to in sorted(links[k]):
                if to in seen:
                    continue
                if to in owned:
                    seen.add(to)
                    q.append((to, dist + 1))
                elif p != 2 or to % 12 or len(owned) == 23:
                    break
            else:
                continue
            turn += 1 + (dist + 1) // 2
            actions[turn, actor] = to
            owned.add(to)
            king = to
            break
        else:
            raise AssertionError("test map disconnected")
    return actions


def outcome(c, actions=None, *, timeout=None, counter=None):
    """All scripted assaults succeed, except a deliberately interrupted or failed counter."""
    p, n = c["players"], c["players"] * 12
    owner = [k // 12 if not k % 12 else -1 for k in range(n)]
    income = [0] * p
    defended, holds = Counter(), Counter()
    trace, history, dead = [], [], []
    prior, longest, stale, turns = None, 0, 0, 0
    winner, pending = -1, None
    actions = actions or {}
    result = "round_limit"
    for turn in range(1, c["limit"] + 1):
        for pos in range(p):
            a = (c["first"] + pos) % p
            if a not in owner and a != pending:
                continue
            if a in owner:
                income[a] += 150 + 80 * owner.count(a)
            if (turn, a) == timeout:
                result = "battle_timeout"
                break
            turns += 1
            if a == pending:
                dead.append([turn, a])
                winner = owner[0]
                if counter == "failed":
                    defended[winner] += 1
                    holds[winner] += 1
                    trace.append([turn, a, winner, 12*a, 1, 20, 0, 1, 100, 600, 1, 1, 1, 0, 0,
                                  300 + income[a], 300 + income[winner]])
                break
            city = actions.get((turn, a))
            if city is None:
                continue
            d = owner[city]
            assert d != a
            if d >= 0:
                defended[d] += 1
            trace.append([turn, a, d, city, 0, 20, 3, 0, 500, 100, 1, 1, int(d >= 0 and city % 12 == 0),
                          0, 0, 300 + income[a], 300 + income[d] if d >= 0 else 0])
            owner[city] = a
            if d >= 0 and d not in owner:
                if counter and owner.count(a) == n:
                    pending = d
                else:
                    dead.append([turn, d])
            if owner.count(a) == n and pending is None:
                winner = a
                break
        if result == "battle_timeout":
            break
        lands = [owner.count(s) for s in range(p)]
        base = history[-3]["lands"] if len(history) >= 3 else [1] * p
        stale = stale + 1 if prior == lands else 0
        prior, longest = lands, max(stale, longest)
        history.append(dict(cycle=turn, lands=lands, net=[a - b for a, b in zip(lands, base)],
                            threat=[0] * p, five=[0] * p))
        if winner >= 0:
            result = "unified"
            break
    used = 2 * (len(trace) + int(result == "battle_timeout"))
    return dict(**c, n=n, map_version=2, attempt=1, rules_id="continent-150-80",
                map_id=f"{c['map_seed']:016x}", site_id=f"{c['seed']:016x}",
                variant=tuple(ra.ROADS)[c["map_seed"] % 4], winner=winner, result=result, turns=turns,
                trace=trace, income=income, map=owner, dead=dead, stale=longest, fights=len(trace), draws=0,
                round=len(history), history=history, five=-1, first_v=[],
                first_five_rounds=[h["lands"] for h in history[:5]], supply_history=[[0]*p for h in history],
                site_fees=[0]*p, supply=[0]*p, ally=0, betray=0, purchases={}, used={"H11": used} if used else {},
                lair=dict(gate=-1, ready=1, claims=[0]*p, buys=[0]*p),
                median_ticks=20 if trace else 0, battle_ticks=20*len(trace),
                economy=[[300 + income[s], 0, 0, 0, defended[s], holds[s]] for s in range(p)])


def batch(p, blocks=1, win=lambda rep: True):
    meta, cases = design(p, blocks)
    rows = []
    for c in reversed(cases):
        actor = (c["first"] + 1) % p
        won = c["seats"][actor] == "H" and win(c["rep"])
        rows.append(outcome(c, conquest(c, actor) if won else None))
    return ra.assemble("mock", meta, ra.plan(meta, cases), rows, True)


class RegionalAudit(unittest.TestCase):
    def test_denominators(self):
        for p, size, exposure, roads in [(2, 24, 12, 35), (3, 12, 9, 54), (4, 16, 16, 72)]:
            with self.subTest(players=p):
                data = ra.report(batch(p))
                self.assertEqual((data["n"], data["block_size"], data["road_count"]), (size, size, roads))
                self.assertEqual(data["race"]["H"]["n"], exposure)
                self.assertEqual(data["race"]["H"]["rate"], 1/p)
                self.assertEqual(data["race"]["H"]["first_five_n"], [exposure]*5)
                self.assertEqual(data["order"]["2"]["wins"], exposure//p)
                self.assertEqual(data["events"]["unified"]["rate"], .25)
                self.assertEqual(sum(d["wins"] for d in data["seat"].values()), exposure//p)
                self.assertTrue(data["complete"])
                self.assertIsNone(data["bootstrap"])
                json.dumps(data, allow_nan=False)

    def test_design(self):
        meta, cases = design(2, 2)
        self.assertEqual(len({c["seats"][:2] for c in cases}), 12)
        for k, v in (("players", 4), ("seats", "HOEU"), ("first", 2), ("first", False),
                     ("map_seed", 404), ("seed", 1), ("limit", 150), ("key", cases[1]["key"])):
            with self.subTest(k=k), self.assertRaises(ValueError):
                ra.plan(meta, [{**cases[0], k: v}, *cases[1:]])
        with self.assertRaises(ValueError):
            ra.plan(meta, cases[:-1])
        with self.assertRaises(ValueError):
            ra.plan(meta, [dict(c, seed=11) for c in cases])
        meta, cases = design(3)
        with self.assertRaises(ValueError):
            ra.plan(meta, [dict(cases[0], seats="HUOE"), *cases[1:]])

    def test_rotation_plan_compatibility(self):
        self.assertEqual(design(2, 12), design(2, 12, varied=True))
        for p in (3, 4):
            with self.subTest(players=p):
                meta, fixed = design(p, 12, cap=1)
                _, varied = design(p, 12, cap=1, varied=True)
                for cases, expected in ((fixed, 4), (varied, 24)):
                    tasks = ra.plan(meta, cases[::-1])
                    b = ra.assemble("mock", meta, tasks, map(outcome, cases), True)
                    stats = ra.report(b, draws=0)
                    self.assertEqual(stats["planned_active_layouts"], expected)
                    self.assertEqual(stats["complete_blocks"], 12)
                    self.assertEqual(stats["race"]["H"]["n"], 12 * p * p)
                # A whole block can have the right seats and opening counts
                # in isolation, yet belong to a different sampling plan.
                for a, b in ((fixed, varied), (varied, fixed)):
                    mixed = [x if x["rep"] == 1 else y for x, y in zip(a, b)]
                    with self.assertRaisesRegex(ValueError, "rotation plan"):
                        ra.plan(meta, mixed)
                # Swapping blocks preserves all 24 global seat frequencies.
                size = 4 * p
                reordered = varied[size:2*size] + varied[:size] + varied[2*size:]
                swapped = [dict(x, seats=y["seats"]) for x, y in zip(varied, reordered)]
                with self.assertRaisesRegex(ValueError, "rotation plan"):
                    ra.plan(meta, swapped)

    def test_pairing_and_stratified_intervals(self):
        full, half = batch(3, 8), batch(3, 8, lambda i: i < 4)
        r = ra.paired(full, half, draws=150)
        self.assertEqual(r["n"], 96)
        self.assertEqual(r["lost_unified"], 12)
        self.assertEqual(r["metrics"]["race_H"]["n"], 72)
        self.assertEqual(r["metrics"]["race_H"]["delta"], -1/6)
        self.assertEqual(r["metrics"]["unified"]["delta"], -.125)
        self.assertLess(r["metrics"]["unified"]["ci95"][0], -.125)
        self.assertEqual(r["metrics"], ra.paired(full, half, draws=150)["metrics"])
        self.assertEqual(r["bootstrap"]["strata"], dict.fromkeys(ra.ROADS, 2))
        self.assertEqual(len(r["examples"]), 2)
        self.assertEqual(ra.paired(full, full, draws=20)["metrics"]["race_H"]["ci95"], [0, 0])
        self.assertEqual(ra.report(full, draws=20)["race"]["H"]["ci95"], [1/3, 1/3])
        with self.assertRaises(ValueError):
            ra.paired(full, batch(2))
        for field in ("site_id", "map_id"):
            before = half.boards[1]
            half.boards[1] = before._replace(**{field: "f"*16})
            with self.assertRaisesRegex(ValueError, field):
                ra.paired(full, half)
            half.boards[1] = before
        half.tasks[0, "HOUE", 1]["seed"] += 1
        with self.assertRaisesRegex(ValueError, "seed"):
            ra.paired(full, half)

    def test_board_and_record_checks(self):
        meta, cases = design(cap=2)
        tasks = ra.plan(meta, cases)
        x, y = map(outcome, cases[:2])
        for bad in (x, dict(y, key="unknown"), dict(y, map_id="b"*16), dict(y, site_id="a"*16),
                    dict(y, first=0), dict(y, map_version=1), dict(y, variant="EF"), dict(y, attempt=2),
                    dict(y, n=32), dict(y, income=[460]*4), dict(y, ally=1), dict(y, winner=0)):
            with self.subTest(key=bad["key"]), self.assertRaises(ValueError):
                ra.assemble("bad", meta, tasks, [x, bad], False)
        b = ra.assemble("empty", meta, tasks, [], False)
        self.assertIsNone(ra.report(b)["race"]["O"]["rate"])
        self.assertFalse(ra.report(b)["complete"])

    def test_terminal_counter_and_pending_cap(self):
        c = design()[1][0]
        actions = conquest(c, 1)
        for mode in ("failed", "declined"):
            row = outcome(c, actions, counter=mode)
            g = ra.inspect(row)
            self.assertEqual(g.counters, int(mode == "failed"))
            self.assertEqual(g.missed, int(mode == "declined"))
            self.assertEqual(g.row["round"], max(turn for turn, _ in actions) + 1)
            extra = deepcopy(row)
            extra["income"][1] += 150 + 80 * 24
            extra["economy"][1][0] += 150 + 80 * 24
            with self.assertRaisesRegex(ValueError, "tax"):
                ra.inspect(extra)
        at_cap = outcome(dict(c, limit=max(t for t, a in actions)), actions, counter="failed")
        self.assertEqual(at_cap["map"], [1]*24)
        self.assertEqual(ra.inspect(at_cap).row["result"], "round_limit")
        with self.assertRaisesRegex(ValueError, "winner"):
            ra.inspect(dict(at_cap, result="unified", winner=1))

    def test_replay_and_ledger(self):
        c = design()[1][0]
        q = outcome(c, conquest(c, 1))
        ra.inspect(q)
        for mutate in (lambda r: r["trace"][0].__setitem__(2, 0),
                       lambda r: r["trace"][0].__setitem__(3, 23),
                       lambda r: r["trace"][0].__setitem__(14, 4),
                       lambda r: r["trace"][0].__setitem__(15, 9999),
                       lambda r: r["history"][4]["net"].__setitem__(1, 99),
                       lambda r: r["map"].__setitem__(0, -1),
                       lambda r: r["dead"][0].__setitem__(0, 1),
                       lambda r: r["economy"][0].__setitem__(0, 0),
                       lambda r: r["purchases"].update(N01=1),
                       lambda r: r["used"].update(N11=1),
                       lambda r: r["lair"]["claims"].__setitem__(1, 1),
                       lambda r: r["lair"].update(gate=11),
                       lambda r: r.update(first_v=[1, 0, 1], five=1)):
            bad = deepcopy(q)
            mutate(bad)
            with self.assertRaises(ValueError):
                ra.inspect(bad)

    def test_incomplete_and_interrupted_round(self):
        meta, cases = design(3)
        # Seat 1 pays on round 2 but never finishes its battle. Seat 2 does
        # not open a second turn. Only one complete history row exists.
        r = outcome(cases[0], {(1, 0): 1, (2, 0): 3}, timeout=(2, 1))
        self.assertEqual(r["income"], [540, 460, 230])
        tasks = ra.plan(meta, cases)
        b = ra.assemble("partial", meta, tasks, [r], False)
        d = ra.report(b)
        self.assertEqual(d["results"]["battle_timeout"], 1)
        self.assertEqual(d["first_five_n"], [1, 0, 0, 0, 0])
        self.assertIsNone(d["race"]["E"]["rate"])
        self.assertEqual(d["race"]["H"]["rate"], 0)
        self.assertFalse(d["complete"])
        self.assertIsNone(d["bootstrap"])
        first = outcome(cases[1], timeout=(1, 1))
        self.assertEqual(ra.inspect(first).row["income"], [0, 230, 0])
        other = ra.assemble("other", meta, tasks, [first], False)
        self.assertEqual(ra.paired(b, other)["n"], 0)
        self.assertIsNone(ra.paired(b, other)["metrics"]["unified"]["delta"])
        with self.assertRaises(ValueError):
            ra.inspect(dict(r, income=[540, 460, 460]))

    def test_lair_sites_level_v(self):
        c = design(3, cap=9)[1][0]
        row = outcome(c, {(i, 0): k for i, k in enumerate((1, 3, 6, 9, 11), 1)})
        row["lair"].update(gate=11, ready=9, claims=[1, 0, 0], buys=[1, 0, 0])
        row["purchases"].update(N11=1, N02=1)
        row["site_fees"][0] = 80
        row["economy"][0][1:3] = [780, 960]
        row["economy"][0][0] -= 1820
        row.update(five=6, first_v=[6, 11, 0])
        for h in row["history"][5:]:
            h["five"][0] = 1
        self.assertEqual(ra.inspect(row).phases["first_core"], 5)
        for change in (dict(gate=10), dict(gate=-1), dict(ready=3), dict(ready=8),
                       dict(buys=[2, 0, 0]), dict(claims=[0, 1, 0])):
            with self.assertRaisesRegex(ValueError, "dragon|lair"):
                ra.inspect(dict(row, lair={**row["lair"], **change}))
        with self.assertRaisesRegex(ValueError, "ledger"):
            ra.inspect(dict(row, site_fees=[0, 0, 0]))

    def test_dragon_restock(self):
        c = design(3, cap=10)[1][0]
        row = outcome(c, {(i, 0): k for i, k in enumerate((1, 3, 6, 9, 11), 1)})
        row["lair"].update(gate=11, ready=12, claims=[1, 0, 0], buys=[2, 0, 0])
        row["purchases"]["N11"] = 2
        row["economy"][0][1] = 1080
        row["economy"][0][0] -= 1080
        # No per-turn casualty log. Two paid orders are compatible with
        # replacing a lost dragon on round 9, but not before the cooldown.
        ra.inspect(row)
        row["lair"]["ready"] = 11
        with self.assertRaisesRegex(ValueError, "cooldown"):
            ra.inspect(row)

    def test_three_player_focus(self):
        meta, cases = design(3, cap=8)
        paths = ((1, 3, 6, 9, 11, 10, 7), (13, 15, 18), (25, 27, 30))
        actions = {(r, s): k for s, path in enumerate(paths) for r, k in enumerate(path, 1)}
        actions[8, 1] = 6
        actions[8, 2] = 7
        q = outcome(cases[0], actions)
        data = ra.report(ra.assemble("test", meta, ra.plan(meta, cases), [q], False))
        self.assertEqual(data["phases"]["contact"], {"n": 1, "round_p50": 8})
        self.assertEqual(data["early"]["focused_seat_rounds"], 1)
        self.assertEqual(data["race"]["H"]["attacks_received"], 2)
        self.assertEqual(data["seat"]["NW"]["focused"], 1)
        self.assertIsNone(data["race"]["E"]["rate"])

    def test_worker_join(self):
        meta, cases = design(3, cap=1)
        tasks = ra.plan(meta, cases)
        workers = [{k: v for k, v in outcome(c).items() if k == "key" or k not in c} for c in cases]
        b = ra.assemble("live", meta, tasks, reversed(workers), False)
        self.assertFalse(b.complete)
        self.assertEqual(len(b.games), len(cases))
        self.assertEqual(ra.report(b)["complete_blocks"], 1)
        with self.assertRaisesRegex(ValueError, "lacks inputs"):
            ra.assemble("bad", meta, tasks, workers, True)

    def test_periodic_exchange(self):
        meta, cases = design(2, cap=17)
        actions = {(r, s): city for s, path in enumerate(((1, 3, 6, 9), (13, 15, 18, 21)))
                   for r, city in enumerate(path, 1)}
        for i in range(12):
            actions[6+i, 0] = (18, 21, 9, 6)[i % 4]
            actions[6+i, 1] = (9, 6, 18, 21)[i % 4]
        q = outcome(cases[0], actions)
        data = ra.report(ra.assemble("one", meta, ra.plan(meta, cases), [q], False))
        self.assertEqual(data["events"]["loop"]["n"], 1)
        self.assertEqual(data["events"]["periodic"]["n"], 1)
        self.assertEqual(data["exchanges"]["examples"][0]["period"], 4)
        self.assertEqual(data["exchanges"]["longest"], 12)
        self.assertEqual(data["exchanges"]["repeat_flips"], 20)

    def test_file_api(self):
        meta, cases = design(4, cap=2)
        raw = "".join(json.dumps(c) + "\n" for c in cases)
        meta["inputs_sha256"] = hashlib.sha256(raw.encode()).hexdigest()
        outputs = list(map(outcome, cases))
        with patch.object(Path, "read_text") as reader, \
                patch.object(Path, "exists", return_value=True), \
                patch.object(ra.ca, "records", return_value=outputs):
            reader.side_effect = [json.dumps(meta), raw] * 3
            self.assertEqual(ra.audit("a")["n"], 16)
            self.assertEqual(ra.compare("a", "b")["metrics"]["unified"]["delta"], 0)
            reader.side_effect = [json.dumps(meta), raw + " "]
            with self.assertRaisesRegex(ValueError, "inputs_sha256"):
                ra.audit("a")
            outputs.pop()
            reader.side_effect = [json.dumps(meta), raw] * 2
            with self.assertRaisesRegex(ValueError, "missing results"):
                ra.audit("a")
            self.assertFalse(ra.audit("a", partial=True)["complete"])

    def test_snapshot(self):
        digest = hashlib.sha256(b"test").hexdigest()
        names = ("core/campaign.gd", "core/world.gd", "core/map/regions.gd",
                 "tests/balance/runner.gd", "data/profiles/test.json")
        meta = dict(profile="test", hashes=dict.fromkeys(names, digest))
        root = Path.cwd() / "example"
        with patch.object(Path, "is_dir", return_value=False):
            self.assertFalse(ra.verify_snapshot(root, meta))
        with patch.object(Path, "is_dir", return_value=True), patch.object(Path, "is_file", return_value=True), \
                patch.object(Path, "read_bytes", return_value=b"test"):
            self.assertTrue(ra.verify_snapshot(root, meta))
            meta["hashes"]["core/world.gd"] = "bad"
            with self.assertRaisesRegex(ValueError, "snapshot mismatch"):
                ra.verify_snapshot(root, meta)


if __name__ == "__main__":
    unittest.main()
