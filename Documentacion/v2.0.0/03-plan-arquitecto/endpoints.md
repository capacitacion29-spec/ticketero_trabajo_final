# Especificaciones de Endpoints API - Sistema Ticketero v2.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 2.0.0  
**Fecha:** Diciembre 2024  
**Arquitecto:** Equipo Multidisciplinario - Rol Arquitecto  

---

## 1. Información General de la API v2.0.0

### 1.1 Especificación OpenAPI 3.0.3

```yaml
openapi: 3.0.3
info:
  title: Sistema Ticketero Digital API v2.0.0
  description: |
    API REST avanzada para gestión de tickets bancarios con:
    - Patrón Transactional Outbox para consistencia
    - Workers distribuidos con auto-recovery
    - Métricas Prometheus integradas
    - Circuit breakers para resiliencia
    - Gestión avanzada de workers
  version: 2.0.0
  contact:
    name: Equipo de Desarrollo
    email: dev-team@banco.cl
  license:
    name: Propietario
    url: https://banco.cl/license

servers:
  - url: https://api-ticketero.banco.cl/v2
    description: Producción v2.0.0
  - url: https://api-ticketero-staging.banco.cl/v2
    description: Staging v2.0.0
  - url: http://localhost:8080/api
    description: Desarrollo Local

security:
  - ApiKeyAuth: []
  - BearerAuth: []

tags:
  - name: Tickets
    description: Gestión de tickets (mejorado con outbox)
  - name: Admin
    description: Panel administrativo (mejorado)
  - name: Workers
    description: Gestión de workers (NUEVO)
  - name: Metrics
    description: Métricas y observabilidad (NUEVO)
  - name: Health
    description: Health checks avanzados (mejorado)
```

### 1.2 Configuración Base v2.0.0

| Parámetro | Valor |
|-----------|-------|
| **Base URL** | `https://api-ticketero.banco.cl/v2` |
| **Protocolo** | HTTPS (TLS 1.3) |
| **Formato** | JSON (application/json) |
| **Charset** | UTF-8 |
| **Rate Limiting** | 200 req/min por IP (mejorado) |
| **Timeout** | 10 segundos (optimizado) |
| **Circuit Breaker** | Habilitado para servicios externos |

---

## 2. Endpoints Públicos Mejorados (v2.0.0)

### 2.1 POST /api/tickets - Crear Ticket con Outbox

**Mejoras v2.0.0:**
- Patrón Transactional Outbox implementado
- Response time < 500ms (4x más rápido)
- Validaciones mejoradas
- Métricas automáticas

```yaml
/tickets:
  post:
    tags:
      - Tickets
    summary: Crear nuevo ticket (v2.0.0 - Outbox Pattern)
    description: |
      Crea un ticket digital con garantía de consistencia transaccional.
      Utiliza patrón Outbox para asegurar que los eventos de notificación
      se crean atomicamente con el ticket.
    operationId: crearTicketV2
    requestBody:
      required: true
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/TicketCreateRequestV2'
          examples:
            ticket_caja_v2:
              summary: Ticket para Caja v2.0.0
              value:
                nationalId: "12345678-9"
                telefono: "+56912345678"
                branchOffice: "Sucursal Centro"
                queueType: "CAJA"
                priority: "NORMAL"
                metadata:
                  customerType: "PREMIUM"
                  serviceRequested: "DEPOSITO"
    responses:
      '201':
        description: Ticket creado exitosamente con eventos outbox
        headers:
          X-Request-ID:
            description: ID único de la request para tracking
            schema:
              type: string
              format: uuid
          X-Response-Time:
            description: Tiempo de procesamiento en ms
            schema:
              type: integer
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/TicketResponseV2'
            examples:
              success_v2:
                value:
                  identificador: "a1b2c3d4-e5f6-7g8h-9i0j-k1l2m3n4o5p6"
                  numero: "C01"
                  positionInQueue: 5
                  estimatedWaitMinutes: 12
                  queueType: "CAJA"
                  priority: "NORMAL"
                  status: "EN_ESPERA"
                  createdAt: "2024-12-15T10:30:00Z"
                  nationalIdMasked: "****5678-9"
                  outboxEventsCreated: 3
                  estimatedNotificationTimes:
                    - type: "CONFIRMATION"
                      scheduledAt: "2024-12-15T10:30:05Z"
                    - type: "PRE_CALL"
                      scheduledAt: "2024-12-15T10:40:00Z"
                    - type: "CALL"
                      scheduledAt: "2024-12-15T10:42:00Z"
      '400':
        description: Validación fallida (mejorada)
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ValidationErrorResponseV2'
            examples:
              validation_error_v2:
                value:
                  error: "VALIDATION_FAILED"
                  message: "Datos de entrada inválidos"
                  requestId: "req-123456"
                  timestamp: "2024-12-15T10:30:00Z"
                  fields:
                    nationalId: "El RUT/ID es obligatorio y debe ser válido"
                    telefono: "Formato requerido: +56XXXXXXXXX"
                    queueType: "Debe ser uno de: CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA"
                  suggestions:
                    - "Verificar formato del RUT chileno"
                    - "Incluir código de país en teléfono"
      '409':
        description: Conflicto - Cliente ya tiene ticket activo
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ConflictErrorResponseV2'
            examples:
              ticket_activo_v2:
                value:
                  error: "ACTIVE_TICKET_EXISTS"
                  message: "Ya tienes un ticket activo: P05"
                  requestId: "req-123456"
                  timestamp: "2024-12-15T10:30:00Z"
                  activeTicket:
                    numero: "P05"
                    positionInQueue: 3
                    estimatedWaitMinutes: 45
                    queueType: "PERSONAL_BANKER"
                    createdAt: "2024-12-15T10:15:00Z"
                  actions:
                    - type: "CANCEL_EXISTING"
                      url: "/api/tickets/P05/cancel"
                    - type: "CHECK_POSITION"
                      url: "/api/tickets/P05/position"
      '429':
        description: Rate limit excedido
        headers:
          X-RateLimit-Limit:
            description: Límite de requests por minuto
            schema:
              type: integer
          X-RateLimit-Remaining:
            description: Requests restantes en ventana actual
            schema:
              type: integer
          X-RateLimit-Reset:
            description: Timestamp cuando se resetea el límite
            schema:
              type: integer
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/RateLimitErrorResponse'
      '503':
        description: Servicio temporalmente no disponible
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ServiceUnavailableResponse'
            examples:
              circuit_breaker_open:
                value:
                  error: "SERVICE_UNAVAILABLE"
                  message: "Servicio temporalmente no disponible"
                  reason: "CIRCUIT_BREAKER_OPEN"
                  retryAfter: 30
                  estimatedRecoveryTime: "2024-12-15T10:35:00Z"
```

