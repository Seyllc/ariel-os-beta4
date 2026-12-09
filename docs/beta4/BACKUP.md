# Respaldo de Beta 4 (B1)

Supabase en plan gratuito no guarda respaldos descargables. Este es el respaldo propio de Ariel OS: solo datos; el esquema se reconstruye desde `sql/`.

## Qué contiene

Todas las tablas de `foundation`, `identity`, `work`, `office`, `finance`, `health`, `personal` y `therapy` (menos las llaves de respaldo), como JSON, con conteo y md5 por tabla, tomados en una sola instantánea. Formato `ariel-os-beta4-backup/1`. Incluye la lista de migraciones aplicadas en alojado.

**Contiene datos personales reales (Therapy, Health, Finance).** Nunca va a Git. Se guarda en Google Drive del propietario, carpeta `Ariel OS / Backups`, comprimido (`.json.gz`).

## Cómo se toma

1. Un agente con acceso SQL al proyecto emite una llave de un solo uso: `select foundation.backup_issue_key(30);` (vence en 30 min; solo queda su hash).
2. Desde un entorno con red: `POST https://<proyecto>.supabase.co/functions/v1/ariel-os-backup` con el encabezado `x-backup-key: <llave>`. Responde `{"status":"ok","backup":{...}}`. La llave queda gastada.
3. Comprimir y subir a Drive con fecha en el nombre: `ariel-os-beta4-backup-AAAA-MM-DD.json.gz`.

## Cómo se prueba la restauración

`tools/backup/restore_check.sh <archivo> <base>` contra un PostgreSQL local (variables `PG*`): construye una base en blanco con `sql/`, carga cada tabla con los triggers apagados (`session_replication_role=replica`), ajusta las columnas identidad y compara conteo y md5 de cada tabla con el respaldo. Imprime `B1 RESTORE PASS` o la tabla que no coincide.

Un respaldo solo cuenta como bueno si pasó esta prueba. El CI hace la misma vuelta completa con los datos ficticios en cada PR.

## Restaurar de verdad (emergencia)

Mismo procedimiento sobre un proyecto Supabase nuevo: aplicar `sql/` en orden (PAR-01), cargar con `tools/backup/load_rows.sql` como superusuario o rol con `session_replication_role`, verificar con `foundation.backup_table_hashes()`, desplegar las funciones Edge y emitir llaves nuevas del conector. NO VERIFICADO sobre un proyecto alojado nuevo.
