<div align="center">

# CripertoShell

**Un entorno de escritorio completo sobre Hyprland y Quickshell para Arch Linux — colores dinámicos Material You, efectos en tiempo real y todo configurable desde su propia interfaz.**

[🇦🇷 Español (Argentina)](#español-argentina) · [🇺🇸 English](#english) · [Guía técnica (`SETUP.md`)](SETUP.md)

</div>

---

## Español (Argentina)

**CripertoShell** son mis dotfiles completos listos para instalar y usar: combinan **Hyprland** (configurado en Lua), un shell propio hecho desde cero en **Quickshell (QML + Rust)** y generación de temas dinámicos con **Matugen** para que el shell, tus ventanas GTK/Qt y tu terminal cambien de color al unísono con cada fondo de pantalla.

La idea es simple: que tengas un escritorio moderno, fluido y coherente **sin tener que pasarte horas editando configs a mano**, pero conservando el control total cuando quieras meter mano.

### Qué incluye este entorno

- **Material You en todo el escritorio:** Al cambiar el wallpaper, **Matugen** recalcula la paleta al instante y la sincroniza en Quickshell, Hyprland, **GTK 3 / GTK 4** (`CripertoGTK`), **Qt 5 / Qt 6** (`Kvantum` + `qt5ct`/`qt6ct`) y terminales.
- **Centro de Control integrado (`Super + I`):** Configurá prácticamente todo desde la UI sin tocar código: bordes, opacidad, shaders y variantes de blur de Hyprland, animaciones, monitores/workspaces, idioma y teclado, fuentes del sistema, iconos y cursores, atajos de teclado, audio/PipeWire, Wi-Fi, Bluetooth, energía y más.
- **Lockscreen personalizable con efecto de profundidad (`Super + L`):** Pantalla de bloqueo nativa en Wayland (`WlSessionLock`) con editor visual de widgets, relojes y recorte automático del fondo (*subject cutout* vía `rembg` opcional) para superponer reloj/elementos detrás del personaje o sujeto del wallpaper.
- **Productividad y launchers rápidos:**
  - Barra superior minimalista y **Dock** flotante con zoom suave y preview de ventanas.
  - **Overview de workspaces** (`Super + Tab`) y **Alt + Tab** con miniaturas en vivo.
  - **Side Panel** (`Super + Q`) con widgets, buscador de wallpapers online/local (`Super + A`), reproductor, clima y notificaciones.
  - **App Launcher** (`Alt + Space`), historial de **Clipboard** (`Super + V`), selector de **Emojis** (`Super + .`), lanzador rápido de comandos y visor gráfico de atajos (`Super + /`).
- **Game Overlay & Gamemode (`Super + G`):** Overlay rápido para estadísticas, audio y energía; al activar Gamemode se apagan automáticamente blur, sombras, redondeado y animaciones para exprimir FPS.
- **Pantalla de bienvenida:** Asistente en el primer inicio para instalar navegadores, explorador de archivos, terminal preferida y ajustar apariencia base.
- **Soporte multi-terminal:** Configuraciones y plantillas de color incluidas para **Kitty** (por defecto), **Ghostty**, **Alacritty**, **Foot** y **WezTerm**, sincronizadas con las fuentes y transparencia desde Ajustes.
- **Multi-idioma y multi-monitor:** Traducido a **10 idiomas** (incluido *Español Argentina*) y pensado para setups con una o múltiples pantallas.

### Atajos principales

| Atajo | Acción |
|---|---|
| `Super + Enter` | Abrir terminal |
| `Alt + Space` | Buscador de aplicaciones |
| `Super + Tab` | Overview de workspaces y ventanas |
| `Alt + Tab` | Cambiar entre ventanas abiertas |
| `Super + I` | Centro de Control (Ajustes) |
| `Super + Q` | Panel lateral rápido |
| `Super + B` / `Super + A` | Selector de wallpaper / Buscador de wallpapers |
| `Super + X` | Menú general del sistema |
| `Super + V` | Historial del portapapeles |
| `Super + .` | Selector de emojis |
| `Super + G` | Game Overlay |
| `Super + L` | Bloquear pantalla |
| `Super + Esc` | Menú de energía / cierre de sesión |
| `Super + /` | Visor interactivo de atajos |
| `Print` / `Super + Shift + S` | Captura de pantalla / recorte por área |
| `Super + R` / `Super + Shift + R` | Grabar pantalla / área |

*(Podés editar, reasignar o agregar cualquier atajo directo desde **Ajustes → Atajos**.)*

### Instalación (Arch Linux y derivadas)

El instalador incluye una interfaz interactiva en terminal (TUI), detecta tus monitores y teclado, hace respaldo previo de tus dotfiles actuales y permite desinstalar todo limpiamente si querés volver atrás:

```bash
git clone https://github.com/Criperto/CripertoShell.git
cd CripertoShell
chmod +x setup.sh
./setup.sh
```

Opciones prácticas para arrancar:

- **`./setup.sh --test`**: probá la TUI completa en modo simulación sin tocar nada de tu sistema.
- **`./setup.sh --check-only`**: revisá qué dependencias, fuentes o configuraciones tenés o faltan.
- **`./setup.sh --uninstall`**: revierte la instalación restaurando tus configuraciones anteriores.
- **`./setup.sh --help`**: mirá todas las flags disponibles (ver también [`SETUP.md`](SETUP.md)).

### Stack principal

- **Compositor:** Hyprland (configuración modular en Lua)
- **Shell:** Quickshell (Qt6 / QML + Wayland + utilidades nativas en Rust)
- **Temas dinámicos:** Matugen + Kvantum + `CripertoGTK`
- **Tipografía por defecto:** Google Sans & Google Sans Code
- **Licencia:** GNU GPL v3.0 ([`LICENSE`](LICENSE)) · Avisos de terceros en [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) y [`WALLPAPER_CREDITS.txt`](WALLPAPER_CREDITS.txt).

---

## English

**CripertoShell** is a complete **Arch Linux + Hyprland + Quickshell** dotfiles setup built to feel like a cohesive desktop environment out of the box — featuring **Matugen** Material You dynamic colors, live compositor effects, and a built-in Control Center so you almost never have to tweak config files manually.

### Highlights

- **System-wide Material You theming:** Changing your wallpaper automatically updates colors across Quickshell, Hyprland, **GTK 3 / GTK 4** (`CripertoGTK`), **Qt 5 / Qt 6** (`Kvantum` + `qt5ct`/`qt6ct`), and supported terminals.
- **Built-in Settings App (`Super + I`):** Adjust Hyprland gaps, opacity, borders, blur variants, animations, displays/workspaces, keyboard layout & language, system fonts, icon/cursor themes, shortcuts, PipeWire audio, Wi-Fi, Bluetooth, and power settings directly from the UI.
- **Customizable Wayland Lockscreen (`Super + L`):** `WlSessionLock`-based lockscreen with editable widget layouts and optional AI subject cutout (`rembg`) for depth-effect wallpapers.
- **Desktop workflow & launchers:**
  - Top status bar + floating auto-hide **Dock** with smooth zoom and window previews.
  - **Workspace Overview** (`Super + Tab`) & **Alt + Tab** live window switcher.
  - **Side Panel** (`Super + Q`) with quick toggles, wallpaper browser (`Super + A`), media controls, weather, and notifications.
  - **App Launcher** (`Alt + Space`), **Clipboard history** (`Super + V`), **Emoji picker** (`Super + .`), and visual **Shortcuts Viewer** (`Super + /`).
- **Game Overlay & Gamemode (`Super + G`):** Quick stats/audio overlay plus one-click Gamemode that strips blur, shadows, rounding, and shell animations while gaming.
- **First-boot Welcome Wizard:** Guided initial setup to install browsers, pick your file manager/terminal, and tune basic Hyprland visuals.
- **Multi-terminal ready:** Pre-styled configs & Matugen color templates for **Kitty** (default), **Ghostty** (transparent GTK4 CSS included), **Alacritty**, **Foot**, and **WezTerm**, synced with Settings font and opacity sliders.
- **10 Languages & Multi-monitor ready:** Built-in localization across 10 languages and native multi-screen support.

### Key shortcuts

| Shortcut | Action |
|---|---|
| `Super + Enter` | Open terminal |
| `Alt + Space` | App launcher |
| `Super + Tab` | Workspace & window overview |
| `Alt + Tab` | Switch open windows |
| `Super + I` | Settings Control Center |
| `Super + Q` | Quick Side Panel |
| `Super + B` / `Super + A` | Wallpaper picker / Wallpaper search |
| `Super + X` | General system menu |
| `Super + V` | Clipboard history |
| `Super + .` | Emoji picker |
| `Super + G` | Game Overlay |
| `Super + L` | Lock screen |
| `Super + Esc` | Power menu |
| `Super + /` | Interactive shortcuts viewer |
| `Print` / `Super + Shift + S` | Screenshot / Area snip |
| `Super + R` / `Super + Shift + R` | Screen recording / Region |

### Installation (Arch Linux & derivatives)

The interactive TUI installer handles dependencies (`pacman` + `paru`), monitor/keyboard detection, baseline backups for safe rollback, and environment checks:

```bash
git clone https://github.com/Criperto/CripertoShell.git
cd CripertoShell
chmod +x setup.sh
./setup.sh
```

Useful installer flags:

- **`./setup.sh --test`**: preview the full TUI in dry-run mode without modifying your system.
- **`./setup.sh --check-only`**: audit packages, configs, palette cache, and symlinks read-only.
- **`./setup.sh --uninstall`**: revert changes cleanly from your pre-install backup.
- **`./setup.sh --help`**: display all available options (also see [`SETUP.md`](SETUP.md)).

### Core stack

- **Compositor:** Hyprland (modular Lua configuration)
- **Shell:** Quickshell (Qt6 / QML + Wayland + native Rust helper)
- **Dynamic theming:** Matugen + Kvantum + `CripertoGTK`
- **Default fonts:** Google Sans & Google Sans Code
- **License:** GNU GPL v3.0 ([`LICENSE`](LICENSE)) · Third-party credits in [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) & [`WALLPAPER_CREDITS.txt`](WALLPAPER_CREDITS.txt).
