"""Audit the 4 rotations x 4 opening seats in each Godot campaign block.

    python tools/continent_audit.py c8_train --partial
    python tools/continent_audit.py old_profile new_profile
    python tools/continent_audit.py c8_example24 c8_train --contrast
    python tools/continent_audit.py c8_retest_beta2 --subset --partial

Counts use all observed games, including round limits and battle timeouts.
Only merged results with all cases can yield block bootstrap intervals.
The order labels 1..4 mean initial turn order relative to the first seat.
Focused counts defender-rounds with attacks by multiple rivals in rounds 1..20.
Loop counts runs of 10+ rounds with unchanged territory totals and at least
two enemy conquests each round. Periodic counts exact repetitions of the
ordered conquest sequence. These two indicators may overlap.
The trace records deployed army power excluding kings, in gold equivalents.
Supply in an example is measured over the displayed interval, by attacker.
"""
import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
import hashlib
import itertools
import json
from pathlib import Path
import random
import statistics as st
from typing import NamedTuple

RUNS = Path(__file__).resolve().parents[1] / "bench"
RACES = "HOUE"
SEATS = ("NW", "NE", "SE", "SW")
ORDERS = ("1", "2", "3", "4")
ROADS = ("AB", "XY", "AY", "BX")
LEGACY = ("legacy20", "formula20")
CELLS = {(RACES[i:] + RACES[:i], j) for i in range(4) for j in range(4)}
EARLY, RETAKE, LOOP = 20, 4, 10


def require(ok, message):
    if not ok:
        raise ValueError(message)


def number(x):
    return type(x) is int or (type(x) is float and x.is_integer())


def valid_id(value):
    return isinstance(value, str) and len(value) == 16 and all(c in "0123456789abcdef" for c in value)


def median(values):
    data = list(values)
    return st.median(data) if data else None


def rate(n, total):
    return n / total if total else None


def labels(row, side):
    return row["seats"][side], SEATS[side], ORDERS[(side - row["first"]) % 4]


def plan(meta, cases, subset=False):
    """Check the entire planned crossing before reading any completed games."""
    mode, blocks = meta["mode"], meta["rounds"]
    require(mode in (*LEGACY, "example24", "continent"), "expected a campaign topology")
    require(type(meta["cap"]) is int and 1 <= meta["cap"] <= 1000, "invalid round limit")
    require(type(blocks) is int and blocks > 0 and 0 < len(cases) == meta["cases"] <= 16 * blocks
            and (subset or len(cases) == 16 * blocks), "incomplete design")
    require(len({c["key"] for c in cases}) == len(cases), "duplicate input key")
    tasks = {}
    seeds = {}
    for c in cases:
        rep, seats, first = c["rep"], c["seats"], c["first"]
        require(c["mode"] == "war" and c["topology"] == mode and c["limit"] == meta["cap"],
                f"{c['key']}: topology or limit mismatch")
        require(all(type(c[k]) is int for k in ("rep", "first", "seed", "map_seed"))
                and 0 <= rep < blocks and (seats, first) in CELLS
                and 0 <= c["seed"] < 2**30 and 0 <= c["map_seed"] < 2**31,
                f"{c['key']}: invalid seed, rotation or opening")
        pair = c["map_seed"], c["seed"]
        require(seeds.setdefault(rep, pair) == pair, f"block {rep}: map or AI seed changed")
        tasks[rep, seats, first] = c
    require(len(tasks) == len(cases), "duplicate or missing rotation / opening")
    require(len({ai for _, ai in seeds.values()}) == len(seeds), "reused AI seed")
    maps = {m for m, _ in seeds.values()}
    if mode == "continent":
        require(len(maps) == len(seeds), "reused map seed")
    if mode in LEGACY:
        require(maps == {0}, "unexpected legacy map seed")
    return tasks


class Board(NamedTuple):
    map_id: str
    cities: int
    version: int
    variant: str
    rules: str
    attempt: int
    site_id: str | None


