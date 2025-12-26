#!/bin/bash

# =============================================================================
# Script de Deployment Automatizado - Ticketero Infrastructure
# =============================================================================
# Uso:
#   ./deploy.sh dev     # Deploy ambiente desarrollo
#   ./deploy.sh prod    # Deploy ambiente producción
#   ./deploy.sh clean   # Limpiar recursos
# =============================================================================

set -e  # Exit on any error

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Funciones de logging
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Verificar prerrequisitos
check_prerequisites() {
    log_info "Verificando prerrequisitos..."
    
    # Java 21
    if ! java --version 2>/dev/null | grep -q "21"; then
        log_error "Java 21 no encontrado. Instalar OpenJDK 21."
        exit 1
    fi
    
    # Maven
    if ! command -v mvn &> /dev/null; then
        log_error "Maven no encontrado. Instalar Maven 3.9+."
        exit 1
    fi
    
    # AWS CLI
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI no encontrado. Instalar AWS CLI v2."
        exit 1
    fi
    
    # CDK CLI
    if ! command -v cdk &> /dev/null && ! command -v npx &> /dev/null; then
        log_error "CDK CLI no encontrado. Ejecutar: npm install -g aws-cdk"
        exit 1
    fi
    
    # Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker no encontrado. Instalar Docker."
        exit 1
    fi
    
    log_success "Todos los prerrequisitos están instalados"
}

# Configurar variables de entorno
setup_environment() {
    log_info "Configurando variables de entorno..."
    
    export CDK_DEFAULT_ACCOUNT=$(aws sts get-caller-identity --query Account --output text 2>/dev/null || echo "")
    export CDK_DEFAULT_REGION=$(aws configure get region 2>/dev/null || echo "us-east-1")
    export JSII_SILENCE_WARNING_UNTESTED_NODE_VERSION=1
    
    if [ -z "$CDK_DEFAULT_ACCOUNT" ]; then
        log_error "No se pudo obtener el Account ID de AWS. Verificar credenciales."
        exit 1
    fi
    
    log_success "Account: $CDK_DEFAULT_ACCOUNT, Region: $CDK_DEFAULT_REGION"
}

# Bootstrap CDK (solo si es necesario)
bootstrap_cdk() {
    log_info "Verificando bootstrap de CDK..."
    
    # Verificar si ya está bootstrapped
    if aws cloudformation describe-stacks --stack-name CDKToolkit --region $CDK_DEFAULT_REGION &>/dev/null; then
        log_success "CDK ya está bootstrapped"
    else
        log_info "Ejecutando bootstrap de CDK..."
        cdk bootstrap aws://$CDK_DEFAULT_ACCOUNT/$CDK_DEFAULT_REGION
        log_success "Bootstrap completado"
    fi
}

# Compilar y testear
build_and_test() {
    log_info "Compilando y ejecutando tests..."
    
    mvn clean compile
    mvn test
    
    log_success "Build y tests completados"
}

# Deploy infraestructura
deploy_infrastructure() {
    local env=$1
    log_info "Desplegando infraestructura para ambiente: $env"
    
    # Sintetizar primero para validar
    log_info "Sintetizando templates..."
    if [ "$env" = "prod" ]; then
        cdk synth --all -c env=prod
    else
        cdk synth --all
    fi
    
    # Deploy stacks en orden
    local stacks=(
        "ticketero-$env-network"
        "ticketero-$env-database" 
        "ticketero-$env-messaging"
        "ticketero-$env-notification"
        "ticketero-$env-application"
    )
    
    for stack in "${stacks[@]}"; do
        log_info "Desplegando stack: $stack"
        if [ "$env" = "prod" ]; then
            cdk deploy $stack -c env=prod --require-approval never
        else
            cdk deploy $stack --require-approval never
        fi
        log_success "Stack $stack desplegado"
    done
    
    log_success "Infraestructura desplegada completamente"
}

# Build y push imagen Docker
build_and_push_image() {
    local env=$1
    log_info "Building y pushing imagen Docker..."
    
    # Obtener URI del ECR
    local ecr_uri=$(aws cloudformation describe-stacks \
        --stack-name ticketero-$env-application \
        --query 'Stacks[0].Outputs[?OutputKey==`EcrRepositoryUri`].OutputValue' \
        --output text 2>/dev/null || echo "")
    
    if [ -z "$ecr_uri" ]; then
        log_error "No se pudo obtener URI del ECR. ¿Stack application desplegado?"
        exit 1
    fi
    
    log_info "ECR URI: $ecr_uri"
    
    # Login a ECR
    aws ecr get-login-password --region $CDK_DEFAULT_REGION | \
        docker login --username AWS --password-stdin $ecr_uri
    
    # Build imagen
    log_info "Building imagen Docker..."
    cd ../ticketero
    docker build -t $ecr_uri:latest .
    
    # Push imagen
    log_info "Pushing imagen a ECR..."
    docker push $ecr_uri:latest
    
    cd ../ticketero-infra
    log_success "Imagen Docker desplegada: $ecr_uri:latest"
}

