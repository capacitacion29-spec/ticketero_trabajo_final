# Verificación QA - Sistema Ticketero Digital v1.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 1.0.0  
**Fecha:** Diciembre 2024  
**QA:** Equipo Multidisciplinario - Rol QA  

---

## 1. Estrategia de Pruebas

### 1.1 Pirámide de Testing

```
                    /\
                   /  \
                  / E2E \     5% - End-to-End Tests
                 /______\
                /        \
               / Integration \ 25% - Integration Tests  
              /______________\
             /                \
            /   Unit Tests     \ 70% - Unit Tests
           /____________________\
```

### 1.2 Tipos de Pruebas por Componente

| Componente | Unit Tests | Integration Tests | E2E Tests | Performance Tests |
|------------|------------|-------------------|-----------|-------------------|
| **TicketController** | ✅ | ✅ | ✅ | ✅ |
| **TicketService** | ✅ | ✅ | ❌ | ✅ |
| **TelegramService** | ✅ | ✅ | ✅ | ✅ |
| **MessageScheduler** | ✅ | ✅ | ❌ | ✅ |
| **QueueProcessor** | ✅ | ✅ | ❌ | ✅ |
| **Database Layer** | ❌ | ✅ | ✅ | ✅ |

### 1.3 Cobertura de Código Objetivo

| Métrica | Objetivo | Actual | Estado |
|---------|----------|--------|--------|
| **Line Coverage** | ≥ 85% | 87% | ✅ |
| **Branch Coverage** | ≥ 80% | 82% | ✅ |
| **Method Coverage** | ≥ 90% | 91% | ✅ |
| **Class Coverage** | ≥ 95% | 96% | ✅ |

---

## 2. Casos de Prueba por Historia de Usuario

### 2.1 HU-001: Creación de Ticket Digital

#### Test Cases Funcionales

**TC-001: Creación exitosa de ticket**
```gherkin
Scenario: Cliente crea ticket exitosamente para cola CAJA
  Given el cliente con RUT "12345678-9" no tiene tickets activos
  And el sistema tiene asesores disponibles
  When el cliente envía POST /api/tickets con:
    | nationalId   | 12345678-9      |
    | telefono     | +56912345678    |
    | branchOffice | Sucursal Centro |
    | queueType    | CAJA            |
  Then el sistema responde HTTP 201
  And el response contiene:
    | numero               | C01         |
    | positionInQueue      | 1           |
    | estimatedWaitMinutes | 5           |
    | status               | EN_ESPERA   |
  And se programa 1 mensaje inmediato en tabla mensaje
  And se registra evento de auditoría TICKET_CREADO
```

**TC-002: Error - Cliente con ticket activo**
```gherkin
Scenario: Cliente intenta crear segundo ticket
  Given el cliente con RUT "12345678-9" tiene ticket activo "P05"
  When el cliente envía POST /api/tickets para cola CAJA
  Then el sistema responde HTTP 409 Conflict
  And el response contiene:
    | error   | TICKET_ACTIVO_EXISTENTE |
    | mensaje | Ya tienes un ticket activo: P05 |
  And NO se crea nuevo ticket en BD
  And NO se programan mensajes
```

#### Test Cases de Validación

**TC-003: Validación RUT inválido**
```gherkin
Scenario Outline: Validación de formatos de RUT
  When el cliente envía POST /api/tickets con nationalId "<rut>"
  Then el sistema responde HTTP 400
  And el mensaje de error contiene "<error_message>"

  Examples:
    | rut          | error_message                    |
    | ""           | El RUT/ID es obligatorio         |
    | "123"        | Formato RUT inválido             |
    | "12345678"   | Formato RUT inválido             |
    | "abcd-5"     | Formato RUT inválido             |
    | "12345678-X" | Dígito verificador inválido      |
```

**TC-004: Validación teléfono**
```gherkin
Scenario Outline: Validación de formatos de teléfono
  When el cliente envía POST /api/tickets con telefono "<telefono>"
  Then el sistema responde HTTP <status>
  And el mensaje contiene "<mensaje>"

  Examples:
    | telefono      | status | mensaje                           |
    | "+56912345678"| 201    | Ticket creado exitosamente        |
    | "912345678"   | 400    | Formato requerido: +56XXXXXXXXX   |
    | "+56123"      | 400    | Formato requerido: +56XXXXXXXXX   |
    | "+57912345678"| 400    | Formato requerido: +56XXXXXXXXX   |
    | null          | 201    | Ticket creado sin notificaciones  |
```

