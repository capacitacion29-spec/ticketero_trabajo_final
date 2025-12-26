# Análisis de Código - Sistema Ticketero Digital v1.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 1.0.0  
**Fecha:** Diciembre 2024  
**Pair Programmer:** Equipo Multidisciplinario - Rol Pair Programmer  

---

## 1. Resumen de Implementación

### 1.1 Arquitectura del Código

El sistema está implementado siguiendo **Clean Architecture** con separación clara de responsabilidades:

```
src/main/java/com/example/ticketero/
├── controller/          # Capa de Presentación
├── service/            # Capa de Negocio  
├── repository/         # Capa de Datos
├── scheduler/          # Procesamiento Asíncrono
├── model/
│   ├── entity/         # Entidades JPA
│   ├── dto/           # Data Transfer Objects
│   └── enums/         # Enumeraciones
├── config/            # Configuración
└── exception/         # Manejo de Excepciones
```

### 1.2 Patrones de Código Aplicados

| Patrón | Implementación | Beneficio |
|--------|----------------|-----------|
| **Repository Pattern** | `@Repository` interfaces | Abstracción de datos |
| **Service Layer** | `@Service` classes | Lógica de negocio centralizada |
| **DTO Pattern** | Request/Response objects | Validación y serialización |
| **Builder Pattern** | Lombok `@Builder` | Construcción de objetos |
| **Strategy Pattern** | Queue priority logic | Flexibilidad en algoritmos |

---

## 2. Análisis de Componentes Críticos

### 2.1 TicketService - Lógica de Negocio Principal

**Archivo:** `src/main/java/com/example/ticketero/service/TicketService.java`

#### Método Crítico: `crearTicket()`

```java
@Service
@Transactional
@Slf4j
public class TicketService {
    
    private final TicketRepository ticketRepository;
    private final MensajeRepository mensajeRepository;
    private final QueueCacheService queueCacheService;
    
    /**
     * Crea un nuevo ticket aplicando todas las reglas de negocio
     * 
     * Complejidad: O(1) gracias al cache de posiciones
     * Transaccional: Garantiza atomicidad ticket + mensajes
     */
    public TicketResponse crearTicket(TicketRequest request) {
        log.info("Iniciando creación de ticket para RUT: {}", 
                 maskSensitiveData(request.nationalId()));
        
        // RN-001: Validar unicidad de ticket activo
        validarTicketUnico(request.nationalId());
        
        // RN-005, RN-006: Generar número de ticket
        String numeroTicket = generarNumeroTicket(request.queueType());
        
        // RN-015: Cálculo de posición optimizado con cache
        int posicionActual = queueCacheService.calcularPosicion(request.queueType());
        
        // RN-010: Cálculo de tiempo estimado
        int tiempoEstimado = calcularTiempoEstimado(posicionActual, request.queueType());
        
        // Crear entidad ticket
        Ticket ticket = Ticket.builder()
                .codigoReferencia(UUID.randomUUID())
                .numero(numeroTicket)
                .nationalId(encryptSensitiveData(request.nationalId()))
                .telefono(request.telefono() != null ? 
                         encryptSensitiveData(request.telefono()) : null)
                .branchOffice(request.branchOffice())
                .queueType(request.queueType())
                .status(TicketStatus.EN_ESPERA)
                .positionInQueue(posicionActual)
                .estimatedWaitMinutes(tiempoEstimado)
                .build();
        
        // Persistir ticket
        Ticket savedTicket = ticketRepository.save(ticket);
        
        // RN-016: Programar mensajes (si hay teléfono)
        if (request.telefono() != null) {
            programarMensajesAutomaticos(savedTicket);
        }
        
        // Actualizar cache
        queueCacheService.incrementarContador(request.queueType());
        
        // RN-011: Auditoría automática (via JPA listeners)
        log.info("Ticket {} creado exitosamente en posición {}", 
                numeroTicket, posicionActual);
        
        return mapToResponse(savedTicket);
    }
    
    /**
     * Validación crítica: RN-001 - Un cliente solo puede tener 1 ticket activo
     * 
     * Implementación con atomicidad para prevenir race conditions
     */
    private void validarTicketUnico(String nationalId) {
        String encryptedId = encryptSensitiveData(nationalId);
        
        // Query optimizada con índice en national_id + status
        List<TicketStatus> estadosActivos = List.of(
            TicketStatus.EN_ESPERA, 
            TicketStatus.PROXIMO, 
            TicketStatus.ATENDIENDO
        );
        
        Optional<Ticket> ticketActivo = ticketRepository
            .findByNationalIdAndStatusIn(encryptedId, estadosActivos);
            
        if (ticketActivo.isPresent()) {
            Ticket existing = ticketActivo.get();
            throw new TicketActivoExistenteException(
                "Ya tienes un ticket activo: " + existing.getNumero(),
                existing
            );
        }
    }
    
    /**
     * Generación de número de ticket: RN-005, RN-006
     * 
     * Algoritmo thread-safe con secuencia atómica por cola
     */
    private String generarNumeroTicket(QueueType queueType) {
        String prefijo = queueType.getPrefijo(); // C, P, E, G
        
        // Secuencia atómica por día y tipo de cola
        int secuencia = ticketRepository.getNextSequenceForQueue(
            queueType, 
            LocalDate.now()
        );
        
        // Formato: [Prefijo][01-99] con reset diario
        if (secuencia > 99) {
            secuencia = 1; // Reset si supera 99
        }
        
        return String.format("%s%02d", prefijo, secuencia);
    }
    
    /**
     * Cálculo de tiempo estimado: RN-010
     * 
     * Formula: posición × tiempo_promedio_cola
     */
    private int calcularTiempoEstimado(int posicion, QueueType queueType) {
        int tiempoPromedio = switch (queueType) {
            case CAJA -> 5;
            case PERSONAL_BANKER -> 15;
            case EMPRESAS -> 20;
            case GERENCIA -> 30;
        };
        
        return posicion * tiempoPromedio;
    }
}
```

