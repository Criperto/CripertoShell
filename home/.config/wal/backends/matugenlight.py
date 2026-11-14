"""Pywal backend — variante light de matugen (end-4 dots-hyprland).

Parte del mismo pipeline que matugen.py (paleta oscura base) y aplica
dos transformaciones para obtener una paleta clara:

  1. Swap de pares extremos:  color0 ↔ color7  y  color8 ↔ color15
     (el fondo oscuro pasa a ser claro y el texto claro pasa a ser oscuro)
  2. Tint del 20 % del color1 (acento primario vibrante) sobre los
     nuevos color0 y color8, para que los blancos no queden planos.

IMPORTANTE: generic_adjust se llama con light=False porque el swap ya
fue aplicado manualmente. Si se pasara light=True pywal volvería a
invertir los colores deshaciendo la transformación.

Env vars:
    MATUGEN_SCHEME  one of: auto (default), vibrant, content, expressive,
                    fidelity, fruit-salad, monochrome, neutral, rainbow,
                    tonal-spot
    MATUGEN_CHROMA_THRESHOLD  numeric, default 20. Below it auto picks neutral.

Requires: python-materialyoucolor (AUR), Pillow.
"""
import logging
import os
import sys

from .. import colors as _wal_colors

try:
    from PIL import Image
    from materialyoucolor.quantize import QuantizeCelebi
    from materialyoucolor.score.score import Score
    from materialyoucolor.hct import Hct
    from materialyoucolor.scheme.scheme_vibrant import SchemeVibrant
    from materialyoucolor.scheme.scheme_neutral import SchemeNeutral
    from materialyoucolor.scheme.scheme_content import SchemeContent
    from materialyoucolor.scheme.scheme_expressive import SchemeExpressive
    from materialyoucolor.scheme.scheme_fidelity import SchemeFidelity
    from materialyoucolor.scheme.scheme_fruit_salad import SchemeFruitSalad
    from materialyoucolor.scheme.scheme_monochrome import SchemeMonochrome
    from materialyoucolor.scheme.scheme_rainbow import SchemeRainbow
    from materialyoucolor.scheme.scheme_tonal_spot import SchemeTonalSpot
    from materialyoucolor.utils.color_utils import rgba_from_argb
    from materialyoucolor.palettes.tonal_palette import TonalPalette
except ImportError as err:
    logging.error("matugenlight backend needs python-materialyoucolor: %s", err)
    sys.exit(1)


SCHEMES = {
    "vibrant": SchemeVibrant,
    "neutral": SchemeNeutral,
    "content": SchemeContent,
    "expressive": SchemeExpressive,
    "fidelity": SchemeFidelity,
    "fruit-salad": SchemeFruitSalad,
    "monochrome": SchemeMonochrome,
    "rainbow": SchemeRainbow,
    "tonal-spot": SchemeTonalSpot,
}

BITMAP_SIZE = 128


def rgba_to_hex(rgba):
    return "#{:02X}{:02X}{:02X}".format(rgba[0], rgba[1], rgba[2])


def argb_to_hex(argb):
    return rgba_to_hex([round(c) for c in rgba_from_argb(argb)])


def calc_optimal_size(w, h, target):
    import math
    area = w * h
    bit_area = target * target
    scale = math.sqrt(bit_area / area) if area > bit_area else 1
    nw = max(1, round(w * scale))
    nh = max(1, round(h * scale))
    return nw, nh


def seed_from_image(path):
    img = Image.open(path)
    if img.format == "GIF":
        img.seek(1)
    if img.mode in ("L", "P"):
        img = img.convert("RGB")
    if img.mode == "RGBA":
        img = img.convert("RGB")
    w, h = img.size
    nw, nh = calc_optimal_size(w, h, BITMAP_SIZE)
    if nw < w or nh < h:
        img = img.resize((nw, nh), Image.Resampling.BICUBIC)
    pixels = list(img.getdata())
    quantized = QuantizeCelebi(pixels, 128)
    return Score.score(quantized)[0]


def pick_scheme(hct, requested):
    if requested != "auto":
        cls = SCHEMES.get(requested)
        if cls is None:
            logging.warning("unknown MATUGEN_SCHEME=%s, falling back to auto", requested)
            requested = "auto"
        else:
            return cls, requested
    threshold = float(os.environ.get("MATUGEN_CHROMA_THRESHOLD", "20"))
    if hct.chroma < threshold:
        return SchemeNeutral, "neutral"
    return SchemeVibrant, "vibrant"


