# Plan de Arquitectura - Sistema Ticketero v3.0.0

## 📋 Información del Documento

| Campo | Valor |
|-------|-------|
| **Versión** | 3.0.0 |
| **Fecha** | Diciembre 2024 |
| **Arquitecto** | Equipo Multidisciplinario |
| **Estado** | Diseño Detallado |
| **Tipo** | Microservicios Distribuidos + Event Sourcing + AI/ML |

## 🎯 Arquitectura de Referencia

### Diagrama de Contexto del Sistema

```mermaid
graph TB
    subgraph "External Systems"
        BANK[Banking Core System]
        TEL[Telegram API]
        EMAIL[Email Service]
        SMS[SMS Gateway]
        ML_EXT[External ML APIs]
    end
    
    subgraph "API Gateway Layer"
        KONG[Kong API Gateway]
        AUTH[Auth Service]
        RATE[Rate Limiter]
    end
    
    subgraph "Application Layer"
        TC[Ticket Command Service]
        TQ[Ticket Query Service]
        WM[Worker Management]
        NS[Notification Service]
        AS[Analytics Service]
        ML[ML Prediction Service]
    end
    
    subgraph "Event Streaming"
        KAFKA[Apache Kafka Cluster]
        FLINK[Apache Flink]
    end
    
    subgraph "Data Layer"
        ES[Event Store PostgreSQL]
        MONGO[MongoDB Cluster]
        REDIS[Redis Cluster]
        CLICK[ClickHouse]
        ELASTIC[Elasticsearch]
    end
    
    subgraph "Infrastructure"
        K8S[Kubernetes Cluster]
        ISTIO[Istio Service Mesh]
        PROM[Prometheus]
        GRAF[Grafana]
    end
    
    BANK --> KONG
    TEL --> NS
    EMAIL --> NS
    SMS --> NS
    ML_EXT --> ML
    
    KONG --> AUTH
    KONG --> TC
    KONG --> TQ
    KONG --> WM
    KONG --> AS
    
    TC --> KAFKA
    TQ --> MONGO
    WM --> ES
    NS --> REDIS
    AS --> CLICK
    ML --> ELASTIC
    
    KAFKA --> FLINK
    FLINK --> MONGO
    FLINK --> CLICK
    
    K8S --> ISTIO
    ISTIO --> PROM
    PROM --> GRAF
```

### Arquitectura de Microservicios Detallada

```mermaid
graph TB
    subgraph "Client Layer"
        WEB[Web Application]
        MOBILE[Mobile App]
        API_CLIENT[API Clients]
    end
    
    subgraph "Edge Layer"
        CDN[CloudFront CDN]
        WAF[Web Application Firewall]
        LB[Application Load Balancer]
    end
    
    subgraph "API Gateway"
        KONG[Kong Gateway]
        OAUTH[OAuth2 Server]
        AUTHZ[Authorization Service]
    end
    
    subgraph "Command Services (Write Side)"
        TC[Ticket Command Service<br/>Java 21 + Spring Boot]
        WC[Worker Command Service<br/>Java 21 + Spring Boot]
        NC[Notification Command Service<br/>Node.js + TypeScript]
    end
    
    subgraph "Query Services (Read Side)"
        TQ[Ticket Query Service<br/>Java 21 + Quarkus]
        WQ[Worker Query Service<br/>Java 21 + Quarkus]
        AQ[Analytics Query Service<br/>Scala + Akka]
    end
    
    subgraph "Processing Services"
        ML[ML Prediction Service<br/>Python + FastAPI]
        STREAM[Stream Processor<br/>Apache Flink]
        BATCH[Batch Processor<br/>Apache Spark]
    end
    
    subgraph "Event Backbone"
        KAFKA[Apache Kafka<br/>Multi-Tenant Topics]
        SCHEMA[Schema Registry]
    end
    
    subgraph "Data Stores"
        ES[Event Store<br/>PostgreSQL 16]
        MONGO[Read Models<br/>MongoDB 7.0]
        REDIS[Cache Layer<br/>Redis 7.2]
        CLICK[Analytics DB<br/>ClickHouse]
        ELASTIC[Search Engine<br/>Elasticsearch 8.11]
        S3[Object Storage<br/>AWS S3]
    end
    
    WEB --> CDN
    MOBILE --> CDN
    API_CLIENT --> CDN
    
    CDN --> WAF
    WAF --> LB
    LB --> KONG
    
    KONG --> OAUTH
    KONG --> AUTHZ
    KONG --> TC
    KONG --> TQ
    KONG --> WC
    KONG --> WQ
    KONG --> NC
    KONG --> AQ
    
    TC --> KAFKA
    WC --> KAFKA
    NC --> KAFKA
    
    KAFKA --> TQ
    KAFKA --> WQ
    KAFKA --> AQ
    KAFKA --> ML
    KAFKA --> STREAM
    
    TC --> ES
    TQ --> MONGO
    WQ --> MONGO
    AQ --> CLICK
    ML --> ELASTIC
    
    STREAM --> MONGO
    STREAM --> CLICK
    BATCH --> S3
    
    TC --> REDIS
    TQ --> REDIS
    WQ --> REDIS
```

## 📊 Modelo de Datos Distribuido

