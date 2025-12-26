# Requerimientos Funcionales - Sistema Ticketero Digital v2.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 2.0.0  
**Fecha:** Diciembre 2024  
**Analista:** Equipo Multidisciplinario - Rol Analista  

---

## 1. Resumen Ejecutivo

### 1.1 Evolución desde v1.0.0

La **versión 2.0.0** del Sistema Ticketero Digital incorpora mejoras significativas basadas en el feedback operacional de la v1.0.0, agregando capacidades avanzadas de resiliencia, performance y experiencia de usuario.

### 1.2 Nuevas Capacidades v2.0.0

- **🔄 Patrón Transactional Outbox:** Garantiza consistencia entre BD y mensajería
- **⚡ Performance Optimizada:** Soporte para 50,000+ tickets/día
- **🛡️ Resiliencia Avanzada:** Auto-recovery de workers, circuit breakers
- **📊 Métricas Prometheus:** Monitoreo avanzado con alertas
- **🔧 Gestión de Workers:** Control manual de procesadores de mensajes
- **📱 Mejoras UX:** Tiempos de respuesta < 500ms, mejor feedback

### 1.3 Alcance v2.0.0

**✅ Nuevas Funcionalidades:**
- 12 Requerimientos Funcionales (4 nuevos + 8 mejorados de v1.0.0)
- Patrón Outbox para consistencia transaccional
- Sistema de workers con auto-recovery
- Métricas avanzadas y dashboards
- API de gestión de workers
- Pruebas de carga y resiliencia

**🔄 Mejoras de v1.0.0:**
- Performance 5x superior (5,000 → 25,000 tickets/día)
- Tiempo de respuesta mejorado (2s → 500ms)
- Resiliencia ante fallos de componentes
- Monitoreo proactivo con alertas

---

## 2. Historias de Usuario Nuevas (v2.0.0)

### Historia de Usuario 9: Gestión de Workers de Mensajería

**Como** administrador del sistema  
**Quiero** gestionar el estado de los workers de procesamiento de mensajes  
**Para** controlar la capacidad de procesamiento y diagnosticar problemas

**Criterios de Aceptación:**

```gherkin
Escenario: Consultar estado de workers activos
  Given existen 3 workers procesando mensajes
  And worker-1 procesó 150 mensajes en última hora
  And worker-2 procesó 89 mensajes en última hora  
  And worker-3 está inactivo por 10 minutos
  When el administrador consulta GET /api/admin/workers
  Then el sistema retorna:
    | workerId | status    | lastHeartbeat       | messagesProcessed | errorCount |
    | worker-1 | ACTIVE    | 2024-12-15T10:29:45 | 150              | 2          |
    | worker-2 | ACTIVE    | 2024-12-15T10:29:50 | 89               | 0          |
    | worker-3 | INACTIVE  | 2024-12-15T10:19:30 | 45               | 1          |
  And worker-3 tiene alerta "WORKER_INACTIVE_THRESHOLD_EXCEEDED"

Escenario: Reiniciar worker problemático
  Given worker-2 tiene errorCount = 15 en última hora
  And worker-2 status = ACTIVE pero con alta tasa de errores
  When el administrador ejecuta POST /api/admin/workers/worker-2/restart
  Then el sistema marca worker-2 como RESTARTING
  And detiene el procesamiento actual del worker
  And inicia nueva instancia del worker
  And retorna HTTP 200 con mensaje "Worker worker-2 reiniciado exitosamente"
  And el nuevo worker tiene errorCount = 0

Escenario: Auto-recovery de worker caído
  Given worker-1 procesaba mensajes normalmente
  When worker-1 se desconecta abruptamente (simulación de crash)
  And no envía heartbeat por más de 2 minutos
  Then el sistema detecta worker-1 como DEAD
  And marca mensajes EN_PROCESO del worker como PENDIENTE
  And inicia automáticamente nuevo worker-4
  And registra evento de auditoría "WORKER_AUTO_RECOVERY"
  And envía alerta al equipo de soporte
```

**Reglas de Negocio Aplicables:**
- RN-017: Workers envían heartbeat cada 30 segundos
- RN-018: Worker se considera DEAD tras 2 minutos sin heartbeat
- RN-019: Auto-recovery máximo 3 intentos por hora

---

