<#
.SYNOPSIS
  Collects the pilot release (server jar, web client, compose files) into one archive ready to upload.
.DESCRIPTION
  Nothing is uploaded or deployed, and nothing is built unless -BuildServer or -BuildWeb is given (both are
  heavy on a small laptop: run one at a time). Maven runs offline against the project-local repository, so
  nothing is downloaded. The archive never contains secrets: .env is created on the server (deploy/pilot/README.md).
  The script refuses a jar or a web build that is older than the sources it was built from, unless -AllowStale.
.EXAMPLE
  scripts/Package-Pilot.ps1 -BuildServer
  scripts/Package-Pilot.ps1 -BuildWeb
  scripts/Package-Pilot.ps1
#>
param(
    [string]$OutDir,
    [switch]$BuildServer,
    [switch]$BuildWeb,
    [switch]$AllowStale,
    [string]$MavenCommand = 'D:\Buffer\apache-maven-3.9.11\bin\mvn.cmd',
    [string]$Flutter
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'build\pilot' }
if (-not $Flutter) { $Flutter = Join-Path $root '.tools\flutter-sdk-3.47.5\bin\flutter.bat' }
$m2 = Join-Path $root '.tools\m2'

function Get-NewestWrite([string[]]$Paths) {
    $newest = $null
    foreach ($path in $Paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $files = if ((Get-Item -LiteralPath $path).PSIsContainer) {
            Get-ChildItem -LiteralPath $path -Recurse -File -Force
        } else { Get-Item -LiteralPath $path }
        foreach ($file in $files) {
            if ($null -eq $newest -or $file.LastWriteTimeUtc -gt $newest.LastWriteTimeUtc) { $newest = $file }
        }
    }
    return $newest
}

