<#
.SYNOPSIS
    Creates the key that signs every release of an Android app (docs/RELEASES.md).

.DESCRIPTION
    Android installs an update only when it is signed with the same key as the installed app. If this key is
    lost, nobody can update: everyone must uninstall and reinstall. So this script:
      1. creates the key once per app, with random passwords, in .local\android-signing (never committed);
      2. writes the four values CI needs to .local\android-signing\<app>-ci-secrets.txt;
      3. optionally uploads them as GitHub Actions secrets (-SetGitHubSecrets);
      4. never prints a secret to the screen.

    The two apps use separate keys and separate secret names:
      clinics (the doctors' app)  ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
      admin   (the owner's app)   ADMIN_ANDROID_KEYSTORE_BASE64, ADMIN_ANDROID_KEYSTORE_PASSWORD, ADMIN_ANDROID_KEY_ALIAS, ADMIN_ANDROID_KEY_PASSWORD

    Run it once per app. Then copy the folder .local\android-signing somewhere safe outside this computer (a
    password manager or an encrypted drive). That copy is the only backup.

.PARAMETER App
    Which app the key is for: clinics (default) or admin.

.PARAMETER SetGitHubSecrets
    Upload the four values to the GitHub repository with the gh CLI (it must be signed in).

.PARAMETER Repository
    owner/name of the GitHub repository for -SetGitHubSecrets.

.EXAMPLE
    .\scripts\New-AndroidKeystore.ps1 -App clinics -SetGitHubSecrets
#>
param(
    [ValidateSet('clinics', 'admin')][string]$App = 'clinics',
    [switch]$SetGitHubSecrets,
    [string]$Repository = 'mohammad-al-ali/clinics'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$folder = Join-Path $root '.local\android-signing'
$store = Join-Path $folder "$App-release.jks"
$values = Join-Path $folder "$App-ci-secrets.txt"
$prefix = if ($App -eq 'admin') { 'ADMIN_' } else { '' }
$subject = if ($App -eq 'admin') { 'CN=Clinics Admin, O=Clinics, C=SY' } else { 'CN=Clinics, O=Clinics, C=SY' }

if (Test-Path -LiteralPath $store) {
    throw "A key already exists at $store. Creating another would break updates for installed apps. Stop here, or move the old one away on purpose."
}
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool) { throw 'keytool was not found. Install a JDK (17 or newer) and open a new PowerShell.' }
if ($SetGitHubSecrets -and -not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'gh (GitHub CLI) was not found.' }

function New-Secret {
    $bytes = New-Object byte[] 24
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    # Letters and digits only, so the value survives CI masking rules.
    ([Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'x').Substring(0, 24)
}

New-Item -ItemType Directory -Force -Path $folder | Out-Null
$storePassword = New-Secret
# A PKCS12 key store (the default since JDK 9) has one password for the store and the key. Android's
# build reads both from key.properties, so they must be equal or signing fails.
$keyPassword = $storePassword
$alias = $App

& $keytool -genkeypair -keystore $store -alias $alias -keyalg RSA -keysize 2048 -validity 10950 -storetype PKCS12 `
    -storepass $storePassword -dname $subject | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }

$base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($store))
@"
${prefix}ANDROID_KEYSTORE_BASE64=$base64
${prefix}ANDROID_KEYSTORE_PASSWORD=$storePassword
${prefix}ANDROID_KEY_ALIAS=$alias
${prefix}ANDROID_KEY_PASSWORD=$keyPassword
"@ | Set-Content -LiteralPath $values -Encoding ascii

Write-Host ''
Write-Host "The $App signing key was created. Nothing secret was shown on screen." -ForegroundColor Green
Write-Host "  Key file : $store"
Write-Host "  Values   : $values  (open it yourself; do not paste it in any chat)"

if ($SetGitHubSecrets) {
    & gh secret set --repo $Repository --env-file $values | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'gh secret set failed. The key exists locally; upload the four values by hand.' }
    Write-Host "  GitHub   : four secrets set on $Repository ($($prefix)ANDROID_*)" -ForegroundColor Green
}

Write-Host ''
Write-Host 'Next:' -ForegroundColor Cyan
if (-not $SetGitHubSecrets) {
    Write-Host '  1. Add the four names in that file as GitHub Actions secrets (Settings > Secrets and variables > Actions).'
}
Write-Host '  Copy the folder .local\android-signing to a safe place outside this computer.'
Write-Host '  If you lose it, installed apps can never be updated.'
