# CripertoShell (CripertoOS Installer)

[🇦🇷 Español (Argentina)](#español-argentina) | [🇺🇸 English](#english)

Instalador unificado y dotfiles completos para **Arch Linux + Hyprland + Quickshell (CripertoShell) + Matugen**.

---

## Español (Argentina)

Este es el **repositorio principal de instalación** de **CripertoOS / CripertoShell**. Centraliza el script instalador (`setup.sh`), las dependencias del sistema, las plantillas de color dinámico y las configuraciones base de escritorio, descargando e integrando automáticamente los repositorios de **Quickshell** e **Hyprland**.

### Ecosistema de repositorios

| Repositorio | Rol | Ubicación final al instalar |
|---|---|---|
| [**Criperto/CripertoShell**](https://github.com/Criperto/CripertoShell) *(este repo)* | Instalador TUI (`setup.sh`), `paquetes.txt`, plantillas Matugen, dotfiles GTK/Qt/Terminales y `/etc/skel` | Repo de instalación + `~/.config/*` |
| [**Criperto/Quickshell-config**](https://github.com/Criperto/Quickshell-config) | Shell de escritorio **CripertoShell** (QML), binario Rust `qs-helper` y temas GTK/Qt | `~/.config/quickshell/` |
| [**Criperto/Hyprland-config**](https://github.com/Criperto/Hyprland-config) | Configuración modular de Hyprland en Lua con overrides en `local/*.local.lua` | `~/.config/hypr/` |

### Características principales

- **Shell completo en Quickshell:** Barra superior y dock dinámicos, launcher de apps/clipboard/emojis, overview de workspaces, panel lateral, menú de energía (`wlogout`), lockscreen personalizable (`WlSessionLock`), OSD unificado, overlay de juegos, asistente de bienvenida (`welcome`), diálogo de `polkit`/`sudo` (`asksudo`) y Centro de Control (`settings`).
- **Configuración de Hyprland desacoplada:** Los `.lua` originales quedan limpios como valores por defecto; cualquier ajuste desde UI o script usa copias locales en `~/.config/hypr/local/*.local.lua` (ignoradas por Git).
- **Colores dinámicos con Matugen:** Al cambiar el wallpaper, `qs-helper theme` + `matugen` regeneran al instante la paleta para CripertoShell, Hyprland, **GTK 3 / GTK 4** (`CripertoGTK`), **Qt5 / Qt6** (`Kvantum` + `qt5ct`/`qt6ct`) y terminales.
- **Soporte multi-terminal:** Configs base y plantillas Matugen listas para **Kitty** (por defecto), **Ghostty** (con CSS GTK4 transparente), **Alacritty**, **Foot** y **WezTerm**, sincronizadas con fuentes y opacidad de ventana desde Settings.
- **Instalador TUI reversible:** Incluye detección de hardware/monitores/teclado, backup automático en `~/.local/state/criperto-os/`, soporte `/etc/skel`, verificación de entorno (`--check-only`) y desinstalación limpia (`--uninstall`).

### Requisitos

- **Arch Linux** o derivada compatible con `pacman` (el instalador ofrece instalar `paru` si no está presente).
- Se recomienda no instalar sobre un sistema productivo sin revisar primero [`paquetes.txt`](paquetes.txt).

### Instalación rápida

```bash
git clone https://github.com/Criperto/CripertoShell.git
cd CripertoShell
chmod +x setup.sh
./setup.sh
```

> [!TIP]
> Podés probar la interfaz TUI y ver todo lo que haría sin tocar tu sistema ejecutando `./setup.sh --test`.

### Opciones útiles de `setup.sh`

| Flag | Descripción |
|---|---|
| `--test` | Simulación (*dry-run*): recorre toda la TUI sin modificar archivos |
| `--check-only` | Audita dependencias, repositorios, caché de paleta y symlinks sin escribir cambios |
| `--uninstall` | Restaura tus archivos previos desde el baseline de `~/.local/state/criperto-os/` |
| `-y`, `--yes` | Acepta confirmaciones automáticamente |
| `--syu` / `--no-syu` | Fuerza u omite `pacman -Syu` previo |
| `--skip-pkgs` | Omite la instalación de paquetes (`paquetes.txt`) |
| `--skip-clone` | Omite `git clone/pull` (usa los repos ya presentes o el fallback local) |
| `--qs-bin` / `--qs-git` | Elige `quickshell` precompilado (`extra`) o `quickshell-git` (AUR) |
| `--no-tui` | Ejecuta el instalador en modo consola clásico sin TUI |

Para ver todas las opciones disponibles ejecutá `./setup.sh --help` o leé la guía técnica completa en [`SETUP.md`](SETUP.md).

### Estructura del repositorio

```text
.
├── setup.sh                   # Instalador principal (TUI + CLI)
├── snapshot.sh                # Sincronización y sanitización de dotfiles desde $HOME
├── paquetes.txt               # Lista documentada de dependencias (pacman + AUR)
├── paths.txt                  # Rutas de dotfiles genéricos en ~/.config/
├── SETUP.md                   # Guía de arquitectura, cadena de colores y troubleshooting
├── scripts/                   # Módulos del instalador (TUI, paquetes, hardware/temas, uninstall)
└── home/.config/              # Configs base: alacritty, fastfetch, fontconfig, foot, ghostty,
                               # gtk-3.0, gtk-4.0, kitty, Kvantum, matugen, mpv, qt5ct, qt6ct,
                               # wezterm, xdg-desktop-portal, xsettingsd
```

### Créditos y licencias

- Código y configuraciones propias bajo [`LICENSE`](LICENSE) (GNU GPL v3.0).
- Fuentes, iconos y temas de terceros detallados en [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).
- Créditos del fondo por defecto en [`WALLPAPER_CREDITS.txt`](WALLPAPER_CREDITS.txt).

---

## English

Main installer and full dotfiles suite for **Arch Linux + Hyprland + Quickshell (CripertoShell) + Matugen**.

This is the **main installation repository** for **CripertoOS / CripertoShell**. It houses the installer script (`setup.sh`), package list, Material You templates, and base system dotfiles, while automatically fetching and wiring the standalone **Quickshell** and **Hyprland** configuration repositories.

### Repository ecosystem

| Repository | Role | Target path |
|---|---|---|
| [**Criperto/CripertoShell**](https://github.com/Criperto/CripertoShell) *(this repo)* | TUI installer (`setup.sh`), `paquetes.txt`, Matugen templates, GTK/Qt/Terminal configs & `/etc/skel` | Installer repo + `~/.config/*` |
| [**Criperto/Quickshell-config**](https://github.com/Criperto/Quickshell-config) | **CripertoShell** desktop shell (QML), Rust `qs-helper` binary & GTK/Qt themes | `~/.config/quickshell/` |
| [**Criperto/Hyprland-config**](https://github.com/Criperto/Hyprland-config) | Modular Hyprland Lua config with clean defaults and `local/*.local.lua` overrides | `~/.config/hypr/` |

### Key features

- **Complete Quickshell desktop:** Top bar & dock, app/clipboard/emoji launcher, workspace overview, side panel, power menu (`wlogout`), customizable lockscreen (`WlSessionLock`), unified OSD, game overlay, welcome setup wizard (`welcome`), Polkit/`sudo` askpass dialogs (`asksudo`), and Settings app.
- **Clean Hyprland override layering:** Tracked `.lua` files remain untouched as clean defaults; UI edits and scripts write to `~/.config/hypr/local/*.local.lua` (Git-ignored).
- **Dynamic Matugen color pipeline:** Changing wallpapers regenerates themes across CripertoShell, Hyprland, **GTK 3 / GTK 4** (`CripertoGTK`), **Qt5 / Qt6** (`Kvantum` + `qt5ct`/`qt6ct`), and supported terminals.
- **Multi-terminal support:** Preconfigured bases and Matugen templates for **Kitty** (default), **Ghostty** (with transparent GTK4 CSS override), **Alacritty**, **Foot**, and **WezTerm**, synced with Settings font and window opacity controls.
- **Reversible TUI installer:** Detects monitors/keyboard layouts, stores baseline snapshots in `~/.local/state/criperto-os/`, populates `/etc/skel`, and supports `--check-only` audits and `--uninstall` rollback.

### Requirements

- **Arch Linux** (or Arch-based distribution using `pacman`; the installer can bootstrap `paru` if missing).
- Review [`paquetes.txt`](paquetes.txt) before running on an existing daily-driver machine.

### Quick start

```bash
git clone https://github.com/Criperto/CripertoShell.git
cd CripertoShell
chmod +x setup.sh
./setup.sh
```

> [!TIP]
> You can safely preview the entire TUI flow without changing your system using `./setup.sh --test`.

### Common `setup.sh` flags

| Flag | Description |
|---|---|
| `--test` | Dry-run mode to preview the TUI without modifying the system |
| `--check-only` | Audits packages, repos, palette cache, and symlinks read-only |
| `--uninstall` | Restores previous files from `~/.local/state/criperto-os/` baseline |
| `-y`, `--yes` | Auto-accept prompts |
| `--syu` / `--no-syu` | Force or skip `pacman -Syu` before installing packages |
| `--skip-pkgs` | Skip package installation (`paquetes.txt`) |
| `--skip-clone` | Skip `git clone/pull` and keep existing repos or bundled fallbacks |
| `--qs-bin` / `--qs-git` | Install prebuilt `quickshell` (`extra`) or build `quickshell-git` (AUR) |
| `--no-tui` | Run in classic CLI mode without TUI |

Run `./setup.sh --help` for the full list or check [`SETUP.md`](SETUP.md) for architecture details and troubleshooting.

### License & Credits

- Own scripts and configs are licensed under [`LICENSE`](LICENSE) (GNU GPL v3.0).
- Third-party fonts, icons, and themes are documented in [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).
- Default wallpaper attribution is in [`WALLPAPER_CREDITS.txt`](WALLPAPER_CREDITS.txt).
