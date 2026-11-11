# Decisiones aprobadas — Ariel OS Beta 4

**Estado de este archivo:** decisiones aprobadas por el propietario y publicadas en el repositorio privado Beta 4. Son autoridad documental de diseño, **no evidencia de implementación**.

El identificador `B4-Dnn` es una referencia documental local, **no** un ID de una tabla existente. Fecha de registro del paquete: 2026-11-10.

## B4-D01 — Arranque limpio, sin migración [DECIDED]

Beta 4 se diseña desde cero. No copiar esquemas, código transitorio, parches, snapshots ni registros de producción de Beta 3 por defecto. No migrar ningún dato real en esta fase. Usar únicamente fixtures sintéticos. Beta 3 sigue funcionando y se consulta exclusivamente en modo de lectura; futuras migraciones requerirán decisión separada.

## B4-D02 — Una autoridad para el desarrollo [DECIDED]

Repositorio privado objetivo: `Seyllc/ariel-os-beta4`. Es la autoridad del diseño, especificaciones aprobadas, migraciones, código, pruebas y continuidad del desarrollo. Beta 3 (Git `Seyllc/SSPM-OS`, Supabase `tfxgsndeaebctdatueox`) aporta evidencia histórica de solo lectura. Ninguna escritura en Beta 3, incluido Projects, durante todo el desarrollo salvo permiso explícito para una operación concreta. Sin sincronización implícita entre Git y Projects.

## B4-D03 — Sistema personal, no multi-tenant [DECIDED]

Un único propietario. Los agentes son operadores con capacidades distintas, no tenants ni nuevos propietarios. La base puede representar personas, clientes, organizaciones y propiedades como *datos del propietario*. Seguridad por agente, dominio, operación, propósito y sensibilidad. No diseñar infraestructura SaaS/multi-tenant por defecto.

## B4-D04 — Autonomía B+ progresiva y revocable [DECIDED]

Comenzar en autonomía controlada. Permitir ampliar poderes de los agentes por políticas explícitamente autorizadas y de alcance limitado, sustentadas por evidencia y reglas verificables. Separar motor de evidencia, decisiones de política y ejecución. **Suficiente evidencia NO equivale a autorización.** El sistema puede recomendar una política; no puede concedérsela a sí mismo. Los permisos deben ser revocables y la revocación aplicarse a todos los agentes en nuevas ejecuciones.

## B4-D05 — Confirmación híbrida y bandeja compartida [DECIDED]

Preguntar inmediatamente cuando una confirmación impide continuar una tarea activa. En otros casos, crear una solicitud duradera en una bandeja compartida entre ChatGPT, Claude, Codex y futuros agentes autorizados. Dedupe de solicitudes equivalentes; el silencio nunca autoriza. Si no hay respuesta inmediata, la solicitud continúa pendiente. Una respuesta autorizada debe poder resolver la solicitud una sola vez y reanudar los eventos dependientes tras revalidación.

## B4-D06 — Identidades desconocidas con políticas graduables [DECIDED]

Ante propiedad, edificio, unidad o persona no registrada: identificar el contexto, detectar ambigüedad, conservar el evento y proponer creación/vinculación. La regla inicial solicita aprobación. Una política **posteriormente aprobada** puede permitir crear autónomamente unidades bajo edificios y complejos inequívocos, con evidencia suficiente, sin conflictos y con trazabilidad. Las unidades no listadas pueden existir físicamente; los sufijos por sí solos no demuestran que existan. Nunca atribuir automáticamente trabajo a un hermano o edificio incorrecto.

## B4-D07 — Resultado y recuperación obligatorios de ingesta [DECIDED]

Los resultados **semánticos** estables son `APPLIED`, `REJECTED` y `AWAITING_CONFIRMATION`; el tercero significa espera legítima de persona y puede reanudarse. Los fallos técnicos no se clasifican como confirmación humana ni justifican un `REJECTED` ficticio. Si se agotan reintentos, crear un **incidente operacional observable** y conservar el evento semánticamente pendiente, con causa, responsabilidad y ruta de recuperación (FR-ING-08); esto no agrega un cuarto resultado semántico. Los estados transitorios requieren watchdog, diagnóstico, reintentos acotados y escalamiento. Investigar `system_b2.ingestion_inbox` de Beta 3 en Tramo 2, en lectura sin payloads sensibles indiscriminados.

## B4-D08 — Continuidad multiagente [DECIDED]

El Runtime operativo dará continuidad a ChatGPT, Claude, Codex y clientes futuros mediante contratos autorizados y datos persistentes. `AGENTS.md`/`HANDOFF.md` sirven a Codex en desarrollo, pero NO reemplazan memoria/contexto compartidos del Runtime. Dos agentes no deben causar duplicación ni saltarse permisos.

## B4-D09 — GPS, tiempo y traslados como módulo posterior [DECIDED]

Reservar un módulo para ubicación, horas trabajadas, tiempos de traslado, pausas, asociación con jobs y clasificación facturable/no facturable. Tratar ubicación como dato sensible, con consentimiento, controles de acceso y retención; sin rastreo continuo por defecto. No construirlo durante Tramos 1–3.

## B4-D10 — Relaciones según prioridad operativa [DECIDED]

Promover el criterio `beta4_relationship_operational_priority` (decisión de Beta 3, 2026-11-06): priorizar búsquedas de contexto y patrones entre reparaciones en propiedades relacionadas; no exigir reconstruir historia de titularidad legal. Distinguir reportes del propietario de evidencia legal. PostgreSQL es suficiente; identidad canónica como nodos; relaciones como proyecciones de eventos. Los predicados `owns`, `manages`, `tenant_of`, `coordinates_for`, `assigned_to` y `blocks` son un vocabulario inicial sujeto a validación de contratos; no deben imponer prioridades incompatibles.

## B4-D11 — Enrutamiento multidominio y Progressive Retrieval como capacidades fundamentales [DECIDED]

El CORE v1.0 (primer documento rector de todo Ariel OS) exige que el Runtime identifique múltiples unidades y dominios pertinentes dentro de una entrada, aplique contratos y permisos independientes, conserve procedencia y evite persistencia indiscriminada. La recuperación progresiva debe completar antecedentes existentes con mínimo contexto autorizado, profundización selectiva y reconocimiento explícito de ambigüedad. Su formalización en `FR-ROUTE` y `FR-RETRIEVAL` es una **aclaración contractual aprobada el 2026-11-11**; los umbrales, índices físicos y algoritmos concretos siguen pendientes de diseño.

## B4-D12 — Colaboración entre agentes con Git revisado [DECIDED]

Cada agente trabaja en una rama asignada por tramo/tarea, registra fuentes y pruebas, hace commit y push verificable a su rama y deja HANDOFF actualizado. Evitar ediciones concurrentes del mismo archivo por agentes distintos y resolver divergencias antes de integrar. Toda fusión hacia `main` requiere revisión y autorización acorde a las reglas del propietario; no asumir que un commit aprobado como propuesta equivale a permiso de despliegue. La publicación documental inicial hecha con autorización directa del propietario constituye el bootstrap del repositorio, no una excepción permanente para futuras modificaciones de código.

## Registro de conflictos y propuestas pendientes

- [UNKNOWN] La implementación física del motor de políticas B+ sigue sin diseñarse. Codex debe proponerla y someterla a revisión.
- [UNKNOWN] No hay umbrales de evidencia, plazos de detección de eventos estancados ni esquema de confirmaciones aprobados; deben proponerse como contratos verificables, no inventarse como hechos.
- [UNKNOWN] La integración futura de Beta 4 con Projects de Beta 3 no está autorizada ni diseñada.