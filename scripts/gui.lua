local mod_gui = require("mod-gui")
local util = require("util")
local ledger = require("scripts.ledger")
local state = require("scripts.state")
local detail = require("scripts.detail")
local translations = require("scripts.translations")

-- The full ledger window: networks on the left, item grid in the middle, item detail on the right.
local gui = {}

local WINDOW_NAME = "logistic_ledger_window"
local BUTTON_NAME = "logistic_ledger_button"
local SHORTCUT_NAME = "logistic-ledger-toggle"
local GRID_COLUMNS = 10
local GRID_ROWS = 10

local function quality_enabled()
    local visible = 0
    for _, quality in pairs(prototypes.quality) do
        if not quality.hidden then visible = visible + 1 end
    end
    return visible > 1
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

local function build_contents_panel(body, refs, context)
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
        text = context.search,
        tooltip = { "logistic-ledger.search-tooltip" },
        tags = { ll_text = "search" }
    })
    refs.search_field.style.width = 120
    header.add({
        type = "drop-down",
        items = { { "logistic-ledger.sort-count" }, { "logistic-ledger.sort-order" } },
        selected_index = context.sort == "count" and 1 or 2,
        tooltip = { "logistic-ledger.sort-tooltip" },
        tags = { ll_select = "select_sort" }
    }).style.width = 110
    header.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/any_quality",
        toggled = context.split_qualities,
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

    refs.issues = content.add({ type = "label" })
    refs.issues.style.font_color = { 1, 0.6, 0.3 }
    refs.issues.style.single_line = false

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
    panel.style.width = 380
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

local function build_window(player, context)
    local window = player.gui.screen.add({ type = "frame", name = WINDOW_NAME, direction = "vertical" })
    if context.location then
        window.location = context.location
    else
        window.auto_center = true
    end

    build_titlebar(window)

    local refs = { window = window }
    local body = window.add({ type = "flow", style = "inset_frame_container_horizontal_flow" })
    build_network_panel(body, refs)
    build_contents_panel(body, refs, context)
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

