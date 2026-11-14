"""Pywal backend that replicates end-4 dots-hyprland color generation.

Uses Python lib `materialyoucolor` directly (not the matugen CLI). The
default scheme is "auto": pick neutral when the seed color has low chroma,
otherwise vibrant — the same heuristic end-4 calls Smart/Auto.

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
    from materialyoucolor.dynamiccolor.material_dynamic_colors import (
        MaterialDynamicColors,
    )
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
    logging.error("matugen backend needs python-materialyoucolor: %s", err)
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
    # By default, use SchemeVibrant (Vibrant)!
    return SchemeVibrant, "vibrant"


def palette_from_scheme(scheme, mode="dark"):
    """Extract vibrant tones directly from the tonal palettes of the dynamic scheme."""
    is_dark = (mode == "dark")
    
    def tone_hex(palette, tone_val):
        return argb_to_hex(palette.tone(tone_val))
        
    source_chroma = scheme.source_color_hct.chroma
    
    # Boost chroma of palettes if the source seed has high chroma, removing any pastel/chroma limit!
    p = TonalPalette.from_hue_and_chroma(scheme.primary_palette.hue, max(scheme.primary_palette.chroma, source_chroma))
    s = TonalPalette.from_hue_and_chroma(scheme.secondary_palette.hue, max(scheme.secondary_palette.chroma, source_chroma * 0.6))
    t = TonalPalette.from_hue_and_chroma(scheme.tertiary_palette.hue, max(scheme.tertiary_palette.chroma, source_chroma * 0.8))
    
    n = scheme.neutral_palette
    nv = scheme.neutral_variant_palette
    e = scheme.error_palette

    if is_dark:
        return [
            tone_hex(n, 8),                  # 0  bg (very dark gray/black)
            tone_hex(p, 60),                 # 1  primary (vibrant accent)
            tone_hex(s, 60),                 # 2  secondary (vibrant accent)
            tone_hex(t, 60),                 # 3  tertiary (vibrant accent)
            tone_hex(p, 45),                 # 4  primary container (vibrant accent 4)
            tone_hex(s, 45),                 # 5  secondary container (vibrant accent 5)
            tone_hex(t, 45),                 # 6  tertiary container (vibrant accent 6)
            tone_hex(nv, 80),                # 7  foreground/subtle (light gray)
            tone_hex(n, 20),                 # 8  bright bg / mid gray
            tone_hex(p, 80),                 # 9  bright primary (lighter/pastel accent)
            tone_hex(s, 80),                 # 10 bright secondary
            tone_hex(t, 80),                 # 11 bright tertiary
            tone_hex(p, 70),                 # 12 bright primary container
            tone_hex(e, 65),                 # 13 error (vibrant red)
            tone_hex(e, 45),                 # 14 error container
            tone_hex(n, 95),                 # 15 bright fg (almost white)
        ]
    else:
        return [
            tone_hex(n, 96),                 # 0  bg (very light)
            tone_hex(p, 40),                 # 1  primary (dark vibrant accent)
            tone_hex(s, 40),                 # 2  secondary
            tone_hex(t, 40),                 # 3  tertiary
            tone_hex(p, 55),                 # 4  primary container
            tone_hex(s, 55),                 # 5  secondary container
            tone_hex(t, 55),                 # 6  tertiary container
            tone_hex(nv, 30),                # 7  foreground/subtle (dark gray)
            tone_hex(n, 85),                 # 8  bright bg / light gray
            tone_hex(p, 30),                 # 9  bright primary (darker accent)
            tone_hex(s, 30),                 # 10 bright secondary
            tone_hex(t, 30),                 # 11 bright tertiary
            tone_hex(p, 45),                 # 12 bright primary container
            tone_hex(e, 40),                 # 13 error
            tone_hex(e, 55),                 # 14 error container
            tone_hex(n, 10),                 # 15 bright fg (almost black)
        ]


def gen_palette(img, mode="dark"):
    requested = os.environ.get("MATUGEN_SCHEME", "auto").lower()
    seed = seed_from_image(img)
    hct = Hct.from_int(seed)
    SchemeCls, used = pick_scheme(hct, requested)
    logging.info("matugen: scheme=%s chroma=%.1f hue=%.1f", used, hct.chroma, hct.hue)
    scheme = SchemeCls(hct, mode == "dark", 0.0)
    return palette_from_scheme(scheme, mode)


def adjust(cols, light, **kwargs):
    cols16 = kwargs.get("c16", False)
    return _wal_colors.generic_adjust(cols, light, c16=cols16)


def get(img, light=False, **kwargs):
    cols16 = kwargs.get("c16", False)
    mode = "light" if light else "dark"
    cols = gen_palette(img, mode=mode)
    return adjust(cols, light, c16=cols16)
