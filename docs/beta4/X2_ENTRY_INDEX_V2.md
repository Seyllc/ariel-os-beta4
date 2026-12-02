# X2 — Índice de arranque v2: un enrutador con presupuesto (diseño)

**Estado:** APROBADO por el propietario (2026-12-01 20:12 CST: «Si»), implementado en `sql/052_entry_index_v2.sql`. El propietario aprobó escribir el diseño («🟢», 20:06 CST). La clasificación de reglas núcleo es suya y está pendiente. Sin SQL todavía. Los textos de las reglas no van en Git; aquí solo se nombran por su clave.

## Problema

R1 (`foundation.index()`) carga todo lo que crece: dominios, áreas y reglas globales. Sin presupuesto por sección, cada dominio o regla nueva lo empuja hacia el límite: dos veces el 2026-12-01 (H1/P1 y X1). En alojado mide 2,960 caracteres con 8 dominios y 12 reglas globales (≈1,100). Faltan al menos Projects y Knowledge, y las reglas van a evolucionar: unas nuevas reemplazan a otras y otras dejan de importar.

## Propuesta

1. **R1 es solo un enrutador.** Por dominio: nombre y `open_when` (máximo 80 caracteres). La lista de áreas sale de R1 y vive en `foundation.index(dominio)`, que es donde se usa. Costo fijo por dominio (~110 caracteres con claves JSON).
2. **Dos niveles de reglas globales.**
   - **Núcleo** (`CORE`): pocas, las que aplican a cualquier respuesta. Viajan en R1. Tope: 6 reglas y 650 caracteres.
   - **Normal** (`STANDARD`): se leen con `foundation.rules()` cuando la conversación es técnica, operativa o de construcción (Work, Office, Finance, Projects, Knowledge, desarrollo de Ariel OS). En una conversación solo de Therapy o Personal no se cargan. R1 dice cuántas hay y cuándo leerlas.
   - Las reglas de dominio siguen como hoy: cargan al abrir el dominio.
3. **Las reglas evolucionan con historia.** Ya tienen versiones (P4). Se agregan: nivel (`CORE`/`STANDARD`), `why` (para qué existe) y **retiro con motivo** (`retired`, `retired_reason`), además del reemplazo. Una regla retirada sale del arranque y su historia queda. Solo el propietario crea, cambia de nivel o retira una regla (evento `owner_confirmation`), como hoy. En el futuro, un observador podría **proponer** cambios; nunca decidirlos.
4. **Presupuesto por sección, probado.** Una prueba falla con el nombre de la sección que se pasó:
   - encabezado (sistema, `how`, `data_policy`, propietario, `more_rules`): ≤ 750 (en la implementación: nota del propietario fuera, `how` y `data_policy` más cortos);
   - reglas núcleo: ≤ 6 y ≤ 650;
   - cada `open_when`: ≤ 80; dominios: ≤ 14;
   - total R1: ≤ 3,000.
   Con 14 dominios: medido en la prueba X2 con 6 reglas núcleo, 2,895 caracteres. Pasar de 14 dominios obliga a revisar este diseño, no a recortar palabras.

## Propuesta de clasificación (para el propietario)

- **Núcleo (5):** `b_evidence`, `c_context`, `d_execute`, `j_language`, `k_voice` — aplican a cualquier respuesta.
- **Normal (7):** `a_mentor`, `e_scope`, `f_proposal`, `g_done`, `h_preserve`, `i_simple`, `l_safety` — aplican a lo técnico, operativo o de construcción.
- **Ajuste del propietario (2026-12-01 20:10 CST):** «mentor crítico» no es núcleo: es esencial en trabajo, proyectos, knowledge y lo técnico, pero en Therapy y Personal «hasta sobra». Therapy ya tiene su propia forma («Confróntame con evidencia…»).

## Cambios que implica

- Migración nueva: columnas de nivel, `why` y retiro en reglas; `foundation.rules()`; `foundation.index()` sin áreas por dominio y con reglas núcleo; tope de `open_when`.
- Pruebas que hoy leen áreas desde R1 (`tests/o1`, `tests/pr`, `tests/pr3`) pasan a leerlas de `foundation.index(dominio)`.
- Prueba nueva de presupuestos por sección.

## Orden

X2 va antes de la ronda T2, H2, P2: P2 y los dominios que vienen dependen de este presupuesto.
