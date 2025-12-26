# Documentación Técnica - Sistema Ticketero v2.0.0

## 📋 Información General

| Campo | Valor |
|-------|-------|
| **Proyecto** | Sistema de Gestión de Tickets Bancarios |
| **Versión** | 2.0.0 |
| **Fecha** | Diciembre 2024 |
| **Estado** | Producción |
| **Arquitecto** | Equipo Multidisciplinario |

## 🎯 Resumen Ejecutivo

La versión 2.0.0 del Sistema Ticketero representa una evolución significativa hacia una arquitectura enterprise-grade, implementando patrones avanzados de microservicios, observabilidad completa y alta disponibilidad. Esta versión mejora el rendimiento en 4x y la disponibilidad al 99.9%.

### Mejoras Clave v2.0.0
- **Rendimiento**: 50,000 tickets/día (2x incremento)
- **Latencia**: <500ms response time (4x mejora)
- **Disponibilidad**: 99.9% uptime
- **Recuperación**: Auto-recovery <90 segundos
- **Observabilidad**: Métricas en tiempo real con Prometheus/Grafana

## 🏗️ Arquitectura del Sistema

### Stack Tecnológico

#### Backend Core
```yaml
Runtime: Java 21 LTS
Framework: Spring Boot 3.2.11
Database: PostgreSQL 16 (Cluster HA)
Cache: Redis 7.2 (Cluster)
Message Broker: RabbitMQ 3.12 (Cluster HA)
```

#### Infraestructura
```yaml
Containerización: Docker + Docker Compose
Orquestación: AWS ECS Fargate
Load Balancer: AWS Application Load Balancer
Monitoring: Prometheus + Grafana
Logging: ELK Stack (Elasticsearch, Logstash, Kibana)
```

### Componentes Principales

#### 1. Ticket Management Service
- **Patrón Transactional Outbox**: Garantiza consistencia ACID
- **Circuit Breakers**: Resilencia ante fallos
- **Bulk Operations**: Procesamiento masivo optimizado

#### 2. Worker Management System
- **Workers Distribuidos**: Procesamiento paralelo
- **Auto-Recovery**: Recuperación automática de fallos
- **Load Balancing**: Distribución inteligente de carga

#### 3. Notification Engine
- **Telegram Integration**: Notificaciones en tiempo real
- **Template Engine**: Mensajes personalizables
- **Retry Mechanism**: Reintento con backoff exponencial

## 📊 Modelo de Datos

### Esquema Principal

```sql
-- Tabla principal de tickets
CREATE TABLE tickets (
    id BIGSERIAL PRIMARY KEY,
    numero_ticket VARCHAR(20) UNIQUE NOT NULL,
    tipo_cola ticket_type NOT NULL,
    estado ticket_status DEFAULT 'PENDIENTE',
    prioridad INTEGER DEFAULT 1,
    descripcion TEXT,
    cliente_info JSONB,
    asignado_a BIGINT,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW(),
    version INTEGER DEFAULT 0
);

-- Tabla de eventos Outbox
CREATE TABLE outbox_events (
    id BIGSERIAL PRIMARY KEY,
    aggregate_id VARCHAR(255) NOT NULL,
    event_type VARCHAR(100) NOT NULL,
    event_data JSONB NOT NULL,
    created_at TIMESTAMP DEFAULT NOW(),
    processed_at TIMESTAMP,
    status VARCHAR(20) DEFAULT 'PENDING'
);

-- Tabla de workers
CREATE TABLE workers (
    id BIGSERIAL PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    tipo_cola ticket_type NOT NULL,
    estado worker_status DEFAULT 'DISPONIBLE',
    capacidad_maxima INTEGER DEFAULT 10,
    tickets_asignados INTEGER DEFAULT 0,
    ultima_actividad TIMESTAMP DEFAULT NOW()
);
```

### Índices Optimizados
```sql
-- Índices para rendimiento
CREATE INDEX idx_tickets_estado_tipo ON tickets(estado, tipo_cola);
CREATE INDEX idx_tickets_asignado ON tickets(asignado_a) WHERE asignado_a IS NOT NULL;
CREATE INDEX idx_outbox_status_created ON outbox_events(status, created_at);
CREATE INDEX idx_workers_tipo_estado ON workers(tipo_cola, estado);
```

## 🔌 API Reference

### Endpoints Principales

#### Gestión de Tickets
```http
POST   /api/v2/tickets                    # Crear ticket
GET    /api/v2/tickets/{id}               # Obtener ticket
PUT    /api/v2/tickets/{id}               # Actualizar ticket
DELETE /api/v2/tickets/{id}               # Eliminar ticket
POST   /api/v2/tickets/bulk               # Operaciones masivas
GET    /api/v2/tickets/search             # Búsqueda avanzada
```

#### Gestión de Workers
```http
POST   /api/v2/workers                    # Registrar worker
GET    /api/v2/workers                    # Listar workers
PUT    /api/v2/workers/{id}/status        # Cambiar estado
POST   /api/v2/workers/{id}/assign        # Asignar tickets
GET    /api/v2/workers/metrics            # Métricas de workers
```

