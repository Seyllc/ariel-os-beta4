# Contrato Beta 4 — Privacidad por dominio y recuperación de fallos

**Estado:** piloto sintético implementado, no se habilitan datos reales.

## Regla de autoridad y privacidad

| Origen clasificado | Entrada Work del piloto | Destino correcto | ¿Se escribe contenido en Foundation de Beta 4? |
|---|---|---|---|
| Work (solo fixture sintético) | Admitido con clasificación explícita | Work | Sí, únicamente cuando el origen está etiquetado `synthetic_work_only` y el texto comienza `SYNTHETIC: WORK:` |
| Office | Denegado | Office (almacén autorizado pendiente) | No |
| Finance | Denegado | Finance (almacén autorizado pendiente) | No |
| Personal | Denegado | Personal (almacén privado correspondiente) | No |
| Health | Denegado | Health (almacén privado correspondiente) | No |
| Therapy | Denegado | Therapy (almacén privado correspondiente) | No |
| Mixto o ambiguo | Denegado; exige segmentación | Cada dominio bajo una autorización propia | No |

La función privada `intake.pilot_route_domain` implementa **solo la frontera de entrada sintética de Work**: recibe un segmento explícito, nunca etiqueta automáticamente contenido sensible ni copia contenido negado a Foundation. `EXTERNAL_DOMAIN_REQUIRED` no equivale a que otro almacén haya recibido exitosamente la información. `SPLIT_OR_CLASSIFICATION_REQUIRED` exige división controlada; jamás copiar la conversación completa a Work para extraer después.

**Prohibición:** material de Therapy, Health o Personal no puede entrar en Work por proximidad en la conversación, incluso si contiene referencias a reparaciones. Para autorizar un dato entre dominios se necesita una proyección deliberada de mínimo contenido, con fuente, destinatario, finalidad, permiso y verificación de que no filtra información sensible; tal mecanismo **no está desarrollado** en Beta 4.

No es seguridad productiva por dominio: una conexión administradora con permisos amplios todavía puede llamar a rutas heredadas de Foundation. Un usuario con acceso al administrador puede eludir esta política; se necesitan conexiones de mínimos privilegios, esquemas/almacenes separados por dominio, RLS/ACL efectivas y pruebas de denegación para todas las rutas expuestas. **El identificador individual del agente de IA no es condición de acceso**: la autorización recae en el propietario y la conexión autorizada.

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

**Condiciones para admitir datos reales:** diseñar puerta autenticada de propietario, conectar almacenes de cada dominio, separar registros físicos y permisos, documentar proyecciones mínimas entre dominios, subir y comprobar archivos, recuperar fallos con monitor/reintentos observables y realizar auditoría de divulgación cross-domain. Hasta cumplirlo, sigue vigente el **NO GO para datos reales**.
