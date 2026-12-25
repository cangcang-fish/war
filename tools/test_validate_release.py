"""Exercise the real release freeze, join and resume paths with a fake worker."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

if __package__:
    from . import validate_release as release
    from .test_regional_audit import outcome
else:
    import validate_release as release
    from test_regional_audit import outcome

rb = release.rb


def write(path, content):
    path.parent.mkdir(exist_ok=True, parents=True)
    path.write_bytes(content.encode())


def lines(rows):
    return "".join(rb.encode(q) + "\r\n" for q in rows)


def fake_worker(binary, project, folder, profile, number, batch):
    if binary.parent.name != "engine" or not binary.is_file():
        raise AssertionError("Worker did not use the frozen Godot")
    write(folder / f"batch{number:04d}.in", lines(batch))
    results = []
    for case in batch:
        if case["mode"] == "war":
            data = {k: v for k, v in outcome(case).items() if k == "key" or k not in case}
        else:
            combat = [[0, 17, 3, 0, 2000, 0], [1, 21, 0, 1, 0, 111]]
            if profile == "candidate" and case["key"].endswith("-000000"):
                combat[0] = [-1, 6000, 1, 2, 40, 50]
            data = {"key": case["key"], "b": combat}
        results.append(data)
    write(folder / f"batch{number:04d}.out", lines(results))
    return len(batch)


class ReleaseValidation(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.engine = root / "test_console.exe"
        self.binary = root / "test.exe"
        write(self.engine, "launcher")
        write(self.binary, "engine")
        self.source = root / "fixture"
        for name in ("core/campaign.gd", "core/map/regions.gd", "core/world.gd", "tests/balance/runner.gd",
                     "data/battle.json", "data/world.json", "data/kings.json", "data/units.json",
                     "data/profiles/candidate.json", "data/profiles/original.json"):
            write(self.source / name, "{}")
        (self.source / "data/baseline").mkdir()
        shutil.copyfile(rb.GAME / "data/baseline/units.json", self.source / "data/baseline/units.json")
        shutil.copyfile(rb.GAME / "data/neutrals.json", self.source / "data/neutrals.json")
        self.runs = root / "bench"
        self.spec = dict(budget=dict(seed=175, rounds=1), regional3=dict(seed=178, rounds=1, cap=2))
        self.anchor = self.runs / "trial_source"
        self.folder = self.runs / "trial_budget_candidate"
        for context in (patch.object(rb, "RUNS", self.runs), patch.object(rb, "invoke", fake_worker),
                        redirect_stdout(StringIO())):
            context.__enter__()
            self.addCleanup(context.__exit__, None, None, None)

    def freeze(self):
        return release.freeze("trial", "candidate", self.spec, self.source, self.engine)

    def execute(self, arm="candidate", mode="budget"):
        return release.execute("trial", mode, arm, jobs=1, spec=self.spec)

    def run_both(self):
        self.freeze()
        self.execute()
        self.execute("original")

    def paired(self):
        return release.paired("trial", "budget", "candidate", plan=self.spec)

    def test_plan(self):
        plan = release.SPEC
        self.assertEqual(set(plan), set(release.MODES))
        self.assertEqual(len(plan), 14)
        self.assertEqual(plan["neutral"], dict(seed=51437913, rounds=64))
        for players in (2, 3, 4):
            self.assertEqual(plan[f"regional{players}"], dict(seed=68097143, rounds=12, cap=100))
        self.assertEqual(rb.load(rb.ROOT / "tools/validation_repeat.json"),
                         {"regional4": dict(seed=74150387, rounds=12, cap=100)})
        for bad in ({"unknown": self.spec["budget"]}, {}, {"budget": {"rounds": 0, "seed": 1}},
                    {"budget": {"seed": False, "rounds": 1}}, {"regional2": {"seed": 1, "rounds": 1, "cap": 0}}):
            with self.assertRaises(ValueError):
                release.validate_plan(bad, "candidate")
        for profile in ("original", "Original", "bad-name"):
            with self.assertRaises(ValueError):
                release.freeze("invalid", profile, self.spec, self.source, self.engine)
        self.assertFalse((self.runs / "invalid_source").exists())

    def test_frozen_inputs_and_independent_modes(self):
        project = self.freeze()
        lock = rb.load(self.anchor / "plan.json")
        self.assertEqual(set(lock["engine_hashes"]), {"test_console.exe", "test.exe"})
        self.assertEqual(lock["inputs"]["budget"]["cases"], 4)
        self.assertEqual(lock["inputs"]["regional3"]["cases"], 12)
        self.assertEqual(lock["generator_sha256"], release.sha(self.anchor / "run_balance.py"))
        write(self.source / "core/world.gd", "changed in workspace")
        self.assertEqual(project, self.freeze())
        # A changed generator must not regenerate the frozen inputs on resume.
        with patch.object(rb, "case_list", side_effect=AssertionError("unexpected reroll")):
            with ThreadPoolExecutor(2) as executor:
                list(executor.map(lambda mode: self.execute(mode=mode), self.spec))
            for mode in self.spec:
                self.execute("original", mode)
            self.execute()
        stats = release.comparison("trial", "regional3", "candidate", self.spec)
        self.assertEqual(stats["paired"]["n"], 12)
        self.assertTrue(stats["paired"]["same_core"] and stats["paired"]["snapshots_verified"])
        self.assertEqual(stats["original"]["race"]["E"]["n"], 9)
        self.assertIsNone(stats["candidate"]["bootstrap"])
        self.assertEqual(len(self.paired()[0]), 4)

    def test_all_generators_on_a_small_plan(self):
        # Exercise the real Python case generators only, using fresh fixture seeds.
        spec = {mode: dict(seed=900+i, rounds=1, cap=1) for i, mode in enumerate(release.MODES)}
        project = release.freeze("allmodes", "candidate", spec, self.source, self.engine)
        lock = release.verify_lock(project.parent, spec, "candidate")
        counts = {mode: row["cases"] for mode, row in lock["inputs"].items()}
        self.assertEqual(set(counts), set(spec))
        self.assertEqual([counts[k] for k in ("regional2", "regional3", "regional4")], [24, 12, 16])
        self.assertEqual([counts[k] for k in rb.MAP_MODES], [16]*4)
        self.assertEqual(counts["neutral"], 11)
        self.assertFalse(any(self.runs.glob("*/results.jsonl")))

    def test_immutable_release(self):
        self.freeze()
        for name in ("engine/test_console.exe", "engine/test.exe", "run_balance.py", "sim/core/world.gd",
                     "sim/data/profiles/candidate.json", "sim/project.godot", "cases/regional3.jsonl"):
            path = self.anchor / name
            old = path.read_bytes()
            with self.subTest(name=name), self.assertRaises(ValueError):
                path.write_bytes(old + b" ")
                self.freeze()
            path.write_bytes(old)
        with self.assertRaisesRegex(ValueError, "pinned"):
            release.freeze("trial", "candidate", {"budget": self.spec["budget"]}, self.source, self.engine)
        write(self.binary, "different")
        with self.assertRaisesRegex(ValueError, "Different Godot"):
            self.freeze()
        # The original file is unnecessary when no override was requested.
        self.execute()
        write(self.anchor / "sim/core/unregistered.gd", "new")
        with self.assertRaisesRegex(ValueError, "file set changed"):
            self.execute("original")

    def test_portable_line_endings(self):
        self.run_both()
        path = self.folder / "cases.jsonl"
        inputs = path.read_text(encoding="utf-8")
        for line_end in ("\r\n", "\n"):
            write(path, inputs.replace("\n", line_end))
            self.assertEqual(len(self.paired()[1]), 4)

    def test_resume_from_complete_lines_only(self):
        self.freeze()
        self.execute()
        (self.folder / "results.jsonl").unlink()
        old = self.folder / "batch0000.out"
        old.write_bytes(old.read_bytes().splitlines()[0] + b'\n{"truncated":')
        self.execute()
        self.assertEqual(len((self.folder / "batch0001.in").read_text().splitlines()), 3)
        self.execute("original")
        self.assertEqual(len(self.paired()[1]), 4)

    def test_reject_unbound_or_self_comparisons(self):
        self.freeze()
        write(self.folder / "batch0000.out", "stale")
        with self.assertRaisesRegex(ValueError, "unbound"):
            self.execute()
        with self.assertRaises(ValueError):
            release.paired("trial", "budget", "original", plan=self.spec)
        with self.assertRaisesRegex(ValueError, "same simulator"):
            release.paired("trial", "budget", "candidate", False, self.spec)

    def test_manifest_worker_and_result_tampering(self):
        self.run_both()
        for name in ("cases.jsonl", "batch0000.in", "batch0000.out", "results.jsonl"):
            path = self.folder / name
            old = path.read_bytes()
            rows = list(map(json.loads, old.splitlines()))
            first = dict(rows[0], key=rows[1]["key"])
            changed = dict(rows[0], b=[[2, 5, 0, 0, 0, 0]] * 2) if "b" in rows[0] else dict(rows[0], rep=77)
            for bad in (rows[:-1], [first, *rows[1:]], [changed, *rows[1:]], [*rows, rows[0]]):
                with self.subTest(file=name, size=len(bad)), self.assertRaises(ValueError):
                    write(path, lines(bad))
                    self.paired()
            path.write_bytes(old)
        for name in ("release.json", "manifest.json"):
            path = self.folder / name
            data = rb.load(path)
            write(path, rb.encode({**data, "profile": "original"}))
            with self.assertRaises(ValueError):
                self.paired()
            write(path, rb.encode(data))
        write(self.folder / "sim/core/campaign.gd", "different campaign")
        with self.assertRaisesRegex(ValueError, "Frozen file"):
            self.paired()

    def test_pairwise_timeout_exclusion(self):
        self.run_both()
        data = release.comparison("trial", "budget", "candidate", self.spec)
        self.assertEqual(data["planned_pairs"], 4)
        self.assertEqual(data["matched_pairs"], 3)
        self.assertEqual(data["timeouts"], dict(original=0, candidate=1))
        self.assertEqual(data["original"]["n"], 6)
        self.assertEqual(data["candidate"]["n"], 6)
        self.assertEqual(data["original"]["higher"], data["candidate"]["higher"])
        for bad in ([], [[1, 10, 0, 2, 0, 500]], [[0, 10, 3, 2, 100, 500]]*2,
                    [[-1, 20, 1, 1, 100, 5]]*2, [[0, 10, 3, 0, 10001, 0]]*2):
            with self.assertRaises(ValueError):
                release.check_battles([dict(key="bad", b=bad)])

    def test_training_compatibility(self):
        plan = {"mix": dict(mode="mixed", seed=11, rounds=1)}
        project = release.freeze("training", "candidate", plan, self.source)
        self.assertEqual(project, release.freeze("training", "candidate", plan, self.source))
        self.assertFalse((project.parent / "engine").exists())
        with self.assertRaises(ValueError):
            release.verify_lock(project.parent, plan)


if __name__ == "__main__":
    unittest.main()