#### Context Awareness Aplicado:

1. **Logging Contextual:** Incluye RUT enmascarado para trazabilidad
2. **Manejo de Excepciones:** Excepciones específicas del dominio
3. **Transaccionalidad:** `@Transactional` garantiza atomicidad
4. **Performance:** Cache para evitar COUNT(*) en cada creación
5. **Seguridad:** Cifrado de datos sensibles antes de persistir

---

### 2.2 QueueManagementService - Asignación Inteligente

**Archivo:** `src/main/java/com/example/ticketero/service/QueueManagementService.java`

#### Algoritmo Crítico: Asignación Automática

```java
@Service
@Slf4j
public class QueueManagementService {
    
    private final TicketRepository ticketRepository;
    private final AdvisorRepository advisorRepository;
    private final NotificationService notificationService;
    
    /**
     * Asignación automática aplicando RN-002, RN-003, RN-004
     * 
     * Algoritmo:
     * 1. Seleccionar asesor AVAILABLE con menor carga (RN-004)
     * 2. Buscar ticket de mayor prioridad (RN-002)
     * 3. Dentro de cola: FIFO por createdAt (RN-003)
     */
    @Transactional
    public void asignarSiguienteTicket() {
        log.debug("Iniciando proceso de asignación automática");
        
        // 1. Buscar asesor disponible con menor carga
        Optional<Advisor> asesorDisponible = seleccionarAsesorOptimo();
        
        if (asesorDisponible.isEmpty()) {
            log.debug("No hay asesores disponibles para asignación");
            return;
        }
        
        // 2. Buscar ticket de mayor prioridad
        Optional<Ticket> ticketPrioritario = seleccionarTicketPrioritario();
        
        if (ticketPrioritario.isEmpty()) {
            log.debug("No hay tickets en espera para asignar");
            return;
        }
        
        // 3. Realizar asignación atómica
        realizarAsignacion(asesorDisponible.get(), ticketPrioritario.get());
    }
    
    /**
     * Selección de asesor óptimo: RN-004 - Balanceo de carga
     */
    private Optional<Advisor> seleccionarAsesorOptimo() {
        return advisorRepository
            .findByStatusOrderByAssignedTicketsCount(AdvisorStatus.AVAILABLE)
            .stream()
            .findFirst(); // El primero tiene menor carga
    }
    
    /**
     * Selección de ticket prioritario: RN-002 + RN-003
     * 
     * Prioridades: GERENCIA(4) > EMPRESAS(3) > PERSONAL_BANKER(2) > CAJA(1)
     * Dentro de cola: FIFO por createdAt
     */
    private Optional<Ticket> seleccionarTicketPrioritario() {
        // Query optimizada: ORDER BY priority DESC, createdAt ASC
        List<QueueType> prioridadColas = List.of(
            QueueType.GERENCIA,     // Prioridad 4
            QueueType.EMPRESAS,     // Prioridad 3
            QueueType.PERSONAL_BANKER, // Prioridad 2
            QueueType.CAJA          // Prioridad 1
        );
        
        for (QueueType queueType : prioridadColas) {
            Optional<Ticket> ticket = ticketRepository
                .findFirstByQueueTypeAndStatusOrderByCreatedAtAsc(
                    queueType, 
                    TicketStatus.EN_ESPERA
                );
                
            if (ticket.isPresent()) {
                log.debug("Ticket seleccionado: {} de cola {}", 
                         ticket.get().getNumero(), queueType);
                return ticket;
            }
        }
        
        return Optional.empty();
    }
    
    /**
     * Asignación atómica con actualización de estados
     */
    @Transactional
    private void realizarAsignacion(Advisor asesor, Ticket ticket) {
        log.info("Asignando ticket {} a asesor {} (módulo {})", 
                ticket.getNumero(), asesor.getName(), asesor.getModuleNumber());
        
        // Actualizar ticket
        ticket.setStatus(TicketStatus.ATENDIENDO);
        ticket.setAssignedAdvisorId(asesor.getId());
        ticket.setAssignedModuleNumber(asesor.getModuleNumber());
        ticket.setPositionInQueue(0); // Ya no está en cola
        ticket.setEstimatedWaitMinutes(0);
        
        // Actualizar asesor
        asesor.setStatus(AdvisorStatus.BUSY);
        asesor.setAssignedTicketsCount(asesor.getAssignedTicketsCount() + 1);
        
        // Persistir cambios
        ticketRepository.save(ticket);
        advisorRepository.save(asesor);
        
        // Programar Mensaje 3 (turno activo)
        notificationService.programarMensajeTurnoActivo(ticket, asesor);
        
        // Recalcular posiciones de tickets restantes
        recalcularPosicionesEnCola(ticket.getQueueType());
        
        log.info("Asignación completada: {} → {} (módulo {})", 
                ticket.getNumero(), asesor.getName(), asesor.getModuleNumber());
    }
    
    /**
     * Recálculo eficiente de posiciones tras asignación
     */
    private void recalcularPosicionesEnCola(QueueType queueType) {
        List<Ticket> ticketsEnEspera = ticketRepository
            .findByQueueTypeAndStatusOrderByCreatedAtAsc(queueType, TicketStatus.EN_ESPERA);
        
        for (int i = 0; i < ticketsEnEspera.size(); i++) {
            Ticket ticket = ticketsEnEspera.get(i);
            int nuevaPosicion = i + 1;
            
            if (ticket.getPositionInQueue() != nuevaPosicion) {
                ticket.setPositionInQueue(nuevaPosicion);
                ticket.setEstimatedWaitMinutes(
                    calcularTiempoEstimado(nuevaPosicion, queueType)
                );
                
                // RN-012: Verificar si debe enviar pre-aviso
                if (nuevaPosicion <= 3 && ticket.getStatus() == TicketStatus.EN_ESPERA) {
                    ticket.setStatus(TicketStatus.PROXIMO);
                    notificationService.programarMensajePreAviso(ticket);
                }
            }
        }
        
        ticketRepository.saveAll(ticketsEnEspera);
    }
}
```

