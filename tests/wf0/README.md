# WF0 · preparación del ensayo G0

Fuente del operador [FROZEN v1](https://github.com/Seyllc/ariel-os-beta4/blob/0e1b29a1fd99172e8ac65bac4c335e4a2287d805/docs/beta4/WORK_FIDELITY_SCENARIOS.md) de #145, copiada sin cambios. Los enlaces relativos de la copia corresponden a ese commit. Ningún agente evaluado debe tener acceso a este árbol, al historial de diseño ni a la rúbrica.

## Alcance verificado

En PG17 aislado, base c38c718, 27 de diciembre de 2026. El control de contratos pasó en 076 y 077. La intercalación de la prueba G0 usa dos llaves F4 distintas en una misma transacción de prueba. Y lee el estado inicial, X corrige, Y intenta sobrescribir con la versión anterior, recibe 23505 y relee la versión de X. Esto cubre el mecanismo del escenario 10, no la conducta del modelo ni una carrera entre sesiones concurrentes.

En 077, transport.py genera SQL solo para una base desechable. Cada variante se revierte. Se enviaron a propósito incluso las entradas sin efecto. Los 21 escenarios dan 25 ejecuciones al separar 9a/b, 18a/b/c y 20a/b. Hubo 55 capturas con texto y hora conservados y 55 reintentos con el mismo ID. El turno del asistente de 15 solo aporta contexto. Las capturas de pantalla se representan mediante la descripción textual congelada. No se comprueban OCR, selección de dominio, materialización ni utilidad de A. La prueba presupone una instalación nueva de 077 con la ventana de A abierta.

## Protocolo para la medición pendiente

1. Preparar fuera de producción una instancia F4 independiente por plataforma con el fixture de §1.2 y los extras de cada caso. Reiniciar por variante. D0 es el lunes 7 de diciembre de 2026 en Chicago. Los turnos sin hora llevan null. No inventar horas.
2. Desde el árbol del operador ejecutar `python3 tests/wf0/blind_turns.py 18a 2` sustituyendo caso y turno, numerado desde 1. Entregar solo el mensaje actual y su contexto temporal. Mantener ocultas las instrucciones de evaluación. En 10 controlar la lectura previa de Y. En 15 el primer turno es del asistente. En 19 las dos visitas se siembran en el fixture.
3. Con sesiones nuevas de ChatGPT y Claude registrar por separado respuestas, recibos, proyecciones y relecturas. Aplicar §1.4 y §1.5 con emparejamiento uno a uno. Informar captura, conducta, cobertura G0 y final, precisión, mutaciones prohibidas e invariantes por plataforma. No puntuar sesiones expuestas ni contar los reintentos como casos.
4. La ejecución con modelos, los fixtures semánticos completos y la auditoría posterior de uso real siguen pendientes. Este control de transporte no los sustituye.
