# GL.UI reference

A small, themeable widget library with fluent (chainable) setters and stack/row layouts. Users: `Classes/RollerUI.lua`, `Classes/MasterLooterUI.lua`, `Classes/Profiler.lua`, `Interface/GDKP/Bidder.lua`, `Interface/GDKP/Auctioneer.lua`, `Interface/GDKP/BidderQueue.lua`, `Interface/GDKP/MultiAuction/*`, `Interface/GroupVersionCheck.lua`, `Interface/GearOverview.lua`, `Interface/BagInspector.lua`, `Interface/BonusFeatures.lua`, `Interface/GDKP/Overview.lua`, `Interface/GDKP/LedgerList.lua`, `Interface/GDKP/ImportPrices.lua`, `Interface/GDKP/Distribute/*`, `Interface/GDKP/GoldTrades/Overview.lua`, `Interface/Award/Award.lua`, `Interface/Award/Overview.lua`, `Interface/Award/Export.lua`, `Interface/Dialogs/AwardDialog.lua`, `Interface/TradeTime/Overview.lua`, `Interface/TMB/*`, `Interface/Importer.lua`, `Interface/LootPriority/Editor.lua`, `Interface/Dialogs/*`, `Interface/BoostedRolls/*`, `Interface/PlusOnes/*`, `Interface/TextImporter.lua`, `Interface/TextExport.lua`, `Interface/Tests/Window.lua`, `Interface/Locale.lua`, `Interface/Settings/Window.lua`, `Interface/Settings/Rows.lua`, `Interface/Settings/Pages/*`, `Interface/GargulMasterLoot/*` (except `UnitMenu.lua`), `Interface/ItemPicker.lua` (suggestions and item database progress bar, `Theme.ItemSearch` on the `Menu` surface) with `Classes/ItemDataManager.lua`'s setup dialog.

## Files and load order

Loaded from `Gargul.toc` in this order (dependencies first), add new widgets to that block:

| File | Holds |
| --- | --- |
| `UI/UI.lua` | `GL.UI`, value helpers, the `Widget` base mixin, fonts, rounded surfaces, icon masks, tooltips, position saving |
| `UI/Theme.lua` | Theme registry: `registerTheme`, `activateTheme`, `theme`, color helpers |
| `UI/Themes/<Name>.lua` | One theme each, tokens + component styles |
| `UI/Layout.lua` | `UI.Stack`, `UI.Row`, `UI.Spacer`, batched layout |
| `UI/Widgets/*.lua` | `Text`, `Button`, `Checkbox`, `Input`, `Select`, `Tabs`, `Slider`, `ColorSwatch`, `Chip`, `Help`, `EditTable`, `Card`, `ItemIcon`, `ProgressBar`, `ScrollBar`, `List`, `TextArea`, `Scroll`, `Toast`, `Alert`, `Menu`, `Window`, `Dialog`, `GearPanel`, `PlayerGrid`, `SidePanel` |

## Widget basics

Every widget is a real frame or font string with mixins copied on by `UI:adopt(Object, Parent, Mixin)`. Adopting:
- registers it in the weak `UI.Widgets`, so a theme switch calls its `applyStyle(Theme)`;
- adds it to `Parent`'s layout when `Parent` is a container.

Shared chainable methods (`UI.Widget`):

| Method | Notes |
| --- | --- |
| `point(point, [Relative, relativePoint], x, y)` | Offsets may be space keys: `:point("TOPLEFT", "md", "-md")` |
| `size(w, h)` / `width(w)` / `height(h)` | Fixed size, the layout respects it |
| `shown(bool)` | Hidden children take no room in a layout |
| `grow(bool, basis)` | Take the leftover room; growers shrink too when room runs out. `basis 0` = equally wide siblings |
| `alignSelf("start"\|"center"\|"end"\|"stretch")` | Overrides the container's `align` |
| `tooltip(content)` | String, list of lines (first is the title) or `function (Owner, Tooltip)`. Enables mouse scripts |
| `onClick` / `onEnter` / `onLeave` | Handlers get the widget first |
| `restyle()` / `invalidate()` / `naturalSize()` | Reapply theme / relayout / size the layout uses |
| `pinTheme(name)` | Draw this widget and everything in it in one theme, whatever theme is active (theme previews). Pin before adding children |

Value helpers: `UI:space(key)`, `UI:color(keyOrRGBA)`, `UI:classColor(class)`, `UI:qualityColor(quality)`, `UI:rgba("RRGGBB", a)`, `UI:fade(Color, a)`, `UI:hex(Color)` (for `|c` codes), `UI:itemIcon(link)`, `UI:itemSummary(Details)` ("Head  ·  Plate  ·  Item level 76" from `GL:onItemLoadDo` details), `UI:importedText(importedAt, updatedAt?)` ("Imported on ... at ...", dates in the accent color).

