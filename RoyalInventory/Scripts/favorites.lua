-- One input owner per inventory. Import the standalone mod's list on first use.
return function(c, scripts)
    local external = scripts .. "../../MarkFavoriteItems/"
    local function exists(path)
        local f = io.open(path, "r")
        if f then f:close(); return true end
        return false
    end
    local function externalEnabled()
        if not exists(external .. "Scripts/main.lua") then return false end
        if exists(external .. "enabled.txt") then return true end
        local f = io.open(scripts .. "../../mods.txt","r")
        if not f then return false end
        local enabled = false
        for line in f:lines() do
            local setting = line:lower():match("^%s*markfavoriteitems%s*:%s*([01])")
            if setting then enabled = setting == "1" end
        end
        f:close()
        return enabled
    end
    local fav = {external=externalEnabled(), ids={}}
    if fav.external then
        local ok, config = pcall(dofile, external.."Scripts/config.lua")
        if ok and type(config)=="table" then fav.hintKey=config.FavoriteKey end
        return fav
    end
    -- favorites.txt in this folder is Royal Inventory 1.1's list ("<save slot> <item>" per line).
    -- Its own list is kept apart, so the older file is only read, never written.
    local path = scripts .. "../favorites_vul.txt"
    local file = io.open(path, "r")
    if not file and os.rename(path..".bak",path) then file=io.open(path,"r") end
    if file then
        for line in file:lines() do
            local id = line:match("^%s*(.-)%s*$")
            if id ~= "" and id:sub(1,1) ~= "#" then fav.ids[id]=true end
        end
        file:close()
    else
        -- First run: the favorites of every save slot of 1.1, else Mark Favorite Items' list.
        file = io.open(scripts .. "../favorites.txt", "r")
        if file then
            for line in file:lines() do
                local id = line:match("^%s*%-?%d+%s+(%S+)%s*$")
                if id then fav.ids[id]=true end
            end
            file:close()
        end
        file = not next(fav.ids) and io.open(external.."favorites.txt","r")
        if file then
            for line in file:lines() do
                local id = line:match("^%s*(.-)%s*$")
                if id ~= "" and id:sub(1,1) ~= "#" then fav.ids[id]=true end
            end
            file:close()
        end
    end
    -- Settings live in config.lua (Vanilla Mod Menu edits one file); missing keys keep the old defaults.
    local defaults = {FavoriteKey = Key.F, GamepadFavoriteKey = "Gamepad_RightThumbstick",
        SortFavoritesToTop = true, ApplyPrefix = true, FavoritePrefix = "★", ApplyColor = true,
        FavColor = {R = 0.85, G = 0.69, B = 0.25, A = 1}, PlaySound = true}
    local options = {}
    for key, value in pairs(defaults) do
        if c.cfg[key] ~= nil then value = c.cfg[key] end
        options[key] = value
    end
    -- FavoriteKey: Key.F, a UE key name as in Royal Inventory 1.1 ("MiddleMouseButton", "F",
    -- "PageUp", ...) or a UE4SS one ("XBUTTON_ONE"); "" = only the popup button.
    local aliases = {
        ThumbMouseButton = "XBUTTON_ONE", ThumbMouseButton2 = "XBUTTON_TWO",
        Enter = "RETURN", SpaceBar = "SPACE", Escape = "ESCAPE", BackSpace = "BACKSPACE",
        CapsLock = "CAPS_LOCK", Delete = "DEL", Insert = "INS",
        Left = "LEFT_ARROW", Right = "RIGHT_ARROW", Up = "UP_ARROW", Down = "DOWN_ARROW",
        ["0"] = "ZERO", ["1"] = "ONE", ["2"] = "TWO", ["3"] = "THREE", ["4"] = "FOUR",
        ["5"] = "FIVE", ["6"] = "SIX", ["7"] = "SEVEN", ["8"] = "EIGHT", ["9"] = "NINE",
    }
    if type(options.FavoriteKey) == "string" then
        local name = options.FavoriteKey
        local snake = name:gsub("(%l)(%u)", "%1_%2"):upper()
        local key
        for _, try in ipairs({name, aliases[name] or name, name:upper(), snake, (snake:gsub("^NUM_PAD_", "NUM_"))}) do
            key = key or Key[try]
        end
        if not key and name ~= "" then print("[RoyalInventory] Unknown key name in FavoriteKey: " .. name .. "\n") end
        options.FavoriteKey = key
    end
    -- Mouse buttons act on the tile under the mouse and get no keyboard hint.
    local mouse = {}
    for _, name in ipairs({"LEFT_MOUSE_BUTTON", "RIGHT_MOUSE_BUTTON", "MIDDLE_MOUSE_BUTTON", "XBUTTON_ONE", "XBUTTON_TWO"}) do
        if Key[name] then mouse[Key[name]] = true end
    end
    fav.mouse = options.FavoriteKey ~= nil and mouse[options.FavoriteKey] or false
    -- Vanilla Mod Menu edits: refresh everything except the key bound once at startup.
    function fav.reload(cfg)
        for key, value in pairs(defaults) do
            if key ~= "FavoriteKey" then
                if cfg[key] ~= nil then value = cfg[key] end
                options[key] = value
            end
        end
    end
    fav.options = options
    fav.hintKey = not fav.mouse and options.FavoriteKey or nil
    function fav.toggle(menu,item)
        if not c.valid(item) then return end
        local id = item:GetFName():ToString()
        if id == "NullItem" or id == "None" then return true end
        local keys = {}
        for key in pairs(fav.ids) do if key ~= id then keys[#keys+1]=key end end
        if not fav.ids[id] then keys[#keys+1]=id end
        table.sort(keys)
        local tmp, backup = path..".tmp", path..".bak"
        local out, err = io.open(tmp,"w")
        if not out then return nil,err end
        local written, why = out:write(table.concat(keys,"\n"),"\n")
        local closed, closeErr = out:close()
        if not written or not closed then return nil,why or closeErr end
        local previous = exists(path)
        if previous then
            os.remove(backup)
            local moved, msg = os.rename(path,backup)
            if not moved then return nil,msg end
        end
        local ok, msg = os.rename(tmp,path)
        if not ok then
            if previous then os.rename(backup,path) end
            return nil,msg
        end
        if previous then os.remove(backup) end
        fav.ids[id] = not fav.ids[id] or nil
        if options.PlaySound then
            local sound=LoadAsset("/Game/Audio/AudioSource/MenuClick.MenuClick")
            if c.valid(sound) then
                StaticFindObject("/Script/Engine.Default__GameplayStatics"):PlaySound2D(menu,sound,1,1,0,nil,nil,true)
            end
        end
        return true
    end
    if options.FavoriteKey then
        RegisterKeyBind(options.FavoriteKey,function()
            ExecuteInGameThread(function() if fav.onInput then fav.onInput(fav.mouse) end end)
        end)
    end
    return fav
end
