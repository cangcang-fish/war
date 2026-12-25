"""Collect verified Godot campaign statistics from two frozen release plans.

This module only reads completed releases. Each comparison keeps the paired
case order. For the combined regional4 result one observation is an entire
16-game map + AI block. Maps from both plans share four road strata. "pve"
means the all-AI subset with the production opening seat, not human play.
"""
from collections import Counter, defaultdict
from dataclasses import replace
import random

if __package__:
    from . import continent_audit as ca, regional_audit as ra, validate_release as release
else:
    import continent_audit as ca
    import regional_audit as ra
    import validate_release as release

require, rate, median = ca.require, ca.rate, ca.median
MODES = (*release.rb.MAP_MODES, *release.rb.REGIONAL_MODES)
BOOTSTRAP_SEED = 20261225
CASH = 540


def independent(primary, repeat):
    """Only complete, distinct sets of four-player randomized boards can be pooled."""
    plans = []
    for b in (primary, repeat):
        require(b.complete and b.meta["mode"] == "regional4" and b.tasks.keys() == b.games.keys()
                and len(b.boards) == b.meta["rounds"]
                and len(b.tasks) == 16 * len(b.boards), "Incomplete regional4 batch")
        require(set(b.boards) == set(range(len(b.boards))), "Invalid map indices")
        # Each release begins at rep=0. Check its schedule before offsetting indices.
        plans.append(ra.rotation_plans(4, len(b.boards), b.tasks))
    require(plans[0] & plans[1], "Incomplete or mixed regional4 rotation plans")
    for field in ("profile", "cap", "hashes"):
        require(primary.meta.get(field) == repeat.meta.get(field), f"Different regional4 {field}")
    require(primary.meta["seed"] != repeat.meta["seed"], "Reused plan seed")
    for field in ("map_seed", "seed"):
        a, b = ({c[field] for c in arm.tasks.values()} for arm in (primary, repeat))
        require(a.isdisjoint(b), f"Reused regional4 {field}")
    seeds = [{arm.meta["seed"]} | {c[k] for c in arm.tasks.values() for k in ("map_seed", "seed")}
             for arm in (primary, repeat)]
    require(seeds[0].isdisjoint(seeds[1]), "Reused seed across plan, map or AI streams")
    maps = {board.map_id for board in primary.boards.values()}
    require(maps.isdisjoint(board.map_id for board in repeat.boards.values()), "Reused regional4 map_id")


def combine(primary, repeat):
    """Namespace the two sets of keys without duplicating or altering raw traces."""
    independent(primary, repeat)
    games, tasks, boards = {}, {}, {}
    for label, b in (("primary", primary), ("repeat", repeat)):
        offset = len(boards)
        boards.update({offset + i: board for i, board in b.boards.items()})
        for k, g in b.games.items():
            i, seats, first = k
            index = i + offset, seats, first
            identity = dict(key=f"{label}/{b.tasks[k]['key']}", rep=i + offset)
            tasks[index] = {**b.tasks[k], **identity}
            games[index] = replace(g, row={**g.row, **identity})
    meta = dict(mode="regional4", rounds=len(boards), cases=len(games), seed=None,
                seeds=[primary.meta["seed"], repeat.meta["seed"]],
                profile=primary.meta["profile"], cap=primary.meta["cap"], hashes=primary.meta.get("hashes", {}))
    return ra.Batch(f"{primary.name}+{repeat.name}", meta, tasks, games, boards, True,
                    primary.snapshot_verified and repeat.snapshot_verified)


def pressure(games, players):
    """Count attacks, not just conquests. A focus is one multi-attacker defender-round."""
    rows = [g.row for g in games]
    first = [q["dead"][0][0] for q in rows if q["dead"]]
    result = dict(through=ca.EARLY, first_elimination=dict(n=len(first), absent=len(rows) - len(first),
                                                          round_p50=median(first)), most_attacked={})
    for j, (axis, values) in enumerate(ra.axes(players).items()):
        group = {}
        for value in values:
            entries = [(g, i) for g in games for i in range(players)
                       if (g.row["seats"][i], ra.SEATS[players][i],
                           str(1 + (i - g.row["first"]) % players))[j] == value]
            observed = [g.row["history"][ca.EARLY - 1]["lands"][i] for g, i in entries if g.row["round"] >= ca.EARLY]
            group[value] = dict(n=len(entries), received=sum(g.early[i] for g, i in entries),
                                focused=sum(g.focused[i] for g, i in entries),
                                first_out=sum(bool(g.row["dead"]) and g.row["dead"][0][1] == i for g, i in entries),
                                out_by20=sum(any(s == i and r <= ca.EARLY for r, s in g.row["dead"]) for g, i in entries),
                                lands20_n=len(observed), lands20_mean=rate(sum(observed), len(observed)))
        highest = max(v["received"] for v in group.values())
        result["by_" + axis] = group
        result["most_attacked"][axis] = [k for k, v in group.items() if highest and v["received"] == highest]
    return result


