$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root "dist"
$files = Get-ChildItem $dist -File | Where-Object { $_.Name -match '\.(exe|zip|apk)$' }
$lines = $files | Sort-Object Name | ForEach-Object { "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name }
Set-Content -Path (Join-Path $dist "SHA256SUMS.txt") -Value $lines -Encoding utf8
Get-Content (Join-Path $dist "SHA256SUMS.txt")
