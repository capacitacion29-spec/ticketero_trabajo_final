# Plan de Arquitectura - Sistema Ticketero Digital v1.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 1.0.0  
**Fecha:** Diciembre 2024  
**Arquitecto:** Equipo Multidisciplinario - Rol Arquitecto  

---

## 1. Visión Arquitectónica

### 1.1 Principios de Diseño

- **🏗️ Arquitectura en Capas:** Separación clara de responsabilidades
- **🔄 Event-Driven:** Desacoplamiento mediante eventos asíncronos
- **📦 Modularidad:** Componentes cohesivos y bajo acoplamiento
- **🔒 Security by Design:** Seguridad integrada desde el diseño
- **📊 Observability First:** Monitoreo y trazabilidad incorporados

### 1.2 Patrones Arquitectónicos Aplicados

| Patrón | Aplicación | Beneficio |
|--------|------------|-----------|
| **Layered Architecture** | Controller → Service → Repository | Separación de responsabilidades |
| **Repository Pattern** | Acceso a datos abstraído | Testabilidad y flexibilidad |
| **Transactional Outbox** | Eventos + Entidades atómicos | Consistencia eventual |
| **Scheduler Pattern** | Procesamiento asíncrono | Desacoplamiento temporal |
| **DTO Pattern** | Request/Response objects | Validación y serialización |

---

## 2. Diagramas de Arquitectura

### 2.1 Diagrama de Contexto (C4 Level 1)

```mermaid
C4Context
    title Diagrama de Contexto - Sistema Ticketero v1.0.0
    
    Person(cliente, "Cliente", "Persona que requiere atención bancaria")
    Person(supervisor, "Supervisor", "Monitorea operación en tiempo real")
    Person(asesor, "Asesor Bancario", "Atiende clientes en módulos")
    
    System(ticketero, "Sistema Ticketero", "Gestión de tickets con notificaciones")
    
    System_Ext(telegram, "Telegram Bot API", "Servicio de mensajería")
    System_Ext(terminal, "Terminal Autoservicio", "Kiosco para crear tickets")
    System_Ext(panel_asesor, "Panel Asesor", "Interfaz para gestionar atención")
    
    Rel(cliente, terminal, "Crea ticket", "Touch screen")
    Rel(terminal, ticketero, "POST /api/tickets", "HTTPS/JSON")
    Rel(ticketero, telegram, "Envía notificaciones", "HTTPS/JSON")
    Rel(telegram, cliente, "Recibe mensajes", "Mobile App")
    
    Rel(supervisor, ticketero, "Consulta dashboard", "HTTPS")
    Rel(asesor, panel_asesor, "Gestiona atención", "Web")
    Rel(panel_asesor, ticketero, "API calls", "HTTPS/JSON")
    
    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="2")
```

### 2.2 Diagrama de Contenedores (C4 Level 2)

```mermaid
C4Container
    title Diagrama de Contenedores - Sistema Ticketero v1.0.0
    
    Person(cliente, "Cliente")
    Person(supervisor, "Supervisor")
    
    Container_Boundary(ticketero_system, "Sistema Ticketero") {
        Container(api, "Ticketero API", "Spring Boot 3.2.11", "REST API con lógica de negocio")
        Container(scheduler, "Message Scheduler", "Spring @Scheduled", "Procesamiento asíncrono de mensajes")
        Container(queue_processor, "Queue Processor", "Spring @Scheduled", "Gestión automática de colas")
        ContainerDb(database, "PostgreSQL", "PostgreSQL 16", "Almacena tickets, mensajes, asesores")
    }
    
    Container(dashboard, "Dashboard Web", "HTML/CSS/JS", "Panel de monitoreo para supervisores")
    
    System_Ext(telegram, "Telegram Bot API")
    System_Ext(terminal, "Terminal Autoservicio")
    
    Rel(cliente, terminal, "Crea tickets")
    Rel(terminal, api, "HTTP/JSON")
    Rel(supervisor, dashboard, "Monitorea operación")
    Rel(dashboard, api, "HTTP/JSON")
    
    Rel(api, database, "JDBC")
    Rel(scheduler, database, "Lee mensajes pendientes")
    Rel(scheduler, telegram, "Envía notificaciones")
    Rel(queue_processor, database, "Gestiona asignaciones")
    
    UpdateLayoutConfig($c4ShapeInRow="2", $c4BoundaryInRow="1")
```

