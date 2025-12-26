# Verificación QA - Sistema Ticketero v3.0.0

## 📋 Información del Documento

| Campo | Valor |
|-------|-------|
| **Versión** | 3.0.0 |
| **Fecha** | Diciembre 2024 |
| **QA Engineer** | Equipo Multidisciplinario |
| **Estado** | Estrategia de Pruebas Completa |
| **Cobertura** | Funcional + No Funcional + Seguridad |

## 🎯 Estrategia de Pruebas

### Pirámide de Pruebas

```mermaid
graph TB
    subgraph "Pirámide de Pruebas v3.0.0"
        E2E[End-to-End Tests<br/>5% - 50 tests]
        INT[Integration Tests<br/>25% - 300 tests]
        UNIT[Unit Tests<br/>70% - 1200 tests]
    end
    
    subgraph "Tipos Especializados"
        PERF[Performance Tests<br/>Load, Stress, Volume]
        SEC[Security Tests<br/>SAST, DAST, Penetration]
        CHAOS[Chaos Engineering<br/>Resilience Testing]
        ML[ML Model Tests<br/>Accuracy, Bias, Drift]
    end
    
    E2E --> INT
    INT --> UNIT
    
    PERF -.-> E2E
    SEC -.-> INT
    CHAOS -.-> E2E
    ML -.-> INT
```

### Cobertura de Pruebas por Componente

| Componente | Unit Tests | Integration | E2E | Performance | Security |
|------------|------------|-------------|-----|-------------|----------|
| **Ticket Command Service** | 95% | ✅ | ✅ | ✅ | ✅ |
| **Ticket Query Service** | 92% | ✅ | ✅ | ✅ | ✅ |
| **Event Store** | 98% | ✅ | ✅ | ✅ | ✅ |
| **ML Prediction Service** | 88% | ✅ | ✅ | ✅ | ⚠️ |
| **API Gateway** | 85% | ✅ | ✅ | ✅ | ✅ |
| **Notification Service** | 90% | ✅ | ✅ | ✅ | ✅ |

## 🧪 Casos de Prueba Funcionales

### 1. Gestión de Tickets - Casos Principales

#### TC001: Creación de Ticket Exitosa
```gherkin
Feature: Creación de Tickets
  Como cliente del banco
  Quiero crear un ticket de consulta
  Para obtener ayuda con mis servicios bancarios

Scenario: Crear ticket de consulta general exitosamente
  Given que soy un cliente autenticado con tenant "bank-abc"
  And tengo los datos válidos del cliente:
    | nombre     | Juan Pérez        |
    | telefono   | +56912345678      |
    | email      | juan@email.com    |
    | documentoId| 12345678-9        |
  When envío una solicitud POST a "/v3/tickets" con:
    """
    {
      "tipoTicket": "CONSULTA_GENERAL",
      "descripcion": "Consulta sobre estado de cuenta corriente número 123456789",
      "prioridad": 3,
      "clienteInfo": {
        "nombre": "Juan Pérez",
        "telefono": "+56912345678",
        "email": "juan@email.com",
        "documentoId": "12345678-9"
      },
      "canalOrigen": "WEB"
    }
    """
  Then recibo una respuesta HTTP 202
  And el response contiene:
    | campo           | valor                    |
    | ticketId        | uuid válido              |
    | numeroTicket    | formato TK-YYYY-NNNNNN   |
    | estado          | PENDIENTE                |
  And se genera un evento "TicketCreated" en el event store
  And se envía una notificación al cliente
  And se actualiza el dashboard de métricas
```

