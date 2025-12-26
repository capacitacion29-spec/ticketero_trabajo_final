# Especificaciones Técnicas de Endpoints - Sistema Ticketero v1.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 1.0.0  
**Fecha:** Diciembre 2024  
**Arquitecto:** Equipo Multidisciplinario - Rol Arquitecto  

---

## 1. Información General de la API

### 1.1 Especificación OpenAPI

```yaml
openapi: 3.0.3
info:
  title: Sistema Ticketero Digital API
  description: API REST para gestión de tickets bancarios con notificaciones en tiempo real
  version: 1.0.0
  contact:
    name: Equipo de Desarrollo
    email: dev-team@banco.cl
  license:
    name: Propietario
    url: https://banco.cl/license

servers:
  - url: https://api-ticketero.banco.cl/v1
    description: Producción
  - url: https://api-ticketero-staging.banco.cl/v1
    description: Staging
  - url: http://localhost:8080/api
    description: Desarrollo Local

security:
  - ApiKeyAuth: []
  - BearerAuth: []

paths:
  # Endpoints definidos a continuación
```

### 1.2 Configuración Base

| Parámetro | Valor |
|-----------|-------|
| **Base URL** | `https://api-ticketero.banco.cl/v1` |
| **Protocolo** | HTTPS (TLS 1.3) |
| **Formato** | JSON (application/json) |
| **Charset** | UTF-8 |
| **Rate Limiting** | 100 req/min por IP |
| **Timeout** | 30 segundos |

---

## 2. Endpoints Públicos - Gestión de Tickets

### 2.1 POST /api/tickets - Crear Ticket

**Descripción:** Crea un nuevo ticket digital para atención en sucursal.

**Especificación OpenAPI:**
```yaml
/tickets:
  post:
    tags:
      - Tickets
    summary: Crear nuevo ticket
    description: Crea un ticket digital y programa notificaciones automáticas
    operationId: crearTicket
    requestBody:
      required: true
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/TicketRequest'
          examples:
            ticket_caja:
              summary: Ticket para Caja
              value:
                nationalId: "12345678-9"
                telefono: "+56912345678"
                branchOffice: "Sucursal Centro"
                queueType: "CAJA"
            ticket_sin_telefono:
              summary: Ticket sin notificaciones
              value:
                nationalId: "87654321-0"
                branchOffice: "Sucursal Centro"
                queueType: "PERSONAL_BANKER"
    responses:
      '201':
        description: Ticket creado exitosamente
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/TicketResponse'
            examples:
              success:
                value:
                  identificador: "a1b2c3d4-e5f6-7g8h-9i0j-k1l2m3n4o5p6"
                  numero: "C01"
                  positionInQueue: 5
                  estimatedWaitMinutes: 25
                  queueType: "CAJA"
                  status: "EN_ESPERA"
                  createdAt: "2024-12-15T10:30:00Z"
                  nationalIdMasked: "****5678-9"
      '400':
        description: Datos de entrada inválidos
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ValidationErrorResponse'
            examples:
              validation_error:
                value:
                  error: "VALIDACION_FALLIDA"
                  message: "Datos de entrada inválidos"
                  fields:
                    nationalId: "El RUT/ID es obligatorio"
                    telefono: "Formato requerido: +56XXXXXXXXX"
      '409':
        description: Cliente ya tiene ticket activo
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ConflictErrorResponse'
            examples:
              ticket_activo:
                value:
                  error: "TICKET_ACTIVO_EXISTENTE"
                  message: "Ya tienes un ticket activo: P05"
                  ticketActivo:
                    numero: "P05"
                    positionInQueue: 3
                    estimatedWaitMinutes: 45
                    queueType: "PERSONAL_BANKER"
      '500':
        description: Error interno del servidor
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ErrorResponse'
```

**Reglas de Negocio:**
- RN-001: Un cliente solo puede tener 1 ticket activo
- RN-005: Formato número [Prefijo][01-99]
- RN-006: Prefijos por cola
- RN-010: Cálculo tiempo estimado

**Ejemplo cURL:**
```bash
curl -X POST https://api-ticketero.banco.cl/v1/tickets \
  -H "Content-Type: application/json" \
  -d '{
    "nationalId": "12345678-9",
    "telefono": "+56912345678",
    "branchOffice": "Sucursal Centro",
    "queueType": "CAJA"
  }'
```

### 2.2 GET /api/tickets/{identificador} - Consultar Ticket por UUID

