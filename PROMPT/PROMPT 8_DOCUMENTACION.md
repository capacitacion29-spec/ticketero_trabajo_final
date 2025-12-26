actúa como un  INGENIERO EN PROMT


ayúdame a generar un promt para generar una documentación de un proyecto

considerar los documentos de \capacitacion.29.grupo3.final\capacitacion-ai-java-1.0.0 Cap 29 grupo 3\proyectoTicket\docs
considerar los diagramas de \capacitacion.29.grupo3.final\capacitacion-ai-java-1.0.0 Cap 29 grupo 3\proyectoTicket\docs\diagrams

pedir en promt que el resultado de esta documentación de contener:
el deploy: considerar DEPLOY.md
uso (manual): (generar documento con manual de funcionalidad paso a paso )
código (generar documento por cada version)
endpoint publicados (generar docuemntacion de endpoint puclicado)
BD (generar un modelo por cada version de la aplicacion)
PROMT usados (considerar \capacitacion.29.grupo3.final\PROMPT)
TS
requerimiento

la documentación de considerar los siguientes criterios

debe quedar todo guardado en una carpeta \documentacion con sub carpetas de cada versión de la aplicación
por cada versión debe generar documentos .md por cada punto anterior
debe tener el tag de cada versión del proyecto

el promt debe considerar un diseño estructurado y claro 

aparte realizar un HTML que ayude a visualizar la documentación que seran mayormente archivos .md o plantuml



-------------------------------------------------------------------------------------------------------------------------------



Rol: Actúa como un equipo de ingeniería multidisciplinario (Analista, Arquitecto, DevOps y Technical Writer). Tu objetivo es documentar el proyecto proyectoTicket siguiendo estrictamente el flujo de "Eficiencia y Calidad en el Ciclo de Vida del Software".

Fuentes de Verdad:

Docs & Diagramas: \capacitacion.29.grupo3.final\capacitacion-ai-java-1.0.0 Cap 29 grupo 3\proyectoTicket\docs y su carpeta \diagrams.

Prompts Originales: \capacitacion.29.grupo3.final\PROMPT.

Deploy Fuente: DEPLOY.md.

Contexto: @workspace.

Tarea 0: Preparación de Entorno Genera un script (Bash o PowerShell) para crear la carpeta /documentacion en la raíz, con subcarpetas por cada versión (ej. /documentacion/v1.0.0). DETENTE y solicita confirmación.

Tarea 1: Ejecución de Ciclo de Vida por Versión Para cada versión, genera los siguientes archivos .md aplicando la metodología específica:

requerimiento.md (Fase 1: Tasks - Analista): Limpia los requerimientos del proyecto y genera historias de usuario con criterios de aceptación en formato Gherkin.

arquitectura_tecnologica.md (Fase 2: Brainstorm - Consultor): Documenta la elección de tecnologías, compara librerías usadas frente a alternativas y lista riesgos de seguridad detectados.

plan_arquitectura.md (Fase 3: Plan - Arquitecto): Genera diagramas de arquitectura en Mermaid.js y el modelo de Base de Datos (BD) específico de la versión.

endpoints.md (Fase 3: Plan - Arquitecto): Crea las especificaciones técnicas de los endpoints publicados (estándar OpenAPI).

analisis_codigo.md (Fase 4: Implement - Pair Programmer): Explica la lógica compleja, refactorizaciones sugeridas y uso de Context Awareness para la legibilidad.

verificacion_qa.md (Fase 5: Verify - QA): Documenta la estrategia de pruebas, casos extremos (edge cases) y set de datos falsos para validar la BD.

deploy.md (Fase 6: Deploy - DevOps): Explica la configuración de infraestructura (basado en DEPLOY.md) y genera una matriz de Troubleshooting (TS) para errores de despliegue.

manual_y_prompts.md (Fase 7: Document - Technical Writer): Genera el manual de uso funcional paso a paso y registra el Log de Prompts usados (basado en la ruta \PROMPT).

Protocolo de Control:

Documenta una versión a la vez.

DETENTE y solicita confirmación al finalizar cada versión.

Tarea 2: Visualizador Dashboard HTML Al finalizar, genera un documentacion.html en con Tailwind CSS que permita navegar por las fases de cada versión y renderice los archivos .md y diagramas de la carpeta \diagrams.

Notas de Ingeniería para la ejecución:
Sincronía con la Imagen: Cada archivo .md ahora tiene un "dueño" (Rol de LLM) según tu metodología, lo que garantiza que el tono y el contenido sean los adecuados para cada fase.

Gestión de BD: Al pedir el modelo en la Fase 3, aseguras que la estructura de datos sea el pilar del desarrollo de esa versión.

Automatización de TS: En la Fase 6, Amazon Q usará los logs y el archivo de deploy para predecir fallos comunes, cumpliendo con el punto de Troubleshooting solicitado.