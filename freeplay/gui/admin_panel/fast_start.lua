local AdminPanel = require 'gui.admin_panel'
local Config = require 'lib.config'
local Event = require 'lib.event'
local de = defines.events
local ARMOR_INVENTORY = defines.inventory.character_armor
local ROBOTS_NAME = 'construction-robot'
local function give_or_spill(player, name, count)
    local inserted = 0
    pcall(function() inserted = player.insert({ name = name, count = count }) or 0 end)
    local remainder = count - inserted
    if remainder > 0 then
        pcall(function()
            player.surface.spill_item_stack({
                position = player.position,
                stack = { name = name, count = remainder },
                enable_looted = true,
                force = player.force,
                allow_belts = false,
            })
        end)
        return false
    end
    return true
end
return function(def)
    local function armor_exists()
        return prototypes.item[def.armor] ~= nil
    end
    local function given()
        local flags = storage[def.given_key]
        if not flags then
            flags = {}
            storage[def.given_key] = flags
        end
        return flags
    end
    local function give_auto_equipped(player)
        local armor_inv = player.get_inventory(ARMOR_INVENTORY)
        local ok = pcall(function() armor_inv.insert({ name = def.armor, count = 1 }) end)
        if not ok then return false end
        local armor_stack = armor_inv[1]
        if not armor_stack or not armor_stack.valid_for_read then return false end
        local grid = armor_stack.grid
        if grid then
            for _, eq in ipairs(def.equipment) do
                for _ = 1, eq[2] do
                    pcall(function() grid.put({ name = eq[1] }) end)
                end
            end
        end
        give_or_spill(player, ROBOTS_NAME, def.robots)
        return true
    end
    local function give_loose(player)
        local all_fit = give_or_spill(player, def.armor, 1)
        for _, eq in ipairs(def.equipment) do
            if not give_or_spill(player, eq[1], eq[2]) then all_fit = false end
        end
        if not give_or_spill(player, ROBOTS_NAME, def.robots) then all_fit = false end
        if not all_fit then
            player.print(def.spill_message, { color = { r = 1, g = 0.7, b = 0 } })
        end
        return true
    end
    local function give_to_player(player)
        if not player or not player.valid then return false end
        if given()[player.name] then return false end
        if not armor_exists() then return false end
        local character = player.character
        if not character or not character.valid then return false end
        local armor_inv = player.get_inventory(ARMOR_INVENTORY)
        if not armor_inv or not armor_inv.valid then return false end
        local give = armor_inv.is_empty() and give_auto_equipped or give_loose
        if not give(player) then return false end
        given()[player.name] = true
        return true
    end
    local function give_to_all_online()
        local count = 0
        for _, player in pairs(game.connected_players) do
            if give_to_player(player) then
                count = count + 1
            end
        end
        return count
    end
    AdminPanel.register_toggle({
        id = def.id,
        caption = def.caption,
        tooltip = def.tooltip,
        get_state = function() return Config.is_enabled(def.id) end,
        apply = function(state)
            if not state then return end
            if not armor_exists() then
                Config.set(def.id, false)
                return
            end
            Config.set(def.other_id, false)
            give_to_all_online()
        end,
        on_change = function(new_state, player)
            if new_state and not armor_exists() then
                if player and player.valid then
                    player.print(def.no_armor_message, { color = { r = 1, g = 0.7, b = 0 } })
                    AdminPanel.refresh_open_panel(player) 
                else
                    rcon.print(def.no_armor_message)
                end
                return
            end
            Config.set(def.id, new_state)
            local distributed = 0
            if new_state then
                Config.set(def.other_id, false)
                AdminPanel.refresh_open_panel(player)
                distributed = give_to_all_online()
            end
            local state = { new_state and 'fp-admin.on' or 'fp-admin.off' }
            local msg
            if distributed > 0 then
                msg = { 'fp-admin.broadcast-toggle-count', def.caption, state, AdminPanel.actor_name(player), distributed }
            else
                msg = { 'fp-admin.broadcast-toggle', def.caption, state, AdminPanel.actor_name(player) }
            end
            AdminPanel.notify_actor(player, msg, { color = { r = 1, g = 1, b = 0 } })
        end,
    })
    Event.add(de.on_player_joined_game, function(event)
        if not Config.is_enabled(def.id) then return end
        give_to_player(game.get_player(event.player_index))
    end)
    local Public = { armor = def.armor, equipment = def.equipment }
    function Public.force_give_to_online_unarmored()
        local count = 0
        for _, player in pairs(game.connected_players) do
            if player.valid and player.character and player.character.valid then
                local armor_inv = player.get_inventory(ARMOR_INVENTORY)
                if armor_inv and armor_inv.valid and armor_inv.is_empty() then
                    given()[player.name] = nil
                    if give_to_player(player) then
                        count = count + 1
                    end
                end
            end
        end
        return count
    end
    return Public
end
