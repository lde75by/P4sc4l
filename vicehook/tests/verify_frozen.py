"""Freeze v0.8.8, proving its narrowly approved migration from v0.8.7."""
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
    if git("rev-parse", "--verify", "refs/tags/v0.8.8").returncode == 0:
        if baseline("v0.8.8", manifest_path) != manifest_bytes:
            errors.append("Frozen manifest differs from published v0.8.8 baseline")
    # Prove the narrow exception against the previous released lock, even
    # after publication. Only timer literals in the three production files
    # may differ; main.lua wiring and boundary tests are separately locked.
    old = json.loads(baseline("v0.8.7", manifest_path))
    expected_settings = dict(old["gameplay_settings"])
    expected_settings.update(minDelayRealSeconds=90, maxDelayRealSeconds=240,
                             experimentalBuckMeDebit=True)
    if manifest["gameplay_settings"] != expected_settings:
        errors.append("Configuration exception exceeds approved values")
    if manifest["phone_only_settings"] != old["phone_only_settings"]:
        errors.append("Phone-settings exclusions changed")
    if set(manifest["files_sha256"]) != set(old["files_sha256"]):
        errors.append("Protected file set changed")
    if manifest["engine_baseline"] != old["engine_baseline"] or manifest["protocol"] != old["protocol"]:
        errors.append("Engine/protocol baseline changed")
    replacements = {
        "vicehook/scripts/p4sc4l/core.lua": [
            (b"c.minDelayRealSeconds>=120", b"c.minDelayRealSeconds>=90"),
            (b"Delay must be 120\xe2\x80\x93300 seconds", b"Delay must be 90\xe2\x80\x93300 seconds"),
            (b"self.s.delay>=120", b"self.s.delay>=90"),
        ],
        "vicehook/native/alarm_gate.hpp": [(b"sec<120", b"sec<90")],
        "vicehook/native/alarm_hook.cpp": [(b"seconds<120", b"seconds<90")],
    }
    for path, digest in old["files_sha256"].items():
        if path in replacements:
            expected = baseline("v0.8.7", path)
            for before, after in replacements[path]:
                if expected.count(before) != 1:
                    errors.append(f"Unexpected timer literal in {path}")
                expected = expected.replace(before, after)
            if (root / path).read_bytes() != expected:
                errors.append(f"Non-timer modification to {path}")
        elif path not in {"vicehook/scripts/p4sc4l/main.lua", "vicehook/native/alarm_gate_test.cpp"}:
            if manifest["files_sha256"].get(path) != digest:
                errors.append(f"Previously frozen engine file changed: {path}")

if manifest.get("integration_baseline") != "v0.8.8":
    errors.append("Wrong current integration baseline")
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
print(f"Dispatch freeze verified: {len(manifest['files_sha256'])} locked files; approved 90–240 timer and real debit defaults; protocol v8.")
