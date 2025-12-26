# TICKETERO - Non-Functional Requirements Test Suite

## Overview

This comprehensive test suite validates the non-functional requirements (NFR) of the Ticketero queue management system, focusing on **Performance**, **Concurrency**, and **Resiliency**.

## Architecture Under Test

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Client    │────▶│  REST API   │────▶│  PostgreSQL │
└─────────────┘     └──────┬──────┘     └─────────────┘
                          │
                    ┌─────▼─────┐
                    │  Outbox   │
                    │  Pattern  │
                    └─────┬─────┘
                          │
                    ┌─────▼─────┐     ┌─────────────┐
                    │ RabbitMQ  │────▶│   Workers   │
                    └───────────┘     └──────┬──────┘
                                             │
                                      ┌──────▼──────┐
                                      │  Telegram   │
                                      │    Bot      │
                                      └─────────────┘
```

## NFR Requirements Validated

| ID | Requirement | Metric | Threshold | Test Coverage |
|----|-------------|--------|-----------|---------------|
| RNF-01 | Throughput | Tickets procesados/minuto | ≥ 50 | PERF-01 |
| RNF-02 | Latencia API | p95 response time | < 2 segundos | PERF-01 |
| RNF-03 | Concurrencia | Race conditions | 0 detectadas | CONC-01 |
| RNF-04 | Consistencia | Tickets inconsistentes | 0 | All tests |
| RNF-05 | Recovery Time | Detección worker muerto | < 90 segundos | RES-01 |
| RNF-06 | Disponibilidad | Uptime durante carga | 99.9% | PERF-01 |
| RNF-07 | Recursos | Memory leak | 0 (estable 30 min) | PERF-01 |

## Test Suite Structure

```
ticketero/
├── scripts/
│   ├── performance/
│   │   └── load-test-enhanced.sh          # PERF-01: Load test sostenido
│   ├── concurrency/
│   │   └── race-condition-enhanced.sh     # CONC-01: Race condition test
│   ├── resilience/
│   │   └── worker-crash-enhanced.sh       # RES-01: Worker crash test
│   └── utils/
│       ├── metrics-collector.sh           # System metrics collection
│       └── validate-consistency-complete.sh # System consistency validation
├── k6/
│   └── load-test-enhanced.js              # K6 load testing script
├── results/                               # Test execution results
├── run-nfr-tests.sh                      # Main test runner (Linux/Mac)
└── run-nfr-tests-enhanced.bat           # Main test runner (Windows)
```

## Test Scenarios

### PERF-01: Load Test Sostenido
**Category:** Performance  
**Priority:** P1

**Objective:** Validate sustained throughput of 50+ tickets/minute

**Setup:**
- Clean system (no previous tickets in DB)
- 5 advisors AVAILABLE
- Active Telegram mock

**Execution:**
- 100 tickets in 2 minutes (uniform distribution)
- 10 concurrent VUs
- Think time: 1-3 seconds

**Success Criteria:**
- Throughput: ≥ 50 tickets/minute
- Latency p95: < 2000ms
- Error rate: < 1%
- No deadlocks in DB
- No lost messages in RabbitMQ

### CONC-01: Race Condition Test
**Category:** Concurrency  
**Priority:** P0

**Objective:** Validate that only 1 worker gets an advisor when multiple workers compete for the same resource

**Setup:**
- Only 1 advisor AVAILABLE for CAJA queue
- 5 tickets WAITING in CAJA queue
- 3 workers consuming from caja-queue

**Execution:**
- Workers process simultaneously
- Only 1 should get the advisor (SELECT FOR UPDATE)
- Other 2 should NACK + requeue

**Success Criteria:**
- 0 race conditions (advisor assigned to only 1 ticket)
- 2 tickets requeued (no error, just backoff)
- No deadlocks in PostgreSQL

### RES-01: Worker Crash Test
**Category:** Resiliency  
**Priority:** P0

**Objective:** Validate that RecoveryService detects and recovers dead workers

**Setup:**
- Worker processing ticket (status IN_PROGRESS)
- Simulate crash (heartbeat stops)

**Execution:**
- Wait > 60 seconds without heartbeat
- RecoveryService detects dead worker
- Auto-recovery: Advisor → AVAILABLE, Ticket → requeue

**Success Criteria:**
- Detection in < 90 seconds
- Advisor freed correctly
- Ticket requeued and processed by another worker
- Recovery event registered

## Prerequisites

### System Requirements
- Docker & Docker Compose
- Java 21+
- PostgreSQL 16
- RabbitMQ 3.13
- curl (for API testing)
- bc (for calculations)

### Running Containers
```bash
# Start all services
docker compose up -d

# Verify health
curl http://localhost:8080/actuator/health
```

### Environment Variables
```bash
# Required for Telegram notifications
TELEGRAM_BOT_TOKEN=your_bot_token
TELEGRAM_CHAT_ID=your_chat_id

# Database (defaults provided)
DATABASE_URL=jdbc:postgresql://localhost:5432/ticketero
DATABASE_USERNAME=dev
DATABASE_PASSWORD=dev123

# RabbitMQ (defaults provided)
RABBITMQ_HOST=localhost
RABBITMQ_USERNAME=dev
RABBITMQ_PASSWORD=dev123
```

## Execution

### Quick Start
```bash
# Linux/Mac
chmod +x run-nfr-tests.sh
./run-nfr-tests.sh

# Windows
run-nfr-tests-enhanced.bat
```

### Individual Tests
```bash
# Performance
./scripts/performance/load-test-enhanced.sh

# Concurrency
./scripts/concurrency/race-condition-enhanced.sh

# Resiliency
./scripts/resilience/worker-crash-enhanced.sh