**Descripción:** Obtiene información completa de un ticket por su identificador UUID.

**Especificación OpenAPI:**
```yaml
/tickets/{identificador}:
  get:
    tags:
      - Tickets
    summary: Consultar ticket por UUID
    description: Obtiene información detallada de un ticket específico
    operationId: consultarTicketPorUUID
    parameters:
      - name: identificador
        in: path
        required: true
        description: UUID del ticket
        schema:
          type: string
          format: uuid
          example: "a1b2c3d4-e5f6-7g8h-9i0j-k1l2m3n4o5p6"
    responses:
      '200':
        description: Información del ticket
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/TicketDetailResponse'
            examples:
              ticket_en_espera:
                value:
                  identificador: "a1b2c3d4-e5f6-7g8h-9i0j-k1l2m3n4o5p6"
                  numero: "P10"
                  positionInQueue: 7
                  estimatedWaitMinutes: 105
                  queueType: "PERSONAL_BANKER"
                  status: "EN_ESPERA"
                  createdAt: "2024-12-15T10:20:00Z"
                  nationalIdMasked: "****5678-9"
                  assignedAdvisorId: null
                  assignedModuleNumber: null
              ticket_atendiendo:
                value:
                  identificador: "b2c3d4e5-f6g7-8h9i-0j1k-l2m3n4o5p6q7"
                  numero: "E03"
                  positionInQueue: 0
                  estimatedWaitMinutes: 0
                  queueType: "EMPRESAS"
                  status: "ATENDIENDO"
                  createdAt: "2024-12-15T09:45:00Z"
                  nationalIdMasked: "****1234-5"
                  assignedAdvisorId: "advisor-001"
                  assignedModuleNumber: 3
      '404':
        description: Ticket no encontrado
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/NotFoundErrorResponse'
            examples:
              not_found:
                value:
                  error: "TICKET_NO_ENCONTRADO"
                  message: "El ticket con identificador especificado no existe"
```

### 2.3 GET /api/tickets/{numero}/position - Consultar Posición en Cola

**Descripción:** Obtiene la posición actual y tiempo estimado de un ticket por su número.

**Especificación OpenAPI:**
```yaml
/tickets/{numero}/position:
  get:
    tags:
      - Tickets
    summary: Consultar posición en cola
    description: Obtiene posición actual y tiempo estimado de espera
    operationId: consultarPosicionEnCola
    parameters:
      - name: numero
        in: path
        required: true
        description: Número del ticket (ej. C01, P05, E03, G02)
        schema:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          example: "C05"
    responses:
      '200':
        description: Posición actual del ticket
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/QueuePositionResponse'
            examples:
              en_espera:
                value:
                  numero: "C05"
                  positionInQueue: 5
                  estimatedWaitMinutes: 25
                  queueType: "CAJA"
                  status: "EN_ESPERA"
                  ticketsAdelante: 4
                  createdAt: "2024-12-15T10:15:00Z"
                  nationalIdMasked: "****5678-9"
              atendiendo:
                value:
                  numero: "P03"
                  positionInQueue: 0
                  estimatedWaitMinutes: 0
                  queueType: "PERSONAL_BANKER"
                  status: "ATENDIENDO"
                  assignedModuleNumber: 2
                  assignedAdvisorName: "María González"
      '404':
        description: Ticket no encontrado
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/NotFoundErrorResponse'
```

**Ejemplo cURL:**
```bash
curl -X GET https://api-ticketero.banco.cl/v1/tickets/C05/position \
  -H "Accept: application/json"
```

---

## 3. Endpoints Administrativos - Panel de Supervisión

### 3.1 GET /api/admin/dashboard - Dashboard Completo

**Descripción:** Obtiene métricas completas del dashboard para supervisores.

