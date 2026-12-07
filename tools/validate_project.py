from __future__ import annotations

import csv
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
errors: list[str] = []
checks = 0


def check(condition: bool, message: str) -> None:
    global checks
    checks += 1
    if not condition:
        errors.append(message)


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


required = ["project.godot", "scenes/main.tscn", "export_presets.cfg", "README.md", "LICENSE", "CHANGELOG.md", "SECURITY.md", "docs/ARCHITECTURE.md", "docs/NETWORKING.md", "docs/CONTROLS.md", "assets/ASSET_MANIFEST.csv"]
for name in required:
    check((ROOT / name).is_file(), f"missing {name}")
for name in ["items", "weapons", "enemies"]:
    try:
        data = json.loads((ROOT / "data" / f"{name}.json").read_text(encoding="utf-8"))
        check(isinstance(data, dict) and bool(data), f"invalid {name} catalog")
        if name == "enemies":
            for family in ["zombie", "vampire", "witch", "werewolf"]:
                check(sum(key.startswith(family) for key in data) >= 2, f"family variants: {family}")
        if name == "weapons":
            for key, weapon in data.items():
                check(weapon.get("damage", 0) > 0 and weapon.get("cooldown", 0) > 0, f"weapon tuning: {key}")
    except Exception as exc:
        errors.append(f"{name}: {exc}")
with (ROOT / "assets" / "ASSET_MANIFEST.csv").open(encoding="utf-8") as stream:
    rows = list(csv.DictReader(stream))
check(len(rows) >= 50, "asset manifest coverage")
for row in rows:
    path = ROOT / row["path"]
    check(path.is_file(), f"asset absent {row['path']}")
    if path.is_file():
        check(int(row["bytes"]) == path.stat().st_size, f"asset size {row['path']}")
        check(row["sha256"] == sha(path), f"asset hash {row['path']}")
tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
for name in tracked:
    path = ROOT / name
    lower = name.lower()
    check(not lower.endswith((".keystore", ".jks", ".p12", ".pfx", ".pem", ".key")), f"private file tracked: {name}")
    check(not any(part in {".work", "dist", ".godot"} for part in path.parts), f"generated file tracked: {name}")
    if path.suffix.lower() in {".gd", ".cfg", ".godot", ".tscn", ".tres", ".json", ".ps1", ".py", ".yml", ".yaml", ".md", ".txt", ".gitattributes", ".gitignore"}:
        text = path.read_text(encoding="utf-8", errors="replace")
        check(not re.search(r"(?:gho|github_pat)_[A-Za-z0-9_]{20,}|-----BEGIN (?:RSA |EC |)PRIVATE KEY-----", text), f"credential pattern: {name}")
        if name.startswith(("scripts/", "scenes/")):
            check("DarkEvilGore" not in text and "NirwanaDarkExtermination" not in text, f"runtime origin dependency: {name}")
for script in (ROOT / "scripts").rglob("*.gd"):
    text = script.read_text(encoding="utf-8")
    for match in re.finditer(r'(?:load|preload)\("(res://[^"]+)"\)', text):
        resource = match.group(1)
        if "%" not in resource:
            check((ROOT / resource[6:]).exists(), f"broken resource {resource} in {script.relative_to(ROOT)}")
check(b"\x89PNG\r\n\x1a\n" == (ROOT / "assets/ui/icon.png").read_bytes()[:8], "icon PNG")
check((ROOT / "assets/ui/icon.ico").read_bytes()[:4] == b"\x00\x00\x01\x00", "icon ICO")
report = {"checks": checks, "failures": errors, "assets": len(rows)}
(ROOT / "reports").mkdir(exist_ok=True)
(ROOT / "reports" / "validation.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
print(json.dumps(report, indent=2, ensure_ascii=False))
sys.exit(1 if errors else 0)
