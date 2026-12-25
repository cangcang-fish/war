"""Audit four-race rotations on map v2. No simulation or third-party libraries.

    python tools/regional_audit.py my_run --partial
    python tools/regional_audit.py control trial --draws 2000

A block is one map and one AI seed. The denominator for a race is its
appearances, including unresolved games. All other win rates use all games.
Only the first players letters of seats are active. The rest label recruits.
The runner records completed rounds and successful battle resolutions. A battle
timeout can therefore leave one additional, already taxed, partial round.
Lair and habitat logs contain totals, not transaction timestamps. Their
checks bound possible purchases using occupied city windows, final gate,
last restock, paid amounts and the number of completed actions.
"""
import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
from functools import lru_cache
import hashlib
import itertools
import json
from pathlib import Path
import random

if __package__:
    from . import continent_audit as ca
else:
    import continent_audit as ca

require, median, rate = ca.require, ca.median, ca.rate
RACES = ca.RACES
SEATS = {2: ("W", "E"), 3: ("NW", "NE", "S"), 4: ("NW", "NE", "SE", "SW")}
MODES = {f"regional{p}": p for p in SEATS}
ROADS = {"AB": (1, 2), "AF": (1, 5), "FH": (5, 7), "EF": (4, 5)}
FIXED = ((0, 1), (1, 3), (3, 6), (2, 5), (5, 8), (8, 9), (4, 7), (7, 10),
         (10, 11), (0, 2), (3, 8), (6, 9), (2, 4), (8, 10), (9, 11))
CROSS = {
    2: ((6, 18), (9, 21), (11, 23)),
    3: ((6, 18), (7, 30), (19, 31), (11, 23), (23, 35), (11, 35)),
    4: ((6, 18), (19, 31), (30, 42), (7, 43), (11, 23), (23, 35), (35, 47), (11, 47)),
}
# v2 prices are fixed by tier even when combat attributes change.
PRICE = {race + unit: (0, 100, 160, 240, 360, 540)[int(unit[1])] for race in RACES
         for unit in "11 12 13 14 15 22 23 24 25 31 32 33 42 43 44 51 52 53 62 63 64 71 72 73 82 83 84".split()}
PRICE.update({f"N{i:02d}": v for i, v in enumerate([160, 240] * 4 + [360, 360, 540], 1)})
RESULTS = ("unified", "round_limit", "battle_timeout")
EVENTS = (*RESULTS, "first_v", "focused", "loop", "periodic", "lair", "dragon")
MILESTONES = ("contact", "first_core", "first_v", "first_elimination", "duel",
              "half_map", "all_claimed", "unified")


def layouts(p, rep=0):
    if p == 2:
        # Preserve both orderings of every pairing. Only the two unused
        # recruitment labels are canonicalized.
        return [a + b + "".join(c for c in RACES if c not in (a, b))
                for a, b in itertools.permutations(RACES, 2)]
    # Audit independently of the generator. Each row fixes the opposite
    # pairings, each column the direction in which the races surround H.
    group, road = divmod(rep, 4)
    rings = (("HOUE", "HEUO"), ("HUOE", "HEOU"), ("HOEU", "HUEO"))
    base = rings[group % 3][(group + road) % 2]
    return [base[i:] + base[:i] for i in range(4)]


def rotation_plans(p, rounds, tasks):
    """Match complete plans. A one-map smoke test fits either historical or new sampling."""
    return {name for name in ("fixed", "varied")
            if tasks.keys() == {(i, s, first) for i in range(rounds)
                                for s in layouts(p, i if name == "varied" else 0)
                                for first in range(p)}}


def plan(meta, cases):
    """Reject a broken design even in --partial mode."""
    require(isinstance(meta, dict) and all(isinstance(c, dict) for c in cases), "invalid manifest or cases")
    mode = meta.get("mode")
    require(mode in MODES, "expected regional2, regional3 or regional4")
    p = MODES[mode]
    require(all(type(meta.get(k)) is int for k in ("seed", "rounds", "cap", "cases"))
            and 1 <= meta["cap"] <= 1000 and meta["rounds"] > 0
            and meta["cases"] == len(cases) == meta["rounds"] * p * len(layouts(p)), "incomplete design")
    require(isinstance(meta.get("profile"), str) and meta["profile"], "missing profile")
    tasks, seeds, keys = {}, {}, set()
    for c in cases:
        key = c.get("key")
        require(isinstance(key, str) and key and key not in keys, "missing or duplicate input key")
        keys.add(key)
        require(c.get("mode") == "war" and c.get("topology") == mode and c.get("players") == p
                and c.get("limit") == meta["cap"]
                and all(type(c.get(k)) is int for k in ("players", "limit", "rep", "seed", "map_seed", "first")),
                f"{key}: invalid topology, scale or limit")
        i, m, ai = c["rep"], c["map_seed"], c["seed"]
        seats, first = c.get("seats"), c["first"]
        require(0 <= i < meta["rounds"] and 0 <= m < 2**31 and m % 4 == i % 4 and 0 < ai < 2**30,
                f"{key}: invalid seed or road stratum")
        require(isinstance(seats, str) and 0 <= first < p, f"{key}: invalid rotation or first seat")
        require(seeds.setdefault(i, (m, ai)) == (m, ai), f"{key}: seeds changed within block")
        tasks[i, seats, first] = c
    require(len(tasks) == len(cases), "duplicate or missing rotation / opening")
    require(rotation_plans(p, meta["rounds"], tasks), "invalid or mixed rotation plan")
    require(keys == {f"{mode}-{i:06d}" for i in range(len(tasks))}, "unexpected case numbering")
    require(all(len(set(v)) == len(seeds) for v in zip(*seeds.values())), "reused map or AI seed")
    return tasks