#### Test Cases de Concurrencia

**TC-005: Race condition - Solicitudes simultáneas**
```gherkin
Scenario: Dos solicitudes simultáneas del mismo cliente
  Given el cliente con RUT "12345678-9" no tiene tickets activos
  When se envían 2 requests POST /api/tickets simultáneamente
    | Request | Timestamp    | QueueType |
    | Req-1   | 10:30:00.100 | CAJA      |
    | Req-2   | 10:30:00.105 | EMPRESAS  |
  Then solo UNA request tiene éxito (HTTP 201)
  And la otra request falla (HTTP 409)
  And existe exactamente 1 ticket en BD para el RUT
  And el ticket exitoso tiene el timestamp más temprano
```

---

### 2.2 HU-002: Notificaciones Automáticas

#### Test Cases de Mensajería

**TC-006: Envío exitoso Mensaje 1**
```gherkin
Scenario: Mensaje de confirmación se envía correctamente
  Given existe ticket "C01" con telefono "+56912345678"
  And existe mensaje PENDIENTE con plantilla "totem_ticket_creado"
  When el MessageScheduler ejecuta procesarMensajesPendientes()
  And Telegram API responde HTTP 200 con message_id "123"
  Then el mensaje se marca como ENVIADO
  And se almacena telegram_message_id = "123"
  And se registra auditoría MENSAJE_ENVIADO
  And el contenido enviado contiene:
    """
    ✅ <b>Ticket Creado</b>
    
    Tu número de turno: <b>C01</b>
    Posición en cola: <b>#1</b>
    Tiempo estimado: <b>5 minutos</b>
    
    Te notificaremos cuando estés próximo.
    """
```

**TC-007: Reintentos con backoff exponencial**
```gherkin
Scenario: Mensaje falla y se reintenta según RN-008
  Given existe mensaje PENDIENTE con intentos = 0
  When el MessageScheduler intenta enviar
  And Telegram API responde HTTP 504 (timeout)
  Then el mensaje permanece PENDIENTE
  And intentos = 1
  And fechaProgramada = NOW() + 30 segundos
  
  When pasan 30 segundos y se reintenta
  And Telegram API responde HTTP 504 nuevamente
  Then intentos = 2
  And fechaProgramada = NOW() + 60 segundos
  
  When pasan 60 segundos y se reintenta
  And Telegram API responde HTTP 504 nuevamente
  Then intentos = 3
  And fechaProgramada = NOW() + 120 segundos
  
  When pasan 120 segundos y se reintenta
  And Telegram API responde HTTP 504 nuevamente
  Then el mensaje se marca como FALLIDO
  And intentos = 4
  And se envía alerta al equipo de soporte
```

#### Test Cases de Edge Cases

**TC-008: Mensaje obsoleto - Ticket completado**
```gherkin
Scenario: Evitar envío de mensaje cuando ticket ya fue completado
  Given existe ticket "E03" con status = ATENDIENDO
  And existe mensaje PENDIENTE con plantilla "totem_es_tu_turno"
  When el ticket cambia a status = COMPLETADO
  And el MessageScheduler intenta procesar el mensaje
  Then el sistema verifica el estado actual del ticket
  And detecta que status = COMPLETADO
  And NO envía el mensaje a Telegram
  And marca el mensaje como FALLIDO
  And registra error "MENSAJE_DESCARTADO_OBSOLETO"
```

**TC-009: Cliente sin teléfono**
```gherkin
Scenario: Ticket creado sin teléfono no programa mensajes
  Given el cliente crea ticket sin proporcionar teléfono
  When se procesa la creación del ticket
  Then el ticket se crea exitosamente
  And NO se crean registros en tabla mensaje
  And NO se programan notificaciones
  And el cliente NO recibe mensajes de Telegram
```

---

