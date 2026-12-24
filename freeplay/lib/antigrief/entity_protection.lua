local Session = require 'lib.sessions'
local FancyTime = require 'lib.fancy_time'
local Task = require 'lib.task'
local Token = require 'lib.token'
local Server = require 'lib.server'
local Constants = require 'constants'
local Core = require 'lib.antigrief.core'
local AdminPresence = require 'lib.antigrief.admin_presence'
local ActionLog = require 'lib.antigrief.action_log'
local LeaveReport = require 'lib.leave_report'
local AG = Constants.antigrief
local AUDIT = Constants.audit
local format = string.format
local floor = math.floor
local abs = math.abs
local EntityProtection = {}
local this
Core.register_binder(function(s) this = s end)
local should_hard_block = Core.should_hard_block
local hard_block_action = Core.hard_block_action
local get_owner_name = Core.get_owner_name
local action_warning = Core.action_warning
local is_logging_muted_for = Core.is_logging_muted_for
local bind_storage = Core.bind_storage
local log_admin_override = Core.log_admin_override
local is_foreign_same_force = Core.is_foreign_same_force
local log_player_action = Core.log_player_action
local place_restore_ghost 
local create_ghost_token =
    Token.register_named('antigrief.create_ghost',
        function (event)
            local surface = event.surface_index and game.get_surface(event.surface_index) or nil
            if event.pending and surface and surface.valid then
                place_restore_ghost(surface, event.pending)
            end
        end
    )
local function on_marked_for_deconstruction(event)
    if not event.player_index then return end
    local player = game.get_player(event.player_index)
    if not player or not player.valid then return end
    local entity = event.entity
    if not entity or not entity.valid then return end
    if should_hard_block(player, entity) then
        if AdminPresence.is_permissive() then
            log_admin_override(player, format(AUDIT.override_decon, entity.name, get_owner_name(entity)))
            LeaveReport.note_removed(player, entity)
            return
        end
        entity.cancel_deconstruction(player.force.name, player.index)
        LeaveReport.note_blocked(player, entity.name, entity.position, entity.surface.index)
        hard_block_action(player, 'deconstruct',
            format(AUDIT.deconstruct_mark, entity.name, get_owner_name(entity)))
        return
    end
    if is_logging_muted_for(player) then return end
    if entity.force.name ~= player.force.name then return end
    LeaveReport.note_removed(player, entity)
    ActionLog.queue(player, 'decon', entity)
end
local function capture_ghost_state(ghost)
    local snapshot = {
        name = ghost.ghost_name,
        position = { x = ghost.position.x, y = ghost.position.y },
        direction = ghost.direction,
        force = ghost.force.name,
        last_user_name = ghost.last_user and ghost.last_user.valid and ghost.last_user.name or nil,
        quality = ghost.quality.name,
        mirror = ghost.mirroring,
        backer_name = ghost.backer_name,
    }
    local gtype = ghost.ghost_type
    if gtype == 'underground-belt' then
        pcall(function() snapshot.belt_side = ghost.belt_to_ground_type end)
    elseif gtype == 'loader' or gtype == 'loader-1x1' then
        pcall(function() snapshot.belt_side = ghost.loader_type end)
    end
    local ok, recipe, quality = pcall(function() return ghost.get_recipe() end)
    if ok and recipe then
        snapshot.recipe_name = recipe.name
        snapshot.recipe_quality = quality and quality.name or nil
    end
    pcall(function() snapshot.insert_plan = ghost.insert_plan end) 
    pcall(function() snapshot.tags = ghost.tags end)
    return snapshot
end
local function on_pre_ghost_deconstructed(event)
    bind_storage() 
    if not event.player_index then return end
    local player = game.get_player(event.player_index)
    if not player or not player.valid then return end
    local ghost = event.ghost
    if not ghost or not ghost.valid then return end
    if should_hard_block(player, ghost) then
        if AdminPresence.is_permissive() then
            log_admin_override(player, format(AUDIT.override_ghost, ghost.ghost_name or ghost.name, get_owner_name(ghost)))
            return
        end
        Task.set_timeout_in_ticks(AG.create_ghost_delay_ticks, create_ghost_token,
            { pending = capture_ghost_state(ghost), surface_index = ghost.surface.index })
        hard_block_action(player, 'deconstruct',
            format(AUDIT.deconstruct_ghost, ghost.ghost_name or ghost.name, get_owner_name(ghost)))
        return
    end
    if is_logging_muted_for(player) then return end
    if ghost.force.name ~= player.force.name then return end
    ActionLog.queue(player, 'ghost', ghost, ghost.ghost_name or ghost.name)
