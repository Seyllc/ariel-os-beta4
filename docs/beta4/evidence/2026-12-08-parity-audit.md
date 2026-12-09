# Auditoría de paridad — 2026-12-08

Pedida por el propietario el 2026-12-08 a las 21:16 CST para saber qué tan replicable es Beta 4. Agente: Claude Opus 5.5. Solo lectura en alojado; no se aplicó nada ni se tocaron datos.

Base de comparación: `main` = `3ce44ed` (ya con W12 integrado, PR #103 y #104) y Supabase Beta 4 `lgobfwjdtdnbwcarnlil`.

## 1. Migraciones

- 59 archivos en `sql/` (001–059, sin huecos).
- 61 filas en `supabase_migrations.schema_migrations`: 059 es la última; 054 está en tres partes (`part1`–`part3`), conforme a PAR-01.
- Ninguna migración alojada sin archivo, ni archivo sin aplicar.

## 2. Huella del esquema (`tools/parity/schema_fingerprint.sql`)

Base limpia: PG16 local, nuevo clúster, `sql/001`–`059` en orden `C`, `ON_ERROR_STOP=1`, sin errores.

| Grupo | Objetos | Alojado = limpio |
|---|---|---|
| F (funciones con comentarios) | 227 | no, solo comentarios |
| F_code (funciones sin comentarios) | 227 | sí |
| C (columnas por relación) | 129 | sí |
| V (vistas) | 35 | sí |
| T (triggers) | 172 | sí |
| K (restricciones) | 631 | sí |
| I (índices) | 191 | sí |
| CONTRACTS | 17 | sí |

Tablas de dominio sin RLS en alojado: 0.

Las tres funciones cuya huella F difiere, por comentarios dentro del cuerpo:

- `foundation.connector_invoke`: el archivo tiene comentarios que alojado no tiene.
- `foundation.connector_issue_key`: lo mismo.
- `identity.register_clear`: alojado tiene tres comentarios que el archivo no tiene.

Conclusión: sin deriva. El esquema alojado se reconstruye desde `sql/`.

## 3. Conector

Función Edge `ariel-os-beta4-mcp`, versión 1, ACTIVE. El código desplegado tiene las mismas ocho herramientas (bootstrap, index, rules, contract, browse, about, read, call) y la misma lógica que `supabase/functions/ariel-os-beta4-mcp/index.ts`. NO VERIFICADO byte por byte.

## 4. Lo que no se reconstruye desde el repo

- **Datos reales del piloto W6.** Fuera de Git por diseño (AGENTS.md). No hay procedimiento de respaldo y restauración probado; `E2E_SUPABASE_TARGET.md` solo lo menciona. Es el hueco principal.
- **Configuración fuera del repo:** llaves del conector (se emiten con `foundation.connector_issue_key`, guía en `CONNECTOR.md`), instrucciones personalizadas de ChatGPT, permisos de Gmail y Drive, secretos de la función Edge.

## 5. Siguiente paso sugerido

Respaldo de los datos reales y prueba de restauración en una base aparte, con autorización del propietario.
