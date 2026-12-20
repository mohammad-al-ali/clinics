<#
.SYNOPSIS
    Creates the secret that lets CI register a new app release on the server as STAGED (docs/RELEASES.md,
    "Registering a release from CI").

.DESCRIPTION
    CI sends this token in the header X-Release-Token to POST /api/app/releases after it has uploaded an APK. The server
    keeps only the SHA-256 of the token, so a copy of the server's settings cannot register releases. The token can add
    STAGED releases and nothing else: it cannot publish, pause, revoke or make anything mandatory.

    This script:
      1. makes 32 random bytes (256 bits) with the operating system's cryptographic random generator;
      2. writes the token (base64url) to .local\release-token\token.txt and its SHA-256 (64 hex characters) to
         .local\release-token\token.sha256.txt;
      3. never prints either value, and never overwrites an existing token (that would break CI until it is updated).

    token.txt           -> the GitHub Actions secret RELEASE_REGISTER_TOKEN
    token.sha256.txt    -> the server variable CLINICS_RELEASE_TOKEN_SHA256

    Keep a copy of token.txt in a password manager. Do not paste either value in any chat or commit them: .local is ignored by git.
    To rotate: move the folder away on purpose, run the script again, and update both places.

.EXAMPLE
    .\scripts\New-ReleaseToken.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$folder = Join-Path $root '.local\release-token'
$tokenFile = Join-Path $folder 'token.txt'
$hashFile = Join-Path $folder 'token.sha256.txt'

if ((Test-Path -LiteralPath $tokenFile) -or (Test-Path -LiteralPath $hashFile)) {
    throw "A release token already exists in $folder. Replacing it would break CI until both places are updated. Stop here, or move the folder away on purpose."
}

$bytes = New-Object byte[] 32
$random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $random.GetBytes($bytes) } finally { $random.Dispose() }

# base64url without padding: safe in a header and in a shell
$token = [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')

# The server hashes the token exactly as sent: UTF-8 bytes of the text, SHA-256, lower-case hex.
$sha = [System.Security.Cryptography.SHA256]::Create()
try { $digest = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($token)) } finally { $sha.Dispose() }
$hash = ([System.BitConverter]::ToString($digest) -replace '-', '').ToLowerInvariant()

New-Item -ItemType Directory -Force -Path $folder | Out-Null
[System.IO.File]::WriteAllText($tokenFile, $token, (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText($hashFile, $hash, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ''
Write-Host 'The release token was created. Nothing secret was shown on screen.' -ForegroundColor Green
Write-Host "  Token  : $tokenFile"
Write-Host '           -> GitHub Actions secret RELEASE_REGISTER_TOKEN (Settings > Secrets and variables > Actions)'
Write-Host "  SHA-256: $hashFile"
Write-Host '           -> server variable CLINICS_RELEASE_TOKEN_SHA256 (the server never needs the token itself)'
Write-Host ''
Write-Host 'Next:' -ForegroundColor Cyan
Write-Host '  1. Set both values (open the files yourself; do not paste them in any chat).'
Write-Host '  2. Restart the server. Until CLINICS_RELEASE_TOKEN_SHA256 is set the route answers 404.'
Write-Host '  3. Keep a copy of token.txt in a password manager.'
