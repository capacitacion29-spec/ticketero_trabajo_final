# Especificaciones de Endpoints - Sistema Ticketero v3.0.0

## 📋 Información del Documento

| Campo | Valor |
|-------|-------|
| **Versión** | 3.0.0 |
| **Fecha** | Diciembre 2024 |
| **Arquitecto** | Equipo Multidisciplinario |
| **Estado** | Especificación Técnica |
| **Estándar** | OpenAPI 3.0.3 |

## 🌐 API Gateway Configuration

### Base URLs por Ambiente

| Ambiente | Base URL | Descripción |
|----------|----------|-------------|
| **Development** | `https://api-dev.ticketero.com/v3` | Ambiente de desarrollo |
| **Staging** | `https://api-staging.ticketero.com/v3` | Ambiente de pruebas |
| **Production** | `https://api.ticketero.com/v3` | Ambiente productivo |

### Headers Globales Requeridos

```yaml
headers:
  Authorization: "Bearer {jwt_token}"
  X-Tenant-ID: "{tenant_identifier}"
  X-Request-ID: "{uuid_v4}"
  Content-Type: "application/json"
  Accept: "application/json"
```

## 📝 OpenAPI Specification

```yaml
openapi: 3.0.3
info:
  title: Sistema Ticketero API
  description: |
    API REST para gestión de tickets bancarios con arquitectura de microservicios,
    Event Sourcing y capacidades de Machine Learning.
    
    ## Características Principales
    - Multi-tenant con aislamiento de datos
    - Event Sourcing + CQRS
    - Real-time notifications
    - ML-powered predictions
    - Advanced analytics
    
  version: 3.0.0
  contact:
    name: Equipo de Arquitectura
    email: arquitectura@ticketero.com
  license:
    name: Proprietary
    
servers:
  - url: https://api.ticketero.com/v3
    description: Production server
  - url: https://api-staging.ticketero.com/v3
    description: Staging server

security:
  - BearerAuth: []
  - TenantAuth: []

paths:
  # ==========================================
  # COMMAND ENDPOINTS (Write Operations)
  # ==========================================
  
  /tickets:
    post:
      tags:
        - Ticket Commands
      summary: Crear nuevo ticket
      description: |
        Crea un nuevo ticket en el sistema. Utiliza Event Sourcing para 
        garantizar la consistencia y trazabilidad completa.
      operationId: createTicket
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/CreateTicketCommand'
            examples:
              consulta_general:
                summary: Consulta General
                value:
                  tipoTicket: "CONSULTA_GENERAL"
                  descripcion: "Consulta sobre estado de cuenta corriente"
                  prioridad: 2
                  clienteInfo:
                    nombre: "Juan Pérez"
                    telefono: "+56912345678"
                    email: "juan.perez@email.com"
                    documentoId: "12345678-9"
                  canalOrigen: "WEB"
                  metadatos:
                    navegador: "Chrome 120.0"
                    ip: "192.168.1.100"
              reclamo_urgente:
                summary: Reclamo Urgente
                value:
                  tipoTicket: "RECLAMO"
                  descripcion: "Cargo no reconocido en tarjeta de crédito"
                  prioridad: 1
                  clienteInfo:
                    nombre: "María González"
                    telefono: "+56987654321"
                    email: "maria.gonzalez@email.com"
                    documentoId: "98765432-1"
                  canalOrigen: "MOBILE"
                  metadatos:
                    transaccionId: "TXN-2024-001234"
                    monto: 150000
      responses:
        '202':
          description: Ticket creado exitosamente (procesamiento asíncrono)
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/CommandResponse'
              example:
                commandId: "cmd-uuid-v4"
                ticketId: "ticket-uuid-v4"
                numeroTicket: "TK-2024-123456"
                estado: "PENDIENTE"
                estimatedProcessingTime: "PT30S"
                _links:
                  self:
                    href: "/v3/tickets/ticket-uuid-v4"
                  status:
                    href: "/v3/commands/cmd-uuid-v4/status"
        '400':
          $ref: '#/components/responses/BadRequest'
        '401':
          $ref: '#/components/responses/Unauthorized'
        '429':
          $ref: '#/components/responses/RateLimited'

  /tickets/{ticketId}/assign:
    put:
      tags:
        - Ticket Commands
      summary: Asignar ticket a worker
      description: |
        Asigna un ticket específico a un worker disponible. 
        Puede ser asignación manual o automática basada en ML.
      operationId: assignTicket
      parameters:
        - name: ticketId
          in: path
          required: true
          schema:
            type: string
            format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/AssignTicketCommand'
            examples:
              manual_assignment:
                summary: Asignación Manual
                value:
                  workerId: "worker-uuid-v4"
                  tipoAsignacion: "MANUAL"
                  comentario: "Worker especializado en reclamos"
              auto_assignment:
                summary: Asignación Automática
                value:
                  tipoAsignacion: "AUTOMATICA"
                  criterios:
                    - "MENOR_CARGA"
                    - "ESPECIALIDAD"
                    - "DISPONIBILIDAD"
      responses:
        '202':
          description: Asignación procesada
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/CommandResponse'
        '404':
          $ref: '#/components/responses/NotFound'
        '409':
          $ref: '#/components/responses/Conflict'

  /tickets/{ticketId}/resolve:
    put:
      tags:
        - Ticket Commands
      summary: Resolver ticket
      description: Marca un ticket como resuelto con la solución proporcionada
      operationId: resolveTicket
      parameters:
        - name: ticketId
          in: path
          required: true
          schema:
            type: string
            format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/ResolveTicketCommand'
      responses:
        '202':
          description: Resolución procesada
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/CommandResponse'

  # ==========================================
  # QUERY ENDPOINTS (Read Operations)
  # ==========================================
  
  /tickets:
    get:
      tags:
        - Ticket Queries
      summary: Listar tickets
      description: |
        Obtiene una lista paginada de tickets con filtros avanzados.
        Utiliza índices optimizados para consultas rápidas.
      operationId: listTickets
      parameters:
        - name: page
          in: query
          schema:
            type: integer
            minimum: 1
            default: 1
        - name: size
          in: query
          schema:
            type: integer
            minimum: 1
            maximum: 100
            default: 20
        - name: estado
          in: query
          schema:
            type: array
            items:
              $ref: '#/components/schemas/EstadoTicket'
        - name: tipoTicket
          in: query
          schema:
            type: array
            items:
              $ref: '#/components/schemas/TipoTicket'
        - name: asignadoA
          in: query
          schema:
            type: string
            format: uuid
        - name: fechaDesde
          in: query
          schema:
            type: string
            format: date-time
        - name: fechaHasta
          in: query
          schema:
            type: string
            format: date-time
        - name: prioridad
          in: query
          schema:
            type: array
            items:
              type: integer
              minimum: 1
              maximum: 5
        - name: search
          in: query
          description: Búsqueda full-text en descripción y comentarios
          schema:
            type: string
        - name: sort
          in: query
          schema:
            type: array
            items:
              type: string
              enum: 
                - "createdAt:asc"
                - "createdAt:desc"
                - "prioridad:asc"
                - "prioridad:desc"
                - "numeroTicket:asc"
                - "numeroTicket:desc"
            default: ["createdAt:desc"]
      responses:
        '200':
          description: Lista de tickets
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/TicketListResponse'
              example:
                data:
                  - ticketId: "ticket-uuid-1"
                    numeroTicket: "TK-2024-123456"
                    tipoTicket: "CONSULTA_GENERAL"
                    estado: "EN_PROCESO"
                    prioridad: 2
                    descripcion: "Consulta sobre estado de cuenta"
                    clienteInfo:
                      nombre: "Juan Pérez"
                      telefono: "+56912345678"
                    asignadoA:
                      workerId: "worker-uuid-1"
                      nombre: "María García"
                    createdAt: "2024-12-01T10:30:00Z"
                    updatedAt: "2024-12-01T11:00:00Z"
                pagination:
                  page: 1
                  size: 20
                  totalElements: 150
                  totalPages: 8
                  hasNext: true
                  hasPrevious: false
                _links:
                  self:
                    href: "/v3/tickets?page=1&size=20"
                  next:
                    href: "/v3/tickets?page=2&size=20"

  /tickets/{ticketId}:
    get:
      tags:
        - Ticket Queries
      summary: Obtener ticket por ID
      description: |
        Obtiene los detalles completos de un ticket específico,
        incluyendo su timeline completo de eventos.
      operationId: getTicketById
      parameters:
        - name: ticketId
          in: path
          required: true
          schema:
            type: string
            format: uuid
        - name: includeTimeline
          in: query
          description: Incluir timeline completo de eventos
          schema:
            type: boolean
            default: true
        - name: includeMetrics
          in: query
          description: Incluir métricas de performance
          schema:
            type: boolean
            default: false
      responses:
        '200':
          description: Detalles del ticket
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/TicketDetailResponse'
        '404':
          $ref: '#/components/responses/NotFound'

  # ==========================================
  # WORKER ENDPOINTS
  # ==========================================
  
  /workers:
    get:
      tags:
        - Worker Queries
      summary: Listar workers
      description: Obtiene lista de workers con sus métricas de performance
      operationId: listWorkers
      parameters:
        - name: estado
          in: query
          schema:
            type: array
            items:
              $ref: '#/components/schemas/EstadoWorker'
        - name: tiposCola
          in: query
          schema:
            type: array
            items:
              $ref: '#/components/schemas/TipoTicket'
        - name: includeMetrics
          in: query
          schema:
            type: boolean
            default: true
      responses:
        '200':
          description: Lista de workers
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/WorkerListResponse'

    post:
      tags:
        - Worker Commands
      summary: Crear nuevo worker
      description: Registra un nuevo worker en el sistema
      operationId: createWorker
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/CreateWorkerCommand'
      responses:
        '202':
          description: Worker creado
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/CommandResponse'

  /workers/{workerId}:
    get:
      tags:
        - Worker Queries
      summary: Obtener worker por ID
      operationId: getWorkerById
      parameters:
        - name: workerId
          in: path
          required: true
          schema:
            type: string
            format: uuid
      responses:
        '200':
          description: Detalles del worker
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/WorkerDetailResponse'

  # ==========================================
  # ANALYTICS ENDPOINTS
  # ==========================================
  
  /analytics/dashboard:
    get:
      tags:
        - Analytics
      summary: Dashboard de métricas
      description: |
        Obtiene métricas agregadas para el dashboard principal.
        Utiliza ClickHouse para consultas analíticas de alta performance.
      operationId: getDashboardMetrics
      parameters:
        - name: periodo
          in: query
          schema:
            type: string
            enum: ["1h", "24h", "7d", "30d", "90d"]
            default: "24h"
        - name: granularidad
          in: query
          schema:
            type: string
            enum: ["minute", "hour", "day"]
            default: "hour"
      responses:
        '200':
          description: Métricas del dashboard
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/DashboardMetrics'

  /analytics/predictions:
    get:
      tags:
        - Analytics
      summary: Predicciones ML
      description: |
        Obtiene predicciones generadas por modelos de Machine Learning
        para optimización de asignaciones y estimación de tiempos.
      operationId: getPredictions
      parameters:
        - name: tipo
          in: query
          schema:
            type: string
            enum: ["carga_trabajo", "tiempo_resolucion", "satisfaccion"]
        - name: horizonte
          in: query
          schema:
            type: string
            enum: ["1h", "4h", "24h"]
            default: "4h"
      responses:
        '200':
          description: Predicciones ML
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/PredictionsResponse'

  # ==========================================
  # NOTIFICATION ENDPOINTS
  # ==========================================
  
  /notifications/subscribe:
    post:
      tags:
        - Notifications
      summary: Suscribirse a notificaciones
      description: |
        Establece una suscripción WebSocket para recibir notificaciones
        en tiempo real sobre cambios en tickets.
      operationId: subscribeNotifications
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/NotificationSubscription'
      responses:
        '201':
          description: Suscripción creada
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/SubscriptionResponse'

# ==========================================
# COMPONENTS SECTION
# ==========================================

components:
  securitySchemes:
    BearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT
      description: |
        JWT token obtenido del servicio de autenticación.
        Debe incluir claims: sub, tenant_id, roles, permissions
    
    TenantAuth:
      type: apiKey
      in: header
      name: X-Tenant-ID
      description: Identificador único del tenant

  schemas:
    # ==========================================
    # COMMAND SCHEMAS
    # ==========================================
    
    CreateTicketCommand:
      type: object
      required:
        - tipoTicket
        - descripcion
        - clienteInfo
        - canalOrigen
      properties:
        tipoTicket:
          $ref: '#/components/schemas/TipoTicket'
        descripcion:
          type: string
          minLength: 10
          maxLength: 2000
          description: Descripción detallada del problema o consulta
        prioridad:
          type: integer
          minimum: 1
          maximum: 5
          default: 3
          description: Prioridad del ticket (1=Crítica, 5=Baja)
        clienteInfo:
          $ref: '#/components/schemas/ClienteInfo'
        canalOrigen:
          $ref: '#/components/schemas/CanalOrigen'
        metadatos:
          type: object
          additionalProperties: true
          description: Metadatos adicionales específicos del canal
        adjuntos:
          type: array
          items:
            $ref: '#/components/schemas/Adjunto'
          maxItems: 10

    AssignTicketCommand:
      type: object
      required:
        - tipoAsignacion
      properties:
        workerId:
          type: string
          format: uuid
          description: ID del worker (requerido para asignación manual)
        tipoAsignacion:
          type: string
          enum: ["MANUAL", "AUTOMATICA"]
        criterios:
          type: array
          items:
            type: string
            enum: ["MENOR_CARGA", "ESPECIALIDAD", "DISPONIBILIDAD", "PERFORMANCE"]
        comentario:
          type: string
          maxLength: 500

    ResolveTicketCommand:
      type: object
      required:
        - solucion
        - tiempoInvertido
      properties:
        solucion:
          type: string
          minLength: 10
          maxLength: 2000
        tiempoInvertido:
          type: integer
          minimum: 1
          description: Tiempo invertido en minutos
        satisfaccionCliente:
          type: integer
          minimum: 1
          maximum: 5
        requiereSeguimiento:
          type: boolean
          default: false
        adjuntos:
          type: array
          items:
            $ref: '#/components/schemas/Adjunto'

    CreateWorkerCommand:
      type: object
      required:
        - nombre
        - email
        - tiposCola
      properties:
        nombre:
          type: string
          minLength: 2
          maxLength: 100
        email:
          type: string
          format: email
        tiposCola:
          type: array
          items:
            $ref: '#/components/schemas/TipoTicket'
          minItems: 1
        capacidadMaxima:
          type: integer
          minimum: 1
          maximum: 50
          default: 15
        horarioTrabajo:
          $ref: '#/components/schemas/HorarioTrabajo'

    # ==========================================
    # RESPONSE SCHEMAS
    # ==========================================
    
    CommandResponse:
      type: object
      properties:
        commandId:
          type: string
          format: uuid
        ticketId:
          type: string
          format: uuid
        numeroTicket:
          type: string
        estado:
          $ref: '#/components/schemas/EstadoTicket'
        estimatedProcessingTime:
          type: string
          format: duration
          description: Tiempo estimado de procesamiento (ISO 8601)
        _links:
          $ref: '#/components/schemas/HATEOASLinks'

    TicketListResponse:
      type: object
      properties:
        data:
          type: array
          items:
            $ref: '#/components/schemas/TicketSummary'
        pagination:
          $ref: '#/components/schemas/PaginationInfo'
        _links:
          $ref: '#/components/schemas/HATEOASLinks'

    TicketDetailResponse:
      type: object
      properties:
        ticketId:
          type: string
          format: uuid
        numeroTicket:
          type: string
        tipoTicket:
          $ref: '#/components/schemas/TipoTicket'
        estado:
          $ref: '#/components/schemas/EstadoTicket'
        prioridad:
          type: integer
        descripcion:
          type: string
        clienteInfo:
          $ref: '#/components/schemas/ClienteInfo'
        asignadoA:
          $ref: '#/components/schemas/WorkerInfo'
        timeline:
          type: array
          items:
            $ref: '#/components/schemas/EventoTimeline'
        metricas:
          $ref: '#/components/schemas/TicketMetricas'
        adjuntos:
          type: array
          items:
            $ref: '#/components/schemas/Adjunto'
        createdAt:
          type: string
          format: date-time
        updatedAt:
          type: string
          format: date-time
        version:
          type: integer
          description: Versión para control de concurrencia optimista
        _links:
          $ref: '#/components/schemas/HATEOASLinks'

    # ==========================================
    # DOMAIN SCHEMAS
    # ==========================================
    
    TipoTicket:
      type: string
      enum:
        - "CONSULTA_GENERAL"
        - "RECLAMO"
        - "SOPORTE_TECNICO"
        - "EMERGENCIA"
        - "SOLICITUD_PRODUCTO"
        - "CAMBIO_DATOS"
      description: |
        Tipos de ticket disponibles:
        - CONSULTA_GENERAL: Consultas informativas
        - RECLAMO: Reclamos y quejas
        - SOPORTE_TECNICO: Problemas técnicos
        - EMERGENCIA: Situaciones críticas
        - SOLICITUD_PRODUCTO: Solicitudes de productos
        - CAMBIO_DATOS: Cambios de información personal

    EstadoTicket:
      type: string
      enum:
        - "PENDIENTE"
        - "EN_PROCESO"
        - "ESPERANDO_CLIENTE"
        - "ESCALADO"
        - "RESUELTO"
        - "CANCELADO"
        - "CERRADO"

    EstadoWorker:
      type: string
      enum:
        - "DISPONIBLE"
        - "OCUPADO"
        - "AUSENTE"
        - "DESCONECTADO"

    CanalOrigen:
      type: string
      enum:
        - "WEB"
        - "MOBILE"
        - "TELEFONO"
        - "EMAIL"
        - "CHAT"
        - "SUCURSAL"
        - "TELEGRAM"

    ClienteInfo:
      type: object
      required:
        - nombre
        - documentoId
      properties:
        nombre:
          type: string
          minLength: 2
          maxLength: 100
        telefono:
          type: string
          pattern: '^\+[1-9]\d{1,14}$'
          description: Formato E.164
        email:
          type: string
          format: email
        documentoId:
          type: string
          minLength: 7
          maxLength: 20
        tipoDocumento:
          type: string
          enum: ["RUT", "PASAPORTE", "CEDULA"]
          default: "RUT"

    WorkerInfo:
      type: object
      properties:
        workerId:
          type: string
          format: uuid
        nombre:
          type: string
        email:
          type: string
          format: email
        asignadoEn:
          type: string
          format: date-time

    EventoTimeline:
      type: object
      properties:
        eventoId:
          type: string
          format: uuid
        tipo:
          type: string
          enum:
            - "TICKET_CREATED"
            - "TICKET_ASSIGNED"
            - "TICKET_IN_PROGRESS"
            - "TICKET_RESOLVED"
            - "TICKET_CLOSED"
            - "COMMENT_ADDED"
            - "PRIORITY_CHANGED"
            - "ESCALATED"
        descripcion:
          type: string
        usuario:
          type: string
        timestamp:
          type: string
          format: date-time
        metadatos:
          type: object
          additionalProperties: true

    TicketMetricas:
      type: object
      properties:
        tiempoEspera:
          type: integer
          description: Tiempo de espera en segundos
        tiempoResolucion:
          type: integer
          description: Tiempo de resolución en segundos
        satisfaccionCliente:
          type: integer
          minimum: 1
          maximum: 5
        numeroReasignaciones:
          type: integer
        numeroEscalaciones:
          type: integer

    Adjunto:
      type: object
      properties:
        adjuntoId:
          type: string
          format: uuid
        nombre:
          type: string
        tipoMime:
          type: string
        tamaño:
          type: integer
          description: Tamaño en bytes
        url:
          type: string
          format: uri
        uploadedAt:
          type: string
          format: date-time

    HorarioTrabajo:
      type: object
      properties:
        lunes:
          $ref: '#/components/schemas/HorarioDia'
        martes:
          $ref: '#/components/schemas/HorarioDia'
        miercoles:
          $ref: '#/components/schemas/HorarioDia'
        jueves:
          $ref: '#/components/schemas/HorarioDia'
        viernes:
          $ref: '#/components/schemas/HorarioDia'
        sabado:
          $ref: '#/components/schemas/HorarioDia'
        domingo:
          $ref: '#/components/schemas/HorarioDia'

    HorarioDia:
      type: object
      properties:
        activo:
          type: boolean
          default: true
        inicio:
          type: string
          pattern: '^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$'
          example: "08:00"
        fin:
          type: string
          pattern: '^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$'
          example: "17:00"

    # ==========================================
    # UTILITY SCHEMAS
    # ==========================================
    
    PaginationInfo:
      type: object
      properties:
        page:
          type: integer
          minimum: 1
        size:
          type: integer
          minimum: 1
        totalElements:
          type: integer
        totalPages:
          type: integer
        hasNext:
          type: boolean
        hasPrevious:
          type: boolean

    HATEOASLinks:
      type: object
      additionalProperties:
        type: object
        properties:
          href:
            type: string
            format: uri
          method:
            type: string
            enum: ["GET", "POST", "PUT", "DELETE", "PATCH"]
            default: "GET"
          type:
            type: string
            default: "application/json"

    Error:
      type: object
      properties:
        code:
          type: string
        message:
          type: string
        details:
          type: string
        timestamp:
          type: string
          format: date-time
        path:
          type: string
        traceId:
          type: string

  responses:
    BadRequest:
      description: Solicitud inválida
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/Error'
          example:
            code: "VALIDATION_ERROR"
            message: "Los datos proporcionados no son válidos"
            details: "El campo 'descripcion' es requerido y debe tener al menos 10 caracteres"
            timestamp: "2024-12-01T10:30:00Z"
            path: "/v3/tickets"
            traceId: "abc-123-def"

    Unauthorized:
      description: No autorizado
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/Error'
          example:
            code: "UNAUTHORIZED"
            message: "Token de acceso inválido o expirado"
            timestamp: "2024-12-01T10:30:00Z"
            path: "/v3/tickets"
            traceId: "abc-123-def"

    NotFound:
      description: Recurso no encontrado
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/Error'
          example:
            code: "RESOURCE_NOT_FOUND"
            message: "El ticket solicitado no existe"
            timestamp: "2024-12-01T10:30:00Z"
            path: "/v3/tickets/non-existent-id"
            traceId: "abc-123-def"

    Conflict:
      description: Conflicto de estado
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/Error'
          example:
            code: "STATE_CONFLICT"
            message: "El ticket ya está asignado a otro worker"
            timestamp: "2024-12-01T10:30:00Z"
            path: "/v3/tickets/ticket-id/assign"
            traceId: "abc-123-def"

    RateLimited:
      description: Límite de velocidad excedido
      headers:
        X-RateLimit-Limit:
          schema:
            type: integer
          description: Límite de requests por ventana de tiempo
        X-RateLimit-Remaining:
          schema:
            type: integer
          description: Requests restantes en la ventana actual
        X-RateLimit-Reset:
          schema:
            type: integer
          description: Timestamp cuando se resetea el límite
      content:
        application/json:
          schema:
            $ref: '#/components/schemas/Error'
          example:
            code: "RATE_LIMIT_EXCEEDED"
            message: "Demasiadas solicitudes. Intente nuevamente en 60 segundos"
            timestamp: "2024-12-01T10:30:00Z"
            path: "/v3/tickets"
            traceId: "abc-123-def"
```

