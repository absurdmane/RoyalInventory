-- Native menu bindings and hint artwork. Attach once to a live GameMenu scope.
return function(ui, cfg)
    local directory = "/Game/UI/Input/"
    local bindingField = "Binding_2_E96A749243CDE8DBEFB5CF9DC380725E"
    local captionField = "Text_5_21DC940D4C0B3CF51928B8BEB5F7F9D8"
    local digits = {One = "1Key", Two = "2Key", Three = "3Key", Four = "4Key"}
    local arrows = {Left = true, Right = true, Gamepad_DPad_Left = true, Gamepad_DPad_Right = true}
    local patched = {}
    local bindings = {
        {name = "PrevTab", key = cfg.PreviousCategoryKey or "A"},
        {name = "NextTab", key = cfg.NextCategoryKey or "D"},
        {name = "ListPageUp", navigation = true},
        {name = "ListPageDown", navigation = true},
    }
    local rotate = {Left = cfg.RotateLeftKey or "A", Right = cfg.RotateRightKey or "D"}

    local function valid(object)
        return object ~= nil and object:IsValid()
    end
    local function load(path)
        local asset = StaticFindObject(path)
        if not valid(asset) then
            local ok, loaded = pcall(LoadAsset, path)
            asset = ok and loaded or nil
        end
        return valid(asset) and asset or nil
    end
    local function icon(key, menu, texture)
        local name = digits[key] or (#key == 1 and key:upper() .. "Key") or key
        if texture and (key == "A" or key == "D") then return texture(menu, name) end
        return load(directory .. "Images/" .. name .. "." .. name)
    end
    local function patch(spec, menu, texture)
        if spec.key == "" or (spec.navigation and cfg.FreeLeftRight == false) then
            return true
        end
        local asset = load(directory .. spec.name .. "." .. spec.name)
        if not asset then return false end
        if patched[spec.name] == asset:GetAddress() then return true end
        asset.Bindings:ForEach(function(_, reference)
            local key = reference:get()
            local name = key.KeyName:ToString()
            if spec.navigation and arrows[name] then
                key.KeyName = FName("None")
            elseif spec.key and not name:match("^Gamepad") then
                key.KeyName = FName(spec.key)
            end
        end)
        if spec.key then
            local artwork = icon(spec.key, menu, texture)
            if artwork then
                asset.MKBIcon = artwork
            else
                print("[VanillaBetterInventory] No native key icon for " .. spec.key .. "; keeping the original hint.\n")
            end
        end
        patched[spec.name] = asset:GetAddress()
        return true
    end

    return function(menu, scope, texture)
        local hintsPatched, bindingsReady, tickHandle = false, false
        local copies = {}
        local inspect = ui:find(menu, "FS_InspectItem")
        local hints = ui:find(menu, "MenuButtonHintsWidget")
        local view, originalKeys
        local function updateRotation(refresh)
            if refresh or not valid(view) then
                if refresh or not valid(inspect) then inspect = ui:find(menu, "FS_InspectItem") end
                local current = valid(inspect) and ui:find(inspect, "FS_3DWidget")
                if not valid(view) or not valid(current) or current:GetAddress() ~= view:GetAddress() then
                    view, originalKeys = current, {}
                end
            end
            if valid(view) then
                for side, key in pairs(rotate) do
                    local property = "Rotate" .. side .. "Key"
                    if key ~= "" and view[property].KeyName:ToString() ~= key then
                        originalKeys[property] = originalKeys[property] or view[property].KeyName:ToString()
                        view[property] = {KeyName = FName(key)}
                    end
                end
            end
            if hintsPatched then return end
            hintsPatched = true
            menu.InspectMenuHints:ForEach(function(_, reference)
                local hint = reference:get()
                for side, key in pairs(rotate) do
                    local source = load(directory .. "KBOrbitHint" .. side .. ".KBOrbitHint" .. side)
                    local binding = hint[bindingField]
                    if source and valid(binding) and binding:GetAddress() == source:GetAddress() then
                        local artwork = key ~= "" and icon(key, menu, texture)
                        if artwork then
                            local copy = StaticConstructObject(source:GetClass(), menu, FName("None"), 0, 0, false, false, source)
                            assert(valid(copy), "Could not copy native orbit hint")
                            for _, field in ipairs({"XboxIcon", "PlaystationIcon", "SwitchIcon", "HideWhenController"}) do
                                copy[field] = source[field]
                            end
                            copy.MKBIcon = artwork
                            copies[#copies + 1] = {hint = hint, source = source, copy = copy}
                            hint[bindingField] = copy
                        end
                        if side == "Right" then
                            local text = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
                            hint[captionField] = text:TextFromStringTable(FName("/Game/StringTables/ImportedStringTable.ImportedStringTable"), "buttonhint_rotateright")
                        end
                    end
                end
            end)
        end
        local function tick()
            if not bindingsReady then
                bindingsReady = true
                for _, spec in ipairs(bindings) do
                    if not patch(spec, menu, texture) then bindingsReady = false end
                end
            end
            if not hintsPatched or not valid(view) then updateRotation() end
            if bindingsReady and hintsPatched and valid(view) and tickHandle then tickHandle:remove() end
        end
        tickHandle = scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick", function(reference)
            if reference:get():GetAddress() == menu:GetAddress() then tick() end
        end, true))
        for _, event in ipairs({"/Game/UI/Menus/GameMenu.GameMenu_C:OpenInspectModal",
            "/Game/UI/Widgets/FS_InspectItem.FS_InspectItem_C:OpenForItem"}) do
            scope:keep(ui:watch(event, function(reference)
                local owner = reference:get()
                if owner:GetAddress() == menu:GetAddress() or owner:GetAddress() == menu.FS_InspectItem:GetAddress() then updateRotation(true) end
            end, true))
        end
        scope:keep(ui:watch("/Game/UI/Input/MenuButtonHintsWidget.MenuButtonHintsWidget_C:SetHints", function(reference)
            if not valid(hints) or reference:get():GetAddress() ~= hints:GetAddress() then return end
            local row = ui:find(hints, "HintContainer")
            for i = 0, row:GetChildrenCount() - 1 do
                local artwork = ui:find(row:GetChildAt(i), "InputViewIcon")
                if valid(artwork) then artwork:RefreshKeyIcon() end
            end
            hints:ForceLayoutPrepass()
        end, true))
        scope:defer(function()
            if valid(view) then
                for property, key in pairs(originalKeys or {}) do
                    if view[property].KeyName:ToString() == rotate[property:match("Rotate(.+)Key")] then
                        view[property] = {KeyName = FName(key)}
                    end
                end
            end
            for _, entry in ipairs(copies) do
                if valid(menu) and valid(entry.source) and valid(entry.copy)
                    and valid(entry.hint[bindingField]) and entry.hint[bindingField]:GetAddress() == entry.copy:GetAddress() then
                    entry.hint[bindingField] = entry.source
                end
            end
        end)
        tick()
    end
end
