local ledger = require("scripts.ledger")
local state = require("scripts.state")
local gui = require("scripts.gui")
local inspector = require("scripts.inspector")
local detail = require("scripts.detail")
local watchlist = require("scripts.watchlist")
local translations = require("scripts.translations")
local highlight = require("scripts.highlight")

local SHORTCUT_NAME = "logistic-ledger-toggle"
local REFRESH_TICKS = 30

local handlers = {}
for _, module in pairs({ gui, inspector, detail }) do
    for name, handler in pairs(module.handlers) do handlers[name] = handler end
end

-- ========================================================================
-- Lifecycle
-- ========================================================================

local function setup_player(player)
    gui.update_button(player)
    watchlist.update_hud(player)
    translations.request(player)
end

script.on_init(function()
    storage.players = {}
    translations.init()
    for _, player in pairs(game.players) do setup_player(player) end
end)

script.on_configuration_changed(function()
    storage.players = storage.players or {}
    translations.init()
    for _, player in pairs(game.players) do
        local player_data = state.get(player)
        highlight.clear(player_data)
        gui.reset(player)
        inspector.reset(player)
        setup_player(player)
    end
end)

-- Translations wait for on_player_joined_game: during on_player_created the locale always reads "en".
script.on_event(defines.events.on_player_created, function(event)
    local player = game.get_player(event.player_index)
    gui.update_button(player)
    watchlist.update_hud(player)
end)

script.on_event(defines.events.on_player_removed, function(event)
    local player_data = storage.players[event.player_index]
    if player_data then highlight.clear(player_data) end
    storage.players[event.player_index] = nil
end)

script.on_event({ defines.events.on_player_joined_game, defines.events.on_player_locale_changed }, function(event)
    translations.request(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_string_translated, translations.on_translated)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end

    if event.setting == "logistic-ledger-show-button" or event.setting == "gu_button_style_setting" then
        gui.update_button(player)
    elseif event.setting == "logistic-ledger-show-hud" then
        watchlist.update_hud(player)
    elseif event.setting == "logistic-ledger-include-personal" then
        gui.refresh(player)
        inspector.refresh(player)
    end
end)

script.on_nth_tick(REFRESH_TICKS, function(event)
    gui.on_tick(event.tick)
    inspector.on_tick(event.tick)
end)

script.on_nth_tick(watchlist.SAMPLE_TICKS, watchlist.on_sample_tick)

-- ========================================================================
-- Input
-- ========================================================================

script.on_event(defines.events.on_lua_shortcut, function(event)
    if event.prototype_name == SHORTCUT_NAME then
        gui.toggle(game.get_player(event.player_index))
    end
end)

script.on_event("logistic-ledger-inspect", function(event)
    local player = game.get_player(event.player_index)
    local selected = event.selected_prototype
    local name = selected and ledger.item_from_selection(selected)

    if not name then
        player.create_local_flying_text({ text = { "logistic-ledger.no-item" }, create_at_cursor = true })
        return
    end

    local network = player.surface.find_logistic_network_by_position(event.cursor_position, player.force)
    inspector.open(player, name, nil, {
        all_surfaces = false,
        surface_name = player.surface.name,
        network_id = network and network.network_id
    })
end)

-- ========================================================================
-- GUI Events
-- ========================================================================

-- Routes a GUI event to the handler named in the element's tag for that event kind.
local function dispatch(event, tag)
    local element = event.element
    if not (element and element.valid) then return end

    local handler = handlers[element.tags[tag]]
    if not handler then return end

    local player = game.get_player(event.player_index)
    handler(player, state.get(player), element, event)
end

script.on_event(defines.events.on_gui_click, function(event) dispatch(event, "ll_click") end)
script.on_event(defines.events.on_gui_selection_state_changed, function(event) dispatch(event, "ll_select") end)
script.on_event(defines.events.on_gui_text_changed, function(event) dispatch(event, "ll_text") end)
script.on_event(defines.events.on_gui_confirmed, function(event) dispatch(event, "ll_confirm") end)

script.on_event(defines.events.on_gui_closed, function(event)
    local player = game.get_player(event.player_index)
    if gui.is_window(event.element) then
        gui.on_closed(player)
    elseif inspector.is_window(event.element) then
        inspector.on_closed(player)
    end
end)
