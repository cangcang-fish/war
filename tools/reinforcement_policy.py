"""Run a single low-priority §25 matched trial and summarize the Board events."""
import argparse
import csv
from datetime import datetime
from hashlib import sha256
import json
import os
from pathlib import Path
from statistics import mean, median
import subprocess

if __package__:
    from .validate_release import binaries, sha
else:
    from validate_release import binaries, sha

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
ENGINE = ROOT / ".work/godot441/Godot_v4.4.1-stable_win64_console.exe"
POLICIES = ("deploy", "reserve", "replace")


def snapshot(source, dest, profile):
    # Copy only the solver and its inputs. A source bench/<name>/sim stays untouched.
    files = [f"core/{n}.gd" for n in ("board", "battle", "pool", "catalog", "legion")]
    files += [f"data/{p}{n}.json" for p in ("", "baseline/") for n in ("units", "kings", "world", "battle")]
    files += ["data/profiles/original.json", f"data/profiles/{profile}.json"]
    hashes = {}
    for rel in sorted(set(files + ["tests/reinforcement_policy.gd"])):
        data = ((GAME if rel.startswith("tests/") else source) / rel).read_bytes()
        (dest / rel).parent.mkdir(parents=True, exist_ok=True)
        (dest / rel).write_bytes(data)
        hashes[rel] = sha256(data).hexdigest()
    (dest / "data/active.json").write_text('{"profile":"original"}')
    (dest / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Policy"\n'
                                         '[threading]\nworker_pool/max_threads=1\n')
    return hashes


def summary(games, events, policy):
    rows = [r for r in games if r["policy"] == policy]
    actions = [e for e in events if e["policy"] == policy]
    finished = [r for r in rows if r["winner"] >= 0]
    paired = [r for r in finished if r["deploy_winner"] >= 0]
    swaps = [e for e in actions if e["replaced"]]
    settled = [e for e in swaps if e["lost_promotion"] is not None]
    matched = [e for e in settled if e["deploy_promoted"] is not None]
    wins, losses, draws = [sum(r["winner"] == side for r in rows) for side in range(3)]
    return dict(policy=policy, games=len(rows), wins=wins, losses=losses, draws=draws,
                timeouts=len(rows)-len(finished), win_rate=wins/len(rows), score=(wins+0.5*draws)/len(rows),
                median_seconds=median(r["seconds"] for r in finished) if finished else None,
                within_60_180=sum(60 <= r["seconds"] <= 180 for r in finished),
                mean_left_live=mean(r["left_live"] for r in finished) if finished else None,
                mean_right_live=mean(r["right_live"] for r in finished) if finished else None,
                paired_games=len(paired), wins_gained=sum(r["winner"] == 0 != r["deploy_winner"] for r in paired),
                wins_lost=sum(r["winner"] != 0 == r["deploy_winner"] for r in paired),
                attempts=sum(e["tick"] >= 0 for e in actions), drops=sum(e["status"] == "accepted" for e in actions),
                rejected=sum(e["status"] in ("target_changed", "rejected") for e in actions),
                ended_early=sum(e["tick"] < 0 for e in actions), entered=sum(e["entered"] for e in actions),
                fought=sum(e["fought"] for e in actions), mean_card_value=mean(r["card_value"] for r in rows),
                mean_late_value=mean(r["late_value"] for r in rows), replacements=len(swaps),
                median_old_live=median(e["old_live"] for e in swaps) if swaps else None,
                old_xp_replaced=sum(e["old_xp"] for e in swaps),
                promotions=sum(r["promotions"] for r in finished), settled_swaps=len(settled),
                lost_promotions=sum(e["lost_promotion"] for e in settled), matched_swaps=len(matched),
                promoted_in_deploy=sum(e["deploy_promoted"] for e in matched))