### Event Store Schema (PostgreSQL)

```sql
-- Event Store principal con particionado por tenant y fecha
CREATE TABLE event_store (
    id BIGSERIAL,
    stream_id VARCHAR(255) NOT NULL,
    stream_version BIGINT NOT NULL,
    event_type VARCHAR(100) NOT NULL,
    event_data JSONB NOT NULL,
    metadata JSONB DEFAULT '{}',
    tenant_id VARCHAR(100) NOT NULL,
    aggregate_type VARCHAR(50) NOT NULL,
    created_at TIMESTAMP DEFAULT NOW(),
    correlation_id UUID,
    causation_id UUID,
    PRIMARY KEY (id, tenant_id, created_at)
) PARTITION BY RANGE (created_at);

-- Particiones automáticas mensuales
CREATE TABLE event_store_2024_12 PARTITION OF event_store
FOR VALUES FROM ('2024-12-01') TO ('2025-01-01');

CREATE TABLE event_store_2025_01 PARTITION OF event_store
FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');

-- Snapshots para optimización de performance
CREATE TABLE snapshots (
    stream_id VARCHAR(255),
    tenant_id VARCHAR(100),
    aggregate_type VARCHAR(50),
    stream_version BIGINT NOT NULL,
    snapshot_data JSONB NOT NULL,
    compressed_data BYTEA, -- Compresión LZ4
    created_at TIMESTAMP DEFAULT NOW(),
    PRIMARY KEY (stream_id, tenant_id)
);

-- Proyecciones para tracking de estado
CREATE TABLE projections (
    id VARCHAR(255) PRIMARY KEY,
    projection_name VARCHAR(100) NOT NULL,
    tenant_id VARCHAR(100) NOT NULL,
    last_processed_position BIGINT NOT NULL,
    last_processed_event_id BIGINT,
    status VARCHAR(20) DEFAULT 'RUNNING',
    error_message TEXT,
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Índices optimizados para consultas frecuentes
CREATE INDEX CONCURRENTLY idx_event_store_stream 
ON event_store (tenant_id, stream_id, stream_version);

CREATE INDEX CONCURRENTLY idx_event_store_type_time 
ON event_store (tenant_id, event_type, created_at);

CREATE INDEX CONCURRENTLY idx_event_store_correlation 
ON event_store (correlation_id) WHERE correlation_id IS NOT NULL;

CREATE INDEX CONCURRENTLY idx_event_store_aggregate 
ON event_store (tenant_id, aggregate_type, created_at);
```

### Read Models (MongoDB)

```javascript
// Ticket Read Model
db.tickets.createIndex({ 
    "tenantId": 1, 
    "estado": 1, 
    "tipoTicket": 1, 
    "createdAt": -1 
});

db.tickets.createIndex({ 
    "tenantId": 1, 
    "asignadoA": 1, 
    "estado": 1 
});

db.tickets.createIndex({ 
    "tenantId": 1, 
    "numeroTicket": 1 
}, { unique: true });

// Estructura del documento
{
  "_id": ObjectId("..."),
  "tenantId": "bank-abc",
  "ticketId": "uuid-v4",
  "numeroTicket": "TK-2024-123456",
  "tipoTicket": "CONSULTA_GENERAL",
  "estado": "EN_PROCESO",
  "prioridad": 2,
  "descripcion": "Consulta sobre estado de cuenta",
  "clienteInfo": {
    "nombre": "Juan Pérez",
    "telefono": "+1234567890",
    "email": "juan@email.com",
    "documentoId": "12345678"
  },
  "asignadoA": {
    "workerId": "uuid-v4",
    "nombre": "María García",
    "asignadoEn": ISODate("2024-12-01T10:00:00Z")
  },
  "timeline": [
    {
      "evento": "TICKET_CREATED",
      "timestamp": ISODate("2024-12-01T09:30:00Z"),
      "usuario": "system"
    },
    {
      "evento": "TICKET_ASSIGNED",
      "timestamp": ISODate("2024-12-01T10:00:00Z"),
      "usuario": "auto-assignment"
    }
  ],
  "metricas": {
    "tiempoEspera": 1800, // segundos
    "tiempoResolucion": null,
    "satisfaccionCliente": null
  },
  "createdAt": ISODate("2024-12-01T09:30:00Z"),
  "updatedAt": ISODate("2024-12-01T10:00:00Z"),
  "version": 2
}

// Worker Read Model
db.workers.createIndex({ 
    "tenantId": 1, 
    "estado": 1, 
    "tiposCola": 1 
});

db.workers.createIndex({ 
    "tenantId": 1, 
    "workerId": 1 
}, { unique: true });

{
  "_id": ObjectId("..."),
  "tenantId": "bank-abc",
  "workerId": "uuid-v4",
  "nombre": "María García",
  "email": "maria.garcia@bank.com",
  "tiposCola": ["CONSULTA_GENERAL", "RECLAMO"],
  "estado": "DISPONIBLE",
  "capacidadMaxima": 15,
  "ticketsAsignados": 8,
  "metricas": {
    "ticketsResueltos": 1250,
    "tiempoPromedioResolucion": 1800,
    "satisfaccionPromedio": 4.7,
    "eficiencia": 0.92
  },
  "horarioTrabajo": {
    "lunes": { "inicio": "08:00", "fin": "17:00" },
    "martes": { "inicio": "08:00", "fin": "17:00" }
  },
  "ultimaActividad": ISODate("2024-12-01T10:15:00Z"),
  "createdAt": ISODate("2024-11-01T08:00:00Z"),
  "updatedAt": ISODate("2024-12-01T10:15:00Z")
}
```

