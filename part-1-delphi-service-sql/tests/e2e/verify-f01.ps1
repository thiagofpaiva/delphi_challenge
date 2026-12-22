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

  Write-Host '[9/12] Verifying optional API key enforcement and early auth rejection...'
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
  # Sem chave, Content-Length enorme deve ser recusado antes de ler o corpo (401).
  $hugeHeaders = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 50000000`r`n`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($hugeHeaders))
  [void](Assert-RawError $raw 401 'UNAUTHORIZED')
  Assert-True ($raw.Body -notlike "*$testKey*") 'Raw 401 must not expose the API key'
  # Com chave, o mesmo Content-Length enorme retorna 413 sem aguardar/ler o corpo.
  $hugeHeadersWithKey = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 50000000`r`n" +
    "X-API-Key: $testKey`r`n`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($hugeHeadersWithKey))
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE')
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host '[10/12] Verifying HTTP body limits, chunked decoding and read timeout...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '1' -Label 'transport'

  # 10.1 Content-Length acima do limite: 413 imediato sem corpo e sem alocação.
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 50000000`r`n`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req))
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 3000)

  # 10.2 Chunked com um único chunk gigante: rejeitado antes de alocar/ler o chunk.
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nTransfer-Encoding: chunked`r`n`r`n" +
    "2FAF080`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req))
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 3000)

  # 10.3 Chunked cumulativo: 2 chunks de 32768 (65536) + chunk de 1 -> 413 antes do 3o chunk.
  $chunkData = 'x' * 32768
  $cumulative = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nTransfer-Encoding: chunked`r`n`r`n" +
    "8000`r`n$chunkData`r`n8000`r`n$chunkData`r`n1`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($cumulative))
  [void](Assert-RawError $raw 413 'PAYLOAD_TOO_LARGE' 4000)

  # 10.4 Content-Length duplicado: rejeitado com 400 antes de ler o corpo.
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 10`r`nContent-Length: 10`r`n`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req))
  [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)

  # 10.5 Chunked válido dentro do limite continua funcionando (201).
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

  # 10.5b Trailer chunked bem formado (campo desconhecido válido) continua aceito.
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Chunked trailer task","priority":4}' `
      -TrailerLines 'X-Checksum: abc123')
  Assert-Equal 201 $raw.Status 'valid chunked request with trailer status'
  Assert-Equal 'Chunked trailer task' (($raw.Body | ConvertFrom-Json).title) 'valid trailer task title'

  # 10.5c D1: trailer chunked sem dois-pontos -> 400 e tarefa não persistida.
  $countBefore = Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;'
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Malformed trailer must not persist","priority":1}' `
      -TrailerLines 'BadTrailerWithoutColon')
  [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
  $countAfter = Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;'
  Assert-Equal $countBefore $countAfter 'malformed trailer must not persist a task'

  # 10.5d Trailer proibido (framing) -> 400 e tarefa não persistida.
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
    New-ChunkedPostBytes -TargetPort $AuxPort `
      -Body '{"title":"Forbidden trailer must not persist","priority":1}' `
      -TrailerLines 'Content-Length: 1')
  [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
  Assert-Equal $countBefore (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') 'forbidden trailer must not persist a task'

  # 10.5e D2: espaço antes dos dois-pontos no cabeçalho (Content-Length : N) -> 400 e não persiste.
  $spaceHeaderBody = '{"title":"Header whitespace must not persist","priority":1}'
  $spaceHeaderLen = [System.Text.Encoding]::UTF8.GetByteCount($spaceHeaderBody)
  $req = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length : $spaceHeaderLen`r`n`r`n" +
    $spaceHeaderBody
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($req))
  [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
  Assert-Equal $countBefore (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') 'header whitespace before colon must not persist a task'

  # 10.5f Valores de cabeçalho com CTL (VT/FF/CR) devem ser recusados antes
  # de qualquer trim de OWS, sem persistir tarefa. VT=11, FF=12, CR=13.
  foreach ($ctlSpec in @(
      @{ Code = 11; Name = 'VT' },
      @{ Code = 12; Name = 'FF' },
      @{ Code = 13; Name = 'CR' })) {
    $ctl = [char]$ctlSpec.Code
    $ctlName = $ctlSpec.Name

    $ctlClBody = '{"title":"CL CTL must not persist","priority":1}'
    $ctlClLen = [System.Text.Encoding]::UTF8.GetByteCount($ctlClBody)
    $ctlClText = [string]$ctlClLen
    foreach ($placement in @('leading', 'trailing', 'interior')) {
      if ($placement -eq 'leading') {
        $ctlValue = "$ctl$ctlClText"
      } elseif ($placement -eq 'trailing') {
        $ctlValue = "$ctlClText$ctl"
      } else {
        $ctlValue = $ctlClText.Substring(0, 1) + [string]$ctl + $ctlClText.Substring(1)
      }
      $ctlReq = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
        "Content-Type: application/json`r`nContent-Length: $ctlValue`r`n`r`n$ctlClBody"
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($ctlReq))
      [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
      Assert-Equal $countBefore (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') "Content-Length with $ctlName ($placement) must not persist a task"
    }

    $ctlTeBody = '{"title":"TE CTL must not persist","priority":1}'
    $ctlTeLen = [System.Text.Encoding]::UTF8.GetByteCount($ctlTeBody)
    $ctlChunked = ("{0:x}`r`n" -f $ctlTeLen) + $ctlTeBody + "`r`n0`r`n`r`n"
    foreach ($placement in @('leading', 'trailing')) {
      if ($placement -eq 'leading') {
        $ctlTeValue = "$ctl" + 'chunked'
      } else {
        $ctlTeValue = 'chunked' + "$ctl"
      }
      $ctlReq = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
        "Content-Type: application/json`r`nTransfer-Encoding: $ctlTeValue`r`n`r`n$ctlChunked"
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($ctlReq))
      [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
      Assert-Equal $countBefore (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') "Transfer-Encoding with $ctlName ($placement) must not persist a task"
    }

    $ctlTrailerBody = '{"title":"Trailer CTL must not persist","priority":1}'
    foreach ($placement in @('leading', 'trailing')) {
      if ($placement -eq 'leading') {
        $ctlTrailerValue = "$ctl" + 'abc123'
      } else {
        $ctlTrailerValue = 'abc123' + "$ctl"
      }
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes (
        New-ChunkedPostBytes -TargetPort $AuxPort `
          -Body $ctlTrailerBody `
          -TrailerLines "X-Checksum: $ctlTrailerValue")
      [void](Assert-RawError $raw 400 'BAD_REQUEST' 3000)
      Assert-Equal $countBefore (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') "trailer with $ctlName ($placement) must not persist a task"
    }
  }

  # 10.5g OWS válido (SP/HTAB) ao redor de valores continua aceito.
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
  Assert-Equal ([int]$countBefore + 2) (Invoke-Sql 'SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.Tasks;') 'only OWS-valid requests persisted tasks'

  # 10.6 Slowloris: headers parciais expiram pelo deadline de leitura (408).
  $partialHeaders = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($partialHeaders))
  [void](Assert-RawError $raw 408 'REQUEST_TIMEOUT' 3500)

  # 10.7 Corpo parcial (Content-Length 50, apenas 8 bytes enviados) também expira (408).
  $partialBody = "POST /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n" +
    "Content-Type: application/json`r`nContent-Length: 50`r`n`r`n{`"title`":"
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes($partialBody))
  [void](Assert-RawError $raw 408 'REQUEST_TIMEOUT' 3500)

  # 10.8 O serviço permanece saudável após as tentativas abusivas.
  $r = Send-Api -BaseUrl $auxUrl -Method 'GET' -Path '/api/v1/tasks'
  Assert-Equal 200 $r.Status 'Service healthy after transport abuse'

  # 10.9 Normalização %3F: '?' percent-encoded não vira separador de query.
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes(
    "GET /api/v1/tasks%3Fignored=1 HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n"))
  [void](Assert-RawError $raw 404 'NOT_FOUND' 2000)
  $raw = Send-RawBytes -TargetPort $AuxPort -Bytes ([System.Text.Encoding]::ASCII.GetBytes(
    "GET /api/v1/tasks?ignored=1 HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n"))
  Assert-Equal 200 $raw.Status 'Literal query string still routes to task list'

  # 10.10 Latencia: 20 GETs sequenciais nao podem exibir pausas intermitentes
  # de ~500 ms (WaitForData deve rechecar dados ja movidos ao InputBuffer).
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

  # 10.11 Rejeicoes malformadas nao podem reexecutar o contexto fechado nem
  # gerar WARN/ERROR falsos de timeout de envio/resposta.
  $transportLog = ''
  if (Test-Path $auxProcess.OutLog) {
    $transportLog = Get-Content $auxProcess.OutLog -Raw -ErrorAction SilentlyContinue
  }
  Assert-True ($transportLog -notmatch 'Could not apply HTTP send timeout') 'Rejected requests must not log send-timeout socket errors'
  Assert-True ($transportLog -notmatch 'HTTP send timeout mismatch') 'Rejected requests must not log send-timeout mismatch'
  Assert-True ($transportLog -notmatch 'Failed to send HTTP response') 'Rejected requests must not log failed response writes'
  Assert-True ($transportLog -notmatch 'HTTP transport error|HTTP connection failure') 'Rejected requests must not log unexpected transport errors'
  Assert-True ($transportLog -notmatch '\[ERROR\]') 'Rejected malformed requests must not produce ERROR logs'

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

  Write-Host '[12/12] Verifying max connections saturation and send timeout...'
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '10' -HttpWriteTimeoutSeconds '1' `
    -HttpMaxConnections '2' -Label 'limit'
  $hold1 = New-Object System.Net.Sockets.TcpClient
  $hold2 = New-Object System.Net.Sockets.TcpClient
  try {
    $hold1.Connect('127.0.0.1', $AuxPort)
    $hold2.Connect('127.0.0.1', $AuxPort)
    Start-Sleep -Milliseconds 300
    $excessRequest = [System.Text.Encoding]::ASCII.GetBytes(
      "GET /api/v1/tasks HTTP/1.1`r`nHost: 127.0.0.1:$AuxPort`r`n`r`n")
    # Repeticao da saturacao: todas as conexoes excedentes recebem 503 JSON
    # completo (sem reset/EOF por fechamento com bytes nao drenados).
    foreach ($excessAttempt in 1..12) {
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes $excessRequest
      [void](Assert-RawError $raw 503 'SERVICE_UNAVAILABLE' 3000)
    }
    # Cliente que envia o GET alguns ms apos conectar ainda recebe o 503.
    foreach ($writeDelayMs in 5, 10) {
      $raw = Send-RawBytes -TargetPort $AuxPort -Bytes $excessRequest `
        -DelayBeforeWriteMs $writeDelayMs
      [void](Assert-RawError $raw 503 'SERVICE_UNAVAILABLE' 3000)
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

  # Send timeout is applied via SO_SNDTIMEO. The socket readback diagnostic
  # must report no mismatch/failure, and large responses must still work.
  Clear-EnvConfig
  $auxProcess = Start-ServiceProcess -ListenPort $AuxPort -DatabaseName $Database `
    -HttpReadTimeoutSeconds '4' -HttpWriteTimeoutSeconds '1' `
    -HttpMaxConnections '4' -Label 'sendtimeout'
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
  Assert-True ($logText -notmatch 'HTTP send timeout mismatch') 'Configured HTTP send timeout must be applied to sockets'
  Assert-True ($logText -notmatch 'Could not apply HTTP send timeout') 'HTTP send timeout option must be set successfully'
  Stop-ServiceProcess $auxProcess
  $auxProcess = $null

  Write-Host 'ALL E2E CHECKS PASSED'
  Write-Host 'Covered: AC-F01-001..004 plus D1/D2, CTL rejection, JSON depth guard, %3F normalization, latency, connection limit repeated graceful saturation and send timeout.'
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
