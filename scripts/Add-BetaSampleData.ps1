<#
.SYNOPSIS
    Puts a small set of FICTIONAL sample data into one closed-beta clinic, signed in as that clinic's doctor.

.DESCRIPTION
    It signs in the way the web app does (session cookie and CSRF token: GET /api/auth/csrf, POST /api/auth/login as a form,
    GET /api/auth/csrf again) and then uses only the doctor's own routes of backend/openapi.yaml:

      GET  /api/auth/me                                      the clinic id, its time zone, the role and the licence
      GET  /api/patients?q=          POST /api/patients       12 patients («... تجريبي», phones +963900000xxx)
      GET, PUT /api/patients/{id}/medical-history             4 histories (one penicillin allergy)
      GET  /api/appointments/{id}    POST /api/appointments   10 arrivals, today and the next 5 days
      GET, POST /api/patients/{id}/visits                     4 past visits
      GET  /api/patients/{id}/tooth-chart  PUT .../{tooth}    6 teeth
      GET  /api/patients/{id}/ledger  POST .../charges, .../payments    4 charges and 3 payments
      GET  /api/patients/{id}/prescriptions/{id}  POST .../prescriptions   2 prescriptions (one raises the allergy warning)
      POST /api/auth/logout

    Running it again does not duplicate anything: every record has a fixed id made from the clinic id and the record's key
    (sent as the Idempotency-Key where the route takes one), and each record is looked up before it is written. What is
    already there is left as it is, including changes the doctor made to it. Dates are relative to the day of the FIRST run.

    THE DATA STAYS: the API has no route that deletes a patient, so use this only on a clinic meant for fictional data.

    The PIN is never put on a command line, never written to disk and never printed; neither are the cookie or the tokens.
    -WhatIf prints the plan and calls nothing: no prompt, no network.

    Exit code 0 on success, 1 on any failure. It stops at the first unexpected answer and says at which step.

    This file holds Arabic text and must stay saved as UTF-8 WITH a byte order mark, or Windows PowerShell 5.1 misreads it.

.PARAMETER Server
    https address of the server, for example https://example.test. When omitted, the environment variable CLINICS_PILOT_HOST is
    used (a bare host name is read as https). A server that is not https is refused.

.PARAMETER Phone
    The doctor's sign-in phone as +9639XXXXXXXX.

.PARAMETER Pin
    The doctor's PIN as a SecureString. When omitted, it is asked for (hidden).

.EXAMPLE
    $env:CLINICS_PILOT_HOST = 'https://example.test'
    .\scripts\Add-BetaSampleData.ps1 -Phone '+963900000000'

.EXAMPLE
    .\scripts\Add-BetaSampleData.ps1 -Server https://example.test -Phone '+963900000000' -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Server,
    [Parameter(Mandatory = $true)][string]$Phone,
    [System.Security.SecureString]$Pin
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
try { [Net.ServicePointManager]::Expect100Continue = $false } catch { }

$script:Base = $null
$script:Cookies = $null
$script:CsrfHeader = $null
$script:CsrfToken = $null
$script:ClinicId = $null
$script:Step = 'checking the arguments'
$script:Counts = [ordered]@{}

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
        Stop-Script 'Refused: the server address must be https. The PIN is never sent over plain http.'
    }
    if ($uri.UserInfo -or $uri.Query -or $uri.Fragment -or ($uri.AbsolutePath -ne '/')) {
        Stop-Script 'Give only the host (and port), for example https://example.test, with no path, query or user name.'
    }
    return $uri.GetLeftPart([UriPartial]::Authority)
}

