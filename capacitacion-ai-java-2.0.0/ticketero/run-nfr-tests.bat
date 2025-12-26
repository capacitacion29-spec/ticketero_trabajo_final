@echo off
REM =============================================================================
REM TICKETERO - Non-Functional Test Suite Runner
REM =============================================================================
REM Ejecuta todos los tests no funcionales del sistema
REM Usage: run-nfr-tests.bat [test_category]
REM Categories: all, performance, concurrency, resilience
REM =============================================================================

setlocal enabledelayedexpansion

set TEST_CATEGORY=%1
if "%TEST_CATEGORY%"=="" set TEST_CATEGORY=all

echo ╔══════════════════════════════════════════════════════════════╗
echo ║        TICKETERO - NON-FUNCTIONAL TEST SUITE                 ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.
echo Categoría: %TEST_CATEGORY%
echo Inicio: %date% %time%
echo.

set TOTAL_TESTS=0
set PASSED_TESTS=0
set FAILED_TESTS=0

REM Create results directory
if not exist results mkdir results
set RESULTS_FILE=results\nfr-test-results-%date:~-4,4%%date:~-10,2%%date:~-7,2%-%time:~0,2%%time:~3,2%%time:~6,2%.txt
set RESULTS_FILE=!RESULTS_FILE: =0!

echo TICKETERO - Non-Functional Test Results > "!RESULTS_FILE!"
echo ============================================ >> "!RESULTS_FILE!"
echo Start Time: %date% %time% >> "!RESULTS_FILE!"
echo. >> "!RESULTS_FILE!"

REM =============================================================================
REM PERFORMANCE TESTS
REM =============================================================================
if "%TEST_CATEGORY%"=="all" goto run_performance
if "%TEST_CATEGORY%"=="performance" goto run_performance
goto skip_performance

:run_performance
echo ═══════════════════════════════════════════════════════════════
echo   PERFORMANCE TESTS
echo ═══════════════════════════════════════════════════════════════
echo.

echo PERFORMANCE TESTS >> "!RESULTS_FILE!"
echo ================= >> "!RESULTS_FILE!"

REM PERF-01: Load Test Sostenido
echo [PERF-01] Ejecutando Load Test Sostenido...
call scripts\performance\load-test.bat
set RESULT=%errorlevel%
set /a TOTAL_TESTS+=1

if !RESULT!==0 (
    echo ✅ PERF-01: PASSED
    echo PERF-01 Load Test Sostenido: PASSED >> "!RESULTS_FILE!"
    set /a PASSED_TESTS+=1
) else (
    echo ❌ PERF-01: FAILED
    echo PERF-01 Load Test Sostenido: FAILED >> "!RESULTS_FILE!"
    set /a FAILED_TESTS+=1
)
echo.

:skip_performance

REM =============================================================================
REM CONCURRENCY TESTS
REM =============================================================================
if "%TEST_CATEGORY%"=="all" goto run_concurrency
if "%TEST_CATEGORY%"=="concurrency" goto run_concurrency
goto skip_concurrency

:run_concurrency
echo ═══════════════════════════════════════════════════════════════
echo   CONCURRENCY TESTS
echo ═══════════════════════════════════════════════════════════════
echo.

echo. >> "!RESULTS_FILE!"
echo CONCURRENCY TESTS >> "!RESULTS_FILE!"
echo ================= >> "!RESULTS_FILE!"

REM CONC-01: Race Condition Test
echo [CONC-01] Ejecutando Race Condition Test...
call scripts\concurrency\race-condition-test.bat
set RESULT=%errorlevel%
set /a TOTAL_TESTS+=1

if !RESULT!==0 (
    echo ✅ CONC-01: PASSED
    echo CONC-01 Race Condition Test: PASSED >> "!RESULTS_FILE!"
    set /a PASSED_TESTS+=1
) else (
    echo ❌ CONC-01: FAILED
    echo CONC-01 Race Condition Test: FAILED >> "!RESULTS_FILE!"
    set /a FAILED_TESTS+=1
)
echo.

:skip_concurrency

REM =============================================================================
REM RESILIENCE TESTS
REM =============================================================================
if "%TEST_CATEGORY%"=="all" goto run_resilience
if "%TEST_CATEGORY%"=="resilience" goto run_resilience
goto skip_resilience

:run_resilience
echo ═══════════════════════════════════════════════════════════════
echo   RESILIENCE TESTS
echo ═══════════════════════════════════════════════════════════════
echo.

echo. >> "!RESULTS_FILE!"
echo RESILIENCE TESTS >> "!RESULTS_FILE!"
echo ================ >> "!RESULTS_FILE!"

REM RES-01: Worker Crash Test
echo [RES-01] Ejecutando Worker Crash Test...
call scripts\resilience\worker-crash-test.bat
set RESULT=%errorlevel%
set /a TOTAL_TESTS+=1

if !RESULT!==0 (
    echo ✅ RES-01: PASSED
    echo RES-01 Worker Crash Test: PASSED >> "!RESULTS_FILE!"
    set /a PASSED_TESTS+=1
) else (
    echo ❌ RES-01: FAILED
    echo RES-01 Worker Crash Test: FAILED >> "!RESULTS_FILE!"
    set /a FAILED_TESTS+=1
)
echo.

:skip_resilience

REM =============================================================================
REM FINAL RESULTS
REM =============================================================================
echo ═══════════════════════════════════════════════════════════════
echo   RESUMEN FINAL
echo ═══════════════════════════════════════════════════════════════
echo.
echo   Total Tests:    !TOTAL_TESTS!
echo   Passed:         !PASSED_TESTS!
echo   Failed:         !FAILED_TESTS!
echo   Success Rate:   !PASSED_TESTS!/!TOTAL_TESTS!
echo.
echo   Fin: %date% %time%
echo.

echo. >> "!RESULTS_FILE!"
echo SUMMARY >> "!RESULTS_FILE!"
echo ======= >> "!RESULTS_FILE!"
echo Total Tests: !TOTAL_TESTS! >> "!RESULTS_FILE!"
echo Passed: !PASSED_TESTS! >> "!RESULTS_FILE!"
echo Failed: !FAILED_TESTS! >> "!RESULTS_FILE!"
echo End Time: %date% %time% >> "!RESULTS_FILE!"

echo   📁 Resultados guardados en: !RESULTS_FILE!
echo.

if !FAILED_TESTS!==0 (
    echo ✅ TODOS LOS TESTS PASARON
    exit /b 0
) else (
    echo ❌ !FAILED_TESTS! TESTS FALLARON
    exit /b 1
)