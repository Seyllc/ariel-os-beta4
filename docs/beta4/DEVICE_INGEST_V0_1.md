# Ingesta de dispositivos 0.1 · propuesta para revisión

Beta 4 mantiene este contrato. Android mantiene captura, permisos, Room y transporte. El propietario aprueba el contrato antes de implementar. No hay endpoints desplegados por esta propuesta. Revisar CORE, DECISIONS, FUNCTIONAL_REQUIREMENTS y HANDOFF antes de integrar. El piloto acepta únicamente telemetría sintética en un entorno aislado aún por confirmar.

## Alcance y autoridad

Proponemos un canal dedicado mediante Edge Functions para validar lotes y cuotas antes de escribir. Frente a Auth + RPC añade despliegues y latencia por medir. El esquema privado propuesto device_telemetry queda fuera de la API directa. Sin permisos de tabla para clientes. Resolver el vínculo con Identity antes de crear registros de dispositivos. El propietario existente es la única autoridad de alta y baja. No duplicar propietarios. Sin credenciales de agentes, acceso a sus contratos, lecturas globales ni escrituras en Foundation, Observador o EDL1.

## Alta y envío

- POST /v1/devices/enroll consume atómicamente un código de un uso, emitido por el propietario, con caducidad y límite de intentos. Vincula una clave pública P-256 con prueba de posesión a un device_id asignado por servidor. La clave privada permanece en Android Keystore. Reinstalación o pérdida de clave requiere nueva alta. Revocar la anterior. Nunca reasignar automáticamente una cola a otra identidad o entorno.
- POST /v1/devices/events recibe JSON UTF-8 sobre HTTPS. Cada intento lleva identificador de dispositivo, hora de envío, nonce nuevo y firma ECDSA SHA-256 que cubre método, ruta, identidad, hora, nonce y cuerpo exacto. Validar vigencia de alta en cada envío y rechazar reutilización del nonce. Antes de implementar, acordar codificación, ventana, recuperación de desfase y vectores de prueba entre Android y servidor. La hora de captura no caduca la firma.
- El servidor determina propietario, dispositivo y origen real o sintético. Rechaza estos campos en el cuerpo. Primera versión de prueba solo battery.sample, versión 1, porcentaje entero 0 a 100. Rechazar campos extra. Máximo 50 eventos, 16 KiB por payload y 1 MiB por solicitud. Sin fotos, ubicación ni sensores continuos en esta prueba.

### Solicitud sintética

```json
{"events":[{"event_id":"6722a534-03e2-42ef-96da-a34a36205bfd","event_type":"battery.sample","schema_version":1,"captured_at":"2026-12-24T15:00:00Z","payload":{"percent":74}}]}
```

### Respuesta tras confirmar persistencia

```json
{"results":[{"event_id":"6722a534-03e2-42ef-96da-a34a36205bfd","status":"accepted","received_at":"2026-12-24T23:00:00Z"}]}
```

- UUID estable creado en Room antes de enviar. Unicidad por dispositivo y evento en cada entorno. Mismo contenido JSON y metadatos inmutables devuelve duplicate con la recepción original. Mismo ID y distinto contenido devuelve conflict y conserva el original. Comparar dentro de la transacción. Rechazar lotes con IDs repetidos antes de escribir. Mantener comprobantes de deduplicación durante todo el horizonte de reintentos, incluso al purgar los datos. Definir ese horizonte antes de habilitar purgas.
- HTTP 200 incluye un resultado por ID. accepted y duplicate confirman sincronización. rejected con error_code de validación y conflict quedan para revisión. Solo confirmar los IDs inequívocamente resueltos. Guardar synced_at local al recibir acuse. La diferencia entre captura y recepción incluye tiempo offline y no mide por sí sola el error del reloj.
- 400 lote inválido, 413 dividir lote, 401/403 pausar y revisar credencial, 429 respetar Retry-After. Ante timeout o 5xx reintentar con espera exponencial y variación aleatoria. Recuperar envíos interrumpidos al reiniciar. Conservar originales pendientes y no reenviar filas heredadas como reales sin verificar su procedencia.

## Límites y criterios de salida

Probar 30 días de retención remota y 7 días locales tras acuse. No borrar pendientes ante falta de espacio. Pausar capturas y avisar. Pausar automatización bajo 15 % de batería. Medir consumo, volumen y costo antes de fijar cuotas por dispositivo. Fotos en fase posterior con bucket privado, autorización, caducidad efectiva y verificación del archivo recibido.

Exigir pruebas de alta concurrente, baja, repetición de solicitud, suplantación, aislamiento, lote mixto, pérdida del acuse, conflicto, ocho horas offline, purga y migración Room sin pérdida. Reversión mediante suspensión del envío conservando la cola. No desplegar hasta resolver Identity, entorno, firma, cuotas y pruebas. Cambios incompatibles requieren nueva versión y revisión en ambos repositorios.