**Especificación OpenAPI:**
```yaml
/admin/dashboard:
  get:
    tags:
      - Administración
    summary: Dashboard completo
    description: Métricas en tiempo real para supervisores
    operationId: getDashboardCompleto
    security:
      - BearerAuth: []
    responses:
      '200':
        description: Métricas del dashboard
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/DashboardResponse'
            examples:
              dashboard_completo:
                value:
                  timestamp: "2024-12-15T10:30:00Z"
                  summary:
                    totalTicketsActivos: 45
                    totalTicketsHoy: 127
                    totalTicketsCompletados: 82
                    tiempoEsperaPromedio: 18
                    asesoresDisponibles: 3
                    asesoresOcupados: 5
                    asesoresOffline: 2
                  queues:
                    - queueType: "CAJA"
                      ticketsEnEspera: 12
                      ticketsProximos: 3
                      ticketsAtendiendo: 4
                      tiempoEsperaPromedio: 25
                      ticketMasAntiguo: "C05"
                      minutosEsperaMaximo: 45
                      alertaEsperaProlongada: true
                    - queueType: "PERSONAL_BANKER"
                      ticketsEnEspera: 8
                      ticketsProximos: 2
                      ticketsAtendiendo: 3
                      tiempoEsperaPromedio: 35
                      ticketMasAntiguo: "P08"
                      minutosEsperaMaximo: 38
                      alertaEsperaProlongada: false
                  advisors:
                    - advisorId: "advisor-001"
                      nombre: "María González"
                      moduleNumber: 3
                      status: "BUSY"
                      currentTicket: "E03"
                      ticketsAtendidosHoy: 15
                      tiempoPromedioAtencion: 8
                    - advisorId: "advisor-002"
                      nombre: "Juan Pérez"
                      moduleNumber: 2
                      status: "AVAILABLE"
                      currentTicket: null
                      ticketsAtendidosHoy: 18
                      tiempoPromedioAtencion: 7
      '401':
        description: No autorizado
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/UnauthorizedErrorResponse'
      '403':
        description: Acceso denegado - Rol insuficiente
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ForbiddenErrorResponse'
```

### 3.2 GET /api/admin/queues/{queueType} - Estado de Cola Específica

**Descripción:** Obtiene información detallada de una cola específica.

**Especificación OpenAPI:**
```yaml
/admin/queues/{queueType}:
  get:
    tags:
      - Administración
    summary: Estado de cola específica
    description: Información detallada de una cola particular
    operationId: getEstadoCola
    security:
      - BearerAuth: []
    parameters:
      - name: queueType
        in: path
        required: true
        description: Tipo de cola
        schema:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
          example: "CAJA"
    responses:
      '200':
        description: Estado de la cola
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/QueueDetailResponse'
            examples:
              cola_caja:
                value:
                  queueType: "CAJA"
                  ticketsEnEspera: 12
                  ticketsProximos: 3
                  ticketsAtendiendo: 4
                  tiempoEsperaPromedio: 25
                  tiempoPromedioAtencion: 5
                  tickets:
                    - numero: "C01"
                      positionInQueue: 1
                      estimatedWaitMinutes: 5
                      createdAt: "2024-12-15T10:25:00Z"
                      nationalIdMasked: "****1234-5"
                    - numero: "C02"
                      positionInQueue: 2
                      estimatedWaitMinutes: 10
                      createdAt: "2024-12-15T10:26:00Z"
                      nationalIdMasked: "****5678-9"
```

### 3.3 PUT /api/admin/advisors/{advisorId}/status - Cambiar Estado Asesor

**Descripción:** Permite cambiar el estado de disponibilidad de un asesor.

**Especificación OpenAPI:**
```yaml
/admin/advisors/{advisorId}/status:
  put:
    tags:
      - Administración
    summary: Cambiar estado de asesor
    description: Actualiza el estado de disponibilidad de un asesor
    operationId: cambiarEstadoAsesor
    security:
      - BearerAuth: []
    parameters:
      - name: advisorId
        in: path
        required: true
        description: ID del asesor
        schema:
          type: string
          example: "advisor-001"
    requestBody:
      required: true
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/AdvisorStatusRequest'
          examples:
            marcar_disponible:
              summary: Marcar como disponible
              value:
                newStatus: "AVAILABLE"
                reason: "Inicio de jornada"
            marcar_offline:
              summary: Marcar como offline
              value:
                newStatus: "OFFLINE"
                reason: "Almuerzo"
    responses:
      '200':
        description: Estado actualizado exitosamente
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/AdvisorStatusResponse'
            examples:
              status_updated:
                value:
                  advisorId: "advisor-001"
                  nombre: "María González"
                  status: "OFFLINE"
                  previousStatus: "AVAILABLE"
                  lastStatusChange: "2024-12-15T12:00:00Z"
                  reason: "Almuerzo"
      '400':
        description: Transición de estado inválida
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ValidationErrorResponse'
            examples:
              transicion_invalida:
                value:
                  error: "TRANSICION_INVALIDA"
                  message: "Debes completar el ticket C05 antes de pausar atención"
                  currentStatus: "BUSY"
                  requestedStatus: "OFFLINE"
                  currentTicket: "C05"
```

