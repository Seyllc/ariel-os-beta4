# ROADMAP — Ariel OS Beta 4

**Actualizado 2026-11-20. Un bloque cada vez, un criterio de aceptación.**

## Bloque 1 — una sola verdad, instalación canónica desde cero

| Criterio | Resultado |
|---|---|
| `sql/001–011` sin huecos, 3A y experimentos fuera de ejecución | **PASS** en main ([PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32)) |
| Nueva base PG17 + suite F0–F5 + prueba ficticia de tres ubicaciones | **PASS** ([CI #44817069840](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840)) |
| Resguardo del esquema alojado experimental antes del reset | **PASS** ([archivo y PR #33](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md)) |
| Reset de Supabase Beta 4 y aplicación **exacta** de los 11 SQL | **PASS**; cero `pilot_*`, cero bucket/intake antiguo; 11/11 bytes idénticos |
| Misma aceptación de tres ubicaciones ficticias en alojado | **PASS**, 8 eventos sintéticos, Work/correcciones/pendientes verificados; [evidencia](evidence/2026-11-20-hosted-canonical-rebuild.md) |

**Bloque 1 CERRADO**. El proyecto Beta 4 alojado y los archivos de `main` expresan un solo esquema reconstruible. Nada de Beta 3 fue alterado.

## Bloque 2 — canal conversacional real con contenido todavía ficticio

**Pendiente; no implementado.** Criterio por fijar antes de escribir: una conversación normal en ChatGPT desde Android llega por el conector autorizado a Foundation, y otro agente recupera el evento original, lo interpreta y aplica Work; comprobar recibos e idempotencia desde otra conversación. No aprobar con payload manual escrito como sustituto de conversación. Respetar la infraestructura canónica y no abrir líneas de desarrollo ajenas.

## Bloque 3 — datos reales

**Bloqueado hasta autorización expresa separada** del propietario y aprobación previa del bloque 2. Direcciones reales, fotos, mensajes de terceros y trabajos personales fuera del repo público.

[HANDOFF actual](HANDOFF.md) · [DECISIONS](DECISIONS.md) · [HISTORY](HISTORY.md)
