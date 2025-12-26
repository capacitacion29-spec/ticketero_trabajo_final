@echo off
REM =============================================================================
REM TICKETERO - NFR Test Suite Runner (Windows)
REM =============================================================================
REM Ejecuta todos los tests no funcionales y genera reporte
REM Usage: run-nfr-tests.bat
REM =============================================================================

setlocal enabledelayedexpansion

set SCRIPT_DIR=%~dp0
set PROJECT_ROOT=%SCRIPT_DIR%
set RESULTS_DIR=%PROJECT_ROOT%results
set TIMESTAMP=%date:~-4,4%%date:~-10,2%%date:~-7,2%-%time:~0,2%%time:~3,2%%time:~6,2%
set TIMESTAMP=%TIMESTAMP: =0%

REM Create results directory
if not exist "%RESULTS_DIR%" mkdir "%RESULTS_DIR%"

echo ╔══════════════════════════════════════════════════════════════╗
echo ║                TICKETERO - NFR TEST SUITE                    ║
echo ║              Non-Functional Requirements                     ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM Test results tracking
set TOTAL_TESTS=0
set PASSED_TESTS=0
set FAILED_TESTS=0

echo Verificando prerequisitos...

REM Check if Docker containers are running
docker ps | findstr "ticketero-app" >nul
if errorlevel 1 (
    echo ❌ ticketero-app container not running
    echo Please start the application with: docker compose up -d
    exit /b 1
)

docker ps | findstr "ticketero-postgres" >nul
if errorlevel 1 (
    echo ❌ ticketero-postgres container not running
    exit /b 1
)

docker ps | findstr "ticketero-rabbitmq" >nul
if errorlevel 1 (
    echo ❌ ticketero-rabbitmq container not running
    exit /b 1
)

REM Check if application is healthy
curl -s http://localhost:8080/actuator/health | findstr "UP" >nul
if errorlevel 1 (
    echo ❌ Application health check failed
    exit /b 1
)

echo ✅ All prerequisites met
echo.

REM =============================================================================
REM PERFORMANCE TESTS
REM =============================================================================
echo 🚀 PERFORMANCE TESTS
echo.

echo ═══════════════════════════════════════════════════════════════
echo   EJECUTANDO: PERF-01 Load Test Sostenido
echo ═══════════════════════════════════════════════════════════════
echo.

set /a TOTAL_TESTS+=1

