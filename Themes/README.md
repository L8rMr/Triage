# Themes: the shared kit
Icons, fonts, and tokens for all 14 looks. Every app reads the same files.

- `names.json`: every icon name and what it's for. All themes have all of them. `ownColors` keep their own colors even in a one-color theme. `aliases` turns the desktop's tool ids into these names.
- `<id>/theme.json`: tokens. The same keys in every theme. Sizes are points (px at 1x). Colors are `#RRGGBB` or `#RRGGBBAA`, alpha last.
- `pulse.color` and `pulse.grid` are a hex, or the name of a color in the scheme (then in `more.light` or `more.dark`). `null` means none. `more.pulseStates` says which color the line takes when Calm, Busy, and Working hard. `old` is how strong the oldest part of the line is, 0 to 1. `glow` is a blur radius.
- `fonts` are family names. `system` and `system-mono` mean the platform's own. `fonts/fonts.json` gives each file its family, weight, PostScript name, and license. Files with a `folder` are the ones the apps already carry. `more.preferFonts` names a better font that some systems have: use it when it is there, never ship it.
- `phone` overrides only what it names. Everything else is as above.
- `<id>/icons/<name>.png`: 96x96. With `tint`, black with alpha, for the app to color.
- Pixel themes (`pixel` above 0): `<name>.png` is 32x32 and `<name>-s.png` 16x16, true pixels. Draw the first at 32 points and the second at 16, or at whole multiples, with no smoothing. In Phosphor and Save Point the big one is the small one doubled, because those eras had one size. `pixel` is how many points one art pixel takes in that theme.
- Some themes have more: `<name>-on.png` is the chosen look (names in `more.on`), `<name>-dark.png` is for dark mode (`more.darkIcons`: a list of names, or `true` for every icon that has one). Fall back to `<name>.png`.
- `<id>/art/`: other pictures a theme needs. `kind-<name>.png` (Apple Pro, Windows 11, Linux) are color file pictures, for when the system has none to give. `phone-<name>.png` (Aqua) are white glyphs for the phone's tiles. Save Point has its people, frame, sky, and battle, at true size. Daybook has flowers (`more.flowers` says where each stem starts) and stickers.

Fonts: every file is open or drawn for Triage. Inter, Fira Sans, Mynerve, Zen Maru Gothic, M PLUS Rounded 1c, and M PLUS 1 Code hold the alphabets their packager publishes as separate files (Latin always; Cyrillic too, but for Mynerve and M PLUS 1 Code). The full Japanese files are 3.5 MB or more a weight. Fall back to the system font for anything a font lacks.

Pictures come from `Tools/themes/svg/<id>/`. Change an SVG, then run `python3 Tools/themes/build.py`, which also checks the kit.
