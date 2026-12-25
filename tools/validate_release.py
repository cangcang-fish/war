"""Freeze and compare two stage-eight Godot profiles.

    python tools/validate_release.py verify --profile guard_i --freeze-only
    python tools/validate_release.py verify --profile guard_i --modes mixed regional4 --jobs 4

The freeze contains the selected simulator, actual engine, generator source and
all case files, even when only one arm or mode is executed at a time. Each run
is bound to the same release before a worker can write its first result.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tempfile

if __package__:
    from . import continent_audit as continent, regional_audit as regional, run_balance as rb
else:
    import continent_audit as continent
    import regional_audit as regional
    import run_balance as rb

SPEC = rb.load(rb.ROOT / "tools/validation.json")
BATTLES = ("duel", "swap", "mixed", "kings", "promotion", "budget", "neutral")
MODES = (*BATTLES, *rb.MAP_MODES, *rb.REGIONAL_MODES)
GENERATOR = Path(rb.__file__).resolve()
GENERATOR_SHA = rb.digest(GENERATOR.read_bytes())
EXTRA = ("data/active.json", "project.godot")
require = continent.require


def run_name(prefix, mode, profile):
    return f"{prefix}_{mode}_{profile}"


def source_dir(prefix):
    require(isinstance(prefix, str) and prefix.replace("-", "").replace("_", "").isalnum(),
            "Invalid release name")
    return rb.RUNS / (prefix + "_source")


def validate_plan(spec, candidate):
    require(isinstance(candidate, str) and candidate.isidentifier() and candidate.casefold() != "original",
            "Specify a candidate distinct from original")
    require(isinstance(spec, dict) and spec, "Empty plan")
    for mode, p in spec.items():
        require(mode in MODES and isinstance(p, dict) and {"seed", "rounds"} <= p.keys()
                <= {"seed", "rounds", "cap"} and all(type(v) is int for v in p.values())
                and p["rounds"] > 0 and 1 <= p.get("cap", 100) <= 1000, f"Invalid plan for {mode}")


def cap(mode, p):
    return p.get("cap", 150 if mode in BATTLES else 100)


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as data:
        for block in iter(lambda: data.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def binaries(engine):
    if engine is None:
        options = sorted((rb.ROOT / ".work/godot441").glob("*console.exe"))
        require(len(options) == 1, "Select a Godot executable with --godot")
        engine = options[0]
    entry = Path(engine).resolve()
    files = [entry]
    # The Windows console binary is only a launcher for its sibling.
    if entry.name.lower().endswith("_console.exe"):
        files.append(entry.with_name(entry.stem[:-8] + ".exe"))
    require(all(path.is_file() for path in files), f"Missing Godot executable for {entry}")
    return files


def verify_files(folder, hashes):
    for name, expected in hashes.items():
        path = (folder / name).resolve()
        require(path.is_relative_to(folder.resolve()) and path.is_file() and sha(path) == expected,
                f"Frozen file changed: {name}")


def verify_simulator(project, hashes):
    # snapshot() discovers scripts recursively. Reject a newly added script
    # before it could enter one arm despite not being in the source manifest.
    assets = {file.relative_to(project).as_posix() for subdir in ("core", "data", "tests")
              for file in (project / subdir).rglob("*") if file.suffix in (".gd", ".json")}
    require(assets | {"project.godot"} == hashes.keys(), "Simulator file set changed")
    verify_files(project, hashes)


def snapshot(root, candidate, source):
    project, hashes = rb.snapshot(root, candidate, source)
    for name in EXTRA:
        hashes[name] = sha(project / name)
    return project, hashes


def training_freeze(root, candidate, spec, source):
    """Keep the existing single-arm training_series.py alias plans resumable."""
    require(candidate.isidentifier(), "Invalid training profile")
    manifest = root / "plan.json"
    if not manifest.exists():
        _, hashes = snapshot(root, candidate, source)
        with manifest.open("x", encoding="utf-8") as f:
            f.write(rb.encode(dict(plan=spec, candidate=candidate, hashes=hashes)))
    lock = rb.load(manifest)
    require(lock["plan"] == spec and lock["candidate"] == candidate, "Training plan already pinned")
    verify_files(root / "sim", lock["hashes"])
    return root / "sim"


def lock_inputs(folder, project, spec):
    folder.mkdir()
    index = {}
    for mode, p in spec.items():
        cases = rb.case_list(mode, p["seed"], p["rounds"], cap(mode, p), project)
        payload = "".join(rb.encode(c) + "\n" for c in cases).encode()
        (folder / f"{mode}.jsonl").write_bytes(payload)
        index[mode] = dict(cases=len(cases), inputs_sha256=rb.digest(payload))
    return index


def frozen_cases(root, lock, mode):
    path = root / "cases" / f"{mode}.jsonl"
    payload = path.read_bytes()
    info = lock["inputs"][mode]
    require(rb.digest(payload) == info["inputs_sha256"], f"Frozen cases changed: {mode}")
    cases = [json.loads(line) for line in payload.splitlines()]
    require(len(cases) == info["cases"] > 0 and all(c["key"] == f"{mode}-{i:06d}" for i, c in enumerate(cases)),
            f"Invalid case count or key: {mode}")
    p = lock["plan"][mode]
    if mode not in BATTLES:
        meta = dict(mode=mode, seed=p["seed"], rounds=p["rounds"], cap=cap(mode, p),
                    profile=lock["candidate"], cases=len(cases))
        (regional if mode in rb.REGIONAL_MODES else continent).plan(meta, cases)
    return cases


def verify_lock(root, plan, candidate=None, engine=None):
    lock = rb.load(root / "plan.json")
    require(lock.get("version") == 2 and lock["plan"] == plan and lock["inputs"].keys() == plan.keys()
            and (candidate is None or lock["candidate"] == candidate), "Release plan already pinned or incompatible")
    validate_plan(plan, lock["candidate"])
    verify_simulator(root / "sim", lock["hashes"])
    verify_files(root, {"run_balance.py": lock["generator_sha256"]})
    verify_files(root / "engine", lock["engine_hashes"])
    entry = root / "engine" / lock["executable"]
    require(entry.parent == root / "engine" and {p.name for p in binaries(entry)} == lock["engine_hashes"].keys(),
            "Invalid frozen engine")
    if engine is not None:
        files = binaries(engine)
        require(files[0].name == lock["executable"] and {p.name: sha(p) for p in files} == lock["engine_hashes"],
                "Different Godot binary")
    return lock


def freeze(prefix, candidate, spec=SPEC, source=None, engine=None):
    """Pin every input before either profile runs. Reuse the frozen cases on resume."""
    root = source_dir(prefix)
    source = Path(source) if source is not None else None
    if spec and all(isinstance(p, dict) and p.get("mode") in BATTLES for p in spec.values()):
        return training_freeze(root, candidate, spec, source)
    validate_plan(spec, candidate)
    if not root.exists():
        require(((source or rb.GAME) / f"data/profiles/{candidate}.json").is_file(),
                f"Missing candidate profile {candidate}")
        files = binaries(engine)
        root.parent.mkdir(parents=True, exist_ok=True)
        # Keep incomplete preparations outside the final release directory.
        with tempfile.TemporaryDirectory(dir=root.parent, prefix=".prepare-") as temp:
            work = Path(temp) / "release"
            work.mkdir()
            project, hashes = snapshot(work, candidate, source)
            (work / "engine").mkdir()
            for f in files:
                shutil.copy2(f, work / "engine" / f.name)
            shutil.copy2(GENERATOR, work / "run_balance.py")
            inputs = lock_inputs(work / "cases", project, spec)
            lock = dict(version=2, plan=spec, candidate=candidate, hashes=hashes, inputs=inputs,
                        generator_sha256=GENERATOR_SHA, python=sys.version,
                        executable=files[0].name, engine_hashes={f.name: sha(f) for f in files})
            (work / "plan.json").write_bytes(rb.encode(lock).encode())
            verify_lock(work, spec, candidate)
            for mode in spec:
                frozen_cases(work, lock, mode)
            work.rename(root)
    else:
        lock = verify_lock(root, spec, candidate, engine)
        for mode in spec:
            frozen_cases(root, lock, mode)
    return root / "sim"


def binding(root, mode, profile):
    return dict(source_sha256=sha(root / "plan.json"), mode=mode, profile=profile)


def expected_meta(lock, mode, profile):
    p = lock["plan"][mode]
    candidate = lock["candidate"]
    require(profile in ("original", candidate), "Arm does not belong to frozen release")
    hashes = {k: v for k, v in lock["hashes"].items()
              if k not in EXTRA and not (profile == "original" and k == f"data/profiles/{candidate}.json")}
    return dict(mode=mode, seed=p["seed"], profile=profile, rounds=p["rounds"], cap=cap(mode, p),
                hashes=hashes, **lock["inputs"][mode])


def check_battles(rows):
    """Each result has two ordered mirrored battles, including timed-out fights."""
    for q in rows:
        msg = f"Invalid battle result {q['key']}"
        require(isinstance(q.get("b"), list) and len(q["b"]) == 2, msg)
        for b in q["b"]:
            require(isinstance(b, list) and len(b) == 6 and all(type(x) is int for x in b), msg)
            winner, ticks, left, right, value_l, value_r = b
            require(winner in (-1, 0, 1, 2) and 0 < ticks <= 6000 and min(b[2:]) >= 0
                    and max(value_l, value_r) <= 10000 and (winner != -1 or ticks == 6000)
                    and (left > 0) == (winner in (-1, 0)) and (right > 0) == (winner in (-1, 1))
                    and (left or not value_l) and (right or not value_r), msg)


def worker_rows(folder, planned):
    """Associate each raw output with the actual worker input at the same line.

    A crashed worker may leave a prefix. Only completed newline-terminated
    rows may contribute; a resumed worker must provide the missing keys.
    """
    inputs = {c["key"]: rb.encode(c) for c in planned}
    raw = {}
    for out in sorted(folder.glob("batch*.out")):
        src = out.with_suffix(".in")
        require(src.is_file(), f"Missing worker input {src.name}")
        tasks = list(continent.records(src))
        require(len({c["key"] for c in tasks}) == len(tasks), f"Duplicate input in {src.name}")
        for c in tasks:
            require(inputs.get(c.get("key")) == rb.encode(c), f"Changed worker input {src.name}")
        for i, row in enumerate(continent.records(out, live=True)):
            key = row.get("key")
            require(i < len(tasks) and key == tasks[i]["key"] and key not in raw
                    and row.keys() & tasks[i].keys() == {"key"}, f"Unmatched or duplicate worker row {key}")
            raw[key] = row
    return raw


def inspect_arm(root, lock, folder, mode, profile, cases, partial=False):
    require(rb.load(folder / "release.json") == binding(root, mode, profile), "Different release binding")
    meta = expected_meta(lock, mode, profile)
    require(rb.encode(rb.load(folder / "manifest.json")) == rb.encode(meta), "Wrong manifest or simulator")
    verify_simulator(folder / "sim", {**meta["hashes"], **{k: lock["hashes"][k] for k in EXTRA}})
    actual = (folder / "cases.jsonl").read_text(encoding="utf-8")
    require(rb.digest(actual.encode()) == meta["inputs_sha256"], "Changed case file")
    raw = worker_rows(folder, cases)
    if partial:
        return
    final = folder / "results.jsonl"
    require(final.is_file() and len(raw) == len(cases), "Missing worker results")
    rows = list(continent.records(final))
    require(len(rows) == len(cases), "Missing or extra merged rows")
    for c, row in zip(cases, rows):
        require(rb.encode(row) == rb.encode({**c, **raw[c["key"]]}), f"Changed merged row {c['key']}")
    if mode in BATTLES:
        check_battles(rows)
        return rows
    tool = regional if mode in rb.REGIONAL_MODES else continent
    batch = tool.assemble(folder.name, meta, tool.plan(meta, cases), rows, True)
    if tool is regional:
        batch.snapshot_verified = True
    return batch


def execute(prefix, mode, profile, jobs, engine=None, spec=SPEC, source=None):
    root = source_dir(prefix)
    lock = verify_lock(root, spec, engine=engine)
    require(mode in spec and type(jobs) is int and 1 <= jobs <= 12, "Invalid mode or worker count")
    require(source is None or Path(source).resolve() == (root / "sim").resolve(), "Use the frozen source")
    meta = expected_meta(lock, mode, profile)
    cases = frozen_cases(root, lock, mode)
    name = run_name(prefix, mode, profile)
    folder = rb.RUNS / name
    marker = folder / "release.json"
    if not marker.exists():
        require(not folder.exists() or not any(folder.iterdir()), f"Refusing unbound prior run {name}")
        folder.mkdir(exist_ok=True)
        with marker.open("x", encoding="utf-8") as f:
            f.write(rb.encode(binding(root, mode, profile)))
    require(rb.load(marker) == binding(root, mode, profile), "Different release binding")
    if not (folder / "results.jsonl").exists():
        if (folder / "manifest.json").exists():
            inspect_arm(root, lock, folder, mode, profile, cases, partial=True)
        else:
            require(not any(folder.glob("batch*.out")), "Unbound worker results")
        args = argparse.Namespace(name=name, mode=mode, profile=profile, jobs=jobs,
                                  rounds=meta["rounds"], cap=meta["cap"], seed=meta["seed"],
                                  godot=str(root / "engine" / lock["executable"]))
        rb.run(args, case_override=cases, source=root / "sim")
        verify_lock(root, spec, lock["candidate"])
    inspect_arm(root, lock, folder, mode, profile, cases)
    print("Checked", name, len(cases), flush=True)
    return name


def arms(prefix, mode, candidate, plan):
    """One checked join for both raw rows and release summaries."""
    root = source_dir(prefix)
    lock = verify_lock(root, plan, candidate)
    require(mode in plan, f"Unknown release mode {mode}")
    cases = frozen_cases(root, lock, mode)
    return [inspect_arm(root, lock, rb.RUNS / run_name(prefix, mode, profile), mode, profile, cases)
            for profile in ("original", candidate)]


def paired(prefix, mode, profile, require_same_core=True, plan=SPEC):
    """Return raw records in frozen case order. Never allow unpinned comparisons."""
    require(require_same_core, "Release comparisons require the same simulator")
    data = arms(prefix, mode, profile, plan)
    if mode in BATTLES:
        return data
    tool = regional if mode in rb.REGIONAL_MODES else continent
    tool.paired(*data, draws=0)
    return [[g.row for g in batch.games.values()] for batch in data]


def comparison(prefix, mode, candidate, plan=SPEC, draws=2000):
    control, trial = arms(prefix, mode, candidate, plan)
    if mode not in BATTLES:
        tool = regional if mode in rb.REGIONAL_MODES else continent
        return dict(original=tool.report(control, draws=draws), candidate=tool.report(trial, draws=draws),
                    paired=tool.paired(control, trial, draws=draws))
    # Legacy battle utilities import their siblings as standalone scripts.
    if __package__ and str(GENERATOR.parent) not in sys.path:
        sys.path.insert(0, str(GENERATOR.parent))
    from balance_stats import summary
    keep = [(a, b) for a, b in zip(control, trial) if all(j[0] >= 0 for j in a["b"] + b["b"])]
    return dict(planned_pairs=len(control), matched_pairs=len(keep), excluded_pairs=len(control) - len(keep),
                timeouts={name: sum(j[0] < 0 for q in rows for j in q["b"])
                          for name, rows in (("original", control), ("candidate", trial))},
                original=summary([a for a, b in keep]), candidate=summary([b for a, b in keep]))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("prefix")
    ap.add_argument("--plan", type=Path, default=rb.ROOT / "tools/validation.json")
    ap.add_argument("--source", type=Path, help="Optional simulator source for the first freeze.")
    ap.add_argument("--freeze-only", action="store_true")
    ap.add_argument("--modes", choices=MODES, nargs="+")
    ap.add_argument("--profile", required=True, help="Candidate profile to compare against original")
    ap.add_argument("--arm", choices=("original", "candidate", "both"), default="both")
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--godot", type=Path)
    opts = ap.parse_args()
    if not 1 <= opts.jobs <= 12:
        ap.error("Use 1 to 12 workers")
    plan = rb.load(opts.plan)
    validate_plan(plan, opts.profile)
    if set(opts.modes or []) - plan.keys():
        ap.error("Requested mode outside the frozen plan")
    frozen = freeze(opts.prefix, opts.profile, plan, opts.source, opts.godot)
    print("Frozen source", frozen, flush=True)
    for mode in ([] if opts.freeze_only else opts.modes or plan):
        if opts.arm in ("original", "both"):
            execute(opts.prefix, mode, "original", opts.jobs, spec=plan, source=frozen)
        if opts.arm in ("candidate", "both"):
            execute(opts.prefix, mode, opts.profile, opts.jobs, spec=plan, source=frozen)
        if opts.arm == "both":
            data = comparison(opts.prefix, mode, opts.profile, plan)
            print(json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":")), flush=True)


if __name__ == "__main__":
    main()
