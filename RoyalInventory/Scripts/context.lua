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
    -- true while the inspect window, a popup or a confirmation is open over the inventory.
    function ctx.modalOpen(menu)
        for _, name in ipairs({"FS_InspectItem", "EquipModal", "ItemActionModal", "FS_Modal"}) do
            if ctx.shown(ctx.find(menu, name)) then return true end
        end
        return false
    end
    -- Runs action when the gamepad button goes down while this menu is open.
    function ctx.onGamepad(scope, menu, button, action)
        local input = StaticFindObject("/Script/FB_Utils.Default__FB_InputSubsystem")
        if not ctx.valid(input) then return end
        local key = {KeyName = FName(button)}
        local held = input:IsKeyDown(menu, key)
        scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick", function(ref)
            if not ctx.same(ref:get(), menu) then return end
            local down = input:IsKeyDown(menu, key)
            if down and not held then action() end
            held = down
        end, true))
    end
    local function editsFor(scope)
        if not states[scope] then
            states[scope] = {}
            scope:defer(function() states[scope] = nil end)
        end
        return states[scope]
    end
    ui:property("RoyalInventory.Inventory", {
        read = function(w) return w.Inventory end,
        write = function(w, value) w.Inventory = value end,
        equal = function(a, b) return a == b or ctx.same(a, b) end,
    })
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
