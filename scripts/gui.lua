local mod_gui = require("mod-gui")
local util = require("util")
local ledger = require("scripts.ledger")
local detail = require("scripts.detail")

local gui = {}

local WINDOW_NAME = "logistic_ledger_window"
local BUTTON_NAME = "logistic_ledger_button"
local SHORTCUT_NAME = "logistic-ledger-toggle"
local GRID_COLUMNS = 10
local GRID_ROWS = 10
local HOLDER_LIMIT = 8

-- ========================================================================
-- State
-- ========================================================================

local function get_state(player)
    local state = storage.players[player.index]
    if not state then
        state = { split_qualities = false, sort = "count", search = "", refreshed_at = 0 }
        storage.players[player.index] = state
    end
    return state
end

local function is_open(state)
    return state.refs ~= nil and state.refs.window.valid
end

local function quality_enabled()
    local visible = 0
    for _, quality in pairs(prototypes.quality) do
        if not quality.hidden then visible = visible + 1 end
    end
    return visible > 1
end

local function include_personal(player)
    return player.mod_settings["logistic-ledger-include-personal"].value
end

-- Networks the current scope covers. Drops a selected network that no longer exists.
local function scope_networks(state, groups)
    local networks = {}
    for _, group in pairs(groups) do
        if state.all_surfaces or group.surface.name == state.surface_name then
            for _, network in pairs(group.networks) do
                if not state.network_id or network.network_id == state.network_id then
                    networks[#networks + 1] = network
                end
            end
        end
    end

    if state.network_id and #networks == 0 then
        state.network_id = nil
        return scope_networks(state, groups)
    end
    return networks
end

-- ========================================================================
-- Window Construction
-- ========================================================================

local function build_titlebar(window)
    local titlebar = window.add({ type = "flow", style = "frame_header_flow" })
    titlebar.drag_target = window
    titlebar.add({ type = "label", style = "frame_title", caption = { "logistic-ledger.title" }, ignored_by_interaction = true })

    local drag_handle = titlebar.add({ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true })
    drag_handle.style.height = 24
    drag_handle.style.horizontally_stretchable = true
    drag_handle.style.right_margin = 4

    titlebar.add({
        type = "sprite-button",
        style = "frame_action_button",
        sprite = "utility/refresh",
        tooltip = { "logistic-ledger.refresh" },
        tags = { ll_click = "refresh" }
    })
    titlebar.add({
        type = "sprite-button",
        style = "frame_action_button",
        sprite = "utility/close",
        tooltip = { "gui.close-instruction" },
        tags = { ll_click = "close" }
    })
end

local function build_network_panel(body, refs)
    local panel = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
    panel.style.width = 260
    panel.style.vertically_stretchable = true

    local header = panel.add({ type = "frame", style = "subheader_frame" })
    header.style.horizontally_stretchable = true
    refs.surface_dropdown = header.add({ type = "drop-down", tags = { ll_select = "select_surface" } })
    refs.surface_dropdown.style.horizontally_stretchable = true

    refs.network_list = panel.add({
        type = "scroll-pane",
        style = "list_box_in_shallow_frame_under_subheader_scroll_pane",
        horizontal_scroll_policy = "never"
    })
    refs.network_list.style.vertically_stretchable = true
    refs.network_list.style.horizontally_stretchable = true
end

local function build_contents_panel(body, refs, state)
    local panel = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })

    local header = panel.add({ type = "frame", style = "subheader_frame" })
    header.style.horizontally_stretchable = true
    refs.scope_label = header.add({ type = "label", style = "subheader_caption_label" })
    refs.rename_button = header.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/rename_icon",
        tooltip = { "logistic-ledger.rename" },
        tags = { ll_click = "start_rename" }
    })
    refs.rename_field = header.add({ type = "textfield", visible = false, tags = { ll_confirm = "confirm_rename" } })
    refs.rename_field.style.width = 180
    header.add({ type = "empty-widget" }).style.horizontally_stretchable = true

    header.add({ type = "sprite", sprite = "utility/search" })
    refs.search_field = header.add({
        type = "textfield",
        text = state.search,
        tooltip = { "logistic-ledger.search-tooltip" },
        tags = { ll_text = "search" }
    })
    refs.search_field.style.width = 120
    header.add({
        type = "drop-down",
        items = { { "logistic-ledger.sort-count" }, { "logistic-ledger.sort-order" } },
        selected_index = state.sort == "count" and 1 or 2,
        tooltip = { "logistic-ledger.sort-tooltip" },
        tags = { ll_select = "select_sort" }
    }).style.width = 110
    header.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/any_quality",
        toggled = state.split_qualities,
        visible = quality_enabled(),
        tooltip = { "logistic-ledger.split-qualities" },
        tags = { ll_click = "toggle_qualities" }
    })

    local content = panel.add({ type = "flow", direction = "vertical" })
    content.style.padding = 12
    content.style.vertical_spacing = 8

    local stats = content.add({ type = "flow", direction = "horizontal" })
    stats.style.horizontal_spacing = 16
    stats.style.vertical_align = "center"
    refs.stat_roboports = stats.add({ type = "label", tooltip = { "logistic-ledger.stat-roboports-tooltip" } })
    refs.stat_logistic = stats.add({ type = "label", tooltip = { "logistic-ledger.stat-logistic-tooltip" } })
    refs.stat_construction = stats.add({ type = "label", tooltip = { "logistic-ledger.stat-construction-tooltip" } })
    refs.stat_storage = stats.add({ type = "label" })
    refs.storage_bar = stats.add({ type = "progressbar", style = "logistic_ledger_share_bar" })

    local grid_frame = content.add({ type = "frame", style = "deep_frame_in_shallow_frame" })
    refs.grid_scroll = grid_frame.add({
        type = "scroll-pane",
        style = "deep_slots_scroll_pane",
        horizontal_scroll_policy = "never",
        vertical_scroll_policy = "always"
    })
    refs.grid_scroll.style.width = GRID_COLUMNS * 40 + 12
    refs.grid_scroll.style.height = GRID_ROWS * 40
    refs.grid = refs.grid_scroll.add({ type = "table", style = "filter_slot_table", column_count = GRID_COLUMNS })

    refs.empty_label = content.add({ type = "label", style = "grey_label", caption = { "logistic-ledger.no-items" }, visible = false })
