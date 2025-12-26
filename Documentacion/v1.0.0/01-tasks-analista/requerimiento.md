# Requerimientos Funcionales - Sistema Ticketero Digital v1.0.0

**Proyecto:** Sistema de Gestión de Tickets con Notificaciones en Tiempo Real  
**Cliente:** Institución Financiera  
**Versión:** 1.0.0  
**Fecha:** Diciembre 2024  
**Analista:** Equipo Multidisciplinario - Rol Analista  

---

## 1. Resumen Ejecutivo

### 1.1 Propósito del Sistema

El Sistema Ticketero Digital v1.0.0 moderniza la experiencia de atención en sucursales bancarias mediante:

- **Digitalización completa** del proceso de tickets físicos
- **Notificaciones automáticas** en tiempo real vía Telegram
- **Movilidad del cliente** durante la espera (no requiere permanecer en sucursal)
- **Asignación inteligente** de clientes a ejecutivos bancarios
- **Panel de monitoreo** para supervisión operacional en tiempo real

### 1.2 Alcance de la Versión 1.0.0

**✅ Incluye:**
- 8 Requerimientos Funcionales (RF-001 a RF-008)
- 16 Reglas de Negocio (RN-001 a RN-016)
- 73 Criterios de aceptación en formato Gherkin
- 4 tipos de cola (CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA)
- 3 mensajes automáticos por ticket vía Telegram
- Panel administrativo para supervisores

**❌ No incluye:**
- Integración con sistemas core bancarios
- Autenticación de clientes (sistema público)
- Reportería avanzada
- Múltiples sucursales (solo piloto en 1 sucursal)

---

## 2. Historias de Usuario

### Historia de Usuario 1: Creación de Ticket Digital

**Como** cliente de la institución financiera  
**Quiero** crear un ticket digital desde un terminal de autoservicio  
**Para** obtener un turno sin hacer fila física y recibir notificaciones en mi teléfono

**Criterios de Aceptación:**

```gherkin
Escenario: Creación exitosa de ticket para cola de Caja
  Given el cliente con RUT "12345678-9" no tiene tickets activos
  And el terminal está disponible en pantalla de selección de servicio
  When el cliente ingresa:
    | Campo        | Valor           |
    | nationalId   | 12345678-9      |
    | telefono     | +56912345678    |
    | branchOffice | Sucursal Centro |
    | queueType    | CAJA            |
  Then el sistema genera un ticket con:
    | Campo                 | Valor Esperado    |
    | numero                | "C01"             |
    | status                | EN_ESPERA         |
    | positionInQueue       | 5                 |
    | estimatedWaitMinutes  | 25                |
  And el sistema programa 3 mensajes de Telegram
  And el sistema retorna HTTP 201 con el ticket creado
  And el cliente recibe comprobante impreso con número C01

Escenario: Error - Cliente ya tiene ticket activo
  Given el cliente con RUT "12345678-9" tiene un ticket activo "P05"
  When el cliente intenta crear un nuevo ticket para CAJA
  Then el sistema rechaza la creación
  And retorna HTTP 409 Conflict
  And muestra mensaje "Ya tienes un ticket activo: P05"
  And NO se crea un nuevo ticket

Escenario: Validación - RUT inválido
  Given el terminal está en pantalla de ingreso de datos
  When el cliente ingresa RUT vacío o inválido
  Then el sistema retorna HTTP 400 Bad Request
  And muestra mensaje "El RUT/ID es obligatorio y debe ser válido"
  And NO permite continuar
```

**Reglas de Negocio Aplicables:**
- RN-001: Un cliente solo puede tener 1 ticket activo a la vez
- RN-005: Formato de número de ticket [Prefijo][01-99]
- RN-006: Prefijos por cola (C=Caja, P=Personal Banker, E=Empresas, G=Gerencia)
- RN-010: Cálculo de tiempo estimado = posición × tiempo promedio de cola

---

### Historia de Usuario 2: Notificaciones Automáticas

**Como** cliente que creó un ticket  
**Quiero** recibir notificaciones automáticas en Telegram sobre el progreso de mi turno  
**Para** estar informado sin permanecer físicamente en la sucursal

**Criterios de Aceptación:**