### Analytics Schema (ClickHouse)

```sql
-- Tabla principal de métricas de tickets
CREATE TABLE ticket_metrics (
    tenant_id String,
    ticket_id String,
    numero_ticket String,
    tipo_ticket Enum8('CONSULTA_GENERAL'=1, 'RECLAMO'=2, 'SOPORTE_TECNICO'=3, 'EMERGENCIA'=4),
    estado Enum8('PENDIENTE'=1, 'EN_PROCESO'=2, 'RESUELTO'=3, 'CANCELADO'=4),
    prioridad UInt8,
    worker_id String,
    created_at DateTime64(3),
    assigned_at Nullable(DateTime64(3)),
    resolved_at Nullable(DateTime64(3)),
    tiempo_espera UInt32, -- segundos
    tiempo_resolucion Nullable(UInt32), -- segundos
    satisfaccion_cliente Nullable(UInt8), -- 1-5
    canal_origen String,
    fecha Date MATERIALIZED toDate(created_at),
    hora UInt8 MATERIALIZED toHour(created_at)
) ENGINE = MergeTree()
PARTITION BY (tenant_id, toYYYYMM(created_at))
ORDER BY (tenant_id, tipo_ticket, created_at)
TTL created_at + INTERVAL 2 YEAR;

-- Tabla de métricas de workers
CREATE TABLE worker_metrics (
    tenant_id String,
    worker_id String,
    nombre String,
    tickets_asignados UInt32,
    tickets_resueltos UInt32,
    tiempo_promedio_resolucion UInt32,
    satisfaccion_promedio Float32,
    eficiencia Float32,
    fecha_snapshot Date,
    timestamp DateTime64(3)
) ENGINE = MergeTree()
PARTITION BY (tenant_id, toYYYYMM(timestamp))
ORDER BY (tenant_id, worker_id, timestamp);

-- Vista materializada para KPIs en tiempo real
CREATE MATERIALIZED VIEW kpi_realtime_mv
TO kpi_realtime
AS SELECT
    tenant_id,
    tipo_ticket,
    estado,
    count() as total_tickets,
    avg(tiempo_espera) as tiempo_espera_promedio,
    avg(tiempo_resolucion) as tiempo_resolucion_promedio,
    avg(satisfaccion_cliente) as satisfaccion_promedio,
    toStartOfHour(created_at) as hora
FROM ticket_metrics
WHERE created_at >= now() - INTERVAL 24 HOUR
GROUP BY tenant_id, tipo_ticket, estado, hora;
```

## 🔧 Patrones de Arquitectura Implementados

### 1. Event Sourcing + CQRS

```mermaid
sequenceDiagram
    participant Client
    participant CommandAPI
    participant EventStore
    participant EventBus
    participant QueryAPI
    participant ReadModel
    
    Client->>CommandAPI: POST /tickets
    CommandAPI->>EventStore: Store TicketCreated Event
    EventStore->>EventBus: Publish Event
    EventBus->>ReadModel: Update Projection
    CommandAPI->>Client: 202 Accepted
    
    Client->>QueryAPI: GET /tickets/{id}
    QueryAPI->>ReadModel: Query Optimized View
    ReadModel->>QueryAPI: Return Data
    QueryAPI->>Client: 200 OK
```

### 2. Saga Pattern para Procesos Distribuidos

```mermaid
stateDiagram-v2
    [*] --> TicketCreated
    TicketCreated --> WorkerAssigned: Auto Assignment
    TicketCreated --> ManualAssignment: Manual Process
    
    WorkerAssigned --> NotificationSent: Send Notification
    ManualAssignment --> WorkerAssigned: Assignment Complete
    
    NotificationSent --> InProgress: Worker Accepts
    NotificationSent --> Reassignment: Worker Rejects
    
    InProgress --> Resolved: Complete Work
    InProgress --> Escalated: Timeout/Issues
    
    Reassignment --> WorkerAssigned: New Assignment
    Escalated --> InProgress: Supervisor Handles
    
    Resolved --> [*]
```

### 3. Circuit Breaker Pattern

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Open: Failure Threshold Exceeded
    Open --> HalfOpen: Timeout Elapsed
    HalfOpen --> Closed: Success
    HalfOpen --> Open: Failure
    
    note right of Open
        Fast Fail Mode
        Return Cached Response
        or Default Value
    end note
    
    note right of HalfOpen
        Limited Requests
        Test Service Health
    end note
