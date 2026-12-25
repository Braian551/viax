# VIAX

## Git

- Publica los cambios móviles y las reglas del repositorio principal en `origin/main`, la rama de producción del móvil. Para el backend publica únicamente en `origin/mac` de su repositorio independiente.
- En macOS, todos los cambios de móvil y de las reglas del repositorio principal se realizan exclusivamente en `main`. Está prohibido crear o usar ramas de trabajo para móvil. Si la carpeta actual está en otra rama o contiene cambios ajenos, usa un árbol de trabajo sobre `main` existente y conserva la carpeta actual.
- Al terminar cada cambio solicitado, crea un commit con los archivos propios y súbelo a la rama correspondiente, salvo que el usuario indique lo contrario.
- Revisa el estado y las referencias remotas antes de subir. Conserva los cambios ajenos y evita los pushes forzados.
- Para `backend/`, usa exclusivamente la rama existente `mac` de su repositorio independiente. Está prohibido crear o usar otras ramas de trabajo para backend.
- Publica la web en `origin/main` del repositorio independiente `sitioweb/`.
- Subir a `main` o `mac` no autoriza un despliegue a producción.
- Al cerrar cada tarea, revisa las ramas locales y remotas y elimina las redundantes integradas en `main` o `mac`, según el repositorio. Esta limpieza queda autorizada para ramas sin trabajo activo. Conserva las ramas con commits únicos y las usadas por árboles de trabajo activos.
- Al cerrar, avisa dónde se publicó cada commit e indica si corresponde a móvil, backend o web, junto con repositorio, remoto, rama y hash. Si no se publicó, informa el motivo.

## Reglas universales

- Conserva el objetivo solicitado y revisa código, documentación y consumidores antes de modificar.
- Protege cambios existentes, incluidos archivos sin seguimiento. Modifica solo archivos relacionados con la tarea.
- No expongas secretos, credenciales ni contenido de archivos de entorno reales.
- No despliegues ni modifiques producción sin autorización explícita.
- Para cambios web solicitados, puedes desplegar únicamente `sitioweb/` mediante GitHub Actions. Esta autorización no incluye el backend ni el móvil.
- No se permiten degradados en las interfaces de la app. Usa colores sólidos del tema o de la marca para botones, fondos, iconos y demás componentes.
- Al sustituir transparencias por colores sólidos, conserva la identidad visual existente.
  Para acciones generales usa el azul VIAX `AppColors.primary` (#2196F3).
  Evita el azul oscuro en la interfaz de VIAX, incluidas las variantes
  `primaryDark`, `blue700`, `blue800` y `blue900`. Ajusta el color neutro del
  texto para mantener el contraste. Reserva los colores semánticos para estados
  y conserva los logotipos de marca con sus colores originales.
- Documenta cambios con impacto observable en la documentación del módulo. Escribe comentarios y documentación en español. Al modificar código, traduce los comentarios en inglés del archivo afectado.
- Usa comprobaciones ligeras y reporta únicamente acciones y resultados reales. Elimina solo los temporales creados por la tarea.

## Backend

- El backend es un repositorio Git independiente ubicado en `backend/`.
- Realiza todos los cambios del backend en la rama `mac` de ese repositorio.
- Antes de editar, comprueba la rama y el estado de `backend/`. Conserva los cambios existentes y evita forzar cambios de rama.
- Respeta también [backend/AGENTS.md](backend/AGENTS.md).

## Compilaciones en macOS y Windows

El desarrollador ejecuta las compilaciones y los arranques. No ejecutes builds de Flutter, Xcode, Gradle, backend ni Docker. Evita pruebas que compilen o procesos que sobrecarguen el equipo. Usa inspecciones ligeras y deja la compilación al desarrollador.

## Enrutamiento de skills

Carga solo las skills pertinentes. Los enlaces apuntan a las fuentes canónicas en `.agents/skills/`.

| Tipo de tarea | Skill principal y compañeras según impacto |
|---|---|
| Coordinar la skill base | [promptbase](.agents/skills/promptbase/SKILL.md) |
| Editar reglas, skills o sus referencias | [viax-agent-rules](.agents/skills/viax-agent-rules/SKILL.md) |
| Git, ramas e integración solicitada | [viax-git](.agents/skills/viax-git/SKILL.md) |
| PHP, API, SQL, autenticación o workers | [viax-backend](.agents/skills/viax-backend/SKILL.md) |
| Dispatch, pricing, tracking o Node.js | [viax-services](.agents/skills/viax-services/SKILL.md) |
| Flutter, estado, navegación o permisos móviles | [viax-mobile](.agents/skills/viax-mobile/SKILL.md) |
| UI, tema, responsive o accesibilidad | [viax-design](.agents/skills/viax-design/SKILL.md) + móvil |
| Avisos, novedades o mantenimiento en app | [viax-announcements](.agents/skills/viax-announcements/SKILL.md) + móvil y diseño |
| Estados, valores o contratos compartidos | [viax-data-contracts](.agents/skills/viax-data-contracts/SKILL.md) + componentes consumidores |
| Privacidad, términos o uso de datos | [viax-legal](.agents/skills/viax-legal/SKILL.md) + componentes afectados |
| Sitio web o Flutter web | [viax-web](.agents/skills/viax-web/SKILL.md) |
| Infraestructura, backups o despliegue autorizado | [viax-infrastructure](.agents/skills/viax-infrastructure/SKILL.md) |
| Documentación y trazabilidad | [viax-documentation](.agents/skills/viax-documentation/SKILL.md) |
| Auditoría amplia o validación transversal | [viax-quality](.agents/skills/viax-quality/SKILL.md) + dominios afectados |

## Protocolo entre skills

1. La skill principal conserva el objetivo de la tarea.
2. Carga compañeras cuando se cumplan las condiciones indicadas en cada skill. Reutiliza las que ya estén cargadas y evita ciclos.
3. Cada compañera aporta sus reglas y devuelve el control al flujo principal.
4. Consulta referencias extensas solo cuando sean necesarias. Mantén una sola fuente por regla.
5. Antes de cerrar, revisa el diff, valida el alcance afectado y reporta resultados y pendientes reales.
