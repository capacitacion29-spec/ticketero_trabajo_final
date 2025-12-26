#!/bin/bash
# =============================================================================
# TICKETERO - Idempotency Test
# =============================================================================
# Valida que tickets ya procesados no se reprocesan
# Usage: ./scripts/concurrency/idempotency-test.sh
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║   TICKETERO - IDEMPOTENCY TEST (CONC-02)                     ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Setup
echo -e "${YELLOW}1. Configurando escenario...${NC}"
docker exec ticketero-postgres psql -U dev -d ticketero -c "
    DELETE FROM ticket_event;
    DELETE FROM recovery_event;
    DELETE FROM outbox_message;
    DELETE FROM ticket;
    UPDATE advisor SET status = 'AVAILABLE', total_tickets_served = 0;
" > /dev/null 2>&1

# Crear y esperar que se complete un ticket
echo -e "${YELLOW}2. Creando ticket y esperando procesamiento...${NC}"

RESPONSE=$(curl -s -X POST "http://localhost:8080/api/tickets" \
    -H "Content-Type: application/json" \
    -d '{
        "nationalId": "70000001",
        "telefono": "+56912345678",
        "branchOffice": "Sucursal Test",
        "queueType": "CAJA"
    }')

TICKET_ID=$(echo "$RESPONSE" | grep -o '"numero":"[^"]*"' | cut -d'"' -f4)
echo "   ✓ Ticket creado: $TICKET_ID"

# Esperar procesamiento
sleep 30

# Capturar estado
INITIAL_COMPLETED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" | xargs)
INITIAL_EVENTS=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM ticket_event;" | xargs)
INITIAL_SERVED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT SUM(total_tickets_served) FROM advisor;" | xargs)

echo "   Estado inicial:"
echo "   - Tickets completados: $INITIAL_COMPLETED"
echo "   - Eventos registrados: $INITIAL_EVENTS"
echo "   - Total servidos: $INITIAL_SERVED"

# Simular redelivery creando mensaje duplicado
echo -e "${YELLOW}3. Simulando redelivery de mensaje...${NC}"

# Obtener ticket ID de la BD
DB_TICKET_ID=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT id FROM ticket WHERE numero='$TICKET_ID';" | xargs)

# Crear mensaje outbox duplicado manualmente
docker exec ticketero-postgres psql -U dev -d ticketero -c "
    INSERT INTO outbox_message (ticket_id, event_type, payload, status, created_at)
    VALUES ($DB_TICKET_ID, 'TICKET_CREATED', 
            '{\"ticketId\":$DB_TICKET_ID,\"numero\":\"$TICKET_ID\",\"queueType\":\"CAJA\",\"telefono\":\"+56912345678\"}',
            'PENDING', NOW());
" > /dev/null 2>&1

# Esperar procesamiento del mensaje duplicado
echo -e "${YELLOW}4. Esperando procesamiento del mensaje duplicado (10s)...${NC}"
sleep 10

# Validar que nada cambió
FINAL_COMPLETED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM ticket WHERE status='COMPLETED';" | xargs)
FINAL_EVENTS=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT COUNT(*) FROM ticket_event;" | xargs)
FINAL_SERVED=$(docker exec ticketero-postgres psql -U dev -d ticketero -t -c \
    "SELECT SUM(total_tickets_served) FROM advisor;" | xargs)

echo -e "${YELLOW}5. Validando idempotencia...${NC}"
echo ""
echo "   Estado final:"
echo "   - Tickets completados: $FINAL_COMPLETED"
echo "   - Eventos registrados: $FINAL_EVENTS"
echo "   - Total servidos: $FINAL_SERVED"
echo ""

PASS=true

# Validar que no se duplicó nada
if [ "$FINAL_COMPLETED" -eq "$INITIAL_COMPLETED" ]; then
    echo -e "   - Tickets no duplicados: ${GREEN}PASS${NC}"
else
    echo -e "   - Tickets no duplicados: ${RED}FAIL${NC}"
    PASS=false
fi

if [ "$FINAL_EVENTS" -eq "$INITIAL_EVENTS" ]; then
    echo -e "   - Eventos no duplicados: ${GREEN}PASS${NC}"
else
    echo -e "   - Eventos no duplicados: ${YELLOW}WARN${NC} (+$((FINAL_EVENTS - INITIAL_EVENTS)) eventos)"
fi

if [ "$FINAL_SERVED" -eq "$INITIAL_SERVED" ]; then
    echo -e "   - Contador no incrementado: ${GREEN}PASS${NC}"
else
    echo -e "   - Contador no incrementado: ${RED}FAIL${NC}"
    PASS=false
fi

echo ""
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

if [ "$PASS" = true ]; then
    echo -e "  ${GREEN}✅ IDEMPOTENCY TEST PASSED${NC}"
    exit 0
else
    echo -e "  ${RED}❌ IDEMPOTENCY TEST FAILED${NC}"
    exit 1
fi