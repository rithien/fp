local AdminPanel = require 'gui.admin_panel'
local ChunkJobs = require 'lib.chunk_jobs'
local DebugLog = require 'lib.debug_log'
local SIZE = ChunkJobs.CHUNK_SIZE
local REGEN_BATCH = 8
local function yields_fluid(prototype)
    local mp = prototype and prototype.mineable_properties
    if not (mp and mp.products) then
        return false
    end
    for _, p in ipairs(mp.products) do
        if p.type == 'fluid' then
            return true
        end
    end
    return false
end
local function should_regenerate(prototype)
    return not prototype.infinite_resource
        and prototype.autoplace_specification ~= nil
        and not yields_fluid(prototype)
end
local class, names
local function classify()
    if class then return class, names end
    class, names = {}, {}
    for name, prototype in pairs(prototypes.get_entity_filtered({ { filter = 'type', type = 'resource' } })) do
        if prototype.infinite_resource then
            class[name] = 'infinite'
        elseif should_regenerate(prototype) then
            class[name] = 'regen'
            names[#names + 1] = name
        elseif yields_fluid(prototype) then
            class[name] = 'fluid'
        else
            class[name] = 'none'
        end
    end
    return class, names
end
local function bump(stats, key, n)
    stats[key] = (stats[key] or 0) + (n or 1)
end
ChunkJobs.register('regenerate_resources',
    function(surface, _force, cx, cy, stats)
        if stats.error then return end
        local classes, regen_names = classify()
        local area = { { cx * SIZE, cy * SIZE }, { cx * SIZE + SIZE, cy * SIZE + SIZE } }
        for _, e in pairs(surface.find_entities_filtered({ type = 'resource', area = area })) do
            if e.valid then
                local c = classes[e.name]
                if c == 'infinite' then
                    e.amount = e.initial_amount                 
                    bump(stats, 'reset')
                elseif c == 'regen' then
                    e.destroy()                                 
                    bump(stats, 'destroyed')
                elseif c == 'fluid' then
                    bump(stats, 'skipped_fluid')                
                else
                    bump(stats, 'skipped_no_autoplace')         
                end
            end
        end
        if #regen_names > 0 then
            local ok, err = pcall(function() surface.regenerate_entity(regen_names, { { cx, cy } }) end)
            if not ok then
                stats.error = tostring(err)
                log('[regenerate_resources] ' .. surface.name .. ': regenerate_entity BŁĄD, przerywam kasowanie: ' .. stats.error)
            end
        end
        if DebugLog.is_enabled() then
            bump(stats, 'after', surface.count_entities_filtered({ type = 'resource', area = area }))
        end
    end,
    function(surface, force, player, job)
        local stats = job.extra or {}
        local _, regen_names = classify()
        DebugLog.log('[regenerate_resources] %s: reset_infinite=%d destroyed_solid=%d skipped_fluid=%d skipped_no_autoplace=%d resources_after=%d → regenerate(%s) %d prototypów: %s',
            surface.name,
            stats.reset or 0,
            stats.destroyed or 0,
            stats.skipped_fluid or 0,
            stats.skipped_no_autoplace or 0,
            stats.after or 0,
            stats.error and ('BŁĄD: ' .. stats.error) or 'OK',
            #regen_names,
            #regen_names > 0 and table.concat(regen_names, ', ') or '(brak)')
        local queued = ChunkJobs.enqueue(player, 'regenerate_resources_drills',
            { extra = { drills = 0 }, surface = surface, force = force })
        if not queued then
            DebugLog.log('[regenerate_resources] %s: enqueue jobu drilli nie powiódł się (dedupe?) — bez fallbacku', surface.name)
            if player and player.valid then
                player.print({ 'fp-admin.regenerate-resources-result', surface.name })
            end
        end
    end,
    nil, REGEN_BATCH
)
ChunkJobs.register('regenerate_resources_drills',
    function(surface, _force, cx, cy, stats)
        local area = { { cx * SIZE, cy * SIZE }, { cx * SIZE + SIZE, cy * SIZE + SIZE } }
        for _, e in pairs(surface.find_entities_filtered({ type = 'mining-drill', area = area })) do
            if e.valid then
                e.update_connections()
                if stats then stats.drills = stats.drills + 1 end
            end
        end
    end,
    function(surface, _force, player, job)
        local stats = job and job.extra
        DebugLog.log('[regenerate_resources] %s: update_connections na %d drillach',
            surface.name, stats and stats.drills or -1)
        if player and player.valid then
            player.print({ 'fp-admin.regenerate-resources-result', surface.name })
        end
    end
)
AdminPanel.register_action({
    id = 'regenerate_resources',
    caption = { 'fp-admin.regenerate-resources-caption' },
    tooltip = { 'fp-admin.regenerate-resources-tooltip' },
    sprite = 'file/img/gui/admin/regenerate_resources.png',
    sprite_fallback = 'item/iron-ore',
    caption_short = { 'fp-admin.regenerate-resources-short' },
    on_click = function(player)
        local queued, total = ChunkJobs.enqueue(player, 'regenerate_resources', { extra = {} })
        if not queued then
            player.print({ 'fp-admin.regenerate-resources-busy' })
        else
            DebugLog.log('[regenerate_resources] %s: zakolejkowano %d chunków', player.surface.name, total)
            player.print({ 'fp-admin.regenerate-resources-started', total })
        end
    end
})
