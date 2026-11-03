param(
    [string]$MySqlBin = 'C:\Program Files\MySQL\MySQL Server 8.0\bin',
    [string]$MavenCommand = 'mvn.cmd',
    [int]$Port = 33079,
    [ValidateSet('test', 'verify')][string]$MavenGoal = 'verify'
)
$ErrorActionPreference = 'Stop'
$backendRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent $backendRoot
$runRoot = Join-Path $workspaceRoot ('.local\mysql-test-' + [Guid]::NewGuid().ToString('N'))
$dataRoot = Join-Path $runRoot 'data'
$logPath = Join-Path $runRoot 'mysql.log'
$database = 'clinics_test_' + [Guid]::NewGuid().ToString('N')
$testPassword = [Guid]::NewGuid().ToString('N')
$mysqlServer = Join-Path $MySqlBin 'mysqld.exe'
$mysqlClient = Join-Path $MySqlBin 'mysql.exe'
$mysqlAdmin = Join-Path $MySqlBin 'mysqladmin.exe'
if (-not (Test-Path -LiteralPath $mysqlServer)) { throw 'MySQL server executable was not found.' }
if (-not $env:JAVA_HOME -or -not (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
    throw 'Set JAVA_HOME to a supported JDK before running tests.'
}
$environmentNames = @('DB_URL', 'DB_USERNAME', 'DB_PASSWORD', 'MYSQL_PWD')
$previousEnvironment = @{}
foreach ($environmentName in $environmentNames) {
    $previousEnvironment[$environmentName] = [Environment]::GetEnvironmentVariable($environmentName, 'Process')
}
$server = $null
try {
    $env:MYSQL_PWD = $null
    $portProbe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Port)
    try { $portProbe.Start() } finally { $portProbe.Stop() }
    New-Item -ItemType Directory -Path $dataRoot -Force | Out-Null
    # --no-defaults prevents reading unrelated installed server configuration.
    & $mysqlServer --no-defaults --initialize-insecure "--datadir=$dataRoot" "--log-error=$logPath"
    if ($LASTEXITCODE -ne 0) { throw "Test database initialization failed. Inspect $logPath" }
    $serverArguments = @('--no-defaults', ('--datadir="' + $dataRoot + '"'),
        "--port=$Port", '--bind-address=127.0.0.1', '--mysqlx=0', '--skip-log-bin',
        '--innodb-buffer-pool-size=64M', ('--log-error="' + $logPath + '"'))
    $server = Start-Process -FilePath $mysqlServer -ArgumentList $serverArguments -WindowStyle Hidden -PassThru
    $ready = $false
    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    while ([DateTime]::UtcNow -lt $deadline) {
        if ($server.HasExited) { throw "Disposable MySQL stopped. Inspect $logPath" }
        & $mysqlAdmin --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$Port" -u root ping --silent 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { $ready = $true; break }
        Start-Sleep -Milliseconds 300
    }
    if (-not $ready) { throw 'Disposable MySQL did not become ready.' }
    $listener = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction Stop | Select-Object -First 1
    $listeningProcess = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $listener.OwningProcess)
    # MySQL for Windows may launch a monitored child. Check its exact executable
    # and unique data directory rather than assuming Start-Process's PID owns TCP.
    if (-not $listeningProcess.CommandLine -or
            -not $listeningProcess.CommandLine.Contains($dataRoot) -or
            $listeningProcess.ExecutablePath -ne $mysqlServer) {
        throw 'Refusing database setup: the listening port does not belong to the disposable server.'
    }
    $server = Get-Process -Id $listener.OwningProcess
    $setupSql = "CREATE DATABASE $database CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci; " +
        "ALTER USER 'root'@'localhost' IDENTIFIED BY '$testPassword'; " +
        "CREATE USER 'clinics_test'@'localhost' IDENTIFIED BY '$testPassword'; " +
        "GRANT ALL ON $database.* TO 'clinics_test'@'localhost';"
    $setupSql | & $mysqlClient --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$Port" -u root
    if ($LASTEXITCODE -ne 0) { throw 'Disposable database setup failed.' }
    $env:DB_URL = "jdbc:mysql://127.0.0.1:$Port/${database}?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true"
    $env:DB_USERNAME = 'clinics_test'
    $env:DB_PASSWORD = $testPassword
    Push-Location $backendRoot
    try {
        & $MavenCommand --batch-mode --no-transfer-progress "-Dmaven.repo.local=$workspaceRoot\.tools\m2" $MavenGoal
        $testExitCode = $LASTEXITCODE
    } finally { Pop-Location }
    if ($testExitCode -ne 0) { throw "Backend verification failed with exit code $testExitCode." }
} finally {
    if ($server -and -not $server.HasExited) {
        $env:MYSQL_PWD = $testPassword
        & $mysqlAdmin --no-defaults --protocol=TCP -h 127.0.0.1 "--port=$Port" -u root shutdown 2>$null | Out-Null
        if (-not $server.WaitForExit(10000)) { Stop-Process -Id $server.Id }
    }
    foreach ($environmentName in $environmentNames) {
        [Environment]::SetEnvironmentVariable($environmentName, $previousEnvironment[$environmentName], 'Process')
    }
    # Keep the isolated, ignored run directory for diagnostics; never delete an existing server directory.
}
