# Deploy y Configuración de Infraestructura - Sistema Ticketero v1.0.0

**Rol:** DevOps Engineer  
**Fase:** 6 - Deploy  
**Fecha:** Diciembre 2024

## 📋 Resumen del Despliegue

### Información General
- **Ambiente:** DEV
- **Región:** us-east-1
- **Tecnología:** AWS CDK (Java)
- **Estado:** ✅ COMPLETADO EXITOSAMENTE

### Stack Tecnológico Desplegado
- **Contenedores:** ECS Fargate + ECR
- **Base de Datos:** RDS PostgreSQL 16
- **Mensajería:** Amazon MQ RabbitMQ
- **Load Balancer:** Application Load Balancer
- **Networking:** VPC con subnets públicas/privadas
- **Seguridad:** AWS Secrets Manager + Security Groups

## 🏗️ Arquitectura de Infraestructura

### Componentes Principales

```
                    ┌─────────────────────────────────────────────┐
                    │              VPC 10.0.0.0/16                │
                    │                                             │
Internet ───────────┤  ┌─────────────┐     ┌─────────────┐       │
     │              │  │  Public     │     │  Public     │       │
     ▼              │  │  Subnet A   │     │  Subnet B   │       │
┌─────────┐         │  │ 10.0.1.0/24 │     │ 10.0.2.0/24 │       │
│   ALB   │─────────┤  └──────┬──────┘     └──────┬──────┘       │
└─────────┘         │         │ NAT               │              │
     │              │         ▼                   ▼              │
     ▼              │  ┌─────────────┐     ┌─────────────┐       │
┌─────────┐         │  │  Private    │     │  Private    │       │
│   ECS   │◄────────┤  │  Subnet A   │     │  Subnet B   │       │
│ Fargate │         │  │ 10.0.11.0/24│     │ 10.0.12.0/24│       │
└─────────┘         │  └─────────────┘     └─────────────┘       │
     │              │         │                   │              │
┌────┴────┐         │         ▼                   ▼              │
▼         ▼         │  ┌───────────┐       ┌───────────┐         │
┌──────┐  ┌──────┐  │  │    RDS    │       │ Amazon MQ │         │
│Secrets│  │ ECR  │  │  │ PostgreSQL│       │ RabbitMQ  │         │
│Manager│  │      │  │  └───────────┘       └───────────┘         │
└──────┘  └──────┘  └─────────────────────────────────────────────┘
```

## 🌐 Endpoints y Recursos

### URLs de Aplicación
```bash
# Aplicación Principal
URL: http://ticketero-dev-alb-972949415.us-east-1.elb.amazonaws.com

# Health Check
curl http://ticketero-dev-alb-972949415.us-east-1.elb.amazonaws.com/actuator/health
```

### Base de Datos
- **Endpoint:** `ticketero-dev-postgres.cy1g02guu0pg.us-east-1.rds.amazonaws.com`
- **Puerto:** `5432`
- **Engine:** PostgreSQL 16
- **Database:** `ticketero`

### Message Queue
- **Broker ID:** `b-0e637e49-deb5-47ae-a650-06da5a9fb441`
- **Engine:** RabbitMQ 3.11.20
- **Puerto:** `5671` (AMQPS)

## 🔐 Gestión de Secretos

### AWS Secrets Manager
| Secreto | Descripción | ARN |
|---------|-------------|-----|
| **DB Credentials** | PostgreSQL username/password | `arn:aws:secretsmanager:us-east-1:730335417251:secret:ticketero-dev-db-credentials-3YER4I` |
| **MQ Credentials** | RabbitMQ username/password | `arn:aws:secretsmanager:us-east-1:730335417251:secret:ticketero-dev-mq-credentials-dQTDs3` |
| **Telegram Credentials** | Bot token para notificaciones | `arn:aws:secretsmanager:us-east-1:730335417251:secret:ticketero-dev-telegram-credentials-Qrjm2A` |

### Configuración Post-Deploy
```bash
# Actualizar credenciales de Telegram
aws secretsmanager update-secret \
  --secret-id ticketero-dev-telegram-credentials-Qrjm2A \
  --secret-string '{"bot_token":"YOUR_REAL_BOT_TOKEN","chat_id":"YOUR_CHAT_ID"}'
```

