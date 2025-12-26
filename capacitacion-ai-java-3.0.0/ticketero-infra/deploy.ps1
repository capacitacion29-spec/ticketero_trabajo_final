# =============================================================================
# Script de Deployment Automatizado - Ticketero Infrastructure (Windows)
# =============================================================================
# Uso:
#   .\deploy.ps1 dev     # Deploy ambiente desarrollo
#   .\deploy.ps1 prod    # Deploy ambiente producción
#   .\deploy.ps1 clean   # Limpiar recursos
# =============================================================================

param(
    [Parameter(Mandatory=$false)]
    [ValidateSet("dev", "prod", "clean", "help")]
    [string]$Command = "help"
)

# Configuración de colores
$Host.UI.RawUI.ForegroundColor = "White"

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Blue
}

function Write-Success {
    param([string]$Message)
    Write-Host "[SUCCESS] $Message" -ForegroundColor Green
}

function Write-Warning {
    param([string]$Message)
    Write-Host "[WARNING] $Message" -ForegroundColor Yellow
}

function Write-Error {
    param([string]$Message)
    Write-Host "[ERROR] $Message" -ForegroundColor Red
}

# Verificar prerrequisitos
function Test-Prerequisites {
    Write-Info "Verificando prerrequisitos..."
    
    # Java 21
    try {
        $javaVersion = java --version 2>$null | Select-String "21"
        if (-not $javaVersion) {
            Write-Error "Java 21 no encontrado. Instalar OpenJDK 21."
            exit 1
        }
    } catch {
        Write-Error "Java no encontrado. Instalar OpenJDK 21."
        exit 1
    }
    
    # Maven
    if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) {
        Write-Error "Maven no encontrado. Instalar Maven 3.9+."
        exit 1
    }
    
    # AWS CLI
    if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
        Write-Error "AWS CLI no encontrado. Instalar AWS CLI v2."
        exit 1
    }
    
    # CDK CLI o NPX
    if (-not (Get-Command cdk -ErrorAction SilentlyContinue) -and -not (Get-Command npx -ErrorAction SilentlyContinue)) {
        Write-Error "CDK CLI no encontrado. Ejecutar: npm install -g aws-cdk"
        exit 1
    }
    
    # Docker
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Error "Docker no encontrado. Instalar Docker."
        exit 1
    }
    
    Write-Success "Todos los prerrequisitos están instalados"
}

# Configurar variables de entorno
function Set-Environment {
    Write-Info "Configurando variables de entorno..."
    
    try {
        $env:CDK_DEFAULT_ACCOUNT = (aws sts get-caller-identity --query Account --output text 2>$null)
        $env:CDK_DEFAULT_REGION = (aws configure get region 2>$null)
        if (-not $env:CDK_DEFAULT_REGION) {
            $env:CDK_DEFAULT_REGION = "us-east-1"
        }
        $env:JSII_SILENCE_WARNING_UNTESTED_NODE_VERSION = "1"
        
        if (-not $env:CDK_DEFAULT_ACCOUNT) {
            Write-Error "No se pudo obtener el Account ID de AWS. Verificar credenciales."
            exit 1
        }
        
        Write-Success "Account: $env:CDK_DEFAULT_ACCOUNT, Region: $env:CDK_DEFAULT_REGION"
    } catch {
        Write-Error "Error configurando variables de entorno: $_"
        exit 1
    }
}

# Bootstrap CDK
function Initialize-CDK {
    Write-Info "Verificando bootstrap de CDK..."
    
    try {
        aws cloudformation describe-stacks --stack-name CDKToolkit --region $env:CDK_DEFAULT_REGION 2>$null | Out-Null
        Write-Success "CDK ya está bootstrapped"
    } catch {
        Write-Info "Ejecutando bootstrap de CDK..."
        cdk bootstrap "aws://$env:CDK_DEFAULT_ACCOUNT/$env:CDK_DEFAULT_REGION"
        Write-Success "Bootstrap completado"
    }
}

# Compilar y testear
function Build-AndTest {
    Write-Info "Compilando y ejecutando tests..."
    
    mvn clean compile
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Error en compilación"
        exit 1
    }
    
    mvn test
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Error en tests"
        exit 1
    }
    
    Write-Success "Build y tests completados"
}

