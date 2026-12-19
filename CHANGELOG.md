# Registro de cambios

Todos los cambios importantes de Snapboot se anotan aquí. El formato sigue
[Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el versionado, la regla de la
sección «Versiones» del README.

## [Sin publicar]

### Añadido

- Lanzador de apps al iniciar sesión: abre cada app y la coloca en su monitor, escritorio y tamaño (en mosaico, flotante o a pantalla completa).
- Comandos `capture`, `apply`, `import`, `check`, `list`, `add` y `remove`, con vista previa (`apply --dry-run`) que no cambia nada.
- Los monitores se identifican por su descripción, no por el puerto: la disposición sigue valiendo si cambias el cable de sitio.
- Soporte de Omarchy / Hyprland, con la parte del compositor separada en `backends/`.
- `capture --merge` para añadir lo que hay en pantalla a tu configuración, y `apply --dry-run --json` para ver el plan en formato legible por programas.
- Configurador visual (`snapboot-ui`): editor, lienzo con los monitores, detalle de cada app, arrastrar entre monitores y escritorios, mover y cambiar el tamaño de las ventanas flotantes, y prueba en vivo.
- Menú sin terminal e icono en la barra de Omarchy, con interruptores para «Arrancar al iniciar sesión» y «Icono en la barra».
- Entrada en el lanzador de aplicaciones y pantalla de bienvenida cuando todavía no hay configuración.
- `snapboot status` (también `--json`) con el estado de la configuración, el arranque, el icono de barra y el configurador.
- Un único paquete con la interfaz, la entrada del lanzador y los iconos incluidos.
- Paquete para Arch Linux / Omarchy (`snapboot` y `snapboot-git`) en `packaging/arch`.
- Las ventanas del navegador se reabren con la dirección de su pestaña activa (campo «URL» en el configurador).
- Aviso cuando el navegador restaura su última sesión y puede abrir ventanas de más.

### Arreglado

- Al capturar o añadir una app, Snapboot ya no incluye su propia ventana.
- En el configurador, Supr quita la app seleccionada en vez de borrar letras del nombre; dentro de un campo de texto, Supr y Retroceso siguen editando.
- Abrir el detalle de una app ya no deja el cursor en el campo «Nombre» (solo al añadir una app nueva).
- Al terminar, el foco vuelve siempre a la ventana correcta, aunque la última app tarde en abrirse.
