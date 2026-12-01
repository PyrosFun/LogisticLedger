local util = require("util")
local ledger = require("scripts.ledger")
local rail = require("scripts.rail")
local state = require("scripts.state")
local watchlist = require("scripts.watchlist")
local highlight = require("scripts.highlight")

-- The item breakdown panel shared by the ledger window and the inspector.
local detail = {}

local HOLDER_LIMIT = 8
local WATCH_MODES = { "total", "storage", "passive-provider", "buffer", "active-provider" }
local RED = { 1, 0.35, 0.35 }

local mode_sprites = {
    ["storage"] = "entity/storage-chest",
    ["passive-provider"] = "entity/passive-provider-chest",
    ["buffer"] = "entity/buffer-chest",
    ["active-provider"] = "entity/active-provider-chest"
}

local function sum(by_quality, filter)
    local total = 0
    for quality, count in pairs(by_quality) do
        if not filter or quality == filter then total = total + count end
    end
    return total
end

local function highlight_key(context_name, context)
    return table.concat({ context_name, context.item_name, context.quality_filter or "*" }, "/")
end

-- ========================================================================
-- Building Blocks
-- ========================================================================

local function add_heading(container, caption)
    local heading = container.add({ type = "label", style = "caption_label", caption = caption })
    heading.style.top_margin = 8
end

local function add_count_label(parent, count, color)
    local label = parent.add({ type = "label", style = "logistic_ledger_count_label", caption = util.format_number(count) })
    if color then label.style.font_color = color end
    return label
end

local function add_share_row(table_element, sprite, caption, count, total, tooltip)
    table_element.add({ type = "sprite", sprite = sprite, resize_to_sprite = false, tooltip = tooltip }).style.size = 24
    table_element.add({ type = "label", caption = caption, tooltip = tooltip })
    table_element.add({ type = "progressbar", style = "logistic_ledger_share_bar", value = total > 0 and count / total or 0 })
    add_count_label(table_element, count)
end

local function add_value_rows(container, rows)
    local value_table = container.add({ type = "table", column_count = 2 })
    value_table.style.horizontal_spacing = 8
    value_table.style.column_alignments[2] = "right"
    for _, row in pairs(rows) do
        local label = value_table.add({ type = "label", caption = row.caption, tooltip = row.tooltip })
        label.style.horizontally_stretchable = true
        add_count_label(value_table, row.count, row.color)
    end
end

local function add_locate_button(parent, context_name, context, entity)
    context.holders[#context.holders + 1] = entity
    parent.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/gps_map_icon",
        tooltip = { "logistic-ledger.locate" },
        tags = { ll_click = "locate", ctx = context_name, index = #context.holders }
    })
end

-- ========================================================================
-- Sections
-- ========================================================================

local function render_quality_selector(container, context_name, view)
    local qualities = ledger.sorted_qualities(view.qualities)
    if #qualities <= 1 then return end

    local selector = container.add({ type = "flow", direction = "horizontal" })
    selector.style.horizontal_spacing = 4
    selector.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/any_quality",
        toggled = view.quality_filter == nil,
        tooltip = { "logistic-ledger.quality-all" },
        tags = { ll_click = "select_quality", ctx = context_name }
    })
    for _, quality in pairs(qualities) do
        selector.add({
            type = "sprite-button",
            style = "tool_button",
            sprite = "quality/" .. quality,
            toggled = view.quality_filter == quality,
            tooltip = { "", prototypes.quality[quality].localised_name, ": ", util.format_number(view.qualities[quality]) },
            tags = { ll_click = "select_quality", ctx = context_name, quality = quality }
        })
    end
end

local function render_actions(container, context_name, view)
    local row = container.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.add({ type = "empty-widget" }).style.horizontally_stretchable = true
    row.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/search",
        toggled = view.highlighted,
        tooltip = { "logistic-ledger.highlight" },
        tags = { ll_click = "toggle_highlight", ctx = context_name }
    })
    row.add({
        type = "sprite-button",
        style = "tool_button",
        sprite = "utility/pin_center",
        toggled = view.pin ~= nil,
        tooltip = { view.pin and "logistic-ledger.unpin" or "logistic-ledger.pin" },
        tags = { ll_click = "toggle_pin", ctx = context_name }
    })
