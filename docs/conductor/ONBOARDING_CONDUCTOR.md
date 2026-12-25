# Onboarding del conductor

El inicio del conductor se monta después de validar el estado legal. Así se evita inicializar dos veces la pantalla durante la validación y abrir el onboarding repetidamente.

Al saltar o completar el recorrido, la app guarda `driver_onboarding_seen_v1` en las preferencias locales. El inicio consulta esa clave antes de mostrarlo de nuevo.
