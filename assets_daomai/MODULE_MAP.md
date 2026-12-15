# Module map

## Capabilities

Distribution `tigr_assets_daomai` exposes `import assets_daomai`: the
project's first-party DaoMai asset sets as DaoMaiUI vector draw functions.

| Capability | Public API | Verified targets |
| --- | --- | --- |
| Draw a tintable line icon (186) onto a DuiPainter | `assets_icon_draw(pt, pix, name, x, y, size, color) -> bool` | windows-x64 |
| Draw a line icon onto a UiFramebuffer | `assets_icon_on(fb, name, x, y, size, color) -> bool` | windows-x64 |
| Draw a flat-colour emoji (28) onto a DuiPainter | `assets_emoji_draw(pt, pix, name, x, y, size) -> bool` | windows-x64 |
| Draw an emoji onto a UiFramebuffer | `assets_emoji_on(fb, name, x, y, size) -> bool` | windows-x64 |
| List / query names | `assets_icon_names()`, `assets_emoji_names()`, `assets_icon_has(name)`, `assets_emoji_has(name)`, `assets_icon_count()`, `assets_emoji_count()` | windows-x64 |

Coordinates and `size` are device pixels; the asset is scaled into a
`size` x `size` box at `(x, y)`. Colours are `0xAARRGGBB`. Icons use the
passed colour for every stroke (the SVG `currentColor`); emoji keep their own
flat palette. Unknown names return `False` and draw nothing.

## Source ownership

- `assets_daomai/__init__.tg` — public API.
- `assets_daomai/_render.tg` — runtime helpers: scale stored viewBox-unit
  geometry to device 24.8 and call the DaoMaiUI painter (polyline, polygon,
  circle, rounded-rect, strokes).
- `assets_daomai/_icons.tg` — **generated**: one `_ic_<name>` drawer per icon
  + `_icon_paint` dispatch + `_icon_names`.
- `assets_daomai/_emoji.tg` — **generated**: one `_em_<name>` drawer per emoji
  + `_emoji_paint` dispatch + `_emoji_names`.
- `assets_daomai/resources/{icons,emoji}/*.svg` — the original first-party
  SVGs (regeneration source).
- `tools/svg_to_tigr.ps1` — build-time SVG -> Tigr converter.

The generated files parse only a small SVG subset: `<path>` with
`M L H V Q T C S A Z` (absolute + relative), `<circle>`, `<ellipse>`
(including a `rotate` transform), `<rect>` (with `rx`), and a group
`translate`/`scale` transform. Curves and arcs are flattened to line segments
(approximation: ~10 segments per quadratic, 12 per cubic, 44 per ellipse,
one per ~15 degrees of arc); ellipses are drawn as filled polygons.

## Dependencies

- `tigr_daomaiui` (`import daomaiui`) — paint API: `DuiPainter`,
  `UiFramebuffer`, `dui_paint_polyline` / `_polygon` / `_circle` /
  `_circle_stroke` / `_rrect` / `_rrect_stroke`.