# One HTTPS call with the session cookie. Never throws for an HTTP status; Status 0 means the server could not be reached.
# Every write carries the CSRF header. Bodies are sent as UTF-8 bytes, so Arabic arrives as written. Redirects are not followed.
function Invoke-Api {
    param([string]$Method, [string]$Path, $Body, [string]$Form, [string]$Key)
    $result = [pscustomobject]@{ Status = 0; Json = $null; Code = $null; Detail = $null; RetryAfter = $null; Error = $null }
    $response = $null
    try {
        $request = [System.Net.HttpWebRequest]::Create($script:Base + $Path)
        $request.Method = $Method
        $request.CookieContainer = $script:Cookies
        $request.AllowAutoRedirect = $false
        $request.Timeout = 30000
        $request.ReadWriteTimeout = 30000
        $request.Accept = 'application/json'
        $request.UserAgent = 'Add-BetaSampleData'
        if ($Method -ne 'GET' -and $script:CsrfToken) { $request.Headers.Add($script:CsrfHeader, $script:CsrfToken) }
        if ($Key) { $request.Headers.Add('Idempotency-Key', $Key) }
        $bytes = $null
        if ($Form) {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($Form)
            $request.ContentType = 'application/x-www-form-urlencoded; charset=utf-8'
        } elseif ($null -ne $Body) {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 8 -Compress))
            $request.ContentType = 'application/json; charset=utf-8'
        }
        if ($null -ne $bytes) {
            $request.ContentLength = $bytes.Length
            $stream = $request.GetRequestStream()
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose(); [Array]::Clear($bytes, 0, $bytes.Length) }
        } elseif ($Method -ne 'GET') {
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

# Turns a failed answer into one clear message and stops. The step is added by the caller of the whole run.
function Assert-Answer {
    param($Answer, [int[]]$Allowed = @(200))
    if ($Allowed -contains $Answer.Status) { return }
    switch ($Answer.Status) {
        0 { Stop-Script ('Network: cannot reach the server or the connection broke (' + $Answer.Error + '). Check the address, the internet connection and the clock of this computer.') }
        400 { Stop-Script ('The server refused the data (400 ' + $Answer.Code + '). ' + $Answer.Detail) }
        401 {
            if ($script:Step -eq 'signing in') { Stop-Script 'Wrong phone or PIN (401). Note that 5 wrong tries lock the phone for 15 minutes.' }
            Stop-Script 'The session was refused (401). It expired or the PIN was changed meanwhile. Run the script again.'
        }
        403 {
            if ($Answer.Code -eq 'LICENSE_READ_ONLY') { Stop-Script 'The clinic''s licence is read only (403 LICENSE_READ_ONLY): nothing can be written. Activate or extend it first.' }
            if ($Answer.Code -eq 'LICENSE_BLOCKED') { Stop-Script 'The clinic''s licence is blocked (403 LICENSE_BLOCKED). Activate or extend it first.' }
            Stop-Script ('Not allowed (403 ' + $Answer.Code + ').')
        }
        404 { Stop-Script 'Not found (404). Check that the address is the Clinics server and that it is up to date.' }
        409 { Stop-Script ('Conflict (409 ' + $Answer.Code + '). A record with this sample id already exists with different content, or changed meanwhile. ' + $Answer.Detail) }
        426 { Stop-Script 'The server asks for a newer app build (426).' }
        429 {
            $wait = 0
            if ([int]::TryParse([string]$Answer.RetryAfter, [ref]$wait) -and $wait -gt 0) {
                Stop-Script ('Locked (429): too many failed attempts or requests. Wait ' + $wait + ' seconds (about ' + [math]::Ceiling($wait / 60.0) + ' minutes) and run again.')
            }
            Stop-Script 'Locked (429): too many failed attempts or requests. Wait about 15 minutes and run again.'
        }
        503 { Stop-Script ('The server is not available (503 ' + $Answer.Code + '). Try again later.') }
        default { Stop-Script ('Unexpected answer from the server: HTTP ' + $Answer.Status + ' ' + $Answer.Code + '.') }
    }
}

function Update-CsrfToken {
    $script:CsrfToken = $null
    $answer = Invoke-Api -Method 'GET' -Path '/api/auth/csrf'
    Assert-Answer -Answer $answer
    if ($null -eq $answer.Json -or -not $answer.Json.token -or -not $answer.Json.headerName) {
        Stop-Script 'The server did not send a CSRF token. Check that the address is the Clinics server.'
    }
    $script:CsrfHeader = [string]$answer.Json.headerName
    $script:CsrfToken = [string]$answer.Json.token
}

# The fixed id of one sample record of one clinic: a name-based UUID (SHA-1) of the clinic id and the record's key.
function New-RecordId {
    param([string]$ClinicId, [string]$RecordKey)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try { $hash = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes('clinics-beta-sample|' + $ClinicId + '|' + $RecordKey)) } finally { $sha.Dispose() }
    $hash[6] = [byte](($hash[6] -band 0x0F) -bor 0x50)
    $hash[8] = [byte](($hash[8] -band 0x3F) -bor 0x80)
    $hex = -join ($hash[0..15] | ForEach-Object { $_.ToString('x2') })
    return $hex.Substring(0, 8) + '-' + $hex.Substring(8, 4) + '-' + $hex.Substring(12, 4) + '-' + $hex.Substring(16, 4) + '-' + $hex.Substring(20, 12)
}

