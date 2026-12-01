local gui = require("scripts.gui")
local ledger = require("scripts.ledger")

local SHORTCUT_NAME = "logistic-ledger-toggle"
local REFRESH_TICKS = 30

-- ========================================================================
-- Lifecycle
-- ========================================================================

script.on_init(function()
    storage.players = {}
    for _, player in pairs(game.players) do gui.update_button(player) end
end)

script.on_configuration_changed(function()
    storage.players = storage.players or {}
    for _, player in pairs(game.players) do gui.reset(player) end
end)

script.on_event(defines.events.on_player_created, function(event)
    gui.update_button(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_player_removed, function(event)
    storage.players[event.player_index] = nil
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end

    if event.setting == "logistic-ledger-show-button" then
        gui.update_button(player)
    elseif event.setting == "logistic-ledger-include-personal" then
        gui.refresh(player)
    end
end)

script.on_nth_tick(REFRESH_TICKS, function(event)
    gui.on_tick(event.tick)
end)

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

    gui.focus_item(player, name, selected.quality, event.cursor_position)
end)

-- ========================================================================
-- GUI Events
-- ========================================================================

script.on_event(defines.events.on_gui_click, function(event) gui.handle(event, "ll_click") end)
script.on_event(defines.events.on_gui_selection_state_changed, function(event) gui.handle(event, "ll_select") end)
script.on_event(defines.events.on_gui_text_changed, function(event) gui.handle(event, "ll_text") end)
script.on_event(defines.events.on_gui_confirmed, function(event) gui.handle(event, "ll_confirm") end)

script.on_event(defines.events.on_gui_closed, function(event)
    if gui.is_window(event.element) then
        gui.on_closed(game.get_player(event.player_index))
    end
end)