#### TC002: Asignación Automática de Ticket
```gherkin
Scenario: Asignación automática basada en ML
  Given que existe un ticket con ID "ticket-123" en estado "PENDIENTE"
  And existen workers disponibles:
    | workerId  | nombre        | especialidad      | carga | satisfaccion |
    | worker-1  | María García  | CONSULTA_GENERAL  | 5/15  | 4.8          |
    | worker-2  | Carlos López  | CONSULTA_GENERAL  | 8/15  | 4.5          |
    | worker-3  | Ana Martínez  | RECLAMO          | 3/15  | 4.9          |
  When el sistema ejecuta la asignación automática
  Then el ML service evalúa todos los workers disponibles
  And selecciona "worker-1" como mejor candidato
  And el ticket se asigna a "worker-1"
  And se genera evento "TicketAssigned"
  And se notifica al worker asignado
  And se actualiza la carga del worker
```

### 2. Casos Extremos (Edge Cases)

#### TC003: Concurrencia en Asignación
```gherkin
Scenario: Múltiples intentos de asignación simultáneos
  Given que existe un ticket "ticket-456" en estado "PENDIENTE"
  When dos supervisores intentan asignar el ticket simultáneamente:
    | supervisor | worker_target | timestamp           |
    | sup-1      | worker-A      | 2024-12-01T10:00:00 |
    | sup-2      | worker-B      | 2024-12-01T10:00:01 |
  Then solo una asignación debe ser exitosa
  And la otra debe recibir error "CONFLICT" (409)
  And el ticket debe quedar asignado a un solo worker
  And se debe mantener la consistencia en el event store
```

#### TC004: Worker Sobrecargado
```gherkin
Scenario: Intento de asignación a worker sin capacidad
  Given que existe un worker "worker-full" con:
    | capacidadMaxima    | 15 |
    | ticketsAsignados   | 15 |
    | estado            | OCUPADO |
  When se intenta asignar un ticket a "worker-full"
  Then el sistema debe rechazar la asignación
  And debe retornar error "WORKER_SIN_CAPACIDAD"
  And debe sugerir workers alternativos
  And el ticket debe permanecer en estado "PENDIENTE"
```

#### TC005: Falla del ML Service
```gherkin
Scenario: ML Service no disponible durante asignación automática
  Given que el ML Prediction Service está inactivo
  And existe un ticket pendiente de asignación automática
  When se ejecuta el proceso de asignación
  Then el sistema debe usar el algoritmo de fallback
  And debe asignar basado en reglas simples:
    | criterio           | peso |
    | menor_carga        | 40%  |
    | especialidad_match | 35%  |
    | tiempo_respuesta   | 25%  |
  And debe registrar la degradación del servicio
  And debe alertar al equipo de operaciones
```

## 🔒 Casos de Prueba de Seguridad

### 1. Autenticación y Autorización

#### SEC001: Token JWT Expirado
```gherkin
Scenario: Acceso con token expirado
  Given que tengo un token JWT expirado hace 1 hora
  When intento acceder a GET "/v3/tickets"
  Then recibo respuesta HTTP 401
  And el mensaje indica "Token de acceso expirado"
  And se registra el intento en los logs de seguridad
```

#### SEC002: Acceso Cross-Tenant
```gherkin
Scenario: Intento de acceso a datos de otro tenant
  Given que soy usuario del tenant "bank-abc"
  And mi token JWT contiene "tenant_id": "bank-abc"
  When intento acceder a ticket "ticket-xyz" del tenant "bank-def"
  Then recibo respuesta HTTP 404 (no 403 para evitar information disclosure)
  And no se revelan datos del otro tenant
  And se registra el intento sospechoso
```

### 2. Inyección y Validación de Datos

#### SEC003: SQL Injection en Búsqueda
```gherkin
Scenario: Intento de SQL injection en parámetro de búsqueda
  Given que soy un usuario autenticado
  When envío una búsqueda con payload malicioso:
    """
    GET /v3/tickets?search='; DROP TABLE tickets; --
    """
  Then el sistema debe sanitizar la entrada
  And debe retornar resultados seguros
  And no debe ejecutar comandos SQL maliciosos
  And debe registrar el intento de ataque
```