def board(q):
    require(q["map_version"] == 2 and q["n"] == q["players"] * 12
            and q["rules_id"] == "continent-150-80" and q["variant"] == tuple(ROADS)[q["map_seed"] % 4]
            and all(type(q[k]) is int for k in ("n", "map_version", "attempt")) and q["attempt"] in (0, 1),
            "wrong version, scale, variant or rules")
    require(ca.valid_id(q["map_id"]) and ca.valid_id(q["site_id"]), "invalid map_id / site_id")
    return ca.Board(q["map_id"], q["n"], 2, q["variant"], q["rules_id"], q["attempt"], q["site_id"])


@lru_cache(maxsize=12)
def graph(p, variant):
    links = [set() for _ in range(p * 12)]
    for base in range(0, len(links), 12):
        for a, b in (*FIXED, ROADS[variant]):
            links[base + a].add(base + b)
            links[base + b].add(base + a)
    for a, b in CROSS[p]:
        links[a].add(b)
        links[b].add(a)
    return links


def near(nodes, links):
    return nodes.union(*(links[k] for k in nodes))


def vector(seq, n, minimum=0):
    # Godot serializes some integer-valued ledger fields as JSON floats.
    return isinstance(seq, list) and len(seq) == n and all(ca.number(x) and x >= minimum for x in seq)


