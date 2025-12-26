# Despliegue Ticketero v2.0 - Documentación

## 📋 Resumen del Despliegue

**Fecha**: 24 de Diciembre, 2025  
**Versión**: v2.0.0  
**Estado**: ✅ Completado Exitosamente  
**Tiempo Total**: ~45 minutos  

## 🏗️ Arquitectura Desplegada

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Client    │────▶│  REST API   │────▶│  PostgreSQL │
└─────────────┘     └──────┬──────┘     └─────────────┘
                          │
                    ┌─────▼─────┐
                    │  Outbox   │
                    │  Pattern  │
                    └─────┬─────┘
                          │
                    ┌─────▼─────┐     ┌─────────────┐
                    │ RabbitMQ  │────▶│   Workers   │
                    └───────────┘     └──────┬──────┘
                                             │
                                      ┌──────▼──────┐
                                      │  Telegram   │
                                      │    Bot      │
                                      └─────────────┘
```

## 🐳 Servicios Desplegados

| Servicio | Imagen | Puerto | Estado | Health Check |
|----------|--------|--------|--------|--------------|
| **Ticketero API** | `ticketero-app:latest` | 8080 | ✅ Healthy | http://localhost:8080/actuator/health |
| **PostgreSQL** | `postgres:16-alpine` | 5432 | ✅ Healthy | Conexión DB verificada |
| **RabbitMQ** | `rabbitmq:3.13-management-alpine` | 5672, 15672 | ✅ Healthy | http://localhost:15672 |

## ⚙️ Configuración Aplicada

### Variables de Entorno (.env)
```bash
# Database
DATABASE_URL=jdbc:postgresql://postgres:5432/ticketero
DATABASE_USERNAME=dev
DATABASE_PASSWORD=dev123

# RabbitMQ
RABBITMQ_HOST=rabbitmq
RABBITMQ_USERNAME=dev
RABBITMQ_PASSWORD=dev123

# Telegram (Demo)
TELEGRAM_BOT_TOKEN=demo-token-for-development
TELEGRAM_CHAT_ID=demo-chat-id-for-development
```

### Recursos Asignados
- **CPU**: Compartido del host
- **Memoria**: Sin límites específicos
- **Almacenamiento**: Volumen persistente para PostgreSQL
- **Red**: Red interna Docker `ticketero_ticketero-network`

## 🔧 Pasos de Despliegue Ejecutados

### 1. Preparación del Entorno
```bash
# Verificación de Docker
docker --version  # ✅ v29.1.2
docker compose version  # ✅ v2.40.3

# Configuración de variables
cp .env.example .env
# Actualización con hostnames Docker
```

### 2. Construcción y Despliegue
```bash
# Despliegue inicial
docker compose up -d

# Resolución de problemas de conectividad
docker compose down -v
# Actualización de .env con hostnames correctos
docker compose up -d
```

### 3. Verificación Post-Despliegue
```bash
# Health checks
curl http://localhost:8080/actuator/health  # ✅ UP
curl http://localhost:8080/api/admin/dashboard  # ✅ Datos iniciales
curl -u dev:dev123 http://localhost:15672/api/overview  # ✅ RabbitMQ OK
```

## 📊 Estado Final del Sistema

### Base de Datos
- **PostgreSQL 16**: Inicializada con esquema Flyway
- **Tablas**: 6 tablas creadas (tickets, advisors, outbox_messages, etc.)
- **Conexiones**: Pool HikariCP configurado (5-15 conexiones)

### Colas RabbitMQ
- **Exchange**: `ticketero-exchange` (topic)
- **Colas Creadas**: 4 colas automáticas
  - `caja-queue`
  - `personal-queue` 
  - `empresas-queue`
  - `gerencia-queue`
- **Workers**: 3 consumers por cola (12 total)

### Aplicación Spring Boot
- **Puerto**: 8080
- **Perfil**: default
- **Asesores**: 5 asesores disponibles
- **Endpoints**: API REST + Actuator habilitados

## 🧪 Pruebas de Funcionalidad

### API Endpoints Verificados
```bash
# Health Check
GET /actuator/health → 200 OK

# Dashboard Admin  
GET /api/admin/dashboard → 200 OK
Response: {"ticketsPorCola": {...}, "estadisticasAsesores": {...}}

# Métricas
GET /actuator/prometheus → 200 OK
```

### Conectividad de Servicios
- ✅ App → PostgreSQL: Conexión exitosa
- ✅ App → RabbitMQ: Colas creadas y consumers activos
- ✅ RabbitMQ Management: UI accesible

## 🚨 Problemas Resueltos

### 1. Error de Conectividad PostgreSQL
**Problema**: App intentaba conectar a `localhost:5432`  
**Solución**: Configurar `DATABASE_URL=jdbc:postgresql://postgres:5432/ticketero`

### 2. Fallo de RabbitMQ (Erlang Cookie)
**Problema**: Error de permisos en `.erlang.cookie`  
**Solución**: `docker compose down -v` y reinicio limpio

### 3. Variables de Entorno
**Problema**: Configuración para localhost en lugar de Docker network  
**Solución**: Actualización de `.env` con hostnames de servicios Docker

## 📈 Métricas de Despliegue

- **Tiempo de Build**: ~3 minutos (imagen Java 21 + dependencias)
- **Tiempo de Startup**: ~35 segundos (Spring Boot + JPA + RabbitMQ)
- **Tamaño de Imagen**: ~300MB (optimizada multi-stage)
- **Memoria Utilizada**: ~512MB por contenedor de app

## 🔗 URLs de Acceso

| Servicio | URL | Credenciales |
|----------|-----|--------------|
| **API Principal** | http://localhost:8080 | N/A |
| **Health Check** | http://localhost:8080/actuator/health | N/A |
| **Admin Dashboard** | http://localhost:8080/api/admin/dashboard | N/A |
| **RabbitMQ Management** | http://localhost:15672 | dev / dev123 |
| **Métricas Prometheus** | http://localhost:8080/actuator/prometheus | N/A |

## 🎯 Próximos Pasos

### Para Desarrollo
1. Configurar Telegram Bot real (actualizar `.env`)
2. Implementar autenticación JWT
3. Agregar tests de integración

### Para Producción
1. Configurar límites de recursos Docker
2. Implementar SSL/TLS
3. Configurar backup automático de PostgreSQL
4. Monitoreo con Grafana + Prometheus

## 📝 Comandos Útiles

```bash
# Ver estado de servicios
docker compose ps

# Ver logs en tiempo real
docker compose logs -f app

# Reiniciar solo la aplicación
docker compose restart app

# Parar todo el stack
docker compose down

# Parar y limpiar volúmenes
docker compose down -v
```

---

**Despliegue realizado por**: Amazon Q Developer  
**Documentación generada**: 2025-12-24 21:00 UTC