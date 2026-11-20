# HANDOFF — Ariel OS Beta 4

**Estado técnico: PASS.** [CI #44816794967](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44816794967) verificó los dos jobs sobre el código canónico `20416b5148bcec0c27209e6307ccf4d776c3517f`. [PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32) reúne la integración. **Nada se ha aplicado sobre Supabase Beta 4 alojado ni sobre Beta 3.**

**Objetivo único:** reconstruir desde cero `sql/001...` y aprobar [el escenario de tres ubicaciones ficticias](ACCEPTANCE_THREE_LOCATIONS.md): dos unidades del mismo edificio, una unidad de otra propiedad, dos calentadores con el mismo alias para demostrar ambigüedad, captura durable, interpretación por otro agente, historia, corrección/as_of y cierre de pendiente sin contaminación entre ubicaciones. **Ningún fixture contiene direcciones reales.**

**Ruta ejecutable:** `sql/001_foundation.sql` a `sql/011_claim_state_as_of.sql`, orden consecutivo sin huecos. La prueba está en `tests/acceptance/three_fictional_locations.sql`; [CI](https://github.com/Seyllc/ariel-os-beta4/actions/workflows/canonical-clean-build.yml) exige dos bases PostgreSQL 17 vacías: (1) cadena completa + aceptación; (2) regresiones F0–F5 por etapas + aceptación. Si cualquiera falla: **NO MERGE**.

**Historial fuera de ejecución:** 3A en `archive/3a/`, incluidos actores, permisos B+ y revocación; pruebas y experimentos descartados en `archive/experiments/`, `archive/tests/` y `archive/.github/workflows/`. La exclusión explícita de 3A está en [DECISIONS](DECISIONS.md); no recuperar componentes por accidente. Los avisos antiguos del HANDOFF y ROADMAP están en [HISTORY](HISTORY.md).

**Alcance:** sistema personal de un solo propietario; no exige identificación individual de agentes, multitenancy ni aislamiento físico entre dominios. Work conserva reparaciones; Office facturación e invoices; Finance pagos. Los otros dominios esperan: **no implementar nada adicional antes del PASS**.

**Seguridad y límites:** fixtures totalmente sintéticos, repositorio público sin datos reales, ninguna escritura nueva en Supabase alojado, Beta 3 intacto. El PASS local tampoco autoriza trasladar datos reales ni migrar el sistema anterior.

**Siguiente acción:** comprobar los [checks de la PR #32](https://github.com/Seyllc/ariel-os-beta4/pull/32/checks) sobre su HEAD y fusionar si los dos jobs permanecen PASS. Después, **detener nuevos desarrollos** hasta una nueva decisión del propietario. El despliegue alojado o datos reales requieren aprobación separada.