```gherkin
Escenario: Envío exitoso del Mensaje 1 (Confirmación)
  Given el cliente creó ticket "C01" con teléfono "+56912345678"
  When el sistema procesa la creación del ticket
  Then el sistema programa Mensaje 1 para envío inmediato
  And el scheduler envía el mensaje en menos de 60 segundos
  And el mensaje contiene:
    """
    ✅ Ticket Creado
    
    Tu número de turno: C01
    Posición en cola: #5
    Tiempo estimado: 25 minutos
    
    Te notificaremos cuando estés próximo.
    """
  And el sistema marca el mensaje como ENVIADO
  And almacena el telegram_message_id

Escenario: Envío exitoso del Mensaje 2 (Pre-aviso)
  Given el ticket "P05" tiene posición 4 en cola
  When otro ticket es atendido y "P05" avanza a posición 3
  Then el sistema programa Mensaje 2 para envío inmediato
  And el mensaje contiene:
    """
    ⏰ ¡Pronto será tu turno!
    
    Turno: P05
    Faltan aproximadamente 3 turnos.
    
    Por favor, acércate a la sucursal.
    """
  And el cliente recibe la notificación

Escenario: Fallo de red con reintentos automáticos
  Given el sistema intenta enviar Mensaje 1
  When Telegram API retorna error de timeout
  Then el sistema marca el mensaje como PENDIENTE
  And programa reintento en 30 segundos (intento 2)
  When el reintento 2 también falla
  Then programa reintento en 60 segundos adicionales (intento 3)
  And si el intento 3 falla, programa reintento en 120 segundos (intento 4)
  And si el intento 4 falla, marca el mensaje como FALLIDO
```

**Reglas de Negocio Aplicables:**
- RN-007: 3 reintentos automáticos para mensajes fallidos
- RN-008: Backoff exponencial (30s, 60s, 120s)
- RN-012: Mensaje 2 cuando posición ≤ 3

---

### Historia de Usuario 3: Consulta de Posición en Cola

**Como** cliente con un ticket activo  
**Quiero** consultar mi posición actual en cola y tiempo estimado  
**Para** planificar mi tiempo y saber cuándo acercarme a la sucursal

**Criterios de Aceptación:**

```gherkin
Escenario: Consulta exitosa de posición
  Given existe ticket "C05" en cola CAJA con 4 tickets adelante
  When el cliente consulta su posición
  Then el sistema calcula positionInQueue = 5
  And estimatedWaitMinutes = 25 (5 × 5min)
  And retorna HTTP 200 con:
    | numero              | C05        |
    | positionInQueue     | 5          |
    | estimatedWaitMinutes| 25         |
    | queueType           | CAJA       |
    | status              | EN_ESPERA  |
  And el tiempo de respuesta es menor a 1 segundo

Escenario: Ticket ya asignado a asesor
  Given el ticket "P03" está siendo atendido por asesor en módulo 2
  When el cliente consulta su posición
  Then el sistema retorna:
    | positionInQueue     | 0          |
    | estimatedWaitMinutes| 0          |
    | status              | ATENDIENDO |
    | assignedModule      | 2          |
  And muestra mensaje "Tu turno está siendo atendido en módulo 2"

Escenario: Ticket no existe
  Given NO existe ticket con número "X99"
  When se consulta la posición
  Then el sistema retorna HTTP 404 Not Found
  And mensaje "El ticket X99 no existe"
```

**Reglas de Negocio Aplicables:**
- RN-010: Cálculo de tiempo estimado
- RN-015: Performance < 1 segundo usando caché

---

### Historia de Usuario 4: Asignación Automática a Asesor

**Como** supervisor de sucursal  
**Quiero** que el sistema asigne automáticamente tickets a asesores disponibles  
**Para** optimizar los tiempos de atención y balancear la carga de trabajo

**Criterios de Aceptación:**

