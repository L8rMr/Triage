# Android: building a skin
All 15 themes are registered already. Yours is `Android/app/src/main/java/com/alenlvovich/triage/ui/skins/<folder>/<Name>Skin.kt`, a class that extends `ClassicSkin("<id>")` and looks like today's app until you draw something.
**Stay in the theme's own folder.** `ui/skin/` and `feature/` are shared by all 14.
Folders: vitalos (Triage, done: the reference), classic (Triage Classic: Triage before the redesign; the starting class `ClassicSkin` is something else), apple, aqua, win95, xp, win11, mac1bit, gnome, ulm (id `braun`), phosphor, rpg, rig, daybook (design: planner), flip (design: y2k).

## The files
| File in ui/skin/ | What's in it |
|---|---|
| `Skin.kt` | the interface, and a small class for what each piece is told (`ButtonSpec`, `LevelSpec`, …) |
| `ClassicSkin.kt` | a working default for every member. Override only what your era drew differently. At its end: `TabWord`, `ComputerName`, `HeartWord`, `StatusPill`, `BannerRow`, `CoverBar`, ready to borrow |
| `ClassicPages.kt` | the default Home, Heart, Tools, and Free Up Space, to copy from |
| `ShellState.kt` | what a shell is given; `AlertsButton`, `HelpButton`, `PulseButton`, `rememberHeart()`, `rememberExtra(id)` |
| `Pieces.kt` | what pages call (`Button`, `Switch`, `AlertDialog`, …). They're named like Material's and pass on to your skin |
| `Kit.kt` | Themes/: tokens, icons, fonts, art |

## Colors, type, icons
- `override fun palette(dark: Boolean) = kit?.palette(dark) ?: super.palette(dark)` takes every color from your theme.json (`phone` overrides are already applied). Read them as `Triage.palette`: `bg card text secondary hint accent onAccent good heat warn onWarn stroke` (hairline on a card) `line` (on the page) `edge` (of a control) `track pick onPick side radius font`.
  Anything else: `kit?.color("bevelDark", dark)` finds it in `light`, `dark`, or `more`. Numbers: `kit?.metric("button", 44f)`, `kit?.size("h1", 28f)`. Lists and objects: `kit?.more`.
- `override fun type(p)` returns Material's `Typography`: `headlineLarge` page titles and Home's sentence, `headlineSmall/Medium` sheets, `titleLarge` dialogs, `titleMedium` headings, `bodyLarge` rows, `bodyMedium` and `bodySmall` second lines, `labelSmall` tabs. `kit?.font("body")` and `kit?.font("title")` give the families, and `Kit.family("Mynerve")` any other in Themes/fonts by its name. Sizes in sp, 12 the smallest. `number(p, size)` is the big readings.
- `override val iconsFromKit get() = true` draws every icon in the app from Themes/<id>/icons: screens already name them. Pixel themes scale by whole numbers on their own. Icons with their own colors (`"tint": false`) ignore the tint. In your code: `Icon(Icons.Filled.Folder, null, Modifier.size(24.dp), tint = …)`, or by kit name: `Icon(t.icon, null, name = "space", chosen = true)` (`chosen` uses `<name>-on.png`). Pictures: `Art("rpg", "art/hero.png", Modifier.size(64.dp), pixels = true)`.

