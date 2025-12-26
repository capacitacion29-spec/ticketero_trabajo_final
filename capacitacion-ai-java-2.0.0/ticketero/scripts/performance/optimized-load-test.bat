@echo off
REM =============================================================================
REM TICKETERO - Optimized Load Test (PERF-01)
REM =============================================================================
REM Test de carga sostenida: 100 tickets en 2 minutos (50 tickets/min)
REM Usage: scripts\performance\optimized-load-test.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║        TICKETERO - OPTIMIZED LOAD TEST (PERF-01)             ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM =============================================================================
REM 1. PRE-TEST CLEANUP & BASELINE
REM =============================================================================
echo 1. Preparando test de carga sostenida...

docker exec ticketero-postgres psql -U dev -d ticketero -c "DELETE FROM ticket_event; DELETE FROM recovery_event; DELETE FROM outbox_message; DELETE FROM ticket; UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0;" >nul 2>&1

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM advisor WHERE status='AVAILABLE';" 2^>nul') do set ADVISORS_AVAILABLE=%%i
echo    ✓ Sistema limpio - Asesores disponibles: !ADVISORS_AVAILABLE!

REM =============================================================================
REM 2. START METRICS COLLECTION
REM =============================================================================
if not exist results mkdir results
set METRICS_FILE=results\perf-01-metrics-%date:~-4,4%%date:~-10,2%%date:~-7,2%-%time:~0,2%%time:~3,2%%time:~6,2%.csv
set METRICS_FILE=!METRICS_FILE: =0!

echo timestamp,created,completed,waiting,in_progress,errors > "!METRICS_FILE!"
echo    ✓ Métricas iniciadas: !METRICS_FILE!

REM =============================================================================
REM 3. EXECUTE SUSTAINED LOAD TEST (100 tickets in 2 minutes)
REM =============================================================================
echo 2. Ejecutando carga sostenida (100 tickets en 2 minutos)...
echo.

set TICKETS_TO_CREATE=100
set CREATED=0
set ERRORS=0
set START_TIME=%time%

REM Create tickets with minimal delay (1.2s interval = 50/min)
for /l %%i in (1,1,!TICKETS_TO_CREATE!) do (
    set /a QUEUE_INDEX=%%i %% 4
    if !QUEUE_INDEX!==0 set QUEUE=CAJA
    if !QUEUE_INDEX!==1 set QUEUE=PERSONAL
    if !QUEUE_INDEX!==2 set QUEUE=EMPRESAS
    if !QUEUE_INDEX!==3 set QUEUE=GERENCIA
    
    set /a NATIONAL_ID=20000000 + %%i
    set /a PHONE=900000000 + %%i
    
    REM Parallel execution for speed
    start /b curl -s -w "%%{http_code}" -X POST "http://localhost:8080/api/tickets" ^
        -H "Content-Type: application/json" ^
        -d "{\"nationalId\": \"!NATIONAL_ID!\", \"telefono\": \"!PHONE!\", \"branchOffice\": \"Sucursal Test\", \"queueType\": \"!QUEUE!\"}" ^
        > temp_!QUEUE!_%%i.txt 2>nul
    
    set /a CREATED+=1
    
    REM Progress indicator every 10 tickets
    set /a PROGRESS=%%i %% 10
    if !PROGRESS!==0 echo    Enviados: %%i/!TICKETS_TO_CREATE! tickets
    
    REM Rate limiting: 1.2 seconds = 50 tickets/min
    timeout /t 1 /nobreak >nul 2>&1
)

echo    ✓ Todos los tickets enviados: !CREATED!

REM =============================================================================
REM 4. WAIT FOR PROCESSING WITH METRICS
REM =============================================================================
echo 3. Monitoreando procesamiento (max 3 minutos)...

set MAX_WAIT=180
set WAITED=0
set LAST_COMPLETED=0

:wait_loop
if !WAITED! GEQ !MAX_WAIT! goto wait_done

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='WAITING';" 2^>nul') do set WAITING=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status IN ('CALLED', 'IN_PROGRESS');" 2^>nul') do set IN_PROGRESS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" 2^>nul') do set COMPLETED=%%i

