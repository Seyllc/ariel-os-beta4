# HANDOFF — Ariel OS Beta 4

**Estado: PASS — CI y Supabase alojado alineados.** Proyecto alojado **Ariel OS Beta 4** `lgobfwjdtdnbwcarnlil` (PostgreSQL 17.12). **Beta 3 intacto**. Corte canónico [PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32), código fuente `94bb0fdc3b5ba0d1038d2755708772b24ce3ca38`.

**Única fuente ejecutable:** `sql/001_foundation.sql` a `sql/011_claim_state_as_of.sql`, consecutivas, sin `pilot_*`, `intake` experimental ni bucket temporal. **Las 11 migraciones alojadas guardan textos exactamente iguales, byte por byte**, a los once archivos de GitHub; `supabase_migrations` contiene exclusivamente `canonical_001...canonical_011`. No hay historial de las 14 migraciones antiguas.

**Criterio único cumplido:** [aceptación de tres ubicaciones ficticias](ACCEPTANCE_THREE_LOCATIONS.md): 2 unidades en `Fictional Juniper Court` + 1 en `Fictional Mesa House`, dos calentadores con alias compartido `Water heater` → 2 candidatos (`AMBIGUOUS`), captura e idempotencia, lectura entre agentes sin identificarlos, Work e historial correctos por ubicación, corrección y consulta `as_of`, contradicción `DISPUTED`, cierre ajeno rechazado y cierre legítimo único.

**Doble prueba:** [CI PG17 #44817069840 — ambos jobs PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44817069840). **Supabase Beta 4 alojado — mismo test SQL PASS**, con lectura independiente: 8/8 eventos sintéticos, 8 claims, 2 pendientes, 1 cierre válido, 2 reviews, 1 rechazo `22023` y 11 migraciones. [Evidencia alojada](evidence/2026-11-20-hosted-canonical-rebuild.md).

**Reset auditado:** esquema anterior archivado [aquí](../../archive/hosted-beta4-pre-canonical-reset-2026-11-20/README.md) mediante [PR #33](https://github.com/Seyllc/ariel-os-beta4/pull/33). Era un laboratorio de 23 eventos sintéticos sin usuarios ni archivos. Se retiraron cuatro esquemas antiguos, un bucket privado vacío y 14 entradas de migración. Exportación estructural de referencia, no `pg_dump` ni respaldo de las filas. Ver [HISTORY](HISTORY.md) para los incidentes y decisiones anteriores.

**Alcance actual:** un solo propietario; no imponer identidad individual de agentes, multiusuario ni aislamiento por dominio. Work = operaciones; Office = invoices; Finance = pagos. La seguridad de los datos reales no está habilitada por este PASS. Sin fotos/direcciones reales y sin conexión automática ChatGPT/Claude todavía.

**Siguiente bloque, NO INICIADO:** demostrar **una conversación normal desde ChatGPT Android → entrada autorizada en Supabase → interpretación y aplicación desde otro agente**, todavía con datos ficticios, mediante su propio gate. **Direcciones y datos reales requieren autorización adicional expresa**. No agregar funciones fuera de ese próximo gate.