local function issues_caption(issues)
    local caption = { "" }
    for index, issue in pairs(issues) do
        if index > 1 then caption[#caption + 1] = "\n" end
        caption[#caption + 1] = { "logistic-ledger.issue-" .. issue }
    end
    return caption
end

local function update_network_list(refs, context, groups, summaries)
    local rows = { { caption = { "logistic-ledger.all-networks" } } }

    for _, group in pairs(groups) do
        if context.all_surfaces or group.surface.name == context.surface_name then
            for _, network in pairs(group.networks) do
                local label = ledger.network_label(network)
                if context.all_surfaces then
                    label = { "logistic-ledger.network-on-surface", label, ledger.surface_label(group.surface) }
                end
                rows[#rows + 1] = { network = network, caption = label }
            end
        end
    end

    local buttons = sync_children(refs.network_list, #rows, function(parent)
        parent.add({ type = "button", style = "logistic_ledger_network_button" })
    end)

    for index, row in pairs(rows) do
        local button = buttons[index]
        local network = row.network
        local tooltip, caption = "", row.caption

        if network then
            local summary = summaries[network.network_id]
            local issues = ledger.is_personal(network) and {} or ledger.issues(summary)
            tooltip = { "logistic-ledger.network-tooltip", summary.roboports, summary.logistic_total, summary.construction_total }
            if #issues > 0 then
                caption = { "", "[img=utility/warning_icon] ", caption }
                tooltip = { "", tooltip, "\n\n", issues_caption(issues) }
            end
        end

        button.caption = caption
        button.tooltip = tooltip
        button.toggled = (network and network.network_id) == context.network_id
        button.tags = { ll_click = "select_network", ctx = "main", network_id = network and network.network_id }
    end
end

local function update_header(refs, context, networks)
    local single = context.network_id ~= nil
    local renaming = single and context.renaming == true

    refs.scope_label.caption = state.scope_label(context, networks)
    refs.scope_label.visible = not renaming
    refs.rename_button.visible = single and not renaming
    refs.rename_field.visible = renaming
end

local function update_summary(refs, summary)
    local slots = summary.storage_slots or 0
    local used = slots - (summary.storage_free or 0)
    local fill = slots > 0 and used / slots or 0
    local number = function(key) return util.format_number(summary[key] or 0) end

    refs.stat_roboports.caption = { "logistic-ledger.stat-roboports", number("roboports") }
    refs.stat_logistic.caption = { "logistic-ledger.stat-logistic", number("logistic_available"), number("logistic_total") }
    refs.stat_construction.caption = { "logistic-ledger.stat-construction", number("construction_available"), number("construction_total") }
    refs.stat_storage.caption = { "logistic-ledger.stat-storage", math.floor(fill * 100 + 0.5) }
    refs.stat_storage.tooltip = { "logistic-ledger.stat-storage-tooltip", number("storage_chests"), util.format_number(used), util.format_number(slots) }
    refs.storage_bar.value = fill

    local issues = next(summary) and ledger.issues(summary) or {}
    refs.issues.caption = issues_caption(issues)
    refs.issues.visible = #issues > 0
end

local function slot_tooltip(entry)
    local tooltip = {
        "",
        "[font=default-semibold]",
        prototypes.item[entry.name].localised_name,
        "[/font]\n",
        { "logistic-ledger.slot-total", util.format_number(entry.count) }
    }

    -- LocalisedStrings take at most 20 parameters, which caps the quality lines for heavily modded qualities.
    if table_size(entry.qualities) > 1 then
        for index, quality in pairs(ledger.sorted_qualities(entry.qualities)) do
            if index > 14 then break end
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

local function is_selected(context, entry)
    return entry.name == context.item_name
        and (not entry.quality or not context.quality_filter or entry.quality == context.quality_filter)
end

local function update_grid(player, context, networks)
    local refs = context.refs
    local matches = translations.matcher(player, context.search)
    local entries = ledger.entries(ledger.contents(networks), context.split_qualities, matches, context.sort)

    local slots = sync_children(refs.grid, #entries, function(parent)
        parent.add({ type = "sprite-button", style = "slot_button" })
    end)

    for index, entry in pairs(entries) do
        local slot = slots[index]
        slot.sprite = "item/" .. entry.name
        slot.number = entry.count
        slot.quality = entry.quality
        slot.style = is_selected(context, entry) and "yellow_slot_button" or "slot_button"
        slot.tooltip = slot_tooltip(entry)
        slot.tags = { ll_click = "select_item", name = entry.name, quality = entry.quality }
    end

    refs.empty_label.visible = #entries == 0
end

local function refresh_grid(player, context)
    local _, networks = state.resolve(player, context)
    update_grid(player, context, networks)
end

local function scroll_to_selection(refs)
    for _, slot in pairs(refs.grid.children) do
        if slot.style.name == "yellow_slot_button" then
            refs.grid_scroll.scroll_to_element(slot)
            return
        end
    end
end

-- ========================================================================
-- Public API
-- ========================================================================

function gui.refresh(player, auto)
    local context = state.get(player).main
    if not state.is_open(context) then return end

    local refs = context.refs
    local groups, networks = state.resolve(player, context)

    local summaries, in_scope = {}, {}
    for _, group in pairs(groups) do
        if context.all_surfaces or group.surface.name == context.surface_name then
            for _, network in pairs(group.networks) do
                summaries[network.network_id] = ledger.network_summary(network)
            end
        end
    end
    for _, network in pairs(networks) do in_scope[#in_scope + 1] = summaries[network.network_id] end

    local items, selected = state.surface_choices(player, context, groups)
    state.set_dropdown(refs.surface_dropdown, items, selected, table.concat(context.surface_options, "|"))

    update_network_list(refs, context, groups, summaries)
    update_header(refs, context, networks)
    update_summary(refs, ledger.merge_summaries(in_scope))
    update_grid(player, context, networks)

    refs.detail_title.caption = detail.title(context)
    detail.update(player, "main", context, networks, refs.detail, auto)
    context.refreshed_at = game.tick
end

function gui.open(player, item_name, quality, scope)
    local context = state.get(player).main
    if item_name then
        context.item_name = item_name
        context.quality_filter = quality
    end
    if scope then
        context.all_surfaces = scope.all_surfaces
        context.surface_name = scope.surface_name
        context.network_id = scope.network_id
    end

    if state.is_open(context) then
        gui.refresh(player)
    else
        if not context.surface_name then context.surface_name = player.surface.name end
        context.renaming = nil
        context.refs = build_window(player, context)
        player.opened = context.refs.window
        player.set_shortcut_toggled(SHORTCUT_NAME, true)
        gui.refresh(player)
    end

    if item_name then scroll_to_selection(context.refs) end
end

function gui.close(player)
    local context = state.get(player).main
    if state.is_open(context) then
        context.location = context.refs.window.location
        context.refs.window.destroy()
    end

    context.refs = nil
    context.holders = nil
    player.set_shortcut_toggled(SHORTCUT_NAME, false)
end

function gui.toggle(player)
    if state.is_open(state.get(player).main) then
        gui.close(player)
    else
        gui.open(player)
    end
end

function gui.on_closed(player)
    if state.get(player).locating then return end
    gui.close(player)
end

function gui.on_tick(tick)
    for index, player_data in pairs(storage.players) do
        local context = player_data.main
        if context and state.is_open(context) then
            local player = game.get_player(index)
            local interval = player.mod_settings["logistic-ledger-refresh-interval"].value * 60
            local renaming = context.renaming and context.network_id
            if interval > 0 and not renaming and tick - context.refreshed_at >= interval then
                gui.refresh(player, true)
            end
        end
    end
end

-- GUI Unifyer only restyles buttons of mods it knows, so follow its chosen style to sit in with them.
local function button_style(player)
    if script.active_mods["GUI_Unifyer"] then
        return player.mod_settings["gu_button_style_setting"].value
    end
    return "slot_button"
end

function gui.update_button(player)
    if player.mod_settings["logistic-ledger-show-button"].value then
        local flow = mod_gui.get_button_flow(player)
        local button = flow[BUTTON_NAME] or flow.add({
            type = "sprite-button",
            name = BUTTON_NAME,
            tooltip = { "logistic-ledger.button-tooltip" },
            tags = { ll_click = "toggle" }
        })
        button.sprite = "logistic-ledger-icon"
        button.style = button_style(player)
        return
    end

    -- Avoid mod_gui.get_button_flow here: it creates the shared top frame when it is missing.
    local top = player.gui.top
    local flow = top.mod_gui_button_flow or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
    if flow and flow[BUTTON_NAME] then flow[BUTTON_NAME].destroy() end
end

function gui.reset(player)
    gui.close(player)
    local leftover = player.gui.screen[WINDOW_NAME]
    if leftover then leftover.destroy() end
    gui.update_button(player)
end

function gui.is_window(element)
    return element ~= nil and element.valid and element.name == WINDOW_NAME
end

state.register_refresher("main", gui.refresh)

-- ========================================================================
-- Event Handlers
-- ========================================================================

gui.handlers = {}

function gui.handlers.toggle(player)
    gui.toggle(player)
end

function gui.handlers.close(player)
    gui.close(player)
end

function gui.handlers.refresh(player)
    gui.refresh(player)
end

function gui.handlers.select_surface(player, player_data, element)
    state.select_surface(player_data.main, element.selected_index)
    gui.refresh(player)
end

function gui.handlers.select_item(player, player_data, element)
    local context = player_data.main
    local tags = element.tags
    if tags.name == context.item_name and (not context.split_qualities or tags.quality == context.quality_filter) then
        context.item_name = nil
        context.quality_filter = nil
    else
        context.item_name = tags.name
        context.quality_filter = context.split_qualities and tags.quality or nil
    end
    gui.refresh(player)
end

function gui.handlers.toggle_qualities(player, player_data, element)
    local context = player_data.main
    context.split_qualities = not context.split_qualities
    context.quality_filter = nil
    element.toggled = context.split_qualities
    gui.refresh(player)
end

function gui.handlers.select_sort(player, player_data, element)
    local context = player_data.main
    context.sort = element.selected_index == 1 and "count" or "order"
    refresh_grid(player, context)
end

function gui.handlers.search(player, player_data, element)
    local context = player_data.main
    context.search = helpers.multilingual_to_lower(element.text)
    refresh_grid(player, context)
end

function gui.handlers.start_rename(player, player_data)
    local context = player_data.main
    local _, networks = state.resolve(player, context)
    if not context.network_id then return end

    context.renaming = true
    context.refs.rename_field.text = networks[1].custom_name or ""
    gui.refresh(player)
    context.refs.rename_field.focus()
    context.refs.rename_field.select_all()
end

function gui.handlers.confirm_rename(player, player_data, element)
    local context = player_data.main
    local _, networks = state.resolve(player, context)
    if context.network_id then
        networks[1].custom_name = element.text ~= "" and element.text or nil
    end
    context.renaming = nil
    gui.refresh(player)
end

return gui
