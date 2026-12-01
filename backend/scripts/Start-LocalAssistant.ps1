<#
.SYNOPSIS
Runs the clinic app on this computer with the voice assistant, to try it in a browser.

.DESCRIPTION
Use fictional data only: the Gemini free tier may use what you say to improve Google's products.

The script:
1. Asks for your Gemini API key, without showing or saving it. If ASSISTANT_API_KEY is
   already set in this window, that value is used instead.
2. Checks the key and model with one small test call to Gemini.
3. Starts a private MySQL from the installed MySQL program, with its own data in
   .local\assistant-try. The installed MySQL service and its data are never touched.
4. Builds the backend and the web client if they are missing.
5. Starts the app on http://127.0.0.1:8080 and opens your browser.

Press Ctrl+C in this window to stop everything. Accounts and patients you create stay in
.local\assistant-try for the next run. Delete that folder to start over.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File backend\scripts\Start-LocalAssistant.ps1
#>
param(
    [string]$Model = 'gemini-3.5-flash-lite',
    [int]$Port = 8080,
    [int]$MySqlPort = 33082,
    [string]$MySqlBin = 'C:\Program Files\MySQL\MySQL Server 8.0\bin',
    # For automated checks only: skip the test call to Gemini, and do not open a browser.
    [switch]$SkipKeyCheck,
    [switch]$NoBrowser
)
$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$jar = Join-Path $repository 'backend\target\clinics-backend-0.1.0-SNAPSHOT.jar'
$web = Join-Path $repository 'mobile\build\web-connected'
$state = Join-Path $repository '.local\assistant-try'
$data = Join-Path $state 'mysql'
$secretFile = Join-Path $state 'db-password.txt'
$baseUrl = 'https://generativelanguage.googleapis.com/v1beta/openai'

function Step([string]$text) { Write-Host "`n== $text" -ForegroundColor Cyan }

# 1. The key, never echoed or written to disk.
$key = $env:ASSISTANT_API_KEY
if (-not $key) {
    Step 'Gemini API key'
    Write-Host 'Create a free key at https://aistudio.google.com (Get API key), then paste it here.'
    $secure = Read-Host 'API key (hidden)' -AsSecureString
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}
if (-not $key) { throw 'No API key was entered.' }

