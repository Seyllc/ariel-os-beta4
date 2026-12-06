# Conector de Beta 4 (F4)

Un solo conector MCP para todos los agentes. Decisión: DECISIONS F4-01.

## Piezas

| Pieza | Dónde |
|---|---|
| Puerta MCP (sin lógica) | `supabase/functions/ariel-os-beta4-mcp/index.ts` |
| Entrada única en la base | `public.ariel_os_connector(key, action, args)` — `sql/056_f4_connector.sql` |
| Llaves (solo hash) y registro de llamadas | `foundation.connector_key`, `foundation.connector_call` |
| Prueba | `tests/connector/connector_smoke.sql` (marcadores F4C, F4 CONNECTOR PASS) |

## Herramientas

`bootstrap` → `index(domain)` → `contract(area)` antes de escribir (incluye las firmas exactas) → `call(fn, args)` para escribir o consultar funciones que nombra un contrato, con los nombres del contrato o los exactos. `browse`, `about`, `read` (solo vistas y tablas) y `rules` para leer. Sin SQL libre.

Funciones que ningún contrato nombra pero se usan a diario: `foundation.connector_extra` (cada una con su motivo). Agregar una es una fila, con decisión registrada.

## Puesta en marcha (solo con 🟢 del propietario)

1. Aplicar `sql/056_f4_connector.sql` en `lgobfwjdtdnbwcarnlil` (nombre `canonical_056_f4_connector`) y correr `tests/connector/connector_smoke.sql` con reversión.
2. Desplegar la función `ariel-os-beta4-mcp` con `verify_jwt = false` (la llave de la URL es la autenticación).
3. Emitir una llave por plataforma: `select * from foundation.connector_issue_key('claude');` La llave se muestra **una sola vez**; no se guarda en Git ni en memoria.
4. URL: `https://lgobfwjdtdnbwcarnlil.supabase.co/functions/v1/ariel-os-beta4-mcp?access_key=<llave>`. El propietario la pega en el conector «SPM» de claude.ai (lo edita él, no el agente).
5. Probar desde un chat nuevo: `bootstrap` debe decir `Ariel OS Beta 4`.

## Operación

- Revocar: `select foundation.connector_revoke_key('<key_id>', '<motivo>');`
- Uso: `select k.label, c.action, c.fn, c.ok, c.sqlstate, c.called_at from foundation.connector_call c join foundation.connector_key k on k.id=c.key_id order by c.id desc limit 50;`
- Beta 3 no se toca: su función `ariel-os-user-mcp` queda como estaba, solo consulta.
