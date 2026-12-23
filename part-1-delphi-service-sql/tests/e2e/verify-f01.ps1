param(
  [string]$ServiceExe = (Join-Path $PSScriptRoot '..\..\build\Win32\Debug\bin\TaskManager.Service.exe'),
  [string]$DbServer = 'localhost',
  [string]$Database = 'delphi_challenge_test',
  [int]$Port = 18081,
  [int]$AuxPort = 18082,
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
    [string]$ContentType = 'application/json',
    [string]$ApiKey = ''
  )
  $request = New-Object System.Net.Http.HttpRequestMessage
  $request.Method = New-Object System.Net.Http.HttpMethod($Method)
  $request.RequestUri = New-Object System.Uri($BaseUrl + $Path)
  if ($PSBoundParameters.ContainsKey('Body')) {
    $request.Content = New-Object System.Net.Http.StringContent(
      $Body, [System.Text.Encoding]::UTF8, $ContentType)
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
      Location = (Get-ResponseHeader $response 'Location')
      Allow = (Get-ResponseHeader $response 'Allow')
    }
  } finally {
    $response.Dispose()
    $request.Dispose()
  }
}

function Send-RawBytes {
  param(
    [int]$TargetPort,
    [byte[]]$Bytes,
    [int]$ReadTimeoutMs = 5000,
    [int]$DelayBeforeWriteMs = 0
  )
  $client = New-Object System.Net.Sockets.TcpClient
  $watch = [System.Diagnostics.Stopwatch]::StartNew()
  $raw = ''
  try {
    $client.Connect('127.0.0.1', $TargetPort)
    if ($DelayBeforeWriteMs -gt 0) {
      Start-Sleep -Milliseconds $DelayBeforeWriteMs
    }
    $stream = $client.GetStream()
    $stream.ReadTimeout = $ReadTimeoutMs
    $stream.WriteTimeout = $ReadTimeoutMs
    if ($Bytes.Length -gt 0) {
      $stream.Write($Bytes, 0, $Bytes.Length)
    }
    $buffer = New-Object byte[] 4096
    $memory = New-Object System.IO.MemoryStream
    try {
      while ($true) {
        $read = $stream.Read($buffer, 0, $buffer.Length)
        if ($read -le 0) { break }
        $memory.Write($buffer, 0, $read)
      }
    } catch {
      # Timeout/RST while reading the early rejection response: keep bytes.
    }
    $watch.Stop()
    $raw = [System.Text.Encoding]::UTF8.GetString($memory.ToArray())
  } finally {
    $watch.Stop()
    $client.Close()
  }
  $split = $raw.IndexOf("`r`n`r`n")
  $status = 0
  $body = ''
  if ($split -ge 0) {
    $head = $raw.Substring(0, $split)
    $body = $raw.Substring($split + 4)
    $firstLine = ($head -split "`r`n")[0]
    if ($firstLine -match '^HTTP/1\.[01]\s+(\d{3})') {
      $status = [int]$Matches[1]
    }
  }
  return [pscustomobject]@{
    Status = $status
    Body = $body
    Raw = $raw
    ElapsedMs = [int]$watch.ElapsedMilliseconds
  }
}

function Assert-RawError {
  param($Response, [int]$ExpectedStatus, [string]$ExpectedCode, [int]$MaxElapsedMs = 4000)
  Assert-Equal $ExpectedStatus $Response.Status 'raw HTTP error status'
  Assert-True ($Response.ElapsedMs -le $MaxElapsedMs) "early response took $($Response.ElapsedMs)ms"
  $json = $Response.Body | ConvertFrom-Json
  Assert-Equal $ExpectedCode $json.error.code 'raw error.code'
  Assert-True (-not [string]::IsNullOrWhiteSpace($json.error.message)) 'raw error.message'
  return $json
}