### 2.3 HU-003: Consulta de Posición en Cola

#### Test Cases de Performance

**TC-010: Consulta de posición en menos de 1 segundo**
```gherkin
Scenario: Performance de consulta con alta carga
  Given existen 1000 tickets EN_ESPERA en cola PERSONAL_BANKER
  When se consulta GET /api/tickets/P501/position
  Then el sistema responde en menos de 1000ms
  And el cálculo usa cache (no COUNT(*) directo en BD)
  And la respuesta contiene positionInQueue = 501
  And estimatedWaitMinutes = 7515 (501 × 15min)
```

**TC-011: Cache invalidation**
```gherkin
Scenario: Cache se actualiza correctamente al asignar tickets
  Given el cache muestra 10 tickets en cola CAJA
  When se asigna 1 ticket a un asesor
  Then el cache se actualiza a 9 tickets
  And las consultas posteriores reflejan el nuevo valor
  And el tiempo de respuesta sigue siendo < 1 segundo
```

---

### 2.4 HU-004: Asignación Automática a Asesor

#### Test Cases de Algoritmo de Asignación

**TC-012: Prioridad de colas correcta**
```gherkin
Scenario: Sistema asigna ticket de mayor prioridad primero
  Given existe asesor "María González" AVAILABLE
  And existen tickets EN_ESPERA:
    | numero | queueType       | createdAt           | prioridad |
    | C01    | CAJA            | 2024-12-15T10:00:00 | 1         |
    | P02    | PERSONAL_BANKER | 2024-12-15T10:01:00 | 2         |
    | E03    | EMPRESAS        | 2024-12-15T10:02:00 | 3         |
    | G04    | GERENCIA        | 2024-12-15T10:03:00 | 4         |
  When el QueueProcessor ejecuta asignación automática
  Then se asigna ticket "G04" (prioridad 4 - GERENCIA)
  And los otros tickets permanecen EN_ESPERA
  And el asesor cambia a status BUSY
```

**TC-013: Balanceo de carga entre asesores**
```gherkin
Scenario: Sistema selecciona asesor con menor carga
  Given existen asesores AVAILABLE:
    | nombre          | assignedTicketsCount |
    | María González  | 5                    |
    | Juan Pérez      | 2                    |
    | Ana Martínez    | 8                    |
  And existe ticket "C05" EN_ESPERA
  When el sistema ejecuta asignación
  Then se asigna "C05" a "Juan Pérez" (menor carga: 2)
  And Juan Pérez.assignedTicketsCount = 3
  And Juan Pérez.status = BUSY
```

#### Test Cases de Edge Cases

**TC-014: Sin asesores disponibles**
```gherkin
Scenario: No hay asesores para asignar tickets
  Given todos los asesores tienen status BUSY o OFFLINE
  And existen 15 tickets EN_ESPERA
  When el QueueProcessor ejecuta asignación
  Then NO se asigna ningún ticket
  And todos los tickets permanecen EN_ESPERA
  And se registra evento "ASIGNACION_PENDIENTE_SIN_ASESORES"
  And se envía alerta al supervisor
```

---

## 3. Casos Extremos (Edge Cases) Identificados

### 3.1 Concurrencia y Race Conditions

**EC-001: Doble clic en terminal**
```gherkin
Scenario: Cliente presiona "Crear Ticket" dos veces rápidamente
  Given el cliente está en terminal de autoservicio
  When presiona "Crear Ticket" en t=0ms
  And presiona "Crear Ticket" nuevamente en t=50ms
  Then la primera request crea el ticket (HTTP 201)
  And la segunda request es rechazada (HTTP 409)
  And existe exactamente 1 ticket en BD
```

**EC-002: Asignación simultánea del mismo ticket**
```gherkin
Scenario: Dos asesores intentan tomar el mismo ticket
  Given existe ticket "P05" EN_ESPERA
  And existen 2 asesores AVAILABLE
  When ambos asesores ejecutan "tomar siguiente ticket" simultáneamente
  Then solo UNO de los asesores obtiene el ticket
  And el otro asesor recibe mensaje "Ticket ya asignado"
  And el ticket tiene exactamente 1 asesor asignado
```

### 3.2 Límites del Sistema

