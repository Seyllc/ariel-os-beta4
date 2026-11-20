# Alcance vigente — un propietario, dominios compartidos, aislamiento opcional

**[DECIDED — propietario, 2026-11-20]** Ariel OS es un sistema **personal de una sola persona**. En esta etapa **no se necesita ni se exige aislamiento físico o administrativo entre dominios**. Esta decisión actualiza las expectativas de arquitectura y los bloqueos de roadmap posteriores a B4-D03; no altera las evidencias históricas del piloto.

## Diseño objetivo actual

- **Un propietario y un entorno integrado.** Work, Office, Finance, Personal, Health, Therapy, Identity y los demás dominios **pueden coexistir en la misma instancia y base de datos**. No crear por defecto un proyecto Supabase, una base, un bucket, un conector o una credencial diferente por dominio. Tampoco exigir middleware de permisos independientes por dominio como condición para terminar el producto personal.
- **Dominio = responsabilidad semántica, no silo físico.** Work sigue siendo autoridad de trabajos, diagnósticos, horas y reparaciones; Office de invoices y documentos administrativos; Finance de movimientos/pagos; Therapy de interpretaciones terapéuticas; Health de hechos de salud; Personal de información personal. Los datos pueden consultarse y relacionarse entre dominios en el mismo entorno bajo el control del propietario, sin convertir por ello un hecho de un dominio en un hecho de otro.
- **Contexto compartido no equivale a reatribución ni divulgación.** No copiar automáticamente relatos de Therapy, Health o Personal a registros, facturas, comunicaciones o salidas operativas de Work solo por haber aparecido en una conversación mixta. Las operaciones que comparten resultados deben usar el mínimo contexto pertinente al fin solicitado y conservar procedencia. Esta es una regla de pertinencia y propiedad del dato, **no una obligación de almacenar datos en bases separadas**.
- **Seguridad proporcional:** mantener privada la instancia, proteger el acceso del propietario y las conexiones efectivamente autorizadas, impedir exposición pública accidental, preservar la procedencia, la integridad y la auditoría. No imponer identificación individual de agentes ni arquitectura multiusuario.
- **Ingesta multidominio futura:** una conversación puede mencionar Work + Office + Personal simultáneamente; el producto debe poder interpretar y persistir cada hecho en su autoridad dentro del mismo sistema, sin exigir que el propietario repita la conversación. El adaptador actual `intake.pilot_route_domain`, que rechaza cualquier cosa excepto Work sintético, **es una restricción de alcance del experimento**, no la política final de Ariel OS.

## Aislamiento futuro: permitido, no exigido ahora

Mantener fronteras lógicas de dominio y contratos explícitos de fuentes, escrituras y consultas para que **más adelante** sea posible incorporar RLS, roles, almacenamiento separado o permisos por dominio si el sistema se comparte con terceros o surge una necesidad real. Esto **no** implica reservar ahora proyectos separados, desarrollar multi-tenancy, introducir filtros de acceso por agente, duplicar identidades o bloquear funcionalidades hasta tener un aislamiento hipotético.

Si algún día el propietario decide activar aislamiento, será un cambio de alcance con autorización explícita, evaluación de migración, compatibilidad y pruebas. No afirmar que ya está implementado.

## Impacto en el plan y código existente

- **Deja de ser bloqueo para datos reales:** exigir “almacenes físicos separados y autorización independiente por dominio”. Actualizar toda documentación que lo trate como un requisito inmediato.
- **Siguen pendientes por razones distintas:** canal autorizado para ingesta real, privacidad de datos frente a terceros, almacenamiento/subida y verificación real de archivos, correcciones de Identity, continuidad/recovery y pruebas E2E. El piloto F0–F5 sigue sintético; no convertirlo a real cambiando un flag.
- No se modifica el SQL alojado ni se relajan RLS/ACL existentes a consecuencia de esta **decisión documental**. El bloqueador Work-only vigente en el piloto podrá sustituirse por enrutamiento multidominio más adelante, con pruebas.
- Se mantiene la decisión de que **Office posee facturación e invoices**, **Work posee ejecución**, y **Finance acredita pagos**. Separación de autoridad no equivale a separación de infraestructura.

**Precedencia:** esta decisión del propietario sustituye cualquier formulación previa que obligue a separar físicamente los dominios o a tratarlos como tenants. Las pruebas y decisiones históricas permanecen como registros de lo que se probó; no se reescriben retroactivamente.
