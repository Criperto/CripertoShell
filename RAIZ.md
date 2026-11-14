raiz/ — Espejo de archivos del sistema raíz (/)
================================================

Carpeta para archivos que viven fuera de $HOME, en /. Las rutas dentro de
esta carpeta se interpretan relativas a /.

Ejemplo: raiz/etc/sudoers.d/01-askpass  ↔  /etc/sudoers.d/01-askpass

Flujo:
  snapshot.sh:  lee  ../raiz-paths.txt  →  copia  /<path>  →  raiz/<path>
  setup.sh:     copia  raiz/*  →  /  (con sudo)

Vacía por defecto. Los archivos a incluir se declaran en raiz-paths.txt
(hermano de paths.txt), no escaneando esta carpeta directamente.
