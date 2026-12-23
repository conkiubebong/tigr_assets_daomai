# tigr_assets_daomai

The first-party DaoMai asset sets as DaoMaiUI vector draw functions: 186 monochrome line icons that take the colour you pass, and 28 flat-colour emoji stickers that keep their own palette. Verified on Windows x64.

## Install

```sh
daomai install tigr_assets_daomai
```

Depends on `tigr_daomaiui`, for the paint API only.

## Quick start

```tigr
from daomaiui.render.raster import UiFramebuffer
from assets_daomai import assets_icon_on, assets_emoji_on

def main() -> None:
    fb = UiFramebuffer()
    fb.resize(64, 32)
    print(assets_icon_on(fb, "bell", 0, 0, 24, 0xFFE8EAED))
    print(assets_emoji_on(fb, "blossom-happy", 32, 0, 32))

main()
```

## Imports

| Import | Gives | Page |
|---|---|---|
| `assets_daomai` | draw functions for icons and emoji | [Drawing](assets_daomai/docs/drawing.md) |
| `assets_daomai` | name lists, lookups and counts | [Asset names](assets_daomai/docs/names.md) |

Full index, including how to regenerate and test the set: [assets_daomai/docs/README.md](assets_daomai/docs/README.md).

## Licence

Original first-party work (code and the bundled SVG art), dual-licensed under either [MIT](assets_daomai/LICENSE-MIT) or [Apache-2.0](assets_daomai/LICENSE-APACHE) at your option. The icon drawings were AI-generated; their names follow the Lucide naming.
