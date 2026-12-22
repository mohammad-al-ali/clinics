<#
.SYNOPSIS
  Creates the pilot's first administrator without the password ever appearing in a chat, a log or a command line.

.DESCRIPTION
  -Action Enable   asks for the username and the password in a hidden prompt on this computer, writes them to
                   ~/clinics/.env on the host (the old file is kept as .env.bak-before-admin, mode 600), recreates the
                   server container so it creates the account at start-up, waits for health 200 and prints only counts.
  -Action Disable  removes CLINICS_ADMIN_PASSWORD from the host .env (the old file is kept as .env.bak-before-admin-removal)
                   and recreates the server container. Run it only after the administrator has enrolled the authenticator
                   and signed in with a code: until then the password alone lets anyone who knows it enrol their own.
  -Action Status   prints counts only: administrators, enrolled ones, and whether the variables are present.

  Nothing here prints a password, a hash or a secret. The password travels over the SSH connection on standard input
  (inside the script that bash reads there), never as a command-line argument.
  Username: 3 to 40 characters from a-z 0-9 . _ - ; password: 16 to 64 characters from A-Z a-z 0-9 . _ - + = @ %
  (the limit keeps the .env file and Docker Compose from reading a character as syntax; the server also refuses weak ones).
#>
param(
    [Parameter(Mandatory)][ValidateSet('Enable', 'Disable', 'Status')][string]$Action,
    [string]$SshKey = (Join-Path $env:USERPROFILE '.ssh\clinics_deploy'),
    [string]$HostName = '3.66.126.226',
    [string]$User = 'ubuntu',
    [string]$KnownHosts = (Join-Path (Split-Path -Parent $PSScriptRoot) 'build\known_hosts_pilot'),
    [string]$HealthUrl = 'https://3-66-126-226.sslip.io/api/health'
)
$ErrorActionPreference = 'Stop'

function Invoke-Host([string]$Script) {
    $options = @('-i', $SshKey, '-o', 'BatchMode=yes', '-o', 'IdentitiesOnly=yes', '-o', 'StrictHostKeyChecking=yes',
                 '-o', "UserKnownHostsFile=$KnownHosts", "$User@$HostName", 'bash -s')
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        # PowerShell ends what it pipes with CR LF: the trailing comment keeps that CR out of the last command.
        $lines = (($Script -replace "`r", '') + "`n#") | & ssh @options 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    foreach ($l in $lines) { Write-Host $l.ToString() }
    if ($code -ne 0) { throw "The remote command failed (exit $code)." }
}

function Wait-Health {
    for ($i = 0; $i -lt 40; $i++) {
        $c = (& curl.exe -s -o NUL -w '%{http_code}' --max-time 8 $HealthUrl) 2>$null
        if ($c -eq '200') { Write-Host "health 200 after $($i + 1) checks"; return }
        Start-Sleep -Seconds 6
    }
    throw 'The server did not answer health 200 in time. The previous .env is kept next to it as a .bak file.'
}

$recreate = 'cd ~/clinics && docker compose up -d --force-recreate --no-deps --wait --wait-timeout 300 app < /dev/null'

$status = @'
cd ~/clinics || exit 1
n=$(docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -N -B clinics -e "select count(*), coalesce(sum(totp_confirmed_at is not null),0) from admin_user" 2>/dev/null' < /dev/null)
echo "administrators, enrolled: $n"
for v in CLINICS_ADMIN_USERNAME CLINICS_ADMIN_PASSWORD CLINICS_REGISTRATION_ENABLED; do
  if grep -q "^$v=" .env; then echo "$v present"; else echo "$v absent"; fi
done
'@

switch ($Action) {
    'Status' { Invoke-Host $status }

    'Enable' {
        $name = (Read-Host 'Administrator username (3-40 of a-z 0-9 . _ -)').Trim()
        if ($name -notmatch '^[a-z0-9._-]{3,40}$') { throw 'That username is not allowed.' }
        $first = Read-Host 'Password (16-64 characters; A-Z a-z 0-9 . _ - + = @ %)' -AsSecureString
        $second = Read-Host 'Repeat the password' -AsSecureString
        $a = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($first))
        $b = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($second))
        if ($a -ne $b) { throw 'The two passwords differ.' }
        if ($a -notmatch '^[A-Za-z0-9._+=@%-]{16,64}$') { throw 'The password must be 16 to 64 characters from A-Z a-z 0-9 . _ - + = @ % only.' }
        if ($a.ToLowerInvariant().Contains($name)) { throw 'The password must not contain the username.' }
        $b = $null; $second = $null; $first = $null

        Write-Host 'Writing the .env on the host...'
        # Only characters that need no quoting reach this script (checked above). printf is a shell builtin: the values never show in a process list.
        $write = @"
set -e
umask 077
cd ~/clinics
cp -p .env .env.bak-before-admin
grep -v -E '^CLINICS_ADMIN_(USERNAME|PASSWORD)=' .env > .env.new || true
printf 'CLINICS_ADMIN_USERNAME=%s\nCLINICS_ADMIN_PASSWORD=%s\n' '$name' '$a' >> .env.new
chmod 600 .env.new
mv .env.new .env
echo written
"@
        Invoke-Host $write
        $a = $null; $write = $null

        Write-Host 'Recreating the server container (the account is created at start-up)...'
        Invoke-Host $recreate
        Wait-Health
        Invoke-Host $status
        Write-Host 'Now sign in with the admin app, set up the authenticator and save the recovery codes. Then tell Claude to run -Action Disable.'
    }

    'Disable' {
        $remove = @'
set -e
umask 077
cd ~/clinics
cp -p .env .env.bak-before-admin-removal
grep -v -E '^CLINICS_ADMIN_PASSWORD=' .env > .env.new || true
chmod 600 .env.new
mv .env.new .env
echo removed
'@
        Invoke-Host $remove
        Invoke-Host $recreate
        Wait-Health
        Invoke-Host $status
    }
}