```

## 🚀 Estrategias de Escalabilidad

### Horizontal Scaling

| Componente | Estrategia | Métricas de Escalado |
|------------|------------|----------------------|
| **API Gateway** | Auto-scaling basado en RPS | > 1000 RPS |
| **Command Services** | Pod scaling por CPU/Memory | CPU > 70%, Memory > 80% |
| **Query Services** | Read replicas + Caching | Query latency > 100ms |
| **Event Store** | Sharding por tenant_id | > 10GB por shard |
| **MongoDB** | Sharding + Read replicas | > 100GB por shard |
| **Kafka** | Partitioning por tenant | > 1M msgs/hour por partición |
| **Redis** | Cluster mode + Consistent hashing | Memory > 80% |

### Caching Strategy

```mermaid
graph LR
    subgraph "Cache Layers"
        L1[L1: Application Cache<br/>Caffeine - 5min TTL]
        L2[L2: Distributed Cache<br/>Redis - 30min TTL]
        L3[L3: CDN Cache<br/>CloudFront - 24h TTL]
    end
    
    subgraph "Data Sources"
        MONGO[MongoDB]
        CLICK[ClickHouse]
        ES[Event Store]
    end
    
    CLIENT[Client] --> L3
    L3 --> L2
    L2 --> L1
    L1 --> MONGO
    L1 --> CLICK
    L1 --> ES
    
    L3 -.->|Cache Miss| L2
    L2 -.->|Cache Miss| L1
    L1 -.->|Cache Miss| MONGO
```

## 🔒 Seguridad y Compliance

### Modelo de Seguridad Multi-Tenant

```mermaid
graph TB
    subgraph "Security Layers"
        WAF[Web Application Firewall]
        OAUTH[OAuth2 + OIDC]
        RBAC[Role-Based Access Control]
        ABAC[Attribute-Based Access Control]
    end
    
    subgraph "Data Isolation"
        TENANT_A[Tenant A Data]
        TENANT_B[Tenant B Data]
        TENANT_C[Tenant C Data]
    end
    
    subgraph "Audit & Compliance"
        AUDIT[Audit Logs]
        ENCRYPT[Encryption at Rest/Transit]
        BACKUP[Encrypted Backups]
    end
    
    WAF --> OAUTH
    OAUTH --> RBAC
    RBAC --> ABAC
    
    ABAC --> TENANT_A
    ABAC --> TENANT_B
    ABAC --> TENANT_C
    
    TENANT_A --> AUDIT
    TENANT_B --> AUDIT
    TENANT_C --> AUDIT
    
    AUDIT --> ENCRYPT
    ENCRYPT --> BACKUP
```

### Políticas de Acceso

```yaml
# Ejemplo de política RBAC
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: ticket-operator
rules:
- apiGroups: [""]
  resources: ["tickets"]
  verbs: ["get", "list", "create", "update"]
  resourceNames: []
- apiGroups: [""]
  resources: ["workers"]
  verbs: ["get", "list"]
```

## 📊 Observabilidad y Monitoreo

### Métricas Clave (SLIs)

| Métrica | SLI | SLO | Alertas |
|---------|-----|-----|----------|
| **Disponibilidad** | Uptime % | 99.9% | < 99.5% |
| **Latencia P95** | Response time | < 200ms | > 500ms |
| **Throughput** | Requests/sec | > 1000 RPS | < 500 RPS |
| **Error Rate** | Error % | < 0.1% | > 1% |
| **Ticket Resolution** | Time to resolve | < 2 hours | > 4 hours |

### Distributed Tracing

```mermaid
sequenceDiagram
    participant Client
    participant Gateway
    participant TicketService
    participant EventStore
    participant NotificationService
    
    Note over Client,NotificationService: Trace ID: abc-123-def
    
    Client->>Gateway: POST /tickets (span-1)
    Gateway->>TicketService: Forward request (span-2)
    TicketService->>EventStore: Store event (span-3)
    TicketService->>NotificationService: Send notification (span-4)
    NotificationService->>Client: Push notification (span-5)
```

## 🔄 Estrategia de Migración

### Fases de Migración desde v2.0.0

```mermaid
gantt
    title Migración v2.0.0 → v3.0.0
    dateFormat  YYYY-MM-DD
    section Preparación
    Setup Event Store        :prep1, 2024-12-01, 7d
    Deploy Kafka Cluster     :prep2, after prep1, 5d
    
    section Migración Datos
    Historical Data Migration :mig1, after prep2, 14d
    Event Replay             :mig2, after mig1, 7d
    
    section Servicios
    Deploy Command Services  :svc1, after prep2, 10d
    Deploy Query Services    :svc2, after svc1, 7d
    Deploy ML Services       :svc3, after svc2, 5d
    
    section Validación
    Integration Testing      :test1, after mig2, 7d
    Performance Testing      :test2, after test1, 5d
    Go-Live                  :live, after test2, 1d