end

local function build_detail_panel(body, refs)
    local panel = body.add({ type = "frame", style = "inside_shallow_frame", direction = "vertical" })
    panel.style.width = 340
    panel.style.vertically_stretchable = true

    local header = panel.add({ type = "frame", style = "subheader_frame" })
    header.style.horizontally_stretchable = true
    refs.detail_title = header.add({ type = "label", style = "subheader_caption_label" })

    local scroll = panel.add({ type = "scroll-pane", style = "naked_scroll_pane", horizontal_scroll_policy = "never" })
    scroll.style.padding = 12
    scroll.style.vertically_stretchable = true
    scroll.style.horizontally_stretchable = true

    refs.detail = scroll.add({ type = "flow", direction = "vertical" })
    refs.detail.style.vertical_spacing = 4
    refs.detail.style.horizontally_stretchable = true
end

local function build_window(player, state)
    local window = player.gui.screen.add({ type = "frame", name = WINDOW_NAME, direction = "vertical" })
    if state.location then
        window.location = state.location
    else
        window.auto_center = true
    end

    build_titlebar(window)

    local refs = { window = window }
    local body = window.add({ type = "flow", style = "inset_frame_container_horizontal_flow" })
    build_network_panel(body, refs)
    build_contents_panel(body, refs, state)
    build_detail_panel(body, refs)
    return refs
end

-- ========================================================================
-- Updates
-- ========================================================================

-- Keeps exactly `count` children, reusing existing ones so scroll position survives refreshes.
local function sync_children(parent, count, create)
    local children = parent.children
    for i = #children, count + 1, -1 do children[i].destroy() end
    for _ = #children + 1, count do create(parent) end
    return parent.children
end

