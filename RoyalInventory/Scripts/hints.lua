-- The Favorite key hint in the native header, left of the game's hints.
return function(c,menu,scope)
    local ui = c.ui
    local key = c.favorites.hintKey
    if not key then return end
    local bar = menu.MenuButtonHintsWidget
    local panel = bar.HintContainer
    local device = FindFirstOf("CommonInputSubsystem")
    local hint = ui:inputHint(menu)
    local row = panel:GetParent()
    local p = panel.Slot.Padding
    local layout = {padding={Left=p.Left,Top=p.Top,Right=p.Right,Bottom=p.Bottom},vAlign=panel.Slot.VerticalAlignment}
    local host = ui:native(menu,"SizeBox")
    host:SetContent(hint.widget)
    host:SetVisibility(1)
    c.mount(scope,row,"favorite-hint",host,layout)
    panel:RemoveFromParent()
    ui:layout(row:AddChildToHorizontalBox(panel),layout)
    local function caption() hint:set(key,c.say{en="Favorite",ru="Избранное",zh="收藏"}) end
    scope:keep(ui:watch("/Game/UI/Input/MenuButtonHintsWidget.MenuButtonHintsWidget_C:SetHints",function(ref)
        if c.same(ref:get(),bar) then caption() end
    end,true))
    caption()
    -- Shown for keyboard and mouse, with an item selected and no dialog open.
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