function New-ChunkedPostBytes {
  param([int]$TargetPort, [string]$Body, [string]$TrailerLines = '')
  $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
  $ms = New-Object System.IO.MemoryStream
  $head = [System.Text.Encoding]::ASCII.GetBytes(
    "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$TargetPort`r`n" +
    "Content-Type: application/json`r`nTransfer-Encoding: chunked`r`n`r`n")
  $ms.Write($head, 0, $head.Length)
  $sizeLine = [System.Text.Encoding]::ASCII.GetBytes(("{0:x}`r`n" -f $bodyBytes.Length))
  $ms.Write($sizeLine, 0, $sizeLine.Length)
  $ms.Write($bodyBytes, 0, $bodyBytes.Length)
  $chunkEnd = [System.Text.Encoding]::ASCII.GetBytes("`r`n0`r`n")
  $ms.Write($chunkEnd, 0, $chunkEnd.Length)
  if ($TrailerLines -ne '') {
    $trailerBytes = [System.Text.Encoding]::ASCII.GetBytes($TrailerLines + "`r`n")
    $ms.Write($trailerBytes, 0, $trailerBytes.Length)
  }
  $final = [System.Text.Encoding]::ASCII.GetBytes("`r`n")
  $ms.Write($final, 0, $final.Length)
  return ,$ms.ToArray()
}