end

local function render_pin(container, context_name, pin)
    local row = container.add({ type = "flow", direction = "horizontal" })
    row.style.vertical_align = "center"
    row.style.horizontal_spacing = 8

    local modes, selected = {}, 1
    for index, mode in pairs(WATCH_MODES) do
        modes[index] = { "logistic-ledger.watch-" .. mode }
        if mode == pin.mode then selected = index end
    end

    row.add({ type = "label", caption = { "logistic-ledger.watch" } })
    row.add({ type = "drop-down", items = modes, selected_index = selected, tags = { ll_select = "pin_mode", ctx = context_name } }).style.width = 130
    row.add({ type = "label", caption = { "logistic-ledger.alert-below" }, tooltip = { "logistic-ledger.alert-below-tooltip" } })
    row.add({
        type = "textfield",
        text = pin.threshold and tostring(pin.threshold) or "",
        numeric = true,
        allow_decimal = false,
        allow_negative = false,
        lose_focus_on_confirm = true,
        tooltip = { "logistic-ledger.alert-below-tooltip" },
        tags = { ll_text = "pin_threshold", ll_confirm = "pin_threshold_confirm", ctx = context_name }
    }).style.width = 70
end

local function render_total(container, view)
    container.add({ type = "label", style = "heading_2_label", caption = { "logistic-ledger.total", util.format_number(view.total) } })
    if view.pin then
        container.add({ type = "label", style = "grey_label", caption = watchlist.trend_caption(view.pin) })
    end
end

local function render_supply(container, view)
    add_heading(container, { "logistic-ledger.heading-supply" })
    local supply_table = container.add({ type = "table", column_count = 4 })
    supply_table.style.horizontal_spacing = 8
    supply_table.style.vertical_spacing = 4

    for _, mode in pairs(ledger.supply_modes) do
        local count = 0
        for _, counts in pairs(view.supply) do count = count + counts[mode] end
        add_share_row(supply_table, mode_sprites[mode], { "logistic-ledger.mode-" .. mode }, count, view.total,
            { "logistic-ledger.mode-" .. mode .. "-tooltip" })
    end

    local transit = sum(view.in_transit, view.quality_filter)
    if transit > 0 then
        add_share_row(supply_table, "item/logistic-robot", { "logistic-ledger.in-transit" }, transit, view.total + transit,
            { "logistic-ledger.in-transit-tooltip" })
    end
end

local function render_demand(container, demand)
    if demand.requested == 0 then return end

    add_heading(container, { "logistic-ledger.heading-demand", demand.requesters })
    add_value_rows(container, {
        { caption = { "logistic-ledger.demand-requested" }, count = demand.requested },
        { caption = { "logistic-ledger.demand-contained" }, count = demand.contained },
        { caption = { "logistic-ledger.demand-incoming" }, count = demand.incoming },
        {
            caption = { "logistic-ledger.demand-missing" },
            tooltip = { "logistic-ledger.demand-missing-tooltip" },
            count = demand.missing,
            color = demand.missing > 0 and RED or nil
        }
    })
end

local function render_rail(container, context_name, context, rail_view)
    add_heading(container, { "logistic-ledger.heading-rail" })
    if not rail_view then
        container.add({ type = "label", style = "grey_label", caption = { "logistic-ledger.rail-unavailable" } })
        return
    end

    add_value_rows(container, {
        { caption = { "logistic-ledger.rail-provided" }, tooltip = { "logistic-ledger.rail-provided-tooltip" }, count = rail_view.provided },
        { caption = { "logistic-ledger.rail-requested" }, tooltip = { "logistic-ledger.rail-requested-tooltip" }, count = rail_view.requested },
        { caption = { "logistic-ledger.rail-in-trains" }, tooltip = { "logistic-ledger.rail-in-trains-tooltip" }, count = rail_view.in_trains }
    })

    if #rail_view.stations == 0 then return end
    local station_table = container.add({ type = "table", column_count = 4 })
    station_table.style.horizontal_spacing = 8
    station_table.style.top_margin = 4
    for _, station in pairs(rail_view.stations) do
        station_table.add({ type = "sprite", sprite = "entity/train-stop", resize_to_sprite = false }).style.size = 24
        station_table.add({ type = "label", caption = station.entity.backer_name }).style.horizontally_squashable = true
        if station.provided > 0 then
            add_count_label(station_table, station.provided)
        else
            add_count_label(station_table, -station.requested, RED)
        end
        add_locate_button(station_table, context_name, context, station.entity)
    end
