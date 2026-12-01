local ledger = require("scripts.ledger")
local state = require("scripts.state")
local detail = require("scripts.detail")
local gui = require("scripts.gui")
local watchlist = require("scripts.watchlist")

-- The compact single item window opened by the inspect keybind and the watchlist HUD.
local inspector = {}

local WINDOW_NAME = "logistic_ledger_inspector"

local function build_window(player, context)
    local window = player.gui.screen.add({ type = "frame", name = WINDOW_NAME, direction = "vertical" })
    if context.location then
        window.location = context.location
    else
        window.auto_center = true
    end

    local refs = { window = window }
    local titlebar = window.add({ type = "flow", style = "frame_header_flow" })
    titlebar.drag_target = window
    refs.title = titlebar.add({ type = "label", style = "frame_title", ignored_by_interaction = true })

    local drag_handle = titlebar.add({ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true })
    drag_handle.style.height = 24
    drag_handle.style.horizontally_stretchable = true
    drag_handle.style.right_margin = 4

    titlebar.add({
        type = "sprite-button",
        style = "frame_action_button",
        sprite = "utility/expand",
        tooltip = { "logistic-ledger.open-full" },
        tags = { ll_click = "inspector_expand" }
    })
    titlebar.add({
        type = "sprite-button",
        style = "frame_action_button",
        sprite = "utility/close",
        tooltip = { "gui.close-instruction" },
        tags = { ll_click = "inspector_close" }
    })

    local panel = window.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
    panel.style.width = 380

    local header = panel.add({ type = "frame", style = "subheader_frame" })
    header.style.horizontally_stretchable = true
    refs.surface_dropdown = header.add({ type = "drop-down", tags = { ll_select = "inspector_surface" } })
    refs.surface_dropdown.style.horizontally_stretchable = true
    refs.network_dropdown = header.add({ type = "drop-down", tags = { ll_select = "inspector_network" } })
    refs.network_dropdown.style.horizontally_stretchable = true

    local scroll = panel.add({ type = "scroll-pane", style = "naked_scroll_pane", horizontal_scroll_policy = "never" })
    scroll.style.padding = 12
    scroll.style.maximal_height = 640

    refs.detail = scroll.add({ type = "flow", direction = "vertical" })
    refs.detail.style.vertical_spacing = 4
    refs.detail.style.horizontally_stretchable = true
    return refs
end

local function update_network_dropdown(refs, context, groups)
    local items, selected, keys = { { "logistic-ledger.all-networks" } }, 1, {}
    context.network_options = {}

    for _, group in pairs(groups) do
        if context.all_surfaces or group.surface.name == context.surface_name then
            for _, network in pairs(group.networks) do
                context.network_options[#context.network_options + 1] = network.network_id
                items[#items + 1] = ledger.network_label(network)
                keys[#keys + 1] = network.network_id .. ":" .. (network.custom_name or "")
                if network.network_id == context.network_id then selected = #items end
            end
        end
    end

    state.set_dropdown(refs.network_dropdown, items, selected, table.concat(keys, "|"))
end

-- ========================================================================
-- Public API
-- ========================================================================

function inspector.refresh(player, auto)
    local context = state.get(player).inspector
    if not state.is_open(context) then return end

    local refs = context.refs
    local groups, networks = state.resolve(player, context)
    local items, selected = state.surface_choices(player, context, groups)
    state.set_dropdown(refs.surface_dropdown, items, selected, table.concat(context.surface_options, "|"))
    update_network_dropdown(refs, context, groups)
    refs.title.caption = detail.title(context)

    detail.update(player, "inspector", context, networks, refs.detail, auto)
    context.refreshed_at = game.tick
end

function inspector.open(player, item_name, quality, scope)
    local context = state.get(player).inspector
    context.item_name = item_name
    context.quality_filter = quality
    context.all_surfaces = scope.all_surfaces
    context.surface_name = scope.surface_name
    context.network_id = scope.network_id

    if not state.is_open(context) then
        context.refs = build_window(player, context)
        player.opened = context.refs.window
    end
    inspector.refresh(player)
end

function inspector.close(player)
    local context = state.get(player).inspector
    if state.is_open(context) then
        context.location = context.refs.window.location
        context.refs.window.destroy()
    end
    context.refs = nil
    context.holders = nil
end

function inspector.on_closed(player)
    if state.get(player).locating then return end
    inspector.close(player)
end

function inspector.on_tick(tick)
    for index, player_data in pairs(storage.players) do
        local context = player_data.inspector
        if context and state.is_open(context) then
            local player = game.get_player(index)
            local interval = player.mod_settings["logistic-ledger-refresh-interval"].value * 60
            if interval > 0 and tick - context.refreshed_at >= interval then
                inspector.refresh(player, true)
            end
        end
    end
end

function inspector.reset(player)
    inspector.close(player)
    local leftover = player.gui.screen[WINDOW_NAME]
    if leftover then leftover.destroy() end
end

function inspector.is_window(element)
    return element ~= nil and element.valid and element.name == WINDOW_NAME
end

state.register_refresher("inspector", inspector.refresh)

-- ========================================================================
-- Event Handlers
-- ========================================================================

inspector.handlers = {}

function inspector.handlers.inspector_close(player)
    inspector.close(player)
end

function inspector.handlers.inspector_expand(player, player_data)
    local context = player_data.inspector
    local scope = { all_surfaces = context.all_surfaces, surface_name = context.surface_name, network_id = context.network_id }
    local item_name, quality = context.item_name, context.quality_filter
    inspector.close(player)
    gui.open(player, item_name, quality, scope)
end

function inspector.handlers.inspector_surface(player, player_data, element)
    state.select_surface(player_data.inspector, element.selected_index)
    inspector.refresh(player)
end

function inspector.handlers.inspector_network(player, player_data, element)
    local context = player_data.inspector
    local index = element.selected_index
    context.network_id = index > 1 and context.network_options[index - 1] or nil
    inspector.refresh(player)
end

-- HUD rows: left click inspects the pinned item, right click unpins it.
function inspector.handlers.open_pin(player, player_data, element, event)
    local pin = player_data.pins[element.tags.index]
    if not pin then return end

    if event.button == defines.mouse_button_type.right then
        watchlist.toggle(player, pin.name, pin.quality, pin.scope)
        gui.refresh(player)
        inspector.refresh(player)
        return
    end
    inspector.open(player, pin.name, pin.quality, pin.scope)
end

return inspector
