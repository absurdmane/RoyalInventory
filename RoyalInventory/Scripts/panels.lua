-- Native descriptions and inspection rendering remain the providers of content.
-- Each visible screen owns one fresh heading/stat tree and its cached native refs.
return function(ctx)
    local ui, cfg = ctx.ui, ctx.cfg
    local find, valid, shown = ctx.find, ctx.valid, ctx.shown
    local nextToTitle = cfg.LevelNextToTitle ~= false
    local statLines = cfg.StatLines ~= false
    local spacing = cfg.TitleSpacing or 6
    local secondary = {
        {"PowermeterStat", "CommonTextBlock_1", "PowerSpeedText", "LevelSpeed"},
        {"DaggerSpeed", "CommonTextBlock_6", "DaggerSpeedText"},
        {"CellCostStat", "CommonTextBlock_4", "GunCellConsumption"},
    }

    local function text(widget)
        return (ctx.text(widget):gsub("^%s+", ""):gsub("%s+$", ""))
    end

    local function margin(left, top, right, bottom)
        return {Left=left, Top=top, Right=right, Bottom=bottom}
    end

    local function scaleNode(id, value, children)
        return {id=id, class="ScaleBox", setup=function(w)
            w:SetStretch(7)
            w:SetUserSpecifiedScale(value)
        end, children=children}
    end

    local function caption(id, sample, role, slot)
        return {id=id, create=function(owner)
            return valid(sample) and ui:label(owner, sample, "") or ui:text(owner, role, "")
        end, slot=slot}
    end

    local function power(baseText, bonusText)
        local base = tonumber(baseText)
        local percent = tonumber(bonusText:match("^([%+%-]?%d+%.?%d*)%s*%%$") or "")
        if not base or not percent or percent == 0 then
            return "", baseText .. (not base and bonusText ~= "" and (" " .. bonusText) or "")
        end
        local value = base * (1 + percent / 100)
        local result = base % 1 == 0 and tostring(math.floor(value + .5)) or string.format("%.1f", value)
        return result, "(" .. baseText .. ")"
    end

    return function(menu, scope)
        local inspect = find(menu, "FS_InspectItem")
        local panels = {}
        local function edit(widget, property, value)
            if valid(widget) then return ctx.edit(scope, widget, property, value) end
        end
        local function dimension(widget, axis, value)
            if valid(widget) then return ctx.dimension(scope, widget, axis, value) end
        end

        local function makePanel(owner, inspecting)
            local desc = find(owner, "FS_DescriptionText")
            if not valid(desc) or not valid(desc:GetParent()) then return nil end
            local source = find(owner, inspecting and "ItemInspect_WeaponStats" or "WeaponStats")
            local level = valid(source) and find(source, "WeaponLevelStats") or nil
            local nativeTitle = inspecting and find(owner, "Title") or nil
            local sample = nativeTitle or find(find(menu, "CoinDisplay"), "Itemname")
            local factor = inspecting and 1 or (cfg.StatsScale or .8)
            local stats = {source=source, level=level, rows={}}
            for _, name in ipairs({"Power", "LevelPower", "DamageType"}) do
                stats[name] = valid(source) and find(source, name) or nil
            end
            for _, row in ipairs(secondary) do
                stats.rows[#stats.rows+1] = {
                    row=valid(source) and find(source, row[1]) or nil,
                    label=valid(source) and find(source, row[2]) or nil,
                    value=valid(source) and find(source, row[3]) or nil,
                    bonus=row[4] and valid(source) and find(source, row[4]) or nil,
                }
            end

            local header = {id="heading", class="HorizontalBox", slot={padding=margin(0, inspecting and 0 or 12, 0, spacing)}, children={
                caption("title", sample, "heading", {fill=1, vAlign=1}),
            }}
            local levelNode = scaleNode("levelScale", factor, {{id="levelBox", class="SizeBox", setup=function(w)
                w:SetWidthOverride(260)
                w:SetHeightOverride(34)
            end, children={{id="level", class="WeaponLevelStats"}}}})
            levelNode.slot = {vAlign=1, padding=margin(12,0,0,0)}
            if nextToTitle then header.children[#header.children+1] = levelNode end
            local rows = {id="statRows", class="VerticalBox", slot={hAlign=1}, children={
                {id="powerRow", class="HorizontalBox", slot={padding=margin(0,0,0,2)}, children={
                    caption("real", stats.LevelPower, "bonus", {vAlign=3}),
                    caption("base", stats.Power, "stat", {vAlign=3, padding=margin(5,0,0,0)}),
                    caption("damage", stats.Power, "stat", {vAlign=3, padding=margin(8,0,0,0)}),
                }},
                {id="secondaryRow", class="HorizontalBox", children={
                    caption("secondary", stats.Power, "stat", {vAlign=3}),
                    caption("bonus", stats.LevelPower, "bonus", {vAlign=3, padding=margin(8,0,0,0)}),
                }},
            }}
            local children = {header}
            if statLines then
                local block = scaleNode("statScale", factor, {rows})
                block.slot = {hAlign=1,padding=margin(0,0,0,spacing)}
                children[#children+1] = block
                if not nextToTitle then
                    levelNode.slot = {padding=margin(0,0,0,spacing)}
                    children[#children+1] = levelNode
                end
            end
            children[#children+1] = scaleNode("description", inspecting and 1 or (cfg.DescriptionScale or .72))
            local tree, refs = ui:build(owner, {class="VerticalBox", children=children})
            scope:keep(assert(ui:wrap(desc, tree, {into=refs.description, layout={hAlign=0,vAlign=0}})))
            refs.title:SetAutoWrapText(true)

            local levelRefs = {}
            if refs.level and valid(level) then
                for _, name in ipairs({"LevelNum", "LevelLabel", "CommonTextBlock_222", "WidgetSwitcher_1", "Fill", "FillBorder", "ShadowBorder"}) do
                    local from, to = find(level, name), find(refs.level, name)
                    if valid(from) and valid(to) then levelRefs[name] = {from=from,to=to} end
                end
                local spacer = find(refs.level, "RightAlign")
                if valid(spacer) then spacer:SetVisibility(1) end
                local label = find(refs.level, "LevelLabel")
                if nextToTitle and cfg.ShowLevelLabel ~= true and valid(label) then
                    label:GetParent():SetVisibility(1)
                end
            end

            local holder = valid(source) and source:GetParent() or nil
            if statLines and valid(source) then
                edit(source, "Opacity", 0)
                if inspecting then
                    local hidden = ui:native(owner, "SizeBox")
                    hidden:SetHeightOverride(0)
                    hidden:SetClipping(1)
                    scope:keep(assert(ui:wrap(source, hidden)))
                    edit(find(owner, "ItemInspect_StatsSpacer"), "Visibility", 1)
                else
                    dimension(holder, "Height", 0)
                    edit(holder, "Clipping", 1)
                    edit(holder.Slot, "Padding", margin(0,0,0,0))
                end
            elseif valid(source) and not inspecting then
                local scaled = ui:build(owner, scaleNode(nil, factor))
                scope:keep(assert(ui:wrap(source, scaled, {layout={hAlign=0,vAlign=0}})))
            end
            local nativeLevelRow = nextToTitle and not statLines and valid(level)
                and find(level, "HorizontalBox_57") or nil
            local nativeLevelVisibility = valid(nativeLevelRow) and nativeLevelRow:GetVisibility() or 0
            if inspecting then
                edit(nativeTitle, "Visibility", 1)
                edit(find(owner, "TitleSpacer"), "Visibility", 1)
            end

            local last = {}
            local function show(widget, visible)
                if not valid(widget) then return end
                local value = visible and 3 or 1
                if widget:GetVisibility() ~= value then widget:SetVisibility(value) end
            end
            local function set(id, value)
                if last[id] ~= value then
                    refs[id]:SetText(FText(value))
                    last[id] = value
                end
                show(refs[id], value ~= "")
            end
            local body = find(desc, "MainTextBlock")
            local shade = refs.title.ColorAndOpacity
            local rgb = shade.SpecifiedColor
            local titleColor = {ColorUseRule=shade.ColorUseRule,SpecifiedColor={R=rgb.R,G=rgb.G,B=rgb.B,A=rgb.A}}
            local function update(name,marked)
                if not valid(owner) or not valid(desc) then return end
                local hasTitle = name ~= "" and (inspecting or text(body) ~= "")
                set("title", name)
                if not ctx.favorites.external then
                    local opts = ctx.favorites.options
                    local want = (marked==true and opts.ApplyColor)
                        and {SpecifiedColor=opts.FavColor,ColorUseRule=0} or titleColor
                    local cur, w = refs.title.ColorAndOpacity, want.SpecifiedColor
                    local cc = cur.SpecifiedColor
                    local function near(a, b) return math.abs((a or 0) - (b or 0)) <= 0.001 end
                    if cur.ColorUseRule ~= want.ColorUseRule or not (near(cc.R,w.R) and near(cc.G,w.G)
                            and near(cc.B,w.B) and near(cc.A,w.A or 1)) then
                        refs.title:SetColorAndOpacity(want)
                    end
                end
                show(refs.heading, hasTitle)
                local hasStats = hasTitle and valid(source) and shown(source)
                if refs.statScale then
                    show(refs.statScale, hasStats)
                    if hasStats then
                        local bonusText = shown(stats.LevelPower) and text(stats.LevelPower) or ""
                        local real, base = power(text(stats.Power), bonusText)
                        set("real", real)
                        set("base", base)
                        set("damage", text(stats.DamageType))
                        refs.base.Slot:SetPadding(margin(real ~= "" and 5 or 0,0,0,0))
                        local main, extra = "", ""
                        for _, row in ipairs(stats.rows) do
                            if shown(row.row) and text(row.value) ~= "" then
                                local label = text(row.label)
                                main = (label ~= "" and (label .. " ") or "") .. text(row.value)
                                extra = shown(row.bonus) and text(row.bonus) or ""
                                break
                            end
                        end
                        set("secondary", main)
                        set("bonus", extra)
                        show(refs.secondaryRow, main ~= "")
                    end
                elseif not inspecting and valid(holder) then
                    dimension(holder, "Height", hasStats and (nextToTitle and 68 or 102) * factor or 0)
                end
                if refs.levelScale then
                    local hasLevel = hasStats and shown(level)
                    show(refs.levelScale, hasLevel)
                    edit(nativeLevelRow, "Visibility", hasLevel and 1 or nativeLevelVisibility)
                    if hasLevel then
                        for name, pair in pairs(levelRefs) do
                            if name == "WidgetSwitcher_1" then
                                pair.to:SetActiveWidgetIndex(pair.from:GetActiveWidgetIndex())
                            elseif name == "Fill" or name == "FillBorder" or name == "ShadowBorder" then
                                ui:style(pair.to, pair.from)
                                pair.to:SetRenderTransform(pair.from.RenderTransform)
                                pair.to:SetVisibility(pair.from:GetVisibility())
                            else
                                pair.to:SetText(pair.from:GetText())
                            end
                        end
                    end
                end
            end
            return {update=update, desc=desc, title=nativeTitle}
        end

        dimension(find(menu, "SizeBox_6"), "Height", 263.192 * (cfg.DescriptionPanelHeight or 1.25))
        if cfg.ShowTitle ~= false then panels.main = makePanel(menu, false) end

        local function update()
            if panels.main then
                local item = menu.SelectedItem
                if not valid(item) then
                    local index = menu.LastSelectedInventoryIndex + 1
                    local row = index > 0 and index <= #menu.InventoryEntries and menu.InventoryEntries[index] or nil
                    item = valid(row) and row.Item or nil
                end
                local name = valid(item) and item.Name:ToString() or ""
                local fav = ctx.favorites
                local marked = not fav.external and valid(item) and fav.ids[item:GetFName():ToString()]
                if marked and fav.options.ApplyPrefix then name=fav.options.FavoritePrefix.." "..name end
                panels.main.update(name,marked)
            end
            if valid(inspect) and shown(inspect) and cfg.ShowTitle ~= false then
                panels.inspect = panels.inspect or makePanel(inspect, true)
                if panels.inspect then panels.inspect.update(text(panels.inspect.title)) end
            end
        end

        local detailRefs
        local function details()
            if not valid(inspect) then return end
            if cfg.ItemPopup ~= false then
                if not detailRefs then
                    detailRefs = {}
                    for _, name in ipairs({"DescriptionWindow", "VerticalBox_3", "SizeBox_2", "FS_3DWidget", "OptionsWindow", "SizeBox_1", "CancelButton", "ItemTypeSwitcher"}) do
                        detailRefs[name] = find(inspect, name)
                    end
                end
                local r = detailRefs
                if valid(r.DescriptionWindow) and valid(r.VerticalBox_3) and valid(r.SizeBox_2)
                    and valid(r.FS_3DWidget) and valid(r.OptionsWindow) and valid(r.SizeBox_1) then
                    local d = r.DescriptionWindow.Slot:GetOffsets()
                    local height = 1080 - d.Top - d.Bottom
                    local width = r.SizeBox_2.WidthOverride
                    if width <= 0 then width = 560 end
                    local viewHeight = height - 70
                    edit(r.VerticalBox_3.Slot, "Anchors", {Minimum={X=.5,Y=0},Maximum={X=.5,Y=1}})
                    edit(r.VerticalBox_3.Slot, "Alignment", {X=0,Y=0})
                    edit(r.VerticalBox_3.Slot, "Offsets", margin(96,d.Top,560,d.Bottom))
                    dimension(r.SizeBox_1, "Width", width)
                    dimension(r.SizeBox_1, "Height", 50)
                    dimension(r.SizeBox_2, "Height", viewHeight)
                    edit(r.SizeBox_2.Slot, "Padding", margin(0,0,0,0))
                    edit(r.OptionsWindow.Slot, "Padding", margin(0,20,0,0))
                    local side = math.min(width, viewHeight)
                    local px, py = (width-side)/2, (viewHeight-side)/2
                    edit(r.FS_3DWidget.Slot, "Padding", margin(px,py,px,py))
                    edit(r.ItemTypeSwitcher, "Visibility", 1)
                    if valid(r.CancelButton) then edit(r.CancelButton.Slot, "VerticalAlignment", 0) end
                end
                -- The native default button sits in the hidden switcher; keep gamepad focus in this window.
                if valid(r.CancelButton) then r.CancelButton:SetKeyboardFocus() end
            end
            update()
        end
        return {update=update, details=details}
    end
end
