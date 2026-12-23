param(
  [string]$ServiceExe = (Join-Path $PSScriptRoot '..\..\build\Win32\Debug\bin\TaskManager.Service.exe'),
  [string]$DbServer = 'localhost',
  [string]$Database = 'delphi_challenge_test',
  [int]$Port = 18281,
  [int]$AuxPort = 18282,
  [string]$SqlCmd = 'sqlcmd'
)

$ErrorActionPreference = 'Stop'

if ($Database -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
  throw "Invalid database name: $Database"
}
if ($Database -ieq 'delphi_challenge') {
  throw 'Refusing to run destructive E2E tests against delphi_challenge. Use a dedicated test database.'
}
if ($Database -notmatch '(?i)test') {
  throw "Refusing to run destructive E2E tests against non-test database '$Database'. Use a dedicated test database."
}

Add-Type -AssemblyName System.Net.Http

if (-not (Test-Path $ServiceExe)) {
  throw "Service executable not found: $ServiceExe. Compile the service first."
}

$script:Processes = New-Object System.Collections.ArrayList
$script:HttpClient = New-Object System.Net.Http.HttpClient
$script:HttpClient.Timeout = [TimeSpan]::FromSeconds(20)

function Assert-True {
  param([bool]$Condition, [string]$Label)
  if (-not $Condition) { throw "ASSERT FAILED: $Label" }
}

function Assert-Equal {
  param($Expected, $Actual, [string]$Label)
  if ("$Expected" -ne "$Actual") {
    throw "ASSERT FAILED [$Label]: expected '$Expected' but got '$Actual'"
  }
}

function Invoke-Sql {
  param([string]$Query)
  $output = & $SqlCmd -S $DbServer -E -d $Database -h -1 -W -Q $Query -b 2>&1
  if ($LASTEXITCODE -ne 0) {
    throw "sqlcmd failed: $($output -join [Environment]::NewLine)"
  }
  return (($output | Out-String).Trim())
}

function Get-ResponseHeader {
  param($Response, [string]$Name)
  $values = $null
  if ($Response.Headers.TryGetValues($Name, [ref]$values)) {
    return ($values -join ', ')
  }
  if (($Response.Content -ne $null) -and $Response.Content.Headers.TryGetValues($Name, [ref]$values)) {
    return ($values -join ', ')
  }
  return ''
}

function Send-Api {
  param(
    [string]$BaseUrl,
    [string]$Method,
    [string]$Path,
    [string]$Body = $null,
    [string]$ApiKey = ''
  )
  $request = New-Object System.Net.Http.HttpRequestMessage
  $request.Method = New-Object System.Net.Http.HttpMethod($Method)
  $request.RequestUri = New-Object System.Uri($BaseUrl + $Path)
  if ($PSBoundParameters.ContainsKey('Body')) {
    $request.Content = New-Object System.Net.Http.StringContent(
      $Body, [System.Text.Encoding]::UTF8, 'application/json')
  }
  if ($ApiKey -ne '') {
    [void]$request.Headers.TryAddWithoutValidation('X-API-Key', $ApiKey)
  }
  $response = $script:HttpClient.SendAsync($request).GetAwaiter().GetResult()
  try {
    $text = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    return [pscustomobject]@{
      Status = [int]$response.StatusCode
      Body = $text
      ContentType = (Get-ResponseHeader $response 'Content-Type')
      Allow = (Get-ResponseHeader $response 'Allow')
      CacheControl = (Get-ResponseHeader $response 'Cache-Control')
      ContentTypeOptions = (Get-ResponseHeader $response 'X-Content-Type-Options')
      Connection = (Get-ResponseHeader $response 'Connection')
    }
  } finally {
    $response.Dispose()
    $request.Dispose()
  }
}