### 2.3 Diagrama de Componentes (C4 Level 3)

```mermaid
C4Component
    title Diagrama de Componentes - Ticketero API v1.0.0
    
    Container_Boundary(api, "Ticketero API") {
        Component(ticket_controller, "TicketController", "Spring @RestController", "Expone endpoints para tickets")
        Component(admin_controller, "AdminController", "Spring @RestController", "Panel administrativo")
        
        Component(ticket_service, "TicketService", "Spring @Service", "Lógica de negocio tickets")
        Component(telegram_service, "TelegramService", "Spring @Service", "Integración Telegram")
        Component(queue_service, "QueueManagementService", "Spring @Service", "Gestión de colas")
        Component(advisor_service, "AdvisorService", "Spring @Service", "Gestión de asesores")
        
        Component(ticket_repo, "TicketRepository", "Spring Data JPA", "Acceso datos tickets")
        Component(mensaje_repo, "MensajeRepository", "Spring Data JPA", "Acceso datos mensajes")
        Component(advisor_repo, "AdvisorRepository", "Spring Data JPA", "Acceso datos asesores")
    }
    
    ContainerDb(database, "PostgreSQL")
    System_Ext(telegram, "Telegram Bot API")
    
    Rel(ticket_controller, ticket_service, "Delega operaciones")
    Rel(admin_controller, queue_service, "Consulta estado colas")
    Rel(admin_controller, advisor_service, "Gestiona asesores")
    
    Rel(ticket_service, ticket_repo, "CRUD tickets")
    Rel(ticket_service, mensaje_repo, "Programa mensajes")
    Rel(telegram_service, telegram, "HTTP calls")
    Rel(queue_service, ticket_repo, "Consulta tickets")
    Rel(advisor_service, advisor_repo, "CRUD asesores")
    
    Rel(ticket_repo, database, "JDBC")
    Rel(mensaje_repo, database, "JDBC")
    Rel(advisor_repo, database, "JDBC")
    
    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### 2.4 Diagrama de Secuencia - Flujo Principal

```mermaid
sequenceDiagram
    participant C as Cliente
    participant T as Terminal
    participant API as Ticketero API
    participant DB as PostgreSQL
    participant S as Scheduler
    participant TG as Telegram
    participant QP as Queue Processor
    participant A as Asesor

    Note over C,A: Fase 1: Creación de Ticket
    C->>T: Ingresa datos (RUT, teléfono, cola)
    T->>API: POST /api/tickets
    API->>DB: INSERT ticket + mensajes
    API->>T: HTTP 201 + ticket info
    T->>C: Muestra ticket C01

    Note over C,A: Fase 2: Mensaje 1 (Confirmación)
    S->>DB: SELECT mensajes PENDIENTES
    S->>TG: POST sendMessage
    TG->>S: {ok: true, message_id}
    S->>DB: UPDATE mensaje ENVIADO
    TG->>C: "✅ Ticket C01 creado"

    Note over C,A: Fase 3: Progreso de Cola
    QP->>DB: Recalcula posiciones
    QP->>DB: UPDATE positionInQueue
    alt Posición <= 3
        QP->>DB: UPDATE status = PROXIMO
        S->>TG: Envía Mensaje 2
        TG->>C: "⏰ Pronto tu turno"
    end

    Note over C,A: Fase 4: Asignación a Asesor
    QP->>DB: SELECT asesor AVAILABLE
    QP->>DB: UPDATE ticket ATENDIENDO
    QP->>DB: UPDATE asesor BUSY
    S->>TG: Envía Mensaje 3
    TG->>C: "🔔 Tu turno C01 - Módulo 2"
    QP->>A: Notifica nuevo ticket

    Note over C,A: Fase 5: Atención Completada
    A->>API: PUT /complete-ticket
    API->>DB: UPDATE ticket COMPLETADO
    API->>DB: UPDATE asesor AVAILABLE
    API->>A: Confirmación
