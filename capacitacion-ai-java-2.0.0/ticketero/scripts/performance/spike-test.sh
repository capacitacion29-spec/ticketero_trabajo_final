#!/bin/bash
# =============================================================================
# TICKETERO - Spike Test
# =============================================================================
# Ejecuta test de spike: 50 tickets simultáneos en 10 segundos
# Usage: ./scripts/performance/spike-test.sh
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║        TICKETERO - SPIKE TEST (PERF-02)                      ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Cleanup
echo -e "${YELLOW}1. Limpiando estado previo...${NC}"
docker exec ticketero-postgres psql -U dev -d ticketero -c "
    DELETE FROM ticket_event;
    DELETE FROM recovery_event;
    DELETE FROM outbox_message;
    DELETE FROM ticket;
    UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0;
" > /dev/null 2>&1

# Start metrics
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
METRICS_FILE="$PROJECT_ROOT/results/spike-test-metrics-$(date +%Y%m%d-%H%M%S).csv"
mkdir -p "$PROJECT_ROOT/results"
"$SCRIPT_DIR/../utils/metrics-collector.sh" 120 "$METRICS_FILE" &
METRICS_PID=$!

# Execute spike
echo -e "${YELLOW}2. Ejecutando spike (50 tickets en 10 segundos)...${NC}"
START_TIME=$(date +%s)

# Crear 50 tickets en paralelo
for i in $(seq 1 50); do
    (
        QUEUE_INDEX=$((i % 4))
        QUEUES=("CAJA" "PERSONAL" "EMPRESAS" "GERENCIA")
        QUEUE=${QUEUES[$QUEUE_INDEX]}
        
        curl -s -X POST "http://localhost:8080/api/tickets" \
            -H "Content-Type: application/json" \
            -d "{
                \"nationalId\": \"400000$(printf '%03d' $i)\",
                \"telefono\": \"+5691234${i}\",
                \"branchOffice\": \"Sucursal Test\",
                \"queueType\": \"${QUEUE}\"
            }" > /dev/null
    ) &
done

wait
SPIKE_END=$(date +%s)
SPIKE_DURATION=$((SPIKE_END - START_TIME))
echo "   ✓ Spike completado en ${SPIKE_DURATION} segundos"

# Wait for processing
echo -e "${YELLOW}3. Esperando procesamiento...${NC}"
MAX_WAIT=180
WAITED=0

while [ $WAITED -lt $MAX_WAIT ]; do
    COMPLETED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
        "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" | xargs)
    
    if [ "$COMPLETED" -ge 50 ]; then
        PROCESS_END=$(date +%s)
        TOTAL_PROCESS_TIME=$((PROCESS_END - START_TIME))
        echo "   ✓ Todos procesados en ${TOTAL_PROCESS_TIME} segundos"
        break
    fi
    
    echo -ne "\r   Completados: $COMPLETED/50    "
    sleep 5
    WAITED=$((WAITED + 5))
done

# Stop metrics
kill $METRICS_PID 2>/dev/null || true

# Results
echo ""
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  RESULTADOS SPIKE TEST${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo ""
echo "  Tickets creados:     50 en ${SPIKE_DURATION}s"
echo "  Tiempo procesamiento: ${TOTAL_PROCESS_TIME:-timeout}s"
echo ""

# Validate
"$SCRIPT_DIR/../utils/validate-consistency-complete.sh"

if [ "${TOTAL_PROCESS_TIME:-999}" -lt 180 ]; then
    echo -e "${GREEN}✅ SPIKE TEST PASSED${NC}"
else
    echo -e "${RED}❌ SPIKE TEST FAILED (timeout)${NC}"
    exit 1
fi