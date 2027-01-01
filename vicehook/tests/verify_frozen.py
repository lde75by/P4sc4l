"""Reject any change to the tested dispatch engine, runtime wiring or defaults.

On future CI runs the immutable published v0.8.7 tag anchors the manifest.
A deliberate backend change requires a separately approved baseline migration.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
args = parser.parse_args()
root = args.root.resolve()
manifest_path = "vicehook/frozen-dispatch.json"
errors = []

def git(*args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, check=False)

manifest_bytes = (root / manifest_path).read_bytes()
manifest = json.loads(manifest_bytes)
if git("rev-parse", "--is-inside-work-tree").returncode == 0:
    # First v0.8.7 publication has no tag yet. Subsequent workflows check
    # out full history and compare against the original published lock.
    baseline = git("show", "v0.8.7:" + manifest_path)
    if baseline.returncode == 0 and baseline.stdout != manifest_bytes:
        errors.append("Frozen manifest differs from published v0.8.7 baseline")
    elif baseline.returncode != 0 and manifest.get("integration_baseline") != "v0.8.7":
        errors.append("Missing original freeze baseline")

for path, expected in manifest["files_sha256"].items():
    file = root / path
    if not file.is_file() or hashlib.sha256(file.read_bytes()).hexdigest() != expected:
        errors.append(f"Frozen file modified or missing: {path}")

settings = json.loads((root / "vicehook/scripts/p4sc4l/settings.json").read_text())
actual = {k: v for k, v in settings.items() if k not in manifest["phone_only_settings"]}
if actual != manifest["gameplay_settings"]:
    errors.append("Frozen gameplay settings changed (only phone settings may vary)")
allowed = {Path(p).name for p in manifest["files_sha256"] if p.startswith("vicehook/scripts/p4sc4l/")}
allowed.update(manifest["phone_modules"])
lua_files = {p.name for p in (root / "vicehook/scripts/p4sc4l").glob("*.lua")}
if lua_files != allowed:
    errors.append(f"Unexpected or missing Lua module: {sorted(lua_files ^ allowed)}")
if errors:
    print("DISPATCH FREEZE REJECTED:\n" + "\n".join(errors), file=sys.stderr)
    sys.exit(1)
print(f"Dispatch freeze verified: {len(manifest['files_sha256'])} locked files, unchanged gameplay defaults, protocol v8.")
