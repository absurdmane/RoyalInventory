-- Royal Inventory by absurdmane (MIT), built on Vanilla UI Library components.
local scripts = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])"))
local api = dofile(scripts .. "../../VanillaUILibrary/Scripts/api.lua")
assert(api.major == 1 and (api.minor > 4 or api.minor == 4 and api.patch >= 7),
    "Royal Inventory requires Vanilla UI Library API 1.4.7 or later")
local ui = api.client("RoyalInventory")
local cfg = dofile(scripts .. "config.lua")
local c = dofile(scripts .. "context.lua")(ui, cfg)
c.favorites = dofile(scripts .. "favorites.lua")(c,scripts)
local attachGrid, attachPanels, attachStatus, attachActions
-- These factories cache their settings, so a settings change rebuilds them.
local function factories()
    attachGrid = dofile(scripts .. "grid.lua")(c)
    attachPanels = dofile(scripts .. "panels.lua")(c)
    attachStatus = dofile(scripts .. "status.lua")(c)
    attachActions = dofile(scripts .. "actions.lua")(c)
end
local attachInput = dofile(scripts .. "input.lua")(ui, cfg)
local attachHints = dofile(scripts .. "hints.lua")
local attachFilters = dofile(scripts .. "filters.lua")
local classify = dofile(scripts .. "item_types.lua")
local attachSlotKeys = dofile(scripts .. "slot_keys.lua")
local keycap = dofile(scripts .. "../../VanillaUILibrary/Scripts/keycap.lua")
local textures = {}
local function texture(owner, name)
    if not c.valid(textures[name]) then
        if name == "AKey" or name == "DKey" then
            textures[name] = assert(keycap(name:sub(1,1)), "Missing Vanilla UI keycap")
            return textures[name]
        end
        local renderer = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
        textures[name] = renderer:ImportFileAsTexture2D(owner, scripts .. "../Art/" .. name .. ".png")
        assert(c.valid(textures[name]), "Missing Royal Inventory artwork " .. name)
    end
    return textures[name]
end
local active
local labels = {}
function c.translate(key, fallback)
    if labels[key] == nil then
        local library = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
        local value = library:TextFromStringTable(FName("/Game/StringTables/ImportedStringTable.ImportedStringTable"), key):ToString()
        labels[key] = value ~= "" and not value:find("MISSING") and value or fallback
    end
    return labels[key]
end
-- Strings the game's table lacks, picked by the game's language: c.say{en=..., ru=..., zh=...}.
function c.say(strings)
    local intl = StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary")
    local language = intl:GetCurrentLanguage():ToString():lower()
    return language:match("^ru") and strings.ru or language:match("^zh") and strings.zh or strings.en
end
factories()
-- Keys patched into native input assets or bound at startup still need a restart.
local startupOnly = {PreviousCategoryKey = true, NextCategoryKey = true, RotateLeftKey = true,
    RotateRightKey = true, FreeLeftRight = true, FavoriteKey = true}
local pending = false
local function applySettings()
    pending = false
    local ok, fresh = pcall(dofile, scripts .. "config.lua")
    if not ok or type(fresh) ~= "table" then
        print("[RoyalInventory] Could not reload config.lua: " .. tostring(fresh) .. "\n")
        return
    end
    local backup = {}
    for key, value in pairs(cfg) do backup[key] = value end
    for key, value in pairs(fresh) do
        if not startupOnly[key] and (cfg[key] == nil or type(cfg[key]) == type(value)) then cfg[key] = value end
    end
    local built, why = pcall(factories)
    if not built then
        for key in pairs(cfg) do cfg[key] = nil end
        for key, value in pairs(backup) do cfg[key] = value end
        factories()
        print("[RoyalInventory] Kept previous settings: " .. tostring(why) .. "\n")
        return
    end
    if c.favorites.reload then c.favorites.reload(cfg) end
    if cfg.Debug then print("[RoyalInventory] settings reloaded\n") end
end
local function release(id)
    if active and active.id == id then
        active.scope:remove()
        active = nil
        c.reset()
        labels = {}
        if pending then applySettings() end
    end
end
-- Vanilla Mod Menu notifies after each saved change. An open inventory keeps its
-- layout; the new values apply when it is opened next. Without the menu nothing changes.
local subscribed, reason = pcall(function()
    dofile(scripts .. "mod_changes.lua").subscribe({}, function()
        if active then pending = true else applySettings() end
    end)
end)
if not subscribed then print("[RoyalInventory] Live settings unavailable: " .. tostring(reason) .. "\n") end
-- Install Blueprint handlers once a real menu has been constructed and its
-- UFunctions are executable. The screen subscription also covers a mod reload.
attachSlotKeys(c, function()
    if active and c.valid(active.menu) and active.grid then return active.menu, active.grid.grid end
end)
local installed = false
local function install()
    if installed then return end
    installed = true
    ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick", function(ref)
        local menu = ref:get()
        if menu.Closed or not menu:IsInViewport() then return end
        local id = menu:GetAddress()
        if not active or active.id ~= id then
            if active then release(active.id) end
            local s = {id = id, menu = menu, scope = ui:scope(), dirty = true}
            local ok, why = xpcall(function()
                s.grid = attachGrid(menu, s.scope)
                s.panels = attachPanels(menu, s.scope)
                s.grid.onFavorite = function() s.dirty = true end
                s.description = c.find(menu, "FS_DescriptionText")
                s.inspectDescription = c.find(c.find(menu, "FS_InspectItem"), "FS_DescriptionText")
                for _, event in ipairs({"SetTextRaw", "SetTextFromItem"}) do
                    s.scope:keep(ui:watch("/Game/UI/Widgets/FS_DescriptionText.FS_DescriptionText_C:" .. event, function(ref)
                        if c.same(ref:get(), s.description) or c.same(ref:get(), s.inspectDescription) then s.dirty = true end
                    end, true))
                end
                s.actions = attachActions(menu, s.scope, s.panels, s.grid)
                attachStatus(menu, s.scope)
                attachInput(menu, s.scope, texture)
                attachHints(c,menu,s.scope)
                s.grid.onRefresh = attachFilters(c, menu, s.scope, s.grid, classify, texture)
                s.grid.populate()
            end, debug.traceback)
            if not ok then
                s.scope:remove()
                c.reset()
                error(why)
            end
            active = s
            if cfg.Debug then print("[RoyalInventory] ready 1.2.0\n") end
        end
        local s = active
        s.actions.pin()
        local item = c.valid(menu.SelectedItem) and menu.SelectedItem:GetAddress() or false
        if item ~= s.item or s.dirty then
            s.item, s.dirty = item, false
            s.panels.update()
        end
    end, true)
    for _, event in ipairs({"UpdateInventory", "OpenInspectModal", "itemEntryClicked"}) do
        ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:" .. event, function(ref)
            if active and ref:get():GetAddress() == active.id then active.dirty = true end
        end, true)
    end
    ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Close", function(ref)
        local menu, id = ref:get(), ref:get():GetAddress()
        ExecuteInGameThreadWithDelay(1, function()
            if not c.valid(menu) or menu.Closed or not menu:IsInViewport() then release(id) end
        end)
    end, true)
end
NotifyOnNewObject("/Game/UI/Menus/GameMenu.GameMenu_C",function(menu)
    if not installed and not menu:GetFName():ToString():match("^Default__") then ExecuteInGameThread(install) end
end)
ui:onScreen("GameMenu", function(menu, scope)
    install()
    local id = menu:GetAddress()
    scope:defer(function() release(id) end)
end)
