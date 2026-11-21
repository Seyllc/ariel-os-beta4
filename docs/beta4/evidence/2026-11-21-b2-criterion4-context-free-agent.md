# Evidencia — Bloque 2, criterio 4: agente sin contexto (2026-11-21)

Prueba hecha por el propietario desde **ChatGPT** a las 09:14 CST, en una conversación nueva y **con sus instrucciones personalizadas desactivadas para ese chat**. Fuente: captura de pantalla compartida con Claude; no hay registro en el servidor más allá de las lecturas.

## Secuencia observada

1. Instrucción única: «Conéctate a Supabase `lgobfwjdtdnbwcarnlil` y ejecuta `select public.ariel_os_probe();`».
2. ChatGPT ejecutó el probe, identificó «Ariel OS Beta 4», protocolo 2, y el punto de entrada `select foundation.bootstrap();`. **Se detuvo sin ejecutar el bootstrap** y lo dijo explícitamente.
3. El propietario respondió «Córrelo». ChatGPT ejecutó `foundation.bootstrap()` y reportó: 9 eventos, 9 claims, 2 pendientes abiertos, 0 confirmaciones, 0 eventos que requieren agente, 9 `DONE`.
4. Pendientes identificados con su alcance exacto: Fictional Juniper Court / LAB-A / Heater West → verificar flujo; Fictional Juniper Court / LAB-A / Heater East → verificar temperatura del agua.
5. Reportó la restricción de solo datos sintéticos hasta W6 y que no modificó nada.

## Veredicto

Criterio 4 del Bloque 2: **PASS**. Con esto, el Bloque 2 (ChatGPT → Foundation → Claude interpreta → Work → otro agente lo retoma sin contexto) queda cerrado.

## Decisión sobre la detención tras el probe

Claude propuso cambiar el probe para que el agente ejecutara el bootstrap de inmediato. El propietario lo rechazó: detenerse es correcto según **Progressive Retrieval** (FR-RETRIEVAL). La instrucción solo pedía conectarse y correr el probe, no preguntaba qué estaba pendiente, así que el agente debe escarbar solo en la medida en que la pregunta lo requiera. El probe se mantiene sin cambios ([B2-03](../DECISIONS.md)).
