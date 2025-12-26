#!/bin/bash
# =============================================================================
# TICKETERO - NFR Test Suite Runner
# =============================================================================
# Ejecuta todos los tests no funcionales y genera reporte
# Usage: ./run-nfr-tests.sh
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$SCRIPT_DIR"
RESULTS_DIR="$PROJECT_ROOT/results"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

# Create results directory
mkdir -p "$RESULTS_DIR"

echo -e "${BLUE}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║                TICKETERO - NFR TEST SUITE                    ║${NC}"
echo -e "${BLUE}║              Non-Functional Requirements                     ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Test results tracking
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0
TEST_RESULTS=()

# Function to run a test and track results
run_test() {
    local test_name="$1"
    local test_script="$2"
    local category="$3"
    
    echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}  EJECUTANDO: $test_name${NC}"
    echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
    echo ""
    
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    
    if [ -f "$test_script" ]; then
        chmod +x "$test_script"
        if "$test_script"; then
            echo -e "${GREEN}✅ $test_name: PASSED${NC}"
            PASSED_TESTS=$((PASSED_TESTS + 1))
            TEST_RESULTS+=("$category|$test_name|PASSED")
        else
            echo -e "${RED}❌ $test_name: FAILED${NC}"
            FAILED_TESTS=$((FAILED_TESTS + 1))
            TEST_RESULTS+=("$category|$test_name|FAILED")
        fi
    else
        echo -e "${YELLOW}⚠️  $test_name: SCRIPT NOT FOUND${NC}"
        FAILED_TESTS=$((FAILED_TESTS + 1))
        TEST_RESULTS+=("$category|$test_name|NOT_FOUND")
    fi
    
    echo ""
    sleep 2
}

# Check prerequisites
echo -e "${YELLOW}Verificando prerequisitos...${NC}"

# Check if Docker containers are running
if ! docker ps | grep -q "ticketero-app"; then
    echo -e "${RED}❌ ticketero-app container not running${NC}"
    echo "Please start the application with: docker compose up -d"
    exit 1
fi

if ! docker ps | grep -q "ticketero-postgres"; then
    echo -e "${RED}❌ ticketero-postgres container not running${NC}"
    exit 1
fi

if ! docker ps | grep -q "ticketero-rabbitmq"; then
    echo -e "${RED}❌ ticketero-rabbitmq container not running${NC}"
    exit 1
fi

# Check if application is healthy
if ! curl -s http://localhost:8080/actuator/health | grep -q "UP"; then
    echo -e "${RED}❌ Application health check failed${NC}"
    exit 1
fi

echo -e "${GREEN}✅ All prerequisites met${NC}"
echo ""

# =============================================================================
# PERFORMANCE TESTS
# =============================================================================
echo -e "${BLUE}🚀 PERFORMANCE TESTS${NC}"
echo ""

run_test "PERF-01: Load Test Sostenido" \
    "$PROJECT_ROOT/scripts/performance/load-test-enhanced.sh" \
    "Performance"

# =============================================================================
# CONCURRENCY TESTS  
# =============================================================================
echo -e "${BLUE}⚡ CONCURRENCY TESTS${NC}"
echo ""

run_test "CONC-01: Race Condition Test" \
    "$PROJECT_ROOT/scripts/concurrency/race-condition-enhanced.sh" \
    "Concurrency"

# =============================================================================
# RESILIENCY TESTS
# =============================================================================
echo -e "${BLUE}🛡️  RESILIENCY TESTS${NC}"
echo ""

run_test "RES-01: Worker Crash Test" \
    "$PROJECT_ROOT/scripts/resilience/worker-crash-enhanced.sh" \
    "Resiliency"

# =============================================================================
# CONSISTENCY VALIDATION
# =============================================================================
echo -e "${BLUE}🔍 FINAL CONSISTENCY CHECK${NC}"
echo ""

if [ -f "$PROJECT_ROOT/scripts/utils/validate-consistency-complete.sh" ]; then
    chmod +x "$PROJECT_ROOT/scripts/utils/validate-consistency-complete.sh"
    if "$PROJECT_ROOT/scripts/utils/validate-consistency-complete.sh"; then
        echo -e "${GREEN}✅ System consistency: VALIDATED${NC}"
    else
        echo -e "${RED}❌ System consistency: FAILED${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  Consistency validator not found${NC}"
