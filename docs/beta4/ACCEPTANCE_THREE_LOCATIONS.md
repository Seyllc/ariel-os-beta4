# Gate único de aceptación — reconstrucción limpia y tres ubicaciones

**Bloque decidido 2026-11-20; congelado ANTES de ajustar la cadena.** No ampliar funcionalidad hasta pasar.

## Datos: SOLO ficticios

- **Sitio A:** `Fictional Juniper Court`, mismo edificio con dos unidades `LAB-A` y `LAB-B`.
- **Sitio B:** `Fictional Mesa House`, otra propiedad con unidad `LAB-C`.
- En `LAB-A` hay **dos calentadores de agua distintos** (`Heater East` y `Heater West`) con el mismo alias `Water heater`. No elegir uno por inferencia. Las etiquetas del escenario NO son direcciones, unidades ni personas reales.
- En `LAB-B` se registra una reparación de pared con humedad; en `LAB-C` un diagnóstico y sustitución de estufa, con historia propia. No transferir hechos entre propiedades.

## Prueba obligatoria y única puerta de salida

1. **Base PostgreSQL 17 recién creada, vacía:** sin esquemas, tablas, identidades o datos preparados por ejecuciones anteriores. Única inicialización permitida: roles de compatibilidad Supabase y funciones de la cadena. Ejecución por orden de archivos `sql/[0-9][0-9][0-9]_*.sql`, empezando en **001, sin huecos**. **Ningún SQL de `sql/archive` ni de `experiments/` participa**.
2. **Regresión:** suite histórica aplicable a Foundation, Identity, Work, versiones, pendientes y correcciones, además del escenario canónico; reportar explícitamente qué tests corrieron y cuáles fueron archivados, sin declarar "suite completa" si se omiten pruebas vigentes.
3. **Tres ubicaciones verificadas:** tres unidades, dos bajo el mismo sitio, otra en un sitio distinto; las mismas etiquetas de alias entre dos equipos en una unidad tienen **dos IDs diferentes** y el resolvedor devuelve `AMBIGUOUS`. Desde la migración 012, una interpretación que nombra solo el alias deja el evento en `AWAITING_CONFIRMATION`, con una pregunta `SERVER` de dos candidatos en `foundation.confirmation_inbox()`. La revisión explícita la cierra como `ANSWERED`.
4. **Captura primero:** tres eventos originales y un cuarto evento de corrección; la captura sin identidad no se pierde, no duplica en reenvío, y la fuente se conserva inmutable.
5. **Cruce de agentes:** una fuente registrada por A se interpreta por B sin depender de conversación privada de A, y un tercer lector consulta resultados por UUID/rango de sitio. La identidad individual del agente no es una condición de entrada.
6. **Work:** tras elegir de forma explícita cuál equipo corresponde, solamente un claim queda vinculado al correcto; no hay reparaciones transferidas entre `LAB-A`, `LAB-B` o `LAB-C`.
7. **Corrección e historial:** la corrección de una afirmación crea nueva evidencia, no reescribe la original; vista actual y `as_of` anterior son correctas; contradicción no sustituye una corrección válida por última escritura.
8. **Pendientes y errores:** seguimiento derivado se registra una sola vez; cierre cruzado de propiedad/unidad/equipo es rechazado; un rechazo semántico no se reporta como aplicación exitosa.
9. **Seguridad básica:** ninguna tabla o función interna de la cadena se abre al rol público; registros de prueba no contienen direcciones reales, fotos reales, teléfonos o información personal.
10. **CI desde cero:** ejecutar `sql/001...` en una base desechable, correr toda la suite acordada, obtener **PASS** del runner y conservar el log como evidencia vinculada al commit exacto. Si falla alguna comprobación, **NO MERGE / NO GO**. Nada se despliega sobre Beta 3 o sobre la Beta 4 alojada por el solo hecho de haber pasado CI.

**Alcance limitado:** No construir Office, Finance, Therapy, Health, listeners, nuevos adapters, permisos por agente, multitenancy, nuevas colas o migraciones de datos antiguos hasta pasar esta puerta.

**3A queda como historia, no dependencia ejecutable.** Su modelo de actores/credenciales B+ y revocación no se porta; se documenta en DECISIONS.