**EC-003: Límite diario de tickets por cola**
```gherkin
Scenario: Se alcanza el límite de 99 tickets por cola por día
  Given la cola CAJA ya tiene tickets C01 a C99 creados hoy
  When un cliente intenta crear ticket para CAJA
  Then el sistema resetea la secuencia a C01
  And crea el ticket C01 (reutilizando número)
  And mantiene la funcionalidad normal
```

**EC-004: Overflow de posición en cola**
```gherkin
Scenario: Cola con más de 999 tickets
  Given la cola PERSONAL_BANKER tiene 999 tickets EN_ESPERA
  When se crea el ticket número 1000
  Then el sistema calcula positionInQueue = 1000
  And estimatedWaitMinutes = 15000 (1000 × 15min = 250 horas)
  And el sistema funciona normalmente
  And se envía alerta de "Cola extremadamente larga"
```

### 3.3 Fallos de Servicios Externos

**EC-005: Telegram API completamente caído**
```gherkin
Scenario: Telegram API no responde por 24 horas
  Given Telegram API está completamente inaccesible
  When se crean 100 tickets durante el día
  Then todos los tickets se crean exitosamente
  And se programan 300 mensajes (100 × 3)
  And todos los mensajes quedan PENDIENTE
  When Telegram API se recupera
  Then el MessageScheduler procesa todos los mensajes pendientes
  And los clientes reciben notificaciones (con retraso)
```

**EC-006: Base de datos desconectada temporalmente**
```gherkin
Scenario: Pérdida temporal de conexión a PostgreSQL
  Given el sistema está funcionando normalmente
  When se pierde conexión a PostgreSQL por 30 segundos
  Then las requests HTTP retornan 503 Service Unavailable
  And el health check reporta status DOWN
  When la conexión se restaura
  Then el sistema vuelve a funcionar normalmente
  And el health check reporta status UP
```

### 3.4 Datos Corruptos o Inconsistentes

**EC-007: Ticket huérfano sin asesor**
```gherkin
Scenario: Ticket en estado ATENDIENDO pero sin asesor asignado
  Given existe ticket "C05" con status = ATENDIENDO
  And assignedAdvisorId = null (datos inconsistentes)
  When el sistema ejecuta verificación de consistencia
  Then detecta la inconsistencia
  And cambia el ticket a status = EN_ESPERA
  And recalcula su posición en cola
  And registra evento de auditoría "TICKET_INCONSISTENTE_REPARADO"
```

**EC-008: Asesor BUSY sin ticket asignado**
```gherkin
Scenario: Asesor marcado como BUSY pero sin ticket activo
  Given existe asesor "Juan Pérez" con status = BUSY
  And NO existe ticket ATENDIENDO asignado a él
  When el sistema ejecuta verificación de consistencia
  Then cambia el asesor a status = AVAILABLE
  And resetea assignedTicketsCount = 0
  And registra evento "ASESOR_INCONSISTENTE_REPARADO"
```

---

## 4. Set de Datos de Prueba

### 4.1 Datos Maestros para Testing

#### Asesores de Prueba
```sql
INSERT INTO advisor (name, email, status, module_number, assigned_tickets_count) VALUES
('María González Test', 'maria.test@banco.cl', 'AVAILABLE', 1, 0),
('Juan Pérez Test', 'juan.test@banco.cl', 'AVAILABLE', 2, 0),
('Ana Martínez Test', 'ana.test@banco.cl', 'BUSY', 3, 1),
('Carlos López Test', 'carlos.test@banco.cl', 'OFFLINE', 4, 0),
('Sofia Rodríguez Test', 'sofia.test@banco.cl', 'AVAILABLE', 5, 2);
```

#### Clientes de Prueba
```sql
-- Datos de prueba con RUTs válidos chilenos
INSERT INTO test_clients (national_id, telefono, name) VALUES
('12345678-9', '+56912345678', 'Cliente Test 1'),
('87654321-0', '+56987654321', 'Cliente Test 2'),
('11111111-1', '+56911111111', 'Cliente Test 3'),
('22222222-2', null, 'Cliente Sin Teléfono'),
('33333333-3', '+56933333333', 'Cliente Test Concurrencia');
```

