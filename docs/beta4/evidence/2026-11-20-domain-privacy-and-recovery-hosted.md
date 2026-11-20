# Beta 4 — Privacidad por dominio y recuperación durable (prueba alojada PASS)

**Fecha:** 2026-11-20 UTC. **Proyecto único:** Supabase Beta 4 `lgobfwjdtdnbwcarnlil`. Todo el contenido de las pruebas es ficticio y sintético. **Beta 3 sin modificaciones.**

## Dictamen por capacidad

| Capacidad | Estado comprobado | Límite |
|---|---|---|
| Work-only intake | **PASS** con segmento sintético explícito | No intercepta todas las conversaciones ni bloquea otras RPC de quien posee acceso administrativo |
| Exclusión de Office / Finance / Personal / Health / Therapy | **PASS** en el nuevo punto de entrada | Datos reales de estos dominios requieren sus propios almacenes/contratos de acceso, aún no conectados aquí |
| Mensajes mixtos entre dominios | **PASS:** `SPLIT_OR_CLASSIFICATION_REQUIRED`, texto no persistido | No extrae automáticamente secciones ni clasifica semánticamente contenido |
| Seguimiento de faltantes de Identity | **PASS** con fuente y revisión conservadas | No resuelve Identity real ni crea entidades por inferencia |
| Retries de fallos transitorios | **PASS** en CI, con inyección de un `40001` sintético | Recuperación real de error transitorio de F4 en hosted NO fue forzada |
| Rechazos semánticos permanentes | **PASS** alojado, `REVIEW_REQUIRED` y 0 intentos | Revisión requiere acción humana/autorizada, no reintento indiscriminado |
| Reconciliación de recuperación externa | **PASS** alojado, una sola entrada de bitácora | Fue el mecanismo Identity existente el que aplicó Work, no el runner manual |
| Scheduler automático | **NO IMPLEMENTADO** | `intake.pilot_recovery_discover` y `intake.pilot_recovery_run` se invocan explícitamente |

## Código, pruebas y migraciones

