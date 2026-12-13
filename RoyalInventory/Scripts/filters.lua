-- Use the game's category entries for their icon material, hover, click and selected state.
-- SelectedCategory is the inventory enum, not the tab index.
local sections = {[1]={"heal","cure","buff","other"}, [3]={"slash","blunt","pierce","magic","energy"}}
sections[4] = sections[3]
local order = {"all","heal","cure","buff","other","slash","blunt","pierce","magic","energy"}
return function(c, menu, scope, inventory, classify, texture)
    local ui = c.ui
    local categories = c.find(menu,"CategoryList")
    local tabs = c.find(categories,"CategoriesList")
    local sample = tabs:GetChildAt(0)
    local panel, refs = ui:build(menu,{class="HorizontalBox",children={
        -- Use the stone panel's existing left gutter. Padding participates in
        -- layout, so the item area gains width and the mouse target follows the icon.
        {id="rail",class="ScaleBox",slot={vAlign=1,padding={Left=-40.5,Top=56,Right=0,Bottom=0}},setup=function(w)
            w:SetStretch(7)
            w:SetUserSpecifiedScale(c.cfg.CategoryIconScale or .7)
        end,children={{id="buttons",class="VerticalBox"}}},
    }})
    -- The native stone surface sits outside UIArea. Keep the category material
    -- on that surface and let the inset item grid and description share a left edge.
    local itemArea = c.find(categories:GetParent(),"UIArea")
    scope:keep(assert(ui:wrap(itemArea,panel,{layout={fill=1}})))

    local controls, byAddress, cache = {}, {}, {}
    local active, lastCategory = "all", nil
    local function types(item)
        local key = item:GetAddress()
        if not cache[key] then cache[key] = classify(item) end
        return cache[key]
    end
    local function matches(item) return types(item)[active] end
    local function project(moveFocus)
        inventory.filter(active ~= "all" and matches or nil, moveFocus)
    end
    local function select(id)
        controls[active]:SetState(false)
        active = id
        controls[active]:SetState(true)
        project(true)
    end
    local function activate(id) select(active == id and "all" or id) end
    -- LT / RT step through the filters shown on this tab, wrapping around.
    local function cycle(step)
        if refs.rail:GetVisibility() ~= 4 then return end
        local list, at = {}, 1
        for _, id in ipairs(order) do
            if controls[id]:GetVisibility() == 4 then
                list[#list+1] = id
                if id == active then at = #list end
            end
        end
        if #list > 1 then select(list[(at - 1 + step) % #list + 1]) end
    end
    local device = StaticFindObject("/Script/FB_Utils.Default__FB_InputSubsystem")
    local triggers = {{key={KeyName=FName("Gamepad_LeftTrigger")}, step=-1},
        {key={KeyName=FName("Gamepad_RightTrigger")}, step=1}}
    local modals = {"FS_InspectItem","EquipModal","ItemActionModal","FS_Modal"}
    local function usable()
        if menu.Closed or not menu:IsInViewport() or not c.shown(inventory.grid) then return false end
        for _, name in ipairs(modals) do
            if c.shown(c.find(menu,name)) then return false end
        end
        return true
    end
    if c.valid(device) then
        for _, t in ipairs(triggers) do t.held = device:IsKeyDown(menu,t.key) end
        scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick",function(ref)
            if not c.same(ref:get(),menu) then return end
            for _, t in ipairs(triggers) do
                local down = device:IsKeyDown(menu,t.key)
                if down and not t.held and usable() then cycle(t.step) end
                t.held = down
            end
        end,true))
    end
    for index, id in ipairs(order) do
        local entry = ui:widget(menu,sample:GetClass())
        entry.Image = id == "all" and sample.Image or texture(menu,id)
        entry.Journal = sample.Journal
        entry.Index = index - 1
        -- The gamepad switches filters with LT / RT, so the stick never leaves the grid.
        -- The mouse commits on press, before the game moves its virtual cursor.
        entry.FS_Button:SetIsFocusable(false)
        entry.FS_Button:SetClickMethod(1)
        refs.buttons:AddChildToVerticalBox(entry)
        entry:RefreshVisualState()
        controls[id], byAddress[entry:GetAddress()] = entry, id
    end
    -- Observe the very same CommonUI click delegate used by the main tabs.
    local event = "/Game/UI/Menus/StatusMenu/CategoryEntry.CategoryEntry_C:" ..
        "BndEvt__CategoryEntry_FS_Button_K2Node_ComponentBoundEvent_1_CommonButtonBaseClicked__DelegateSignature"
    scope:keep(ui:watch(event,function(ref)
        local id = byAddress[ref:get():GetAddress()]
        if id then activate(id) end
    end,true))
    return function()
        local category = menu.SelectedCategory
        if category ~= lastCategory then active, lastCategory = "all", category end
        local wanted = sections[category]
        local show = {all=true}
        local any = false
        if wanted then
            local missing = #wanted
            for i = 0, inventory.grid:GetChildrenCount()-1 do
                local item = inventory.grid:GetChildAt(i).Item
                if c.valid(item) then
                    for id, yes in pairs(types(item)) do
                        if yes and not show[id] then
                            show[id], any = true, true
                            missing = missing-1
                        end
                    end
                end
                if missing == 0 then break end
            end
        end
        if not show[active] then active = "all" end
        -- Hidden retains the width of the All button on tabs with no filters.
        refs.rail:SetVisibility(any and 4 or 2)
        for id, entry in pairs(controls) do
            entry:SetVisibility(show[id] and 4 or 1)
            entry:SetState(id == active)
        end
        project(false)
    end
end