end

local function render_holders(container, context_name, context, holders)
    if #holders == 0 then return end

    add_heading(container, { "logistic-ledger.heading-holders" })
    local holder_table = container.add({ type = "table", column_count = 4 })
    holder_table.style.horizontal_spacing = 8
    holder_table.style.vertical_spacing = 2

    for _, holder in pairs(holders) do
        local quality_icon = holder.quality ~= "normal" and "[quality=" .. holder.quality .. "] " or ""
        holder_table.add({ type = "sprite", sprite = mode_sprites[holder.mode], resize_to_sprite = false }).style.size = 24
        holder_table.add({
            type = "label",
            caption = { "", quality_icon, holder.entity.localised_name },
            tooltip = { "logistic-ledger.mode-" .. holder.mode }
        }).style.horizontally_squashable = true
        add_count_label(holder_table, holder.count)
        add_locate_button(holder_table, context_name, context, holder.entity)
    end
end

local function render_compare(container, context_name, rows)
    if #rows < 2 then return end

    add_heading(container, { "logistic-ledger.heading-networks" })
    local compare_table = container.add({ type = "table", column_count = 6 })
    compare_table.style.horizontal_spacing = 6
    compare_table.style.vertical_spacing = 2
    for column = 2, 6 do compare_table.style.column_alignments[column] = "right" end

    compare_table.add({ type = "empty-widget" })
    for _, mode in pairs(ledger.supply_modes) do
        compare_table.add({ type = "sprite", sprite = mode_sprites[mode], resize_to_sprite = false, tooltip = { "logistic-ledger.mode-" .. mode } }).style.size = 20
    end
    compare_table.add({ type = "label", style = "caption_label", caption = { "logistic-ledger.compare-total" } })

    for _, row in pairs(rows) do
        local button = compare_table.add({
            type = "button",
            style = "logistic_ledger_network_button",
            caption = ledger.network_label(row.network),
            tags = { ll_click = "select_network", ctx = context_name, network_id = row.network.network_id }
        })
        button.style.maximal_width = 110
        for _, mode in pairs(ledger.supply_modes) do
            compare_table.add({ type = "label", caption = util.format_number(row.counts[mode], true) })
        end
        compare_table.add({ type = "label", style = "bold_label", caption = util.format_number(row.total, true) })
    end
end

-- ========================================================================
-- Public API
-- ========================================================================

function detail.title(context)
    local item = context.item_name and prototypes.item[context.item_name]
    if not item then return { "logistic-ledger.detail-title" } end
    return { "", "[item=" .. context.item_name .. "] ", item.localised_name }
end