### 3.4 POST /api/admin/advisors/{advisorId}/complete-ticket - Completar Atención

**Descripción:** Marca un ticket como completado y libera al asesor.

**Especificación OpenAPI:**
```yaml
/admin/advisors/{advisorId}/complete-ticket:
  post:
    tags:
      - Administración
    summary: Completar atención de ticket
    description: Marca ticket como completado y libera asesor
    operationId: completarAtencion
    security:
      - BearerAuth: []
    parameters:
      - name: advisorId
        in: path
        required: true
        description: ID del asesor
        schema:
          type: string
          example: "advisor-001"
    requestBody:
      required: true
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/CompleteTicketRequest'
          examples:
            completar_ticket:
              value:
                ticketNumero: "C05"
                completionNotes: "Cliente atendido satisfactoriamente"
                satisfactionRating: 5
    responses:
      '200':
        description: Ticket completado exitosamente
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/CompleteTicketResponse'
            examples:
              ticket_completado:
                value:
                  ticketNumero: "C05"
                  status: "COMPLETADO"
                  completedAt: "2024-12-15T10:45:00Z"
                  advisorStatus: "AVAILABLE"
                  nextTicketAssigned: "C06"
                  totalAttentionTime: 8
```

---

## 4. Endpoints de Auditoría y Monitoreo

### 4.1 GET /api/audit/ticket/{numero} - Auditoría de Ticket

**Descripción:** Obtiene el historial completo de auditoría de un ticket.

**Especificación OpenAPI:**
```yaml
/audit/ticket/{numero}:
  get:
    tags:
      - Auditoría
    summary: Auditoría de ticket específico
    description: Historial completo de eventos de un ticket
    operationId: getAuditoriaTicket
    security:
      - BearerAuth: []
    parameters:
      - name: numero
        in: path
        required: true
        description: Número del ticket
        schema:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          example: "C01"
    responses:
      '200':
        description: Historial de auditoría
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/AuditTrailResponse'
            examples:
              audit_completo:
                value:
                  ticketNumero: "C01"
                  entityId: "uuid-123"
                  entityType: "Ticket"
                  eventos:
                    - id: 123456
                      eventType: "TICKET_CREADO"
                      timestamp: "2024-12-15T10:00:00Z"
                      actor: "system"
                      actorType: "SYSTEM"
                      action: "CREATE"
                      newState:
                        numero: "C01"
                        status: "EN_ESPERA"
                        nationalIdMasked: "****5678-9"
                      severity: "INFO"
                    - id: 123457
                      eventType: "TICKET_ASIGNADO"
                      timestamp: "2024-12-15T10:15:00Z"
                      actor: "system"
                      actorType: "SYSTEM"
                      action: "UPDATE"
                      previousState:
                        status: "EN_ESPERA"
                      newState:
                        status: "ATENDIENDO"
                        assignedAdvisorId: "advisor-001"
                      severity: "INFO"
```

### 4.2 GET /api/health - Health Check

**Descripción:** Endpoint de verificación de salud del sistema.

**Especificación OpenAPI:**
```yaml
/health:
  get:
    tags:
      - Monitoreo
    summary: Health check del sistema
    description: Verifica el estado de salud de todos los componentes
    operationId: healthCheck
    responses:
      '200':
        description: Sistema saludable
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/HealthResponse'
            examples:
              healthy:
                value:
                  status: "UP"
                  timestamp: "2024-12-15T10:30:00Z"
                  components:
                    database:
                      status: "UP"
                      responseTime: "15ms"
                    telegram:
                      status: "UP"
                      responseTime: "120ms"
                    scheduler:
                      status: "UP"
                      lastExecution: "2024-12-15T10:29:00Z"
                  metrics:
                    activeTickets: 45
                    pendingMessages: 3
                    availableAdvisors: 3
      '503':
        description: Sistema no disponible
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/HealthResponse'
            examples:
              unhealthy:
                value:
                  status: "DOWN"
                  timestamp: "2024-12-15T10:30:00Z"
                  components:
                    database:
                      status: "DOWN"
                      error: "Connection timeout"
                    telegram:
                      status: "UP"
                      responseTime: "150ms"
```

---

## 5. Esquemas de Datos (Components)

### 5.1 Request Schemas

