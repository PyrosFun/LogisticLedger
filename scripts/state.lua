local ledger = require("scripts.ledger")

-- Per player data. Each window ("main", "inspector") has its own context: scope, selected item and GUI refs.
local state = {}

local refreshers = {}

local function new_context()
    return { split_qualities = false, sort = "count", search = "", refreshed_at = 0 }
end

function state.get(player)
    local data = storage.players[player.index]
    if not data then
        data = {}
        storage.players[player.index] = data
    end

    data.main = data.main or new_context()
    data.inspector = data.inspector or new_context()
    data.pins = data.pins or {}
    return data
end

function state.is_open(context)
    return context.refs ~= nil and context.refs.window.valid
end

-- Windows register how they redraw so shared panels can refresh whichever window they live in.
function state.register_refresher(context_name, refresh)
    refreshers[context_name] = refresh
end

function state.refresh(player, context_name)
    refreshers[context_name](player)
end

function state.include_personal(player)
    return player.mod_settings["logistic-ledger-include-personal"].value
end

-- Networks in the context's scope. Falls back to the whole surface when the chosen network is gone.
function state.resolve(player, context)
    local groups = ledger.surfaces(player.force, state.include_personal(player))
    local networks = ledger.resolve(groups, context)

    if context.network_id and #networks == 0 then
        context.network_id = nil
        networks = ledger.resolve(groups, context)
    end
    return groups, networks
end

-- Surface choices for a dropdown. Keeps the chosen surface listed even when it has no networks yet.
function state.surface_choices(player, context, groups)
    local surfaces = {}
    for _, group in pairs(groups) do surfaces[#surfaces + 1] = group.surface end

    local selected = 1
    if not context.all_surfaces then
        for index, surface in pairs(surfaces) do
            if surface.name == context.surface_name then selected = index + 1 end
        end
        if selected == 1 then
            local surface = game.surfaces[context.surface_name] or player.surface
            context.surface_name = surface.name
            surfaces[#surfaces + 1] = surface
            selected = #surfaces + 1
        end
    end

    local items = { { "logistic-ledger.all-surfaces" } }
    context.surface_options = {}
    for index, surface in pairs(surfaces) do
        items[index + 1] = ledger.surface_label(surface)
        context.surface_options[index] = surface.name
    end
    return items, selected
end

function state.select_surface(context, index)
    context.all_surfaces = index == 1
    if index > 1 then context.surface_name = context.surface_options[index - 1] end
    context.network_id = nil
    context.renaming = nil
end

-- Reassigning items closes a dropdown the player has open, so only touch them when the choices changed.
function state.set_dropdown(dropdown, items, selected, key)
    local tags = dropdown.tags
    if tags.options_key ~= key then
        dropdown.items = items
        tags.options_key = key
        dropdown.tags = tags
    end
    if dropdown.selected_index ~= selected then dropdown.selected_index = selected end
end

function state.scope_label(context, networks)
    if context.network_id then
        return ledger.network_label(networks[1])
    elseif context.all_surfaces then
        return { "logistic-ledger.scope-all" }
    end
    return { "logistic-ledger.scope-surface", ledger.surface_label(game.surfaces[context.surface_name]) }
end

return state