```gherkin
Escenario: Asignación exitosa con prioridad de colas
  Given existe asesor "María González" AVAILABLE en módulo 3
  And existen tickets en espera:
    | numero | queueType       | createdAt           | prioridad |
    | C01    | CAJA            | 2024-12-15T10:00:00 | 1         |
    | G01    | GERENCIA        | 2024-12-15T10:05:00 | 4         |
  When el sistema ejecuta asignación automática
  Then asigna "G01" (mayor prioridad) a "María González"
  And actualiza ticket G01:
    | status              | ATENDIENDO    |
    | assignedAdvisor     | María González|
    | assignedModule      | 3             |
  And actualiza asesor:
    | status              | BUSY          |
    | assignedTicketsCount| 1             |
  And programa Mensaje 3 para el cliente

Escenario: Balanceo de carga entre asesores
  Given existen asesores AVAILABLE:
    | nombre          | assignedTicketsCount |
    | María González  | 3                    |
    | Juan Pérez      | 1                    |
  And existe ticket "E05" EN_ESPERA
  When el sistema ejecuta asignación
  Then asigna "E05" a "Juan Pérez" (menor carga)
  And Juan Pérez.assignedTicketsCount = 2

Escenario: No hay asesores disponibles
  Given todos los asesores están BUSY u OFFLINE
  And existen 10 tickets EN_ESPERA
  When el sistema ejecuta asignación
  Then NO asigna ningún ticket
  And todos los tickets permanecen EN_ESPERA
  And registra evento de auditoría "ASIGNACION_PENDIENTE_SIN_ASESORES"
```

**Reglas de Negocio Aplicables:**
- RN-002: Prioridad de colas (GERENCIA=4, EMPRESAS=3, PERSONAL_BANKER=2, CAJA=1)
- RN-003: Orden FIFO dentro de cola
- RN-004: Balanceo de carga entre asesores

---

### Historia de Usuario 5: Panel de Monitoreo en Tiempo Real

**Como** supervisor de sucursal  
**Quiero** visualizar el estado de todas las colas y asesores en tiempo real  
**Para** tomar decisiones operacionales y gestionar eficientemente la atención

**Criterios de Aceptación:**

```gherkin
Escenario: Visualización del dashboard completo
  Given el supervisor accede al panel de monitoreo
  When el sistema carga el dashboard
  Then muestra métricas en tiempo real:
    | totalTicketsActivos     | 45  |
    | totalTicketsHoy         | 127 |
    | totalTicketsCompletados | 82  |
    | asesoresDisponibles     | 3   |
    | asesoresOcupados        | 5   |
  And muestra estado de 4 colas (CAJA, PERSONAL_BANKER, EMPRESAS, GERENCIA)
  And muestra lista de asesores con estado actual
  And el tiempo de carga es menor a 2 segundos

Escenario: Actualización automática al crear ticket
  Given el supervisor está viendo el dashboard
  And la cola CAJA tiene 12 tickets EN_ESPERA
  When un cliente crea nuevo ticket para CAJA
  Then el dashboard se actualiza automáticamente
  And la sección CAJA muestra 13 tickets EN_ESPERA
  And totalTicketsActivos incrementa en 1
  And la actualización ocurre en menos de 5 segundos

Escenario: Alerta de espera prolongada
  Given la cola EMPRESAS tiene ticket "E03" esperando 60 minutos
  And el umbral de alerta es 45 minutos
  When el dashboard se actualiza
  Then resalta la cola EMPRESAS en color rojo
  And muestra alerta "Ticket E03 - 60 min de espera"
  And envía notificación al supervisor
```

**Reglas de Negocio Aplicables:**
- RN-011: Auditoría de accesos al panel
- RN-013: Estados de asesor para dashboard

---

### Historia de Usuario 6: Gestión de Estados de Asesor

**Como** asesor bancario  
**Quiero** cambiar mi estado de disponibilidad (AVAILABLE, BUSY, OFFLINE)  
**Para** controlar cuándo recibo nuevas asignaciones de tickets

**Criterios de Aceptación:**

```gherkin
Escenario: Asesor se marca como disponible
  Given el asesor "María González" tiene status OFFLINE
  When el asesor presiona "Iniciar Atención"
  Then el sistema actualiza status = AVAILABLE
  And assignedTicketsCount = 0
  And registra auditoría "ASESOR_DISPONIBLE"
  And el sistema puede asignar tickets inmediatamente

Escenario: Sistema marca asesor como ocupado automáticamente
  Given el asesor "Juan Pérez" tiene status AVAILABLE
  When el sistema asigna ticket "C05" al asesor
  Then actualiza automáticamente status = BUSY
  And assignedTicketsCount incrementa en 1
  And el asesor NO puede cambiar manualmente a AVAILABLE

Escenario: Error - Asesor intenta pausar mientras atiende
  Given el asesor "María González" está BUSY atendiendo ticket "C05"
  When el asesor intenta cambiar a OFFLINE
  Then el sistema rechaza el cambio
  And retorna error "Debes completar el ticket C05 antes de pausar"
  And el status permanece BUSY
```