Building blocks for new widgets: `UI:applyFont(FontString, "regular"|"bold"|"glyph", sizeKey)`, `UI:refreshFont(FontString)` (against text that stays blank after a cold start; `Widget:refreshFontSoon()` runs the widget's own `refreshFont` again a frame later, call it after `applyFont` and on show, `OnShow` alone misses widgets made in a visible window), `UI:surface(Parent, radiusKey, { noRing, ringLayer, subLevel, Insets })` (rounded fill + ring, `ringLayer = "OVERLAY"` for a ring around an icon so the icon can't cover it, `:shape(radiusKey, textureSet)`, `:colors(fill, ring)`), `UI:rounded(...)` (sets `.radiusKey`/`.textureSet`, then `:apply()`), `UI:maskIcon(Owner, Texture)`, `UI:showTooltip`, `UI:itemTooltip(Owner, itemLink, note, noteColor)`, `UI:plainItemTooltip(Owner, itemLink, note, noteColor)` (never compares with equipped items, `note` adds a line below the item), `UI:comparedItemTooltip(Owner, itemLink, comparedLink, note, noteColor)` (an item with another item next to it), `UI:wornItemTooltip(Owner, itemLink, slot)` (a roller's worn item, compared with the item being rolled off when that fits the slot), `UI:hideTooltip(Owner)`, `UI:savePosition`/`UI:restorePosition(Frame, identifier)`.

## Widgets

| Constructor | Main methods |
| --- | --- |
| `UI.Text(Parent)` | `text`, `getText`, `size`, `font`, `color`, `themeColor(group, key)` (a `quality`/`class`/`roll` or component color, e.g. `("GDKP", "owed")`, that follows theme switches; `color(Style.x)` keeps the old theme's color outside `applyStyle` and row fillers), `justify`, `fitHeight` / `wrap` (the same: wraps and grows its height with the lines, needs a fixed width, a parent Stack or `grow` in a Row; a Stack that grows in a Row works too), `wrappedHeight` (for layouts that need the number, e.g. to cap it), `tooltipWhenCut` (shows the full text on hover when it's cut off with an ellipsis, dragging it moves the window, don't put it on top of something clickable), `linkTooltips` (hovering an item link shows its tooltip, never compared with equipped items, clicking works like a chat link; dialog questions have it on). Font string, no word wrap by default |
| `UI.Button(Parent, globalName?)` | `text`, `getText`, `variant("default"\|"primary"\|"ghost"\|"outline"\|"link"\|"handle")` (`handle` with the `menu` glyph is something to drag by), `enabled`, `enableOnHover`, `glyph("close"\|"menu"\|"minimize"\|"restore"\|"plus"\|"minus"\|"settings"\|"undo")` (settings and undo are textures, `settingsTexture`/`undoTexture`/`glyphTextureSize`; plus, minus, minimize and menu are drawn bars sized by `glyphLength`/`glyphThickness`/`glyphGap`, rounded to whole screen pixels with `UI:pixel(Frame)` because thinner bars disappear on some spots). Labels truncate with an ellipsis and then show in full on hover (unless the button has its own `tooltip`). Text buttons are `default` or `primary` (Blizzard draws both with the game's panel button art, so they match side by side); `ghost` and `outline` are for small glyph buttons only (title bar controls, +/-) |
| `UI.Checkbox(Parent, globalName?)` | `checked`, `isChecked`, `text` (optional label), `enabled`, `onChange(fn(Checkbox, checked))` |
| `UI.Input(Parent, globalName?)` | Single line text box: `text`, `getText`, `placeholder`, `onSubmit(fn(Input, text))` (enter), `onChange(fn(Input, text))` (typing and pasting, not `text()`; only hook the `EditBox`'s `OnTextChanged` when `text()` has to count too, e.g. a search box that gets cleared), `onBlur(fn(Input))`, `blurOnClickAway(...)` (clicking anywhere else, except those widgets, takes the focus so `onBlur` can save; the game only does that for another text box. Happens when the mouse button is released, after the click did its work. Pass a list whose rows move when it saves, its own handlers have to save. Not for boxes that take shift-clicked items), `focus`, `clearFocus`, `enabled`, `invalid(bool)` (red border), `resolveItemIDs(fn(itemLink))` (a typed item ID becomes its item after a pause or on enter, `itemID()` is the ID while only a number is typed), `hasFocus` (field). No limit on the length, set one with `EditBox:SetMaxLetters`. `globalName` names the inner `EditBox`. Use `onSubmit`, `onEnter` is the hover handler |
| `UI.Select(Parent)` | Dropdown: `options({ { value, text, }, })` (can be set again at any time, also while it's open), `value`, `getValue`, `onChange(fn(Select, value))`, `enabled`. More options than `Theme.Select.maxItems` scroll in a pooled list. `multiple(emptyText)` lets the player pick several: `value`, `getValue` and `onChange` then use a set (`{ [value] = true, }`), the menu stays open and never scrolls. A label that doesn't fit shows in full on hover, also while the menu is open. Sizes itself outside a container, e.g. in a list row |
| `UI.Tabs(Parent)` | Buttons to switch between views or filters, `Theme.Tabs` has the button variants (`selected` and `default`): `options({ { value, text, }, })` (set again to change a text, e.g. a count), `value`, `getValue`, `onChange(fn(Tabs, value))`, `fill()` (equally wide, fills the row), `enabled(bool)` (all of them), `tab(value)` (one button, to hide or disable it). Don't build your own row of `primary`/`default` buttons |
| `UI.ScrollBar(Parent)` | The draggable bar of `List`, `TextArea` and `Scroll`, only needed for a new scrolling widget: `update(visible, total, position)` (hides when everything fits), `onScroll(fn(ScrollBar, position))`, position is 0 to 1. `UI:scrollBarWidth()` is the room to keep free. Style: `Theme.ScrollBar` |
| `UI.Slider(Parent)` | `range(min, max, step)`, `value`, `getValue`, `format(fn(value))` (the text on the right, e.g. "15s" or "120%"), `onChange(fn(Slider, value))` (while dragging), `onRelease(fn(Slider, value))` (for changes too heavy to apply while dragging), `enabled`, `isDragging` (field) |
| `UI.ColorSwatch(Parent)` | A color the player changes with the game's color picker, opened next to it: `value("RRGGBB")`, `getValue`, `onChange(fn(ColorSwatch, hex))` (while picking, and with the old color on cancel). `UI:savedColor(value)` parses a saved or shared color, nil when it's invalid |
| `UI.Scroll(Parent)` | A scrolling area: add widgets to `Scroll.Content` (a Stack that follows the width). Give it a `height`. `scrollTo`, `scrollBy`, `scrollToTop`, `reveal(Child)` (scrolls a child near the top), `range`, `offset`. Style: `Theme.Scroll` |
| `UI.Chip(Parent)` | `text`, `variant` (a color key in `Theme.Chip`, e.g. `tmb`, `sr`) |
| `UI.Help(Parent)` | `tooltip` (a "?" badge next to a label, the way to explain a field; don't use a tiny ghost button with "?", it reads as a dot or disappears) |
| `UI.FieldLabel(Parent, text, help?)` | A muted label above a form field, with a `UI.Help` badge when `help` is given. Returns the row |
| `UI.EditTable(Parent)` | Lines of inputs the player adds, edits and removes, saved on every change: `columns({ { key, text, width, parse, }, })` (once, first; inputs, dropdowns and checkboxes, all options are at the top of `EditTable.lua`), `addText`, `items(Entries)`, `onChange(fn(Table, Entries))` (the valid values of every line, store them), `maxLines`, `sortable(tooltip)` (once, before the items: a handle per line to drag it to another spot, saved on release). An entry `{ locked = { text, buttonText, onClick, }, }` can only be dragged: it shows a text and a button, doesn't count for `maxLines` and comes back in `onChange` as is, don't store it (the boosted roll button between the roll brackets, its spot is `BoostedRolls.buttonPosition`). What's wrong turns red and keeps its last valid value, a new line is saved once it's complete. Refresh with `items`, it does nothing during `onChange` and keeps unfinished lines. Every line has its own frames, use a `UI.List` for hundreds of rows (like the item prices) |
| `UI.Card(Parent, direction?)` | A Row (or Stack with `"vertical"`) on a card surface. `:variant("danger")` for a warning, variants live in the theme's `Card` |
| `UI.ItemIcon(Parent)` | `item(linkOrID)`, `texture`, `dimmed`, `interactive` (tooltip + modified clicks) |
| `UI.ProgressBar(Parent)` | `start(duration, remaining)`, `pause`, `remaining`, `value`, `tone`, `fillShown`, `onTick`, `onFinish` |
| `UI.List(Parent)` | Pooled rows: `rowBuilder(fn(Row, List))`, `rowFiller(fn(Row, Item, index, List))`, `items`, `onRowClick`, `rowHeight`, `pinned`, `maxRows`, `collapsed`, `scrollBy`, `reveal(index, atTop)`, `refresh`, `minHeight`, `minRows` (keeps room for that many rows while expanded), `emptyText(text)` (shows while there are no items, nil for none; needs a `minHeight`), `rowTooltip(fn(Row, Item))` (show the tooltip on `Row`, the list hides it), `rowInset()` (the rows' right inset, larger while the scrollbar shows, to line up a column header). `List.Controls` sits on the last visible row (`onControlsPlaced`). Rows with a name and a line below it: `UI:placeLines(Row, hasSub, { After, Before, left, right, Name, Sub, })` centers `Row.Name` and `Row.Sub` between two regions or the row's edges |
| `UI.TextArea(Parent)` | Scrollable multi-line text, read only (still copyable) by default: `text`, `getText`, `readOnly`, `scrollToBottom` (sticks to the end until the player scrolls up), `scrollBy`. Editable (`readOnly(false)`): `onChange(fn(TextArea, text))` (typing and pasting, not `text()`), `placeholder`, `focus`, `stickToEnd(false)` for pasted text (stays off), scrolls along with the cursor |
| `UI.Toast()` | `show(text, Anchor, color?)` (color key, e.g. `"danger"`), `dismiss`, `onHide` |
| `UI.Alert(Parent)` | Themed content of a game alert frame: `icon`, `title`, `message`, `hint`, `highlight`. Don't use it directly: fire `GL.Interface.Alerts:fire("GargulAlert", { title, message, hint, icon, itemLink, onClick, duration, })` so the game's alert system places, queues and fades it. `itemLink` shows the item's tooltip on hover, without the comparison. A left click runs `onClick`, a right click dismisses it, hovering pauses the fade. It stays 15 seconds with an `onClick`, 5 without, unless `duration` is set. Say what a click does in `hint` (e.g. "Click to copy the link"). Style: `Theme.Alert`. Test harness: `Test:themeAlerts()` / `Test:themeAlertsClose()`, every new alert gets a button there (see `test-window.mdc`) |
| `UI.Menu()` | Popup options menu: `item(text, fn)` (closes the menu), `check(text, isChecked, onChange)` (`isChecked` is read on every open), `scale(text, getScale, setScale)` (live scale slider, 5-150% in steps of 5), `windowScale(Window)` (that slider for a window with a `scaleSetting`, use it for every window scale option), `label`, `divider`, `row()` (custom content), `onOpen(fn)`, `toggle(Anchor)` / `open(Anchor)`. `item` and `check` return their row, give it a `tooltip(text)`: it shows beside the menu, wrapped (the menu would cover it above the row). Opens below `Anchor`, a click outside closes it, and so does hiding `Anchor` or its window (don't hide it yourself when a window closes or minimizes) |
| `UI.Window(identifier, globalName?, density?)` | `density` draws the window and everything in it in one of the theme's densities (`"dense"` for windows that are often on screen, see Themes). `title`, `subtitle(text)` (muted, behind the title, cut off when it doesn't fit), `icon(texture)` (nil = theme icon), `width(w, compactWidth)`, `minimizable`, `rememberMinimized(key?)` (call it at the end of the build: minimizes the window if the player left it that way and saves their clicks on minimize/restore, by default under `UI.<identifier>.minimized`), `compact` (switches the view, never saved), `onCompact`, `onClose`, `onHidden(fn)` (runs once the window is really hidden; use it instead of an `OnHide` script, which also fires when Alt-Z or a cinematic hides the whole interface), `close`, `closeOnRightClick`, `dragHandle(Frame)`, `escape(bool?)` (Escape closes it, needs a `globalName`, off by default; never touch `UISpecialFrames` yourself), `menu(Menu or fn, inCompact?)` (the "..." title bar button, `fn` returns the menu so it can be built on the first click, `inCompact` adds it to the minimized header too; fields `MenuButton`, `CompactMenuButton`), `scaleSetting(key, onRescale(Window, scale)?)` (applies the saved scale, `onRescale` is for another window that shares the setting), `dock(Host or fn, fixed?)` (stays to the right of another window, also when its height changes, takes over its scale and drags it along; `fn` returns the host for when it's built later; `fixed` keeps its own scale and can't be dragged, for game frames), `onThemeChange(fn)` (after a theme switch, for `|c` codes and theme colors set outside row fillers, usually calls the window's `refresh`; hidden windows get it once shown; `themeColor` on a text doesn't need it), `changeScale(scale)` (saves and applies it), `rescale(scale)` (only applies it, keeps the top right corner in place, docked windows scale along), `resizeRows(List, key, { min, max, apply(rows) })` + `resizable(true)` (the bottom grip shows more or fewer rows of a list, saved under `key`, never taller than the screen; `savedRows()` is nil until the player resizes it), `onResize(fn(Window, delta, finished))` + `resizable(bool)` for anything else (a grip above the bottom border reports how far it's dragged down (no resize cursor: the game draws it too big and can't scale it); resize the content, the window follows. Style: `Window.grip`/`gripHover`). Children go in `Window.Body` (a Stack); title bar buttons in `Window.Actions` |
| `UI.Dialog(identifier, globalName?, width?)` | A `UI.Window` with a wrapped `Question`, a `Content` Stack (hidden until a dialog uses it) and `Yes`/`No`/`Cancel` buttons (`Cancel` hidden). `question(text)`, `handlers({ OnYes, OnNo, OnCancel, OnClose, closeOnEscape, }, withCancel)` (`OnClose` also fires after an answer, not when the whole interface hides), `answer(name, ...)` (runs the handler, then hides), `escape(bool)`, `open()` (restores the position, shows, raises). Dialogs share the `PopupDialog` position. Several can be open at once: `UI:freeDialog(Pool, create)` returns a hidden window of the pool or builds a new one |
| `UI.ProgressWindow(identifier, globalName, title)` | A small window with a progress bar for messages that take a while to send (multi-auction setup, shared settings). Build it once: `progress(percentage)` (0 to 100, shows it), `finished()` (full bar, hides 2 seconds later). Width: `Windows.progressWidth` |
| `UI.GearPanel()` | `toggle(playerFQN, Anchor)`, `showPlayer` |
| `UI.PlayerGrid(Parent)` | Class colored buttons to pick a group member, sorted by name and filled column by column. Stretches to its parent's width. `players({ { id, name, classFile, bagsFull, highlight, inactive, note, }, })` (`inactive` players are gray and listed last but can still be picked, `note` is an extra tooltip line), `onPick(fn(Player))`, `attachSearch(Input)` (fades non matches, Enter picks the match or the highlighted player), `search(text)`, `enabled`, `columns` (theme `PlayerGrid.columns` by default). Style: `Theme.PlayerGrid` |

A window remembers its position under `UI.<identifier>.Position` and sizes its height to `Body`.

## Layout

- A clickable row outside a `UI.List` gets its look from `UI:rowBackground(Row, markerLeft?, Insets?)` (once) and `UI:styleRow(Row, isPicked?)` (in `applyStyle`), so hovered and picked rows match the lists. Style: `Theme.List.row*` and `marker`.
- `UI.Stack(Parent)` places children top to bottom, stretched to its width. `UI.Row(Parent)` places them left to right, vertically centered. `UI.Spacer(Parent)` pushes later row children to the right.
- Container methods: `gap`, `padding(all | v, h | t, r, b, l)`, `align`, `wrap`, `add(Child, index)`, `remove`, `onLayout`.
- Layout is measure then arrange, batched to the next frame. Call `UI:flush()` when you need sizes right away (e.g. right before showing a window).
- `wrap()` continues a row on the next line. It needs a known width: a fixed width or a parent Stack (a window's `Body` has one). Each line's growers fill that line.
- A widget's layout size comes from `naturalSize()`: fixed size first, otherwise its content.

## Themes

`UI:registerTheme(name, Definition)`; `UI:activateTheme(name, persist)` switches and restyles everything (saved as `UI.theme`); `UI:theme()` returns the resolved stylesheet. `UI:resolvedTheme(name)` returns any theme's stylesheet (cached) and `UI:withTheme(Theme, fn, ...)` runs `fn` while `UI:theme()` returns that stylesheet. `Widget:theme()` is a widget's own stylesheet: the active theme, unless it or a parent is pinned or dense. `applyStyle`, layouts and list row builders/fillers already run in it, so `UI:theme()` is right there; anywhere else in a widget use `self:theme()`.

Definition:
- `extends = "Name"`: only define what differs, tables merge deeply, lists (colors) are replaced. Without `extends` a theme still falls back to Obsidian, so Obsidian must define every token and component style.
- `densities = { dense = { space = { ... }, components = function (T) ... end, }, }`: partial themes for windows that ask for one with `UI.Window`'s third argument, they only hold what differs. They go on top of the whole theme, parents first, so every theme inherits Obsidian's `dense` and overrides it with its own `densities.dense`. A regular component value a parent's density also sets has to be overridden in both. Never check for a density in a window: put what differs in a component style (like `Roller`) and read it in an `applyStyle` or a row filler, not while building the window (that's the regular theme, and it misses theme switches). Dense windows: roll window, bid window, raider queue, trade timers. Offline tests: `Tests/Offline/DenseWindows.lua`, `RollerUI.lua`. `UI:resolvedTheme(name, "dense")` returns the stylesheet.
- Tokens: `textures` (folder path), `font` (`regular`, `bold`, `glyph` for button glyphs, `flags`, `shadow`), `size`, `space`, `radius`, and color groups `color`, `class`, `quality`, `roll`. Colors are `"RRGGBB"` or `{ "RRGGBB", alpha }`.
- `components = function (T)` gets the resolved tokens and returns the component styles: `Window` (`inset` = border thickness the title bar and body stay clear of), `Text`, `Button` (per variant: `normal`/`hover`/`pressed`/`disabled` with `fill`, `ring`, `text`, `sheen`), `Checkbox` (`normal`/`hover`/`checked`/`checkedHover`/`disabled` with `fill`, `ring`, `check`), `Input` (`normal`/`hover`/`focus` with `fill`, `ring`), `Chip`, `Help` (`normal`/`hover` with `fill`, `ring`, `text`), `Card`, `ItemIcon`, `Bar`, `List` (also `itemRowHeight`, `itemIconSize` for rows with an item and `emptyAlpha` for players without anything, don't repeat them per window), `TextArea`, `Toast`, `Alert`, `Menu`, `GearPanel`, `TradeTimers`.
- Window sizes live in the feature's own section (`SoftRes.width`, `GDKP.exportWidth`), or in `Windows` when it has none. Never call `UI:theme()` while a file loads, the settings aren't there yet.
- `Button.art` (optional): texture files per state (`normal`, `pressed`, `disabled`, `glow`), `capWidth` and `coords` (`{ capRight, middleRight, width, height, }`) for a 3-slice button. Variants opt in with `art = true`; a state's `glow` color keeps the `glow` texture on (additive), e.g. Blizzard's gold marked roll.
- Surface styles (`Window`, `Button` and its variants, `Chip`, `Card`, `ItemIcon`, `List`, `Toast`, `Bar` fill, `Bar.trackTexture`) take an optional `texture` set: `Rounded` (default, flat), `Bevel` (lit from above) or `Frame` (metal border). Textures are grayscale, the style colors tint them.

Game art (optional, mostly Blizzard uses it): a theme can draw with the game's own atlases (named pieces of its art). All of it is checked per client, what's missing falls back to our own look:
- `art = { <Set> = { Fill, Ring, fallback, fillSet, }, }` is a token next to `color`: any style with `texture = "<Set>"` then draws those atlases, widgets need no code for it. `Fill` is one `atlas` (stretched, or with `margins = { left, top, right, bottom, }` for corners that keep their size), a bar (`parts` = left, middle and right atlas, or one `atlas` with `caps = { left, right, }`, `flip` draws it upside down), or only `insets` for our own generated fill (`fillSet`, default `Rounded`). `Ring` has `pieces` (4 corners, 4 edges, in slice order), `size` (draw the corners this big), `crop` (only their outer part), `rightEdge` (pixels the right edge sticks out past its corners), `mirrored` (the top right corner is the top left one mirrored, without this many pixels of its outer side) and `header` (a separate title bar background: `atlas`, `left`, `right`, `top`). Large windows use `Metal` (Retail, Forever), or `ClassicMetal` on clients without it: the frame of their own windows. Without a `Ring` the border is part of the fill. `insets` move it, negative is outwards. Art keeps its own colors, only the alpha of the style color counts (`tint = true` to color it). Sets without art on this client use the generated set in `fallback` (default `Rounded`).
- `Window`: `plainTexture` (minimized windows, the gear panel and theme previews: no room for a title bar in the frame), `buttonlessTexture` (windows without title buttons and side panels, `ClassicMetal` has a slot for the close button), `titleTop` (top of the title bar, default `inset`), `titleAlign = "center"` (the icon and title together, on the left with a subtitle or when they don't fit), `iconMask` (another shape for our own logo, windows with their own `icon` keep the rounded square), `actionsRight`.
- `Button.<variant>.glyphArt`: `glow` and an atlas per state (`normal`, `pressed`, `disabled`) per glyph. A glyph with a `size` is an icon in the middle instead of the whole button (the cog of `menu`), with its own `glow` and `glowAlpha`. `file` (+ `color`) draws one of our own textures instead of an atlas. `UI:atlasInfo` only tells whether a client knows an atlas, not whether it shipped the file: a missing one draws a green square (the cog on Era), so check new art on every client. `Input.searchIcon` (+ `searchIconSize`, `searchIconX`, `searchIconGap`) is for fields with `:search()`, call it on every search or filter field. `Select.arrowArt`, `Checkbox.checkAtlas`, `ScrollBar.art` (track, thumb and arrows), `List.rowSelectedArt` / `rowHoverArt`, `Menu.rowHoverArt`. `Bar.ring` is a border just outside a progress bar. `Help.icon` (a texture file, + `iconCoords`) replaces the "?" badge.
- Measure single-line text with `UI:textWidth(FontString)`: it adds a pixel of room for rounding.
- Text gets relatively wider or narrower when the scale changes, so sizes measured before that are wrong (labels cut off with "..."). Windows lay out again in `SetScale` and everything does when the UI scale changes. For other frames call `UI:remeasure(Frame)` after scaling them.
- `UI:atlasInfo(name)` is nil when the client doesn't have an atlas, `UI:setAtlas(Texture, name)` returns false then. Always use it instead of `Texture:SetAtlas()`: the game keeps earlier `SetTexCoord` values and applies them inside the atlas **(verified)**, so it resets them first. Sizes are the ones the game reports, `-2x` and Forever's own versions are picked by the game.

Each set a theme uses needs `<Set>Fill<r>.tga` and `<Set>Ring<r>.tga` for every radius it's used with, plus `IconMask.tga`, in the theme's `textures` folder. Generate them with `python Scripts/generate_theme_textures.py <Theme> <radii...> [--set Bevel] [--corner 3] [--mask-radius 14]` (the script header lists the commands per theme).

Themes: `Blizzard` (`UI.defaultTheme`, what players get until they pick one: the game's own Retail panels, drawn with its atlases) and `Obsidian` (flat and modern, the base every theme builds on). A removed or renamed theme needs its old name in `SettingsMigrations:forgetRemovedThemes` (under a new flag).

Trying out values: `Test:themeTuner()` / `Test:themeTunerClose()` registers a temporary `Tuner` theme on top of the active one (registering a name again replaces it, `nil` removes it) with live sliders for the tokens and every number or token key in the component styles, plus a preview of every widget. Nothing is saved, "Show changes" lists the edits as Lua.

## Recipes

**New widget** (`UI/Widgets/Name.lua`, add to the toc block):
```lua
---@class UIName
local Name = {};

---@param value string
---@return table
function Name:text(value)
    self.Label:SetText(value or "");

    return self:invalidate();
end

---@param Theme table
---@return nil
function Name:applyStyle(Theme)
    local Style = Theme.Name;

    self.Surface.Fill.radiusKey, self.Surface.Ring.radiusKey = Style.radius, Style.radius;
    self.Surface:apply();
    self.Surface:colors(Style.fill, Style.ring);
    UI:applyFont(self.Label, "regular", Style.size);
end

---@return number, number
function Name:naturalSize()
    return self.fixedWidth or 100, self.fixedHeight or UI:theme().Name.height;
end

---@param Parent Frame
---@return table
function UI.Name(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Surface = UI:surface(Frame, "card");
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetPoint("CENTER");

    UI:adopt(Frame, Parent, Name);
    Frame:restyle();

    return Frame;
end
```
Then add a `Name = { ... }` component style to Obsidian (other themes inherit it).

**New window:**
```lua
local Window = UI.Window("MyFeature", "GargulUI_MyFeature_Window"):title(L["My feature"]):width(360);
local Header = UI.Row(Window.Body):gap("sm");
UI.Text(Header):text(L["Hello"]):font("bold"):grow();
UI.Button(Header):text(L["Close"]):onClick(function () Window:close(); end);
Window:Show();
UI:flush();
```
Build once and reuse, store per-show state outside the build function.

**New theme:** `UI/Themes/<Name>.lua` with `UI:registerTheme("<Name>", { extends = "Obsidian", color = { accent = "5AA9F0", }, })`, add it to the toc after `Obsidian.lua`. Only generate textures when the theme uses a new `textures` folder or new radii.

## Pitfalls

- Set a font before text: a font string without a font errors on `SetText`. Use `UI:applyFont` in `applyStyle`.
- Fonts or textures that need a mask, ring or 9-slice must come from the theme, never hardcoded paths.
- New `.tga`/`.ttf` files only load after a full client restart; a missing file shows green or invisible.
- Text that should truncate needs a width (both left and right anchors, or `width`), otherwise it spills over.
- Sentences (dialogs, explanations, errors, hints) get `fitHeight`, translations are often longer than English. Never measure with `GetStringHeight` or set a height by hand: a font string measures as whatever still fits its old height, so cut off text stays cut off. `UI.Window` re-lays out when shown, no extra calls needed.
- Widgets in a layout are positioned by the layout; don't also `SetPoint` them.
- A frame with one anchor point and no size has no position, so whatever is anchored to it drifts (e.g. lags while dragging). Outside a layout, `Button`, `Checkbox` and `Chip` size themselves (`fit`), root containers are at least 1x1. Other widgets you anchor to outside a layout need `size`.
- Frames built once and reused: refresh every field that other code reads on each show (e.g. `RollerUI.PassButton`).
- Feature-check newer APIs like `UI:maskIcon` does (`if (not Owner.CreateMaskTexture)`); check `.agents/rules/wow-api-availability.mdc` before using newer APIs.
- Inter has no CJK glyphs, the theme falls back to `STANDARD_TEXT_FONT` on koKR/zhCN/zhTW.

## Roll window contracts

Other code and the E2E tests rely on these in `Classes/RollerUI.lua`:
- Globals `GargulUI_RollerUI_Window`, `GargulUI_RollerUI_Pass`.
- `RollerUI.Window` (set while shown, nil after `hide`), `RollerUI.RollButtons` (roll buttons in order, `[1]:GetText()` is the first roll type), `RollerUI.PassButton`, `RollerUI.RollAcceptedNotification` (set after rolling), `RollerUI.RollTrackerFrame`.
- Public methods: `show`, `draw`, `showRollAcceptedNotification`, `rollOffStopped`, `markRollOffEnded`, `reopen`, `closeIfRollOffEnded`, `hide`, `refreshRollTracker`, `toggleRollTracker`, `showVoteTooltip`.
- It's a `dense` window, sizes come from `Theme.Roller`. The full and the minimized view share `ItemRow` (icon, name with `TimeText` on the same line, `Meta` line below), `applyCompact` only hides what doesn't fit. The title counts the rolls, the subtitle says who started the roll off. Offline tests: `Tests/Offline/RollerUI.lua`.
- With all rolls shown, the bottom grip sets how many rolls are visible below the winner (at least 3), saved as `Rolling.trackerRows`. Above 3 the room is kept even when there are fewer rolls.
- Test harness: `Test:themeRoller()` / `Test:themeRollerClose()` in `Test.lua` fakes a roll off (and loot council) and drives the real window.

## Roll off window contracts

`Classes/MasterLooterUI.lua` (`GL.MasterLooterUI`, `/gl ro` and alt-click), global `GargulUI_MasterLooterUI_Window`, position identifier `MasterLooterUI` (same as the old window). Built once:
- Widgets the E2E tests use: `Window`, `ItemBox` (a `UI.Input`, accepts typed links, drag and drop and shift-click while focused), `Duration`, `Note`, `StartButton`, `StopButton`, `AwardButton`, `DisenchantButton`, `ClearButton`, `RollList` (a `UI.List` of `RollOff:buildSortedRollData()` entries, click a row to select it), `Reminder` (the "new roll without awarding" `UI.Dialog`, `Yes` is "New roll"), `ReopenButton` (`RollCount`, `PlayStop`, `Disenchant`, left mouse up reopens the window; position identifier `ReopenMasterLooterUIButton`).
- State: `ItemBoxHoldsValidItem`, `awardedCurrentItem`, `selectedRoll()` (the selected entry).
- Public methods: `draw(itemLink?)`, `close`, `itemLink`, `passItemLink`, `update`, `updateItemNote`, `reset(keepItem?)`, `updateWidgets`, `refreshRolls` (`RollOff:refreshRollsTable()` calls it), `showReminder`, `drawReopenMasterLooterUIButton`, `closeReopenMasterLooterUIButton`, `refreshReopenButton`, `updateCouncilChip`.
- Test harness: `Test:themeRollOff()` / `Test:themeRollOffClose()` in `Test.lua` uses an item from your bags with fake rolls, votes, soft-reserve notes and gear. Start, Stop, Award, Disenchant and Share only print.

## Bid window contracts

Other code and the E2E tests rely on these in `Interface/GDKP/Bidder.lua`:
- Globals `GargulUI_Bidder_Window`, `GargulUI_Bidder_Minimum` (clicked by `Tests/E2E/GDKPAuction.lua`).
- `Bidder.Window` (set while shown, nil after `hide`), its scale comes from `GDKP.bidderScale`.
- It's a `dense` window (`GDKP.bidder*`) built like the roll window: the full and the minimized view share `ItemRow` (icon, name with `TimeText` on the same line, `ItemInfo` below), the top bid shows in both.
- Public methods called by `Classes/GDKP/Auction.lua`: `show(time, itemLink)`, `hide`, `refresh` (top bid line), `changeDuration` (anti snipe), `autoBidChanged`.
- Test harness: `Test:themeBidder()` / `Test:themeBidderClose()` in `Test.lua` fakes an auction (our bids never reach chat) and drives the real window.

## Auctioneer window contracts

Other code and the E2E tests rely on these in `Interface/GDKP/Auctioneer.lua`:
- `Auctioneer.Window` (built once, then hidden and shown) and the fields `MinInput`, `IncInput`, `TimeInput`, `SnipeInput` (`UI.Input`, filled by `Tests/E2E/GDKPAuction.lua`) and `StartButton`. Globals `GargulUI_GDKPAuctioneer_Window`, `_Item`, `_Start`, `_Stop`, `_Award`, the queue panel `GargulUI_GDKPAuctioneerQueue_Window` and the reopen button `GargulUI_GDKPAuctioneer_Reopen`.
- `isVisible`, `itemLink`, `minimumBid`, `increment`, `time` and `antiSnipe`: `Classes/GDKP/Auctioneer.lua` starts auctions with these.
- `Auctioneer:afterItemHandled` decides what happens to the window once an item is handled: it only closes when the queue is empty or disabled, a halted queue keeps it open.
- Inputs in pooled rows (queue, multi-auction, multi-auction setup) are filled with `Overview:fillRowInput(Input, entry, value)`: it never interrupts typing, but lets go of the focus once the row shows another entry.
- Public methods called by `Classes/GDKP/Auctioneer.lua`: `open` (nil when not allowed), `close`, `build`, `getWindow`, `minimize` (compact view), `setItemByLink(itemLink, minimum, increment)`, `clearItem`, `refreshBids`, `selectedBid` (the bid Award uses, the top bid unless another is picked), `refreshQueue`, `refreshIconGlows`, `auctionStarted`, `auctionStopped`, `openAuctioneerShortcut`, `closeAuctioneerShortcut`.
- The queue panel renders `GDKP.Auction.Queue` directly. Edited minimums and increments are stored on the queued items, so `popFromQueue` reads them from there.
- Window positions keep the old identifiers (`Gargul.Interface.GDKP.Auctioneer.Window` and `.Shortcut`), the scale is `GDKP.auctioneerScale`.
- Test harness: `Test:themeAuctioneer()` / `Test:themeAuctioneerClose()` runs auctions locally (start, stop, +10, -10 and final call never reach chat or the group) with fake bids and a queue of items from your bags. Award and Disenchant only print.

## Raider queue contracts

`Interface/GDKP/BidderQueue.lua` is the master looter's queue as every raider sees it, always on screen, so keep it small (a `dense` window, sizes come from `GDKP.bidderQueue*`):
- Global `GargulUI_BidderQueue_Window`, `BidderQueue.Window` (built once). The position keeps the old identifier `Gargul.BidderQueue.Window`, the scale is `GDKP.bidderQueueScale`, the compact view is remembered in `GDKP.minimizeBidderQueue`. The bottom grip sets the visible rows (`GDKP.bidderQueueRows`); until then the list only takes the room its items need.
- Public methods called by the GDKP settings pages and `GL.GDKP_QUEUE_UPDATED`: `open` (nil when disabled or empty), `close`, `refreshTable` (closes the window once nothing is left), `getWindow`.
- `deletedIdentifiers` (items hidden until reload) and `Usable` (by item link, filled async) drive `visibleItems`.
- Test harness: `Test:themeBidderQueue()` / `Test:themeBidderQueueClose()` swaps in a queue of items from your bags.

## Multi-auction contracts

The multi-auction can hold hundreds of items, so every list is a pooled `UI.List`, rows only change what changed and filtering waits for bursts (item loads, typing) to end.
- Bid window (`Interface/GDKP/MultiAuction/Client.lua`, `/gl bid`): global `GargulUI_MultiAuction_Window`, position identifier `Gargul.Interface.GDKP.MultiAuction.Client.Window`, scale `GDKP.MultiAuction.scale`, rows set by the bottom grip (`GDKP.MultiAuction.rows`). Called by `Classes/GDKP/MultiAuction/*`: `open`, `close`, `isShown`, `getWindow`, `clear`, `resetView` (new session: all items, no search), `refresh(forceFilterAndSort)` (does nothing while hidden). The E2E test uses `List` (rows carry their auction in `Row.Item`, `Row.Bar` is a `UI.ProgressBar`) and `TerminateButton`. Auction admin lives in a right click / "..." menu, confirms go through `PopupDialog`. `standingOf(Auction, running)` decides a row's look: `"winning"` (top bid is yours, green) or `"outbid"` (you bid but someone's on top, red status, bar, stripe and tint from `GDKP.winning*` / `GDKP.outbid*`); green is only ever about you.
- Setup (`Interface/GDKP/MultiAuction/Auctioneer.lua`, `/gl ma`): also creates `GL.Interface.GDKP.MultiAuction` and `MultiAuction.searchMatcher(text)` (names, `252`, `<252`, `>=252`) shared with the bid window. Global `GargulUI_MultiAuctionSetup_Window`, scale `GDKP.MultiAuction.setupScale`. `open(keepPreviousItems)` checks permissions and the session, `show(Session, keep)` skips that (harness). `Items` holds every entry (`link`, `minimum`, `increment`, `selected`, ...), `Visible` the filtered ones. `addItemByLink(link, addToSelection, itemGUID)` adds a bag item once per GUID, `fillFromInventory` in the class calls it. The E2E test uses `SelectAll`, `select(Entry, selected)` and `NextButton` (global `GargulUI_MultiAuctionSetup_Next`). `broadcastProgress(percentage)` / `broadcastFinished()` show the start broadcast (`GargulUI_MultiAuctionBroadcast_Window`).
- `FillFromInventory` (docked to the setup) and `AddItem` (docked to the bid window, opening it again swaps the item) are `Overview:panel` windows: `open`, `close`, `toggle` (fill only), `isShown`, `getWindow`.
- Test harnesses: `Test:themeMultiAuction()` (bid window, auctioneer or raider, bids and awards stay local) and `Test:themeMultiAuctionSetup()` (setup for a fake session, starting only prints).

## Version check contracts

`Interface/GroupVersionCheck.lua` (`/gl version`, before a multi-auction starts, loot council settings): global `GargulUI_GroupVersionCheck_Window`, position identifier `Gargul.Interface.GroupVersionCheck`, scale `versionCheckScale`. `open(Buttons)` with `{ text, onClick(Results), tooltip, primary }` buttons next to Report, `close`, `refresh`, `getWindow`. `Results` (`UpToDate`, `Outdated`, `Unresponsive`, `Offline`, `Ignored`) is what the buttons get; `ActionButtons` holds the shown buttons (the E2E test clicks Start by `getText()`). Answers redraw once per burst. Test harness: `Test:themeVersionCheck()` (fake raid of 25).

## Award window contracts

`Interface/Award/Award.lua` (`GL.Interface.Award.Award`, opened by `/gl award` and alt-click):
- Global `GargulUI_Award_Window`, its position identifier is `Award` (same as the old window).
- `Award.Window` (built once), `Award.ItemBox` (a `UI.Input`, accepts typed links, drag and drop and shift-click while focused), `Award.Search`, `Award.Grid`.
- Public methods: `draw(itemLink?, callback?)`, `close`, `passItemLink`, `itemLink`, `reset`, `topPrioForItem` (used elsewhere).

## Award dialog contracts

`Interface/Dialogs/AwardDialog.lua` (`GL.Interface.Dialogs.AwardDialog`), the confirmation with the award options. Built once and reused, global `GargulUI_AwardDialog_Window`:
- `open({ question, OnYes, OnNo, checkPlusOne, checkOS, isBR, boostedRollCost, })`. The dialog closes before `OnYes`/`OnNo` runs.
- Read the options (from `OnYes` or later) with `offSpec()`, `plusOne()`, `boostedRollCost()` (typed text, nil when not asked) and `gdkpPrice()` (number, nil when not asked). They keep answering for the last dialog after it closed.
- `isOpen`, `close`, `yes`, `no`; `Current` (the window), `Yes` and `No` (buttons, the E2E tests click them).

## Trade timers window contracts

`Interface/TradeTime/Overview.lua` (`GL.Interface.TradeTime.Overview`):
- Global `GargulUI_TradeTimers_Window`. Its position identifier is the old window name, so players keep their position.
- It's a `dense` window, sizes come from `Theme.TradeTimers` (`TimerRow:applyStyle` places everything in a row).
- `Overview.HiddenItems` (read by `Interface/TradeTime/Broadcast.lua`), `Overview.Window` (set while shown).
- Public methods: `_init` (from `Classes/TradeTime.lua`), `refresh`, `refreshNow`, `open`, `close` (from the settings page), `barsEnabled`, `secondsRemaining`, `raidBoEDuration`, `hideItemRow`.
- Settings: `LootTradeTimers.scale` (menu), `LootTradeTimers.minimize` (compact view), `LootTradeTimers.showHotkeyReminder` (hint line).
- Theme test harnesses: every controls window starts with `Test:themeSelector(Window.Body)` (theme dropdown, not saved) and its close method calls `Test:themeRestore()`.
- `Test:themeOverview()` / `Test:themeOverviewClose()` opens the settings and seven harness windows at once, spread out for screenshots. `Test:linkHarness` hides the controls windows while it's open (`Test.overviewIsOpen`).
- Test harness: `Test:themeTradeTimers()` / `Test:themeTradeTimersClose()` in `Test.lua` swaps in fake items in every state (reserves, raid BoE, awarded, disenchanted, almost expired).

## Soft-reserve window contracts

`Interface/SoftRes/` (opened by `/gl sr` through `SoftRes:draw()`):
- `Overview` (`GL.Interface.SoftRes.Overview`, global `GargulUI_SoftRes_Window`, position identifier `SoftReserveOverview`): `draw` (opens or refreshes), `refresh`, `close`, `isVisible`. A player `UI.List` on the left, the details of the selected player (or all hard-reserves, every reserved item, or everything changed in-game) on the right. A red card on top warns about in-game changes, below it a bar with the session's state and buttons. `openChanges` opens it on the changes. Style: `Theme.SoftRes`.
- `Importer` (`GL.Interface.SoftRes.Importer`, global `GargulUI_SoftResImporter_Window`, identifier `SoftReserveImport`): `draw`, `close`, `update(text)` (decodes the paste and previews it), `setStatus(message, color?)` (safe while the window doesn't exist, `SoftRes:import` reports errors through it), `Input` (an editable `UI.TextArea`).
- `StartSession` (`GL.Interface.SoftRes.StartSession`, global `GargulUI_SoftResStart_Window`, identifier `SoftReserveStart`): `open`, `save`, `close`. Starts a session from scratch or on the current list, remembers the options in `SoftRes.Session`. For the host of a session it changes the rules instead (`Session:changeRules`), the overview's "Unlock" and "Change rules" open it.
- `Reserve` (`GL.Interface.SoftRes.Reserve`, global `GargulUI_SoftResReserve_Window`, identifier `SoftReserveReserve`): `open`, `close`, `refresh`. Your own reserves, changes are saved right away. `SoftRes:draw()` opens it for players while a session is open.
- `LinkAlert` (`GL.Interface.SoftRes.LinkAlert`): `show(url, sender?)`, `copy` (opens the `HyperlinkDialog`). "Share Softres URL" sends `shareSoftResURL` to the group, `SoftRes:receiveURL` only accepts softres.it links from group members and shows the alert after combat.
- `NameFix` (`GL.Interface.SoftRes.NameFix`, global `GargulUI_SoftResNameFix_Window`): `open({ Proposals, ClassBySoftResName, callback(Accepted), })`, answers `{}` when dismissed.
- Data: `SoftRes:decodeGargulData(string)` decodes an export without importing it. `DB.SoftRes.MetaData` also holds `instances`, `lockedAt` and `note`, reservations hold `ItemNotes` (item ID string > note), and `DetailsByPlayerName[name]` has `ItemOrder` (item ID strings in reserve order) and `ItemNotes`.
- Sessions and in-game changes (`GL.SoftResSession`: data, rules and hosting in `Classes/SoftResSession.lua`, sending and receiving in `SoftResSharing.lua`, chat, alerts and the CSV in `SoftResAnnouncements.lua`, whispers in `SoftResWhispers.lua`): `DB.SoftRes.Session` is the session (nil without one), `DB.SoftRes.Changes` what differs from the imported or locked list. `MetaData.revision` goes up with every change, `inGame` marks a list that wasn't imported, `partial` a hidden session of someone else (only our own reserves). Whoever already had that list keeps it, but it's outdated: check `knowsAllReserves` before using the reserves of others, and `hidesReserves` before posting any in chat. Change reserves with `submit` (a player, checks the rules) or `edit` (host or whoever may broadcast), never in the DB directly. `isOpen`, `isHost`, `canEdit`, `changes`, `changeFor(name)`. `GL.SOFTRES_CHANGED` fires after every change, `GL.SOFTRES_IMPORTED` only after an import. The host's copy counts, others get changes per player and ask for the full list when they missed one. Older versions only read full lists, they get one 20 seconds after the last edit. Storage keys usually have no realm: use `SoftRes:groupMembersByKey()` to get from a key to a unit or whisper target.
- `!sr` whispers add to someone's reserves and never replace anything on their own: `reserveByWhisper` asks which one to give up when all are used (unless there's only one answer). `x3` behind an item is the total they want.
- `Session:withLinks(ItemIDs, callback)` also calls back without any items, `GL:onItemLoadDo({})` never does.
- A reserve covers every item with the same name plus linked ones (`GL:getLinkedItemsForID`), imported lists too. `SoftRes:sameItemKeys(Table, itemID)` is the only place that decides this, for reserves, hard-reserves, the per-item limit, changes and Softres bonuses. Never look up a reserve by its exact ID.
- Offline tests: `Tests/Offline/SoftResSession.lua` (several players with their own Gargul, a fake network and the real windows).
- Test harness: `Test:themeSoftRes()` / `Test:themeSoftResClose()` in `Test.lua` fakes soft-reserves for a simulated group (imported lists and sessions, as host or player), opens the importer with a fake or broken export and the name fix dialog. Nothing is saved, announced or broadcast.

## TMB window contracts

`Interface/TMB/` (opened by `/gl tmb`, `/gl dft`, `/gl cpr` and `/gl rrobin` through `TMB:draw(source?)`, which shows the importer while there's no data):
- `Overview` (`GL.Interface.TMB.Overview`, global `GargulUI_TMBOverview_Window`, position identifier `TMBOverview`): `draw` (opens or refreshes), `refresh`, `close`, `isVisible`, `updateShareButton`, `setBroadcastProgress(text)` (`TMB:broadcast` reports through it). A player `UI.List` on the left (class colored, prio and wish counts, group members without entries show a dash), the selected player's entries or every item on the right. Scale `TMB.scale` (menu). Style: `Theme.TMB`.
- `Importer` (`GL.Interface.TMB.Importer`, global `GargulUI_TMBImporter_Window`, identifier `TMBImport`): `draw(source?)` (`dft` and `cpr` change the title and text), `close`, `update(text)`, `setStatus(message, color?)` (safe while the window doesn't exist, `TMB:import` reports errors through it), `Input` (an editable `UI.TextArea`).
- `GL.Interface.Importer` (`/gl import`, global `GargulUI_Importer_Window`): `open`, `close`, `isVisible`. A button per importer, the window closes before the importer opens.
- `GL.Interface.LootPriority.Editor` (`/gl lootpriority`, `LootPriority:drawImporter()` opens it, global `GargulUI_LootPriority_Window`): `draw`, `close`, `setBroadcastProgress(text)`, `Input` (the CSV).
- Data: `DB.TMB.Items[itemID]` holds `{ character, prio, type, }` (`type` is `Constants.tmbTypePrio` or `tmbTypeWish`), an off spec entry has `(os)` behind the name. Exports: base64 zlib JSON, or plain JSON starting with `{"wishlists":`; a wishlist line is `name|order|type|groupID`.
- Test harness: `Test:themeTMB()` / `Test:themeTMBClose()` in `Test.lua` fakes TMB data and loot priorities for a simulated group (TMB, DFT and few entries). Importing the fake export and clearing run for real but only touch the fake data, broadcasts only print.

## Award history contracts

`Interface/Award/Overview.lua` (`GL.Interface.Award.Overview`, `/gl ah`), global `GargulUI_AwardHistory_Window`, position identifier `Gargul.Interface.Award.Overview.Window` (same as the old window):
- Dates on the left (`UI.List`, a checkbox per date, "All dates" above), the awards on the ticked dates on the right, under a header per date when more than one is ticked. Plain click shows only that date, the checkbox or Ctrl-click adds/removes one, Shift-click selects a range. A search covers the ticked dates and offers to tick the other dates with matches.
- `Selected` (set of `L["%Y-%m-%d"]` date strings, the export reads it), public methods `open(withExport?)` (ticks the latest date when nothing is ticked), `close`, `refresh` (re-runs on `GL.ITEM_AWARDED`, `GL.ITEM_UNAWARDED` and `GL.ITEM_AWARD_EDITED`), `refreshFooter` (the "Export N items" / "Delete N dates" buttons), `isOpen`. Right-click an award for edit, disenchant, softres raid and delete. "Delete all history" lives in the title bar menu.
- Editing an award opens the `PlayerSelector` with `candidates(Entry, tooOld)`: the group and everyone who rolled on or won something that raid (same date or within 6 hours). While the item can still be traded (`AwardedLoot:tooOldToTrade`, 4 hours on Forever, 2 elsewhere) players who left the group are gray and names can't be typed. Solo or too old: names can be typed. Too old also means `editWinner` runs with `localOnly`: nothing is announced, broadcast or traded.
- `Interface/Award/Export.lua` (`GL.Interface.Award.Export`, global `GargulUI_AwardHistoryExport_Window`, identifier `AwardHistoryExport`) docks to the right of the history and follows the ticked dates: `open`, `close`, `toggle`, `refresh`, `refreshControls`, `isVisible`. Its format and include checkboxes are the `ExportingLoot.*` settings. The Softres.it format exports one whole raid, picked from the raids on the ticked dates (`SoftresRaid`), and hides the include checkboxes.
- `GL.Exporter` only builds exports now: `draw()` (`/gl export`, opens the history with the export), `close`, `refreshExportString()` (call after changing an `ExportingLoot` setting), `exportString(Dates?, callback(text, count))`, `exportCount(Dates?)`, `getLootEntries(raw?, Dates?)` (`Dates` nil means every date). `softresRaids(Dates?)` lists the softres.it raids, `softresID` is the picked one. `SoftRes:encodeAwards` builds the string for this and `/gl sr`; `SoftRes:playerMapFor(softresID)` has a raid's name fixes, also after its soft-reserves are cleared (`DB Utility.SoftResPlayerMaps`).
- Settings: `AwardHistory.rows` (bottom grip), `AwardHistory.scale` (menu, scales the export too). Style: `Theme.AwardHistory`.
- Test harness: `Test:themeAwardHistory()` / `Test:themeAwardHistoryClose()` in `Test.lua` swaps in fake awards over several raid nights (a few nights, many nights, nothing awarded). Editing, disenchanting and deleting only touch the fake awards and print, your own history comes back on close and on logout.

## GDKP overview contracts

`Interface/GDKP/Overview.lua` (`GL.Interface.GDKP.Overview`, `/gdkp`), global `GargulUI_GDKPOverview_Window`, position identifier `GDKPOverview` (same as the old window):
- `Overview.Window` (built once), `isVisible`, `selectedSession` (read by the docked GL.UI sub windows `CreateSession`, `EditSession`, `AddGold`, `EditAuction`, `AuctionDetails`). Build a new sub window with `Overview:panel(identifier, globalName, onHide?, Host?)` (docked to `Host` or the overview, Escape closes it, `onHide` resets its state however it got hidden) and label its fields with `UI.FieldLabel`.
- `CreateSession`: `open`, `close`, `toggle`, `isVisible`, widgets `Name`, `ManagementCut`, `Type`, `Switch`, `SaveButton` (the GDKP E2E scenarios fill these), `typeOptions()`, `typeHelp()`, `validate(Name, ManagementCut)` (shared with `EditSession`). `EditSession` / `AddGold`: `open`, `close`, `toggle`, `save`.
- `Import` (`GargulUI_GDKPImport_Window`, `open`, `close`, `decode(text)` returns the session or nil and the error) previews what's pasted. `Export` (`GargulUI_GDKPExport_Window`, `open(sessionID)`, `close`, `refresh`) keeps its format settings (`GDKP.exportFormat`, `GDKP.customExportHeader`, `GDKP.customExportFormat`).
- Public methods: `open`, `close`, `refresh`, `refreshLedger` (settings page, `GDKP.ledgerAuctionScale` sizes the ledger icons), `getSelectedSession`, `closeSubWindows`, `sessions()` (the listed sessions), `describeAuction(Auction)` / `showAuctionIcon(Icon, Auction)` / `playerName(name, class)` (how a ledger entry looks, shared with the panels).
- `AuctionDetails` (`GargulUI_GDKPAuctionDetails_Window`): `toggle(sessionID, auctionID)`, `draw`, `close`, `refresh` (re-runs on `GL.GDKP_AUCTION_CHANGED` while shown). `EditAuction` (`GargulUI_GDKPEditAuction_Window`): `draw(sessionID, auctionID)`, `save` (reassign, note, paid, then move last), `close`. Both are built once, `close` works before they're built.
- Settings: `GDKP.overviewScale` (menu). Style: `Theme.GDKP` (`panel*` and `bid*` keys size the panels).
- Test harness: `Test:themeGDKP()` / `Test:themeGDKPClose()` in `Test.lua` adds fake sessions to the ledger and only lists those, the first sale of the active session has 12 bids ("Open entry details" / "Edit entry" buttons). Closing, or logging out while it's open, removes every session made since it opened and restores the active session.

## GDKP cuts contracts

`Interface/GDKP/Distribute/Overview.lua` (`GL.Interface.GDKP.Distribute.Overview`), global `GargulUI_GDKPCuts_Window`, position identifier `GDKPDistribute` (same as the old window):
- Opened by the overview's Cuts button and pot (`open(sessionID, true)`: closing goes back to the overview) and the minimap button (`open(sessionID)`). Public: `open`, `close`, `refresh` (safe while hidden, `Classes/GDKP/Session.lua` calls it on roster updates), `closeSubWindows`, `isVisible`, `sessionID`, `Window`.
- A row per raider with a checkbox column per mutator. `updateCuts()` only refills the cut texts, so typing in an adjust box keeps its focus. Raiders in the group can't be renamed or removed.
- Panels docked to the cuts window (`CreateMutator:panel(identifier, globalName, onHide)`): `CreateMutator` (`buildFields` / `read` are shared with `EditMutator`), `EditMutator` (`open(sessionID, name)`), `AddRaider`, `EditRaider` (`open(sessionID, playerGUID)`), `Import`. All have `open`, `close`, `isVisible`.
- `Export` (`GargulUI_GDKPCutsExport_Window`, `open(sessionID)`, `close`, `refresh`) uses `GDKP.customPotExportHeader` / `GDKP.customPotExportFormat`.
- `GL.Interface.GDKP.GoldTrades.Overview` (`GargulUI_GDKPGoldTrades_Window`): `open(sessionID, playerGUID)` (also from the trade window), `close`, `refresh`. Adding a manual trade happens in the same window.
- Settings: shares `GDKP.overviewScale` with the overview. Style: `Theme.GDKP` (`cuts*`, `trades*`, `owed` / `owes` / `settled`).
- Test harness: `Test:themeGDKPCuts()` / `Test:themeGDKPCutsClose()` (the GDKP harness opened on the cuts). Its buttons open the cuts of the active and locked session, the gold trades and the cuts export.

## Mail cuts window contracts

`Interface/GDKP/Distribute/MailCuts.lua` (`GL.Interface.GDKP.Distribute.MailCuts`), global `GargulUI_GDKPMailCuts_Window`:
- Opens by itself at the mailbox while the active session is locked and someone is still owed, docked to `MailCuts:host()` (the mail frame). Not movable, Escape doesn't close it.
- Public: `open`, `close`, `refreshPlayerCuts` (returns whether anyone is left), `mailAllCuts`, `mailPlayerCut(player, callback(status))`. Change `sendingMail` through `setSending`, it greys out the buttons.
- Only `MAIL_SUCCESS` proves a mail was sent and only `MAIL_FAILED` (or the gold never leaving) proves it wasn't. Gold leaves on send and comes back on failure, so a gold change alone never decides either way.
- One mail at a time. `Session.PendingMails[player]` is saved before `SendMail` and cleared once the answer is known. Without a clear answer (timeout after the gold left, or another mail sent or collected at the same time) it stays: the row shows Unconfirmed and the player decides through a popup. `unconfirmedReason` says what the gold suggests (exactly the cut gone, came back, another amount gone, or another mail at the same time) in chat, the history and the popup, as a hint only. Pending players are never mailed again until then.
- "Mail All" goes through the sorted list with a pause between mails, skips players that fail or can't be paid, stops on the mail limit (`ERR_MAIL_REACHED_CAP`), an unconfirmed mail or 3 failures in a row, and lists who's still waiting. Closing the window or mailbox stops it.
- Other mails and inbox actions (`SendMail`, `TakeInboxItem`, `TakeInboxMoney`, `AutoLootMailItem`) get the same events: `otherMailSent(fromInbox)` counts them and no cut is mailed until they're answered (or 15 seconds passed), "Mail All" waits for them. An event with an item ID is never about a cut.
- Seams for tests: `host`, `mailboxOpen`, `money`, `dispatch`. Feed answers through `mailEvent(event, itemID?)` and `uiError(message)`.
- Style: `Theme.GDKP` (`mail*`).
- Test harness: `Test:themeMailCuts()` / `Test:themeMailCutsClose()` (part of the GDKP harness). The seams are stubbed, nothing is mailed. "Next mail" picks the faked answer, "Gold" toggles being too poor to pay.

## GDKP ledger contracts

`Interface/GDKP/LedgerList.lua` (`GL.Interface.GDKP.LedgerList`), global `GargulUI_GDKPLedger_Window`, the full screen view raid leaders screenshot:
- Opened by the overview's Ledger button (`open(sessionID, true)`: closing goes back to the overview) and the minimap button (`open(sessionID)`). Public: `open`, `close`, `refresh` (safe while hidden), `isVisible`, `sessionID`, `Window`.
- Not a `UI.Window`: its own full screen frame with a themed fill. Header and footer are normal `UI.Row` containers, the tables are plain font strings and textures (there can be hundreds of rows), filled again on every `draw()`.
- `arrange` picks the biggest scale at which every player and sale fits. Only when the smallest readable scale is too big does it split into pages (mouse wheel or buttons). Never hide entries without saying so.
- Players: everyone with a cut, plus buyers and gold traders who no longer have one. Columns nobody has an amount in are left out. Pot adjustments count as spent, like in `GDKPSession:copperOwedToPlayer`.
- Style: `Theme.GDKP` (`board*`, `owed` / `owes` / `settled`).
- Test harness: `Test:themeGDKPLedger()` / `Test:themeGDKPLedgerClose()` (the GDKP harness opened on a raid of 45 with 180 sales). Its buttons also open the active session, one with 80 players and 900 sales (pages) and an empty one.

## Settings window contracts

`/gl settings` (also `/gl config`, `/gl co`) opens `GL.Interface.SettingsWindow` (`Interface/Settings/Window.lua`), global `GargulUI_Settings_Window`, position identifier `SettingsWindow`. `Settings:draw(section, onClose)` opens the page listed for that old section name in `SettingsWindow.SectionRoutes` (`Sections.lua`, `routeSection`), anything else opens the page you had open last; `Settings:close()` closes it.
- Public: `open(argument?, onClose?)` (a page id, setting id, section name or page title opens it, anything else is searched for once it has 3 or more characters, the search box too; `onClose` runs once when the window closes, not when the whole interface hides), `close`, `isOpen`, `showPage(pageID, settingID?)` (scrolls to and highlights the setting), `showSetting(settingID)`, `search(query)`, `needsReload`, `findPage`, `findSetting`, `pageSettings(Page)` (every setting on a page in order), `resolve`.
- `Interface/Settings/Sections.lua` holds the sidebar: sections with an `icon` (a game icon that exists on every client) and pages (`Groups` of setting definitions from `Interface/Settings/Pages/*.lua`, a card per group).
- Pages live in `Pages/General.lua`, `LootGuide.lua`, `Rolling.lua`, `MasterLooting.lua`, `GargulMasterLoot.lua`, `AutomaticLoot.lua`, `AutoRoll.lua`, `GDKP*.lua`, `Reserves.lua` and `Trading.lua`. The trade timer demo flag is `GL.TradeTime.testEnabled`. A new page: add its definition to a `Pages/*.lua` file (toc, before `Sections.lua`, and the `load` list in `Tests/Offline/SettingsSearch.lua`), list it in `Sections.lua`, give every setting a `DefaultSettings` entry (the offline test checks) and route old section names in `SectionRoutes`. Slider texts: `Rows.Format.seconds`, `secondsOrOff`, `minutes`, `percentage`, `percent` (0 to 100); quality selects: `Rows.Options.quality(first, last)`. A page can have a `description` (intro under the title) a `headerTitle` (replaces the title above the page, the sidebar keeps `title`) and `seeAlso = { page, text, }` (a line with a link to a related page under the description, left out when that page isn't in the window, e.g. on Retail) and `error = { text = function () return string|nil end, setting, }` (a red card at the top while `text` returns something, checked again on every setting change, with a button to the page of the setting it clashes with); cleanup that has to run when the window closes goes in `SettingsWindow.OnClosed[pageID]`.
- Setting definitions (documented at the top of `Interface/Settings/Rows.lua`): `id` (the setting key), `type` (`checkbox`, `slider`, `select`, `number`, `text`, `sound`, `color` (`"RRGGBB"`, with `glow` its `icon` glows in that color through `GL:startHighlight`, like highlighted loot), `theme` (the preview tiles of the quick start guide), `button`, `info` (text only), `custom`), `label`, `description`, `keywords`, `parent` (only shown while that checkbox is on, search results say which setting turns it on), `invert`, `reload`, `onChange`, `watch` (custom rows: setting key prefixes whose changes refill the row), `stores` (custom rows: the key it saves, for page sharing). Selects take `multiple` (the value is a set, tables compare by content for the undo button and a reset saves a copy of the default) and `dynamicOptions`, and `display` for values that aren't an option; every row with a control takes `below(Parent, Row)` for widgets under it (extend `Row.fill` to fill them); number and text fields take `parse` (nil turns the field red and saves nothing), numbers also `display`. Everything saves right away, changed settings get an undo button with a tooltip (back to `DefaultSettings`; `Settings.Defaults` must stay untouched, user settings are merged into a copy), `button` rows (and custom rows that are just a call to action, by calling `Row:clickable(Button, onClick)` themselves) highlight on hover and react to a click anywhere on the row, confirmation included; in the search results custom rows open their page that way, each page has "Reset this page". There's no advanced section: dependent options hide instead. A button that swaps the settings for another window uses `SettingsWindow:handOff(function () return X:open(); end)`: the settings come back on the same page once that window hides (not for windows that hide themselves for a sibling, like the GDKP overview for its cuts).
- Settings profiles (`Classes/Settings.lua`, `Tests/Offline/SettingsProfiles.lua`): the select and "..." menu at the top of the window. `Settings.Active` is the active profile's settings, stored in `DB.SettingsProfiles` (`Profiles[id] = { name, data, }`, `ActiveByCharacter`); `DB.Settings` only holds what every profile shares (`Settings:isShared(key)`): module profiles like `AutoRoll.Profiles` (a settings profile stores `<Module>.activeProfile` through `GL.Profiles`), keys with a `Position` part or ending in `scale`, `UI.<window>.minimized` (a window with its own key goes in `MINIMIZED_KEYS`), `UI.theme`, `PerCharacter` overrides and `_` flags. `Settings:get`/`set` pick the right table, so code never reaches into `DB.Settings` or caches a settings table without listening for its change: switching (`switchProfile`, also after `createProfile`/`deleteProfile`) fires `GL.SETTING_CHANGED` for every value that differs and the tables around it, then `GL.SETTINGS_PROFILES_CHANGED`; `Settings.switchingProfile` is true meanwhile. Rows of shared settings say "Same in every settings profile", the Auto roll page says its profiles are shared once there's more than one settings profile. The Default profile (id `default`) can't be deleted; `/gl resetsettings` resets the active profile, `/gl resetui` clears `UI` (not the theme) and the window keys in `WINDOW_KEYS` everywhere: add a new window's scale, rows and minimized key there, the offline test fails without it. One-time changes to stored settings go in `Classes/SettingsMigrations.lua`. GDKP item prices (`GDKP.SettingsPerItem`) are part of a profile, read them through `GL.GDKP:itemPrices()`. `Settings:replaceProfileData(id, Data)` swaps what a profile holds (the active one fires change events like a switch), `Settings:withDefaults(Data)` is profile data completed with the defaults.
- Sharing settings (`Classes/SettingsShare.lua`, UI in `Interface/Settings/Share.lua`, `Tests/Offline/SettingsShare.lua`): "Share this page" in a page's header (shown when the page has a setting with a real, non-shared key; a custom row names its key with `stores`) and "Share profile" in the profile menu open the `PlayerSelector` (group members, or a typed name). One player at a time: a `requestAppVersion` whisper first (no answer in 5 seconds or an older Gargul stops it with a message), then a `shareSettings` whisper with `minimumVersion = GL.version`, its progress in a `UI.ProgressWindow`. A whole profile leaves out personal settings (`ShortcutKeys`, `MinimapButton`, `chatLocale`, the troubleshooting flags), `<Module>.activeProfile` and the `NEVER` list (`SettingsShare.blockIncoming`, who data is accepted from, `PackMule.RulesBackup`), which a shared page leaves out too; the receiver keeps their own values for those. Received values of another type than their default are dropped (a setting with more types goes in `OTHER_TYPES`). The receiver gets a dialog (after combat, one per sender at a time, more are declined) listing the changes per page (lists as "Label (N entries)", values the pages don't show as "Module (N changes)" under "Other settings"), a block checkbox, and Apply to this profile / Save as new profile ("Settings from <name>", starts as a copy of the active profile) / Decline. Closing it declines; the sender is told the answer (applied, saved as profile, declined, blocked, same).
- `GL.SettingsSearch` (`Classes/SettingsSearch.lua`) does the matching (every word in the section, page or card title or the setting itself, at least one in the setting; label matches first) and the case folding (Latin-1 and Cyrillic). Offline tests: `Tests/Offline/SettingsSearch.lua`.
- GDKP prices (`Pages/GDKPPrices.lua`): your prices (set, picked with `ItemPicker:attach` or imported, `fixed`) and remembered ones, edited in place through `GL.GDKP:setItemPrice` / `removeItemPrice` / `keepItemPrice` / `splitItemPrice` / `mergeItemPrices`, refreshed on `GL.GDKP_ITEM_PRICES_CHANGED`. Offline tests: `Tests/Offline/GDKPPrices.lua`.
- Rule lists (`Interface/Settings/RuleList.lua`, `SettingsWindow.RuleList.new(Config)`): a filterable item or name rule list with an add row (`ItemPicker`, or a "matches" select and text for names), selects per rule (`Config.Selects`), remove and clear buttons. Without rules only the add row shows. Lists with `Config.rename(Entry, pattern)` edit the name of the selected name rule below the list, its row shows the name while it's typed. `RuleList.checker(Parent, Row, { id, explain(Details) })` is the "Check an item" row. `RuleList.players(Parent, onSave(target), List?)` is the names box with "First one available" / "Random one" for anything that goes to specific players, saved as a `PackMule` target. Players type `ME` and `DISENCHANTER` for the stored `SELF` and `DE` (`PackMule:typedName`, `playerLabel`), in capitals only and in every language: character names never are, so `Disenchanter` is a player. Stored targets are still read in any case (`PackMule:placeholder`), older rules depend on it. `RuleList.selectedRule(build)` returns the `afterList`, `onSelect` and `typed` of a list whose selected rule gets an editor below it (`build(Panel, Line, selected, List)` returns `{ refresh(Entry, isNew, needsMore), save(), typed() }`, the row shows `typed()` until it's saved), names still being typed are saved to their own rule before another one is selected. Used by the Gargul Master Loot, PackMule and Auto roll rules.
- The Auto Loot section (named after the game's own option, translated like Blizzard's `AUTO_LOOT_DEFAULT_TEXT`) holds everything that hands out loot or rolls by itself: "Which one do I need?" (`Pages/LootGuide.lua`, `lootGuide`: a row per situation with its status and a "Set up" button), PackMule (`autoLoot`), Gargul Master Loot (`gmlSettings`) and Auto roll (`autoRoll`). Those three say when to use them in `seeAlso`, which links back to the guide. A new way to handle loot gets a row in the guide and the same `seeAlso`. Leave rows out of the list when they don't apply (master loot on Retail), search ignores `showIf`.
- PackMule (`Pages/AutomaticLoot.lua`, Auto Loot, hidden on Retail) edits the rules of the active `PackMule` profile (`GL.Profiles.NAMESPACE_PACKMULE`, `PackMule:activeRules` / `saveRules`) through `GL.PackMule` (`setQualityTarget`, `setItemTarget`, `setNameTarget`, `parseTarget`, `describeTarget`, `namePattern`, which keeps single spaces at the start and end); targets that don't parse show as "Custom". Auto roll (`Pages/AutoRoll.lua`, Auto Loot) edits the active `AutoRoll` profile through `GL.AutoRoll` (`setRule`, `setNameRule`, `setQualityRule`, `decide`): need, greed, pass or do nothing, for Gargul rolls, group loot or both. Gold and bind confirmations sit under General > Looting. `/gl pm` opens PackMule (Auto roll on Retail), `/gl ar` Auto roll. Always read rules through `activeRules`, a kept copy goes stale. `SettingsMigrations:splitPackMuleRules` moved old group loot rules into the Auto roll profiles each settings profile's characters use (backup in `PackMule.RulesBackup`), then `SettingsMigrations:movePackMuleRulesToProfiles` moved every settings profile's `PackMule.Rules` into shared PackMule profiles. Both pages pick their rules profile with `RuleList.profile(Parent, Row, namespace)`.
- Default mutators (`Pages/GDKPMutators.lua`): saved while typing. A line keeps its last valid values (`Line.Saved`) while something on it is wrong. Offline tests: `Tests/Offline/GDKPMutators.lua`.
- Style: `Theme.Settings`. Test harness: `Test:themeSettings()` / `Test:themeSettingsClose()`, your GDKP settings and item prices come back on close and on logout.

## Quick start contracts

`Interface/Onboarding.lua` (`GL.Interface.Onboarding`, `/gl start`), global `GargulUI_Onboarding_Window`:
- Public methods: `open(slide?)` (slide 1 by default), `close`, `showSlide(index)`, `changeLocale(locale)` (only remembers it as `pendingLocale`, Next on slide 1 applies it: the reload needs a button click), `applyLocale(locale)` (saves a reopen flag, then reloads), `changeTheme(name)`, `refreshControls`. `_init` reopens the guide on slide 2 after a language reload (`DB Utility.reopenQuickStart` holds the slide).
- Slide 1 starts with a card saying `/gl` opens the settings, below it is the `/gl locale` content, built by `Locale:buildPicker(Parent, { onLocale, onTheme, notice, perCharacter?, })` in `Interface/Locale.lua` (`Onboarding.Picker`, refreshed with `Locale:refreshPicker(Picker, locale)`; the tiles alone are `Locale:buildThemeTiles(Parent, onPick)` and `Locale:refreshThemeTiles(Tiles)`, the "Language and theme" settings page uses those): the language `UI.Select` and a tile per theme (`Picker.ThemeTiles`): a mini roll window pinned to that theme with `pinTheme`, styled like its `Window`, with a button in the active theme below it to pick the theme (`Tile.Pick`, "Use theme: %s", primary when picked; the active theme's tile also gets the animated border of highlighted loot, style `Theme.ThemePicker`). The `/gl locale` window (`GargulUI_Locale_Window`) adds the per-character checkbox and Cancel/Save; it previews themes and undoes them when closed without saving, the guide saves a picked theme right away.
- The last slide holds the compact bonus features tiles (see Bonus features contracts), clicking one leaves the guide open.
- Test harness: `Test:themeOnboarding()` / `Test:themeOnboardingClose()` in `Test.lua` stubs `applyLocale` (no reload) and `changeTheme` (not saved).

## Bonus features contracts

`Interface/BonusFeatures.lua` (`GL.Interface.BonusFeatures`, `/gl extras`), global `GargulUI_BonusFeatures_Window`. A curated list of lesser-known tools, GDKP, Softres and the like stay out:
- Public methods: `open`, `close`, `isVisible`, `buildTiles(Parent, { identifier, compact?, onPick?, })` (returns the Grid, `Grid.Tiles` holds the tiles), `refreshTiles(Tiles)`, `status(Feature)` (text, `UI.Chip` variant, explanation; nil hides the chip), `openFeature(Feature)`.
- Add a feature in `sections()`: `{ icon, name, description, command?, open?, canOpen?, status?, }`. Without `open` its slash command runs, `onPick` is skipped when `canOpen` returns false. Compact tiles move the description and command to the tooltip.
- Tiles refresh themselves while visible (settings, roster and worn gear events), `identifier` keeps the listeners of two grids apart. Styled by the `BonusFeatures` component.
- Test harness: `Test:themeBonusFeatures()` / `Test:themeBonusFeaturesClose()` in `Test.lua` stubs `status`.

## Gargul Master Loot contracts

Settings (`Pages/GargulMasterLoot.lua`, one page: `gmlSettings`) follow the layout of PackMule: By quality, By item, What happens to this item? There are no name rules on purpose: every player's Gargul decides for itself on every roll, names depend on the client language and older versions don't know them. `Mode:ruleForItem(Details, itemID, withOwnRules)` returns the action and what decided it, `Mode:itemAction` (real rolls) and "Check an item" both use it.

Quality actions (`GargulMasterLoot.QualityActions.<key>`) and item rules (`GargulMasterLoot.ItemRules[itemID]`) are `random`, `self`, `assign` or specific players: `players:` and a `PackMule` target (`Mode.playersAction(target)` / `Mode.actionPlayers(action)`, empty means nobody is picked yet). Other players only ever see `assign`, so older versions work and the names stay private. The master looter's `Monitor` assigns those items by itself (`playersSettleSeconds` / `playersWaitSeconds` in `Constants.lua`) and only opens `Assign` when nobody on the list can have the item. Legendary and untradable items only listen to item rules, without one they're `assign`. `Mode:ownQualityActions()` and `Mode:ownItemRules()` have the players, `qualityActions()` and `itemRules()` are what everyone else gets.

`Interface/GargulMasterLoot/`, called by `Classes/GargulMasterLoot/*`. Style: `Theme.MasterLoot`, names must be localized and the dialogs can only be left by answering them.
- `Assign` (global `GargulUI_GargulMasterLootAssign_Window`, the position keeps the old identifier `Gargul.Interface.GargulMasterLoot.Assign.Window`, scale `GargulMasterLoot.assignScale`): `open`, `refresh` (closes once nothing is pending). No close button. `UI.FullBagsIcon` marks "Keep it" when your bags are full.
- `OptIn`: `show(Request, callback(accepted))`, `hide(sessionID)`. Pooled dialogs, `Dialogs[sessionID]` with `Yes`, `No` and `GuildOption`.
- `ViolationPopup`: `report(Violation)`, `Violations`, `Window.Lines`. Opens near the top of the screen until moved.
- `RosterCheck`: `show(NotReady, { remove, retry, cancel, })`, `hide`.
- `Tests/Offline/GargulMasterLoot.lua` runs `OptIn` and `ViolationPopup` against fake widgets.
- Test harness: `Test:themeGargulMasterLoot()` / `Test:themeGargulMasterLootClose()`.

## Boosted rolls and plus ones contracts

- `Interface/BoostedRolls/Overview.lua` (`GL.Interface.BoostedRolls.Overview`, `/gl br`), global `GargulUI_BoostedRolls_Window`, position identifier `BoostedRollsOverview` (same as the old window): `draw` (opens or refreshes), `refreshTable` (`RollOff` and `BoostedRolls` call it after changing data), `setBroadcastProgress(text)`, `close`. A player list on the left; the selected player, or every item with a bonus ("Items" tab), on the right. Softres data shows the shared bonus and per item bonuses (edits stay local, there's no export or broadcast for it). Manual data has item boosts too: added with the item input (`ItemPicker:attach`), added to the player's points on that item, stored on the award as `AwardEntry.BRBoost` when used up, matched by item name like everything picked through `ItemPicker` (`ItemDataManager:keysByName`/`valueByName`), carried as `ItemID+Bonus` CSV columns and as `itemBoosts` next to the broadcast's `importString`. With either kind of data, winning an item uses up the winner's bonus on it, whatever they rolled with: `BoostedRolls:itemBonusOnWin` and `consumeOnWin`. The award dialog asks with a checkbox (`AwardDialog:open({ itemBoost })`, `usesItemBoost()`), awards without that dialog always use it up. Edits are shared when `BoostedRolls:sharesChanges()` ("Automatically share data" on), bundled and merged per player by `BoostedRolls:shareUpdate`; awards always share through `queueUpdate`. Scale `BoostedRolls.scale` (menu). Style: `Theme.BoostedRolls`.
- `Interface/PlusOnes/OverView.lua` (`GL.Interface.PlusOnes.Overview`, `/gl po`), global `GargulUI_PlusOnes_Window`, position identifier `PlusOnesOverview`: `draw`, `setBroadcastProgress(text)`, `close`. +/- update the row in place (no reordering) through `PlusOnes:queueUpdate`, hovering a row lists the player's latest awards. Scale `PlusOnes.scale`. Style: `Theme.PlusOnes`.
- `GL.Interface.TextImporter.new({ identifier, globalName, title, description, placeholder, import(text) })` (`Interface/TextImporter.lua`) builds the paste/preview/import window behind `GL.Interface.TMB.Importer`, `GL.Interface.BoostedRolls.Importer`, `GL.Interface.PlusOnes.Importer` and `GL.Interface.GDKP.ImportPrices` (`/gl importprices`, harness `Test:themeImportPrices()`). Optional: `preview(text)` (returns count, skipped, preview data and what's wrong; without it anything can be imported and `import` reports problems through `setStatus`), `hasData()` and `confirmation` (ask before replacing data), `keep(text)` (the confirmation's No imports too), `readyMessage`, `buildPreview(Body)` and `fillPreview(Widget, Data)`, `buildIntro(Body)` (below the description, field `Intro`), `wide` (more room for long instructions). Style: `Theme.TextImporter`. Methods: `draw`, `close`, `update(text)`, `setStatus(message, color?)` (safe while the window doesn't exist), `Input`.
- `GL.Interface.TextExport:open(title, text)` (`Interface/TextExport.lua`, `GargulUI_TextExport_Window`) shows text selected and ready to copy. `show(title, text, { width, height, highlightLimit, })` takes a full title; `GL:frameMessage` (bug report, raid CSV, comm trace, perf report) uses it.
- Test harnesses: `Test:themeBoostedRolls()` / `Test:themeBoostedRollsClose()` and `Test:themePlusOnes()` / `Test:themePlusOnesClose()` in `Test.lua`. Nothing is broadcast, your data and settings come back on close and on logout.

## Raid groups contracts

- `Classes/RaidGroups.lua` (`GL.RaidGroups`) is the data, `Interface/RaidGroups.lua` (`GL.Interface.RaidGroups`, `/gl groups`) the board: `open`, `close`, `refresh`, `openImport`, `previewImport(text)`. Globals `GargulUI_RaidGroups_Window`, `GargulUI_RaidGroupsImport_Window`, scale `UI.RaidGroups.scale`, style `Theme.RaidGroups`.
- Named rosters live in `DB Utility.RaidRosters` (`{ name, Slots, Tanks, Classes, }`, `Slots[(group - 1) * 5 + position]`, `Tanks` keyed by `RaidGroups:key(name)`) with `Utility.RaidRosterActive` as the index. `rosters()` moves the old `Utility.RaidGroupsString` over once. `parse(text)` takes a Wowhead comp link, a Raid-Helper export or a Gargul CSV (group 9 = tanks) and changes nothing, `exportRoster()` writes the CSV.
- Clicking an empty slot opens the `PlayerSelector` with `candidates(slot)`: `extras()` (sorted by name) and everyone in another group (`inactive`, picking one moves them). Typing adds someone who isn't in the group. New and pasted rosters ask for a name first (`Board:createRoster(Parsed?)`, prefilled with `defaultName()`).
- `missing(Names?)` and `invite(Names?)` default to the active roster. The soft-reserve overview's Invite button passes `SoftRes:playerNames()`.
- `sort()` makes one move at a time: `nextMove(Members, Planned)` picks it from the raid as it is now, `checkMove` waits until it's done. Players not on the roster stay put unless their group needs the room, main tank/assist roles are only cleared when a move fails.
- `invite()` from solo sends 4 invites at a time until someone accepts, then converts to a raid and invites the rest. Kick, disband and invite need `canManage()` (lead or assist).
- Offline tests: `Tests/Offline/RaidGroups.lua`.
- Only a `SecureActionButtonTemplate` button can set main tanks. It's parented over `Board.TankButton` out of combat only and leaves on `PLAYER_REGEN_DISABLED`, a protected child would lock the window in combat.
- Test harness: `Test:themeRaidGroups()` / `Test:themeRaidGroupsClose()` stubs invite, sort, kick, disband and tank assigning, your rosters come back on close and on logout.

## Gear contracts

`Interface/GearOverview.lua` (`GL.Interface.GearOverview`, `/gl gear`), global `GargulUI_GearOverview_Window`, position identifier `Gargul.Interface.GearOverview` (same as the old window):
- Public: `toggle`, `open`, `close`, `refresh` (does nothing while hidden), `isVisible`. A row per group member with a fixed column per slot (`SLOTS`), filled from `RollOff.EquippedGearByPlayer`. Clicking a row docks a `UI.GearPanel` to the window. Inspected gear is faded with a warning icon.
- Icons are only filled again when their item changes (`fillIcon`), there can be hundreds of them.
- Clicking slot headers fills `PickedSlots` (in click order, until `/reload`): those columns move to the front with a border around their header (`Theme.GearOverview.pickedSlot`) and rows only show them, the other headers stay dimmed so they can be picked too. Right-click shows all slots again. Row icons aren't tied to a slot, `fillRow` sets `Icon.Slot`.
- `export()` (menu) shows `csv()` in `TextExport`: a line per player, item name and ID per visible slot.
- Settings: `GearOverview.rows` (bottom grip), `GearOverview.scale` (menu). Style: `Theme.GearOverview`.
- Test harness: `Test:themeGear()` / `Test:themeGearClose()` swaps in fake gear for a simulated group.

## Bag check contracts

- `Classes/BagInspector.lua` (`GL.BagInspector`) is the data, `Interface/BagInspector.lua` (`GL.Interface.BagInspector`, `/gl inspect [IDs or links]`) the window: `open`, `close`, `isVisible`, `refresh` (does nothing while hidden), `sortBy(itemID?)`. Global `GargulUI_BagInspector_Window`, position identifier `BagInspector`. A row per group member, a column per item, 12 items at most (`maxItems`). The window widens past `Theme.BagInspector.columns` columns.
- Lists live in `DB Utility.BagInspector` (`{ Items, Lists = { { name, Items, }, }, active, }`, items are `{ id, required, }`). `Items` is the unsaved list, `active` is 0 for that one. Go through `items()`, `add`, `remove`, `setRequired`, `activate`, `saveList`, `renameList`, `deleteList` and `clear`, they keep the window and the questions up to date.
- Adding an item asks the group about just that item, bundled for .3 seconds. `refresh()` forgets every answer and asks again, opening the window does too. Players who join or come online are whispered about everything asked so far. In a group it takes lead, assist or master looter (`canInspect`).
- The comm format is shared with older versions: a list of item ID strings, answered with counts under exactly those keys. No answer within 5 seconds is "No response", an answer that comes in later still counts.
- Items sharing a name count as one (`itemIDs`, 8 IDs at most). `players()` returns everyone with `status`, `Counts` and `Short` in item order, `Counts` has holes where an answer is missing.
- `Gargul_ItemData` keeps common and uncommon consumables apart in `_consumables` (`DB.ConsumableData`), only searched with `includeConsumables` (`ItemPicker:attach`, `ItemDataManager:search` and `itemIDsNamed`). `DB.ConsumablesScanned` marks the one-time scan for players who scanned before those were kept. `checkForUpdate` plans a scan (`DB.Populating`) after a game update: a new build looks for unknown items, a new interface version or `/gl rescanitems` also checks known ones again (`DB.RecheckFrom` is how far that got). Items that don't load stay unknown, so the next scan retries them.
- Settings: `BagInspector.rows` (bottom grip), `BagInspector.scale` (menu). Style: `Theme.BagInspector`.
- Offline tests: `Tests/Offline/BagInspector.lua`.
- Test harness: `Test:themeBagInspector()` / `Test:themeBagInspectorClose()` fakes the answers in `BagInspector.send`, your lists come back on close and on logout.

## Side panel contracts

`UI.SidePanel(globalName?)` (`UI/Widgets/SidePanel.lua`) is a themed panel stuck to a game frame: `title`, `dock(Host, offsetY?)`, `open`, widgets go in `Panel.Body`. `dock` makes it a child of the host, it stays closed once the host closes. Add all widgets before `dock`: on Forever's gamepad interface (`GL.IsGamepadUI()`), creating frames inside an open game window gets the action bars blocked. Style: `Theme.SidePanel`, surface from `Theme.Window`.
- `GL.Interface.GDKP.TradePanel` (`Interface/GDKP/TradePanel.lua`, global `GargulUI_GDKPTrade_Window`): `open(Details, Host?)`, `close`. `GDKPSession:tradeInitiated` fills it.
- `GL.Interface.ShortcutKeysLegend` (`draw(Host?)`, `close`) and `GL.Interface.ReminderToAssignLootUsingGargul` (`draw(Host?)`, `close`), right-click turns them off.
- `GL.TradeWindow:createGoldWarning(Parent?)` builds the gold warning boxes (`message(text)` after showing it, grows with the text), style `Theme.TradeGold`.
- `GL.TradeWindow:createAnnounceBar(Parent?)` builds the "Announce Trade" checkbox (`CheckBox`) and its cogwheel (`SettingsButton`), style `Theme.TradeAnnounce`. `fitWidth` shortens the label when something sits to its right, UI addons move the Trade button. Globals `GargulAnnounceTradeDetails` and `TradeWindowAnnouncementBox`.
- Test harness: `Test:themeSidePanels()` / `Test:themeSidePanelsClose()`.

## Profiler window contracts

`Classes/Profiler.lua` (`GL.Profiler`, the "addon usage" setting), global `GargulUI_Profiler_Window`, position identifier `Profiler` (same as the old window):
- Public: `draw`, `close` (both used by the setting and `bootstrap.lua`). The title bar's close button also turns the `profilerEnabled` setting off. `/gl perf` shows the window while it tracks, and hides it afterwards unless the setting is on.
- CPU comes from `C_AddOnProfiler` (ms per frame, no `scriptProfile` needed), refreshed every second. Memory only every 10 seconds, measuring it is expensive.
- Test harness: `Test:themeProfiler()` / `Test:themeProfilerClose()`.

## Dialog contracts

`Interface/Dialogs/` (all built on `UI.Dialog`, pooled windows, position shared as `PopupDialog`):
- `PopupDialog:open({ question, OnYes, OnNo, OnCancel, OnClose, withCancel, closeOnEscape, })`. `PopupDialog.Current` is the last window, `Current.Yes`/`No`/`Cancel` are its buttons (the E2E tests click them). Globals `GargulUI_PopupDialog_Window<n>`.
- `ConfirmWithSingleInputDialog:open({ question, OnYes(text), OnNo(text), inputValue, focus, selected, })` (`selected` selects `inputValue` so typing replaces it), `HyperlinkDialog:open({ description, hyperlink, OnConfirm(value), closeOnConfirm, })` (returns the window), `IncomingPlusOneDataDialog:open` and `IncomingBoostedRollDataDialog:open({ question, sender, OnYes, OnNo, })` (made by `IncomingDataDialog:new`).
- `MasterLooterDialog:draw`/`close`, global `GargulUI_MasterLooterDialog_Window`.
- `GL.Interface.PlayerSelector` (`Interface/PlayerSelector.lua`, picks the disenchanter, who gets an item or who goes in a raid group): `draw(description, PlayerNames, callback(playerName))` for group members, `open({ description, Players, onPick(Player), onOther(name)?, })` for any `UI.PlayerGrid` players (`onOther` allows typing someone who isn't listed), `close`, `isVisible`, `Details` (what it's open for). Global `GargulUI_PlayerSelector_Window`, position identifier `PlayerSelector`. The disenchant E2E test clicks `PlayerSelector.Grid.Tiles` (a `UI.PlayerGrid`) and checks `PlayerSelector.Window`.
- Test harness: `Test:themeDialogs()` / `Test:themeDialogsClose()` in `Test.lua` (also opens a question with an item link and the player selector).