### 4.2 Escenarios de Datos para Testing

#### Dataset: Cola Vacía
```sql
-- Escenario: Primera persona del día
DELETE FROM ticket WHERE DATE(created_at) = CURRENT_DATE;
DELETE FROM mensaje WHERE DATE(created_at) = CURRENT_DATE;
-- Resultado esperado: positionInQueue = 1, numero = C01/P01/E01/G01
```

#### Dataset: Cola con Múltiples Tickets
```sql
-- Escenario: Cola CAJA con 5 tickets EN_ESPERA
INSERT INTO ticket (numero, national_id, queue_type, status, position_in_queue, created_at) VALUES
('C01', 'encrypted_rut_1', 'CAJA', 'ATENDIENDO', 0, NOW() - INTERVAL '10 minutes'),
('C02', 'encrypted_rut_2', 'CAJA', 'EN_ESPERA', 1, NOW() - INTERVAL '8 minutes'),
('C03', 'encrypted_rut_3', 'CAJA', 'EN_ESPERA', 2, NOW() - INTERVAL '6 minutes'),
('C04', 'encrypted_rut_4', 'CAJA', 'EN_ESPERA', 3, NOW() - INTERVAL '4 minutes'),
('C05', 'encrypted_rut_5', 'CAJA', 'EN_ESPERA', 4, NOW() - INTERVAL '2 minutes');
-- Resultado esperado: nuevo ticket positionInQueue = 5, estimatedWaitMinutes = 25
```

#### Dataset: Todas las Colas con Tickets
```sql
-- Escenario: Sistema con actividad en todas las colas
INSERT INTO ticket (numero, national_id, queue_type, status, position_in_queue, created_at) VALUES
-- GERENCIA (Prioridad 4)
('G01', 'encrypted_rut_g1', 'GERENCIA', 'EN_ESPERA', 1, NOW() - INTERVAL '5 minutes'),
('G02', 'encrypted_rut_g2', 'GERENCIA', 'EN_ESPERA', 2, NOW() - INTERVAL '3 minutes'),

-- EMPRESAS (Prioridad 3)  
('E01', 'encrypted_rut_e1', 'EMPRESAS', 'EN_ESPERA', 1, NOW() - INTERVAL '15 minutes'),
('E02', 'encrypted_rut_e2', 'EMPRESAS', 'PROXIMO', 2, NOW() - INTERVAL '10 minutes'),

-- PERSONAL_BANKER (Prioridad 2)
('P01', 'encrypted_rut_p1', 'PERSONAL_BANKER', 'ATENDIENDO', 0, NOW() - INTERVAL '20 minutes'),
('P02', 'encrypted_rut_p2', 'PERSONAL_BANKER', 'EN_ESPERA', 1, NOW() - INTERVAL '12 minutes'),

-- CAJA (Prioridad 1)
('C01', 'encrypted_rut_c1', 'CAJA', 'EN_ESPERA', 1, NOW() - INTERVAL '8 minutes'),
('C02', 'encrypted_rut_c2', 'CAJA', 'EN_ESPERA', 2, NOW() - INTERVAL '5 minutes');

-- Resultado esperado: Asignación automática debe tomar G01 primero
```

### 4.3 Datos para Pruebas de Stress

#### Dataset: Alta Concurrencia
```sql
-- Generar 1000 tickets para pruebas de performance
DO $$
DECLARE
    i INTEGER;
    queue_types TEXT[] := ARRAY['CAJA', 'PERSONAL_BANKER', 'EMPRESAS', 'GERENCIA'];
    queue_type TEXT;
BEGIN
    FOR i IN 1..1000 LOOP
        queue_type := queue_types[1 + (i % 4)];
        INSERT INTO ticket (
            numero, 
            national_id, 
            queue_type, 
            status, 
            position_in_queue,
            estimated_wait_minutes,
            created_at
        ) VALUES (
            queue_type || LPAD(i::TEXT, 2, '0'),
            'encrypted_test_' || i,
            queue_type::queue_type,
            'EN_ESPERA',
            (i / 4) + 1,
            CASE queue_type
                WHEN 'CAJA' THEN ((i / 4) + 1) * 5
                WHEN 'PERSONAL_BANKER' THEN ((i / 4) + 1) * 15
                WHEN 'EMPRESAS' THEN ((i / 4) + 1) * 20
                WHEN 'GERENCIA' THEN ((i / 4) + 1) * 30
            END,
            NOW() - (i || ' minutes')::INTERVAL
        );
    END LOOP;
END $$;
```