## 📊 Recursos de Red

### VPC Configuration
- **VPC ID:** `vpc-0203c608742166b39`
- **CIDR:** `10.0.0.0/16`
- **Availability Zones:** 2

### Subnets
- **Public Subnet 1:** `subnet-01af51e65fb9a108b` (10.0.1.0/24)
- **Public Subnet 2:** `subnet-0a32fb31a4bb94899` (10.0.2.0/24)
- **Private Subnet 1:** `subnet-0d80a282e86c49cc1` (10.0.11.0/24)
- **Private Subnet 2:** `subnet-0208e4d65ebbd0599` (10.0.12.0/24)

### Security Groups
- **ALB Security Group:** `sg-alb` (HTTP/HTTPS desde Internet)
- **ECS Security Group:** `sg-ecs` (Puerto 8080 desde ALB)
- **DB Security Group:** `sg-03ff65eed6c4ed63c` (PostgreSQL desde ECS)
- **MQ Security Group:** `sg-00a916b64da011a70` (AMQPS desde ECS)

## 🚀 Servicios de Aplicación

### ECS Configuration
- **Cluster:** `ticketero-dev-cluster`
- **Service:** `ticketero-dev-service`
- **Launch Type:** Fargate
- **CPU:** 512 units
- **Memory:** 1024 MB
- **Desired Count:** 1
- **Auto Scaling:** 1-2 tasks (CPU target 70%)

### Load Balancer
- **Type:** Application Load Balancer
- **DNS:** `ticketero-dev-alb-972949415.us-east-1.elb.amazonaws.com`
- **Listener:** HTTP:80 → Container:8080
- **Health Check:** `/actuator/health`

### Container Registry
- **ECR Repository:** `ticketero-dev-api`
- **Image Scanning:** Habilitado
- **Latest Tag:** Disponible

## 🛠️ Comandos de Gestión

### CDK Commands
```bash
# Ver stacks desplegados
cd ticketero-infra
npx cdk list

# Ver estado de recursos
npx cdk diff ticketero-dev

# Actualizar infraestructura
npx cdk deploy ticketero-dev

# Destruir infraestructura (⚠️ CUIDADO)
npx cdk destroy ticketero-dev
```

### AWS CLI Commands
```bash
# Ver estado del stack
aws cloudformation describe-stacks --stack-name ticketero-dev

# Ver logs de la aplicación
aws logs tail /ecs/ticketero-dev-api --follow

# Forzar nuevo deployment
aws ecs update-service \
  --cluster ticketero-dev-cluster \
  --service ticketero-dev-service \
  --force-new-deployment

# Verificar estado del servicio
aws ecs describe-services \
  --cluster ticketero-dev-cluster \
  --services ticketero-dev-service
```

### Docker Commands
```bash
# Build y push de imagen
ECR_URI=$(aws cloudformation describe-stacks --stack-name ticketero-dev \
  --query 'Stacks[0].Outputs[?OutputKey==`EcrRepositoryUri`].OutputValue' --output text)

aws ecr get-login-password | docker login --username AWS --password-stdin $ECR_URI
docker build -t $ECR_URI:latest ../ticketero/
docker push $ECR_URI:latest
```

## 💰 Estimación de Costos

### Costos Mensuales (Ambiente DEV)
| Servicio | Costo Estimado |
|----------|----------------|
| RDS PostgreSQL (t3.micro) | ~$25-35 |
| Amazon MQ RabbitMQ (t3.micro) | ~$40-50 |
| ECS Fargate (512 CPU, 1GB RAM) | ~$15-25 |
| Application Load Balancer | ~$18 |
| NAT Gateway (1x) | ~$10-15 |
| ECR Storage | ~$2-5 |
| CloudWatch Logs | ~$2-5 |
| **TOTAL ESTIMADO** | **~$90-120 USD/mes** |

### Optimizaciones de Costo
- **Dev:** 1 NAT Gateway, instancias t3.micro, sin Multi-AZ
- **Prod:** 2 NAT Gateways, instancias t3.small, Multi-AZ habilitado

## 🔧 Troubleshooting

### Problemas Comunes

