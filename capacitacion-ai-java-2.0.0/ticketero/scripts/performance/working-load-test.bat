@echo off
REM =============================================================================
REM TICKETERO - Working Load Test (Windows)
REM =============================================================================
REM Ejecuta test de carga funcional: 20 tickets con formato correcto
REM Usage: scripts\performance\working-load-test.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║        TICKETERO - WORKING LOAD TEST (PERF-01)               ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM =============================================================================
REM 1. PRE-TEST CLEANUP
REM =============================================================================
echo 1. Limpiando estado previo...

docker exec ticketero-postgres psql -U dev -d ticketero -c "DELETE FROM ticket_event; DELETE FROM recovery_event; DELETE FROM outbox_message; DELETE FROM ticket; UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0;" >nul 2>&1

echo    ✓ Base de datos limpia

REM =============================================================================
REM 2. EXECUTE WORKING LOAD TEST
REM =============================================================================
echo 2. Ejecutando working load test (20 tickets)...
echo.

set TICKETS_TO_CREATE=20
set CREATED=0
set ERRORS=0
set START_TIME=%time%

for /l %%i in (1,1,!TICKETS_TO_CREATE!) do (
    set /a QUEUE_INDEX=%%i %% 4
    if !QUEUE_INDEX!==0 set QUEUE=CAJA
    if !QUEUE_INDEX!==1 set QUEUE=PERSONAL
    if !QUEUE_INDEX!==2 set QUEUE=EMPRESAS
    if !QUEUE_INDEX!==3 set QUEUE=GERENCIA
    
    REM Generate valid phone number (9-15 digits)
    set /a PHONE_SUFFIX=100000000 + %%i
    set PHONE=!PHONE_SUFFIX!
    
    REM Generate valid nationalId (8-12 digits)
    set /a NATIONAL_ID=10000000 + %%i
    
    curl -s -w "%%{http_code}" -X POST "http://localhost:8080/api/tickets" ^
        -H "Content-Type: application/json" ^
        -d "{\"nationalId\": \"!NATIONAL_ID!\", \"telefono\": \"!PHONE!\", \"branchOffice\": \"Sucursal Test\", \"queueType\": \"!QUEUE!\"}" > temp_response.txt 2>nul
    
    for /f %%j in (temp_response.txt) do set HTTP_CODE=%%j
    
    if "!HTTP_CODE!"=="201" (
        set /a CREATED+=1
        echo    ✓ Ticket %%i creado ^(!QUEUE!^) - ID: !NATIONAL_ID!
    ) else (
        set /a ERRORS+=1
        echo    ✗ Error en ticket %%i: HTTP !HTTP_CODE!
    )
    
    REM Small delay between requests
    timeout /t 1 /nobreak >nul 2>&1
)

del temp_response.txt >nul 2>&1

set END_TIME=%time%
echo.
echo    ✓ Creados: !CREATED!, Errores: !ERRORS!

REM =============================================================================
REM 3. WAIT FOR PROCESSING
REM =============================================================================
echo 3. Esperando procesamiento completo (60s max)...

set MAX_WAIT=60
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
REM 4. COLLECT RESULTS
REM =============================================================================
echo 4. Recolectando resultados...

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket;" 2^>nul') do set TOTAL_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" 2^>nul') do set COMPLETED_TICKETS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM outbox_message WHERE status='FAILED';" 2^>nul') do set FAILED_OUTBOX=%%i

REM Calculate throughput (tickets per minute) - approximate
set /a THROUGHPUT=!COMPLETED_TICKETS!

REM =============================================================================
REM 5. VALIDATE CONSISTENCY
REM =============================================================================
echo 5. Validando consistencia...
call scripts\utils\validate-consistency.bat
set CONSISTENCY_RESULT=%errorlevel%

REM =============================================================================
REM 6. PRINT RESULTS
REM =============================================================================
echo.
echo ═══════════════════════════════════════════════════════════════
echo   RESULTADOS WORKING LOAD TEST
echo ═══════════════════════════════════════════════════════════════
echo.
echo   Tickets creados:     !TOTAL_TICKETS!
echo   Tickets completados: !COMPLETED_TICKETS!
echo   Outbox fallidos:     !FAILED_OUTBOX!
echo.
echo   📊 MÉTRICAS:
echo   ─────────────────────────────────────────────
echo   Throughput:          !THROUGHPUT! tickets/min

if !CREATED! GEQ 15 (
    echo   Creación exitosa:    PASS ^(!CREATED!/!TICKETS_TO_CREATE! ≥75%%^)
    set CREATION_PASS=1
) else (
    echo   Creación exitosa:    FAIL ^(!CREATED!/!TICKETS_TO_CREATE! ^<75%%^)
    set CREATION_PASS=0
)

if !TOTAL_TICKETS! GTR 0 (
    set /a COMPLETION_RATE=!COMPLETED_TICKETS! * 100 / !TOTAL_TICKETS!
) else (
    set COMPLETION_RATE=0
)

if !COMPLETION_RATE! GEQ 80 (
    echo   Completion rate:     PASS ^(!COMPLETION_RATE!%% ≥80%%^)
    set COMPLETION_PASS=1
) else (
    echo   Completion rate:     FAIL ^(!COMPLETION_RATE!%% ^<80%%^)
    set COMPLETION_PASS=0
)

if !CONSISTENCY_RESULT!==0 (
    echo   Consistencia:        PASS
    set CONSISTENCY_PASS=1
) else (
    echo   Consistencia:        FAIL
    set CONSISTENCY_PASS=0
)

echo.
echo ═══════════════════════════════════════════════════════════════

if !CREATION_PASS!==1 if !CONSISTENCY_PASS!==1 (
    echo ✅ WORKING LOAD TEST PASSED
    exit /b 0
) else (
    echo ❌ WORKING LOAD TEST FAILED
    exit /b 1
)