<#
.SYNOPSIS
    Runs the pilot database backups from this machine (deploy/pilot/README.md, "Backups").

.DESCRIPTION
    The pilot host dumps its database every night, compresses it and encrypts it with a PUBLIC key. The private
    key lives only on the machine that runs this script (folder .local\backup-key, never committed). Actions:

      NewKey  Create the key pair and its random passphrase once. Writes nothing to the host.
      Setup   Install the public key, the two scripts and the nightly cron job on the host (idempotent).
      Run     Take a backup now.
      Pull    Copy the encrypted dumps that are not yet here to .local\backups (the off-instance copy),
              and check each against the host's checksum list.
      Drill   Restore the newest dump into a scratch database on the host, count the rows, print the timing.
              The private key travels over the SSH connection and is wiped from the host at exit.
      Status  Show the last backup's name, size and age (no data).

    Copy .local\backup-key and .local\backups somewhere safe OUTSIDE this computer, and keep the private key
    apart from the dumps: together they open everything.

.EXAMPLE
    .\scripts\Pilot-Backup.ps1 -Action NewKey
    .\scripts\Pilot-Backup.ps1 -Action Setup -SshKey C:\Users\me\Downloads\clinics-pilot-key.pem
#>
param(
    [Parameter(Mandatory)][ValidateSet('NewKey', 'Setup', 'Run', 'Pull', 'Drill', 'Status')][string]$Action,
    [string]$SshKey,
    [string]$HostName = '3.66.126.226',
    [string]$User = 'ubuntu',
    [string]$KnownHosts,
    [string]$KeyDir,
    [string]$Destination
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $KeyDir) { $KeyDir = Join-Path $root '.local\backup-key' }
if (-not $Destination) { $Destination = Join-Path $root '.local\backups' }
if (-not $KnownHosts) { $KnownHosts = Join-Path $root 'build\known_hosts_pilot' }
$backupDir = Join-Path $root 'deploy\pilot\backup'

function Find-Gpg {
    $gpg = (Get-Command gpg -ErrorAction SilentlyContinue).Source
    if ($gpg) { return $gpg }
    foreach ($candidate in @('C:\Program Files\Git\usr\bin\gpg.exe', 'C:\Program Files (x86)\GnuPG\bin\gpg.exe')) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    throw 'gpg was not found. Git for Windows ships one in C:\Program Files\Git\usr\bin.'
}

function Get-SshOptions {
    if (-not $SshKey) { throw '-SshKey (the path of the host key file) is required for this action.' }
    if (-not (Test-Path -LiteralPath $SshKey)) { throw "SSH key file not found: $SshKey" }
    if (-not (Test-Path -LiteralPath $KnownHosts)) {
        throw "Pinned host key file not found: $KnownHosts. Create it from the host key you verified (ssh-keyscan -t ed25519 $HostName), so a wrong server is refused."
    }
    @('-i', $SshKey, '-o', 'BatchMode=yes', '-o', 'IdentitiesOnly=yes', '-o', 'StrictHostKeyChecking=yes',
        '-o', "UserKnownHostsFile=$KnownHosts", '-o', 'ConnectTimeout=25')
}
function Invoke-Remote([string]$Command) {
    $options = Get-SshOptions
    # Windows PowerShell 5.1 strips double quotes from native arguments, so the command travels on standard input.
    # It also turns anything a native program writes to stderr into a terminating error under 'Stop'; the exit code
    # decides instead, and stderr is shown as plain text.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        # PowerShell ends what it pipes with CR LF; the trailing comment keeps that CR from becoming part of the last command.
        (($Command -replace "`r", '') + "`n#") | & ssh @options "$User@$HostName" 'bash -s' 2>&1 | ForEach-Object { Write-Host $_.ToString() }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($code -ne 0) { throw "The remote command failed (exit $code)." }
}