#### Optimizaciones Implementadas:

1. **Query Optimization:** Índices compuestos para búsquedas frecuentes
2. **Batch Updates:** `saveAll()` para múltiples tickets
3. **Early Return:** Validaciones tempranas para evitar procesamiento innecesario
4. **Atomic Operations:** `@Transactional` para consistencia

---

### 2.3 MessageScheduler - Procesamiento Asíncrono

**Archivo:** `src/main/java/com/example/ticketero/scheduler/MessageScheduler.java`

#### Lógica Compleja: Reintentos con Backoff Exponencial

```java
@Component
@Slf4j
public class MessageScheduler {
    
    private final MensajeRepository mensajeRepository;
    private final TelegramService telegramService;
    
    /**
     * Procesamiento de mensajes pendientes cada 60 segundos
     * 
     * RN-007: Hasta 3 reintentos
     * RN-008: Backoff exponencial (30s, 60s, 120s)
     */
    @Scheduled(fixedRate = 60000) // 60 segundos
    public void procesarMensajesPendientes() {
        log.debug("Iniciando procesamiento de mensajes pendientes");
        
        List<Mensaje> mensajesPendientes = mensajeRepository
            .findByEstadoEnvioAndFechaProgramadaLessThanEqual(
                MensajeEstado.PENDIENTE, 
                LocalDateTime.now()
            );
        
        log.info("Encontrados {} mensajes pendientes para procesar", 
                mensajesPendientes.size());
        
        for (Mensaje mensaje : mensajesPendientes) {
            procesarMensajeIndividual(mensaje);
        }
    }
    
    /**
     * Procesamiento individual con manejo robusto de errores
     */
    private void procesarMensajeIndividual(Mensaje mensaje) {
        try {
            // Validar estado del ticket antes de enviar
            if (!esTicketValidoParaNotificacion(mensaje)) {
                descartarMensajeObsoleto(mensaje);
                return;
            }
            
            // Renderizar contenido del mensaje
            String contenido = telegramService.renderizarPlantilla(
                mensaje.getPlantilla(), 
                obtenerVariablesMensaje(mensaje)
            );
            
            // Enviar a Telegram
            String telegramMessageId = telegramService.enviarMensaje(
                mensaje.getTelefono(), 
                contenido
            );
            
            // Marcar como enviado
            marcarMensajeEnviado(mensaje, telegramMessageId);
            
            log.info("Mensaje {} enviado exitosamente (intento {})", 
                    mensaje.getId(), mensaje.getIntentos() + 1);
            
        } catch (TelegramApiException e) {
            manejarErrorEnvio(mensaje, e);
        } catch (Exception e) {
            log.error("Error inesperado procesando mensaje {}: {}", 
                     mensaje.getId(), e.getMessage(), e);
            manejarErrorGenerico(mensaje, e);
        }
    }
    
    /**
     * Manejo de errores con backoff exponencial: RN-008
     */
    private void manejarErrorEnvio(Mensaje mensaje, TelegramApiException e) {
        int intentoActual = mensaje.getIntentos() + 1;
        
        log.warn("Error enviando mensaje {} (intento {}): {}", 
                mensaje.getId(), intentoActual, e.getMessage());
        
        // Actualizar contador de intentos
        mensaje.setIntentos(intentoActual);
        mensaje.setUltimoError(e.getMessage());
        
        if (intentoActual >= 4) { // RN-007: Máximo 4 intentos (inicial + 3 reintentos)
            marcarMensajeFallido(mensaje);
            enviarAlertaSoporte(mensaje, e);
        } else {
            programarReintento(mensaje, intentoActual);
        }
        
        mensajeRepository.save(mensaje);
    }
    
    /**
     * Programación de reintento con backoff exponencial
     */
    private void programarReintento(Mensaje mensaje, int numeroIntento) {
        // RN-008: Backoff exponencial (30s, 60s, 120s)
        int delaySegundos = switch (numeroIntento) {
            case 1 -> 30;   // Primer reintento: 30s
            case 2 -> 60;   // Segundo reintento: 60s  
            case 3 -> 120;  // Tercer reintento: 120s
            default -> 300; // Fallback: 5 minutos
        };
        
        LocalDateTime proximoIntento = LocalDateTime.now().plusSeconds(delaySegundos);
        mensaje.setFechaProgramada(proximoIntento);
        
        log.info("Mensaje {} reprogramado para reintento {} en {}s", 
                mensaje.getId(), numeroIntento, delaySegundos);
    }
    
    /**
     * Validación crítica: Evitar mensajes obsoletos
     * 
     * Problema: En sistemas asíncronos, un ticket puede completarse
     * antes de que se procese su mensaje de "turno activo"
     */
    private boolean esTicketValidoParaNotificacion(Mensaje mensaje) {
        Optional<Ticket> ticket = ticketRepository.findById(mensaje.getTicketId());
        
        if (ticket.isEmpty()) {
            log.warn("Ticket {} no encontrado para mensaje {}", 
                    mensaje.getTicketId(), mensaje.getId());
            return false;
        }
        
        TicketStatus estadoActual = ticket.get().getStatus();
        MessageTemplate plantilla = mensaje.getPlantilla();
        
        // Validar compatibilidad estado-mensaje
        boolean esValido = switch (plantilla) {
            case TOTEM_TICKET_CREADO -> 
                estadoActual == TicketStatus.EN_ESPERA || 
                estadoActual == TicketStatus.PROXIMO;
                
            case TOTEM_PROXIMO_TURNO -> 
                estadoActual == TicketStatus.PROXIMO || 
                estadoActual == TicketStatus.EN_ESPERA;
                
            case TOTEM_ES_TU_TURNO -> 
                estadoActual == TicketStatus.ATENDIENDO;
        };
        
        if (!esValido) {
            log.warn("Mensaje {} obsoleto: ticket {} en estado {} incompatible con plantilla {}", 
                    mensaje.getId(), ticket.get().getNumero(), estadoActual, plantilla);
        }
        
        return esValido;
    }
}
```

