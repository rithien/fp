local AdminPanel = require 'gui.admin_panel'
local Mapshot = require 'lib.mapshot'
local MIN, MAX = Mapshot.get_bounds('detail')
AdminPanel.register_slider({
    id = 'mapshot_detail',
    caption = { 'fp-admin.mapshot-detail-caption' },
    tooltip = { 'fp-admin.mapshot-detail-tooltip' },
    min = MIN,
    max = MAX,
    step = 1,
    format = function(v) return string.format('%.0f px', 2 ^ v) end,
    get_value = function() return Mapshot.get_setting('detail') end,
    on_change = function(new_value, _player) Mapshot.set_setting('detail', new_value) end,
})