```yaml
components:
  schemas:
    TicketRequest:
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
          pattern: '^\+56[0-9]{9}$'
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

    AdvisorStatusRequest:
      type: object
      required:
        - newStatus
      properties:
        newStatus:
          type: string
          enum: [AVAILABLE, OFFLINE]
          description: Nuevo estado del asesor
          example: "AVAILABLE"
        reason:
          type: string
          maxLength: 200
          description: Motivo del cambio de estado
          example: "Inicio de jornada"

    CompleteTicketRequest:
      type: object
      required:
        - ticketNumero
      properties:
        ticketNumero:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          description: Número del ticket a completar
          example: "C05"
        completionNotes:
          type: string
          maxLength: 500
          description: Notas de la atención
          example: "Cliente atendido satisfactoriamente"
        satisfactionRating:
          type: integer
          minimum: 1
          maximum: 5
          description: Calificación de satisfacción (1-5)
          example: 5
```

### 5.2 Response Schemas

```yaml
    TicketResponse:
      type: object
      properties:
        identificador:
          type: string
          format: uuid
          description: UUID único del ticket
          example: "a1b2c3d4-e5f6-7g8h-9i0j-k1l2m3n4o5p6"
        numero:
          type: string
          pattern: '^[CPEG][0-9]{2}$'
          description: Número visible del ticket
          example: "C01"
        positionInQueue:
          type: integer
          minimum: 0
          description: Posición actual en cola
          example: 5
        estimatedWaitMinutes:
          type: integer
          minimum: 0
          description: Tiempo estimado de espera en minutos
          example: 25
        queueType:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
          description: Tipo de cola
          example: "CAJA"
        status:
          type: string
          enum: [EN_ESPERA, PROXIMO, ATENDIENDO, COMPLETADO, CANCELADO, NO_ATENDIDO]
          description: Estado actual del ticket
          example: "EN_ESPERA"
        createdAt:
          type: string
          format: date-time
          description: Fecha y hora de creación
          example: "2024-12-15T10:30:00Z"
        nationalIdMasked:
          type: string
          description: RUT/ID enmascarado para seguridad
          example: "****5678-9"
        assignedAdvisorId:
          type: string
          nullable: true
          description: ID del asesor asignado
          example: null
        assignedModuleNumber:
          type: integer
          nullable: true
          minimum: 1
          maximum: 5
          description: Número de módulo asignado
          example: null

    QueuePositionResponse:
      type: object
      properties:
        numero:
          type: string
          example: "C05"
        positionInQueue:
          type: integer
          example: 5
        estimatedWaitMinutes:
          type: integer
          example: 25
        queueType:
          type: string
          enum: [CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA]
          example: "CAJA"
        status:
          type: string
          enum: [EN_ESPERA, PROXIMO, ATENDIENDO, COMPLETADO]
          example: "EN_ESPERA"
        ticketsAdelante:
          type: integer
          description: Cantidad de tickets adelante en la cola
          example: 4
        createdAt:
          type: string
          format: date-time
          example: "2024-12-15T10:15:00Z"
        nationalIdMasked:
          type: string
          example: "****5678-9"
        assignedModuleNumber:
          type: integer
          nullable: true
          example: null
        assignedAdvisorName:
          type: string
          nullable: true
          example: null
```

### 5.3 Error Schemas

```yaml
    ErrorResponse:
      type: object
      properties:
        error:
          type: string
          description: Código de error
          example: "INTERNAL_SERVER_ERROR"
        message:
          type: string
          description: Mensaje descriptivo del error
          example: "Ha ocurrido un error interno del servidor"
        timestamp:
          type: string
          format: date-time
          example: "2024-12-15T10:30:00Z"
        path:
          type: string
          description: Endpoint donde ocurrió el error
          example: "/api/tickets"

    ValidationErrorResponse:
      type: object
      properties:
        error:
          type: string
          example: "VALIDACION_FALLIDA"
        message:
          type: string
          example: "Datos de entrada inválidos"
        fields:
          type: object
          additionalProperties:
            type: string
          example:
            nationalId: "El RUT/ID es obligatorio"
            telefono: "Formato requerido: +56XXXXXXXXX"
        timestamp:
          type: string
          format: date-time
          example: "2024-12-15T10:30:00Z"

    ConflictErrorResponse:
      type: object
      properties:
        error:
          type: string
          example: "TICKET_ACTIVO_EXISTENTE"
        message:
          type: string
          example: "Ya tienes un ticket activo: P05"
        ticketActivo:
          type: object
          properties:
            numero:
              type: string
              example: "P05"
            positionInQueue:
              type: integer
              example: 3
            estimatedWaitMinutes:
              type: integer
              example: 45
            queueType:
              type: string
              example: "PERSONAL_BANKER"
        timestamp:
          type: string
          format: date-time
          example: "2024-12-15T10:30:00Z"
```

