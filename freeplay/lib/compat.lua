local Compat = {}
function Compat.product_probability(product)
    local shared = product.shared_probability
    return (product.independent_probability or 1) * (shared and (shared.max - shared.min) or 1)
end
local function proto_of(e)
    return (e.type == 'entity-ghost') and e.ghost_prototype or e.prototype
end
function Compat.fluidbox_count(e)
    return #proto_of(e).fluidbox_prototypes
end
function Compat.has_fluidboxes(e)
    return #proto_of(e).fluidbox_prototypes > 0
end
function Compat.fluidbox_prototype(e, i)
    return proto_of(e).fluidbox_prototypes[i]
end
function Compat.fluid_at(e, i)
    local fl
    local ok = pcall(function() fl = e.get_fluid(i) end)
    return ok and fl or nil
end
function Compat.fluid_name_at(e, i)
    local name
    local ok = pcall(function()
        local filt = e.get_fluid_filter(i)
        if filt and filt.fluid then
            local f = filt.fluid
            name = type(f) == 'string' and f or f.name
        else
            local fl = e.get_fluid(i)
            name = fl and fl.name
        end
    end)
    return ok and name or nil
end
function Compat.pipe_connections(e, i)
    local conns
    local ok = pcall(function() conns = e.get_fluid_box_pipe_connections(i) end)
    return (ok and conns) or {}
end
return Compat