```

## 📈 Roadmap Técnico

### Q1 2025 - Optimizaciones
- Implementación de GraphQL Federation
- Machine Learning para predicción de carga
- Optimización de consultas ClickHouse

### Q2 2025 - Nuevas Funcionalidades
- Real-time collaboration
- Advanced analytics dashboard
- Mobile-first PWA

### Q3 2025 - Escalabilidad
- Multi-region deployment
- Edge computing integration
- Advanced caching strategies

---

**Documento generado por:** Arquitecto de Software  
**Fecha:** Diciembre 2024  
**Versión:** 3.0.0  
**Estado:** Aprobado para ImplementaciónUInt32), -- segundos
    satisfaccion_cliente Nullable(Float32),
    canal_origen String,
    region String,
    fecha Date MATERIALIZED toDate(created_at)
) ENGINE = MergeTree()
PARTITION BY (tenant_id, toYYYYMM(created_at))
ORDER BY (tenant_id, fecha, created_at)
SETTINGS index_granularity = 8192;

-- Tabla de métricas de workers
CREATE TABLE worker_metrics (
    tenant_id String,
    worker_id String,
    nombre String,
    timestamp DateTime64(3),
    tickets_asignados UInt16,
    tickets_resueltos_dia UInt16,
    tiempo_promedio_resolucion Float32,
    satisfaccion_promedio Float32,
    utilizacion Float32, -- porcentaje de capacidad utilizada
    estado Enum8('DISPONIBLE'=1, 'OCUPADO'=2, 'DESCANSO'=3, 'OFFLINE'=4),
    fecha Date MATERIALIZED toDate(timestamp)
) ENGINE = MergeTree()
PARTITION BY (tenant_id, toYYYYMM(timestamp))
ORDER BY (tenant_id, worker_id, timestamp)
SETTINGS index_granularity = 8192;

-- Vista materializada para métricas en tiempo real
CREATE MATERIALIZED VIEW ticket_metrics_realtime
ENGINE = AggregatingMergeTree()
PARTITION BY toYYYYMMDD(timestamp)
ORDER BY (tenant_id, timestamp)
AS SELECT
    tenant_id,
    toStartOfMinute(created_at) as timestamp,
    count() as tickets_created,
    countIf(estado = 'RESUELTO') as tickets_resolved,
    avg(tiempo_resolucion) as avg_resolution_time,
    quantile(0.95)(tiempo_resolucion) as p95_resolution_time,
    countIf(satisfaccion_cliente >= 4.0) as satisfied_customers
FROM ticket_metrics
GROUP BY tenant_id, timestamp;
```

### Cache Layer (Redis)

```redis
# Estructura de datos para caché distribuido

# Cache de tickets activos por worker
HSET worker:active_tickets:{tenant_id}:{worker_id} {ticket_id} {ticket_data_json}
EXPIRE worker:active_tickets:{tenant_id}:{worker_id} 3600

# Cache de métricas en tiempo real
ZADD metrics:tickets_per_hour:{tenant_id} {timestamp} {count}
EXPIRE metrics:tickets_per_hour:{tenant_id} 86400

# Cache de configuración por tenant
HSET tenant:config:{tenant_id} max_tickets_per_day 100000
HSET tenant:config:{tenant_id} retention_period 2555 # 7 años en días
EXPIRE tenant:config:{tenant_id} 3600

# Cache de sesiones de usuario
SET session:{session_id} {user_data_json} EX 900 # 15 minutos

# Cache de resultados de ML
HSET ml:predictions:{tenant_id} volume_next_hour {prediction_json}
EXPIRE ml:predictions:{tenant_id} 3600

# Rate limiting por API key
INCR rate_limit:{api_key}:{minute} EX 60
```

## 🔄 Event Sourcing Implementation

### Event Types Definition

```typescript
// Definición de tipos de eventos del dominio

// Ticket Domain Events
interface TicketCreated {
  eventType: 'TicketCreated';
  aggregateId: string;
  tenantId: string;
  data: {
    numeroTicket: string;
    tipoTicket: TicketType;
    prioridad: number;
    descripcion: string;
    clienteInfo: ClienteInfo;
    canalOrigen: string;
  };
  metadata: {
    correlationId: string;
    causationId?: string;
    userId: string;
    timestamp: Date;
  };
}

interface TicketAssigned {
  eventType: 'TicketAssigned';
  aggregateId: string;
  tenantId: string;
  data: {
    workerId: string;
    asignadoPor: string;
    algoritmoAsignacion: string;
    scoreAsignacion: number;
  };
  metadata: EventMetadata;
}

interface TicketStatusChanged {
  eventType: 'TicketStatusChanged';
  aggregateId: string;
  tenantId: string;
  data: {
    estadoAnterior: TicketStatus;
    estadoNuevo: TicketStatus;
    razon: string;
    cambiadoPor: string;
  };
  metadata: EventMetadata;
}

// Worker Domain Events
interface WorkerRegistered {
  eventType: 'WorkerRegistered';
  aggregateId: string;
  tenantId: string;
  data: {
    nombre: string;
    email: string;
    tiposCola: TicketType[];
    capacidadMaxima: number;
    horarioTrabajo: HorarioTrabajo;
  };
  metadata: EventMetadata;
}

interface WorkerCapacityChanged {
  eventType: 'WorkerCapacityChanged';
  aggregateId: string;
  tenantId: string;
  data: {
    capacidadAnterior: number;
    capacidadNueva: number;
    razon: string;
  };
  metadata: EventMetadata;
}

// Notification Domain Events
interface NotificationSent {
  eventType: 'NotificationSent';
  aggregateId: string;
  tenantId: string;
  data: {
    destinatario: string;
    canal: NotificationChannel;
    template: string;
    contenido: string;
    estado: NotificationStatus;
  };
  metadata: EventMetadata;
}
```

