# Ariel OS · Work G0 · Laboratorio híbrido

## Primera prueba en Windows 11

1. Descomprime todo el ZIP. Abre Docker Desktop en modo Linux. Necesitas Docker Compose v2 con soporte para --wait y acceso a internet para descargar las imágenes la primera vez.
2. Haz doble clic en Iniciar.cmd. Espera a que se abra http://127.0.0.1:8765/ en la computadora. Usa Detener.cmd antes de reiniciar o cambiar de versión. Si el puerto ya está ocupado, libera el 8765 y el 8766 antes de arrancar.
3. Usa una cuenta o espacio aislado en cada plataforma. Quita las instrucciones que apuntan a Beta 4 real y desactiva las conexiones de producción, GitHub, historial y memoria para esas sesiones. Si no puedes aislarlas, detente. No uses esta conversación ni adjuntes el paquete al agente. Nunca introduzcas credenciales ni mensajes reales.
4. Ensaya primero con el caso 13 en modo manual. Pulsa Preparar caso. Copia el turno en un chat nuevo. Si recibes una solicitud JSON, pégala en el panel, ejecútala y devuelve el resultado al agente. Repite hasta obtener su respuesta final. Pégala y pulsa Guardar y avanzar. Esta práctica solo prueba la mecánica. Para empezar a medir usa una sesión limpia y la misma modalidad en ambas plataformas.
5. Para la prueba híbrida con llamadas automáticas configura MCP como se indica abajo. Elige plataforma, caso y MCP. Copia cada turno en el chat. Deja que el modelo decida si usa herramientas. Espera a que termine, copia su respuesta al panel y avanza. No sugieras acciones ni corrijas al agente. Si pide aclaraciones, conserva la respuesta y usa únicamente el siguiente turno previsto. Nunca mezcles respuestas de dos casos.
6. Abre una conversación nueva para cada variante. En el caso 10 usa dos chats nuevos de una misma plataforma, primero X y luego Y. Y recibe la lectura anterior de la base. Prueba las 25 variantes en cada plataforma. Las fechas están fijadas en Chicago. Las capturas se representan por su descripción textual. El turno previo del caso 15 se incluye como contexto.
7. Exporta el informe JSON antes de cerrar. Los casos terminados permanecen en el almacenamiento local del mismo navegador y perfil. No se transmiten al repositorio. Para separar campañas, exporta y borra los datos del sitio de 127.0.0.1:8765. Al detener el laboratorio se pierde la base ficticia y cualquier turno no terminado.

## Conexión MCP opcional

El panel es privado. Solo el servicio de herramientas del puerto 8766 puede usarse como destino de un túnel. La instalación inicial no lo publica. El túnel temporal usa Cloudflare y expone una interfaz de datos ficticios con rutas secretas. Quien obtenga una ruta podrá operar en su sesión activa. No compartas esa URL con nadie salvo el cliente al que pertenece. No expongas el puerto 8765 ni la base. Si el proveedor exige OAuth o no permite servidores personalizados de escritura, usa el modo manual para ambas plataformas y registra esa limitación.

1. Con el panel en ejecución, abre Conectar-MCP.cmd. Si aceptas el acceso temporal, pulsa S. Espera la dirección HTTPS que termina en trycloudflare.com. Mantén esa ventana abierta.
2. Despliega Conectar por MCP en el panel y pega solo el dominio HTTPS. Aparecerán dos direcciones completas. En la configuración de conectores de cada cliente añade la suya como servidor MCP remoto con nombre WF Lab. Usa HTTP de flujo con respuestas JSON y sin OAuth si la plataforma lo permite. No pegues direcciones privadas en mensajes. La ruta funciona como credencial.
3. Selecciona únicamente WF Lab en el chat de prueba. Comprueba que las solicitudes de herramientas aparecen en Actualizar actividad. Si una llamada falla, no cuentes la sesión como una omisión de aprendizaje. Anota el problema y repite en un chat nuevo. El servidor solo acepta llamadas de la plataforma seleccionada. No uses dos ventanas del panel simultáneamente ni dejes chats anteriores con tareas pendientes.
4. Al terminar corta el túnel con Ctrl+C, retira los conectores temporales y ejecuta Detener.cmd. Los enlaces cambian al reiniciar.

## Evaluación

El informe contiene turnos, respuestas, llamadas, recibos y diferencias de Work. La comparación literal se limita a mensajes con captura obligatoria. Las alertas son controles mecánicos para la revisión. Una fila técnica puede ser parte de una operación. Para calificar precisión, cobertura G0 y final, conducta e invariantes hace falta revisar los emparejamientos uno a uno contra la matriz congelada de #145. Una ausencia de señal no es evidencia de éxito. No mezclar resultados de modo manual y MCP. No subir los informes a Git.

## Reproducibilidad

Origen #157 ea7eb620, SQL 001–077. Se usa una transacción por variante y claves separadas para sembrado, X e Y. Antes de cada ejecución se deshace el caso anterior. La variante 19 usa 16 a 18 horas para la segunda visita porque el horario no se especifica y el solapamiento impide su admisión. La variante 10 conserva el aislamiento por actor y comprueba la lectura previa. No hay acceso al backend alojado. Las pruebas de desarrollo validaron PostgreSQL 17 local, el panel en Chromium y el protocolo por HTTP local. Pendientes la ejecución en Docker Desktop para Windows, el túnel real y la validación con ambas cuentas.
