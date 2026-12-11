-- The HUD damage tags can overlap. The display enum also covers attacks
-- whose item has no explicit tag (for example Wind Cutter).
local tags = {Slashing="slash", Blunt="blunt", Pierce="pierce"}
local display = {[0]="slash", [1]="pierce", [2]="blunt"}
local buffs = {
    item_iron_fruit=true, item_iron_potion=true, item_berserk_fruit=true, item_berserk_potion=true,
    item_resist_mp_potion=true, item_glowfruit=true, item_b33punch=true,
}
local spells = {trw_wind=true, trw_fireball=true, trw_magicfire_dagger=true}
return function(item)
    local id = item.DataImportKey:ToString():lower()
    local match = {}
    if item.Category == 1 then
        if id:match("^item_heal_") then match.heal = true
        elseif id:match("^item_cure_") then match.cure = true
        elseif buffs[id] then match.buff = true
        else match.other = true end
    elseif item.Category == 3 or item.Category == 4 then
        local stats = item.StatData
        if stats and stats:IsValid() then
            stats.DamageTypes.GameplayTags:ForEach(function(_, ref)
                local kind = tags[ref:get().TagName:ToString():match("([^.]+)$")]
                if kind then match[kind] = true end
            end)
            local kind = display[stats.DamageTypeDisplay]
            if kind then match[kind] = true end
            if stats:IsA("/Script/QueensDomain.FS_WeaponStats") then
                match.magic = stats.ChargeOverTime and stats.MaxCharges > 0
                match.energy = stats.PrimaryEnergyConsumption > 0 or stats.SecondaryEnergyConsumption > 0
            else
                match.magic = spells[id] and stats.CooldownTime > 0
            end
        end
        match.energy = match.energy or item["Consumes Battery"]
    end
    return match
end