end
local main_inventory_indices = {
    defines.inventory.chest, defines.inventory.crafter_input, defines.inventory.crafter_output,
}
local function plain_id(v)
    if type(v) == 'table' then return v.name end
    return v
end
local function normalize_filter(f)
    if type(f) == 'string' then return f end
    if type(f) ~= 'table' then return nil end
    return { name = plain_id(f.name), quality = plain_id(f.quality), comparator = f.comparator }
end
local function capture_config_extras(entity, snapshot)
    for _, idx in ipairs(main_inventory_indices) do
        local iok, inv = pcall(function() return entity.get_inventory(idx) end)
        if iok and inv and inv.valid then
            if inv.supports_bar() then
                local bok, bar = pcall(function() return inv.get_bar() end)
                if bok and bar and bar >= 1 and bar <= #inv then
                    snapshot.bars = snapshot.bars or {}
                    snapshot.bars[idx] = bar
                end
            end
            if inv.supports_filters() and inv.is_filtered() then
                for i = 1, #inv do
                    local fok, f = pcall(function() return inv.get_filter(i) end)
                    local nf = fok and f and normalize_filter(f) or nil
                    if nf then
                        snapshot.slot_filters = snapshot.slot_filters or {}
                        snapshot.slot_filters[idx] = snapshot.slot_filters[idx] or {}
                        snapshot.slot_filters[idx][i] = nf
                    end
                end
            end
        end
    end
    local scok, slot_count = pcall(function() return entity.filter_slot_count end)
    if scok and slot_count and slot_count > 0 then
        for i = 1, slot_count do
            local fok, f = pcall(function() return entity.get_filter(i) end)
            local nf = fok and f and normalize_filter(f) or nil
            if nf then
                snapshot.entity_filters = snapshot.entity_filters or {}
                snapshot.entity_filters[i] = nf
            end
        end
    end
    if entity.type == 'splitter' then
        pcall(function()
            snapshot.splitter = {
                filter = entity.splitter_filter and normalize_filter(entity.splitter_filter) or nil,
                input_priority = entity.splitter_input_priority,
                output_priority = entity.splitter_output_priority,
            }
        end)
    end
end
local function restore_config_extras(recreated, pending)
    if pending.bars then
        for idx, bar in pairs(pending.bars) do
            local inv = recreated.get_inventory(idx)
            if inv and inv.valid and inv.supports_bar() then
                pcall(function() inv.set_bar(bar) end)
            end
        end
    end
    if pending.slot_filters then
        for idx, slots in pairs(pending.slot_filters) do
            local inv = recreated.get_inventory(idx)
            if inv and inv.valid and inv.supports_filters() then
                for i, f in pairs(slots) do
                    pcall(function() inv.set_filter(i, f) end)
                end
            end
        end
    end
    if pending.entity_filters then
        for i, f in pairs(pending.entity_filters) do
            pcall(function() recreated.set_filter(i, f) end)
        end
    end
    if pending.splitter then
        local sp = pending.splitter
        pcall(function()
            if sp.filter then recreated.splitter_filter = sp.filter end
            if sp.input_priority then recreated.splitter_input_priority = sp.input_priority end
            if sp.output_priority then recreated.splitter_output_priority = sp.output_priority end
        end)
    end
end
local function apply_config_to_ghost(ghost, pending)
    if pending.bars then
        for idx, bar in pairs(pending.bars) do
            pcall(function() ghost.set_inventory_bar(idx, bar) end)
        end
    end
    if pending.slot_filters then
        for idx, slots in pairs(pending.slot_filters) do
            for i, f in pairs(slots) do
                pcall(function() ghost.set_inventory_filter(idx, i, f) end)
            end
        end
    end
