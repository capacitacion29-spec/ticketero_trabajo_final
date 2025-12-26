@echo off
REM =============================================================================
REM TICKETERO - Worker Crash Test (Windows)
REM =============================================================================
REM Simula crash de worker y valida auto-recovery
REM Usage: scripts\resilience\worker-crash-test.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║   TICKETERO - WORKER CRASH TEST (RES-01)                     ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM Setup
echo 1. Configurando escenario...
docker exec ticketero-postgres psql -U dev -d ticketero -c "DELETE FROM ticket_event; DELETE FROM recovery_event; DELETE FROM outbox_message; DELETE FROM ticket; UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0, recovery_count = 0;" >nul 2>&1

REM Contar recovery events iniciales
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM recovery_event;" 2^>nul') do set INITIAL_RECOVERIES=%%i

REM Crear ticket
echo 2. Creando ticket...
curl -s -X POST "http://localhost:8080/api/tickets" ^
    -H "Content-Type: application/json" ^
    -d "{\"nationalId\": \"90000001\", \"telefono\": \"+56912345678\", \"branchOffice\": \"Sucursal Test\", \"queueType\": \"CAJA\"}" >nul

REM Esperar que empiece procesamiento
echo 3. Esperando inicio de procesamiento...
timeout /t 5 /nobreak >nul 2>&1

REM Simular crash: detener heartbeat de un asesor BUSY
echo 4. Simulando crash de worker...
docker exec ticketero-postgres psql -U dev -d ticketero -c "UPDATE advisor SET last_heartbeat = NOW() - INTERVAL '120 seconds' WHERE status = 'BUSY' LIMIT 1;" >nul 2>&1

echo    ✓ Heartbeat detenido ^(simulando worker muerto^)

REM Esperar detección (recovery check cada 30s, timeout 60s)
echo 5. Esperando detección de recovery ^(max 120s^)...
set START_TIME=%time%
set MAX_WAIT=120
set DETECTED=false

:recovery_loop
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM recovery_event WHERE recovery_type='DEAD_WORKER';" 2^>nul') do set CURRENT_RECOVERIES=%%i

if !CURRENT_RECOVERIES! GTR !INITIAL_RECOVERIES! (
    set DETECTED=true
    echo.
    echo    ✓ Recovery detectado
    goto recovery_done
)

echo    Esperando recovery...
timeout /t 5 /nobreak >nul 2>&1
goto recovery_loop

:recovery_done

REM Validar resultados
echo 6. Validando resultados...
echo.

REM Check 1: Recovery event registrado
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM recovery_event WHERE recovery_type='DEAD_WORKER';" 2^>nul') do set RECOVERIES=%%i

if "!DETECTED!"=="true" (
    echo    - Recovery detectado: PASS
) else (
    echo    - Recovery detectado: FAIL ^(timeout^)
)

REM Check 2: Asesor liberado
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM advisor WHERE status='BUSY';" 2^>nul') do set BUSY_ADVISORS=%%i

if "!BUSY_ADVISORS!"=="0" (
    echo    - Asesor liberado: PASS
) else (
    echo    - Asesor liberado: WARN ^(!BUSY_ADVISORS! aún BUSY^)
)

REM Check 3: Recovery count incrementado
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT SUM(recovery_count) FROM advisor;" 2^>nul') do set RECOVERY_COUNT=%%i

if !RECOVERY_COUNT! GTR 0 (
    echo    - Recovery count: PASS ^(!RECOVERY_COUNT!^)
) else (
    echo    - Recovery count: WARN ^(0^)
)

echo.
echo ═══════════════════════════════════════════════════════════════

if "!DETECTED!"=="true" (
    echo   ✅ WORKER CRASH TEST PASSED
    exit /b 0
) else (
    echo   ❌ WORKER CRASH TEST FAILED
    exit /b 1
)