local highlight = {}

local LIFETIME = 60 * 60
local ENTITY_LIMIT = 4000

local colors = {
    ["storage"] = { 1, 0.85, 0.2 },
    ["passive-provider"] = { 1, 0.3, 0.3 },
    ["buffer"] = { 0.3, 1, 0.4 },
    ["active-provider"] = { 0.75, 0.4, 1 }
}

function highlight.clear(player_data)
    for _, object in pairs(player_data.highlights or {}) do
        if object.valid then object.destroy() end
    end
    player_data.highlights = nil
    player_data.highlight_key = nil
end

function highlight.is_active(player_data, key)
    local first = player_data.highlights and player_data.highlights[1]
    return player_data.highlight_key == key and first ~= nil and first.valid
end

-- Outlines every chest supplying the item, coloured by chest type, in the world and on the map. Returns the chest count.
function highlight.show(player, player_data, networks, name, qualities, key)
    highlight.clear(player_data)

    local objects, seen, entities = {}, {}, 0
    for _, network in pairs(networks) do
        for quality in pairs(qualities) do
            for mode, points in pairs(network.get_supply_points({ name = name, quality = quality })) do
                for _, point in pairs(points) do
                    local entity = point.owner
                    if entities < ENTITY_LIMIT and not seen[entity.unit_number] then
                        seen[entity.unit_number] = true
                        entities = entities + 1

                        local box = entity.selection_box
                        for _, render_mode in pairs({ "game", "chart" }) do
                            objects[#objects + 1] = rendering.draw_rectangle({
                                color = colors[mode],
                                width = 3,
                                filled = render_mode == "chart",
                                left_top = box.left_top,
                                right_bottom = box.right_bottom,
                                surface = entity.surface,
                                players = { player },
                                time_to_live = LIFETIME,
                                render_mode = render_mode
                            })
                        end
                    end
                end
            end
        end
    end

    player_data.highlights = objects
    player_data.highlight_key = key
    return entities
end

return highlight
