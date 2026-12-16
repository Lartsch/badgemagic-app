#!/usr/bin/env python3
"""Generator for the custom animation (custom-fx) integration.

Produces three things from the sibling `custom-animations/` repo:
  1. test/fixtures/sprites/<id>.png     - golden spritesheet PNGs (all 68
                                          effects) read by the golden tests;
                                          NOT bundled into the app build.
  2. lib/badge_animation/custom/custom_fx_catalog.dart  (generated Dart catalog)
  3. test/fixtures/custom_fx_<id>.hex   - golden byte stream from the Python
                                          reference packer (lednamebadge.bitmap_img)
                                          used by the Dart byte-equality test

Usage:
    custom-animations/venv/bin/python scripts/gen_custom_fx.py

Notes:
  - The app generates every effect at runtime from `generatedFxRegistry`;
    the PNGs exist for tests only (regression goldens vs the ported code).
  - All 69 effects appear in the catalog; the 7 text-capable ones carry
    their Python defaults inside the fx_* generators themselves.
  - Golden fixtures are generated for GOLDEN_IDS below.
"""

import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CA = ROOT / "custom-animations"
SPRITES_DIR = ROOT / "test" / "fixtures" / "sprites"
CATALOG = ROOT / "packages" / "badge_fx" / "lib" / "custom_fx_catalog.dart"
FIXTURES = ROOT / "test" / "fixtures"

# Text-capable effects (sanity guard: their fx_* ports must carry the
# default text and clamp rules; archive only - they ARE in the catalog).
TEXT_CAPABLE_EXCLUDE = {
    "bounce",
    "glitch",
    "marquee",
    "sinescroll",
    "sparkle",
    "splitflap",
    "typewriter",
}

# Golden fixtures: effects verified byte-for-byte against the Python packer.
GOLDEN_IDS = ["nyan-cat", "plasma"]

# Manual display-name fixes for ids that humanizing gets wrong.
NAME_OVERRIDES = {
    "dna": "DNA",
    "ufo": "UFO",
}


def humanize(fx_id: str) -> str:
    if fx_id in NAME_OVERRIDES:
        return NAME_OVERRIDES[fx_id]
    s = fx_id.replace("-", " ")
    s = re.sub(r"(\d+)$", r" \1", s)  # pulse2 -> pulse 2
    return " ".join(w.capitalize() for w in s.split())


def parse_effects_with_categories(source: str):
    """Parse the EFFECTS dict preserving comment headers as categories."""
    start = source.index("EFFECTS = {")
    i = source.index("{", start)
    depth, j = 0, i
    while True:
        if source[j] == "{":
            depth += 1
        elif source[j] == "}":
            depth -= 1
            if depth == 0:
                break
        j += 1
    block = source[i + 1 : j]

    entry_re = re.compile(
        r'"([\w-]+)":\s*\(fx_\w+,\s*(\d+),\s*(True|False)(?:,\s*)?"([^"]*)"'
    )
    cat_re = re.compile(r"^\s*#\s*(.+?)\s*$", re.M)

    events = []  # (pos, kind, payload)
    for m in cat_re.finditer(block):
        events.append((m.start(), "cat", m.group(1)))
    for m in entry_re.finditer(block):
        events.append((m.start(), "fx",
            (m.group(1), int(m.group(2)), m.group(3) == "True", m.group(4))))

    out, category = [], "Effects"
    for _, kind, payload in sorted(events, key=lambda e: e[0]):
        if kind == "cat":
            name = payload.split(" (")[0].strip()  # strip "(hold the badge...)"
            if name and "=====" not in name:
                category = name
        else:
            fx_id, speed, is_text, desc = payload
            out.append(
                {
                    "id": fx_id,
                    "name": humanize(fx_id),
                    "speed": speed,
                    "text": is_text,
                    "desc": desc,
                    "category": category,
                }
            )
    return out