function Assert-Error {
  param($Response, [int]$ExpectedStatus, [string]$ExpectedCode)
  Assert-Equal $ExpectedStatus $Response.Status 'HTTP error status'
  Assert-True ($Response.ContentType -like 'application/json*') 'Error response must be JSON'
  $json = $Response.Body | ConvertFrom-Json
  Assert-Equal $ExpectedCode $json.error.code 'error.code'
}

function Get-Stats {
  param([string]$BaseUrl, [string]$ApiKey = '')
  $r = Send-Api -BaseUrl $BaseUrl -Method 'GET' -Path '/api/v1/statistics' -ApiKey $ApiKey
  Assert-Equal 200 $r.Status 'GET /statistics status'
  Assert-True ($r.ContentType -like 'application/json*') 'GET /statistics JSON content type'
  Assert-Equal 'no-store' $r.CacheControl 'GET /statistics Cache-Control'
  Assert-Equal 'nosniff' $r.ContentTypeOptions 'GET /statistics X-Content-Type-Options'
  Assert-Equal 'close' $r.Connection.ToLowerInvariant() 'GET /statistics Connection close'
  return [pscustomobject]@{
    Raw = $r.Body
    Json = ($r.Body | ConvertFrom-Json)
  }
}

function Wait-PortOpen {
  param([int]$TargetPort, [int]$TimeoutSeconds = 15)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
      $async = $client.BeginConnect('127.0.0.1', $TargetPort, $null, $null)
      if ($async.AsyncWaitHandle.WaitOne(200) -and $client.Connected) {
        $client.EndConnect($async)
        return
      }
    } catch {
    } finally {
      $client.Close()
    }
    Start-Sleep -Milliseconds 100
  }
  throw "Service did not open port $TargetPort within $TimeoutSeconds seconds."
}

function Start-ServiceProcess {
  param(
    [int]$ListenPort,
    [string]$DatabaseName,
    [string]$ApiKey = '',
    [string]$Label = 'f04'
  )
  $env:TASK_LISTEN_HOST = '127.0.0.1'
  $env:TASK_LISTEN_PORT = "$ListenPort"
  $env:TASK_DB_SERVER = $DbServer
  $env:TASK_DB_DATABASE = $DatabaseName
  $env:TASK_DB_ODBC_DRIVER = 'ODBC Driver 17 for SQL Server'
  $env:TASK_DB_ENCRYPT = 'true'
  $env:TASK_DB_TRUST_SERVER_CERTIFICATE = 'true'
  if ($ApiKey -eq '') {
    Remove-Item Env:TASK_API_KEY -ErrorAction SilentlyContinue
  } else {
    $env:TASK_API_KEY = $ApiKey
  }
  $stamp = [Guid]::NewGuid().ToString('N')
  $outLog = Join-Path $env:TEMP "taskmanager_f04_${Label}_${stamp}.out.log"
  $errLog = Join-Path $env:TEMP "taskmanager_f04_${Label}_${stamp}.err.log"
  $process = Start-Process -FilePath $ServiceExe -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput $outLog -RedirectStandardError $errLog
  [void]$script:Processes.Add($process)
  Wait-PortOpen -TargetPort $ListenPort
  return [pscustomobject]@{ Process = $process; OutLog = $outLog; ErrLog = $errLog }
}

function Stop-ServiceProcess {
  param($ServiceProcess)
  if ($null -eq $ServiceProcess) { return }
  $process = $ServiceProcess.Process
  if (($null -ne $process) -and (-not $process.HasExited)) {
    Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
    Wait-Process -Id $process.Id -Timeout 5 -ErrorAction SilentlyContinue
  }
  Start-Sleep -Milliseconds 250
}

function Clear-EnvConfig {
  foreach ($name in @(
    'TASK_LISTEN_HOST','TASK_LISTEN_PORT','TASK_DB_SERVER','TASK_DB_DATABASE',
    'TASK_DB_USER','TASK_DB_PASSWORD','TASK_DB_ODBC_DRIVER','TASK_DB_ENCRYPT',
    'TASK_DB_TRUST_SERVER_CERTIFICATE','TASK_DB_LOGIN_TIMEOUT_SECONDS',
    'TASK_DB_COMMAND_TIMEOUT_SECONDS','TASK_HTTP_READ_TIMEOUT_SECONDS',
    'TASK_HTTP_WRITE_TIMEOUT_SECONDS','TASK_HTTP_MAX_CONNECTIONS',
    'TASK_API_KEY')) {
    Remove-Item "Env:$name" -ErrorAction SilentlyContinue
  }
}

