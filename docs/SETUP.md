# CripertoOS — Setup Hyprland + CripertoShell + Matugen

Este repositorio centraliza la instalación pública de dotfiles del entorno **Arch Linux + Hyprland + CripertoShell**, descargando los repositorios independientes de **Quickshell** e **Hyprland** y desplegando las configuraciones genéricas del sistema.

El objetivo: **clonar un solo repo e instalar el entorno completo**, manteniendo `Quickshell-config` y `Hyprland-config` desacoplados para recibir sus últimos commits directamente desde GitHub (`main`).

---

## 1. Arquitectura de Repositorios

```
Proyectos/OS/                              ← este repo (CripertoOS — entrada pública)
├── README.md                              ← presentación del proyecto
├── LICENSE                                ← licencia GPL v3.0
├── setup.sh                               ← instalador principal (entrypoint bash)
├── assets/
│   └── default-wallpaper.jpg              ← wallpaper de fallback/semilla inicial
├── docs/
│   ├── SETUP.md                           ← esta guía
│   ├── THIRD_PARTY_LICENSES.md            ← licencias de terceros (fuentes, temas, iconos)
│   └── WALLPAPER_CREDITS.txt              ← créditos del wallpaper por defecto
├── dots/                                  ← dotfiles genéricos (.config/* sanitizados)
└── sdata/
    ├── manifests/
    │   ├── packages.txt                   ← lista de dependencias pacman + AUR (paru)
    │   └── dots.txt                       ← rutas genéricas gestionadas en $HOME
    ├── lib/                               ← helpers base (core, distro, priv)
    ├── steps/                             ← fases modulares (01..08, uninstall, verify)
    └── tui/                               ← interfaz TUI ("Cine-Bloques", ES/EN)

Repositorios clonados por setup.sh:
├── ~/.config/quickshell/                  ← Criperto/Quickshell-config (CripertoShell)
└── ~/.config/hypr/                        ← Criperto/Hyprland-config (defaults/, conf/, local/, scripts/)
```

> Las preferencias personales de usuario en tiempo de ejecución viven desacopladas en `~/.config/cripertoshell/`.

---

## 2. Cómo funciona la cadena de colores

### 2.1 Punto de entrada: `CripertoShell/scripts/runtime/wallpaper.sh`

```
CripertoShell/scripts/runtime/wallpaper.sh <ruta_archivo>
   ├── Si es gif → ffmpeg extrae frame de análisis
   ├── qs-helper theme image <imagen>
   │      ├── matugen image --dry-run -j hex → mapeo de 16 colores a ~/.cache/wal/colors.json
   │      └── matugen json → renderiza ~/.config/matugen/templates/* hacia ~/.cache/wal/*
   ├── ~/.cache/wal/pywal.{kvconfig,svg} → Kvantum (symlinks en vivo para Qt5/Qt6)
   └── ~/.config/matugen/postrun/{gtk-pywal.sh,qt6ct-helium-pywal.sh} → recolorea GTK3/GTK4 y Qt5/Qt6
```

### 2.2 Symlinks dinámicos vs archivos reales

Este setup minimiza los symlinks al mínimo estrictamente necesario para sincronización dinámica y actualizaciones de repos:

| Symlink dinámico | Destino | Motivo |
|---|---|---|
| `~/.config/Kvantum/pywal/pywal.kvconfig` | `~/.cache/wal/pywal.kvconfig` | Kvantum lee los colores regenerados en vivo |
| `~/.config/Kvantum/pywal/pywal.svg` | `~/.cache/wal/pywal.svg` | Tema SVG dinámico de Kvantum |
| `~/.config/matugen/postrun/gtk-pywal.sh` | `~/.config/quickshell/CripertoShell/scripts/theme/gtk/gtk-pywal.sh` | Actualizaciones directas desde `Quickshell-config` |
| `~/.config/matugen/postrun/qt6ct-helium-pywal.sh` | `~/.config/quickshell/CripertoShell/scripts/theme/qt/qt6ct-helium-pywal.sh` | Sincroniza `style-colors.conf` para apps Fusion |
| `~/.local/bin/{qs-helper,qs-reload,qs-slurp,qs-share-picker}` | `~/.config/quickshell/CripertoShell/scripts/cli/...` (y `bin/qs-helper`) | Comandos en `$PATH` |
| `~/.config/quickshell/CripertoShell/bin/qs-helper` | `~/.cache/cripertoshell/cargo-target/release/qs-helper` | Binario Rust compilado |

