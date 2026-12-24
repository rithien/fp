local AdminPanel = require 'gui.admin_panel'
local Mapshot = require 'lib.mapshot'
local MIN, MAX = Mapshot.get_bounds('quality')
AdminPanel.register_slider({
    id = 'mapshot_quality',
    caption = { 'fp-admin.mapshot-quality-caption' },
    tooltip = { 'fp-admin.mapshot-quality-tooltip' },
    min = MIN,
    max = MAX,
    step = 5,
    format = function(v) return string.format('%.0f', v) end,
    get_value = function() return Mapshot.get_setting('quality') end,
    on_change = function(new_value, _player) Mapshot.set_setting('quality', new_value) end,
})