### Historia de Usuario 10: Patrón Transactional Outbox

**Como** desarrollador del sistema  
**Quiero** garantizar consistencia entre creación de tickets y publicación de eventos  
**Para** evitar pérdida de mensajes en caso de fallos

**Criterios de Aceptación:**

```gherkin
Escenario: Creación atómica de ticket con eventos outbox
  Given el cliente solicita crear ticket para PERSONAL_BANKER
  When el sistema procesa la creación
  Then ejecuta en una sola transacción:
    | Operación | Tabla | Acción |
    | 1 | tickets | INSERT ticket con status=EN_ESPERA |
    | 2 | outbox_events | INSERT evento TICKET_CREATED |
    | 3 | outbox_events | INSERT evento SCHEDULE_MESSAGE_1 |
    | 4 | outbox_events | INSERT evento SCHEDULE_MESSAGE_2 |
    | 5 | outbox_events | INSERT evento SCHEDULE_MESSAGE_3 |
  And si cualquier operación falla, toda la transacción se revierte
  And NO se crea ticket parcial sin eventos
  And NO se crean eventos sin ticket

Escenario: Procesamiento de eventos outbox por worker
  Given existen 5 eventos en outbox_events con status=PENDING
  And worker-1 está activo y disponible
  When worker-1 ejecuta ciclo de procesamiento
  Then selecciona eventos con status=PENDING ORDER BY created_at
  And procesa máximo 10 eventos por ciclo
  And para cada evento:
    | Paso | Acción |
    | 1 | Marca evento como PROCESSING |
    | 2 | Ejecuta lógica específica del evento |
    | 3 | Si éxito: marca como COMPLETED |
    | 4 | Si fallo: marca como FAILED, incrementa retry_count |
  And actualiza last_processed_at del worker

Escenario: Reintento de eventos fallidos
  Given evento outbox con id=123 tiene status=FAILED y retry_count=1
  And el evento falló hace 5 minutos
  And retry_count < max_retries (3)
  When worker procesa eventos fallidos
  Then selecciona evento 123 para reintento
  And marca status=PROCESSING
  And ejecuta lógica del evento nuevamente
  And si falla nuevamente: retry_count=2, status=FAILED
  And si retry_count >= 3: status=DEAD_LETTER
```

**Reglas de Negocio Aplicables:**
- RN-020: Máximo 3 reintentos por evento outbox
- RN-021: Backoff exponencial: 1min, 5min, 15min
- RN-022: Eventos DEAD_LETTER requieren intervención manual

---

### Historia de Usuario 11: Métricas y Monitoreo Avanzado

**Como** supervisor de operaciones  
**Quiero** visualizar métricas detalladas del sistema en tiempo real  
**Para** detectar problemas proactivamente y optimizar performance

**Criterios de Aceptación:**

```gherkin
Escenario: Dashboard de métricas en tiempo real
  Given el sistema está procesando tickets activamente
  When el supervisor accede al dashboard de métricas
  Then visualiza métricas actualizadas cada 30 segundos:
    | Métrica | Valor Actual | Umbral Alerta |
    | tickets_created_per_minute | 45 | > 100 |
    | avg_response_time_ms | 320 | > 1000 |
    | active_workers_count | 3 | < 2 |
    | failed_messages_per_hour | 2 | > 10 |
    | database_connection_pool_usage | 65% | > 80% |
    | telegram_api_success_rate | 98.5% | < 95% |
  And métricas se muestran con gráficos de tendencia (últimas 4 horas)
  And alertas activas se destacan en color rojo

Escenario: Alerta automática por degradación de performance
  Given el sistema opera normalmente con avg_response_time = 300ms
  When avg_response_time supera 1000ms por más de 2 minutos
  Then el sistema genera alerta PERFORMANCE_DEGRADATION
  And envía notificación a canal Slack #alerts
  And registra evento en log con severity=WARNING
  And incluye contexto: CPU usage, memory usage, active connections

Escenario: Exportación de métricas para Prometheus
  Given Prometheus está configurado para scraping
  When Prometheus consulta /actuator/prometheus
  Then el sistema expone métricas en formato Prometheus:
    ```
    # HELP tickets_total Total number of tickets created
    # TYPE tickets_total counter
    tickets_total{queue_type="CAJA"} 1250
    tickets_total{queue_type="PERSONAL_BANKER"} 890
    
    # HELP message_processing_duration_seconds Time spent processing messages
    # TYPE message_processing_duration_seconds histogram
    message_processing_duration_seconds_bucket{le="0.1"} 450
    message_processing_duration_seconds_bucket{le="0.5"} 890
    ```
  And métricas incluyen labels relevantes (queue_type, worker_id, status)
```

