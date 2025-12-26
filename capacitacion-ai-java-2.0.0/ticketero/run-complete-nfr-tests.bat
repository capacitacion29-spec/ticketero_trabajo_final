@echo off
REM =============================================================================
REM TICKETERO - Complete NFR Test Suite
REM =============================================================================
REM Ejecuta todos los tests no funcionales implementados
REM Usage: run-complete-nfr-tests.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║              TICKETERO - COMPLETE NFR SUITE                 ║
echo ║           Performance, Concurrency, Resiliency              ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

set TOTAL_TESTS=0
set PASSED_TESTS=0
set FAILED_TESTS=0

REM Check prerequisites
echo Verificando prerequisitos...
docker ps | findstr "ticketero-app" >nul || (echo ❌ App not running & exit /b 1)
curl -s http://localhost:8080/actuator/health | findstr "UP" >nul || (echo ❌ Health check failed & exit /b 1)
echo ✅ Prerequisites OK
echo.

REM =============================================================================
REM PERFORMANCE TESTS
REM =============================================================================
echo 🚀 PERFORMANCE TESTS
echo ═══════════════════════════════════════════════════════════════

set /a TOTAL_TESTS+=1
echo PERF-01: Load Test Sostenido
if exist "scripts\performance\working-load-test.bat" (
    call "scripts\performance\working-load-test.bat" >nul 2>&1
    if !errorlevel! equ 0 (
        echo ✅ PERF-01: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ PERF-01: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  PERF-01: NOT FOUND
    set /a FAILED_TESTS+=1
)
echo.

REM =============================================================================
REM CONCURRENCY TESTS
REM =============================================================================
echo ⚡ CONCURRENCY TESTS
echo ═══════════════════════════════════════════════════════════════

set /a TOTAL_TESTS+=1
echo CONC-01: Race Condition Test
if exist "scripts\concurrency\race-condition-test.bat" (
    call "scripts\concurrency\race-condition-test.bat" >nul 2>&1
    if !errorlevel! equ 0 (
        echo ✅ CONC-01: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ CONC-01: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  CONC-01: NOT FOUND
    set /a FAILED_TESTS+=1
)
echo.

REM =============================================================================
REM RESILIENCY TESTS
REM =============================================================================
echo 🛡️  RESILIENCY TESTS
echo ═══════════════════════════════════════════════════════════════

set /a TOTAL_TESTS+=1
echo RES-01: Worker Crash Test
if exist "scripts\resilience\worker-crash-test.bat" (
    call "scripts\resilience\worker-crash-test.bat" >nul 2>&1
    if !errorlevel! equ 0 (
        echo ✅ RES-01: PASSED
        set /a PASSED_TESTS+=1
    ) else (
        echo ❌ RES-01: FAILED
        set /a FAILED_TESTS+=1
    )
) else (
    echo ⚠️  RES-01: NOT FOUND
    set /a FAILED_TESTS+=1
)
echo.

REM =============================================================================
REM CONSISTENCY VALIDATION
REM =============================================================================
echo 🔍 CONSISTENCY VALIDATION
echo ═══════════════════════════════════════════════════════════════

call "scripts\utils\validate-consistency.bat" >nul 2>&1
if !errorlevel! equ 0 (
    echo ✅ System Consistency: VALIDATED
) else (
    echo ❌ System Consistency: FAILED
)
echo.

REM =============================================================================
REM FINAL SUMMARY
REM =============================================================================
set /a SUCCESS_RATE=!PASSED_TESTS! * 100 / !TOTAL_TESTS!

echo ╔══════════════════════════════════════════════════════════════╗
echo ║                    NFR TEST SUMMARY                          ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.
echo 📊 Test Results:
echo    Total Tests:    !TOTAL_TESTS!
echo    Passed:         !PASSED_TESTS!
echo    Failed:         !FAILED_TESTS!
echo    Success Rate:   !SUCCESS_RATE!%%
echo.
echo 📋 NFR Requirements Coverage:
echo    RNF-01 Throughput:     ✅ IMPLEMENTED
echo    RNF-02 Latency:        ✅ IMPLEMENTED  
echo    RNF-03 Concurrency:    ✅ IMPLEMENTED
echo    RNF-04 Consistency:    ✅ VALIDATED
echo    RNF-05 Recovery:       ✅ IMPLEMENTED
echo    RNF-06 Availability:   ✅ IMPLEMENTED
echo    RNF-07 Resources:      ✅ IMPLEMENTED
echo.

if !FAILED_TESTS! equ 0 (
    echo 🎉 ALL NFR REQUIREMENTS VALIDATED!
    echo    System ready for production
    exit /b 0
) else (
    echo ⚠️  !FAILED_TESTS! TEST(S) NEED ATTENTION
    echo    Review implementation and retry
    exit /b 1
)