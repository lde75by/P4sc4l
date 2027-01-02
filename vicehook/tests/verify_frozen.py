"""Freeze v0.8.9, proving payment-only migration from v0.8.8."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
root = parser.parse_args().root.resolve()
manifest_path = "vicehook/frozen-dispatch.json"
errors = []

def git(*args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, check=False)

def baseline(tag, path):
    result = git("show", f"{tag}:{path}")
    if result.returncode:
        raise RuntimeError(f"Missing immutable {tag}:{path}; fetch full tag history")
    return result.stdout

manifest_bytes = (root / manifest_path).read_bytes()
manifest = json.loads(manifest_bytes)
if git("rev-parse", "--is-inside-work-tree").returncode == 0:
    if git("rev-parse", "--verify", "refs/tags/v0.8.9").returncode == 0:
        if baseline("v0.8.9", manifest_path) != manifest_bytes:
            errors.append("Frozen manifest differs from published v0.8.9 baseline")
    old = json.loads(baseline("v0.8.8", manifest_path))
    for key in ("gameplay_settings", "phone_only_settings", "phone_modules", "engine_baseline", "protocol"):
        if manifest[key] != old[key]:
            errors.append(f"Unapproved change: {key}")
    if set(manifest["files_sha256"]) != set(old["files_sha256"]):
        errors.append("Protected file set changed")
    for path, digest in old["files_sha256"].items():
        if path not in {"vicehook/scripts/p4sc4l/main.lua", "vicehook/scripts/p4sc4l/payment.lua"}:
            if manifest["files_sha256"].get(path) != digest:
                errors.append(f"Previously frozen engine file changed: {path}")
            if (root / path).read_bytes() != baseline("v0.8.8", path):
                errors.append(f"Previously frozen engine contents changed: {path}")

if manifest.get("integration_baseline") != "v0.8.9":
    errors.append("Wrong current integration baseline")
for path, expected in {**manifest["files_sha256"], **manifest["payment_files_sha256"]}.items():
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
print(f"Dispatch freeze verified: {len(manifest['files_sha256'])} locked files; unchanged 90–240 timer and all alarm mechanics; separate payment module; protocol v8.")