### 2.2 GET /api/tickets/{numero}/position - Consulta Optimizada

**Mejoras v2.0.0:**
- Cache Redis para sub-segundo response time
- Información más detallada
- Predicciones mejoradas

```yaml
/tickets/{numero}/position:
  get:
    tags:
      - Tickets
    summary: Consultar posición en cola (v2.0.0 - Optimizado)
    description: |
      Obtiene posición actual con información enriquecida y predicciones
      mejoradas. Utiliza cache Redis para response time < 200ms.
    operationId: consultarPosicionV2
    parameters:
      - name: numero
        in: path
        required: true
        description: Número del ticket (ej. C01, P05, E03, G02)
        schema:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          example: "C05"
      - name: includeHistory
        in: query
        required: false
        description: Incluir historial de movimientos
        schema:
          type: boolean
          default: false
      - name: includePredictions
        in: query
        required: false
        description: Incluir predicciones ML (si disponible)
        schema:
          type: boolean
          default: false
    responses:
      '200':
        description: Posición actual del ticket (información enriquecida)
        headers:
          X-Cache-Status:
            description: Estado del cache (HIT/MISS)
            schema:
              type: string
              enum: [HIT, MISS]
          X-Response-Time:
            description: Tiempo de procesamiento en ms
            schema:
              type: integer
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/QueuePositionResponseV2'
            examples:
              en_espera_v2:
                value:
                  numero: "C05"
                  positionInQueue: 5
                  estimatedWaitMinutes: 25
                  estimatedWaitRange:
                    min: 20
                    max: 30
                  queueType: "CAJA"
                  priority: "NORMAL"
                  status: "EN_ESPERA"
                  ticketsAdelante: 4
                  createdAt: "2024-12-15T10:15:00Z"
                  lastUpdated: "2024-12-15T10:30:00Z"
                  nationalIdMasked: "****5678-9"
                  queueStats:
                    averageServiceTime: 5
                    currentThroughput: 12
                    activeAdvisors: 3
                  notifications:
                    nextNotificationAt: "2024-12-15T10:35:00Z"
                    notificationsSent: 1
                    notificationsPending: 2
              atendiendo_v2:
                value:
                  numero: "P03"
                  positionInQueue: 0
                  estimatedWaitMinutes: 0
                  queueType: "PERSONAL_BANKER"
                  status: "ATENDIENDO"
                  assignedModuleNumber: 2
                  assignedAdvisorName: "María González"
                  assignedAdvisorId: "advisor-001"
                  serviceStartedAt: "2024-12-15T10:28:00Z"
                  estimatedServiceDuration: 15
```

---

## 3. Nuevos Endpoints - Gestión de Workers (v2.0.0)

### 3.1 GET /api/admin/workers - Listar Workers

