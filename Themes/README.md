# Themes: the shared kit
Icons, fonts, and tokens for all 14 looks. Every app reads the same files.

- `names.json`: every icon name and what it's for. All themes have all of them. `ownColors` keep their own colors even in a one-color theme. `aliases` turns the desktop's tool ids into these names.
- `<id>/theme.json`: tokens. The same keys in every theme. Sizes are points (px at 1x). Colors are `#RRGGBB` or `#RRGGBBAA`, alpha last.
- `pulse.color` and `pulse.grid` are a hex, or the name of a color in the scheme (then in `more.light` or `more.dark`). `null` means none. `old` is how strong the oldest part of the line is, 0 to 1. `glow` is a blur radius.
- `fonts` are family names. `system` and `system-mono` mean the platform's own. `fonts/fonts.json` gives each file its family, weight, PostScript name, and license. Files with a `folder` are the ones the apps already carry. `more.preferFonts` names a better font that some systems have: use it when it is there, never ship it.
- `phone` overrides only what it names. Everything else is as above.
- `<id>/icons/<name>.png`: 96x96. With `tint`, black with alpha, for the app to color.
- Pixel themes (`pixel` above 0): `<name>.png` is 32x32 and `<name>-s.png` 16x16, true pixels. Scale by whole numbers, no smoothing.
- Some themes have more: `<name>-on.png` is the chosen look (names in `more.on`), `<name>-dark.png` is for dark mode (`more.darkIcons`). Fall back to `<name>.png`.
- `<id>/art/`: other pictures a theme needs.

Pictures come from `Tools/themes/svg/<id>/`. Change an SVG, then run `python3 Tools/themes/build.py`, which also checks the kit.
