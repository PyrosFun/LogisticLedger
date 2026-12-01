local rail = {}

local STATION_LIMIT = 8

function rail.available()
    local interface = remote.interfaces["cybersyn"]
    return interface ~= nil and interface.read_global == true
end

-- Cybersyn's storage layout is not a stable API. A changed shape must degrade to "no data", never crash the ledger.
local function read(key)
    local ok, result = pcall(remote.call, "cybersyn", "read_global", key)
    return ok and result or nil
end

local function signal_lists(station)
    local lists = {}
    local primary = station.primary_stop
    local signals = primary and primary.tick_signals or station.tick_signals
    if signals then lists[#lists + 1] = signals end
    for _, stop in pairs(station.inv_stops or {}) do
        if stop.tick_signals then lists[#lists + 1] = stop.tick_signals end
    end
    return lists
end

local function matches(signal, name, qualities)
    return signal ~= nil and signal.name == name and (signal.type or "item") == "item" and qualities[signal.quality or "normal"] ~= nil
end

local function on_surface(entity, surface_name)
    return entity ~= nil and entity.valid and (not surface_name or entity.surface.name == surface_name)
end

-- Station stock, outstanding requests and train cargo for one item. Nil when Cybersyn data cannot be read.
function rail.item(name, qualities, surface_name)
    local stations = read("stations")
    if not stations then return nil end

    local result = { provided = 0, requested = 0, in_trains = 0, stations = {} }

    for _, station in pairs(stations) do
        local stop = station.entity_stop
        if on_surface(stop, surface_name) then
            local provided, requested = 0, 0
            for _, signals in pairs(signal_lists(station)) do
                for _, entry in pairs(signals) do
                    if matches(entry.signal, name, qualities) then
                        if entry.count > 0 and station.is_p then
                            provided = provided + entry.count
                        elseif entry.count < 0 and station.is_r then
                            requested = requested - entry.count
                        end
                    end
                end
            end

            if provided > 0 or requested > 0 then
                result.provided = result.provided + provided
                result.requested = result.requested + requested
                result.stations[#result.stations + 1] = { entity = stop, provided = provided, requested = requested }
            end
        end
    end

    for _, train in pairs(read("trains") or {}) do
        local entity = train.entity
        if train.manifest and entity and entity.valid and on_surface(entity.front_stock, surface_name) then
            for _, entry in pairs(train.manifest) do
                if (entry.type or "item") == "item" and entry.name == name and qualities[entry.quality or "normal"] then
                    result.in_trains = result.in_trains + entry.count
                end
            end
        end
    end

    table.sort(result.stations, function(a, b) return a.provided + a.requested > b.provided + b.requested end)
    for i = #result.stations, STATION_LIMIT + 1, -1 do result.stations[i] = nil end
    return result
end

return rail
