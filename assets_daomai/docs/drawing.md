# Drawing icons and emoji

## Install

```sh
daomai install tigr-assets-daomai
```

The module depends on `tigr-daomaiui` (`import daomaiui`), and uses only its paint API.

## Coordinates and colours

- `x`, `y` and `size` are device pixels. The asset is scaled into a `size` x `size` box with its top-left corner at `(x, y)`.
- Colours are `0xAARRGGBB`.
- An icon uses the colour you pass for every stroke, so one set adapts to any theme.
- An emoji takes no colour argument.

## Draw on a UiFramebuffer

`assets_icon_on` and `assets_emoji_on` take the framebuffer directly. This program draws one of each into an off-screen buffer and saves it as `drawing.ppm`:

```tigr
import fs
from daomaiui.render.raster import UiFramebuffer, dui_fb_to_ppm
from assets_daomai import assets_icon_on, assets_emoji_on

def main() -> None:
    fb = UiFramebuffer()
    fb.resize(96, 48)
    i = 0
    while i < fb.w * fb.h:
        fb.pix[i] = 0xFF101014
        i += 1
    print(assets_icon_on(fb, "bell", 8, 8, 32, 0xFFE8EAED))
    print(assets_emoji_on(fb, "blossom-happy", 56, 8, 32))
    fs.write_text("drawing.ppm", dui_fb_to_ppm(fb))

main()
```

## Draw with a DuiPainter

Inside a custom-painted widget that already has a `DuiPainter` and a pixel list, use `assets_icon_draw` and `assets_emoji_draw`. The painter must already be aimed at that pixel list; a `UiFramebuffer` provides such a pair as `fb.paint` and `fb.pix`:

```tigr
from daomaiui.render.raster import UiFramebuffer
from assets_daomai import assets_icon_draw, assets_emoji_draw

def main() -> None:
    fb = UiFramebuffer()
    fb.resize(64, 32)
    print(assets_icon_draw(fb.paint, fb.pix, "database", 0, 0, 24, 0xFF4C9AFF))
    print(assets_emoji_draw(fb.paint, fb.pix, "error", 32, 0, 32))

main()
```

## Unknown names

Both kinds of draw call return `False` for an unknown name and draw nothing. You can check a name first, and list what is available (see [Asset names](names.md)):

```tigr
from assets_daomai import assets_icon_has, assets_emoji_has
from assets_daomai import assets_icon_names, assets_emoji_names
from assets_daomai import assets_icon_count, assets_emoji_count

def main() -> None:
    print(assets_icon_has("bell"))          # True
    print(assets_emoji_has("not-an-emoji")) # False
    print(assets_icon_count())              # 186
    print(assets_emoji_count())             # 28
    icons = assets_icon_names()
    emoji = assets_emoji_names()
    print(icons[0])                         # accessibility
    print(emoji[0])                         # online

main()
```

## How the shapes are drawn

Everything is drawn with DaoMaiUI's anti-aliased painter (polylines, polygons, circles and rounded rectangles). Bezier curves, elliptical arcs and ellipses were already converted to short line segments when the drawing code was [generated](development.md#regenerating-the-drawing-code), so no curve maths runs while drawing. The assets are vector drawing code, not bitmaps.
