from __future__ import annotations

import argparse
import re
from datetime import datetime
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--root", required=True)
parser.add_argument("--version", required=True)
parser.add_argument("--date", default=datetime.now().strftime("%Y-%m-%d"))
parser.add_argument("--screenshot-version")
args = parser.parse_args()
if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
    raise SystemExit("Semantic version required")
path = Path(args.root) / "site" / "games-catalog.mjs"
text = path.read_text(encoding="utf-8")
start = text.find("id: 'nirwana-dark-forest'")
if start < 0:
    raise SystemExit("Nirwana entry not found")
end = text.find("\n];", start)
if end < 0:
    raise SystemExit("Nirwana entry boundary not found")
block = text[start:end]
block = re.sub(r"version: '[^']+'", f"version: '{args.version}'", block, count=1)
if args.screenshot_version:
    if not re.fullmatch(r"\d+\.\d+\.\d+", args.screenshot_version):
        raise SystemExit("Semantic screenshot version required")
    block = re.sub(r"screenshotVersion: '[^']+'", f"screenshotVersion: '{args.screenshot_version}'", block, count=1)
block = re.sub(r"releaseDate: '[^']+'", f"releaseDate: '{args.date}'", block, count=1)
block = re.sub(r"Publicado em \d{2}/\d{2}/\d{4}", "Publicado em " + datetime.strptime(args.date, "%Y-%m-%d").strftime("%d/%m/%Y"), block)
block = re.sub(r"note: 'Versão [^']+'", f"note: 'Versão {args.version}: atualização publicada após testes, CI, release e verificação de integridade. Consulte o changelog e a matriz de QA no repositório; testes físicos permanecem separados.'", block, count=1)
path.write_text(text[:start] + block + text[end:], encoding="utf-8")
test_path = Path(args.root) / "tests" / "games.test.mjs"
if test_path.is_file():
    test_text = test_path.read_text(encoding="utf-8")
    test_start = test_text.find("test('Nirwana: Dark Forest")
    test_end = test_text.find("\ntest(", test_start + 10)
    if test_start < 0 or test_end < 0:
        raise SystemExit("Nirwana test boundary not found")
    test_block = re.sub(r"assert\.equal\(game\.version, '[^']+'\)", f"assert.equal(game.version, '{args.version}')", test_text[test_start:test_end], count=1)
    test_path.write_text(test_text[:test_start] + test_block + test_text[test_end:], encoding="utf-8")
print(f"Portal updated to {args.version}")
