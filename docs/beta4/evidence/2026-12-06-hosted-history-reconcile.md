# Conciliación del historial alojado — 2026-12-06

Autorización del propietario: 2026-12-05 23:16 CST («Haz la conciliación de una vez»). Agente: Claude Opus 5.5. Base: `main` = `1995a2c` y Supabase Beta 4 `lgobfwjdtdnbwcarnlil`.

## 1. Estado antes

- `sql/`: 58 archivos, `001`–`058`, consecutivos.
- `supabase_migrations.schema_migrations`: 60 filas, 6 con nombre que no correspondía al archivo del repo.
- Texto (archivo contra `statements`, sin comentarios ni líneas vacías): 001–038, 042–053 y 055 idénticos. 039, 040, 041 y 058 iguales en código (solo cambian comentarios). 056 y 057 iguales salvo comentarios al final de dos líneas. La 054 del repo es el estado final consolidado de tres migraciones alojadas.

## 2. Esquema vivo (decide la paridad)

Huella con [`tools/parity/schema_fingerprint.sql`](../../../tools/parity/schema_fingerprint.sql), alojado contra una base PG16 limpia construida con `sql/001`–`058`:

| Tipo | Objetos | Alojado = local |
|---|---|---|
| Funciones, código sin comentarios (`F_code`) | 227 | sí |
| Funciones, texto completo (`F`) | 227 | no: 4 difieren solo en comentarios dentro del cuerpo (`identity.register_clear`, `foundation.connector_issue_key`, `foundation.connector_invoke`, `public.ariel_os_connector`) |
| Columnas | 129 tablas/vistas | sí |
| Vistas | 35 | sí |
| Triggers | 172 | sí |
| Restricciones | 630 | sí |
| Índices | 191 | sí |
| Contratos (`foundation.capability`) | 17 | sí |

Conclusión: sin deriva funcional. No se reaplicó nada en alojado para igualar comentarios.

## 3. Cambio hecho en alojado

Solo metadatos del historial (`supabase_migrations.schema_migrations.name`), en una transacción; las versiones y `statements` no cambiaron:

| Versión | Antes | Ahora |
|---|---|---|
| 20261127151613 | `canonical_039_enable_rls_all_domain_tables` | `canonical_041_enable_rls_all_domain_tables` |
| 20261128004212 | `039_office_zero_amount_lines` | `canonical_039_office_zero_amount_lines` |
| 20261128011856 | `040_office_no_charge_label` | `canonical_040_office_no_charge_label` |
| 20261205032611 | `agent_judgment_context_close_and_clear_identity` | `canonical_054_agent_judgment_part1_context_close_and_clear_identity` |
| 20261205032626 | `similar_entities_number_aware` | `canonical_054_agent_judgment_part2_similar_entities_number_aware` |
| 20261205033020 | `context_close_reconcile` | `canonical_054_agent_judgment_part3_context_close_reconcile` |

Después: 60 filas, 0 sin prefijo `canonical_NNN_`. Cada número `NNN` corresponde a `sql/NNN_*.sql`.

## 4. Diferencias que quedan, a propósito

- **Orden:** 041 se aplicó en alojado antes que 039 y 040 (aplicada antes de Git, 2026-11-27). Ordenar por versión no da el orden numérico; el resultado es el mismo en cualquier orden (la RLS no afecta al rol dueño).
- **054 en tres filas:** el historial conserva lo que de verdad se ejecutó; el repo guarda el estado consolidado.
- **Comentarios:** las 4 funciones de la sección 2 tienen comentarios distintos en alojado. Se igualan solas la próxima vez que una migración las reemplace.

## 5. Regla para lo que sigue

Vigente como regla del repo en `AGENTS.md` (PAR-01). Resumen:


Cada migración nueva se aplica en alojado con el nombre `canonical_NNN_<nombre del archivo>` y el mismo texto de `sql/NNN_*.sql`. Antes y después de aplicar, correr la huella en los dos lados: `F_code`, `C`, `V`, `T`, `K`, `I` y `CONTRACTS` deben coincidir.