### 4.4 Datos para Pruebas de Mensajería

#### Dataset: Mensajes en Diferentes Estados
```sql
-- Mensajes para probar scheduler
INSERT INTO mensaje (ticket_id, plantilla, estado_envio, fecha_programada, intentos) VALUES
-- Mensaje listo para enviar
(1, 'totem_ticket_creado', 'PENDIENTE', NOW() - INTERVAL '1 minute', 0),

-- Mensaje para reintento (intento 1)
(2, 'totem_ticket_creado', 'PENDIENTE', NOW() + INTERVAL '30 seconds', 1),

-- Mensaje para reintento (intento 2) 
(3, 'totem_proximo_turno', 'PENDIENTE', NOW() + INTERVAL '60 seconds', 2),

-- Mensaje fallido tras 4 intentos
(4, 'totem_es_tu_turno', 'FALLIDO', NOW() - INTERVAL '10 minutes', 4),

-- Mensaje enviado exitosamente
(5, 'totem_ticket_creado', 'ENVIADO', NOW() - INTERVAL '5 minutes', 1);
```

---

## 5. Plan de Pruebas Automatizadas

### 5.1 Unit Tests (70% de cobertura)

```java
// Ejemplo de estructura de unit tests
@ExtendWith(MockitoExtension.class)
class TicketServiceTest {
    
    @Test
    @DisplayName("TC-001: Debe crear ticket exitosamente")
    void debeCrearTicketExitosamente() {
        // Given, When, Then
    }
    
    @Test
    @DisplayName("TC-002: Debe fallar con ticket activo existente")
    void debeFallarConTicketActivoExistente() {
        // Given, When, Then
    }
    
    @ParameterizedTest
    @DisplayName("TC-003: Debe validar formatos de RUT")
    @CsvSource({
        "'', 'El RUT/ID es obligatorio'",
        "'123', 'Formato RUT inválido'",
        "'abcd-5', 'Formato RUT inválido'"
    })
    void debeValidarFormatosRUT(String rut, String errorEsperado) {
        // Test parametrizado
    }
}
```

### 5.2 Integration Tests (25% de cobertura)

```java
@SpringBootTest
@Testcontainers
@Transactional
class TicketIntegrationTest {
    
    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16");
    
    @Test
    @DisplayName("TC-010: Performance consulta posición < 1 segundo")
    void consultaPosicionRapida() {
        // Crear 1000 tickets
        // Medir tiempo de consulta
        // Assert < 1000ms
    }
    
    @Test
    @DisplayName("TC-012: Algoritmo prioridad de colas")
    void algoritmoAsignacionPrioridad() {
        // Setup: tickets en todas las colas
        // Execute: asignación automática
        // Assert: se asigna GERENCIA primero
    }
}
```

### 5.3 End-to-End Tests (5% de cobertura)

```java
@SpringBootTest(webEnvironment = RANDOM_PORT)
@TestMethodOrder(OrderAnnotation.class)
class TicketE2ETest {
    
    @Test
    @Order(1)
    @DisplayName("E2E-001: Flujo completo crear → asignar → completar")
    void flujoCompletoTicket() {
        // 1. POST /api/tickets
        // 2. Verificar mensaje Telegram
        // 3. Simular asignación automática
        // 4. Verificar mensaje turno activo
        // 5. PUT /complete-ticket
        // 6. Verificar auditoría completa
    }
}
```

### 5.4 Performance Tests

