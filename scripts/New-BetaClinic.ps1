<#
.SYNOPSIS
    Creates one clinic and its doctor's account on the closed-beta server (an invitation), as the administrator.

.DESCRIPTION
    Public registration is closed on the pilot. The owner invites a doctor by creating the clinic and the doctor himself with the
    administrator route POST /admin/api/clinics (backend/openapi.yaml, adminCreateClinic). That route needs no step-up. The admin
    app has no screen for it yet, so this script does the same thing from the owner's Windows computer.

    What it does, in order:
      1. checks the arguments and that the server address is https (anything else is refused);
      2. asks for the administrator username, the password (hidden) and, after the password was accepted, the current
         authenticator code (or a recovery code);
      3. signs in (/admin/api/auth/login, then /admin/api/auth/mfa);
      4. takes the trial length from -TrialDays, or else from GET /admin/api/settings (the platform's own trial length);
      5. makes a random 8-digit PIN that the server's PinPolicy accepts (not one repeated digit, not a run such as 12345678
         or 87654321, not the last eight digits of the doctor's own number) and creates the clinic with a TRIAL licence;
      6. prints the clinic name, the doctor's phone and the initial PIN ONCE, then signs out.

    The password, the code, the tokens and the PIN are never put on a command line, never written to disk and never logged.
    Only fictional data goes into a beta clinic. The administrator account must already exist and have its authenticator
    enrolled; this script does not enrol it.

    -WhatIf prints what would be sent (password and PIN masked) and calls nothing: no prompt, no network.

    With -WithSampleData, after the PIN is printed it runs Add-BetaSampleData.ps1 (same folder), which signs in as the new
    doctor and adds fictional sample data. The PIN is handed over in memory as a SecureString.

    Exit code 0 on success, 1 on any failure, 2 when the clinic was created (the PIN is printed) but the sample data failed.

.PARAMETER Server
    https address of the server, for example https://example.test. When omitted, the environment variable CLINICS_PILOT_HOST is
    used (a bare host name is read as https). A server that is not https is refused.

.PARAMETER ClinicName
    The clinic's name (up to 160 characters).

.PARAMETER DoctorName
    The doctor's name (up to 80 characters).

.PARAMETER Phone
    The doctor's Syrian mobile number as +9639XXXXXXXX. It is the doctor's sign-in name.

.PARAMETER Email
    Optional email of the doctor.

.PARAMETER TrialDays
    Length of the trial in days (1 to 365). When omitted, the platform's trial length is read from the server.

.PARAMETER TimeZone
    IANA time zone of the clinic. Default Asia/Damascus.

.PARAMETER WithSampleData
    Also add fictional sample data to the new clinic (see Add-BetaSampleData.ps1). The data cannot be deleted afterwards
    (the API has no such route), so use it only for a clinic meant for fictional data.

.EXAMPLE
    $env:CLINICS_PILOT_HOST = 'https://example.test'
    .\scripts\New-BetaClinic.ps1 -ClinicName 'Test clinic' -DoctorName 'Test doctor' -Phone '+963900000000'

.EXAMPLE
    .\scripts\New-BetaClinic.ps1 -Server https://example.test -ClinicName 'Test clinic' -DoctorName 'Test doctor' -Phone '+963900000000' -TrialDays 30 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Server,
    [Parameter(Mandatory = $true)][string]$ClinicName,
    [Parameter(Mandatory = $true)][string]$DoctorName,
    [Parameter(Mandatory = $true)][string]$Phone,
    [string]$Email,
    [ValidateRange(1, 365)][int]$TrialDays,
    [string]$TimeZone = 'Asia/Damascus',
    [switch]$WithSampleData
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

$script:Base = $null
$script:Token = $null

function Stop-Script {
    param([string]$Message)
    throw (New-Object System.InvalidOperationException $Message)
}

function Resolve-ServerBase {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { $Value = $env:CLINICS_PILOT_HOST }
    if ([string]::IsNullOrWhiteSpace($Value)) {
        Stop-Script 'No server given. Pass -Server https://<host> or set the environment variable CLINICS_PILOT_HOST.'
    }
    $Value = $Value.Trim()
    if ($Value -notmatch '^[A-Za-z][A-Za-z0-9+.-]*://') { $Value = 'https://' + $Value }
    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$uri)) {
        Stop-Script 'The server address is not a valid address.'
    }
    if ($uri.Scheme -ne 'https') {
        Stop-Script 'Refused: the server address must be https. The administrator password and the PIN are never sent over plain http.'
    }
    if ($uri.UserInfo -or $uri.Query -or $uri.Fragment -or ($uri.AbsolutePath -ne '/')) {
        Stop-Script 'Give only the host (and port), for example https://example.test, with no path, query or user name.'
    }
    return $uri.GetLeftPart([UriPartial]::Authority)
}

