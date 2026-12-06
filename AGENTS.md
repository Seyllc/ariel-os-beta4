# Instrucciones persistentes — Ariel OS Beta 4

## Misión y autoridad documental

**Leer primero `docs/beta4/CORE.md` (v1.0, primer documento rector de todo Ariel OS), y después `docs/beta4/DECISIONS.md` y `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`.**

Ariel OS es un puente contextual bidireccional entre el mundo personal de su propietario y los agentes y herramientas digitales autorizados. Mantiene una representación digital evolutiva, corregible y reconstruible del contexto. Su objetivo no es una base de datos por sí misma, sino reducir la fricción contextual conservando procedencia, relaciones, cambios e incertidumbre.

Diseñar e implementar una plataforma personal, modular, de **un solo propietario**, con PostgreSQL/Supabase como almacenamiento inicial, sin multi-tenancy. El Runtime debe proporcionar continuidad a ChatGPT, Claude, Codex y otros agentes autorizados. No sustituir las decisiones funcionales aprobadas con preferencias del implementador.

## Autoridad y aislamiento

- Repositorio nuevo: `Seyllc/ariel-os-beta4` (privado). Git es autoridad de desarrollo y diseño.
- Repositorio antiguo: `Seyllc/SSPM-OS` (solo lectura).
- Supabase Beta 3: `tfxgsndeaebctdatueox` (solo lectura). **Durante todo el desarrollo de Beta 4 está prohibido escribir en Beta 3, incluido `projects.progress_events`, salvo autorización explícita del propietario para una operación concreta.** No hay sincronización automática hacia Beta 3.
- No crear estructuras o insertar datos reales en producción. Para pruebas, utilizar únicamente fixtures sintéticos y entornos aislados.
- Nunca guardar en Git secretos, tokens, credenciales, dumps o datos personales de los esquemas `personal`, `health`, `therapy`, `finance`, ni historiales GPS reales.
- La autorización de un agente se determina en el servidor, separada de identidad del propietario y distinta de su capacidad de inferir.
- El aislamiento entre dominios es deliberado. Enrutamiento multidominio no significa lectura ni escritura indiscriminada: reconocer relevancia, consultar, interpretar, persistir y actuar son decisiones separadas.

## Recuperación de fuentes en Beta 3

1. Verificar conexión MCP al proyecto `tfxgsndeaebctdatueox`.
2. Identificarlo con `select public.ariel_os_probe();`.
3. Arrancar ligero con `select public.ariel_os_bootstrap_r0();`. El índice completo `public.ariel_os_index()` es de compatibilidad; consultarlo selectivamente cuando haga falta.
4. Recuperar selectivamente `write_policy`, `checkpoint_policy`, `deep_source_policy`, `fallback_policy` del índice y registrar sus hallazgos en `SOURCES.md`; **no confundir políticas de escritura de Beta 3 con permisos nuevos**.
5. Revisar índice y títulos antes de leer grandes documentos. Documento canónico histórico: `public.ariel_os_architecture_document('beta4.clean_architecture.notes')`.
6. Inspeccionar esquemas reales según necesidad: `identity`, `work`, `projects`, `relations`, `communication`, `system_b2`, `admin`.
7. Toda afirmación factual sobre Beta 3 debe citar función, tabla, contrato, decisión o migración; nunca inventarla.

## Decisiones que no deben degradarse

Leer siempre `docs/beta4/CORE.md`, `docs/beta4/DECISIONS.md` y `docs/beta4/FUNCTIONAL_REQUIREMENTS.md` antes de cambiar contratos:

- El Runtime debe comprender entradas multidominio y usar Progressive Retrieval para completar contexto histórico, sin inventar datos faltantes ni requerir modos manuales. Contratos comprobables: `FR-ROUTE` y `FR-RETRIEVAL`.
- Autonomía **B+** progresiva; permisos por agente, dominio, operación y contexto, concedidos/revocados explícitamente, nunca derivados automáticamente de confianza estadística.
- Confirmación **híbrida**: inmediata solo si una decisión bloquea la tarea activa; lo demás va a bandeja compartida duradera.
- Identidad desconocida: resolver, proponer, esperar aprobación salvo una regla **previamente autorizada** que permita creación autónoma de alcance estrecho; los patrones nominales por sí solos no prueban existencia física.
- Ingesta con resultados verificables, detección de estancamientos y reanudación de confirmaciones; `AWAITING_CONFIRMATION` es espera estable, no cierre irreversible. Agotamiento técnico requiere incidente operacional trazable, **no** `REJECTED` semántico artificial.
- Relaciones con prioridad en contexto operativo y patrones de reparación, no reconstrucción legal de titularidad (`beta4_relationship_operational_priority`).
- Módulo GPS, horas y traslados es futuro y sensible; no activar seguimiento continuo por defecto.
- La capacidad de un agente para consultar datos no le confiere permiso para ejecutar acciones sobre ellos.