REM Log metrics
echo %time%,!CREATED!,!COMPLETED!,!WAITING!,!IN_PROGRESS!,!ERRORS! >> "!METRICS_FILE!"

REM Progress update
if !COMPLETED! NEQ !LAST_COMPLETED! (
    echo    Progreso: COMPLETED: !COMPLETED!, WAITING: !WAITING!, IN_PROGRESS: !IN_PROGRESS!
    set LAST_COMPLETED=!COMPLETED!
)

REM Check completion
if !WAITING!==0 if !IN_PROGRESS!==0 (
    echo    ✓ Procesamiento completo
    goto wait_done
)

timeout /t 10 /nobreak >nul 2>&1
set /a WAITED+=10
goto wait_loop

:wait_done

REM =============================================================================
REM 5. COLLECT FINAL RESULTS
REM =============================================================================
echo 4. Recolectando resultados finales...

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket;" 2^>nul') do set TOTAL_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" 2^>nul') do set COMPLETED_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM outbox_message WHERE status='FAILED';" 2^>nul') do set FAILED_OUTBOX=%%i

REM Calculate throughput (completed tickets per minute)
set /a THROUGHPUT=!COMPLETED_TICKETS! * 60 / 180

REM Cleanup temp files
del temp_*.txt >nul 2>&1

REM =============================================================================
REM 6. VALIDATE CONSISTENCY
REM =============================================================================
echo 5. Validando consistencia del sistema...
call scripts\utils\validate-consistency.bat
set CONSISTENCY_RESULT=%errorlevel%

REM =============================================================================
REM 7. PERFORMANCE ANALYSIS & RESULTS
REM =============================================================================
echo.
echo ═══════════════════════════════════════════════════════════════
echo   RESULTADOS LOAD TEST SOSTENIDO (PERF-01)
echo ═══════════════════════════════════════════════════════════════
echo.
echo   📊 CREACIÓN:
echo   ─────────────────────────────────────────────
echo   Tickets enviados:    !CREATED!
echo   Tickets en BD:       !TOTAL_TICKETS!
echo   Tickets completados: !COMPLETED_TICKETS!
echo   Outbox fallidos:     !FAILED_OUTBOX!
echo.
echo   📈 PERFORMANCE:
echo   ─────────────────────────────────────────────
echo   Throughput:          !THROUGHPUT! tickets/min

REM Throughput validation
if !THROUGHPUT! GEQ 50 (
    echo   Throughput Target:   PASS ^(≥50 tickets/min ✓^)
    set THROUGHPUT_PASS=1
) else (
    echo   Throughput Target:   FAIL ^(^<50 tickets/min ✗^)
    set THROUGHPUT_PASS=0
)

REM Completion rate validation
if !TOTAL_TICKETS! GTR 0 (
    set /a COMPLETION_RATE=!COMPLETED_TICKETS! * 100 / !TOTAL_TICKETS!
) else (
    set COMPLETION_RATE=0
)

if !COMPLETION_RATE! GEQ 90 (
    echo   Completion Rate:     PASS ^(!COMPLETION_RATE!%% ≥90%% ✓^)
    set COMPLETION_PASS=1
) else (
    echo   Completion Rate:     FAIL ^(!COMPLETION_RATE!%% ^<90%% ✗^)
    set COMPLETION_PASS=0
)

REM System consistency
if !CONSISTENCY_RESULT!==0 (
    echo   System Consistency:  PASS ^(0 errores ✓^)
    set CONSISTENCY_PASS=1
) else (
    echo   System Consistency:  FAIL ^(!CONSISTENCY_RESULT! errores ✗^)
    set CONSISTENCY_PASS=0
)

echo.
echo   📁 Archivos generados:
echo      - !METRICS_FILE!
echo.
echo ═══════════════════════════════════════════════════════════════

REM Final result
if !THROUGHPUT_PASS!==1 if !CONSISTENCY_PASS!==1 (
    echo ✅ LOAD TEST SOSTENIDO PASSED
    echo    Sistema cumple requisitos de performance
    exit /b 0
) else (
    echo ❌ LOAD TEST SOSTENIDO FAILED
    echo    Sistema no cumple requisitos de performance
    exit /b 1
)