# One HTTPS call. Never throws for an HTTP status; Status 0 means the server could not be reached. Redirects are not followed,
# so a bearer token is never sent anywhere else.
function Invoke-Api {
    param([string]$Method, [string]$Path, $Body, [string]$Token)
    $result = [pscustomobject]@{ Status = 0; Json = $null; Code = $null; Detail = $null; RetryAfter = $null; Error = $null }
    $response = $null
    try {
        $request = [System.Net.HttpWebRequest]::Create($script:Base + $Path)
        $request.Method = $Method
        $request.AllowAutoRedirect = $false
        $request.Timeout = 30000
        $request.ReadWriteTimeout = 30000
        $request.Accept = 'application/json'
        $request.UserAgent = 'New-BetaClinic'
        if ($Token) { $request.Headers.Add('Authorization', 'Bearer ' + $Token) }
        if ($null -ne $Body) {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 6 -Compress))
            $request.ContentType = 'application/json; charset=utf-8'
            $request.ContentLength = $bytes.Length
            $stream = $request.GetRequestStream()
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
            $bytes = $null
        } elseif ($Method -eq 'POST') {
            $request.ContentLength = 0
        }
        try {
            $response = $request.GetResponse()
        } catch [System.Net.WebException] {
            if ($null -ne $_.Exception.Response) { $response = $_.Exception.Response } else { throw }
        }
        $result.Status = [int]$response.StatusCode
        $result.RetryAfter = $response.Headers['Retry-After']
        $reader = New-Object System.IO.StreamReader($response.GetResponseStream(), [System.Text.Encoding]::UTF8)
        try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            try { $result.Json = ConvertFrom-Json -InputObject $text } catch { $result.Json = $null }
            if ($null -ne $result.Json) {
                if ($result.Json.PSObject.Properties['code']) { $result.Code = [string]$result.Json.code }
                if ($result.Json.PSObject.Properties['detail']) { $result.Detail = [string]$result.Json.detail }
            }
        }
    } catch {
        $result.Status = 0
        $result.Error = $_.Exception.Message
    } finally {
        if ($null -ne $response) { $response.Close() }
    }
    return $result
}

# Turns a failed answer into one clear message and stops. $Step names what was being done.
function Assert-Answer {
    param($Answer, [string]$Step, [int[]]$Allowed = @(200))
    if ($Allowed -contains $Answer.Status) { return }
    switch ($Answer.Status) {
        0 {
            if ($Step -eq 'create') {
                Stop-Script ('The connection failed while creating the clinic (' + $Answer.Error + '). The result is UNKNOWN: the clinic may exist. Look for it in the administrator clinic list before trying again; the same phone would answer 409 if it was created.')
            }
            Stop-Script ('Cannot reach the server (' + $Answer.Error + '). Check the address, the internet connection and the date and time of this computer. Nothing was created.')
        }
        400 {
            $text = 'The server refused the data (400).'
            if ($Answer.Detail) { $text += ' ' + $Answer.Detail }
            Stop-Script $text
        }
        401 {
            if ($Step -eq 'login') { Stop-Script 'Wrong username or password. Nothing was created.' }
            if ($Step -eq 'mfa') { Stop-Script 'The authenticator code is wrong, or it was already used. Wait for the next code (or use a recovery code) and run the script again.' }
            Stop-Script 'The administrator session was refused (401). It may have expired. Run the script again.'
        }
        403 { Stop-Script 'Not allowed (403). This account may not do this, or the address is blocked by the server.' }
        404 { Stop-Script 'The route was not found (404). Check that the address is the Clinics server and that it is up to date.' }
        409 { Stop-Script 'This phone number (or email) already belongs to another account (409). Nothing was created. Use another number, or look the clinic up in the administrator list.' }
        429 {
            $wait = 0
            if ([int]::TryParse([string]$Answer.RetryAfter, [ref]$wait) -and $wait -gt 0) {
                $minutes = [math]::Ceiling($wait / 60.0)
                Stop-Script ('Locked: too many failed attempts from this address. Wait ' + $wait + ' seconds (about ' + $minutes + ' minutes) and try again.')
            }
            Stop-Script 'Locked: too many failed attempts from this address, or too many requests. Wait about 15 minutes and try again.'
        }
        default { Stop-Script ('Unexpected answer from the server: HTTP ' + $Answer.Status + '. Nothing is known to be created; check the administrator clinic list.') }
    }
}

