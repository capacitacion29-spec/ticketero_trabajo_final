# Plan de Arquitectura Detallado - Sistema Ticketero v2.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 2.0.0  
**Fecha:** Diciembre 2024  
**Arquitecto:** Equipo Multidisciplinario - Rol Arquitecto  

---

## 1. Arquitectura de Componentes v2.0.0

### 1.1 Diagrama de Arquitectura Completa

```mermaid
graph TB
    subgraph "Presentation Layer"
        A[Terminal Autoservicio]
        B[Panel Admin Web]
        C[Telegram Bot Client]
        D[Prometheus/Grafana]
    end
    
    subgraph "API Gateway Layer"
        E[Load Balancer]
        F[Rate Limiter]
        G[CORS Handler]
    end
    
    subgraph "Application Layer"
        H[Ticket Controller]
        I[Admin Controller]
        J[Worker Controller]
        K[Metrics Controller]
    end
    
    subgraph "Business Logic Layer"
        L[Ticket Service]
        M[Outbox Service]
        N[Worker Manager]
        O[Telegram Service]
        P[Metrics Service]
    end
    
    subgraph "Data Access Layer"
        Q[Ticket Repository]
        R[Outbox Repository]
        S[Worker Repository]
        T[Advisor Repository]
    end
    
    subgraph "Infrastructure Layer"
        U[PostgreSQL Cluster]
        V[RabbitMQ Cluster]
        W[Redis Cache]
        X[Prometheus TSDB]
    end
    
    subgraph "External Services"
        Y[Telegram API]
        Z[Alert Manager]
    end
    
    A --> E
    B --> E
    E --> F
    F --> G
    G --> H
    G --> I
    G --> J
    G --> K
    
    H --> L
    I --> L
    J --> N
    K --> P
    
    L --> M
    L --> Q
    M --> R
    N --> S
    O --> Y
    P --> X
    
    Q --> U
    R --> U
    S --> U
    T --> U
    
    M --> V
    N --> V
    P --> W
    
    C --> Y
    D --> X
    Z --> Y
    
    style L fill:#e1f5fe
    style M fill:#f3e5f5
    style N fill:#e8f5e8
    style O fill:#fff3e0
```

### 1.2 Patrón Transactional Outbox Detallado

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant TicketService
    participant OutboxService
    participant DB
    participant WorkerPool
    participant RabbitMQ
    participant Telegram
    
    Client->>API: POST /api/tickets
    API->>TicketService: createTicket(request)
    
    Note over TicketService,DB: Transacción ACID
    TicketService->>DB: BEGIN TRANSACTION
    TicketService->>DB: INSERT INTO tickets
    TicketService->>OutboxService: createEvents(ticketId, events[])
    OutboxService->>DB: INSERT INTO outbox_events (3 events)
    TicketService->>DB: COMMIT TRANSACTION
    
    TicketService->>API: TicketResponse
    API->>Client: 201 Created
    
    Note over WorkerPool,Telegram: Procesamiento Asíncrono
    loop Every 5 seconds
        WorkerPool->>DB: SELECT * FROM outbox_events WHERE status='PENDING'
        WorkerPool->>DB: UPDATE status='PROCESSING' WHERE id IN (...)
        
        par Worker 1
            WorkerPool->>Telegram: sendMessage(event1)
            alt Success
                WorkerPool->>DB: UPDATE status='COMPLETED'
            else Failure
                WorkerPool->>DB: UPDATE status='FAILED', retry_count++
            end
        and Worker 2
            WorkerPool->>Telegram: sendMessage(event2)
        and Worker 3
            WorkerPool->>Telegram: sendMessage(event3)
        end
    end
