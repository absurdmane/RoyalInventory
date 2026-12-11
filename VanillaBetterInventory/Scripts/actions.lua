-- Native modals retain all game transactions; VUL supplies the extra commands.
return function(c)
    local ui, cfg = c.ui, c.cfg
    local scripts = debug.getinfo(1, "S").source:match("^@(.+[/\\])")
    local place = dofile(scripts .. "layout.lua")(c)
    local find, valid, shown = c.find, c.valid, c.shown
    local fill = {Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}}
    local function available(widget)
        local visibility = widget:GetVisibility()
        return visibility ~= 1 and visibility ~= 2
    end
    return function(menu, scope, panels, inventory)
        if cfg.ItemPopup == false then return {pin = function() end} end
        local inspect = find(menu, "FS_InspectItem")
        local switcher = find(inspect, "ItemTypeSwitcher")
        local equip, consume = find(menu, "EquipModal"), find(menu, "ItemActionModal")
        local popups, pinned, detailsWanted, target = {}, nil, false, nil
        local function pin()
            if pinned and shown(consume) and not c.same(menu["ItemWe'reActioningOn"], pinned) then
                menu["ItemWe'reActioningOn"] = pinned
            end
        end
        local function openDetails()
            detailsWanted = true
            menu:OpenInspectModal()
        end
        local function makePopup(scope, modal)
            local cancel = find(modal, "SizeBox_2")
            local sample = find(modal, "CancelButton")
            local function command(caption)
                local button = ui:widget(menu, sample:GetClass())
                button:SetStyle(sample.Style)
                local text = find(sample, "Subcontent"):GetContent():GetChildAt(0)
                local content = ui:build(menu, {class="Overlay", setup=function(w) w:SetVisibility(3) end,
                    children={{create=function() return ui:label(menu, text, caption) end,
                        slot={hAlign=2,vAlign=2}}}})
                find(button,"Subcontent"):SetContent(content)
                return button
            end
            local controls, refs = ui:build(menu, {class = "VerticalBox", children = {
                {id = "unequipBox", class = "SizeBox", setup = function(w) w:SetHeightOverride(50) end,
                    children = {{id = "unequip", create = function() return command(c.translate("modal_unequip", "Unequip")) end}}},
                {class = "SizeBox", setup = function(w) w:SetHeightOverride(50) end,
                    children = {{id = "inspect", create = function() return command(c.translate("buttonhint_inspect", "Inspect")) end}}},
            }})
            local favoriteLabel, favoriteTarget
            if inventory.toggleFavorite then
                local box = ui:native(menu,"SizeBox")
                box:SetHeightOverride(50)
                local button = command("")
                favoriteLabel = find(button,"Subcontent"):GetContent():GetChildAt(0)
                box:SetContent(button)
                controls:AddChildToVerticalBox(box)
                scope:keep(ui:onActivate(button,function()
                    modal:Cancel()
                    inventory.toggleFavorite(favoriteTarget)
                end))
            end
            scope:keep(assert(ui:wrap(cancel, controls, {copyLayout = true})))
            scope:keep(ui:onActivate(refs.unequip, function()
                modal:Cancel()
                -- The game unequips its SelectedItem, which follows the mouse across other tiles
                -- on the way to the popup: set it back first (Royal Inventory 1.0.4).
                if c.valid(target) then menu.SelectedItem = target end
                menu:UnequipSelectedItem()
            end))
            scope:keep(ui:onActivate(refs.inspect, function()
                modal:Cancel()
                openDetails()
            end))
            for _, name in ipairs({"Title", "Spacer", "Spacer_103", "Spacer_2"}) do
                c.edit(scope, find(modal, name), "Visibility", 1)
            end
            c.edit(scope, modal.Slot, "ZOrder", 2)
            c.edit(scope, modal.Slot, "AutoSize", false)
            c.edit(scope, modal.Slot, "Anchors", fill)
            c.edit(scope, modal.Slot, "Alignment", {X = 0, Y = 0})
            c.edit(scope, modal.Slot, "Offsets", {Left = 0, Top = 0, Right = 0, Bottom = 0})
            local window = find(modal, "Window")
            local scale = cfg.PopupScale or .8
            c.edit(scope, window, "Pivot", {X = 0, Y = 0})
            c.edit(scope, window, "Transform", {Translation = {X = 0, Y = 0}, Scale = {X = scale, Y = scale},
                Shear = {X = 0, Y = 0}, Angle = 0})
            if c.same(modal, consume) then
                c.edit(scope, find(modal, "Border"), "Visibility", find(equip, "Border"):GetVisibility())
                -- Preserve the background's native paint index below the menu commands.
                local bg = find(modal,"Bg")
                local backing = ui:native(modal,"Border")
                ui:style(backing,find(equip,"Bg"))
                backing:SetVisibility(3)
                scope:keep(assert(ui:wrap(bg,backing)))
                c.edit(scope,bg,"Opacity",0)
                local slot = find(modal, "ExtraButtons")
                local quick = slot:GetContent()
                local box = ui:build(menu, {class = "SizeBox", setup = function(w) w:SetHeightOverride(50) end})
                scope:keep(assert(ui:wrap(quick, box)))
            end
            return {refs = refs, window = window, favoriteLabel=favoriteLabel, target=function(item) favoriteTarget=item end}
        end
        local layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
        local device = FindFirstOf("CommonInputSubsystem")
        local function tileRect(item)
            local tile
            menu.InventoryEntries:ForEach(function(_, entry)
                local row = entry:get()
                if not tile and c.valid(row) and c.same(row.Item, item) and shown(row) then tile = row end
            end)
            return tile and place(menu, tile)
        end
        local function position(modal, popup, equipped, item)
            popup.refs.unequipBox:SetVisibility(equipped and 0 or 1)
            local mouse, viewport, dpi = layout:GetMousePositionOnViewport(menu), layout:GetViewportSize(menu), layout:GetViewportScale(menu)
            local factor = math.min(viewport.X / dpi / 1920, viewport.Y / dpi / 1080)
            local function design(point)
                return (point.X - (viewport.X / dpi - 1920 * factor) / 2) / factor,
                    (point.Y - (viewport.Y / dpi - 1080 * factor) / 2) / factor
            end
            local scale = cfg.PopupScale or .8
            modal:ForceLayoutPrepass()
            local height = popup.window:GetDesiredSize().Y * scale
            if height <= 0 then height = (equipped and 450 or 380) * scale end
            local width = 520 * scale
            -- A mouse click lands on the tile; gamepad and keyboard open the popup beside it.
            local tile = tileRect(item)
            local x, y
            if not tile or (not c.valid(device) or device:GetCurrentInputType() == 0)
                and mouse.X >= tile.Left and mouse.X <= tile.Right and mouse.Y >= tile.Top and mouse.Y <= tile.Bottom then
                x, y = design(mouse)
                x = x + width + 12 > 1920 and x - width - 12 or x + 12
                y = y + 12
            else
                local left, top = design({X = tile.Left, Y = tile.Top})
                local right = design({X = tile.Right, Y = tile.Bottom})
                x = right + 12 + width > 1920 and left - width - 12 or right + 12
                y = top
            end
            y = math.min(y, 1080 - height)
            c.edit(scope, popup.window.Slot, "Anchors", {Minimum = {X = 0, Y = 0}, Maximum = {X = 0, Y = 0}})
            c.edit(scope, popup.window.Slot, "Alignment", {X = 0, Y = 0})
            local offsets = popup.window.Slot:GetOffsets()
            c.edit(scope, popup.window.Slot, "Offsets", {Left = math.max(0, x), Top = math.max(0, y),
                Right = offsets.Right, Bottom = offsets.Bottom})
        end
        scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:itemEntryClicked", function(ref)
            if not c.same(ref:get(), menu) then return end
            c.edit(scope, inspect, "Visibility", 0)
            local page, actions = switcher:GetActiveWidgetIndex(), switcher:GetActiveWidget()
            local hasActions = false
            if page == 0 or page == 1 then
                for i = 0, actions:GetChildrenCount() - 1 do
                    local button = actions:GetChildAt(i)
                    if available(button) and button:GetIsEnabled() then hasActions = true; break end
                end
            end
            if not hasActions then panels.details(); return end
            local item = menu.SelectedItem
            target = item
            local equipped = page == 1 and available(find(inspect, "Unequip"))
            c.edit(scope, inspect, "Visibility", 1)
            inspect:Close_Internal()
            local modal
            if page == 1 then
                menu:OpenEquipItemMenu(item)
                modal = equip
            else
                pinned = item
                menu:OpenItemActionMenu(item)
                modal = consume
                pin()
            end
            local id = modal:GetAddress()
            if not popups[id] then
                local popupScope = ui:scope()
                local ok, result = pcall(makePopup, popupScope, modal)
                if not ok then popupScope:remove(); error(result, 0) end
                popups[id] = result
                scope:keep(popupScope)
            end
            if page == 0 then
                local label = ui:walk(menu.ToggleQuickUseButton, function(w)
                    return w:IsA(StaticFindObject("/Script/UMG.TextBlock"))
                end)
                local inSlot = false
                menu.InventoryEntries:ForEach(function(_, entry)
                    local row = entry:get()
                    if c.same(row.Item, item) then inSlot = shown(row.ItemDisplay.QuickSelectIcon) end
                end)
                c.edit(scope, label, "Text", c.translate(inSlot and "modal_removefromquickslots" or "modal_addtoquickslots",
                    inSlot and "Remove From Quick Slots" or "Add To Quick Slots"))
            end
            if popups[id].favoriteLabel then
                popups[id].target(item)
                local marked = c.favorites.ids[item:GetFName():ToString()]
                local lang=StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary"):GetCurrentLanguage():ToString()
                local caption=marked and "Remove from favorites" or "Add to favorites"
                if lang:lower():match("^ru") then caption=marked and "Убрать из избранного" or "В избранное" end
                popups[id].favoriteLabel:SetText(FText(caption))
            end
            position(modal, popups[id], equipped, item)
            -- Rebuilding the use popup drops the focus its native default button had.
            if c.same(modal, consume) then modal:FocusDefaultButton() end
        end, true))
        scope:keep(ui:onActivate(menu.ToggleQuickUseButton, function()
            if not pinned or not shown(consume) then return end
            pin()
            menu:GetOwningPlayerPawn():ToggleQuickSlotItem(pinned)
            menu:CloseItemActionMenu()
            menu.InventoryEntries:ForEach(function(_, row) row:get().ItemDisplay:RefreshQS() end)
        end))
        scope:keep(ui:watch("/Game/UI/UI_Style/FS_Button.FS_Button_C:BP_OnClicked", pin, true))
        scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:OpenInspectModal", function(ref)
            if c.same(ref:get(), menu) then
                c.edit(scope, inspect, "Visibility", 0)
                if detailsWanted then detailsWanted = false; panels.details() end
            end
        end, true))
        return {pin = pin}
    end
end