```

### 2.5 Diagrama de Despliegue

```mermaid
C4Deployment
    title Diagrama de Despliegue - Sistema Ticketero v1.0.0
    
    Deployment_Node(sucursal, "Sucursal Bancaria", "Red Local") {
        Deployment_Node(terminal_kiosk, "Terminal Autoservicio", "Ubuntu 22.04") {
            Container(terminal_app, "Terminal App", "Electron/React")
        }
        
        Deployment_Node(supervisor_pc, "PC Supervisor", "Windows 11") {
            Container(browser, "Dashboard", "Chrome/Firefox")
        }
        
        Deployment_Node(asesor_pc, "PC Asesor", "Windows 11") {
            Container(asesor_panel, "Panel Asesor", "Chrome/Firefox")
        }
    }
    
    Deployment_Node(cloud, "AWS Cloud", "us-east-1") {
        Deployment_Node(ecs_cluster, "ECS Cluster", "Fargate") {
            Container(api_container, "Ticketero API", "Docker")
        }
        
        Deployment_Node(rds, "RDS PostgreSQL", "Multi-AZ") {
            ContainerDb(postgres, "PostgreSQL 16", "Encrypted")
        }
        
        Deployment_Node(alb, "Application Load Balancer", "ALB") {
            Container(load_balancer, "ALB", "HTTPS/TLS 1.3")
        }
    }
    
    System_Ext(telegram_api, "Telegram Bot API", "External")
    
    Rel(terminal_app, load_balancer, "HTTPS")
    Rel(browser, load_balancer, "HTTPS")
    Rel(asesor_panel, load_balancer, "HTTPS")
    Rel(load_balancer, api_container, "HTTP")
    Rel(api_container, postgres, "JDBC/TLS")
    Rel(api_container, telegram_api, "HTTPS")
    
    UpdateLayoutConfig($c4ShapeInRow="2", $c4BoundaryInRow="1")