def main() -> int:
    sys.path.insert(0, str(CA))
    import led_badge  # noqa: E402  (guarded main, safe to import)

    source = (CA / "led_badge.py").read_text(encoding="utf-8")
    entries = parse_effects_with_categories(source)

    # Cross-check against the imported registry.
    assert len(entries) == len(led_badge.EFFECTS), (
        len(entries),
        len(led_badge.EFFECTS),
    )
    for e in entries:
        fn, speed, is_text, _desc = led_badge.EFFECTS[e["id"]]
        assert (e["speed"], e["text"]) == (speed, is_text), e["id"]

    # The txt flag only matters as a sanity guard - every one of the 69
    # effects is in the catalog now (the app generates them all).
    skipped_text = [e["id"] for e in entries if e["text"]]
    assert sorted(skipped_text) == sorted(TEXT_CAPABLE_EXCLUDE), skipped_text
    portrait = led_badge.PORTRAIT_FX
    for e in entries:
        e["portrait"] = e["id"] in portrait
        # Categories: orientation groups first (registry order kept), the
        # text-consuming effects in their own trailing group.
        if e["text"]:
            e["category"] = "Text effects"
        else:
            e["category"] = "Portrait" if e["id"] in portrait else "Landscape"
    entries = (
        [e for e in entries if e["category"] == "Landscape"]
        + [e for e in entries if e["category"] == "Portrait"]
        + [e for e in entries if e["category"] == "Text effects"]
    )

    # 1. golden spritesheets (test-only fixtures, never bundled) ------------
    if SPRITES_DIR.exists():
        shutil.rmtree(SPRITES_DIR)
    SPRITES_DIR.mkdir(parents=True)
    missing = []
    for e in entries:
        src = CA / "previews" / "png" / f"{e['id']}.png"
        if not src.exists():
            missing.append(e["id"])
            continue
        shutil.copyfile(src, SPRITES_DIR / f"{e['id']}.png")
    assert not missing, f"missing spritesheets: {missing}"

    # 2. Dart catalog --------------------------------------------------------
    def lit(s: str) -> str:
        return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"

    lines = [
        "// GENERATED FILE - do not edit by hand.",
        "//",
        "// Source of truth: custom-animations/led_badge.py (EFFECTS registry).",
        "// Regenerate with: custom-animations/venv/bin/python scripts/gen_custom_fx.py",
        "",
        "/// One custom animation from the ported `led_badge.py` EFFECTS",
        "/// registry (generated procedurally at runtime via",
        "/// `generatedFxRegistry` - no bundled assets).",
        "class CustomFx {",
        "  final String id;",
        "  final String name;",
        "  final int defaultSpeed;",
        "  final bool portrait;",
        "  final String category;",
        "  final bool text;",
        "  final String description;",
        "",
        "  const CustomFx({",
        "    required this.id,",
        "    required this.name,",
        "    required this.defaultSpeed,",
        "    required this.portrait,",
        "    required this.category,",
        "    required this.text,",
        "    required this.description,",
        "  });",
        "}",
        "",
        "/// All custom animations, in registry order (grouped by category).",
        "const List<CustomFx> customFxList = [",
    ]
    for e in entries:
        lines.append(
            "  CustomFx("
            f"id: {lit(e['id'])}, "
            f"name: {lit(e['name'])}, "
            f"defaultSpeed: {e['speed']}, "
            f"portrait: {'true' if e['portrait'] else 'false'}, "
            f"category: {lit(e['category'])}, "
            f"text: {'true' if e['text'] else 'false'}, "
            f"description: {lit(e['desc'])}"
            "),"
        )
    lines += [
        "];",
        "",
        "/// Lookup a custom animation by its stable id.",
        "CustomFx? customFxById(String id) {",
        "  for (final fx in customFxList) {",
        "    if (fx.id == id) return fx;",
        "  }",
        "  return null;",
        "}",
        "",
    ]
    CATALOG.parent.mkdir(parents=True, exist_ok=True)
    CATALOG.write_text("\n".join(lines) + "\n", encoding="utf-8")

    # 3. golden fixtures -----------------------------------------------------
    sys.path.insert(0, str(CA / "led-name-badge-ls32"))
    from lednamebadge import SimpleTextAndIcons  # noqa: E402

    FIXTURES.mkdir(parents=True, exist_ok=True)
    for gid in GOLDEN_IDS:
        png = CA / "previews" / "png" / f"{gid}.png"
        buf, cols = SimpleTextAndIcons.bitmap_img(str(png))
        hexs = buf.tobytes().hex() if hasattr(buf, "tobytes") else bytes(buf).hex()
        (FIXTURES / f"custom_fx_{gid}.hex").write_text(hexs + "\n", encoding="ascii")
        print(f"golden {gid}: {cols} byte-columns, {len(buf)} bytes")

    print(f"copied {len(entries)} goldens -> {SPRITES_DIR.relative_to(ROOT)}")
    print(f"catalog -> {CATALOG.relative_to(ROOT)} ({len(entries)} entries)")
    print(f"text-capable guard set: {sorted(skipped_text)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())