#### Métricas y Monitoreo
```http
GET    /api/v2/metrics/prometheus         # Métricas Prometheus
GET    /api/v2/health                     # Health check
GET    /api/v2/health/detailed            # Health detallado
GET    /api/v2/metrics/dashboard          # Dashboard métricas
```

### Ejemplos de Uso

#### Crear Ticket con Prioridad
```json
POST /api/v2/tickets
{
  "tipoTicket": "CONSULTA_GENERAL",
  "descripcion": "Consulta sobre estado de cuenta",
  "prioridad": 2,
  "clienteInfo": {
    "nombre": "Juan Pérez",
    "telefono": "+1234567890",
    "email": "juan@email.com"
  }
}
```

#### Respuesta
```json
{
  "id": 12345,
  "numeroTicket": "TK-2024-12345",
  "estado": "PENDIENTE",
  "tipoTicket": "CONSULTA_GENERAL",
  "prioridad": 2,
  "estimatedWaitTime": "15 minutos",
  "queuePosition": 3
}
```

## 🚀 Despliegue y Configuración

### Configuración de Ambiente

#### application-prod.yml
```yaml
spring:
  datasource:
    url: jdbc:postgresql://postgres-cluster:5432/ticketdb
    username: ${DB_USERNAME}
    password: ${DB_PASSWORD}
    hikari:
      maximum-pool-size: 20
      minimum-idle: 5
  
  rabbitmq:
    addresses: rabbitmq-node1:5672,rabbitmq-node2:5672,rabbitmq-node3:5672
    username: ${RABBITMQ_USERNAME}
    password: ${RABBITMQ_PASSWORD}
  
  redis:
    cluster:
      nodes: redis-node1:6379,redis-node2:6379,redis-node3:6379
    timeout: 2000ms

management:
  endpoints:
    web:
      exposure:
        include: health,metrics,prometheus
  metrics:
    export:
      prometheus:
        enabled: true
```

### Docker Compose Producción

```yaml
version: '3.8'
services:
  app:
    image: ticket-system:2.0.0
    deploy:
      replicas: 3
      resources:
        limits:
          memory: 1G
          cpus: '0.5'
    environment:
      - SPRING_PROFILES_ACTIVE=prod
      - DB_USERNAME=${DB_USERNAME}
      - DB_PASSWORD=${DB_PASSWORD}
    ports:
      - "8080-8082:8080"
    depends_on:
      - postgres-cluster
      - rabbitmq-cluster
      - redis-cluster
```

## 📈 Monitoreo y Observabilidad

### Métricas Clave

#### Métricas de Negocio
- `tickets_created_total`: Total de tickets creados
- `tickets_resolved_total`: Total de tickets resueltos
- `average_resolution_time`: Tiempo promedio de resolución
- `queue_wait_time`: Tiempo de espera en cola

#### Métricas Técnicas
- `http_requests_duration_seconds`: Latencia de requests HTTP
- `database_connections_active`: Conexiones DB activas
- `rabbitmq_messages_published_total`: Mensajes publicados
- `jvm_memory_used_bytes`: Uso de memoria JVM

### Dashboards Grafana

#### Dashboard Principal
```json
{
  "dashboard": {
    "title": "Sistema Ticketero v2.0.0",
    "panels": [
      {
        "title": "Tickets por Hora",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(tickets_created_total[1h])"
          }
        ]
      },
      {
        "title": "Tiempo de Respuesta",
        "type": "stat",
        "targets": [
          {
            "expr": "histogram_quantile(0.95, http_requests_duration_seconds_bucket)"
          }
        ]
      }
    ]
  }
}
```

### Alertas Críticas

```yaml
groups:
  - name: ticket-system-alerts
    rules:
      - alert: HighErrorRate
        expr: rate(http_requests_total{status=~"5.."}[5m]) > 0.1
        for: 2m
        labels:
          severity: critical
        annotations:
          summary: "Alta tasa de errores detectada"
      
      - alert: DatabaseConnectionsHigh
        expr: database_connections_active > 15
        for: 1m
        labels:
          severity: warning
        annotations:
          summary: "Conexiones de BD altas"
```

## 🔒 Seguridad

### Medidas Implementadas

#### Autenticación y Autorización
- **JWT Tokens**: Autenticación stateless
- **Role-Based Access**: Control granular de permisos
- **API Rate Limiting**: Protección contra abuso

#### Seguridad de Datos
- **Encriptación**: Datos sensibles encriptados en BD
- **Audit Trail**: Registro completo de operaciones
- **Data Masking**: Enmascaramiento en logs

#### Configuración de Seguridad
```yaml
security:
  jwt:
    secret: ${JWT_SECRET}
    expiration: 3600000
  rate-limit:
    requests-per-minute: 100
  encryption:
    algorithm: AES-256-GCM
    key: ${ENCRYPTION_KEY}
```

## 🧪 Testing

### Cobertura de Tests

| Tipo | Cobertura | Tests |
|------|-----------|-------|
| **Unit Tests** | 88% | 45 tests |
| **Integration Tests** | 75% | 23 tests |
| **E2E Tests** | 65% | 10 tests |
| **Total** | **82%** | **78 tests** |