```yaml
/admin/workers:
  get:
    tags:
      - Workers
    summary: Listar todos los workers del sistema
    description: |
      Obtiene información detallada de todos los workers incluyendo
      estado, métricas de performance y salud.
    operationId: listarWorkers
    security:
      - BearerAuth: []
    parameters:
      - name: status
        in: query
        description: Filtrar por estado de worker
        schema:
          type: string
          enum: [ACTIVE, INACTIVE, DEAD, RESTARTING]
      - name: includeMetrics
        in: query
        description: Incluir métricas detalladas
        schema:
          type: boolean
          default: true
    responses:
      '200':
        description: Lista de workers con información detallada
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/WorkersListResponse'
            examples:
              workers_list:
                value:
                  timestamp: "2024-12-15T10:30:00Z"
                  totalWorkers: 12
                  activeWorkers: 10
                  inactiveWorkers: 1
                  deadWorkers: 1
                  workers:
                    - workerId: "worker-caja-001"
                      status: "ACTIVE"
                      queueType: "CAJA"
                      lastHeartbeat: "2024-12-15T10:29:45Z"
                      messagesProcessed: 150
                      messagesPerMinute: 12.5
                      errorCount: 2
                      errorRate: 0.013
                      uptime: "2h 15m"
                      configuration:
                        batchSize: 10
                        maxRetries: 3
                        timeoutMs: 30000
                    - workerId: "worker-personal-002"
                      status: "DEAD"
                      queueType: "PERSONAL_BANKER"
                      lastHeartbeat: "2024-12-15T10:19:30Z"
                      messagesProcessed: 45
                      errorCount: 1
                      lastError: "Connection timeout to Telegram API"
                      deadSince: "2024-12-15T10:21:30Z"
                      autoRecoveryAttempts: 2
                      nextRecoveryAttempt: "2024-12-15T10:32:00Z"
```

### 3.2 POST /api/admin/workers/{workerId}/restart - Reiniciar Worker

```yaml
/admin/workers/{workerId}/restart:
  post:
    tags:
      - Workers
    summary: Reiniciar worker específico
    description: |
      Reinicia un worker específico de forma controlada, preservando
      mensajes en proceso y actualizando métricas.
    operationId: reiniciarWorker
    security:
      - BearerAuth: []
    parameters:
      - name: workerId
        in: path
        required: true
        description: ID único del worker
        schema:
          type: string
          example: "worker-caja-001"
    requestBody:
      required: false
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/WorkerRestartRequest'
          examples:
            restart_with_reason:
              value:
                reason: "High error rate detected"
                forceRestart: false
                preserveMessages: true
    responses:
      '200':
        description: Worker reiniciado exitosamente
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/WorkerRestartResponse'
            examples:
              restart_success:
                value:
                  workerId: "worker-caja-001"
                  previousStatus: "ACTIVE"
                  newStatus: "RESTARTING"
                  restartInitiatedAt: "2024-12-15T10:30:00Z"
                  estimatedRestartTime: "30s"
                  messagesPreserved: 3
                  reason: "High error rate detected"
                  newWorkerExpectedAt: "2024-12-15T10:30:30Z"
      '404':
        description: Worker no encontrado
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/NotFoundErrorResponse'
      '409':
        description: Worker ya está siendo reiniciado
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ConflictErrorResponse'
```

### 3.3 GET /api/admin/workers/{workerId}/metrics - Métricas de Worker

```yaml
/admin/workers/{workerId}/metrics:
  get:
    tags:
      - Workers
    summary: Obtener métricas detalladas de worker
    description: |
      Obtiene métricas históricas y en tiempo real de un worker específico
      incluyendo throughput, latencia, errores y recursos.
    operationId: obtenerMetricasWorker
    security:
      - BearerAuth: []
    parameters:
      - name: workerId
        in: path
        required: true
        schema:
          type: string
      - name: timeRange
        in: query
        description: Rango de tiempo para métricas históricas
        schema:
          type: string
          enum: [1h, 6h, 24h, 7d]
          default: "1h"
      - name: includeHistogram
        in: query
        description: Incluir histograma de latencias
        schema:
          type: boolean
          default: false
    responses:
      '200':
        description: Métricas detalladas del worker
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/WorkerMetricsResponse'
            examples:
              worker_metrics:
                value:
                  workerId: "worker-caja-001"
                  timeRange: "1h"
                  collectedAt: "2024-12-15T10:30:00Z"
                  performance:
                    messagesProcessed: 150
                    messagesPerMinute: 12.5
                    averageProcessingTime: 2.3
                    p95ProcessingTime: 4.1
                    p99ProcessingTime: 8.7
                  reliability:
                    errorCount: 2
                    errorRate: 0.013
                    successRate: 0.987
                    consecutiveSuccesses: 45
                    lastErrorAt: "2024-12-15T09:45:00Z"
                  resources:
                    cpuUsage: 15.2
                    memoryUsage: 128
                    connectionPoolUsage: 8
                  health:
                    status: "HEALTHY"
                    lastHeartbeat: "2024-12-15T10:29:45Z"
                    uptime: "2h 15m"
                    restartCount: 0
```

---

## 4. Nuevos Endpoints - Métricas y Observabilidad

### 4.1 GET /api/metrics/system - Métricas del Sistema

