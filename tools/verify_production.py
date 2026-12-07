from __future__ import annotations

import argparse
import json
import re
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = "https://softwares.smellsliketech.com.br"
REPOSITORY = "mikerock12/nirwana-dark-forest"
EXPECTED = {
    "nirwana-dark-forest-windows": "NirwanaDarkForest-Setup-x64.exe",
    "nirwana-dark-forest-portable": "NirwanaDarkForest-Windows-x64.zip",
    "nirwana-dark-forest-android": "NirwanaDarkForest-Android-arm64.apk",
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, msg, headers, new_url):
        return None


opener = urllib.request.build_opener(NoRedirect())


def request(url: str) -> tuple[int, str, bytes]:
    req = urllib.request.Request(url, headers={"User-Agent": "NDF-Release-QA", "Accept": "application/vnd.github+json"})
    try:
        with opener.open(req, timeout=45) as response:
            return response.status, response.headers.get("Location", ""), response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.headers.get("Location", ""), error.read()


def main() -> None:
    parser = argparse.ArgumentParser(description="Valida uma versão específica no portal e na release oficial.")
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        raise SystemExit("Semantic version required")
    tag = f"v{args.version}"
    status, _, body = request(f"https://api.github.com/repos/{REPOSITORY}/releases/tags/{tag}")
    if status != 200:
        raise SystemExit(f"Unable to read release {tag}: HTTP {status}: {body[:300]!r}")
    release = json.loads(body)
    assets = {asset["name"]: asset for asset in release.get("assets", [])}
    results = []

    for path in ["/games/", "/games/nirwana-dark-forest/"]:
        status, _, body = request(ORIGIN + path)
        text = body.decode("utf-8", errors="replace")
        contains_game = "Nirwana: Dark Forest" in text
        contains_version = args.version in text
        version_required = path == "/games/"
        results.append({"path": path, "status": status, "containsGame": contains_game, "containsVersion": contains_version, "ok": status == 200 and contains_game and (contains_version or not version_required)})

    for name, filename in EXPECTED.items():
        asset = assets.get(filename, {})
        expected_url = f"https://github.com/{REPOSITORY}/releases/download/{tag}/{filename}"
        expected_digest = str(asset.get("digest", "")).removeprefix("sha256:")
        status, _, body = request(ORIGIN + "/api/games/releases/" + name)
        data = json.loads(body) if body else {}
        version_matches = data.get("version") == tag
        name_matches = data.get("name") == filename
        hash_matches = bool(expected_digest) and data.get("sha256") == expected_digest
        size_matches = isinstance(asset.get("size"), int) and data.get("size") == asset["size"]
        results.append({"api": name, "status": status, "version": data.get("version"), "nameMatches": name_matches, "hashMatches": hash_matches, "sizeMatches": size_matches, "bytes": data.get("size"), "ok": status == 200 and version_matches and name_matches and hash_matches and size_matches})
        status, location, _ = request(ORIGIN + "/download/games/" + name)
        official_target = location == expected_url and asset.get("browser_download_url") == expected_url
        results.append({"download": name, "status": status, "officialTarget": official_target, "ok": status == 302 and official_target})

    status, _, _ = request(ORIGIN + "/server/download")
    results.append({"path": "/server/download", "status": status, "privatePreserved": status == 401, "ok": status == 401})
    report = {"version": tag, "release": release.get("html_url"), "results": results, "passed": all(item["ok"] for item in results)}
    (ROOT / "reports").mkdir(exist_ok=True)
    (ROOT / "reports" / "production.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(report, indent=2, ensure_ascii=False))
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
