"""Audit and compare two frozen reinforcement_policy.py runs, without running Godot.

One sample comprises two directions of the same fixture under all three policies.
The policy always acts on the left. For a contrast, any timeout excludes the whole
sample from that contrast. Raw counts and card usage include all scheduled games.
The runner's paired_games and wins_gained/lost count directions. Use matched_pairs
in the contrast objects for sample counts and statistical comparisons.
"""
from collections import Counter
from hashlib import sha256
import json
import math
from pathlib import Path
import re
from statistics import mean, median


POLICIES = ("deploy", "reserve", "replace")
MATCHUPS = ("HO", "HE", "HU", "OE", "OU", "EU")
SLOTS = (18, 26, 11, 35, 19, 27)
TIMES = (8, 16)
LIMIT = 300
INITIAL, HAND = 800, 480
COMMON = {"tests/reinforcement_policy.gd", "data/profiles/original.json"}
COMMON.update(f"core/{name}.gd" for name in ("board", "battle", "legion", "catalog", "pool"))
COMMON.update(f"data/{prefix}{name}.json" for prefix in ("", "baseline/")
              for name in ("world", "battle", "kings", "units"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def _integer(value, low, high):
    return type(value) is int and low <= value <= high


def _sha(value):
    return isinstance(value, str) and re.fullmatch("[a-f0-9]{64}", value)


def _object(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs), "Duplicate JSON key")
    return obj


def _read(folder):
    """Verify bytes on disk, rather than accepting a claimed common snapshot."""
    meta = json.loads((folder / "summary.json").read_bytes(), object_pairs_hook=_object)
    name, n, seed = meta["profile"], meta["samples"], meta["seed"]
    require(isinstance(name, str) and name.isidentifier(), "Invalid profile")
    require(type(n) is int and n > 0 and _integer(seed, 0, 2**31 - 1), "Invalid sample count or seed")
    engine = meta["engine_sha256"]
    require(isinstance(engine, dict) and engine and all(k and _sha(v) for k, v in engine.items()),
            "Missing engine identity")
    for filename in engine:
        if filename.endswith("_console.exe"):
            require(filename.removesuffix("_console.exe") + ".exe" in engine, "Missing Godot executable")
    require(_sha(meta["analyzer_sha256"]), "Missing analyzer identity")
    hashes = meta["hashes"]
    require(isinstance(hashes, dict) and set(hashes) == COMMON | {f"data/profiles/{name}.json"},
            "Incomplete or unexpected simulation manifest")
    snapshot = folder / "sim"
    inputs = {p.relative_to(snapshot).as_posix() for p in snapshot.rglob("*")
              if p.is_file() and p.suffix in (".gd", ".json", ".godot")}
    require(inputs == set(hashes) | {"project.godot", "data/active.json"}, "Unexpected simulation files")
    for rel, digest in hashes.items():
        require(sha256((snapshot / rel).read_bytes()).hexdigest() == digest, f"Changed snapshot file {rel}")
    common = {key: hashes[key] for key in COMMON}
    for rel in ("project.godot", "data/active.json"):
        common[rel] = sha256((snapshot / rel).read_bytes()).hexdigest()
    require(json.loads((snapshot / "data/active.json").read_bytes())["profile"] == "original",
            "Unexpected simulator default profile")
    log = (folder / "godot.log").read_text(encoding="utf-8-sig").splitlines()
    require(log and log[0].startswith("Godot Engine v") and
            log.count(f"Completed {n * 6} reinforcement policy battles for {name}") == 1,
            "Missing Godot version or completion")
    require(not any("ERROR:" in line and "root certificate store" not in line for line in log),
            "Godot reported an error")
    raw = (folder / "games.jsonl").read_bytes()
    require(sha256(raw).hexdigest() == meta["games_sha256"], "Changed games.jsonl")
    lines = raw.splitlines()
    require(len(lines) == n * 6, "Expected two directions and three policies per sample")
    data = snapshot / "data"
    if name == "original":
        data = data / "baseline"
    units = {u["id"]: u for u in json.loads((data / "units.json").read_bytes())}
    hz = json.loads((data / "battle.json").read_bytes())["ticks"]
    require(type(hz) is int and hz > 0, "Invalid simulation frequency")
    return meta, common, log[0], lines, units, hz


def _plan(formation, sample, seed, units):
    require(len(formation) == 2, "Expected two formations")
    for army, race in zip(formation, MATCHUPS[(sample + seed) % 6]):
        require(len(army) == len(SLOTS), "Invalid roster size")
        for i, (code, slot, xp) in enumerate(army):
            unit = units[code]
            require(code[0] == race and type(slot) is int and slot == SLOTS[i] and
                    type(xp) is int and xp == (2 if i < 2 else 0), "Changed race, slot or starting XP")
            require(unit["tier"] == (2 if i < 2 else 3) and unit["price"] == (160 if i < 2 else 240),
                    "Changed field or card cost")
            require(type(unit["count"]) is int and unit["count"] > 0, "Invalid initial group size")


def _event(e, i, row, units):
    policy, hz = row["policy"], row["hz"]
    army = row["formations"][row["flip"]]
    old, slot, xp = army[i]
    card, planned, _ = army[i + 4]
    due = 0 if policy == "deploy" else TIMES[i] * hz
    require((e["old_code"], e["old_slot"], e["old_xp"], e["old_start"]) ==
            (old, slot, xp, units[old]["count"]), "Wrong old group")
    require((e["card"], e["planned_slot"], e["price"], e["due"]) ==
            (card, planned, units[card]["price"], due), "Wrong reinforcement, value or schedule")
    require(all(type(e[k]) is int for k in ("old_slot", "old_xp", "old_start", "price", "planned_slot",
                                           "old_id", "due", "tick")) and e["old_id"] > 0, "Invalid event ID or time")
    status = e["status"]
    accepted = status == "accepted"
    swapped = accepted and policy == "replace"
    require(status in ("accepted", "target_changed", "rejected", "ended_early"), "Unknown card status")
    require(e["replaced"] is swapped and e["entered"] is accepted and type(e["fought"]) is bool
            and (not e["fought"] or accepted), "Invalid card use or replacement flag")
    require(type(e["old_end_fought"]) is bool and _integer(e["old_end_live"], 0, e["old_start"]),
            "Invalid old group survivors")
    if status == "ended_early":
        require(e["tick"] == -1 and row["ticks"] <= due and e["old_live"] is None
                and "drop_slot" not in e, "Inconsistent early finish")
    else:
        target = dict(deploy=planned, reserve=48 + planned // 8, replace=slot)[policy]
        expected = e["old_id"] if policy == "replace" else -1
        require(e["tick"] == due < row["ticks"] and e["drop_slot"] == target and e["expected"] == expected,
                "Wrong drop time, target or expected owner")
        require(type(e["owner"]) is int and (e["owner"] != expected) == (status == "target_changed"),
                "Stale card target not accounted for")
        require(_integer(e["old_live"], e["old_end_live"], e["old_start"]) and
                type(e["old_fought"]) is bool and (not e["old_fought"] or e["old_end_fought"]),
                "Invalid old group at drop")
    if accepted:
        require(e["spawn_slot"] == (slot if swapped else planned) and type(e["new_id"]) is int
                and e["new_id"] > e["old_id"] and (not swapped or e["old_live"] > 0),
                "Incorrect spawn slot or dead replacement")
    else:
        require("new_id" not in e and "spawn_slot" not in e, "Unspent card created a group")
    # Only the two tier-II veterans start at 2 XP. Contact and survival suffice
    # for their next rank. The proxy never counts as a credited promotion.
    eligible = e["old_end_live"] > 0 and e["old_end_fought"]
    settled = row["winner"] >= 0
    require(e["old_promoted"] is (eligible and not swapped if settled else None) and
            e["lost_promotion"] is (eligible if settled and swapped else None), "Invalid promotion accounting")


def _game(row, units, hz):
    require(type(row["budget"]) is int and row["budget"] == INITIAL + HAND and
            type(row["hz"]) is int and row["hz"] == hz, "Budget or frequency mismatch")
    winner, ticks = row["winner"], row["ticks"]
    require(_integer(ticks, 1, LIMIT * hz) and type(row["seconds"]) in (int, float) and
            math.isclose(row["seconds"], ticks / hz, abs_tol=1e-6), "Invalid duration")
    left, right = row["left_live"], row["right_live"]
    require(_integer(winner, -1, 2) and type(left) is int and type(right) is int, "Invalid result")
    require((left > 0, right > 0) == (winner in (-1, 0), winner in (-1, 1))
            and (winner != -1 or ticks == LIMIT * hz), "Result disagrees with surviving troops or timeout")
    events = row["events"]
    require(len(events) == 2 and events[0]["old_id"] != events[1]["old_id"], "Missing or duplicate card event")
    for i, e in enumerate(events):
        _event(e, i, row, units)
    ids = [e["old_id"] for e in events] + [e["new_id"] for e in events if e["entered"]]
    require(len(ids) == len(set(ids)), "Reused reinforcement ID")
    armies, flip = row["formations"], row["flip"]
    left_max = sum(units[g[0]]["count"] for g in armies[flip][:4])
    left_max += sum(units[e["card"]]["count"] for e in events if e["entered"])
    right_max = sum(units[g[0]]["count"] for g in armies[1-flip])
    require(sum(e["old_end_live"] for e in events) <= left <= left_max and 0 <= right <= right_max,
            "Impossible group survival")
    require(row["promotions"] is None if winner < 0 else
            type(row["promotions"]) is int and row["promotions"] == sum(e["old_promoted"] for e in events),
            "Invalid promotion total")
    row["consumed"] = sum(e["price"] for e in events if e["status"] == "accepted")
    require(type(row["unused_value"]) is int and row["consumed"] + row["unused_value"] == HAND,
            "Unbalanced hand value")


def _rows(meta, lines, units, hz):
    samples, seed = meta["samples"], meta["seed"]
    rows, plans = {policy: [] for policy in POLICIES}, {}
    for line_no, line in enumerate(lines):
        sample, offset = divmod(line_no, 6)
        flip, policy_id = divmod(offset, 3)
        policy = POLICIES[policy_id]
        row = json.loads(line, object_pairs_hook=_object)
        require(all(type(row[k]) is int for k in ("sample", "flip", "seed")) and
                (row["sample"], row["flip"], row["policy"], row["seed"], row["profile"]) ==
                (sample, flip, policy, seed, meta["profile"]), f"Unexpected game at line {line_no + 1}")
        formation = row["formations"]
        _plan(formation, sample, seed, units)
        require(formation == plans.setdefault(sample, formation), f"Changed formation in sample {sample}")
        _game(row, units, hz)
        rows[policy].append(row)
    # Match the serialization in reinforcement_policy.analyze, including spaces.
    require(len(plans) == samples and sha256(json.dumps(plans).encode()).hexdigest() == meta["formations_sha256"],
            "Formation digest mismatch")
    return rows, plans


def _maybe(function, values):
    values = list(values)
    return function(values) if values else None


def _policies(meta, data):
    """Recompute the existing per-game summary, then add explicit denominators."""
    result = {}
    require(len(meta["results"]) == len(POLICIES), "Incomplete policy summaries")
    for policy, stored in zip(POLICIES, meta["results"]):
        rows = data[policy]
        games = len(rows)
        finished = [r for r in rows if r["winner"] >= 0]
        # These are descriptive counts of individual outcomes in the runner.
        # Independent matched effects are calculated separately by _contrast.
        aligned = [(r, d) for r, d in zip(rows, data["deploy"]) if min(r["winner"], d["winner"]) >= 0]
        actions = [e for r in rows for e in r["events"]]
        statuses = Counter(e["status"] for e in actions)
        swaps = [e for e in actions if e["replaced"]]
        settled = [e for e in swaps if e["lost_promotion"] is not None]
        matched = [d for r, base in aligned for e, d in zip(r["events"], base["events"]) if e["replaced"]]
        wins, losses, draws = (sum(r["winner"] == side for r in finished) for side in range(3))
        stats = dict(
            policy=policy, games=games, wins=wins, losses=losses, draws=draws,
            timeouts=games-len(finished), win_rate=wins/games, score=(wins + 0.5*draws)/games,
            median_seconds=_maybe(median, (r["seconds"] for r in finished)),
            within_60_180=sum(60 <= r["seconds"] <= 180 for r in finished),
            mean_left_live=_maybe(mean, (r["left_live"] for r in finished)),
            mean_right_live=_maybe(mean, (r["right_live"] for r in finished)),
            paired_games=len(aligned),
            wins_gained=sum(r["winner"] == 0 and d["winner"] != 0 for r, d in aligned),
            wins_lost=sum(r["winner"] != 0 and d["winner"] == 0 for r, d in aligned),
            attempts=len(actions)-statuses["ended_early"], drops=statuses["accepted"],
            rejected=statuses["target_changed"]+statuses["rejected"], ended_early=statuses["ended_early"],
            entered=sum(e["entered"] for e in actions), fought=sum(e["fought"] for e in actions),
            mean_card_value=sum(e["price"] for e in actions if e["entered"])/games,
            mean_late_value=sum(e["price"] for e in actions if e["entered"] and e["tick"] > 0)/games,
            replacements=len(swaps), median_old_live=_maybe(median, (e["old_live"] for e in swaps)),
            old_xp_replaced=sum(e["old_xp"] for e in swaps),
            promotions=sum(r["promotions"] for r in finished), settled_swaps=len(settled),
            lost_promotions=sum(e["lost_promotion"] for e in settled), matched_swaps=len(matched),
            promoted_in_deploy=sum(e["old_promoted"] for e in matched))
        for key, value in stats.items():
            require(type(stored[key]) is not bool and stored[key] == value,
                    f"Inconsistent {policy} summary field {key}")
        old_live = sum(e["old_live"] for e in swaps)
        old_start = sum(e["old_start"] for e in swaps)
        stats.update(
            finished=len(finished), complete_pairs=sum(min(a["winner"], b["winner"]) >= 0
                                                       for a, b in zip(rows[::2], rows[1::2])),
            mean_seconds=_maybe(mean, (r["seconds"] for r in finished)),
            mean_promotions=_maybe(mean, (r["promotions"] for r in finished)),
            scheduled=len(actions), target_changed=statuses["target_changed"],
            other_rejections=statuses["rejected"], unused_cards=len(actions)-stats["drops"],
            mean_consumed_value=mean(r["consumed"] for r in rows),
            mean_unused_value=mean(r["unused_value"] for r in rows),
            mean_fielded_value=INITIAL+stats["mean_card_value"],
            old_live_replaced=old_live, old_start_replaced=old_start,
            mean_old_live=old_live/len(swaps) if swaps else None,
            old_live_fraction=old_live/old_start if old_start else None,
            old_end_live=sum(e["old_end_live"] for e in settled),
            old_surviving_groups=sum(e["old_end_live"] > 0 for e in settled),
            lost_promotion_rate=stats["lost_promotions"]/len(settled) if settled else None,
            deploy_promotion_rate=stats["promoted_in_deploy"]/len(matched) if matched else None)
        result[policy] = stats
    return result


def _metrics(row):
    events = row["events"]
    return dict(score={0: 1, 1: 0, 2: .5, -1: None}[row["winner"]], win_rate=int(row["winner"] == 0),
                mean_seconds=row["seconds"], mean_left_live=row["left_live"], mean_right_live=row["right_live"],
                mean_promotions=row["promotions"], mean_consumed_value=row["consumed"],
                mean_unused_value=row["unused_value"], mean_replacements=sum(e["replaced"] for e in events),
                mean_drops=sum(e["entered"] for e in events),
                mean_lost_promotions=sum(bool(e["lost_promotion"]) for e in events))


def _contrast(positive, negative, *extra):
    """Compute (positive - negative) or (positive - negative) + (extra0 - extra1)."""
    series = [positive, negative, *extra]
    excluded, diffs = [], []
    n = len(positive) // 2
    for i in range(n):
        rows = [r for group in series for r in group[2*i:2*i+2]]
        if any(r["winner"] < 0 for r in rows):
            excluded.append(i)
            continue
        # Each coefficient applies to BOTH directions, each with weight 1/2.
        observations = [_metrics(row) for row in rows]
        weights = (.5, .5, -.5, -.5) * (len(series)//2)
        diffs.append({k: math.fsum(weight * obs[k] for weight, obs in zip(weights, observations))
                      for k in observations[0]})
    result = dict(matched_pairs=len(diffs), excluded_pairs=len(excluded), excluded_samples=excluded,
                  improved_pairs=sum(d["score"] > 0 for d in diffs),
                  tied_pairs=sum(d["score"] == 0 for d in diffs),
                  declined_pairs=sum(d["score"] < 0 for d in diffs))
    for key in _metrics(positive[0]):
        result[key+"_delta"] = _maybe(mean, (diff[key] for diff in diffs))
    return result


def _arm(meta, rows):
    return dict(profile=meta["profile"], policies=_policies(meta, rows),
                vs_deploy={p: _contrast(rows[p], rows["deploy"]) for p in POLICIES[1:]})


def collect(original_folder, candidate_folder):
    """Return a JSON-ready matched report. Reject missing proofs and mixed batches.

    Scores and rates are proportions. Positive paired values mean a larger
    candidate metric, including for costs/losses. Consumed value is the face
    value of cards deducted from the hand. The solver has no gold transaction.
    """
    try:
        a, shared_a, version_a, lines_a, units_a, hz = _read(Path(original_folder))
        b, shared_b, version_b, lines_b, units_b, hz_b = _read(Path(candidate_folder))
        require(a["profile"] == "original" and b["profile"].casefold() != "original",
                "Expected original followed by a distinct candidate")
        for key in ("seed", "samples", "engine_sha256", "analyzer_sha256", "formations_sha256"):
            require(a[key] == b[key], f"Mismatched {key}")
        require(version_a == version_b and hz == hz_b, "Different engine version or frequency")
        for key in sorted(shared_a):
            require(shared_a[key] == shared_b[key], f"Different simulator input {key}")
        original, plans = _rows(a, lines_a, units_a, hz)
        candidate, other = _rows(b, lines_b, units_b, hz)
        require(plans == other, "Different formations across profiles")
        used = {unit[0] for plan in plans.values() for army in plan for unit in army}
        require(all(units_a[k]["count"] == units_b[k]["count"] for k in used),
                "Different initial group sizes across profiles")
        audit = dict(engine=version_a, engine_sha256=a["engine_sha256"], analyzer_sha256=a["analyzer_sha256"],
                     formations_sha256=a["formations_sha256"], shared_hashes=shared_a,
                     games_sha256={m["profile"]: m["games_sha256"] for m in (a, b)},
                     profile_sha256={m["profile"]: m["hashes"][f"data/profiles/{m['profile']}.json"]
                                     for m in (a, b)})
        return dict(samples=a["samples"], seed=a["seed"], games_per_policy=2*a["samples"],
                    budget=dict(per_side=INITIAL+HAND, initial=INITIAL, cards=HAND, card_prices=[240, 240],
                                old_xp=[2, 2], due_seconds=list(TIMES), hz=hz, timeout_seconds=LIMIT),
                    audit=audit, original=_arm(a, original), candidate=_arm(b, candidate),
                    paired={p: _contrast(candidate[p], original[p]) for p in POLICIES},
                    paired_vs_deploy={p: _contrast(candidate[p], candidate["deploy"],
                                                    original["deploy"], original[p]) for p in POLICIES[1:]})
    except (OSError, KeyError, TypeError, IndexError, OverflowError) as error:
        raise ValueError(f"Invalid reinforcement batch: {error}") from error
