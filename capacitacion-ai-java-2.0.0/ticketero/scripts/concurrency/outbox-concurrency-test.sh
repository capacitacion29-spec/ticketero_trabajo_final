#!/bin/bash
# =============================================================================
# TICKETERO - Outbox Concurrency Test
# =============================================================================
# Valida que el patrón Outbox maneja carga alta sin duplicados
# Usage: ./scripts/concurrency/outbox-concurrency-test.sh
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║   TICKETERO - OUTBOX CONCURRENCY TEST (CONC-03)              ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Setup
echo -e "${YELLOW}1. Limpiando estado...${NC}"
docker exec ticketero-postgres psql -U dev -d ticketero -c "
    DELETE FROM ticket_event;
    DELETE FROM outbox_message;
    DELETE FROM ticket;
" > /dev/null 2>&1

# Crear 100 tickets simultáneos
echo -e "${YELLOW}2. Creando 100 tickets simultáneamente...${NC}"
START_TIME=$(date +%s)

for i in $(seq 1 100); do
    (
        curl -s -X POST "http://localhost:8080/api/tickets" \
            -H "Content-Type: application/json" \
            -d "{
                \"nationalId\": \"800$(printf '%05d' $i)\",
                \"telefono\": \"+56912345678\",
                \"branchOffice\": \"Sucursal Test\",
                \"queueType\": \"CAJA\"
            }" > /dev/null
    ) &
done

wait
CREATE_END=$(date +%s)
CREATE_TIME=$((CREATE_END - START_TIME))
echo "   ✓ 100 tickets creados en ${CREATE_TIME}s"

# Verificar mensajes en Outbox
OUTBOX_COUNT=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM outbox_message;" | xargs)
echo "   ✓ Mensajes en Outbox: $OUTBOX_COUNT"

# Esperar que todos se publiquen
echo -e "${YELLOW}3. Esperando publicación a RabbitMQ (max 30s)...${NC}"
MAX_WAIT=30
WAITED=0

while [ $WAITED -lt $MAX_WAIT ]; do
    PENDING=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
        "SELECT COUNT(*) FROM outbox_message WHERE status='PENDING';" | xargs)
    
    if [ "$PENDING" -eq 0 ]; then
        PUBLISH_END=$(date +%s)
        PUBLISH_TIME=$((PUBLISH_END - CREATE_END))
        echo "   ✓ Todos publicados en ${PUBLISH_TIME}s"
        break
    fi
    
    echo -ne "\r   Pendientes: $PENDING    "
    sleep 2
    WAITED=$((WAITED + 2))
done

echo ""

# Validar resultados
echo -e "${YELLOW}4. Validando resultados...${NC}"

SENT=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM outbox_message WHERE status='SENT';" | xargs)
FAILED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM outbox_message WHERE status='FAILED';" | xargs)
PENDING=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM outbox_message WHERE status='PENDING';" | xargs)

echo ""
echo "   Outbox status:"
echo "   - SENT:    $SENT"
echo "   - FAILED:  $FAILED"
echo "   - PENDING: $PENDING"
echo ""

PASS=true

# Check: Todos enviados
if [ "$SENT" -eq 100 ]; then
    echo -e "   - 100% enviados: ${GREEN}PASS${NC}"
else
    echo -e "   - 100% enviados: ${RED}FAIL${NC} ($SENT/100)"
    PASS=false
fi

if [ "$FAILED" -eq 0 ]; then
    echo -e "   - 0 fallidos: ${GREEN}PASS${NC}"
else
    echo -e "   - 0 fallidos: ${RED}FAIL${NC} ($FAILED)"
    PASS=false
fi

if [ "${PUBLISH_TIME:-999}" -lt 10 ]; then
    echo -e "   - Tiempo < 10s: ${GREEN}PASS${NC} (${PUBLISH_TIME}s)"
else
    echo -e "   - Tiempo < 10s: ${RED}FAIL${NC} (${PUBLISH_TIME:-timeout}s)"
    PASS=false
fi

echo ""
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

if [ "$PASS" = true ]; then
    echo -e "  ${GREEN}✅ OUTBOX CONCURRENCY TEST PASSED${NC}"
    exit 0
else
    echo -e "  ${RED}❌ OUTBOX CONCURRENCY TEST FAILED${NC}"
    exit 1
fi