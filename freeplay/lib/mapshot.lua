local Task = require 'lib.task'
local Token = require 'lib.token'
local Mapshot = {}
local RESOLUTION = 1024 
local TILE_MAX = 1024
local TILE_MIN = 64
local JPG_QUALITY = 75
local TILES_PER_STEP = 1
local STEP_TICKS = 5
local STEP_TOKEN = 'mapshot.step'
local INDEX_HEAD = [[<html><head><meta charset="utf-8"><title>Mapshot</title><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="./leaflet-1.9.4.css"><script src="./leaflet-1.9.4.js"></script><script src="./leaflet.tilelayer.fallback-1.0.4.js"></script><script>const MAPSHOT_CONFIG=]]
local INDEX_TAIL = [[;</script></head><body><div id="content" style="height:100%">Loading...</div><script src="./viewer-2fc3099b.js"></script></body></html>]]
function Mapshot.index_html(dir, info)
    local config = helpers.table_to_json({ encoded_path = dir .. '/', info = info })
    config = config:gsub('<', '\\u003c')
    return INDEX_HEAD .. config .. INDEX_TAIL
end
local function has_entities(surface, force, area)
    return surface.count_entities_filtered({ area = area, force = force, limit = 1 }) > 0
end
local function tile_area(size, x, y)
    return { { x * size, y * size }, { (x + 1) * size, (y + 1) * size } }
end
function Mapshot.plan(surface, force)
    local min_x, min_y, max_x, max_y = math.huge, math.huge, -math.huge, -math.huge
    for chunk in surface.get_chunks() do
        if surface.is_chunk_generated(chunk) and has_entities(surface, force, chunk.area) then
            min_x = math.min(min_x, chunk.area.left_top.x)
            min_y = math.min(min_y, chunk.area.left_top.y)
            max_x = math.max(max_x, chunk.area.right_bottom.x)
            max_y = math.max(max_y, chunk.area.right_bottom.y)
        end
    end
    if min_x > max_x then return nil end
    local area = { { min_x, min_y }, { max_x, max_y } }
    local stations = {}
    for _, stop in ipairs(surface.find_entities_filtered({ area = area, type = 'train-stop' })) do
        stations[#stations + 1] = { backer_name = stop.backer_name, bounding_box = stop.bounding_box }
    end
    local tags = {}
    for _, tag in ipairs(force.find_chart_tags(surface, area)) do
        tags[#tags + 1] = {
            force_name = force.name,
            force_index = force.index,
            icon = tag.icon,
            tag_number = tag.tag_number,
            position = tag.position,
            text = tag.text,
        }
    end
    local players = {}
    for _, p in pairs(game.players) do
        if p.physical_surface == surface then
            players[#players + 1] = { name = p.name, color = p.color, position = p.physical_position }
        end
    end
    local zoom_max = 0
    local tiles = {}
    local size = TILE_MAX
    while size >= TILE_MIN do
        for y = math.floor(min_y / size), math.ceil(max_y / size) - 1 do
            for x = math.floor(min_x / size), math.ceil(max_x / size) - 1 do
                if has_entities(surface, force, tile_area(size, x, y)) then
                    tiles[#tiles + 1] = { zoom_max, x, y }
                end
            end
        end
        size = size / 2
        zoom_max = zoom_max + 1
    end
    zoom_max = zoom_max - 1
    local owner = surface.planet or surface.platform
    return {
        surface_name = surface.name,
        surface_idx = surface.index,
        surface_localised_name = owner and owner.name or surface.name,
        is_planet = surface.planet ~= nil,
        is_space_platform = surface.platform ~= nil,
        file_prefix = 's' .. surface.index .. 'zoom_',
        tile_size = TILE_MAX,
        render_size = RESOLUTION,
        world_min = { x = min_x, y = min_y },
        world_max = { x = max_x, y = max_y },
        zoom_min = 0,
        zoom_max = zoom_max,
        players = players,
        stations = stations,
        tags = tags,
    }, tiles
end
local function shoot(player, surface, dir, tile)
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
        quality = JPG_QUALITY,
        daytime = 0,
        water_tick = 0,
        hide_clouds = true,
        hide_fog = true,
    })
end
local function schedule_step(job)
    job.next_tick = game.tick + STEP_TICKS
    Task.set_timeout_in_ticks(STEP_TICKS, STEP_TOKEN)
end
Token.register_named(STEP_TOKEN, function()
    local job = storage.mapshot
    if not job then return end
    local player = game.get_player(job.player_index)
    local surface = game.surfaces[job.surface_index]
    if not (player and player.connected and surface) then
        storage.mapshot = nil
        return
    end
    for _ = 1, TILES_PER_STEP do
        local tile = job.tiles[job.cursor]
        if not tile then
            storage.mapshot = nil
            player.print({ 'fp-admin.mapshot-done', job.dir })
            return
        end
        shoot(player, surface, job.dir, tile)
        job.cursor = job.cursor + 1
    end
    schedule_step(job)
end)
function Mapshot.start(player)
    if #game.connected_players > 1 then
        player.print({ 'fp-admin.mapshot-not-alone' })
        return
    end
    if storage.mapshot and storage.mapshot.next_tick >= game.tick then
        player.print({ 'fp-admin.mapshot-busy' })
        return
    end
    local surface = player.surface
    local info, tiles = Mapshot.plan(surface, player.force)
    if not info then
        player.print({ 'fp-admin.mapshot-empty' })
        return
    end
    local seed = game.default_map_gen_settings.seed
    local dir = string.format('d-%d-%d', seed, game.tick)
    local metadata = {
        unique_id = dir,
        tick = game.tick,
        ticks_played = game.ticks_played,
        seed = seed,
        surfaces = { info },
        game_version = script.active_mods.base,
    }
    helpers.write_file('mapshot/' .. dir .. '/mapshot.json', helpers.table_to_json(metadata), false, player.index)
    helpers.write_file('mapshot/index.html', Mapshot.index_html(dir, metadata), false, player.index)
    storage.mapshot = {
        player_index = player.index,
        surface_index = surface.index,
        dir = dir,
        tiles = tiles,
        cursor = 1,
    }
    schedule_step(storage.mapshot)
    player.print({ 'fp-admin.mapshot-started', #tiles, math.ceil(#tiles / TILES_PER_STEP * STEP_TICKS / 60) })
end
return Mapshot