local function update_surfaces(refs, state, groups, player)
    local options = {}
    for _, group in pairs(groups) do options[#options + 1] = group.surface end

    local selected = 1
    if not state.all_surfaces then
        for index, surface in pairs(options) do
            if surface.name == state.surface_name then selected = index + 1 end
        end
        if selected == 1 then
            -- Keep the chosen surface visible even when it has no networks yet.
            local surface = game.surfaces[state.surface_name] or player.surface
            state.surface_name = surface.name
            options[#options + 1] = surface
            selected = #options + 1
        end
    end

    local items = { { "logistic-ledger.all-surfaces" } }
    state.surface_options = {}
    for index, surface in pairs(options) do
        items[index + 1] = ledger.surface_label(surface)
        state.surface_options[index] = surface.name
    end

    refs.surface_dropdown.items = items
    refs.surface_dropdown.selected_index = selected
end

local function update_network_list(refs, state, groups)
    local rows = { { caption = { "logistic-ledger.all-networks" } } }

    for _, group in pairs(groups) do
        if state.all_surfaces or group.surface.name == state.surface_name then
            for _, network in pairs(group.networks) do
                local label = ledger.network_label(network)
                rows[#rows + 1] = {
                    network = network,
                    caption = state.all_surfaces
                        and { "logistic-ledger.network-on-surface", label, ledger.surface_label(group.surface) }
                        or label
                }
            end
        end
    end

    local buttons = sync_children(refs.network_list, #rows, function(parent)
        parent.add({ type = "button", style = "logistic_ledger_network_button" })
    end)

    for index, row in pairs(rows) do
        local button = buttons[index]
        local network = row.network
        button.caption = row.caption
        button.toggled = (network and network.network_id) == state.network_id
        button.tags = { ll_click = "select_network", network_id = network and network.network_id }
        button.tooltip = network
            and { "logistic-ledger.network-tooltip", #network.cells, network.all_logistic_robots, network.all_construction_robots }
            or ""
    end
end

local function update_header(refs, state, networks)
    local single = state.network_id ~= nil
    if single then
        refs.scope_label.caption = ledger.network_label(networks[1])
    elseif state.all_surfaces then
        refs.scope_label.caption = { "logistic-ledger.scope-all" }
    else
        refs.scope_label.caption = { "logistic-ledger.scope-surface", ledger.surface_label(game.surfaces[state.surface_name]) }
    end

    local renaming = single and state.renaming == true
    refs.scope_label.visible = not renaming
    refs.rename_button.visible = single and not renaming
    refs.rename_field.visible = renaming
end

local function update_summary(refs, summary)
    local used = summary.storage_slots - summary.storage_free
    local fill = summary.storage_slots > 0 and used / summary.storage_slots or 0

    refs.stat_roboports.caption = { "logistic-ledger.stat-roboports", util.format_number(summary.roboports) }
    refs.stat_logistic.caption = {
        "logistic-ledger.stat-logistic",
        util.format_number(summary.logistic_available),
        util.format_number(summary.logistic_total)
    }
    refs.stat_construction.caption = {
        "logistic-ledger.stat-construction",
        util.format_number(summary.construction_available),
        util.format_number(summary.construction_total)
    }
    refs.stat_storage.caption = { "logistic-ledger.stat-storage", math.floor(fill * 100 + 0.5) }
    refs.stat_storage.tooltip = {
        "logistic-ledger.stat-storage-tooltip",
        util.format_number(summary.storage_chests),
        util.format_number(used),
        util.format_number(summary.storage_slots)
    }
    refs.storage_bar.value = fill
end

local function slot_tooltip(entry)
    local tooltip = {
        "",
        "[font=default-semibold]",
        prototypes.item[entry.name].localised_name,
        "[/font]\n",
        { "logistic-ledger.slot-total", util.format_number(entry.count) }
    }

    if table_size(entry.qualities) > 1 then
        for _, quality in pairs(ledger.sorted_qualities(entry.qualities)) do
            tooltip[#tooltip + 1] = {
                "logistic-ledger.slot-quality",
                quality,
                prototypes.quality[quality].localised_name,
                util.format_number(entry.qualities[quality])
            }
        end
    end

    return tooltip
end

local function is_selected(state, entry)
    return entry.name == state.item_name and (not entry.quality or not state.quality_filter or entry.quality == state.quality_filter)
end

local function update_grid(refs, state, entries)
    local slots = sync_children(refs.grid, #entries, function(parent)
        parent.add({ type = "sprite-button", style = "slot_button" })
    end)

    for index, entry in pairs(entries) do
        local slot = slots[index]
        slot.sprite = "item/" .. entry.name
        slot.number = entry.count
        slot.quality = entry.quality
        slot.style = is_selected(state, entry) and "yellow_slot_button" or "slot_button"
        slot.tooltip = slot_tooltip(entry)
        slot.tags = { ll_click = "select_item", name = entry.name, quality = entry.quality }
    end

    refs.empty_label.visible = #entries == 0
end

local function update_detail(refs, state, networks, contents)
    refs.detail.clear()
    state.holders = nil

    local name = state.item_name
    local item = name and prototypes.item[name]
    if not item then
        refs.detail_title.caption = { "logistic-ledger.detail-title" }
        detail.render_empty(refs.detail)
        return
    end

    refs.detail_title.caption = { "", "[item=" .. name .. "] ", item.localised_name }

    local filter = state.quality_filter
    local qualities = util.table.deepcopy(contents[name] or {})
    if filter and not qualities[filter] then qualities[filter] = 0 end
    if next(qualities) == nil then qualities.normal = 0 end

    local scoped = {}
    for quality, count in pairs(qualities) do
        if not filter or quality == filter then scoped[quality] = count end
    end

    state.holders = detail.render(refs.detail, {
        qualities = qualities,
        quality_filter = filter,
        supply = ledger.supply(networks, name, scoped),
        in_transit = ledger.in_transit(networks, name),
        holders = ledger.holders(networks, name, scoped, HOLDER_LIMIT),
        network_totals = #networks > 1 and ledger.network_totals(networks, name, scoped) or nil
    })
end

local function update_contents(player, state)
    local refs = state.refs
    local groups = ledger.surfaces(player.force, include_personal(player))
    local networks = scope_networks(state, groups)
    local contents = ledger.contents(networks)
    update_grid(refs, state, ledger.entries(contents, state.split_qualities, state.search, state.sort))
    return groups, networks, contents
end

local function scroll_to_selection(state)
    for _, slot in pairs(state.refs.grid.children) do
        if slot.style.name == "yellow_slot_button" then
            state.refs.grid_scroll.scroll_to_element(slot)
            return
        end
    end
end

-- ========================================================================
-- Public API
-- ========================================================================

function gui.refresh(player)
    local state = get_state(player)
    if not is_open(state) then return end

    local refs = state.refs
    local groups, networks, contents = update_contents(player, state)
    update_surfaces(refs, state, groups, player)
    update_network_list(refs, state, groups)
    update_header(refs, state, networks)
    update_summary(refs, ledger.summary(networks))
    update_detail(refs, state, networks, contents)
    state.refreshed_at = game.tick
end

function gui.open(player)
    local state = get_state(player)
    if is_open(state) then return end

    if not state.surface_name then state.surface_name = player.surface.name end
    state.renaming = nil
    state.refs = build_window(player, state)
    player.opened = state.refs.window
    player.set_shortcut_toggled(SHORTCUT_NAME, true)
    gui.refresh(player)
end

function gui.close(player)
    local state = get_state(player)
    if is_open(state) then
        state.location = state.refs.window.location
        state.refs.window.destroy()
    end

    state.refs = nil
    state.holders = nil
    player.set_shortcut_toggled(SHORTCUT_NAME, false)
end

function gui.toggle(player)
    if is_open(get_state(player)) then
        gui.close(player)
    else
        gui.open(player)
    end
end

-- Opens the ledger on an item. A fresh window scopes to the network under the cursor.
function gui.focus_item(player, name, quality, position)
    local state = get_state(player)
    state.item_name = name
    state.quality_filter = state.split_qualities and quality or nil

    if is_open(state) then
        gui.refresh(player)
    else
        local network = player.surface.find_logistic_network_by_position(position, player.force)
        state.all_surfaces = false
        state.surface_name = player.surface.name
        state.network_id = network and network.network_id
        gui.open(player)
    end

    scroll_to_selection(state)
end

function gui.on_closed(player)
    if get_state(player).locating then return end
    gui.close(player)
end

function gui.on_tick(tick)
    for index, state in pairs(storage.players) do
        if is_open(state) then
            local player = game.get_player(index)
            local interval = player.mod_settings["logistic-ledger-refresh-interval"].value * 60
            if interval > 0 and not state.renaming and tick - state.refreshed_at >= interval then
                gui.refresh(player)
            end
        end
    end
end

function gui.update_button(player)
    if player.mod_settings["logistic-ledger-show-button"].value then
        local flow = mod_gui.get_button_flow(player)
        if not flow[BUTTON_NAME] then
            flow.add({
                type = "sprite-button",
                name = BUTTON_NAME,
                style = mod_gui.button_style,
                sprite = "item/logistic-robot",
                tooltip = { "logistic-ledger.button-tooltip" },
                tags = { ll_click = "toggle" }
            })
        end
        return
    end

    -- Avoid mod_gui.get_button_flow here: it creates the shared top frame when it is missing.
    local top = player.gui.top
    local flow = top.mod_gui_button_flow or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
    if flow and flow[BUTTON_NAME] then flow[BUTTON_NAME].destroy() end
end

function gui.reset(player)
    gui.close(player)
    gui.update_button(player)
end

function gui.is_window(element)
    return element ~= nil and element.valid and element.name == WINDOW_NAME
end

-- ========================================================================
-- Event Handlers
-- ========================================================================

local handlers = {}

function handlers.toggle(player)
    gui.toggle(player)
end

function handlers.close(player)
    gui.close(player)
end

function handlers.refresh(player)
    gui.refresh(player)
end

function handlers.select_surface(player, state, element)
    local index = element.selected_index
    state.all_surfaces = index == 1
    if index > 1 then state.surface_name = state.surface_options[index - 1] end
    state.network_id = nil
    gui.refresh(player)
end

function handlers.select_network(player, state, element)
    state.network_id = element.tags.network_id
    state.renaming = nil
    gui.refresh(player)
end

function handlers.select_item(player, state, element)
    local tags = element.tags
    if tags.name == state.item_name and (not state.split_qualities or tags.quality == state.quality_filter) then
        state.item_name = nil
        state.quality_filter = nil
    else
        state.item_name = tags.name
        state.quality_filter = state.split_qualities and tags.quality or nil
    end
    gui.refresh(player)
end

function handlers.select_quality(player, state, element)
    state.quality_filter = element.tags.quality
    gui.refresh(player)
end

function handlers.toggle_qualities(player, state, element)
    state.split_qualities = not state.split_qualities
    state.quality_filter = nil
    element.toggled = state.split_qualities
    gui.refresh(player)
end

function handlers.select_sort(player, state, element)
    state.sort = element.selected_index == 1 and "count" or "order"
    update_contents(player, state)
end

function handlers.search(player, state, element)
    state.search = element.text:lower()
    update_contents(player, state)
end

function handlers.start_rename(player, state)
    local network = scope_networks(state, ledger.surfaces(player.force, include_personal(player)))[1]
    if not (state.network_id and network) then return end

    state.renaming = true
    state.refs.rename_field.text = network.custom_name or ""
    gui.refresh(player)
    state.refs.rename_field.focus()
    state.refs.rename_field.select_all()
end

function handlers.confirm_rename(player, state, element)
    local network = scope_networks(state, ledger.surfaces(player.force, include_personal(player)))[1]
    if state.network_id and network then
        network.custom_name = element.text ~= "" and element.text or nil
    end
    state.renaming = nil
    gui.refresh(player)
end

function handlers.locate(player, state, element)
    local entity = state.holders and state.holders[element.tags.index]
    if not (entity and entity.valid) then return end

    -- Entering remote view closes opened GUIs; keep the ledger open across the switch.
    state.locating = true
    player.centered_on = entity
    state.locating = nil
    if is_open(state) then player.opened = state.refs.window end
end

-- Routes a GUI event to the handler named in the element's tag for that event kind.
function gui.handle(event, tag)
    local element = event.element
    if not (element and element.valid) then return end

    local handler = handlers[element.tags[tag]]
    if not handler then return end

    local player = game.get_player(event.player_index)
    handler(player, get_state(player), element, event)
end

return gui
