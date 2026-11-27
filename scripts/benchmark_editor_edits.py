"""Compare edit-to-presentation and recovery time in two imported Godot projects."""
import argparse
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / "game/tests/profile_editor_edit_cycle.gd"
EDITS = ("road", "paint", "undo_paint", "redo_paint", "prop")
PLACEMENT_METRICS = (("open", "Open editor"), ("road", "Add road"), ("prop", "Place object"))


def measure(engine, project, renderer, fixture, captures, draft_browser=False):
    with tempfile.TemporaryDirectory(prefix="editor-edit-") as directory:
        env = dict(os.environ, APPDATA=directory, LOCALAPPDATA=directory,
                   XDG_DATA_HOME=directory, XDG_CACHE_HOME=directory, BMT_API_URL="", BMT_DEV_AUTH_KEY="",
                   BMT_EDITOR_PROFILE_IMAGES=str(captures) if captures else "")
        command = [engine, "--path", str(project), "--rendering-method", renderer, "--script", str(PROBE)]
        options = ["--saved-circuit"] if fixture == "saved" else []
        if draft_browser:
            options.append("--draft-browser")
        if options:
            command.extend(["--", *options])
        run = subprocess.run(command, env=env, text=True, encoding="utf-8", errors="replace",
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=320)
        lines = run.stdout.splitlines()
        steps = [json.loads(line.removeprefix("EDIT_STEP ")) for line in lines if line.startswith("EDIT_STEP ")]
        if (run.returncode or any("ERROR:" in line or line.startswith("FAIL:") for line in lines)
                or [step["action"] for step in steps] != ["open", *EDITS]
                or not any(line.startswith("EDIT_CYCLE ") for line in lines)):
            raise RuntimeError(run.stdout)
        return steps


def report_placement(rows):
    combined = {action: [0.0, 0.0] for action, _ in PLACEMENT_METRICS}
    cases = dict.fromkeys((row["fixture"], row["renderer"]) for row in rows)
    for fixture, renderer in cases:
        case = [row for row in rows if row["fixture"] == fixture and row["renderer"] == renderer]
        for action, label in PLACEMENT_METRICS:
            medians = []
            for version in ("before", "after"):
                times = [step["ready_ms"] for row in case if row["version"] == version
                         for step in row["steps"] if step["action"] == action]
                medians.append(statistics.median(times))
            before, after = medians
            print(f"{fixture} {renderer} | {label} | {before:.1f} -> {after:.1f} ms | {1 - after / before:.1%} less time")
            combined[action][0] += before
            combined[action][1] += after
    for action, label in PLACEMENT_METRICS:
        before, after = combined[action]
        print(f"All cases | {label} | {before / len(cases):.1f} -> {after / len(cases):.1f} ms | {1 - after / before:.1%} less time")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--result", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=3)
    parser.add_argument("--renderers", nargs="+", choices=["gl_compatibility", "mobile"], default=["gl_compatibility", "mobile"])
    parser.add_argument("--fixtures", nargs="+", choices=["dense", "saved"], default=["dense", "saved"])
    parser.add_argument("--captures", type=Path, help="Save the first matched set of viewport PNGs")
    parser.add_argument("--draft-browser", action="store_true", help="Time Continue Editing on a saved draft in the browser")
    args = parser.parse_args()
    if args.samples < 1:
        parser.error("--samples must be positive")
    pinned = (ROOT / "godot-version.txt").read_text().strip()
    if subprocess.check_output([args.godot, "--version"], text=True).strip() != pinned:
        parser.error(f"Use the pinned engine {pinned}")
    projects = {"before": args.baseline.resolve(), "after": args.candidate.resolve()}
    rows = []
    args.result.parent.mkdir(parents=True, exist_ok=True)
    for fixture in args.fixtures:
        for number in range(args.samples):
            for index, renderer in enumerate(args.renderers):
                order = list(projects)
                if (number + index) % 2:
                    order.reverse()
                for version in order:
                    label = f"{fixture}-{version}-{renderer}-{number+1}"
                    captures = (args.captures / label).resolve() if number == 0 and args.captures else None
                    steps = measure(args.godot, projects[version], renderer, fixture, captures, args.draft_browser)
                    total = sum(step["ready_ms"] for step in steps if step["action"] in EDITS)
                    rows.append(dict(fixture=fixture, renderer=renderer, version=version, sample=number+1,
                                     edit_total_ms=total, steps=steps))
                    temporary = args.result.with_name(args.result.name + ".tmp")
                    temporary.write_text(json.dumps(rows, indent=2) + "\n", encoding="utf-8")
                    os.replace(temporary, args.result)
                    print(f"{label} {total:.0f} ms for five edits", flush=True)
        for renderer in args.renderers:
            medians = {version: statistics.median(row["edit_total_ms"] for row in rows if row["version"] == version
                       and row["fixture"] == fixture and row["renderer"] == renderer) for version in projects}
            print(f"{fixture} {renderer} {1 - medians['after']/medians['before']:.1%} less time", flush=True)
    report_placement(rows)


if __name__ == "__main__":
    main()
