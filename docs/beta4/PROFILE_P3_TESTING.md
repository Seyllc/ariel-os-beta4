# Verificación de autoridad de Profile (#124)

## Puntos de entrada

El cliente local `python tools/profile/owner_client.py <URL-del-proyecto> <solicitud.json>` pide la clave publicable, el correo y la contraseña de una cuenta ya habilitada. Inicia una sesión directa, invoca PostgREST y cierra esa sesión local al salir. El cliente admite HTTPS y loopback, rechaza redirecciones y mantiene el token en memoria. El handler MCP conserva su firma y su llave de plataforma. Los efectos del propietario se envían como `p_owner_request` a la sobrecarga `public.ariel_os_connector(jsonb)` con el rol `authenticated`. No se registra el cuerpo de la instrucción en la bitácora de F4.

Ejemplo ficticio de solicitud para la fuente sintética admitida por 065:

```json
{"op":"decide_source_policy","submission_ref":"fixture-1","domain":"profile","source_class":"NATURAL_OBSERVATION","sensitivity":"NORMAL","purpose":"DISCOVERY","operation":"ACCESS","allowed":true,"expected_version":0}
```

Cada operación tiene su propia versión. Para aprender hacen falta ACCESS y LEARN actuales, la admisión privada de 065 y ausencia de exclusión aplicable. Una sensibilidad declarada puede restringir aún más la escritura. El control directo usa `submit_owner_control` con claim, aporte opcional, finalidad, acción, motivo y referencia idempotente. RESTORE_USE identifica la exclusión exacta. REQUEST_ERASURE registra e inhibe uso en su ámbito. P3 conserva el historial. La recuperación y el borrado físico tienen gates separados.

## Frontera y restauración

La instalación comienza sin vínculo. El principal histórico y las decisiones viven en Profile. El único vínculo operativo vive en `profile_runtime.binding`; requiere dueño vigente inequívoco, sujeto de Auth y reconciliación explícita. PostgREST valida la firma y el rol. La RPC comprueba expiración, sujeto, fila de sesión y usuario vigentes, además del vínculo, nuevamente antes de devolver el recibo. Los bloqueos se conservan hasta el fin de la transacción. Un cierre de sesión confirmado elimina la sesión en Auth aunque el JWT pueda seguir dentro de su plazo. [Sesiones de Supabase](https://supabase.com/docs/guides/auth/sessions) y [cierre de sesión](https://supabase.com/docs/guides/auth/signout).

B1 conserva principal histórico, políticas y controles. Excluye Auth y el vínculo operativo. La carga cierra el vínculo antes de validar filas y deja el registro vacío. Restaurar desde el checkout correspondiente a la instantánea. Reconciliar exclusiones, revocaciones y decisiones posteriores antes de considerar otra vinculación. La copia por sí sola carece de prueba de reconciliación.

El superusuario, el propietario de los objetos y quien pueda administrar roles, Auth o el esquema pueden eludir las comprobaciones de aplicación. Mantener esos accesos fuera de los clientes y agentes ordinarios, bajo custodia administrativa separada. La forma de verificar al titular, aprovisionar, rotar y activar el vínculo, y la delimitación efectiva de los administradores alojados quedan reservadas al propietario. La migración no registra a Ariel ni concede facultades administrativas a una plataforma.

## Evidencia local

- PostgreSQL 17.6. Cadena desde vacío 001–067 y regresión escalonada, incluida la prueba de 065 antes y después de las migraciones P3. Pasaron P5 (112 tablas de dominio con RLS), la matriz completa de cuatro permisos, aislamiento por dueño, carril, finalidad y sensibilidad, exclusiones transitivas y restauración exacta.
- B1 restauró 111 tablas y 4.238 filas sintéticas con conteos y MD5 coincidentes. Se recuperaron dos decisiones y cinco controles históricos. El vínculo quedó vacío y LEARN devolvió falso. El mismo cargador rechazó la instantánea sintética 065 de 108 tablas por diferencia de conjuntos.
- Supabase Auth v2.199.0, PostgREST 16.7 y PG17.6 en loopback. La compilación Windows de GoTrue sustituyó únicamente la opción Unix de reutilización del puerto por el listener TCP estándar. El alta, login, emisión, logout y persistencia de sesiones fueron los de GoTrue. Se probaron la política y el control por HTTP, replay, conflicto de versión concurrente, firma y expiración inválidas. Tras logout se rechazaron el efecto y los recibos con JWT aún vigente. Tras un nuevo login volvió a funcionar el recibo. Al eliminar el vínculo, se rechazaron efecto y recibos aunque la fila de esa otra sesión seguía vigente. La solicitud denegada dejó cero decisiones.
- Reproducción de la frontera HTTP: preparar PG17 desechable con base local `p3a_124`, cadena 001–067 y `psql -v ON_ERROR_STOP=1 -v prf_keep_fixture=1 -f tests/profile/contributions.sql`. Servir GoTrue en 127.0.0.1:58571, con alta/autoconfirmación de prueba, y PostgREST en 127.0.0.1:58572 publicando solo public. Ambos deben usar la misma base, clave efímera de firma y audiencia authenticated. Configurar PGHOST=127.0.0.1, PGDATABASE=p3a_124 y las variables de conexión del laboratorio para psql. Ejecutar `python tests/profile/auth_http.py`. El test crea un usuario ficticio y elimina el vínculo de laboratorio. El caso HTTP necesita esos servicios; los gates SQL del workflow solo requieren PG.
- La prueba directa cubrió el transporte, la sesión y la RPC. No se verificaron una instalación alojada, su gateway, el alta de un usuario real ni el perímetro administrativo real.