# The clinic zones this script knows, all UTC+3 all year. Windows PowerShell cannot read IANA names by itself.
function Get-ClinicOffsetHours {
    param([string]$Zone)
    $plusThree = @('Asia/Damascus', 'Asia/Amman', 'Asia/Baghdad', 'Asia/Riyadh', 'Asia/Kuwait', 'Asia/Qatar', 'Asia/Aden', 'Europe/Istanbul')
    if ($plusThree -contains $Zone) { return 3 }
    Stop-Script ('This script does not know the clinic time zone ' + $Zone + '. It handles: ' + ($plusThree -join ', ') + '.')
}

# A JSON list from an answer as separate items (Windows PowerShell hands a JSON array over as one object).
function Get-Items {
    param($Value)
    foreach ($item in $Value) { if ($null -ne $item) { $item } }
}

# The whole fictional data set. Each Body holds only fields of openapi.yaml (the server refuses unknown ones); ids and dates
# are added when it is sent. Day is relative to the clinic's today. Patient is the number of the patient in this list.
function Get-SampleData {
    param([string]$DoctorPhone)
    $people = @(
        @('سامر تجريبي', 'MALE', '1988-03-14'),
        @('ليلى تجريبية', 'FEMALE', '1992-07-02'),
        @('عمر تجريبي', 'MALE', '1979-11-23'),
        @('رنا تجريبية', 'FEMALE', '2001-01-19'),
        @('خالد تجريبي', 'MALE', '1965-05-30'),
        @('هبة تجريبية', 'FEMALE', '1996-09-08'),
        @('ماهر تجريبي', 'MALE', '1958-12-11'),
        @('سلمى تجريبية', 'FEMALE', '2018-04-25'),
        @('ياسر تجريبي', 'MALE', '1983-08-17'),
        @('نور تجريبية', 'FEMALE', '1990-02-05'),
        @('جاد تجريبي', 'MALE', '2016-06-12'),
        @('دانا تجريبية', 'FEMALE', '1974-10-28')
    )
    $patients = @()
    for ($n = 1; $n -le $people.Count; $n++) {
        $fake = '+963900000' + $n.ToString('000', [System.Globalization.CultureInfo]::InvariantCulture)
        # Never the doctor's own number.
        if ($fake -eq $DoctorPhone) { $fake = '+963900000' + (100 + $n).ToString('000', [System.Globalization.CultureInfo]::InvariantCulture) }
        $patients += @{ Number = $n; Body = @{ name = $people[$n - 1][0]; phone = $fake; sex = $people[$n - 1][1]
                birthDate = $people[$n - 1][2]; notes = 'بيانات تجريبية خيالية' } }
    }

    $histories = @(
        @{ Patient = 2; Body = @{ conditions = @(); steps = @{ ALLERGIES = 'ASKED' }; version = 0
                allergies = @(@{ class = 'ALLERGY_PENICILLIN'; reaction = 'RASH'; severity = 'MODERATE'; note = 'Amoxicillin' }) } },
        @{ Patient = 5; Body = @{ conditions = @('HYPERTENSION', 'DIABETES'); steps = @{ DISEASES = 'ASKED' }; version = 0 } },
        @{ Patient = 7; Body = @{ conditions = @('HEART_DISEASE'); steps = @{ DISEASES = 'ASKED'; MEDICINES = 'ASKED' }; version = 0
                medicines = @(@{ class = 'ANTICOAGULANT'; name = 'مميّع تجريبي' }) } },
        @{ Patient = 10; Body = @{ conditions = @('ASTHMA'); steps = @{ DISEASES = 'ASKED' }; version = 0 } }
    )

    $appointments = @(
        @{ Patient = 1; Day = 0; Time = '10:00'; Body = @{ reason = 'حشوة' } },
        @{ Patient = 2; Day = 0; Time = '11:30'; Body = @{ reason = 'فحص'; note = 'موعد تجريبي' } },
        @{ Patient = 3; Day = 0; Time = '16:00'; Body = @{ reason = 'معالجة جذور' } },
        @{ Patient = 4; Day = 1; Time = '09:30'; Body = @{ reason = 'تنظيف' } },
        @{ Patient = 5; Day = 1; Time = '13:00'; Body = @{ reason = 'مراجعة'; note = 'قياس الضغط قبل البدء (تجريبي)' } },
        @{ Patient = 6; Day = 2; Time = '10:30'; Body = @{ reason = 'تقويم' } },
        @{ Patient = 7; Day = 3; Time = '12:00'; Body = @{ reason = 'فحص' } },
        @{ Patient = 8; Day = 3; Time = '17:00'; Body = @{ reason = 'حشوة' } },
        @{ Patient = 9; Day = 4; Time = '11:00'; Body = @{ reason = 'قلع' } },
        @{ Patient = 10; Day = 5; Time = '15:00'; Body = @{ reason = 'مراجعة' } }
    )

    $visits = @(
        @{ Patient = 1; Day = -7; Time = '11:00'; Body = @{ notes = 'ألم عند البارد (زيارة تجريبية)'
                procedures = @(@{ description = 'فحص' }, @{ description = 'حشوة'; toothCode = '36' }) } },
        @{ Patient = 3; Day = -5; Time = '12:30'; Body = @{ notes = 'زيارة تجريبية'
                procedures = @(@{ description = 'معالجة جذور'; toothCode = '46' }) } },
        @{ Patient = 5; Day = -3; Time = '10:00'; Body = @{ procedures = @(@{ description = 'تنظيف' }) } },
        @{ Patient = 8; Day = -2; Time = '16:30'; Body = @{ notes = 'طفلة متعاونة (زيارة تجريبية)'
                procedures = @(@{ description = 'فحص'; toothCode = '55' }) } }
    )

    $teeth = @(
        @{ Patient = 1; Tooth = '36'; Body = @{ state = 'FILLED'; surfaces = @('OCCLUSAL'); note = 'حشوة ضوئية (تجريبي)'; version = 0 } },
        @{ Patient = 1; Tooth = '37'; Body = @{ state = 'CARIES'; surfaces = @('DISTAL', 'OCCLUSAL'); note = 'نخر يحتاج متابعة (تجريبي)'; version = 0 } },
        @{ Patient = 3; Tooth = '46'; Body = @{ state = 'ROOT_CANAL'; surfaces = @(); note = 'بانتظار التاج (تجريبي)'; version = 0 } },
        @{ Patient = 3; Tooth = '18'; Body = @{ state = 'MISSING'; surfaces = @(); version = 0 } },
        @{ Patient = 8; Tooth = '55'; Body = @{ state = 'CARIES'; surfaces = @('OCCLUSAL'); version = 0 } },
        @{ Patient = 12; Tooth = '21'; Body = @{ state = 'CROWN'; surfaces = @(); version = 0 } }
    )

    $money = @(
        @{ Key = 'charge-1'; Kind = 'charges'; Patient = 1; Day = -7; Body = @{ amount = '150000'; currency = 'SYP'; note = 'حشوة (تجريبي)' } },
        @{ Key = 'payment-1'; Kind = 'payments'; Patient = 1; Day = -7; Body = @{ amount = '100000'; currency = 'SYP'; method = 'CASH' } },
        @{ Key = 'charge-2'; Kind = 'charges'; Patient = 3; Day = -5; Body = @{ amount = '400000'; currency = 'SYP'; note = 'معالجة جذور (تجريبي)' } },
        @{ Key = 'payment-2'; Kind = 'payments'; Patient = 3; Day = -5; Body = @{ amount = '200000'; currency = 'SYP'; method = 'CASH' } },
        @{ Key = 'charge-3'; Kind = 'charges'; Patient = 5; Day = -3; Body = @{ amount = '50'; currency = 'USD'; note = 'تنظيف (تجريبي)' } },
        @{ Key = 'payment-3'; Kind = 'payments'; Patient = 5; Day = -3; Body = @{ amount = '50'; currency = 'USD'; method = 'CASH' } },
        @{ Key = 'charge-4'; Kind = 'charges'; Patient = 8; Day = -2; Body = @{ amount = '100000'; currency = 'SYP'; note = 'فحص (تجريبي)' } }
    )

    $prescriptions = @(
        # Patient 2 has the penicillin allergy whose note names Amoxicillin, so this one raises the warning.
        @{ Key = 'prescription-1'; Patient = 2; ExpectWarning = $true; Body = @{ note = 'وصفة تجريبية لعرض تنبيه الحساسية'
                lines = @(@{ medicine = 'Amoxicillin 500 mg'; dose = 'كبسولة'; frequency = 'كل ٨ ساعات'; duration = '٥ أيام'; note = 'بعد الأكل' }) } },
        @{ Key = 'prescription-2'; Patient = 3; ExpectWarning = $false; Body = @{ note = 'وصفة تجريبية'
                lines = @(@{ medicine = 'Ibuprofen 400 mg'; dose = 'حبة'; frequency = 'عند الألم'; duration = '٣ أيام' }) } }
    )

    return @{ Patients = $patients; Histories = $histories; Appointments = $appointments; Visits = $visits
        Teeth = $teeth; Money = $money; Prescriptions = $prescriptions }
}