- [PR #30](https://github.com/Seyllc/ariel-os-beta4/pull/30) integra `experiments/intake/domain_privacy_gate.sql`, `experiments/intake/synthetic_failure_recovery.sql`, `experiments/intake/recovery_external_resolution_hotfix.sql`, los test de privacidad/recuperación y el workflow.
- [Última CI PostgreSQL 17, run 44759908535, PASS](https://github.com/Seyllc/ariel-os-beta4/actions/runs/44759908535): suite completa F0–F5 + intake + P0; `PRIVACY NEGATIVE/MIXED/WORK PASS`, `RECOVERY WAIT/FOUNDATION/TRANSIENT READY/F4/TERMINAL/EXTERNAL PASS`.
- Las migraciones instaladas y verificadas exclusivamente en Beta 4 son:
  - `20261120150031_beta4_synthetic_domain_privacy_work_only_gate`.
  - `20261120150045_beta4_synthetic_recovery_tickets_bounded_retries`.
  - `20261120150707_beta4_recovery_external_resolution_ledger_hotfix`.
- **Hubo un defecto encontrado al validar en Supabase alojado:** en la ruta `EXTERNALLY_RESOLVED`, `on conflict(ticket_id,attempt_number)` chocaba con el parámetro de salida PL/pgSQL `ticket_id`. El fallo no borró ni cambió el Work claim original. Se creó y aplicó una migración adicional con `on conflict on constraint pilot_recovery_attempt_unique`; la CI incorpora ahora el caso que detecta esa regresión, y el proyecto alojado pasó la comprobación posterior. El historial de migraciones se mantiene auditable; no se reescribe la migración anterior.

## Privacidad: validación alojada

Función privada `intake.pilot_route_domain(source_ref,segments,input_mode,manifest)`:
- Si un segmento indica `office`, `finance`, `personal`, `health` o `therapy`, devuelve `EXTERNAL_DOMAIN_REQUIRED` + `NOT_CAPTURED` **sin llamar Foundation ni guardar el texto**.
- Si el mensaje contiene Work + Health (o más de un segmento), devuelve `SPLIT_OR_CLASSIFICATION_REQUIRED` y no guarda nada. Si la clasificación Work no está expresamente marcada como `synthetic_work_only`, devuelve `REVIEW_REQUIRED` sin guardar.
- Solo un segmento con `domain=work`, `content_class=synthetic_work_only` y prefijo `SYNTHETIC: WORK:` entra en el contrato privado ya existente `intake.pilot_capture_with_manifest`. Se registra vínculo inmutable en `intake.pilot_work_domain_route`.
- **Prueba alojada negativa:** source refs `sim-gate-hosted-therapy-001`, `sim-gate-hosted-office-001`, `sim-gate-hosted-mixed-001` devolvieron `NOT_CAPTURED`; query de `foundation.event` confirmó **0 fuentes negadas persistidas**.
- **Prueba alojada positiva:** `sim-gate-hosted-work-001` → Foundation event `9ef6a854-79a2-4b2e-90c6-ac94b0ea7f1b`, recibo `WORK_CAPTURED / RECEIVED / TEXT_PERSISTED`, **1 route metadata row**, **0 Work claims prematuros**. Contenido 100% inventado.

**Limitación explícita:** esto es una *política de admisión en una entrada*, NO un firewall general entre proyectos o esquemas. El conector administrativo de Supabase con acceso amplio puede invocar otras funciones; tampoco se verifica por NLP que un texto mal clasificado sea realmente no sensible. Para datos reales, las rutas de Personal, Health, Therapy, Office y Finance requieren autorización y almacenamiento separados. Nunca inferir permiso de flujo de datos porque se comparta una conexión.

## Recuperación: validación alojada

Objetos privados:
- `intake.pilot_recovery_ticket`: estado mutable con restricciones `WAITING_DEPENDENCY`, `RETRYABLE`, `REVIEW_REQUIRED`, `RECOVERED`, `EXHAUSTED`; tope **3 intentos** por caso.
- `intake.pilot_recovery_attempt`: bitácora **inmutable** con cada ejecución y un registro especial de reconocimiento externo (`attempt_number=0`).
- `intake.pilot_recovery_discover(limit)`: descubre fuente Foundation sin Identity y fallos F4/F5, clasifica error transitorio vs permanente y detecta recuperación previa por otro mecanismo.
- `intake.pilot_recovery_run(limit,event_id)`: reintento **manual, limitado y filtrable por evento** con locks `FOR UPDATE SKIP LOCKED`, backoff exponencial y sin borrar errores ni eventos históricos.
- `intake.pilot_recovery_status(event_id)`: consulta del caso; `intake.pilot_effective_receipt(event_id)` distingue resultado original rechazado de éxito **realmente aplicado tras retry** (solo si existe la fila Work correspondiente).
- Errores permanentes `22023`, `23505` y Foundation `INCIDENT` **NO** se reintentan automáticamente.

**Escenario alojado:** site ficticio `Boreal Recovery Test Site`, unidad `BR-22` inicialmente inexistente:
1. Nuevo source `3f39f7b6-63eb-49af-bfab-d0fa1d64224c` e interpretación `54e6befa-de09-4d94-84ec-ca12b942e466`; F3 `WAITING_IDENTITY`, 0 Work claims.
2. `pilot_recovery_discover` abrió ticket `c4c2464e-e22a-4f8b-be8b-1c3fdbd71fe9` en `WAITING_DEPENDENCY`. `pilot_recovery_run(25,event_id)` no intentó procesarlo antes de tener el contexto, 0 intentos.
3. Se registró explícitamente la unidad sintética `BR-22`. **El trigger F3 existente** la enlazó y llegó a `DONE`, 1 Work claim. El runner manual no causó ese trabajo.
4. Una nueva llamada `pilot_recovery_discover` reconoció el resultado externo y registró exactamente **una** fila de bitácora `attempt_number=0`, `EXTERNALLY_RESOLVED`, con ticket `RECOVERED` y `attempts=0`. El defecto SQL detectado aquí se corrigió y se retestó; no hubo duplicado.
5. Los F4 sintéticos de cierre de otra propiedad/unidad/equipo, así como el F5 de corrección obsoleta, se clasificaron `REVIEW_REQUIRED`, `attempts=0`, sin reejecutar efectos ajenos.

**Regresión CI activa:** F4 con fallo `40001` inyectado en una base PG17 descartable pasa a `RETRYABLE`; el runner crea **exactamente un** pendiente Work, guarda una bitácora de una ejecución y conserva el error original inmutable; la consulta efectiva confirma `APPLIED_AFTER_RECOVERY`. En Supabase alojado **no** se fabricó un error de trabajo ni se desactivaron triggers para producir ese test.

## Seguridad, cifras, próximos límites

- Tras las pruebas: **14 migraciones**, **23 eventos Foundation y todos `synthetic=true`**, **1 entrada Work por nueva puerta de privacidad**, **10 tickets de recuperación**, de los cuales **1 RECOVERED, 5 REVIEW_REQUIRED y 4 WAITING_DEPENDENCY**, **1 registro de intento 0** (reconciliación externa), y ningún dato real.
- Permisos verificados: `anon` sin `USAGE` de esquema `intake`, `anon` sin EXECUTE sobre runner y `authenticated` sin EXECUTE sobre enrutamiento. Tablas nuevas con `ENABLE/FORCE RLS`; sin políticas abiertas.
- Security Advisor: **16 INFO `rls_enabled_no_policy`** de tablas cerradas intencionalmente, sin advertencias graves; Health Advisor: sin hallazgos. [Supabase RLS linter](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy).

**NO GO para datos reales / auto-ingesta:** aún falta un adaptador autenticado a fuentes reales, autorización de propietario por dominio con compartimentos aislados (actualmente las reglas son de admisión sintética), carga y validación de archivos, políticas de retención, tratamiento de confidencialidad y un programador seguro si se desea ejecución recurrente. **No se exige identificar individualmente a cada agente**; los permisos se deben basar en acceso legítimo a los datos y al dominio. Work, Office, Personal, Health y Therapy no deben compartir confidencialidad solo porque se hable de varios asuntos en un mensaje.
