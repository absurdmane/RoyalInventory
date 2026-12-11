return function(c)
    local ui, cfg = c.ui, c.cfg
    local find, text = c.find, c.text
    local resistance = {
        PoisonResistanceLabel = "status_poison", HeavyResistanceLabel = "status_heavy",
        WeakenResistanceLabel = "status_weak", DiseaseResistanceLabel = "status_diseased",
        StickyResistanceLabel = "status_sticky", BindingResistanceLabel = "status_bound",
        MagicPoisonResistanceLabel = "status_magicpoison",
    }
    return function(menu, scope)
        local scale = cfg.CategoryIconScale or .7
        local categories = find(menu, "CategoryList")
        if scale ~= 1 and c.valid(categories) then
            c.dimension(scope, categories.WidgetTree.RootWidget, "Height", 81.5 * scale)
            local row = find(categories, "CategoriesList")
            for i = 0, row:GetChildrenCount() - 1 do
                local entry = row:GetChildAt(i)
                local t = entry.RenderTransform
                c.edit(scope, entry, "Pivot", {X = .5, Y = .5})
                c.edit(scope, entry, "Transform", {Translation = {X = t.Translation.X, Y = t.Translation.Y},
                    Scale = {X = scale, Y = scale}, Shear = {X = t.Shear.X, Y = t.Shear.Y}, Angle = t.Angle})
                local inset = 81.5 * (1 - scale) / 2
                c.edit(scope, entry.Slot, "Padding", {Left = -inset, Top = 0, Right = -inset, Bottom = 0})
            end
        end
        local compact = cfg.CompactStatus ~= false
        local extra = compact and (1080 - 40 - 979.3) or 0
        c.dimension(scope, find(menu, "SizeBox_5"), "Height", 460 + extra + 81.5 * (1 - scale))
        if not compact then return end
        local area, hints = find(menu, "InteractibleArea"), find(menu, "MenuButtonHintsWidget")
        local offsets = area.Slot:GetOffsets()
        c.edit(scope, area.Slot, "Anchors", {Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}})
        c.edit(scope, area.Slot, "Offsets", {Left = offsets.Left, Top = offsets.Top, Right = offsets.Right, Bottom = 40})
        c.edit(scope, hints.Slot, "Anchors", {Minimum = {X = 1, Y = 0}, Maximum = {X = 1, Y = 0}})
        c.edit(scope, hints.Slot, "Alignment", {X = 1, Y = .5})
        c.edit(scope, hints.Slot, "Offsets", {Left = -25, Top = 50, Right = 1672.6, Bottom = 50})
        for _, name in ipairs({"UIArea_2", "MoneyBox"}) do c.edit(scope, find(menu, name), "Visibility", 1) end
        local attrs, coin = find(menu, "PlayerAttributes"), find(menu, "CoinDisplay")
        local levelBox, xpRow = find(attrs, "LevelBox"), find(attrs, "XpToNextBox")
        local level, xp, total = find(attrs, "LevelNum"), find(attrs, "XPNum"), find(attrs, "TotalXP")
        local label, amount = find(attrs, "LevelLabel"), find(coin, "Count")
        local levelText = ui:label(menu, level, "")
        scope:keep(ui:mount(levelBox, "level-summary", function() return levelText end,
            function(slot) assert(ui:copyLayout(slot, level.Slot)) end))
        c.edit(scope, level, "Visibility", 1)
        c.edit(scope, xpRow, "Visibility", 4)
        for i = 0, xpRow:GetChildrenCount() - 1 do c.edit(scope, xpRow:GetChildAt(i), "Visibility", 1) end
        c.edit(scope, find(attrs, "TotalXPBox"), "Visibility", 1)
        local row, refs = ui:build(menu, {class = "HorizontalBox", children = {
            {create = function() return ui:label(menu, label, c.translate("coin_name", "Ancient Coin")) end,
                slot = {fill = 1, vAlign = 2}},
            {class = "SizeBox", setup = function(w) w:SetWidthOverride(32); w:SetHeightOverride(32) end,
                slot = {vAlign = 2, padding = {Left = 0, Top = 0, Right = 8, Bottom = 0}},
                children = {{class = "Image", style = find(coin, "Icon")}}},
            {id = "amount", create = function() return ui:label(menu, level, "") end, slot = {vAlign = 2}},
        }})
        c.mount(scope, xpRow, "coins", row, {fill = 1, vAlign = 2})
        for name, key in pairs(resistance) do c.edit(scope, find(attrs, name), "Text", c.translate(key, "")) end
        scope:keep(ui:observe(200, function()
            return text(level) .. " (" .. text(xp) .. "/" .. text(total) .. ")\n" .. text(amount)
        end, function(value)
            local caption, money = value:match("^(.-)\n(.*)$")
            levelText:SetText(FText(caption))
            refs.amount:SetText(FText(money))
        end))
    end
end