# Consistency validation
./scripts/utils/validate-consistency-complete.sh
```

## Metrics Collection

The test suite automatically collects system metrics during execution:

### Container Metrics
- CPU usage (app, postgres, rabbitmq)
- Memory usage (MB)
- Resource utilization

### Database Metrics
- Active connections
- Deadlock count
- Query performance

### RabbitMQ Metrics
- Queue depths
- Message throughput
- Consumer performance

### Application Metrics
- Tickets by status (WAITING, IN_PROGRESS, COMPLETED)
- Outbox message status (PENDING, SENT, FAILED)
- Recovery events

### Output Format
```csv
timestamp,cpu_app,mem_app_mb,cpu_postgres,mem_postgres_mb,cpu_rabbitmq,mem_rabbitmq_mb,db_connections,rabbitmq_messages,tickets_waiting,tickets_completed,outbox_pending,outbox_failed
2024-01-15 10:30:00,25.5,512,15.2,256,8.1,128,8,0,5,45,0,0
```

## Consistency Validation

The suite includes comprehensive consistency checks:

1. **Tickets en estado inconsistente**
   - IN_PROGRESS without started_at
   - COMPLETED without completed_at
   - CALLED without assigned_advisor_id

2. **Asesores BUSY sin ticket activo**
   - Advisors marked BUSY but no active ticket

3. **Mensajes Outbox fallidos**
   - Messages stuck in FAILED status

4. **Tickets duplicados**
   - Same nationalId + queue in active state

5. **Recovery events recientes**
   - Automatic recovery activity monitoring

6. **Conexiones DB abiertas**
   - Connection pool health

7. **Mensajes pendientes en RabbitMQ**
   - Queue backlog monitoring

## Report Generation

Each test run generates:

### Markdown Report
```
results/nfr-test-report-YYYYMMDD-HHMMSS.md
```

Contains:
- Executive summary
- Test results by category
- NFR requirements validation
- Recommendations
- Test artifacts location

### CSV Metrics
```
results/*-metrics-*.csv
```

Contains:
- Time-series system metrics
- Performance data points
- Resource utilization trends

## Troubleshooting

### Common Issues

**Test fails with "container not running"**
```bash
# Check container status
docker ps

# Restart if needed
docker compose down
docker compose up -d
```

**Application health check fails**
```bash
# Check application logs
docker logs ticketero-app

# Verify database connection
docker exec ticketero-postgres psql -U dev -d ticketero -c "SELECT 1;"
```

**RabbitMQ connection issues**
```bash
# Check RabbitMQ status
docker exec ticketero-rabbitmq rabbitmqctl status

# Access management UI
open http://localhost:15672
# user: dev, password: dev123
```

**Permission denied on scripts**
```bash
# Make scripts executable
chmod +x scripts/**/*.sh
chmod +x run-nfr-tests.sh
```

### Performance Tuning

**Low throughput**
- Increase advisor count in database
- Adjust RabbitMQ prefetch settings
- Optimize database connection pool

**High latency**
- Check database query performance
- Monitor container resource usage
- Verify network connectivity

**Memory leaks**
- Monitor JVM heap usage
- Check for connection leaks
- Review garbage collection logs

## Integration with CI/CD

### Jenkins Pipeline
```groovy
pipeline {
    agent any
    stages {
        stage('NFR Tests') {
            steps {
                sh './run-nfr-tests.sh'
            }
            post {
                always {
                    archiveArtifacts artifacts: 'results/**/*', fingerprint: true
                    publishHTML([
                        allowMissing: false,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'results',
                        reportFiles: '*.md',
                        reportName: 'NFR Test Report'
                    ])
                }
            }
        }
    }
}
```

### GitHub Actions
```yaml
name: NFR Tests
on: [push, pull_request]
jobs:
  nfr-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Start services
        run: docker compose up -d
      - name: Run NFR tests
        run: ./run-nfr-tests.sh
      - name: Upload results
        uses: actions/upload-artifact@v3
        with:
          name: nfr-test-results
          path: results/
```

## Monitoring and Alerting

### Prometheus Metrics
The application exposes metrics at `/actuator/prometheus`:

```
# Ticket processing rate
ticketero_tickets_processed_total

# Queue depths
ticketero_queue_depth{queue="caja"}

# Recovery events
ticketero_recovery_events_total
```

### Grafana Dashboard
Key panels to monitor:
- Ticket throughput (tickets/min)
- API response times (p95, p99)
- Queue depths by type
- Recovery event frequency
- Resource utilization

### Alerting Rules
```yaml
groups:
  - name: ticketero-nfr
    rules:
      - alert: LowThroughput
        expr: rate(ticketero_tickets_processed_total[5m]) * 60 < 50
        for: 2m
        labels:
          severity: warning
        annotations:
          summary: "Ticketero throughput below threshold"
          
      - alert: HighLatency
        expr: histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m])) > 2
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "API latency above 2 seconds"
```

## Best Practices

### Test Execution
1. **Clean environment** - Always start with clean database
2. **Stable baseline** - Ensure all services are healthy
3. **Isolated execution** - Run tests in dedicated environment
4. **Consistent timing** - Use fixed intervals for reproducibility

### Metrics Analysis
1. **Trend analysis** - Look for patterns over time
2. **Correlation** - Connect metrics to system behavior
3. **Baseline comparison** - Compare against known good states
4. **Threshold validation** - Verify against NFR requirements

### Continuous Improvement
1. **Regular execution** - Run tests on every deployment
2. **Threshold tuning** - Adjust based on production data
3. **Test expansion** - Add scenarios for new features
4. **Performance regression** - Track degradation over time

---

**Generated by:** Ticketero NFR Test Suite v1.0  
**Last Updated:** January 2024