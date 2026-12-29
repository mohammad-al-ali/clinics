<#
.SYNOPSIS
    Sets up the pilot's alerts from this machine (deploy/pilot/README.md, "Alerts").

.DESCRIPTION
    Healthchecks.io sends an e-mail when a check gets a failure signal or stops being pinged. The pilot host pings
    one check every five minutes while https://PILOT_HOST/api/health answers 200, and another after each nightly
    backup. A ping carries no body and no data. Run scripts\Pilot-Backup.ps1 -Action Setup before the first Setup.

      Setup   Ask for the two ping URLs (hidden), install alerts.sh and the cron entries, send the first pings
              (this takes one backup). Safe to run again.
      Status  Show the cron lines, whether the URLs are stored (never the URLs), the last backup and problems.
      Test    Send one failure to the server check, so the alert e-mail can be seen arriving, then a success.
      Remove  Put back the plain nightly backup line and delete the stored URLs.

    The URLs travel over the SSH connection on standard input, never as a command-line argument, and are not
    written to any file on this computer.

.EXAMPLE
    .\scripts\Pilot-Alerts.ps1 -Action Setup -SshKey $env:USERPROFILE\.ssh\clinics_deploy
#>
param(
    [Parameter(Mandatory)][ValidateSet('Setup', 'Status', 'Test', 'Remove')][string]$Action,
    [string]$SshKey,
    [string]$HostName = '3.66.126.226',
    [string]$User = 'ubuntu',
    [string]$KnownHosts
)
$ErrorActionPreference = 'Stop'
# What is piped to ssh must be plain ASCII with no byte order mark, whatever the PowerShell profile set.
$OutputEncoding = New-Object System.Text.ASCIIEncoding
$root = Split-Path -Parent $PSScriptRoot
if (-not $KnownHosts) { $KnownHosts = Join-Path $root 'build\known_hosts_pilot' }
$backupDir = Join-Path $root 'deploy\pilot\backup'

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
    # The script travels on standard input (Windows PowerShell 5.1 strips double quotes from native arguments).
    # stderr of a native program would end the script under 'Stop', so the exit code decides instead.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        # PowerShell ends what it pipes with CR LF: the trailing comment keeps that CR out of the last command.
        # The leading comment keeps anything a pipe might put before the text out of the first command.
        ("#`n" + ($Command -replace "`r", '') + "`n#") | & ssh @options "$User@$HostName" 'bash -s' 2>&1 |
            ForEach-Object { Write-Host $_.ToString() }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($code -ne 0) { throw "The remote command failed (exit $code)." }
}
function Read-PingUrl([string]$Check) {
    $secure = Read-Host "Ping URL of the $Check check (hidden; paste with a right click)" -AsSecureString
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { $url = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
    $url = $url.Trim().TrimEnd('/')
    # Only these characters are let through, so the value is safe inside single quotes on the host.
    if ($url -cnotmatch '^https://hc-ping\.com/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z') {
        throw "That is not a ping URL of the form https://hc-ping.com/<uuid> (the $Check check). Nothing was changed."
    }
    $url
}

switch ($Action) {
    'Setup' {
        $options = Get-SshOptions
        Invoke-Remote @'
if [ ! -f ~/clinics/backup/backup.sh ] || [ ! -f ~/clinics/backup/recipient.txt ]; then
  echo 'Backups are not set up on the host: run scripts/Pilot-Backup.ps1 -Action Setup first.' >&2; exit 1
fi
command -v curl > /dev/null || { echo 'curl is not installed on the host.' >&2; exit 1; }
'@
        $aliveUrl = Read-PingUrl 'server'
        $backupUrl = Read-PingUrl 'backup'
        if ($aliveUrl -eq $backupUrl) { throw 'The two checks need two different URLs. Nothing was changed.' }

        & scp @options (Join-Path $backupDir 'alerts.sh') "$User@${HostName}:clinics/backup/"
        if ($LASTEXITCODE -ne 0) { throw 'scp failed.' }

        # printf is a shell builtin: the URLs do not show in a process list on the host.
        $store = "printf 'ALIVE_URL=%s\nBACKUP_URL=%s\n' '$aliveUrl' '$backupUrl' > ping-urls.new"
        $before = @'
set -eu
umask 077
cd ~/clinics/backup
sed -i 's/\r$//' alerts.sh
chmod 700 alerts.sh
'@
        $after = @'
chmod 600 ping-urls.new
mv -f ping-urls.new ping-urls
nightly='30 2 * * * /bin/bash $HOME/clinics/backup/alerts.sh backup >> $HOME/clinics/backup/backup.log 2>&1'
alive='*/5 * * * * /bin/bash $HOME/clinics/backup/alerts.sh alive >> $HOME/clinics/backup/alerts.log 2>&1'
( crontab -l 2>/dev/null | grep -v -E 'clinics/backup/(backup\.sh|alerts\.sh)' || true; echo "$nightly"; echo "$alive" ) | crontab -
echo "cron entries: $(crontab -l | grep -c 'clinics/backup/alerts\.sh' || true) (2 expected)"
healthy=yes
first="$(ALERTS_VERBOSE=1 /bin/bash alerts.sh alive < /dev/null 2>&1)" || healthy=no
printf '%s\n' "$first"
echo 'taking one backup now, for the first ping of the backup check...'
backed_up=yes
second="$(/bin/bash alerts.sh backup < /dev/null 2>&1)" || backed_up=no
printf '%s\n' "$second" | tee -a backup.log
case "$first$second" in
  *'NOT accepted'*) echo 'A ping was not accepted: check the two URLs and run Setup again.' >&2; exit 1 ;;
esac
if [ "$healthy" = no ] || [ "$backed_up" = no ]; then
  echo "Installed, but: server healthy=$healthy, backup ok=$backed_up. A failure signal was sent." >&2; exit 1
fi
'@
        Invoke-Remote ($before + "`n" + $store + "`n" + $after)
        $aliveUrl = $null; $backupUrl = $null; $store = $null
        Write-Host 'Alerts are set up. Both checks should now be green on healthchecks.io. Next: -Action Test.' -ForegroundColor Green
    }
    'Status' {
        Invoke-Remote @'
cd ~/clinics/backup || exit 1
echo 'cron lines:'
crontab -l 2>/dev/null | grep -E 'clinics/backup/(backup\.sh|alerts\.sh)' || echo '  none'
if grep -q '^ALIVE_URL=https://' ping-urls 2>/dev/null; then echo 'server check URL: set'; else echo 'server check URL: not set'; fi
if grep -q '^BACKUP_URL=https://' ping-urls 2>/dev/null; then echo 'backup check URL: set'; else echo 'backup check URL: not set'; fi
echo 'last backup:'
cat last-backup.txt 2>/dev/null || echo '  none recorded'
echo 'last backup ping lines:'
grep '^alerts:' backup.log 2>/dev/null | tail -n 3
echo 'last server check problems:'
tail -n 5 alerts.log 2>/dev/null
true
'@
    }
    'Test' {
        Invoke-Remote @'
cd ~/clinics/backup || exit 1
if [ ! -s ping-urls ] || [ ! -f alerts.sh ]; then echo 'Alerts are not set up: run -Action Setup.' >&2; exit 1; fi
/bin/bash alerts.sh test < /dev/null
'@
        Write-Host 'Check the e-mail inbox (and spam): one "DOWN" message for the server check, then one "UP".' -ForegroundColor Cyan
    }
    'Remove' {
        Invoke-Remote @'
set -eu
cd ~/clinics/backup
plain='30 2 * * * /bin/bash $HOME/clinics/backup/backup.sh >> $HOME/clinics/backup/backup.log 2>&1'
( crontab -l 2>/dev/null | grep -v -E 'clinics/backup/(backup\.sh|alerts\.sh)' || true; echo "$plain" ) | crontab -
rm -f ping-urls ping-urls.new
echo 'alerts removed; the nightly backup runs as before'
'@
        Write-Host 'Pause or delete the two checks on healthchecks.io, or they will report that the pings stopped.' -ForegroundColor Cyan
    }
}