function New-RandomDigit {
    param($Generator)
    $one = New-Object byte[] 1
    do { $Generator.GetBytes($one) } while ($one[0] -ge 250)   # 250 is a multiple of 10: no bias
    return [int]($one[0] % 10)
}

# The server's PinPolicy (eight digits; not all the same; not a plain up or down run, wrapping 9 to 0; not the last eight digits of
# the person's own number), plus at least five different digits so the PIN is not merely "not trivial".
function Test-PinAcceptable {
    param([string]$Pin, [string]$PhoneNumber)
    if ($Pin -notmatch '^[0-9]{8}$') { return $false }
    $digits = @($Pin.ToCharArray() | ForEach-Object { [int]::Parse([string]$_) })
    $same = $true; $up = $true; $down = $true
    for ($i = 1; $i -lt $digits.Count; $i++) {
        $step = (($digits[$i] - $digits[$i - 1]) % 10 + 10) % 10
        if ($step -ne 0) { $same = $false }
        if ($step -ne 1) { $up = $false }
        if ($step -ne 9) { $down = $false }
    }
    if ($same -or $up -or $down) { return $false }
    $own = ($PhoneNumber -replace '[^0-9]', '')
    if ($own.Length -ge 8 -and $own.Substring($own.Length - 8) -eq $Pin) { return $false }
    if (@($digits | Select-Object -Unique).Count -lt 5) { return $false }
    return $true
}

function New-Pin {
    param([string]$PhoneNumber)
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        for ($attempt = 0; $attempt -lt 1000; $attempt++) {
            $pin = ''
            for ($i = 0; $i -lt 8; $i++) { $pin += [string](New-RandomDigit -Generator $generator) }
            if (Test-PinAcceptable -Pin $pin -PhoneNumber $PhoneNumber) { return $pin }
        }
    } finally {
        $generator.Dispose()
    }
    Stop-Script 'Could not make an acceptable PIN (this should never happen).'
}

