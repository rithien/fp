return require 'gui.admin_panel.fast_start' ({
    id = 'fast_start_mech',
    other_id = 'fast_start',
    given_key = 'fast_start_mech_given',
    armor = 'mech-armor',
    equipment = {
        { 'fission-reactor-equipment', 1 },
        { 'exoskeleton-equipment', 9 },
        { 'energy-shield-mk2-equipment', 2 },
        { 'personal-roboport-mk2-equipment', 2 },
        { 'night-vision-equipment', 1 },
        { 'battery-mk3-equipment', 6 },
    },
    robots = 50,
    caption = { 'fp-admin.fast-start-mech-caption' },
    tooltip = { 'fp-admin.fast-start-mech-tooltip' },
    spill_message = { 'fp-admin.fast-start-mech-spill' },
    no_armor_message = { 'fp-admin.fast-start-mech-no-sa' },
})