```yaml
/metrics/system:
  get:
    tags:
      - Metrics
    summary: Métricas generales del sistema
    description: |
      Obtiene métricas agregadas del sistema incluyendo performance,
      throughput, salud de componentes y alertas activas.
    operationId: obtenerMetricasSistema
    security:
      - BearerAuth: []
    parameters:
      - name: format
        in: query
        description: Formato de respuesta
        schema:
          type: string
          enum: [json, prometheus]
          default: json
      - name: includeAlerts
        in: query
        description: Incluir alertas activas
        schema:
          type: boolean
          default: true
    responses:
      '200':
        description: Métricas del sistema
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/SystemMetricsResponse'
            examples:
              system_metrics:
                value:
                  timestamp: "2024-12-15T10:30:00Z"
                  system:
                    uptime: "5d 12h 30m"
                    version: "2.0.0"
                    environment: "production"
                  performance:
                    totalTicketsToday: 1247
                    ticketsPerMinute: 45
                    averageResponseTime: 320
                    p95ResponseTime: 480
                    p99ResponseTime: 750
                  throughput:
                    messagesProcessedPerMinute: 150
                    outboxEventsProcessedPerMinute: 180
                    telegramMessagesPerMinute: 60
                  health:
                    activeWorkers: 10
                    healthyWorkers: 9
                    unhealthyWorkers: 1
                    databaseConnections: 16
                    rabbitmqConnections: 12
                  alerts:
                    active: 1
                    critical: 0
                    warning: 1
                    info: 0
                    alerts:
                      - id: "alert-001"
                        severity: "WARNING"
                        message: "Worker worker-personal-002 is dead"
                        triggeredAt: "2024-12-15T10:21:30Z"
                        acknowledged: false
          text/plain:
            schema:
              type: string
            examples:
              prometheus_format:
                value: |
                  # HELP tickets_created_total Total number of tickets created
                  # TYPE tickets_created_total counter
                  tickets_created_total{queue_type="CAJA"} 450
                  tickets_created_total{queue_type="PERSONAL_BANKER"} 320
                  
                  # HELP api_response_time_seconds API response time
                  # TYPE api_response_time_seconds histogram
                  api_response_time_seconds_bucket{le="0.1"} 100
                  api_response_time_seconds_bucket{le="0.5"} 450
```

### 4.2 GET /api/metrics/queues - Métricas de Colas

```yaml
/metrics/queues:
  get:
    tags:
      - Metrics
    summary: Métricas detalladas de todas las colas
    description: |
      Obtiene métricas específicas de cada cola incluyendo longitud,
      tiempos de espera, throughput y predicciones.
    operationId: obtenerMetricasColas
    security:
      - BearerAuth: []
    parameters:
      - name: queueType
        in: query
        description: Filtrar por tipo de cola específica
        schema:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
      - name: includePredictions
        in: query
        description: Incluir predicciones ML
        schema:
          type: boolean
          default: false
    responses:
      '200':
        description: Métricas de colas
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/QueueMetricsResponse'
            examples:
              queue_metrics:
                value:
                  timestamp: "2024-12-15T10:30:00Z"
                  queues:
                    - queueType: "CAJA"
                      currentLength: 12
                      averageWaitTime: 25
                      maxWaitTime: 45
                      throughputPerHour: 72
                      activeAdvisors: 3
                      averageServiceTime: 5
                      ticketsProcessedToday: 450
                      efficiency: 0.85
                      predictions:
                        expectedWaitTimeIn30Min: 18
                        recommendedAdvisors: 3
                        peakTimeToday: "14:30"
                    - queueType: "PERSONAL_BANKER"
                      currentLength: 8
                      averageWaitTime: 35
                      maxWaitTime: 60
                      throughputPerHour: 24
                      activeAdvisors: 2
                      averageServiceTime: 15
                      ticketsProcessedToday: 320
                      efficiency: 0.78
                      alerts:
                        - type: "HIGH_WAIT_TIME"
                          message: "Wait time exceeding 45 minutes"
                          severity: "WARNING"
```

---

## 5. Endpoints de Health Check Avanzados

### 5.1 GET /actuator/health - Health Check Completo

