# ROADMAP — Ariel OS Beta 4

**Actualizado 2026-11-26. Un bloque cada vez, un criterio de aceptación.**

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

**Cerrado (2026-11-21).** Criterio aprobado por el propietario el 2026-11-20 ([B2-01](DECISIONS.md)): una conversación de ChatGPT llega a Foundation y otro agente la interpreta y aplica Work.

| Criterio | Resultado |
|---|---|
| 1. Interpretación desde otro agente sin editar el evento | **PASS** alojado ([evidencia](evidence/2026-11-20-b2-chatgpt-to-claude-hosted.md)) |
| 2. Claim y pendiente en la ubicación correcta | **PASS** alojado, tras la confirmación del propietario |
| 3. Replay `DUPLICATE` sin efectos nuevos | **PASS** alojado |
| 4. Lectura desde otra conversación | **PASS**: ChatGPT sin contexto, vía probe → bootstrap ([evidencia](evidence/2026-11-21-b2-criterion4-context-free-agent.md)) |
| Defecto: la ambigüedad no era visible fuera del JSON | **Corregido**: `012_confirmation_inbox` (preguntas `AGENT` y `SERVER`) PASS en CI PG17 y en alojado; paridad 12/12 ([evidencia](evidence/2026-11-20-hosted-012-confirmation-inbox.md)) |

## Work v1 — propuesto

Diseño en [WORK_V1](WORK_V1.md): gates W1 (continuidad + multi-hecho) → W2 (personas/compañías/propuestas) → W3 (trabajos) → W4 (visitas + calendario) → W5 (horas) → W6 (datos reales). Diseño **aprobado y fusionado** (PR #36). **W1 cerrado**: 013 + 014 en `main`, CI PG17 PASS, aplicados en alojado con paridad 14/14 ([evidencia](evidence/2026-11-21-hosted-w1.md)). **W2 cerrado**: 015 en `main`, CI PG17 PASS, aplicada en alojado con paridad 15/15 ([evidencia](evidence/2026-11-21-hosted-w2.md)). **W3a cerrado** (trabajos): 016 en `main`, CI PG17 PASS, aplicada en alojado con paridad 16/16 ([evidencia](evidence/2026-11-21-hosted-w3a.md)). **W3b cerrado** (tipos de hecho, hipótesis, decisiones): 017 en `main`, CI PG17 PASS, aplicada en alojado con paridad 17/17 ([evidencia](evidence/2026-11-21-hosted-w3b.md)). **W3 completo.** **W4 cerrado** (visitas y calendario): 018 en `main`, CI PG17 PASS, aplicada en alojado con paridad 18/18 ([evidencia](evidence/2026-11-21-hosted-w4.md)). **W5 cerrado** (horas): 019 en `main`, CI PG17 PASS, aplicada en alojado con paridad 19/19 ([evidencia](evidence/2026-11-21-hosted-w5.md)). **Work v1 completo con datos sintéticos.** **Gate PR cerrado** (Progressive Retrieval R0–R4 para todos los dominios): 020 en `main`, CI PG17 PASS, aplicada en alojado con paridad 20/20 ([evidencia](evidence/2026-11-21-hosted-pr.md)). **Gate PR2 cerrado** (R3 adaptativo): 021 en `main` y en alojado con paridad 21/21 ([evidencia](evidence/2026-11-21-hosted-pr2.md)). **W6 autorizado (2026-11-21):** **W6a cerrado:** la puerta controlada (023) está en `main` y en alojado con paridad 23/23, y el **piloto real W6 está abierto** ([evidencia](evidence/2026-11-21-hosted-w6a.md)). **Gate PR3 cerrado** (R1 por dominio, efectos, procedencia, consultado / no consultado): 022 en `main` y en alojado con paridad 22/22 ([evidencia](evidence/2026-11-21-hosted-pr3.md)). Motor transversal de descubrimiento: esperará un segundo dominio real. W6 (datos reales) no iniciado: requiere autorización expresa separada.

## Office v1 — cerrado (2026-11-26)

Gates O1, O3, O5–O9 y O2 en alojado. Facturación real desde Beta 4 (PDF + correo desde Gmail, archivo en Drive), precios del propietario con historia, pagos en Finance. Papeles personales validados con casos hipotéticos hasta el primer caso real. Criterios en [DECISIONS O2-01](DECISIONS.md).

## Work — funcional con datos reales, estabilidad pendiente

Tres ciclos reales completos, de ticket a pagado (W6). Criterios de estabilidad propuestos en W7-01, no adoptados todavía.

## Siguiente dominio — Therapy

Diseño propuesto: [THERAPY_V1](THERAPY_V1.md) (DECISIONS T0-01). Implementación por gates T1–T5; sin migración de datos de Beta 3 hasta que el dominio esté estable.

## Bloque 3 — datos reales

**Bloqueado hasta autorización expresa separada** del propietario y aprobación previa del bloque 2. Direcciones reales, fotos, mensajes de terceros y trabajos personales fuera del repo público.

[HANDOFF actual](HANDOFF.md) · [DECISIONS](DECISIONS.md) · [HISTORY](HISTORY.md)
