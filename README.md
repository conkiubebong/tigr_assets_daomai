# tigr-assets-daomai

The project's own first-party **DaoMai** asset sets, turned into DaoMaiUI
vector draw functions:

- **186 monochrome line icons** (SVG viewBox `0 0 24 24`, single-stroke).
  They are **tintable**: every stroke is drawn in the colour you pass, so one
  set adapts to any theme.
- **28 flat-colour emoji stickers** (SVG viewBox `0 0 128 128`). They keep
  their own palette.

Every asset is drawn with DaoMaiUI's stable anti-aliased painter (polylines,
polygons, circles, rounded rectangles). Bezier curves (`Q`/`C`/`T`/`S`),
elliptical arcs (`A`) and ellipses are tessellated to short line segments at
build time, so there is no per-frame curve maths. The art is scalable vector
output, not bitmaps.

## Install

```sh
daomai install tigr-assets-daomai
```

Depends on **tigr-daomaiui** (`import daomaiui`) for the paint API only.

## Import

```python
from assets_daomai import assets_icon_draw, assets_emoji_draw
from assets_daomai import assets_icon_on, assets_emoji_on
from assets_daomai import assets_icon_names, assets_emoji_names
from assets_daomai import assets_icon_has, assets_emoji_has
from assets_daomai import assets_icon_count, assets_emoji_count
```

## Use

Coordinates `x`, `y` and `size` are device **pixels**: the asset is scaled into
a `size` x `size` box with its top-left at `(x, y)`. Colours are `0xAARRGGBB`.

Onto a `UiFramebuffer` (the `*_on` helpers read `fb.paint` / `fb.pix`):

```python
assets_icon_on(fb, "bell", x, y, 24, ui_text_colour)   # tinted line icon
assets_emoji_on(fb, "blossom-happy", x, y, 32)          # keeps its palette
```

Inside a custom-painted widget that already has a `DuiPainter` and pixel list:

```python
assets_icon_draw(pt, pix, "database", x, y, 24, colour)
assets_emoji_draw(pt, pix, "error", x, y, 32)
```

Both draw functions return `False` for an unknown name (and draw nothing).
`assets_icon_names()` / `assets_emoji_names()` list every available name.

## Regenerating from source

The original SVGs live under `assets_daomai/resources/` so the set stays
regenerable. `tools/svg_to_tigr.ps1` parses them and (re)writes the generated
`assets_daomai/_icons.tg` and `assets_daomai/_emoji.tg`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\svg_to_tigr.ps1
```

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1
```

Renders every icon and emoji offscreen, checks each leaves non-empty ink inside
its box, verifies icon tinting and emoji palette, and writes a contact sheet
(`assets_contact_sheet.ppm`) for visual review.

## License

Original first-party work (code and the bundled SVG art), dual-licensed under
either [MIT](assets_daomai/LICENSE-MIT) or
[Apache-2.0](assets_daomai/LICENSE-APACHE) at your option.
