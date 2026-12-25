# Autenticación móvil

La bienvenida ofrece acceso con Google, Apple y correo. El servicio de Google
solicita la cuenta al SDK y envía el token al servidor para validar la sesión.

Si el usuario cancela el selector o rechaza el consentimiento de Google, la
operación termina sin mostrar un aviso. En iOS el SDK puede comunicar el
rechazo como `sign_in_failed` con el detalle `access_denied`. Los demás
fallos del SDK muestran un mensaje comprensible y permiten reintentar.
El cierre de sesión vuelve a la bienvenida sin iniciar un nuevo acceso.
