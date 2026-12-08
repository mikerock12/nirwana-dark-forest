from __future__ import annotations

import csv
import hashlib
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def source_for(relative: str) -> tuple[str, str, str, str]:
    if relative.startswith("models/kaykit/"):
        return ("Kay Lousberg / KayKit", "https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/tree/672074b73ba276876a19e8816ecdc5241817ab47", "CC0-1.0", "Modelos GLB; acessórios selecionados/ocultados e armas procedurais no runtime")
    if relative.startswith("models/kenney/"):
        return ("Kenney", "https://kenney.nl/assets/graveyard-kit", "CC0-1.0", "Graveyard Kit 5.0; mirror 9bd1262; colormap aplicado e escala normalizada")
    if relative == "models/creatures/zombie_thin.glb":
        return ("Rosswet Mobile; conversão binascohub", "https://opengameart.org/content/thin-zombie-awake-zombie-asset", "CC-BY-3.0", "Mesh/rig/animações mantidos; textura religada; mirror 5cea9d4")
    if relative == "models/creatures/werewolf.glb":
        return ("byzmod3d; conversão binascohub", "https://opengameart.org/content/low-poly-werewolf", "CC0-1.0", "Mesh estático, escala/animação procedural no jogo; mirror 5cea9d4")
    if relative == "models/animals/rabbit.glb":
        return ("Čestmír Dammer (cdmir); conversão binascohub", "https://opengameart.org/content/rabbit-0", "CC0-1.0", "Materiais reconstruídos; clipes idle/run/jump/sit")
    if relative == "models/animals/boar.glb":
        return ("Teh_Bucket / Saltflower / bloons; conversão binascohub", "https://opengameart.org/content/boar", "CC0-1.0", "Rig e clipes idle/walk/attack")
    if relative == "models/animals/deer.glb":
        return ("CDmir / TinyWorlds; conversão binascohub", "https://opengameart.org/content/old-deer-male", "CC0-1.0", "Old Deer Male; mesh/rig e clipes idle/walk/die")
    if relative.startswith("fonts/"):
        family = "Cinzel" if "Cinzel" in relative else "Inter"
        return ("The Cinzel Project Authors" if family == "Cinzel" else "Inter Project Authors", f"https://github.com/google/fonts/tree/main/ofl/{family.lower()}", "OFL-1.1", "Fonte oficial sem alterações")
    return ("Smells Like Tech", "Arquivo original gerado para Nirwana: Dark Forest", "Direitos reservados; distribuído com o jogo", "Pipeline reproduzível em tools/")


def previous_dates() -> dict[str, str]:
    manifest = ASSETS / "ASSET_MANIFEST.csv"
    if not manifest.exists():
        return {}
    with manifest.open(encoding="utf-8") as stream:
        return {row["path"]: row["acquired"] for row in csv.DictReader(stream)}


def main() -> None:
    dates = previous_dates()
    today = date.today().isoformat()
    rows = []
    for path in sorted(ASSETS.rglob("*")):
        if not path.is_file() or path.suffix in {".import", ".csv", ".txt", ".md", ".translation"}:
            continue
        relative = path.relative_to(ASSETS).as_posix()
        author, url, license_name, changes = source_for(relative)
        rows.append({"path": "assets/" + relative, "author": author, "source": url, "license": license_name, "acquired": dates.get("assets/" + relative, today), "changes": changes, "sha256": sha(path), "bytes": path.stat().st_size})
    with (ASSETS / "ASSET_MANIFEST.csv").open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Manifest: {len(rows)} files, {sum(row['bytes'] for row in rows)} bytes")


if __name__ == "__main__":
    main()