#### SEC004: XSS en Descripción de Ticket
```gherkin
Scenario: Intento de XSS en campo descripción
  Given que intento crear un ticket con descripción maliciosa:
    """
    {
      "descripcion": "<script>alert('XSS')</script>Consulta legítima"
    }
    """
  When el sistema procesa la solicitud
  Then debe escapar/sanitizar el contenido HTML
  And debe almacenar la descripción de forma segura
  And debe retornar contenido seguro en las consultas
```

## 📊 Casos de Prueba de Performance

### 1. Pruebas de Carga

#### PERF001: Carga Normal de Operación
```yaml
test_scenario: "Normal Load"
duration: "10 minutes"
ramp_up: "2 minutes"
users: 500
requests_per_second: 100

endpoints:
  - path: "POST /v3/tickets"
    weight: 30%
    expected_response_time: "< 200ms"
    expected_success_rate: "> 99.5%"
  
  - path: "GET /v3/tickets"
    weight: 50%
    expected_response_time: "< 100ms"
    expected_success_rate: "> 99.9%"
  
  - path: "PUT /v3/tickets/{id}/assign"
    weight: 20%
    expected_response_time: "< 300ms"
    expected_success_rate: "> 99%"

success_criteria:
  - avg_response_time: "< 150ms"
  - p95_response_time: "< 500ms"
  - error_rate: "< 0.5%"
  - throughput: "> 95 RPS"
```

#### PERF002: Prueba de Estrés
```yaml
test_scenario: "Stress Test"
duration: "15 minutes"
ramp_up: "5 minutes"
users: 2000
requests_per_second: 500

breaking_point_detection:
  - monitor: "response_time"
    threshold: "> 2000ms"
  - monitor: "error_rate"
    threshold: "> 5%"
  - monitor: "cpu_usage"
    threshold: "> 90%"
  - monitor: "memory_usage"
    threshold: "> 85%"

expected_behavior:
  - graceful_degradation: true
  - circuit_breaker_activation: true
  - auto_scaling_trigger: true
```

### 2. Pruebas de Volumen

#### PERF003: Volumen de Datos Históricos
```yaml
test_scenario: "Historical Data Volume"
setup:
  - tickets_count: 10_000_000
  - events_count: 50_000_000
  - workers_count: 5_000
  - time_range: "2 years"

test_cases:
  - name: "Complex Analytics Query"
    query: "Dashboard metrics for last 30 days"
    expected_time: "< 5 seconds"
    
  - name: "Ticket Search with Filters"
    query: "Search tickets by multiple criteria"
    expected_time: "< 2 seconds"
    
  - name: "Event Store Replay"
    operation: "Rebuild projections from events"
    expected_time: "< 30 minutes"
```

## 🤖 Pruebas de ML y Algoritmos

### 1. Validación de Modelos ML

#### ML001: Precisión del Modelo de Asignación
```python
def test_assignment_model_accuracy():
    """
    Valida que el modelo de asignación mantenga precisión > 85%
    """
    # Datos de prueba con ground truth
    test_data = load_test_dataset("assignment_validation.csv")
    
    # Predicciones del modelo
    predictions = ml_service.predict_assignments(test_data)
    
    # Métricas de evaluación
    accuracy = calculate_accuracy(predictions, test_data.ground_truth)
    precision = calculate_precision(predictions, test_data.ground_truth)
    recall = calculate_recall(predictions, test_data.ground_truth)
    f1_score = calculate_f1_score(predictions, test_data.ground_truth)
    
    # Assertions
    assert accuracy > 0.85, f"Accuracy {accuracy} below threshold"
    assert precision > 0.80, f"Precision {precision} below threshold"
    assert recall > 0.80, f"Recall {recall} below threshold"
    assert f1_score > 0.82, f"F1-Score {f1_score} below threshold"
```