### Estrategia de Testing

#### Tests Unitarios
```java
@Test
void shouldCreateTicketWithOutboxEvent() {
    // Given
    TicketRequest request = createTicketRequest();
    
    // When
    TicketResponse response = ticketService.createTicket(request);
    
    // Then
    assertThat(response.getId()).isNotNull();
    verify(outboxService).publishEvent(any(TicketCreatedEvent.class));
}
```

#### Tests de Performance
```java
@Test
@Timeout(value = 500, unit = TimeUnit.MILLISECONDS)
void shouldProcessTicketUnder500ms() {
    // Test de rendimiento
    StopWatch stopWatch = new StopWatch();
    stopWatch.start();
    
    ticketService.processTicket(ticketId);
    
    stopWatch.stop();
    assertThat(stopWatch.getTotalTimeMillis()).isLessThan(500);
}
```

## 📚 Guías de Uso

### Guía para Desarrolladores

#### Configuración Local
```bash
# Clonar repositorio
git clone https://github.com/company/ticket-system.git
cd ticket-system

# Configurar ambiente local
cp .env.example .env
docker-compose -f docker-compose.dev.yml up -d

# Ejecutar aplicación
./mvnw spring-boot:run -Dspring.profiles.active=dev
```

#### Patrones de Desarrollo
1. **Transactional Outbox**: Para eventos de dominio
2. **Circuit Breaker**: Para llamadas externas
3. **Retry Pattern**: Con backoff exponencial
4. **Bulk Operations**: Para operaciones masivas

### Guía para Operaciones

#### Comandos Útiles
```bash
# Ver logs en tiempo real
docker logs -f ticket-system-app-1

# Verificar salud del sistema
curl http://localhost:8080/api/v2/health

# Métricas Prometheus
curl http://localhost:8080/api/v2/metrics/prometheus

# Backup de base de datos
pg_dump -h postgres-cluster -U postgres ticketdb > backup.sql
```

#### Procedimientos de Emergencia
1. **Escalado Horizontal**: Aumentar réplicas de app
2. **Failover DB**: Activar nodo secundario PostgreSQL
3. **Circuit Breaker**: Activar modo degradado
4. **Rollback**: Revertir a versión anterior

## 🔄 Migración desde v1.0.0

### Cambios Principales

#### Base de Datos
```sql
-- Migración V2__add_outbox_table.sql
CREATE TABLE outbox_events (
    id BIGSERIAL PRIMARY KEY,
    aggregate_id VARCHAR(255) NOT NULL,
    event_type VARCHAR(100) NOT NULL,
    event_data JSONB NOT NULL,
    created_at TIMESTAMP DEFAULT NOW(),
    processed_at TIMESTAMP,
    status VARCHAR(20) DEFAULT 'PENDING'
);

-- Migración V3__add_workers_table.sql
CREATE TABLE workers (
    id BIGSERIAL PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    tipo_cola ticket_type NOT NULL,
    estado worker_status DEFAULT 'DISPONIBLE',
    capacidad_maxima INTEGER DEFAULT 10,
    tickets_asignados INTEGER DEFAULT 0,
    ultima_actividad TIMESTAMP DEFAULT NOW()
);
```

#### Configuración
- Actualizar `application.yml` con nuevas propiedades
- Configurar clusters Redis y RabbitMQ
- Habilitar métricas Prometheus

### Plan de Migración
1. **Fase 1**: Desplegar infraestructura (Redis, RabbitMQ clusters)
2. **Fase 2**: Ejecutar migraciones de BD
3. **Fase 3**: Desplegar aplicación v2.0.0
4. **Fase 4**: Migrar datos existentes
5. **Fase 5**: Validar funcionamiento y rollback si necesario

## 📞 Soporte y Contacto

### Equipo de Desarrollo
- **Tech Lead**: [Nombre] - [email]
- **DevOps**: [Nombre] - [email]
- **QA Lead**: [Nombre] - [email]

### Recursos Adicionales
- **Repositorio**: https://github.com/company/ticket-system
- **Wiki**: https://wiki.company.com/ticket-system
- **Jira**: https://company.atlassian.net/projects/TICKET
- **Slack**: #ticket-system-support

### SLA y Soporte
- **Disponibilidad**: 99.9%
- **Tiempo de Respuesta**: <500ms (P95)
- **Soporte 24/7**: Incidentes críticos
- **Mantenimiento**: Domingos 2:00-4:00 AM

---

## 📋 Checklist de Implementación

### Pre-Producción
- [ ] Tests de performance ejecutados
- [ ] Migración de BD validada
- [ ] Configuración de monitoreo
- [ ] Documentación actualizada
- [ ] Plan de rollback preparado

### Post-Producción
- [ ] Métricas monitoreadas
- [ ] Alertas configuradas
- [ ] Backup automático funcionando
- [ ] Equipo entrenado
- [ ] Documentación de operaciones

---

**Versión del Documento**: 2.0.0  
**Última Actualización**: Diciembre 2024  
**Próxima Revisión**: Marzo 2025