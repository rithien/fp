local Session = require 'lib.sessions'
local FancyTime = require 'lib.fancy_time'
local Server = require 'lib.server'
local Constants = require 'constants'
local Core = require 'lib.antigrief.core'
local AdminPresence = require 'lib.antigrief.admin_presence'
local AG =Constants.antigrief
local AUDIT = Constants.audit
local format = string.format
local floor = math.floor
local abs = math.abs
local Weapons = {}
local this
Core.register_binder(function(s) this = s end)
local do_action = Core.do_action
local damage_player = Core.damage_player
local action_warning = Core.action_warning
local is_logging_muted_for = Core.is_logging_muted_for
local get_entities = Core.get_entities
local bind_storage = Core.bind_storage
local ammo_names =
{
    ['artillery-targeting-remote'] = true,
    ['poison-capsule'] = true,
    ['cluster-grenade'] = true,
    ['atomic-bomb'] = true,
    ['cliff-explosives'] = true,
    ['rocket'] = true,
    ['explosive-rocket'] = true,
    ['flamethrower-ammo'] = true,
    ['cannon-shell'] = true,
    ['explosive-cannon-shell'] = true,
    ['uranium-cannon-shell'] = true,
    ['artillery-shell'] = true,
    ['railgun-ammo'] = true,
    ['tesla-ammo'] = true,
}
local function remove_weapon(holder, name)
    local removed = 0
    for quality in pairs(prototypes.quality) do
        removed = removed + holder.remove_item({ name = name, count = 1000, quality = quality })
    end
    return removed
end
local function on_player_ammo_inventory_changed(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    if Core.is_staff(player) then
        return
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return
    end
    if this.enable_capsule_cursor_warning then
        for ammo_name in pairs(ammo_names) do
            if prototypes.item[ammo_name] then
                local removed = remove_weapon(player, ammo_name)
                if removed > 0 then
                    if ammo_name == 'atomic-bomb' then
                        action_warning('[Nuke]', format(AUDIT.nuke_equip, player.name),
                            { 'fp-antigrief.nuke', player.name })
                    else
                        action_warning('[Capsule]', format(AUDIT.capsule_equip, player.name, ammo_name),
                            { 'fp-antigrief.capsule', player.name, ammo_name })
                    end
                    damage_player(player)
                end
            end
        end
    end
end
local function on_built_entity(event)
    bind_storage() 
    local created_entity = event.entity
    if created_entity.type == 'entity-ghost' then
        local player = game.get_player(event.player_index)
        if not player or not player.valid then
            return
        end
        if Core.is_staff(player) then
            return
        end
        if Session.get_trusted_player(player) or this.do_not_check_trusted then
            return
        end
        if AdminPresence.is_permissive() then
            return
        end
        created_entity.destroy()
        player.print({ 'fp-antigrief.no-blueprint' }, { color = { r = 0.22, g = 0.99, b = 0.99 } })
    end
end
local function log_capsule(player, msg, severity, position)
    if is_logging_muted_for(player) then return end 
    local formatted = FancyTime.short_fancy_time(abs(floor(game.tick / 60)))
    local str = '[' .. formatted .. '] ' .. msg .. ' at X:' .. floor(position.x) .. ' Y:' .. floor(position.y)
        .. ' ' .. Core.surface_label(player.surface)
    Server.log_antigrief_data('capsule', str, severity, player.name)
end
local function on_player_used_capsule(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then return end 
    local item = event.item
    if not item or not ammo_names[item.name] then return end
    local name = item.name
    local position = event.position
    if Core.is_staff(player) or Session.get_trusted_player(player) or this.do_not_check_trusted then
        log_capsule(player, player.name .. ' used ' .. name, 'info', position)
        return
    end
    local x, y = position.x, position.y
    local surface = player.surface
    local msg
    local severity = 'info'
    if this.enable_capsule_warning then
        if surface.count_entities_filtered({ force = 'enemy', area = { { x - 10, y - 10 }, { x + 10, y + 10 } }, limit = 1 }) > 0 then
            return
        end
        local count = 0
        local entities = player.surface.find_entities_filtered { force = player.force, area = { { x - 5, y - 5 }, { x + 5, y + 5 } } }
        for i = 1, #entities do
            local e = entities[i]
            local entity_name = e.name
            if entity_name ~= name and entity_name ~= 'entity-ghost' then
                count = count + 1
            end
        end
        if count <= this.capsule_bomb_threshold then
            return
        end
        local action_prefix = '[Capsule]'
        msg = format(AUDIT.capsule_damage, player.name, get_entities(name, entities), name)
        local ban_msg = format(AUDIT.capsule_ban, get_entities(name, entities), name)
        do_action(player, action_prefix, msg, ban_msg, true)
        severity = 'block'
    else
        msg = player.name .. ' used ' .. name
    end
    log_capsule(player, msg, severity, position)
end
local function on_player_cursor_stack_changed(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    if Core.is_staff(player) then
        return
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return
    end
    local item = player.cursor_stack
    if not item then
        return
    end
    if not item.valid_for_read then
        return
    end
    local name = item.name
    if this.enable_capsule_cursor_warning and ammo_names[name] then
        if remove_weapon(player, name) > 0 then
            action_warning('[Capsule]', format(AUDIT.capsule_equip, player.name, name),
                { 'fp-antigrief.capsule', player.name, name })
            damage_player(player)
        end
    end
end
local function on_player_driving_changed_state(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    if not player.driving then
        return 
    end
    if Core.is_staff(player) then
        return
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return
    end
    local vehicle = event.entity
    if not vehicle or not vehicle.valid then
        return
    end
    if not AG.blocked_vehicles or not AG.blocked_vehicles[vehicle.name] then
        return
    end
    player.driving = false
    action_warning('[Vehicle]', format(AUDIT.vehicle_blocked, player.name, vehicle.name),
        { 'fp-antigrief.vehicle-blocked', player.name, vehicle.name })
end
local function is_ammo_blocked_for(player, item_name)
    if not ammo_names[item_name] then
        return false
    end
    if Core.is_staff(player) then
        return false
    end
    if not this then
        bind_storage() 
    end
    if Session.get_trusted_player(player) or this.do_not_check_trusted then
        return false
    end
    return this.enable_capsule_cursor_warning and true or false
end
Weapons.is_ammo_blocked_for = is_ammo_blocked_for
Weapons.remove_weapon = remove_weapon
Weapons.on_player_ammo_inventory_changed = on_player_ammo_inventory_changed
Weapons.on_built_entity = on_built_entity
Weapons.on_player_used_capsule = on_player_used_capsule
Weapons.on_player_cursor_stack_changed = on_player_cursor_stack_changed
Weapons.on_player_driving_changed_state = on_player_driving_changed_state
return Weapons
