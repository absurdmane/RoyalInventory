-- Royal Inventory settings.
-- The grid always fills the width of the list, so the tile size follows from Columns.
-- Gap and paddings are in units of a tile 80 wide (they scale together with the tiles).
-- Restart the game after changing settings or updating the mod.
-- With Vanilla Mod Menu installed these settings are also available in Options -> Mods.
return {
    -- Tiles in a row.
    Columns = 8,

    -- Gap between tiles.
    Gap = 4,

    -- Space between the tile's edge and the item icon.
    IconPadding = 6,

    -- Space between the tile's edge and the item count (bottom-right corner) and the badges
    -- (top-left corner).
    CountPadding = 2,

    -- Space between the tile's bottom edge and the count's text line. The line has some empty
    -- room under the digits, so 0 still leaves a gap; negative values move the count lower.
    CountBottomPadding = -10,

    -- true: an equipped item is marked with the same diamond as an item in the quick slot;
    -- false: with the game's "E".
    EquippedDiamond = true,

    -- Size of the badges in the top-left corner, relative to the game's own:
    -- "E" (equipped, when EquippedDiamond is false) and the diamond.
    EquippedIconScale = 0.67,
    QuickSlotIconScale = 2,

    -- Both badges are moved this much right and down from the top-left corner.
    BadgeShift = 5,

    -- Size of the category icons above the list, relative to the game's (1 = unchanged).
    CategoryIconScale = 0.7,

    -- true: show the selected item's name as a heading above its description.
    ShowTitle = true,

    -- Space under that heading.
    TitleSpacing = 6,

    -- Height of the panel under the list (heading, stats, description), relative to the game's.
    DescriptionPanelHeight = 1.25,

    -- Size of the description text and of the weapon stats in the panel under the list, relative
    -- to the game's. The inspect window keeps the game's sizes.
    DescriptionScale = 0.72,
    StatsScale = 0.8,

    -- true: the weapon level (with its bar) goes to the right of the heading, so the weapon stats
    -- take one line less.
    LevelNextToTitle = true,

    -- true: keep the "Level:" label there; false: only the number and the bar.
    ShowLevelLabel = false,

    -- true: the weapon stats go between the heading and the description as lines, read left to
    -- right (power, bonus and damage type; then speed, return or cell cost), and scroll with the
    -- text; false: they keep the game's layout in their own box.
    StatLines = true,

    -- Keyboard keys that switch the inventory category, instead of the game's 1 and 2.
    -- Key names as in UE4SS (Q, E, Tab, PageUp, ...). "" = keep the game's key.
    -- The gamepad keeps its own buttons (LB / RB).
    PreviousCategoryKey = "Q",
    NextCategoryKey = "E",

    -- Keyboard keys that turn the item in the inspect window, instead of the game's [ and ].
    -- "" = keep the game's key.
    RotateLeftKey = "Q",
    RotateRightKey = "E",

    -- true: a click on an item opens a small popup at the mouse (equip slots, or Use and Add To
    -- Quick Slots; Unequip and Inspect) instead of the item's inspect window; Inspect opens it.
    ItemPopup = true,

    -- Size of that popup relative to the game's dialogs.
    PopupScale = 0.8,

    -- true: a more compact menu. The stats panel shows the level with EXP to next and total EXP in
    -- one row, the coins under it, and the resistances by the status name ("Poison" for "Poison
    -- Res", in the game's language). The bottom bar goes: the columns and the list get its height,
    -- the button hints move to the top bar.
    CompactStatus = true,

    -- true: Left / Right (arrows and d-pad) move between tiles instead of paging the list.
    -- Page Up / Page Down still page.
    FreeLeftRight = true,

    -- true: the keys bound to the weapon slots in the game's controls (and to the throwing weapon
    -- slots, if bound) put the weapon under the mouse into that slot, or take it out of it.
    WeaponSlotKeys = true,

    -- true: favorites. A favorite item has a star on its tile and comes first in the list;
    -- every save slot has its own favorites, kept in favorites.txt in the mod's folder (not in the
    -- game's saves). Set or clear one with the Favorite button in the item popup, or with
    -- FavoriteKey.
    Favorites = true,

    -- Key that sets or clears the favorite: a keyboard key works on the selected item, a mouse
    -- button (MiddleMouseButton, ThumbMouseButton) on the tile under the mouse. UE key names
    -- (F, PageUp, MiddleMouseButton, ...) or UE4SS ones (PAGE_UP, XBUTTON_ONE, ...);
    -- "" = only the popup button.
    FavoriteKey = "F",

    -- Gamepad button for the same action. "" = no gamepad button.
    GamepadFavoriteKey = "Gamepad_RightThumbstick",

    -- true: favorite items go first in the list.
    SortFavoritesToTop = true,

    -- true: put FavoritePrefix before the favorite item's name.
    ApplyPrefix = true,
    FavoritePrefix = "★",

    -- true: paint the favorite's star and heading with FavColor.
    ApplyColor = true,
    FavColor = {R = 0.85, G = 0.69, B = 0.25, A = 1},

    -- true: play the menu click when a favorite is toggled.
    PlaySound = true,

    -- true: write service messages to ue4ss\UE4SS.log (for debugging).
    Debug = false,
}
