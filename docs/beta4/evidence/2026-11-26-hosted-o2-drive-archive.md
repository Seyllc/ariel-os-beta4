# Evidencia — O2 (archivo en Drive) en alojado — 2026-11-26

Autorización: propietario, 2026-11-26 21:20 CST («Me sirve esa carpeta») y 21:22 CST («Si»). Evento `owner_confirmation` `453370e0…` (`chat:2026-11-26:o2-drive-archive`, `{"pilot":"W6"}`).

## Verificación previa (solo lectura)

- Los cuatro PDFs adjuntos de los correos enviados (INV-00101 a 00104) se descargaron de Gmail. Su sha256 es **igual** al `content_sha256` de su `office.document_version` (a6200c74…, 358fbafb…, b831a38f…, 5ad7a6c1…).
- `office.document_location` estaba vacía.

## Escrituras reales

1. Drive: carpetas `Office` → `Invoices` → `2026` dentro de la carpeta «Ariel OS» existente.
2. Drive: los cuatro PDFs subidos sin conversión. Descargados de nuevo desde Drive: **sha256 idéntico** a la versión registrada (4/4).
3. Supabase `lgobfwjdtdnbwcarnlil`: `office.add_location(…, 'GDRIVE', url, 453370e0…)` ×4 → `RECORDED` ×4.
4. `foundation.set_owner_rule('office','drive_archive', …)` → versión 1. `foundation.index('office')` ahora incluye `owner_rules`.

## Después

- `foundation.event_attention(24)` = 0 y `event_attention(0)` = 0.
- Sin migraciones nuevas: paridad 38/38 sin cambios.
- Ningún secreto, PDF ni enlace de Drive en Git.