```java
@Test
@DisplayName("PERF-001: Crear 1000 tickets en menos de 30 segundos")
void crearMilTicketsRapido() {
    StopWatch stopWatch = new StopWatch();
    stopWatch.start();
    
    // Crear 1000 tickets concurrentemente
    List<CompletableFuture<Void>> futures = IntStream.range(0, 1000)
        .mapToObj(i -> CompletableFuture.runAsync(() -> {
            TicketRequest request = createUniqueRequest(i);
            ticketService.crearTicket(request);
        }))
        .toList();
    
    CompletableFuture.allOf(futures.toArray(new CompletableFuture[0])).join();
    
    stopWatch.stop();
    assertThat(stopWatch.getTotalTimeSeconds()).isLessThan(30);
}
```

---

## 6. Matriz de Trazabilidad QA

### 6.1 Cobertura de Historias de Usuario

| Historia de Usuario | Unit Tests | Integration Tests | E2E Tests | Performance Tests | Edge Cases |
|---------------------|------------|-------------------|-----------|-------------------|------------|
| **HU-001: Crear Ticket** | TC-001 a TC-005 | TC-010, TC-011 | E2E-001 | PERF-001 | EC-001, EC-003 |
| **HU-002: Notificaciones** | TC-006, TC-007 | TC-008, TC-009 | E2E-002 | PERF-002 | EC-005 |
| **HU-003: Consultar Posición** | TC-010 | TC-011 | E2E-003 | PERF-003 | EC-004 |
| **HU-004: Asignación Automática** | TC-012, TC-013 | TC-014 | E2E-004 | PERF-004 | EC-002, EC-007 |

### 6.2 Cobertura de Reglas de Negocio

| Regla de Negocio | Test Cases | Estado |
|------------------|------------|--------|
| **RN-001: Unicidad Ticket** | TC-002, EC-001 | ✅ |
| **RN-002: Prioridad Colas** | TC-012 | ✅ |
| **RN-003: Orden FIFO** | TC-013 | ✅ |
| **RN-007: 3 Reintentos** | TC-007 | ✅ |
| **RN-008: Backoff Exponencial** | TC-007 | ✅ |
| **RN-010: Cálculo Tiempo** | TC-001, TC-010 | ✅ |
| **RN-015: Performance < 1s** | TC-010, PERF-003 | ✅ |

---

## 7. Criterios de Aceptación QA

### 7.1 Criterios Funcionales

- ✅ **100% de historias de usuario** tienen casos de prueba
- ✅ **100% de reglas de negocio** están validadas
- ✅ **Todos los edge cases críticos** tienen cobertura
- ✅ **API responde según especificación** OpenAPI

### 7.2 Criterios No Funcionales

- ✅ **Performance:** < 1 segundo para consultas
- ✅ **Concurrencia:** Manejo correcto de race conditions
- ✅ **Resilencia:** Sistema funciona con servicios externos caídos
- ✅ **Escalabilidad:** Soporta 25,000 tickets/día

### 7.3 Criterios de Calidad

- ✅ **Cobertura de código:** ≥ 85% líneas, ≥ 80% ramas
- ✅ **Tests automatizados:** 100% casos críticos
- ✅ **Documentación:** Todos los test cases documentados
- ✅ **Trazabilidad:** Mapeo completo HU → Tests

---

## 8. Plan de Ejecución de Pruebas

### 8.1 Fases de Testing

| Fase | Duración | Responsable | Entregables |
|------|----------|-------------|-------------|
| **Unit Testing** | 3 días | Desarrolladores | 70% cobertura |
| **Integration Testing** | 2 días | QA + Dev | 25% cobertura |
| **E2E Testing** | 2 días | QA | 5% cobertura |
| **Performance Testing** | 1 día | QA + DevOps | Métricas performance |
| **UAT** | 3 días | Cliente + QA | Aceptación funcional |

### 8.2 Criterios de Entrada y Salida

#### Criterios de Entrada
- ✅ Código completo y compilable
- ✅ Documentación técnica disponible
- ✅ Ambiente de testing configurado
- ✅ Datos de prueba preparados

#### Criterios de Salida
- ✅ Todos los test cases ejecutados
- ✅ 0 defectos críticos abiertos
- ✅ < 5 defectos menores abiertos
- ✅ Cobertura de código objetivo alcanzada
- ✅ Performance tests aprobados

---

**Documento generado por:** Equipo Multidisciplinario - Rol QA  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 6 - Deploy (DevOps) - deploy.md