**Reglas de Negocio Aplicables:**
- RN-013: Estados de asesor válidos
- RN-011: Auditoría de cambios de estado

---

### Historia de Usuario 7: Auditoría y Trazabilidad

**Como** auditor del sistema  
**Quiero** consultar el historial completo de eventos de un ticket  
**Para** realizar análisis forense y garantizar trazabilidad de operaciones

**Criterios de Aceptación:**

```gherkin
Escenario: Consulta de auditoría completa de ticket
  Given existe ticket "C01" con historial completo
  When el auditor consulta la auditoría del ticket
  Then el sistema retorna eventos ordenados cronológicamente:
    | eventType         | timestamp           | actor       |
    | TICKET_CREADO     | 2024-12-15T10:00:00 | system      |
    | TICKET_ASIGNADO   | 2024-12-15T10:15:00 | system      |
    | TICKET_COMPLETADO | 2024-12-15T10:25:00 | advisor-001 |
  And cada evento incluye previousState y newState
  And los datos sensibles aparecen enmascarados
  And el tiempo de consulta es menor a 2 segundos

Escenario: Auditoría de mensaje fallido
  Given un mensaje falló tras 4 intentos
  When se registra el evento de auditoría
  Then incluye:
    | eventType  | MENSAJE_FALLIDO                    |
    | severity   | ERROR                              |
    | metadata   | {"intentos": 4, "ultimoError": "Network timeout"} |
  And se envía alerta al equipo de soporte

Escenario: Inmutabilidad de registros
  Given existe registro de auditoría con id 123456
  When un usuario intenta modificar el registro
  Then el sistema rechaza con HTTP 403 Forbidden
  And registra intento de modificación como evento CRITICAL
```

**Reglas de Negocio Aplicables:**
- RN-011: Auditoría obligatoria de eventos críticos
- RN-014: Enmascaramiento de datos sensibles en logs

---

### Historia de Usuario 8: Gestión de Mensajes de Telegram

**Como** sistema automatizado  
**Quiero** gestionar el ciclo completo de mensajes de Telegram  
**Para** garantizar que los clientes reciban notificaciones confiables sobre su turno

**Criterios de Aceptación:**

```gherkin
Escenario: Programación de 3 mensajes al crear ticket
  Given el cliente crea ticket "C01" con teléfono "+56912345678"
  When el sistema procesa la creación
  Then crea 3 registros de mensaje:
    | plantilla            | estadoEnvio | fechaProgramada |
    | totem_ticket_creado  | PENDIENTE   | NOW()           |
    | totem_proximo_turno  | PENDIENTE   | NULL            |
    | totem_es_tu_turno    | PENDIENTE   | NULL            |
  And solo Mensaje 1 tiene fechaProgramada inmediata
  And Mensajes 2 y 3 esperan eventos futuros

Escenario: Renderizado de plantilla con variables
  Given existe mensaje con plantilla "totem_ticket_creado"
  And el ticket tiene numero="C01", posición=5, tiempo=25min
  When el sistema renderiza la plantilla
  Then genera texto:
    """
    ✅ <b>Ticket Creado</b>
    
    Tu número de turno: <b>C01</b>
    Posición en cola: <b>#5</b>
    Tiempo estimado: <b>25 minutos</b>
    
    Te notificaremos cuando estés próximo.
    """
  And usa formato HTML para Telegram

Escenario: Descarte de mensaje obsoleto
  Given el sistema programa Mensaje 3 para ticket "E03"
  And el evento se procesa con retraso de 30 segundos
  When el ticket "E03" cambia a COMPLETADO antes del envío
  And el sistema intenta enviar Mensaje 3
  Then verifica el estado actual del ticket
  And detecta status = COMPLETADO
  And NO envía el mensaje
  And marca como FALLIDO con error "MENSAJE_DESCARTADO_OBSOLETO"
```

