from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT.parent
DRIVE = Path(r"G:\Meu Drive\Backups") / "Nirwana - Dark Forest"
FOLDERS = ["01 - Codigo Fonte", "02 - Projetos Originais", "03 - Builds Windows", "04 - Builds Android", "05 - Assets e Modelos 3D", "06 - Documentacao", "07 - Backups Versionados", "08 - Relatorios de Testes", "09 - Recursos Privados"]
SKIP = {".git", ".godot", ".work", "dist", "reports", "node_modules", ".wrangler", "Library", "Temp", "obj", "bin", "Logs", "UserSettings", ".vs", ".idea", ".vscode"}
PRIVATE_SUFFIXES = {".keystore", ".jks", ".p12", ".pfx", ".key", ".pem", ".dpapi"}
OFFICIAL = ["NirwanaDarkForest-Setup-x64.exe", "NirwanaDarkForest-Windows-x64.zip", "NirwanaDarkForest-Android-arm64.apk"]


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def write_zip(destination: Path, files: list[tuple[Path, str]]) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(prefix="ndf-archive-", suffix=".zip", dir=ROOT / ".work", delete=False) as stream:
        temporary = Path(stream.name)
    try:
        with zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for path, name in files:
                if not path.is_file():
                    continue
                if path.suffix.lower() in PRIVATE_SUFFIXES or path.name in {".env", ".dev.vars", "export_credentials.cfg"}:
                    raise RuntimeError(f"Sensitive file refused: {path}")
                archive.write(path, name)
        with zipfile.ZipFile(temporary) as archive:
            bad = archive.testzip()
            if bad:
                raise RuntimeError(f"CRC failure in {temporary}: {bad}")
        shutil.copy2(temporary, destination)
        if sha(temporary) != sha(destination):
            raise RuntimeError(f"Drive archive hash mismatch: {destination}")
    finally:
        temporary.unlink(missing_ok=True)