def remote(games):
    """Post-battle screen only. No aid deployed is observable; an empty hand is not.

    An enemy-owned city without the king must have room *before* relief.
    cash_no_aid counts eligible defenses with at least 540 gold and no card
    deployed. lost counts those among them that lost the city. These are event
    counts; games is the number of campaigns with one or more flagged defenses.
    """
    out = {k: Counter() for k in ("all", "unified", "round_limit", "round_limit_last25")}
    for g in games:
        q = g.row
        labels = ["all"]
        if q["result"] == "unified":
            labels.append("unified")
        elif q["result"] == "round_limit":
            labels.append("round_limit")
        seen = set()
        for t in q["trace"]:
            if t[2] < 0 or t[12] or t[11] - t[13] >= 18:
                continue
            late = q["result"] == "round_limit" and t[0] > q["round"] - 25
            for segment in (labels + ["round_limit_last25"] if late else labels):
                z = out[segment]
                z["eligible"] += 1
                if not t[13] and t[16] >= CASH:
                    seen.add(segment)
                    z["cash_no_aid"] += 1
                    z["lost"] += t[4] == 0
                    # A death in this round may have occurred before or after
                    # the attack. Report only the conservative lower bound.
                    z["three_plus_min"] += q.get("players", 4) - sum(r <= t[0] for r, s in q["dead"]) >= 3
        for segment in seen:
            out[segment]["games"] += 1
    result = {"gold_threshold": CASH}
    for label, z in out.items():
        result[label] = {k: z[k] for k in ("eligible", "cash_no_aid", "lost", "games", "three_plus_min")}
        result[label].update(rate=rate(z["cash_no_aid"], z["eligible"]),
                             loss_rate=rate(z["lost"], z["cash_no_aid"]))
    return result


def opening(rows, players):
    results = Counter(q["result"] for q in rows)
    data = dict(first=0, n=len(rows), results={k: results[k] for k in ra.RESULTS},
                unified_rate=rate(results["unified"], len(rows)), race={}, seat={})
    for axis, values in (("race", ca.RACES), ("seat", ra.SEATS[players])):
        for k in values:
            occurrences = [(q, i) for q in rows for i in range(players)
                           if (q["seats"][i] if axis == "race" else ra.SEATS[players][i]) == k]
            wins = sum(q["winner"] == i for q, i in occurrences)
            data[axis][k] = dict(n=len(occurrences), wins=wins, rate=rate(wins, len(occurrences)))
    return data


def opening_intervals(groups, n, draws):
    """One slot per map. All seat-zero race rotations travel together in each draw."""
    if not draws or not groups or min(map(len, groups.values())) < 2:
        return None, None, None
    rng = random.Random(BOOTSTRAP_SEED)
    distributions = ([], [], [])
    for _ in range(draws):
        sample = [rng.choice(group) for group in groups.values() for _ in group]
        x, y = map(sum, zip(*sample))
        for dist, num in zip(distributions, (x, y, y - x)):
            dist.append(num / n)
    for dist in distributions:
        dist.sort()
    return tuple([d[int((draws - 1) * p + .5)] for p in (.025, .975)] for d in distributions)


def opening_pair(a, b, draws):
    players = a.players if isinstance(a, ra.Batch) else 4
    keys = sorted(k for k in a.games if k[2] == 0)
    pairs = [(a.games[k].row, b.games[k].row) for k in keys]
    original, candidate = (opening([pair[i] for pair in pairs], players) for i in range(2))
    by_map = defaultdict(list)
    for k, (x, y) in zip(keys, pairs):
        by_map[k[0]].append((int(x["winner"] >= 0), int(y["winner"] >= 0)))
    groups = defaultdict(list)
    for rep, entries in by_map.items():
        require(len(entries) == len(ra.layouts(players)), "Incomplete opening subgroup")
        groups[a.boards[rep].variant].append(tuple(map(sum, zip(*entries))))
    original["ci95"], candidate["ci95"], delta_ci = opening_intervals(groups, len(keys), draws)
    both = [(x, y) for x, y in pairs if x["winner"] >= 0 and y["winner"] >= 0]
    contrast = dict(first=0, n=len(keys), control=original["unified_rate"], trial=candidate["unified_rate"],
                    delta=rate(candidate["results"]["unified"] - original["results"]["unified"], len(keys)),
                    ci95=delta_ci, gained_unified=sum(x["winner"] < 0 <= y["winner"] for x, y in pairs),
                    lost_unified=sum(y["winner"] < 0 <= x["winner"] for x, y in pairs),
                    both_unified=len(both), winner_changed=sum(x["winner"] != y["winner"] for x, y in both))
    return original, candidate, contrast