# Deploy infraestructura
function Deploy-Infrastructure {
    param([string]$Environment)
    
    Write-Info "Desplegando infraestructura para ambiente: $Environment"
    
    # Sintetizar primero
    Write-Info "Sintetizando templates..."
    if ($Environment -eq "prod") {
        cdk synth --all -c env=prod
    } else {
        cdk synth --all
    }
    
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Error en síntesis"
        exit 1
    }
    
    # Deploy stacks en orden
    $stacks = @(
        "ticketero-$Environment-network",
        "ticketero-$Environment-database", 
        "ticketero-$Environment-messaging",
        "ticketero-$Environment-notification",
        "ticketero-$Environment-application"
    )
    
    foreach ($stack in $stacks) {
        Write-Info "Desplegando stack: $stack"
        if ($Environment -eq "prod") {
            cdk deploy $stack -c env=prod --require-approval never
        } else {
            cdk deploy $stack --require-approval never
        }
        
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Error desplegando stack: $stack"
            exit 1
        }
        Write-Success "Stack $stack desplegado"
    }
    
    Write-Success "Infraestructura desplegada completamente"
}

# Build y push imagen Docker
function Build-AndPushImage {
    param([string]$Environment)
    
    Write-Info "Building y pushing imagen Docker..."
    
    # Obtener URI del ECR
    try {
        $ecrUri = aws cloudformation describe-stacks --stack-name "ticketero-$Environment-application" --query 'Stacks[0].Outputs[?OutputKey==`EcrRepositoryUri`].OutputValue' --output text 2>$null
        
        if (-not $ecrUri) {
            Write-Error "No se pudo obtener URI del ECR. ¿Stack application desplegado?"
            exit 1
        }
        
        Write-Info "ECR URI: $ecrUri"
        
        # Login a ECR
        $loginCommand = aws ecr get-login-password --region $env:CDK_DEFAULT_REGION
        $loginCommand | docker login --username AWS --password-stdin $ecrUri
        
        # Build imagen
        Write-Info "Building imagen Docker..."
        Set-Location "../ticketero"
        docker build -t "$ecrUri`:latest" .
        
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Error building imagen Docker"
            exit 1
        }
        
        # Push imagen
        Write-Info "Pushing imagen a ECR..."
        docker push "$ecrUri`:latest"
        
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Error pushing imagen Docker"
            exit 1
        }
        
        Set-Location "../ticketero-infra"
        Write-Success "Imagen Docker desplegada: $ecrUri`:latest"
        
    } catch {
        Write-Error "Error en build/push de imagen: $_"
        exit 1
    }
}

