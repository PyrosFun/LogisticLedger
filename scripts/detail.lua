local util = require("util")
local ledger = require("scripts.ledger")

local detail = {}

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

local function add_heading(container, caption)
    local heading = container.add({ type = "label", style = "caption_label", caption = caption })
    heading.style.top_margin = 8
end

local function add_count_row(table_element, sprite, caption, count, total, tooltip)
    table_element.add({ type = "sprite", sprite = sprite, resize_to_sprite = false, tooltip = tooltip }).style.size = 24
    table_element.add({ type = "label", caption = caption, tooltip = tooltip })
    table_element.add({ type = "progressbar", style = "logistic_ledger_share_bar", value = total > 0 and count / total or 0 })
    table_element.add({ type = "label", style = "logistic_ledger_count_label", caption = util.format_number(count) })
end

-- ========================================================================
-- Public API
-- ========================================================================

function detail.render_empty(container)
    local hint = container.add({ type = "label", style = "grey_label", caption = { "logistic-ledger.detail-hint" } })
    hint.style.single_line = false
    hint.style.maximal_width = 290
end

-- Draws the item breakdown. Returns the holder entities so locate buttons can refer to them by index.
function detail.render(container, view)
    local filter = view.quality_filter
    local qualities = ledger.sorted_qualities(view.qualities)

    if #qualities > 1 then
        local selector = container.add({ type = "flow", direction = "horizontal" })
        selector.style.horizontal_spacing = 4
        selector.add({
            type = "sprite-button",
            style = "tool_button",
            sprite = "utility/any_quality",
            toggled = filter == nil,
            tooltip = { "logistic-ledger.quality-all" },
            tags = { ll_click = "select_quality" }
        })
        for _, quality in pairs(qualities) do
            selector.add({
                type = "sprite-button",
                style = "tool_button",
                sprite = "quality/" .. quality,
                toggled = filter == quality,
                tooltip = { "", prototypes.quality[quality].localised_name, ": ", util.format_number(view.qualities[quality]) },
                tags = { ll_click = "select_quality", quality = quality }
            })
        end
    end

    local total = sum(view.qualities, filter)
    container.add({ type = "label", style = "heading_2_label", caption = { "logistic-ledger.total", util.format_number(total) } })

    add_heading(container, { "logistic-ledger.heading-supply" })
    local supply_table = container.add({ type = "table", column_count = 4 })
    supply_table.style.horizontal_spacing = 8
    supply_table.style.vertical_spacing = 4

    for _, mode in pairs(ledger.supply_modes) do
        local count = 0
        for _, counts in pairs(view.supply) do count = count + counts[mode] end
        add_count_row(supply_table, mode_sprites[mode], { "logistic-ledger.mode-" .. mode }, count, total,
            { "logistic-ledger.mode-" .. mode .. "-tooltip" })
    end

    local transit = sum(view.in_transit, filter)
    if transit > 0 then
        add_count_row(supply_table, "item/logistic-robot", { "logistic-ledger.in-transit" }, transit, total + transit,
            { "logistic-ledger.in-transit-tooltip" })
    end

    local holders = {}
    if #view.holders > 0 then
        add_heading(container, { "logistic-ledger.heading-holders" })
        local holder_table = container.add({ type = "table", column_count = 4 })
        holder_table.style.horizontal_spacing = 8
        holder_table.style.vertical_spacing = 2

        for index, holder in pairs(view.holders) do
            local quality_icon = holder.quality ~= "normal" and "[quality=" .. holder.quality .. "] " or ""
            holders[index] = holder.entity
            holder_table.add({ type = "sprite", sprite = mode_sprites[holder.mode], resize_to_sprite = false }).style.size = 24
            holder_table.add({
                type = "label",
                caption = { "", quality_icon, holder.entity.localised_name },
                tooltip = { "logistic-ledger.mode-" .. holder.mode }
            }).style.horizontally_squashable = true
            holder_table.add({ type = "label", style = "logistic_ledger_count_label", caption = util.format_number(holder.count) })
            holder_table.add({
                type = "sprite-button",
                style = "tool_button",
                sprite = "utility/gps_map_icon",
                tooltip = { "logistic-ledger.locate" },
                tags = { ll_click = "locate", index = index }
            })
        end
    end

    if view.network_totals and #view.network_totals > 1 then
        add_heading(container, { "logistic-ledger.heading-networks" })
        local network_table = container.add({ type = "table", column_count = 2 })
        network_table.style.horizontal_spacing = 8

        for _, entry in pairs(view.network_totals) do
            network_table.add({
                type = "button",
                style = "logistic_ledger_network_button",
                caption = ledger.network_label(entry.network),
                tags = { ll_click = "select_network", network_id = entry.network.network_id }
            })
            network_table.add({ type = "label", style = "logistic_ledger_count_label", caption = util.format_number(entry.count) })
        end
    end

    return holders
end

return detail
