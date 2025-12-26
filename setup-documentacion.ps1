# Script de Preparación de Entorno - Documentación ProyectoTicket
# Equipo Multidisciplinario: Analista, Arquitecto, DevOps, Technical Writer

Write-Host "[INICIO] Preparacion del entorno de documentacion..." -ForegroundColor Green

# Definir ruta base
$rutaBase = "c:\Users\sergi\OneDrive\Documentos\CAPACITACION APIUX\capacitacion.29.grupo3.final"
$rutaDocumentacion = Join-Path $rutaBase "documentacion"

# Crear carpeta principal de documentación
if (-not (Test-Path $rutaDocumentacion)) {
    New-Item -ItemType Directory -Path $rutaDocumentacion -Force
    Write-Host "[OK] Creada carpeta principal: $rutaDocumentacion" -ForegroundColor Yellow
} else {
    Write-Host "[INFO] Carpeta principal ya existe: $rutaDocumentacion" -ForegroundColor Cyan
}

# Detectar versiones disponibles del proyecto
$versiones = @()
$carpetasVersiones = Get-ChildItem -Path $rutaBase -Directory | Where-Object { $_.Name -match "capacitacion-ai-java-\d+\.\d+\.\d+" }

foreach ($carpeta in $carpetasVersiones) {
    if ($carpeta.Name -match "(\d+\.\d+\.\d+)") {
        $versiones += "v$($matches[1])"
    }
}

Write-Host "[DETECT] Versiones detectadas: $($versiones -join ', ')" -ForegroundColor Magenta

# Crear subcarpetas por versión
foreach ($version in $versiones) {
    $rutaVersion = Join-Path $rutaDocumentacion $version
    
    if (-not (Test-Path $rutaVersion)) {
        New-Item -ItemType Directory -Path $rutaVersion -Force
        Write-Host "[OK] Creada carpeta de version: $rutaVersion" -ForegroundColor Yellow
        
        # Crear subcarpetas por fase del ciclo de vida
        $fases = @(
            "01-tasks-analista",
            "02-brainstorm-consultor", 
            "03-plan-arquitecto",
            "04-implement-programmer",
            "05-verify-qa",
            "06-deploy-devops",
            "07-document-writer"
        )
        
        foreach ($fase in $fases) {
            $rutaFase = Join-Path $rutaVersion $fase
            New-Item -ItemType Directory -Path $rutaFase -Force
            Write-Host "  [+] Creada subfase: $fase" -ForegroundColor Gray
        }
    } else {
        Write-Host "[INFO] Carpeta de version ya existe: $rutaVersion" -ForegroundColor Cyan
    }
}

# Crear archivo README de estructura
$readmeContent = @"
# Documentación ProyectoTicket
## Estructura del Ciclo de Vida del Software

### Versiones Disponibles:
$($versiones | ForEach-Object { "- $_" } | Out-String)

### Fases por Versión:
1. **01-tasks-analista** - Requerimientos y Historias de Usuario
2. **02-brainstorm-consultor** - Arquitectura Tecnológica y Riesgos
3. **03-plan-arquitecto** - Diagramas y Modelo de BD
4. **04-implement-programmer** - Análisis de Código y Refactoring
5. **05-verify-qa** - Estrategia de Pruebas y Validación
6. **06-deploy-devops** - Configuración de Infraestructura y TS
7. **07-document-writer** - Manual de Usuario y Log de Prompts

### Generado por:
- **Fecha:** $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
- **Equipo:** Analista, Arquitecto, DevOps, Technical Writer
- **Metodología:** Eficiencia y Calidad en el Ciclo de Vida del Software
"@

$readmePath = Join-Path $rutaDocumentacion "README.md"
Set-Content -Path $readmePath -Value $readmeContent -Encoding UTF8
Write-Host "[OK] Creado README.md con estructura de documentacion" -ForegroundColor Green

Write-Host "`n[COMPLETADO] PREPARACION FINALIZADA" -ForegroundColor Green
Write-Host "[RUTA] Documentacion: $rutaDocumentacion" -ForegroundColor White
Write-Host "[VERSIONES] Configuradas: $($versiones.Count)" -ForegroundColor White
Write-Host "[LISTO] Para iniciar ciclo de vida por version" -ForegroundColor White

Write-Host "`n[PAUSA] Esperando confirmacion para continuar..." -ForegroundColor Red