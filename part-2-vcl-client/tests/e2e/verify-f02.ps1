# End-to-end verification for F02/F03/F04 (VCL client adapters against the real
# Part 1 service + isolated SQL Server test database). F04 real statistics
# checks run automatically when GET /api/v1/statistics returns HTTP 200.
#
# Prereqs: sqlcmd, SQL Server reachable with Windows integrated auth, the
# Part 1 service executable built, and the Part 2 integration test executable
# built. The script ONLY touches the dedicated test database passed via
# -Database (default delphi_challenge_test) and refuses delphi_challenge.
# It truncates dbo.Tasks in that test database.
#
# The API key used in the keyed-auth phase is generated in memory and passed
# only through process environment variables; it is never written to disk.

[CmdletBinding()]
param(
    [string]$Database = 'delphi_challenge_test',
    [string]$DbServer = 'localhost',
    [int]$Port = 18083,
    [string]$ServiceExe = '',
    [string]$IntegrationTestsExe = '',
    [string]$SchemaFile = ''
)

$ErrorActionPreference = 'Stop'

if ($Database -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
    throw "Invalid database name: $Database"
}
if ($Database -ieq 'delphi_challenge') {
    throw 'Refusing to run destructive E2E tests against delphi_challenge. Use a dedicated test database.'
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$part2Root = (Resolve-Path (Join-Path $scriptDir '..\..')).Path
$repoRoot = (Resolve-Path (Join-Path $part2Root '..')).Path

if ([string]::IsNullOrEmpty($ServiceExe)) {
    $ServiceExe = Join-Path $repoRoot 'part-1-delphi-service-sql\build\Win32\Debug\bin\TaskManager.Service.exe'
}
if ([string]::IsNullOrEmpty($SchemaFile)) {
    $SchemaFile = Join-Path $repoRoot 'part-1-delphi-service-sql\sql\001_create_tasks_schema.sql'
}
if ([string]::IsNullOrEmpty($IntegrationTestsExe)) {
    $IntegrationTestsExe = Join-Path $part2Root 'build\Win32\Debug\integration\bin\TaskManager.Client.IntegrationTests.exe'
}

foreach ($requiredPath in @($ServiceExe, $SchemaFile, $IntegrationTestsExe)) {
    if (-not (Test-Path -LiteralPath $requiredPath)) {
        throw "Required file not found: $requiredPath"
    }
}
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) {
    throw 'sqlcmd was not found on PATH.'
}

$baseUrl = "http://127.0.0.1:$Port/api/v1"
$testEnvNames = @(
    'TASK_CLIENT_TEST_BASE_URL',
    'TASK_CLIENT_TEST_API_KEY',
    'TASK_CLIENT_TEST_AUTH_REQUIRED',
    'TASK_CLIENT_TEST_TASK_TITLE',
    'TASK_CLIENT_TEST_EXPECT_TITLE'
)
$script:CurrentService = $null
$script:CollectedLogs = New-Object System.Collections.Generic.List[string]
$script:Step = 0
$script:TotalSteps = 6

function Write-Step([string]$Text) {
    $script:Step++
    Write-Host ("[F02/F03/F04][{0}/{1}] {2}" -f $script:Step, $script:TotalSteps, $Text)
}

function Clear-TestEnvironment {
    foreach ($name in $testEnvNames) {
        Remove-Item -Path ("Env:" + $name) -ErrorAction SilentlyContinue
    }
}

function Set-TestEnvironment([hashtable]$Values) {
    Clear-TestEnvironment
    foreach ($key in $Values.Keys) {
        $value = [string]$Values[$key]
        if (-not [string]::IsNullOrEmpty($value)) {
            [Environment]::SetEnvironmentVariable($key, $value, 'Process')
        }
    }
}

function Invoke-Sql([string]$Query, [string]$DatabaseName) {
    $sqlArgs = @('-S', $DbServer, '-E', '-b', '-h', '-1', '-W')
    if (-not [string]::IsNullOrEmpty($DatabaseName)) {
        $sqlArgs += @('-d', $DatabaseName)
    }
    $sqlArgs += @('-Q', ("SET NOCOUNT ON; " + $Query))
    $output = & sqlcmd @sqlArgs 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "sqlcmd failed (exit $LASTEXITCODE): $output"
    }
    return $output.Trim()
}

function Stop-TestService {
    if ($null -eq $script:CurrentService) {
        return
    }
    $entry = $script:CurrentService
    $script:CurrentService = $null
    $proc = $entry.Process
    try {
        if (-not $proc.HasExited) {
            $proc.Kill()
        }
        [void]$proc.WaitForExit(5000)
        try {
            $outText = $proc.StandardOutput.ReadToEnd()
            if ($outText) { $script:CollectedLogs.Add($outText) }
        } catch { }
        try {
            $errText = $proc.StandardError.ReadToEnd()
            if ($errText) { $script:CollectedLogs.Add($errText) }
        } catch { }
        $proc.Dispose()
    } catch {
        # Best effort cleanup of an already terminated process.
    }
}

