param(
  [string]$DefaultServerUrl = "ws://127.0.0.1:8080",
  [string]$DefaultHealthUrl = "http://127.0.0.1:8080/health"
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$godotDir = Join-Path $repoRoot "godot"
$webDir = Join-Path $repoRoot "web"
$indexOut = Join-Path $webDir "index.html"

if (-not (Get-Command godot_console -ErrorAction SilentlyContinue)) {
  throw "No se encontro godot_console en el PATH."
}

New-Item -ItemType Directory -Path $webDir -Force | Out-Null

# Clean stale export artifacts while keeping directory intact
Get-ChildItem -Path $webDir -File | Remove-Item -Force

Write-Host "Exportando cliente Godot Web (single-threaded) a $webDir ..."
godot_console --headless --path $godotDir --export-release "Web" $indexOut
if ($LASTEXITCODE -ne 0) {
  throw "Fallo la exportacion Web de Godot (codigo $LASTEXITCODE)."
}

# Stamp content hash of index.pck into index.html to guarantee mobile browsers bypass stale .pck cache
$pckPath = Join-Path $webDir "index.pck"
$pckHash = (Get-FileHash -Path $pckPath -Algorithm SHA256).Hash.Substring(0, 10).ToLowerInvariant()
$htmlContent = Get-Content -Path $indexOut -Raw -Encoding UTF8
$htmlContent = $htmlContent.Replace("__PCK_VERSION__", $pckHash)
[System.IO.File]::WriteAllText($indexOut, $htmlContent, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Cache-buster aplicado a index.pck: ?v=$pckHash"

# Local default config.js (overwritten by Render Static Site buildCommand in production)
$configJs = @"
window.ACID_TRIP_CONFIG = {
  serverUrl: "$DefaultServerUrl",
  healthUrl: "$DefaultHealthUrl"
};
"@
Set-Content -Path (Join-Path $webDir "config.js") -Value $configJs -Encoding UTF8

Write-Host ""
Write-Host "Exportacion Web completada:"
Get-ChildItem -Path $webDir -File |
  Select-Object Name, @{Name="MB"; Expression={[math]::Round($_.Length / 1MB, 2)}} |
  Format-Table -AutoSize
