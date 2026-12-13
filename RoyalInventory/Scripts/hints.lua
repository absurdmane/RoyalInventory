-- Hints in the native header: shorter Russian captions for the tab keys, and the Favorite key
-- hint left of the game's hints.
return function(c,menu,scope)
    local ui = c.ui
    local bar = menu.MenuButtonHintsWidget
    local panel = bar.HintContainer
    local key = c.favorites.hintKey
    local hint, host
    if key then
        hint = ui:inputHint(menu)
        local row = panel:GetParent()
        local p = panel.Slot.Padding
        local layout = {padding={Left=p.Left,Top=p.Top,Right=p.Right,Bottom=p.Bottom},vAlign=panel.Slot.VerticalAlignment}
        host = ui:native(menu,"SizeBox")
        host:SetContent(hint.widget)
        host:SetVisibility(1)
        c.mount(scope,row,"favorite-hint",host,layout)
        panel:RemoveFromParent()
        ui:layout(row:AddChildToHorizontalBox(panel),layout)
    end
    -- The game builds its hint list again on every SetHints, so the captions are set there.
    local short = {PrevTab="Пред. вкладка",NextTab="След. вкладка"}
    local labels
    local function rebuild()
        if labels then labels:remove() end
        labels = ui:scope()
        if c.say{ru=true} then
            for i=0,panel:GetChildrenCount()-1 do
                local entry=panel:GetChildAt(i)
                local binding=entry.InputViewIcon.Binding
                local caption=c.valid(binding) and short[binding:GetFName():ToString()]
                if caption then c.edit(labels,entry.Hinttext,"Text",caption) end
            end
        end
        if hint then hint:set(key,c.say{en="Favorite",ru="Избранное",zh="收藏"}) end
    end
    scope:defer(function() labels:remove() end)
    scope:keep(ui:watch("/Game/UI/Input/MenuButtonHintsWidget.MenuButtonHintsWidget_C:SetHints",function(ref)
        if c.same(ref:get(),bar) then rebuild() end
    end,true))
    rebuild()
    if not host then return end
    -- The Favorite hint shows for keyboard and mouse, with an item selected and no dialog open.
    local device = FindFirstOf("CommonInputSubsystem")
    local elapsed=1
    scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick",function(ref,_,delta)
        if not c.same(ref:get(),menu) then return end
        elapsed=elapsed+delta:get()
        if elapsed<.12 then return end
        elapsed=0
        local available=c.valid(menu.SelectedItem) and menu.SelectedItem:GetFName():ToString()~="NullItem"
            and (not c.valid(device) or device:GetCurrentInputType()==0) and not c.modalOpen(menu)
        local visibility=available and 3 or 1
        if host:GetVisibility()~=visibility then host:SetVisibility(visibility) end
    end,true))
end