---

## 6. Autenticación y Seguridad

### 6.1 Esquemas de Seguridad

```yaml
components:
  securitySchemes:
    ApiKeyAuth:
      type: apiKey
      in: header
      name: X-API-Key
      description: API Key para endpoints públicos (rate limiting)
    
    BearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT
      description: JWT Token para endpoints administrativos
```

### 6.2 Configuración de Rate Limiting

| Endpoint | Límite | Ventana | Acción |
|----------|--------|---------|--------|
| **POST /api/tickets** | 10 req/min | Por IP | HTTP 429 |
| **GET /api/tickets/\*** | 60 req/min | Por IP | HTTP 429 |
| **GET /api/admin/\*** | 100 req/min | Por token | HTTP 429 |
| **PUT /api/admin/\*** | 30 req/min | Por token | HTTP 429 |

### 6.3 Headers de Seguridad

```yaml
# Headers requeridos en todas las respuestas
headers:
  X-Content-Type-Options:
    description: "nosniff"
  X-Frame-Options:
    description: "DENY"
  X-XSS-Protection:
    description: "1; mode=block"
  Strict-Transport-Security:
    description: "max-age=31536000; includeSubDomains"
  Content-Security-Policy:
    description: "default-src 'self'"
```

---

## 7. Códigos de Estado HTTP

### 7.1 Códigos de Éxito

| Código | Descripción | Uso |
|--------|-------------|-----|
| **200 OK** | Solicitud exitosa | GET requests |
| **201 Created** | Recurso creado | POST /api/tickets |
| **204 No Content** | Operación exitosa sin contenido | PUT/DELETE |

### 7.2 Códigos de Error del Cliente

| Código | Descripción | Uso |
|--------|-------------|-----|
| **400 Bad Request** | Datos inválidos | Validación fallida |
| **401 Unauthorized** | No autenticado | Token faltante/inválido |
| **403 Forbidden** | Sin permisos | Rol insuficiente |
| **404 Not Found** | Recurso no existe | Ticket no encontrado |
| **409 Conflict** | Conflicto de estado | Ticket activo existente |
| **429 Too Many Requests** | Rate limit excedido | Demasiadas solicitudes |

### 7.3 Códigos de Error del Servidor

| Código | Descripción | Uso |
|--------|-------------|-----|
| **500 Internal Server Error** | Error interno | Excepción no controlada |
| **502 Bad Gateway** | Error de servicio externo | Telegram API caído |
| **503 Service Unavailable** | Servicio no disponible | Mantenimiento |
| **504 Gateway Timeout** | Timeout de servicio | Timeout en BD/Telegram |

---

## 8. Ejemplos de Integración

### 8.1 Flujo Completo - Cliente Crea Ticket

```javascript
// 1. Crear ticket
const ticketResponse = await fetch('https://api-ticketero.banco.cl/v1/tickets', {
  method: 'POST',
  headers: {
    'Content-Type': 'application/json',
    'X-API-Key': 'your-api-key'
  },
  body: JSON.stringify({
    nationalId: '12345678-9',
    telefono: '+56912345678',
    branchOffice: 'Sucursal Centro',
    queueType: 'CAJA'
  })
});

const ticket = await ticketResponse.json();
console.log('Ticket creado:', ticket.numero);

// 2. Consultar posición periódicamente
const checkPosition = async () => {
  const positionResponse = await fetch(
    `https://api-ticketero.banco.cl/v1/tickets/${ticket.numero}/position`
  );
  const position = await positionResponse.json();
  
  console.log(`Posición: ${position.positionInQueue}, Tiempo estimado: ${position.estimatedWaitMinutes} min`);
  
  if (position.status === 'ATENDIENDO') {
    console.log(`¡Tu turno! Dirígete al módulo ${position.assignedModuleNumber}`);
    clearInterval(intervalId);
  }
};

