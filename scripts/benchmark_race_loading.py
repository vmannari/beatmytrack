"""Time the actual offline Race button and countdown in two Godot checkouts."""
import argparse
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile


TRACKS = ("Over and under", "Dust cloud", "Underpass", "Slippery", "Stormy slalom",
          "Native Ellipse", "Custom Spline Circuit")


def track_argument(project, name):
    if name == "Native Ellipse":
        return []
    if name == "Custom Spline Circuit":
        return ["--creator=res://tests/fixtures/spline_circuit.json"]
    folder = project / "resources/cloud_tracks"
    index = json.loads((folder / "index.json").read_text(encoding="utf-8"))
    for filename in index["documents"].values():
        payload = json.loads((folder / filename).read_text(encoding="utf-8"))
        document = payload.get("document", payload)
        if document["name"].casefold() == name.casefold():
            return ["--creator=res://resources/cloud_tracks/" + filename]
    raise ValueError(f"Track {name!r} is missing from {project}")


def measure(godot, project, method, arguments, profile, catalog=False):
    for subdir in ("roaming", "local"):
        (profile / subdir).mkdir(parents=True)
    result = profile / "result.json"
    env = dict(os.environ, APPDATA=str(profile / "roaming"), LOCALAPPDATA=str(profile / "local"),
               XDG_DATA_HOME=str(profile / "roaming"), XDG_CACHE_HOME=str(profile / "local"),
               BMT_API_URL="", BMT_DEV_AUTH_KEY="", BMT_LOADING_OUTPUT=str(result))
    script = "profile_race_catalog.gd" if catalog else "profile_loading_fixes.gd"
    probe = Path(__file__).resolve().parents[1] / "game" / "tests" / script
    command = [godot, "--path", str(project), "--audio-driver", "Dummy", "--position", "10000,10000",
               "--rendering-method", method, "--script", str(probe),
               "--", *arguments]
    subprocess.run(command, env=env, check=True, timeout=1200 if catalog else 600)
    report = json.loads(result.read_text(encoding="utf-8"))
    if report["failures"] or not (report.get("catalog") if catalog else len(report["races"]) == 2):
        raise ValueError(f"Race entry checks failed: {report}")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--baseline", required=True, type=Path, help="Original imported Godot project")
    parser.add_argument("--candidate", required=True, type=Path, help="Revised imported Godot project")
    parser.add_argument("--result", required=True, type=Path)
    parser.add_argument("--samples", type=int, default=3)
    parser.add_argument("--after-race", action="store_true", help="Enter a different track first in the same session")
    parser.add_argument("--catalog", action="store_true", help="Visit every shipped track once in the same session")
    parser.add_argument("--renderers", nargs="+", default=["gl_compatibility", "mobile"])
    parser.add_argument("--tracks", nargs="+", default=TRACKS, choices=TRACKS)
    args = parser.parse_args()
    if args.samples < 1:
        parser.error("--samples must be positive")
    if args.catalog and args.after_race:
        parser.error("Choose one session mode")
    names = ("Full catalog",) if args.catalog else args.tracks
    projects = {"baseline": args.baseline.resolve(), "candidate": args.candidate.resolve()}
    samples = []
    with tempfile.TemporaryDirectory(prefix="race-timing-") as directory:
        for method in args.renderers:
            for run in range(args.samples):
                for index, name in enumerate(names):
                    order = list(projects)
                    if (run + index) % 2:
                        order.reverse()
                    for version in order:
                        project = projects[version]
                        profile = Path(directory) / str(len(samples))
                        arguments = (["--reverse"] if run % 2 else []) if args.catalog else track_argument(project, name)
                        if args.after_race:
                            arguments.append("--after-race")
                        report = measure(args.godot, project, method, arguments, profile, args.catalog)
                        samples.append(dict(renderer=method, track=name, version=version, sample=run+1, report=report))
                        args.result.parent.mkdir(parents=True, exist_ok=True)
                        temporary = args.result.with_name(args.result.name + ".tmp")
                        temporary.write_text(json.dumps(samples, indent=2), encoding="utf-8")
                        os.replace(temporary, args.result)
    for method in args.renderers:
        for name in names:
            times = {version: statistics.median((sum(row["ready_ms"] for row in s["report"]["catalog"]) if args.catalog
                                                else s["report"]["races"][0]["ready_ms"]) for s in samples
                                                if s["renderer"] == method and s["track"] == name and s["version"] == version)
                     for version in projects}
            gain = 1 - times["candidate"] / times["baseline"]
            print(f"{method:18} {name:22} {times['baseline']:7.0f} -> {times['candidate']:7.0f} ms ({gain:.1%})")


if __name__ == "__main__":
    main()