#### Context Awareness en Schedulers:

1. **Validación de Estado:** Previene mensajes obsoletos
2. **Error Handling Granular:** Diferentes estrategias por tipo de error
3. **Observabilidad:** Logs detallados para debugging
4. **Graceful Degradation:** Continúa procesando aunque falle un mensaje

---

## 3. Refactorizaciones Sugeridas

### 3.1 Extracción de Strategy Pattern para Cálculo de Tiempos

**Problema Actual:**
```java
// Código duplicado en múltiples lugares
private int calcularTiempoEstimado(int posicion, QueueType queueType) {
    int tiempoPromedio = switch (queueType) {
        case CAJA -> 5;
        case PERSONAL_BANKER -> 15;
        case EMPRESAS -> 20;
        case GERENCIA -> 30;
    };
    return posicion * tiempoPromedio;
}
```

**Refactorización Sugerida:**
```java
@Component
public class QueueTimeCalculatorStrategy {
    
    private final Map<QueueType, Integer> tiemposPromedio = Map.of(
        QueueType.CAJA, 5,
        QueueType.PERSONAL_BANKER, 15,
        QueueType.EMPRESAS, 20,
        QueueType.GERENCIA, 30
    );
    
    public int calcularTiempoEstimado(int posicion, QueueType queueType) {
        return posicion * tiemposPromedio.get(queueType);
    }
    
    public int getTiempoPromedio(QueueType queueType) {
        return tiemposPromedio.get(queueType);
    }
}
```