def analyze(path, args):
    games, events, plans = [], [], {}
    with (path / "games.jsonl").open(encoding="utf-8") as stream:
        for sample in range(args.samples):
            for flip in (0, 1):
                for policy in POLICIES:
                    row = json.loads(next(stream))
                    if (row["sample"], row["flip"], row["policy"], row["seed"], row["profile"]) != (
                            sample, flip, policy, args.seed, args.profile):
                        raise ValueError("Incomplete matched block")
                    plan = row.pop("formations")
                    actions = row.pop("events")
                    if len(actions) != 2 or plans.setdefault(sample, plan) != plan or row["budget"] != 1280:
                        raise ValueError("Changed formation or budget")
                    if policy == "deploy":
                        deploy, baseline = row["winner"], actions
                    for i, e in enumerate(actions):
                        if [e["old_code"], e["old_slot"], e["old_xp"]] != plan[flip][i] or e["card"] != plan[flip][i+4][0]:
                            raise ValueError("Different target or card")
                        events.append(dict(sample=sample, flip=flip, policy=policy, order=i+1,
                                           deploy_promoted=baseline[i]["old_promoted"], **e))
                    row.update(deploy_winner=deploy, left=plan[flip][0][0][0], right=plan[1-flip][0][0][0],
                               drops=sum(e["status"] == "accepted" for e in actions),
                               replacements=sum(e["replaced"] for e in actions),
                               card_value=sum(e["price"] for e in actions if e["entered"]),
                               late_value=sum(e["price"] for e in actions if e["entered"] and e["tick"] > 0))
                    if row["card_value"] + row["unused_value"] != 480:
                        raise ValueError("Card accounting mismatch")
                    games.append(row)
        if stream.readline():
            raise ValueError("Unexpected extra rows")
    stats = [summary(games, events, policy) for policy in POLICIES]
    for filename, rows in [("games", games), ("events", events), ("summary", stats)]:
        with (path / (filename + ".csv")).open("w", encoding="utf-8", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=list(dict.fromkeys(k for row in rows for k in row)))
            writer.writeheader()
            writer.writerows(rows)
    return dict(formations_sha256=sha256(json.dumps(plans).encode()).hexdigest(), results=stats)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", default="original")
    parser.add_argument("--samples", type=int, default=20, help="Each sample plays 2 orientations x 3 policies")
    parser.add_argument("--seed", type=int, default=20261225)
    parser.add_argument("--source", type=Path, default=GAME, help="game/ or a frozen bench/<name>/sim")
    parser.add_argument("--godot", type=Path, default=ENGINE)
    args = parser.parse_args()
    if not args.profile.isidentifier() or args.samples < 1 or not 0 <= args.seed <= 2147483647:
        parser.error("Invalid profile, samples or seed")
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    path = GAME / ".logs/reinforcement_policy" / f"{args.profile}_{args.seed}_{stamp}"
    path.mkdir(parents=True)
    print(path, flush=True)
    hashes = snapshot(args.source.resolve(), path / "sim", args.profile)
    engine_hashes = {f.name: sha(f) for f in binaries(args.godot)}
    analyzer_hash = sha(Path(__file__))
    flags = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS if os.name == "nt" else 0
    cmd = [args.godot.resolve(), "--headless", "--log-file", path / "godot.log", "--quit-after", "120",
           "--script", "res://tests/reinforcement_policy.gd", "--", args.profile, str(args.samples),
           str(args.seed), path / "games.jsonl"]
    run = subprocess.run(cmd, cwd=path / "sim", creationflags=flags, env={**os.environ, "APPDATA": str(path)},
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    log = (path / "godot.log").read_text(encoding="utf-8", errors="replace")
    errors = [line for line in log.splitlines() if "ERROR:" in line and "root certificate store" not in line]
    if run.returncode or errors or f"Completed {args.samples * 6} reinforcement policy battles" not in log:
        raise RuntimeError(log + run.stderr)
    if engine_hashes != {f.name: sha(f) for f in binaries(args.godot)} or analyzer_hash != sha(Path(__file__)):
        raise ValueError("The engine or analyzer changed during simulation")
    if any(sha(path / "sim" / name) != expected for name, expected in hashes.items()):
        raise ValueError("The reinforcement simulation changed during the run")
    report = dict(profile=args.profile, samples=args.samples, seed=args.seed, source=str(args.source.resolve()),
                  engine_sha256=engine_hashes, games_sha256=sha(path / "games.jsonl"), analyzer_sha256=analyzer_hash,
                  hashes=hashes, **analyze(path, args))
    (path / "summary.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    for row in report["results"]:
        print(json.dumps(row))


if __name__ == "__main__":
    main()
