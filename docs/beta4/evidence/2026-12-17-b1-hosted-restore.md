# B1 — respaldo alojado y restauración completa tras B1-R, 2026-12-17

Autorización: 🟢 del propietario (17:53 CST, chat de Claude) para fusionar B1-R y comprobar con un respaldo real que la restauración ya es completa.

Solo datos agregados. El archivo contiene datos personales reales y no está en Git.

## Respaldo

- Origen: Supabase alojado `lgobfwjdtdnbwcarnlil`, vía la edge function `ariel-os-backup` con una clave de un solo uso emitida por `foundation.backup_issue_key`.
- `taken_at`: `2026-12-17T23:58:57.455167+00:00`.
- Formato `ariel-os-beta4-backup/1`; 114 tablas; 10 493 filas.
- 76 migraciones registradas; la última, `canonical_073_owner_rule_validity_fixes`.
- Archivo: `ariel-os-beta4-backup-2026-12-17.json.gz`, 766 196 bytes, SHA-256 `f7c1a62b11b91638857aeeb8139a9943a745e0edf6ed651cdb9f952e364cb243`.
- Guardado en Google Drive del propietario, carpeta `Ariel OS / Backups`. La copia local en texto plano se borró después de comprimir y subir.

## Restauración

- [VERIFIED — LOCAL PG16] Checkout de main `0379dbc` (fusión de #147; `sql/` 001..073, que corresponde a las migraciones registradas).
- `tools/backup/restore_check.sh <archivo> <base-desechable>`: salida 0, `B1 RESTORE PASS: 114 tables, 10493 rows, every count and md5 equal to the backup`.
- La base desechable se borró al terminar.

## Nota de método

Un primer intento sacó el respaldo por la consola SQL (`execute_sql`) en lugar de la edge function. Esa copia falló la comparación MD5 en una tabla (`office.invoice_line_change`, 15 filas con el mismo conteo). No se investigó la causa; el respaldo válido es el de la ruta documentada en BACKUP.md, que pasó completo. No usar la consola SQL para respaldos.