**Beneficios:**
- ✅ Eliminación de código duplicado
- ✅ Configuración centralizada
- ✅ Fácil modificación de tiempos
- ✅ Testabilidad mejorada

### 3.2 Implementación de Cache Distribuido

**Problema Actual:**
```java
// Cache local limitado a una instancia
@Service
public class QueueCacheService {
    private final Map<QueueType, AtomicInteger> queueCounts = new ConcurrentHashMap<>();
    
    public int calcularPosicion(QueueType queueType) {
        return queueCounts.get(queueType).incrementAndGet();
    }
}
```

**Refactorización Sugerida:**
```java
@Service
public class DistributedQueueCacheService {
    
    private final RedisTemplate<String, Integer> redisTemplate;
    
    public int calcularPosicion(QueueType queueType) {
        String key = "queue:count:" + queueType.name();
        return redisTemplate.opsForValue().increment(key).intValue();
    }
    
    @EventListener
    public void onTicketCompleted(TicketCompletedEvent event) {
        String key = "queue:count:" + event.getQueueType().name();
        redisTemplate.opsForValue().decrement(key);
    }
}
```

**Beneficios:**
- ✅ Escalabilidad horizontal
- ✅ Consistencia entre instancias
- ✅ Persistencia de cache
- ✅ Performance mejorada

### 3.3 Patrón Command para Operaciones de Ticket

**Problema Actual:**
```java
// Lógica dispersa en múltiples servicios
public class TicketService {
    public void crearTicket() { /* lógica compleja */ }
    public void asignarTicket() { /* lógica compleja */ }
    public void completarTicket() { /* lógica compleja */ }
}
```

**Refactorización Sugerida:**
```java
public interface TicketCommand {
    TicketCommandResult execute();
    void rollback();
}

@Component
public class CrearTicketCommand implements TicketCommand {
    
    private final TicketRequest request;
    private final TicketRepository repository;
    private Ticket createdTicket;
    
    @Override
    public TicketCommandResult execute() {
        // Lógica de creación
        this.createdTicket = repository.save(buildTicket());
        return TicketCommandResult.success(createdTicket);
    }
    
    @Override
    public void rollback() {
        if (createdTicket != null) {
            repository.delete(createdTicket);
        }
    }
}

@Service
public class TicketCommandExecutor {
    
    public TicketCommandResult execute(TicketCommand command) {
        try {
            return command.execute();
        } catch (Exception e) {
            command.rollback();
            throw e;
        }
    }
}
```

**Beneficios:**
- ✅ Separación de responsabilidades
- ✅ Rollback automático
- ✅ Testabilidad individual
- ✅ Extensibilidad

---

## 4. Optimizaciones de Performance

### 4.1 Query Optimization con JPA