## The pieces
| Member | Told | Must keep |
|---|---|---|
| `Backdrop` | content in a Box | fills the space, behind every page and full sheet |
| `surface(modifier, first, last)` | a card, or one row of a long card (only the ends rounded) | returns a Modifier; must clip or fill, never add padding |
| `Title(text, kind)` | Page, Sentence, or Sheet | `semantics { heading() }` |
| `Label(text)` | a group's name | heading too |
| `Group(title, card)` | a name and what's under it (Settings, tools, the AI question). `card` false: on the page itself | call `content` once |
| `Scrolled(at)` | around a page that scrolls: draw a scroll bar beside `content` if your era had one | call `content` once |
| `Monogram(name)` | an app without a picture: its first letter | |
| `LocalRowTitle` (provide it in `Frame`) | the type of a row's name in lists and Settings, when it isn't `bodyLarge` | |
| `PulseLook.pen`, `fade` | with `pixel`: ink on whole dots with a dithered comeback; without: the old line fades back in after the gap | |
| `code(style)` | the type for commands, paths, and keys | |
| `Divider`, `Icon`, `Spinner`, `Progress(fraction or null)`, `Empty(title, line)` | | |
| `Facts(rows)` | what Triage can see in an AI's request: a picture and a sentence each | |
| `Strip(h, modifier, open)` | the pulse and its word in one line, where Remote puts it | it opens Heart |
| `Need(NeedSpec)` | something that needs you: icon, tone, title, line, `act` (its button's word, or null), `main` | `run` on the button |
| `Level(LevelSpec)` | one reading: title, value, fraction, `stress` (0.6 warm, 0.75 strain), `mark`, `note` (who's behind it), `open` | the whole row presses |
| `Meter(MeterSpec)` | a bar; `mark` is where Triage speaks up; `color` overrides | color is never the only sign |
| `Note(text, act)` | what just happened, with Undo | |
| `Button(ButtonSpec)` | `kind`: Main, Soft, Other, Danger, Text, TextDanger. `big`: full width. `place`: Page, or Yes / No in a question | 48 dp to touch, enabled, pressed; set `LocalContentColor` for the content |
| `IconButton`, `Round(ActionSpec)` | Round is Home's four and the pinned tools | 48 dp |
| `Switch(on, enabled, change)`, `Check(state, …, tap)`, `Radio(on, …, tap)` | **`change` or `tap` null: the row around it is the control.** Then draw only: no click, no semantics | role and state when not null |
| `Choice(options, picked, enabled, pick)` | 2 to 4 side by side; `picked` is -1 for none | selectable, RadioButton role |
| `Chip(text, icon, on)` | `on` null: a button; else one of a set | |
| `Slider(SliderSpec)`, `Field(FieldSpec)`, `Search`, `Menu`, `MenuItem` | easiest: keep Material's and hand it your colors and shapes (see TriageSlider, TriageMenu) | |
| `Dialog(DialogSpec)` | `title`, `text`, `yes`, `no` are slots; call them where they go. Their buttons come to your `Button` with `place` Yes and No | cancel first, answer last; dismiss on Back. In a `Dialog(…)` of your own that fills the screen, set `decorFitsSystemWindows = false` and call `EveryEdge()` first, or Android stops it short of the gesture bar |
| `Sheet(close)`, `Cover(CoverSpec)` | Cover is a full page over the app (AI question, file picker): `leave` word or `back`, title, `actions`, `pulse`, `pad` | |
| `pulseInk(p, level)` | the line's color when Calm, Busy, and Working hard: `kit?.pulseState(level, p.dark) ?: super.pulseInk(p, level)` follows the kit | |
| `pulse(p, place, color)` | returns a `PulseLook`: `width old gap grid glow dot ring pixel dotOld base top speed ends on`. `on`: fade by mixing into this color instead of going see-through. `flow`: the pen stands still (`penInset` from the end) and the paper slides left, with `fill` under the line and `fine` paper. `ahead`: the last pass in one flat color. `halo`: a glow without a blur. `ticks`: a mark a second. Page = Home, Monitor = Heart, Small = everywhere else. `pixel = 2f` draws square dots, `dotOld` fades by dropping dots (one-bit) | never draw your own trace: the engine owns the beats |
| `deck(p)` | Remote's keys and pad in the shell. `face` and `well` draw a key and the pad yourself (a bevel), `words` is the type on keys, `keyEdge` a line around each | in full screen it's always dark |
| `Frame(content)` | around the whole app, for your own CompositionLocals | call content once |

Signatures have no default values (Compose can't override those); copy the line from `Skin.kt`.

## The shell
`Shell(s: ShellState, page)`: draw the frame and call `page()` **once**, in a Box with `Modifier.weight(1f)`. Start with `if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }`. Navigation is done: `s.go(tab)`, `s.back?.invoke()`, `s.openAlerts()`, `s.openHeart()`; the system's Back and TalkBack work without you.
- `s.tabs` (Home, Files, Remote, Tools, Settings, this order, always all five; empty when it's only the phone's files), `s.here` (the tab page showing, null on a page from one), `s.under` (the tab to light), `s.title`, `s.about` (whose page), `s.actions` (the page's own buttons: call in a Row).
- `s.computer` → `ComputerName(it)`, or your own: `Row(Modifier.then(c.swipe).clickable(onClick = c.open))` with `c.name`, `c.up`, and `c.said` for TalkBack. Null when there's none. `AlertsButton(s) { your icon }` and `HelpButton(s) { your icon }` on every tab.
- The pulse on every page: `if (!s.pulseInPage) PulseButton(s.heart, Modifier.fillMaxWidth().height(36.dp), open = s.openHeart)` with `HeartWord(s.heart)`.
- `override val titlesInShell get() = true` if you write "Tools" and "Settings" yourself. Then a page's `PageTitle` draws nothing.
- Also show `s.status` (`StatusPill`) and `s.banner` (`BannerRow`), and don't cover the page's bottom when `s.pinned`.
- Insets: `statusBarsPadding()` on the top bar, the tab bar above `WindowInsets.navigationBars`, `.consumeWindowInsets(WindowInsets.navigationBars)` on the page's Box when a tab bar is under it, `.imePadding()` on the column, and no tab bar while `WindowInsets.isImeVisible`.
- Wide (600 dp and up, `BoxWithConstraints`): put the five down the side. Read `maxWidth` into a `val` before you open a Row or Column.

## Home, Heart, Tools, and Free Up Space
`Home(s: HomeState)`: `greeting`, `sentence`, `needs`, `heart`, `actions` (four), `levels`, `offline`, `vitals`, `glance`, `shows("heart")`, `openHeart`, `openApps("cpu")`, `openTool("space")`. You own the scrolling. Keep, somewhere: `HomeNotes(s)` under the sentence, every need, the pulse, the four actions, the levels, and `HomeMore(s) { your heading }` for the day's tiles.
`Heart(s: HeartState)`, `Tools(s: ToolsState)`, and `Space(s: SpaceState)` work the same. Wrap each tool in `ToolButton(s, t, Modifier, shape) { inside }` so its long press works. Use `SpaceGroupRow`, `SpaceTrashRow`, `SpaceFoot`, and `SpacePull`, or draw your own from `s.groups`, `s.tick(g)`, `s.unfold(g)`, and `s.clear()` (it asks first).

## Taking over any other page
```kotlin
@Composable override fun Page(route: String, page: @Composable () -> Unit) = when {
    route == "help" -> MyHandbook()                 // instead of
    route.startsWith("tool/") -> MyPaper { page() } // around
    else -> page()
}
```
Routes: home heart files remote tools settings help apps alerts widgets connection-log folder pdf clips space, and `tool/<id>` with the ids in `allTools`. Prefer wrapping. If you replace a page, everything it did must still be there.

## Extras
```kotlin
override val extras get() = listOf(Extra("tear", "Tear Off a Strip", "Save the last day's pulse as a picture."))
```
Settings › Appearance › Extras gets its switch by itself, kept per id, on unless you pass `first = false`. In any composable: `if (rememberExtra("tear")) …`. Ids are shared by all skins, so start yours with your theme's id if the word is common. `"feel"` (hold the pulse to feel it) is built into `PulseButton`: list `Extra("feel", …)` as TriageSkin does and it works. Never the only way to do something, no permission, nothing running when it's off.

## A small complete skin
```kotlin
package com.alenlvovich.triage.ui.skins.gnome

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.ClassicSkin
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

class GnomeSkin : ClassicSkin("gnome") {
    override val iconsFromKit get() = true
    override fun palette(dark: Boolean) = kit?.palette(dark) ?: super.palette(dark)
    override fun pulse(p: Palette, place: PulsePlace, color: Color) = PulseLook(color, width = 2f, old = 0.3f)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val p = Triage.palette; val r = p.radius.dp
        val shape = RoundedCornerShape(if (first) r else 0.dp, if (first) r else 0.dp, if (last) r else 0.dp, if (last) r else 0.dp)
        return modifier.clip(shape).background(p.card).border(1.dp, p.stroke, shape)
    }

    @Composable
    override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
        if (b.kind != ButtonKind.Main) return super.Button(b, modifier, content)
        val p = Triage.palette
        androidx.compose.material3.Button(b.onClick, modifier.heightIn(min = 48.dp), b.enabled, shape = RoundedCornerShape(8.dp),
            colors = ButtonDefaults.buttonColors(containerColor = p.accent, contentColor = p.onAccent), content = content)
    }
}
```
A bigger skin splits up: `XSkin.kt` (the class, one line each), `XShell.kt`, `XControls.kt`, `XPages.kt`, as `ui/skins/vitalos` does.

## Before you finish
Look at every page in light, dark, large text, and on a tablet. Unit tests and lint must pass.

Traps: `StateFlow.value` inside a composable fails lint (`collectAsState()`). `maxWidth` can't be read inside a nested Row or Column. A composable that returns a Modifier needs `@Composable`. Don't hold a color outside a composable: light, dark, and people's own colors change it (Settings › Appearance › Colors: use `MaterialTheme.colorScheme.primary` and `error` for filled buttons and switches so their choice shows).
