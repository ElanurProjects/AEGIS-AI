$ErrorActionPreference = "Continue"
$base = "https://aegis-ai-u0xl.onrender.com"
$script:pass = 0
$script:fail = 0
$script:skip = 0

function Show-Result($name, $ok, $detail = "") {
    if ($ok) {
        $script:pass++
        Write-Host "[PASS] $name $detail" -ForegroundColor Green
    } else {
        $script:fail++
        Write-Host "[FAIL] $name $detail" -ForegroundColor Red
    }
}

function Invoke-Get($name, $path) {
    try {
        $r = Invoke-RestMethod -Uri "$base$path" -Method Get -TimeoutSec 25
        Show-Result $name $true
        return $r
    } catch {
        Show-Result $name $false $_.Exception.Message
        return $null
    }
}

function Invoke-Post($name, $path, $body) {
    try {
        $json = $body | ConvertTo-Json -Depth 20
        $r = Invoke-RestMethod -Uri "$base$path" -Method Post `
            -ContentType "application/json" -Body $json -TimeoutSec 35
        $ok = ($null -ne $r) -and ($r.success -ne $false)
        Show-Result $name $ok
        if ($null -ne $r) {
            $r | ConvertTo-Json -Depth 8
        }
        return $r
    } catch {
        Show-Result $name $false $_.Exception.Message
        return $null
    }
}

Write-Host "`n========== AEGIS AI COMPLETE LIVE DEMO ==========" -ForegroundColor Cyan
Write-Host "LIVE SERVER: $base"
Write-Host "ARCHITECTURE: NASM x86-64 native engines + cloud API"
Write-Host "=================================================" -ForegroundColor Cyan

# 1. LIVE SERVER
Write-Host "`n[1] LIVE SERVER" -ForegroundColor Cyan
$health = Invoke-Get "API HEALTH" "/api/health"
$null = Invoke-Get "DASHBOARD" "/"
$null = Invoke-Get "LABS PAGE" "/labs"
$null = Invoke-Get "METRICS LAB PAGE" "/metrics-lab"
$null = Invoke-Get "OPTIMIZATION LAB PAGE" "/optimization-lab"
$null = Invoke-Get "SMT LAB PAGE" "/smt-lab"
$null = Invoke-Get "EVENTS API" "/api/events"

# 2. ALL DEPLOYED API ROUTES
Write-Host "`n[2] DEPLOYED API ROUTE INVENTORY" -ForegroundColor Cyan
try {
    $spec = Invoke-RestMethod "$base/openapi.json" -TimeoutSec 25
    $routes = foreach ($p in $spec.paths.PSObject.Properties) {
        foreach ($m in $p.Value.PSObject.Properties) {
            [PSCustomObject]@{
                Method = $m.Name.ToUpper()
                Path = $p.Name
                Operation = $m.Value.operationId
            }
        }
    }
    $routes | Sort-Object Path,Method | Format-Table -AutoSize
    Write-Host "OPENAPI ROUTES: $($routes.Count)" -ForegroundColor Green
    Show-Result "OPENAPI ROUTE INVENTORY" ($routes.Count -ge 20)
} catch {
    Show-Result "OPENAPI ROUTE INVENTORY" $false $_.Exception.Message
}

# 3. NATIVE NASM ENGINE STATUS
Write-Host "`n[3] NASM x86-64 NATIVE ENGINE STATUS" -ForegroundColor Cyan
$null = Invoke-Get "LOGIC NATIVE STATUS" "/api/logic/status"
$null = Invoke-Get "DATABUS NATIVE STATUS" "/api/databus/status"
$null = Invoke-Get "SMT NATIVE STATUS" "/api/smt/status"
$null = Invoke-Get "METRICS NATIVE STATUS" "/api/metrics/status"
$null = Invoke-Get "OPTIMIZATION NATIVE STATUS" "/api/optimization/status"
$null = Invoke-Get "UCI PHISHING + MUX STATUS" "/api/uci-phishing/status"
$null = Invoke-Get "THREAT INTELLIGENCE STATUS" "/api/threat-intelligence/status"

# 4. NATIVE LOGIC
Write-Host "`n[4] NATIVE DIGITAL LOGIC" -ForegroundColor Cyan
$null = Invoke-Post "HALF ADDER" "/api/logic/half-adder" @{
    a = 1; b = 1
}
$null = Invoke-Post "FULL ADDER" "/api/logic/full-adder" @{
    a = 1; b = 1; carry_in = 1
}

# 5. DATABUS + MUX
Write-Host "`n[5] NATIVE DATABUS AND MUX" -ForegroundColor Cyan
$null = Invoke-Post "DATABUS PACK" "/api/databus/pack" @{
    data = 42; control = 1
}
$null = Invoke-Post "DATABUS MUX SELECT" "/api/databus/select" @{
    candidates = @(10, 20, 30, 40)
    selector = 2
}

# 6. SMT / METRICS / OPTIMIZATION
Write-Host "`n[6] NATIVE COMPUTE LABS" -ForegroundColor Cyan
$null = Invoke-Post "SMT ANALYSIS" "/api/smt/analyze" @{
    tasks = @(10, 20, 30, 40)
}
$null = Invoke-Post "SMT BENCHMARK" "/api/smt/benchmark" @{
    tasks = @(10, 20, 30, 40)
}
$null = Invoke-Post "METRICS ANALYSIS" "/api/metrics/analyze" @{
    values = @(10, 20, 30, 40)
    energy_nj_per_operation = 2
}
$null = Invoke-Post "OPTIMIZATION ANALYSIS" "/api/optimization/analyze" @{
    values = @(10, 20, 30, 40)
    energy_budget = 100
}

# 7. UCI PHISHING MODEL + NATIVE MUX
Write-Host "`n[7] UCI PHISHING MODEL + MUX" -ForegroundColor Cyan
$null = Invoke-Post "UCI 30-FEATURE PIPELINE" "/api/uci-phishing/analyze" @{
    features = @(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
                 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
}

Write-Host "`n[8] LIVE THREAT INTELLIGENCE FEED" -ForegroundColor Cyan
$feed = Invoke-Get "OPENPHISH LIVE FEED" "/api/threat-intelligence/live-feed"
if ($null -ne $feed) {
    $feed | ConvertTo-Json -Depth 8
}

# 9. CLOUD LABORATORIES
Write-Host "`n[9] CLOUD LABORATORIES" -ForegroundColor Cyan
$labs = Invoke-Get "LAB REGISTRY" "/api/labs"
if ($null -ne $labs) {
    Write-Host "REGISTERED LABS:"
    $labs.labs | ForEach-Object { Write-Host " - $_" }
}

$labTests = @(
    @{ name="CPU ARCHITECTURE"; id="cpu"; payload=@{instruction="ADD";a=10;b=5} },
    @{ name="NASM ASSEMBLY SIMULATOR"; id="nasm"; payload=@{source="MOV RAX, 10`nADD RAX, 5"} },
    @{ name="MEMORY MODEL"; id="memory"; payload=@{action="write";address=100;value=42} },
    @{ name="PIPELINE"; id="pipeline"; payload=@{instructions=@("ADD","SUB","AND","OR")} },
    @{ name="DIGITAL LOGIC"; id="digital_logic"; payload=@{operation="XOR";a=1;b=1} },
    @{ name="GPU COMPUTE SIMULATOR"; id="gpu_compute"; payload=@{values=@(2,3,4,5)} },
    @{ name="BENCHMARK LAB"; id="benchmark"; payload=@{} },
    @{ name="SYSTEM SELF TEST"; id="system_self_test"; payload=@{} },
    @{ name="EXPLAINABLE AI"; id="explainable_ai"; payload=@{credential_request=$true;suspicious_url=$true} }
)

foreach ($lab in $labTests) {
    $result = Invoke-Post $lab.name "/api/labs/$($lab.id)/run" $lab.payload
}

Write-Host "`n[10] OCR CAPABILITY" -ForegroundColor Cyan
Write-Host "[NOT VERIFIED] OCR API requires an actual uploaded image."
Write-Host "[NOT VERIFIED] OCR lab is intentionally not called without an image."
$script:skip += 1

# 10. LOCAL SOURCE INVENTORY
Write-Host "`n[11] LOCAL PROJECT SOURCE INVENTORY" -ForegroundColor Cyan

$asm = @(Get-ChildItem .\assembly -Recurse -File -Filter *.asm |
    Where-Object {
        $_.FullName -notmatch '\\(build|[^\\]*probe)[\\]' -and
        $_.Name -notmatch 'backup|candidate|tmp|before|probe|pre_q16'
    })

$ai = @(Get-ChildItem .\ai_engine -File -Filter *.py |
    Where-Object { $_.Name -notmatch '(^test_|_test|backup|before)' })

$core = @(Get-ChildItem .\core -File -Filter *.py |
    Where-Object { $_.Name -notmatch '(^test_|_test|backup|before)' })

$interface = @(Get-ChildItem .\interface -File -Filter *.py |
    Where-Object { $_.Name -notmatch '(^test_|_test|backup|before)' })

$cloud = @(Get-ChildItem .\cloud -File -Filter *.py |
    Where-Object { $_.Name -notmatch '(^test_|_test|backup|before)' })

Write-Host "NASM ASM SOURCE FILES : $($asm.Count)" -ForegroundColor Yellow
Write-Host "AI ENGINE PY FILES    : $($ai.Count)" -ForegroundColor Yellow
Write-Host "CORE MODULE FILES     : $($core.Count)" -ForegroundColor Yellow
Write-Host "INTERFACE FILES       : $($interface.Count)" -ForegroundColor Yellow
Write-Host "CLOUD API/BRIDGES     : $($cloud.Count)" -ForegroundColor Yellow

Write-Host "`n--- NASM SOURCES ---" -ForegroundColor DarkCyan
$asm | ForEach-Object { $_.FullName.Replace((Get-Location).Path + "\", "") }

Write-Host "`n--- AI ENGINE ---" -ForegroundColor DarkCyan
$ai | Select-Object -ExpandProperty Name

Write-Host "`n--- CORE ---" -ForegroundColor DarkCyan
$core | Select-Object -ExpandProperty Name

Write-Host "`n--- INTERFACE ---" -ForegroundColor DarkCyan
$interface | Select-Object -ExpandProperty Name

Write-Host "`n--- CLOUD ---" -ForegroundColor DarkCyan
$cloud | Select-Object -ExpandProperty Name

# 11. LOCAL NATIVE ARTIFACT INVENTORY
Write-Host "`n[12] LOCAL NATIVE ARTIFACTS" -ForegroundColor Cyan
$native = @(Get-ChildItem .\assembly,.\cloud -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension -in @(".dll",".so",".o") })

$native | Select-Object FullName,Length | Format-Table -AutoSize
Write-Host "LOCAL DLL/SO/O COUNT: $($native.Count)" -ForegroundColor Yellow
Write-Host "NOTE: Local artifacts are not automatically evidence of Render deployment."

# 12. FINAL SUMMARY
Write-Host "`n================ FINAL DEMO REPORT ================" -ForegroundColor Cyan
Write-Host "LIVE / API TESTS PASSED : $script:pass" -ForegroundColor Green
Write-Host "LIVE / API TESTS FAILED: $script:fail" -ForegroundColor Red
Write-Host "NOT VERIFIED / SKIPPED : $script:skip" -ForegroundColor Yellow
Write-Host "LOCAL NASM SOURCES     : $($asm.Count)"
Write-Host "AI ENGINE MODULES      : $($ai.Count)"
Write-Host "CORE MODULES           : $($core.Count)"
Write-Host "INTERFACE MODULES      : $($interface.Count)"
Write-Host "CLOUD MODULES          : $($cloud.Count)"
Write-Host "LOCAL NATIVE ARTIFACTS : $($native.Count)"

if ($script:fail -eq 0) {
    Write-Host "`nRESULT: ALL EXECUTED CHECKS PASSED" -ForegroundColor Green
} else {
    Write-Host "`nRESULT: SOME CHECKS NEED ATTENTION" -ForegroundColor Red
}
Write-Host "===================================================" -ForegroundColor Cyan