function Add-Count {
    param([string]$Name, [switch]$Existing)
    if (-not $script:Counts.Contains($Name)) { $script:Counts[$Name] = @{ Created = 0; Existing = 0 } }
    if ($Existing) { $script:Counts[$Name].Existing++ } else { $script:Counts[$Name].Created++ }
}

$exitCode = 0
$ownPin = $null
$plainPin = $null
$signedIn = $false
try {
    # ---- Arguments (checked before anything is asked or sent) ----
    $Phone = ($Phone -replace '[\s\-]', '')
    if ($Phone -notmatch '^\+9639[0-9]{8}$') { Stop-Script '-Phone must be a Syrian mobile number written as +9639XXXXXXXX (for example +963900000000).' }
    $script:Base = Resolve-ServerBase -Value $Server
    $data = Get-SampleData -DoctorPhone $Phone

    if ($WhatIfPreference) {
        Write-Host ''
        Write-Host 'WhatIf: nothing will be asked or sent. The script would:' -ForegroundColor Cyan
        Write-Host ('  sign in at ' + $script:Base + ' with phone ' + $Phone + ' and PIN ********')
        Write-Host ('  add, unless already there: ' + $data.Patients.Count + ' patients, ' + $data.Histories.Count + ' medical histories, ' +
            $data.Appointments.Count + ' appointments, ' + $data.Visits.Count + ' visits, ' + $data.Teeth.Count + ' teeth,')
        Write-Host ('      ' + $data.Money.Count + ' charges and payments, ' + $data.Prescriptions.Count + ' prescriptions (all fictional)')
        Write-Host '  sign out'
        return
    }

    # ---- Sign in as the doctor ----
    if ($null -eq $Pin) {
        $ownPin = Read-Host ('PIN of ' + $Phone) -AsSecureString
        $Pin = $ownPin
    }
    if ($Pin.Length -eq 0) { Stop-Script 'A PIN is required.' }

    $script:Step = 'connecting'
    $script:Cookies = New-Object System.Net.CookieContainer
    Update-CsrfToken

    $script:Step = 'signing in'
    $bstr = [IntPtr]::Zero
    try {
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Pin)
        $plainPin = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        if ($bstr -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    $login = Invoke-Api -Method 'POST' -Path '/api/auth/login' -Form ('identifier=' + [Uri]::EscapeDataString($Phone) + '&password=' + [Uri]::EscapeDataString($plainPin))
    $plainPin = $null
    Assert-Answer -Answer $login -Allowed @(204)
    $signedIn = $true
    # The session id changes at sign-in, and so does the token.
    Update-CsrfToken

    $script:Step = 'reading the clinic (GET /api/auth/me)'
    $me = Invoke-Api -Method 'GET' -Path '/api/auth/me'
    Assert-Answer -Answer $me
    if ($null -eq $me.Json -or -not $me.Json.id -or -not $me.Json.timezone) { Stop-Script 'The server answered without the clinic.' }
    if ($me.Json.role -ne 'DOCTOR') { Stop-Script 'This account is not the clinic''s doctor. Sign in with the doctor''s phone.' }
    if ($me.Json.license.enforcement) {
        $licenceCode = if ($me.Json.license.enforcement -eq 'READ_ONLY') { 'LICENSE_READ_ONLY' } else { 'LICENSE_BLOCKED' }
        Stop-Script ('The clinic''s licence does not allow writing (403 ' + $licenceCode + '). Activate or extend it first.')
    }
    $script:ClinicId = [string]$me.Json.id
    $offsetHours = Get-ClinicOffsetHours -Zone ([string]$me.Json.timezone)
    $today = [DateTime]::UtcNow.AddHours($offsetHours).Date
    $offset = '+' + $offsetHours.ToString('00', [System.Globalization.CultureInfo]::InvariantCulture) + ':00'
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture

    # ---- Patients (looked up by their fake phone first) ----
    $patientIds = @{}
    foreach ($item in $data.Patients) {
        $script:Step = 'patient ' + $item.Number
        $id = New-RecordId -ClinicId $script:ClinicId -RecordKey ('patient-' + $item.Number)
        $search = Invoke-Api -Method 'GET' -Path ('/api/patients?size=100&q=' + [Uri]::EscapeDataString($item.Body.phone))
        Assert-Answer -Answer $search
        $found = @(Get-Items $search.Json.items | Where-Object { $_.id -eq $id -or ($_.phone -eq $item.Body.phone -and $_.name -eq $item.Body.name) })
        if ($found.Count -gt 0) {
            $patientIds[$item.Number] = [string]$found[0].id
            Add-Count -Name 'Patients' -Existing
        } else {
            $created = Invoke-Api -Method 'POST' -Path '/api/patients' -Body $item.Body -Key $id
            Assert-Answer -Answer $created -Allowed @(201)
            $patientIds[$item.Number] = [string]$created.Json.id
            Add-Count -Name 'Patients'
        }
    }

    # ---- Medical histories (never overwritten once saved) ----
    foreach ($item in $data.Histories) {
        $script:Step = 'medical history of patient ' + $item.Patient
        $path = '/api/patients/' + $patientIds[$item.Patient] + '/medical-history'
        $current = Invoke-Api -Method 'GET' -Path $path
        Assert-Answer -Answer $current
        if ($current.Json.recorded) { Add-Count -Name 'Medical histories' -Existing; continue }
        $saved = Invoke-Api -Method 'PUT' -Path $path -Body $item.Body
        Assert-Answer -Answer $saved
        Add-Count -Name 'Medical histories'
    }

    # ---- Appointments (the booking's id is its Idempotency-Key) ----
    $number = 0
    foreach ($item in $data.Appointments) {
        $number++
        $script:Step = 'appointment ' + $number
        $id = New-RecordId -ClinicId $script:ClinicId -RecordKey ('appointment-' + $number)
        $current = Invoke-Api -Method 'GET' -Path ('/api/appointments/' + $id)
        Assert-Answer -Answer $current -Allowed @(200, 404)
        if ($current.Status -eq 200) { Add-Count -Name 'Appointments' -Existing; continue }
        $body = $item.Body.Clone()
        $body['patientId'] = $patientIds[$item.Patient]
        $body['arrivalAt'] = $today.AddDays($item.Day).ToString('yyyy-MM-dd', $invariant) + 'T' + $item.Time + ':00' + $offset
        $booked = Invoke-Api -Method 'POST' -Path '/api/appointments' -Body $body -Key $id
        Assert-Answer -Answer $booked -Allowed @(201)
        Add-Count -Name 'Appointments'
    }

    # ---- Visits ----
    $number = 0
    foreach ($item in $data.Visits) {
        $number++
        $script:Step = 'visit ' + $number
        $id = New-RecordId -ClinicId $script:ClinicId -RecordKey ('visit-' + $number)
        $path = '/api/patients/' + $patientIds[$item.Patient] + '/visits'
        $history = Invoke-Api -Method 'GET' -Path ($path + '?size=100')
        Assert-Answer -Answer $history
        if (@(Get-Items $history.Json | Where-Object { $_.id -eq $id }).Count -gt 0) { Add-Count -Name 'Visits' -Existing; continue }
        $body = $item.Body.Clone()
        $body['occurredAt'] = $today.AddDays($item.Day).ToString('yyyy-MM-dd', $invariant) + 'T' + $item.Time + ':00' + $offset
        $saved = Invoke-Api -Method 'POST' -Path $path -Body $body -Key $id
        Assert-Answer -Answer $saved -Allowed @(201)
        Add-Count -Name 'Visits'
    }

    # ---- Tooth chart (a tooth that already has a state is left alone) ----
    foreach ($item in $data.Teeth) {
        $script:Step = 'tooth ' + $item.Tooth + ' of patient ' + $item.Patient
        $path = '/api/patients/' + $patientIds[$item.Patient] + '/tooth-chart'
        $chart = Invoke-Api -Method 'GET' -Path $path
        Assert-Answer -Answer $chart
        if (@(Get-Items $chart.Json.teeth | Where-Object { $_.tooth -eq $item.Tooth }).Count -gt 0) { Add-Count -Name 'Teeth' -Existing; continue }
        $saved = Invoke-Api -Method 'PUT' -Path ($path + '/' + $item.Tooth) -Body $item.Body
        Assert-Answer -Answer $saved
        Add-Count -Name 'Teeth'
    }

    # ---- Charges and payments (the entry's id is its Idempotency-Key) ----
    foreach ($item in $data.Money) {
        $script:Step = $item.Key
        $label = if ($item.Kind -eq 'charges') { 'Charges' } else { 'Payments' }
        $id = New-RecordId -ClinicId $script:ClinicId -RecordKey $item.Key
        $path = '/api/patients/' + $patientIds[$item.Patient]
        $ledger = Invoke-Api -Method 'GET' -Path ($path + '/ledger?size=100')
        Assert-Answer -Answer $ledger
        if (@(Get-Items $ledger.Json | Where-Object { $_.id -eq $id }).Count -gt 0) { Add-Count -Name $label -Existing; continue }
        $body = $item.Body.Clone()
        $body['date'] = $today.AddDays($item.Day).ToString('yyyy-MM-dd', $invariant)
        $saved = Invoke-Api -Method 'POST' -Path ($path + '/' + $item.Kind) -Body $body -Key $id
        Assert-Answer -Answer $saved -Allowed @(201)
        Add-Count -Name $label
    }

    # ---- Prescriptions (after the histories, so the allergy is known) ----
    $warned = 0
    $missingWarning = $false
    foreach ($item in $data.Prescriptions) {
        $script:Step = $item.Key
        $id = New-RecordId -ClinicId $script:ClinicId -RecordKey $item.Key
        $path = '/api/patients/' + $patientIds[$item.Patient] + '/prescriptions'
        $current = Invoke-Api -Method 'GET' -Path ($path + '/' + $id)
        Assert-Answer -Answer $current -Allowed @(200, 404)
        if ($current.Status -eq 200) { Add-Count -Name 'Prescriptions' -Existing; continue }
        $issued = Invoke-Api -Method 'POST' -Path $path -Body $item.Body -Key $id
        Assert-Answer -Answer $issued -Allowed @(201)
        Add-Count -Name 'Prescriptions'
        if (@(Get-Items $issued.Json.warnings).Count -gt 0) { $warned++ } elseif ($item.ExpectWarning) { $missingWarning = $true }
    }

    Write-Host ''
    Write-Host 'Sample data is in place (all fictional).' -ForegroundColor Green
    foreach ($name in $script:Counts.Keys) {
        Write-Host ('  {0,-18}: {1} created, {2} already there' -f $name, $script:Counts[$name].Created, $script:Counts[$name].Existing)
    }
    if ($warned -gt 0) { Write-Host ('  Allergy warning raised on ' + $warned + ' new prescription(s), as intended.') }
    if ($missingWarning) {
        Write-Host '  Note: the expected allergy warning was not raised (that patient''s medical history had been changed).' -ForegroundColor Yellow
    }
} catch {
    $exitCode = 1
    $message = $_.Exception.Message
    if ($_.Exception -isnot [System.InvalidOperationException]) { $message = 'Unexpected error (' + $_.Exception.GetType().Name + '): ' + $message }
    Write-Host ''
    Write-Host ('Sample data failed while ' + $(if ($script:Step -match '^(checking|connecting|signing|reading)') { $script:Step } else { 'adding ' + $script:Step }) + ': ' + $message) -ForegroundColor Red
    if ($script:Counts.Count -gt 0) {
        Write-Host 'What was written before this stays. Running the script again adds only what is missing.'
    }
} finally {
    $plainPin = $null
    if ($null -ne $ownPin) { $ownPin.Dispose() }
    if ($signedIn) {
        # Best effort: end the session; a failure here changes nothing.
        $null = Invoke-Api -Method 'POST' -Path '/api/auth/logout'
    }
    $script:CsrfToken = $null
    $script:Cookies = $null
}
exit $exitCode