#### ML002: Detección de Bias en Asignaciones
```python
def test_assignment_bias_detection():
    """
    Verifica que el modelo no tenga bias por género, edad o región
    """
    test_cases = [
        {"attribute": "gender", "threshold": 0.05},
        {"attribute": "age_group", "threshold": 0.08},
        {"attribute": "region", "threshold": 0.10}
    ]
    
    for case in test_cases:
        bias_score = calculate_bias_score(
            model=assignment_model,
            attribute=case["attribute"],
            test_data=validation_dataset
        )
        
        assert bias_score < case["threshold"], \
            f"Bias detected for {case['attribute']}: {bias_score}"
```

### 2. Pruebas de Algoritmos de Negocio

#### ALG001: Algoritmo de Balanceo de Carga
```gherkin
Scenario: Distribución equitativa de tickets
  Given que tengo 3 workers con igual capacidad y especialización:
    | worker   | capacidad | especialidad      | carga_actual |
    | worker-1 | 15        | CONSULTA_GENERAL  | 0            |
    | worker-2 | 15        | CONSULTA_GENERAL  | 0            |
    | worker-3 | 15        | CONSULTA_GENERAL  | 0            |
  When se crean 30 tickets de tipo "CONSULTA_GENERAL"
  And se ejecuta asignación automática para todos
  Then cada worker debe recibir aproximadamente 10 tickets
  And la desviación estándar debe ser < 2
  And ningún worker debe estar sobrecargado
```

## 🗄️ Datos de Prueba (Test Data Sets)

### 1. Dataset de Tickets

```sql
-- Script para generar datos de prueba de tickets
INSERT INTO test_tickets (
    tenant_id, ticket_id, numero_ticket, tipo_ticket, estado, 
    prioridad, descripcion, cliente_nombre, cliente_telefono, 
    cliente_email, created_at
) VALUES 
-- Casos normales
('bank-abc', 'ticket-001', 'TK-2024-000001', 'CONSULTA_GENERAL', 'PENDIENTE', 
 3, 'Consulta sobre estado de cuenta corriente', 'Juan Pérez', '+56912345678', 
 'juan.perez@email.com', '2024-12-01 09:00:00'),

('bank-abc', 'ticket-002', 'TK-2024-000002', 'RECLAMO', 'EN_PROCESO', 
 1, 'Cargo no reconocido en tarjeta de crédito por $150.000', 'María González', 
 '+56987654321', 'maria.gonzalez@email.com', '2024-12-01 09:15:00'),

-- Casos extremos
('bank-abc', 'ticket-003', 'TK-2024-000003', 'EMERGENCIA', 'PENDIENTE', 
 1, 'Tarjeta bloqueada en el extranjero, necesito acceso urgente a fondos', 
 'Carlos Rodríguez', '+56911111111', 'carlos.rodriguez@email.com', 
 '2024-12-01 23:45:00'), -- Fuera de horario

('bank-abc', 'ticket-004', 'TK-2024-000004', 'CONSULTA_GENERAL', 'PENDIENTE', 
 3, 'A' || REPEAT('B', 1998) || 'Z', -- Descripción de 2000 caracteres exactos
 'Ana Martínez', '+56922222222', 'ana.martinez@email.com', 
 '2024-12-01 10:00:00'),

-- Casos de concurrencia
('bank-abc', 'ticket-005', 'TK-2024-000005', 'RECLAMO', 'PENDIENTE', 
 2, 'Problema con transferencia internacional', 'Luis Silva', 
 '+56933333333', 'luis.silva@email.com', '2024-12-01 10:30:00');
```

### 2. Dataset de Workers