# 2. One small call that also tells whether this model accepts a required function call.
$toolChoice = 'required'
if (-not $SkipKeyCheck) {
    Step "Checking the key with model $Model"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    function Test-Gemini([string]$choice) {
        $body = @{
            model = $Model
            messages = @(@{ role = 'user'; content = 'test' })
            tools = @(@{ type = 'function'; function = @{ name = 'ping'; description = 'Connection test.'
                parameters = @{ type = 'object'; properties = @{ heard = @{ type = 'string' } } } } })
            tool_choice = $choice
        } | ConvertTo-Json -Depth 10
        try {
            Invoke-RestMethod -Method Post -Uri "$baseUrl/chat/completions" -ContentType 'application/json' `
                -Headers @{ Authorization = "Bearer $key" } -Body $body -TimeoutSec 30 | Out-Null
            return $null
        } catch {
            return $_.Exception.Message
        }
    }
    $problem = Test-Gemini 'required'
    if ($problem) {
        if (-not (Test-Gemini 'auto')) {
            $toolChoice = 'auto'
        } else {
            Write-Host "Gemini did not accept the test call: $problem" -ForegroundColor Red
            Write-Host 'Check that the key was copied completely, or try another model with -Model gemini-3.8-flash.'
            exit 1
        }
    }
    Write-Host "Key accepted (function choice: $toolChoice)." -ForegroundColor Green
}

# 3. Builds, only when missing.
if (-not (Test-Path -LiteralPath $jar)) {
    Step 'Building the backend (first run only)'
    $env:MAVEN_OPTS = '--sun-misc-unsafe-memory-access=allow'
    & mvn --batch-mode --no-transfer-progress -q -f (Join-Path $repository 'backend\pom.xml') `
        "-Dmaven.repo.local=$repository\.tools\m2" package -DskipTests
    if ($LASTEXITCODE -ne 0) { throw 'The backend build failed.' }
}
if (-not (Test-Path -LiteralPath (Join-Path $web 'index.html'))) {
    Step 'Building the web app (first run only)'
    $flutter = Join-Path $repository '.tools\flutter-sdk-3.47.5\bin\flutter.bat'
    if (-not (Test-Path -LiteralPath $flutter)) { $flutter = 'flutter' }
    Push-Location (Join-Path $repository 'mobile')
    try { & $flutter build web --release --dart-define=CLINICS_DEMO=false --output=build/web-connected }
    finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'The web build failed.' }
}

# 4. A private MySQL that only listens on this computer.
$mysqld = Join-Path $MySqlBin 'mysqld.exe'
$mysql = Join-Path $MySqlBin 'mysql.exe'
$mysqladmin = Join-Path $MySqlBin 'mysqladmin.exe'
if (-not (Test-Path -LiteralPath $mysqld)) { throw "MySQL was not found in $MySqlBin. Pass -MySqlBin with its bin folder." }
Step 'Starting the private database'
$fresh = -not (Test-Path -LiteralPath $data)
if ($fresh) {
    New-Item -ItemType Directory -Path $data -Force | Out-Null
    & $mysqld --no-defaults --initialize-insecure "--datadir=$data" "--log-error=$state\mysql.log"
    if ($LASTEXITCODE -ne 0) { throw "MySQL setup failed; see $state\mysql.log" }
}
$server = Start-Process -FilePath $mysqld -WindowStyle Hidden -PassThru -ArgumentList @('--no-defaults',
    "--datadir=`"$data`"", "--port=$MySqlPort", '--bind-address=127.0.0.1', '--mysqlx=0', '--skip-log-bin',
    '--innodb-buffer-pool-size=64M', "--log-error=`"$state\mysql.log`"")
try {
    if (Test-Path -LiteralPath $secretFile) { $env:MYSQL_PWD = (Get-Content -LiteralPath $secretFile -Raw).Trim() }
    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    do {
        Start-Sleep -Milliseconds 400
        & $mysqladmin --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$MySqlPort" -u root ping --silent 2>$null | Out-Null
    } while ($LASTEXITCODE -ne 0 -and [DateTime]::UtcNow -lt $deadline -and -not $server.HasExited)
    if ($LASTEXITCODE -ne 0) { throw "The private database did not start; see $state\mysql.log" }
    if ($fresh) {
        $password = [Guid]::NewGuid().ToString('N')
        "CREATE DATABASE clinics_try CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci; " +
            "ALTER USER 'root'@'localhost' IDENTIFIED BY '$password'; " +
            "CREATE USER 'clinics_try'@'localhost' IDENTIFIED BY '$password'; " +
            "GRANT ALL ON clinics_try.* TO 'clinics_try'@'localhost';" |
            & $mysql --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$MySqlPort" -u root
        if ($LASTEXITCODE -ne 0) { throw 'Creating the private database failed.' }
        # Local, throwaway password for this folder's database only; .local is ignored by Git.
        Set-Content -LiteralPath $secretFile -Value $password -Encoding ascii
        $env:MYSQL_PWD = $password
    }

    # 5. The app itself, on this computer only.
    $env:DB_URL = "jdbc:mysql://127.0.0.1:$MySqlPort/clinics_try?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true"
    $env:DB_USERNAME = 'clinics_try'
    $env:DB_PASSWORD = $env:MYSQL_PWD
    $env:SESSION_COOKIE_SECURE = 'false'
    # Public registration is closed by default; the browser try-out signs up its own clinic.
    $env:CLINICS_REGISTRATION_ENABLED = 'true'
    $env:ASSISTANT_ENABLED = 'true'
    $env:ASSISTANT_API_KEY = $key
    $env:ASSISTANT_MODEL = $Model
    $env:ASSISTANT_TOOL_CHOICE = $toolChoice
    $env:PORT = "$Port"
    $url = "http://127.0.0.1:$Port"
    $opener = if ($NoBrowser) { $null } else { Start-Job -ArgumentList $url -ScriptBlock {
        param($url)
        for ($attempt = 0; $attempt -lt 120; $attempt++) {
            try { Invoke-WebRequest "$url/api/auth/csrf" -UseBasicParsing -TimeoutSec 2 | Out-Null; Start-Process $url; return }
            catch { Start-Sleep -Seconds 1 }
        }
    } }
    Step "Starting the app at $url"
    Write-Host 'Your browser opens when the app is ready. Then:' -ForegroundColor Green
    Write-Host '  1. Create an account with a made-up email, and sign in.'
    Write-Host '  2. Allow the microphone when the browser asks.'
    Write-Host '  3. Hold the blue microphone button, speak one request in Arabic, and release.'
    Write-Host 'Press Ctrl+C in this window to stop.'
    $java = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin\java.exe' } else { 'java' }
    $static = 'file:/' + ($web -replace '\\', '/') + '/'
    & $java -jar $jar "--spring.web.resources.static-locations=$static"
} finally {
    if ($opener) { Stop-Job $opener -ErrorAction SilentlyContinue; Remove-Job $opener -Force -ErrorAction SilentlyContinue }
    if ($server -and -not $server.HasExited) {
        & $mysqladmin --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$MySqlPort" -u root shutdown 2>$null | Out-Null
        if (-not $server.WaitForExit(15000)) { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
    }
    $env:MYSQL_PWD = $null
    $env:ASSISTANT_API_KEY = $null
    Write-Host "`nStopped. Your fictional data stays in $state." -ForegroundColor Cyan
}