**Reglas de Negocio Aplicables:**
- RN-023: Métricas se actualizan cada 30 segundos
- RN-024: Retención de métricas: 7 días detalladas, 30 días agregadas
- RN-025: Alertas se envían máximo 1 vez por hora por tipo

---

### Historia de Usuario 12: Pruebas de Resiliencia Automatizadas

**Como** ingeniero de calidad  
**Quiero** ejecutar pruebas automatizadas de resiliencia del sistema  
**Para** validar comportamiento ante fallos y cargas extremas

**Criterios de Aceptación:**

```gherkin
Escenario: Prueba de carga - 1000 tickets en 5 minutos
  Given el sistema está en estado inicial limpio
  And todos los workers están activos
  When se ejecuta script de carga con 1000 tickets concurrentes
  Then el sistema procesa todos los tickets exitosamente
  And avg_response_time permanece < 1 segundo (p95)
  And no se pierden mensajes (100% delivery rate)
  And no hay errores 5xx en la API
  And workers mantienen throughput > 50 mensajes/minuto cada uno

Escenario: Prueba de fallo de base de datos
  Given el sistema opera normalmente
  When se simula desconexión de PostgreSQL por 30 segundos
  Then la API retorna HTTP 503 Service Unavailable
  And workers pausan procesamiento automáticamente
  And no se pierden eventos en outbox
  When PostgreSQL se reconecta
  Then el sistema se recupera automáticamente en < 60 segundos
  And reanuda procesamiento de eventos pendientes
  And no hay pérdida de datos

Escenario: Prueba de fallo de Telegram API
  Given workers están procesando mensajes normalmente
  When Telegram API retorna HTTP 429 (rate limit) por 2 minutos
  Then workers implementan backoff exponencial
  And mensajes se marcan como FAILED temporalmente
  And sistema reintenta automáticamente cuando API se recupera
  And eventual consistency: todos los mensajes se entregan
  And no hay duplicados de mensajes
```

**Reglas de Negocio Aplicables:**
- RN-026: Pruebas de resiliencia se ejecutan semanalmente
- RN-027: Sistema debe recuperarse automáticamente en < 5 minutos
- RN-028: Zero data loss durante fallos transitorios

---

## 3. Historias de Usuario Mejoradas (desde v1.0.0)

### Historia de Usuario 1 (Mejorada): Creación de Ticket con Outbox

**Mejoras v2.0.0:**
- Tiempo de respuesta reducido de 2s a 500ms
- Consistencia transaccional garantizada
- Validaciones mejoradas con feedback específico

```gherkin
Escenario: Creación optimizada con patrón outbox
  Given el cliente solicita crear ticket
  When el sistema procesa la creación
  Then responde en menos de 500ms (p95)
  And garantiza atomicidad ticket + eventos outbox
  And programa procesamiento asíncrono de mensajes
  And retorna ticket con estimated_wait_time más preciso
```

### Historia de Usuario 2 (Mejorada): Notificaciones con Resiliencia

**Mejoras v2.0.0:**
- Workers dedicados para procesamiento
- Auto-recovery ante fallos
- Métricas de delivery rate

```gherkin
Escenario: Procesamiento resiliente de notificaciones
  Given existen mensajes pendientes en outbox
  When worker procesa los mensajes
  Then garantiza delivery rate > 99.5%
  And se recupera automáticamente de fallos temporales
  And reporta métricas de procesamiento en tiempo real
```

---

## 4. Nuevas Reglas de Negocio (v2.0.0)

### RN-017: Heartbeat de Workers
Workers deben enviar heartbeat cada 30 segundos. Ausencia por >2 minutos marca worker como DEAD.

### RN-018: Auto-Recovery de Workers
Sistema detecta workers DEAD y los reemplaza automáticamente. Máximo 3 intentos por hora.