function Assert-Error {
  param($Response, [int]$ExpectedStatus, [string]$ExpectedCode, [string]$ExpectedField = '')
  Assert-Equal $ExpectedStatus $Response.Status 'HTTP error status'
  Assert-True ($Response.ContentType -like 'application/json*') 'Error response must be JSON'
  $json = $Response.Body | ConvertFrom-Json
  Assert-Equal $ExpectedCode $json.error.code 'error.code'
  Assert-True (-not [string]::IsNullOrWhiteSpace($json.error.message)) 'error.message must be present'
  if ($ExpectedField -ne '') {
    $fields = @($json.error.details | ForEach-Object { $_.field })
    Assert-True ($fields -contains $ExpectedField) "error.details must contain field '$ExpectedField'"
  }
  return $json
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
    [string]$Label = 'service',
    [string]$HttpReadTimeoutSeconds = '',
    [string]$HttpWriteTimeoutSeconds = '',
    [string]$HttpMaxConnections = ''
  )
  $env:TASK_LISTEN_HOST = '127.0.0.1'
  $env:TASK_LISTEN_PORT = "$ListenPort"
  $env:TASK_DB_SERVER = $DbServer
  $env:TASK_DB_DATABASE = $DatabaseName
  $env:TASK_DB_ODBC_DRIVER = 'ODBC Driver 17 for SQL Server'
  $env:TASK_DB_ENCRYPT = 'true'
  $env:TASK_DB_TRUST_SERVER_CERTIFICATE = 'true'
  if ($HttpReadTimeoutSeconds -eq '') {
    Remove-Item Env:TASK_HTTP_READ_TIMEOUT_SECONDS -ErrorAction SilentlyContinue
  } else {
    $env:TASK_HTTP_READ_TIMEOUT_SECONDS = $HttpReadTimeoutSeconds
  }
  if ($HttpWriteTimeoutSeconds -eq '') {
    Remove-Item Env:TASK_HTTP_WRITE_TIMEOUT_SECONDS -ErrorAction SilentlyContinue
  } else {
    $env:TASK_HTTP_WRITE_TIMEOUT_SECONDS = $HttpWriteTimeoutSeconds
  }
  if ($HttpMaxConnections -eq '') {
    Remove-Item Env:TASK_HTTP_MAX_CONNECTIONS -ErrorAction SilentlyContinue
  } else {
    $env:TASK_HTTP_MAX_CONNECTIONS = $HttpMaxConnections
  }
  if ($ApiKey -eq '') {
    Remove-Item Env:TASK_API_KEY -ErrorAction SilentlyContinue
  } else {
    $env:TASK_API_KEY = $ApiKey
  }
  $stamp = [Guid]::NewGuid().ToString('N')
  $outLog = Join-Path $env:TEMP "taskmanager_e2e_${Label}_${stamp}.out.log"
  $errLog = Join-Path $env:TEMP "taskmanager_e2e_${Label}_${stamp}.err.log"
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
  Write-Host "[1/12] Preparing database '$Database' on '$DbServer'..."
  Invoke-Sql 'TRUNCATE TABLE dbo.Tasks;' | Out-Null

  Write-Host '[2/12] Starting service and checking initial list...'
  Clear-EnvConfig
  $mainProcess = Start-ServiceProcess -ListenPort $Port -DatabaseName $Database -Label 'main'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'GET /tasks status'
  Assert-True ($r.ContentType -like 'application/json*') 'GET /tasks content type'
  Assert-Equal '[]' $r.Body 'Initial task list'

  Write-Host '[3/12] Creating tasks and listing persisted data...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"  Revisar contrato  ","priority":2}'
  Assert-Equal 201 $r.Status 'POST /tasks status'
  $task1 = $r.Body | ConvertFrom-Json
  $id1 = [int]$task1.id
  Assert-True ($id1 -gt 0) 'Created task id'
  Assert-Equal 'Revisar contrato' $task1.title 'Trimmed title'
  Assert-Equal 2 $task1.priority 'Priority'
  Assert-Equal 'PENDING' $task1.status 'Initial status'
  Assert-True ($null -eq $task1.completedAt) 'Initial completedAt must be null'
  Assert-Equal "/api/v1/tasks/$id1" $r.Location 'Location header'

  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"Second task","priority":4}'
  Assert-Equal 201 $r.Status 'POST second task'
  $task2 = $r.Body | ConvertFrom-Json
  $id2 = [int]$task2.id
  Assert-True ($id2 -gt $id1) 'Second task id'

  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'GET list status'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 2 @($items).Count 'List count'
  Assert-Equal 'Revisar contrato' $items[0].title 'First list item title'
  Assert-Equal 'Second task' $items[1].title 'Second list item title'

  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path "/api/v1/tasks/$id1"
  Assert-Equal 200 $r.Status 'GET task by id'
  Assert-Equal 'Revisar contrato' (($r.Body | ConvertFrom-Json).title) 'GET task title'

  Write-Host '[4/12] Verifying status transitions and completion timestamps...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$id1/status" `
    -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'PATCH -> COMPLETED'
  $completed1 = $r.Body | ConvertFrom-Json
  Assert-Equal 'COMPLETED' $completed1.status 'Status after completion'
  $firstAt = [string]$completed1.completedAt
  Assert-True ($firstAt.Length -eq 24 -and $firstAt.EndsWith('Z')) 'completedAt ISO-8601 UTC format'

  Start-Sleep -Milliseconds 180
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$id1/status" `
    -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'PATCH -> COMPLETED idempotent'
  $completedSame = $r.Body | ConvertFrom-Json
  Assert-Equal $firstAt ([string]$completedSame.completedAt) 'COMPLETED -> COMPLETED preserves timestamp'

  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$id1/status" `
    -Body '{"status":"PENDING"}'
  Assert-Equal 200 $r.Status 'PATCH -> PENDING'
  $pending = $r.Body | ConvertFrom-Json
  Assert-Equal 'PENDING' $pending.status 'Status after returning to pending'
  Assert-True ($null -eq $pending.completedAt) 'completedAt cleared on PENDING'

  Start-Sleep -Milliseconds 180
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$id1/status" `
    -Body '{"status":"COMPLETED"}'
  Assert-Equal 200 $r.Status 'PATCH -> COMPLETED again'
  $completed2 = $r.Body | ConvertFrom-Json
  $secondAt = [string]$completed2.completedAt
  Assert-True ($secondAt.Length -eq 24 -and $secondAt.EndsWith('Z')) 'second completedAt format'
  Assert-True ($secondAt -ne $firstAt) 'Completing again establishes a new timestamp'

  $dbTimestamp = Invoke-Sql "SET NOCOUNT ON; SELECT CONVERT(varchar(23), CompletedAt, 126) FROM dbo.Tasks WHERE Id = $id1;"
  Assert-Equal $secondAt.Substring(0, 23) $dbTimestamp 'SQL Server CompletedAt matches API response'

  Write-Host '[5/12] Verifying validation, missing tasks and failure responses...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{"title":"","priority":1}'
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'title')
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{"title":"ok","priority":1,"extra":true}'
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'extra')
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{bad'
  [void](Assert-Error $r 400 'INVALID_JSON')
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"text","priority":1}' -ContentType 'text/plain'
  [void](Assert-Error $r 415 'UNSUPPORTED_MEDIA_TYPE')
  $r = Send-Api -BaseUrl $baseUrl -Method 'POST' -Path '/api/v1/tasks' -Body ('x' * 70000)
  [void](Assert-Error $r 413 'PAYLOAD_TOO_LARGE')
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path "/api/v1/tasks/$id1/status" -Body '{"status":"DONE"}'
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'status')
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks/999999'
  [void](Assert-Error $r 404 'NOT_FOUND')
  $r = Send-Api -BaseUrl $baseUrl -Method 'PATCH' -Path '/api/v1/tasks/999999/status' -Body '{"status":"COMPLETED"}'
  [void](Assert-Error $r 404 'NOT_FOUND')
  $r = Send-Api -BaseUrl $baseUrl -Method 'DELETE' -Path '/api/v1/tasks/999999'
  [void](Assert-Error $r 404 'NOT_FOUND')
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks/abc'
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'id')
  $r = Send-Api -BaseUrl $baseUrl -Method 'PUT' -Path '/api/v1/tasks' -Body '{}'
  [void](Assert-Error $r 405 'METHOD_NOT_ALLOWED')
  Assert-Equal 'GET, POST' $r.Allow 'Allow header for /tasks'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/statistics'
  Assert-Equal 200 $r.Status 'GET /statistics status'
  $stats = $r.Body | ConvertFrom-Json
  Assert-Equal 2 ([int]$stats.totalTasks) 'Statistics total matches persisted list'
  Assert-Equal 4 ([int]$stats.averagePendingPriority) 'Statistics pending average'
  Assert-Equal 1 ([int]$stats.recentlyCompletedLast7Days) 'Statistics recent completions'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 2 @($items).Count 'Failed mutations did not change list'

  Write-Host '[6/12] Restarting service and verifying persistence...'
  Stop-ServiceProcess $mainProcess
  $mainProcess = Start-ServiceProcess -ListenPort $Port -DatabaseName $Database -Label 'restart'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'GET after restart'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 2 @($items).Count 'Persisted task count after restart'
  Assert-Equal 'COMPLETED' $items[0].status 'Persisted status after restart'
  Assert-Equal $secondAt ([string]$items[0].completedAt) 'Persisted completedAt after restart'
  Assert-Equal 'PENDING' $items[1].status 'Second persisted status'

  Write-Host '[7/12] Deleting a task and verifying removal...'
  $r = Send-Api -BaseUrl $baseUrl -Method 'DELETE' -Path "/api/v1/tasks/$id2"
  Assert-Equal 204 $r.Status 'DELETE status'
  Assert-Equal '' $r.Body 'DELETE body must be empty'
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path "/api/v1/tasks/$id2"
  [void](Assert-Error $r 404 'NOT_FOUND')
  $r = Send-Api -BaseUrl $baseUrl -Method 'GET' -Path '/api/v1/tasks'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 1 @($items).Count 'List after delete'
  Assert-Equal '1' (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') 'SQL row count after delete'
  Stop-ServiceProcess $mainProcess
  $mainProcess = $null

  Write-Host '[8/12] Verifying unavailable database surfaces as HTTP 503...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort `
    -DatabaseName 'delphi_challenge_missing_db_xyz' -Label 'dbfail'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
  [void](Assert-Error $r 503 'DATABASE_UNAVAILABLE')
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"Unsaved","priority":1}'
  [void](Assert-Error $r 503 'DATABASE_UNAVAILABLE')
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics'
  [void](Assert-Error $r 503 'DATABASE_UNAVAILABLE')
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host '[9/12] Verifying optional API key enforcement and buffered body precedence...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -ApiKey $testKey -Label 'apikey'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
  $json = Assert-Error $r 401 'UNAUTHORIZED'
  Assert-True ($r.Body -notlike "*$testKey*") 'Error body must not expose the API key'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks' -ApiKey 'wrong-key'
  [void](Assert-Error $r 401 'UNAUTHORIZED')
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks' -ApiKey $testKey
  Assert-Equal 200 $r.Status 'Authorized GET with API key'
  $items = $r.Body | ConvertFrom-Json
  Assert-Equal 1 @($items).Count 'Authorized list count'
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics'
  [void](Assert-Error $r 401 'UNAUTHORIZED')
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/statistics' -ApiKey $testKey
  Assert-Equal 200 $r.Status 'Authorized GET statistics with API key'
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"Authorized task","priority":3}' -ApiKey $testKey
  Assert-Equal 201 $r.Status 'Authorized POST with API key'
  # Horse/Indy buffers the request body before invoking Horse middleware. Auth
  # still wins over body-size/JSON handling: without the key an oversized body
  # returns 401; with the key the middleware returns 413.
  $oversizeAuthBody = 'x' * 70000
  $oversizeAuthHeaders = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: $($oversizeAuthBody.Length)`r`n`r`n" +
    $oversizeAuthBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($oversizeAuthHeaders)) -ReadTimeoutMs 5000
  [void](Assert-RawError $raw 401 'UNAUTHORIZED' 5000)
  Assert-True ($raw.Body -notlike "*$testKey*") 'Raw 401 must not expose the API key'
  $oversizeAuthHeadersWithKey = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: $($oversizeAuthBody.Length)`r`n" +
    "X-API-Key: $testKey`r`n`r`n" + $oversizeAuthBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($oversizeAuthHeadersWithKey)) -ReadTimeoutMs 5000
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 5000)
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host '[10/12] Verifying Horse/Indy body limits, chunked handling, timeouts and %3F...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '1' -Label 'transport'

  # 10.1 Content-Length acima do limite com corpo real: Horse/Indy lê o corpo
  # antes do middleware; o limite da API retorna 413 sem processar a rota.
  $oversizeBody = 'x' * 70000
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: $($oversizeBody.Length)`r`n`r`n" +
    $oversizeBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req)) -ReadTimeoutMs 5000
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 5000)

  # 10.2 Chunked com corpo real acima de 65.536 bytes: Indy decodifica os chunks
  # e o middleware de tamanho retorna 413 (sem garantia de rejeição antecipada).
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort -Body ('x' * 70000)) -ReadTimeoutMs 5000
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 5000)

  # 10.3 Chunked válido dentro do limite continua funcionando (201).
  $jsonBody = '{"title":"Chunked task","priority":3}'
  $jsonBytes = [System.Text.Encoding]::UTF8.GetBytes($jsonBody)
  $half = [int]($jsonBytes.Length / 2)
  $ms = New-Object System.IO.MemoryStream
  $headBytes = [System.Text.Encoding]::ASCII.GetBytes(
    "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nTransfer-Encoding: chunked`r`n`r`n")
  $ms.Write($headBytes, 0, $headBytes.Length)
  $line1 = [System.Text.Encoding]::ASCII.GetBytes(("{0:x}`r`n" -f $half))
  $ms.Write($line1, 0, $line1.Length)
  $ms.Write($jsonBytes, 0, $half)
  $crlf = [System.Text.Encoding]::ASCII.GetBytes("`r`n")
  $ms.Write($crlf, 0, $crlf.Length)
  $line2 = [System.Text.Encoding]::ASCII.GetBytes(("{0:x}`r`n" -f ($jsonBytes.Length - $half)))
  $ms.Write($line2, 0, $line2.Length)
  $ms.Write($jsonBytes, $half, $jsonBytes.Length - $half)
  $ms.Write($crlf, 0, $crlf.Length)
  $endChunk = [System.Text.Encoding]::ASCII.GetBytes("0`r`n`r`n")
  $ms.Write($endChunk, 0, $endChunk.Length)
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes $ms.ToArray()
  Assert-Equal 201 $raw.Status 'valid chunked request status'
  $chunkedTask = $raw.Body | ConvertFrom-Json
  Assert-Equal 'Chunked task' $chunkedTask.title 'valid chunked request title'
  Assert-Equal 'PENDING' $chunkedTask.status 'valid chunked request status field'

  # 10.4 Trailer chunked desconhecido é aceito (Indy entrega apenas o corpo).
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Chunked trailer task","priority":4}' `
      -TrailerLines 'X-Checksum: abc123')
  Assert-Equal 201 $raw.Status 'valid chunked request with trailer status'
  Assert-Equal 'Chunked trailer task' (($raw.Body | ConvertFrom-Json).title) 'valid trailer task title'

  # 10.5 Limitações documentadas do provedor Indy: trailers malformado e
  # proibido são ignorados pelo Indy e não rejeitados pela aplicação; com corpo
  # válido a requisição é aceita e persistida normalmente (201).
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Malformed trailer accepted","priority":1}' `
      -TrailerLines 'BadTrailerWithoutColon') -ReadTimeoutMs 3000
  Assert-Equal 201 $raw.Status 'malformed trailer must be ignored by Indy and valid request accepted'
  Assert-Equal 'Malformed trailer accepted' (($raw.Body | ConvertFrom-Json).title) 'malformed trailer body title preserved'
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Forbidden trailer accepted","priority":2}' `
      -TrailerLines 'Content-Length: 1') -ReadTimeoutMs 3000
  Assert-Equal 201 $raw.Status 'forbidden trailer must be ignored by Indy and valid request accepted'
  Assert-Equal 'Forbidden trailer accepted' (($raw.Body | ConvertFrom-Json).title) 'forbidden trailer body title preserved'

  $countBefore = [int](Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;')

  # 10.5a Content-Length com espaço antes dos dois-pontos é rejeitado pelo
  # Indy no nível do provedor com 411 (sem corpo JSON) e não persiste tarefa.
  $spaceHeaderBody = '{"title":"Header whitespace must not persist","priority":1}'
  $spaceHeaderLen = [System.Text.Encoding]::UTF8.GetByteCount($spaceHeaderBody)
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length : $spaceHeaderLen`r`n`r`n" +
    $spaceHeaderBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req)) -ReadTimeoutMs 3000
  Assert-Equal 411 $raw.Status 'Content-Length with space before colon must be rejected by Indy (411)'
  Assert-Equal $countBefore ([int](Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;')) 'header whitespace before colon must not persist a task'

  # 10.5b Content-Length duplicado (mesmo valor) e CTL em valor de cabeçalho
  # não recebem a checagem estrita do antigo host; o Indy encaminha a requests
  # e a validação de negócio rejeita o corpo inválido sem persistir.
  $invalidBody = '{"title":"","priority":1}'
  $invalidLen = [System.Text.Encoding]::UTF8.GetByteCount($invalidBody)
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: $invalidLen`r`nContent-Length: $invalidLen`r`n`r`n" +
    $invalidBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req)) -ReadTimeoutMs 3000
  [void](Assert-RawError $raw 400 'VALIDATION_ERROR' 3000)
  Assert-Equal $countBefore ([int](Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;')) 'duplicate Content-Length must not persist a task'
  $vt = [char]11
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: $vt$invalidLen`r`n`r`n" + $invalidBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req)) -ReadTimeoutMs 3000
  [void](Assert-RawError $raw 400 'VALIDATION_ERROR' 3000)
  Assert-Equal $countBefore ([int](Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;')) 'CTL header value must not persist a task'

  # 10.5c OWS válido (SP/HTAB) ao redor de valores continua aceito.
  $owsBody = '{"title":"OWS header accepted","priority":2}'
  $owsLen = [System.Text.Encoding]::UTF8.GetByteCount($owsBody)
  $owsReq = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length:`t $owsLen `t`r`n`r`n$owsBody"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($owsReq))
  Assert-Equal 201 $raw.Status 'SP/HTAB OWS around Content-Length must be accepted'
  $owsTeBody = '{"title":"OWS TE accepted","priority":2}'
  $owsTeLen = [System.Text.Encoding]::UTF8.GetByteCount($owsTeBody)
  $owsTeChunked = ("{0:x}`r`n" -f $owsTeLen) + $owsTeBody + "`r`n0`r`n`r`n"
  $owsTeReq = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nTransfer-Encoding:`t chunked `t`r`n`r`n$owsTeChunked"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($owsTeReq))
  Assert-Equal 201 $raw.Status 'SP/HTAB OWS around Transfer-Encoding must be accepted'
  Assert-Equal ($countBefore + 2) ([int](Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;')) 'only OWS-valid requests persisted tasks'

  # 10.6 Timeout de leitura do socket (TASK_HTTP_READ_TIMEOUT_SECONDS=1):
  # corpo parcial faz o provedor encerrar a conexão sem resposta HTTP; não há
  # mais a garantia de JSON 408 do host customizado anterior.
  $partialBody = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 50`r`n`r`n{`"title`":"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($partialBody)) -ReadTimeoutMs 3500
  Assert-Equal 0 $raw.Status 'partial body read timeout closes the connection without an HTTP response'

  # 10.7 O serviço permanece saudável após as tentativas abusivas.
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'Service healthy after transport abuse'
  Assert-Equal ($countBefore + 2) @(($r.Body | ConvertFrom-Json)).Count 'Transport abuse must not persist extra tasks'

  # 10.8 Normalização %3F: '?' percent-encoded não vira separador de query.
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes(
    "GET /api/v1/tasks%3Fignored=1 HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n"))
  [void](Assert-RawError $raw 404 'NOT_FOUND' 2000)
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes(
    "GET /api/v1/tasks?ignored=1 HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n"))
  Assert-Equal 200 $raw.Status 'Literal query string still routes to task list'

  # 10.9 Latência: 20 GETs sequenciais não devem exibir pausas de ~500 ms.
  $maxLatencyMs = 0
  foreach ($latencyAttempt in 1..20) {
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks/999999999'
    $watch.Stop()
    Assert-Equal 404 $r.Status 'Latency probe status'
    if ($watch.ElapsedMilliseconds -gt $maxLatencyMs) {
      $maxLatencyMs = $watch.ElapsedMilliseconds
    }
  }
  Assert-True ($maxLatencyMs -lt 450) "Sequential HTTP latency must avoid ~500ms stalls (max=${maxLatencyMs}ms)"

  # 10.10 Rejeições de transporte não devem gerar logs ERROR no serviço.
  $transportLog = ''
  if (Test-Path $auxProcess.OutLog) {
    $transportLog = Get-Content $auxProcess.OutLog -Raw -ErrorAction SilentlyContinue
  }
  Assert-True ($transportLog -notmatch '\[ERROR\]') 'Transport-level rejections must not produce ERROR logs'

  Stop-ServiceProcess $auxProcess
  $auxProcess = $null
  Write-Host '[11/12] Verifying JSON nesting guard for POST/PATCH and malformed inputs...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpMaxConnections '8' -Label 'json'
  $deep64k = ('[' * 32768) + (']' * 32768)
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' -Body $deep64k
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'body')
  $seedTask = (Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"Seed for patch depth","priority":1}').Body | ConvertFrom-Json
  $seedId = [int]$seedTask.id
  $r = Send-Api -BaseUrl $auxUrl -Method 'PATCH' -Path "/api/v1/tasks/$seedId/status" `
    -Body $deep64k
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'body')
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body ('{"title":"ok","priority":1,"nested":' + ('[' * 100) + (']' * 100) + '}')
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'body')
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' -Body ('[' * 65536)
  [void](Assert-Error $r 400 'VALIDATION_ERROR' 'body')
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' -Body '{"title":'
  [void](Assert-Error $r 400 'INVALID_JSON')
  $r = Send-Api -BaseUrl $auxUrl -Method 'PATCH' -Path "/api/v1/tasks/$seedId/status" `
    -Body '{"status":'
  [void](Assert-Error $r 400 'INVALID_JSON')
  # Brackets/escapes inside strings must not count as nesting and remain valid.
  $bracketTitle = '[' * 200
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body ('{"title":"' + $bracketTitle + '","priority":2}')
  Assert-Equal 201 $r.Status 'Brackets in title string accepted'
  $escapedTitleTask = $r.Body | ConvertFrom-Json
  Assert-Equal $bracketTitle $escapedTitleTask.title 'Brackets title preserved'
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"a\"[[[{{","priority":3}'
  Assert-Equal 201 $r.Status 'Escaped quote/brackets in title accepted'
  Assert-Equal 'a"[[[{{' (($r.Body | ConvertFrom-Json).title) 'Escaped title preserved'
  $r = Send-Api -BaseUrl $auxUrl -Method 'POST' -Path '/api/v1/tasks' `
    -Body '{"title":"a\\[[[{{","priority":4}'
  Assert-Equal 201 $r.Status 'Escaped backslash/brackets in title accepted'
  Assert-Equal 'a\[[[{{' (($r.Body | ConvertFrom-Json).title) 'Escaped backslash title preserved'
  # Service and data remain healthy and unchanged by rejected deep requests.
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path "/api/v1/tasks/$seedId"
  Assert-Equal 200 $r.Status 'Seed task still readable after deep JSON attempts'
  Assert-Equal 'PENDING' (($r.Body | ConvertFrom-Json).status) 'Seed task remained unchanged'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host '[12/12] Verifying provider connection ceiling and large response...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '10' -HttpMaxConnections '2' -Label 'limit'
  $hold1 = New-Object System.Net.Sockets.TcpClient
  $hold2 = New-Object System.Net.Sockets.TcpClient
  try {
    $hold1.Connect('127.0.0.1', $AuxPort)
    $hold2.Connect('127.0.0.1', $AuxPort)
    Start-Sleep -Milliseconds 300
    $excessRequest = [System.Text.Encoding]::ASCII.GetBytes(
      "GET /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n")
    # Horse/Indy aplica o teto de conexões fechando as conexões excedentes sem
    # resposta HTTP (não há mais o JSON 503 SERVICE_UNAVAILABLE do host antigo).
    foreach ($excessAttempt in 1..4) {
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes $excessRequest -ReadTimeoutMs 2000
      Assert-Equal 0 $raw.Status 'excess connection must be closed by provider without HTTP response'
    }
  } finally {
    $hold1.Close()
    $hold2.Close()
  }
  # Wait for held contexts to be released; normal request must succeed again.
  $recovered = $false
  for ($attempt = 0; $attempt -lt 20; $attempt++) {
    try {
      $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
      if ($r.Status -eq 200) { $recovered = $true; break }
    } catch { }
    Start-Sleep -Milliseconds 150
  }
  Assert-True $recovered 'Service must accept requests after connections are released'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  # TASK_HTTP_WRITE_TIMEOUT_SECONDS continua aceito/validado na configuração,
  # mas o provider Console/Indy do Horse 3.3.17 não expõe aplicação desse
  # timeout de envio. Validamos que respostas grandes continuam funcionando.
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '4' -HttpWriteTimeoutSeconds '1' `
    -HttpMaxConnections '4' -Label 'large-response'
  Invoke-Sql @"
SET NOCOUNT ON;
;WITH N AS (
  SELECT TOP (4000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
  FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.Tasks (Title, Priority, Status, CompletedAt)
SELECT N'Bulk task payload padding ' + CAST(n AS nvarchar(10)), n % 10, 'PENDING', NULL
FROM N;
"@ | Out-Null
  $watch = [System.Diagnostics.Stopwatch]::StartNew()
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
  $watch.Stop()
  Assert-Equal 200 $r.Status 'Large task list response status'
  Assert-True ($r.Body.StartsWith('[')) 'Large task list JSON response'
  Assert-True ($watch.ElapsedMilliseconds -lt 5000) "Large list latency acceptable ($($watch.ElapsedMilliseconds)ms)"
  $logText = ''
  if (Test-Path $auxProcess.OutLog) {
    $logText = Get-Content $auxProcess.OutLog -Raw -ErrorAction SilentlyContinue
  }
  Assert-True ($logText -notmatch '\[ERROR\]') 'Large response must not produce ERROR logs'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null
  Write-Host 'ALL E2E CHECKS PASSED'
  Write-Host 'Covered: AC-F01-001..004 plus Horse/Indy transport contract, JSON depth guard, %3F normalization, latency, provider connection ceiling and large response.'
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