function Start-TestService([string]$ApiKey) {
    Stop-TestService
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ServiceExe
    $psi.WorkingDirectory = Split-Path -Parent $ServiceExe
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true

    $envVars = $psi.EnvironmentVariables
    $envVars['TASK_LISTEN_HOST'] = '127.0.0.1'
    $envVars['TASK_LISTEN_PORT'] = [string]$Port
    $envVars['TASK_DB_SERVER'] = $DbServer
    $envVars['TASK_DB_DATABASE'] = $Database
    $envVars.Remove('TASK_DB_USER')
    $envVars.Remove('TASK_DB_PASSWORD')
    if ([string]::IsNullOrEmpty($ApiKey)) {
        $envVars.Remove('TASK_API_KEY')
    } else {
        $envVars['TASK_API_KEY'] = $ApiKey
    }

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    if (-not $proc.Start()) {
        throw "Failed to start service executable: $ServiceExe"
    }
    $script:CurrentService = @{ Process = $proc }
}

function Wait-ServiceReady([int]$ExpectedStatus, [int]$TimeoutSeconds = 20) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $url = "$baseUrl/tasks"
    while ((Get-Date) -lt $deadline) {
        $code = 0
        try {
            $resp = Invoke-WebRequest -UseBasicParsing -Uri $url -Method Get -TimeoutSec 2
            $code = [int]$resp.StatusCode
        } catch [System.Net.WebException] {
            if ($null -ne $_.Exception.Response) {
                $code = [int]$_.Exception.Response.StatusCode
            }
        } catch {
            $code = 0
        }
        if ($code -eq $ExpectedStatus) {
            return
        }
        if ($null -ne $script:CurrentService -and $script:CurrentService.Process.HasExited) {
            throw "Service exited early with code $($script:CurrentService.Process.ExitCode)."
        }
        Start-Sleep -Milliseconds 200
    }
    throw "Service did not become ready at $url with HTTP $ExpectedStatus within $TimeoutSeconds s."
}

function Invoke-ClientIntegrationTests([string]$Filter, [string]$Label) {
    $testArgs = @()
    if (-not [string]::IsNullOrEmpty($Filter)) {
        $testArgs += ("--run:" + $Filter)
    }
    $output = & $IntegrationTestsExe @testArgs 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
    $summaryLines = @()
    foreach ($line in ($output -split "`r?`n")) {
        if ($line -match 'Tests Found|Tests Ignored|Tests Passed|Tests Leaked|Tests Failed|Tests Errored') {
            $summaryLines += $line.Trim()
        }
    }
    Write-Host ("  {0}: exit={1}; {2}" -f $Label, $exitCode, ($summaryLines -join ' | '))
    if ($exitCode -ne 0) {
        Write-Host $output
        throw "Client integration tests failed: $Label"
    }
    return $output
}

$apiKey = ''
$taskTitle = 'F02-E2E-' + [guid]::NewGuid().ToString('N')
$statsAvailable = $false

