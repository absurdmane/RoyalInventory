-- Weapon slot keys (WeaponSlotKeys), from Royal Inventory 1.1.0 by absurdmane (MIT).
-- The keys the player has bound in the game's controls to the weapon slots (EquipWeapon1..3) and
-- the throwing weapon slots (EquipThrowWeapon1..3) also work on the tile under the mouse: they put
-- that weapon into the slot, or take it out when it is there already. This runs what the slot
-- buttons of the game's equip dialog run: the menu's ToggleItemInSlot for ItemWe'reActioningOn.
-- The mappings are read on every press, so a key changed in the controls applies at once, and the
-- setting is read on every press too, so Vanilla Mod Menu can switch it without a restart.
return function(c, current)
    local cfg, valid = c.cfg, c.valid
    -- the item's EquipSlot (ItemEquipSlotType) for each action
    local actions = {EquipWeapon = 3, EquipThrowWeapon = 2}
    local counts = {[1] = "AccessorySlotCount", [2] = "DaggerSlotCount", [3] = "WeaponSlotCount"}
    local function log(message)
        if cfg.Debug then print("[VanillaBetterInventory] " .. message .. "\n") end
    end

    -- Slot type and 0-based index of the action the key is bound to, or nil.
    local function slotForKey(menu, keyName)
        local found
        local function scan(mappings)
            if found or not mappings then return end
            mappings:ForEach(function(_, element)
                if found then return end
                local mapping = element:get()
                if mapping.Key.KeyName:ToString() == keyName then
                    local action, n = mapping.ActionName:ToString():match("^(%a+)(%d)$")
                    if action and actions[action] then found = {actions[action], tonumber(n) - 1} end
                end
            end)
        end
        local player = menu:GetOwningPlayer()
        if valid(player) and valid(player.PlayerInput) then pcall(scan, player.PlayerInput.ActionMappings) end
        local settings = StaticFindObject("/Script/Engine.Default__InputSettings")
        if valid(settings) then pcall(scan, settings.ActionMappings) end
        if found then return found[1], found[2] end
    end

    local function open(menu, name)
        local widget = c.find(menu, name)
        if not valid(widget) then return false end
        local ok, isOpen = pcall(function() return widget.IsOpen end)
        if ok and type(isOpen) == "boolean" then return isOpen end
        return c.shown(widget)
    end

    local function press(keyName)
        if cfg.WeaponSlotKeys == false then return end
        local menu, grid = current()
        if not (valid(menu) and valid(grid)) or menu.Closed or not menu:IsVisible() then return end
        local entry
        for i = 0, grid:GetChildrenCount() - 1 do
            local child = grid:GetChildAt(i)
            if valid(child) and child:IsHovered() then entry = child; break end
        end
        if not entry or not valid(entry.Item) then return end
        if open(menu, "EquipModal") or open(menu, "ItemActionModal") or open(menu, "FS_InspectItem") then return end
        local slotType, index = slotForKey(menu, keyName)
        if not slotType then return end
        -- a slot past the game's count (another mod may set fewer)
        local balance = StaticFindObject("/Game/Player/PlayerBalance.PlayerBalance")
        if valid(balance) and index >= balance[counts[slotType]] then return end
        local item = entry.Item
        if not (item.Equippable and item.EquipSlot == slotType) then
            log("slot key " .. keyName .. ": " .. item:GetFName():ToString() .. " does not go into that slot")
            return
        end
        menu["ItemWe'reActioningOn"] = item
        menu:ToggleItemInSlot(index)
        log("slot key " .. keyName .. ": " .. item:GetFName():ToString() .. " toggled in slot " .. index)
    end

    -- UE key names and the UE4SS keys for them: the keys a slot is likely bound to.
    local keys = {}
    local digits = {"Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"}
    local upper = {"ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE"}
    for i, name in ipairs(digits) do
        keys[name] = upper[i]
        keys["NumPad" .. name] = "NUM_" .. upper[i]
    end
    for code = string.byte("A"), string.byte("Z") do keys[string.char(code)] = string.char(code) end
    for i = 1, 12 do keys["F" .. i] = "F" .. i end

    local bound = 0
    for ueName, keyName in pairs(keys) do
        local key = Key and Key[keyName]
        if key and pcall(RegisterKeyBind, key, function()
            ExecuteInGameThread(function()
                local ok, why = pcall(press, ueName)
                if not ok then print("[VanillaBetterInventory] weapon slot key: " .. tostring(why) .. "\n") end
            end)
        end) then bound = bound + 1 end
    end
    log("weapon slot keys: listening to " .. bound .. " keys")
end
