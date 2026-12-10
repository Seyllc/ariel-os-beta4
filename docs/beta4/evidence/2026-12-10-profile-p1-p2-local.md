# Profile PRF-P1 + PRF-P2 — checkpoint local, 2026-12-10

## Qué quedó hecho y verificado

Base de origin/main y merge de #120: 81a8b77a6ee179c7f01db49d22191a624ae32019. Rama local profile/prf-p1-p2 en checkout independiente. Los PR abiertos #107 y #116 solo modificaban documentación. Ambos editan HANDOFF.md, por lo que este checkpoint está en un archivo propio. La última migración en main era 064.

065 crea cinco tablas privadas. Cuatro conservan claim, aporte, evidencia y dependencia. La quinta admite eventos de fixture por dueño y carril, con FK al productor. Se instala vacía. Una llave F4 puede capturar un texto o etiquetarlo sintético, pero carece de una operación para admitirlo. La entrada comprueba la fila de admisión y la clase y clasificación exactas del evento. El carril permitido es exclusivamente synthetic. El dueño se deriva del puntero vigente, bajo bloqueo compartido. Si hay empate entre distintos propietarios, se deniega la escritura.

El contrato expone contribute y attach_evidence. Las funciones privadas y las tablas quedan excluidas de los conjuntos dinámicos callable/readable, incluso si aparece su nombre en texto futuro. F4 inyecta el agente y rechaza el atributo enviado por el cliente. Los reintentos se serializan por operación, agente y referencia. La evidencia conserva origen y huella del productor y limita ecos del mismo rol por aporte. Un agente puede declarar exposición o inducción. Una afirmación de independencia se conserva como UNKNOWN. Las FK compuestas y el ordinal estrictamente anterior preservan dueño, carril y aciclicidad de dependencias. Una referencia a un fixture no liquida el evento del productor por EU1.

| Prueba local | PostgreSQL 16.10 | PostgreSQL 17.6 |
|---|---|---|
| 001–065 desde vacío y suite SQL de la cadena limpia del workflow | PASS | PASS |
| Suite SQL histórica intercalada por migración según el workflow | PASS | PASS |
| Contratos F4, casos positivos y negativos de Profile, P5 RLS | PASS | PASS |
| B1 con filas en las cinco tablas, exportación y restore_check.sh | 108 tablas, 4226 filas, conteos y MD5 coincidentes | 108 tablas, 4226 filas, conteos y MD5 coincidentes |
| Huellas de esquema en base limpia antes y después de 065 | Ejecutadas | No requeridas para la comparación PG16 |

La prueba reproducible es tests/profile/contributions.sql. La CI PG17 ejecuta la prueba tras 065 tanto en limpio como por etapas, y conserva fixtures en una base desechable para el round trip B1. P5 detectó 109 tablas con RLS en nueve esquemas. La restauración comprobó las FK de Profile tras cargar con triggers desactivados. Una prueba negativa PG17 introdujo una dependencia huérfana bajo réplica en una transacción desechable y obtuvo el rechazo B1 esperado. En PG17 dos sesiones F4 enviaron la misma referencia simultáneamente; devolvieron RECORDED y DUPLICATE con el mismo UUID.

Se probó el punto de entrada MCP por HTTP en loopback contra una copia restaurada PG17, con Deno 2.9.9, PostgREST 16.7, JWT sintético service_role y el handler del repositorio. Se verificaron initialize, lectura del contrato, aporte, retry, anexo, rechazo de suplantación y rechazo de lectura directa. Un proxy local quitó el prefijo /rest/v1. El lanzador fijó el listener a loopback y sustituyó solo la declaración ambiental de tipos de Supabase por una declaración local vacía.

Huella PG16 limpia posterior a 065: F_code 259/b4ff8182afa48d54585571844c8bb340, C 145/e353df79ae00dfa71855a08ea32f8667, V 36/39be39f4d2fcb1e6c6fff63f5d25b57b, T 241/078b7f78741d00033ced13fa8749a8ed, K 775/b78d900ffa1668f7dc462d11e20a40ac, I 246/524516ef533c4e3d69e94a7dc3bb8b34, CONTRACTS 20/1806aadca5bf019fa09c6378e32f9afc.

## Qué quedó a medias

Pendientes para integración: revisión del diff y CI remota. Docker Desktop estaba detenido. Las suites SQL se ejecutaron con PostgreSQL portátil aislado. El job auxiliar de facturas PDF y la infraestructura del gateway alojado no se verificaron en este tramo. La prueba local cubre el transporte MCP y la función publicada por PostgREST. No se comparó paridad con el alojado.

Se mantiene el hallazgo de autoridad de #120. F4 identifica a la plataforma; la autoridad del propietario para abrir fuentes reales, controlar uso o borrar requiere decisión separada. La admisión privada de fixtures es el límite de P1/P2. Los permisos de P3 y el consumo de PRF-03/04 quedan pendientes de sus propios gates.

## Siguiente paso exacto

Revisar la migración 065, la prueba de contrato, la restauración B1 y el diff contra 81a8b77. Reconciliar el HANDOFF con #107 y #116 cuando se autorice integrar. Rama y commit permanecen locales.

### Compatibilidad B1 entre 064 y 065

PostgreSQL 17.6 local. Se reconstruyó 001–064 desde `81a8b77`, se capturó el evento sintético `fictional:b1:pre065` y se exportó con `public.ariel_os_backup`. La lista de migraciones alojadas estaba vacía en esta instancia local. El SHA-256 del archivo, antes y después de las pruebas, fue `bdbb020351c6d754ed88dceb9f434e5773870b71d7ab7f54b5b1fd8f7c381fb6`.

| Operación sobre bases desechables independientes | Resultado observado |
|---|---|
| Restaurar el archivo con el esquema y el script B1 de `81a8b77` | `B1 RESTORE PASS: 103 tables, 91 rows`. Todos los conteos y MD5 coincidieron. |
| Restaurar el mismo archivo con el esquema y el script B1 de `9948a2e` | El script devolvió error. `B1 RESTORE FAIL: table sets differ (backup vs sql/)` antes de cargar las filas. |
| Aplicar 065 sobre la copia que había pasado B1 en 064 | 108 tablas en el respaldo, cinco de Profile con cero filas en total, una fila para el evento de control. Pasaron `tests/profile/contributions.sql` y `tests/p5/rls_all_tables_smoke.sql`. |

El control de igualdad de conjuntos se ejecutó tal como está en cada revisión. En Git Bash para Windows, la prueba de 064 suministró a `mktemp` una ruta legible por el cliente PostgreSQL nativo. La prueba usó exclusivamente el archivo ficticio recién generado.
