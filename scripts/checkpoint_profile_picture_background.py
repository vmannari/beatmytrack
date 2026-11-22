"""PCB01-PCB03 byte-exact private source checkpoint; shared index is read-only."""
from pathlib import Path
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "build/profile-picture-background-2026-11-18"
OUT = ROOT / "docs/evidence/profile-picture-background-2026-11-18"
OUT.mkdir(parents=True, exist_ok=True)
MARKER = "PROFILE-PICTURE-BACKGROUND-20261118"
digest = lambda data: hashlib.sha256(data).hexdigest()
before, after = {}, {}
for name in ["game/core/app.gd", "game/ui/header_car_appearance_cache.gd",
             "game/tests/test_profile_picture_startup.gd", "scripts/verify_profile_picture_startup.py"]:
    before[name] = (WORK / "before" / Path(name).name).read_bytes()
    after[name] = (ROOT / name).read_bytes()

# Fence the shared App source to the three deliberately edited locations.
name = "game/core/app.gd"
expected = before[name]
for old, new in [
    ('\t\t_publishing_slots_foreground = true\n', '\t\t_publishing_slots_foreground = true\n\t\tif is_instance_valid(header_car_cache):\n\t\t\theader_car_cache.restore_selected()\n\t\t\theader_car_cache.resume_pending()\n'),
    ('\t\theader_car_cache.bind_records(records)\n', '\t\theader_car_cache.bind_records(records)\n\t\theader_car_cache.restore_selected()\n'),
    ('\t# wait for account restoration or unrelated menu data before displaying them.\n\treturn _publishing_slots_foreground and not is_instance_valid(game) and not is_instance_valid(race_loading) and not is_instance_valid(_feature_loading)\n', '\t# wait for foreground, account restoration or unrelated menu data. Android\n\t# can suspend frame processing; restore_selected also runs before showing UI.\n\treturn not is_instance_valid(game) and not is_instance_valid(race_loading) and not is_instance_valid(_feature_loading)\n'),
]:
    newline = b"\r\n" if b"\r\n" in expected else b"\n"
    old_bytes = old.encode().replace(b"\n", newline)
    new_bytes = new.encode().replace(b"\n", newline)
    assert expected.count(old_bytes) == 1, old
    expected = expected.replace(old_bytes, new_bytes)
assert expected == after[name], "Unexpected concurrent App changes; narrow the checkpoint first"

for name in ["AGENTS.md", "DEVELOPMENT_STATUS.md", "docs/PHASE_0_PLAN.md"]:
    after[name] = (ROOT / name).read_bytes()
    pattern = (r"<!-- " + MARKER + r" -->\r?\n.*?<!-- /" + MARKER + r" -->\r?\n(?:\r?\n)?").encode()
    before[name], count = re.subn(pattern, b"", after[name], flags=re.S)
    assert count == 1, name
for name in ["game/tests/test_profile_picture_background.gd", "docs/PROFILE_PICTURE_BACKGROUND_2026_11_18.md",
             "scripts/checkpoint_profile_picture_background.py"]:
    after[name] = (ROOT / name).read_bytes()
uid = "game/tests/test_profile_picture_background.gd.uid"
if (ROOT / uid).exists():
    after[uid] = (ROOT / uid).read_bytes()

private = WORK / "source-checkpoint"
assert not private.exists(), "Checkpoint already exists"
private.mkdir()
index = digest((ROOT / ".git/index").read_bytes())

def git(*args):
    result = subprocess.run(["git", "-c", "core.autocrlf=false", "-c",
        "core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol", *args], cwd=private, capture_output=True)
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    return result.stdout

def write(files):
    for name, data in files.items():
        path = private / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

git("init", "--quiet")
git("config", "user.name", "Local source checkpoint")
git("config", "user.email", "checkpoint@invalid.local")
write(before)
git("add", "--all")
git("commit", "--quiet", "-m", "Before PCB01-PCB03")
write(after)
git("add", "--all")
patch = git("diff", "--cached", "--binary", "--full-index", "HEAD")
(OUT / "source.patch").write_bytes(patch)
git("apply", "--reverse", "--whitespace=error", str(OUT / "source.patch"))
for name in after:
    path = private / name
    assert path.read_bytes() == before[name] if name in before else not path.exists(), name
git("apply", "--whitespace=error", str(OUT / "source.patch"))
for name, data in after.items():
    assert (private / name).read_bytes() == data, name
git("diff", "--cached", "--check")
git("commit", "--quiet", "-m", "PCB01-PCB03 restore selected saved car before first draw and on resume")
assert digest((ROOT / ".git/index").read_bytes()) == index
receipt = {"files": {name: {"before_sha256": digest(before[name]) if name in before else None,
    "sha256": digest(data)} for name, data in sorted(after.items())},
    "forward_byte_exact": True, "reverse_byte_exact": True,
    "shared_index_unchanged": True, "shared_index_sha256": index,
    "private_commit": git("rev-parse", "HEAD").decode().strip(), "patch_sha256": digest(patch),
    "scope": "PCB01-PCB03; preceding/concurrent sources and generated identities excluded"}
(OUT / "source-checkpoint.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
print(json.dumps({key: value for key, value in receipt.items() if key != "files"}, indent=2))
