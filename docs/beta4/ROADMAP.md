# ROADMAP — Ariel OS Beta 4

**Actualizado: 2026-11-20. Única prioridad vigente: [aceptación de las tres ubicaciones ficticias](ACCEPTANCE_THREE_LOCATIONS.md).**

## Puerta activa — reconstrucción canónica

| Paso | Criterio objetivo | Estado |
|---|---|---|
| Congelar aceptación antes de más cambios | Escenario sintético 2+1, alias ambiguo, continuidad y corrección | **Definido** |
| Retirar 3A y experimentos del ejecutable | `sql/` solo migraciones 001 consecutivas; 3A en `archive/` | **Realizado en PR #32** |
| Eliminar nombres `pilot_` del núcleo | Tablas, funciones y triggers canónicos sin prefijo; regresiones adaptadas | **Realizado en PR #32, pendiente CI** |
| Base PostgreSQL 17 vacía | Ejecutar `sql/001...` sin pasos ocultos, sin restaurar base previa | **En prueba** |
| Escenario de tres ubicaciones | Tres unidades ficticias, dos equipos ambiguos, Work y corrección correctos | **En prueba** |
| Suite completa vigente | Regresiones F0–F5 más prueba final, ambas ejecuciones verdes | **En prueba** |
| Merge | Solo con ambos jobs PASS en commit verificado | **Bloqueado hasta PASS** |

**Éxito = cadena reproducible desde cero + los dos jobs CI PASS.** Una migración instalada previamente en Supabase no cuenta como prueba de instalación limpia. Si falla, se corrige esa falla; no se abren nuevos módulos.

## Fuera de alcance por ahora

Ingesta automática Android/ChatGPT, carga real de fotos, permisos individualizados por agente, aislamiento por dominio, Office, Finance, Personal, Health, Therapy, scheduler de reintentos y despliegue de datos reales. No crear ni reintroducirlos para conseguir el PASS.

**3A (historia):** se archiva su modelo de actores, B+, grants y revocación; no se recupera en la nueva cadena. **Beta 3:** no se toca. **Beta 4 alojada:** conserva el piloto sintético existente; no se despliega la cadena nueva sin otra decisión.

Las fases, avisos y decisiones antiguas de prioridad superados se conservan literalmente en [HISTORY](HISTORY.md). Estado operativo compacto: [HANDOFF](HANDOFF.md).
