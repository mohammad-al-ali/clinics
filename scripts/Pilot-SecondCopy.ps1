<#
Second copy of everything that cannot be recreated (LAUNCH_READINESS criterion 6, phase 4).

Puts into ONE file, encrypted with a passphrase you choose (gpg, AES-256):
  .local\backup-key        private key + passphrase of the database dumps
  .local\android-signing   the signing keys of both apps (lost = installed apps can never be updated)
  .local\release-token     the token CI uses to register a release
  the SSH key of the server and the pinned host key
  the server's .env        (holds CLINICS_SECRET_KEY, needed to read stored secrets after a restore)

Then copy that file somewhere that is NOT this computer (a USB stick, or your own cloud drive) and keep the
passphrase separately, for example on paper. Without the passphrase the file cannot be opened by anyone.

  .\scripts\Pilot-SecondCopy.ps1 -SshKey $env:USERPROFILE\.ssh\clinics_deploy -KnownHosts D:\Projects\Clinics\build\known_hosts_pilot

To open it again (Git Bash):  gpg --decrypt clinics-secrets-DATE.tar.gz.gpg | tar -xzf -
#>
param(
    [string]$SshKey,
    [string]$KnownHosts,
    [string]$HostName = '3.66.126.226',
    [string]$User = 'ubuntu',
    [string]$LocalDir,
    [string]$Out,
    [securestring]$Passphrase,
    [switch]$NoHost
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# In a git worktree the secrets live in the main checkout, not next to this script.
if (-not $LocalDir) {
    $common = & git -C $root rev-parse --path-format=absolute --git-common-dir
    if ($LASTEXITCODE -ne 0) { throw 'Not a git checkout; pass -LocalDir (the .local folder).' }
    $LocalDir = Join-Path (Split-Path -Parent ($common -replace '/', '\')) '.local'
}
if (-not (Test-Path -LiteralPath (Join-Path $LocalDir 'backup-key\backup-private.asc'))) {
    throw "No backup key under $LocalDir. Pass -LocalDir (the .local folder of the main project)."
}
$bash = 'C:\Program Files\Git\bin\bash.exe'
if (-not (Test-Path -LiteralPath $bash)) { throw 'Git for Windows (bash and gpg) was not found.' }
if (-not $Out) {
    $Out = Join-Path $LocalDir ('second-copy\clinics-secrets-{0}.tar.gz.gpg' -f (Get-Date -Format 'yyyyMMdd-HHmm'))
}

function Get-Plain([securestring]$value) {
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($value)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

if (-not $Passphrase) {
    Write-Host 'Choose a passphrase for the copy: at least 12 characters, English letters, digits and signs.'
    Write-Host 'Write it on paper. Without it the copy cannot be opened.'
    $Passphrase = Read-Host -AsSecureString 'Passphrase'
    $again = Read-Host -AsSecureString 'The same passphrase again'
    if ((Get-Plain $Passphrase) -cne (Get-Plain $again)) { throw 'The two passphrases differ. Nothing was written.' }
}
$plain = Get-Plain $Passphrase
if ($plain.Length -lt 12 -or $plain -cnotmatch '^[\x20-\x7E]+$') {
    throw 'The passphrase needs at least 12 characters, English letters, digits and signs only. Nothing was written.'
}

$staging = Join-Path ([IO.Path]::GetTempPath()) ('clinics-copy-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $staging | Out-Null
try {
    foreach ($folder in 'backup-key', 'android-signing', 'release-token') {
        $from = Join-Path $LocalDir $folder
        if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination $staging -Recurse }
        else { Write-Warning "Not found, not copied: $from" }
    }
    if (-not $NoHost) {
        if (-not $SshKey -or -not (Test-Path -LiteralPath $SshKey)) { throw '-SshKey (the server key file) is required.' }
        if (-not $KnownHosts) { $KnownHosts = Join-Path $root 'build\known_hosts_pilot' }
        if (-not (Test-Path -LiteralPath $KnownHosts)) { throw "Pinned host key file not found: $KnownHosts" }
        $ssh = Join-Path $staging 'ssh'
        New-Item -ItemType Directory -Path $ssh | Out-Null
        Copy-Item -LiteralPath $SshKey -Destination $ssh
        if (Test-Path -LiteralPath "$SshKey.pub") { Copy-Item -LiteralPath "$SshKey.pub" -Destination $ssh }
        Copy-Item -LiteralPath $KnownHosts -Destination $ssh
        & scp -i $SshKey -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes `
            -o "UserKnownHostsFile=$KnownHosts" -o ConnectTimeout=25 "$User@${HostName}:clinics/.env" (Join-Path $staging 'server.env')
        if ($LASTEXITCODE -ne 0) { throw 'Could not copy the server .env. Nothing was written.' }
    }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) | Out-Null
    $script = @'
set -euo pipefail
umask 077
IFS= read -r pass
pass="${pass%$'\r'}"
from="$(cygpath -u "$1")"
out="$(cygpath -u "$2")"
home="$(mktemp -d)"
trap 'gpgconf --homedir "$home" --kill all >/dev/null 2>&1 || true; rm -rf "$home"' EXIT
tar -C "$from" -czf - . \
  | gpg --homedir "$home" --batch --quiet --pinentry-mode loopback --no-symkey-cache --passphrase-fd 3 \
        --symmetric --cipher-algo AES256 --output "$out" 3<<< "$pass"
echo 'Opened again to check. Files inside:'
gpg --homedir "$home" --batch --quiet --pinentry-mode loopback --no-symkey-cache --passphrase-fd 3 --decrypt "$out" 3<<< "$pass" \
  | tar -tzf - | grep -v '/$' | sed 's|^\./|  |'
'@
    $scriptFile = Join-Path ([IO.Path]::GetTempPath()) ('clinics-copy-' + [guid]::NewGuid().ToString('N') + '.sh')
    [IO.File]::WriteAllText($scriptFile, ($script -replace "`r", ''), [Text.Encoding]::ASCII)
    try {
        $OutputEncoding = [Text.Encoding]::ASCII
        $plain | & $bash $scriptFile $staging $Out
        if ($LASTEXITCODE -ne 0) { Remove-Item -LiteralPath $Out -ErrorAction SilentlyContinue; throw 'Encryption or check failed.' }
    }
    finally { Remove-Item -LiteralPath $scriptFile -ErrorAction SilentlyContinue }
}
finally {
    $plain = $null
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "Done: $Out" -ForegroundColor Green
Write-Host 'Now copy this file OFF this computer (USB stick or your own cloud drive). Keep the passphrase apart from it.'