```yaml
/actuator/health:
  get:
    tags:
      - Health
    summary: Health check completo del sistema
    description: |
      Health check detallado incluyendo todos los componentes,
      dependencias externas y métricas de salud.
    operationId: healthCheckCompleto
    responses:
      '200':
        description: Sistema saludable
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/HealthCheckResponse'
            examples:
              healthy_system:
                value:
                  status: "UP"
                  timestamp: "2024-12-15T10:30:00Z"
                  version: "2.0.0"
                  components:
                    database:
                      status: "UP"
                      details:
                        connectionPool: "16/20 connections"
                        responseTime: "15ms"
                        lastQuery: "2024-12-15T10:29:58Z"
                    rabbitmq:
                      status: "UP"
                      details:
                        connections: "12 active"
                        queues: "4 healthy"
                        messages: "45 pending"
                        responseTime: "8ms"
                    telegram:
                      status: "UP"
                      details:
                        lastSuccessfulCall: "2024-12-15T10:29:30Z"
                        responseTime: "120ms"
                        circuitBreakerState: "CLOSED"
                    workers:
                      status: "DEGRADED"
                      details:
                        total: 12
                        active: 10
                        dead: 1
                        restarting: 1
                        lastDeadWorker: "worker-personal-002"
                    cache:
                      status: "UP"
                      details:
                        hitRate: 0.85
                        size: "1024 keys"
                        memory: "64MB"
                  metrics:
                    uptime: "5d 12h 30m"
                    requestsPerMinute: 45
                    averageResponseTime: 320
                    errorRate: 0.001
      '503':
        description: Sistema no disponible
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/HealthCheckResponse'
            examples:
              unhealthy_system:
                value:
                  status: "DOWN"
                  timestamp: "2024-12-15T10:30:00Z"
                  components:
                    database:
                      status: "DOWN"
                      details:
                        error: "Connection timeout after 30s"
                        lastSuccessfulConnection: "2024-12-15T10:25:00Z"
                    workers:
                      status: "DOWN"
                      details:
                        total: 12
                        active: 0
                        dead: 12
                        reason: "Database connection failure"
```

### 5.2 GET /actuator/health/readiness - Readiness Probe

```yaml
/actuator/health/readiness:
  get:
    tags:
      - Health
    summary: Readiness probe para Kubernetes
    description: |
      Verifica si la aplicación está lista para recibir tráfico.
      Usado por Kubernetes readiness probe.
    operationId: readinessProbe
    responses:
      '200':
        description: Aplicación lista para recibir tráfico
        content:
          application/json:
            schema:
              type: object
              properties:
                status:
                  type: string
                  enum: [UP, DOWN]
                checks:
                  type: array
                  items:
                    type: object
            examples:
              ready:
                value:
                  status: "UP"
                  checks:
                    - name: "database"
                      status: "UP"
                    - name: "rabbitmq"
                      status: "UP"
                    - name: "workers"
                      status: "UP"
                      details:
                        activeWorkers: 10
                        minimumRequired: 2
      '503':
        description: Aplicación no lista
        content:
          application/json:
            examples:
              not_ready:
                value:
                  status: "DOWN"
                  checks:
                    - name: "database"
                      status: "DOWN"
                      reason: "Connection pool exhausted"
```

---

## 6. Esquemas de Datos v2.0.0

### 6.1 Request Schemas Mejorados

```yaml
components:
  schemas:
    TicketCreateRequestV2:
      type: object
      required:
        - nationalId
        - branchOffice
        - queueType
      properties:
        nationalId:
          type: string
          pattern: '^[0-9]{7,8}-[0-9Kk]$'
          description: RUT/ID del cliente
          example: "12345678-9"
        telefono:
          type: string
          pattern: '^\\+56[0-9]{9}$'
          description: Número de teléfono para notificaciones
          example: "+56912345678"
        branchOffice:
          type: string
          minLength: 1
          maxLength: 100
          description: Nombre de la sucursal
          example: "Sucursal Centro"
        queueType:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
          description: Tipo de cola solicitada
          example: "CAJA"
        priority:
          type: string
          enum: [LOW, NORMAL, HIGH, URGENT]
          default: "NORMAL"
          description: Prioridad del ticket (nuevo en v2.0.0)
        metadata:
          type: object
          description: Metadatos adicionales (nuevo en v2.0.0)
          properties:
            customerType:
              type: string
              enum: [REGULAR, PREMIUM, VIP]
            serviceRequested:
              type: string
              maxLength: 100
            preferredLanguage:
              type: string
              enum: [es, en]
              default: "es"
          additionalProperties: true

    WorkerRestartRequest:
      type: object
      properties:
        reason:
          type: string
          maxLength: 200
          description: Motivo del reinicio
          example: "High error rate detected"
        forceRestart:
          type: boolean
          default: false
          description: Forzar reinicio inmediato
        preserveMessages:
          type: boolean
          default: true
          description: Preservar mensajes en proceso
        newConfiguration:
          type: object
          description: Nueva configuración para el worker
          properties:
            batchSize:
              type: integer
              minimum: 1
              maximum: 50
            maxRetries:
              type: integer
              minimum: 0
              maximum: 10
            timeoutMs:
              type: integer
              minimum: 1000
              maximum: 60000
```

### 6.2 Response Schemas Mejorados