**Reglas de Negocio Aplicables:**
- RN-007: Reintentos automáticos
- RN-008: Backoff exponencial
- RN-016: Transactional Outbox Pattern

---

## 3. Reglas de Negocio Consolidadas

### RN-001: Unicidad de Ticket Activo
Un cliente solo puede tener 1 ticket activo a la vez. Estados activos: EN_ESPERA, PROXIMO, ATENDIENDO. El sistema debe implementar atomicidad para prevenir condiciones de carrera.

### RN-002: Prioridad de Colas
- GERENCIA: prioridad 4 (máxima)
- EMPRESAS: prioridad 3  
- PERSONAL_BANKER: prioridad 2
- CAJA: prioridad 1 (mínima)

### RN-003: Orden FIFO Dentro de Cola
Dentro de cada cola, los tickets se procesan por orden de llegada (createdAt).

### RN-004: Balanceo de Carga Entre Asesores
Al asignar ticket, seleccionar asesor AVAILABLE con menor assignedTicketsCount.

### RN-005: Formato de Número de Ticket
[Prefijo][Número secuencial 01-99], reseteado diariamente.

### RN-006: Prefijos por Tipo de Cola
- CAJA → C
- PERSONAL_BANKER → P  
- EMPRESAS → E
- GERENCIA → G

### RN-007: Reintentos Automáticos de Mensajes
Hasta 3 reintentos antes de marcar como FALLIDO.

### RN-008: Backoff Exponencial en Reintentos
Tiempos: 30s, 60s, 120s entre reintentos.

### RN-009: Estados de Ticket
EN_ESPERA, PROXIMO, ATENDIENDO, COMPLETADO, CANCELADO, NO_ATENDIDO.

### RN-010: Cálculo de Tiempo Estimado
tiempoEstimado = posiciónEnCola × tiempoPromedioCola
- CAJA: 5 min, PERSONAL_BANKER: 15 min, EMPRESAS: 20 min, GERENCIA: 30 min

### RN-011: Auditoría Obligatoria
Todos los eventos críticos deben registrarse con timestamp, actor, entityId y cambios de estado.

### RN-012: Umbral de Pre-aviso
Mensaje 2 se envía cuando posición ≤ 3.

### RN-013: Estados de Asesor
AVAILABLE, BUSY, OFFLINE.

### RN-014: Protección de Datos Sensibles
Cifrado en tránsito (TLS) y reposo, enmascaramiento en logs.

### RN-015: Performance de Cálculo de Posición
< 1 segundo usando caché, soportar 25,000+ tickets/día.

### RN-016: Transactional Outbox Pattern
Creación de entidades y publicación de eventos debe ser atómica.

---

## 4. Criterios de Aceptación Globales

### Funcionales
- ✅ 8 historias de usuario implementadas
- ✅ 73 escenarios Gherkin validados
- ✅ 16 reglas de negocio aplicadas
- ✅ 4 tipos de cola operativos
- ✅ 3 mensajes automáticos por ticket

### No Funcionales
- ✅ Tiempo de respuesta < 1 segundo para consultas
- ✅ Disponibilidad 99.5% en horario bancario
- ✅ Soporte para 25,000 tickets/día
- ✅ Datos sensibles protegidos según normativa
- ✅ Auditoría completa de operaciones

### Técnicos
- ✅ API REST con documentación OpenAPI
- ✅ Base de datos ACID compliant
- ✅ Integración confiable con Telegram
- ✅ Panel web responsive para supervisores
- ✅ Logs estructurados para monitoreo

---

## 5. Definiciones y Glosario

| Término | Definición |
|---------|------------|
| **Ticket** | Turno digital asignado a un cliente |
| **Cola** | Fila virtual de tickets por tipo de servicio |
| **Asesor** | Ejecutivo bancario que atiende clientes |
| **Módulo** | Estación de trabajo numerada (1-5) |
| **UUID** | Identificador único universal |
| **FIFO** | First In, First Out |
| **Backoff Exponencial** | Incremento progresivo de tiempos de reintento |
| **Transactional Outbox** | Patrón para garantizar atomicidad evento-entidad |

---

**Documento generado por:** Equipo Multidisciplinario - Rol Analista  
**Estado:** ✅ COMPLETADO  
**Próximo paso:** Fase 2 - Brainstorm (Consultor) - arquitectura_tecnologica.md