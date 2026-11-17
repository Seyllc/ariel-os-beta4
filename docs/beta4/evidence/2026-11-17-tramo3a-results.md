# Tramo 3A — resultados finales reproducibles

**Fecha:** 2026-11-17, America/Chicago. **Entrega:** M1–M4 implementados para revisión en [PR #10](https://github.com/Seyllc/ariel-os-beta4/pull/10), sin merge.
**Código probado:** `ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f`. `working_tree_dirty=false` describe el árbol al iniciar aquella ejecución, antes de los cambios documentales posteriores; no describe un árbol limpio durante la preparación del cierre.
**Reporte ejecutado:** [3a-final.json](3a-final.json), copia del reporte original con idéntico contenido JSON; Git normaliza únicamente CRLF a LF al publicarlo. Contiene versiones, aislamiento, huellas SHA-256 de migraciones/runner/tests, escenario, resultado y duración. El commit de publicación documental tiene un SHA distinto, identificable en Git y en la PR; no se sustituye por él el SHA del código probado. No se repitieron implementación ni pruebas durante este cierre.

## 1. Comando y resultado global

Desde la raíz de `Seyllc/ariel-os-beta4`:

```powershell
python scripts/run_3a.py --stage all --report work/3a-final.json
```

**Salida real:** proceso terminó con código **0**, **28 escenarios: 23 PASS, 5 PARTIAL, 0 FAIL/BLOCKED**; última línea `CLEANUP verified: disposable container removed`. PARTIAL identifica límites del contrato original T2C; no una aserción local fallida. Todas las aserciones locales ejecutadas se cumplieron. No se declara PASS global de los cinco T2C que requieren eventos.

El runner usa solo la biblioteca estándar de Python (3.12.10 probado) y Docker. Crea su propio contenedor/base, aplica las tres migraciones y carga únicamente fixtures sintéticos. No acepta un DSN ni una base/contenedor ya existente. Puede localizar el CLI Windows per-user o recibir `--docker <ruta>`; `--context` debe resolver a named pipe/Unix socket local.

## 2. Entorno y autenticación comprobados

| Comprobación | Resultado observado |
| --- | --- |
| Docker Desktop / Engine / CLI | 4.99.0 / 29.9.3 / 29.9.3 |
| Contexto / endpoint | desktop-linux / `npipe:////./pipe/dockerDesktopLinuxEngine` |
| Imagen oficial fijada | `postgres@sha256:0d938e975177bef9f1f61f3f9dbcf2e0aa0a139568f66d3415ed8892eb97f6ac` |
| Servidor | PostgreSQL 17.12 (Debian 17.12-1.pgdg13+1), Linux x86_64 |
| Red / puertos / mounts persistentes | `none` / ninguno / ninguno |
| PGDATA | tmpfs, 256 MiB; contenedor `--rm` |
| Autenticación | Todas las reglas HBA `scram-sha-256`; contraseña incorrecta rechazada |
| Actores | Logins PostgreSQL sintéticos separados de propietario/agentes, contraseñas efímeras en memoria |
| Fin de ejecución | Contenedor detenido/eliminado; ausencia comprobada |

La imagen usada y su configuración no son un despliegue de producción. Ninguna credencial fue almacenada en Git; el reporte solo conserva metadatos y resultados sin payloads reales.

## 3. Matriz T2C-01–15

| ID | Resultado | Evidencia local / límite |
| --- | --- | --- |
| T2C-01 | PASS | Resolución inequívoca 706A, ID canónico, contexto/versiones y referencia Work concordante |
| T2C-02 | PASS | Dos entidades con alias 706F en sitios visibles diferentes; AMBIGUOUS sin elección |
| T2C-03 | PASS | Referencia sin contexto: NO_REFERENCE/AMBIGUOUS; ninguna propuesta/entidad implícita |
| T2C-04 | PARTIAL | UNKNOWN_UNIT_OF_KNOWN_BUILDING, propuesta OPEN y vínculo sintético, sin crear entidad; conservación de evento pertenece a 3AB |
| T2C-05 | PARTIAL | 701C permanece localmente pendiente; sufijo no demuestra evidencia; AWAITING_CONFIRMATION de evento pertenece a 3AB |
| T2C-06 | PASS | Política B+ exacta y evidencia explícita verificada producen un efecto y recibo versionado; patrón nominal no basta |
| T2C-07 | PASS | Edificios 701 y 706 comparten sitio: autorización 701 no permite alta en 706 |
| T2C-08 | PASS | Sesiones concurrentes y locks observados: revocar primero impide efecto; ejecutar primero confirma antes de revocación |
| T2C-09 | PASS | Login real/SCRAM, autoaprobación y suplantación rechazadas; decision_ref inventada o de otra propuesta no autoriza |
| T2C-10 | PARTIAL | Dos agentes/fuentes distintas: una propuesta, dos vínculos, una decisión, una identidad/recibo; eventos durables quedan en 3AB |
| T2C-11 | PARTIAL | Replay local con misma/nueva clave devuelve mismo recibo y un efecto; payload conflictivo rechazado; replay de evento queda en 3AB |
| T2C-12 | PARTIAL | Cambio de versión/estructura Work supersede propuesta antes del efecto, sin alta; nueva intención usa nuevas precondiciones; no aplica evento Work |
| T2C-13 | PASS | Ámbito oculto y ausente producen idéntica respuesta neutral, sin candidato restringido ni lectura directa |
| T2C-14 | PASS | Sentinel sensible sintético ausente en respuestas/auditoría Work; propósito restringido y escrituras al fixture denegados |
| T2C-15 | PASS | Corrección de grafía versionada sobre el mismo ID; 706F→706D abre revisión no ejecutable, sin modificar estructura Work |

## 4. Trece verificaciones adicionales ejecutadas

Todas figuran **PASS** en el reporte final:

- `M1-context-revocation`: dominio/contexto/finalidad exactos y versión de revocación.
- `M1-authentication-boundary`: contraseña errónea, SET ROLE/SESSION AUTHORIZATION, metadata/GUC, acceso a tablas y aislamiento transaccional no permitido.
- `M1-validity`: políticas futuras/caducadas no autorizan.
- `M2-shared-proposal`: dos sesiones concurrentes comparten intención y conservan referencias individuales filtradas por actor.
- `M2-request-idempotency`: misma llamada reproducida; misma clave con payload distinto rechazada.
- `SEC-decision-lifecycle`: decisiones del propietario revocadas, vencidas o rechazadas producen cero efecto.
- `SEC-confirmation-revocation-race`: confirmar no elude revocación posterior de capacidad de ejecución; espera por lock observada.
- `SEC-identity-atomicity`: fallo inyectado antes de guardar alias revierte entidad/estado/receipt/request; retry posterior aplica una vez.
- `SEC-privileges-RLS`: roles sin superuser/BYPASSRLS, no EXECUTE público, RLS forzada, fixture sin DML para ejecutor, SELECT oculto y UPDATE entre ámbitos rechazado por WITH CHECK.
- `SEC-evidence-provenance`: fuente inventada, de otro referente o retirada no satisface evidencia; el cliente no puede insertar en el oráculo.
- `SEC-replay-after-read-revocation`: recibos/propuestas cacheados no eluden revocación de lectura; otro actor con autorización independiente conserva su acceso.
- `SEC-confirmation-idempotency`: dos confirmaciones concurrentes idénticas producen una decisión; otra confirmación obsoleta no decide dos veces.
- `SEC-same-request-concurrency`: dos ejecuciones simultáneas de la misma clave producen una mutación y un request/receipt.

Las carreras usan sesiones distintas de PostgreSQL por TCP interno y aserciones sobre `pg_locks`/`pg_stat_activity`, además de conteos/recibos después del commit. No son mocks del motor SQL. Los helpers de diagnóstico RLS y el trigger de fallo se instalan solo en el laboratorio, se retiran al terminar y nunca forman parte de las migraciones.

## 5. Investigación del NameError y validez histórica

[VERIFIED] Fuentes: commits y diff Git, reportes originales conservados y registros locales de comandos ya ejecutados. [Extractos de diez ejecuciones históricas](3a-execution-history.json) conservan comando, salida, código de salida y fecha de terminación; no son nuevas ejecuciones. Se normalizaron saltos de línea y se retiraron el prefijo absoluto del checkout y mensajes previos de ayuda/Git. Las horas siguientes son UTC y proceden de esos registros.

| Ejecución terminada el 2026-11-17 | Reporte / resultado real | Uso legítimo y límite |
| --- | --- | --- |
| 09:46:48 y 09:48:27, `--stage m1` | `work/m1-report.json` y [3a-m1.json](3a-m1.json); 3 PASS cada una, exit 0 y limpieza | Acreditan sus aserciones de Foundation en árboles de desarrollo. No validación de contraseña: el laboratorio aún admitía trust. No afectadas por el NameError posterior. |
| 09:52:28, primer `--stage m2` | `work/m2-report.json`; 3 PASS, 1 FAIL (T2C-01), exit 1 y limpieza | Falló por referencia PL/pgSQL ambigua `c.scope_id`. Evidencia de fallo, descartada como conformidad M2; los casos posteriores no se ejecutaron. |
| 09:53:05 y 09:55:13, `--stage m2` corregido | Misma ruta [3a-m2.json](3a-m2.json), 10 PASS y 2 PARTIAL cada una, exit 0 y limpieza | El JSON conservado es el último de esa ruta. La salida de ambos intentos acredita su terminación, no igualdad byte a byte de sus reportes. No acreditan validación de contraseña ni efectos M3. |
| 10:02:13, primera suite M3 `--stage all` | `work/m3-report.json` de ese intento fue reemplazado; salida conservada: 13 PASS, 2 PARTIAL, 1 FAIL, exit 1 y limpieza | T2C-09 falló porque una contraseña incorrecta era aceptada por trust. No conforme; casos posteriores no ejecutados. [UNKNOWN] Bytes completos de aquel JSON fallido, no conservados en la ruta actual. |
| 10:04:17, suite M3 tras SCRAM | [3a-m3.json](3a-m3.json), idéntico al `work/m3-report.json` actual; 19 PASS, 5 PARTIAL, exit 0 y limpieza | Evidencia histórica de 24 casos sobre árbol modificado con HEAD `10bfc22`. No es prueba del código M4 posterior ni un árbol limpio. |
| 10:10:37, revisión M4 | [3a-m4-review.json](3a-m4-review.json), copia íntegra de `work/m4-review-report.json`; 23 PASS, 5 PARTIAL, exit 0 y limpieza | Ejecución completa **anterior a b744d8c y al error**, HEAD `c8f10b8`, `working_tree_dirty=true`. Legítima para ese árbol y sus huellas; no para declarar ejecutable un checkout limpio de b744d8c. |
| 10:15:48, intento final desde `b744d8c` | `python scripts/run_3a.py --stage all --report work/3a-final.json`; exit 1, NameError, cero casos ejecutados | Falló al definir `Lab`, antes de `main()`, Docker y escritura del reporte. No produjo un reporte de conformidad; se descarta cualquier atribución de 23 PASS/5 PARTIAL a esta ejecución. |
| 10:17:21, final desde `ef1afb8` | [3a-final.json](3a-final.json); 23 PASS, 5 PARTIAL, exit 0 y limpieza | Única evidencia final de conformidad local 3A; árbol limpio al inicio, siete hashes de fuentes coincidentes con el commit probado. |

### Causa y corrección exactas

[VERIFIED] En [b744d8c](https://github.com/Seyllc/ariel-os-beta4/commit/b744d8c2a956ab81ebcf55c270d3a87630617bcd) se eliminaron del runner el import no usado `concurrent.futures` y cuatro constantes, incluida `S701`. Sin embargo, `Lab.grant(self, op, scope=S701, ...)` todavía la usaba como argumento por defecto. La evaluación de ese valor al definir la clase produjo `NameError: name 'S701' is not defined` (línea 64 en ese commit). El `py_compile` previo no ejecutaba esa definición y no acredita una suite funcional.

[VERIFIED] El [diff de corrección ef1afb8](https://github.com/Seyllc/ariel-os-beta4/commit/ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f) añade exactamente una línea en `scripts/run_3a.py`: `S701 = '00000000-0000-4000-8000-000000000701'`. No cambia SQL ni pruebas. El intento final fallido no invalida retroactivamente M1/M2/M3 ni la revisión M4 completada; sí impide atribuir sus resultados al runner defectuoso de b744d8c.

[VERIFIED] En la revisión M4, los hashes de las tres migraciones y los tres archivos de pruebas coinciden con b744d8c y ef1afb8; **el hash del runner no coincide con ninguno**. Se conserva el hash histórico, sin sustituirlo por uno nuevo. [UNKNOWN] El reporte por sí solo no reconstruye todos los bytes de ese runner modificado ni permite tratar su HEAD base como snapshot exacto. Por tanto, la afirmación publicada en b744d8c de que «la suite de revisión completó 28 escenarios» es acreditable como antecedente de desarrollo, **no como prueba de que b744d8c limpio pasó la suite**.

### Por qué se acepta la ejecución final existente

[VERIFIED] El reporte final inicia a `2026-11-17T10:16:12.213471+00:00`; el registro del comando termina a `2026-11-17T10:17:21.214Z` con exit 0 y `CLEANUP verified: disposable container removed`. Sus 28 IDs únicos, estados y textos de resultado coinciden con la salida conservada, incluyendo los últimos cuatro casos de seguridad M4. La configuración registra PostgreSQL 17.12, aislamiento local, todas las reglas HBA SCRAM y `cleanup_verified=true`. Se contrastaron los siete SHA-256 de fuentes contra Git en ef1afb8 y contra los archivos actuales, sin ejecutar el runner.

SHA-256 del JSON final original local (CRLF): `27cf294be5b91abee813c15ea5eefbeb46954acb9f9228968879bb31614e1dfb`. SHA-256 de su contenido publicado en Git (LF): `7f0fddf09db4054dec4d4cebc90df02f687a3535c46db6af7f5ff6aa0fff42ed`. Se comprobó igualdad exacta después de normalizar únicamente CRLF→LF, además de igualdad del JSON parseado; ninguna clave, resultado o huella de código cambió. Las dos huellas de cada reporte histórico constan en [el manifiesto de ejecuciones](3a-execution-history.json). La comprobación del blob publicado detectó esta normalización después del primer push documental y motivó una aclaración documental posterior, sin alterar reportes ni configuración Git. No hay una certificación externa: es evidencia local del laboratorio sintético y no reemplaza revisión contractual/de seguridad.

## 6. Pendientes y riesgos para revisión

**NOT RUN/fuera de 3A:** T2C-16/17, T3AB, T2C-18/19, Supabase Auth/JWT/Data API, agentes reales, fuentes reales, carga de producción, retención real y exposición pública. No existen inbox, worker, ciclo de eventos, watchdog, reintentos ni incidentes de eventos en esta entrega.

El [contrato de integración v1](../INTEGRATION_3A_V1.md) distingue recibos Identity y Work, detalla argumentos/estados/versiones, revalidación, correlación, idempotencia y obligaciones de 3AB. El lock global reduce paralelismo y no promete protección DoS. El administrador PostgreSQL/Docker es confiable. El oráculo solo prueba evidencia sintética y no certifica existencia física; deberá reemplazarse bajo contrato/autorización propios antes de fuentes reales. Ninguna creación ni corrección Identity mueve trabajos.

**[DECIDED — reserva expresa del propietario] `explicit_attestation` continúa reservada a revisión externa.** El oráculo de 3A comprueba coincidencias entre referencias de prueba (fuente, ámbito y referente), no la existencia física de una unidad. La separación entre creación autónoma B+ y confirmación expresa del propietario sigue pendiente de revisión contractual. T2C-06 PASS describe las aserciones ejecutadas del prototipo, no aprueba esa regla como política definitiva. Durante este cierre no se cambia su comportamiento ni el contrato implementado.

M1–M4 quedan entregados para **revisión del propietario**, no integración automática. No se consultó/modificó Beta 3/SSPM-OS, se migraron datos reales, se creó cloud/producción, se hizo push a main ni se inició 3AB/3B.

## 7. Separación entre ejecución y publicación documental

El cierre incorpora únicamente Markdown y evidencia JSON de ejecuciones anteriores. El SHA del código probado permanece `ef1afb8c1e3f335e5b4e27f69ae0a7de5b10477f`; el SHA de publicación se informa después del commit y de verificarlo con `git ls-remote`, en la PR #10 y en la entrega. No se intenta insertar el SHA de un commit dentro de su propio contenido.

La verificación documental compara **todos** los paths versionados contra ef1afb8, no solo SQL: no cambia ninguna migración/función, runner, prueba, dependencia, configuración ejecutable ni `INTEGRATION_3A_V1.md`. `work/close_docs.py` permanece ignorado como herramienta temporal y no forma parte del producto ni se vuelve a ejecutar. El árbol recibió modificaciones documentales después de la prueba; `working_tree_dirty=false` se conserva como observación histórica, no como afirmación sobre esos cambios.

Los antecedentes retirados del HANDOFF activo y la sección anterior de ROADMAP se conservan íntegros en [HISTORY](../HISTORY.md). El resto de ROADMAP mantiene los acuerdos y límites de 3AB/3B. DECISIONS conserva íntegramente el prefijo publicado en ef1afb8 y añade la procedencia de este cierre y la reserva de revisión.

[VERIFIED — validación documental, no suite funcional] Se revisaron el diff completo y los archivos nuevos, JSON/UTF-8, huellas de las siete fuentes ejecutables y de los reportes, 28 IDs/resultados contra la salida histórica, tres secciones del HANDOFF, preservación literal en HISTORY, prefijos de DECISIONS/SOURCES, contratos intactos, enlaces/anclas locales y búsqueda heurística de credenciales. `git diff --check` sin errores. Solo hay Markdown/evidencia JSON publicable; los auxiliares de cierre siguen ignorados. No se encontraron secretos nuevos. Persisten tres enlaces históricos al mismo ancla sin acentos de 2C en DECISIONS/ROADMAP/SOURCES; se conservan las entradas previas y se añade en cada documento la referencia correcta, sin nuevos enlaces locales rotos. Esta limitación documental no se presenta como una validación perfecta del histórico.