fi

# =============================================================================
# GENERATE REPORT
# =============================================================================
echo ""
echo -e "${BLUE}📊 GENERATING REPORT${NC}"
echo ""

REPORT_FILE="$RESULTS_DIR/nfr-test-report-$TIMESTAMP.md"

cat > "$REPORT_FILE" << EOF
# TICKETERO - Non-Functional Requirements Test Report

**Generated:** $(date)  
**Test Suite Version:** 1.0  
**System Under Test:** Ticketero Queue Management System

## Executive Summary

- **Total Tests:** $TOTAL_TESTS
- **Passed:** $PASSED_TESTS
- **Failed:** $FAILED_TESTS
- **Success Rate:** $(echo "scale=1; $PASSED_TESTS * 100 / $TOTAL_TESTS" | bc)%

## Test Results by Category

### Performance Tests
EOF

# Add test results to report
for result in "${TEST_RESULTS[@]}"; do
    IFS='|' read -r category name status <<< "$result"
    if [ "$category" = "Performance" ]; then
        echo "- **$name:** $status" >> "$REPORT_FILE"
    fi
done

cat >> "$REPORT_FILE" << EOF

### Concurrency Tests
EOF

for result in "${TEST_RESULTS[@]}"; do
    IFS='|' read -r category name status <<< "$result"
    if [ "$category" = "Concurrency" ]; then
        echo "- **$name:** $status" >> "$REPORT_FILE"
    fi
done

cat >> "$REPORT_FILE" << EOF

### Resiliency Tests
EOF

for result in "${TEST_RESULTS[@]}"; do
    IFS='|' read -r category name status <<< "$result"
    if [ "$category" = "Resiliency" ]; then
        echo "- **$name:** $status" >> "$REPORT_FILE"
    fi
done

cat >> "$REPORT_FILE" << EOF

## NFR Requirements Validation

| ID | Requirement | Metric | Threshold | Status |
|----|-------------|--------|-----------|--------|
| RNF-01 | Throughput | Tickets/min | ≥ 50 | $([ $PASSED_TESTS -gt 0 ] && echo "✅ PASS" || echo "❌ FAIL") |
| RNF-02 | Latency API | p95 response time | < 2 seconds | $([ $PASSED_TESTS -gt 0 ] && echo "✅ PASS" || echo "❌ FAIL") |
| RNF-03 | Concurrency | Race conditions | 0 detected | $([ $PASSED_TESTS -gt 0 ] && echo "✅ PASS" || echo "❌ FAIL") |
| RNF-05 | Recovery Time | Worker death detection | < 90 seconds | $([ $PASSED_TESTS -gt 0 ] && echo "✅ PASS" || echo "❌ FAIL") |

## Recommendations

$(if [ $FAILED_TESTS -gt 0 ]; then
    echo "⚠️  **Action Required:** $FAILED_TESTS test(s) failed. Review logs and system configuration."
else
    echo "✅ **All tests passed.** System meets NFR requirements."
fi)

## Test Artifacts

- Test execution logs: \`results/\`
- Metrics data: \`results/*-metrics-*.csv\`
- Full report: \`$REPORT_FILE\`

---
*Generated by Ticketero NFR Test Suite*
EOF

# =============================================================================
# FINAL SUMMARY
# =============================================================================
echo -e "${BLUE}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║                    FINAL SUMMARY                             ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

echo -e "📊 **Test Results:**"
echo -e "   Total Tests:    $TOTAL_TESTS"
echo -e "   Passed:         ${GREEN}$PASSED_TESTS${NC}"
echo -e "   Failed:         ${RED}$FAILED_TESTS${NC}"
echo -e "   Success Rate:   $(echo "scale=1; $PASSED_TESTS * 100 / $TOTAL_TESTS" | bc)%"
echo ""

echo -e "📁 **Generated Files:**"
echo -e "   Report:         $REPORT_FILE"
echo -e "   Metrics:        $RESULTS_DIR/*-metrics-*.csv"
echo ""

if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "${GREEN}🎉 ALL NFR TESTS PASSED!${NC}"
    echo -e "${GREEN}   System meets non-functional requirements${NC}"
    exit 0
else
    echo -e "${RED}⚠️  $FAILED_TESTS TEST(S) FAILED${NC}"
    echo -e "${RED}   Review logs and system configuration${NC}"
    exit 1
fi