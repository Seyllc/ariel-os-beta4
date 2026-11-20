# Office — dominio administrativo de Ariel OS Beta 4

> **Alcance unipropietario decidido el 2026-11-20:** Office, Work y Finance pueden vivir **en la misma base de datos y con un contexto compartido**; sus fronteras indican **qué dominio conserva la verdad de cada operación**, no requisitos de almacenamiento aislado ni autorización independiente por dominio. Mantener eventual aislamiento como evolución **opcional**, no deuda técnica obligatoria. [Decisión de alcance](SINGLE_OWNER_DOMAIN_SCOPE.md).

**Decisión del propietario: 2026-11-20.** El nombre canónico del dominio que se conocía como **Admin / Administración** pasa a ser **Office**.

> Esta es una decisión de nomenclatura y responsabilidad. No afirma que Office esté implementado en Beta 4 ni ordena migrar datos reales de Beta 3.

## Responsabilidades y fronteras

| Dominio | Autoridad canónica | Límite |
|---|---|---|
| **Work** | Trabajos, reparaciones, diagnósticos, tareas, propiedad/unidad/equipo, horas y materiales usados **como hechos operativos del trabajo** | No es autoridad de invoices, emisión de facturas ni seguimiento administrativo de cobros |
| **Office** | Presupuestos/cotizaciones, propuestas, órdenes y documentos administrativos, **facturación, invoices**, partidas y versiones de factura, estados de preparación/aprobación/emisión/envío, seguimiento administrativo de facturas y solicitudes de cobro | No inventa trabajos ejecutados ni acredita por sí mismo que hubo un pago |
| **Finance** | Pagos recibidos/efectuados, movimientos, conciliación y hechos financieros verificables | Una factura emitida no es una transacción pagada; su pago requiere evidencia financiera |
| **Communication** | Procedencia de comunicaciones, mensajes y constancias de entrega cuando se autorice | Un mensaje no equivale a factura emitida ni a pago confirmado |
| **Identity** | Identidades y equivalencias de clientes, propiedades, unidades, equipos y otras entidades | Office referencia identidades, no las duplica como estructura |

**Flujo previsto:** Work aporta evidencias de labor, tiempo y materiales; Office compone un invoice con referencias a esas evidencias y registra su ciclo documental; Finance confirma y concilia cobros reales; Office puede mostrar el estado derivado de una factura y gestionar seguimiento, pero no crear un pago por inferencia.

**Consulta entre dominios:** «¿Qué queda por facturar en la unidad?» combina Work (trabajos) con Office (documentos). «¿Qué invoices siguen sin pagar?» combina Office (facturas emitidas) con Finance (pagos acreditados), sin duplicar autoridad. La captura e interpretación de una conversación puede aportar unidades de información a más de un dominio, conservando la fuente y los permisos.

## Compatibilidad y alcance

- **Nombre nuevo en diseño y futuras interfaces: `Office`.** Si hay referencias antiguas a `Admin` o `Administración`, son un **alias histórico**, no un segundo dominio canónico.
- En el proyecto **Supabase Beta 4** comprobado, existen `foundation`, `identity` y `work`; **todavía no existe un esquema `office` ni `admin` que renombrar**. No se cambian funciones ni tablas por esta decisión.
- La evolución de un esquema antiguo `admin` de otro entorno, si se necesita, **requiere inventario y migración con compatibilidad explícita**. No renombrar esquemas de Beta 3 ni inventar una migración ahora.
- La implementación operativa de Office queda pendiente de contrato y pruebas, de igual forma que otras capacidades de dominio. Este documento define propiedad conceptual y nomenclatura; no marca módulos como entregados.
- La decisión sobre identificación individual de agentes se mantiene: **no se requiere para operar**. El acceso a datos privados sigue dependiendo de conexiones autorizadas.
