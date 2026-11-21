<#
.SYNOPSIS
    Creates the key that signs every release of the Android app (docs/RELEASES.md).

.DESCRIPTION
    Android installs an update only when it is signed with the same key as the installed app. If this key is
    lost, nobody can update: everyone must uninstall and reinstall. So this script:
      1. creates the key once, with random passwords, in .local\android-signing (never committed);
      2. writes the four values GitLab needs to .local\android-signing\gitlab-variables.txt;
      3. never prints a secret to the screen.

    Run it once. Then:
      - add the four variables in GitLab: Settings > CI/CD > Variables (Protected, and Masked where allowed);
      - copy the folder .local\android-signing somewhere safe outside this computer (a password manager or
        an encrypted drive). That copy is the only backup.

.EXAMPLE
    .\scripts\New-AndroidKeystore.ps1
#>
$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$folder = Join-Path $repository '.local\android-signing'
$store = Join-Path $folder 'clinics-release.jks'
$variables = Join-Path $folder 'gitlab-variables.txt'

if (Test-Path -LiteralPath $store) {
    throw "A key already exists at $store. Creating another would break updates for installed apps. Stop here, or move the old one away on purpose."
}
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool) { throw 'keytool was not found. Install a JDK (17 or newer) and open a new PowerShell.' }

function New-Secret {
    $bytes = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    # Letters and digits only, so the value survives GitLab's masking rules.
    ([Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'x').Substring(0, 24)
}

New-Item -ItemType Directory -Force -Path $folder | Out-Null
$storePassword = New-Secret
$keyPassword = New-Secret
$alias = 'clinics'

& $keytool -genkeypair -keystore $store -alias $alias -keyalg RSA -keysize 2048 -validity 10950 `
    -storepass $storePassword -keypass $keyPassword -dname 'CN=Clinics, O=Clinics, C=SY' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }

$base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($store))
@"
ANDROID_KEYSTORE_BASE64=$base64
ANDROID_KEYSTORE_PASSWORD=$storePassword
ANDROID_KEY_ALIAS=$alias
ANDROID_KEY_PASSWORD=$keyPassword
"@ | Set-Content -LiteralPath $variables -Encoding ascii

Write-Host ''
Write-Host 'The signing key was created. Nothing secret was shown on screen.' -ForegroundColor Green
Write-Host "  Key file : $store"
Write-Host "  Values   : $variables  (open it yourself; do not paste it in any chat)"
Write-Host ''
Write-Host 'Next:' -ForegroundColor Cyan
Write-Host '  1. GitLab > the project > Settings > CI/CD > Variables: add the four names in that file,'
Write-Host '     each with its value, Protected on, and Masked on for the three that allow it.'
Write-Host '  2. Copy the folder .local\android-signing to a safe place outside this computer.'
Write-Host '     If you lose it, installed apps can never be updated.'
