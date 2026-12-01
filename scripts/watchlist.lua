local mod_gui = require("mod-gui")
local util = require("util")
local ledger = require("scripts.ledger")
local state = require("scripts.state")

local watchlist = {}

watchlist.SAMPLE_TICKS = 300

local HUD_NAME = "logistic_ledger_hud"
local SAMPLE_LIMIT = 120
local RATE_WINDOW = 24
local STEADY_RATE = 0.5

-- ========================================================================
-- Pins
-- ========================================================================

local function same_scope(a, b)
    return (a.all_surfaces or false) == (b.all_surfaces or false)
        and (a.all_surfaces or a.surface_name == b.surface_name)
        and a.network_id == b.network_id
end

function watchlist.find(player_data, name, quality, scope)
    for index, pin in pairs(player_data.pins) do
        if pin.name == name and pin.quality == quality and same_scope(pin.scope, scope) then
            return pin, index
        end
    end
end

function watchlist.signal(pin)
    return { type = "item", name = pin.name, quality = pin.quality }
end

-- Filtering by the alert's entity keeps other pins of the same item (in other scopes) alerting.
local function clear_alert(player, pin)
    local entity = pin.alert_entity
    if entity and entity.valid then
        player.remove_alert({ type = defines.alert_type.custom, icon = watchlist.signal(pin), entity = entity })
    end
    pin.alerted = false
    pin.alert_entity = nil
end

function watchlist.toggle(player, name, quality, scope)
    local player_data = state.get(player)
    local pin, index = watchlist.find(player_data, name, quality, scope)

    if pin then
        if pin.alerted then clear_alert(player, pin) end
        table.remove(player_data.pins, index)
    else
        player_data.pins[#player_data.pins + 1] = {
            name = name,
            quality = quality,
            scope = { all_surfaces = scope.all_surfaces, surface_name = scope.surface_name, network_id = scope.network_id },
            mode = "total",
            samples = {}
        }
        watchlist.sample_player(player)
    end

    watchlist.update_hud(player)
end

function watchlist.set_mode(pin, mode)
    pin.mode = mode
    pin.samples = {}
end

-- ========================================================================
-- Trends
-- ========================================================================

