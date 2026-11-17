# Tramo 3A — Preflight bloqueado por entorno local

**Fecha:** 2026-11-17, America/Chicago. **Resultado:** `BLOCKED` antes de M1.
**Base verificada:** `c71f344fead360780b6a387a80d211aa5a15d257`.
**Rama:** `impl/tramo-3a-foundation-identity`.
**Alcance de este checkpoint:** autorización, inspección Git/entorno y continuidad documental. No implementación ni pruebas SQL.

## 1. Autoridad y condición de parada

El propietario autorizó expresamente **solo 3A**, PostgreSQL **17 local en un contenedor aislado y desechable**, datos exclusivamente sintéticos, commits/push a rama y PR sin merge. Su instrucción 5 exige detenerse si no se puede garantizar ese entorno. No se consultó Supabase Beta 3 ni SSPM-OS; las instrucciones históricas no conceden acceso en esta sesión.

Se leyeron CORE, AGENTS, DECISIONS, FUNCTIONAL_REQUIREMENTS, ARCHITECTURE, IDENTITY_2C, CODEX_3A_START, ROADMAP, SOURCES y HANDOFF desde la base verificada. CORE local era idéntico a `origin/main`. Las fuentes históricas conservadas en Git no fueron reconsultadas en sus sistemas de origen.

`CODEX_3A_START` §4 exige una **PR parcial sin declarar terminado** cuando una verificación crítica está bloqueada. Este checkpoint documenta la interrupción; no acredita Foundation, Identity ni el contrato ejecutable para 3AB.

## 2. Repositorio y trabajo previo

Comandos ejecutados en la copia existente del repositorio:

```powershell
git status --short --branch
git remote -v
git branch -vv
git worktree list
git fetch --prune origin '+refs/heads/*:refs/remotes/origin/*'
git rev-parse origin/main
git status --porcelain=v1
git log --branches --not --remotes --oneline
git ls-remote origin refs/heads/main refs/heads/impl/tramo-3a-foundation-identity
```

Resultados reales:

| Comprobación | Resultado |
| --- | --- |
| Remoto fetch/push | `https://github.com/Seyllc/ariel-os-beta4.git` |
| Rama local inicial | `design/tramo-2a-authority-identity`, HEAD `8c10001` |
| Árbol inicial / staging / no rastreados | Limpio; `status --porcelain=v1` sin salida |
| Commits de ramas locales no publicados | `git log --branches --not --remotes --oneline` sin salida tras fetch |
| Worktrees Git de esta copia | Uno, la copia existente |
| main local histórico | `583d806`, 79 commits detrás de origin/main; no se avanzó ni reescribió |
| main remoto | `c71f344fead360780b6a387a80d211aa5a15d257`, coincidente en GitHub, fetch y ls-remote |
| Rama de implementación remota previa | No existía |
| PR abiertas de Beta 4 | Consulta del conector GitHub: lista vacía antes del checkpoint |
| Git | `git version 2.55.0.windows.5` |

Se creó una rama independiente desde el SHA comprobado:

```powershell
git switch --no-track -c impl/tramo-3a-foundation-identity c71f344fead360780b6a387a80d211aa5a15d257
```

Resultado: cambio correcto y árbol limpio. Las ramas históricas se conservaron. La inspección de trabajo no publicado cubre las ramas locales de la copia localizada, no copias desconocidas en otros equipos.

## 3. Comprobaciones de entorno reproducibles

Comandos de solo lectura ejecutados en PowerShell:

```powershell
Get-Command docker,psql,git -ErrorAction SilentlyContinue | Select-Object Name,Source
Get-Service -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match 'docker|postgres|containerd' } |
  Select-Object Name,Status
Get-Process -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match 'docker|postgres|containerd' } |
  Select-Object Name,Id
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
  Where-Object { $_.DisplayName -match 'Docker|PostgreSQL|Podman|Containerd|Linux' } |
  Select-Object DisplayName,DisplayVersion
& 'C:\Windows\System32\wsl.exe' --list --quiet
```

Salida estructurada de la comprobación:

```json
{
  "tools": [
    {"tool": "docker", "found": false, "source": null},
    {"tool": "psql", "found": false, "source": null},
    {"tool": "git", "found": true, "source": "C:\\Program Files\\Git\\cmd\\git.exe"}
  ],
  "services": [],
  "processes": [],
  "installedApps": [{"DisplayName": "Windows Subsystem for Linux", "DisplayVersion": "2.7.3.0"}],
  "wslList": [],
  "wslExitCode": 0
}
```

Comprobaciones adicionales con `Test-Path -LiteralPath` y búsqueda de nombres de archivo con `rg --files --hidden`:

| Elemento | Observación |
| --- | --- |
| `C:\Program Files\Docker\Docker\resources\bin\docker.exe` | No existe |
| `C:\Program Files\Docker\Docker\Docker Desktop.exe` | No existe |
| `C:\Program Files\Docker` | Carpeta presente; no se encontraron ejecutables |
| Carpeta local Docker del usuario | Presenta nombres de logs históricos; no se abrieron sus contenidos |
| Carpeta `.docker` del usuario | Presente; se listaron nombres, sin abrir credenciales ni configuraciones de contextos |
| `C:\Program Files\PostgreSQL\17\bin\psql.exe` / carpeta PostgreSQL | No existen |
| `DOCKER_HOST`, `DOCKER_CONTEXT`, `PGHOST`, `PGPORT`, `PGDATABASE` | No definidas; se comprobó presencia, no se volcaron secretos |