end
local function capture_items(entity)
    local slots, sources, numbers = {}, {}, {}
    for index = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(index)
        if inv and inv.valid and not inv.is_empty() then
            for slot = 1, #inv do
                local stack = inv[slot]
                if stack.valid_for_read then
                    slots[#slots + 1] = { index = index, slot = slot }
                    sources[#sources + 1] = stack
                    if stack.item_number then numbers[stack.item_number] = true end
                end
            end
        end
    end
    if #slots == 0 then return nil end
    local stacks = game.create_inventory(#slots)
    for i, source in ipairs(sources) do stacks[i].set_stack(source) end
    return { slots = slots, stacks = stacks, numbers = numbers }
end
local function discard_items(snapshot)
    local items = snapshot.items
    if items and items.stacks.valid then items.stacks.destroy() end
    snapshot.items = nil
end
local function restore_items(recreated, items)
    for i, s in ipairs(items.slots) do
        pcall(function()
            local stack = items.stacks[i]
            if not stack.valid_for_read then return end 
            local inv = recreated.get_inventory(s.index)
            if not (inv and s.slot <= #inv and inv[s.slot].set_stack(stack)) then recreated.insert(stack) end
        end)
    end
end
local function capture_fluids(entity)
    local fluids
    for i = 1, entity.fluids_count do
        local fluid = entity.get_fluid(i)
        if fluid then
            fluids = fluids or {}
            fluids[i] = fluid
        end
    end
    return fluids
end
local function restore_fluids(recreated, fluids)
    for i, fluid in pairs(fluids) do
        pcall(function()
            repeat
                local added = recreated.add_fluid(i, fluid)
                fluid.amount = fluid.amount - added
            until added < 1 or fluid.amount < 1
        end)
    end
end
local function capture_grid(grid)
    local equipment = {}
    for _, eq in pairs(grid.equipment) do
        equipment[#equipment + 1] = {
            name = eq.name, quality = eq.quality.name, position = eq.position, energy = eq.energy, shield = eq.shield,
        }
    end
    return equipment
end
local function restore_grid(grid, equipment)
    for _, eq in ipairs(equipment) do
        pcall(function()
            local put = grid.put({ name = eq.name, quality = eq.quality, position = eq.position })
            put.energy = eq.energy
            if eq.shield > 0 then put.shield = eq.shield end
        end)
    end
end
local function recreate_from_snapshot(pending)
    local surface = game.get_surface(pending.surface_index)
    if not (surface and surface.valid) then return nil end
    local existing = surface.find_entity(pending.name, pending.position)
    if existing and existing.valid and existing.unit_number ~= pending.unit_number then
        discard_items(pending)
        return existing
    end
    local owner = pending.last_user_name and game.get_player(pending.last_user_name) or nil
    local recreated = surface.create_entity({
        name = pending.name,
        position = pending.position,
        direction = pending.direction,
        type = pending.belt_side, 
        quality = pending.quality,
        mirror = pending.mirror,
        force = pending.force,
        player = owner,
        spill = false,
        raise_built = false,
    })
    if not (recreated and recreated.valid) then return nil end
    if pending.health then recreated.health = pending.health end
    if owner then recreated.last_user = owner end
    if pending.recipe_name then
        pcall(function() recreated.set_recipe(pending.recipe_name, pending.recipe_quality) end)
    end
    if pending.backer_name then recreated.backer_name = pending.backer_name end
    if pending.entity_label then recreated.entity_label = pending.entity_label end
    if pending.grid and recreated.grid then restore_grid(recreated.grid, pending.grid) end
    if pending.items then restore_items(recreated, pending.items) end
    if pending.fluids then restore_fluids(recreated, pending.fluids) end
    discard_items(pending)
    restore_config_extras(recreated, pending)
    return recreated
end
local function clear_recreate_collision(surface, pending)
    local p = pending.position
    local area = { { p.x - 1.5, p.y - 1.5 }, { p.x + 1.5, p.y + 1.5 } }
    for _, b in pairs(surface.find_entities_filtered({ area = area, type = { 'character', 'car', 'spider-vehicle' } })) do
        if b and b.valid then
            local np = surface.find_non_colliding_position(b.name, b.position, AG.recreate_teleport_radius, 0.5)
            if np then b.teleport(np) end
        end
    end
end
function place_restore_ghost(surface, pending)
    local existing = surface.find_entity('entity-ghost', pending.position)
    if existing and existing.valid and existing.ghost_name == pending.name then return existing end
    local owner = pending.last_user_name and game.get_player(pending.last_user_name) or nil
    local ghost = surface.create_entity({
        name = 'entity-ghost',
        inner_name = pending.name,
        position = pending.position,
        direction = pending.direction,
        type = pending.belt_side, 
        quality = pending.quality,
        mirror = pending.mirror,
        force = pending.force,
        player = owner,
        raise_built = false,
    })
    if not (ghost and ghost.valid) then return nil end
    if pending.recipe_name then
        pcall(function() ghost.set_recipe(pending.recipe_name, pending.recipe_quality) end)
    end
    if pending.backer_name then pcall(function() ghost.backer_name = pending.backer_name end) end
    apply_config_to_ghost(ghost, pending)
    if pending.insert_plan then pcall(function() ghost.insert_plan = pending.insert_plan end) end
    if pending.tags then pcall(function() ghost.tags = pending.tags end) end
    return ghost
end
local function notify_online_admins(localised_msg)
    for _, p in pairs(game.connected_players) do
        if Core.is_staff(p) then p.print(localised_msg, { r = 1, g = 0.6, b = 0.2 }) end
    end
end
local recreate_retry_token
recreate_retry_token = Token.register_named('antigrief.recreate_retry', function(params)
    local pending = params.pending
    if not pending then return end
    if recreate_from_snapshot(pending) then return end 
    local attempts = (params.attempts or 0) + 1
    local surface = game.get_surface(pending.surface_index)
    if attempts == 1 and surface and surface.valid then
        clear_recreate_collision(surface, pending)
    end
    if attempts < AG.recreate_max_attempts then
        Task.set_timeout_in_ticks(AG.recreate_retry_ticks, recreate_retry_token,
            { pending = pending, attempts = attempts, griefer = params.griefer })
        return
    end
    local can_place = (surface and surface.valid and surface.can_place_entity({
        name = pending.name,
        position = pending.position,
        direction = pending.direction,
        force = pending.force,
    })) or false
    local blockers = {}
    if surface and surface.valid then
        for _, e in pairs(surface.find_entities_filtered({ position = pending.position, radius = 0.5 })) do
            if e.valid then blockers[#blockers + 1] = e.name end
        end
    end
    local blocked_by = (#blockers > 0 and table.concat(blockers, '/')) or 'none'
    local owner_name = pending.last_user_name or 'unknown'
    local px, py = floor(pending.position.x), floor(pending.position.y)
    local ghost = (surface and surface.valid) and place_restore_ghost(surface, pending) or nil
    local audit_msg
    if ghost then
        audit_msg = format(AUDIT.mine_restore_ghost, pending.name, px, py, pending.surface_index, owner_name)
        Server.log_antigrief_data('mining_restore_ghost', audit_msg, 'block', params.griefer or 'unknown')
    else
        audit_msg = format(AUDIT.mine_restore_failed, pending.name, px, py,
            pending.surface_index, tostring(can_place), owner_name, blocked_by)
        Server.log_antigrief_data('mining_restore_failed', audit_msg, 'block', params.griefer or 'unknown')
    end
    discard_items(pending)
    log('[Antigrief] ' .. audit_msg)
    notify_online_admins({ 'fp-antigrief.restore-failed-admin',
        pending.name, px .. ',' .. py, blocked_by, ghost and 'ghost placed (rebuild needed)' or 'entity LOST' })
end)
local function restore_entity(snapshot, griefer_name)
    if not snapshot then return end
    if recreate_from_snapshot(snapshot) then return end 
    Task.set_timeout_in_ticks(AG.recreate_retry_ticks, recreate_retry_token,
        { pending = snapshot, attempts = 0, griefer = griefer_name })
end
local function note_player_items(player, items)
    items.player_had = {}
    for _, item in pairs(items.stacks.get_contents()) do
        local id = { name = item.name, quality = item.quality }
        items.player_had[#items.player_had + 1] = { id = id, count = player.get_item_count(id) }
    end
end
local function take_back_items(player, items)
    local inv = player.get_main_inventory()
    for i = 1, inv and #inv or 0 do
        local stack = inv[i]
        if stack.valid_for_read and stack.item_number and items.numbers[stack.item_number] then stack.clear() end
    end
    for _, had in ipairs(items.player_had) do
        local extra = player.get_item_count(had.id) - had.count
        if extra > 0 then
            player.remove_item({ name = had.id.name, quality = had.id.quality, count = extra })
        end
    end
end
local function drop_stale_snapshots(queue, tick)
    for i = #queue, 1, -1 do
        if queue[i].tick ~= tick then discard_items(table.remove(queue, i)) end
    end
end
local function take_mine_snapshot(queue, entity, tick)
    drop_stale_snapshots(queue, tick)
    for i = #queue, 1, -1 do
        local s = queue[i]
        if s.unit_number == entity.unit_number and s.name == entity.name
            and s.position.x == entity.position.x and s.position.y == entity.position.y then
            return table.remove(queue, i)
        end
    end
    return nil
end
local function on_player_mined_entity(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    local queue = this.pending_mine_blocks and this.pending_mine_blocks[player.index]
    local pending = queue and take_mine_snapshot(queue, entity, event.tick)
    if queue and #queue == 0 then this.pending_mine_blocks[player.index] = nil end
    if pending then
        if event.buffer and event.buffer.valid then
            event.buffer.clear()
        end
        if pending.items then take_back_items(player, pending.items) end
        restore_entity(pending, player.name)
        LeaveReport.note_blocked(player, pending.name, pending.position, pending.surface_index)
        hard_block_action(player, 'mining',
            format(AUDIT.mine, pending.name, pending.last_user_name or 'unknown'))
        return
    end
    if is_logging_muted_for(player) then return end
    if entity.force.name ~= player.force.name then
        return
    end
    if not entity.last_user or entity.last_user.name == player.name then
        ActionLog.queue(player, 'mine', entity)
        return
    end
    LeaveReport.note_removed(player, entity)
    log_player_action(player, 'mining',
        format(AUDIT.mined_foreign, entity.name, get_owner_name(entity)), entity)
end
local function capture_entity_state(entity, without_items)
    if not entity or not entity.valid then return nil end
    local snapshot = {
        name = entity.name,
        position = { x = entity.position.x, y = entity.position.y },
        direction = entity.direction,
        quality = entity.quality.name,
        mirror = entity.mirroring,
        backer_name = entity.backer_name,
        entity_label = entity.entity_label,
        force = entity.force.name,
        last_user_name = entity.last_user and entity.last_user.valid and entity.last_user.name or nil,
        health = entity.health,
        surface_index = entity.surface.index,
        type = entity.type,
        unit_number = entity.unit_number, 
    }
    if entity.type == 'underground-belt' then
        snapshot.belt_side = entity.belt_to_ground_type
    elseif entity.type == 'loader' or entity.type == 'loader-1x1' then
        snapshot.belt_side = entity.loader_type
    end
    local ok, recipe, quality = pcall(function() return entity.get_recipe() end)
    if ok and recipe then
        snapshot.recipe_name = recipe.name
        snapshot.recipe_quality = quality and quality.name or nil
    end
    pcall(function() snapshot.fluids = capture_fluids(entity) end)
    pcall(function() snapshot.grid = entity.grid and capture_grid(entity.grid) end)
    if not without_items then pcall(function() snapshot.items = capture_items(entity) end) end
    pcall(capture_config_extras, entity, snapshot)
    return snapshot
end
local function on_pre_player_mined_item(event)
    local player = game.get_player(event.player_index)
    if not player or not player.valid then
        return
    end
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    if should_hard_block(player, entity) then
        if AdminPresence.is_permissive() then
            log_admin_override(player, format(AUDIT.override_mine, entity.name, get_owner_name(entity)))
            return
        end
        this.pending_mine_blocks = this.pending_mine_blocks or {}
        local queue = this.pending_mine_blocks[player.index] or {}
        drop_stale_snapshots(queue, event.tick)
        local snapshot = capture_entity_state(entity)
        snapshot.tick = event.tick
        if snapshot.items then note_player_items(player, snapshot.items) end
        queue[#queue + 1] = snapshot
        this.pending_mine_blocks[player.index] = queue
        return
    end
    if is_logging_muted_for(player) then return end
    if entity.name ~= 'character-corpse' then
        return
    end
    local corpse_owner = game.get_player(entity.character_corpse_player_index)
    if not corpse_owner then
        return
    end
    local corpse_inv = entity.get_inventory(defines.inventory.character_corpse)
    if not corpse_inv or not corpse_inv.valid or corpse_inv.is_empty() then
        return
    end
    if corpse_owner.force.name ~= player.force.name then
        return
    end
    if player.name ~= corpse_owner.name then
        action_warning('[Corpse]', format(AUDIT.corpse_looted, player.name, corpse_owner.name),
            { 'fp-antigrief.corpse-looted', player.name, corpse_owner.name })
        local t = abs(floor((game.tick) / 60))
        local formatted = FancyTime.short_fancy_time(t)
        local str = '[' .. formatted .. '] '
        str = str .. player.name .. ' mined '
        str = str .. corpse_owner.name .. ' body'
        str = str .. ' at X:'
        str = str .. floor(entity.position.x)
        str = str .. ' Y:'
        str = str .. floor(entity.position.y)
        str = str .. ' '
        str = str .. Core.surface_label(entity.surface)
        Server.log_antigrief_data('corpse', str, nil, player.name)
    end
end
local function on_marked_for_upgrade(event)
    local entity = event.entity
    local player = game.players[event.player_index]
    if not (entity and entity.valid) then
        return
    end
    if not (player and player.valid) then
        return
    end
    if is_logging_muted_for(player) then return end
    if entity.force.name ~= player.force.name then return end
    ActionLog.queue(player, 'upgrade', entity)
end
local function on_player_rotated_entity(event)
    local entity = event.entity
    if not entity or not entity.valid then return end
    local player = game.get_player(event.player_index)
    if not player or not player.valid then return end
    if is_logging_muted_for(player) then return end
    if not is_foreign_same_force(player, entity) then return end
    log_player_action(player, 'rotate', format(AUDIT.rotate, entity.name, get_owner_name(entity)), entity)
end
local function on_player_flipped_entity(event)
    local entity = event.entity
    if not entity or not entity.valid then return end
    local player = game.get_player(event.player_index)
    if not player or not player.valid then return end
    if is_logging_muted_for(player) then return end
    if not is_foreign_same_force(player, entity) then return end
    log_player_action(player, 'flip', format(AUDIT.flip, entity.name, get_owner_name(entity)), entity)
end
local function on_cancelled_deconstruction(event)
    local player_index = event.player_index
    if player_index then
        return
    end
    local tick = event.tick
    if this.mass_decon_cancel_tick == tick then
        return
    end
    local entity = event.entity
    if not entity or not entity.valid then
        return
    end
    local handler = this.on_cancelled_deconstruction
    if tick ~= handler.tick then
        handler.tick = tick
        handler.count = 0
    end
    handler.count = handler.count + 1
    local player = entity.last_user
    if player and player.valid and player.connected then
        local is_trusted = Session.get_trusted_player(player)
        if not is_trusted then
            return
        end
    end
    if entity.force.name == 'neutral' then
        return
    end
    if tick == handler.tick and handler.count >= this.max_count_decon then
        return
    end
    entity.order_deconstruction(entity.force)
end
EntityProtection.on_marked_for_deconstruction = on_marked_for_deconstruction
EntityProtection.on_pre_ghost_deconstructed = on_pre_ghost_deconstructed
EntityProtection.recreate_from_snapshot = recreate_from_snapshot
EntityProtection.restore_entity = restore_entity
EntityProtection.clear_recreate_collision = clear_recreate_collision
EntityProtection.place_restore_ghost = place_restore_ghost
EntityProtection.capture_ghost_state = capture_ghost_state
EntityProtection.notify_online_admins = notify_online_admins
EntityProtection.on_player_mined_entity = on_player_mined_entity
EntityProtection.take_mine_snapshot = take_mine_snapshot
EntityProtection.note_player_items = note_player_items
EntityProtection.take_back_items = take_back_items
EntityProtection.capture_entity_state = capture_entity_state
EntityProtection.on_pre_player_mined_item = on_pre_player_mined_item
EntityProtection.on_marked_for_upgrade = on_marked_for_upgrade
EntityProtection.on_player_rotated_entity = on_player_rotated_entity
EntityProtection.on_player_flipped_entity = on_player_flipped_entity
EntityProtection.on_cancelled_deconstruction = on_cancelled_deconstruction
return EntityProtection
