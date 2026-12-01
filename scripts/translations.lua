local translations = {}

function translations.init()
    storage.translations = {}
    storage.translation_requests = {}
end

-- Requests every item name in the player's language once per locale; results arrive via on_string_translated.
function translations.request(player)
    local locale = player.locale
    if storage.translations[locale] then return end
    storage.translations[locale] = {}

    local names, strings = {}, {}
    for name, item in pairs(prototypes.item) do
        if not item.hidden then
            names[#names + 1] = name
            strings[#strings + 1] = item.localised_name
        end
    end

    for index, id in pairs(player.request_translations(strings)) do
        storage.translation_requests[id] = { locale = locale, name = names[index] }
    end
end

function translations.on_translated(event)
    local request = storage.translation_requests[event.id]
    if not request then return end

    storage.translation_requests[event.id] = nil

    -- A result in a different language than requested (locale changed meanwhile) would poison that dictionary.
    local player = game.get_player(event.player_index)
    local dictionary = storage.translations[request.locale]
    if dictionary and event.translated and player and player.locale == request.locale then
        dictionary[request.name] = helpers.multilingual_to_lower(event.result)
    end
end

-- Builds a predicate matching item names against a search, in the player's language and by internal name.
function translations.matcher(player, search)
    if search == "" then return function() return true end end

    local dictionary = storage.translations[player.locale] or {}
    return function(name)
        local translated = dictionary[name]
        return name:find(search, 1, true) ~= nil
            or name:gsub("-", " "):find(search, 1, true) ~= nil
            or (translated ~= nil and translated:find(search, 1, true) ~= nil)
    end
end

return translations