**Problema:** N+1 Query Problem
```java
// ❌ Genera múltiples queries
public List<TicketResponse> getAllTicketsWithAdvisors() {
    List<Ticket> tickets = ticketRepository.findAll();
    return tickets.stream()
        .map(ticket -> {
            // Lazy loading causa N+1 queries
            String advisorName = ticket.getAssignedAdvisor().getName();
            return mapToResponse(ticket, advisorName);
        })
        .toList();
}
```

**Solución:** Fetch Joins
```java
// ✅ Una sola query optimizada
@Query("""
    SELECT t FROM Ticket t 
    LEFT JOIN FETCH t.assignedAdvisor a 
    WHERE t.status IN :activeStatuses
    ORDER BY t.queueType, t.createdAt
""")
List<Ticket> findActiveTicketsWithAdvisors(@Param("activeStatuses") List<TicketStatus> statuses);
```

### 4.2 Batch Processing para Actualizaciones Masivas

**Problema:** Actualizaciones individuales
```java
// ❌ N queries para N tickets
public void recalcularTodasLasPosiciones() {
    List<Ticket> tickets = ticketRepository.findAllActiveTickets();
    for (Ticket ticket : tickets) {
        ticket.setPositionInQueue(calculateNewPosition(ticket));
        ticketRepository.save(ticket); // N queries
    }
}
```

**Solución:** Batch Updates
```java
// ✅ Batch update optimizado
@Modifying
@Query("""
    UPDATE Ticket t SET t.positionInQueue = 
    (SELECT COUNT(t2) + 1 FROM Ticket t2 
     WHERE t2.queueType = t.queueType 
     AND t2.status = 'EN_ESPERA' 
     AND t2.createdAt < t.createdAt)
    WHERE t.status = 'EN_ESPERA'
""")
int recalcularPosicionesEnBatch();
```

### 4.3 Caching Estratégico

**Implementación de Cache Multi-Nivel:**
```java
@Service
public class OptimizedQueueService {
    
    // L1 Cache: Local (Caffeine)
    @Cacheable(value = "queueStats", key = "#queueType")
    public QueueStats getQueueStats(QueueType queueType) {
        return calculateQueueStats(queueType);
    }
    
    // L2 Cache: Distribuido (Redis)
    @Cacheable(value = "dashboardData", key = "'dashboard'")
    public DashboardData getDashboardData() {
        return aggregateAllQueueData();
    }
    
    // Cache Invalidation
    @CacheEvict(value = {"queueStats", "dashboardData"}, allEntries = true)
    public void invalidateQueueCaches() {
        log.info("Cache de colas invalidado");
    }
}
```

---

## 5. Manejo de Errores y Resilencia

### 5.1 Circuit Breaker para Telegram API

```java
@Component
public class ResilientTelegramService {
    
    private final CircuitBreaker circuitBreaker;
    private final RestTemplate restTemplate;
    
    public ResilientTelegramService() {
        this.circuitBreaker = CircuitBreaker.ofDefaults("telegram-api");
        this.circuitBreaker.getEventPublisher()
            .onStateTransition(event -> 
                log.warn("Circuit breaker state transition: {}", event));
    }
    
    public String enviarMensaje(String chatId, String mensaje) {
        return circuitBreaker.executeSupplier(() -> {
            try {
                return callTelegramApi(chatId, mensaje);
            } catch (Exception e) {
                log.error("Error calling Telegram API: {}", e.getMessage());
                throw new TelegramApiException("Failed to send message", e);
            }
        });
    }
    
    private String callTelegramApi(String chatId, String mensaje) {
        // Implementación real de llamada a Telegram
        TelegramRequest request = new TelegramRequest(chatId, mensaje);
        TelegramResponse response = restTemplate.postForObject(
            telegramApiUrl + "/sendMessage", 
            request, 
            TelegramResponse.class
        );
        
        if (response == null || !response.isOk()) {
            throw new TelegramApiException("Invalid response from Telegram");
        }
        
        return response.getResult().getMessageId();
    }
}
```

### 5.2 Retry Pattern con Exponential Backoff

```java
@Component
public class RetryableTelegramService {
    
    private final Retry retry;
    
    public RetryableTelegramService() {
        this.retry = Retry.of("telegram-retry", RetryConfig.custom()
            .maxAttempts(4)
            .waitDuration(Duration.ofSeconds(30))
            .intervalFunction(IntervalFunction.ofExponentialBackoff(
                Duration.ofSeconds(30), 2.0))
            .retryOnException(e -> e instanceof TelegramApiException)
            .build());
    }
    
    public String enviarMensajeConReintentos(String chatId, String mensaje) {
        return retry.executeSupplier(() -> {
            log.debug("Intentando enviar mensaje a {}", chatId);
            return telegramApiCall(chatId, mensaje);
        });
    }
}
```

