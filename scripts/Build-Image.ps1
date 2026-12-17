<#
.SYNOPSIS
  Builds the web client against the server and then the container image (Dockerfile at the repository root).
.DESCRIPTION
  Needs Docker on this machine. The server is built inside the image; the web client is built here with the
  repository's Flutter, so nothing is downloaded twice. Nothing is pushed anywhere.
#>
param(
    [string]$Tag = 'clinics:local',
    [string]$Flutter = (Join-Path $PSScriptRoot '..\.tools\flutter-sdk-3.47.5\bin\flutter.bat')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker is not installed on this machine.' }
$env:PUB_CACHE = Join-Path $root '.tools\flutter-pub-cache'
Push-Location (Join-Path $root 'mobile')
try {
    & $Flutter --no-version-check --suppress-analytics build web --release --dart-define=CLINICS_DEMO=false `
        --output=build/web-connected --no-web-resources-cdn --no-wasm-dry-run --no-pub
    if ($LASTEXITCODE -ne 0) { throw 'The web build failed.' }
} finally { Pop-Location }
docker build --tag $Tag $root
if ($LASTEXITCODE -ne 0) { throw 'The image build failed.' }
Write-Host "Built $Tag. Run it with the variables in deploy/image/README.md."