### Event Store Operations

```java
// Implementación del Event Store en Java

@Service
@Transactional
public class EventStoreService {
    
    @Autowired
    private JdbcTemplate jdbcTemplate;
    
    @Autowired
    private KafkaTemplate<String, Object> kafkaTemplate;
    
    public void appendEvents(String streamId, String tenantId, 
                           List<DomainEvent> events, long expectedVersion) {
        
        // Verificar versión optimista
        Long currentVersion = getCurrentVersion(streamId, tenantId);
        if (currentVersion != expectedVersion) {
            throw new OptimisticConcurrencyException(
                "Expected version " + expectedVersion + 
                " but current version is " + currentVersion);
        }
        
        // Insertar eventos en batch
        String sql = """
            INSERT INTO event_store 
            (stream_id, stream_version, event_type, event_data, 
             metadata, tenant_id, aggregate_type, correlation_id, causation_id)
            VALUES (?, ?, ?, ?::jsonb, ?::jsonb, ?, ?, ?, ?)
            """;
        
        List<Object[]> batchArgs = new ArrayList<>();
        long version = currentVersion;
        
        for (DomainEvent event : events) {
            version++;
            batchArgs.add(new Object[]{
                streamId,
                version,
                event.getEventType(),
                objectMapper.writeValueAsString(event.getData()),
                objectMapper.writeValueAsString(event.getMetadata()),
                tenantId,
                event.getAggregateType(),
                event.getCorrelationId(),
                event.getCausationId()
            });
        }
        
        jdbcTemplate.batchUpdate(sql, batchArgs);
        
        // Publicar eventos a Kafka de forma asíncrona
        publishEventsAsync(events, tenantId);
    }
    
    public List<DomainEvent> getEvents(String streamId, String tenantId, 
                                     long fromVersion) {
        String sql = """
            SELECT event_type, event_data, metadata, stream_version, created_at
            FROM event_store 
            WHERE stream_id = ? AND tenant_id = ? AND stream_version > ?
            ORDER BY stream_version
            """;
        
        return jdbcTemplate.query(sql, 
            new Object[]{streamId, tenantId, fromVersion},
            this::mapRowToEvent);
    }
    
    @Async
    private void publishEventsAsync(List<DomainEvent> events, String tenantId) {
        for (DomainEvent event : events) {
            String topic = getTopicForEventType(event.getEventType());
            String key = tenantId + ":" + event.getAggregateId();
            
            kafkaTemplate.send(topic, key, event)
                .addCallback(
                    result -> log.debug("Event published: {}", event.getEventType()),
                    failure -> log.error("Failed to publish event", failure)
                );
        }
    }
}
```

### CQRS Projection Engine

```java
// Motor de proyecciones para CQRS

@Component
public class ProjectionEngine {
    
    @Autowired
    private MongoTemplate mongoTemplate;
    
    @Autowired
    private RedisTemplate<String, Object> redisTemplate;
    
    @KafkaListener(topics = "ticket-events", groupId = "ticket-projections")
    public void handleTicketEvent(DomainEvent event) {
        try {
            switch (event.getEventType()) {
                case "TicketCreated":
                    handleTicketCreated(event);
                    break;
                case "TicketAssigned":
                    handleTicketAssigned(event);
                    break;
                case "TicketStatusChanged":
                    handleTicketStatusChanged(event);
                    break;
                default:
                    log.warn("Unknown event type: {}", event.getEventType());
            }
            
            updateProjectionCheckpoint(event);
            
        } catch (Exception e) {
            log.error("Error processing event: {}", event, e);
            // Implementar dead letter queue para eventos fallidos
            sendToDeadLetterQueue(event, e);
        }
    }
    
    private void handleTicketCreated(DomainEvent event) {
        TicketReadModel ticket = new TicketReadModel();
        ticket.setTenantId(event.getTenantId());
        ticket.setTicketId(event.getAggregateId());
        
        // Mapear datos del evento
        TicketCreatedData data = event.getData(TicketCreatedData.class);
        ticket.setNumeroTicket(data.getNumeroTicket());
        ticket.setTipoTicket(data.getTipoTicket());
        ticket.setPrioridad(data.getPrioridad());
        ticket.setDescripcion(data.getDescripcion());
        ticket.setClienteInfo(data.getClienteInfo());
        ticket.setEstado(TicketStatus.PENDIENTE);
        ticket.setCreatedAt(event.getMetadata().getTimestamp());
        ticket.setUpdatedAt(event.getMetadata().getTimestamp());
        ticket.setVersion(1);
        
        // Guardar en MongoDB
        mongoTemplate.save(ticket, "tickets");
        
        // Actualizar cache
        String cacheKey = "ticket:" + event.getTenantId() + ":" + event.getAggregateId();
        redisTemplate.opsForValue().set(cacheKey, ticket, Duration.ofHours(1));
        
        // Actualizar métricas en tiempo real
        updateRealTimeMetrics(event.getTenantId(), "ticket_created");
    }
    
    private void handleTicketAssigned(DomainEvent event) {
        Query query = Query.query(
            Criteria.where("tenantId").is(event.getTenantId())
                   .and("ticketId").is(event.getAggregateId())
        );
        
        TicketAssignedData data = event.getData(TicketAssignedData.class);
        
        Update update = new Update()
            .set("asignadoA.workerId", data.getWorkerId())
            .set("asignadoA.asignadoEn", event.getMetadata().getTimestamp())
            .set("estado", TicketStatus.EN_PROCESO)
            .set("updatedAt", event.getMetadata().getTimestamp())
            .inc("version", 1);
        
        mongoTemplate.updateFirst(query, update, "tickets");
        
        // Invalidar cache
        String cacheKey = "ticket:" + event.getTenantId() + ":" + event.getAggregateId();
        redisTemplate.delete(cacheKey);
        
        // Actualizar métricas de worker
        updateWorkerMetrics(event.getTenantId(), data.getWorkerId(), "ticket_assigned");
    }
}
```

