-- Reuse VUL-built tile visuals; the game still owns entries, items and focus.
return function(c)
    local ui, cfg = c.ui, c.cfg
    local scripts = debug.getinfo(1,"S").source:match("^@(.+[/\\])")
    local qol = io.open(scripts.."../../VanillaQoL/Scripts/main.lua","r")
    if qol then qol:close() end
    local columns = math.max(1, math.floor(cfg.Columns or 8))
    local gap = math.max(0, cfg.Gap or 4) / 2
    local padding = math.max(0, cfg.CountPadding or 2)
    local iconPadding = math.max(0, cfg.IconPadding or 6)
    local corner = padding + (cfg.BadgeShift or 5)
    local fill = {Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}}
    local function tile(menu, display)
        local function label(sample)
            return function() return ui:label(menu, sample, "") end
        end
        local root, refs = ui:build(menu, {
            class = "CanvasPanel", setup = function(w) w:SetVisibility(3) end,
            children = {
                {id = "icon", class = "Image", style = display.Icon,
                    slot = {anchors = fill, offsets = {Left = iconPadding,
                        Top = iconPadding, Right = iconPadding, Bottom = iconPadding}}},
                {id = "count", create = label(display.Count), slot = {
                    anchors = {Minimum = {X = 1, Y = 1}, Maximum = {X = 1, Y = 1}},
                    alignment = {X = 1, Y = 1}, autoSize = true,
                    position = {X = -padding - display.Count.Slot.Padding.Right,
                        Y = -(cfg.CountBottomPadding or -10) - display.Count.Slot.Padding.Bottom}}},
                {id = "equipped", create = label(display.EquippedIcon),
                    setup = function(w)
                        w:SetRenderTransformPivot({X = 0, Y = 0})
                        w:SetRenderScale({X = cfg.EquippedIconScale or .67, Y = cfg.EquippedIconScale or .67})
                    end,
                    slot = {autoSize = true, position = {X = corner, Y = corner}}},
                {id = "quick", class = "Image", style = display.QuickSelectIcon,
                    setup = function(w)
                        w:SetRenderTransformPivot({X = 0, Y = 0})
                        w:SetRenderScale({X = cfg.QuickSlotIconScale or 2, Y = cfg.QuickSlotIconScale or 2})
                    end,
                    slot = {autoSize = true, position = {X = corner, Y = corner}}},
                -- EquippedDiamond (Royal Inventory 1.1.0): an equipped item gets the quick slot
                -- diamond instead of the "E". Equippable items never go to the quick slots, so
                -- the two diamonds never meet on a tile.
                {id = "equippedDiamond", class = "Image", style = display.QuickSelectIcon,
                    setup = function(w)
                        w:SetRenderTransformPivot({X = 0, Y = 0})
                        w:SetRenderScale({X = cfg.QuickSlotIconScale or 2, Y = cfg.QuickSlotIconScale or 2})
                        w:SetVisibility(1)
                    end,
                    slot = {autoSize = true, position = {X = corner, Y = corner}}},
            },
        })
        return {widget = root, refs = refs}
    end
    return function(menu, scope)
        local original = menu.Inventory
        local scroll = original:GetParent()
        local scaler, refs = ui:build(menu, {
            class = "ScaleBox", setup = function(w) w:SetStretch(3) end,
            -- The SizeBox is always Columns tiles wide, so a category with one or two items is
            -- scaled like a full one (Royal Inventory 1.0.3) instead of stretched over the list.
            children = {{id = "width", class = "SizeBox", setup = function(w)
                w:SetMinDesiredWidth(columns * (80 + gap * 2))
            end, children = {{id = "grid", class = "UniformGridPanel", slot={hAlign=1}, setup = function(w)
                w:SetSlotPadding({Left = gap, Top = gap, Right = gap, Bottom = gap})
                w:SetMinDesiredSlotWidth(80 + gap * 2)
                w:SetMinDesiredSlotHeight(80 + gap * 2)
            end}}}},
        })
        local grid, views, displays = refs.grid, {}, {}
        local inventory = {grid=grid}
        local filter, scheduled, alive = nil, false, true
        local hidden, trackedNames, trackedIcons = {}, {}, {}
        local fav = c.favorites
        local favorite = fav.external
        local badgeCanvases = {}
        local function alignShortcut(label)
            local host = label:GetParent()
            if not c.valid(host) then return end
            local canvas = host:GetParent()
            local view = c.valid(canvas) and badgeCanvases[canvas:GetAddress()]
            if not view or not c.valid(label.Slot) then return end
            local lease = ModRef:GetSharedVariable("VanillaUILibrary.mount/"..label.Slot:GetAddress())
            if lease and lease:match("/quick%-slot$") then
                c.edit(view.scope,label.Slot,"HorizontalAlignment",3)
                c.edit(view.scope,label,"Pivot",{X=1,Y=0})
            end
        end
        local function mark(view, name)
            local marked, prefix
            if favorite then
                local base = view.entry.Item.Name:ToString()
                name = name or c.text(view.display.Itemname)
                prefix = base ~= "" and #name > #base and name:sub(-#base) == base
                    and name:sub(1,#name-#base):match("^%s*(.-)%s*$") or ""
                marked = prefix ~= ""
            else
                marked = next(fav.ids) and fav.ids[view.entry.Item:GetFName():ToString()]
                prefix = fav.options.ApplyPrefix and fav.options.FavoritePrefix or ""
            end
            if marked and prefix ~= "" and not view.star then
                view.star = ui:label(menu, view.display.EquippedIcon, prefix)
                local base = view.star.ColorAndOpacity.SpecifiedColor
                view.starBase = {R=base.R, G=base.G, B=base.B}
                -- CommonUI re-applies the label's style colour (on input changes, for example), which
                -- would undo a colour set on the label. Tint it through a transparent Border instead.
                view.starHost = ui:native(menu, "Border")
                view.starHost:SetBrushColor({R=0,G=0,B=0,A=0})
                view.starHost:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
                view.starHost:SetContent(view.star)
                local slot = view.widget:AddChildToCanvas(view.starHost)
                ui:layout(slot,{anchors={Minimum={X=0,Y=1},Maximum={X=0,Y=1}},alignment={X=0,Y=1},
                    autoSize=true,position={X=corner,Y=-corner}})
            end
            if view.star then
                if marked and c.text(view.star) ~= prefix then view.star:SetText(FText(prefix)) end
                view.starHost:SetVisibility(marked and prefix ~= "" and 3 or 1)
                if not favorite then
                    local tint, b = fav.options.ApplyColor and fav.options.FavColor or nil, view.starBase
                    local function ch(v, s) return (s and s > 0.01) and v / s or v end
                    if tint then
                        view.starHost:SetContentColorAndOpacity({R=ch(tint.R,b.R),G=ch(tint.G,b.G),B=ch(tint.B,b.B),A=tint.A or 1})
                    else
                        view.starHost:SetContentColorAndOpacity({R=1,G=1,B=1,A=1})
                    end
                end
            end
        end
        local rows = {}
        for i = 0, original:GetChildrenCount() - 1 do rows[#rows + 1] = original:GetChildAt(i) end
        -- A later component can fail while attaching the rail. Restore the native rows on rollback.
        scope:defer(function()
            if c.valid(original) then for _,row in ipairs(rows) do original:AddChild(row) end end
        end)
        original:ClearChildren()
        c.edit(scope, original, "Visibility", 1)
        c.mount(scope, scroll, "inventory-grid", scaler)
        -- Lua references alone do not keep UMG widgets alive across Unreal GC.
        local spareTiles = ui:native(menu, "VerticalBox")
        spareTiles:SetVisibility(1)
        c.mount(scope, scroll, "spare-tiles", spareTiles)
        assert(c.edit(scope, menu, "RoyalInventory.Inventory", grid))
        local function update(view, artwork)
            local d, r = view.display, view.refs
            if artwork then ui:style(r.icon, d.Icon) end
            r.count:SetText(d.Count:GetText())
            r.count:SetVisibility(d.Count:GetVisibility())
            r.equipped:SetText(d.EquippedIcon:GetText())
            local equipped = d.EquippedIcon:GetVisibility()
            if cfg.EquippedDiamond == false then
                r.equipped:SetVisibility(equipped)
                r.equippedDiamond:SetVisibility(1)
            else
                r.equipped:SetVisibility(1)
                r.equippedDiamond:SetVisibility((equipped == 1 or equipped == 2) and 1 or 3)
            end
            r.quick:SetVisibility(d.QuickSelectIcon:GetVisibility())
        end
        local function place(entry, index)
            local view = views[index + 1]
            local slot = entry.Slot
            local slotId = slot:GetAddress()
            if view and c.same(view.entry, entry) and view.slot == slotId then return end
            ui:layout(slot, {row = math.floor(index / columns), column = index % columns, hAlign = 0, vAlign = 0})
            if view and c.same(view.entry, entry) then view.slot = slotId; return end
            local display = entry.ItemDisplay
            view = view or tile(menu, display)
            if view.parked then
                view.widget:RemoveFromParent()
                view.parked = false
            end
            views[index + 1] = view
            view.entry, view.display, view.scope = entry, display, ui:scope()
            view.slot = slotId
            for _, widget in ipairs({display.Icon, display.EquippedIcon, display.QuickSelectIcon}) do
                view.scope:keep(assert(ui:patch(widget, "Opacity", 0)))
            end
            view.scope:keep(assert(ui:patch(display.Itemname:GetParent(), "Visibility", 1)))
            -- Keep the display and its shared VUL badge region visible above our tile.
            local lift = (80 - display.Slot:GetOffsets().Bottom) / 2
            c.mount(view.scope, display.Icon:GetParent(), "tile", view.widget,
                {anchors = fill, offsets = {Left = 0, Top = -lift, Right = 0, Bottom = -lift}, zOrder = 0})
            displays[display:GetAddress()] = view
            if qol and entry.Item.Consumable then
                local canvas = display.Icon:GetParent()
                view.badgeCanvasId = canvas:GetAddress()
                badgeCanvases[view.badgeCanvasId] = view
                for i=0,canvas:GetChildrenCount()-1 do
                    local host = canvas:GetChildAt(i)
                    if host:GetClass():GetFName():ToString()=="HorizontalBox" then
                        for j=0,host:GetChildrenCount()-1 do alignShortcut(host:GetChildAt(j)) end
                    end
                end
            end
            if favorite then
                trackedNames[display.Itemname:GetAddress()] = view
                trackedIcons[display.Icon:GetAddress()] = view.refs.icon
                trackedIcons[display.QuickSelectIcon:GetAddress()] = view.refs.quick
            end
            mark(view)
            update(view, true)
        end
        local sortedBefore = false
        function inventory.filter(predicate, moveFocus)
            local sort = not favorite and fav.options.SortFavoritesToTop and next(fav.ids) ~= nil
            if not filter and not predicate and not sort and not sortedBefore then return end
            sortedBefore = sort
            filter = predicate
            local visible, first, selected = 0, nil, nil
            local ordered, regular = {}, {}
            for i = 0, grid:GetChildrenCount() - 1 do
                local row = grid:GetChildAt(i)
                if sort and fav.ids[row.Item:GetFName():ToString()] then ordered[#ordered+1]=row
                else regular[#regular+1]=row end
            end
            for _,row in ipairs(regular) do ordered[#ordered+1]=row end
            for _,row in ipairs(ordered) do
                local id, slot = row:GetAddress(), row.Slot
                local show = not predicate or predicate(row.Item)
                if show then
                    if hidden[id] then row:SetVisibility(hidden[id]); hidden[id]=nil end
                    first = first or row
                    if (moveFocus or predicate) and c.same(row.Item, menu.SelectedItem) then selected=row end
                elseif not hidden[id] then
                    hidden[id]=row:GetVisibility()
                    row:SetVisibility(1)
                end
                local pos = show and visible or 0
                local y, x = math.floor(pos / columns), pos % columns
                if slot.Row ~= y then slot:SetRow(y) end
                if slot.Column ~= x then slot:SetColumn(x) end
                if show then visible=visible+1 end
            end
            if first and (moveFocus or (predicate and not selected)) then
                local row = selected or first
                row.FS_Button:SetKeyboardFocus()
                row.FS_Button:BP_OnHovered()
            end
            return visible
        end
        local function reconcile()
            scheduled = false
            local count = grid:GetChildrenCount()
            -- Release moved cells as a group before reusing them in the new order.
            for i, v in ipairs(views) do
                if v.scope and (i > count or not c.same(v.entry,grid:GetChildAt(i-1))) then
                    if v.badgeCanvasId then
                        badgeCanvases[v.badgeCanvasId] = nil
                        v.badgeCanvasId = nil
                    end
                    displays[v.display:GetAddress()] = nil
                    if favorite and c.valid(v.display) then
                        trackedNames[v.display.Itemname:GetAddress()] = nil
                        trackedIcons[v.display.Icon:GetAddress()] = nil
                        trackedIcons[v.display.QuickSelectIcon:GetAddress()] = nil
                    end
                    local id = v.entry:GetAddress()
                    if hidden[id] and c.valid(v.entry) then v.entry:SetVisibility(hidden[id]) end
                    hidden[id]=nil
                    v.scope:remove()
                    if i > count then
                        spareTiles:AddChild(v.widget)
                        v.parked = true
                    end
                    v.scope, v.entry, v.display = nil, nil, nil
                end
            end
            for i = 0, count - 1 do place(grid:GetChildAt(i), i) end
            if inventory.onRefresh then inventory.onRefresh() end
        end
        local function deferRefresh()
            if scheduled then return end
            scheduled = true
            ExecuteInGameThreadWithDelay(1,function()
                if alive and scheduled and c.valid(grid) then reconcile() end
            end)
        end
        scope:keep(ui:watch("/Game/UI/Menus/InventoryEntry.InventoryEntry_C:Construct", function(ref)
            local entry = ref:get()
            if c.same(entry:GetParent(), grid) then
                local view = displays[entry.ItemDisplay:GetAddress()]
                if not view or view.slot ~= entry.Slot:GetAddress() then deferRefresh() end
            end
        end, true))
        if qol then
            -- VUL sets the quick-slot badge's size after mounting it in its shared host.
            scope:keep(ui:watch("/Script/UMG.HorizontalBoxSlot:SetSize", function(ref)
                local label = ref:get().Content
                if c.valid(label) then alignShortcut(label) end
            end,true))
        end
        if favorite then
            scope:keep(ui:watch("/Script/UMG.TextBlock:SetText", function(ref, value)
                local label=ref:get()
                local view=trackedNames[label:GetAddress()]
                if view then mark(view,value:get():ToString()) end
            end,true))
        end
        if favorite then
            scope:keep(ui:watch("/Script/UMG.Image:SetColorAndOpacity", function(ref, value)
                local image = ref:get()
                local copy = trackedIcons[image:GetAddress()]
                if copy then copy:SetColorAndOpacity(value:get()) end
            end,true))
        end
        for _, event in ipairs({"Refresh", "RefreshQS", "UpdateItemCount", "UpdateEquippedBadge"}) do
            scope:keep(ui:watch("/Game/UI/Menus/StatusMenu/ItemDisplay.ItemDisplay_C:" .. event, function(ref)
                local view = displays[ref:get():GetAddress()]
                if view then update(view, event == "Refresh") end
            end, true))
        end
        scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:UpdateInventory", function(ref)
            if c.same(ref:get(), menu) then reconcile() end
        end, true))
        scope:keep(ui:watch("/Script/UMG.ScrollBox:ScrollWidgetIntoView", function(ref, _, _, destination, pad)
            if c.same(ref:get(), scroll) then destination:set(0); pad:set(0) end
        end, true))
        scope:defer(function()
            alive = false
            if filter and c.valid(grid) then inventory.filter(nil, false) end
            for _, view in ipairs(views) do if view.scope then view.scope:remove() end end
            if c.valid(grid) and c.valid(original) then
                local current = {}
                for i = 0, grid:GetChildrenCount() - 1 do current[#current + 1] = grid:GetChildAt(i) end
                for _, row in ipairs(current) do original:AddChild(row) end
            end
        end)
        if not favorite then
            function inventory.toggleFavorite(item)
                local ok, why = fav.toggle(menu,item)
                if not ok then print("[RoyalInventory] Could not save favorites: "..tostring(why).."\n"); return end
                for _,view in pairs(displays) do if c.same(view.entry.Item,item) then mark(view) end end
                inventory.filter(filter,false)
                if inventory.onFavorite then inventory.onFavorite() end
            end
            local lastInput = -1
            -- hovered: a mouse button marks the tile under the mouse, other input the selected item.
            local function input(hovered)
                if menu.Closed or not menu:IsInViewport() or not c.shown(grid) then return end
                for _,name in ipairs({"FS_InspectItem","EquipModal","ItemActionModal","FS_Modal"}) do
                    if c.shown(c.find(menu,name)) then return end
                end
                for _,view in pairs(displays) do
                    local target = hovered and view.entry:IsHovered()
                        or not hovered and c.same(view.entry.Item,menu.SelectedItem)
                    if target and c.shown(view.entry) and c.valid(view.entry.Item)
                        and view.entry.Item:GetFName():ToString() ~= "NullItem" then
                        local now = os.clock()
                        if now-lastInput < .2 then return end
                        lastInput = now
                        inventory.toggleFavorite(view.entry.Item)
                        return
                    end
                end
            end
            fav.onInput=input
            scope:defer(function() if fav.onInput==input then fav.onInput=nil end end)
            local pad=fav.options.GamepadFavoriteKey
            if pad and pad~="" then
                local inputDevice=StaticFindObject("/Script/FB_Utils.Default__FB_InputSubsystem")
                local key={KeyName=FName(pad)}
                local held=inputDevice:IsKeyDown(menu,key)
                scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick",function(ref)
                    if not c.same(ref:get(),menu) then return end
                    local down=inputDevice:IsKeyDown(menu,key)
                    if down and not held then input() end
                    held=down
                end,true))
            end
        end
        function inventory.populate()
            for _,row in ipairs(rows) do grid:AddChild(row) end
            rows={}
            reconcile()
        end
        return inventory
    end
end