switch ($Action) {
    'NewKey' {
        # gpg-agent of Git for Windows only starts from Git's own bash, so the key is made by a bash script.
        $bash = 'C:\Program Files\Git\bin\bash.exe'
        if (-not (Test-Path -LiteralPath $bash)) { throw 'Git for Windows bash was not found.' }
        $script = ($backupDir -replace '\\', '/') + '/new-key.sh'
        $out = $KeyDir -replace '\\', '/'
        & $bash $script $out
        if ($LASTEXITCODE -ne 0) { throw 'The key was not created.' }
        Write-Host "Folder: $KeyDir  (backup-private.asc and passphrase.txt are the secrets)" -ForegroundColor Green
        Write-Host 'Copy the folder to a safe place OUTSIDE this computer. Without it no dump can ever be read.' -ForegroundColor Cyan
    }
    'Setup' {
        foreach ($f in 'backup-public.asc', 'fingerprint.txt') {
            if (-not (Test-Path -LiteralPath (Join-Path $KeyDir $f))) { throw "Run -Action NewKey first ($f is missing in $KeyDir)." }
        }
        $options = Get-SshOptions
        Invoke-Remote 'mkdir -p ~/clinics/backup/dumps ~/clinics/backup/gnupg && chmod 700 ~/clinics/backup ~/clinics/backup/dumps ~/clinics/backup/gnupg'
        $files = @(
            (Join-Path $KeyDir 'backup-public.asc'),
            (Join-Path $KeyDir 'fingerprint.txt'),
            (Join-Path $backupDir 'backup.sh'),
            (Join-Path $backupDir 'restore-drill.sh'))
        & scp @options @files "$User@${HostName}:clinics/backup/"
        if ($LASTEXITCODE -ne 0) { throw 'scp failed.' }
        $remote = @'
set -eu
cd ~/clinics/backup
mv -f fingerprint.txt recipient.txt
sed -i 's/\r$//' backup.sh restore-drill.sh recipient.txt backup-public.asc
chmod 700 backup.sh restore-drill.sh; chmod 600 recipient.txt backup-public.asc
gpg --homedir gnupg --batch --import backup-public.asc 2>&1 | grep -E 'imported|unchanged|processed' || true
echo "public keys in the keyring: $(gpg --homedir gnupg --list-keys --with-colons | grep -c '^pub')"
if gpg --homedir gnupg --list-secret-keys --with-colons | grep -q '^sec'; then echo 'ERROR: a private key is on this host' >&2; exit 1; fi
echo 'no private key on this host: ok'
line='30 2 * * * /bin/bash $HOME/clinics/backup/backup.sh >> $HOME/clinics/backup/backup.log 2>&1'
# With alerts installed (scripts/Pilot-Alerts.ps1) the nightly line runs through alerts.sh; keep it that way.
if crontab -l 2>/dev/null | grep -q 'clinics/backup/alerts\.sh backup'; then
  line='30 2 * * * /bin/bash $HOME/clinics/backup/alerts.sh backup >> $HOME/clinics/backup/backup.log 2>&1'
fi
( crontab -l 2>/dev/null | grep -v -E 'clinics/backup/(backup\.sh|alerts\.sh backup)' || true; echo "$line" ) | crontab -
echo "cron entries: $(crontab -l | grep -c -E 'clinics/backup/(backup\.sh|alerts\.sh backup)' || true)"
'@
        # The here-string has Windows line endings; a carriage return inside the cron line would break it.
        ($remote -replace "`r", '') | & ssh @options "$User@$HostName" 'bash -s'
        if ($LASTEXITCODE -ne 0) { throw 'The remote setup failed.' }
    }
    'Run' { Invoke-Remote 'bash ~/clinics/backup/backup.sh < /dev/null' }  # the command list is on stdin; docker would swallow it
    'Status' { Invoke-Remote 'cat ~/clinics/backup/last-backup.txt; ls -1 ~/clinics/backup/dumps | wc -l | sed "s/^/dumps on the host: /"; df -h / | tail -n 1' }
    'Pull' {
        New-Item -ItemType Directory -Force -Path $Destination | Out-Null
        $options = Get-SshOptions
        $names = & ssh @options "$User@$HostName" 'ls -1 ~/clinics/backup/dumps' | Where-Object { $_ -like 'clinics-*.sql.gz.gpg' }
        $sums = & ssh @options "$User@$HostName" 'cat ~/clinics/backup/checksums.txt'
        $copied = 0
        foreach ($name in $names) {
            $target = Join-Path $Destination $name
            if (Test-Path -LiteralPath $target) { continue }
            & scp @options "$User@${HostName}:clinics/backup/dumps/$name" $target
            if ($LASTEXITCODE -ne 0) { throw "scp failed for $name." }
            $expected = ($sums | Where-Object { $_ -like "*  $name" } | Select-Object -First 1)
            $actual = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLower()
            if (-not $expected -or -not $expected.StartsWith($actual)) {
                Remove-Item -LiteralPath $target -Force
                throw "The copy of $name does not match the host's checksum; it was deleted."
            }
            $copied++
        }
        Write-Host "Pulled $copied new dump(s) into $Destination; $(@(Get-ChildItem -LiteralPath $Destination -Filter 'clinics-*.gpg').Count) in total." -ForegroundColor Green
    }
    'Drill' {
        foreach ($f in 'backup-private.asc', 'passphrase.txt') {
            if (-not (Test-Path -LiteralPath (Join-Path $KeyDir $f))) { throw "$f is missing in $KeyDir." }
        }
        $options = Get-SshOptions
        $payload = (Get-Content -LiteralPath (Join-Path $KeyDir 'passphrase.txt') -Raw).Trim() + "`n" +
            (Get-Content -LiteralPath (Join-Path $KeyDir 'backup-private.asc') -Raw)
        $payload | & ssh @options "$User@$HostName" 'bash ~/clinics/backup/restore-drill.sh'
        if ($LASTEXITCODE -ne 0) { throw 'The restore drill failed.' }
    }
}