**Interpretación acotada:** Docker no está disponible por las rutas y mecanismos comprobados; las carpetas residuales no demuestran una instalación utilizable. No se pudo verificar servidor Docker local, imagen PostgreSQL 17, versión SQL, conectividad, aislamiento ni destrucción del contenedor. La ausencia de `psql` en Windows por sí sola no bloquearía usar el cliente dentro de un contenedor; el bloqueo determinante es la falta de Docker utilizable.

No se instalaron herramientas, iniciaron servicios, crearon bases/contenedores ni eligieron destinos alternativos. No se afirmó que el equipo carezca de toda posible instalación fuera de las rutas inspeccionadas.

## 4. Pruebas y cobertura pendiente

**No existe suite ejecutable en esta base. No se ejecutó ninguna prueba de Foundation/Identity.** `BLOCKED` significa falta del entorno obligatorio, no una aserción fallida ni cobertura parcial lograda.

| Prueba | Estado en esta sesión | Alcance pendiente |
| --- | --- | --- |
| T2C-01 | BLOCKED | Resolución canónica |
| T2C-02 | BLOCKED | Homónimos visibles |
| T2C-03 | BLOCKED | Contexto insuficiente |
| T2C-04 | BLOCKED | 3A: propuesta local; conservación durable del evento sintético en 3AB |
| T2C-05 | BLOCKED | 3A: IDENTITY_PENDING; resultado semántico del evento en 3AB |
| T2C-06 | BLOCKED | B+ acotada y evidencia explícita |
| T2C-07 | BLOCKED | Denegación fuera de contexto |
| T2C-08 | BLOCKED | Revocación y carreras reales |
| T2C-09 | BLOCKED | Suplantación y autoaprobación |
| T2C-10 | BLOCKED | 3A: referencias sintéticas, propuesta compartida y concurrencia; eventos durables en 3AB |
| T2C-11 | BLOCKED | 3A: idempotencia de efecto Identity; repetición de evento en 3AB |
| T2C-12 | BLOCKED | 3A: revalidación con adaptador Work read-only; efecto de evento en 3AB |
| T2C-13 | BLOCKED | Opacidad de identidad restringida |
| T2C-14 | BLOCKED | Aislamiento de contextos sensibles |
| T2C-15 | BLOCKED | Alias versionados y ausencia de reatribución |
| Seguridad crítica de 3A | BLOCKED | Permisos, revocación, suplantación, concurrencia, GRANT/RLS y exposición |
| T2C-16/17 y T3AB | NOT RUN | 3AB fuera de alcance y sin autorización |
| T2C-18/19 | NOT RUN | 3B fuera de alcance y sin autorización |
| Supabase Auth/JWT/Data API | NOT RUN | No probado por PostgreSQL local; sin consultas a Supabase |

No hay `PASS`, `PARTIAL` ni contrato ejecutable consumible por 3AB. Las operaciones lógicas de IDENTITY_2C y el contrato de salida exigido por CODEX_3A_START siguen pendientes de implementación y validación. No se proponen decisiones físicas sin un entorno donde demostrarlas.

## 5. Validación documental del checkpoint

Se ejecutaron `git diff --check`, lectura UTF-8 estricta de los siete archivos cambiados, comprobación de destinos de enlaces Markdown locales, pares de fences, tres secciones de HANDOFF y presencia de las quince filas T2C-01–15 como `BLOCKED`. Se verificó con `git diff --exit-code` que CORE, AGENTS, FUNCTIONAL_REQUIREMENTS, IDENTITY_2C, ARCHITECTURE y CODEX_3AB_START conservan su contenido base. Las comprobaciones terminaron correctamente.

La revisión del diff y un escaneo heurístico de claves privadas, tokens GitHub y URLs PostgreSQL con contraseña no detectaron coincidencias. Este escaneo no certifica ausencia universal de secretos ni seguridad de una implementación. Estas comprobaciones documentales **no son la suite funcional T2C**, ni acreditan el entorno SQL.

## 6. Reanudación y publicación

1. Recuperar esta rama y verificar HEAD, estado, diff, commits no publicados y main actual; preservar cualquier cambio concurrente. No recrear la rama ni reiniciar los tramos anteriores.
2. Resolver la disponibilidad de Docker local y repetir el preflight. Si Docker está en otra ruta, comprobar esa instalación. Si requiere instalación/reparación del equipo, resolver ese prerrequisito antes de continuar; no sustituirlo por servicios existentes o nube.
3. Con Docker utilizable, consultar su ayuda/documentación y la de PostgreSQL 17; verificar endpoint **local**, versión de servidor y aislamiento de un contenedor nuevo y desechable, sin credenciales heredadas ni datos reales. Documentar la imagen/digest y el procedimiento de limpieza. No basta que el CLI responda.
4. Mantener la autorización ya concedida a 3A y su entorno: no volver a solicitarla por las marcas históricas de preparación. Solo después del preflight satisfactorio iniciar M1, M2, M3 y M4 con pruebas reales, contrato versionado para 3AB y checkpoints por hito.
5. La PR de este checkpoint es parcial/documental; no permite declarar cerrado 3A ni iniciar 3AB. El SHA publicado y la PR se verifican al cerrar la sesión y quedan en la descripción de la PR/respuesta, evitando una referencia autorreferencial en este commit.

**Límites preservados:** cero acceso a Beta 3/SSPM-OS, datos reales, cloud, producción, ciclo de eventos, watchdog o ingesta; sin push a main, merge ni inicio de 3AB/3B.