### RN-019: Límites de Reintento Outbox
Eventos outbox tienen máximo 3 reintentos con backoff exponencial (1min, 5min, 15min).

### RN-020: Consistencia Transaccional
Creación de ticket y eventos outbox debe ser atómica. Fallo en cualquier operación revierte toda la transacción.

### RN-021: Métricas de Performance
Sistema debe mantener avg_response_time < 1 segundo (p95) bajo carga normal.

### RN-022: Alertas Proactivas
Alertas se generan automáticamente cuando métricas superan umbrales por >2 minutos.

### RN-023: Retención de Métricas
Métricas detalladas: 7 días. Métricas agregadas: 30 días.

### RN-024: Pruebas de Resiliencia
Sistema debe pasar pruebas automatizadas de resiliencia semanalmente.

### RN-025: Zero Data Loss
Durante fallos transitorios, sistema no debe perder tickets ni mensajes.

### RN-026: Capacidad de Carga
Sistema debe soportar 50,000 tickets/día con picos de 200 tickets/minuto.

---

## 5. Criterios de Aceptación Globales v2.0.0

### Funcionales
- ✅ 12 historias de usuario implementadas (8 mejoradas + 4 nuevas)
- ✅ Patrón Transactional Outbox operativo
- ✅ Sistema de workers con auto-recovery
- ✅ Métricas Prometheus exportadas
- ✅ API de gestión de workers funcional

### No Funcionales
- ✅ Tiempo de respuesta < 500ms (p95)
- ✅ Throughput: 50,000 tickets/día
- ✅ Disponibilidad: 99.9% (mejorado desde 99.5%)
- ✅ Recovery time: < 5 minutos ante fallos
- ✅ Zero data loss durante fallos transitorios

### Técnicos
- ✅ Outbox pattern implementado correctamente
- ✅ Workers con heartbeat y auto-recovery
- ✅ Métricas Prometheus completas
- ✅ Pruebas de resiliencia automatizadas
- ✅ Circuit breakers para servicios externos

---

## 6. Matriz de Trazabilidad

| Historia Usuario | Reglas Negocio | Componentes Afectados | Pruebas Requeridas |
|------------------|----------------|----------------------|-------------------|
| **HU-09** Workers | RN-017, RN-018, RN-019 | WorkerService, AdminController | Unit, Integration, Load |
| **HU-10** Outbox | RN-020, RN-025 | OutboxService, TicketService | Unit, Integration, Chaos |
| **HU-11** Métricas | RN-021, RN-022, RN-023 | MetricsService, Dashboard | Unit, Integration, Performance |
| **HU-12** Resiliencia | RN-024, RN-025, RN-026 | Todo el sistema | Chaos, Load, Resilience |

---

## 7. Definiciones y Glosario v2.0.0

| Término | Definición |
|---------|------------|
| **Outbox Event** | Evento almacenado en BD para procesamiento asíncrono |
| **Worker** | Proceso dedicado que consume eventos outbox |
| **Heartbeat** | Señal periódica que indica que worker está activo |
| **Dead Letter** | Evento que falló máximo número de reintentos |
| **Circuit Breaker** | Patrón que previene cascading failures |
| **Backoff Exponencial** | Incremento progresivo de tiempo entre reintentos |
| **Auto-Recovery** | Capacidad de recuperación automática ante fallos |

---

## 8. Comparativa v1.0.0 vs v2.0.0

| Aspecto | v1.0.0 | v2.0.0 | Mejora |
|---------|--------|--------|--------|
| **Throughput** | 25,000 tickets/día | 50,000 tickets/día | 2x |
| **Response Time** | < 1s (p95) | < 500ms (p95) | 2x más rápido |
| **Disponibilidad** | 99.5% | 99.9% | +0.4% |
| **Recovery Time** | Manual | < 5 min automático | Automático |
| **Consistencia** | Eventual | Transaccional | Garantizada |
| **Monitoreo** | Básico | Avanzado + Alertas | Proactivo |
| **Resiliencia** | Limitada | Auto-recovery | Robusto |

---

**Documento generado por:** Equipo Multidisciplinario - Rol Analista  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 2 - Brainstorm (Consultor) - arquitectura_tecnologica.md

**🚀 SISTEMA TICKETERO v2.0.0 - REQUERIMIENTOS FUNCIONALES AVANZADOS**