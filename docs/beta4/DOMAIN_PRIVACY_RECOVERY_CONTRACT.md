# Contrato Beta 4 — Privacidad por dominio y recuperación de fallos

> **[DECIDED — 2026-11-20] Alcance actualizado:** Ariel OS tendrá **un único propietario**. La **separación física de datos, credenciales, instancias y permisos por dominio NO es requisito actual**. Los dominios pueden coexistir y colaborar en un solo sistema; cualquier aislamiento posterior es opcional y se incorporará si existe una necesidad concreta. [Decisión canónica](SINGLE_OWNER_DOMAIN_SCOPE.md).

**Estado de implementación:** el piloto sintético actual incluye una puerta que admite solo Work; **esa limitación experimental NO es el diseño final de privacidad** ni impide que el producto futuro procese mensajes multidominio. No se ha habilitado uso real.

## Autoridad lógica sin silos obligatorios

- Work, Office, Finance, Personal, Health y Therapy distinguen **qué hechos poseen y qué operaciones pueden modificar**. No significan seis bases, seis cuentas, ni seis conexiones.
- Un mensaje que contenga una reparación y una referencia a una factura podrá producir dos registros lógicos en **Work** y **Office** dentro de la misma instancia, sin duplicar la conversación ni exigir autorizaciones por dominio adicionales para el mismo propietario.
- La información personal, clínica o terapéutica puede existir en el mismo almacenamiento compartido, **pero no debe convertirse automáticamente en un hecho de trabajo, incluirse en un invoice ni divulgarse en una comunicación de Work** sin pertinencia y decisión del propietario. Mantener fuente y propósito es una garantía semántica, no un silo.
- Proteger la cuenta y sus credenciales frente a terceros, evitar exposición pública o accidental y conservar evidencias y cambios. **No exigir identificación individual de agentes.**
- Conservar contratos y etiquetas de dominio para permitir **aislamiento optativo futuro**, no como requisito previo ni como infraestructura que haya que implementar ahora.

## Comportamiento vigente del adaptador sintético Work (no del producto final)

| Entrada declarada | Resultado del adaptador experimental | Lectura correcta |
|---|---|---|
| Solo Work sintético explícito | Captura en Foundation | Es el único contrato de ingreso Work probado ahora |
| Office, Finance, Personal, Health o Therapy | `EXTERNAL_DOMAIN_REQUIRED / NOT_CAPTURED` | Esta ruta **no** implementa aún esos dominios; no exige almacén físico independiente |
| Mixto o ambiguo | `SPLIT_OR_CLASSIFICATION_REQUIRED / NOT_CAPTURED` | El adaptador no sabe segmentar; el producto final **sí deberá** procesar múltiples dominios bajo una sola conversación cuando esté autorizado |

`intake.pilot_route_domain` permanece **sin cambios de SQL por esta revisión documental**, cerrado a datos no sintéticos. Su bloqueo es una condición para preservar la validez del piloto, no una obligación permanente de mantener compartimentos incomunicados.

## Regla de recuperación

- La fuente cruda F0 y la primera observación de fallo se preservan; ninguna recuperación las reescribe.
- Cada caso tiene un identificador y estado persistente `WAITING_DEPENDENCY`, `RETRYABLE`, `REVIEW_REQUIRED`, `RECOVERED` o `EXHAUSTED`.
- SQLSTATE `22023` y `23505` constituyen rechazos de datos/versión: `REVIEW_REQUIRED`, **no retry ciego**. `INCIDENT` de Foundation requiere revisión antes de resetear el estado.
- Fallos explícitamente transitorios (`40001`, `40P01`, `55P03`, `57014`, algunos `08xxx` y `53300`) son elegibles a un máximo de **3 reintentos**, con demora incremental y selección `FOR UPDATE SKIP LOCKED`. El runner acepta `event_id` para limitar el alcance.
- El runner es una función que se **invoca explícitamente**; NO hay cron, monitor permanente, webhook ni promesa de ejecución autónoma.
- Cada intento produce una entrada inmutable de bitácora. Si un trigger anterior resolvió el caso, se registra `EXTERNALLY_RESOLVED` con intento 0 y sin repetir la acción.
- `intake.pilot_effective_receipt` conserva los recibos históricos de error y solo informa `APPLIED_AFTER_RECOVERY` cuando existe una relación Work efectivamente aplicada.
- La recuperación no elige arbitrariamente la identidad correcta, ni transforma contradicciones en correcciones, ni inventa cobros, invoices o intervenciones reales.

**Lecturas operativas:** `intake.pilot_recovery_status(event_id)` y `intake.pilot_effective_receipt(event_id)`. **Acciones internas:** `intake.pilot_recovery_discover(limit)` y `intake.pilot_recovery_run(limit,event_id)`.

[Pruebas y evidencia alojada](evidence/2026-11-20-domain-privacy-and-recovery-hosted.md).

**Condiciones vigentes para admitir datos reales:** conectar una entrada de datos autorizada para el propietario, proteger la cuenta y el almacenamiento frente a accesos externos, asegurar archivos reales (subida y verificación), probar Identity/Work y el recorrido multidominio con procedencia y resultados verificables, y disponer de recuperación observable. **No exigir separar físicamente o autorizar por separado cada dominio** como gate. La autorización de prueba con datos reales sigue pendiente por las demás brechas existentes; no convertir el piloto cambiando un indicador `synthetic`.
