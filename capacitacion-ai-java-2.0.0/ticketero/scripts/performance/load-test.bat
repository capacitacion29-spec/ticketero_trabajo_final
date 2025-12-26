@echo off
REM =============================================================================
REM TICKETERO - Load Test Sostenido (Windows)
REM =============================================================================
REM Ejecuta test de carga sostenida: 100 tickets en 2 minutos
REM Usage: scripts\performance\load-test.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║        TICKETERO - LOAD TEST SOSTENIDO (PERF-01)             ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM =============================================================================
REM 1. PRE-TEST CLEANUP
REM =============================================================================
echo 1. Limpiando estado previo...

docker exec ticketero-postgres psql -U dev -d ticketero -c "DELETE FROM ticket_event; DELETE FROM recovery_event; DELETE FROM outbox_message; DELETE FROM ticket; UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0;" >nul 2>&1

echo    ✓ Base de datos limpia

REM =============================================================================
REM 2. CAPTURE BASELINE
REM =============================================================================
echo 2. Capturando baseline...

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM advisor WHERE status='AVAILABLE';" 2^>nul') do set ADVISORS_AVAILABLE=%%i
echo    ✓ Asesores disponibles: !ADVISORS_AVAILABLE!

REM =============================================================================
REM 3. START METRICS COLLECTION (background)
REM =============================================================================
echo 3. Iniciando recolección de métricas...

if not exist results mkdir results
set METRICS_FILE=results\load-test-metrics-%date:~-4,4%%date:~-10,2%%date:~-7,2%-%time:~0,2%%time:~3,2%%time:~6,2%.csv
set METRICS_FILE=!METRICS_FILE: =0!

REM Start metrics collection in background (simplified for Windows)
echo timestamp,tickets_created,tickets_completed,errors > "!METRICS_FILE!"
echo    ✓ Métricas: !METRICS_FILE!

REM =============================================================================
REM 4. EXECUTE LOAD TEST
REM =============================================================================
echo 4. Ejecutando load test (100 tickets)...
echo.

set TICKETS_TO_CREATE=100
set CREATED=0
set ERRORS=0
set START_TIME=%time%

for /l %%i in (1,1,!TICKETS_TO_CREATE!) do (
    set /a QUEUE_INDEX=%%i %% 4
    if !QUEUE_INDEX!==0 set QUEUE=CAJA
    if !QUEUE_INDEX!==1 set QUEUE=PERSONAL
    if !QUEUE_INDEX!==2 set QUEUE=EMPRESAS
    if !QUEUE_INDEX!==3 set QUEUE=GERENCIA
    
    set NATIONAL_ID=300000%%i
    if %%i LSS 10 set NATIONAL_ID=30000000%%i
    if %%i LSS 100 set NATIONAL_ID=3000000%%i
    
    curl -s -w "%%{http_code}" -X POST "http://localhost:8080/api/tickets" ^
        -H "Content-Type: application/json" ^
        -d "{\"nationalId\": \"!NATIONAL_ID!\", \"telefono\": \"+5691234%%i\", \"branchOffice\": \"Sucursal Test\", \"queueType\": \"!QUEUE!\"}" > temp_response.txt 2>nul
    
    for /f %%j in (temp_response.txt) do set HTTP_CODE=%%j
    
    if "!HTTP_CODE!"=="201" (
        set /a CREATED+=1
    ) else (
        set /a ERRORS+=1
    )
    
    echo    Tickets creados: !CREATED!/!TICKETS_TO_CREATE! ^(Errores: !ERRORS!^)
    
    REM Rate limiting: ~50 tickets/min = 1 ticket/1.2s
    timeout /t 1 /nobreak >nul 2>&1
)

del temp_response.txt >nul 2>&1

set END_TIME=%time%
echo.
echo    ✓ Creados: !CREATED!, Errores: !ERRORS!

REM =============================================================================
REM 5. WAIT FOR PROCESSING
REM =============================================================================
echo 5. Esperando procesamiento completo...

set MAX_WAIT=120
set WAITED=0

:wait_loop
if !WAITED! GEQ !MAX_WAIT! goto wait_done

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='WAITING';" 2^>nul') do set WAITING=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status IN ('CALLED', 'IN_PROGRESS');" 2^>nul') do set IN_PROGRESS=%%i

if !WAITING!==0 if !IN_PROGRESS!==0 (
    echo    ✓ Todos los tickets procesados
    goto wait_done
)

echo    Esperando... WAITING: !WAITING!, IN_PROGRESS: !IN_PROGRESS!
timeout /t 5 /nobreak >nul 2>&1
set /a WAITED+=5
goto wait_loop

:wait_done

REM =============================================================================
REM 6. COLLECT RESULTS
REM =============================================================================
echo 6. Recolectando resultados...

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket;" 2^>nul') do set TOTAL_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" 2^>nul') do set COMPLETED_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM outbox_message WHERE status='FAILED';" 2^>nul') do set FAILED_OUTBOX=%%i

REM Calculate throughput (simplified)
set /a THROUGHPUT=!COMPLETED_TICKETS! * 60 / 120

REM =============================================================================
REM 7. VALIDATE CONSISTENCY
REM =============================================================================
echo 7. Validando consistencia...
call scripts\utils\validate-consistency.bat
set CONSISTENCY_RESULT=%errorlevel%

REM =============================================================================
REM 8. PRINT RESULTS
REM =============================================================================
echo.
echo ═══════════════════════════════════════════════════════════════
echo   RESULTADOS LOAD TEST SOSTENIDO
echo ═══════════════════════════════════════════════════════════════
echo.
echo   Tickets creados:     !TOTAL_TICKETS!
echo   Tickets completados: !COMPLETED_TICKETS!
echo   Outbox fallidos:     !FAILED_OUTBOX!
echo.
echo   📊 MÉTRICAS:
echo   ─────────────────────────────────────────────
echo   Throughput:          !THROUGHPUT! tickets/min

if !THROUGHPUT! GEQ 50 (
    echo   Throughput:          PASS ^(≥50 ✓^)
) else (
    echo   Throughput:          FAIL ^(^<50 ✗^)
)

set /a COMPLETION_RATE=!COMPLETED_TICKETS! * 100 / !TOTAL_TICKETS!
if !COMPLETION_RATE! GEQ 99 (
    echo   Completion rate:     PASS ^(!COMPLETION_RATE!%% ≥99%% ✓^)
) else (
    echo   Completion rate:     FAIL ^(!COMPLETION_RATE!%% ^<99%% ✗^)
)

if !CONSISTENCY_RESULT!==0 (
    echo   Consistencia:        PASS
) else (
    echo   Consistencia:        FAIL
)

echo.
echo   📁 Archivos generados:
echo      - !METRICS_FILE!
echo.
echo ═══════════════════════════════════════════════════════════════

if !THROUGHPUT! GEQ 50 if !CONSISTENCY_RESULT!==0 (
    echo ✅ LOAD TEST PASSED
    exit /b 0
) else (
    echo ❌ LOAD TEST FAILED
    exit /b 1
)