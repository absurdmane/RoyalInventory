return function(ui, cfg)
    local ctx = {ui = ui, cfg = cfg}
    local cache, states = {}, setmetatable({}, {__mode = "k"})
    function ctx.valid(widget) return widget ~= nil and widget:IsValid() end
    function ctx.same(a, b) return ctx.valid(a) and ctx.valid(b) and a:GetAddress() == b:GetAddress() end
    function ctx.text(widget) return ctx.valid(widget) and widget:GetText():ToString() or "" end
    function ctx.shown(widget)
        if not ctx.valid(widget) then return false end
        while ctx.valid(widget) do
            if widget:GetVisibility() == 1 or widget:GetVisibility() == 2 then return false end
            widget = widget:GetParent()
        end
        return true
    end
    function ctx.find(owner, name)
        if not ctx.valid(owner) then return nil end
        local id = owner:GetAddress()
        cache[id] = cache[id] or {}
        local widget = cache[id][name]
        if not ctx.valid(widget) then
            widget = ui:find(owner, name)
            cache[id][name] = widget
        end
        return widget
    end
    function ctx.reset() cache = {} end
    local function editsFor(scope)
        if not states[scope] then
            states[scope] = {}
            scope:defer(function() states[scope] = nil end)
        end
        return states[scope]
    end
    for _, field in ipairs({"Inventory", "HideItemname"}) do
        ui:property("VanillaBetterInventory." .. field, {
            read = function(w) return w[field] end,
            write = function(w, value) w[field] = value end,
            equal = field == "Inventory" and function(a, b) return a == b or ctx.same(a, b) end or nil,
        })
    end
    function ctx.edit(scope, widget, property, value)
        if not ctx.valid(widget) then return nil end
        local edits = editsFor(scope)
        local id = widget:GetAddress()
        edits[id] = edits[id] or {}
        local handle = edits[id][property]
        if handle and handle:update(value) then return handle end
        if handle then handle:remove() end
        local why
        handle, why = ui:patch(widget, property, value)
        edits[id][property] = handle
        if handle then scope:keep(handle) end
        return handle, why
    end
    function ctx.dimension(scope, widget, axis, value)
        return ctx.edit(scope, widget, axis .. "Override", value)
    end
    function ctx.mount(scope, parent, id, tree, layout)
        return scope:keep(ui:mount(parent, id, function() return tree end,
            layout and function(slot) assert(ui:layout(slot, layout)) end))
    end
    return ctx
end