-- Least squares slope over the recent samples, in items per minute.
function watchlist.rate(pin)
    local samples = pin.samples
    local count = math.min(#samples, RATE_WINDOW)
    if count < 3 then return nil end

    local first = #samples - count + 1
    local origin = samples[first].tick
    local sum_t, sum_c, sum_tt, sum_tc = 0, 0, 0, 0
    for i = first, #samples do
        local t = (samples[i].tick - origin) / 3600
        local c = samples[i].count
        sum_t, sum_c = sum_t + t, sum_c + c
        sum_tt, sum_tc = sum_tt + t * t, sum_tc + t * c
    end

    local denominator = count * sum_tt - sum_t * sum_t
    if denominator == 0 then return nil end
    return (count * sum_tc - sum_t * sum_c) / denominator
end

local function format_duration(minutes)
    if minutes >= 120 then
        return { "logistic-ledger.duration-hours", math.floor(minutes / 60 + 0.5) }
    elseif minutes >= 1 then
        return { "logistic-ledger.duration-minutes", math.floor(minutes + 0.5) }
    end
    return { "logistic-ledger.duration-under-minute" }
end

function watchlist.trend_caption(pin)
    local rate = watchlist.rate(pin)
    if not rate then return { "logistic-ledger.trend-collecting" } end
    if math.abs(rate) < STEADY_RATE then return { "logistic-ledger.trend-steady" } end

    local formatted = util.format_number(math.floor(math.abs(rate) + 0.5), true)
    if rate > 0 then return { "logistic-ledger.trend-rising", formatted } end
    if (pin.count or 0) <= 0 then return { "logistic-ledger.trend-falling", formatted } end
    return { "logistic-ledger.trend-falling-eta", formatted, format_duration(pin.count / -rate) }
end

-- ========================================================================
-- Sampling and Alerts
-- ========================================================================

local function update_alert(player, pin, networks)
    local below = pin.threshold ~= nil and pin.count < pin.threshold

    if below and not pin.alerted then
        local cell = networks[1] and networks[1].cells[1]
        if cell then
            pin.alert_entity = cell.owner
            player.add_custom_alert(cell.owner, watchlist.signal(pin), {
                "logistic-ledger.alert-low",
                "[item=" .. pin.name .. "]",
                prototypes.item[pin.name].localised_name,
                util.format_number(pin.count),
                util.format_number(pin.threshold)
            }, true)
        end
        pin.alerted = true
    elseif not below and pin.alerted then
        clear_alert(player, pin)
    end
end

function watchlist.sample_player(player)
    local pins = state.get(player).pins
    if #pins == 0 then return end

    local groups = ledger.surfaces(player.force, state.include_personal(player))
    for _, pin in pairs(pins) do
        if prototypes.item[pin.name] then
            local networks = ledger.resolve(groups, pin.scope)
            pin.count = ledger.watch_count(networks, pin.name, pin.quality, pin.mode)

            local samples = pin.samples
            samples[#samples + 1] = { tick = game.tick, count = pin.count }
            if #samples > SAMPLE_LIMIT then table.remove(samples, 1) end

            update_alert(player, pin, networks)
        end
    end
end

function watchlist.on_sample_tick()
    for index in pairs(storage.players) do
        local player = game.get_player(index)
        if player then
            watchlist.sample_player(player)
            watchlist.update_hud(player)
        end
    end
end

-- ========================================================================
-- HUD
-- ========================================================================

local function network_label(force, network_id)
    for _, networks in pairs(force.logistic_networks) do
        for _, network in pairs(networks) do
            if network.network_id == network_id then return ledger.network_label(network) end
        end
    end
    return { "logistic-ledger.network-unnamed", network_id }
end

local function pin_tooltip(player, pin)
    local scope
    if pin.scope.network_id then
        scope = network_label(player.force, pin.scope.network_id)
    elseif pin.scope.all_surfaces then
        scope = { "logistic-ledger.scope-all" }
    else
        local surface = game.surfaces[pin.scope.surface_name]
        scope = surface and { "logistic-ledger.scope-surface", ledger.surface_label(surface) } or pin.scope.surface_name
    end

    return {
        "logistic-ledger.hud-pin-tooltip",
        prototypes.item[pin.name].localised_name,
        scope,
        { "logistic-ledger.watch-" .. pin.mode }
    }
end

local function add_hud_row(rows)
    rows.add({ type = "sprite-button", style = "slot_button" })

    local info = rows.add({ type = "flow", direction = "vertical" })
    info.style.vertical_spacing = 0
    info.add({ type = "label", name = "count" }).style.font = "default-bold"
    info.add({ type = "label", name = "trend", style = "grey_label" }).style.font = "default-small"
end

local function fill_hud_row(player, button, info, index, pin)
    button.sprite = "item/" .. pin.name
    button.quality = pin.quality
    button.tooltip = pin_tooltip(player, pin)
    button.tags = { ll_click = "open_pin", index = index }

    info.count.caption = util.format_number(pin.count or 0)
    info.count.style.font_color = pin.alerted and { 1, 0.3, 0.3 } or { 1, 1, 1 }
    info.trend.caption = watchlist.trend_caption(pin)
end

function watchlist.update_hud(player)
    local pins = state.get(player).pins
    local flow = mod_gui.get_frame_flow(player)
    local hud = flow[HUD_NAME]

    if #pins == 0 or not player.mod_settings["logistic-ledger-show-hud"].value then
        if hud then hud.destroy() end
        return
    end

    if not hud then
        hud = flow.add({ type = "frame", name = HUD_NAME, style = mod_gui.frame_style, direction = "vertical", caption = { "logistic-ledger.hud-title" } })
        hud.add({ type = "table", name = "rows", column_count = 2 }).style.vertical_spacing = 4
    end

    local shown = {}
    for index, pin in pairs(pins) do
        if prototypes.item[pin.name] then shown[#shown + 1] = index end
    end

    -- Rows are updated in place so hovered tooltips survive the periodic update.
    local rows = hud.rows
    if #rows.children ~= #shown * 2 then
        rows.clear()
        for _ = 1, #shown do add_hud_row(rows) end
    end

    local children = rows.children
    for row, index in pairs(shown) do
        fill_hud_row(player, children[row * 2 - 1], children[row * 2], index, pins[index])
    end
end

return watchlist
