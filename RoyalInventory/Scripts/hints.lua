-- Keep keyboard hints in the native header when the game's hint list is rebuilt.
return function(c,menu,scope)
    local ui = c.ui
    local bar = menu.MenuButtonHintsWidget
    local panel = bar.HintContainer
    local intl = StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary")
    local device = FindFirstOf("CommonInputSubsystem")
    local captions = {PrevTab="Пред. вкладка",NextTab="След. вкладка"}
    local key
    for name,code in pairs(Key) do
        if code==c.favorites.hintKey then key=name; break end
    end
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
    local labels = ui:scope()
    scope:defer(function() labels:remove() end)
    local language
    local function rebuild()
        labels:remove()
        labels=ui:scope()
        language=intl:GetCurrentLanguage():ToString():lower()
        local ru=language:match("^ru")
        if ru then
            for i=0,panel:GetChildrenCount()-1 do
                local entry=panel:GetChildAt(i)
                local binding=entry.InputViewIcon.Binding
                local short=c.valid(binding) and captions[binding:GetFName():ToString()]
                if short then c.edit(labels,entry.Hinttext,"Text",short) end
            end
        end
        if hint then hint:set(key,c.say{en="Favorite",ru="Избранное",zh="收藏"}) end
    end
    scope:keep(ui:watch("/Game/UI/Input/MenuButtonHintsWidget.MenuButtonHintsWidget_C:SetHints",function(ref)
        if c.same(ref:get(),bar) then rebuild() end
    end,true))
    rebuild()
    local elapsed=1
    local modals={menu.FS_InspectItem,menu.EquipModal,menu.ItemActionModal,c.find(menu,"FS_Modal")}
    scope:keep(ui:watch("/Game/UI/Menus/GameMenu.GameMenu_C:Tick",function(ref,_,delta)
        if not c.same(ref:get(),menu) then return end
        elapsed=elapsed+delta:get()
        if elapsed<.12 then return end
        elapsed=0
        if language~=intl:GetCurrentLanguage():ToString():lower() then rebuild() end
        if not host then return end
        local available=c.valid(menu.SelectedItem) and menu.SelectedItem:GetFName():ToString()~="NullItem"
            and (not c.valid(device) or device:GetCurrentInputType()==0)
        if available then
            for _,modal in pairs(modals) do
                if c.valid(modal) and modal:IsVisible() then available=false; break end
            end
        end
        local visibility=available and 3 or 1
        if host:GetVisibility()~=visibility then host:SetVisibility(visibility) end
    end,true))
end