# 1. Optional builds. Each is one heavy command.
if ($BuildServer) {
    if (-not $env:JAVA_HOME -or -not (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
        throw 'Set JAVA_HOME to a supported JDK (21 or 25) before -BuildServer.'
    }
    if (-not (Test-Path -LiteralPath $MavenCommand)) { throw "Maven was not found at $MavenCommand. Pass -MavenCommand." }
    Write-Host 'Building the server (offline, tests skipped)...'
    & $MavenCommand -o "-Dmaven.repo.local=$m2" -f (Join-Path $root 'backend\pom.xml') --batch-mode -DskipTests package
    if ($LASTEXITCODE -ne 0) { throw 'The server build failed.' }
}
if ($BuildWeb) {
    if (-not (Test-Path -LiteralPath $Flutter)) { throw "Flutter was not found at $Flutter. Pass -Flutter." }
    $env:PUB_CACHE = Join-Path $root '.tools\flutter-pub-cache'
    Write-Host 'Building the web client (connected mode, same origin as the server)...'
    Push-Location (Join-Path $root 'mobile')
    try {
        & $Flutter --no-version-check --suppress-analytics build web --release --dart-define=CLINICS_DEMO=false `
            --output=build/web-connected --no-web-resources-cdn --no-wasm-dry-run --no-pub
        if ($LASTEXITCODE -ne 0) { throw 'The web build failed.' }
    } finally { Pop-Location }
}

# 2. Locate and check the inputs.
$jars = @(Get-ChildItem -LiteralPath (Join-Path $root 'backend\target') -Filter 'clinics-backend-*.jar' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notlike '*.original' })
if ($jars.Count -ne 1) { throw "Expected exactly one backend\target\clinics-backend-*.jar, found $($jars.Count). Run with -BuildServer." }
$jar = $jars[0]
$web = Join-Path $root 'mobile\build\web-connected'
foreach ($needed in 'index.html', 'main.dart.js', 'flutter_bootstrap.js') {
    if (-not (Test-Path -LiteralPath (Join-Path $web $needed))) { throw "The web build is missing $needed. Run with -BuildWeb." }
}

# Tests are not in the jar, so only src\main and the pom can make it stale.
$serverSource = Get-NewestWrite @((Join-Path $root 'backend\src\main'), (Join-Path $root 'backend\pom.xml'))
$webSource = Get-NewestWrite @((Join-Path $root 'mobile\lib'), (Join-Path $root 'mobile\web'),
    (Join-Path $root 'mobile\pubspec.yaml'), (Join-Path $root 'packages'))
$webBuilt = Get-Item -LiteralPath (Join-Path $web 'main.dart.js')
$problems = @()
if ($serverSource -and $serverSource.LastWriteTimeUtc -gt $jar.LastWriteTimeUtc) {
    $problems += "The jar ($($jar.LastWriteTime)) is older than $($serverSource.FullName) ($($serverSource.LastWriteTime)). Use -BuildServer."
}
if ($webSource -and $webSource.LastWriteTimeUtc -gt $webBuilt.LastWriteTimeUtc) {
    $problems += "The web build ($($webBuilt.LastWriteTime)) is older than $($webSource.FullName) ($($webSource.LastWriteTime)). Use -BuildWeb."
}
if ($problems.Count -gt 0) {
    if ($AllowStale) { $problems | ForEach-Object { Write-Warning $_ } }
    else { throw ("Stale build:`n  " + ($problems -join "`n  ")) }
}

# 3. Stage the release.
$stage = Join-Path $OutDir 'stage'
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null
Copy-Item -LiteralPath $jar.FullName -Destination (Join-Path $stage 'clinics.jar')
Copy-Item -LiteralPath $web -Destination (Join-Path $stage 'web') -Recurse
Copy-Item -LiteralPath (Join-Path $root 'deploy\pilot\compose.yaml') -Destination $stage
Copy-Item -LiteralPath (Join-Path $root 'deploy\pilot\Caddyfile') -Destination $stage

# Never ship a secret: .env, private keys, key stores.
$secrets = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force |
    Where-Object { $_.Name -match '^\.env' -or $_.Name -match '\.(pem|jks|keystore|p12)$' -or $_.Name -eq 'key.properties' })
if ($secrets.Count -gt 0) { throw ('A secret-looking file is in the release: ' + ($secrets.FullName -join ', ')) }

# A record of what is inside. No secrets.
$commit = 'unknown'; $dirty = 'unknown'
if (Get-Command git -ErrorAction SilentlyContinue) {
    $commit = (& git -C $root rev-parse --short HEAD).Trim()
    $dirty = if (@(& git -C $root status --porcelain).Count -gt 0) { 'yes - uncommitted changes were present' } else { 'no' }
}
@(
    "built:  $([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC"
    "commit: $commit"
    "dirty:  $dirty"
    "jar:    $($jar.Name), written $($jar.LastWriteTimeUtc.ToString('yyyy-MM-dd HH:mm')) UTC"
    "web:    main.dart.js written $($webBuilt.LastWriteTimeUtc.ToString('yyyy-MM-dd HH:mm')) UTC"
) | Set-Content -LiteralPath (Join-Path $stage 'RELEASE.txt') -Encoding ascii

# 4. One compressed archive, so a slow connection uploads a single file.
if (-not (Get-Command tar.exe -ErrorAction SilentlyContinue)) { throw 'tar.exe was not found (Windows 10 and later include it).' }
$archive = Join-Path $OutDir 'clinics-pilot-release.tgz'
if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
& tar.exe -czf $archive -C $stage .
if ($LASTEXITCODE -ne 0) { throw 'tar failed.' }
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath "$archive.sha256" -Value "$hash  clinics-pilot-release.tgz" -Encoding ascii

$megabytes = [Math]::Round((Get-Item -LiteralPath $archive).Length / 1MB, 1)
Write-Host ''
Write-Host "Release:  $archive ($megabytes MB)"
Write-Host "SHA-256:  $hash"
Write-Host "Commit:   $commit   Uncommitted changes: $dirty"
Write-Host 'Nothing was uploaded. Next steps are in deploy/pilot/README.md.'
if ($dirty -like 'yes*') {
    Write-Warning 'The working tree has uncommitted changes. The jar contains whatever was built, not necessarily what is committed.'
}