```

---

## 2. Modelo de Datos Evolucionado v2.0.0

### 2.1 Diagrama Entidad-Relación

```mermaid
erDiagram
    TICKETS {
        uuid identificador PK
        varchar numero UK
        varchar national_id
        varchar telefono
        varchar branch_office
        varchar queue_type
        varchar status
        integer position_in_queue
        integer estimated_wait_minutes
        varchar assigned_advisor_id FK
        integer assigned_module_number
        timestamp created_at
        timestamp updated_at
    }
    
    ADVISORS {
        varchar advisor_id PK
        varchar nombre
        integer module_number UK
        varchar status
        integer assigned_tickets_count
        timestamp last_heartbeat
        timestamp created_at
        timestamp updated_at
    }
    
    OUTBOX_EVENTS {
        bigint id PK
        uuid aggregate_id FK
        varchar event_type
        jsonb payload
        varchar status
        integer retry_count
        timestamp scheduled_at
        timestamp processed_at
        varchar worker_id
        text error_message
        timestamp created_at
    }
    
    WORKERS {
        varchar worker_id PK
        varchar status
        timestamp last_heartbeat
        integer messages_processed
        integer error_count
        jsonb configuration
        timestamp created_at
        timestamp updated_at
    }
    
    TELEGRAM_MESSAGES {
        bigint id PK
        uuid ticket_identificador FK
        varchar plantilla
        varchar estado_envio
        timestamp fecha_programada
        timestamp fecha_enviado
        bigint telegram_message_id
        integer numero_intento
        text ultimo_error
        varchar worker_id FK
        timestamp created_at
    }
    
    AUDIT_EVENTS {
        bigint id PK
        varchar entity_type
        varchar entity_id
        varchar event_type
        varchar actor
        jsonb previous_state
        jsonb new_state
        varchar severity
        timestamp created_at
    }
    
    TICKETS ||--o{ OUTBOX_EVENTS : "generates"
    TICKETS }o--|| ADVISORS : "assigned_to"
    TICKETS ||--o{ TELEGRAM_MESSAGES : "triggers"
    WORKERS ||--o{ OUTBOX_EVENTS : "processes"
    WORKERS ||--o{ TELEGRAM_MESSAGES : "sends"
```

### 2.2 Scripts de Migración Flyway

#### V2_1__Create_Outbox_Events_Table.sql
```sql
-- Tabla para patrón Transactional Outbox
CREATE TABLE outbox_events (
    id BIGSERIAL PRIMARY KEY,
    aggregate_id UUID NOT NULL,
    event_type VARCHAR(50) NOT NULL,
    payload JSONB NOT NULL,
    status VARCHAR(20) DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED', 'DEAD_LETTER')),
    retry_count INTEGER DEFAULT 0,
    scheduled_at TIMESTAMP DEFAULT NOW(),
    processed_at TIMESTAMP,
    worker_id VARCHAR(50),
    error_message TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Índices para performance
CREATE INDEX idx_outbox_status_scheduled ON outbox_events(status, scheduled_at) 
WHERE status IN ('PENDING', 'FAILED');

CREATE INDEX idx_outbox_aggregate ON outbox_events(aggregate_id);
CREATE INDEX idx_outbox_worker ON outbox_events(worker_id);
CREATE INDEX idx_outbox_event_type ON outbox_events(event_type);

-- Foreign key constraint
ALTER TABLE outbox_events 
ADD CONSTRAINT fk_outbox_aggregate 
FOREIGN KEY (aggregate_id) REFERENCES tickets(identificador) ON DELETE CASCADE;
```

#### V2_2__Create_Workers_Table.sql
```sql
-- Tabla para gestión de workers
CREATE TABLE workers (
    worker_id VARCHAR(50) PRIMARY KEY,
    status VARCHAR(20) DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'INACTIVE', 'DEAD', 'RESTARTING')),
    last_heartbeat TIMESTAMP DEFAULT NOW(),
    messages_processed INTEGER DEFAULT 0,
    error_count INTEGER DEFAULT 0,
    configuration JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Índices
CREATE INDEX idx_workers_status ON workers(status);
CREATE INDEX idx_workers_heartbeat ON workers(last_heartbeat);

-- Trigger para updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_workers_updated_at 
BEFORE UPDATE ON workers 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
```

#### V2_3__Create_Audit_Events_Table.sql
```sql
-- Tabla para auditoría completa
CREATE TABLE audit_events (
    id BIGSERIAL PRIMARY KEY,
    entity_type VARCHAR(50) NOT NULL,
    entity_id VARCHAR(100) NOT NULL,
    event_type VARCHAR(50) NOT NULL,
    actor VARCHAR(100) NOT NULL,
    previous_state JSONB,
    new_state JSONB,
    severity VARCHAR(20) DEFAULT 'INFO' CHECK (severity IN ('INFO', 'WARNING', 'ERROR', 'CRITICAL')),
    created_at TIMESTAMP DEFAULT NOW()
);

-- Índices para consultas de auditoría
CREATE INDEX idx_audit_entity ON audit_events(entity_type, entity_id);
CREATE INDEX idx_audit_event_type ON audit_events(event_type);
CREATE INDEX idx_audit_created_at ON audit_events(created_at);
CREATE INDEX idx_audit_severity ON audit_events(severity);
```

#### V2_4__Enhance_Existing_Tables.sql
```sql
-- Mejoras a tabla tickets
ALTER TABLE tickets ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP DEFAULT NOW();
CREATE TRIGGER update_tickets_updated_at 
BEFORE UPDATE ON tickets 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Mejoras a tabla advisors
ALTER TABLE advisors ADD COLUMN IF NOT EXISTS last_heartbeat TIMESTAMP DEFAULT NOW();
ALTER TABLE advisors ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP DEFAULT NOW();
CREATE TRIGGER update_advisors_updated_at 
BEFORE UPDATE ON advisors 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Mejoras a tabla telegram_messages
ALTER TABLE telegram_messages ADD COLUMN IF NOT EXISTS worker_id VARCHAR(50);
ALTER TABLE telegram_messages ADD CONSTRAINT fk_telegram_worker 
FOREIGN KEY (worker_id) REFERENCES workers(worker_id);

-- Índices adicionales para performance
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_tickets_status_queue ON tickets(status, queue_type);
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_tickets_advisor ON tickets(assigned_advisor_id) WHERE assigned_advisor_id IS NOT NULL;
```

---

## 3. Configuración de Infraestructura

### 3.1 Configuración PostgreSQL Optimizada

```yaml
# postgresql.conf optimizations
# Connection Settings
max_connections = 100
shared_buffers = 256MB
effective_cache_size = 1GB
work_mem = 4MB
maintenance_work_mem = 64MB

# Write-Ahead Logging
wal_buffers = 16MB
checkpoint_completion_target = 0.9
wal_writer_delay = 200ms

# Query Planner
random_page_cost = 1.1
effective_io_concurrency = 200

# Logging
log_statement = 'mod'
log_duration = on
log_min_duration_statement = 1000
```

### 3.2 Configuración RabbitMQ

```yaml
# rabbitmq.conf
# Memory and Disk
vm_memory_high_watermark.relative = 0.6
disk_free_limit.relative = 2.0

# Clustering
cluster_formation.peer_discovery_backend = rabbit_peer_discovery_classic_config
cluster_formation.classic_config.nodes.1 = rabbit@rabbitmq-1
cluster_formation.classic_config.nodes.2 = rabbit@rabbitmq-2

# Management
management.tcp.port = 15672
management.tcp.ip = 0.0.0.0

# Policies for HA
# Set via management API:
# rabbitmqctl set_policy ha-all ".*" '{"ha-mode":"all","ha-sync-mode":"automatic"}'
```

### 3.3 Configuración Spring Boot v2.0.0

```yaml
# application-prod.yml
spring:
  datasource:
    hikari:
      maximum-pool-size: 20
      minimum-idle: 5
      connection-timeout: 30000
      idle-timeout: 600000
      max-lifetime: 1800000
      leak-detection-threshold: 60000
  
  rabbitmq:
    listener:
      simple:
        concurrency: 3
        max-concurrency: 12
        prefetch: 1
        acknowledge-mode: manual
        retry:
          enabled: false
        default-requeue-rejected: true
    
    # Connection pooling
    cache:
      connection:
        mode: connection
        size: 10
      channel:
        size: 25
        checkout-timeout: 5000

# Custom application properties
app:
  workers:
    pool-size: 12
    batch-size: 10
    heartbeat-interval: 30s
    recovery-timeout: 120s
    max-retries: 3
    backoff-multiplier: 2
  
  outbox:
    batch-size: 50
    processing-interval: 5s
    cleanup-interval: 1h
    retention-days: 7
  
  metrics:
    enabled: true
    export-interval: 30s
    custom-tags:
      environment: production
      version: 2.0.0

# Circuit Breaker Configuration
resilience4j:
  circuitbreaker:
    instances:
      telegram-api:
        failure-rate-threshold: 50
        wait-duration-in-open-state: 30s
        sliding-window-size: 10
        minimum-number-of-calls: 5
        permitted-number-of-calls-in-half-open-state: 3
  
  retry:
    instances:
      telegram-api:
        max-attempts: 3
        wait-duration: 1s
        exponential-backoff-multiplier: 2
        retry-exceptions:
          - java.net.SocketTimeoutException
          - java.net.ConnectException
  
  timelimiter:
    instances:
      telegram-api:
        timeout-duration: 10s
```

---

## 4. Arquitectura de Workers y Procesamiento

### 4.1 Diagrama de Workers Pool

```mermaid
graph TB
    subgraph "Worker Pool Manager"
        A[Worker Pool Manager]
        B[Heartbeat Monitor]
        C[Auto Recovery Service]
    end
    
    subgraph "Worker Instances"
        D[Worker-1<br/>CAJA Queue]
        E[Worker-2<br/>PERSONAL_BANKER Queue]
        F[Worker-3<br/>EMPRESAS Queue]
        G[Worker-4<br/>GERENCIA Queue]
        H[Worker-5<br/>Outbox Processor]
        I[Worker-6<br/>Outbox Processor]
    end
    
    subgraph "Message Queues"
        J[caja-queue]
        K[personal-banker-queue]
        L[empresas-queue]
        M[gerencia-queue]
        N[outbox-events-queue]
    end
    
    subgraph "Data Layer"
        O[PostgreSQL]
        P[Outbox Events Table]
        Q[Workers Table]
    end
    
    A --> B
    A --> C
    B --> D
    B --> E
    B --> F
    B --> G
    B --> H
    B --> I
    
    D --> J
    E --> K
    F --> L
    G --> M
    H --> N
    I --> N
    
    D --> O
    E --> O
    F --> O
    G --> O
    H --> P
    I --> P
    
    B --> Q
    C --> Q
    
    style A fill:#e1f5fe
    style B fill:#f3e5f5
    style C fill:#e8f5e8
```

### 4.2 Configuración de Colas RabbitMQ

```java
@Configuration
@EnableRabbit
public class RabbitMQConfig {
    
    public static final String EXCHANGE = "ticketero-exchange";
    
    // Colas por tipo de ticket
    public static final String CAJA_QUEUE = "caja-queue";
    public static final String PERSONAL_BANKER_QUEUE = "personal-banker-queue";
    public static final String EMPRESAS_QUEUE = "empresas-queue";
    public static final String GERENCIA_QUEUE = "gerencia-queue";
    
    // Cola para eventos outbox
    public static final String OUTBOX_QUEUE = "outbox-events-queue";
    
    @Bean
    public TopicExchange ticketeroExchange() {
        return ExchangeBuilder.topicExchange(EXCHANGE)
                .durable(true)
                .build();
    }
    
    @Bean
    public Queue cajaQueue() {
        return QueueBuilder.durable(CAJA_QUEUE)
                .withArgument("x-dead-letter-exchange", EXCHANGE + "-dlx")
                .withArgument("x-dead-letter-routing-key", "dlq.caja")
                .build();
    }
    
    @Bean
    public Queue outboxQueue() {
        return QueueBuilder.durable(OUTBOX_QUEUE)
                .withArgument("x-max-priority", 10)
                .build();
    }
    
    // Bindings
    @Bean
    public Binding cajaBinding() {
        return BindingBuilder.bind(cajaQueue())
                .to(ticketeroExchange())
                .with("ticket.caja.*");
    }
    
    @Bean
    public Binding outboxBinding() {
        return BindingBuilder.bind(outboxQueue())
                .to(ticketeroExchange())
                .with("outbox.*");
    }
}
```

---

## 5. Métricas y Observabilidad

### 5.1 Métricas Prometheus Personalizadas

```java
@Component
public class TicketeroMetrics {
    
    // Contadores
    private final Counter ticketsCreated = Counter.builder("tickets_created_total")
            .description("Total number of tickets created")
            .tag("queue_type", "")
            .register(Metrics.globalRegistry);
    
    private final Counter messagesProcessed = Counter.builder("messages_processed_total")
            .description("Total messages processed by workers")
            .tag("worker_id", "")
            .tag("status", "")
            .register(Metrics.globalRegistry);
    
    // Gauges
    private final AtomicInteger activeWorkers = new AtomicInteger(0);
    private final Gauge workersGauge = Gauge.builder("workers_active")
            .description("Number of active workers")
            .register(Metrics.globalRegistry, activeWorkers, AtomicInteger::get);
    
    private final AtomicInteger pendingOutboxEvents = new AtomicInteger(0);
    private final Gauge outboxGauge = Gauge.builder("outbox_events_pending")
            .description("Number of pending outbox events")
            .register(Metrics.globalRegistry, pendingOutboxEvents, AtomicInteger::get);
    
    // Timers
    private final Timer apiResponseTime = Timer.builder("api_response_time")
            .description("API response time")
            .tag("endpoint", "")
            .register(Metrics.globalRegistry);
    
    private final Timer messageProcessingTime = Timer.builder("message_processing_duration")
            .description("Time spent processing messages")
            .tag("message_type", "")
            .register(Metrics.globalRegistry);
    
    // Histograms
    private final DistributionSummary queueLength = DistributionSummary.builder("queue_length")
            .description("Queue length distribution")
            .tag("queue_type", "")
            .register(Metrics.globalRegistry);
}
```

### 5.2 Dashboard Grafana Configuration

```json
{
  "dashboard": {
    "title": "Ticketero System v2.0.0",
    "panels": [
      {
        "title": "System Overview",
        "type": "stat",
        "targets": [
          {
            "expr": "tickets_created_total",
            "legendFormat": "Total Tickets"
          },
          {
            "expr": "workers_active",
            "legendFormat": "Active Workers"
          },
          {
            "expr": "outbox_events_pending",
            "legendFormat": "Pending Events"
          }
        ]
      },
      {
        "title": "API Performance",
        "type": "graph",
        "targets": [
          {
            "expr": "histogram_quantile(0.95, api_response_time)",
            "legendFormat": "95th percentile"
          },
          {
            "expr": "histogram_quantile(0.50, api_response_time)",
            "legendFormat": "50th percentile"
          }
        ]
      },
      {
        "title": "Worker Health",
        "type": "table",
        "targets": [
          {
            "expr": "messages_processed_total by (worker_id)",
            "format": "table"
          }
        ]
      }
    ]
  }
}
```

---

## 6. Configuración de Seguridad

### 6.1 Configuración HTTPS y TLS

```yaml
# application-prod.yml
server:
  port: 8443
  ssl:
    enabled: true
    key-store: classpath:keystore.p12
    key-store-password: ${SSL_KEYSTORE_PASSWORD}
    key-store-type: PKCS12
    key-alias: ticketero
  
spring:
  security:
    require-ssl: true
  
  datasource:
    url: jdbc:postgresql://localhost:5432/ticketero?sslmode=require&sslcert=client-cert.pem&sslkey=client-key.pem&sslrootcert=ca-cert.pem
```

### 6.2 Rate Limiting Configuration

```java
@Configuration
public class RateLimitingConfig {
    
    @Bean
    public RedisTemplate<String, String> redisTemplate() {
        RedisTemplate<String, String> template = new RedisTemplate<>();
        template.setConnectionFactory(jedisConnectionFactory());
        return template;
    }
    
    @Bean
    public RateLimiter apiRateLimiter() {
        return RateLimiter.create(100.0); // 100 requests per second
    }
    
    @Component
    public class RateLimitingFilter implements Filter {
        
        @Override
        public void doFilter(ServletRequest request, ServletResponse response, 
                           FilterChain chain) throws IOException, ServletException {
            
            HttpServletRequest httpRequest = (HttpServletRequest) request;
            String clientIp = getClientIpAddress(httpRequest);
            
            if (!rateLimiter.tryAcquire()) {
                HttpServletResponse httpResponse = (HttpServletResponse) response;
                httpResponse.setStatus(429);
                httpResponse.getWriter().write("{\"error\":\"Rate limit exceeded\"}");
                return;
            }
            
            chain.doFilter(request, response);
        }
    }
}
```

---

## 7. Plan de Deployment y Escalabilidad

### 7.1 Docker Compose para Producción

```yaml
version: '3.8'

services:
  ticketero-app:
    image: ticketero:2.0.0
    deploy:
      replicas: 3
      resources:
        limits:
          cpus: '1.0'
          memory: 1G
        reservations:
          cpus: '0.5'
          memory: 512M
    environment:
      - SPRING_PROFILES_ACTIVE=prod
      - DATABASE_URL=jdbc:postgresql://postgres-primary:5432/ticketero
      - RABBITMQ_HOST=rabbitmq-cluster
    depends_on:
      - postgres-primary
      - rabbitmq-cluster
      - redis-cache
    networks:
      - ticketero-network
  
  postgres-primary:
    image: postgres:16
    environment:
      - POSTGRES_DB=ticketero
      - POSTGRES_USER=${DB_USER}
      - POSTGRES_PASSWORD=${DB_PASSWORD}
    volumes:
      - postgres-data:/var/lib/postgresql/data
      - ./postgresql.conf:/etc/postgresql/postgresql.conf
    command: postgres -c config_file=/etc/postgresql/postgresql.conf
    networks:
      - ticketero-network
  
  rabbitmq-cluster:
    image: rabbitmq:3.13-management
    environment:
      - RABBITMQ_DEFAULT_USER=${RABBITMQ_USER}
      - RABBITMQ_DEFAULT_PASS=${RABBITMQ_PASSWORD}
      - RABBITMQ_ERLANG_COOKIE=${RABBITMQ_COOKIE}
    volumes:
      - rabbitmq-data:/var/lib/rabbitmq
    networks:
      - ticketero-network
  
  redis-cache:
    image: redis:7-alpine
    command: redis-server --appendonly yes
    volumes:
      - redis-data:/data
    networks:
      - ticketero-network
  
  prometheus:
    image: prom/prometheus:latest
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml
      - prometheus-data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--web.console.libraries=/etc/prometheus/console_libraries'
      - '--web.console.templates=/etc/prometheus/consoles'
    networks:
      - ticketero-network
  
  grafana:
    image: grafana/grafana:latest
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=${GRAFANA_PASSWORD}
    volumes:
      - grafana-data:/var/lib/grafana
      - ./grafana/dashboards:/etc/grafana/provisioning/dashboards
    networks:
      - ticketero-network

volumes:
  postgres-data:
  rabbitmq-data:
  redis-data:
  prometheus-data:
  grafana-data:

networks:
  ticketero-network:
    driver: bridge
```

### 7.2 Kubernetes Deployment (Preparación)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ticketero-app
  labels:
    app: ticketero
    version: v2.0.0
spec:
  replicas: 3
  selector:
    matchLabels:
      app: ticketero
  template:
    metadata:
      labels:
        app: ticketero
        version: v2.0.0
    spec:
      containers:
      - name: ticketero
        image: ticketero:2.0.0
        ports:
        - containerPort: 8080
        env:
        - name: SPRING_PROFILES_ACTIVE
          value: "prod"
        - name: DATABASE_URL
          valueFrom:
            secretKeyRef:
              name: ticketero-secrets
              key: database-url
        resources:
          requests:
            memory: "512Mi"
            cpu: "500m"
          limits:
            memory: "1Gi"
            cpu: "1000m"
        livenessProbe:
          httpGet:
            path: /actuator/health
            port: 8080
          initialDelaySeconds: 60
          periodSeconds: 30
        readinessProbe:
          httpGet:
            path: /actuator/health/readiness
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
---
apiVersion: v1
kind: Service
metadata:
  name: ticketero-service
spec:
  selector:
    app: ticketero
  ports:
  - protocol: TCP
    port: 80
    targetPort: 8080
  type: LoadBalancer
```

---

## 8. Testing y Validación

### 8.1 Estrategia de Testing v2.0.0

```java
// Integration Test con TestContainers
@SpringBootTest
@Testcontainers
class TicketServiceIntegrationTest {
    
    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16")
            .withDatabaseName("ticketero_test")
            .withUsername("test")
            .withPassword("test");
    
    @Container
    static RabbitMQContainer rabbitmq = new RabbitMQContainer("rabbitmq:3.13-management")
            .withUser("test", "test");
    
    @DynamicPropertySource
    static void configureProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.rabbitmq.host", rabbitmq::getHost);
        registry.add("spring.rabbitmq.port", rabbitmq::getAmqpPort);
    }
    
    @Test
    @Transactional
    void shouldCreateTicketWithOutboxEvents() {
        // Given
        TicketCreateRequest request = new TicketCreateRequest(
            "12345678-9", "+56912345678", "Sucursal Centro", "CAJA"
        );
        
        // When
        TicketResponse response = ticketService.crearTicket(request);
        
        // Then
        assertThat(response.getIdentificador()).isNotNull();
        
        // Verify outbox events created
        List<OutboxEvent> events = outboxRepository.findByAggregateId(
            UUID.fromString(response.getIdentificador())
        );
        assertThat(events).hasSize(3);
        assertThat(events).extracting(OutboxEvent::getEventType)
            .containsExactlyInAnyOrder(
                "TICKET_CREATED", 
                "SCHEDULE_MESSAGE_1", 
                "SCHEDULE_MESSAGE_2"
            );
    }
}
```

### 8.2 Performance Testing con K6

```javascript
// load-test-v2.js
import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate } from 'k6/metrics';

export let errorRate = new Rate('errors');

export let options = {
  stages: [
    { duration: '2m', target: 50 },   // Ramp up
    { duration: '5m', target: 100 },  // Stay at 100 users
    { duration: '2m', target: 200 },  // Ramp up to 200
    { duration: '5m', target: 200 },  // Stay at 200
    { duration: '2m', target: 0 },    // Ramp down
  ],
  thresholds: {
    http_req_duration: ['p(95)<500'], // 95% of requests under 500ms
    http_req_failed: ['rate<0.01'],   // Error rate under 1%
    errors: ['rate<0.01'],
  },
};

export default function() {
  let payload = JSON.stringify({
    nationalId: `${Math.floor(Math.random() * 90000000) + 10000000}-9`,
    telefono: '+56912345678',
    branchOffice: 'Sucursal Centro',
    queueType: 'CAJA'
  });
  
  let params = {
    headers: {
      'Content-Type': 'application/json',
    },
  };
  
  let response = http.post('http://localhost:8080/api/tickets', payload, params);
  
  let success = check(response, {
    'status is 201': (r) => r.status === 201,
    'response time < 500ms': (r) => r.timings.duration < 500,
    'has ticket number': (r) => JSON.parse(r.body).numero !== undefined,
  });
  
  errorRate.add(!success);
  
  sleep(1);
}
```

---

**Documento generado por:** Equipo Multidisciplinario - Rol Arquitecto  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Crear endpoints.md con especificaciones API v2.0.0

**🏗️ PLAN DE ARQUITECTURA v2.0.0 - ESPECIFICACIÓN TÉCNICA COMPLETA**