$baseUrl = "http://127.0.0.1:$Port"
$auxUrl = "http://127.0.0.1:$AuxPort"
$mainProcess = $null
$auxProcess = $null
$testKey = [Guid]::NewGuid().ToString('N')

try {
  Write-Host "[1/7] Preparing database '$Database' on '$DbServer'..."
  Invoke-Sql 'TRUNCATE TABLE dbo.Tasks;' | Out-Null

  Write-Host '[2/7] Verifying empty statistics (null average, zero counts)...'
  Clear-EnvConfig
  $mainProcess = Start-ServiceProcess -ListenPort $Port -DatabaseName $Database -Label 'main'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal '{"totalTasks":0,"averagePendingPriority":null,"recentlyCompletedLast7Days":0}' `
    $stats.Raw 'Empty statistics JSON'
  Assert-True ($null -eq $stats.Json.averagePendingPriority) 'Empty average must be JSON null'

  Write-Host '[3/7] Verifying lifecycle transitions and deletions...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{"title":"Task A","priority":2}'
  Assert-Equal 201 $r.Status 'Create task A'
  $taskA = $r.Body | ConvertFrom-Json
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{"title":"Task B","priority":4}'
  Assert-Equal 201 $r.Status 'Create task B'
  $taskB = $r.Body | ConvertFrom-Json

  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 2 ([int]$stats.Json.totalTasks) 'Total after two pending tasks'
  Assert-Equal 3 ([double]$stats.Json.averagePendingPriority) 'Pending average (2+4)/2'
  Assert-Equal 0 ([int]$stats.Json.recentlyCompletedLast7Days) 'No recent completions initially'

  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$($taskA.id)/status" -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'Complete task A'
  $completedA = $r.Body | ConvertFrom-Json
  $firstAt = [string]$completedA.completedAt
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 4 ([double]$stats.Json.averagePendingPriority) 'Average excludes completed task'
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'Completed task counted recently'

  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$($taskA.id)/status" -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'Complete task A again'
  Assert-Equal $firstAt ([string](($r.Body | ConvertFrom-Json).completedAt)) 'COMPLETED->COMPLETED preserves timestamp'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'Idempotent completion counted once'

  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$($taskA.id)/status" -Body '{"status":"PENDING"}'
  Assert-Equal 200 $r.Status 'Return task A to pending'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 3 ([double]$stats.Json.averagePendingPriority) 'Pending average restored'
  Assert-Equal 0 ([int]$stats.Json.recentlyCompletedLast7Days) 'Pending task not counted recently'

  Start-Sleep -Milliseconds 150
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$($taskA.id)/status" -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'Complete task A after pending'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 4 ([double]$stats.Json.averagePendingPriority) 'Average after second completion'
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'New completion counted recently'

  $r = Send-Api -BaseUrl $baseUrl -Method 'DELETE' -Path "/api/v1/tasks/$($taskB.id)"
  Assert-Equal 204 $r.Status 'Delete pending task B'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 1 ([int]$stats.Json.totalTasks) 'Total after deleting pending task'
  Assert-True ($null -eq $stats.Json.averagePendingPriority) 'No pending tasks must return null average'
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'Recent completion remains after deleting other task'

  $r = Send-Api -BaseUrl $baseUrl -Method 'DELETE' -Path "/api/v1/tasks/$($taskA.id)"
  Assert-Equal 204 $r.Status 'Delete completed task A'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 0 ([int]$stats.Json.totalTasks) 'Total after deleting all tasks'
  Assert-True ($null -eq $stats.Json.averagePendingPriority) 'Empty average is null'
  Assert-Equal 0 ([int]$stats.Json.recentlyCompletedLast7Days) 'Deleted completion excluded'

  Write-Host '[4/7] Verifying real SQL Server window, persisted data and list consistency...'
  Invoke-Sql @"
SET NOCOUNT ON;
INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt) VALUES
 (N'Pending 1', 1, 'PENDING', NULL),
 (N'Pending 3', 3, 'PENDING', NULL),
 (N'Recent inside', 5, 'COMPLETED', DATEADD(hour, -167, SYSUTCDATETIME())),
 (N'Too old', 5, 'COMPLETED', DATEADD(day, -8, SYSUTCDATETIME())),
 (N'Future', 5, 'COMPLETED', DATEADD(minute, 5, SYSUTCDATETIME())),
 (N'Lower boundary at insert', 5, 'COMPLETED', DATEADD(day, -7, SYSUTCDATETIME()));
"@ | Out-Null
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 6 ([int]$stats.Json.totalTasks) 'Total includes pending, completed and excluded-window rows'
  Assert-Equal 2 ([double]$stats.Json.averagePendingPriority) 'Pending average from persisted priorities 1 and 3'
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'Only completion inside inclusive rolling window counts'

  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'List for consistency check'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 6 @($items).Count 'Statistics total must match persisted task list'
  $pending = @($items | Where-Object { $_.status -eq 'PENDING' })
  $pendingAvg = (($pending | Measure-Object -Property priority -Average).Average)
  Assert-Equal 2 ([double]$pendingAvg) 'Statistics average must match pending rows in list'

  Write-Host '[5/7] Verifying method/routing and restart persistence...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/statistics' -Body '{}'
  Assert-Error $r 405 'METHOD_NOT_ALLOWED'
  Assert-Equal 'GET' $r.Allow 'Allow header for statistics'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/statistics/extra'
  Assert-Error $r 404 'NOT_FOUND'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/statistics?ignored=1'
  Assert-Equal 200 $r.Status 'Query string ignored on statistics route'

  Stop-ServiceProcess $mainProcess
  $mainProcess = Start-ServiceProcess -ListenPort $Port -DatabaseName $Database -Label 'restart'
  $stats = Get-Stats -BaseUrl $baseUrl
  Assert-Equal 6 ([int]$stats.Json.totalTasks) 'Statistics persisted across service restart'
  Assert-Equal 2 ([double]$stats.Json.averagePendingPriority) 'Average persisted across restart'
  Assert-Equal 1 ([int]$stats.Json.recentlyCompletedLast7Days) 'Recent count persisted across restart'
  Stop-ServiceProcess $mainProcess
  $mainProcess = $null

  Write-Host '[6/7] Verifying API key enforcement on statistics...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -ApiKey $testKey -Label 'apikey'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics'
  Assert-Error $r 401 'UNAUTHORIZED'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics' -ApiKey 'wrong-key'
  Assert-Error $r 401 'UNAUTHORIZED'
  $stats = Get-Stats -BaseUrl $auxUrl -ApiKey $testKey
  Assert-Equal 6 ([int]$stats.Json.totalTasks) 'Authorized statistics with API key'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host '[7/7] Verifying unavailable database maps to 503...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort `
    -DatabaseName 'delphi_challenge_missing_db_xyz' -Label 'dbfail'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics'
  Assert-Error $r 503 'DATABASE_UNAVAILABLE'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host 'ALL F04 E2E CHECKS PASSED'
} finally {
  Stop-ServiceProcess $mainProcess
  Stop-ServiceProcess $auxProcess
  foreach ($process in $script:Processes) {
    try {
      if (($null -ne $process) -and (-not $process.HasExited)) {
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
      }
    } catch { }
  }
  Clear-EnvConfig
  try { Invoke-Sql 'TRUNCATE TABLE dbo.Tasks;' | Out-Null } catch { }
}
