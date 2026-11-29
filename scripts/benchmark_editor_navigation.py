"""Compare the actual editor buttons in two imported Godot projects."""

import argparse
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / "game/tests/profile_editor_navigation.gd"


def measure(godot, project, method, fixture, browse_ms, log):
    with tempfile.TemporaryDirectory(prefix="bmt-editor-") as profile:
        env = dict(os.environ, APPDATA=profile, XDG_DATA_HOME=profile,
                   BMT_API_URL="", BMT_DEV_AUTH_KEY="")
        args = [godot, "--path", str(project), "--rendering-method", method,
                "--audio-driver", "Dummy", "--position", "120,120", "--log-file",
                str(log), "--script", str(PROBE), "--", f"--browse-ms={browse_ms}"]
        if fixture == "new":
            args.append("--new")
        result = subprocess.run(args, env=env, timeout=240, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
    lines = log.read_text(encoding="utf-8-sig").splitlines()
    if result.returncode or "EDITOR_NAVIGATION_FAILURES 0" not in lines or any(
            "ERROR:" in line or line.startswith("FAIL:") for line in lines):
        raise RuntimeError(f"Editor probe failed. See {log}")

    def events(prefix):
        return [json.loads(line.removeprefix(prefix)) for line in lines if line.startswith(prefix)]

    opened, = events("EDITOR_OPEN ")
    reopened, = events("EDITOR_REOPEN ")
    switches = events("EDITOR_SWITCH ")
    if [s["category"] for s in switches] != ["paint", "objects", "road"] * 2:
        raise RuntimeError(f"Incomplete switch sequence in {log}")
    switch_ms = sum(s["ready_ms"] for s in switches)
    return {"open_ms": opened["ms"], "chooser_ms": opened.get("chooser_ms"),
            "from_chooser_ms": opened.get("from_chooser_ms"), "six_switches_ms": switch_ms,
            "reopen_ms": reopened["ms"], "exit_ms": reopened["exit_ms"],
            "route_ms": opened["ms"] + switch_ms + reopened["exit_ms"] + reopened["ms"],
            "switches": switches, "world": opened["world"], "browse": events("EDITOR_BROWSE ")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--baseline", type=Path, required=True, help="Imported baseline project directory")
    parser.add_argument("--candidate", type=Path, default=ROOT / "game")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--browse-ms", type=int, nargs="+", default=[0])
    parser.add_argument("--renderers", nargs="+", default=["gl_compatibility", "mobile"])
    parser.add_argument("--fixtures", nargs="+", choices=["new", "saved"], default=["new", "saved"])
    args = parser.parse_args()
    if args.runs < 1 or any(ms < 0 for ms in args.browse_ms):
        parser.error("Use a positive run count and nonnegative browse durations.")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    projects = [("before", args.baseline), ("after", args.candidate)]
    for i in range(args.runs):
        for browse_ms in args.browse_ms:
            for method in args.renderers:
                for fixture in args.fixtures:
                    for version, project in projects[::1 if i % 2 == 0 else -1]:
                        label = f"{version}-{method}-{fixture}-{browse_ms}-{i}"
                        metrics = measure(args.godot, project.resolve(), method, fixture,
                                          browse_ms, out / (label + ".log"))
                        rows.append(dict(version=version, renderer=method, fixture=fixture,
                                         browse_ms=browse_ms, repetition=i + 1, **metrics))
                        (out / "samples.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
                        print(f"{label}  open {metrics['open_ms']:.0f} ms  "
                              f"six switches {metrics['six_switches_ms']:.0f} ms  "
                              f"reopen {metrics['reopen_ms']:.0f} ms", flush=True)
    for fixture in args.fixtures:
        for method in args.renderers:
            for browse_ms in args.browse_ms:
                group = [r for r in rows if (r["fixture"], r["renderer"], r["browse_ms"])
                         == (fixture, method, browse_ms)]
                for metric in ["open_ms", "six_switches_ms", "reopen_ms", "route_ms"]:
                    before, after = [statistics.median(r[metric] for r in group if r["version"] == v)
                                     for v, _ in projects]
                    print(f"{fixture} {method} browse={browse_ms} {metric}  "
                          f"{before:.0f} -> {after:.0f} ms  ({100*(1-after/before):.1f}% less)")


if __name__ == "__main__":
    main()