-- Draws the panel for the context's selected item. Auto refreshes only redraw the figures, never the controls,
-- so open dropdowns and the threshold field keep their state while the numbers stay live.
function detail.update(player, context_name, context, networks, container, auto)
    context.holders = {}

    local name = context.item_name
    if not (name and prototypes.item[name]) then
        container.clear()
        local hint = container.add({ type = "label", style = "grey_label", caption = { "logistic-ledger.detail-hint" } })
        hint.style.single_line = false
        return
    end

    local filter = context.quality_filter
    local qualities = ledger.item_qualities(networks, name)
    if filter and not qualities[filter] then qualities[filter] = 0 end
    if next(qualities) == nil then qualities.normal = 0 end

    local scoped = {}
    for quality, count in pairs(qualities) do
        if not filter or quality == filter then scoped[quality] = count end
    end

    local player_data = state.get(player)
    local view = {
        qualities = qualities,
        quality_filter = filter,
        total = sum(qualities, filter),
        supply = ledger.supply(networks, name, scoped),
        in_transit = ledger.in_transit(networks, name),
        pin = watchlist.find(player_data, name, filter, context),
        highlighted = highlight.is_active(player_data, highlight_key(context_name, context))
    }

    if not (auto and container.controls) then
        container.clear()
        local controls = container.add({ type = "flow", name = "controls", direction = "vertical" })
        controls.style.vertical_spacing = 4
        render_quality_selector(controls, context_name, view)
        render_actions(controls, context_name, view)
        if view.pin then render_pin(controls, context_name, view.pin) end

        local data = container.add({ type = "flow", name = "data", direction = "vertical" })
        data.style.vertical_spacing = 4
    end

    local data = container.data
    data.clear()
    render_total(data, view)
    render_supply(data, view)
    render_demand(data, ledger.demand(networks, name, scoped))
    if rail.available() then
        render_rail(data, context_name, context, rail.item(name, scoped, not context.all_surfaces and context.surface_name or nil))
    end
    render_holders(data, context_name, context, ledger.holders(networks, name, scoped, HOLDER_LIMIT))
    if #networks > 1 then render_compare(data, context_name, ledger.compare(networks, name, scoped)) end
end

-- ========================================================================
-- Event Handlers
-- ========================================================================

detail.handlers = {}

function detail.handlers.select_quality(player, player_data, element)
    local context_name = element.tags.ctx
    player_data[context_name].quality_filter = element.tags.quality
    state.refresh(player, context_name)
end

function detail.handlers.select_network(player, player_data, element)
    local context_name = element.tags.ctx
    local context = player_data[context_name]
    context.network_id = element.tags.network_id
    context.renaming = nil
    state.refresh(player, context_name)
end

function detail.handlers.locate(player, player_data, element)
    local context = player_data[element.tags.ctx]
    local entity = context.holders and context.holders[element.tags.index]
    if not (entity and entity.valid) then return end

    -- Entering remote view closes opened GUIs; keep the window open across the switch.
    player_data.locating = true
    player.centered_on = entity
    player_data.locating = nil
    if state.is_open(context) and player.opened ~= context.refs.window then player.opened = context.refs.window end
end

function detail.handlers.toggle_pin(player, player_data, element)
    local context_name = element.tags.ctx
    local context = player_data[context_name]
    watchlist.toggle(player, context.item_name, context.quality_filter, context)
    state.refresh(player, context_name)
end

function detail.handlers.pin_mode(player, player_data, element)
    local context_name = element.tags.ctx
    local context = player_data[context_name]
    local pin = watchlist.find(player_data, context.item_name, context.quality_filter, context)
    if not pin then return end

    watchlist.set_mode(pin, WATCH_MODES[element.selected_index])
    watchlist.sample_player(player)
    watchlist.update_hud(player)
    state.refresh(player, context_name)
end

function detail.handlers.pin_threshold(_, player_data, element)
    local context = player_data[element.tags.ctx]
    local pin = watchlist.find(player_data, context.item_name, context.quality_filter, context)
    if pin then pin.threshold = tonumber(element.text) end
end

function detail.handlers.pin_threshold_confirm(player, _, element)
    state.refresh(player, element.tags.ctx)
end

function detail.handlers.toggle_highlight(player, player_data, element)
    local context_name = element.tags.ctx
    local context = player_data[context_name]
    local key = highlight_key(context_name, context)

    if highlight.is_active(player_data, key) then
        highlight.clear(player_data)
    else
        local _, networks = state.resolve(player, context)
        local qualities = context.quality_filter and { [context.quality_filter] = true } or prototypes.quality
        local count = highlight.show(player, player_data, networks, context.item_name, qualities, key)
        player.create_local_flying_text({ text = { "logistic-ledger.highlighted", count }, create_at_cursor = true })
    end
    state.refresh(player, context_name)
end

return detail
