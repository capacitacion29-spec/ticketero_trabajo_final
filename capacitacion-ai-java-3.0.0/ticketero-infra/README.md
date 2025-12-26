# 🏗️ Ticketero - Infraestructura AWS CDK

Infraestructura como código para el sistema Ticketero usando AWS CDK con Java.

## 📋 Tabla de Contenidos

- [Arquitectura](#-arquitectura)
- [Requisitos](#-requisitos)
- [Instalación](#-instalación)
- [Configuración](#-configuración)
- [Deployment](#-deployment)
- [Validación](#-validación)
- [Comandos Útiles](#-comandos-útiles)
- [Costos Estimados](#-costos-estimados)
- [Troubleshooting](#-troubleshooting)

## 🏛️ Arquitectura

```
                        ┌─────────────────────────────────────────────┐
                         │              VPC 10.0.0.0/16                │
                         │                                             │
    Internet ────────────┤  ┌─────────────┐     ┌─────────────┐       │
         │               │  │  Public     │     │  Public     │       │
         ▼               │  │  Subnet A   │     │  Subnet B   │       │
    ┌─────────┐          │  │ 10.0.1.0/24 │     │ 10.0.2.0/24 │       │
    │   ALB   │──────────┤  └──────┬──────┘     └──────┬──────┘       │
    └─────────┘          │         │ NAT               │              │
         │               │         ▼                   ▼              │
         ▼               │  ┌─────────────┐     ┌─────────────┐       │
    ┌─────────┐          │  │  Private    │     │  Private    │       │
    │   ECS   │◄─────────┤  │  Subnet A   │     │  Subnet B   │       │
    │ Fargate │          │  │ 10.0.11.0/24│     │ 10.0.12.0/24│       │
    └─────────┘          │  └─────────────┘     └─────────────┘       │
         │               │         │                   │              │
    ┌────┴────┐          │         ▼                   ▼              │
    ▼         ▼          │  ┌───────────┐       ┌───────────┐         │
┌──────┐  ┌──────┐       │  │    RDS    │       │ Amazon MQ │         │
│Secrets│  │ ECR  │       │  │ PostgreSQL│       │ RabbitMQ  │         │
│Manager│  │      │       │  └───────────┘       └───────────┘         │
└──────┘  └──────┘       └─────────────────────────────────────────────┘
```

### Componentes Principales

| Stack | Recursos | Descripción |
|-------|----------|-------------|
| **Network** | VPC, Subnets, Security Groups, NAT Gateway | Red base con principio de mínimo privilegio |
| **Database** | RDS PostgreSQL 16, Secrets Manager | Base de datos con credenciales seguras |
| **Messaging** | Amazon MQ RabbitMQ, Secrets Manager | Cola de mensajes para notificaciones |
| **Notification** | Secrets Manager | Credenciales para Telegram Bot |
| **Application** | ECS Fargate, ALB, ECR, CloudWatch | Aplicación containerizada con balanceador |

## 📋 Requisitos

### Software Requerido

- **Java 21** (LTS)
- **Maven 3.9+**
- **Node.js 20+** (para AWS CDK CLI)
- **AWS CLI v2**
- **Docker** (para build de imágenes)

### Verificar Instalación

```bash
java --version          # OpenJDK 21
mvn --version          # Apache Maven 3.9+
node --version         # v20.x.x o superior
aws --version          # aws-cli/2.x.x
docker --version       # Docker version 20.x.x
```

## 🚀 Instalación

### 1. Instalar AWS CDK CLI

```bash
npm install -g aws-cdk
cdk --version          # 2.100.0 o superior
```

### 2. Configurar AWS Credentials

```bash
aws configure
# AWS Access Key ID: [Tu Access Key]
# AWS Secret Access Key: [Tu Secret Key]
# Default region name: us-east-1
# Default output format: json
```

### 3. Bootstrap CDK (Solo primera vez)

```bash
export CDK_DEFAULT_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export CDK_DEFAULT_REGION=us-east-1
cdk bootstrap
```

## ⚙️ Configuración

### Ambientes Disponibles

| Ambiente | VPC CIDR | NAT Gateways | RDS | ECS Tasks | Costo/mes |
|----------|----------|--------------|-----|-----------|-----------|
| **dev** | 10.0.0.0/16 | 1 | t3.micro, no Multi-AZ | 1-2 | ~$110 |
| **prod** | 10.1.0.0/16 | 2 | t3.small, Multi-AZ | 2-4 | ~$210 |

### Variables de Entorno

```bash
# Requeridas para deployment
export CDK_DEFAULT_ACCOUNT="123456789012"
export CDK_DEFAULT_REGION="us-east-1"

# Opcional: Silenciar advertencias de Node.js
export JSII_SILENCE_WARNING_UNTESTED_NODE_VERSION=1
```

## 🚀 Deployment

### Compilar y Validar

```bash
cd ticketero-infra

# Compilar proyecto
mvn clean compile

# Ejecutar tests
mvn test

# Listar stacks disponibles
cdk ls
```

### Deploy Desarrollo

```bash
# Sintetizar templates (validación)
cdk synth

# Deploy todos los stacks de desarrollo
cdk deploy --all --require-approval never

# O deploy individual por orden de dependencias
cdk deploy ticketero-dev-network
cdk deploy ticketero-dev-database
cdk deploy ticketero-dev-messaging
cdk deploy ticketero-dev-notification
cdk deploy ticketero-dev-application
```

### Deploy Producción

```bash
# Deploy con contexto de producción
cdk deploy --all -c env=prod --require-approval never
```

### Build y Push de Imagen Docker

```bash
# Obtener URI del ECR
ECR_URI=$(aws cloudformation describe-stacks --stack-name ticketero-dev-application \
  --query 'Stacks[0].Outputs[?OutputKey==`EcrRepositoryUri`].OutputValue' --output text)

# Login a ECR
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $ECR_URI

# Build y push imagen
cd ../ticketero
docker build -t $ECR_URI:latest .
docker push $ECR_URI:latest
```

### Configurar Secrets

```bash
# Configurar token de Telegram
aws secretsmanager put-secret-value \
  --secret-id ticketero-dev-telegram \
  --secret-string '{"botToken":"YOUR_BOT_TOKEN","chatId":"YOUR_CHAT_ID"}'

# Forzar nuevo deployment para usar la imagen
aws ecs update-service \
  --cluster ticketero-dev-cluster \
  --service ticketero-dev-service \
  --force-new-deployment
```

## ✅ Validación

### 1. Verificar Stacks Deployados

```bash
aws cloudformation list-stacks --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE
```

### 2. Obtener URL de la Aplicación

```bash
ALB_DNS=$(aws cloudformation describe-stacks --stack-name ticketero-dev-application \
  --query 'Stacks[0].Outputs[?OutputKey==`LoadBalancerDns`].OutputValue' --output text)

echo "Aplicación disponible en: http://$ALB_DNS"
```

### 3. Health Check

```bash
# Verificar que la aplicación responde
curl http://$ALB_DNS/actuator/health
# Respuesta esperada: {"status":"UP"}
```

### 4. Test Funcional

```bash
# Crear un ticket de prueba
curl -X POST http://$ALB_DNS/api/tickets \
  -H "Content-Type: application/json" \
  -d '{
    "nationalId": "12345678",
    "telefono": "+56912345678",
    "branchOffice": "Centro",
    "queueType": "CAJA"
  }'
# Respuesta esperada: 201 Created con JSON del ticket
```

### 5. Verificar Logs

```bash
# Ver logs de la aplicación
aws logs tail /ecs/ticketero-dev --follow
```

## 🛠️ Comandos Útiles

### CDK Commands

```bash
# Listar stacks
cdk ls

# Ver diferencias antes de deploy
cdk diff ticketero-dev-application

# Sintetizar template específico
cdk synth ticketero-dev-network

# Destruir stack (¡CUIDADO!)
cdk destroy ticketero-dev-application
```

### AWS Commands

```bash
# Ver servicios ECS
aws ecs list-services --cluster ticketero-dev-cluster

# Ver tasks en ejecución
aws ecs list-tasks --cluster ticketero-dev-cluster

# Ver logs de CloudWatch
aws logs describe-log-groups --log-group-name-prefix "/ecs/ticketero"

# Ver secretos
aws secretsmanager list-secrets --query 'SecretList[?contains(Name, `ticketero`)]'
```

### Monitoring

```bash
# CPU y memoria del servicio
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=ticketero-dev-service \
  --start-time 2024-01-01T00:00:00Z \
  --end-time 2024-01-01T23:59:59Z \
  --period 300 \
  --statistics Average
```

## 💰 Costos Estimados

### Desarrollo (~$110/mes)

| Servicio | Instancia | Costo/mes |
|----------|-----------|-----------|
| RDS PostgreSQL | db.t3.micro | ~$15 |
| Amazon MQ | mq.t3.micro | ~$15 |
| ECS Fargate | 1 task (0.5 vCPU, 1GB) | ~$15 |
| NAT Gateway | 1 gateway | ~$45 |
| ALB | 1 load balancer | ~$20 |
| **Total** | | **~$110** |

### Producción (~$210/mes)

| Servicio | Instancia | Costo/mes |
|----------|-----------|-----------|
| RDS PostgreSQL | db.t3.small + Multi-AZ | ~$35 |
| Amazon MQ | mq.t3.micro | ~$15 |
| ECS Fargate | 2 tasks (0.5 vCPU, 1GB) | ~$30 |
| NAT Gateway | 2 gateways (HA) | ~$90 |
| ALB | 1 load balancer | ~$20 |
| CloudWatch | Logs + Alarms | ~$20 |
| **Total** | | **~$210** |

## 🔧 Troubleshooting

### Problemas Comunes

#### 1. Error de Bootstrap

```bash
# Error: "Unable to resolve AWS account to use"
export CDK_DEFAULT_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export CDK_DEFAULT_REGION=us-east-1
```

#### 2. Error de Permisos

```bash
# Verificar permisos de IAM
aws sts get-caller-identity
aws iam get-user
```

#### 3. Error de Docker Build

```bash
# Verificar que Docker está corriendo
docker ps

# Verificar contexto de build
ls -la ../ticketero/Dockerfile
```

#### 4. Error de Health Check

```bash
# Verificar que el puerto 8080 está expuesto
docker run -p 8080:8080 $ECR_URI:latest

# Verificar security groups
aws ec2 describe-security-groups --group-names ticketero-dev-app-sg
```

#### 5. Error de Secrets

```bash
# Verificar que los secretos existen
aws secretsmanager describe-secret --secret-id ticketero-dev-telegram

# Verificar permisos de ECS para leer secretos
aws iam list-attached-role-policies --role-name ticketero-dev-application-*
```

### Logs Importantes

```bash
# Logs de ECS Tasks
aws logs tail /ecs/ticketero-dev --follow

# Logs de ALB
aws logs tail /aws/elasticloadbalancing/app/ticketero-dev-alb --follow

# Eventos de ECS
aws ecs describe-services --cluster ticketero-dev-cluster --services ticketero-dev-service
```

### Cleanup Completo

```bash
# Destruir todos los stacks (orden inverso)
cdk destroy ticketero-dev-application --force
cdk destroy ticketero-dev-notification --force
cdk destroy ticketero-dev-messaging --force
cdk destroy ticketero-dev-database --force
cdk destroy ticketero-dev-network --force

# Limpiar ECR (opcional)
aws ecr delete-repository --repository-name ticketero-dev-api --force
```

## 📚 Referencias

- [AWS CDK Developer Guide](https://docs.aws.amazon.com/cdk/v2/guide/)
- [AWS ECS Developer Guide](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/)
- [AWS RDS User Guide](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/)
- [Amazon MQ Developer Guide](https://docs.aws.amazon.com/amazon-mq/latest/developer-guide/)

---

**Versión:** 1.0.0  
**Última actualización:** Diciembre 2024  
**Mantenido por:** DevOps Team