--[[
    Royal Inventory (UE4SS Lua mod for Queen's Domain)

    Shows the inventory list of the Status & Inventory menu as a grid of square tiles: only the
    item icon, with the count in the bottom-right corner. The selected item's name goes above its
    description as a heading, with the weapon's level next to it and its stats as lines under it.
    A click on an item opens a small popup at the mouse (the game's equip or item action dialog)
    instead of the inspect window; its Inspect button opens the inspect window, laid out like the
    menu's description.

    How it works
    ------------
    The menu is the widget blueprint GameMenu. Its list:
        SizeBox_5 > Border_3 > ScrollBox_211 > Inventory (VerticalBox, variable "Inventory")
    The game fills "Inventory" itself: on every category change it clears it and adds one
    InventoryEntry per item (an FS_Button over an ItemDisplay: icon, name, count, badges).
    Focus, selection, the description and every item action stay the game's.

    The mod puts a UniformGridPanel into the ScrollBox in place of that VerticalBox and points the
    menu's "Inventory" variable at it, so the game keeps adding its entries there. The game only
    uses generic panel calls on it (ClearChildren, AddChild, GetChildAt, GetChildrenCount). Each
    entry gets its cell (row = index / Columns, column = index % Columns) and is made square (name
    hidden, icon stretched over the tile, count in the bottom-right corner) as the game adds it, in
    the hook on the entry's Construct, so no frame shows the entries as the game made them. Whether the count is shown at all is still decided by the game
    (ShowCountInInventory / Unstackable in the item data).

    Size: the tiles are BASE_TILE square, and the grid sits in a ScaleBox set to "scale to fit X":
    the engine scales the whole grid to the width of the list, with nothing to measure from Lua
    (cached geometry reads back as zero there). A Spacer next to the grid in an Overlay is exactly
    Columns cells wide, so a grid with only one or two items is scaled the same as a full one. A WrapBox does not
    work here: inside a ScaleBox it wraps at the width it is given, which is its own desired width,
    and collapses to one tile per row.

    The heading: a text block with the game's item name style is put above the menu's description
    (FS_DescriptionText). Every tick of the menu it gets the selected item's name and shows while the
    description text is not empty. The game's weapon stats stay where they are, invisible, as the
    source of the stat lines. The inspect window gets the same column.

    Scrolling: the menu scrolls the selected entry into view with a padding made for a list of
    rows; for the grid's ScrollBox the mod sets that padding to 0.

    Keys: the menu reads its keys from data assets (/Game/UI/Input/*): PrevTab / NextTab switch the
    category, ListPageUp / ListPageDown page the list (also on Left / Right). The mod edits their
    key lists in memory.
]]

local cfg = require("config")

local VERSION = "1.1.1"
local TAG = "[RoyalInventory] "
local function log(msg) print(TAG .. tostring(msg) .. "\n") end
local function info(msg) if cfg.Debug then log(msg) end end

local PATH_MENU_TICK = "/Game/UI/Menus/GameMenu.GameMenu_C:Tick"
local PATH_PREV_TAB = "/Game/UI/Input/PrevTab.PrevTab"
local PATH_NEXT_TAB = "/Game/UI/Input/NextTab.NextTab"
local PATH_PAGE_UP = "/Game/UI/Input/ListPageUp.ListPageUp"
local PATH_PAGE_DOWN = "/Game/UI/Input/ListPageDown.ListPageDown"
local KEY_ICON_DIR = "/Game/UI/Input/Images/"
local MENU_CLASS = "GameMenu_C"
local NAME_PREFIX = "RoyalInventory_"

local VIS_VISIBLE, VIS_COLLAPSED, VIS_HIDDEN, VIS_HIT_TEST_INVISIBLE = 0, 1, 2, 3
local VIS_SELF_HIT_TEST_INVISIBLE = 4
local H_RIGHT, V_CENTER, V_BOTTOM = 3, 2, 3
local SIZE_FILL = 1
local STRETCH_SCALE_TO_FIT_X = 3
local STRETCH_USER_SPECIFIED = 7

-- Design size of a tile; the ScaleBox scales the whole grid to the list width, so this only sets
-- the proportions of gaps and paddings to the tile.
local BASE_TILE = 80

local COLUMNS = math.max(1, math.floor(cfg.Columns or 8))
local GAP = math.max(0, cfg.Gap or 4)
local ICON_PAD = math.max(0, cfg.IconPadding or 6)
local COUNT_PAD = math.max(0, cfg.CountPadding or 2)
local GRID_CLASS = "UniformGridPanel"
local BADGE_SHIFT = cfg.BadgeShift or 5
local DESC_SCALE = cfg.DescriptionScale or 0.72
local TITLE_TOP_PADDING = 12 -- above the heading in the menu: the panel's top edge is right over it
local STATS_SCALE = cfg.StatsScale or 0.8
local MOVE_LEVEL = cfg.LevelNextToTitle ~= false
local SHOW_LEVEL_LABEL = cfg.ShowLevelLabel == true
local STAT_LINES = cfg.StatLines ~= false

-------------------------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------------------------

local function isValidCall(o) return o:IsValid() end
local function valid(o)
    if o == nil then return false end
    local ok, r = pcall(isValidCall, o) -- no closure: this runs thousands of times per list
    return ok and r == true
end

local function addr(o)
    if not valid(o) then return nil end
    return o:GetAddress()
end

local classCache = {}
local function class(path)
    local c = classCache[path]
    if not valid(c) then
        c = StaticFindObject(path)
        classCache[path] = c
    end
    return c
end

local function pathOf(obj)
    local full = obj:GetFullName()
    return full:match("^%S+%s+(.+)$") or full
end

local function className(obj)
    local ok, n = pcall(function() return obj:GetClass():GetFName():ToString() end)
    return ok and n or ""
end

local function objName(obj)
    local ok, n = pcall(function() return obj:GetFName():ToString() end)
    return ok and n or ""
end

-- Widget of a UserWidget by its designer name (works whether or not it is exposed as a variable).
-- A name that was once not found as a variable goes straight to the lookup by path from then on:
-- a failed property read raises a Lua error, which is slow. treePath: the path of the widget's
-- WidgetTree, when the caller has it (it takes building the full name).
local notVariable = {}
local function readProp(o, name) return o[name] end
local function findWidget(userWidget, name, treePath)
    if not valid(userWidget) then return nil end
    if not notVariable[name] then
        local ok, w = pcall(readProp, userWidget, name)
        if ok and valid(w) then return w end
        notVariable[name] = true
    end
    if not treePath then
        local tree = userWidget.WidgetTree
        if not valid(tree) then return nil end
        treePath = pathOf(tree)
    end
    local found = StaticFindObject(treePath .. "." .. name)
    if valid(found) then return found end
    return nil
end

local function findOuterOfClass(obj, wanted)
    local o = obj:GetOuter()
    for _ = 1, 12 do
        if not valid(o) then return nil end
        if className(o) == wanted then return o end
        o = o:GetOuter()
    end
    return nil
end

local errorCount = 0
local function reportError(where, err)
    errorCount = errorCount + 1
    if errorCount <= 5 or errorCount % 600 == 0 then
        log(string.format("error in %s (#%d): %s", where, errorCount, tostring(err)))
    end
end

local buildId = tostring(os and os.time and os.time() or 0) .. "_" .. tostring(math.random(1000, 9999))
local uid = 0
local function newWidget(classPath, outer, base)
    uid = uid + 1
    local name = string.format("%s%s_%s_%d", NAME_PREFIX, base, buildId, uid)
    local obj = StaticConstructObject(class(classPath), outer, FName(name))
    if not valid(obj) then error("could not create " .. classPath) end
    return obj
end

local function isOurs(w)
    return valid(w) and objName(w):sub(1, #NAME_PREFIX) == NAME_PREFIX
end

-- Our widgets are named NAME_PREFIX .. base .. "_" .. build .. "_" .. n; this returns the base.
local function kind(w)
    if not valid(w) then return nil end
    return objName(w):match("^" .. NAME_PREFIX .. "(%a+)_")
end

-- Stretch a CanvasPanel child over its panel, inset by `pad` on every side (by `bottom`, if given,
-- at the bottom; negative = past the panel's edge).
local function isCanvasSlot(slot)
    return valid(slot) and slot:IsA(class("/Script/UMG.CanvasPanelSlot"))
end

local function fillCanvasSlot(w, pad, bottom)
    if not valid(w) then return end
    local slot = w.Slot
    if not isCanvasSlot(slot) then return end
    slot:SetAutoSize(false) -- an auto-sized slot keeps its desired size and ignores the offsets
    slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
    slot:SetAlignment({ X = 0, Y = 0 })
    slot:SetOffsets({ Left = pad, Top = pad, Right = pad, Bottom = bottom or pad })
end

-- Pin a CanvasPanel child to a corner of its panel at its own size: ax, ay = 0 or 1 (left/top or
-- right/bottom), pad = distance from the corner.
local function pinCanvasSlot(w, ax, ay, pad)
    if not valid(w) then return end
    local slot = w.Slot
    if not isCanvasSlot(slot) then return end
    slot:SetAnchors({ Minimum = { X = ax, Y = ay }, Maximum = { X = ax, Y = ay } })
    slot:SetAlignment({ X = ax, Y = ay })
    slot:SetPosition({ X = ax == 0 and pad or -pad, Y = ay == 0 and pad or -pad })
    slot:SetAutoSize(true)
end

-------------------------------------------------------------------------------------------------
-- Keys (data assets the menu reads its input from)
-------------------------------------------------------------------------------------------------

local DIGIT_ICONS = { One = "1Key", Two = "2Key", Three = "3Key", Four = "4Key" }

local function keyIcon(key)
    local base = DIGIT_ICONS[key] or (#key == 1 and key:upper() .. "Key") or key
    local path = KEY_ICON_DIR .. base .. "." .. base
    local tex = StaticFindObject(path)
    if not valid(tex) and LoadAsset then
        local ok, t = pcall(LoadAsset, path)
        if ok then tex = t end
    end
    return valid(tex) and tex or nil
end

-- Rewrite the key names of a binding asset: fn(name) returns the new name or nil to keep it.
local function rewriteKeys(asset, fn)
    local changed = {}
    asset.Bindings:ForEach(function(_, elem)
        local key = elem:get()
        local name = key.KeyName:ToString()
        local new = fn(name)
        if new and new ~= name then
            key.KeyName = FName(new)
            changed[#changed + 1] = name .. " -> " .. new
        end
    end)
    return changed
end

local patchedAssets = {}

local function patchCategoryKey(path, key)
    if not key or key == "" then return true end
    local asset = StaticFindObject(path)
    if not valid(asset) and LoadAsset then pcall(function() asset = LoadAsset(path) end) end
    if not valid(asset) then
        if not patchedAssets[path .. "?"] then info(path .. ": not loaded yet") end
        patchedAssets[path .. "?"] = true
        return false
    end
    if patchedAssets[path] == asset:GetAddress() then return true end
    local changed = rewriteKeys(asset, function(name)
        if name:match("^Gamepad") then return nil end
        return key
    end)
    local icon = keyIcon(key)
    if icon then
        asset.MKBIcon = icon
    else
        log("no hint icon in the game for key " .. key .. "; the hint keeps the old icon")
    end
    patchedAssets[path] = asset:GetAddress()
    info(path .. ": " .. table.concat(changed, ", "))
    return true
end

local PAGE_KEYS = { Left = true, Right = true, Gamepad_DPad_Left = true, Gamepad_DPad_Right = true }

local function freeLeftRight(path)
    local asset = StaticFindObject(path)
    if not valid(asset) then return false end
    if patchedAssets[path] == asset:GetAddress() then return true end
    local changed = rewriteKeys(asset, function(name)
        if PAGE_KEYS[name] then return "None" end
        return nil
    end)
    patchedAssets[path] = asset:GetAddress()
    info(path .. ": " .. (#changed > 0 and table.concat(changed, ", ") or "nothing to change"))
    return true
end

local function patchKeys()
    local ok, err = pcall(function()
        -- not set in the config: Q / E; "" keeps the game's 1 / 2
        local prev, nxt = cfg.PreviousCategoryKey, cfg.NextCategoryKey
        local a = patchCategoryKey(PATH_PREV_TAB, prev == nil and "Q" or prev)
        local b = patchCategoryKey(PATH_NEXT_TAB, nxt == nil and "E" or nxt)
        local c, d = true, true
        if cfg.FreeLeftRight ~= false then
            c = freeLeftRight(PATH_PAGE_UP)
            d = freeLeftRight(PATH_PAGE_DOWN)
        end
        return a and b and c and d
    end)
    if not ok then reportError("keys", err) end
    return ok and err == true -- err holds the result when ok
end

-------------------------------------------------------------------------------------------------
-- Grid
-------------------------------------------------------------------------------------------------

local state = {
    menuAddr = nil,
    grid = nil,
    styled = {},         -- addresses of entries already made into tiles
    cell = {},           -- entry address -> its index in the grid when it got its cell
    listKey = nil,       -- changes whenever the game rebuilds the list
    failed = false,
    categoryScaled = {}, -- addresses of category icons already scaled
}

local function resetState(menu)
    state.menuAddr = addr(menu)
    state.grid = nil
    state.gridAddr = nil
    state.styled = {}
    state.cell = {}
    state.categoryScaled = {}
    state.categoryListAddr = nil
    state.descHeightSet = nil
    state.listKey = nil
    state.failed = false
end

-- A closed menu is not removed at once: the game takes it off the screen 0.25 s after Close, and a
-- new menu may be open by then. Both tick, so only the one that is open counts; otherwise the mod
-- switched between the two every frame, took the grid from one to the other and styled entries
-- the game was destroying (a crash with quick reopening or category switching).
function state.isOpen(menu)
    local ok, open = pcall(function() return menu.Closed ~= true and menu:IsInViewport() end)
    return ok and open == true
end

-- ScrollBox > ScaleBox (ours, scale to fit X) > Overlay (ours) > Spacer (ours) + UniformGridPanel
-- (ours, the menu's "Inventory" from now on). The grid is only as wide as the columns it uses, so
-- with one or two items the ScaleBox would stretch it over the whole list; the Spacer is as wide as
-- Columns tiles, which makes the scale the same for any number of items, and the grid sits in the
-- top-left corner of the Overlay at its own size. Adopts the structure after a reload; rebuilds it
-- if "Inventory" is anything else (the game's VerticalBox, or a grid left by an older version).
local function installGrid(menu)
    local inv = menu.Inventory
    if not valid(inv) then error("menu has no Inventory panel") end
    local holder = inv:GetParent()
    local top = valid(holder) and holder:GetParent() or nil
    if isOurs(inv) and className(inv) == GRID_CLASS and isOurs(holder) and className(holder) == "Overlay"
        and isOurs(top) and className(top) == "ScaleBox" then
        state.grid = inv
        state.gridAddr = addr(inv)
        info("adopted the existing grid")
        return
    end

    -- an old grid of ours may sit in wrappers of ours: the list's ScrollBox is above the topmost
    local old = isOurs(inv) and inv or nil
    local scroll = holder
    while isOurs(scroll) do
        old = scroll
        scroll = scroll:GetParent()
    end
    if not valid(scroll) then error("Inventory has no parent") end
    local tree = menu.WidgetTree

    local scaler = newWidget("/Script/UMG.ScaleBox", tree, "Scaler")
    scaler:SetStretch(STRETCH_SCALE_TO_FIT_X)
    local overlay = newWidget("/Script/UMG.Overlay", tree, "GridWidth")
    scaler:AddChild(overlay)
    local width = newWidget("/Script/UMG.Spacer", tree, "GridWidthSpacer")
    width:SetSize({ X = COLUMNS * (BASE_TILE + GAP), Y = 0 }) -- a tile and its slot padding per column
    overlay:AddChild(width)
    local grid = newWidget("/Script/UMG." .. GRID_CLASS, tree, "Grid")
    local half = GAP / 2
    grid:SetSlotPadding({ Left = half, Top = half, Right = half, Bottom = half })
    overlay:AddChild(grid)
    grid.Slot:SetHorizontalAlignment(1) -- left
    grid.Slot:SetVerticalAlignment(1) -- top

    -- the entries the game has already added move over, in order
    local entries = {}
    for i = 0, inv:GetChildrenCount() - 1 do entries[#entries + 1] = inv:GetChildAt(i) end
    for _, e in ipairs(entries) do grid:AddChild(e) end

    inv:SetVisibility(VIS_COLLAPSED)
    scroll:AddChild(scaler)

    menu.Inventory = grid
    if addr(menu.Inventory) ~= grid:GetAddress() then
        -- could not repoint the menu: put everything back
        for _, e in ipairs(entries) do inv:AddChild(e) end
        scaler:RemoveFromParent()
        inv:SetVisibility(VIS_VISIBLE)
        error("could not replace the menu's Inventory panel")
    end
    if old then old:RemoveFromParent() end -- left by an older version of the mod: nothing uses it

    state.grid = grid
    state.gridAddr = addr(grid)
    state.cell = {} -- new slots: every entry needs its cell again
    state.listKey = nil
    info(string.format("grid installed, %d entries moved", #entries))
end

-- The widgets of an entry that styleEntry changes. Looked up anew every time: a reference kept
-- from an earlier frame may point at an entry the game has destroyed since, and reading such an
-- object crashes the game.
local function entryParts(entry)
    local p = {}
    local root = entry.WidgetTree.RootWidget
    if valid(root) and root:IsA(class("/Script/UMG.SizeBox")) then p.root = root end
    p.display = findWidget(entry, "ItemDisplay")
    p.button = findWidget(entry, "FS_Button")
    local d = p.display
    if valid(d) then
        local dp = pathOf(d.WidgetTree)
        p.name = findWidget(d, "Itemname", dp)
        p.icon = findWidget(d, "Icon", dp)
        p.row = findWidget(d, "HorizontalBox_0", dp)
        p.spacer = findWidget(d, "Spacer_200", dp)
        p.count = findWidget(d, "Count", dp)
        p.badges = {
            { w = findWidget(d, "EquippedIcon", dp), scale = 0.67 },
            { w = findWidget(d, "QuickSelectIcon", dp), scale = cfg.QuickSlotIconScale or 2 },
        }
    end
    return p
end

local function styleEntry(entry)
    local p = entryParts(entry)
    if p.root then
        p.root:SetWidthOverride(BASE_TILE)
        p.root:SetHeightOverride(BASE_TILE)
    end

    local display = p.display
    fillCanvasSlot(display, 0)
    fillCanvasSlot(p.button, 0)
    if not valid(display) then return end

    pcall(function() display.HideItemname = true end)
    if valid(p.name) then p.name:SetVisibility(VIS_COLLAPSED) end

    fillCanvasSlot(p.icon, ICON_PAD)

    -- the row "spacer | name | count" becomes the whole tile with the count in its bottom-right corner
    -- (the text line has empty room under the digits, so the bottom inset is usually negative)
    fillCanvasSlot(p.row, COUNT_PAD, cfg.CountBottomPadding or -10)
    local spacer = p.spacer
    if valid(spacer) and valid(spacer.Slot) then
        local ok, err = pcall(function() spacer.Slot:SetSize({ SizeRule = SIZE_FILL, Value = 1.0 }) end)
        if not ok then reportError("spacer size", err) end
    end
    local count = p.count
    if valid(count) and valid(count.Slot) then
        local ok, err = pcall(function() count.Slot:SetHorizontalAlignment(H_RIGHT) end)
        if not ok then reportError("count horizontal alignment", err) end
        ok, err = pcall(function() count.Slot:SetVerticalAlignment(V_BOTTOM) end)
        if not ok then reportError("count vertical alignment", err) end
    end

    -- EquippedDiamond: the "equipped" badge drawn as the quick slot diamond. The game keeps showing
    -- and hiding its "E" (UpdateEquippedBadge, hooked: the entry is styled again after it); the
    -- "E" stays, transparent, and a copy of the quick slot icon in the same corner follows it.
    -- Equippable items never go to the quick slots, so the two diamonds never meet on a tile.
    local badges = { p.badges[1], p.badges[2] }
    if cfg.EquippedDiamond ~= false then
        local ok, err = pcall(function()
            local e, q = p.badges[1].w, p.badges[2].w
            if not (valid(e) and valid(q)) then return end
            local canvas = q:GetParent()
            if not valid(canvas) then return end
            local diamond = nil
            for i = 0, canvas:GetChildrenCount() - 1 do
                local c = canvas:GetChildAt(i)
                if kind(c) == "EquipDiamond" then diamond = c break end
            end
            local shown = e:GetVisibility()
            local wanted = shown ~= VIS_COLLAPSED and shown ~= VIS_HIDDEN
            e:SetRenderOpacity(0)
            if not diamond then
                if not wanted then return end
                diamond = newWidget("/Script/UMG.Image", display.WidgetTree, "EquipDiamond")
                diamond:SetBrush(q.Brush)
                pcall(function() diamond:SetColorAndOpacity(q.ColorAndOpacity) end)
                canvas:AddChild(diamond)
            end
            diamond:SetVisibility(wanted and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
            badges[3] = { w = diamond, scale = p.badges[2].scale }
        end)
        if not ok then reportError("equipped diamond", err) end
    end

    -- badges out of the count's way, top-left: "equipped" (E) and the quick slot diamond
    for _, b in ipairs(badges) do
        local w = b.w
        pinCanvasSlot(w, 0, 0, COUNT_PAD)
        if valid(w) then
            -- scaled around the corner it is pinned to, so it grows / shrinks away from the edges
            w:SetRenderTransformPivot({ X = 0, Y = 0 })
            w:SetRenderScale({ X = b.scale, Y = b.scale })
            -- then moved right and down together
            w.Slot:SetPosition({ X = COUNT_PAD + BADGE_SHIFT, Y = COUNT_PAD + BADGE_SHIFT })
        end
    end

    -- the favorite star, top-right (defined with the favorites below)
    if state.syncStar then
        local ok, err = pcall(state.syncStar, entry, p)
        if not ok then reportError("favorite star", err) end
    end
end

-- Key of the current list contents: changes when the game rebuilds it.
local function listKey(grid)
    local n = grid:GetChildrenCount()
    if n == 0 then return "0" end
    return string.format("%d:%s:%s", n, tostring(addr(grid:GetChildAt(0))), tostring(addr(grid:GetChildAt(n - 1))))
end

-- Give an entry its cell (row and column by its index) and, once, the tile style.
local function placeEntry(e, i, fresh)
    local a = addr(e)
    if not a then return end
    if fresh or state.cell[a] ~= i then
        local ok, err = pcall(function()
            local slot = e.Slot
            slot:SetRow(math.floor(i / COLUMNS))
            slot:SetColumn(i % COLUMNS)
        end)
        if not ok then reportError("cell", err) end
        state.cell[a] = i
    end
    if fresh or not state.styled[a] then
        local ok, err = pcall(styleEntry, e)
        if not ok then reportError("style entry", err) end
        state.styled[a] = true
    end
end

-- Every entry that is not in its cell or not a tile yet (entries the game added before the grid
-- existed, or when the hook on new entries missed them).
local function arrangeAll()
    local grid = state.grid
    local n = grid:GetChildrenCount()
    -- favorites first (Favorites), the rest in the game's order; the cells only, the game's own
    -- list keeps its order
    local isFav = state.favoriteTest and state.favoriteTest()
    if not isFav then
        for i = 0, n - 1 do placeEntry(grid:GetChildAt(i), i, false) end
        return
    end
    local order, rest = {}, {}
    for i = 0, n - 1 do
        local e = grid:GetChildAt(i)
        if isFav(e) then order[#order + 1] = e else rest[#rest + 1] = e end
    end
    for _, e in ipairs(rest) do order[#order + 1] = e end
    for pos, e in ipairs(order) do placeEntry(e, pos - 1, false) end
end

-- The game refreshes the entries it already has (using an item, a quick slot toggled: the
-- ItemDisplay's Refresh and its badge updates), and with that sets the icon's size and place
-- back to its own. The hook runs after the game's function, so the entry is made into a tile again
-- right there. Entries that are not tiles yet are left to the hook on new entries: the game also
-- refreshes them while it builds the list.
local function onDisplayRefreshed(display)
    if not valid(display) then return end
    local tree = display:GetOuter()
    local entry = valid(tree) and tree:GetOuter() or nil
    local a = addr(entry)
    if not (a and state.styled[a] and state.gridAddr) then return end
    if className(entry) ~= "InventoryEntry_C" then return end
    local parent = entry:GetParent()
    if not (valid(parent) and addr(parent) == state.gridAddr) then return end
    local ok, err = pcall(styleEntry, entry)
    if not ok then reportError("restyle entry", err) end
end

-- Category icons above the list: CategoryList (root SizeBox_0, 81.5 high) > CategoriesList
-- (HorizontalBox) > CategoryEntry, each 81.5 square. The icons are scaled around their centre, the
-- spacing between them and the row's height shrink by the same factor, and the list below grows by
-- the height the row gave away. (A render scale alone changes only the picture, not the layout.)
local CATEGORY_SCALE = cfg.CategoryIconScale or 0.7
local CATEGORY_ROW_HEIGHT = 81.5 -- CategoryList's SizeBox_0.HeightOverride in the game's asset
local LIST_HEIGHT = 460          -- GameMenu's SizeBox_5.HeightOverride (the box around the list)

-- The panel under the list (heading, stats, description): GameMenu's SizeBox_6.
local DESC_PANEL_HEIGHT = 263.192 -- its HeightOverride in the game's asset
local DESC_PANEL_SCALE = cfg.DescriptionPanelHeight or 1.25

-- The list's box: the game's height, plus what the category row gave away, plus what the menu's
-- frame gave the column (state.listExtra, see layoutMenuFrame).
local function listBoxHeight()
    local h = LIST_HEIGHT + (state.listExtra or 0)
    if CATEGORY_SCALE ~= 1 then h = h + CATEGORY_ROW_HEIGHT * (1 - CATEGORY_SCALE) end
    return h
end

local function scaleCategoryIcons(menu)
    if CATEGORY_SCALE == 1 then return end
    local list = findWidget(menu, "CategoryList")
    if not valid(list) then return end
    if state.categoryListAddr ~= list:GetAddress() then
        local root = list.WidgetTree.RootWidget
        if valid(root) and root:IsA(class("/Script/UMG.SizeBox")) then
            root:SetHeightOverride(CATEGORY_ROW_HEIGHT * CATEGORY_SCALE)
            -- the height the row gave away goes to the list: the column keeps its total height
            local box = findWidget(menu, "SizeBox_5")
            if valid(box) then box:SetHeightOverride(listBoxHeight()) end
        end
        state.categoryListAddr = list:GetAddress()
    end
    local row = findWidget(list, "CategoriesList")
    if not valid(row) then return end
    for i = 0, row:GetChildrenCount() - 1 do
        local e = row:GetChildAt(i)
        local a = addr(e)
        if a and not state.categoryScaled[a] then
            e:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
            e:SetRenderScale({ X = CATEGORY_SCALE, Y = CATEGORY_SCALE })
            -- the spacing shrinks by the same factor: negative side padding pulls the entries
            -- together while each keeps its own layout size (the icon inside is not resized)
            local m = CATEGORY_ROW_HEIGHT * (1 - CATEGORY_SCALE) / 2
            pcall(function() e.Slot:SetPadding({ Left = -m, Top = 0, Right = -m, Bottom = 0 }) end)
            state.categoryScaled[a] = true
        end
    end
end

local syncTitle, syncInspect -- defined with the heading below
local layoutMenuFrame, syncStatusPanel -- defined with the status panel below
local syncItemAction, pinActionItem -- defined with the item popup below
local syncInspectRotation -- defined below
local COMPACT_STATUS = cfg.CompactStatus ~= false

-- The list's ScrollBox (above our wrappers of the grid).
local function listScrollBox()
    local w = valid(state.grid) and state.grid:GetParent() or nil
    while isOurs(w) do w = w:GetParent() end
    return valid(w) and w or nil
end

-- The menu scrolls the selected entry into view on a click and whenever the focus comes back to
-- the list (ScrollWidgetIntoView on its ScrollBox), with a destination and padding made for a
-- list of rows: in the grid that moves the list even when the tile is in full view. For our list
-- the call scrolls only as far as needed to show the tile.
local SCROLL_INTO_VIEW = 0 -- EDescendantScrollDestination::IntoView

local function onScrollIntoView(ctx, widget, animate, destination, padding)
    local scroll = listScrollBox()
    if not (valid(scroll) and addr(ctx:get()) == addr(scroll)) then return end
    destination:set(SCROLL_INTO_VIEW)
    padding:set(0)
end

-- Cells and tile style for the entries the game has added since the last call.
local function syncGrid()
    local key = listKey(state.grid)
    if key ~= state.listKey then
        state.listKey = key
        arrangeAll()
    end
end

-- An entry the game has just added to the grid (on a category change it rebuilds the whole list).
-- The menu's tick comes too late: the engine has already laid the new entries out as they are,
-- all in the first cell and full size, so for one frame the first item would fill the list. The
-- entry's Construct runs inside AddChild, after its grid slot exists and before the engine copies
-- the slot's row and column to Slate, so the entry gets its cell and its tile style right there.
local function onEntryConstructed(entry)
    if not valid(entry) or state.failed or not state.gridAddr then return end
    local parent = entry:GetParent() -- live: state.grid may be gone with an old menu
    if not (valid(parent) and addr(parent) == state.gridAddr) then return end
    local i = parent:GetChildIndex(entry)
    if i >= 0 then placeEntry(entry, i, true) end
end

local function onMenuTick(menu)
    if not valid(menu) or not state.isOpen(menu) then return end
    if addr(menu) ~= state.menuAddr then resetState(menu) end
    if state.failed then return end

    if not valid(state.grid) or addr(menu.Inventory) ~= addr(state.grid) then
        local ok, err = pcall(installGrid, menu)
        if not ok then
            state.failed = true
            reportError("install grid", err)
            return
        end
    end
    -- the key assets may load later than the menu: retry until all are patched
    if not state.keysDone and patchKeys() then state.keysDone = true end

    syncGrid()

    local ok, err
    if COMPACT_STATUS and state.frameDone ~= addr(menu) then
        state.frameDone = addr(menu) -- once per menu, also after a failure
        ok, err = pcall(layoutMenuFrame, menu)
        if not ok then reportError("menu frame", err) end
    end
    ok, err = pcall(scaleCategoryIcons, menu)
    if not ok then reportError("category icons", err) end
    if COMPACT_STATUS then
        ok, err = pcall(syncStatusPanel, menu)
        if not ok then reportError("status panel", err) end
    end
    if state.descHeightSet ~= addr(menu) then
        state.descHeightSet = addr(menu)
        local okH, errH = pcall(function()
            local box = findWidget(menu, "SizeBox_6")
            if not valid(box) then info("description panel (SizeBox_6) not found"); return end
            box:SetHeightOverride(DESC_PANEL_HEIGHT * DESC_PANEL_SCALE)
            info(string.format("description panel height %.1f, column %s", box.HeightOverride,
                valid(box:GetParent()) and objName(box:GetParent()) or "-"))
        end)
        if not okH then reportError("description height", errH) end
    end

    if cfg.ItemPopup ~= false then
        ok, err = pcall(syncItemAction, menu)
        if not ok then reportError("item action", err) end
    end
    ok, err = pcall(syncInspectRotation, menu)
    if not ok then reportError("inspect rotation", err) end

    if cfg.ShowTitle ~= false then
        ok, err = pcall(syncTitle, menu)
        if not ok then reportError("heading", err) end
        ok, err = pcall(syncInspect, findWidget(menu, "FS_InspectItem"))
        if not ok then reportError("inspect heading", err) end
    end
end

-------------------------------------------------------------------------------------------------
-- Item name above the description
-------------------------------------------------------------------------------------------------

local function scaleBox(tree, base, scale)
    local s = newWidget("/Script/UMG.ScaleBox", tree, base)
    s:SetStretch(STRETCH_USER_SPECIFIED)
    s:SetUserSpecifiedScale(scale)
    return s
end

-- Content of a ScaleBox fills it (laid out at the box's size divided by the scale), so scaled
-- text still wraps at the full width.
local function fillScaleSlot(child)
    pcall(function()
        child.Slot:SetHorizontalAlignment(0)
        child.Slot:SetVerticalAlignment(0)
    end)
end

-- The description column is shared by two panels: the menu's, under the list, and the inspect
-- window's (owner: the UserWidget holding the description). Built once per owner (adopted after
-- a reload):
--   the description's ScrollBox > DescBox (VerticalBox)
--       HeadRow (HorizontalBox): Title (fills) | the level row taken from WeaponLevelStats
--       StatBlock (with StatLines): the weapon stats as lines
--       DescScale (ScaleBox, descScale) > FS_DescriptionText
-- styleSrc: a text block whose style the title takes. Returns the title and the head row.
local function headingFor(owner, desc, styleSrc, descScale, topPad)
    local p = desc:GetParent()
    if not valid(p) then return nil end
    if kind(p) == "DescScale" then
        if p.UserSpecifiedScale ~= descScale then p:SetUserSpecifiedScale(descScale) end -- config changed
        local box = p:GetParent()
        local row = valid(box) and box:GetChildAt(0) or nil
        if kind(row) == "HeadRow" then return row:GetChildAt(0), row end
        return nil
    end

    -- an older version may have put the description straight into a box of ours
    local old, scroll = nil, p
    if isOurs(p) then old, scroll = p, p:GetParent() end
    if not valid(scroll) then return nil end

    local tree = owner.WidgetTree
    local box = newWidget("/Script/UMG.VerticalBox", tree, "DescBox")
    local row = newWidget("/Script/UMG.HorizontalBox", tree, "HeadRow")
    local title
    local ok = pcall(function()
        title = newWidget("/Script/CommonUI.CommonTextBlock", tree, "Title")
        if valid(styleSrc) then title:SetStyle(styleSrc.Style) end
    end)
    if not ok or not valid(title) then
        title = newWidget("/Script/UMG.TextBlock", tree, "Title")
        if valid(styleSrc) then pcall(function() title:SetFont(styleSrc.Font) end) end
    end
    pcall(function() title:SetAutoWrapText(true) end)
    title:SetVisibility(VIS_COLLAPSED)

    row:AddChild(title)
    pcall(function()
        title.Slot:SetSize({ SizeRule = SIZE_FILL, Value = 1.0 })
        title.Slot:SetVerticalAlignment(V_CENTER)
    end)
    box:AddChild(row)
    pcall(function() row.Slot:SetPadding({ Left = 0, Top = topPad, Right = 0, Bottom = cfg.TitleSpacing or 6 }) end)

    local scaled = scaleBox(tree, "DescScale", descScale)
    box:AddChild(scaled)
    scaled:AddChild(desc) -- moves the description out of its scroll box (or our old box)
    fillScaleSlot(desc)
    scroll:AddChild(box)
    if old then old:RemoveFromParent() end
    info("heading added above the description in " .. objName(owner))
    return title, row
end

-- The level row (number and bar, HorizontalBox_57 of WeaponLevelStats) moves into the head row,
-- right of the title, in a ScaleBox of its own at the stats' scale; without the "Level:" label
-- unless ShowLevelLabel. st: the panel's state. Returns WeaponLevelStats and the moved row's box.
local function levelRowFor(owner, stats, row, scale, st)
    local levelStats = findWidget(stats, "WeaponLevelStats")
    local level = valid(levelStats) and findWidget(levelStats, "HorizontalBox_57") or nil
    local levelBox = valid(level) and level:GetParent() or nil
    if kind(levelBox) ~= "LevelScale" then levelBox = nil end
    if MOVE_LEVEL and valid(level) and valid(row) and not levelBox then
        levelBox = scaleBox(owner.WidgetTree, "LevelScale", scale)
        row:AddChild(levelBox)
        pcall(function()
            levelBox.Slot:SetVerticalAlignment(V_CENTER)
            levelBox.Slot:SetPadding({ Left = 12, Top = 0, Right = 0, Bottom = 0 })
        end)
        levelBox:AddChild(level) -- takes it out of WeaponLevelStats
        level:SetVisibility(VIS_HIT_TEST_INVISIBLE) -- shown or hidden through levelBox from now on
        levelBox:SetVisibility(VIS_COLLAPSED)
        info("level row moved next to the heading in " .. objName(owner))
    end
    if levelBox and not SHOW_LEVEL_LABEL and st.labelHidden ~= addr(levelStats) then
        local label = findWidget(levelStats, "SizeBox_1") -- holds LevelLabel
        if valid(label) then label:SetVisibility(VIS_COLLAPSED) end
        st.labelHidden = addr(levelStats)
    end
    return levelStats, levelBox
end

-- The weapon stats under the description: WeaponStats (a canvas with the rows Power, Speed and
-- WeaponLevelStats) in SizeBox_0 (102 high). The level row moves into the head row (right of the
-- title), the rest is scaled by StatsScale in a ScaleBox, and SizeBox_0 shrinks to the remaining
-- rows. Returns WeaponStats, WeaponLevelStats and the box holding the moved level row.
local heading = {
    itemAddr = false, hasName = false, shown = nil, levelShown = nil, source = nil,
    labelHidden = nil, -- WeaponLevelStats whose "Level:" label is hidden
    statsRoom = nil, -- whether the stats box has its height (false: 0, no stats shown)
    linesShown = nil, -- whether the stat lines are shown
}

local STATS_HEIGHT = 102 -- GameMenu's SizeBox_0.HeightOverride
local STATS_ROWS_LEFT = 2 / 3 -- of the stats height, once the level row has moved out

local function statsHeight(level)
    local rows = (MOVE_LEVEL and valid(level)) and STATS_ROWS_LEFT or 1
    return STATS_HEIGHT * rows * STATS_SCALE
end

local function statsFor(menu, row)
    local stats = findWidget(menu, "WeaponStats")
    if not valid(stats) then return nil end

    if kind(stats:GetParent()) ~= "StatsScale" then
        local holder = stats:GetParent() -- the game's SizeBox_0
        if not valid(holder) then return nil end
        local s = scaleBox(menu.WidgetTree, "StatsScale", STATS_SCALE)
        s:AddChild(stats) -- takes it out of SizeBox_0
        fillScaleSlot(stats)
        holder:AddChild(s)
        local level = findWidget(findWidget(stats, "WeaponLevelStats"), "HorizontalBox_57")
        holder:SetHeightOverride(statsHeight(level))
        heading.statsRoom = true
        info("weapon stats scaled")
    end

    local levelStats, levelBox = levelRowFor(menu, stats, row, STATS_SCALE, heading)
    return stats, levelStats, levelBox
end

-- The rows of WeaponStats sit on its canvas in two columns, labels at the left edge and values at
-- the right one. With StatLines the mod shows its own lines between the heading and the
-- description instead, read left to right and scrolling with the text:
--   DescBox = HeadRow, StatBlock (ScaleBox, StatsScale) > StatRows (VerticalBox), DescScale
--   line 1: the power with its level bonus applied, the base power and the damage type
--           ("14 (11) Pierce")
--   line 2: the row the game shows for the weapon: Speed (with its bonus), Return or Cell cost
-- The game keeps filling its own (now hidden) WeaponStats; every tick the lines copy its texts.
local VALUE_GAP = 8 -- between the texts of a line
local LINE_GAP = 2 -- between the lines

-- the second line: the game's row, its label, its value and its bonus (if any)
local SECOND_ROWS = {
    { row = "PowermeterStat", label = "CommonTextBlock_1", value = "PowerSpeedText", bonus = "LevelSpeed" },
    { row = "DaggerSpeed", label = "CommonTextBlock_6", value = "DaggerSpeedText" },
    { row = "CellCostStat", label = "CommonTextBlock_4", value = "GunCellConsumption" },
}

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function textOf(w)
    if not valid(w) then return "" end
    local ok, s = pcall(function() return w:GetText():ToString() end)
    return (ok and type(s) == "string") and trim(s) or ""
end

local function statText(tree, styleFrom)
    local t = newWidget("/Script/CommonUI.CommonTextBlock", tree, "StatText")
    if valid(styleFrom) then pcall(function() t:SetStyle(styleFrom.Style) end) end
    t:SetVisibility(VIS_COLLAPSED)
    return t
end

local function addTexts(tree, rows, specs)
    local line = newWidget("/Script/UMG.HorizontalBox", tree, "StatRow")
    for i, styleFrom in ipairs(specs) do
        local t = statText(tree, styleFrom)
        line:AddChild(t)
        pcall(function()
            t.Slot:SetVerticalAlignment(V_BOTTOM)
            t.Slot:SetPadding({ Left = i > 1 and VALUE_GAP or 0, Top = 0, Right = 0, Bottom = 0 })
        end)
    end
    rows:AddChild(line)
    pcall(function() line.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = LINE_GAP }) end)
    return line
end

-- Builds the block once per owner (adopted after a reload) and returns it.
local function statBlockFor(owner, stats, row, scale)
    local box = valid(row) and row:GetParent() or nil
    if kind(box) ~= "DescBox" then return nil end
    for i = 0, box:GetChildrenCount() - 1 do
        local c = box:GetChildAt(i)
        if kind(c) == "StatBlock" then return c end
    end

    -- an older version moved the game's rows into lines of its own: drop those
    local power = findWidget(stats, "Power")
    local first = valid(power) and valid(power:GetParent()) and power:GetParent():GetParent() or nil
    local oldLines = valid(first) and first:GetParent() or nil
    if kind(oldLines) == "StatLines" and valid(oldLines:GetParent()) then
        oldLines:GetParent():RemoveFromParent()
    end

    local descScale = box:GetChildAt(box:GetChildrenCount() - 1)
    if kind(descScale) ~= "DescScale" then return nil end
    local plain = findWidget(stats, "Power")
    local bonus = findWidget(stats, "LevelPower")

    local tree = owner.WidgetTree
    local block = scaleBox(tree, "StatBlock", scale)
    local rows = newWidget("/Script/UMG.VerticalBox", tree, "StatRows")
    block:AddChild(rows)
    fillScaleSlot(rows)
    addTexts(tree, rows, { bonus, plain, plain }) -- real power, base power, damage type
    addTexts(tree, rows, { plain, bonus }) -- label and value, bonus

    box:AddChild(block)
    pcall(function() block.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = cfg.TitleSpacing or 6 }) end)
    descScale:RemoveFromParent()
    box:AddChild(descScale) -- back after the stats
    block:SetVisibility(VIS_COLLAPSED) -- shown while the game shows the stats
    info("stat lines added under the heading in " .. objName(owner))
    return block
end

local shownTexts = {} -- text widget address -> the string it shows
local styledBlocks = {} -- addresses of stat blocks whose power texts have their styles

local function showText(t, s)
    if not valid(t) then return end
    local a = addr(t)
    if shownTexts[a] == s then return end
    shownTexts[a] = s
    if s == "" then
        t:SetVisibility(VIS_COLLAPSED)
    else
        t:SetText(FText(s))
        t:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    end
end

local function shownText(w)
    if not valid(w) then return "" end
    local v = w:GetVisibility()
    if v == VIS_COLLAPSED or v == VIS_HIDDEN then return "" end
    return textOf(w)
end

-- The power with its level bonus: the game shows the base power and the bonus ("11", "+30%");
-- the line shows the power with the bonus applied and the base in brackets ("14 (11)"), or only
-- the base when there is no bonus. Assumes the bonus multiplies the base power.
local POWER_GAP = 5 -- between the real power and the base in brackets

local function powerTexts(baseText, bonusText)
    local base = tonumber(baseText)
    local pct = tonumber(bonusText:match("^([%+%-]?%d+%.?%d*)%s*%%$") or "")
    if not base or not pct or pct == 0 then
        if base or bonusText == "" then return "", baseText end
        return "", baseText .. " " .. bonusText -- not numbers: show them as the game does
    end
    local real = base * (1 + pct / 100)
    local realText
    if math.floor(base) == base then
        realText = tostring(math.floor(real + 0.5))
    else
        realText = string.format("%.1f", real)
    end
    return realText, "(" .. baseText .. ")"
end

-- Copies the game's stat texts into the lines.
local function syncStatBlock(block, stats)
    local rows = block:GetChildAt(0)
    if not valid(rows) then return end
    local l1, l2 = rows:GetChildAt(0), rows:GetChildAt(1)
    if not (valid(l1) and valid(l2)) then return end

    local real, base = l1:GetChildAt(0), l1:GetChildAt(1)
    if not styledBlocks[addr(block)] then
        -- a block built by an older version had the styles the other way round
        pcall(function() real:SetStyle(findWidget(stats, "LevelPower").Style) end)
        pcall(function() base:SetStyle(findWidget(stats, "Power").Style) end)
        styledBlocks[addr(block)] = true
    end
    local realText, baseText = powerTexts(textOf(findWidget(stats, "Power")),
        shownText(findWidget(stats, "LevelPower")))
    showText(real, realText)
    showText(base, baseText)
    local gap = realText ~= "" and POWER_GAP or 0
    if shownTexts["gap" .. tostring(addr(base))] ~= gap then
        shownTexts["gap" .. tostring(addr(base))] = gap
        pcall(function() base.Slot:SetPadding({ Left = gap, Top = 0, Right = 0, Bottom = 0 }) end)
    end
    showText(l1:GetChildAt(2), textOf(findWidget(stats, "DamageType")))

    local main, extra = "", ""
    for _, r in ipairs(SECOND_ROWS) do
        local w = findWidget(stats, r.row)
        if valid(w) and w:GetVisibility() ~= VIS_COLLAPSED and w:GetVisibility() ~= VIS_HIDDEN then
            local value = textOf(findWidget(stats, r.value))
            if value ~= "" then
                local label = textOf(findWidget(stats, r.label))
                main = label ~= "" and (label .. " " .. value) or value
                extra = r.bonus and shownText(findWidget(stats, r.bonus)) or ""
                break
            end
        end
    end
    showText(l2:GetChildAt(0), main)
    showText(l2:GetChildAt(1), extra)
    local v = main ~= "" and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED
    if l2:GetVisibility() ~= v then l2:SetVisibility(v) end
end

local function shownSelf(w)
    if not valid(w) then return false end
    local v = w:GetVisibility()
    return v ~= VIS_COLLAPSED and v ~= VIS_HIDDEN
end

-- The game's weapon stats, the source of the stat lines, are never drawn: a box with no height
-- does not hide all of them (the damage type still showed through its clipping).
local function makeTransparent(w)
    if w:GetRenderOpacity() ~= 0 then w:SetRenderOpacity(0) end
end

-- The selected item, as an FS_ItemData object, and where it was found (for the debug log).
-- The parameter of FS_DescriptionText.SetTextFromItem does not reach Lua (reads back as no object),
-- so it comes from the menu: its SelectedItem, or the entry at its SelectedIndex, or the entry that
-- has the focus.
local function selectedItem(menu)
    local ok, item = pcall(function() return menu.SelectedItem end)
    if ok and valid(item) then
        local okName = pcall(function() return item.Name:ToString() end)
        if okName then return item, "SelectedItem" end
    end
    local grid = state.grid
    if not valid(grid) then return nil end
    local n = grid:GetChildrenCount()
    local okIdx, idx = pcall(function() return menu.SelectedIndex end)
    if okIdx and type(idx) == "number" and idx >= 0 and idx < n then
        local e = grid:GetChildAt(idx)
        if valid(e) and valid(e.Item) then return e.Item, "SelectedIndex" end
    end
    for i = 0, n - 1 do
        local e = grid:GetChildAt(i)
        local okF, f = pcall(function() return e:HasFocusedDescendants() end)
        if okF and f and valid(e.Item) then return e.Item, "focus" end
    end
    return nil
end


-- Every tick of the menu: the heading shows the selected item's name while the description shows
-- something; the level row next to it shows while the game shows the weapon stats.
function syncTitle(menu)
    local desc = findWidget(menu, "FS_DescriptionText")
    if not valid(desc) then return end
    local styleSrc = nil
    pcall(function() styleSrc = menu.CoinDisplay.Itemname end)
    local title, row = headingFor(menu, desc, styleSrc, DESC_SCALE, TITLE_TOP_PADDING)
    if not valid(title) then return end
    -- The game builds the menu anew each time it opens, and the heading with it (collapsed, no
    -- text): what was cached for the previous one does not hold for it.
    if heading.titleAddr ~= addr(title) then
        heading.titleAddr = addr(title)
        heading.itemAddr, heading.hasName = false, false
        heading.shown, heading.levelShown, heading.linesShown, heading.statsRoom = nil, nil, nil, nil
    end
    local stats, levelStats, level = statsFor(menu, row)

    local item, source = selectedItem(menu)
    local a = addr(item) or false
    if a ~= heading.itemAddr then
        heading.itemAddr = a
        local text = nil
        if item then pcall(function() text = item.Name:ToString() end) end
        heading.hasName = text ~= nil and text ~= ""
        if heading.hasName then title:SetText(FText(text)) end
        if source ~= heading.source then
            heading.source = source
            info("selected item taken from " .. tostring(source))
        end
        info("heading: " .. tostring(text))
    end

    local show = heading.hasName
    if show then
        local body = findWidget(desc, "MainTextBlock")
        if valid(body) then
            local ok, t = pcall(function() return body:GetText():ToString() end)
            show = ok and t ~= nil and t ~= ""
        end
    end
    if show ~= heading.shown then
        title:SetVisibility(show and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
        heading.shown = show
    end

    local holder = valid(stats) and stats:GetParent() or nil -- our StatsScale
    local sizeBox = valid(holder) and holder:GetParent() or nil -- the game's SizeBox_0
    local statsShown = shownSelf(stats) and shownSelf(sizeBox)

    local lines = (STAT_LINES and valid(stats)) and statBlockFor(menu, stats, row, STATS_SCALE) or nil
    if valid(lines) then
        -- the game's stats stay in their box as the source of the texts, hidden: no height, not drawn
        makeTransparent(stats)
        if valid(sizeBox) and heading.statsRoom ~= "lines" then
            sizeBox:SetHeightOverride(0)
            pcall(function() sizeBox:SetClipping(1) end) -- ClipToBounds
            pcall(function() sizeBox.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
            heading.statsRoom = "lines"
        end
        local lshow = show and statsShown
        if lshow ~= heading.linesShown then
            lines:SetVisibility(lshow and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
            heading.linesShown = lshow
        end
        if lshow then syncStatBlock(lines, stats) end
    -- The game hides the stats of items that are not weapons, but the box they sit in keeps its
    -- height, so the description is cut short above an empty strip. Without stats the box takes
    -- no room.
    elseif valid(sizeBox) and kind(holder) == "StatsScale" and statsShown ~= heading.statsRoom then
        sizeBox:SetHeightOverride(statsShown and statsHeight(level) or 0)
        if kind(sizeBox:GetParent()) == "DescBox" then
            local gap = statsShown and (cfg.TitleSpacing or 6) or 0
            pcall(function() sizeBox.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = gap }) end)
        end
        heading.statsRoom = statsShown
    end

    if valid(level) then
        -- the game hides the stats (WeaponStats, its SizeBox) for items that are not weapons and
        -- WeaponLevelStats for weapons without levels; the moved row follows all of them
        local lshow = show and statsShown and shownSelf(levelStats)
        if lshow ~= heading.levelShown then
            level:SetVisibility(lshow and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
            heading.levelShown = lshow
        end
    end
end

-- The inspect window (FS_InspectItem) gets the same description column as the menu: the title
-- with the level next to it, the stat lines, the description, all scrolling together. The texts
-- keep the game's size there (the window is large); the title is the window's own big title.
-- The game's title (above the column), the weapon stats (above the description) and the line
-- between them give way; the game keeps filling them, and the column copies their texts.
local inspectPanel = {}

local function collapse(w)
    if shownSelf(w) then w:SetVisibility(VIS_COLLAPSED) end
end

local function setShown(w, show)
    local v = show and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED
    if w:GetVisibility() ~= v then w:SetVisibility(v) end
end

-- The game's weapon stats stay as the source of the texts, in a box of ours with no height (so
-- the game can still show and hide them, and the column follows).
local function hideStatsSource(owner, stats)
    local parent = stats:GetParent()
    if kind(parent) == "StatsSource" or not valid(parent) then return end
    local box = newWidget("/Script/UMG.SizeBox", owner.WidgetTree, "StatsSource")
    box:SetHeightOverride(0)
    pcall(function() box:SetClipping(1) end) -- ClipToBounds
    parent:AddChild(box)
    box:AddChild(stats) -- takes it out of the game's column
    info("inspect weapon stats hidden as the source of the stat lines")
end

function syncInspect(inspect)
    if not shownSelf(inspect) then return end
    local desc = findWidget(inspect, "FS_DescriptionText")
    local gameTitle = findWidget(inspect, "Title")
    if not (valid(desc) and valid(gameTitle)) then return end
    local title, row = headingFor(inspect, desc, gameTitle, 1, 0)
    if not valid(title) then return end
    collapse(gameTitle)
    collapse(findWidget(inspect, "TitleSpacer"))

    local name = textOf(gameTitle)
    showText(title, name)
    local show = name ~= ""

    local stats = findWidget(inspect, "ItemInspect_WeaponStats")
    if not (STAT_LINES and valid(stats)) then return end
    hideStatsSource(inspect, stats)
    makeTransparent(stats)
    collapse(findWidget(inspect, "ItemInspect_StatsSpacer"))
    local statsShown = shownSelf(stats)

    local lines = statBlockFor(inspect, stats, row, 1)
    if valid(lines) then
        setShown(lines, show and statsShown)
        if show and statsShown then syncStatBlock(lines, stats) end
    end

    local levelStats, level = levelRowFor(inspect, stats, row, 1, inspectPanel)
    if valid(level) then setShown(level, show and statsShown and shownSelf(levelStats)) end
end

-------------------------------------------------------------------------------------------------
-- Item popup: what a click on an item opens.
--
-- The game opens the inspect window (FS_InspectItem: description, 3D view and an options menu)
-- for every item; equipping goes on from there to the slot dialog (EquipModal). The mod turns
-- the click into a small popup at the mouse instead, one look for every item: one of the game's
-- dialogs (the slot dialog for weapons, throwables and accessories, the item action dialog with
-- Use and Add To Quick Slots for consumables), framed like the slot dialog, without its title,
-- with Unequip (when the item is equipped) and Inspect above Cancel. Key items have no actions:
-- a click opens their inspect window right away.
-- Inspect opens the inspect window with the description and the 3D view.
-------------------------------------------------------------------------------------------------

local PATH_ENTRY_CLICKED = "/Game/UI/Menus/GameMenu.GameMenu_C:itemEntryClicked"
local PATH_BUTTON_CLICKED = "/Game/UI/UI_Style/FS_Button.FS_Button_C:BP_OnClicked"
local PATH_FS_BUTTON = "/Game/UI/UI_Style/FS_Button.FS_Button_C"
-- pages of the inspect window's ItemTypeSwitcher (2: key items, no actions)
local SWITCH_CONSUMABLE, SWITCH_EQUIPPABLE = 0, 1
local POPUP = cfg.ItemPopup ~= false
local POPUP_SCALE = cfg.PopupScale or 0.8
local POPUP_BUTTON_HEIGHT = 50 -- as the modal's own Cancel

local popup = {
    actions = {}, -- address of a button of ours -> function run on its click
    labels = {}, -- localization key -> text
}

-- The menu is laid out at 1920 x 1080 and scaled to fit the screen (UIAspectRatioBox), centred.
local DESIGN_W, DESIGN_H = 1920, 1080

-- The mouse position in the menu's 1920 x 1080 space.
local function mouseInMenu(menu)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local m = lib:GetMousePositionOnViewport(menu) -- divided by the DPI scale already
    local size = lib:GetViewportSize(menu) -- pixels
    local dpi = lib:GetViewportScale(menu)
    local w, h = size.X / dpi, size.Y / dpi
    local s = math.min(w / DESIGN_W, h / DESIGN_H)
    local ox, oy = (w - DESIGN_W * s) / 2, (h - DESIGN_H * s) / 2
    return (m.X - ox) / s, (m.Y - oy) / s
end

-- Where a popup of about w x h goes: right of and below the mouse, or left of / above it when
-- it would leave the screen. nil when the mouse position is not known.
local POPUP_GAP = 12

local function popupPosition(menu, w, h)
    local ok, x, y = pcall(mouseInMenu, menu)
    if not ok or type(x) ~= "number" then return nil end
    local px, py = x + POPUP_GAP, y + POPUP_GAP
    if px + w > DESIGN_W then px = x - POPUP_GAP - w end
    if py + h > DESIGN_H then py = DESIGN_H - h end
    return math.max(0, px), math.max(0, py)
end

-- Move a CanvasPanel child so that its top-left corner is at x, y.
local function placeAt(w, x, y)
    local slot = w.Slot
    slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
    slot:SetAlignment({ X = 0, Y = 0 })
    slot:SetPosition({ X = x, Y = y })
end

-- A text of the game's string table, in the game's language (the fallback if it is not found).
local STRING_TABLE = "/Game/StringTables/ImportedStringTable.ImportedStringTable"

local function gameText(key, fallback)
    if popup.labels[key] then return popup.labels[key] end
    local ok, s = pcall(function()
        local lib = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
        return lib:TextFromStringTable(FName(STRING_TABLE), key):ToString()
    end)
    local text = fallback
    if ok and type(s) == "string" and s ~= "" and not s:find("MISSING") then
        text = s
        info("text " .. key .. " from the string table: " .. s)
    else
        log("text " .. key .. " not found in the game's string table (" .. tostring(s) .. "), using " .. fallback)
    end
    popup.labels[key] = text
    return text
end

-- An FS_Button shows what is put into its named slot Subcontent (a NamedSlot widget of its own).
local function buttonSlot(button)
    return findWidget(button, "Subcontent")
end

-- The text shown on one of the game's FS_Buttons (its content is an overlay with a text block).
local function buttonLabel(button)
    local text = nil
    pcall(function()
        local t = buttonSlot(button):GetContent():GetChildAt(0)
        text = t:GetText():ToString()
    end)
    return text
end

-- One button of ours, like `like` (one of the game's FS_Buttons): in a SizeBox named `base`,
-- which marks it as ours after a reload. Returns the SizeBox.
local function newButton(menu, like, base, label, height)
    local cls = StaticFindObject(PATH_FS_BUTTON)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local button = lib:Create(menu, cls, menu:GetOwningPlayer())
    if not valid(button) then error("could not create a button") end
    pcall(function() button:SetStyle(like.Style) end)

    local tree = menu.WidgetTree
    local overlay = newWidget("/Script/UMG.Overlay", tree, base .. "Label")
    local text = newWidget("/Script/CommonUI.CommonTextBlock", tree, base .. "Text")
    pcall(function()
        local likeText = buttonSlot(like):GetContent():GetChildAt(0)
        text:SetStyle(likeText.Style)
    end)
    text:SetText(FText(label))
    overlay:AddChild(text)
    pcall(function()
        text.Slot:SetHorizontalAlignment(2) -- center
        text.Slot:SetVerticalAlignment(V_CENTER)
    end)
    overlay:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    local slot = buttonSlot(button)
    if not valid(slot) then error("the new button has no Subcontent slot") end
    slot:SetContent(overlay)

    local box = newWidget("/Script/UMG.SizeBox", tree, base)
    box:SetHeightOverride(height or POPUP_BUTTON_HEIGHT)
    box:AddChild(button)
    return box
end

-- Our button `base` among the children of `panel`, made on the first call. `before`: a child of
-- the panel the button goes in front of (re-added after it). Returns the SizeBox and the button.
local function popupButton(menu, panel, base, like, label, before)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if kind(c) == base then return c, c:GetChildAt(0) end
    end
    local box = newButton(menu, like, base, label)
    panel:AddChild(box)
    if valid(before) and addr(before:GetParent()) == addr(panel) then
        before:RemoveFromParent()
        panel:AddChild(before)
    end
    info("added popup button " .. base)
    return box, box:GetChildAt(0)
end

local function onPopupButton(button, fn)
    if popup.actionsMenu ~= state.menuAddr then -- a new menu: the old buttons are gone
        popup.actions = {}
        popup.actionsMenu = state.menuAddr
    end
    if valid(button) then popup.actions[addr(button)] = fn end
end

-- The inspect window, opened by Inspect: the description column on the right; on the left the
-- 3D view and under it the options frame with only the game's Close button (the item's actions
-- are in the popup). The left column spans the description's height: the view's frame takes
-- what the options leave, the 3D view stays square in its middle.
--   CanvasPanel_0: VerticalBox_3 [SizeBox_2 (560 x 560) > 3DWindow > FS_3DWidget, frame;
--                                 OptionsWindow > SizeBox_1 > VerticalBox_1 [ItemTypeSwitcher,
--                                 CancelButton]]
--                  DescriptionWindow (anchored to the top and bottom of the screen)
local INSPECT_COLUMN_LEFT, INSPECT_COLUMN_WIDTH = 96, 560 -- VerticalBox_3's offsets in the asset
local INSPECT_GAP = 20 -- between the view's frame and the options frame

local function detailsLayout(inspect)
    local descWindow = findWidget(inspect, "DescriptionWindow")
    local column = findWidget(inspect, "VerticalBox_3")
    local viewBox = findWidget(inspect, "SizeBox_2")
    local render = findWidget(inspect, "FS_3DWidget")
    local options = findWidget(inspect, "OptionsWindow")
    local optionsBox = findWidget(inspect, "SizeBox_1")
    local cancel = findWidget(inspect, "CancelButton")
    for _, w in ipairs({ descWindow, column, viewBox, render, options, optionsBox, cancel }) do
        if not valid(w) then
            log("inspect window: a widget is missing, its layout is left as it is")
            return
        end
    end

    local d = descWindow.Slot:GetOffsets()
    local height = DESIGN_H - d.Top - d.Bottom
    local slot = column.Slot
    slot:SetAnchors({ Minimum = { X = 0.5, Y = 0 }, Maximum = { X = 0.5, Y = 1 } })
    slot:SetAlignment({ X = 0, Y = 0 })
    slot:SetOffsets({ Left = INSPECT_COLUMN_LEFT, Top = d.Top, Right = INSPECT_COLUMN_WIDTH, Bottom = d.Bottom })

    -- the options frame: as wide as the view's, as high as the Close button in it
    local width = INSPECT_COLUMN_WIDTH
    pcall(function() width = viewBox.WidthOverride end)
    optionsBox:SetWidthOverride(width)
    optionsBox:SetHeightOverride(POPUP_BUTTON_HEIGHT)
    pcall(function()
        cancel.Slot:SetSize({ SizeRule = SIZE_FILL, Value = 1.0 })
        cancel.Slot:SetVerticalAlignment(0) -- fill
    end)
    pcall(function() viewBox.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
    pcall(function() options.Slot:SetPadding({ Left = 0, Top = INSPECT_GAP, Right = 0, Bottom = 0 }) end)

    local viewHeight = height - POPUP_BUTTON_HEIGHT - INSPECT_GAP
    viewBox:SetHeightOverride(viewHeight)
    local side = math.min(width, viewHeight)
    local px, py = (width - side) / 2, (viewHeight - side) / 2
    render.Slot:SetPadding({ Left = px, Top = py, Right = px, Bottom = py })
    info(string.format("inspect layout: column %.0f high, view %.0f x %.0f, picture %.0f square",
        height, width, viewHeight, side))
end

local function detailsLook(inspect)
    local options = findWidget(inspect, "OptionsWindow")
    if valid(options) then options:SetRenderScale({ X = 1, Y = 1 }) end -- older versions scaled it
    collapse(findWidget(inspect, "ItemTypeSwitcher"))
    -- older versions added buttons of their own to the options and the description columns
    for _, name in ipairs({ "VerticalBox_1", "VerticalBox_0" }) do
        local panel = findWidget(inspect, name)
        for i = (valid(panel) and panel:GetChildrenCount() or 0) - 1, 0, -1 do
            local c = panel:GetChildAt(i)
            if kind(c) == "InspectButton" or kind(c) == "CloseButton" then c:RemoveFromParent() end
        end
    end
    detailsLayout(inspect)
    syncInspect(inspect) -- the column is ready before the window is first drawn
    local cancel = findWidget(inspect, "CancelButton")
    if valid(cancel) then pcall(function() cancel:SetFocus() end) end
end

-- The inspect window hidden for a popup, and shown again when it opens for itself.
local function hideInspect(inspect)
    if popup.inspectVisibility == nil then popup.inspectVisibility = inspect:GetVisibility() end
    inspect:SetVisibility(VIS_COLLAPSED)
end

local function showInspect(inspect)
    if popup.inspectVisibility ~= nil then
        inspect:SetVisibility(popup.inspectVisibility)
        popup.inspectVisibility = nil
    end
end

local function openDetails(menu)
    popup.detailsWanted = true
    menu:OpenInspectModal()
end

-- The popup is one of the game's own modal dialogs (FS_Modal): the slot dialog (EquipModal) for
-- weapons, throwables and accessories, the item action dialog (ItemActionModal) for the rest.
-- Both get the same look: no title, our buttons (Unequip, Inspect) above Cancel, scaled down, at
-- the mouse.

-- A modal sits in the middle of the menu at the size of its content; stretched over the whole
-- menu instead, its canvas has the menu's coordinates, so its window can go to the mouse.
local function fillMenu(modal)
    local slot = modal.Slot
    slot:SetAutoSize(false)
    slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
    slot:SetAlignment({ X = 0, Y = 0 })
    slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
end

-- Where our buttons go: the vertical box inside the modal's ExtraButtons slot (the slot dialog
-- keeps its slot buttons there), or else the modal's own column, above Cancel. Returns the panel
-- and the child our buttons go in front of.
local function buttonPanel(menu, modal)
    local named = findWidget(modal, "ExtraButtons")
    local content = valid(named) and named:GetContent() or nil
    if valid(content) and className(content) == "VerticalBox" then return content, nil end
    -- the item action dialog has a single button there (Add To Quick Slots) at the height of its
    -- text: it goes into a box as high as the dialog's other buttons
    if valid(content) and content:IsA(class(PATH_FS_BUTTON)) then
        local box = newWidget("/Script/UMG.SizeBox", menu.WidgetTree, "ExtraButtonBox")
        box:SetHeightOverride(POPUP_BUTTON_HEIGHT)
        named:SetContent(box)
        box:AddChild(content)
        info("popup: " .. objName(content) .. " put into a box " .. POPUP_BUTTON_HEIGHT .. " high")
    end
    local cancelBox = findWidget(modal, "SizeBox_2")
    local column = valid(cancelBox) and cancelBox:GetParent() or nil
    return column, cancelBox
end

-- The slot dialog has a frame (its IncludeBorder and BGBrush are set in the game's menu), the item
-- action dialog has none: every popup gets the slot dialog's frame and background.
local function copyFrame(modal, ref)
    if not valid(ref) or addr(ref) == addr(modal) then return end
    local ok, e = pcall(function()
        local border, refBorder = findWidget(modal, "Border"), findWidget(ref, "Border")
        if valid(border) and valid(refBorder) then border:SetVisibility(refBorder:GetVisibility()) end
        local bg, refBg = findWidget(modal, "Bg"), findWidget(ref, "Bg")
        if valid(bg) and valid(refBg) then bg:SetBrush(refBg.Background) end
    end)
    if not ok then reportError("popup frame", e) end
end

-- Rough height of the modal's window, in buttons: the shown children of the column that hold a
-- button (and of the slot box inside ExtraButtons).
local function shownButtons(modal)
    local column = findWidget(modal, "VerticalBox_4")
    if not valid(column) then return 4 end
    local n = 0
    for i = 0, column:GetChildrenCount() - 1 do
        local c = column:GetChildAt(i)
        if shownSelf(c) then
            local cls = className(c)
            if cls == "SizeBox" then
                n = n + 1
            elseif cls == "NamedSlot" then
                local content = c:GetContent()
                if valid(content) and shownSelf(content) then
                    if className(content) == "VerticalBox" then
                        for j = 0, content:GetChildrenCount() - 1 do
                            if shownSelf(content:GetChildAt(j)) then n = n + 1 end
                        end
                    else
                        n = n + 1
                    end
                end
            end
        end
    end
    return n
end

-- The grid's entry for the item at this address, or nil.
local function entryOf(itemAddr)
    local grid = state.grid
    if not (valid(grid) and itemAddr) then return nil end
    for i = 0, grid:GetChildrenCount() - 1 do
        local e = grid:GetChildAt(i)
        if valid(e) and addr(e.Item) == itemAddr then return e end
    end
    return nil
end

-- One look for every popup, whichever of the game's dialogs it is. itemAddr: the address of the
-- item the popup is for.
local function showPopup(menu, modal, equipped, unequipLabel, itemAddr)
    fillMenu(modal)
    copyFrame(modal, findWidget(menu, "EquipModal"))
    -- no title, and none of the spacers around it (they would leave a gap above the buttons)
    for _, name in ipairs({ "Title", "Spacer", "Spacer_103", "Spacer_2" }) do
        local w = findWidget(modal, name)
        if valid(w) then w:SetVisibility(VIS_COLLAPSED) end
    end
    local like = findWidget(modal, "CancelButton")
    local panel, before = buttonPanel(menu, modal)
    if not (valid(panel) and valid(like)) then
        log("no place for the popup buttons in " .. objName(modal))
        return
    end

    local unequipBox, unequipButton = popupButton(menu, panel, "UnequipButton", like,
        unequipLabel or gameText("modal_unequip", "Unequip"), before)
    unequipBox:SetVisibility(equipped and VIS_VISIBLE or VIS_COLLAPSED)
    onPopupButton(unequipButton, function()
        modal:Cancel()
        -- the game unequips its SelectedItem, which follows the mouse: on the way from the tile
        -- to the popup it crosses other tiles. Set it back to the popup's item first.
        local entry = entryOf(itemAddr)
        if entry then menu.SelectedItem = entry.Item end
        menu:UnequipSelectedItem()
    end)
    local _, inspectButton = popupButton(menu, panel, "InspectButton", like,
        gameText("buttonhint_inspect", "Inspect"), before)
    onPopupButton(inspectButton, function()
        modal:Cancel()
        openDetails(menu)
    end)
    -- Favorite / Unfavorite (defined with the favorites below)
    if state.favoriteButton then
        local okF, errF = pcall(state.favoriteButton, menu, modal, panel, like, before, itemAddr)
        if not okF then reportError("favorite button", errF) end
    end

    local window = findWidget(modal, "Window")
    if valid(window) then
        window:SetRenderTransformPivot({ X = 0, Y = 0 })
        window:SetRenderScale({ X = POPUP_SCALE, Y = POPUP_SCALE })
        -- about: 520 wide; every shown button 50 to 75 high, plus the frame
        local h = (shownButtons(modal) * 65 + 40) * POPUP_SCALE
        local x, y = popupPosition(menu, 520 * POPUP_SCALE, h)
        if x then placeAt(window, x, y) end
    end
end

-- The item action dialog (consumables) acts on the menu's ItemWe'reActioningOn, which the game
-- sets from the entry under the mouse as well: on the way from the tile to the popup the mouse
-- crosses other tiles, so Use would use one of those. While the dialog is open, the item the popup
-- was opened for stays there (every tick, and right on a click, before the dialog handles it).
-- Its quick slot button has no click handler in the game (it is reached by a key there) and a
-- label the wrong way round for this popup: the mod runs the game's toggle itself and labels the
-- button by the quick slot diamond on the item's tile.
local ACTION_ITEM = "ItemWe'reActioningOn"

local function itemActionOpen(menu)
    local modal = findWidget(menu, "ItemActionModal")
    return valid(modal) and shownSelf(modal) and valid(popup.item)
end

function pinActionItem(menu)
    if not itemActionOpen(menu) then return end
    if addr(menu[ACTION_ITEM]) ~= addr(popup.item) then
        menu[ACTION_ITEM] = popup.item
        info("item action: item set back to the popup's")
    end
end

function syncItemAction(menu)
    if not itemActionOpen(menu) then return end
    pinActionItem(menu)
    local button = menu.ToggleQuickUseButton
    local entry = entryOf(addr(popup.item))
    if not (valid(button) and entry) then return end
    local inSlot = shownSelf(findWidget(findWidget(entry, "ItemDisplay"), "QuickSelectIcon"))
    local label = inSlot and gameText("modal_removefromquickslots", "Remove From Quick Slots")
        or gameText("modal_addtoquickslots", "Add To Quick Slots")
    if buttonLabel(button) ~= label then
        buttonSlot(button):GetContent():GetChildAt(0):SetText(FText(label))
        info("quick slot button: " .. label)
    end
end

-- What the game does for the toggle key: the player's ToggleQuickSlotItem, then the dialog closes.
local function toggleQuickSlot(menu)
    local item = popup.item
    if not valid(item) then return end
    menu[ACTION_ITEM] = item
    local pawn = menu:GetOwningPlayerPawn()
    if not valid(pawn) then error("no player pawn") end
    pawn:ToggleQuickSlotItem(item)
    menu:CloseItemActionMenu()
    -- the tiles show the quick slot diamond as the game set it when the list was filled
    local grid = state.grid
    for i = 0, (valid(grid) and grid:GetChildrenCount() or 0) - 1 do
        local display = findWidget(grid:GetChildAt(i), "ItemDisplay")
        if valid(display) then pcall(function() display:RefreshQS() end) end
    end
    info("quick slot toggled for " .. objName(item))
end

-- After the game has handled a click on an inventory entry: it has opened the inspect window in
-- this same frame. Hide it before it is drawn (so it never shows, not even its closing
-- animation), close it and open the popup.
local function onEntryClicked(menu)
    -- only the menu the mod has set up (its grid is in state)
    if not valid(menu) or addr(menu) ~= state.menuAddr then return end
    local inspect = findWidget(menu, "FS_InspectItem")
    if not valid(inspect) then return end
    showInspect(inspect) -- hidden for the last popup
    local switcher = findWidget(inspect, "ItemTypeSwitcher")
    local page = valid(switcher) and switcher:GetActiveWidgetIndex() or -1
    local unequip = findWidget(inspect, "Unequip")
    local equipped = page == SWITCH_EQUIPPABLE and valid(unequip) and shownSelf(unequip)
    local unequipLabel = valid(unequip) and buttonLabel(unequip) or nil

    -- items with nothing to do (key items, treasures) need no popup: the inspect window the game
    -- has just opened stays, in its details look. Whether there is something to do, the game
    -- shows by the action buttons it leaves visible on the item's page.
    local actions = {}
    local actionPage = valid(switcher) and switcher:GetActiveWidget() or nil
    if valid(actionPage) and (page == SWITCH_CONSUMABLE or page == SWITCH_EQUIPPABLE) then
        for i = 0, actionPage:GetChildrenCount() - 1 do
            local b = actionPage:GetChildAt(i)
            if shownSelf(b) and b:GetIsEnabled() then table.insert(actions, objName(b)) end
        end
    end
    info("item clicked: page " .. tostring(page) .. ", actions " .. table.concat(actions, ", "))
    if #actions == 0 then
        detailsLook(inspect)
        return
    end

    local item = menu.SelectedItem
    hideInspect(inspect)
    inspect:Close_Internal() -- CloseInspectModal right after opening does nothing
    if page == SWITCH_EQUIPPABLE then
        menu:OpenEquipItemMenu(item)
        showPopup(menu, findWidget(menu, "EquipModal"), equipped, unequipLabel, addr(item))
    else
        popup.item = item
        menu:OpenItemActionMenu(item)
        local okSet, errSet = pcall(function() menu[ACTION_ITEM] = item end)
        if not okSet then reportError("item action", errSet) end
        showPopup(menu, findWidget(menu, "ItemActionModal"), false, unequipLabel, addr(item))
        onPopupButton(menu.ToggleQuickUseButton, function() toggleQuickSlot(menu) end)
    end
end

-- After the game opened the inspect window from Inspect (OpenInspectModal).
local function onInspectOpened(menu)
    local inspect = findWidget(menu, "FS_InspectItem")
    if not valid(inspect) then return end
    showInspect(inspect)
    if not popup.detailsWanted then return end
    popup.detailsWanted = false
    detailsLook(inspect)
end

-------------------------------------------------------------------------------------------------
-- Status panel and the menu's frame (CompactStatus)
--
-- The stats panel (PlayerAttributes, right column) is a VerticalBox (VerticalBox_133) with one
-- row per stat, each a HorizontalBox of a label and a value: LevelBox, XpToNextBox, TotalXPBox,
-- Divider, LifePointBox, ..., the resistances. The mod makes it:
--   Level              45 (9,995/331,105)    level, EXP to next and total EXP in one row (the
--                                            game's two EXP rows give way, their texts stay the
--                                            source)
--   Ancient Coin          [coin] 369         the coins, moved here from the bottom-left corner
--   ...
--   Poison                    43%            resistances named by the status they resist, with
--                                            the game's own (translated) status names; Damage
--                                            Res keeps its name, the game has no other for it
-- The menu's bottom bar (UIArea_2, with the coins and the button hints) goes: the three columns
-- reach down to their side margin, the list takes the extra height, and the button hints move
-- up into the top bar, right of the title.
-------------------------------------------------------------------------------------------------

local MENU_MARGIN = 40 -- the columns' side margin (InteractibleArea's offsets in the asset)
local AREA_BOTTOM = 100 + 879.3 -- where the columns end in the asset (top + height)
local TOP_BAR_HEIGHT = 100 -- UIArea_0
local HINTS_OFFSETS = { Left = -25, Right = 1672.6, Bottom = 50 } -- MenuButtonHintsWidget: x, width, height
local COIN_ICON_SIZE = 32
local COIN_GAP = 8

local RESIST_NAMES = { -- label -> the status name in the game's string table
    PoisonResistanceLabel = "status_poison",
    HeavyResistanceLabel = "status_heavy",
    WeakenResistanceLabel = "status_weak",
    DiseaseResistanceLabel = "status_diseased",
    StickyResistanceLabel = "status_sticky",
    BindingResistanceLabel = "status_bound",
    MagicPoisonResistanceLabel = "status_magicpoison",
}

function layoutMenuFrame(menu)
    local area = findWidget(menu, "InteractibleArea")
    local hints = findWidget(menu, "MenuButtonHintsWidget")
    if not (valid(area) and valid(hints)) then
        log("menu frame: a widget is missing, the frame is left as it is")
        return
    end
    local of = area.Slot:GetOffsets()
    area.Slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
    area.Slot:SetOffsets({ Left = of.Left, Top = of.Top, Right = of.Right, Bottom = MENU_MARGIN })
    state.listExtra = (DESIGN_H - MENU_MARGIN) - AREA_BOTTOM
    local list = findWidget(menu, "SizeBox_5")
    if valid(list) then list:SetHeightOverride(listBoxHeight()) end

    collapse(findWidget(menu, "UIArea_2"))
    collapse(findWidget(menu, "MoneyBox"))

    local slot = hints.Slot
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
    slot:SetAlignment({ X = 1, Y = 0.5 })
    slot:SetOffsets({ Left = HINTS_OFFSETS.Left, Top = TOP_BAR_HEIGHT / 2,
                      Right = HINTS_OFFSETS.Right, Bottom = HINTS_OFFSETS.Bottom })
    info(string.format("menu frame: no bottom bar, list %.0f high, hints in the top bar", listBoxHeight()))
end

-- A child's layout in its VerticalBox / HorizontalBox slot, and back.
local function slotLayout(w)
    local s, t = w.Slot, {}
    pcall(function() local p = s.Padding; t.padding = { Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom } end)
    pcall(function() local z = s.Size; t.size = { SizeRule = z.SizeRule, Value = z.Value } end)
    pcall(function() t.h = s.HorizontalAlignment end)
    pcall(function() t.v = s.VerticalAlignment end)
    return t
end

local function applySlotLayout(w, t)
    local s = w.Slot
    if t.padding then pcall(function() s:SetPadding(t.padding) end) end
    if t.size then pcall(function() s:SetSize(t.size) end) end
    if t.h then pcall(function() s:SetHorizontalAlignment(t.h) end) end
    if t.v then pcall(function() s:SetVerticalAlignment(t.v) end) end
end

-- Puts `w` into `panel` right after `anchor`, laid out like the anchor. A panel only appends, so
-- the children after the anchor are taken out and put back after `w`, each with its own layout.
local function insertAfter(panel, anchor, w)
    local after, found = {}, false
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if found then table.insert(after, { w = c, layout = slotLayout(c) }) end
        if addr(c) == addr(anchor) then found = true end
    end
    for _, e in ipairs(after) do e.w:RemoveFromParent() end
    panel:AddChild(w)
    applySlotLayout(w, slotLayout(anchor))
    for _, e in ipairs(after) do
        panel:AddChild(e.w)
        applySlotLayout(e.w, e.layout)
    end
end

local function childOfKind(panel, base)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if kind(c) == base then return c end
    end
    return nil
end

local function textLike(tree, base, like)
    local t = newWidget("/Script/CommonUI.CommonTextBlock", tree, base)
    pcall(function() t:SetStyle(like.Style) end)
    pcall(function() t:SetJustification(like.Justification) end)
    return t
end

-- The level row: the game's LevelNum gives way to a text of ours, laid out like it.
local function levelTextFor(attrs, levelBox, levelNum)
    local t = childOfKind(levelBox, "LevelText")
    if t then return t end
    t = textLike(attrs.WidgetTree, "LevelText", levelNum)
    levelBox:AddChild(t)
    applySlotLayout(t, slotLayout(levelNum))
    info("status panel: level row built")
    return t
end

-- The coin row, under the level row: name, icon, amount (the amount right-aligned, like the
-- other values).
local function coinRowFor(menu, attrs, column, levelBox, levelLabel, levelNum)
    local row = childOfKind(column, "CoinRow")
    if row then return row end
    local tree = attrs.WidgetTree
    row = newWidget("/Script/UMG.HorizontalBox", tree, "CoinRow")
    local label = textLike(tree, "CoinLabel", levelLabel)
    label:SetText(FText(gameText("coin_name", "Ancient Coin")))
    row:AddChild(label)
    pcall(function()
        label.Slot:SetSize({ SizeRule = SIZE_FILL, Value = 1.0 })
        label.Slot:SetVerticalAlignment(V_CENTER)
    end)
    local iconBox = newWidget("/Script/UMG.SizeBox", tree, "CoinIconBox")
    iconBox:SetWidthOverride(COIN_ICON_SIZE)
    iconBox:SetHeightOverride(COIN_ICON_SIZE)
    local icon = newWidget("/Script/UMG.Image", tree, "CoinIcon")
    pcall(function() icon:SetBrush(findWidget(findWidget(menu, "CoinDisplay"), "Icon").Brush) end)
    iconBox:AddChild(icon)
    row:AddChild(iconBox)
    pcall(function()
        iconBox.Slot:SetVerticalAlignment(V_CENTER)
        iconBox.Slot:SetPadding({ Left = 0, Top = 0, Right = COIN_GAP, Bottom = 0 })
    end)
    local amount = textLike(tree, "CoinAmount", levelNum)
    row:AddChild(amount)
    pcall(function() amount.Slot:SetVerticalAlignment(V_CENTER) end)
    row:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    insertAfter(column, levelBox, row)
    info("status panel: coin row built")
    return row
end

function syncStatusPanel(menu)
    local attrs = findWidget(menu, "PlayerAttributes")
    local column = findWidget(attrs, "VerticalBox_133")
    local levelBox = findWidget(attrs, "LevelBox")
    local levelLabel = findWidget(attrs, "LevelLabel")
    local levelNum = findWidget(attrs, "LevelNum")
    if not (valid(column) and valid(levelBox) and valid(levelLabel) and valid(levelNum)) then return end

    -- level, EXP to next / total EXP
    local text = levelTextFor(attrs, levelBox, levelNum)
    local level, toNext, total = textOf(levelNum), textOf(findWidget(attrs, "XPNum")), textOf(findWidget(attrs, "TotalXP"))
    if toNext ~= "" and total ~= "" then level = level .. " (" .. toNext .. "/" .. total .. ")" end
    showText(text, level)
    collapse(levelNum)
    collapse(findWidget(attrs, "XpToNextBox"))
    collapse(findWidget(attrs, "TotalXPBox"))

    -- coins
    local row = coinRowFor(menu, attrs, column, levelBox, levelLabel, levelNum)
    showText(row:GetChildAt(2), textOf(findWidget(findWidget(menu, "CoinDisplay"), "Count")))

    -- resistances by the status they resist
    for labelName, key in pairs(RESIST_NAMES) do
        local label = findWidget(attrs, labelName)
        if valid(label) then
            local name = gameText(key, "")
            if name ~= "" then showText(label, name) end
        end
    end
end

-------------------------------------------------------------------------------------------------
-- Startup: hook once the blueprints are loaded.
-------------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------------
-- Turning the item in the inspect window (RotateLeftKey, RotateRightKey)
--
-- The inspect window's 3D view (FS_3DWidget) turns the item while one of its RotateLeftKey /
-- RotateRightKey is held ([ and ] in the game). Only this menu's view gets the new keys: the shop,
-- the journal and other menus have 3D views of their own. The menu's hints for the inspect window
-- (InspectMenuHints: a binding asset for the icon and a text each) point at the shared assets
-- KBOrbitHintLeft / KBOrbitHintRight, so the menu gets copies of them with the new keys' icons;
-- the right one is labelled Rotate Right (the game has Rotate Left on both).
-------------------------------------------------------------------------------------------------

local ROTATE_KEYS = {
    Left = cfg.RotateLeftKey == nil and "Q" or cfg.RotateLeftKey,
    Right = cfg.RotateRightKey == nil and "E" or cfg.RotateRightKey,
}
local PATH_ORBIT_HINT = {
    Left = "/Game/UI/Input/KBOrbitHintLeft.KBOrbitHintLeft",
    Right = "/Game/UI/Input/KBOrbitHintRight.KBOrbitHintRight",
}
local HINT_BINDING = "Binding_2_E96A749243CDE8DBEFB5CF9DC380725E" -- fields of the ButtonHint struct
local HINT_TEXT = "Text_5_21DC940D4C0B3CF51928B8BEB5F7F9D8"

local function setRotateKey(view, prop, key)
    if key == "" then return end
    local fkey = view[prop]
    if fkey.KeyName:ToString() == key then return end
    fkey.KeyName = FName(key)
    if view[prop].KeyName:ToString() ~= key then view[prop] = { KeyName = FName(key) } end
    info("inspect view: " .. prop .. " = " .. view[prop].KeyName:ToString())
end

-- A copy of a hint's binding asset with the icon of `key`, owned by the menu.
local function hintBindingFor(menu, side, key)
    local src = StaticFindObject(PATH_ORBIT_HINT[side])
    if not valid(src) then return nil end
    local icon = keyIcon(key)
    if not icon then
        log("no hint icon in the game for key " .. key .. "; the rotate hint keeps the old icon")
        return nil
    end
    uid = uid + 1
    local name = string.format("%sRotateHint%s_%s_%d", NAME_PREFIX, side, buildId, uid)
    local copy = StaticConstructObject(src:GetClass(), menu, FName(name), 0, 0, false, false, src)
    if not valid(copy) then error("could not copy " .. PATH_ORBIT_HINT[side]) end
    for _, field in ipairs({ "XboxIcon", "PlaystationIcon", "SwitchIcon", "HideWhenController" }) do
        pcall(function() copy[field] = src[field] end) -- in case the template was not copied
    end
    copy.MKBIcon = icon
    return copy
end

local function patchRotateHints(menu)
    local sources = {}
    for side, path in pairs(PATH_ORBIT_HINT) do
        local a = addr(StaticFindObject(path))
        if a then sources[a] = side end
    end
    local copies = {}
    menu.InspectMenuHints:ForEach(function(_, elem)
        local hint = elem:get()
        local side = sources[addr(hint[HINT_BINDING])]
        if not side then return end
        local key = ROTATE_KEYS[side]
        if key ~= "" then
            if copies[side] == nil then copies[side] = hintBindingFor(menu, side, key) or false end
            if copies[side] then hint[HINT_BINDING] = copies[side] end
        end
        if side == "Right" then
            hint[HINT_TEXT] = FText(gameText("buttonhint_rotateright", "Rotate Right"))
        end
        info("inspect hint: rotate " .. side .. (key ~= "" and (" on " .. key) or ""))
    end)
end

function syncInspectRotation(menu)
    if state.rotateHints ~= addr(menu) then
        state.rotateHints = addr(menu) -- once per menu, also after a failure
        local ok, err = pcall(patchRotateHints, menu)
        if not ok then reportError("rotate hints", err) end
    end
    local view = findWidget(findWidget(menu, "FS_InspectItem"), "FS_3DWidget")
    if not valid(view) then return end
    setRotateKey(view, "RotateLeftKey", ROTATE_KEYS.Left)
    setRotateKey(view, "RotateRightKey", ROTATE_KEYS.Right)
end

-- The menu's button hints (MenuButtonHintsWidget): the game builds them anew on every change of
-- the selected item (ClearChildren, then one MenuButtonHintWidget per hint). A new hint's key icon
-- gets its picture and size only when it ticks, after the layout of that frame is done, so for one
-- frame it is laid out with the size of the default picture. The category hints have the mod's
-- Q / E pictures, which are not that size, so they jumped for a frame. The hook runs after SetHints:
-- the icons are refreshed and the row measured again before the frame is laid out.
local function onHintsSet(hints)
    if not valid(hints) then return end
    local tree = hints:GetOuter()
    local menu = valid(tree) and tree:GetOuter() or nil -- the user widget that has the hints
    if not (valid(menu) and addr(menu) == state.menuAddr and className(menu) == MENU_CLASS) then return end
    local box = findWidget(hints, "HintContainer")
    if not valid(box) then return end
    for i = 0, box:GetChildrenCount() - 1 do
        local icon = findWidget(box:GetChildAt(i), "InputViewIcon")
        if valid(icon) then
            local ok, err = pcall(function() icon:RefreshKeyIcon() end)
            if not ok then reportError("hint icon", err) end
        end
    end
    hints:ForceLayoutPrepass()
end

local hooks = {
    { path = PATH_MENU_TICK, fn = function(ctx)
        local ok, e = pcall(onMenuTick, ctx:get())
        if not ok then reportError("menu tick", e) end
    end },
    { path = "/Game/UI/Menus/InventoryEntry.InventoryEntry_C:Construct", fn = function(ctx)
        local ok, e = pcall(onEntryConstructed, ctx:get())
        if not ok then reportError("new entry", e) end
    end },
    { path = "/Game/UI/Input/MenuButtonHintsWidget.MenuButtonHintsWidget_C:SetHints", fn = function(ctx)
        local ok, e = pcall(onHintsSet, ctx:get())
        if not ok then reportError("button hints", e) end
    end },
    { path = "/Script/UMG.ScrollBox:ScrollWidgetIntoView", fn = function(ctx, widget, animate, destination, padding)
        local ok, e = pcall(onScrollIntoView, ctx, widget, animate, destination, padding)
        if not ok then reportError("list scroll", e) end
    end },
}

local PATH_ITEM_DISPLAY = "/Game/UI/Menus/StatusMenu/ItemDisplay.ItemDisplay_C:"
for _, fname in ipairs({ "Refresh", "RefreshQS", "UpdateItemCount", "UpdateEquippedBadge" }) do
    table.insert(hooks, { path = PATH_ITEM_DISPLAY .. fname, fn = function(ctx)
        local ok, e = pcall(onDisplayRefreshed, ctx:get())
        if not ok then reportError("entry refresh", e) end
    end })
end

if POPUP then
    table.insert(hooks, { path = PATH_ENTRY_CLICKED, fn = function(ctx)
        local ok, e = pcall(onEntryClicked, ctx:get())
        if not ok then reportError("item popup", e) end
    end })
    table.insert(hooks, { path = "/Game/UI/Menus/GameMenu.GameMenu_C:OpenInspectModal", fn = function(ctx)
        local ok, e = pcall(onInspectOpened, ctx:get())
        if not ok then reportError("inspect window", e) end
    end })
    table.insert(hooks, { path = PATH_BUTTON_CLICKED, fn = function(ctx)
        -- only buttons of the menu the mod has set up, found from the button itself: a menu kept
        -- from an earlier frame may be gone, and a button of another widget may now have the
        -- address of one of its old buttons
        -- (our own buttons are made by CreateWidget, outside the menu: their SizeBox is the
        -- menu's)
        local okM, m = pcall(function()
            local b = ctx:get()
            return findOuterOfClass(b, MENU_CLASS) or findOuterOfClass(b:GetParent(), MENU_CLASS)
        end)
        if not (okM and valid(m) and addr(m) == state.menuAddr) then return end
        local okPin, errPin = pcall(pinActionItem, m) -- before the dialog handles the click
        if not okPin then reportError("item action", errPin) end
        if popup.actionsMenu ~= state.menuAddr then return end
        local fn = popup.actions[addr(ctx:get())]
        if not fn then return end
        -- after the click has been handled, not inside it
        ExecuteInGameThread(function()
            local ok, e = pcall(fn)
            if not ok then reportError("popup button", e) end
        end)
    end })
end

-------------------------------------------------------------------------------------------------
-- Favorites (Favorites, FavoriteKey, FavoriteIconScale)
--
-- A favorite item has a star in the top-right corner of its tile and comes first in its category.
-- Favorites are kept apart from the game's saves, in favorites.txt in the mod's folder: one line
-- "<save slot> <item>" per favorite, so every save slot has its own (the slot is the game
-- instance's GetActiveSaveSlotIndex). The file is written at once on every change.
-- Favorites come first by their place in the grid only (arrangeAll gives them the first cells,
-- keeping their order); the game's own item list and entries keep the game's order. An earlier
-- version reordered the game's sorted array in a post-hook on the native SortObjectArrayDirectly:
-- UE4SS 4.0 called that post callback twice, nested, and the game crashed (seen with the black
-- box log while switching categories fast), so the mod hooks no sort.
-- A favorite is set or cleared from the item popup, or with FavoriteKey on its tile.
-------------------------------------------------------------------------------------------------

if cfg.Favorites ~= false then (function()
    local STAR = utf8 and utf8.char(0x2605) or "\226\152\133" -- U+2605 black star
    local STAR_COLOR = { R = 1.0, G = 0.78, B = 0.25, A = 1.0 }
    -- bySlot[slot][item name] = true; names: the active slot's set
    local fav = { bySlot = nil, names = {}, slot = nil }

    local source = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
    local modDir = source:match("^@?(.*)[/\\]Scripts[/\\][^/\\]*$") or "ue4ss/Mods/RoyalInventory"
    local FILE = modDir .. "/favorites.txt"

    local function readFile()
        fav.bySlot = {}
        local f = io.open(FILE, "r")
        if not f then return end
        for line in f:lines() do
            local slot, name = line:match("^%s*(%-?%d+)%s+(%S+)%s*$")
            if slot then
                slot = tonumber(slot)
                fav.bySlot[slot] = fav.bySlot[slot] or {}
                fav.bySlot[slot][name] = true
            end
        end
        f:close()
    end

    local function writeFile()
        local f, err = io.open(FILE, "w")
        if not f then error("cannot write " .. FILE .. ": " .. tostring(err)) end
        f:write("# Royal Inventory favorites: <save slot> <item>\n")
        local slots = {}
        for slot in pairs(fav.bySlot) do slots[#slots + 1] = slot end
        table.sort(slots)
        for _, slot in ipairs(slots) do
            local names = {}
            for name in pairs(fav.bySlot[slot]) do names[#names + 1] = name end
            table.sort(names)
            for _, name in ipairs(names) do f:write(slot, " ", name, "\n") end
        end
        f:close()
    end

    -- the favorites of the save slot the game plays now
    local function loadFavorites()
        if not fav.bySlot then readFile() end
        local gi = FindFirstOf("FS_GameInstance_C")
        local slot = valid(gi) and gi:GetActiveSaveSlotIndex() or nil
        fav.slot = slot
        fav.names = slot and fav.bySlot[slot] or {}
    end

    local function isFavorite(item)
        return valid(item) and fav.names[objName(item)] == true
    end

    -- For arrangeAll: a test "is this entry a favorite", or nil when the save slot has none.
    state.favoriteTest = function()
        loadFavorites()
        if next(fav.names) == nil then return nil end
        return function(e)
            local ok, yes = pcall(function() return valid(e) and isFavorite(e.Item) end)
            return ok and yes == true
        end
    end

    -- The list was rebuilt (a category change, a favorite toggled): lay out the cells again on the
    -- next tick, even if the new list happens to look like the old one to listKey.
    table.insert(hooks, { path = "/Game/UI/Menus/GameMenu.GameMenu_C:UpdateInventory", fn = function()
        state.listKey = nil
    end })

    -- The star on a tile (made once per entry, then shown or hidden). p: the entry's parts.
    state.syncStar = function(entry, p)
        local d = p.display
        local anchor = p.badges and p.badges[1] and p.badges[1].w
        if not (valid(d) and valid(anchor)) then return end
        local canvas = anchor:GetParent()
        if not valid(canvas) then return end
        local star = nil
        for i = 0, canvas:GetChildrenCount() - 1 do
            local c = canvas:GetChildAt(i)
            if kind(c) == "FavStar" then star = c break end
        end
        local wanted = isFavorite(entry.Item)
        if not star then
            if not wanted then return end
            star = newWidget("/Script/CommonUI.CommonTextBlock", d.WidgetTree, "FavStar")
            local count = p.count
            if valid(count) then
                pcall(function() star:SetStyle(count.Style) end)
                pcall(function() star:SetFont(count.Font) end)
            end
            star:SetText(FText(STAR))
            star:SetColorAndOpacity({ SpecifiedColor = STAR_COLOR, ColorUseRule = 0 })
            star:SetVisibility(VIS_HIT_TEST_INVISIBLE)
            canvas:AddChild(star)
            pinCanvasSlot(star, 1, 0, COUNT_PAD + 1) -- one unit further in than the count
            local scale = cfg.FavoriteIconScale or 1
            star:SetRenderTransformPivot({ X = 1, Y = 0 })
            star:SetRenderScale({ X = scale, Y = scale })
        end
        star:SetVisibility(wanted and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
    end

    -- Set or clear the favorite, then let the game build the list again (new order, stars).
    local function toggleFavorite(menu, item)
        if not (valid(menu) and valid(item)) then return end
        loadFavorites()
        if not fav.slot then error("no active save slot") end
        local name = objName(item)
        local names = fav.bySlot[fav.slot] or {}
        fav.bySlot[fav.slot] = names
        names[name] = (not names[name]) or nil
        fav.names = names
        writeFile()
        info("favorite " .. name .. " in slot " .. fav.slot .. ": " .. tostring(names[name] == true))
        menu:UpdateInventory()
    end

    -- Popup button, under Inspect.
    state.favoriteButton = function(menu, modal, panel, like, before, itemAddr)
        local entry = entryOf(itemAddr)
        local item = entry and entry.Item or nil
        if not valid(item) then return end
        loadFavorites()
        local label = isFavorite(item) and (cfg.UnfavoriteLabel or "Unfavorite")
            or (cfg.FavoriteLabel or "Favorite")
        local box, button = popupButton(menu, panel, "FavoriteButton", like, label, before)
        box:SetVisibility(VIS_VISIBLE)
        pcall(function() buttonSlot(button):GetContent():GetChildAt(0):SetText(FText(label)) end)
        onPopupButton(button, function()
            modal:Cancel()
            local e = entryOf(itemAddr)
            if e then toggleFavorite(menu, e.Item) end
        end)
    end

    -- FavoriteKey on the tile under the mouse.
    local function onFavoriteClick()
        local grid = state.grid
        if not valid(grid) then return end
        local menu = findOuterOfClass(grid, MENU_CLASS)
        if not (valid(menu) and addr(menu) == state.menuAddr and menu:IsVisible()) then return end
        for _, name in ipairs({ "EquipModal", "ItemActionModal", "FS_InspectItem" }) do
            local w = findWidget(menu, name)
            local okO, open = pcall(function() return w.IsOpen end)
            if okO and open == true then return end
        end
        for i = 0, grid:GetChildrenCount() - 1 do
            local e = grid:GetChildAt(i)
            if valid(e) and e:IsHovered() then
                local item = e.Item
                if valid(item) and objName(item) ~= "NullItem" then toggleFavorite(menu, item) end
                return
            end
        end
    end

    -- The key in FavoriteKey: a UE key name (MiddleMouseButton, F, PageUp, ThumbMouseButton, ...)
    -- or a UE4SS key name (MIDDLE_MOUSE_BUTTON, PAGE_UP, XBUTTON_ONE, ...); "" turns it off.
    local ALIASES = {
        ThumbMouseButton = "XBUTTON_ONE", ThumbMouseButton2 = "XBUTTON_TWO",
        Enter = "RETURN", SpaceBar = "SPACE", Escape = "ESCAPE", BackSpace = "BACKSPACE",
        CapsLock = "CAPS_LOCK", Delete = "DEL", Insert = "INS",
        Left = "LEFT_ARROW", Right = "RIGHT_ARROW", Up = "UP_ARROW", Down = "DOWN_ARROW",
        ["0"] = "ZERO", ["1"] = "ONE", ["2"] = "TWO", ["3"] = "THREE", ["4"] = "FOUR",
        ["5"] = "FIVE", ["6"] = "SIX", ["7"] = "SEVEN", ["8"] = "EIGHT", ["9"] = "NINE",
    }
    local function keyByName(name)
        if not Key or type(name) ~= "string" or name == "" then return nil end
        local snake = name:gsub("(%l)(%u)", "%1_%2"):upper()
        local tries = { name, ALIASES[name] or name, name:upper(), snake,
                        (snake:gsub("^NUM_PAD_", "NUM_")) }
        for i = 1, 5 do
            local n = tries[i]
            if Key[n] then return Key[n], n end
        end
        return nil
    end

    local keyName = cfg.FavoriteKey
    if keyName == nil then keyName = "MiddleMouseButton" end
    if keyName ~= "" then
        local key, found = keyByName(keyName)
        if key then
            local ok = pcall(RegisterKeyBind, key, function()
                ExecuteInGameThread(function()
                    local okC, e = pcall(onFavoriteClick)
                    if not okC then reportError("favorite key", e) end
                end)
            end)
            info("favorite key " .. tostring(keyName) .. " = " .. tostring(found)
                .. (ok and "" or " (not registered)"))
        else
            reportError("favorite key", "unknown key name in FavoriteKey: " .. tostring(keyName))
        end
    end
end)() end

-------------------------------------------------------------------------------------------------
-- Weapon slot keys (WeaponSlotKeys)
--
-- The keys the player has bound in the game's controls to the weapon slots (EquipWeapon1..3) and
-- the throwing weapon slots (EquipThrowWeapon1..3) work on the tile under the mouse as well: they
-- put that weapon into the slot, or take it out when it is there already. The mod runs what the
-- slot buttons of the game's equip dialog run: the menu's ToggleItemInSlot for its
-- ItemWe'reActioningOn. The keys are read from the game's mappings on every press, so a key
-- changed in the controls applies at once.
-------------------------------------------------------------------------------------------------

if cfg.WeaponSlotKeys ~= false then (function()
    -- the item's EquipSlot (ItemEquipSlotType) for each action
    local ACTIONS = { EquipWeapon = 3, EquipThrowWeapon = 2 }
    local ACTION_ITEM_PROP = "ItemWe'reActioningOn"

    -- slot type and index (0-based) of the action the key is bound to, or nil
    local function slotForKey(menu, keyName)
        local found = nil
        local function scan(mappings)
            if found or not mappings then return end
            mappings:ForEach(function(_, elem)
                if found then return end
                local m = elem:get()
                if m.Key.KeyName:ToString() == keyName then
                    local action, n = m.ActionName:ToString():match("^(%a+)(%d)$")
                    if action and ACTIONS[action] then found = { ACTIONS[action], tonumber(n) - 1 } end
                end
            end)
        end
        local pc = menu:GetOwningPlayer()
        if valid(pc) and valid(pc.PlayerInput) then pcall(scan, pc.PlayerInput.ActionMappings) end
        local settings = StaticFindObject("/Script/Engine.Default__InputSettings")
        if valid(settings) then pcall(scan, settings.ActionMappings) end
        if found then return found[1], found[2] end
        return nil
    end

    local function modalOpen(menu, name)
        local w = findWidget(menu, name)
        if not valid(w) then return false end
        local ok, open = pcall(function() return w.IsOpen end)
        return ok and open == true
    end

    local function onSlotKey(keyName)
        local grid = state.grid
        if not valid(grid) then return end
        local menu = findOuterOfClass(grid, MENU_CLASS)
        if not (valid(menu) and addr(menu) == state.menuAddr) then return end
        if not menu:IsVisible() then return end
        local entry = nil
        for i = 0, grid:GetChildrenCount() - 1 do
            local e = grid:GetChildAt(i)
            if valid(e) and e:IsHovered() then entry = e break end
        end
        if not entry then return end
        if modalOpen(menu, "EquipModal") or modalOpen(menu, "ItemActionModal")
            or modalOpen(menu, "FS_InspectItem") then return end
        local slotType, index = slotForKey(menu, keyName)
        if slotType then -- a slot past the game's count (another mod may set fewer)
            local balance = StaticFindObject("/Game/Player/PlayerBalance.PlayerBalance")
            local prop = ({ [1] = "AccessorySlotCount", [2] = "DaggerSlotCount", [3] = "WeaponSlotCount" })[slotType]
            if valid(balance) and prop and index >= balance[prop] then return end
        end
        info("slot key " .. keyName .. " over " .. objName(entry.Item) .. ": " .. tostring(slotType) .. " " .. tostring(index))
        if not slotType then return end
        local item = entry.Item
        if not (valid(item) and item.Equippable and item.EquipSlot == slotType) then
            info("slot key " .. keyName .. ": " .. objName(item) .. " does not go into that slot")
            return
        end
        menu[ACTION_ITEM_PROP] = item
        menu:ToggleItemInSlot(index)
        info("slot key " .. keyName .. ": " .. objName(item) .. " toggled in slot " .. index
            .. " (type " .. slotType .. ")")
    end

    -- UE key names and the UE4SS keys for them: the keys a slot is likely bound to
    local keys = {}
    local DIGITS = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
    local DIGITS_UE4SS = { "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }
    for i, d in ipairs(DIGITS) do
        keys[d] = DIGITS_UE4SS[i]
        keys["NumPad" .. d] = "NUM_" .. DIGITS_UE4SS[i]
    end
    for c = string.byte("A"), string.byte("Z") do keys[string.char(c)] = string.char(c) end
    for i = 1, 12 do keys["F" .. i] = "F" .. i end

    local bound = 0
    for ueName, keyName in pairs(keys) do
        local key = Key and Key[keyName]
        if key then
            local ok = pcall(RegisterKeyBind, key, function()
                ExecuteInGameThread(function()
                    local okKey, e = pcall(onSlotKey, ueName)
                    if not okKey then reportError("weapon slot key", e) end
                end)
            end)
            if ok then bound = bound + 1 end
        end
    end
    info("weapon slot keys: listening to " .. bound .. " keys")
end)() end

local function tryHooks()
    local left = 0
    for _, h in ipairs(hooks) do
        if not h.done then
            if valid(StaticFindObject(h.path)) then
                local ok, err
                local fn, post = h.fn, h.post
                if post then
                    ok, err = pcall(RegisterHook, h.path, fn, post)
                else
                    ok, err = pcall(RegisterHook, h.path, fn)
                end
                if ok then
                    h.done = true
                    info("hooked " .. h.path)
                else
                    reportError("RegisterHook " .. h.path, err)
                    h.done = true -- do not retry a hook that fails
                end
            else
                left = left + 1
            end
        end
    end
    return left == 0
end

local allHooked = false
LoopAsync(1000, function()
    if allHooked then return true end
    ExecuteInGameThread(function()
        if tryHooks() then allHooked = true end
    end)
    return false
end)

info("loaded " .. VERSION)
