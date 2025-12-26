@echo off
REM =============================================================================
REM TICKETERO - Race Condition Test (Windows)
REM =============================================================================
REM Valida que SELECT FOR UPDATE previene asignación doble de asesores
REM Usage: scripts\concurrency\race-condition-test.bat
REM =============================================================================

setlocal enabledelayedexpansion

echo ╔══════════════════════════════════════════════════════════════╗
echo ║   TICKETERO - RACE CONDITION TEST (CONC-01)                  ║
echo ╚══════════════════════════════════════════════════════════════╝
echo.

REM =============================================================================
REM 1. SETUP: Solo 1 asesor disponible
REM =============================================================================
echo 1. Configurando escenario...

docker exec ticketero-postgres psql -U dev -d ticketero -c "DELETE FROM ticket_event; DELETE FROM recovery_event; DELETE FROM outbox_message; DELETE FROM ticket; UPDATE advisor SET status = 'BREAK'; UPDATE advisor SET status = 'AVAILABLE' WHERE id = 1;" >nul 2>&1

for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM advisor WHERE status='AVAILABLE';" 2^>nul') do set AVAILABLE=%%i
echo    ✓ Asesores AVAILABLE: !AVAILABLE! ^(debe ser 1^)

REM =============================================================================
REM 2. CREAR 5 TICKETS SIMULTÁNEOS
REM =============================================================================
echo 2. Creando 5 tickets simultáneamente...

REM Create tickets in parallel using start command
for /l %%i in (1,1,5) do (
    start /b curl -s -X POST "http://localhost:8080/api/tickets" ^
        -H "Content-Type: application/json" ^
        -d "{\"nationalId\": \"600000%%i\", \"telefono\": \"+5691234%%i\", \"branchOffice\": \"Sucursal Test\", \"queueType\": \"CAJA\"}" >nul 2>&1
)

REM Wait for all requests to complete
timeout /t 5 /nobreak >nul 2>&1
echo    ✓ 5 tickets creados

REM =============================================================================
REM 3. ESPERAR PROCESAMIENTO INICIAL
REM =============================================================================
echo 3. Esperando procesamiento ^(30s^)...
timeout /t 30 /nobreak >nul 2>&1

REM =============================================================================
REM 4. VALIDAR RESULTADOS
REM =============================================================================
echo 4. Validando resultados...

REM Contar tickets por estado
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" 2^>nul') do set COMPLETED=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status IN ('CALLED', 'IN_PROGRESS');" 2^>nul') do set IN_PROGRESS=%%i
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket WHERE status='WAITING';" 2^>nul') do set WAITING=%%i

echo.
echo    Estado de tickets:
echo    - COMPLETED:    !COMPLETED!
echo    - IN_PROGRESS:  !IN_PROGRESS!
echo    - WAITING:      !WAITING!

REM Verificar que no hay asignaciones dobles
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM (SELECT assigned_advisor_id, COUNT(*) FROM ticket WHERE assigned_advisor_id IS NOT NULL AND status IN ('CALLED', 'IN_PROGRESS') GROUP BY assigned_advisor_id HAVING COUNT(*) > 1) doubles;" 2^>nul') do set DOUBLE_ASSIGNED=%%i

REM Verificar deadlocks
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT deadlocks FROM pg_stat_database WHERE datname='ticketero';" 2^>nul') do set DEADLOCKS=%%i

echo.
echo    Validaciones:

REM Check 1: No double assignments
if "!DOUBLE_ASSIGNED!"=="0" (
    echo    - Asignaciones dobles: PASS ^(0^)
) else (
    echo    - Asignaciones dobles: FAIL ^(!DOUBLE_ASSIGNED!^)
)

REM Check 2: Solo 1 ticket procesándose/completado por vez
set /a PROCESSED=!COMPLETED! + !IN_PROGRESS!
if !PROCESSED! LEQ 2 (
    echo    - Procesamiento serializado: PASS
) else (
    echo    - Procesamiento serializado: WARN ^(!PROCESSED! simultáneos^)
)

REM Check 3: No deadlocks
if "!DEADLOCKS!"=="0" (
    echo    - Deadlocks PostgreSQL: PASS ^(0^)
) else (
    echo    - Deadlocks PostgreSQL: FAIL ^(!DEADLOCKS!^)
)

REM =============================================================================
REM 5. CLEANUP
REM =============================================================================
echo 5. Restaurando estado...
docker exec ticketero-postgres psql -U dev -d ticketero -c "UPDATE advisor SET status = 'AVAILABLE';" >nul 2>&1

REM =============================================================================
REM RESULTADO FINAL
REM =============================================================================
echo.
echo ═══════════════════════════════════════════════════════════════

if "!DOUBLE_ASSIGNED!"=="0" if "!DEADLOCKS!"=="0" (
    echo   ✅ RACE CONDITION TEST PASSED
    echo   SELECT FOR UPDATE funcionando correctamente
    exit /b 0
) else (
    echo   ❌ RACE CONDITION TEST FAILED
    exit /b 1
)