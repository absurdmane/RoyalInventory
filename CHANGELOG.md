# Changelog

## 1.2.0 (Vanilla UI Library)

- Rebuilt on Vanilla UI Library (API 1.4.7 or later), which is now required.
- Settings in game with Vanilla Mod Menu (optional): Options → Mods → Royal Inventory.
- Category filters: a column of icons left of the list (healing, cures, buffs, other; slash, blunt, pierce, magic, energy).
- Controller support: LT / RT switch the filters, the right stick (R3) marks a favorite (`GamepadFavoriteKey`).
- Favorites are shared by all save slots and kept in favorites_vul.txt; 1.1's favorites.txt is read once and left as it is.
- Favorites: F on the selected item by default (`FavoriteKey`; old values such as `MiddleMouseButton` still work on the tile under the mouse), optional prefix and color (`ApplyPrefix`, `FavoritePrefix`, `ApplyColor`, `FavColor`), sound (`PlaySound`), first in the list (`SortFavoritesToTop`). `Favorites` and `FavoriteIconScale` are no longer read.
- Category and rotate keys default to A / D.
- Size of the "E" when the diamond is off (`EquippedIconScale`).
- Russian texts for the settings.
- Chinese (Simplified and Traditional) texts for the settings, the Favorite hint and the popup's favorite button.

## 1.1.0

- Favorites: the Favorite button in the item popup, or the middle mouse button on a tile (configurable), marks an item. A favorite has a star on its tile and comes first in the list. Every save slot has its own favorites, kept in favorites.txt in the mod's folder, not in the game's saves.
- The keys bound to the weapon slots in the game's controls (and to the throwing weapon slots, if bound) put the weapon under the mouse into that slot, or take it out of it.
- Equipped items are marked with the same diamond as items in the quick slot, instead of the "E" (configurable).

## 1.0.4

- The Unequip and Inspect buttons in the item popup work again.

## 1.0.3

- With only one or two items in a category, the tiles are no longer stretched over the whole list.

## 1.0.2

- Fixed a rare crash when clicking an item in the inventory.

## 1.0.1

- Switching the category no longer shows the first item over the whole list for a frame.
- The previous / next category hint no longer blinks when the selection changes.
- Switching to a category with many items is faster.

## 1.0.0

- The inventory list as a grid of square tiles with the count in the corner.
- The selected item's name as a heading above its description, with the weapon's level next to it.
- Weapon stats as lines between the heading and the description, with the power's level bonus applied.
- The panel under the list is taller and its description text smaller (configurable).
- A click on an item opens a popup at the mouse (equip slots or Use / Add To Quick Slots, Unequip, Inspect) instead of the inspect window.
- The inspect window has the same heading, level and stat lines; the 3D view is as tall as the description.
- Key items, treasures and other items without actions open the inspect window right away.
- Q / E turn the item in the inspect window (configurable); the right rotate hint says Rotate Right.
- A click no longer scrolls the list when the tile is already in view.
- A more compact menu: level and EXP in one row, coins in the stats panel, short resistance names, no bottom bar (button hints in the top bar, a taller list).
- Left / Right move between tiles; Q / E switch the category (configurable).
