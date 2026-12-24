# Despliegue autorizado de servicios Node.js

1. Confirma autorización explícita para el servicio y el entorno. Revisa su configuración Compose y los archivos afectados en `services/dispatch/`, `services/pricing/` o `services/tracking/`.
2. Comprueba la sintaxis de cada archivo JavaScript modificado con `node --check ruta/al/archivo.js`.
3. Transfiere solo los archivos autorizados a `/var/www/viax/services/{nombre}/` mediante el destino SSH/SCP verificado.
4. El desarrollador compila la imagen actualizada. Si aún no está disponible, deja pendiente la activación. Comprueba que la imagen corresponda al cambio antes de reiniciar.
5. Con autorización para activar, usa la configuración Compose del servicio con `docker compose up -d --no-build` y verifica contenedores, logs y conexiones Redis pertinentes. Revisa el nombre real del contenedor en Compose.
6. Si falla la activación, detén el flujo y revisa el procedimiento de rollback del servicio. `scripts/rollback_dispatch_docker.sh` es específico de dispatch y requiere autorización para ejecutarse.

`backend/deploy.sh` corresponde al backend PHP y no se utiliza para estos servicios. No ejecutes builds de Docker. Reporta resultados y pendientes reales.