## Trabajo por tramos

- Al comenzar: inspeccionar Git remoto y leer `docs/beta4/CORE.md`, `docs/beta4/HANDOFF.md`, `docs/beta4/ROADMAP.md`, `docs/beta4/DECISIONS.md`, `docs/beta4/FUNCTIONAL_REQUIREMENTS.md`, `docs/beta4/SOURCES.md` y fuentes concretas necesarias. **Los nueve archivos iniciales ya existen: inspeccionar versiones antes de editar, no recrear a ciegas.**
- No realizar más de un tramo por sesión salvo nueva instrucción explícita.
- **Resource-Aware Continuity:** antes de iniciar tareas extensas, comprobar contexto disponible, estado local/remoto de Git y, si la plataforma lo permite, disponibilidad de cuotas temporales/semanales. Si el agente no puede consultar las cuotas, solicitar comprobación manual al propietario cuando sea relevante; nunca inventar porcentajes, ventanas ni garantías de continuidad.
- Guardar checkpoints **por hitos significativos y verificables**, además del umbral preventivo de ~70 % de contexto cuando sea medible. Ante una ventana de uso próxima a agotarse, priorizar revisión del diff, actualización de HANDOFF, commit y push a la rama autorizada; no comenzar un bloque grande que no pueda protegerse. **Nunca depender del final de una sesión para preservar trabajo útil.**
- Si una cuota o interrupción corta la sesión antes del checkpoint, conservar intactos los cambios locales. Al reanudar, inspeccionar `git status`, rama, diff, commits locales y HEAD remoto **antes de editar, reiniciar o repetir**. Diferenciar progreso local reportado de evidencia publicada/verificada; no subir secretos ni datos sensibles para salvar un checkpoint.
- `docs/beta4/HANDOFF.md` siempre tiene tres secciones: **Qué quedó hecho y verificado / Qué quedó a medias / Siguiente paso exacto**.
- Señalar pruebas no realizadas como `NO VERIFICADO`; no declarar cierre sin pruebas y evidencia.
- Propuestas requieren revisión; no atribuir al propietario decisiones no adoptadas.

## Colaboración y control de versiones

- El bootstrap documental fue autorizado directamente por el propietario y ya está en `main`. Para trabajo posterior, cada agente abre o reutiliza una **rama por tarea/tramo** desde la base actual y verifica su remoto antes del commit.
- No editar en paralelo el mismo archivo en dos ramas/agentes sin coordinación expresa; no hacer `force push` sobre trabajo ajeno, ni rebasar/eliminar cambios concurrentes sin revisarlos.
- Commit y push de código/documentos a la rama de trabajo, con evidencia de pruebas y decisiones. Actualizar `HANDOFF.md` en la misma rama. Para integrar a `main`, preparar PR o revisión equivalente y obtener autorización antes de fusionar. La capacidad de hacer merge no equivale al permiso del propietario.
- Si hay un conflicto entre CORE, decisiones o fuentes, detener la operación afectada, registrar la contradicción y solicitar resolución; no promover el criterio del agente a decisión aprobada.
- La rotación Codex/Claude/ChatGPT retoma desde la misma referencia Git y el último HANDOFF verificado. No continuar a otro tramo sin instrucción explícita.

## Migraciones en Supabase alojado (regla PAR-01)

- `sql/NNN_*.sql` es la fuente. Toda migración se aplica en alojado con el nombre `canonical_NNN_<nombre del archivo>` y el mismo texto del archivo. Nunca aplicar en alojado SQL que no esté antes en `sql/` (en la rama de trabajo).
- Si un cambio en alojado tuvo que hacerse en varias partes, cada parte lleva el mismo número: `canonical_NNN_<nombre>_partN_<qué hace>`, y el archivo de `sql/` guarda el estado final consolidado y lo dice en su encabezado.
- Antes y después de aplicar, correr `tools/parity/schema_fingerprint.sql` en alojado y en una base limpia construida con `sql/`. `F_code`, `C`, `V`, `T`, `K`, `I` y `CONTRACTS` deben coincidir; si no, detenerse y registrar la diferencia en HANDOFF antes de seguir.
- No renombrar ni borrar filas de `supabase_migrations.schema_migrations` sin autorización del propietario.

## Calidad

Preferir contratos tipados y límites de autoridad claros. Evitar overengineering, reutilizar semántica validada pero no copiar parches. Ninguna arista sustituye claves foráneas estructurales. Proyecciones descartables; datos canónicos pertenecen al módulo productor. Ejecutar pruebas de conformidad en entornos aislados. Documentar conflictos en `DECISIONS.md`.