def legacy_economy(games):
    """Use the same ledger columns for the old-map controls and v2."""
    rows = [g.row for g in games]
    data = {k: sum(sum(q.get(k, [])) for q in rows) for k in ("income", "supply", "site_fees")}
    for i, label in enumerate(("gold", "recruit", "upgrade", "stationed", "defenses", "holds")):
        data[label] = sum(e[i] for q in rows for e in q["economy"])
    purchases = Counter()
    for q in rows:
        purchases.update(q.get("purchases", {}))
    data["purchases"] = sum(purchases.values())
    data["habitat_cards"] = sum(n for k, n in purchases.items() if k.startswith("N") and k != "N11")
    return data


def summarize(a, b, draws):
    require(a.complete and b.complete, "Only complete campaign arms may enter the release report")
    require(type(draws) is int and draws >= 0, "Invalid bootstrap count")
    tool = ra if isinstance(a, ra.Batch) else ca
    players = a.players if tool is ra else 4
    paired = tool.paired(a, b, draws=draws, seed=BOOTSTRAP_SEED)
    original, candidate, paired["pve"] = opening_pair(a, b, draws)
    results = {"paired": paired}
    for key, batch, pve in (("original", a, original), ("candidate", b, candidate)):
        stats = tool.report(batch, draws=draws, seed=BOOTSTRAP_SEED)
        games = list(batch.games.values())
        if "seeds" in batch.meta:
            stats["seeds"] = list(batch.meta["seeds"])
        if tool is ca:
            stats["economy"] = legacy_economy(games)
        stats.update(pve=pve, pressure=pressure(games, players), remote=remote(games))
        results[key] = stats
    return results


def check_totals(first, repeat, combined):
    """The pool must be a disjoint sum, never an average of rounded reports."""
    for arm in ("original", "candidate"):
        x, y, z = (d[arm] for d in (first, repeat, combined))
        require(z["n"] == x["n"] + y["n"], "Wrong combined sample size")
        for field in ("results", "economy"):
            for k, v in z[field].items():
                require(v == x[field][k] + y[field][k], f"Wrong combined {arm} {field}.{k}")
        for axis in ("race", "seat", "order"):
            for key, cell in z[axis].items():
                for field in ("n", "wins"):
                    require(cell[field] == x[axis][key][field] + y[axis][key][field],
                            f"Wrong combined {axis}.{key}.{field}")
        for key, event in z["events"].items():
            require(event["n"] == x["events"][key]["n"] + y["events"][key]["n"],
                    f"Wrong combined event {key}")
        for key, count in z["pve"]["results"].items():
            require(count == x["pve"]["results"][key] + y["pve"]["results"][key],
                    f"Wrong combined PVE {key}")
        for group in ("all", "unified", "round_limit", "round_limit_last25"):
            for key in ("eligible", "cash_no_aid", "lost", "games", "three_plus_min"):
                require(z["remote"][group][key] == x["remote"][group][key] + y["remote"][group][key],
                        f"Wrong combined remote {group}.{key}")
    for k in ("n", "gained_unified", "lost_unified", "both_unified", "winner_changed"):
        require(combined["paired"][k] == first["paired"][k] + repeat["paired"][k],
                f"Wrong combined paired {k}")
        require(combined["paired"]["pve"][k] == first["paired"]["pve"][k] + repeat["paired"]["pve"][k],
                f"Wrong combined paired PVE {k}")


def collect(primary_prefix, repeat_prefix, profile="v1", draws=4000):
    """Return the seven primary campaigns, regional4_repeat and regional4_combined.

    The combined arms report seed=None and both original seeds in seeds.
    The first==0 subgroup includes every active layout, not just one rotation.
    Bootstrap intervals are omitted when draws=0.
    """
    require(type(draws) is int and draws >= 0, "Invalid bootstrap count")
    require(primary_prefix.casefold() != repeat_prefix.casefold(), "Use distinct release prefixes")
    repeat_plan = release.rb.load(release.rb.ROOT / "tools" / "validation_repeat.json")
    plans = ((primary_prefix, release.SPEC), (repeat_prefix, repeat_plan))
    master, replica = [release.verify_lock(release.source_dir(prefix), plan, profile) for prefix, plan in plans]
    for key in ("hashes", "engine_hashes", "executable", "generator_sha256"):
        require(master[key] == replica[key], f"Different frozen {key} in primary and repeat")
    result = {}
    for mode in MODES:
        pair = release.arms(primary_prefix, mode, profile, release.SPEC)
        result[mode] = summarize(*pair, draws)
        if mode == "regional4":
            large = pair
    repeat = release.arms(repeat_prefix, "regional4", profile, repeat_plan)
    result["regional4_repeat"] = summarize(*repeat, draws)
    combined = [combine(a, b) for a, b in zip(large, repeat, strict=True)]
    result["regional4_combined"] = summarize(*combined, draws)
    check_totals(result["regional4"], result["regional4_repeat"], result["regional4_combined"])
    return result
