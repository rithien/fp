local Core = require 'lib.antigrief.core'
local Manager = require 'lib.manager'
local Jail = require 'lib.jail'
local AdminPresence = {}
local this
Core.register_binder(function(s) this = s end)
local function any_admin_online()
    for _, p in pairs(game.connected_players) do
        if (p.admin or Manager.is_manager(p.name)) and not Jail.is_jailed(p.name) then return true end
    end
    return false
end
function AdminPresence.is_active()
    if not this then return false end
    if not this.admin_temp_trust then return false end
    return any_admin_online()
end
function AdminPresence.is_permissive()
    if not this then return false end
    if not this.enabled then return true end
    if not this.admin_temp_trust then return false end
    return any_admin_online()
end
return AdminPresence
