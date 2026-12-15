# Development

These steps need a clone of the repository: `tools/` and `tests/` are not part of the installed module.

## Regenerating the drawing code

The original SVGs are in `assets_daomai/resources/`. `tools/svg_to_tigr.ps1` reads them and rewrites `assets_daomai/_icons.tg` and `assets_daomai/_emoji.tg`. Do not edit those two files by hand.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\svg_to_tigr.ps1
```

- Icons are every `*.svg` in `resources/icons/`, named after the file.
- Emoji are the entries of `resources/emoji/manifest.json`, in that order.

The converter reads only the SVG subset that the two sets use:

| Set | Elements drawn |
|---|---|
| Icons | `<path>`, `<circle>`, `<rect>` (with `rx`), all as strokes in the caller's colour |
| Emoji | `<path>`, `<circle>`, `<ellipse>` (with `rotate`), `<rect>` (with `rx`), with their own fill and stroke colours |

Paths may use `M L H V Q T C S A Z`, absolute or relative, and one group `translate` / `scale` transform is applied. **Other elements are skipped without a message**, so check the result when you add an asset. Curves are flattened to 10 segments per quadratic, 12 per cubic, 44 per ellipse and one per 15 degrees of arc.

The module test expects 186 icons and 28 emoji; update those numbers when you add or remove an asset.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1 -Daomai <path to daomai.exe> -DaoMaiUI <path to the tigr_daomaiui repository>
```

The test draws every icon and emoji off-screen and checks that each one leaves some ink and stays inside its box. It also checks that an icon takes the tint colour, that the `error` emoji keeps its red and white, and that an unknown name draws nothing. It writes a contact sheet of the whole set, `assets_contact_sheet.ppm`, for visual review; the script prints where.