Los templates de `matugen/templates/*`, `gtk-4.0/{assets,gtk-dark.css}` y `~/.local/share/themes/{CripertoGTK,CripertoBridge}` se despliegan como **archivos reales**.

---

## 3. Instalación Automatizada

```bash
cd ~/Proyectos/OS
chmod +x setup.sh
./setup.sh
```

`setup.sh` verifica primero en silencio si ya existen copias locales de `Quickshell-config` y `Hyprland-config` (por ejemplo dentro de `OS/dots/.config/` al usar `OS.zip` o carpetas junto al instalador); si no están en local, clona automáticamente desde GitHub (`main`, o la rama indicada con `--qs-branch=<rama>` / `--hypr-branch=<rama>`), aplica la fuente por defecto **Google Sans 12** / **Google Sans Code 12** en GTK, Qt y Kitty, compila `qs-helper` y configura los symlinks dinámicos mínimos.

Opciones útiles:

- `./setup.sh --yes`: acepta confirmaciones automáticamente.
- `./setup.sh --update` (o comando instalado `criperto-update`): actualiza `CripertoShell` (sin tocar `~/.config/cripertoshell/*.conf`), base/scripts de `Hyprland-config` (manteniendo `local/*.local.lua`), ofrece actualizar opcionalmente `OS/dots/` con protección 3-way por hash, y detecta/instala únicamente paquetes nuevos faltantes de `packages.txt`.
- `./setup.sh --check-updates [--json]`: verifica novedades remotas sin modificar archivos.
- `./setup.sh --rollback`: revierte al respaldo incremental más reciente en `~/.local/state/criperto-os/update-backups/`.
- `./setup.sh --update-dots=none|infra|all|<lista>` / `--conflict-policy=ask|keep|new|backup-overwrite`: controla el alcance opcional sobre `OS/dots/`.
- `./setup.sh --qs-branch=<rama>` / `--hypr-branch=<rama>`: fuerza la rama git a clonar individualmente para `Quickshell-config` o `Hyprland-config` (omitiendo copias locales incluidas en el paquete).
- `./setup.sh --skip-pkgs`: omite instalación vía `paru` (útil si ya instalaste `sdata/manifests/packages.txt`).
- `./setup.sh --skip-clone`: usa los repositorios ya presentes en `~/.config/quickshell` y `~/.config/hypr`.
- `./setup.sh --check-only`: audita binarios, repos, caché de paleta y symlinks rotos sin modificar nada.

Para ejecutar CripertoShell de forma independiente tras clonar solo `Quickshell-config`:

```bash
~/.config/quickshell/CripertoShell/scripts/setup/bootstrap-shell.sh
quickshell -c CripertoShell -d
```

---

## 4. Troubleshooting

| Síntoma | Causa probable / solución |
|---|---|
| Apps Qt no cambian de color | Verificar `kvantummanager --set pywal` y variables `QT_STYLE_OVERRIDE=kvantum` / `QT_QPA_PLATFORMTHEME=qt6ct` |
| `qs-helper theme` / `matugen` falla | Verificar que `matugen` esté instalado y exista `~/.config/matugen/config.toml` |
| `qs-helper` no responde | Verificar que `rust` (`cargo`) esté instalado y ejecutar `CripertoShell/scripts/setup/build-helper.sh` |
| Diagnóstico completo del entorno | Ejecutar `./setup.sh --check-only` |