```yaml
    TicketResponseV2:
      type: object
      properties:
        identificador:
          type: string
          format: uuid
          description: UUID único del ticket
        numero:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          description: Número visible del ticket
        positionInQueue:
          type: integer
          minimum: 0
          description: Posición actual en cola
        estimatedWaitMinutes:
          type: integer
          minimum: 0
          description: Tiempo estimado de espera en minutos
        estimatedWaitRange:
          type: object
          description: Rango de tiempo estimado (nuevo en v2.0.0)
          properties:
            min:
              type: integer
            max:
              type: integer
        queueType:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
        priority:
          type: string
          enum: [LOW, NORMAL, HIGH, URGENT]
        status:
          type: string
          enum: [EN_ESPERA, PROXIMO, ATENDIENDO, COMPLETADO, CANCELADO, NO_ATENDIDO]
        createdAt:
          type: string
          format: date-time
        nationalIdMasked:
          type: string
          description: RUT/ID enmascarado para seguridad
        outboxEventsCreated:
          type: integer
          description: Número de eventos outbox creados (nuevo en v2.0.0)
        estimatedNotificationTimes:
          type: array
          description: Tiempos estimados de notificaciones (nuevo en v2.0.0)
          items:
            type: object
            properties:
              type:
                type: string
                enum: [CONFIRMATION, PRE_CALL, CALL]
              scheduledAt:
                type: string
                format: date-time

    WorkersListResponse:
      type: object
      properties:
        timestamp:
          type: string
          format: date-time
        totalWorkers:
          type: integer
        activeWorkers:
          type: integer
        inactiveWorkers:
          type: integer
        deadWorkers:
          type: integer
        workers:
          type: array
          items:
            $ref: '#/components/schemas/WorkerInfo'

    WorkerInfo:
      type: object
      properties:
        workerId:
          type: string
        status:
          type: string
          enum: [ACTIVE, INACTIVE, DEAD, RESTARTING]
        queueType:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA, OUTBOX]
        lastHeartbeat:
          type: string
          format: date-time
        messagesProcessed:
          type: integer
        messagesPerMinute:
          type: number
          format: float
        errorCount:
          type: integer
        errorRate:
          type: number
          format: float
        uptime:
          type: string
          description: Tiempo activo en formato legible
        configuration:
          type: object
          properties:
            batchSize:
              type: integer
            maxRetries:
              type: integer
            timeoutMs:
              type: integer
        lastError:
          type: string
          nullable: true
        autoRecoveryAttempts:
          type: integer
        nextRecoveryAttempt:
          type: string
          format: date-time
          nullable: true

    SystemMetricsResponse:
      type: object
      properties:
        timestamp:
          type: string
          format: date-time
        system:
          type: object
          properties:
            uptime:
              type: string
            version:
              type: string
            environment:
              type: string
        performance:
          type: object
          properties:
            totalTicketsToday:
              type: integer
            ticketsPerMinute:
              type: number
            averageResponseTime:
              type: number
              description: En milisegundos
            p95ResponseTime:
              type: number
            p99ResponseTime:
              type: number
        throughput:
          type: object
          properties:
            messagesProcessedPerMinute:
              type: number
            outboxEventsProcessedPerMinute:
              type: number
            telegramMessagesPerMinute:
              type: number
        health:
          type: object
          properties:
            activeWorkers:
              type: integer
            healthyWorkers:
              type: integer
            unhealthyWorkers:
              type: integer
            databaseConnections:
              type: integer
            rabbitmqConnections:
              type: integer
        alerts:
          type: object
          properties:
            active:
              type: integer
            critical:
              type: integer
            warning:
              type: integer
            info:
              type: integer
            alerts:
              type: array
              items:
                $ref: '#/components/schemas/Alert'

    Alert:
      type: object
      properties:
        id:
          type: string
        severity:
          type: string
          enum: [INFO, WARNING, CRITICAL]
        message:
          type: string
        triggeredAt:
          type: string
          format: date-time
        acknowledged:
          type: boolean
        acknowledgedBy:
          type: string
          nullable: true
        acknowledgedAt:
          type: string
          format: date-time
          nullable: true
```

---

## 7. Autenticación y Seguridad v2.0.0

### 7.1 Esquemas de Seguridad Mejorados

```yaml
components:
  securitySchemes:
    ApiKeyAuth:
      type: apiKey
      in: header
      name: X-API-Key
      description: |
        API Key para endpoints públicos. Incluye rate limiting
        y tracking de uso por cliente.
    
    BearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT
      description: |
        JWT Token para endpoints administrativos. Incluye roles
        y permisos granulares.
    
    OAuth2:
      type: oauth2
      description: OAuth2 para integraciones externas (nuevo en v2.0.0)
      flows:
        clientCredentials:
          tokenUrl: https://auth.banco.cl/oauth/token
          scopes:
            tickets:read: Leer información de tickets
            tickets:write: Crear y modificar tickets
            admin:read: Acceso de lectura a funciones administrativas
            admin:write: Acceso de escritura a funciones administrativas
            workers:manage: Gestionar workers del sistema
            metrics:read: Acceder a métricas del sistema
```

### 7.2 Rate Limiting Avanzado

