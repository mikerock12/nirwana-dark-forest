from __future__ import annotations

import hashlib
import json
import shutil
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT.parent
WORK = ROOT / ".work" / "baseline"
SOURCES = {
    "DEG": BASE / "DarkEvilGore",
    "NDE": BASE / "NirwanaDarkExtermination",
}
SKIP_DIRS = {".git", ".godot", "Library", "Temp", "obj", "bin", "logs", "Logs", "UserSettings"}
SKIP_SUFFIXES = {".tmp", ".log"}


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def included(path: Path) -> bool:
    return not any(part in SKIP_DIRS for part in path.parts) and path.suffix not in SKIP_SUFFIXES


def main() -> None:
    WORK.mkdir(parents=True, exist_ok=True)
    summary = {"created_utc": datetime.now(timezone.utc).isoformat(), "sources": {}}
    for label, source in SOURCES.items():
        files = []
        for path in sorted(source.rglob("*")):
            if path.is_symlink() or path.is_junction():
                files.append({"path": str(path.relative_to(source)), "reparse_point": True})
            elif path.is_file() and included(path.relative_to(source)):
                files.append({
                    "path": path.relative_to(source).as_posix(),
                    "size": path.stat().st_size,
                    "mtime_utc": datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat(),
                    "sha256": digest(path),
                })
        manifest = WORK / f"{label.lower()}-inventory.json"
        manifest.write_text(json.dumps(files, indent=2, ensure_ascii=False), encoding="utf-8")
        archive = WORK / f"{label.lower()}-source.zip"
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as output:
            for item in files:
                if item.get("reparse_point"):
                    continue
                path = source / item["path"]
                output.write(path, f"{label}/{item['path']}")
        with zipfile.ZipFile(archive) as check:
            bad = check.testzip()
            if bad:
                raise RuntimeError(f"CRC failure: {bad}")
        summary["sources"][label] = {
            "path": str(source),
            "files_hashed": len(files),
            "bytes": sum(item.get("size", 0) for item in files),
            "inventory": manifest.name,
            "archive": archive.name,
            "archive_size": archive.stat().st_size,
            "archive_sha256": digest(archive),
        }
    isolated = ROOT / ".work" / "origin-run" / "nde"
    if isolated.exists():
        shutil.rmtree(isolated)
    shutil.copytree(SOURCES["NDE"] / "game", isolated, ignore=shutil.ignore_patterns(".godot", "export", "*.log"))
    (WORK / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(summary, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
