@echo off
REM =============================================================================
REM TICKETERO - Consistency Validator (Windows)
REM =============================================================================
REM Valida consistencia del sistema después de pruebas de carga
REM Usage: scripts\utils\validate-consistency.bat
REM =============================================================================

echo ===============================================================
echo   TICKETERO - VALIDACION DE CONSISTENCIA
echo ===============================================================
echo.

set ERRORS=0

REM 1. Tickets en estado inconsistente
echo|set /p="1. Tickets en estado inconsistente... "
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM ticket t WHERE (t.status = 'IN_PROGRESS' AND t.started_at IS NULL) OR (t.status = 'COMPLETED' AND t.completed_at IS NULL) OR (t.status = 'CALLED' AND t.assigned_advisor_id IS NULL);" 2^>nul') do set INCONSISTENT=%%i

if "%INCONSISTENT%"=="0" (
    echo PASS ^(0 encontrados^)
) else (
    echo FAIL ^(%INCONSISTENT% encontrados^)
    set /a ERRORS+=1
)

REM 2. Asesores BUSY sin ticket activo
echo|set /p="2. Asesores BUSY sin ticket activo... "
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM advisor a WHERE a.status = 'BUSY' AND NOT EXISTS (SELECT 1 FROM ticket t WHERE t.assigned_advisor_id = a.id AND t.status IN ('CALLED', 'IN_PROGRESS'));" 2^>nul') do set BUSY_NO_TICKET=%%i

if "%BUSY_NO_TICKET%"=="0" (
    echo PASS ^(0 encontrados^)
) else (
    echo WARN ^(%BUSY_NO_TICKET% encontrados - recovery pendiente^)
)

REM 3. Mensajes Outbox fallidos
echo|set /p="3. Mensajes Outbox FAILED... "
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT COUNT(*) FROM outbox_message WHERE status='FAILED';" 2^>nul') do set OUTBOX_FAILED=%%i

if "%OUTBOX_FAILED%"=="0" (
    echo PASS ^(0 fallidos^)
) else (
    echo FAIL ^(%OUTBOX_FAILED% mensajes fallidos^)
    set /a ERRORS+=1
)

REM 4. Conexiones DB abiertas
echo|set /p="4. Conexiones PostgreSQL... "
for /f %%i in ('docker exec ticketero-postgres psql -U dev -d ticketero -t -c "SELECT count(*) FROM pg_stat_activity WHERE datname='ticketero';" 2^>nul') do set DB_CONN=%%i

if %DB_CONN% LSS 20 (
    echo OK ^(%DB_CONN% conexiones^)
) else (
    echo WARN ^(%DB_CONN% conexiones - revisar pool^)
)

echo.
echo ===============================================================
if %ERRORS%==0 (
    echo   RESULTADO: SISTEMA CONSISTENTE
) else (
    echo   RESULTADO: %ERRORS% ERRORES DE CONSISTENCIA
)
echo ===============================================================

exit /b %ERRORS%