def at_lightness(hex_color, lightness):
    """Toma el hue y la saturación de hex_color y fuerza la luminosidad
    al valor dado (0.0–1.0). Usa HLS de la stdlib, sin dependencias extra.
    Ejemplo: at_lightness(color1, 0.80) → mismo hue que color1 pero muy claro."""
    import colorsys
    h = hex_color.lstrip('#')
    r, g, b = int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0
    hue, _l, sat = colorsys.rgb_to_hls(r, g, b)   # rgb_to_hls devuelve (h, l, s)
    nr, ng, nb = colorsys.hls_to_rgb(hue, lightness, sat)
    return "#{:02X}{:02X}{:02X}".format(round(nr * 255), round(ng * 255), round(nb * 255))


def palette_from_scheme(scheme):
    """Devuelve la paleta oscura base, idéntica a matugen.py dark.
    El swap y el tint se hacen en get() para no interferir con generic_adjust."""
    def tone_hex(palette, tone_val):
        return argb_to_hex(palette.tone(tone_val))

    source_chroma = scheme.source_color_hct.chroma

    p = TonalPalette.from_hue_and_chroma(scheme.primary_palette.hue, max(scheme.primary_palette.chroma, source_chroma))
    s = TonalPalette.from_hue_and_chroma(scheme.secondary_palette.hue, max(scheme.secondary_palette.chroma, source_chroma * 0.6))
    t = TonalPalette.from_hue_and_chroma(scheme.tertiary_palette.hue, max(scheme.tertiary_palette.chroma, source_chroma * 0.8))

    n  = scheme.neutral_palette
    nv = scheme.neutral_variant_palette
    e  = scheme.error_palette

    return [
        tone_hex(n,   8),   # 0  bg (muy oscuro / casi negro)
        tone_hex(p,  60),   # 1  primary (acento vibrante)
        tone_hex(s,  60),   # 2  secondary
        tone_hex(t,  60),   # 3  tertiary
        tone_hex(p,  45),   # 4  primary container
        tone_hex(s,  45),   # 5  secondary container
        tone_hex(t,  45),   # 6  tertiary container
        tone_hex(nv, 80),   # 7  fg sutil (gris claro)
        tone_hex(n,  20),   # 8  bg brillante / gris medio oscuro
        tone_hex(p,  80),   # 9  primary brillante
        tone_hex(s,  80),   # 10 secondary brillante
        tone_hex(t,  80),   # 11 tertiary brillante
        tone_hex(p,  70),   # 12 primary container brillante
        tone_hex(e,  65),   # 13 error vibrante
        tone_hex(e,  45),   # 14 error container
        tone_hex(n,  95),   # 15 fg brillante (casi blanco)
    ]


def gen_palette(img):
    requested = os.environ.get("MATUGEN_SCHEME", "auto").lower()
    seed = seed_from_image(img)
    hct = Hct.from_int(seed)
    SchemeCls, used = pick_scheme(hct, requested)
    logging.info("matugenlight: scheme=%s chroma=%.1f hue=%.1f", used, hct.chroma, hct.hue)
    scheme = SchemeCls(hct, True, 0.0)
    return palette_from_scheme(scheme)


def get(img, light=False, **kwargs):
    """Punto de entrada de pywal.

    El parámetro light se ignora: este backend siempre produce paleta clara.
    El swap y el tint se aplican aquí, ANTES de generic_adjust, y se pasa
    light=False para que generic_adjust no vuelva a invertir los colores.
    """
    cols16 = kwargs.get("c16", False)

    dark = gen_palette(img)

    # ── Paso 1: swap de extremos ──────────────────────────────────────────
    cols = list(dark)
    cols[0],  cols[7]  = dark[7],  dark[0]   # negro ↔ gris claro
    cols[8],  cols[15] = dark[15], dark[8]   # gris medio ↔ blanco

    # ── Paso 2: color0 y color8 = color1 con luminosidad al 80 % ─────────
    # Mismo hue y saturación que el acento primario, pero muy claro.
    color1 = cols[1]
    cols[0] = at_lightness(color1, 0.80)
    cols[8] = at_lightness(color1, 0.80)

    # light=False: el swap ya está hecho, generic_adjust no debe tocarlo
    return _wal_colors.generic_adjust(cols, False, c16=cols16)