$exitCode = 0
$securePassword = $null
$plainPassword = $null
$seedPin = $null
$seeder = Join-Path $PSScriptRoot 'Add-BetaSampleData.ps1'
try {
    # ---- 1. Arguments (checked before anything is asked or sent) ----
    $ClinicName = $ClinicName.Trim()
    $DoctorName = $DoctorName.Trim()
    $Phone = ($Phone -replace '[\s\-]', '')
    if ($ClinicName.Length -lt 1 -or $ClinicName.Length -gt 160) { Stop-Script '-ClinicName must be 1 to 160 characters.' }
    if ($DoctorName.Length -lt 1 -or $DoctorName.Length -gt 80) { Stop-Script '-DoctorName must be 1 to 80 characters.' }
    if ($Phone -notmatch '^\+9639[0-9]{8}$') { Stop-Script '-Phone must be a Syrian mobile number written as +9639XXXXXXXX (for example +963900000000).' }
    if (-not [string]::IsNullOrWhiteSpace($Email)) {
        $Email = $Email.Trim()
        if ($Email.Length -gt 254 -or $Email -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') { Stop-Script '-Email is not a valid email address.' }
    } else {
        $Email = $null
    }
    if ([string]::IsNullOrWhiteSpace($TimeZone) -or $TimeZone.Length -gt 80) { Stop-Script '-TimeZone must be an IANA time zone such as Asia/Damascus.' }
    $script:Base = Resolve-ServerBase -Value $Server
    if ($WithSampleData -and -not (Test-Path -LiteralPath $seeder -PathType Leaf)) {
        Stop-Script '-WithSampleData needs Add-BetaSampleData.ps1 next to this script. Nothing was created.'
    }
    $trialGiven = $PSBoundParameters.ContainsKey('TrialDays')

    # ---- -WhatIf: show the plan, call nothing ----
    if ($WhatIfPreference) {
        Write-Host ''
        Write-Host 'WhatIf: nothing will be asked or sent. The script would:' -ForegroundColor Cyan
        Write-Host ('  1. POST ' + $script:Base + '/admin/api/auth/login      {"username":"<asked>","password":"********"}')
        Write-Host ('  2. POST ' + $script:Base + '/admin/api/auth/mfa        {"code":"<asked>"}')
        if (-not $trialGiven) { Write-Host ('  3. GET  ' + $script:Base + '/admin/api/settings        (the platform trial length)') }
        $days = if ($trialGiven) { [string]$TrialDays + ' days' } else { 'the platform trial length' }
        $emailText = if ($Email) { $Email } else { '<none>' }
        Write-Host ('  4. POST ' + $script:Base + '/admin/api/clinics')
        Write-Host ('       clinicName : ' + $ClinicName)
        Write-Host ('       doctorName : ' + $DoctorName)
        Write-Host ('       phone      : ' + $Phone)
        Write-Host ('       email      : ' + $emailText)
        Write-Host ('       timezone   : ' + $TimeZone)
        Write-Host ('       pin        : ******** (a random 8-digit PIN, shown once after success)')
        Write-Host ('       license    : TRIAL for ' + $days)
        Write-Host '  5. POST /admin/api/auth/logout'
        if ($WithSampleData) { Write-Host '  6. run Add-BetaSampleData.ps1 as the new doctor (fictional sample data)' }
        return
    }

    # ---- 2. Credentials ----
    Write-Host ''
    Write-Host ('Server: ' + $script:Base)
    $username = (Read-Host 'Administrator username').Trim()
    if ($username.Length -eq 0) { Stop-Script 'A username is required.' }
    $securePassword = Read-Host 'Administrator password' -AsSecureString
    if ($securePassword.Length -eq 0) { Stop-Script 'A password is required.' }

    # ---- 3. Sign in: password, then second factor ----
    $bstr = [IntPtr]::Zero
    try {
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
        $plainPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        if ($bstr -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    $login = Invoke-Api -Method 'POST' -Path '/admin/api/auth/login' -Body @{ username = $username; password = $plainPassword }
    $plainPassword = $null
    $securePassword.Dispose()
    $securePassword = $null
    Assert-Answer -Answer $login -Step 'login'
    if ($null -eq $login.Json -or -not $login.Json.token) { Stop-Script 'The server answered the sign-in without a token.' }
    if ($login.Json.state -ne 'MFA_REQUIRED') {
        Stop-Script 'This administrator account has no authenticator yet. Set it up first (the owner and the infra session do that); this script does not enrol one.'
    }
    $challenge = [string]$login.Json.token
    $login = $null

    $code = ((Read-Host 'Current authenticator code (6 digits, or a recovery code)') -replace '\s', '')
    if ($code.Length -eq 0 -or $code.Length -gt 20) { Stop-Script 'A code is required.' }
    $mfa = Invoke-Api -Method 'POST' -Path '/admin/api/auth/mfa' -Body @{ code = $code } -Token $challenge
    $code = $null
    $challenge = $null
    Assert-Answer -Answer $mfa -Step 'mfa'
    if ($null -eq $mfa.Json -or -not $mfa.Json.token) { Stop-Script 'The server answered the second factor without a token.' }
    $script:Token = [string]$mfa.Json.token
    $mfa = $null

    # ---- 4. Trial length ----
    # A separate variable: $TrialDays carries [ValidateRange(1, 365)], so assigning 0 to it would throw.
    $trialLength = $TrialDays
    if (-not $trialGiven) {
        $settings = Invoke-Api -Method 'GET' -Path '/admin/api/settings' -Token $script:Token
        Assert-Answer -Answer $settings -Step 'settings'
        $trialLength = 0
        if ($null -ne $settings.Json -and $settings.Json.PSObject.Properties['trialDays']) { $trialLength = [int]$settings.Json.trialDays }
        if ($trialLength -lt 1) {
            Stop-Script 'The platform trial length is 0 days. Run again with -TrialDays N (1 to 365).'
        }
    }
    $trialEndsAt = (Get-Date).ToUniversalTime().AddDays($trialLength).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [System.Globalization.CultureInfo]::InvariantCulture)

    # ---- 5. Create the clinic (a PIN the server refuses as weak is replaced, up to five times) ----
    $created = $null
    $pin = $null
    for ($try = 1; $try -le 5; $try++) {
        $pin = New-Pin -PhoneNumber $Phone
        $body = @{
            clinicName = $ClinicName
            timezone   = $TimeZone
            doctorName = $DoctorName
            phone      = $Phone
            pin        = $pin
            license    = @{ status = 'TRIAL'; trialEndsAt = $trialEndsAt; reason = 'closed beta invitation' }
        }
        if ($Email) { $body['email'] = $Email }
        $created = Invoke-Api -Method 'POST' -Path '/admin/api/clinics' -Body $body -Token $script:Token
        $body = $null
        if ($created.Status -eq 400 -and $created.Code -eq 'WEAK_PASSWORD' -and $try -lt 5) { $pin = $null; continue }
        break
    }
    Assert-Answer -Answer $created -Step 'create' -Allowed @(201)

    # ---- 6. Show the result, once ----
    $clinicShown = $ClinicName
    $phoneShown = $Phone
    if ($null -ne $created.Json -and $null -ne $created.Json.clinic) {
        if ($created.Json.clinic.name) { $clinicShown = [string]$created.Json.clinic.name }
        if ($null -ne $created.Json.clinic.doctor -and $created.Json.clinic.doctor.phone) { $phoneShown = [string]$created.Json.clinic.doctor.phone }
    }
    Write-Host ''
    Write-Host 'The clinic was created.' -ForegroundColor Green
    Write-Host ('  Clinic        : ' + $clinicShown)
    Write-Host ('  Doctor phone  : ' + $phoneShown + '   (the sign-in name)')
    Write-Host ('  Trial         : ' + $trialLength + ' days')
    Write-Host ('  Initial PIN   : ' + $pin) -ForegroundColor Yellow
    Write-Host ''
    Write-Host 'This PIN is shown ONCE and is not saved anywhere.' -ForegroundColor Yellow
    Write-Host '  - Send it to the doctor privately (a direct message to that doctor only, never a group).'
    Write-Host '  - Tell the doctor to change it after signing in.'
    Write-Host '  - If it is lost before it reaches the doctor, reset it with PUT /admin/api/clinics/{id}/doctor-pin and send the new one.'
    if ($WithSampleData) {
        $seedPin = New-Object System.Security.SecureString
        foreach ($character in $pin.ToCharArray()) { $seedPin.AppendChar($character) }
        $seedPin.MakeReadOnly()
    }
    $pin = $null
    $created = $null
} catch {
    $exitCode = 1
    $message = $_.Exception.Message
    if ($_.Exception -isnot [System.InvalidOperationException]) { $message = 'Unexpected error (' + $_.Exception.GetType().Name + '): ' + $message }
    Write-Host ''
    Write-Host ('Failed: ' + $message) -ForegroundColor Red
} finally {
    $plainPassword = $null
    if ($null -ne $securePassword) { $securePassword.Dispose() }
    if ($script:Token) {
        # Best effort: end the administrator session; a failure here changes nothing.
        $null = Invoke-Api -Method 'POST' -Path '/admin/api/auth/logout' -Token $script:Token
        $script:Token = $null
    }
}

# ---- 7. Sample data, only after the PIN is on screen and the administrator has signed out ----
if ($null -ne $seedPin -and $exitCode -eq 0) {
    Write-Host ''
    Write-Host 'Adding the fictional sample data (signing in as the new doctor)...'
    $seeded = $false
    try {
        & $seeder -Server $script:Base -Phone $Phone -Pin $seedPin
        $seeded = ($LASTEXITCODE -eq 0)
    } catch {
        Write-Host ('Sample data failed: ' + $_.Exception.Message) -ForegroundColor Red
    } finally {
        $seedPin.Dispose()
    }
    Write-Host ''
    if ($seeded) {
        Write-Host 'The initial PIN is printed above.'
    } else {
        $exitCode = 2
        Write-Host 'The clinic WAS created and its PIN is printed above; only the sample data is incomplete.' -ForegroundColor Yellow
        Write-Host ('To finish it: .\scripts\Add-BetaSampleData.ps1 -Server ' + $script:Base + ' -Phone ' + $Phone + '   (it asks for the PIN)')
    }
}
exit $exitCode