## 🔄 WebSocket Endpoints

### Real-time Notifications

```yaml
# WebSocket Connection
ws://api.ticketero.com/v3/ws/notifications

# Authentication
Authorization: Bearer {jwt_token}
X-Tenant-ID: {tenant_id}

# Message Types
message_types:
  - ticket_created
  - ticket_assigned
  - ticket_updated
  - ticket_resolved
  - worker_status_changed
  - system_alert

# Example Messages
ticket_updated:
  type: "ticket_updated"
  ticketId: "uuid-v4"
  changes:
    estado: 
      from: "PENDIENTE"
      to: "EN_PROCESO"
    asignadoA:
      workerId: "worker-uuid"
      nombre: "María García"
  timestamp: "2024-12-01T10:30:00Z"
```

## 📊 Rate Limiting

| Endpoint Category | Límite | Ventana | Burst |
|-------------------|--------|---------|-------|
| **Authentication** | 10 req/min | 1 min | 5 |
| **Command Operations** | 100 req/min | 1 min | 20 |
| **Query Operations** | 1000 req/min | 1 min | 100 |
| **Analytics** | 60 req/min | 1 min | 10 |
| **WebSocket** | 1 connection | - | - |

## 🔐 Seguridad

### JWT Token Structure

```json
{
  "header": {
    "alg": "RS256",
    "typ": "JWT",
    "kid": "key-id-2024"
  },
  "payload": {
    "sub": "user-uuid-v4",
    "tenant_id": "bank-abc",
    "roles": ["AGENT", "SUPERVISOR"],
    "permissions": [
      "tickets:read",
      "tickets:create",
      "tickets:assign",
      "workers:read"
    ],
    "iat": 1701432000,
    "exp": 1701435600,
    "iss": "https://auth.ticketero.com",
    "aud": "https://api.ticketero.com"
  }
}
```

### Scopes y Permisos

| Scope | Descripción | Endpoints |
|-------|-------------|-----------|
| **tickets:read** | Leer tickets | GET /tickets, GET /tickets/{id} |
| **tickets:create** | Crear tickets | POST /tickets |
| **tickets:assign** | Asignar tickets | PUT /tickets/{id}/assign |
| **tickets:resolve** | Resolver tickets | PUT /tickets/{id}/resolve |
| **workers:read** | Leer workers | GET /workers |
| **workers:manage** | Gestionar workers | POST /workers, PUT /workers/{id} |
| **analytics:read** | Ver analytics | GET /analytics/* |
| **admin:all** | Acceso completo | Todos los endpoints |

---

**Documento generado por:** Arquitecto de Software  
**Fecha:** Diciembre 2024  
**Versión:** 3.0.0  
**Estado:** Especificación Técnica Aprobada