def zip_tree(destination: Path, source: Path, tracked_only: bool = False) -> None:
    if tracked_only:
        names = [name for name in subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0") if name]
        files = [(ROOT / name, name) for name in names]
    else:
        files = [(p, p.relative_to(source).as_posix()) for p in source.rglob("*") if p.is_file() and not any(part in SKIP for part in p.relative_to(source).parts)]
    write_zip(destination, files)


def verify_official_assets(release: Path) -> None:
    checksums = {}
    for line in (release / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines():
        digest, name = line.split(maxsplit=1)
        checksums[name.lstrip("*")] = digest
    for name in OFFICIAL + ["SHA256SUMS.txt"]:
        if not (release / name).is_file():
            raise RuntimeError(f"Official release asset missing: {name}")
    if set(checksums) != set(OFFICIAL):
        raise RuntimeError(f"Unexpected release checksum coverage: {sorted(checksums)}")
    for name in OFFICIAL:
        if sha(release / name) != checksums[name]:
            raise RuntimeError(f"Official release hash mismatch: {name}")


def main() -> None:
    release = ROOT / ".work" / "release-download"
    verify_official_assets(release)
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT).decode().strip()
    branch = subprocess.check_output(["git", "branch", "--show-current"], cwd=ROOT).decode().strip()
    if branch != "main":
        raise RuntimeError("Backup final deve ser criado a partir de main")
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    match = re.search(r'config/version="([^"]+)"', project)
    if not match:
        raise RuntimeError("Project version not found")
    version = match.group(1)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%SZ")
    versioned = DRIVE / "07 - Backups Versionados" / f"v{version}-{stamp}-{commit[:10]}"
    for name in FOLDERS:
        (DRIVE / name).mkdir(parents=True, exist_ok=True)
    versioned.mkdir(parents=True, exist_ok=False)
    source_zip = DRIVE / "01 - Codigo Fonte" / "nirwana-dark-forest-source.zip"
    zip_tree(source_zip, ROOT, tracked_only=True)
    bundle = DRIVE / "01 - Codigo Fonte" / "historico.bundle"
    local_bundle = ROOT / ".work" / f"historico-{stamp}.bundle"
    subprocess.run(["git", "bundle", "create", str(local_bundle), "--all"], cwd=ROOT, check=True)
    shutil.copy2(local_bundle, bundle)
    if sha(local_bundle) != sha(bundle):
        raise RuntimeError("Drive Git bundle hash mismatch")
    zip_tree(DRIVE / "05 - Assets e Modelos 3D" / "assets-completos.zip", ROOT / "assets")
    for original, label in [(BASE / "DarkEvilGore", "DarkEvilGore"), (BASE / "NirwanaDarkExtermination", "NirwanaDarkExtermination")]:
        zip_tree(DRIVE / "02 - Projetos Originais" / f"{label}.zip", original)
    for name in OFFICIAL[:2]:
        shutil.copy2(release / name, DRIVE / "03 - Builds Windows" / name)
    shutil.copy2(release / OFFICIAL[2], DRIVE / "04 - Builds Android" / OFFICIAL[2])
    shutil.copy2(release / "SHA256SUMS.txt", DRIVE / "04 - Builds Android" / "SHA256SUMS.txt")
    # Every earlier official release kept in .work/release-vX.Y.Z is preserved under "Anteriores".
    for previous in sorted((ROOT / ".work").glob("release-v*")):
        label = previous.name.removeprefix("release-")
        if not previous.is_dir() or label == f"v{version}":
            continue
        verify_official_assets(previous)
        for name in OFFICIAL[:2]:
            destination = DRIVE / "03 - Builds Windows" / "Anteriores" / label / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(previous / name, destination)
        destination = DRIVE / "04 - Builds Android" / "Anteriores" / label
        destination.mkdir(parents=True, exist_ok=True)
        shutil.copy2(previous / OFFICIAL[2], destination / OFFICIAL[2])
        shutil.copy2(previous / "SHA256SUMS.txt", destination / "SHA256SUMS.txt")
    docs_zip = DRIVE / "06 - Documentacao" / "documentacao.zip"
    documents = [(path, path.relative_to(ROOT).as_posix()) for path in (ROOT / "docs").rglob("*") if path.is_file()]
    documents += [(ROOT / name, name) for name in ["README.md", "CHANGELOG.md", "ROADMAP.md", "SECURITY.md", "LICENSE"]]
    documents += [(BASE / "NIRWANA_DARK_FOREST_MASTER.md", "docs/NIRWANA_DARK_FOREST_MASTER.md")]
    write_zip(docs_zip, documents)
    reports_zip = DRIVE / "08 - Relatorios de Testes" / "relatorios-e-capturas.zip"
    zip_tree(reports_zip, ROOT / "reports")
    private_source = ROOT / ".work" / "backup-private" / "nirwana-signing.ndfenc"
    if not private_source.is_file():
        raise RuntimeError("Encrypted signing backup missing")
    shutil.copy2(private_source, DRIVE / "09 - Recursos Privados" / "nirwana-signing.ndfenc")
    for name in FOLDERS[:6] + FOLDERS[7:]:
        shutil.copytree(DRIVE / name, versioned / name, dirs_exist_ok=True)
    files = []
    for path in sorted(DRIVE.rglob("*")):
        if path.is_file() and path.name not in {"manifesto.json", "RESTORE_TEST.json"}:
            files.append({"path": path.relative_to(DRIVE).as_posix(), "bytes": path.stat().st_size, "sha256": sha(path)})
    manifest = {"product": "Nirwana: Dark Forest", "version": version, "commit": commit, "createdUtc": datetime.now(timezone.utc).isoformat(), "cacheDirectoriesExcluded": sorted(SKIP), "files": files}
    (DRIVE / "manifesto.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")

    with tempfile.TemporaryDirectory(prefix="restore-", dir=ROOT / ".work") as temporary:
        target = Path(temporary)
        restored_files = target / "files"
        for item in files:
            source = DRIVE / item["path"]
            restored = restored_files / item["path"]
            restored.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, restored)
            if restored.stat().st_size != item["bytes"] or sha(restored) != item["sha256"]:
                raise RuntimeError(f"Restored hash mismatch: {item['path']}")
        for archive in DRIVE.rglob("*.zip"):
            with zipfile.ZipFile(archive) as source:
                bad = source.testzip()
                if bad:
                    raise RuntimeError(f"CRC restore failure: {archive}: {bad}")
        restored_source = target / "restored-source"
        with zipfile.ZipFile(source_zip) as archive:
            archive.extractall(restored_source)
        clone = target / "git-restore"
        subprocess.run(["git", "clone", str(bundle), str(clone)], check=True, capture_output=True, env={**os.environ, "GIT_LFS_SKIP_SMUDGE": "1"})
        restored_commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=clone).decode().strip()
        if restored_commit != commit:
            raise RuntimeError(f"Git restore mismatch: {restored_commit} != {commit}")
        subprocess.run(["git", "fsck", "--full"], cwd=clone, check=True, capture_output=True)
        import_attempts = 0
        for arguments in [["--headless", "--path", str(restored_source), "--import"], ["--headless", "--path", str(restored_source), "--script", "res://tests/domain_qa.gd"], ["--headless", "--path", str(restored_source), "--fixed-fps", "60", "--script", "res://tests/integration_qa.gd"]]:
            for attempt in range(2):
                completed = subprocess.run(["godot", *arguments], check=False, capture_output=True, text=True, timeout=300)
                if "--import" in arguments:
                    import_attempts += 1
                output = completed.stdout + completed.stderr
                if completed.returncode == 0 and "SCRIPT ERROR" not in output and "ERROR:" not in output:
                    break
                if "--import" not in arguments or attempt == 1:
                    raise RuntimeError(f"Restored Godot validation failed (exit {completed.returncode}): {arguments}\n{output}")
                print(f"Retrying restored Godot import after exit {completed.returncode}; first output preserved below.\n{output}")

    restore_report = {"commit": commit, "version": version, "filesHashVerified": len(files), "zipCrc": True, "gitClone": True, "gitFsck": True, "restoredProjectImport": True, "importAttempts": import_attempts, "restoredDomainTests": True, "restoredIntegrationTests": True, "localMirrorReadback": True, "remoteCloudReadback": False, "restoredUtc": datetime.now(timezone.utc).isoformat()}
    (DRIVE / "RESTORE_TEST.json").write_text(json.dumps(restore_report, indent=2), encoding="utf-8")
    print(json.dumps({"drive": str(DRIVE), "versioned": versioned.name, "commit": commit, "files": len(files), "bytes": sum(item["bytes"] for item in files), "restore": True, "remoteCloudReadback": False}, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