try {
    Write-Step "Prepare isolated test database '$Database' and truncate dbo.Tasks"
    Invoke-Sql ("IF DB_ID(N'{0}') IS NULL CREATE DATABASE [{0}];" -f $Database) '' | Out-Null
    $schemaOutput = & sqlcmd -S $DbServer -E -b -d $Database -i $SchemaFile 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to apply schema: $schemaOutput"
    }
    Invoke-Sql 'TRUNCATE TABLE dbo.Tasks;' $Database | Out-Null

    Write-Step "Start isolated service on port $Port (no API key) and verify empty list with real client adapters"
    Start-TestService ''
    Wait-ServiceReady 200
    Set-TestEnvironment @{
        TASK_CLIENT_TEST_BASE_URL = $baseUrl
        TASK_CLIENT_TEST_API_KEY = ''
    }
    [void](Invoke-ClientIntegrationTests 'TaskManager.Client.Tests.Integration.TClientEmptyListIntegrationTests' 'empty-list (AC-F02-001)')

    # F04 backend is implemented in parallel; run real statistics checks only
    # when the isolated service exposes GET /api/v1/statistics (HTTP 200).
    try {
        $statsResp = Invoke-WebRequest -UseBasicParsing -Uri "$baseUrl/statistics" -TimeoutSec 2
        if ([int]$statsResp.StatusCode -eq 200) {
            $statsAvailable = $true
        }
    } catch [System.Net.WebException] {
        if ($null -ne $_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) {
            $statsAvailable = $false
        } else {
            throw
        }
    }
    if ($statsAvailable) {
        Write-Host '  Backend F04 /statistics available (HTTP 200): running real F04 client integration tests.'
        [void](Invoke-ClientIntegrationTests 'TaskManager.Client.Tests.Integration.TClientF04EmptyDbStatisticsIntegrationTests' 'statistics empty DB (AC-F04-001/002)')
    } else {
        Write-Host '  Backend F04 /statistics not available yet (HTTP 404): real F04 integration tests skipped in this run; client F04 is covered by unit/UI smoke doubles.'
    }

    Write-Step "Run open-auth client integration tests for F02/F03/F04 (AC-F02-002, AC-F03-001/002, J01/J03) and verify SQL persistence"
    Set-TestEnvironment @{
        TASK_CLIENT_TEST_BASE_URL = $baseUrl
        TASK_CLIENT_TEST_API_KEY = ''
        TASK_CLIENT_TEST_AUTH_REQUIRED = '0'
        TASK_CLIENT_TEST_TASK_TITLE = $taskTitle
    }
    $apiFilter = 'TaskManager.Client.Tests.Integration.TClientOpenAuthIntegrationTests,TaskManager.Client.Tests.Integration.TClientF03IntegrationTests'
    if ($statsAvailable) {
        $apiFilter += ',TaskManager.Client.Tests.Integration.TClientF04StatisticsIntegrationTests'
    }
    $apiFilter += ',TaskManager.Client.Tests.Integration.TClientApiIntegrationTests'
    [void](Invoke-ClientIntegrationTests $apiFilter 'open-auth API + F03/F04 + real service')

    $titleCount = [int](Invoke-Sql ("SELECT COUNT(*) FROM dbo.Tasks WHERE Title = N'{0}';" -f $taskTitle) $Database)
    $totalCount = [int](Invoke-Sql 'SELECT COUNT(*) FROM dbo.Tasks;' $Database)
    if ($titleCount -ne 1) {
        throw "Expected exactly one persisted task titled '$taskTitle' in SQL Server, found $titleCount."
    }
    if ($totalCount -lt 3) {
        throw "Expected at least 3 tasks persisted by real client tests, found $totalCount."
    }
    Write-Host "  SQL Server persisted '$taskTitle'; total tasks in test database: $totalCount"

    Write-Step "Restart isolated service (no API key) and verify persisted task through a new client process (J03)"
    Stop-TestService
    Start-TestService ''
    Wait-ServiceReady 200
    Set-TestEnvironment @{
        TASK_CLIENT_TEST_BASE_URL = $baseUrl
        TASK_CLIENT_TEST_API_KEY = ''
        TASK_CLIENT_TEST_AUTH_REQUIRED = '0'
        TASK_CLIENT_TEST_EXPECT_TITLE = $taskTitle
    }
    [void](Invoke-ClientIntegrationTests 'TaskManager.Client.Tests.Integration.TClientApiIntegrationTests' 'after service restart')

    Write-Step "Restart service with ephemeral TASK_API_KEY and verify 401 + authenticated create/list without leaking key"
    Stop-TestService
    $apiKey = [guid]::NewGuid().ToString('N')
    Start-TestService $apiKey
    Wait-ServiceReady 401
    Set-TestEnvironment @{
        TASK_CLIENT_TEST_BASE_URL = $baseUrl
        TASK_CLIENT_TEST_API_KEY = $apiKey
        TASK_CLIENT_TEST_AUTH_REQUIRED = '1'
        TASK_CLIENT_TEST_EXPECT_TITLE = $taskTitle
    }
    $keyedFilter = 'TaskManager.Client.Tests.Integration.TClientKeyedAuthIntegrationTests,TaskManager.Client.Tests.Integration.TClientF03IntegrationTests'
    if ($statsAvailable) {
        $keyedFilter += ',TaskManager.Client.Tests.Integration.TClientF04StatisticsIntegrationTests'
    }
    $keyedFilter += ',TaskManager.Client.Tests.Integration.TClientApiIntegrationTests'
    [void](Invoke-ClientIntegrationTests $keyedFilter 'keyed-auth API + F03/F04 + real service')

    Write-Step 'Verify service log has no API key and clean the isolated test database'
    Stop-TestService
    $allLogs = ($script:CollectedLogs.ToArray() -join "`n")
    if ($allLogs.IndexOf($apiKey, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        throw 'The ephemeral API key appeared in the service output/log.'
    }
    if ($allLogs -match 'X-API-Key:\s*' + [regex]::Escape($apiKey)) {
        throw 'The ephemeral API key appeared in captured service logs.'
    }
    Invoke-Sql 'TRUNCATE TABLE dbo.Tasks;' $Database | Out-Null

    Write-Host ''
    Write-Host 'F02/F03/F04 E2E PASS: real client adapters listed/created/changed status/deleted tasks and read statistics against the Part 1 service and SQL Server,'
    Write-Host 'empty/restart/unavailable/validation/401/missing-task paths passed, and the ephemeral API key was not logged.'
    if ($statsAvailable) {
        Write-Host 'F04 real statistics checks PASSED against the backend /api/v1/statistics endpoint.'
    } else {
        Write-Host 'F04 real statistics checks NOT RUN: backend /api/v1/statistics returned HTTP 404 at this execution; rerun once F04 backend is available.'
    }
} catch {
    Write-Host ''
    Write-Host ("F02/F03/F04 E2E FAIL: " + $_.Exception.Message)
    $allLogs = ($script:CollectedLogs.ToArray() -join "`n")
    if (-not [string]::IsNullOrEmpty($allLogs)) {
        Write-Host '--- captured service log (safe summary) ---'
        Write-Host $allLogs
    }
    throw
} finally {
    Clear-TestEnvironment
    Stop-TestService
    $apiKey = ''
}
