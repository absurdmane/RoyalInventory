# Royal Inventory for Queen's Domain

A UE4SS Lua mod for **Queen's Domain**. The inventory in the Status & Inventory menu is a long list with one row per item, so with a lot of items you scroll a lot. Royal Inventory shows it as a grid of square tiles instead, and makes the menu around it easier to use, while everything keeps the game's own look: the mod reuses the game's widgets, styles and texts.

## What it does

- The inventory list becomes a grid: 8 tiles in a row by default, each with only the item icon.
- The item count is in the bottom-right corner of the tile. Items the game shows without a count (weapons, keys and so on) stay without one.
- The selected item's name is shown as a heading above its description, with the weapon's level next to it.
- Weapon stats are lines between the heading and the description: the power with its level bonus applied and the base power in brackets ("14 (11) Slash"), then speed, return or cell cost.
- A click on an item opens a small popup at the mouse instead of the item's inspect window: the equip slots for weapons, throwables and accessories, Use and Add To Quick Slots for other items, plus Unequip (for equipped items) and Inspect.
- Inspect opens the inspect window laid out the same way: heading with the level, stat lines, description; the 3D view as tall as the description, with Close under it.
- Key items, treasures and other items without actions open the inspect window right away.
- In the inspect window, A / D turn the item (the game's [ / ]; configurable); the hints show the new keys, and the right one says Rotate Right.
- A click no longer scrolls the list when the tile is already in view.
- A more compact menu: the level with EXP to next and total EXP in one row, the coins under it, resistances named by the status ("Poison" for "Poison Res", in the game's language); no bottom bar, so the list is taller, and the button hints are in the top bar.
- Left / Right move between tiles instead of paging the list (Page Up / Page Down still page).
- A / D switch the category (the game's 1 / 2; configurable).
- Category filters: a column of icons left of the list narrows the category to healing, cures, buffs or other items, or to slash, blunt, pierce, magic or energy weapons.
- Controller support: the gamepad keeps LB / RB for the category, LT / RT switch the filters, and the right stick (R3, configurable) marks a favorite.
- Favorites: the Favorite button in the item popup, or F on the selected item (configurable; a mouse button such as `MiddleMouseButton` works on the tile under the mouse), marks an item. A favorite has a star on its tile and comes first in the list (in the all-items category, at the top of the whole list). The favorites are kept in `favorites_vul.txt` in the mod's folder, not in the game's saves, and are shared by all save slots; on the first run the favorites from 1.1's `favorites.txt` (all save slots) are taken over, and that file is left as it is.
- The keys bound to the weapon slots in the game's controls (and to the throwing weapon slots, if bound) put the weapon under the mouse into that slot, or take it out of it.
- Equipped items are marked with the same diamond as items in the quick slot, instead of the "E".

Selection, using and equipping items are still done by the game.

## Install

1. Install [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS/releases) (v4.0.0 or later) into `QueensDomain\Binaries\Win64`, next to `QueensDomain-Win64-Shipping.exe`.
2. Install Vanilla UI Library (API 1.4.7 or later): its `VanillaUILibrary` folder goes into `QueensDomain\Binaries\Win64\ue4ss\Mods\`, enabled.
3. Put the `RoyalInventory` folder into `QueensDomain\Binaries\Win64\ue4ss\Mods\`.
4. Optional: Vanilla Mod Menu, to change the settings in game.

From a clone of this repository you can run `install.ps1` instead of step 3: it finds the game in your Steam libraries (or takes `-GameDir`, or `GameDir` from `local.psd1`) and keeps an existing `config.lua`.

## Configuration

`ue4ss\Mods\RoyalInventory\Scripts\config.lua`. The grid always fills the width of the list, so the tile size follows from `Columns`; gap and paddings are in units of a tile 80 wide. Restart the game after editing (or reload mods with UE4SS hot reload).

With Vanilla Mod Menu installed, the same settings are in the game's Options → Mods → Royal Inventory. Changes apply the next time the inventory opens; changed keys need a restart.

| Key | Default | Meaning |
|---|---|---|
| `Columns` | `8` | tiles in a row |
| `Gap` | `4` | gap between tiles |
| `IconPadding` | `6` | space between the tile's edge and the icon |
| `CountPadding` | `2` | space between the tile's edge and the count / badges |
| `CountBottomPadding` | `-10` | space between the tile's bottom and the count's text line (negative = lower) |
| `EquippedDiamond` | `true` | an equipped item is marked with the quick slot diamond instead of the game's "E" |
| `EquippedIconScale` | `0.67` | size of the "E" relative to the game's (when `EquippedDiamond` is `false`) |
| `QuickSlotIconScale` | `2` | size of the quick slot diamond relative to the game's |
| `BadgeShift` | `5` | both badges are moved this much right and down from the top-left corner |
| `CategoryIconScale` | `0.7` | size of the category icons above the list, `1` = unchanged |
| `ShowTitle` | `true` | item name as a heading above the description |
| `TitleSpacing` | `6` | space under the heading |
| `DescriptionPanelHeight` | `1.25` | height of the panel under the list (heading, stats, description) relative to the game's |
| `DescriptionScale` | `0.72` | size of the description text relative to the game's |
| `StatsScale` | `0.8` | size of the weapon stats relative to the game's |
| `LevelNextToTitle` | `true` | weapon level and its bar to the right of the heading (one line less in the stats) |
| `ShowLevelLabel` | `false` | keep the "Level:" label there; `false` = only the number and the bar |
| `StatLines` | `true` | weapon stats as lines between the heading and the description, scrolling with them: power, bonus and damage type, then speed, return or cell cost; `false` = the game's layout in its own box |
| `PreviousCategoryKey`, `NextCategoryKey` | `"A"`, `"D"` | keyboard keys for switching the category, `""` = the game's 1 / 2 |
| `RotateLeftKey`, `RotateRightKey` | `"A"`, `"D"` | keyboard keys for turning the item in the inspect window, `""` = the game's [ / ] |
| `ItemPopup` | `true` | a click on an item opens the popup at the mouse; `false` = the game's inspect window |
| `PopupScale` | `0.8` | size of the popup relative to the game's dialogs |
| `CompactStatus` | `true` | level and EXP in one row, coins in the stats panel, short resistance names, no bottom bar (button hints in the top bar) |
| `FreeLeftRight` | `true` | Left / Right move between tiles instead of paging the list |
| `WeaponSlotKeys` | `true` | the weapon slot keys put the weapon under the mouse into that slot or take it out |
| `FavoriteKey` | `"F"` | key that sets or clears the favorite: a keyboard key on the selected item, a mouse button on the tile under the mouse (UE key names as before: `MiddleMouseButton`, `ThumbMouseButton`, `F`, `PageUp`, ...); `""` = only the popup button; ignored while Mark Favorite Items is enabled |
| `GamepadFavoriteKey` | `"Gamepad_RightThumbstick"` | gamepad button for the same, `""` = none |
| `SortFavoritesToTop` | `true` | favorites come first in the list |
| `ApplyPrefix`, `FavoritePrefix` | `true`, `"★"` | the prefix before a favorite's name |
| `ApplyColor`, `FavColor` | `true`, gold | paint a favorite's star and heading with `FavColor` |
| `PlaySound` | `true` | the menu click when a favorite is set or cleared |
| `Debug` | `false` | write service messages to `ue4ss\UE4SS.log` |

## How it works

The game fills the menu's list panel itself, with one entry widget per item. The mod puts a wrapping panel in place of that list and points the menu at it, so the game keeps adding its own entries, now laid out in rows. The grid has a fixed design width and sits in a scale box that fits it to the width of the list, so there are always as many tiles in a row as configured. Each entry is then made square: the name is hidden, the icon fills the tile and the count goes to the corner. The menu reads its keys from small data assets; the mod edits their key lists in memory.

The heading and the stat lines are the mod's own text blocks; the game keeps filling its own (now invisible) stats, and the lines copy their texts. The popup is one of the game's own dialogs (the equip dialog or the item action dialog), restyled the same way and moved to the mouse; its buttons run the game's own actions (for Add To Quick Slots, which the game's dialog reaches only by a key, the mod calls the same action on a click).

Since 1.2 the grid, the popup, the filters and the hints are built with Vanilla UI Library, which restores the game's widgets when the menu closes or the mod is reloaded.

Errors always go to `ue4ss\UE4SS.log` with the prefix `[RoyalInventory]`; with `Debug = true` service messages go there too. When reporting a problem, please attach that log.

## License

MIT © absurdmane, see [LICENSE](LICENSE).
