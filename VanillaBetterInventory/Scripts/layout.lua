-- Where a widget of the menu is drawn, in viewport Slate units (the space of GetMousePositionOnViewport).
-- FGeometry has no reflected fields, so UE4SS cannot read GetCachedGeometry; this repeats the UMG
-- layout top-down from cached desired sizes and slot rules.
return function(c)
    local layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local function kind(w) return w:GetClass():GetFName():ToString() end
    -- Slot types without a property answer with a placeholder object instead of nil.
    local function num(v) return type(v) == "number" and v or nil end
    local function pad(slot)
        local ok, p = pcall(function() local v = slot.Padding; return {v.Left, v.Top, v.Right, v.Bottom} end)
        if ok and num(p[1]) and num(p[2]) and num(p[3]) and num(p[4]) then return p end
        return {0, 0, 0, 0}
    end
    -- Place a desired size inside an area by a slot alignment (0 fill, 1 start, 2 center, 3 end).
    local function align(start, room, desired, mode)
        if mode == 0 or mode == nil then return start, room end
        local size = math.min(desired, room)
        if mode == 2 then return start + (room - size) / 2, size end
        if mode == 3 then return start + room - size, size end
        return start, size
    end
    local rect, menu
    local function inside(parent, area, child)
        local slot, name = child.Slot, kind(parent)
        local desired = child:GetDesiredSize()
        local s = area.s
        if name == "CanvasPanel" then
            local a, o, al = slot:GetAnchors(), slot:GetOffsets(), slot:GetAlignment()
            local function axis(min, max, low, high, room, alignment, want)
                if min == max then
                    local size = slot:GetAutoSize() and want or high
                    return min * room + low - alignment * size, size
                end
                return min * room + low, (max - min) * room - low - high
            end
            local x, w = axis(a.Minimum.X, a.Maximum.X, o.Left, o.Right, area.w, al.X, desired.X)
            local y, h = axis(a.Minimum.Y, a.Maximum.Y, o.Top, o.Bottom, area.h, al.Y, desired.Y)
            return {x = area.x + x * s, y = area.y + y * s, w = w, h = h, s = s}
        end
        if name == "HorizontalBox" or name == "VerticalBox" then
            local horizontal = name == "HorizontalBox"
            local main, fill, rows = 0, 0, {}
            for i = 0, parent:GetChildrenCount() - 1 do
                local item = parent:GetChildAt(i)
                if item:GetVisibility() ~= 1 then
                    local p, size, want = pad(item.Slot), item.Slot.Size, item:GetDesiredSize()
                    local edge = horizontal and p[1] + p[3] or p[2] + p[4]
                    local row = {item = item, p = p, rule = size.SizeRule, value = size.Value,
                        want = horizontal and want.X or want.Y}
                    main = main + edge + (row.rule == 0 and row.want or 0)
                    if row.rule == 1 then fill = fill + row.value end
                    rows[#rows + 1] = row
                end
            end
            local room = horizontal and area.w or area.h
            local left, at = math.max(0, room - main), 0
            for _, row in ipairs(rows) do
                local size = row.rule == 0 and row.want or (fill > 0 and left * row.value / fill or 0)
                local p = row.p
                at = at + (horizontal and p[1] or p[2])
                if c.same(row.item, child) then
                    local cross = horizontal and area.h - p[2] - p[4] or area.w - p[1] - p[3]
                    local mode = num(horizontal and slot.VerticalAlignment or slot.HorizontalAlignment)
                    local start, extent = align(horizontal and p[2] or p[1], cross, horizontal and desired.Y or desired.X, mode)
                    if horizontal then
                        return {x = area.x + at * s, y = area.y + start * s, w = size, h = extent, s = s}
                    end
                    return {x = area.x + start * s, y = area.y + at * s, w = extent, h = size, s = s}
                end
                at = at + size + (horizontal and p[3] or p[4])
            end
            return nil
        end
        if name == "UniformGridPanel" then
            local columns, lines = 1, 1
            for i = 0, parent:GetChildrenCount() - 1 do
                local item = parent:GetChildAt(i)
                if item:GetVisibility() ~= 1 then
                    columns = math.max(columns, item.Slot.Column + 1)
                    lines = math.max(lines, item.Slot.Row + 1)
                end
            end
            local p = parent.SlotPadding
            local cw, ch = area.w / columns, area.h / lines
            return {x = area.x + (slot.Column * cw + p.Left) * s, y = area.y + (slot.Row * ch + p.Top) * s,
                w = cw - p.Left - p.Right, h = ch - p.Top - p.Bottom, s = s}
        end
        -- Single-child panels: Border, SizeBox, ScaleBox, ScrollBox, Overlay, InvalidationBox, NamedSlot.
        local p = pad(slot)
        local x, w = align(p[1], area.w - p[1] - p[3], desired.X, num(slot.HorizontalAlignment))
        local y, h = align(p[2], area.h - p[2] - p[4], desired.Y, num(slot.VerticalAlignment))
        if name == "ScrollBox" then
            -- Scrollbar width is what the box desires beyond its content.
            local bar = math.max(0, parent:GetDesiredSize().X - desired.X - p[1] - p[3])
            if parent.Orientation == 0 then
                return {x = area.x + (x - parent:GetScrollOffset()) * s, y = area.y + y * s, w = desired.X, h = area.h - bar, s = s}
            end
            return {x = area.x + x * s, y = area.y + (p[2] - parent:GetScrollOffset()) * s, w = area.w - p[1] - p[3] - bar, h = desired.Y, s = s}
        end
        if name == "ScaleBox" then
            local room, want = {w = area.w - p[1] - p[3], h = area.h - p[2] - p[4]}, desired
            local stretch, scale = parent.Stretch, 1
            if stretch == 2 then scale = math.min(room.w / want.X, room.h / want.Y)
            elseif stretch == 3 then scale = room.w / want.X
            elseif stretch == 4 then scale = room.h / want.Y
            elseif stretch == 5 then scale = math.max(room.w / want.X, room.h / want.Y)
            elseif stretch == 7 then scale = parent.UserSpecifiedScale end
            local sx = align(p[1], room.w, want.X * scale, num(slot.HorizontalAlignment))
            local sy = align(p[2], room.h, want.Y * scale, num(slot.VerticalAlignment))
            return {x = area.x + sx * s, y = area.y + sy * s, w = want.X, h = want.Y, s = s * scale}
        end
        return {x = area.x + x * s, y = area.y + y * s, w = w, h = h, s = s}
    end
    function rect(w)
        local parent = w:GetParent()
        if not c.valid(parent) then
            local tree = w:GetOuter()
            local owner = c.valid(tree) and tree:IsA(StaticFindObject("/Script/UMG.WidgetTree")) and tree:GetOuter()
            if owner and c.valid(owner) and not c.same(owner, w) then
                if c.same(owner, menu) then
                    local v, dpi = layout:GetViewportSize(menu), layout:GetViewportScale(menu)
                    return {x = 0, y = 0, w = v.X / dpi, h = v.Y / dpi, s = 1}
                end
                return rect(owner)
            end
            return nil
        end
        local area = rect(parent)
        return area and inside(parent, area, w)
    end
    return function(owner, w)
        menu = owner
        local r = rect(w)
        return r and {Left = r.x, Top = r.y, Right = r.x + r.w * r.s, Bottom = r.y + r.h * r.s}
    end
end