```yaml
# Rate Limiting por Endpoint
x-rate-limits:
  public-endpoints:
    - path: "/api/tickets"
      method: "POST"
      limit: 10
      window: "1m"
      burst: 20
    - path: "/api/tickets/*/position"
      method: "GET"
      limit: 60
      window: "1m"
      burst: 100
  
  admin-endpoints:
    - path: "/api/admin/*"
      method: "*"
      limit: 200
      window: "1m"
      burst: 300
  
  worker-endpoints:
    - path: "/api/admin/workers/*/restart"
      method: "POST"
      limit: 5
      window: "5m"
      burst: 10
  
  metrics-endpoints:
    - path: "/api/metrics/*"
      method: "GET"
      limit: 100
      window: "1m"
      burst: 150
```

---

## 8. Códigos de Estado HTTP v2.0.0

### 8.1 Códigos de Éxito

| Código | Descripción | Uso v2.0.0 |
|--------|-------------|-------------|
| **200 OK** | Solicitud exitosa | GET requests, operaciones exitosas |
| **201 Created** | Recurso creado | POST /api/tickets (con outbox events) |
| **202 Accepted** | Operación aceptada | Operaciones asíncronas (restart worker) |
| **204 No Content** | Operación exitosa sin contenido | DELETE, algunos PUT |

### 8.2 Códigos de Error del Cliente

| Código | Descripción | Uso v2.0.0 |
|--------|-------------|-------------|
| **400 Bad Request** | Datos inválidos | Validación mejorada con sugerencias |
| **401 Unauthorized** | No autenticado | Token faltante/inválido/expirado |
| **403 Forbidden** | Sin permisos | Roles insuficientes para operación |
| **404 Not Found** | Recurso no existe | Ticket/Worker/Endpoint no encontrado |
| **409 Conflict** | Conflicto de estado | Ticket activo, worker ya reiniciando |
| **422 Unprocessable Entity** | Entidad no procesable | Lógica de negocio violada |
| **429 Too Many Requests** | Rate limit excedido | Límites por endpoint/usuario |

### 8.3 Códigos de Error del Servidor

| Código | Descripción | Uso v2.0.0 |
|--------|-------------|-------------|
| **500 Internal Server Error** | Error interno | Excepción no controlada |
| **502 Bad Gateway** | Error de servicio externo | Telegram API, servicios downstream |
| **503 Service Unavailable** | Servicio no disponible | Circuit breaker abierto, mantenimiento |
| **504 Gateway Timeout** | Timeout de servicio | Timeout en BD/RabbitMQ/Telegram |

---

## 9. Ejemplos de Integración v2.0.0

### 9.1 Flujo Completo con Workers

```javascript
// Cliente JavaScript para v2.0.0
class TicketeroClientV2 {
    constructor(baseUrl, apiKey) {
        this.baseUrl = baseUrl;
        this.apiKey = apiKey;
    }
    
    async createTicket(ticketData) {
        const response = await fetch(`${this.baseUrl}/tickets`, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'X-API-Key': this.apiKey,
                'X-Request-ID': this.generateRequestId()
            },
            body: JSON.stringify({
                ...ticketData,
                priority: 'NORMAL',
                metadata: {
                    customerType: 'PREMIUM',
                    serviceRequested: 'CONSULTA'
                }
            })
        });
        
        if (!response.ok) {
            throw new TicketeroError(await response.json());
        }
        
        return await response.json();
    }
    
    async monitorPosition(ticketNumber) {
        const eventSource = new EventSource(
            `${this.baseUrl}/tickets/${ticketNumber}/position/stream`,
            {
                headers: {
                    'X-API-Key': this.apiKey
                }
            }
        );
        
        return new Promise((resolve, reject) => {
            eventSource.onmessage = (event) => {
                const position = JSON.parse(event.data);
                console.log(`Posición actual: ${position.positionInQueue}`);
                
                if (position.status === 'ATENDIENDO') {
                    eventSource.close();
                    resolve(position);
                }
            };
            
            eventSource.onerror = (error) => {
                eventSource.close();
                reject(error);
            };
        });
    }
    
    generateRequestId() {
        return 'req-' + Date.now() + '-' + Math.random().toString(36).substr(2, 9);
    }
}

// Uso del cliente
const client = new TicketeroClientV2('https://api-ticketero.banco.cl/v2', 'your-api-key');

try {
    // Crear ticket
    const ticket = await client.createTicket({
        nationalId: '12345678-9',
        telefono: '+56912345678',
        branchOffice: 'Sucursal Centro',
        queueType: 'CAJA'
    });
    
    console.log('Ticket creado:', ticket.numero);
    console.log('Eventos outbox creados:', ticket.outboxEventsCreated);
    
    // Monitorear posición
    const finalPosition = await client.monitorPosition(ticket.numero);
    console.log('¡Tu turno! Dirígete al módulo:', finalPosition.assignedModuleNumber);
    
} catch (error) {
    console.error('Error:', error.message);
}
```

### 9.2 Gestión de Workers - Dashboard Admin