## 🚀 Deployment Architecture

### Kubernetes Deployment Strategy

```yaml
# Namespace para el sistema de tickets
apiVersion: v1
kind: Namespace
metadata:
  name: ticket-system-v3
  labels:
    istio-injection: enabled
    monitoring: enabled

---
# ConfigMap para configuración compartida
apiVersion: v1
kind: ConfigMap
metadata:
  name: ticket-system-config
  namespace: ticket-system-v3
data:
  kafka.brokers: "kafka-cluster-kafka-bootstrap.kafka:9092"
  redis.cluster: "redis-cluster.redis:6379"
  mongodb.uri: "mongodb://mongodb-cluster.mongodb:27017"
  elasticsearch.url: "http://elasticsearch-cluster.elasticsearch:9200"
  
---
# Deployment para Ticket Command Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ticket-command-service
  namespace: ticket-system-v3
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 50%
      maxUnavailable: 25%
  selector:
    matchLabels:
      app: ticket-command-service
      version: v3.0.0
  template:
    metadata:
      labels:
        app: ticket-command-service
        version: v3.0.0
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "8080"
        prometheus.io/path: "/actuator/prometheus"
    spec:
      serviceAccountName: ticket-system-sa
      containers:
      - name: ticket-command-service
        image: ticket-system/command-service:3.0.0
        ports:
        - containerPort: 8080
          name: http
        - containerPort: 9090
          name: grpc
        env:
        - name: SPRING_PROFILES_ACTIVE
          value: "kubernetes,production"
        - name: TENANT_ID
          valueFrom:
            fieldRef:
              fieldPath: metadata.annotations['tenant.id']
        envFrom:
        - configMapRef:
            name: ticket-system-config
        - secretRef:
            name: ticket-system-secrets
        resources:
          requests:
            memory: "1Gi"
            cpu: "500m"
          limits:
            memory: "2Gi"
            cpu: "1000m"
        livenessProbe:
          httpGet:
            path: /actuator/health/liveness
            port: 8080
          initialDelaySeconds: 60
          periodSeconds: 30
        readinessProbe:
          httpGet:
            path: /actuator/health/readiness
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
        volumeMounts:
        - name: config-volume
          mountPath: /app/config
        - name: logs-volume
          mountPath: /app/logs
      volumes:
      - name: config-volume
        configMap:
          name: ticket-system-config
      - name: logs-volume
        emptyDir: {}

---
# HorizontalPodAutoscaler para escalado automático
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: ticket-command-service-hpa
  namespace: ticket-system-v3
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: ticket-command-service
  minReplicas: 3
  maxReplicas: 50
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
  - type: Pods
    pods:
      metric:
        name: kafka_consumer_lag
      target:
        type: AverageValue
        averageValue: "100"
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
      - type: Percent
        value: 50
        periodSeconds: 60
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
      - type: Percent
        value: 10
        periodSeconds: 60

---
# Service para exposición interna
apiVersion: v1
kind: Service
metadata:
  name: ticket-command-service
  namespace: ticket-system-v3
  labels:
    app: ticket-command-service
spec:
  selector:
    app: ticket-command-service
  ports:
  - name: http
    port: 80
    targetPort: 8080
  - name: grpc
    port: 9090
    targetPort: 9090
  type: ClusterIP

---
# ServiceMonitor para Prometheus
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: ticket-command-service
  namespace: ticket-system-v3
spec:
  selector:
    matchLabels:
      app: ticket-command-service
  endpoints:
  - port: http
    path: /actuator/prometheus
    interval: 30s
```

### Istio Service Mesh Configuration