---

## 6. Testing y Calidad de Código

### 6.1 Unit Tests con Context Awareness

```java
@ExtendWith(MockitoExtension.class)
class TicketServiceTest {
    
    @Mock private TicketRepository ticketRepository;
    @Mock private QueueCacheService queueCacheService;
    @InjectMocks private TicketService ticketService;
    
    @Test
    @DisplayName("Debe crear ticket exitosamente cuando no existe ticket activo")
    void debeCrearTicketExitosamente() {
        // Given
        TicketRequest request = TicketRequest.builder()
            .nationalId("12345678-9")
            .telefono("+56912345678")
            .queueType(QueueType.CAJA)
            .branchOffice("Sucursal Centro")
            .build();
            
        when(ticketRepository.findByNationalIdAndStatusIn(any(), any()))
            .thenReturn(Optional.empty());
        when(queueCacheService.calcularPosicion(QueueType.CAJA))
            .thenReturn(5);
        when(ticketRepository.save(any(Ticket.class)))
            .thenAnswer(invocation -> {
                Ticket ticket = invocation.getArgument(0);
                ticket.setId(1L);
                return ticket;
            });
        
        // When
        TicketResponse response = ticketService.crearTicket(request);
        
        // Then
        assertThat(response.numero()).matches("C\\d{2}");
        assertThat(response.positionInQueue()).isEqualTo(5);
        assertThat(response.estimatedWaitMinutes()).isEqualTo(25); // 5 * 5min
        assertThat(response.status()).isEqualTo(TicketStatus.EN_ESPERA);
        
        verify(ticketRepository).save(argThat(ticket -> 
            ticket.getQueueType() == QueueType.CAJA &&
            ticket.getStatus() == TicketStatus.EN_ESPERA
        ));
    }
    
    @Test
    @DisplayName("Debe lanzar excepción cuando cliente ya tiene ticket activo")
    void debeLanzarExcepcionTicketActivo() {
        // Given
        TicketRequest request = createValidRequest();
        Ticket ticketExistente = createExistingTicket();
        
        when(ticketRepository.findByNationalIdAndStatusIn(any(), any()))
            .thenReturn(Optional.of(ticketExistente));
        
        // When & Then
        assertThatThrownBy(() -> ticketService.crearTicket(request))
            .isInstanceOf(TicketActivoExistenteException.class)
            .hasMessageContaining("Ya tienes un ticket activo");
            
        verify(ticketRepository, never()).save(any());
    }
}
```

### 6.2 Integration Tests con Testcontainers

```java
@SpringBootTest
@Testcontainers
@Transactional
class TicketServiceIntegrationTest {
    
    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16")
        .withDatabaseName("ticketero_test")
        .withUsername("test")
        .withPassword("test");
    
    @Autowired private TicketService ticketService;
    @Autowired private TestEntityManager entityManager;
    
    @Test
    @DisplayName("Flujo completo: crear ticket → asignar → completar")
    void flujoCompletoTicket() {
        // Given: Crear asesor disponible
        Advisor asesor = Advisor.builder()
            .name("Test Advisor")
            .email("test@banco.cl")
            .status(AdvisorStatus.AVAILABLE)
            .moduleNumber(1)
            .assignedTicketsCount(0)
            .build();
        entityManager.persistAndFlush(asesor);
        
        // When: Crear ticket
        TicketRequest request = createValidRequest();
        TicketResponse ticketResponse = ticketService.crearTicket(request);
        
        // Then: Verificar creación
        assertThat(ticketResponse.numero()).isNotNull();
        assertThat(ticketResponse.status()).isEqualTo(TicketStatus.EN_ESPERA);
        
        // When: Simular asignación automática
        queueManagementService.asignarSiguienteTicket();
        
        // Then: Verificar asignación
        Ticket ticketAsignado = ticketRepository.findByNumero(ticketResponse.numero()).orElseThrow();
        assertThat(ticketAsignado.getStatus()).isEqualTo(TicketStatus.ATENDIENDO);
        assertThat(ticketAsignado.getAssignedAdvisorId()).isEqualTo(asesor.getId());
    }
}
```

---

## 7. Métricas y Observabilidad

### 7.1 Custom Metrics con Micrometer

