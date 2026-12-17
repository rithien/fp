local AdminPanel = require 'gui.admin_panel'
local Mapshot = require 'lib.mapshot'
AdminPanel.register_action({
    id = 'mapshot',
    caption = { 'fp-admin.mapshot-caption' },
    tooltip = { 'fp-admin.mapshot-tooltip' },
    sprite = 'file/img/gui/admin/mapshot.png',
    sprite_fallback = 'item/radar',
    caption_short = { 'fp-admin.mapshot-short' },
    on_click = Mapshot.start,
})