const intervalId = setInterval(checkPosition, 30000); // Cada 30 segundos
```

### 8.2 Integración Dashboard - Supervisor

```javascript
// Dashboard en tiempo real con WebSocket
const ws = new WebSocket('wss://api-ticketero.banco.cl/v1/admin/dashboard/realtime');

ws.onmessage = (event) => {
  const update = JSON.parse(event.data);
  
  if (update.eventType === 'DashboardUpdate') {
    // Actualizar métricas en UI
    updateDashboardMetrics(update.updates);
  }
};

// Función para obtener dashboard inicial
const loadDashboard = async () => {
  const response = await fetch('https://api-ticketero.banco.cl/v1/admin/dashboard', {
    headers: {
      'Authorization': 'Bearer ' + jwtToken,
      'Content-Type': 'application/json'
    }
  });
  
  const dashboard = await response.json();
  renderDashboard(dashboard);
};
```

---

## 9. Versionado y Compatibilidad

### 9.1 Estrategia de Versionado

- **Versionado Semántico:** v1.0.0, v1.1.0, v2.0.0
- **URL Versioning:** `/v1/tickets`, `/v2/tickets`
- **Header Versioning:** `Accept: application/vnd.ticketero.v1+json`

### 9.2 Política de Deprecación

| Versión | Estado | Soporte hasta | Notas |
|---------|--------|---------------|-------|
| **v1.0.0** | Actual | 2025-12-31 | Versión inicial |
| **v1.1.0** | Planificada | - | Mejoras menores |
| **v2.0.0** | Futuro | - | Breaking changes |

### 9.3 Changelog API

```yaml
# v1.0.0 (2024-12-15) - Initial Release
- POST /api/tickets - Crear ticket
- GET /api/tickets/{id} - Consultar ticket
- GET /api/tickets/{numero}/position - Posición en cola
- GET /api/admin/dashboard - Dashboard completo
- PUT /api/admin/advisors/{id}/status - Cambiar estado asesor
- POST /api/admin/advisors/{id}/complete-ticket - Completar ticket
- GET /api/audit/ticket/{numero} - Auditoría de ticket
- GET /api/health - Health check
```

---

## 10. Testing y Validación

### 10.1 Colección Postman

```json
{
  "info": {
    "name": "Sistema Ticketero API v1.0.0",
    "description": "Colección completa de endpoints para testing"
  },
  "item": [
    {
      "name": "Crear Ticket - CAJA",
      "request": {
        "method": "POST",
        "header": [
          {
            "key": "Content-Type",
            "value": "application/json"
          }
        ],
        "body": {
          "mode": "raw",
          "raw": "{\n  \"nationalId\": \"12345678-9\",\n  \"telefono\": \"+56912345678\",\n  \"branchOffice\": \"Sucursal Centro\",\n  \"queueType\": \"CAJA\"\n}"
        },
        "url": {
          "raw": "{{baseUrl}}/tickets",
          "host": ["{{baseUrl}}"],
          "path": ["tickets"]
        }
      }
    }
  ],
  "variable": [
    {
      "key": "baseUrl",
      "value": "https://api-ticketero.banco.cl/v1"
    }
  ]
}
```

### 10.2 Tests Automatizados

```javascript
// Ejemplo de test con Jest
describe('POST /api/tickets', () => {
  test('should create ticket successfully', async () => {
    const response = await request(app)
      .post('/api/tickets')
      .send({
        nationalId: '12345678-9',
        telefono: '+56912345678',
        branchOffice: 'Sucursal Centro',
        queueType: 'CAJA'
      })
      .expect(201);

    expect(response.body).toHaveProperty('identificador');
    expect(response.body).toHaveProperty('numero');
    expect(response.body.queueType).toBe('CAJA');
    expect(response.body.status).toBe('EN_ESPERA');
  });

  test('should return 409 for duplicate active ticket', async () => {
    // Crear primer ticket
    await createTicket('12345678-9');
    
    // Intentar crear segundo ticket
    const response = await request(app)
      .post('/api/tickets')
      .send({
        nationalId: '12345678-9',
        telefono: '+56912345678',
        branchOffice: 'Sucursal Centro',
        queueType: 'PERSONAL_BANKER'
      })
      .expect(409);

    expect(response.body.error).toBe('TICKET_ACTIVO_EXISTENTE');
  });
});
```

---

**Documento generado por:** Equipo Multidisciplinario - Rol Arquitecto  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 4 - Implement (Pair Programmer) - analisis_codigo.md