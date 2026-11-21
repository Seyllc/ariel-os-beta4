# Supabase Beta 4 — snapshot anterior al reset canónico

**Fecha:** 2026-11-20. **Proyecto:** `Ariel OS Beta 4`, identificador `lgobfwjdtdnbwcarnlil` (PostgreSQL 17.12, us-east-2). **NO aplica a Beta 3**.

**Motivo:** reemplazar exclusivamente el despliegue de laboratorio alojado (14 migraciones `pilot_*` y componentes de ingesta experimentales) por el esquema canónico reproducible de `sql/001–011`, aprobado en CI mediante la prueba de tres ubicaciones ficticias.

**Inventario comprobado antes de cualquier operación destructiva:** 23 eventos Foundation, **23/23 marcados `synthetic=true`**, 0 usuarios Auth, 0 archivos Storage, 1 bucket de ensayo `beta4-private-intake-stage` sin objetos, 0 Edge Functions, 0 ramas Supabase, 16 tablas del piloto en `foundation`, `identity`, `work`, `intake`; 45 rutinas, 41 triggers, 44 índices y 14 entradas de historial de migraciones.

## Exportación de referencia previa al reset

- `catalog-reference.json`: estructura de esquemas/tablas/columnas/defaults/constraints/índices/triggers/RLS/policies, bucket y migraciones pre-reset; cuenta de eventos sin cuerpos ni adjuntos.
- `functions-foundation.sql`, `functions-identity.sql`, `functions-work.sql`, `functions-intake.sql`: definiciones de las 45 funciones extraídas de `pg_get_functiondef`.

**Limitación:** este es un **snapshot de catálogo y DDL de rutinas para referencia**, no un `pg_dump` completo ni un respaldo recuperable automáticamente con todos los datos, grants y objetos gestionados por Supabase. No contiene los 23 eventos originales. Las migraciones previas están preservadas como fuentes históricas en `archive/experiments/` del repositorio. Nada de este directorio es parte de la secuencia ejecutable `sql/`.

**Regla de aceptación del nuevo despliegue:** antes de considerarlo exitoso, los 11 scripts exactos de `main:sql/001–011` deben poder aplicarse en orden sobre las tablas de usuario vacías, sin `pilot_*`, `intake` experimental, bucket ni migraciones viejas; el escenario `tests/acceptance/three_fictional_locations.sql` debe concluir con los mismos efectos que en [CI #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840). No se introducen direcciones o registros reales.

Si hay un error antes de completar esta comprobación, **no** se declara el proyecto listo ni se activan datos reales.

## Reset ejecutado y resultado

Reset **ejecutado con éxito** únicamente sobre Supabase Beta 4 después de archivar este snapshot. Script exacto auditado: [`reset-guard-and-drop.sql`](reset-guard-and-drop.sql). La primera ejecución rechazó el borrado directo protegido por Storage y dejó el proyecto intacto; la segunda hizo una excepción local limitada a la transacción sobre el único bucket privado comprobado vacío. Se verificó inmediatamente que los cuatro esquemas del piloto y el bucket habían desaparecido.

Las 14 migraciones antiguas (más la marca técnica del propio reset) se retiraron del historial alojado. Se aplicaron `sql/001–011` de `main` y se comprobó **igualdad exacta de bytes** de sus definiciones en `supabase_migrations.schema_migrations`. La aceptación original de tres ubicaciones ficticias pasó en el alojamiento. [Evidencia completa](../../docs/beta4/evidence/2026-11-20-hosted-canonical-rebuild.md).

**Advertencia:** este snapshot es estructural y no recupera los 23 registros sintéticos borrados. Nunca usar el script destructivo sobre otros proyectos ni sobre datos reales.
