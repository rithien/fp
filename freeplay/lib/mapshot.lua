local ChunkJobs = require 'lib.chunk_jobs'
local Page = require 'lib.mapshot.page'
local Task = require 'lib.task'
local Token = require 'lib.token'
local Mapshot = {}
local CHUNK = ChunkJobs.CHUNK_SIZE
local SCAN_KIND = 'mapshot_scan'
local SCAN_BATCH = 128
local RESOLUTION = 1024 
local TILE_MAX = 1024
local SETTINGS = {
    quality = { default = 75, min = 10, max = 100 },
    detail = { default = 4, min = 2, max = 5 },
}
local STEP_TICKS = { 240, 60, 20, 10, 6 }
local STEP_TOKEN = 'mapshot.step'
function Mapshot.get_bounds(id) return SETTINGS[id].min, SETTINGS[id].max end
function Mapshot.get_setting(id)
    local stored = storage.mapshot_settings
    return stored and stored[id] or SETTINGS[id].default
end
function Mapshot.set_setting(id, value)
    local min, max = Mapshot.get_bounds(id)
    storage.mapshot_settings = storage.mapshot_settings or {}
    storage.mapshot_settings[id] = math.max(min, math.min(max, math.floor(value + 0.5)))
end
local function new_scan(surface, detail, shot)
    local acc = { surface_index = surface.index, seen = {}, tiles = {}, shot = shot }
    local size, tile_min = TILE_MAX, RESOLUTION / 2 ^ detail
    while size >= tile_min do
        acc.tiles[#acc.tiles + 1] = {}
        size = size / 2
    end
    return acc
end
local function scan_chunk(surface, force, cx, cy, acc)
    local x, y = cx * CHUNK, cy * CHUNK
    local area = { { x, y }, { x + CHUNK, y + CHUNK } }
    if surface.count_entities_filtered({ area = area, force = force, limit = 1 }) == 0 then return end
    acc.min_x, acc.min_y = math.min(acc.min_x or x, x), math.min(acc.min_y or y, y)
    acc.max_x, acc.max_y = math.max(acc.max_x or x, x + CHUNK), math.max(acc.max_y or y, y + CHUNK)
    local size = TILE_MAX
    for level, list in ipairs(acc.tiles) do
        local tx, ty = math.floor(x / size), math.floor(y / size)
        local key = level .. ':' .. tx .. ':' .. ty
        if not acc.seen[key] then
            acc.seen[key] = true
            list[#list + 1] = { level - 1, tx, ty, acc.surface_index }
        end
        size = size / 2
    end
end
local function finish_scan(surface, force, acc)
    if not acc.min_x then return nil end
    local min_x, min_y, max_x, max_y = acc.min_x, acc.min_y, acc.max_x, acc.max_y
    local area = { { min_x, min_y }, { max_x, max_y } }
    local stations = {}
    for _, stop in pairs(game.train_manager.get_train_stops({ surface = surface, force = force })) do
        stations[#stations + 1] = { name = stop.backer_name, position = stop.position }
    end
    local tags = {}
    for _, tag in ipairs(force.find_chart_tags(surface, area)) do
        local name = tag.text ~= '' and tag.text or (tag.icon and tag.icon.name) or '?'
        tags[#tags + 1] = { name = name, position = tag.position }
    end
    local players = {}
    for _, p in pairs(game.players) do
        if p.physical_surface == surface then
            players[#players + 1] = { name = p.name, color = p.color, position = p.physical_position }
        end
    end
    local tiles = {}
    for _, list in ipairs(acc.tiles) do
        for _, tile in ipairs(list) do tiles[#tiles + 1] = tile end
    end
    return {
        name = surface.platform and surface.platform.name or surface.name,
        file_prefix = 's' .. surface.index .. 'zoom_',
        tile_size = TILE_MAX,
        world_min = { x = min_x, y = min_y },
        world_max = { x = max_x, y = max_y },
        zoom_max = #acc.tiles - 1,
        players = players,
        stations = stations,
        tags = tags,
    }, tiles
end
function Mapshot.plan(surface, force)
    local acc = new_scan(surface, Mapshot.get_setting('detail'))
    for chunk in surface.get_chunks() do scan_chunk(surface, force, chunk.x, chunk.y, acc) end
    return finish_scan(surface, force, acc)
end
local function shoot(player, surface, dir, tile, quality)
    local zoom, x, y = tile[1], tile[2], tile[3]
    local size = TILE_MAX / 2 ^ zoom
    game.take_screenshot({
        by_player = player,
        surface = surface,
        position = { (x + 0.5) * size, (y + 0.5) * size },
        resolution = { RESOLUTION, RESOLUTION },
        zoom = RESOLUTION / 32 / size,
        path = string.format('mapshot/%s/s%dzoom_%d/tile_%d_%d.jpg', dir, surface.index, zoom, x, y),
        show_gui = false,
        show_entity_info = true,
        quality = quality,
        daytime = 0,
        water_tick = 0,
        hide_clouds = true,
        hide_fog = true,
    })
end
local function step_ticks(tile)
    return STEP_TICKS[tile[1] + 1] or STEP_TICKS[#STEP_TICKS]
end
local function schedule_step(job, ticks)
    job.next_tick = game.tick + ticks
    Task.set_timeout_in_ticks(ticks, STEP_TOKEN)
end
Token.register_named(STEP_TOKEN, function()
    local job = storage.mapshot
    if not job then return end
    local player = game.get_player(job.player_index)
    if not (player and player.connected) then
        storage.mapshot = nil
        return
    end
    local tile = job.tiles[job.cursor]
    if not tile then
        storage.mapshot = nil
        player.print({ 'fp-admin.mapshot-done', job.dir })
        return
    end
    local surface = game.get_surface(tile[4])
    if surface then shoot(player, surface, job.dir, tile, job.quality) end
    job.cursor = job.cursor + 1
    schedule_step(job, step_ticks(tile))
end)
local function busy()
    if storage.mapshot and storage.mapshot.next_tick >= game.tick then return true end
    for _, job in ipairs(storage.chunk_jobs or {}) do
        if job.kind == SCAN_KIND then return true end
    end
    return false
end
local function scan_next(player, force, shot)
    while #shot.surfaces > 0 do
        local surface = game.get_surface(table.remove(shot.surfaces, 1))
        if surface then
            return (ChunkJobs.enqueue(player, SCAN_KIND,
                { surface = surface, force = force, extra = new_scan(surface, shot.detail, shot) }))
        end
    end
    return false
end
ChunkJobs.register(SCAN_KIND, scan_chunk, function(surface, force, player, job)
    if not (player and player.connected) then return end
    local shot = job.extra.shot
    local info, surface_tiles = finish_scan(surface, force, job.extra)
    if info then
        shot.infos[#shot.infos + 1] = info
        for _, tile in ipairs(surface_tiles) do shot.tiles[#shot.tiles + 1] = tile end
    end
    if scan_next(player, force, shot) then return end
    local tiles = shot.tiles
    if #tiles == 0 then
        player.print({ 'fp-admin.mapshot-empty' })
        return
    end
    local dir = string.format('d-%d-%d', game.default_map_gen_settings.seed, game.tick)
    for name, text in pairs(Page.files(shot.infos)) do
        helpers.write_file('mapshot/' .. dir .. '/' .. name, text, false, player.index)
    end
    helpers.write_file('mapshot/index.html', Page.redirect(dir), false, player.index)
    storage.mapshot = {
        player_index = player.index,
        dir = dir,
        quality = shot.quality,
        tiles = tiles,
        cursor = 1,
    }
    schedule_step(storage.mapshot, 1)
    local ticks = 0
    for _, tile in ipairs(tiles) do ticks = ticks + step_ticks(tile) end
    player.print({ 'fp-admin.mapshot-started', #tiles, math.ceil(ticks / 3600) })
end, nil, SCAN_BATCH)
function Mapshot.start(player)
    if busy() then
        player.print({ 'fp-admin.mapshot-busy' })
        return
    end
    local surfaces = { player.surface.index }
    for _, surface in pairs(game.surfaces) do
        if surface.index ~= surfaces[1] then surfaces[#surfaces + 1] = surface.index end
    end
    player.print({ 'fp-admin.mapshot-scanning', #surfaces })
    scan_next(player, player.force, {
        quality = Mapshot.get_setting('quality'),
        detail = Mapshot.get_setting('detail'),
        surfaces = surfaces,
        infos = {},
        tiles = {},
    })
end
return Mapshot