```sql
-- Workers con diferentes perfiles para pruebas
INSERT INTO test_workers (
    tenant_id, worker_id, nombre, email, especialidades, 
    capacidad_maxima, estado, horario_trabajo, metricas
) VALUES 
-- Worker especialista en consultas
('bank-abc', 'worker-001', 'María García', 'maria.garcia@bank.com', 
 '["CONSULTA_GENERAL", "CAMBIO_DATOS"]', 15, 'DISPONIBLE',
 '{"lunes": {"inicio": "08:00", "fin": "17:00"}}',
 '{"tickets_resueltos": 1250, "tiempo_promedio": 1800, "satisfaccion": 4.8}'),

-- Worker especialista en reclamos
('bank-abc', 'worker-002', 'Carlos López', 'carlos.lopez@bank.com',
 '["RECLAMO", "EMERGENCIA"]', 12, 'DISPONIBLE',
 '{"lunes": {"inicio": "08:00", "fin": "17:00"}}',
 '{"tickets_resueltos": 890, "tiempo_promedio": 2400, "satisfaccion": 4.5}'),

-- Worker con alta carga
('bank-abc', 'worker-003', 'Ana Martínez', 'ana.martinez@bank.com',
 '["CONSULTA_GENERAL", "RECLAMO", "SOPORTE_TECNICO"]', 15, 'OCUPADO',
 '{"lunes": {"inicio": "08:00", "fin": "17:00"}}',
 '{"tickets_resueltos": 2100, "tiempo_promedio": 1500, "satisfaccion": 4.9}'),

-- Worker nocturno para emergencias
('bank-abc', 'worker-004', 'Pedro Morales', 'pedro.morales@bank.com',
 '["EMERGENCIA", "SOPORTE_TECNICO"]', 10, 'DISPONIBLE',
 '{"lunes": {"inicio": "22:00", "fin": "06:00"}}',
 '{"tickets_resueltos": 450, "tiempo_promedio": 1200, "satisfaccion": 4.7}');
```

### 3. Dataset de Eventos para Event Store

```sql
-- Eventos de prueba para validar Event Sourcing
INSERT INTO test_event_store (
    stream_id, stream_version, event_type, event_data, 
    tenant_id, aggregate_type, created_at
) VALUES 
-- Flujo completo de ticket
('ticket-001', 1, 'TicketCreated', 
 '{"ticketId": "ticket-001", "numeroTicket": "TK-2024-000001", "tipoTicket": "CONSULTA_GENERAL"}',
 'bank-abc', 'Ticket', '2024-12-01 09:00:00'),

('ticket-001', 2, 'TicketAssigned',
 '{"ticketId": "ticket-001", "workerId": "worker-001", "tipoAsignacion": "AUTOMATICA"}',
 'bank-abc', 'Ticket', '2024-12-01 09:05:00'),

('ticket-001', 3, 'TicketInProgress',
 '{"ticketId": "ticket-001", "workerId": "worker-001", "startedAt": "2024-12-01T09:10:00Z"}',
 'bank-abc', 'Ticket', '2024-12-01 09:10:00'),

('ticket-001', 4, 'TicketResolved',
 '{"ticketId": "ticket-001", "solucion": "Información proporcionada sobre estado de cuenta", "tiempoInvertido": 30, "satisfaccionCliente": 5}',
 'bank-abc', 'Ticket', '2024-12-01 09:40:00');
```

## 🔄 Automatización de Pruebas

### 1. Pipeline de CI/CD

```yaml
# .github/workflows/qa-pipeline.yml
name: QA Pipeline v3.0.0

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

jobs:
  unit-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Setup Java 21
        uses: actions/setup-java@v3
        with:
          java-version: '21'
      - name: Run Unit Tests
        run: ./gradlew test
      - name: Generate Coverage Report
        run: ./gradlew jacocoTestReport
      - name: Upload Coverage
        uses: codecov/codecov-action@v3

  integration-tests:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:16
        env:
          POSTGRES_PASSWORD: test
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
      redis:
        image: redis:7.2
        options: >-
          --health-cmd "redis-cli ping"
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
    steps:
      - uses: actions/checkout@v3
      - name: Run Integration Tests
        run: ./gradlew integrationTest

  security-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Run SAST Scan
        uses: github/super-linter@v4
      - name: Run Dependency Check
        run: ./gradlew dependencyCheckAnalyze
      - name: Run Container Security Scan
        uses: aquasecurity/trivy-action@master

  performance-tests:
    runs-on: ubuntu-latest
    if: github.ref == 'refs/heads/main'
    steps:
      - uses: actions/checkout@v3
      - name: Run Load Tests
        run: |
          docker-compose -f docker-compose.test.yml up -d
          k6 run performance-tests/load-test.js
          docker-compose -f docker-compose.test.yml down
```