# Configurar secretos
function Set-Secrets {
    param([string]$Environment)
    
    Write-Info "Configurando secretos..."
    
    try {
        $telegramSecret = aws secretsmanager get-secret-value --secret-id "ticketero-$Environment-telegram" --query 'SecretString' --output text 2>$null
        
        if ($telegramSecret -like "*PLACEHOLDER*") {
            Write-Warning "Secreto de Telegram contiene valores placeholder"
            Write-Warning "Actualizar manualmente con:"
            Write-Warning "aws secretsmanager put-secret-value \"
            Write-Warning "  --secret-id ticketero-$Environment-telegram \"
            Write-Warning "  --secret-string '{`"botToken`":`"YOUR_BOT_TOKEN`",`"chatId`":`"YOUR_CHAT_ID`"}'"
        } else {
            Write-Success "Secreto de Telegram configurado"
        }
    } catch {
        Write-Warning "No se pudo verificar secreto de Telegram"
    }
}

# Forzar nuevo deployment del servicio
function Update-Service {
    param([string]$Environment)
    
    Write-Info "Forzando nuevo deployment del servicio ECS..."
    
    try {
        aws ecs update-service --cluster "ticketero-$Environment-cluster" --service "ticketero-$Environment-service" --force-new-deployment | Out-Null
        
        Write-Info "Esperando que el servicio se estabilice..."
        aws ecs wait services-stable --cluster "ticketero-$Environment-cluster" --services "ticketero-$Environment-service"
        
        Write-Success "Servicio actualizado y estable"
    } catch {
        Write-Error "Error actualizando servicio: $_"
        exit 1
    }
}

# Validar deployment
function Test-Deployment {
    param([string]$Environment)
    
    Write-Info "Validando deployment..."
    
    try {
        # Obtener URL del ALB
        $albDns = aws cloudformation describe-stacks --stack-name "ticketero-$Environment-application" --query 'Stacks[0].Outputs[?OutputKey==`LoadBalancerDns`].OutputValue' --output text 2>$null
        
        if (-not $albDns) {
            Write-Error "No se pudo obtener DNS del ALB"
            exit 1
        }
        
        Write-Info "URL de la aplicación: http://$albDns"
        
        # Health check con reintentos
        Write-Info "Ejecutando health check..."
        $maxAttempts = 10
        $attempt = 1
        
        while ($attempt -le $maxAttempts) {
            try {
                $response = Invoke-WebRequest -Uri "http://$albDns/actuator/health" -UseBasicParsing -TimeoutSec 10
                if ($response.StatusCode -eq 200) {
                    Write-Success "Health check exitoso"
                    break
                }
            } catch {
                Write-Warning "Health check falló (intento $attempt/$maxAttempts)"
                if ($attempt -eq $maxAttempts) {
                    Write-Error "Health check falló después de $maxAttempts intentos"
                    exit 1
                }
                Start-Sleep -Seconds 30
                $attempt++
            }
        }
        
        # Test funcional básico
        Write-Info "Ejecutando test funcional..."
        $body = @{
            nationalId = "12345678"
            telefono = "+56912345678"
            branchOffice = "Centro"
            queueType = "CAJA"
        } | ConvertTo-Json
        
        try {
            $response = Invoke-WebRequest -Uri "http://$albDns/api/tickets" -Method POST -Body $body -ContentType "application/json" -UseBasicParsing -TimeoutSec 10
            if ($response.StatusCode -eq 201) {
                Write-Success "Test funcional exitoso"
            } else {
                Write-Warning "Test funcional falló (HTTP: $($response.StatusCode))"
            }
        } catch {
            Write-Warning "Test funcional falló: $_"
        }
        
        Write-Success "Validación completada"
        Write-Info "🎉 Deployment exitoso para ambiente: $Environment"
        Write-Info "📱 URL: http://$albDns"
        
    } catch {
        Write-Error "Error en validación: $_"
        exit 1
    }
}

# Limpiar recursos
function Remove-Resources {
    Write-Warning "⚠️  LIMPIANDO TODOS LOS RECURSOS ⚠️"
    $confirmation = Read-Host "¿Estás seguro? Esta acción no se puede deshacer (y/N)"
    
    if ($confirmation -notmatch '^[Yy]$') {
        Write-Info "Operación cancelada"
        exit 0
    }
    
    $environments = @("dev", "prod")
    
    foreach ($env in $environments) {
        Write-Info "Limpiando ambiente: $env"
        
        # Stacks en orden inverso
        $stacks = @(
            "ticketero-$env-application",
            "ticketero-$env-notification",
            "ticketero-$env-messaging",
            "ticketero-$env-database",
            "ticketero-$env-network"
        )
        
        foreach ($stack in $stacks) {
            try {
                aws cloudformation describe-stacks --stack-name $stack 2>$null | Out-Null
                Write-Info "Eliminando stack: $stack"
                cdk destroy $stack --force
            } catch {
                # Stack no existe, continuar
            }
        }
    }
    
    Write-Success "Limpieza completada"
}

# Mostrar ayuda
function Show-Help {
    Write-Host "Uso: .\deploy.ps1 [COMANDO]"
    Write-Host ""
    Write-Host "Comandos disponibles:"
    Write-Host "  dev     - Deploy ambiente de desarrollo"
    Write-Host "  prod    - Deploy ambiente de producción"  
    Write-Host "  clean   - Limpiar todos los recursos"
    Write-Host "  help    - Mostrar esta ayuda"
    Write-Host ""
    Write-Host "Ejemplos:"
    Write-Host "  .\deploy.ps1 dev      # Deploy completo en desarrollo"
    Write-Host "  .\deploy.ps1 prod     # Deploy completo en producción"
    Write-Host "  .\deploy.ps1 clean    # Eliminar todos los recursos"
}

# Función principal
function Main {
    Write-Host "=============================================" -ForegroundColor Cyan
    Write-Host "🎯 Ticketero Infrastructure Deployment" -ForegroundColor Cyan
    Write-Host "=============================================" -ForegroundColor Cyan
    
    switch ($Command) {
        { $_ -in @("dev", "prod") } {
            Test-Prerequisites
            Set-Environment
            Initialize-CDK
            Build-AndTest
            Deploy-Infrastructure $Command
            Build-AndPushImage $Command
            Set-Secrets $Command
            Update-Service $Command
            Test-Deployment $Command
        }
        "clean" {
            Set-Environment
            Remove-Resources
        }
        default {
            Show-Help
        }
    }
}

# Ejecutar función principal
try {
    Main
} catch {
    Write-Error "Error inesperado: $_"
    exit 1
}