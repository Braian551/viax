# VIAX

## Git

- Al terminar cada cambio solicitado, crea un commit con los archivos propios y súbelo a la rama remota correspondiente.
- Revisa el estado y las referencias remotas antes de subir. Conserva los cambios ajenos y evita los pushes forzados.
- Para `backend/`, usa la rama `mac` de su repositorio independiente.
- Subir una rama no autoriza un despliegue a producción.

## Backend

- El backend es un repositorio Git independiente ubicado en `backend/`.
- Realiza todos los cambios del backend en la rama `mac` de ese repositorio.
- Antes de editar, comprueba la rama y el estado de `backend/`. Conserva los cambios existentes y evita forzar cambios de rama.
- No despliegues ni modifiques producción sin autorización explícita.

## Compilaciones en macOS y Windows

- El desarrollador ejecuta las compilaciones y los arranques. No ejecutes builds de Flutter, Xcode, Gradle, backend ni Docker. Evita pruebas que compilen o procesos que sobrecarguen el equipo. Usa inspecciones ligeras y deja la compilación al desarrollador.
