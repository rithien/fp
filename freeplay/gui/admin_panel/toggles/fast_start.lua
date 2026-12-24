return require 'gui.admin_panel.fast_start' ({
    id = 'fast_start',
    other_id = 'fast_start_mech',
    given_key = 'fast_start_given',
    armor = 'power-armor-mk2',
    equipment = {
        { 'fission-reactor-equipment', 1 },
        { 'exoskeleton-equipment', 4 },
        { 'energy-shield-mk2-equipment', 2 },
        { 'personal-roboport-mk2-equipment', 2 },
        { 'night-vision-equipment', 1 },
        { 'battery-mk2-equipment', 2 },
    },
    robots = 25,
    caption = { 'fp-admin.fast-start-caption' },
    tooltip = { 'fp-admin.fast-start-tooltip' },
    spill_message = { 'fp-admin.fast-start-spill' },
})
