"""Time actual Garage header-button entries with a fresh offline profile per run.

Use 'python run.py sample --dwell 0 1500 -1' from this directory. A dwell
of -1 waits for the actual prepared studio, up to 45 seconds. Screenshots,
individual JSON reports and input hashes go under build/garage-immediate-2026-11-21.
Supply --project to measure a project snapshot.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

here = Path(__file__).resolve().parent
root = next(p for p in here.parents if (p/"game"/"project.godot").is_file())
exe = os.environ.get("GODOT_EXE",r"C:\apps\Godot 4.7.2\Godot_v4.7.2-stable_win64_console.exe")
parser = argparse.ArgumentParser()
parser.add_argument("label")
parser.add_argument("--project", type=Path, default=root / "game")
parser.add_argument("--renderer", nargs="+", default=["gl_compatibility","mobile"])
parser.add_argument("--dwell", nargs="+", type=int, default=[0,1500])
parser.add_argument("--verbose", action="store_true")
parser.add_argument("--output-root",type=Path,default=root/"build"/"garage-immediate-2026-11-21")
args = parser.parse_args()
project = args.project.resolve()
args.output_root.mkdir(exist_ok=True,parents=True)
def assets():
    result = {}
    for relative in ["assets/garage/workshop_v1.scn","assets/vehicles/modular_car_bases_v1/compact_simple_editable.scn","assets/vehicles/modular_car_bases_v1/compact_simple_fixed.scn"]:
        data = (project/relative).read_bytes()
        result[relative] = {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
    return result

for renderer in args.renderer:
    for dwell in args.dwell:
        out = args.output_root.resolve() / f"{args.label}-{renderer}-{dwell}"
        out.mkdir(exist_ok=False)
        before = assets()
        for d in ["profile","local"]: (out / d).mkdir()
        env = dict(os.environ,APPDATA=str(out / "profile"),LOCALAPPDATA=str(out / "local"),
                   BMT_API_URL="",BMT_DEV_AUTH_KEY="")
        cmd = [sys.executable,str(root / "scripts/run_no_crash_dialog.py"),"--",exe,
               "--path",str(project),"--audio-driver","Dummy","--position","10000,10000",
               "--rendering-method",renderer,*(["--verbose"] if args.verbose else []),"--script",str(here / "probe.gd"),"--",
               "--output="+out.as_posix(),"--dwell="+str(dwell)]
        log_path = out / "run.log"
        with log_path.open("w",encoding="utf-8") as log:
            process = subprocess.Popen(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
            started = time.monotonic()
            while process.poll() is None:
                content = log_path.read_text(encoding="utf-8",errors="replace")
                if "SCRIPT ERROR:" in content or time.monotonic()-started>100:
                    subprocess.run(["taskkill","/pid",str(process.pid),"/T","/F"],capture_output=True)
                    break
                time.sleep(.2)
        print(out.name,process.wait(),log_path.read_text(encoding="utf-8",errors="replace")[-3500:],flush=True)
        (out/"inputs.json").write_text(json.dumps({"before":before,"after":assets()},indent=2))
        if process.returncode: sys.exit(1)
