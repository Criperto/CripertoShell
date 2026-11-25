# Third-Party Licenses & Credits (CripertoOS)

`CripertoOS` distribuye únicamente configuraciones de dotfiles y scripts de instalación propios bajo la licencia del repositorio ([`LICENSE`](../LICENSE)). Las fuentes tipográficas, temas e iconos de terceros se instalan mediante paquetes de Arch Linux / AUR en [`packages.txt`](../sdata/manifests/packages.txt) o provienen de los componentes documentados abajo:

---

## 1. Fuentes Tipográficas (Instaladas vía AUR — NO redistribuidas en este repo)

Para respetar las licencias de cada tipografía, **ningún archivo binario `.ttf`/`.otf` se incluye en este repositorio**; `sdata/manifests/packages.txt` las instala directamente mediante `paru`:

| Paquete AUR | Familias provistas | Origen upstream | Licencia |
|---|---|---|---|
| `ttf-google-sans` | `Google Sans`, `Google Sans Display` | https://flutter.googlesource.com/gallery-assets · https://aur.archlinux.org/packages/ttf-google-sans | Propietaria de Google LLC (distribuida vía Flutter Gallery assets en AUR) |
| `ttf-google-sans-code-vf` | `Google Sans Code` (variable TTF) | https://github.com/googlefonts/googlesans-code | **SIL Open Font License 1.1** (`OFL-1.1`) |
| `ttf-nerd-fonts-symbols` | Símbolos / iconos Nerd Fonts (repo oficial `extra`) | https://github.com/ryanoasis/nerd-fonts | **MIT License** |

---

## 2. Temas GTK / Qt e Iconos

- **WhiteSur Icon Theme (`whitesur-icon-theme`, AUR):**
  - **Fuente:** https://github.com/vinceliuice/WhiteSur-icon-theme
  - **Licencia:** GNU General Public License v3.0 (`GPL-3.0`)
- **Tema Kvantum `pywal` (`dots/.config/Kvantum/pywal/`):**
  - Basado en **KvAdapta** (Tsu Jan — https://github.com/tsujan/Kvantum) y temas de **Vince Liuice**, con iconos adaptados de **Google Material Symbols / Material Icons** (`Apache-2.0`, Google LLC). Ver [`dots/.config/Kvantum/pywal/THIRD_PARTY_LICENSES.md`](../dots/.config/Kvantum/pywal/THIRD_PARTY_LICENSES.md).
- **Tema GTK `CripertoGTK` (desplegado desde `Quickshell-config`):**
  - Derivado de temas GTK **GPL-3.0** (Graphite/WhiteSur) e iconos de **Material Symbols** (`Apache-2.0`). Sus avisos específicos residen en `Quickshell-config`.

---

## 3. Wallpaper por Defecto

- `assets/default-wallpaper.jpg`: créditos e información de fuente en [`WALLPAPER_CREDITS.txt`](WALLPAPER_CREDITS.txt).