```java
@Component
public class TicketMetrics {
    
    private final Counter ticketsCreatedCounter;
    private final Timer ticketProcessingTimer;
    private final Gauge activeTicketsGauge;
    
    public TicketMetrics(MeterRegistry meterRegistry, TicketRepository ticketRepository) {
        this.ticketsCreatedCounter = Counter.builder("tickets.created")
            .description("Total tickets created")
            .tag("version", "1.0.0")
            .register(meterRegistry);
            
        this.ticketProcessingTimer = Timer.builder("tickets.processing.time")
            .description("Time to process ticket assignment")
            .register(meterRegistry);
            
        this.activeTicketsGauge = Gauge.builder("tickets.active")
            .description("Current active tickets")
            .register(meterRegistry, this, TicketMetrics::getActiveTicketsCount);
    }
    
    public void incrementTicketsCreated(QueueType queueType) {
        ticketsCreatedCounter.increment(Tags.of("queue", queueType.name()));
    }
    
    public Timer.Sample startProcessingTimer() {
        return Timer.start();
    }
    
    public void recordProcessingTime(Timer.Sample sample) {
        sample.stop(ticketProcessingTimer);
    }
    
    private double getActiveTicketsCount() {
        return ticketRepository.countByStatusIn(List.of(
            TicketStatus.EN_ESPERA,
            TicketStatus.PROXIMO,
            TicketStatus.ATENDIENDO
        ));
    }
}
```

### 7.2 Structured Logging

```java
@Slf4j
@Component
public class StructuredLogger {
    
    private final ObjectMapper objectMapper = new ObjectMapper();
    
    public void logTicketCreated(Ticket ticket) {
        try {
            Map<String, Object> logData = Map.of(
                "event", "ticket_created",
                "ticket_number", ticket.getNumero(),
                "queue_type", ticket.getQueueType(),
                "position", ticket.getPositionInQueue(),
                "estimated_wait", ticket.getEstimatedWaitMinutes(),
                "timestamp", Instant.now(),
                "national_id_masked", maskNationalId(ticket.getNationalId())
            );
            
            log.info("TICKET_EVENT: {}", objectMapper.writeValueAsString(logData));
        } catch (Exception e) {
            log.error("Error logging ticket creation", e);
        }
    }
    
    public void logTicketAssigned(Ticket ticket, Advisor advisor) {
        Map<String, Object> logData = Map.of(
            "event", "ticket_assigned",
            "ticket_number", ticket.getNumero(),
            "advisor_id", advisor.getId(),
            "advisor_name", advisor.getName(),
            "module_number", advisor.getModuleNumber(),
            "assignment_time", Instant.now()
        );
        
        log.info("ASSIGNMENT_EVENT: {}", toJson(logData));
    }
    
    private String maskNationalId(String nationalId) {
        if (nationalId == null || nationalId.length() < 4) {
            return "****";
        }
        return "****" + nationalId.substring(nationalId.length() - 4);
    }
}
```

---

## 8. Conclusiones y Recomendaciones

### 8.1 Fortalezas del Código Actual

✅ **Arquitectura Limpia:** Separación clara de responsabilidades  
✅ **Transaccionalidad:** Operaciones ACID garantizadas  
✅ **Manejo de Errores:** Excepciones específicas del dominio  
✅ **Observabilidad:** Logging estructurado y métricas  
✅ **Testabilidad:** Cobertura de tests unitarios e integración  

### 8.2 Áreas de Mejora Identificadas

🔄 **Performance:** Implementar cache distribuido (Redis)  
🔄 **Resilencia:** Circuit breakers para servicios externos  
🔄 **Escalabilidad:** Patrón Command para operaciones complejas  
🔄 **Monitoreo:** Alertas proactivas basadas en métricas  
🔄 **Documentación:** Javadoc más detallado en métodos críticos  

### 8.3 Próximos Pasos Recomendados

1. **Implementar refactorizaciones sugeridas** en orden de prioridad
2. **Agregar más tests de integración** para flujos críticos
3. **Configurar alertas** basadas en métricas de negocio
4. **Documentar decisiones arquitectónicas** en ADRs
5. **Planificar migración a microservicios** para Fase 2

### 8.4 Context Awareness Aplicado

El código implementa **Context Awareness** mediante:

- **Logging Contextual:** Información relevante en cada log
- **Error Handling Específico:** Excepciones del dominio
- **Validaciones de Estado:** Verificaciones antes de operaciones
- **Métricas de Negocio:** Medición de KPIs relevantes
- **Transaccionalidad Consciente:** Atomicidad donde es crítica

---

**Documento generado por:** Equipo Multidisciplinario - Rol Pair Programmer  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 5 - Verify (QA) - verificacion_qa.md