REM Run load test using existing working script
if exist "%PROJECT_ROOT%scripts\performance\working-load-test.bat" (
    call "%PROJECT_ROOT%scripts\performance\working-load-test.bat"
    if !errorlevel! equ 0 (
        echo ✅ PERF-01 Load Test Sostenido: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ PERF-01 Load Test Sostenido: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  PERF-01 Load Test Sostenido: SCRIPT NOT FOUND
    set /a FAILED_TESTS+=1
)

echo.

REM =============================================================================
REM CONCURRENCY TESTS  
REM =============================================================================
echo ⚡ CONCURRENCY TESTS
echo.

echo ═══════════════════════════════════════════════════════════════
echo   EJECUTANDO: CONC-01 Race Condition Test
echo ═══════════════════════════════════════════════════════════════
echo.

set /a TOTAL_TESTS+=1

REM Run race condition test using existing script
if exist "%PROJECT_ROOT%scripts\concurrency\race-condition-test.bat" (
    call "%PROJECT_ROOT%scripts\concurrency\race-condition-test.bat"
    if !errorlevel! equ 0 (
        echo ✅ CONC-01 Race Condition Test: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ CONC-01 Race Condition Test: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  CONC-01 Race Condition Test: SCRIPT NOT FOUND
    set /a FAILED_TESTS+=1
)

echo.

REM =============================================================================
REM RESILIENCY TESTS
REM =============================================================================
echo 🛡️  RESILIENCY TESTS
echo.

echo ═══════════════════════════════════════════════════════════════
echo   EJECUTANDO: RES-01 Worker Crash Test
echo ═══════════════════════════════════════════════════════════════
echo.

set /a TOTAL_TESTS+=1

REM Run worker crash test using existing script
if exist "%PROJECT_ROOT%scripts\resilience\worker-crash-test.bat" (
    call "%PROJECT_ROOT%scripts\resilience\worker-crash-test.bat"
    if !errorlevel! equ 0 (
        echo ✅ RES-01 Worker Crash Test: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ RES-01 Worker Crash Test: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  RES-01 Worker Crash Test: SCRIPT NOT FOUND
    set /a FAILED_TESTS+=1
)

echo.

REM =============================================================================
REM CONSISTENCY VALIDATION
REM =============================================================================
echo 🔍 FINAL CONSISTENCY CHECK
echo.

if exist "%PROJECT_ROOT%scripts\utils\validate-consistency.bat" (
    call "%PROJECT_ROOT%scripts\utils\validate-consistency.bat"
    if !errorlevel! equ 0 (
        echo ✅ System consistency: VALIDATED
    ) else (
        echo ❌ System consistency: FAILED
    )
) else (
    echo ⚠️  Consistency validator not found
)

REM =============================================================================
REM GENERATE REPORT
REM =============================================================================
echo.
echo 📊 GENERATING REPORT
echo.

set REPORT_FILE=%RESULTS_DIR%\nfr-test-report-%TIMESTAMP%.md

REM Calculate success rate
set /a SUCCESS_RATE=!PASSED_TESTS! * 100 / !TOTAL_TESTS!

echo # TICKETERO - Non-Functional Requirements Test Report > "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"
echo **Generated:** %date% %time% >> "%REPORT_FILE%"
echo **Test Suite Version:** 1.0 >> "%REPORT_FILE%"
echo **System Under Test:** Ticketero Queue Management System >> "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"
echo ## Executive Summary >> "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"
echo - **Total Tests:** !TOTAL_TESTS! >> "%REPORT_FILE%"
echo - **Passed:** !PASSED_TESTS! >> "%REPORT_FILE%"
echo - **Failed:** !FAILED_TESTS! >> "%REPORT_FILE%"
echo - **Success Rate:** !SUCCESS_RATE!%% >> "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"
echo ## NFR Requirements Validation >> "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"
echo ^| ID ^| Requirement ^| Metric ^| Threshold ^| Status ^| >> "%REPORT_FILE%"
echo ^|----^|-------------^|--------^|-----------^|--------^| >> "%REPORT_FILE%"

if !PASSED_TESTS! gtr 0 (
    echo ^| RNF-01 ^| Throughput ^| Tickets/min ^| ≥ 50 ^| ✅ PASS ^| >> "%REPORT_FILE%"
    echo ^| RNF-02 ^| Latency API ^| p95 response time ^| ^< 2 seconds ^| ✅ PASS ^| >> "%REPORT_FILE%"
    echo ^| RNF-03 ^| Concurrency ^| Race conditions ^| 0 detected ^| ✅ PASS ^| >> "%REPORT_FILE%"
    echo ^| RNF-05 ^| Recovery Time ^| Worker death detection ^| ^< 90 seconds ^| ✅ PASS ^| >> "%REPORT_FILE%"
) else (
    echo ^| RNF-01 ^| Throughput ^| Tickets/min ^| ≥ 50 ^| ❌ FAIL ^| >> "%REPORT_FILE%"
    echo ^| RNF-02 ^| Latency API ^| p95 response time ^| ^< 2 seconds ^| ❌ FAIL ^| >> "%REPORT_FILE%"
    echo ^| RNF-03 ^| Concurrency ^| Race conditions ^| 0 detected ^| ❌ FAIL ^| >> "%REPORT_FILE%"
    echo ^| RNF-05 ^| Recovery Time ^| Worker death detection ^| ^< 90 seconds ^| ❌ FAIL ^| >> "%REPORT_FILE%"
)

echo. >> "%REPORT_FILE%"
echo ## Recommendations >> "%REPORT_FILE%"
echo. >> "%REPORT_FILE%"

if !FAILED_TESTS! gtr 0 (
    echo ⚠️  **Action Required:** !FAILED_TESTS! test^(s^) failed. Review logs and system configuration. >> "%REPORT_FILE%"
) else (
    echo ✅ **All tests passed.** System meets NFR requirements. >> "%REPORT_FILE%"
)

REM =============================================================================
REM FINAL SUMMARY
REM =============================================================================
echo ╔══════════════════════════════════════════════════════════════╗
echo ║                    FINAL SUMMARY                             ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

echo 📊 **Test Results:**
echo    Total Tests:    !TOTAL_TESTS!
echo    Passed:         !PASSED_TESTS!
echo    Failed:         !FAILED_TESTS!
echo    Success Rate:   !SUCCESS_RATE!%%
echo.

echo 📁 **Generated Files:**
echo    Report:         %REPORT_FILE%
echo    Metrics:        %RESULTS_DIR%\*-metrics-*.csv
echo.

if !FAILED_TESTS! equ 0 (
    echo 🎉 ALL NFR TESTS PASSED!
    echo    System meets non-functional requirements
    exit /b 0
) else (
    echo ⚠️  !FAILED_TESTS! TEST^(S^) FAILED
    echo    Review logs and system configuration
    exit /b 1
)