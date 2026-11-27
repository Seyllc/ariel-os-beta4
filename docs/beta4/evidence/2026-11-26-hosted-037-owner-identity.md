# Evidencia — 037 (nodo del propietario) en alojado — 2026-11-26

Autorización: propietario, 2026-11-26 20:38 CST: «Sí, estoy de acuerdo. Y sí, hace el cambio estructural».

## Orden real (desviación del proceso)

1. 037 se aplicó en alojado `lgobfwjdtdnbwcarnlil` como `canonical_037_owner_identity` (versión `20261127023850`) desde una sesión de chat, **antes** de estar en Git.
2. Fila real: `foundation.set_owner_identity(<nodo del propietario>, <evento owner_confirmation 94b5861f…>)`. `foundation.bootstrap()->'owner'` devuelve el nodo con su etiqueta.
3. Este PR agrega `sql/037_owner_identity.sql` reconstruido desde `supabase_migrations.schema_migrations`: **sha256 `881e889b…badb5f` igual en archivo y en alojado** (035 `c9f51c51…` y 036 `709fb4c6…` también coinciden).

## Pruebas

- Local PG16.15, cadena limpia 001–038 + las 24 pruebas de la CI + `tests/w8/owner_identity_smoke.sql`: PASS (exit 0).
- Local PG16.15, regresión por etapas F0–F5 … 036 → 037 → 038 → W8: PASS (exit 0).
- Mutación: sin 038, W8 falla con «latest owner row does not win» (defecto real de 037, ver DECISIONS W8-01).
- CI PG17: ambos jobs PASS ([run 45930600927](https://github.com/Seyllc/ariel-os-beta4/actions/runs/45930600927)).
- 038 aplicada en alojado 2026-11-26 20:53 CST (propietario: «Si») como `canonical_038_owner_identity_order`; sha256 `52550900…39bd88` igual en archivo y alojado: **paridad 38/38**.
- W8 en alojado con reversión por centinela (`W8_HOSTED_SENTINEL_ROLLBACK: W8 PASS`), sin `pg_sleep` entre las dos filas: PASS. Residuos: 0 eventos `fictional:w8:%`, 0 entidades W8; `owner_identity` sigue con 1 fila (el propietario real).

## Otras escrituras reales de la misma sesión (datos, sin esquema)

Ticket Buildium 1784265 (206 Craddock Avenue, unidad 1) como un trabajo con cuatro ítems; sitio y unidad aceptados por el propietario; inquilinos Brian Gervais y Yolitzi Saldivar Lemus; Clear River `manages` ocho sitios (todos menos 413 Candlelight y los ficticios); Armando `general_contractor_for` 413 Candlelight y `hires` al propietario; relaciones de amistad y familia del propietario. Una primera interpretación del ticket nombró equipos no registrados y quedó en `WAITING_IDENTITY`; la revisión 2 sin equipos se aplicó (los pendientes de la revisión 1 conservan el texto del equipo).
