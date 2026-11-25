# Third-Party Licenses (Qt / Kvantum Theme — `pywal`)

## 1. Google Material Symbols & Material Icons (Material You)

- **Component:** Vector paths embedded inside `pywal.svg` and shared Qt icon-theme overrides synced into `WhiteSur-red-dark`:
  - **Directional chevrons (`pywal.svg`):** `arrow-{down,left,right,up,menu}-*`, `carrow-*`, `flat-arrow-*`, `menuitem-right-focused`, `tarrow-*`, `tree-minus-*`, and `tree-plus-*` — scaled and rotated from Material Symbols `chevron-right` (`CripertoShell/icons/chevron-right.svg`).
  - **Checkmarks (`pywal.svg`):** `checkbox-checked-normal`, `checkbox-checked-focused`, `menu-checkbox-checked-normal`, and `menu-checkbox-checked-focused` — embedded and scaled from Material Symbols `check` (`CripertoShell/icons/check.svg`).
  - **Shared Qt `QIcon::fromTheme` icons (`../icons/` -> `WhiteSur-red-dark`):** `edit-find`, `open-menu`, `go-{previous,next,down,up}`, `arrow-{left,right,down,up}`, `object-select-symbolic`, and `dialog-ok-apply` (`checkmark`, `dialog-ok`, `gtk-apply`, `gtk-ok`).
- **Copyright:** Copyright Google LLC
- **Source:** https://github.com/google/material-design-icons · https://fonts.google.com/icons
- **License:** Apache License, Version 2.0 (`Apache-2.0`, http://www.apache.org/licenses/LICENSE-2.0) — full license text in [`CripertoShell/icons/THIRD_PARTY_LICENSES.md`](../../../icons/THIRD_PARTY_LICENSES.md).
- **Modifications:** Coordinates scaled into Kvantum `8x8`, `16x16`, and `24x24` element slots with pywal color placeholders (`{color1}`, `{color15}`).

## 2. Kvantum Theme Base (`pywal.svg`, `pywal.kvconfig`)

- **Author / Base:** `author=Vince Liuice, based on KvAdapta by Tsu Jan` (inspired by Materia GTK theme)
- **License:** GNU General Public License v3.0 (`GPL-3.0`, see repository root `LICENSE`)
- **Source Projects:**
  - Kvantum / KvAdapta by Tsu Jan (`https://github.com/tsujan/Kvantum`)
  - Vince Liuice themes (`https://github.com/vinceliuice`)