def board(row):
    mode = row["topology"]
    attempt = row["attempt"]
    require(type(attempt) is int and 0 <= attempt <= 8, "bad generation attempt")
    if mode in LEGACY:
        expected = (20, 0, "legacy", "legacy-120" if mode == "legacy20" else "control-20-150-80")
    else:
        road = ROADS[(row["map_seed"] + attempt - 1) % 4] if attempt else "AB"
        expected = (24, 1, road, "continent-150-80")
    identity = tuple(row[k] for k in ("n", "map_version", "variant", "rules_id"))
    require(identity == expected and (mode == "continent" or attempt == 0), "map metadata mismatch")
    require(valid_id(row["map_id"]), "invalid map_id")
    site_id = row.get("site_id")
    if "site_id" in row:
        require(site_id == "" if mode in LEGACY else valid_id(site_id), "invalid site_id")
    return Board(row["map_id"], *identity, attempt, site_id)


def periodic(transfers):
    """Longest repeated per-round conquest sequence, including gaps between attacks.

    Match the ordered (attacker, former owner, city) triples. Require activity,
    at least three whole cycles and at least LOOP rounds. Prefer the shortest
    period on ties. This describes conquests, not repetition of the entire state.
    """
    n = len(transfers)
    best = None
    for period in range(1, n // 3 + 1):
        matches = 0
        for i in range(period, n + 1):
            if i < n and transfers[i] == transfers[i - period]:
                matches += 1
                continue
            span = period + matches
            if (span >= max(LOOP, 3 * period) and (not best or span > best[1] - best[0] + 1)
                    and any(transfers[i - span:i - span + period])):
                best = (i - span + 1, i, period)
            matches = 0
    return best


@dataclass
class Game:
    row: dict
    early: Counter             # attacks received, by seat
    focused: Counter           # seat-rounds with at least two distinct attackers
    flips: int                 # enemy-held city conquered
    recaptures: int            # another conquest in the preceding RETAKE rounds
    late_recaptures: int
    loops: list                # inclusive round intervals
    periodic: tuple | None     # start, end, period of longest repeating sequence


def inspect(q):
    """Replay ownership and cross-check trace, round history and the final ledger."""
    n, end, result = q["n"], q["round"], q["result"]
    limit, winner = q["limit"], q["winner"]
    history, supply, trace = q["history"], q["supply_history"], q["trace"]
    require(result in ("unified", "round_limit", "battle_timeout"), "unknown outcome")
    require(type(end) is int and type(winner) is int and 0 <= end <= limit
            and (result != "round_limit" or end == limit)
            and (result != "battle_timeout" or end < limit), "wrong round count")
    require(end == len(history) == len(supply) and len(trace) == q["fights"]
            and q["battle_ticks"] == sum(t[5] for t in trace), "history or trace length mismatch")
    require(q["first_five_rounds"] == [h["lands"] for h in history[:5]], "opening mismatch")
    require(sum(t[4] == 2 for t in trace) == q["draws"], "draw count mismatch")
    first_v = q["first_v"]
    last = end + (result == "battle_timeout")  # timeout may interrupt a partial round
    require((first_v == [] and q["five"] == -1) or
            (len(first_v) == 3 and all(type(v) is int for v in first_v)
             and 1 <= first_v[0] == q["five"] <= last
             and 0 <= first_v[1] < n and 0 <= first_v[2] < 4), "invalid first V")
    owners = [-1] * n
    for seat, city in enumerate((0, 6, 12, 18) if n == 24 else (0, 4, 19, 15)):
        owners[city] = seat
    by_turn = defaultdict(dict)
    previous = (0, 0)
    for t in trace:
        turn, a, d, city, outcome, tick, left, right = t[:8]
        order = (turn, (a - q["first"]) % 4)
        require(len(t) >= 17 and all(type(x) is int for x in t[:8]) and previous < order and 1 <= turn <= last
                and 0 <= a < 4 and -1 <= d < 4 and a != d and 0 <= city < n,
                "invalid attack order or seat")
        require(outcome in (0, 1, 2) and tick >= 0 and left >= 0 and right >= 0
                and (left > 0) == (outcome == 0) and (right > 0) == (outcome == 1)
                and all(number(x) and x >= 0 for x in t[8:17]) and t[12] <= 1,
                "invalid battle outcome or force data")
        previous = order
        by_turn[turn][a] = t
    prior = [1] * 4
    spent = [0] * 4
    stale = longest = first_loop = total_v = 0
    flips = repeats = late = 0
    last_flip, loops = {}, []
    transfers = [[] for _ in history]
    early, focused = Counter(), Counter()
    defenses, holds = Counter(), Counter()
    for turn in range(1, last + 1):
        taken = 0
        attackers = defaultdict(set)
        cost = supply[turn - 1] if turn <= end else q["supply"]
        require(len(cost) == 4 and all(number(v) and v >= spent[i] for i, v in enumerate(cost)),
                "invalid cumulative supply")
        for pos in range(4):
            a = (q["first"] + pos) % 4
            if turn == q["five"] and first_v[2] == a:
                require(owners[first_v[1]] == a, "first V upgraded by non-owner")
            t = by_turn[turn].get(a)
            if t is None:
                continue
            d, city, outcome = t[2:5]
            require(owners[city] == d, "trace defender disagrees with city ownership")
            require(cost[a] - spent[a] == t[14], "attack supply mismatch")
            if d >= 0:
                defenses[d] += 1
                holds[d] += outcome != 0
                if turn <= EARLY:
                    early[d] += 1
                    attackers[d].add(a)
                if outcome == 0:
                    taken += 1
                    if turn <= end:
                        transfers[turn - 1].append((a, d, city))
                    if city in last_flip and turn - last_flip[city] <= RETAKE:
                        repeats += 1
                        late += turn > EARLY
                    last_flip[city] = turn
            if outcome == 0:
                owners[city] = a
        focused.update(d for d, sides in attackers.items() if len(sides) >= 2)
        flips += taken
        if turn > end:
            break
        h = history[turn - 1]
        lands = [owners.count(i) for i in range(4)]
        base = history[turn - 4]["lands"] if turn > 3 else [1] * 4
        require(h["cycle"] == turn and h["lands"] == lands
                and h["net"] == [v - b for v, b in zip(lands, base)]
                and len(h["threat"]) == len(h["five"]) == 4
                and all(number(v) and v >= 0 for v in h["threat"] + h["five"])
                and all(0 <= h["five"][i] <= lands[i] for i in range(4)), "invalid round history")
        require(sum(h["five"]) >= total_v and
                bool(sum(h["five"])) == (0 < q["five"] <= turn), "inconsistent V history")
        total_v = sum(h["five"])
        if total_v:
            require(h["five"][owners[first_v[1]]] > 0, "first V lost from ownership history")
        unchanged = lands == prior
        stale = stale + 1 if turn > 1 and unchanged else 0
        longest = max(longest, stale)
        if unchanged and taken >= 2:
            first_loop = first_loop or turn
        elif first_loop:
            if turn - first_loop >= LOOP:
                loops.append((first_loop, turn - 1))
            first_loop = 0
        prior, spent = lands, cost
    if first_loop and end - first_loop + 1 >= LOOP:
        loops.append((first_loop, end))
    require(owners == q["map"] and longest == q["stale"], "final map or stale count mismatch")
    deaths = dict((side, turn) for turn, side in q["dead"])
    require(len(deaths) == len(q["dead"]) <= 3 and
            all(side in range(4) and side not in owners and 1 <= turn <= last for side, turn in deaths.items())
            and all(t[0] <= deaths.get(t[1], last) for t in trace), "invalid elimination")
    if result == "unified":
        require(winner in range(4) and owners == [winner] * n and len(q["dead"]) == 3
                and {s for _, s in q["dead"]} == set(range(4)) - {winner}, "invalid winner")
    else:
        require(winner == -1, "winner in an unresolved campaign")
    require(result == "battle_timeout" or spent == q["supply"], "final supply mismatch")
    require(len(q["economy"]) == len(q["income"]) == len(q["supply"]) == 4, "missing ledger")
    fees = q.get("site_fees", [0] * 4)
    require(len(fees) == 4 and all(number(v) and v >= 0 for v in fees)
            and (n == 24 or not any(fees)), "invalid site fees")
    for i, (gold, bought, upgrades, stationed, defended, held) in enumerate(q["economy"]):
        require(all(number(v) and v >= 0 for v in (*q["economy"][i], q["income"][i]))
                and defended == defenses[i] and held == holds[i]
                and gold + bought + upgrades + q["supply"][i] + fees[i] == 300 + q["income"][i],
                "ledger mismatch")
    return Game(q, early, focused, flips, repeats, late, loops, periodic(transfers))


@dataclass
class Batch:
    name: str
    meta: dict
    tasks: dict
    games: dict
    boards: dict
    merged: bool

    @property
    def subset(self):
        return len(self.tasks) < 16 * self.meta["rounds"]

    @property
    def complete(self):
        return self.merged and not self.subset


def assemble(name, meta, tasks, outputs, merged):
    """Join by case key, never by the completion order of worker processes."""
    lookup = {v["key"]: k for k, v in tasks.items()}
    games, boards = {}, {}
    for out in outputs:
        key = out["key"]
        require(key in lookup, f"unknown result {key}")
        index = lookup[key]
        require(index not in games, f"duplicate result {key}")
        case = tasks[index]
        require(all(out.get(k, v) == v for k, v in case.items()), f"{key}: input changed")
        row = {**case, **out}
        try:
            stamp = board(row)
            require(boards.setdefault(index[0], stamp) == stamp, "map changed within block")
            games[index] = inspect(row)
        except (KeyError, IndexError, ValueError, TypeError) as exc:
            raise ValueError(f"{key}: {exc}") from exc
    complete = merged and len(games) == len(tasks)
    require(len({b.site_id is None for b in boards.values()}) <= 1, "mixed site_id coverage")
    if meta["mode"] == "continent":
        ids = {b.map_id for b in boards.values()}
        require(len(ids) == len(boards), "repeated map_id across random boards")
        if len(boards) == meta["rounds"] and len(boards) % 4 == 0:
            roads = Counter(b.variant for b in boards.values())
            require(all(roads[r] == len(boards) // 4 for r in ROADS), "unbalanced road variants")
    else:
        # The example fixes towns and roads. Its site stream still uses the block seed.
        require(len({b[:-1] for b in boards.values()}) <= 1, "fixed map changed between blocks")
    return Batch(name, meta, tasks, games, boards, complete)


def records(path, live=False):
    # A live writer can end mid-codepoint. Decode only after finding the newline.
    with path.open("rb") as stream:
        for line in stream:
            if live and not line.endswith(b"\n"):
                break
            yield json.loads(line)


def read_run(run, partial=False, subset=False):
    path = Path(run)
    if not path.is_absolute() and len(path.parts) == 1:
        path = RUNS / path
    meta = json.loads((path / "manifest.json").read_text(encoding="utf-8-sig"))
    inputs = (path / "cases.jsonl").read_text(encoding="utf-8-sig")
    require(hashlib.sha256(inputs.encode()).hexdigest() == meta["inputs_sha256"],
            f"{path.name}: inputs_sha256 mismatch")
    tasks = plan(meta, list(map(json.loads, inputs.splitlines())), subset)
    final = path / "results.jsonl"
    merged = final.exists()
    if merged:
        outputs = records(final, live=partial)
    else:
        require(partial, f"{path.name} incomplete (use --partial for provisional counts)")
        outputs = itertools.chain.from_iterable(records(p, live=True) for p in sorted(path.glob("batch*.out")))
    batch = assemble(path.name, meta, tasks, outputs, merged)
    require(partial or batch.merged, f"{path.name}: missing results")
    return batch


def counts(games):
    """Integer event totals for a shared all-games denominator."""
    totals = Counter()
    for g in games:
        q = g.row
        if q["winner"] >= 0:
            totals["unified"] += 1
            for axis, label in zip(("race", "seat", "order"), labels(q, q["winner"])):
                totals[f"{axis}_{label}"] += 1
        totals["first_v"] += bool(q["first_v"])
        totals["focused"] += bool(g.focused)
        totals["loop"] += bool(g.loops)
        totals["periodic"] += bool(g.periodic)
    return totals


EVENTS = ("unified", "first_v", "focused", "loop", "periodic")
METRICS = list(EVENTS) + [
    f"{axis}_{key}" for axis, keys in (("race", RACES), ("seat", SEATS), ("order", ORDERS)) for key in keys
]


def bootstrap(groups, draws, seed):
    """Resample whole map + AI blocks. Paired arms share each resampled index."""
    require(draws >= 0, "negative number of bootstrap draws")
    if not draws or not groups or min(map(len, groups.values())) < 2:
        return None, {}
    rng = random.Random(seed)
    size = 16 * sum(map(len, groups.values()))
    distribution = defaultdict(list)
    for _ in range(draws):
        sample = [rng.choice(blocks) for blocks in groups.values() for _ in blocks]
        for k in METRICS:
            distribution[k].append(sum(vec[k] for vec in sample) / size)
    intervals = {}
    for k, values in distribution.items():
        values.sort()
        intervals[k] = [values[int((draws - 1) * p + .5)] for p in (.025, .975)]
    info = dict(draws=draws, seed=seed, strata={k: len(v) for k, v in groups.items()},
                unit="16-game block", method="percentile95")
    return info, intervals


def strata(batch, keys, other=None):
    by_rep = defaultdict(list)
    for k in sorted(keys):
        by_rep[k[0]].append(k)
    groups = defaultdict(list)
    for rep, block in by_rep.items():
        require(len(block) == 16, "incomplete bootstrap block")
        vector = counts(batch.games[k] for k in block)
        if other:
            # Counter subtraction via '-' would discard negative differences.
            contrast = counts(other.games[k] for k in block)
            contrast.subtract(vector)
            vector = contrast
        road = batch.boards[rep].variant
        if other and other.meta["mode"] == "continent":
            road = other.boards[rep].variant
        groups[road].append(vector)
    return dict(sorted(groups.items()))


def loop_example(game, start, end, period=None):
    q = game.row
    traces = [t for t in q["trace"] if start <= t[0] <= end and t[2] >= 0]
    captures = Counter(t[3] for t in traces if t[4] == 0)
    prior = q["supply_history"][start - 2] if start > 1 else [0] * 4
    armies = {}
    for i, race in enumerate(q["seats"]):
        attacks = [t for t in traces if t[1] == i]
        if not attacks:
            continue
        armies[race] = dict(attacks=len(attacks), won=sum(t[4] == 0 for t in attacks),
                            attack_p50=median(t[8] for t in attacks), defense_p50=median(t[9] for t in attacks),
                            defenders_p50=median(t[11] for t in attacks), relief_cards_p50=median(t[13] for t in attacks),
                            attack_supply_p50=median(t[14] for t in attacks),
                            total_supply=q["supply_history"][end - 1][i] - prior[i])
    costs = [s["total_supply"] for s in armies.values()]
    return dict(key=q["key"], result=q["result"], variant=q["variant"], map_seed=q["map_seed"],
                ai_seed=q["seed"], seats=q["seats"], first=q["first"], rounds=[start, end], period=period,
                lands=q["history"][end - 1]["lands"], conquests=captures.most_common(),
                defender_kings=sum(t[12] for t in traces), by_attacker=armies,
                supply_range=max(costs) - min(costs))


def repeated(games, examples):
    episodes = [(g, a, b) for g in games for a, b in g.loops]
    periodic_runs = [(g, *g.periodic) for g in games if g.periodic]
    # Include both definitions, at most one detailed example per campaign.
    candidates = sorted(periodic_runs + episodes, key=lambda x: (x[1] - x[2], x[0].row["key"]))
    longest = {}
    for item in candidates:
        longest.setdefault(item[0].row["key"], item)
    flips = sum(g.flips for g in games)
    sieges = [t for g in games for t in g.row["trace"] if t[2] >= 0]
    tail = [t for g in games if g.row["result"] == "round_limit"
            for t in g.row["trace"] if t[2] >= 0 and t[0] > g.row["round"] - 25]
    return dict(sieges=len(sieges), held=len(sieges) - flips, flips=flips,
                repeat_window=RETAKE, repeat_flips=sum(g.recaptures for g in games),
                repeat_after_20=sum(g.late_recaptures for g in games),
                min_loop_rounds=LOOP, episodes=len(episodes),
                rounds=sum(b - a + 1 for _, a, b in episodes),
                longest=max((b - a + 1 for _, a, b in episodes), default=0),
                round_limits_with_loop=sum(bool(g.loops) and g.row["result"] == "round_limit" for g in games),
                round_limits_periodic=sum(g.row["result"] == "round_limit" for g, *_ in periodic_runs),
                longest_periodic=max((b - a + 1 for _, a, b, _ in periodic_runs), default=0),
                round_limit_last_25=dict(sieges=len(tail), flips=sum(t[4] == 0 for t in tail),
                                         defender_kings=sum(t[12] for t in tail),
                                         attack_p50=median(t[8] for t in tail),
                                         defense_p50=median(t[9] for t in tail),
                                         attack_supply_p50=median(t[14] for t in tail)),
                examples=[loop_example(*item) for item in list(longest.values())[:examples]])


def coverage(batch, include_boards):
    counts_by_rep = Counter(k[0] for k in batch.games)
    meta = batch.meta
    roads = Counter(b.variant for b in batch.boards.values())
    result = dict(run=batch.name, profile=meta["profile"], topology=meta["mode"],
                  seed=meta["seed"], cap=meta["cap"], expected=len(batch.tasks),
                  n=len(batch.games), complete=batch.complete, blocks=meta["rounds"],
                  subset=batch.subset, merged=batch.merged,
                  complete_blocks=sum(n == 16 for n in counts_by_rep.values()),
                  observed_boards=dict(roads), map_versions=sorted({b.version for b in batch.boards.values()}),
                  site_ids=sum(bool(b.site_id) for b in batch.boards.values()),
                  fallbacks=sum(b.attempt == 0 for b in batch.boards.values()) if meta["mode"] == "continent" else 0,
                  rules=sorted({b.rules for b in batch.boards.values()}),
                  screening_192=batch.complete and meta["mode"] == "continent" and meta["cap"] == 100
                  and all(roads[r] == 3 for r in ROADS))
    if include_boards:
        result["boards"] = []
        block_cases = {k[0]: task for k, task in batch.tasks.items()}
        for i, task in sorted(block_cases.items()):
            b = batch.boards.get(i)
            result["boards"].append(dict(rep=i, map_seed=task["map_seed"], ai_seed=task["seed"],
                                         n=counts_by_rep[i], map_id=b.map_id if b else None,
                                         site_id=b.site_id if b else None,
                                         variant=b.variant if b else None, attempt=b.attempt if b else None))
    return result


def report(batch, draws=2000, seed=20261225, examples=2, boards=False):
    """Return JSON-ready counts and rates. Empty observations have no rate."""
    require(examples >= 0, "negative example limit")
    games = [batch.games[k] for k in sorted(batch.games)]
    n = len(games)
    stats = coverage(batch, boards)
    totals = counts(games)
    groups = strata(batch, batch.games) if batch.complete else {}
    stats["bootstrap"], intervals = bootstrap(groups, draws, seed)
    stats["results"] = {k: sum(g.row["result"] == k for g in games)
                        for k in ("unified", "round_limit", "battle_timeout")}
    stats["rounds"] = dict(unified_p50=median(g.row["round"] for g in games if g.row["winner"] >= 0),
                           observed_p50=median(g.row["round"] for g in games))
    stats["events"] = {k: dict(n=totals[k], rate=rate(totals[k], n), ci95=intervals.get(k))
                       for k in EVENTS}
    stats["first_v"] = dict(absent=n - totals["first_v"],
                            round_p50=median(g.row["five"] for g in games if g.row["first_v"]))
    stats["early"] = dict(through=EARLY, attacks=sum(sum(g.early.values()) for g in games),
                          focused_seat_rounds=sum(sum(g.focused.values()) for g in games))
    stats["opening_counts"] = {s: sum(g.row["first"] == i for g in games) for i, s in enumerate(SEATS)}
    stats["first_five_n"] = [sum(g.row["round"] > i for g in games) for i in range(5)]
    for j, (axis, keys) in enumerate((("race", RACES), ("seat", SEATS), ("order", ORDERS))):
        stats[axis] = {}
        for label in keys:
            key = f"{axis}_{label}"
            entries = [(g, i) for g in games for i in range(4) if labels(g.row, i)[j] == label]
            lands = [rate(sum(g.row["history"][t]["lands"][i] for g, i in entries if g.row["round"] > t),
                          stats["first_five_n"][t]) for t in range(5)]
            stats[axis][label] = dict(wins=totals[key], rate=rate(totals[key], n), ci95=intervals.get(key),
                                      lands=lands, first_v=sum(bool(g.row["first_v"]) and
                                      g.row["first_v"][2] == i for g, i in entries),
                                      attacks_received=sum(g.early[i] for g, i in entries),
                                      focused=sum(g.focused[i] for g, i in entries))
    stats["roads"] = {}
    for road in sorted(stats["observed_boards"]):
        subset = [g for g in games if g.row["variant"] == road]
        events = counts(subset)
        stats["roads"][road] = dict(n=len(subset), unified=events["unified"], loop=events["loop"],
                                    periodic=events["periodic"],
                                    round_limit=sum(g.row["result"] == "round_limit" for g in subset),
                                    race_wins={k: events["race_" + k] for k in RACES},
                                    seat_wins={k: events["seat_" + k] for k in SEATS},
                                    order_wins={k: events["order_" + k] for k in ORDERS})
    stats["exchanges"] = repeated(games, examples)
    return stats


def audit(run, *, partial=False, subset=False, draws=2000, seed=20261225, examples=2, boards=False):
    return report(read_run(run, partial, subset), draws, seed, examples, boards)


def paired(a, b, contrast=False, draws=2000, seed=20261225):
    """Return trial minus control. Contrasts allow a shorter aligned design."""
    mode_a, mode_b = a.meta["mode"], b.meta["mode"]
    require(contrast or mode_a == mode_b, "different topologies require --contrast")
    planned = a.tasks.keys() & b.tasks.keys()
    require(planned and len(planned) == min(len(a.tasks), len(b.tasks))
            and (contrast or len(a.tasks) == len(b.tasks)), "different experimental designs")
    same_board = mode_a == mode_b or (mode_a in LEGACY and mode_b in LEGACY)
    sites_checked = set()
    for key in sorted(planned):
        x, y = a.tasks[key], b.tasks[key]
        for field in ("seed", "limit", "rep", "first", "seats"):
            require(x[field] == y[field], f"{key}: paired {field} mismatch")
        if same_board or (mode_a not in LEGACY and mode_b not in LEGACY):
            require(x["map_seed"] == y["map_seed"], f"{key}: paired map seed mismatch")
        i = key[0]
        if same_board and i in a.boards and i in b.boards:
            left, right = a.boards[i], b.boards[i]
            require(left[:4] == right[:4] and left.attempt == right.attempt,
                    f"block {i}: paired map_id or generation mismatch")
            if mode_a == mode_b and left.site_id and right.site_id:
                require(left.site_id == right.site_id, f"block {i}: paired site_id mismatch")
                sites_checked.add(i)
    keys = sorted(a.games.keys() & b.games.keys())
    pairs = [(a.games[k].row, b.games[k].row) for k in keys]
    complete = a.complete and b.complete
    groups = strata(a, keys, b) if complete else {}
    info, intervals = bootstrap(groups, draws, seed)
    x, y = (counts(batch.games[k] for k in keys) for batch in (a, b))
    n = len(keys)
    both = [(p, q) for p, q in pairs if p["winner"] >= 0 and q["winner"] >= 0]
    metrics = {k: dict(control=rate(x[k], n), trial=rate(y[k], n), delta=rate(y[k] - x[k], n),
                       ci95=intervals.get(k)) for k in METRICS}
    ha, hb = a.meta.get("hashes", {}), b.meta.get("hashes", {})
    changed = sorted(k for k in ha.keys() | hb.keys() if ha.get(k) != hb.get(k))
    return dict(control=a.name, trial=b.name, complete=complete, expected=len(planned), n=n,
                subset=a.subset or b.subset, merged=a.merged and b.merged,
                site_ids_checked=len(sites_checked),
                unpaired_planned=[len(r.tasks) - len(planned) for r in (a, b)], same_board=same_board,
                changed_inputs=changed, bootstrap=info, metrics=metrics,
                gained_unified=sum(x["winner"] < 0 <= y["winner"] for x, y in pairs),
                lost_unified=sum(y["winner"] < 0 <= x["winner"] for x, y in pairs),
                both_unified=len(both), winner_changed=sum(x["winner"] != y["winner"] for x, y in both),
                round_delta_p50_both=median(y["round"] - x["round"] for x, y in both))


def compare(control, trial, *, partial=False, subset=False, contrast=False, draws=2000, seed=20261225):
    return paired(read_run(control, partial, subset), read_run(trial, partial, subset), contrast, draws, seed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control")
    parser.add_argument("trial", nargs="?")
    parser.add_argument("--partial", action="store_true", help="allow unfinished batches without intervals")
    parser.add_argument("--subset", action="store_true", help="allow selected test cases without intervals")
    parser.add_argument("--contrast", action="store_true", help="allow aligned topology or size changes")
    parser.add_argument("--boards", action="store_true", help="include per-block seeds and normalized map IDs")
    parser.add_argument("--examples", type=int, default=2)
    parser.add_argument("--draws", type=int, default=2000)
    parser.add_argument("--seed", type=int, default=20261225, help="bootstrap seed")
    args = parser.parse_args()
    options = dict(partial=args.partial, subset=args.subset, draws=args.draws, seed=args.seed)
    if args.trial:
        data = compare(args.control, args.trial, contrast=args.contrast, **options)
    else:
        data = audit(args.control, examples=args.examples, boards=args.boards, **options)
    print(json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":")))


if __name__ == "__main__":
    main()
