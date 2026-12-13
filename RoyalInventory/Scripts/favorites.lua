-- Favorites: a list per save slot in favorites.txt in the mod's folder, one line
-- "<save slot> <item>" per favorite (the format of Royal Inventory 1.1), and the key that sets
-- or clears one. The file is written at once on every change.
return function(c, scripts)
    local cfg = c.cfg
    local fav = {ids = {}, enabled = cfg.Favorites}
    if not fav.enabled then return fav end
    local path = scripts .. "../favorites.txt"
    local bySlot, slot
    local function read()
        bySlot = {}
        local file = io.open(path, "r")
        if not file then return end
        for line in file:lines() do
            local n, id = line:match("^%s*(%-?%d+)%s+(%S+)%s*$")
            if n then
                n = tonumber(n)
                bySlot[n] = bySlot[n] or {}
                bySlot[n][id] = true
            end
        end
        file:close()
    end
    local function write()
        local file, why = io.open(path, "w")
        if not file then return nil, why end
        file:write("# Royal Inventory favorites: <save slot> <item>\n")
        local slots = {}
        for n in pairs(bySlot) do slots[#slots + 1] = n end
        table.sort(slots)
        for _, n in ipairs(slots) do
            local ids = {}
            for id in pairs(bySlot[n]) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do file:write(n, " ", id, "\n") end
        end
        file:close()
        return true
    end
    -- The favorites of the save slot the game plays now. Called when the inventory opens.
    function fav.load()
        if not bySlot then read() end
        local game = FindFirstOf("FS_GameInstance_C")
        slot = c.valid(game) and game:GetActiveSaveSlotIndex() or nil
        if slot then bySlot[slot] = bySlot[slot] or {} end
        fav.ids = slot and bySlot[slot] or {}
    end
    function fav.toggle(menu, item)
        if not c.valid(item) then return true end
        local id = item:GetFName():ToString()
        if id == "NullItem" or id == "None" then return true end
        if not slot then return nil, "no active save slot" end
        fav.ids[id] = not fav.ids[id] or nil
        local ok, why = write()
        if not ok then
            fav.ids[id] = not fav.ids[id] or nil
            return nil, why
        end
        if cfg.PlaySound then
            local sound = LoadAsset("/Game/Audio/AudioSource/MenuClick.MenuClick")
            if c.valid(sound) then
                StaticFindObject("/Script/Engine.Default__GameplayStatics"):PlaySound2D(menu, sound, 1, 1, 0, nil, nil, true)
            end
        end
        return true
    end
    -- FavoriteKey: a UE key name as in Royal Inventory 1.1 ("MiddleMouseButton", "F", "PageUp",
    -- ...) or a UE4SS one ("XBUTTON_ONE"); "" = only the popup button.
    local aliases = {
        ThumbMouseButton = "XBUTTON_ONE", ThumbMouseButton2 = "XBUTTON_TWO",
        Enter = "RETURN", SpaceBar = "SPACE", Escape = "ESCAPE", BackSpace = "BACKSPACE",
        CapsLock = "CAPS_LOCK", Delete = "DEL", Insert = "INS",
        Left = "LEFT_ARROW", Right = "RIGHT_ARROW", Up = "UP_ARROW", Down = "DOWN_ARROW",
        ["0"] = "ZERO", ["1"] = "ONE", ["2"] = "TWO", ["3"] = "THREE", ["4"] = "FOUR",
        ["5"] = "FIVE", ["6"] = "SIX", ["7"] = "SEVEN", ["8"] = "EIGHT", ["9"] = "NINE",
    }
    local name = cfg.FavoriteKey
    local snake = name:gsub("(%l)(%u)", "%1_%2"):upper()
    local key
    for _, try in ipairs({name, aliases[name] or name, name:upper(), snake, (snake:gsub("^NUM_PAD_", "NUM_"))}) do
        if not key and Key[try] then key, name = Key[try], try end
    end
    if not key then
        if name ~= "" then print("[RoyalInventory] Unknown key name in FavoriteKey: " .. name .. "\n") end
        return fav
    end
    -- A mouse button acts on the tile under the mouse and gets no keyboard hint.
    local mouse = name:match("MOUSE_BUTTON$") ~= nil or name:match("^XBUTTON_") ~= nil
    if not mouse then fav.hintKey = name end
    RegisterKeyBind(key, function()
        ExecuteInGameThread(function() if fav.onInput then fav.onInput(mouse) end end)
    end)
    return fav
end