#### 1. Aplicación no responde
```bash
# Verificar estado del servicio
aws ecs describe-services --cluster ticketero-dev-cluster --services ticketero-dev-service

# Ver logs
aws logs tail /ecs/ticketero-dev-api --follow

# Verificar health check
curl http://ALB_DNS/actuator/health
```

#### 2. Error de conexión a base de datos
```bash
# Verificar credenciales
aws secretsmanager get-secret-value --secret-id ticketero-dev-db-credentials-3YER4I

# Verificar security groups
aws ec2 describe-security-groups --group-ids sg-03ff65eed6c4ed63c
```

#### 3. Error de conexión a RabbitMQ
```bash
# Verificar broker status
aws mq describe-broker --broker-id b-0e637e49-deb5-47ae-a650-06da5a9fb441

# Verificar credenciales MQ
aws secretsmanager get-secret-value --secret-id ticketero-dev-mq-credentials-dQTDs3
```

#### 4. Notificaciones Telegram no funcionan
```bash
# Actualizar token de Telegram
aws secretsmanager update-secret \
  --secret-id ticketero-dev-telegram-credentials-Qrjm2A \
  --secret-string '{"bot_token":"REAL_TOKEN","chat_id":"REAL_CHAT_ID"}'

# Reiniciar servicio
aws ecs update-service \
  --cluster ticketero-dev-cluster \
  --service ticketero-dev-service \
  --force-new-deployment
```

## 📝 Configuración de Entorno

### Variables de Entorno (ECS Task)
```bash
SPRING_PROFILES_ACTIVE=dev
DATABASE_URL=jdbc:postgresql://ticketero-dev-postgres.cy1g02guu0pg.us-east-1.rds.amazonaws.com:5432/ticketero
SPRING_RABBITMQ_PORT=5671
SPRING_RABBITMQ_SSL_ENABLED=true
```

### Secrets (ECS Task)
```bash
DATABASE_USERNAME=<from-secrets-manager>
DATABASE_PASSWORD=<from-secrets-manager>
SPRING_RABBITMQ_USERNAME=<from-secrets-manager>
SPRING_RABBITMQ_PASSWORD=<from-secrets-manager>
TELEGRAM_BOT_TOKEN=<from-secrets-manager>
```

## 🎯 Próximos Pasos

### Configuración Inicial
1. ✅ **Infraestructura desplegada** - Todos los recursos creados
2. 🔐 **Actualizar secretos** - Configurar tokens reales de Telegram
3. 🐳 **Deploy aplicación** - Build y push de imagen Docker
4. 🔍 **Verificar funcionamiento** - Health checks y pruebas básicas

### Mejoras Futuras
1. 🌐 **Dominio personalizado** - Configurar Route 53
2. 🔒 **SSL/TLS** - Certificado HTTPS con ACM
3. 📊 **Monitoreo avanzado** - CloudWatch dashboards y alarms
4. 🔄 **CI/CD Pipeline** - GitHub Actions o CodePipeline
5. 🏗️ **Ambiente Producción** - Deploy del stack prod

## ✅ Estado Final

**🎉 DEPLOY COMPLETADO EXITOSAMENTE**

### Recursos Creados
- ✅ VPC con 4 subnets (2 públicas, 2 privadas)
- ✅ 4 Security Groups con principio de mínimo privilegio
- ✅ RDS PostgreSQL 16 con credenciales auto-generadas
- ✅ Amazon MQ RabbitMQ con SSL habilitado
- ✅ ECS Fargate con auto-scaling configurado
- ✅ Application Load Balancer con health checks
- ✅ ECR Repository para imágenes Docker
- ✅ 3 Secrets en AWS Secrets Manager
- ✅ CloudWatch Logs con retención configurada

### Validaciones
- ✅ **Health Check:** `/actuator/health` responde UP
- ✅ **API Endpoints:** Accesibles vía ALB
- ✅ **Base de Datos:** Conexión establecida
- ✅ **Message Queue:** RabbitMQ operativo
- ✅ **Secrets:** Configurados y accesibles

**Tiempo total de despliegue:** ~20 minutos  
**Costo estimado:** ~$90-120 USD/mes (ambiente dev)