```yaml
# VirtualService para routing inteligente
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: ticket-system-vs
  namespace: ticket-system-v3
spec:
  hosts:
  - api.ticketsystem.com
  gateways:
  - ticket-system-gateway
  http:
  - match:
    - uri:
        prefix: /api/v3/tickets
    route:
    - destination:
        host: ticket-command-service
        subset: v3
      weight: 90
    - destination:
        host: ticket-command-service
        subset: canary
      weight: 10
    fault:
      delay:
        percentage:
          value: 0.1
        fixedDelay: 5s
    retries:
      attempts: 3
      perTryTimeout: 2s
  - match:
    - uri:
        prefix: /api/v3/search
    route:
    - destination:
        host: ticket-query-service
        subset: v3
    timeout: 1s

---
# DestinationRule para circuit breaker
apiVersion: networking.istio.io/v1beta1
kind: DestinationRule
metadata:
  name: ticket-command-service-dr
  namespace: ticket-system-v3
spec:
  host: ticket-command-service
  trafficPolicy:
    connectionPool:
      tcp:
        maxConnections: 100
      http:
        http1MaxPendingRequests: 50
        maxRequestsPerConnection: 10
    circuitBreaker:
      consecutiveGatewayErrors: 5
      consecutive5xxErrors: 5
      interval: 30s
      baseEjectionTime: 30s
      maxEjectionPercent: 50
    outlierDetection:
      consecutiveGatewayErrors: 5
      interval: 30s
      baseEjectionTime: 30s
  subsets:
  - name: v3
    labels:
      version: v3.0.0
  - name: canary
    labels:
      version: v3.0.0-canary

---
# AuthorizationPolicy para seguridad
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: ticket-system-authz
  namespace: ticket-system-v3
spec:
  selector:
    matchLabels:
      app: ticket-command-service
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/ticket-system-v3/sa/api-gateway"]
  - to:
    - operation:
        methods: ["GET", "POST", "PUT", "DELETE"]
        paths: ["/api/v3/*"]
  - when:
    - key: request.headers[authorization]
      values: ["Bearer *"]
```

## 📊 Monitoring & Observability

### Prometheus Metrics Configuration

```yaml
# ServiceMonitor para métricas custom
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: ticket-system-metrics
  namespace: ticket-system-v3
spec:
  selector:
    matchLabels:
      monitoring: enabled
  endpoints:
  - port: metrics
    path: /metrics
    interval: 15s
    scrapeTimeout: 10s

---
# PrometheusRule para alertas
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: ticket-system-alerts
  namespace: ticket-system-v3
spec:
  groups:
  - name: ticket-system.rules
    interval: 30s
    rules:
    - alert: HighTicketCreationRate
      expr: rate(tickets_created_total[5m]) > 100
      for: 2m
      labels:
        severity: warning
        service: ticket-system
      annotations:
        summary: "High ticket creation rate detected"
        description: "Ticket creation rate is {{ $value }} tickets/second"
    
    - alert: HighLatency
      expr: histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m])) > 0.1
      for: 1m
      labels:
        severity: critical
        service: ticket-system
      annotations:
        summary: "High latency detected"
        description: "95th percentile latency is {{ $value }}s"
    
    - alert: EventStoreConnectionFailure
      expr: up{job="event-store"} == 0
      for: 30s
      labels:
        severity: critical
        service: event-store
      annotations:
        summary: "Event Store is down"
        description: "Event Store has been down for more than 30 seconds"
    
    - alert: KafkaConsumerLag
      expr: kafka_consumer_lag_sum > 1000
      for: 2m
      labels:
        severity: warning
        service: kafka
      annotations:
        summary: "High Kafka consumer lag"
        description: "Consumer lag is {{ $value }} messages"
```

### Grafana Dashboard Configuration

```json
{
  "dashboard": {
    "id": null,
    "title": "Sistema Ticketero v3.0.0 - Overview",
    "tags": ["ticket-system", "v3.0.0"],
    "timezone": "browser",
    "panels": [
      {
        "id": 1,
        "title": "Tickets Created per Hour",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(tickets_created_total[1h])",
            "legendFormat": "{{tenant_id}}"
          }
        ],
        "yAxes": [
          {
            "label": "Tickets/hour",
            "min": 0
          }
        ],
        "alert": {
          "conditions": [
            {
              "query": {
                "queryType": "",
                "refId": "A"
              },
              "reducer": {
                "type": "last",
                "params": []
              },
              "evaluator": {
                "params": [1000],
                "type": "gt"
              }
            }
          ],
          "executionErrorState": "alerting",
          "for": "5m",
          "frequency": "10s",
          "handler": 1,
          "name": "High Ticket Volume",
          "noDataState": "no_data"
        }
      },
      {
        "id": 2,
        "title": "Response Time Distribution",
        "type": "heatmap",
        "targets": [
          {
            "expr": "rate(http_request_duration_seconds_bucket[5m])",
            "format": "heatmap",
            "legendFormat": "{{le}}"
          }
        ]
      },
      {
        "id": 3,
        "title": "ML Model Accuracy",
        "type": "stat",
        "targets": [
          {
            "expr": "ml_model_accuracy",
            "legendFormat": "{{model_name}}"
          }
        ],
        "fieldConfig": {
          "defaults": {
            "min": 0,
            "max": 1,
            "unit": "percentunit"
          }
        }
      },
      {
        "id": 4,
        "title": "Event Store Performance",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(event_store_operations_total[5m])",
            "legendFormat": "{{operation}}"
          }
        ]
      }
    ],
    "time": {
      "from": "now-1h",
      "to": "now"
    },
    "refresh": "30s"
  }
}
```

---

## ✅ Aprobación del Plan

**Arquitecto**: ✅ Plan de arquitectura detallado y validado  
**Componentes**: 6 microservicios + Event Sourcing + CQRS + AI/ML  
**Infraestructura**: Kubernetes + Istio + Multi-región AWS  
**Próximo Paso**: Fase 4 - Análisis de Código (Programmer)