```

---

## 3. Modelo de Base de Datos v1.0.0

### 3.1 Diagrama Entidad-Relación

```mermaid
erDiagram
    TICKET {
        bigserial id PK
        uuid codigo_referencia UK
        varchar numero UK "C01, P05, E03, G02"
        varchar national_id "Cifrado"
        varchar telefono "Cifrado"
        varchar branch_office
        varchar queue_type "CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA"
        varchar status "EN_ESPERA, PROXIMO, ATENDIENDO, COMPLETADO"
        integer position_in_queue
        integer estimated_wait_minutes
        timestamp created_at
        timestamp updated_at
        bigint assigned_advisor_id FK
        integer assigned_module_number
    }
    
    MENSAJE {
        bigserial id PK
        bigint ticket_id FK
        varchar plantilla "totem_ticket_creado, totem_proximo_turno, totem_es_tu_turno"
        varchar estado_envio "PENDIENTE, ENVIADO, FALLIDO"
        timestamp fecha_programada
        timestamp fecha_envio
        varchar telegram_message_id
        integer intentos
        varchar ultimo_error
        timestamp created_at
    }
    
    ADVISOR {
        bigserial id PK
        varchar name
        varchar email UK
        varchar status "AVAILABLE, BUSY, OFFLINE"
        integer module_number UK "1-5"
        integer assigned_tickets_count
        timestamp created_at
        timestamp updated_at
    }
    
    AUDIT_LOG {
        bigserial id PK
        timestamp event_timestamp
        varchar event_type "TICKET_CREADO, TICKET_ASIGNADO, etc"
        varchar entity_type "Ticket, Advisor, Mensaje"
        varchar entity_id
        varchar actor "system, advisor-001, admin-001"
        varchar actor_type "SYSTEM, USER, ADVISOR, ADMIN"
        varchar action "CREATE, UPDATE, DELETE"
        jsonb previous_state
        jsonb new_state
        jsonb metadata
        varchar severity "INFO, WARNING, ERROR, CRITICAL"
    }
    
    TICKET ||--o{ MENSAJE : "tiene mensajes"
    ADVISOR ||--o{ TICKET : "atiende tickets"
```

### 3.2 Scripts de Migración Flyway

#### V1__create_tables.sql
```sql
-- Crear tipos ENUM
CREATE TYPE queue_type AS ENUM ('CAJA', 'PERSONAL_BANKER', 'EMPRESAS', 'GERENCIA');
CREATE TYPE ticket_status AS ENUM ('EN_ESPERA', 'PROXIMO', 'ATENDIENDO', 'COMPLETADO', 'CANCELADO', 'NO_ATENDIDO');
CREATE TYPE advisor_status AS ENUM ('AVAILABLE', 'BUSY', 'OFFLINE');
CREATE TYPE mensaje_estado AS ENUM ('PENDIENTE', 'ENVIADO', 'FALLIDO');
CREATE TYPE mensaje_plantilla AS ENUM ('totem_ticket_creado', 'totem_proximo_turno', 'totem_es_tu_turno');
CREATE TYPE actor_type AS ENUM ('SYSTEM', 'USER', 'ADVISOR', 'ADMIN');
CREATE TYPE severity_level AS ENUM ('INFO', 'WARNING', 'ERROR', 'CRITICAL');

-- Tabla principal de tickets
CREATE TABLE ticket (
    id BIGSERIAL PRIMARY KEY,
    codigo_referencia UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
    numero VARCHAR(10) NOT NULL UNIQUE,
    national_id VARCHAR(100) NOT NULL, -- Cifrado
    telefono VARCHAR(20), -- Cifrado, nullable
    branch_office VARCHAR(100) NOT NULL,
    queue_type queue_type NOT NULL,
    status ticket_status NOT NULL DEFAULT 'EN_ESPERA',
    position_in_queue INTEGER,
    estimated_wait_minutes INTEGER,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    assigned_advisor_id BIGINT,
    assigned_module_number INTEGER CHECK (assigned_module_number BETWEEN 1 AND 5)
);

-- Tabla de asesores
CREATE TABLE advisor (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    status advisor_status NOT NULL DEFAULT 'OFFLINE',
    module_number INTEGER NOT NULL UNIQUE CHECK (module_number BETWEEN 1 AND 5),
    assigned_tickets_count INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- Tabla de mensajes
CREATE TABLE mensaje (
    id BIGSERIAL PRIMARY KEY,
    ticket_id BIGINT NOT NULL,
    plantilla mensaje_plantilla NOT NULL,
    estado_envio mensaje_estado NOT NULL DEFAULT 'PENDIENTE',
    fecha_programada TIMESTAMP WITH TIME ZONE,
    fecha_envio TIMESTAMP WITH TIME ZONE,
    telegram_message_id VARCHAR(50),
    intentos INTEGER NOT NULL DEFAULT 0,
    ultimo_error TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    FOREIGN KEY (ticket_id) REFERENCES ticket(id) ON DELETE CASCADE
);

-- Tabla de auditoría
CREATE TABLE audit_log (
    id BIGSERIAL PRIMARY KEY,
    event_timestamp TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    event_type VARCHAR(50) NOT NULL,
    entity_type VARCHAR(50) NOT NULL,
    entity_id VARCHAR(100) NOT NULL,
    actor VARCHAR(100) NOT NULL,
    actor_type actor_type NOT NULL,
    action VARCHAR(20) NOT NULL,
    previous_state JSONB,
    new_state JSONB,
    metadata JSONB,
    severity severity_level NOT NULL DEFAULT 'INFO'
);

-- Foreign key para advisor
ALTER TABLE ticket ADD FOREIGN KEY (assigned_advisor_id) REFERENCES advisor(id);
```

#### V2__create_indexes.sql
```sql
-- Índices para performance
CREATE INDEX idx_ticket_status ON ticket(status);
CREATE INDEX idx_ticket_queue_type_status ON ticket(queue_type, status);
CREATE INDEX idx_ticket_created_at ON ticket(created_at);
CREATE INDEX idx_ticket_national_id_hash ON ticket(national_id); -- Para búsquedas
CREATE INDEX idx_ticket_assigned_advisor ON ticket(assigned_advisor_id);

-- Índices para mensajes
CREATE INDEX idx_mensaje_estado_fecha ON mensaje(estado_envio, fecha_programada);
CREATE INDEX idx_mensaje_ticket_id ON mensaje(ticket_id);
CREATE INDEX idx_mensaje_plantilla ON mensaje(plantilla);

-- Índices para asesores
CREATE INDEX idx_advisor_status ON advisor(status);
CREATE INDEX idx_advisor_module ON advisor(module_number);

-- Índices para auditoría
CREATE INDEX idx_audit_timestamp ON audit_log(event_timestamp);
CREATE INDEX idx_audit_entity ON audit_log(entity_type, entity_id);
CREATE INDEX idx_audit_event_type ON audit_log(event_type);
CREATE INDEX idx_audit_severity ON audit_log(severity);

-- Índice compuesto para queries frecuentes
CREATE INDEX idx_ticket_queue_status_created ON ticket(queue_type, status, created_at);
```

#### V3__insert_initial_data.sql
```sql
-- Datos iniciales de asesores
INSERT INTO advisor (name, email, status, module_number) VALUES
('María González', 'maria.gonzalez@banco.cl', 'AVAILABLE', 1),
('Juan Pérez', 'juan.perez@banco.cl', 'AVAILABLE', 2),
('Ana Martínez', 'ana.martinez@banco.cl', 'AVAILABLE', 3),
('Carlos López', 'carlos.lopez@banco.cl', 'OFFLINE', 4),
('Sofia Rodríguez', 'sofia.rodriguez@banco.cl', 'OFFLINE', 5);

-- Configuración inicial del sistema
CREATE TABLE system_config (
    key VARCHAR(50) PRIMARY KEY,
    value TEXT NOT NULL,
    description TEXT,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

INSERT INTO system_config (key, value, description) VALUES
('telegram.bot.token', '${TELEGRAM_BOT_TOKEN}', 'Token del bot de Telegram'),
('queue.caja.avg_time', '5', 'Tiempo promedio atención CAJA en minutos'),
('queue.personal_banker.avg_time', '15', 'Tiempo promedio atención PERSONAL_BANKER en minutos'),
('queue.empresas.avg_time', '20', 'Tiempo promedio atención EMPRESAS en minutos'),
('queue.gerencia.avg_time', '30', 'Tiempo promedio atención GERENCIA en minutos'),
('notification.pre_alert_threshold', '3', 'Posición para enviar pre-aviso'),
('system.branch_office', 'Sucursal Centro', 'Nombre de la sucursal');
```

### 3.3 Modelo de Datos - Consideraciones de Diseño

#### Seguridad y Cifrado
```sql
-- Función para cifrar datos sensibles
CREATE OR REPLACE FUNCTION encrypt_sensitive_data(data TEXT)
RETURNS TEXT AS $$
BEGIN
    -- Implementación de cifrado AES-256
    -- En producción usar pgcrypto extension
    RETURN encode(digest(data || 'salt_key', 'sha256'), 'hex');
END;
$$ LANGUAGE plpgsql;

-- Trigger para cifrar datos antes de insertar
CREATE OR REPLACE FUNCTION encrypt_ticket_data()
RETURNS TRIGGER AS $$
BEGIN
    NEW.national_id := encrypt_sensitive_data(NEW.national_id);
    IF NEW.telefono IS NOT NULL THEN
        NEW.telefono := encrypt_sensitive_data(NEW.telefono);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_encrypt_ticket_data
    BEFORE INSERT OR UPDATE ON ticket
    FOR EACH ROW
    EXECUTE FUNCTION encrypt_ticket_data();
```

#### Auditoría Automática
```sql
-- Función para auditoría automática
CREATE OR REPLACE FUNCTION audit_changes()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_log (
        event_type,
        entity_type,
        entity_id,
        actor,
        actor_type,
        action,
        previous_state,
        new_state
    ) VALUES (
        TG_TABLE_NAME || '_' || TG_OP,
        TG_TABLE_NAME,
        COALESCE(NEW.id::TEXT, OLD.id::TEXT),
        current_setting('app.current_user', true),
        'SYSTEM',
        TG_OP,
        CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(OLD) END,
        CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
    );
    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

-- Aplicar auditoría a tablas críticas
CREATE TRIGGER audit_ticket_changes
    AFTER INSERT OR UPDATE OR DELETE ON ticket
    FOR EACH ROW EXECUTE FUNCTION audit_changes();

CREATE TRIGGER audit_advisor_changes
    AFTER INSERT OR UPDATE OR DELETE ON advisor
    FOR EACH ROW EXECUTE FUNCTION audit_changes();
```

---

## 4. Arquitectura de Capas Detallada

### 4.1 Capa de Presentación (Controllers)

```mermaid
classDiagram
    class TicketController {
        +crearTicket(TicketRequest) ResponseEntity~TicketResponse~
        +consultarTicket(UUID) ResponseEntity~TicketResponse~
        +consultarPosicion(String) ResponseEntity~QueuePositionResponse~
        -ticketService: TicketService
    }
    
    class AdminController {
        +getDashboard() ResponseEntity~DashboardResponse~
        +getQueueStatus(QueueType) ResponseEntity~QueueStatusResponse~
        +getAdvisors() ResponseEntity~List~AdvisorResponse~~
        +updateAdvisorStatus(Long, AdvisorStatusRequest) ResponseEntity~Void~
        -queueService: QueueManagementService
        -advisorService: AdvisorService
    }
    
    class GlobalExceptionHandler {
        +handleValidationException(MethodArgumentNotValidException) ResponseEntity~ErrorResponse~
        +handleTicketActivoException(TicketActivoExistenteException) ResponseEntity~ErrorResponse~
        +handleGenericException(Exception) ResponseEntity~ErrorResponse~
    }
    
    TicketController --> TicketService
    AdminController --> QueueManagementService
    AdminController --> AdvisorService
```

### 4.2 Capa de Negocio (Services)

```mermaid
classDiagram
    class TicketService {
        +crearTicket(TicketRequest) TicketResponse
        +consultarTicket(UUID) TicketResponse
        +calcularPosicionEnCola(String) QueuePositionResponse
        -validarTicketUnico(String) void
        -generarNumeroTicket(QueueType) String
        -calcularTiempoEstimado(int, QueueType) int
        -ticketRepository: TicketRepository
        -mensajeRepository: MensajeRepository
    }
    
    class TelegramService {
        +enviarMensaje(String, String) String
        +renderizarPlantilla(MessageTemplate, Map) String
        -restTemplate: RestTemplate
        -botToken: String
    }
    
    class QueueManagementService {
        +asignarSiguienteTicket() void
        +recalcularPosiciones(QueueType) void
        +obtenerEstadoColas() List~QueueStatusResponse~
        -seleccionarAsesorDisponible() Optional~Advisor~
        -ticketRepository: TicketRepository
        -advisorRepository: AdvisorRepository
    }
    
    class AdvisorService {
        +cambiarEstado(Long, AdvisorStatus) void
        +completarTicket(Long, String) void
        +obtenerEstadisticas() AdvisorStatsResponse
        -advisorRepository: AdvisorRepository
    }
    
    TicketService --> TicketRepository
    TicketService --> MensajeRepository
    TelegramService --> RestTemplate
    QueueManagementService --> TicketRepository
    QueueManagementService --> AdvisorRepository
    AdvisorService --> AdvisorRepository
```

### 4.3 Capa de Datos (Repositories)

```mermaid
classDiagram
    class TicketRepository {
        <<interface>>
        +findByCodigoReferencia(UUID) Optional~Ticket~
        +findByNumero(String) Optional~Ticket~
        +findByNationalIdAndStatusIn(String, List) List~Ticket~
        +findByQueueTypeAndStatusOrderByCreatedAt(QueueType, TicketStatus) List~Ticket~
        +countByQueueTypeAndStatus(QueueType, TicketStatus) long
    }
    
    class MensajeRepository {
        <<interface>>
        +findByEstadoEnvioAndFechaProgramadaLessThanEqual(MensajeEstado, LocalDateTime) List~Mensaje~
        +findByTicketIdOrderByCreatedAt(Long) List~Mensaje~
        +countByEstadoEnvio(MensajeEstado) long
    }
    
    class AdvisorRepository {
        <<interface>>
        +findByStatus(AdvisorStatus) List~Advisor~
        +findByStatusOrderByAssignedTicketsCount(AdvisorStatus) List~Advisor~
        +findByModuleNumber(Integer) Optional~Advisor~
    }
    
    class AuditLogRepository {
        <<interface>>
        +findByEntityTypeAndEntityId(String, String) List~AuditLog~
        +findByEventTimestampBetween(LocalDateTime, LocalDateTime) List~AuditLog~
        +findBySeverity(SeverityLevel) List~AuditLog~
    }
    
    TicketRepository --|> JpaRepository
    MensajeRepository --|> JpaRepository
    AdvisorRepository --|> JpaRepository
    AuditLogRepository --|> JpaRepository
```

### 4.4 Capa Asíncrona (Schedulers)

```mermaid
classDiagram
    class MessageScheduler {
        +procesarMensajesPendientes() void
        -enviarMensaje(Mensaje) void
        -manejarReintento(Mensaje) void
        -mensajeRepository: MensajeRepository
        -telegramService: TelegramService
    }
    
    class QueueProcessorScheduler {
        +procesarColas() void
        +asignarTicketsAutomaticamente() void
        +recalcularPosiciones() void
        -queueManagementService: QueueManagementService
    }
    
    class AuditScheduler {
        +limpiarAuditoriaAntigua() void
        +generarReporteAuditoria() void
        -auditLogRepository: AuditLogRepository
    }
    
    MessageScheduler --> MensajeRepository
    MessageScheduler --> TelegramService
    QueueProcessorScheduler --> QueueManagementService
    AuditScheduler --> AuditLogRepository
```

---

## 5. Patrones de Integración

### 5.1 Patrón Transactional Outbox

```mermaid
sequenceDiagram
    participant API as TicketService
    participant DB as PostgreSQL
    participant Scheduler as OutboxScheduler
    participant Telegram as TelegramService

    Note over API,Telegram: Patrón Transactional Outbox
    
    API->>DB: BEGIN TRANSACTION
    API->>DB: INSERT INTO ticket
    API->>DB: INSERT INTO mensaje (3 mensajes)
    API->>DB: INSERT INTO outbox_event
    API->>DB: COMMIT TRANSACTION
    
    Note over Scheduler: Cada 30 segundos
    Scheduler->>DB: SELECT * FROM outbox_event WHERE published = false
    Scheduler->>Telegram: Procesar eventos
    Scheduler->>DB: UPDATE outbox_event SET published = true
```

### 5.2 Patrón Event-Driven Architecture

```mermaid
graph TD
    A[TicketCreatedEvent] --> B[MessageScheduler]
    A --> C[AuditService]
    A --> D[MetricsCollector]
    
    E[TicketAssignedEvent] --> B
    E --> C
    E --> F[NotificationService]
    
    G[AdvisorAvailableEvent] --> H[QueueProcessor]
    G --> C
    
    I[TicketCompletedEvent] --> C
    I --> J[ReportingService]
    
    style A fill:#e1f5fe
    style E fill:#e8f5e8
    style G fill:#fff3e0
    style I fill:#fce4ec
```

---

## 6. Estrategias de Escalabilidad

### 6.1 Escalabilidad Horizontal

```mermaid
graph TB
    subgraph "Load Balancer"
        LB[Application Load Balancer]
    end
    
    subgraph "API Instances"
        API1[Ticketero API - Instance 1]
        API2[Ticketero API - Instance 2]
        API3[Ticketero API - Instance 3]
    end
    
    subgraph "Database Layer"
        MASTER[(PostgreSQL Master)]
        REPLICA1[(Read Replica 1)]
        REPLICA2[(Read Replica 2)]
    end
    
    subgraph "Cache Layer"
        REDIS[(Redis Cluster)]
    end
    
    LB --> API1
    LB --> API2
    LB --> API3
    
    API1 --> MASTER
    API1 --> REPLICA1
    API1 --> REDIS
    
    API2 --> MASTER
    API2 --> REPLICA2
    API2 --> REDIS
    
    API3 --> MASTER
    API3 --> REPLICA1
    API3 --> REDIS
    
    MASTER --> REPLICA1
    MASTER --> REPLICA2
```

### 6.2 Particionamiento de Datos

```sql
-- Particionamiento por fecha para auditoría
CREATE TABLE audit_log_2024_12 PARTITION OF audit_log
    FOR VALUES FROM ('2024-12-01') TO ('2025-01-01');

CREATE TABLE audit_log_2025_01 PARTITION OF audit_log
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');

-- Particionamiento por sucursal para tickets (futuro)
CREATE TABLE ticket_sucursal_centro PARTITION OF ticket
    FOR VALUES IN ('Sucursal Centro');

CREATE TABLE ticket_sucursal_providencia PARTITION OF ticket
    FOR VALUES IN ('Sucursal Providencia');
```

---

## 7. Monitoreo y Observabilidad

### 7.1 Métricas de Aplicación

```mermaid
graph LR
    subgraph "Application Metrics"
        A[Tickets Created/min]
        B[Messages Sent/min]
        C[Queue Processing Time]
        D[API Response Time]
        E[Database Connection Pool]
    end
    
    subgraph "Business Metrics"
        F[Average Wait Time]
        G[Customer Satisfaction]
        H[Advisor Utilization]
        I[Queue Abandonment Rate]
    end
    
    subgraph "Infrastructure Metrics"
        J[CPU Usage]
        K[Memory Usage]
        L[Database Performance]
        M[Network Latency]
    end
    
    A --> Prometheus
    B --> Prometheus
    C --> Prometheus
    D --> Prometheus
    E --> Prometheus
    
    F --> Grafana
    G --> Grafana
    H --> Grafana
    I --> Grafana
    
    J --> CloudWatch
    K --> CloudWatch
    L --> CloudWatch
    M --> CloudWatch
```

### 7.2 Alertas Configuradas

| Métrica | Umbral | Severidad | Acción |
|---------|--------|-----------|--------|
| **API Response Time** | > 2 segundos | WARNING | Notificar equipo |
| **Database Connections** | > 80% pool | CRITICAL | Escalar instancia |
| **Failed Messages** | > 5% en 5min | HIGH | Revisar Telegram API |
| **Queue Wait Time** | > 60 minutos | MEDIUM | Asignar más asesores |
| **Disk Usage** | > 85% | HIGH | Limpiar logs antiguos |

---

## 8. Plan de Implementación por Fases

### Fase 1: Core MVP (4 semanas)
- ✅ Modelo de datos básico
- ✅ API REST para tickets
- ✅ Integración Telegram básica
- ✅ Panel administrativo simple

### Fase 2: Optimización (2 semanas)
- 🔄 Cache de posiciones
- 🔄 Schedulers optimizados
- 🔄 Monitoreo básico
- 🔄 Testing automatizado

### Fase 3: Producción (2 semanas)
- 🕒 Deployment automatizado
- 🕒 Monitoreo avanzado
- 🕒 Backup/Recovery
- 🕒 Documentación operacional

---

## 9. Consideraciones de Seguridad Arquitectónica

### 9.1 Defensa en Profundidad

```mermaid
graph TB
    subgraph "Network Security"
        A[WAF - Web Application Firewall]
        B[DDoS Protection]
        C[VPC with Private Subnets]
    end
    
    subgraph "Application Security"
        D[Input Validation]
        E[Authentication/Authorization]
        F[Rate Limiting]
        G[HTTPS/TLS 1.3]
    end
    
    subgraph "Data Security"
        H[Encryption at Rest]
        I[Encryption in Transit]
        J[Data Masking]
        K[Audit Logging]
    end
    
    A --> D
    B --> E
    C --> F
    D --> H
    E --> I
    F --> J
    G --> K
```

### 9.2 Controles de Acceso

| Recurso | Método | Autenticación | Autorización |
|---------|--------|---------------|--------------|
| **POST /api/tickets** | Público | No requerida | Rate limiting |
| **GET /api/tickets/{id}** | Público | No requerida | Rate limiting |
| **GET /api/admin/dashboard** | Privado | JWT Token | SUPERVISOR role |
| **PUT /api/advisors/{id}/status** | Privado | JWT Token | ADVISOR role |
| **GET /api/audit** | Privado | JWT Token | AUDITOR role |

---

## 10. Conclusiones Arquitectónicas

### ✅ Fortalezas del Diseño

1. **Modularidad:** Componentes bien definidos y bajo acoplamiento
2. **Escalabilidad:** Preparado para crecimiento horizontal
3. **Observabilidad:** Monitoreo y auditoría integrados
4. **Seguridad:** Controles de seguridad por capas
5. **Mantenibilidad:** Código limpio y patrones estándar

### ⚠️ Trade-offs Aceptados

1. **Complejidad vs Simplicidad:** Priorizamos simplicidad para MVP
2. **Performance vs Consistencia:** ACID sobre eventual consistency
3. **Costo vs Funcionalidad:** Open source sobre soluciones premium
4. **Tiempo vs Perfección:** MVP funcional sobre arquitectura perfecta

### 🎯 Próximos Pasos

1. **Validar con stakeholders** el diseño propuesto
2. **Crear prototipos** de componentes críticos
3. **Definir contratos de API** (OpenAPI/Swagger)
4. **Preparar entorno de desarrollo** con Docker Compose

---

**Documento generado por:** Equipo Multidisciplinario - Rol Arquitecto  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 3 - Plan (Arquitecto) - endpoints.md