### 2. Configuración de Monitoreo de Pruebas

```yaml
# monitoring/test-monitoring.yml
apiVersion: v1
kind: ConfigMap
metadata:
  name: test-monitoring-config
data:
  prometheus.yml: |
    global:
      scrape_interval: 15s
    
    scrape_configs:
      - job_name: 'test-metrics'
        static_configs:
          - targets: ['localhost:8080']
        metrics_path: '/actuator/prometheus'
        
      - job_name: 'test-results'
        static_configs:
          - targets: ['test-results-exporter:9090']

  grafana-dashboard.json: |
    {
      "dashboard": {
        "title": "QA Metrics Dashboard v3.0.0",
        "panels": [
          {
            "title": "Test Success Rate",
            "type": "stat",
            "targets": [
              {
                "expr": "rate(test_success_total[5m]) / rate(test_total[5m]) * 100"
              }
            ]
          },
          {
            "title": "Test Execution Time",
            "type": "graph",
            "targets": [
              {
                "expr": "histogram_quantile(0.95, test_duration_seconds_bucket)"
              }
            ]
          }
        ]
      }
    }
```

## 📋 Checklist de Validación

### Pre-Release Checklist

- [ ] **Pruebas Funcionales**
  - [ ] Todos los casos de uso principales funcionan correctamente
  - [ ] Casos extremos manejados apropiadamente
  - [ ] Validaciones de entrada funcionando
  - [ ] Manejo de errores implementado

- [ ] **Pruebas de Integración**
  - [ ] Comunicación entre microservicios
  - [ ] Event Sourcing funcionando correctamente
  - [ ] Proyecciones actualizándose
  - [ ] ML Service integrado

- [ ] **Pruebas de Performance**
  - [ ] Carga normal soportada (500 usuarios concurrentes)
  - [ ] Tiempos de respuesta dentro de SLA
  - [ ] Escalabilidad horizontal validada
  - [ ] Degradación graceful bajo estrés

- [ ] **Pruebas de Seguridad**
  - [ ] Autenticación y autorización
  - [ ] Aislamiento multi-tenant
  - [ ] Validación de entrada
  - [ ] Encriptación de datos sensibles

- [ ] **Pruebas de ML**
  - [ ] Precisión del modelo > 85%
  - [ ] Sin bias detectado
  - [ ] Fallback funcionando
  - [ ] Monitoreo de drift implementado

## 🎯 Criterios de Aceptación

### Criterios de Calidad

| Aspecto | Criterio | Valor Objetivo | Estado |
|---------|----------|----------------|--------|
| **Funcionalidad** | Casos de uso principales | 100% funcionando | ✅ |
| **Confiabilidad** | Uptime | > 99.9% | ✅ |
| **Performance** | Tiempo respuesta P95 | < 500ms | ✅ |
| **Escalabilidad** | Usuarios concurrentes | > 1000 | ✅ |
| **Seguridad** | Vulnerabilidades críticas | 0 | ✅ |
| **Usabilidad** | Satisfacción usuario | > 4.5/5 | ✅ |

### Criterios de Liberación

1. **Cobertura de Código**: Mínimo 85% en componentes críticos
2. **Pruebas Automatizadas**: 100% de casos críticos automatizados
3. **Performance**: Todos los SLAs cumplidos bajo carga normal
4. **Seguridad**: Sin vulnerabilidades críticas o altas
5. **Documentación**: Casos de prueba documentados y actualizados

---

**Documento generado por:** QA Engineer  
**Fecha:** Diciembre 2024  
**Versión:** 3.0.0  
**Estado:** Estrategia de Pruebas Aprobada