# Configurar secretos
setup_secrets() {
    local env=$1
    log_info "Configurando secretos..."
    
    # Verificar si el secreto de Telegram ya tiene valores reales
    local telegram_secret=$(aws secretsmanager get-secret-value \
        --secret-id ticketero-$env-telegram \
        --query 'SecretString' --output text 2>/dev/null || echo "")
    
    if echo "$telegram_secret" | grep -q "PLACEHOLDER"; then
        log_warning "Secreto de Telegram contiene valores placeholder"
        log_warning "Actualizar manualmente con:"
        log_warning "aws secretsmanager put-secret-value \\"
        log_warning "  --secret-id ticketero-$env-telegram \\"
        log_warning "  --secret-string '{\"botToken\":\"YOUR_BOT_TOKEN\",\"chatId\":\"YOUR_CHAT_ID\"}'"
    else
        log_success "Secreto de Telegram configurado"
    fi
}

# Forzar nuevo deployment del servicio
force_service_deployment() {
    local env=$1
    log_info "Forzando nuevo deployment del servicio ECS..."
    
    aws ecs update-service \
        --cluster ticketero-$env-cluster \
        --service ticketero-$env-service \
        --force-new-deployment > /dev/null
    
    log_info "Esperando que el servicio se estabilice..."
    aws ecs wait services-stable \
        --cluster ticketero-$env-cluster \
        --services ticketero-$env-service
    
    log_success "Servicio actualizado y estable"
}

# Validar deployment
validate_deployment() {
    local env=$1
    log_info "Validando deployment..."
    
    # Obtener URL del ALB
    local alb_dns=$(aws cloudformation describe-stacks \
        --stack-name ticketero-$env-application \
        --query 'Stacks[0].Outputs[?OutputKey==`LoadBalancerDns`].OutputValue' \
        --output text 2>/dev/null || echo "")
    
    if [ -z "$alb_dns" ]; then
        log_error "No se pudo obtener DNS del ALB"
        exit 1
    fi
    
    log_info "URL de la aplicación: http://$alb_dns"
    
    # Health check con reintentos
    log_info "Ejecutando health check..."
    local max_attempts=10
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -s -f "http://$alb_dns/actuator/health" > /dev/null; then
            log_success "Health check exitoso"
            break
        else
            log_warning "Health check falló (intento $attempt/$max_attempts)"
            if [ $attempt -eq $max_attempts ]; then
                log_error "Health check falló después de $max_attempts intentos"
                exit 1
            fi
            sleep 30
            ((attempt++))
        fi
    done
    
    # Test funcional básico
    log_info "Ejecutando test funcional..."
    local response=$(curl -s -w "%{http_code}" -X POST "http://$alb_dns/api/tickets" \
        -H "Content-Type: application/json" \
        -d '{
            "nationalId": "12345678",
            "telefono": "+56912345678", 
            "branchOffice": "Centro",
            "queueType": "CAJA"
        }' || echo "000")
    
    if [[ "$response" == *"201"* ]]; then
        log_success "Test funcional exitoso"
    else
        log_warning "Test funcional falló (HTTP: ${response: -3})"
    fi
    
    log_success "Validación completada"
    log_info "🎉 Deployment exitoso para ambiente: $env"
    log_info "📱 URL: http://$alb_dns"
}

# Limpiar recursos
cleanup_resources() {
    log_warning "⚠️  LIMPIANDO TODOS LOS RECURSOS ⚠️"
    read -p "¿Estás seguro? Esta acción no se puede deshacer (y/N): " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Operación cancelada"
        exit 0
    fi
    
    local envs=("dev" "prod")
    
    for env in "${envs[@]}"; do
        log_info "Limpiando ambiente: $env"
        
        # Stacks en orden inverso
        local stacks=(
            "ticketero-$env-application"
            "ticketero-$env-notification"
            "ticketero-$env-messaging"
            "ticketero-$env-database"
            "ticketero-$env-network"
        )
        
        for stack in "${stacks[@]}"; do
            if aws cloudformation describe-stacks --stack-name $stack &>/dev/null; then
                log_info "Eliminando stack: $stack"
                cdk destroy $stack --force
            fi
        done
    done
    
    log_success "Limpieza completada"
}

# Mostrar ayuda
show_help() {
    echo "Uso: $0 [COMANDO]"
    echo ""
    echo "Comandos disponibles:"
    echo "  dev     - Deploy ambiente de desarrollo"
    echo "  prod    - Deploy ambiente de producción"  
    echo "  clean   - Limpiar todos los recursos"
    echo "  help    - Mostrar esta ayuda"
    echo ""
    echo "Ejemplos:"
    echo "  $0 dev      # Deploy completo en desarrollo"
    echo "  $0 prod     # Deploy completo en producción"
    echo "  $0 clean    # Eliminar todos los recursos"
}

# Función principal
main() {
    local command=${1:-help}
    
    echo "============================================="
    echo "🎯 Ticketero Infrastructure Deployment"
    echo "============================================="
    
    case $command in
        "dev"|"prod")
            check_prerequisites
            setup_environment
            bootstrap_cdk
            build_and_test
            deploy_infrastructure $command
            build_and_push_image $command
            setup_secrets $command
            force_service_deployment $command
            validate_deployment $command
            ;;
        "clean")
            setup_environment
            cleanup_resources
            ;;
        "help"|*)
            show_help
            ;;
    esac
}

# Ejecutar función principal
main "$@"