```javascript
// Dashboard de administración para workers
class WorkerDashboard {
    constructor(baseUrl, authToken) {
        this.baseUrl = baseUrl;
        this.authToken = authToken;
    }
    
    async getWorkersStatus() {
        const response = await fetch(`${this.baseUrl}/admin/workers?includeMetrics=true`, {
            headers: {
                'Authorization': `Bearer ${this.authToken}`,
                'Content-Type': 'application/json'
            }
        });
        
        return await response.json();
    }
    
    async restartWorker(workerId, reason) {
        const response = await fetch(`${this.baseUrl}/admin/workers/${workerId}/restart`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${this.authToken}`,
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({
                reason: reason,
                forceRestart: false,
                preserveMessages: true
            })
        });
        
        if (!response.ok) {
            throw new Error(`Failed to restart worker: ${response.statusText}`);
        }
        
        return await response.json();
    }
    
    async getSystemMetrics() {
        const response = await fetch(`${this.baseUrl}/metrics/system?includeAlerts=true`, {
            headers: {
                'Authorization': `Bearer ${this.authToken}`
            }
        });
        
        return await response.json();
    }
    
    // Monitoreo en tiempo real
    startRealTimeMonitoring() {
        setInterval(async () => {
            try {
                const workers = await this.getWorkersStatus();
                const metrics = await this.getSystemMetrics();
                
                this.updateDashboard(workers, metrics);
                this.checkAlerts(metrics.alerts);
                
            } catch (error) {
                console.error('Error updating dashboard:', error);
            }
        }, 30000); // Cada 30 segundos
    }
    
    updateDashboard(workers, metrics) {
        // Actualizar UI del dashboard
        document.getElementById('active-workers').textContent = workers.activeWorkers;
        document.getElementById('dead-workers').textContent = workers.deadWorkers;
        document.getElementById('tickets-per-minute').textContent = metrics.performance.ticketsPerMinute;
        document.getElementById('avg-response-time').textContent = metrics.performance.averageResponseTime + 'ms';
        
        // Actualizar tabla de workers
        const tbody = document.getElementById('workers-table-body');
        tbody.innerHTML = '';
        
        workers.workers.forEach(worker => {
            const row = tbody.insertRow();
            row.innerHTML = `
                <td>${worker.workerId}</td>
                <td><span class="status-${worker.status.toLowerCase()}">${worker.status}</span></td>
                <td>${worker.queueType}</td>
                <td>${worker.messagesPerMinute.toFixed(1)}</td>
                <td>${worker.errorRate.toFixed(3)}</td>
                <td>${worker.uptime}</td>
                <td>
                    ${worker.status === 'DEAD' ? 
                        `<button onclick="restartWorker('${worker.workerId}')">Restart</button>` : 
                        ''}
                </td>
            `;
        });
    }
    
    checkAlerts(alerts) {
        if (alerts.critical > 0) {
            this.showCriticalAlert(alerts.alerts.filter(a => a.severity === 'CRITICAL'));
        }
    }
}

// Inicializar dashboard
const dashboard = new WorkerDashboard('https://api-ticketero.banco.cl/v2', 'your-jwt-token');
dashboard.startRealTimeMonitoring();
```

---

## 10. Versionado y Migración

### 10.1 Estrategia de Versionado v2.0.0

- **URL Versioning:** `/v2/tickets` (nueva versión)
- **Header Versioning:** `Accept: application/vnd.ticketero.v2+json`
- **Backward Compatibility:** v1.0.0 endpoints mantenidos por 6 meses

### 10.2 Migración desde v1.0.0

```yaml
# Mapping de endpoints v1.0.0 → v2.0.0
migration:
  endpoints:
    - v1: "POST /api/tickets"
      v2: "POST /api/tickets"
      changes:
        - "Agregado campo 'priority'"
        - "Agregado objeto 'metadata'"
        - "Response incluye 'outboxEventsCreated'"
        - "Response incluye 'estimatedNotificationTimes'"
    
    - v1: "GET /api/tickets/{numero}/position"
      v2: "GET /api/tickets/{numero}/position"
      changes:
        - "Agregado 'estimatedWaitRange'"
        - "Agregado 'queueStats'"
        - "Agregado 'notifications'"
        - "Headers incluyen 'X-Cache-Status'"
    
    - v1: "GET /api/admin/dashboard"
      v2: "GET /api/admin/dashboard"
      changes:
        - "Información más detallada"
        - "Agregadas métricas de workers"
        - "Agregadas alertas activas"
  
  new_endpoints:
    - "GET /api/admin/workers"
    - "POST /api/admin/workers/{id}/restart"
    - "GET /api/admin/workers/{id}/metrics"
    - "GET /api/metrics/system"
    - "GET /api/metrics/queues"
```

---

**Documento generado por:** Equipo Multidisciplinario - Rol Arquitecto  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 4 - Implement (Programmer) - analisis_codigo.md

**🔗 ESPECIFICACIONES DE ENDPOINTS v2.0.0 - API COMPLETA CON WORKERS Y MÉTRICAS**