# B1 (061) — primer respaldo real con restauración probada, 2026-12-09 CST

Autorización: «dale con el respaldo» (chat 2026-12-09 15:05 CST). DECISIONS B1-01.

## Contexto
- Organización de Supabase en plan `free`: sin respaldos descargables.

## CI
- PR #109, run 48405920114: cadena limpia 001–061 (PG17) con B1 y vuelta completa de respaldo y restauración con datos ficticios; regresión por etapas; PAR-01. Los tres trabajos verdes.

## Alojado
- `canonical_061_backup_export` y `canonical_061_backup_export_part2_c_collation`. La parte 2 nació del primer intento real: `office.charge` tenía conteo igual y md5 distinto porque el orden de las filas dependía de la intercalación por defecto del servidor (Supabase vs. PostgreSQL local). Desde la parte 2 el orden es por bytes (`collate "C"`). `sql/061` guarda el estado final.
- Función Edge `ariel-os-backup` v1 desplegada (sin JWT; la llave es la credencial). Llaves de un solo uso: dos emitidas, las dos gastadas.
- PAR-01 después (alojado = base limpia `sql/001`–`061` en PG16): F_code `324da995…` (236), C `28a2410c…` (130), V `f137a9d9…`, T `a5f102c1…`, K `c046ae52…` (634), I `8a11e4d7…` (193), CONTRACTS `4b4ae09f…`. Coinciden; F difiere solo en comentarios.

## Respaldo
- Tomado 2026-12-09 21:15:35 UTC por la función Edge: 94 tablas, 5,046 filas, 64 migraciones registradas. 1,850,496 bytes; comprimido 379,266 bytes, sha256 `e51382c2…105d90bc`.
- Guardado en Google Drive: `Ariel OS / Backups / ariel-os-beta4-backup-2026-12-09.json.gz` (tamaño verificado en Drive). No está en Git.

## Restauración
- `tools/backup/restore_check.sh` en PostgreSQL 16 local, base en blanco desde `sql/001`–`061`: **B1 RESTORE PASS — 94 tablas, 5,046 filas, conteo y md5 iguales al respaldo en todas.**
- La copia restaurada responde: `count_events` = 414 eventos, needs_agent 19, 1 pregunta abierta; 15 facturas (7 pagadas); Work con 28 pendientes abiertos y 22 trabajos; igual que alojado al momento del respaldo.
- NO VERIFICADO: restaurar sobre un proyecto Supabase nuevo (procedimiento en BACKUP.md).
