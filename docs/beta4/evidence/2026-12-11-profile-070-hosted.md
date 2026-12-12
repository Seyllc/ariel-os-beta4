# Profile 070 (carril real) en alojado — 2026-12-11 CST (Claude)

Autorización: luz verde del propietario a #132 y a los pasos de despliegue registrados en HANDOFF (2026-12-11 12:27 CST); en esta sesión aprobó fusionar #131 (12:33 CST) para seguir con esos pasos. Alcance: solo `sql/070_profile_real_lane.sql` de `main` (`c6d4a53`, #132). No se dio de alta al dueño, no se registraron políticas y no se admitió ninguna fuente real.

## 1. Respaldo previo
- `ariel-os-beta4-backup-2026-12-11-1234-pre-070.json.gz` en Drive `Ariel OS / Backups` (114 tablas, 6,816 filas, 72 migraciones, última `canonical_069_profile_delivery`).
- `B1 RESTORE PASS` con checkout separado de `5ff1d29` (cadena 001–069), PG16 local.

## 2. Ensayo con copia restaurada (PG16 local, datos reales fuera de Git)
- 070 de `main` aplicada sobre la copia restaurada sin error; `widen_pilot` devolvió W6 con `profile`.
- `foundation.backup_table_hashes()` antes/después: solo cambian `foundation.capability`, `foundation.domain`, `foundation.pilot` y `foundation.pilot_change` (5 → 6). Ninguna otra tabla cambió.
- `tests/profile/real_lane.sql` sobre una copia de esa base: `PRF REAL LANE PASS`; los hashes por tabla quedan iguales después (la prueba revierte su transacción).
- `tests/p5/rls_all_tables_smoke.sql`: `P5 PASS`, 115 tablas de dominio con RLS.

## 3. PAR-01 antes (alojado en 069 = base limpia `sql/001`–`069` de `5ff1d29`)
F_code `0fc0d510…` (284), C `d8f12b73…` (154), V `80dabedd…` (37), T `9263f772…` (251), K `1dcc9aa7…` (827), I `4e0bc23f…` (262), CONTRACTS `d0067a0e…` (22). Coinciden; F difiere solo en comentarios (conocido).

## 4. Aplicación
- `canonical_070_profile_real_lane` (versión `20261211183742`), en una sola parte.
- md5 de `statements` en `supabase_migrations.schema_migrations` = `f07d9409e0cc855ae738ae5d5b4c00fe` = md5 de `sql/070_profile_real_lane.sql` (44,171 bytes).

## 5. PAR-01 después (alojado = base limpia `sql/001`–`070` de `main`)
F_code `e87dbc78…` (293), C `cd458df1…` (155), V `80dabedd…` (37), T `278546f3…` (252), K `749978f1…` (834), I `07299cb1…` (263), CONTRACTS `2f2b6c5e…` (22). Coinciden entre sí y con la huella esperada en [PROFILE_REAL_LANE](../PROFILE_REAL_LANE.md). F difiere solo en comentarios.

## 6. Comprobación en vivo (F4)
- `bootstrap`: Profile con `open_when` nuevo; `data_policy` muestra W6 con `profile`.
- `index('profile')`: tres áreas (`profile.learning`, `profile.retrieval`, `profile.consumption`) con los textos de 070.
- `profile.admit_source` por el conector: `42501 Source unavailable` (sin vínculo de propietario).
- Estado: W6 abierto con 8 dominios, `profile.lane_open('pilot:W6')` verdadero, `profile_runtime.binding` 0, `profile_runtime.suspension` 0, `profile.fixture_source` 0, `profile.contribution` 0, `foundation.backup_tables()` 114, 0 tablas de dominio sin RLS.
- La función Edge no cambia con 070; no se redesplegó.

## 7. Respaldo posterior
- `ariel-os-beta4-backup-2026-12-11-1240-post-070.json.gz` en Drive (114 tablas, 6,820 filas, 73 migraciones). `B1 RESTORE PASS` con `main`.
- Diferencias con el previo: las cuatro tablas de 070, más `foundation.connector_call` (+3, las tres llamadas F4 de esta comprobación) y `foundation.connector_key` (último uso).
- Copias locales de datos reales y bases de ensayo borradas al terminar.

## No verificado
- Alta del dueño en Supabase Auth, `profile_runtime.enroll_owner`, registro de políticas y admisión de una fuente real: aún no hechos.
- Contenido byte a byte de la función Edge desplegada contra el repo.
