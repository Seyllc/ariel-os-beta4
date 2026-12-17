# Respaldo de Beta 4 (B1)

Supabase en plan gratuito no guarda respaldos descargables. Este es el respaldo propio de Ariel OS: solo datos; el esquema se reconstruye desde la revisión Git correspondiente a las migraciones aplicadas al tomarlo.

## Qué contiene

Todas las tablas de `foundation`, `identity`, `work`, `office`, `finance`, `health`, `personal` y `therapy` (menos las llaves de respaldo), como JSON, con conteo y md5 por tabla, tomados en una sola instantánea. Desde 065 se incluyen también las cinco tablas de `profile`, incluso vacías. Formato `ariel-os-beta4-backup/1`. Incluye la lista de migraciones aplicadas en alojado.

**Contiene datos personales reales (Therapy, Health, Finance).** Nunca va a Git. Se guarda en Google Drive del propietario, carpeta `Ariel OS / Backups`, comprimido (`.json.gz`).

## Cómo se toma

1. Un agente con acceso SQL al proyecto emite una llave de un solo uso: `select foundation.backup_issue_key(30);` (vence en 30 min; solo queda su hash).
2. Desde un entorno con red: `POST https://<proyecto>.supabase.co/functions/v1/ariel-os-backup` con el encabezado `x-backup-key: <llave>`. Responde `{"status":"ok","backup":{...}}`. La llave queda gastada.
3. Comprimir y subir a Drive con fecha en el nombre: `ariel-os-beta4-backup-AAAA-MM-DD.json.gz`.

## Cómo se prueba la restauración

1. Identifica el commit cuyo `sql/` reproduce la cadena aplicada al exportar. Contrasta los nombres de `backup.migrations` con el registro de despliegue, incluidas las migraciones aplicadas por partes. En PostgreSQL local esta lista puede estar vacía. En ese caso usa el commit registrado al generar el respaldo. Si falta evidencia para identificar la revisión, detén la restauración.
2. Abre un checkout independiente de ese commit y usa juntos su `sql/` y sus herramientas B1. Para un respaldo de 001–064, por ejemplo, sirve `81a8b77`. Un respaldo anterior puede requerir una revisión más antigua. Para uno tomado con 065 aplicada, selecciona la revisión que incluye 065 y las demás migraciones presentes en el origen. Conserva intacto el archivo histórico.
3. Desde ese checkout, ejecuta `tools/backup/restore_check.sh <ruta-absoluta-al-archivo> <base-desechable>` contra PostgreSQL local (variables `PG*`). El script recrea la base indicada, exige igualdad exacta de tablas, carga las filas con los triggers desactivados, ajusta las columnas identidad y compara los conteos y MD5 por tabla. Exige salida 0 y `B1 RESTORE PASS`. Si aparece `table sets differ`, revisa la correspondencia de versiones; añadir tablas vacías al archivo o excluirlas del control invalidaría la prueba.
4. Solo después de validar B1, si procede actualizar la copia restaurada, aplica en orden las migraciones pendientes sobre esa copia. Para 064 → 065, comprueba que el evento o fixture de control se conserva, que las cinco tablas de Profile empiezan vacías y que pasan los contratos y RLS de 065 en un entorno de prueba. Archiva por separado cualquier respaldo que se tome tras actualizar.

Un respaldo solo cuenta como bueno si pasó esta prueba. El CI hace la misma vuelta completa con los datos ficticios en cada PR.

## Restaurar de verdad (emergencia)

Mismo procedimiento sobre un proyecto Supabase nuevo: aplicar en orden el `sql/` de la revisión compatible (PAR-01), cargar con `tools/backup/load_rows.sql` como superusuario o rol con `session_replication_role`, verificar con `foundation.backup_table_hashes()`, desplegar las funciones Edge y emitir llaves nuevas del conector. NO VERIFICADO sobre un proyecto alojado nuevo.

Desde B1-R (2026-12-17), la restauración valida la procedencia de la evidencia de Profile con la misma regla que `profile.record_source` (070). El carril sintético cita eventos `profile_fixture`. Un carril real `pilot:<P>` cita eventos cuyo `raw_payload` lleva ese piloto y ninguna marca sintética. Además, el hash, el origen y la hora deben ser los del evento citado. Antes de B1-R, toda evidencia real se rechazaba («invalid Profile provenance or ancestry») aunque los datos estuvieran bien. CI incluye un fixture ficticio del carril real y una prueba negativa con una fila manipulada.

Desde 066, B1 incluye los principales históricos, las decisiones y los controles de Profile. El vínculo operativo de propietario y el esquema Auth quedan fuera de la exportación. Antes de cargar se vacía el vínculo, incluso si la validación posterior falla. Una copia restaurada requiere reconciliación externa de decisiones posteriores y vinculación administrativa deliberada para abrir el canal. [Verificación P3](PROFILE_P3_TESTING.md).