def attacks(q, last):
    p = q["players"]
    trace = q["trace"]
    order = (0, 0)
    events = {}
    for t in trace:
        require(vector(t, 17, -1) and all(type(x) is int for x in t[:8]), "invalid battle trace")
        turn, a, d, city, outcome, tick, left, right = t[:8]
        stamp = turn, (a - q["first"]) % p
        require(1 <= turn <= last and order < stamp and 0 <= a < p and -1 <= d < p and d != a
                and 0 <= city < q["n"], "invalid attack order, city or seat")
        require(outcome in (0, 1, 2) and min(t[5:]) >= 0 and tick <= 12000
                and (left > 0) == (outcome == 0) and (right > 0) == (outcome == 1)
                and t[10] > 0 and t[12] in (0, 1) and t[13] <= t[11]
                and (d >= 0 or not (t[12] or t[13] or t[16])), "invalid battle outcome or force data")
        order = stamp
        events[turn, a] = t
    ticks = sorted(t[5] for t in trace)
    require(q["fights"] == len(trace) and sum(ticks) == q["battle_ticks"]
            and q["median_ticks"] == (ticks[len(ticks) // 2] if ticks else 0)
            and q["draws"] == sum(t[4] == 2 for t in trace), "battle totals mismatch")
    return events


def check_history(q, turn, owners, total_v):
    p = q["players"]
    h = q["history"][turn - 1]
    base = q["history"][turn - 4]["lands"] if turn > 3 else [1] * p
    lands = [owners.count(i) for i in range(p)]
    require(h["cycle"] == turn and vector(h["lands"], p) and h["lands"] == lands
            and vector(h["net"], p, -q["n"]) and h["net"] == [n - b for n, b in zip(lands, base)]
            and vector(h["threat"], p) and vector(h["five"], p)
            and all(f <= n for f, n in zip(h["five"], lands)), "invalid round history")
    count = sum(h["five"])
    require(total_v <= count <= total_v + p and bool(count) == (0 < q["five"] <= turn),
            "inconsistent level V history")
    if count:
        require(h["five"][owners[q["first_v"][1]]] > 0, "first level V missing from city owner")
    return lands, count


@dataclass
class Game(ca.Game):
    phases: dict
    counters: int
    missed: int   # declined counters inferred from the completed-turn count


class Markets:
    """Ownership windows in which the AI could have claimed a site or shopped."""
    def __init__(self):
        self.since = {}
        self.eligible = defaultdict(set)
        self.stock = set()
        self.claim = {}
        self.buy = set()

    def observe(self, a, turn, owners, kings, attacking):
        # Claims consume the whole turn. Recruits can be bought before combat.
        for k, start in self.since.items():
            if owners[k] != a:
                continue
            self.eligible[a].add((k, start))
            self.stock.add((k, turn))
            if k % 12 == 11:
                period = (a, k, start)
                if not attacking and k in kings:
                    self.claim.setdefault(period, turn)
                if period in self.claim:
                    self.buy.add((a, turn))

    def check(self, q, last):
        p = q["players"]
        ordinary = sum(n for c, n in q["purchases"].items() if c.startswith("N") and c != "N11")
        require(ordinary <= min(len(self.stock), sum(q["site_fees"]) // 80 * last), "invalid habitat stock")
        lair = q["lair"]
        gate, ready, claims, buys = (lair[k] for k in ("gate", "ready", "claims", "buys"))
        require(type(gate) is int and type(ready) is int and vector(claims, p) and vector(buys, p),
                "invalid lair data")
        dragons = sum(buys)
        require(dragons == q["purchases"].get("N11", 0)
                and (ready == 1 if dragons == 0 else min(self.claim.values(), default=last+1)
                     + 3 * dragons <= ready <= last + 3)
                and (p > 2 or (not dragons and not sum(claims) and gate == -1)), "invalid dragon count or cooldown")
        # An ownership period still open at the cutoff can only have held
        # the lair if that same gate is still active.
        possible = Counter(s for s, k, start in self.claim if self.since[k] != start or k == gate)
        for s in range(p):
            require(claims[s] <= possible[s] and (not buys[s] or claims[s] > 0)
                    and buys[s] * 540 <= q["economy"][s][1], "invalid lair claim or purchase")
        if dragons:
            require(any(buys[s] and (s, ready - 3) in self.buy for s in range(p)), "impossible dragon sale")
        if gate != -1:
            require(gate in self.since and (q["map"][gate], gate, self.since[gate]) in self.claim
                    and claims[q["map"][gate]] > 0, "invalid lair gate")


def inspect(q):
    """Replay ownership, king reachability, tax and partial turns, not AI decisions."""
    p, n, end, result = q["players"], q["n"], q["round"], q["result"]
    timeout = result == "battle_timeout"
    last = end + int(timeout)
    winner = q["winner"]
    require(result in RESULTS and all(type(q[k]) is int for k in
            ("round", "winner", "turns", "stale", "fights", "battle_ticks", "median_ticks", "draws",
             "five", "ally", "betray")) and 0 <= end <= last <= q["limit"]
            and (result != "round_limit" or end == q["limit"])
            and (0 <= winner < p if result == "unified" else winner == -1), "invalid outcome or round")
    require(0 <= q["betray"] <= q["ally"] <= q["turns"] + timeout
            and (p > 2 or q["ally"] == 0), "invalid diplomacy")
    history = q["history"]
    require(len(history) == len(q["supply_history"]) == end
            and q["first_five_rounds"] == [h["lands"] for h in history[:5]], "history length or opening")
    require(all(vector(q[k], p) for k in ("supply", "income", "site_fees"))
            and vector(q["map"], n, -1), "invalid per-seat or city vector")
    first_v = q["first_v"]
    require((first_v == [] and q["five"] == -1) or
            (vector(first_v, 3) and all(type(x) is int for x in first_v)
             and 1 <= first_v[0] == q["five"] <= last and first_v[1] < n and first_v[2] < p),
            "invalid first V")
    deaths = {}
    for item in q["dead"]:
        require(vector(item, 2) and all(type(x) is int for x in item), "invalid elimination")
        turn, side = item
        require(1 <= turn <= last and 0 <= side < p and side not in deaths
                and turn >= max(deaths.values(), default=0), "invalid elimination order")
        deaths[side] = turn
    require(len(deaths) < p, "no surviving player")
    events = attacks(q, last)
    phases = {}
    if deaths:
        phases["first_elimination"] = min(deaths.values())
    if p == 2 or len(deaths) >= p - 2:
        phases["duel"] = 1 if p == 2 else q["dead"][p - 3][0]
    if first_v:
        phases["first_v"] = first_v[0]
    if winner >= 0:
        phases["unified"] = end

    links = graph(p, q["variant"])
    owners = [i // 12 if i % 12 == 0 else -1 for i in range(n)]
    kings = [{12 * i} for i in range(p)]
    lost = {}
    tax, spent = [0] * p, [0] * p
    cash, known = [300] * p, [True] * p
    turns = optional = counters = missed = 0
    prior = [1] * p
    stale = longest = total_v = start = flips = repeats = late = 0
    last_flip, loops = {}, []
    transfers = [[] for _ in history]
    early, focused, defenses, holds = Counter(), Counter(), Counter(), Counter()
    markets = Markets()
    stop = False
    for turn in range(1, last + 1):
        attackers = defaultdict(set)
        cost = q["supply_history"][turn - 1] if turn <= end else q["supply"]
        require(vector(cost, p) and all(x >= y for x, y in zip(cost, spent)), "invalid cumulative supply")
        for order in range(p):
            a = (q["first"] + order) % p
            t = events.get((turn, a))
            lands = owners.count(a)
            expense = cost[a] - spent[a]
            upgrade = q["five"] == turn and first_v[2] == a
            if upgrade:
                require(owners[first_v[1]] == a, "first V upgraded by non-owner")
            if deaths.get(a, last + 1) < turn:
                require(not (lands or t or expense), "eliminated seat acted")
                continue
            if winner == a and turn == end and lands == n:
                # The last counter failed or was declined before the winning
                # seat's slot. No new turn opens and no extra tax is payable.
                require(not (expense or upgrade), "winning seat acted after last conquest")
                continue
            income = 150 + 80 * lands if lands else 0
            tax[a] += income
            cash[a] += income - expense
            require(cash[a] >= 0 and (lands or not expense), "unfunded supply or zero-city supply")
            if turn > end and not t and (lands or deaths.get(a) != turn):
                # No trace or turn increment for the unresolved battle. Locate
                # its slot from the paid taxes and completed-turn count.
                rest = [(q["first"] + j) % p for j in range(order + 1, p)]
                if (tax == q["income"] and turns <= q["turns"] <= turns + optional
                        and all((turn, s) not in events and cost[s] == spent[s] for s in rest)
                        and not (q["five"] == turn and first_v[2] in rest)):
                    stop = True
                    known[a] = False
                    markets.observe(a, turn, owners, kings[a], True)
                    break
            if not lands:
                # The loss may have caused immediate elimination. If it happened
                # earlier this round and no counter is logged, the record cannot
                # distinguish this from a declined counter on this seat's turn.
                target, lost_turn = lost[a]
                require(lost_turn >= turn - 1, "expired counter")
                if t is None:
                    require(deaths.get(a) == turn, "missing counter or elimination")
                    if lost_turn == turn:
                        optional += 1
                    else:
                        turns += 1
                        missed += 1
                    continue
                require(t[3] == target, "counter targeted another city")
                counters += 1
            turns += 1
            markets.observe(a, turn, owners, kings[a], t is not None)
            if t is None:
                # The trace omits marches. Keep every legally reachable king
                # location instead of guessing which two friendly roads it used.
                for _ in range(2):
                    kings[a] = {k for k in near(kings[a], links) if owners[k] == a}
                known[a] = False
                continue
            d, city, outcome = t[2:5]
            require(owners[city] == d and t[14] == expense, "defender or attack supply mismatch")
            require(t[15] <= cash[a], "attacker cash exceeds available gold")
            cash[a], known[a] = t[15], True
            if lands:
                kings[a] &= links[city]
                require(kings[a], "unreachable attack")
            if d >= 0:
                require(t[16] <= cash[d] and (not known[d] or t[16] == cash[d]), "defender cash mismatch")
                cash[d], known[d] = t[16], True
                kings[d] = kings[d] & {city} if t[12] else kings[d] - {city}
                require(kings[d], "impossible defender king position")
                phases.setdefault("contact", turn)
                defenses[d] += 1
                holds[d] += outcome != 0
                if turn <= ca.EARLY:
                    early[d] += 1
                    attackers[d].add(a)
                if not outcome:
                    flips += 1
                    if turn <= end:
                        transfers[turn - 1].append((a, d, city))
                    if city in last_flip and turn - last_flip[city] <= ca.RETAKE:
                        repeats += 1
                        late += turn > ca.EARLY
                    last_flip[city] = turn
            if outcome:
                if not lands:
                    require(deaths.get(a) == turn, "failed counter survived")
                continue
            owners[city] = a
            kings[a] = {city}
            lost.pop(a, None)
            if city % 12 in (3, 4, 8, 11):
                markets.since[city] = turn
            if city % 12 == 11:
                phases.setdefault("first_core", turn)
            if owners.count(a) * 2 >= n:
                phases.setdefault("half_map", turn)
            if -1 not in owners:
                phases.setdefault("all_claimed", turn)
            if d >= 0 and t[12]:
                if d not in owners:
                    lost[d] = city, turn
                    kings[d] = set()
                else:
                    # Defeated king retreats by shortest road distance, then ID.
                    reachable = {city}
                    while not (owned := [k for k in reachable if owners[k] == d]):
                        reachable = near(reachable, links)
                    kings[d] = {min(owned)}
        focused.update(d for d, sides in attackers.items() if len(sides) >= 2)
        if turn > end:
            break
        lands_by_seat, total_v = check_history(q, turn, owners, total_v)
        unchanged = prior == lands_by_seat
        stale = stale + 1 if unchanged and turn > 1 else 0
        longest = max(longest, stale)
        if unchanged and len(transfers[turn - 1]) >= 2:
            start = start or turn
        elif start:
            if turn - start >= ca.LOOP:
                loops.append((start, turn - 1))
            start = 0
        prior, spent = lands_by_seat, cost
    if start and end - start + 1 >= ca.LOOP:
        loops.append((start, end))
    require(turns <= q["turns"] <= turns + optional and timeout == stop, "turn or timeout mismatch")
    require(tax == q["income"], "tax does not match cities at turn opening")
    require(owners == q["map"] and longest == q["stale"], "final map or stale count mismatch")
    require(all(i in lost and lost[i][1] <= t <= lost[i][1] + 1 for i, t in deaths.items()),
            "invalid elimination after last city")
    require(timeout or spent == q["supply"], "supply ledger mismatch")
    complete = len(deaths) == p - 1 and len(set(owners)) == 1 and owners[0] >= 0
    require(complete == (winner >= 0) and (not complete or winner == owners[0]),
            "winner must hold all cities after counters")
    check_economy(q, cash, known, defenses, holds, markets, total_v)
    markets.check(q, last)
    return Game(q, early, focused, flips, repeats, late, loops, ca.periodic(transfers),
                phases, counters, missed + q["turns"] - turns)


def check_economy(q, cash, known, defenses, holds, markets, total_v):
    p = q["players"]
    for field in ("purchases", "used"):
        inventory = q[field]
        require(isinstance(inventory, dict) and all(code in PRICE and type(count) is int and count > 0
                for code, count in inventory.items()), f"invalid {field}")
    purchases = q["purchases"]
    deployed = sum(t[10] + t[11] for t in q["trace"])
    unrecorded = sum(q["used"].values()) - deployed
    require(unrecorded > 0 if q["result"] == "battle_timeout" else unrecorded == 0,
            "unit appearances do not match battle traces")
    require(all(code in purchases for code in q["used"] if code.startswith("N")),
            "unpaid neutral in battle")
    require(len(q["economy"]) == p, "missing ledger")
    for s, entry in enumerate(q["economy"]):
        require(vector(entry, 6), "invalid ledger")
        gold, bought, upgrades, stationed, defended, held = entry
        fees = q["site_fees"][s]
        require(defended == defenses[s] and held == holds[s]
                and upgrades % 80 == 0 and fees % 80 == 0 and fees <= 80 * len(markets.eligible[s])
                and gold <= cash[s] and (not known[s] or gold == cash[s])
                and gold + bought + upgrades + q["supply"][s] + fees == 300 + q["income"][s],
                f"seat {s}: ledger mismatch")
    require(sum(e[1] for e in q["economy"]) == sum(PRICE[c] * n for c, n in purchases.items())
            and sum(e[3] for e in q["economy"]) <= sum(purchases.values()), "recruit spending mismatch")
    require(sum(e[2] for e in q["economy"]) >= 960 * total_v, "unfunded level V upgrades")


@dataclass
class Batch:
    name: str
    meta: dict
    tasks: dict
    games: dict
    boards: dict
    merged: bool
    snapshot_verified: bool = False

    @property
    def players(self):
        return MODES[self.meta["mode"]]

    @property
    def block_size(self):
        return self.players * len(layouts(self.players))

    @property
    def complete(self):
        return self.merged and len(self.games) == len(self.tasks)


def assemble(name, meta, tasks, outputs, merged):
    lookup = {v["key"]: k for k, v in tasks.items()}
    games, boards = {}, {}
    for result in outputs:
        require(isinstance(result, dict), "invalid result")
        key = result.get("key")
        require(key in lookup, f"unknown result {key}")
        k = lookup[key]
        require(k not in games, f"duplicate result {key}")
        case = tasks[k]
        require(not merged or case.keys() <= result.keys(), f"{key}: merged row lacks inputs")
        require(all(type(result.get(field, v)) is type(v) and result.get(field, v) == v
                    for field, v in case.items()), f"{key}: case changed")
        row = {**case, **result}
        try:
            b = board(row)
            require(boards.setdefault(k[0], b) == b, "map or site changed within block")
            games[k] = inspect(row)
        except (KeyError, TypeError, ValueError, IndexError) as exc:
            raise ValueError(f"{key}: {exc}") from exc
    require(len({b.map_id for b in boards.values()}) == len(boards), "repeated map_id across blocks")
    return Batch(name, meta, tasks, games, boards, merged)


def verify_snapshot(path, meta):
    """Copied JSON-only runs are analyzable, but do not claim a verified simulator."""
    project = path / "sim"
    if not project.is_dir():
        return False
    root = project.resolve()
    hashes = meta.get("hashes")
    required = {"core/campaign.gd", "core/world.gd", "core/map/regions.gd",
                "tests/balance/runner.gd", f"data/profiles/{meta['profile']}.json"}
    require(isinstance(hashes, dict) and required <= hashes.keys(), "incomplete snapshot manifest")
    for relative, expected in hashes.items():
        asset = (root / relative).resolve()
        require(asset.is_relative_to(root) and asset.is_file()
                and hashlib.sha256(asset.read_bytes()).hexdigest() == expected,
                f"{path.name}: snapshot mismatch for {relative}")
    return True


def read_run(run, partial=False):
    path = Path(run)
    if not path.is_absolute() and len(path.parts) == 1:
        path = ca.RUNS / path
    meta = json.loads((path / "manifest.json").read_text(encoding="utf-8-sig"))
    inputs = (path / "cases.jsonl").read_text(encoding="utf-8-sig")
    require(hashlib.sha256(inputs.encode()).hexdigest() == meta.get("inputs_sha256"),
            f"{path.name}: inputs_sha256 mismatch")
    tasks = plan(meta, list(map(json.loads, inputs.splitlines())))
    verified = verify_snapshot(path, meta)
    final = path / "results.jsonl"
    merged = final.exists()
    if merged:
        outputs = ca.records(final, live=partial)
    else:
        require(partial, f"{path.name} incomplete (use --partial for provisional counts)")
        outputs = itertools.chain.from_iterable(ca.records(p, live=True) for p in sorted(path.glob("batch*.out")))
    batch = assemble(path.name, meta, tasks, outputs, merged)
    batch.snapshot_verified = verified
    require(partial or batch.complete, f"{path.name}: missing results")
    return batch


def labels(q, side):
    p = q["players"]
    return q["seats"][side], SEATS[p][side], str(1 + (side - q["first"]) % p)


def axes(p):
    return {"race": RACES, "seat": SEATS[p], "order": tuple(str(i + 1) for i in range(p))}


def counts(games):
    out = Counter()
    for g in games:
        q = g.row
        out[q["result"]] += 1
        out["first_v"] += bool(q["first_v"])
        out["focused"] += bool(g.focused)
        out["loop"] += bool(g.loops)
        out["periodic"] += bool(g.periodic)
        out["lair"] += any(q["lair"]["claims"])
        out["dragon"] += any(q["lair"]["buys"])
        if q["winner"] >= 0:
            for axis, v in zip(axes(q["players"]), labels(q, q["winner"])):
                out[f"{axis}_{v}"] += 1
    return out


def denominators(games, p):
    d = dict.fromkeys(EVENTS, len(games))
    for axis, values in axes(p).items():
        for v in values:
            d[f"{axis}_{v}"] = (sum(v in g.row["seats"][:p] for g in games)
                                if axis == "race" else len(games))
    return d


def bootstrap(batch, bases, draws, seed, trial=None):
    """Resample maps, preserving whole rotations and the pairing of both profiles."""
    require(type(draws) is int and draws >= 0, "invalid number of bootstrap draws")
    if not draws or not batch.complete or (trial and not trial.complete) or len(batch.boards) < 2:
        return None, {}
    blocks = defaultdict(list)
    for k in sorted(batch.games):
        blocks[k[0]].append(k)
    groups = defaultdict(list)
    for rep, keys in blocks.items():
        require(len(keys) == batch.block_size, "incomplete map block")
        x = counts(batch.games[k] for k in keys)
        if trial:
            delta = counts(trial.games[k] for k in keys)
            delta.subtract(x)
            x = delta
        groups[batch.boards[rep].variant].append(x)
    # One map in a road stratum cannot estimate within-stratum variation.
    # Never turn a one-per-road smoke test into zero-width precision claims.
    if min(map(len, groups.values())) < 2:
        return None, {}
    rng = random.Random(seed)
    distribution = defaultdict(list)
    for _ in range(draws):
        sample = [rng.choice(group) for group in groups.values() for _ in group]
        # Every whole block has the same exposure for a given race.
        for k, n in bases.items():
            distribution[k].append(sum(x[k] for x in sample) / n)
    ci = {}
    for k, values in distribution.items():
        values.sort()
        ci[k] = [values[int((draws - 1) * t + .5)] for t in (.025, .975)]
    info = dict(draws=draws, seed=seed, strata={k: len(v) for k, v in groups.items()},
                unit=f"{batch.block_size}-game map block", paired=bool(trial), method="percentile95")
    return info, ci


def coverage(b):
    p = b.players
    by_block = Counter(k[0] for k in b.games)
    return dict(run=b.name, profile=b.meta["profile"], topology=b.meta["mode"], players=p,
                cities=12*p, habitats=4*p, lairs=int(p > 2), road_count=16*p + len(CROSS[p]),
                seed=b.meta["seed"], cap=b.meta["cap"], map_version=2, expected=len(b.tasks), n=len(b.games),
                complete=b.complete, merged=b.merged, snapshot_verified=b.snapshot_verified,
                blocks=b.meta["rounds"], block_size=b.block_size,
                planned_active_layouts=len({s[:p] for _, s, _ in b.tasks}),
                complete_blocks=sum(n == b.block_size for n in by_block.values()),
                observed_boards=dict(Counter(x.variant for x in b.boards.values())),
                site_ids=len(b.boards), fallbacks=sum(x.attempt == 0 for x in b.boards.values()))


def activity(games):
    rows = [g.row for g in games]
    paid = Counter()
    for q in rows:
        paid.update(q["purchases"])
    totals = dict(income=sum(sum(q["income"]) for q in rows),
                  supply=sum(sum(q["supply"]) for q in rows),
                  site_fees=sum(sum(q["site_fees"]) for q in rows))
    for j, field in enumerate(("gold", "recruit", "upgrade", "stationed", "defenses", "holds")):
        totals[field] = sum(e[j] for q in rows for e in q["economy"])
    totals["purchases"] = sum(paid.values())
    totals["habitat_cards"] = sum(n for c, n in paid.items() if c.startswith("N") and c != "N11")
    distant = [t for q in rows for t in q["trace"] if t[2] >= 0 and not t[12]]
    return dict(economy=totals,
                lair=dict(claims=sum(sum(q["lair"]["claims"]) for q in rows), buys=paid["N11"],
                          occupied_at_stop=sum(q["lair"]["gate"] >= 0 for q in rows)),
                diplomacy=dict(alliances=sum(q["ally"] for q in rows), betrayals=sum(q["betray"] for q in rows)),
                battles=dict(n=sum(q["fights"] for q in rows), draws=sum(q["draws"] for q in rows),
                             ticks=sum(q["battle_ticks"] for q in rows),
                             ticks_p50=median(t[5] for q in rows for t in q["trace"]),
                             counterattacks=sum(g.counters for g in games),
                             declined_counters=sum(g.missed for g in games),
                             without_king=len(distant), held_without_king=sum(t[4] != 0 for t in distant)))


def report(batch, draws=2000, seed=20261225, examples=2):
    require(type(examples) is int and examples >= 0, "invalid example limit")
    games = [batch.games[k] for k in sorted(batch.games)]
    n, p = len(games), batch.players
    data = coverage(batch)
    totals, bases = counts(games), denominators(games, p)
    data["bootstrap"], ci = bootstrap(batch, bases, draws, seed)
    data["results"] = {k: totals[k] for k in RESULTS}
    data["rounds"] = dict(unified_p50=median(g.row["round"] for g in games if g.row["winner"] >= 0),
                          observed_p50=median(g.row["round"] for g in games))
    data["events"] = {k: dict(n=totals[k], rate=rate(totals[k], n), ci95=ci.get(k)) for k in EVENTS}
    data["phases"] = {}
    for k in MILESTONES:
        reached = [g.phases[k] for g in games if k in g.phases]
        data["phases"][k] = dict(n=len(reached), round_p50=median(reached))
    data["first_v"] = dict(absent=n - totals["first_v"], round_p50=data["phases"]["first_v"]["round_p50"])
    data["early"] = dict(through=ca.EARLY, attacks=sum(sum(g.early.values()) for g in games),
                         focused_seat_rounds=sum(sum(g.focused.values()) for g in games))
    data["opening_counts"] = {s: sum(g.row["first"] == i for g in games) for i, s in enumerate(SEATS[p])}
    data["first_five_n"] = [sum(g.row["round"] > t for g in games) for t in range(5)]
    for j, (axis, values) in enumerate(axes(p).items()):
        data[axis] = {}
        for v in values:
            k = f"{axis}_{v}"
            entries = [(g, i) for g in games for i in range(p) if labels(g.row, i)[j] == v]
            exposure = [sum(g.row["round"] > t for g, i in entries) for t in range(5)]
            lands = [rate(sum(g.row["history"][t]["lands"][i] for g, i in entries if g.row["round"] > t),
                          exposure[t]) for t in range(5)]
            data[axis][v] = dict(n=bases[k], wins=totals[k], rate=rate(totals[k], bases[k]), ci95=ci.get(k),
                                 lands=lands, first_five_n=exposure,
                                 first_v=sum(bool(g.row["first_v"]) and g.row["first_v"][2] == i for g, i in entries),
                                 attacks_received=sum(g.early[i] for g, i in entries),
                                 focused=sum(g.focused[i] for g, i in entries),
                                 claims=sum(g.row["lair"]["claims"][i] for g, i in entries),
                                 dragons=sum(g.row["lair"]["buys"][i] for g, i in entries))
    data["roads"] = {}
    for road in sorted(data["observed_boards"]):
        arm = [g for g in games if g.row["variant"] == road]
        outcomes = counts(arm)
        denom = denominators(arm, p)
        entry = dict(n=len(arm), **{k: outcomes[k] for k in (*RESULTS, "loop", "periodic")})
        entry["race_n"] = {v: denom["race_" + v] for v in RACES}
        for axis, values in axes(p).items():
            entry[f"{axis}_wins"] = {v: outcomes[f"{axis}_{v}"] for v in values}
        data["roads"][road] = entry
    data.update(activity(games))
    data["exchanges"] = ca.repeated(games, examples)
    return data


def paired(a, b, draws=2000, seed=20261225, examples=2):
    """Compare trial minus control at identical map, AI, layout and first seat."""
    require(type(examples) is int and examples >= 0, "invalid example limit")
    require(a.meta["mode"] == b.meta["mode"] and a.meta["seed"] == b.meta["seed"]
            and a.tasks.keys() == b.tasks.keys(), "different experimental designs")
    for k in sorted(a.tasks):
        left, right = a.tasks[k], b.tasks[k]
        for field in ("seed", "map_seed", "players", "rep", "seats", "first", "limit"):
            require(left[field] == right[field], f"{k}: paired {field} mismatch")
    checked = a.boards.keys() & b.boards.keys()
    for i in checked:
        require(a.boards[i] == b.boards[i], f"block {i}: paired map_id, site_id or generation mismatch")
    keys = sorted(a.games.keys() & b.games.keys())
    pairs = [(a.games[k].row, b.games[k].row) for k in keys]
    bases = denominators([a.games[k] for k in keys], a.players)
    info, ci = bootstrap(a, bases, draws, seed, b)
    x, y = (counts(batch.games[k] for k in keys) for batch in (a, b))
    metrics = {k: dict(n=n, control=rate(x[k], n), trial=rate(y[k], n), delta=rate(y[k] - x[k], n),
                       ci95=ci.get(k)) for k, n in bases.items()}
    both = [(p, q) for p, q in pairs if p["winner"] >= 0 and q["winner"] >= 0]
    changes = [dict(control=p["key"], trial=q["key"], first=p["first"], seats=p["seats"], map_seed=p["map_seed"],
                    winners=[p["winner"], q["winner"]], rounds=[p["round"], q["round"]])
               for p, q in pairs if p["result"] != q["result"]]
    ha, hb = a.meta.get("hashes", {}), b.meta.get("hashes", {})
    changed = sorted(k for k in ha.keys() | hb.keys() if ha.get(k) != hb.get(k))
    return dict(control=a.name, trial=b.name, players=a.players, topology=a.meta["mode"],
                complete=a.complete and b.complete, merged=a.merged and b.merged,
                snapshots_verified=a.snapshot_verified and b.snapshot_verified,
                same_core=not any(k.endswith(".gd") for k in changed) if ha and hb else None,
                n=len(pairs), expected=len(a.tasks), site_ids_checked=len(checked),
                changed_inputs=changed, bootstrap=info, metrics=metrics,
                gained_unified=sum(p["winner"] < 0 <= q["winner"] for p, q in pairs),
                lost_unified=sum(q["winner"] < 0 <= p["winner"] for p, q in pairs),
                both_unified=len(both), winner_changed=sum(p["winner"] != q["winner"] for p, q in both),
                round_delta_p50_both=median(q["round"] - p["round"] for p, q in both),
                examples=changes[:examples])


def audit(run, *, partial=False, draws=2000, seed=20261225, examples=2):
    return report(read_run(run, partial), draws, seed, examples)


def compare(control, trial, *, partial=False, draws=2000, seed=20261225, examples=2):
    return paired(read_run(control, partial), read_run(trial, partial), draws, seed, examples)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control")
    parser.add_argument("trial", nargs="?")
    parser.add_argument("--partial", action="store_true", help="allow unfinished batches without intervals")
    parser.add_argument("--draws", type=int, default=2000)
    parser.add_argument("--seed", type=int, default=20261225, help="bootstrap seed")
    parser.add_argument("--examples", type=int, default=2)
    args = parser.parse_args()
    opts = dict(partial=args.partial, draws=args.draws, seed=args.seed, examples=args.examples)
    data = compare(args.control, args.trial, **opts) if args.trial else audit(args.control, **opts)
    print(json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":")))


if __name__ == "__main__":
    main()
