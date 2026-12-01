local ledger = {}

ledger.supply_modes = { "storage", "passive-provider", "buffer", "active-provider" }

-- ========================================================================
-- Networks
-- ========================================================================

function ledger.is_personal(network)
    local cell = network.cells[1]
    return cell ~= nil and cell.owner.type ~= "roboport"
end

function ledger.network_label(network)
    local name = network.custom_name
    if name and name ~= "" then return name end
    return { "logistic-ledger.network-unnamed", network.network_id }
end

function ledger.surface_label(surface)
    local name = surface.localised_name or (surface.planet and surface.planet.prototype.localised_name) or surface.name
    if surface.planet then
        return { "", "[planet=" .. surface.planet.name .. "] ", name }
    end
    return name
end

-- Groups the force's networks by surface: { { surface = LuaSurface, networks = { ... } }, ... }
function ledger.surfaces(force, include_personal)
    local groups = {}

    for surface_name, networks in pairs(force.logistic_networks) do
        local surface = game.surfaces[surface_name]
        local kept = {}
        for _, network in pairs(networks) do
            if include_personal or not ledger.is_personal(network) then
                kept[#kept + 1] = network
            end
        end

        if surface and #kept > 0 then
            table.sort(kept, function(a, b) return a.network_id < b.network_id end)
            groups[#groups + 1] = { surface = surface, networks = kept }
        end
    end

    table.sort(groups, function(a, b) return a.surface.index < b.surface.index end)
    return groups
end

function ledger.summary(networks)
    local summary = {
        roboports = 0,
        logistic_available = 0,
        logistic_total = 0,
        construction_available = 0,
        construction_total = 0,
        storage_chests = 0,
        storage_slots = 0,
        storage_free = 0
    }

    for _, network in pairs(networks) do
        summary.roboports = summary.roboports + #network.cells
        summary.logistic_available = summary.logistic_available + network.available_logistic_robots
        summary.logistic_total = summary.logistic_total + network.all_logistic_robots
        summary.construction_available = summary.construction_available + network.available_construction_robots
        summary.construction_total = summary.construction_total + network.all_construction_robots

        -- Characters also expose storage points; only real chests count towards capacity.
        for _, storage in pairs(network.storages) do
            if storage.type == "logistic-container" then
                local inventory = storage.get_inventory(defines.inventory.chest)
                summary.storage_chests = summary.storage_chests + 1
                summary.storage_slots = summary.storage_slots + #inventory
                summary.storage_free = summary.storage_free + inventory.count_empty_stacks()
            end
        end
    end

    return summary
end

-- ========================================================================
-- Contents
-- ========================================================================

-- Sums network contents into { [item name] = { [quality name] = count } }.
function ledger.contents(networks)
    local totals = {}

    for _, network in pairs(networks) do
        for _, entry in pairs(network.get_contents()) do
            local qualities = totals[entry.name]
            if not qualities then
                qualities = {}
                totals[entry.name] = qualities
            end
            qualities[entry.quality] = (qualities[entry.quality] or 0) + entry.count
        end
    end

    return totals
end

local order_keys = {}

local function order_key(name)
    local key = order_keys[name]
    if key then return key end

    local item = prototypes.item[name]
    key = item and table.concat({ item.group.order, item.subgroup.order, item.order, name }, "|") or name
    order_keys[name] = key
    return key
end

local function quality_level(quality)
    local prototype = quality and prototypes.quality[quality]
    return prototype and prototype.level or 0
end

local function matches(name, search)
    return search == "" or name:gsub("-", " "):find(search, 1, true) ~= nil or name:find(search, 1, true) ~= nil
end

-- Flattens contents into grid entries: one per item, or one per item and quality when split.
function ledger.entries(contents, split_qualities, search, sort)
    local entries = {}

    for name, qualities in pairs(contents) do
        if matches(name, search) then
            if split_qualities then
                for quality, count in pairs(qualities) do
                    entries[#entries + 1] = { name = name, quality = quality, count = count, qualities = { [quality] = count } }
                end
            else
                local total = 0
                for _, count in pairs(qualities) do total = total + count end
                entries[#entries + 1] = { name = name, count = total, qualities = qualities }
            end
        end
    end

    table.sort(entries, function(a, b)
        if sort == "count" and a.count ~= b.count then return a.count > b.count end
        if a.name ~= b.name then return order_key(a.name) < order_key(b.name) end
        return quality_level(a.quality) < quality_level(b.quality)
    end)

    return entries
end

function ledger.sorted_qualities(qualities)
    local sorted = {}
    for quality in pairs(qualities) do sorted[#sorted + 1] = quality end
    table.sort(sorted, function(a, b) return quality_level(a) < quality_level(b) end)
    return sorted
end

-- ========================================================================
-- Item Breakdown
-- ========================================================================

-- Available counts per supply mode: { [quality] = { storage = n, ["passive-provider"] = n, ... } }
function ledger.supply(networks, name, qualities)
    local result = {}

    for quality in pairs(qualities) do
        local counts = {}
        for _, mode in pairs(ledger.supply_modes) do counts[mode] = 0 end

        for _, network in pairs(networks) do
            local supply = network.get_supply_counts({ name = name, quality = quality })
            for _, mode in pairs(ledger.supply_modes) do
                counts[mode] = counts[mode] + supply[mode]
            end
        end

        result[quality] = counts
    end

    return result
end

-- Items currently held by deployed robots: { [quality] = count }
function ledger.in_transit(networks, name)
    local result = {}

    for _, network in pairs(networks) do
        for _, robot in pairs(network.robots) do
            local cargo = robot.get_inventory(defines.inventory.robot_cargo)
            if cargo and not cargo.is_empty() then
                for _, entry in pairs(cargo.get_contents()) do
                    if entry.name == name then
                        result[entry.quality] = (result[entry.quality] or 0) + entry.count
                    end
                end
            end
        end
    end

    return result
end

-- The entities holding the most of an item, biggest first.
function ledger.holders(networks, name, qualities, limit)
    local holders = {}

    for _, network in pairs(networks) do
        for quality in pairs(qualities) do
            local item = { name = name, quality = quality }
            for mode, points in pairs(network.get_supply_points(item)) do
                for _, point in pairs(points) do
                    local owner = point.owner
                    holders[#holders + 1] = { entity = owner, mode = mode, quality = quality, count = owner.get_item_count(item) }
                end
            end
        end
    end

    table.sort(holders, function(a, b) return a.count > b.count end)
    for i = #holders, limit + 1, -1 do holders[i] = nil end
    return holders
end

-- Per-network totals of an item, for scopes that cover several networks.
function ledger.network_totals(networks, name, qualities)
    local totals = {}

    for _, network in pairs(networks) do
        local count = 0
        for quality in pairs(qualities) do
            count = count + network.get_item_count({ name = name, quality = quality })
        end
        if count > 0 then
            totals[#totals + 1] = { network = network, count = count }
        end
    end

    table.sort(totals, function(a, b) return a.count > b.count end)
    return totals
end

-- ========================================================================
-- Selection
-- ========================================================================

-- Resolves whatever the cursor hovers (item, building, tile, recipe, equipment) to an item name.
function ledger.item_from_selection(selected)
    local base_type, name = selected.base_type, selected.name

    if base_type == "item" then
        return name
    end

    if base_type == "entity" or base_type == "tile" then
        local prototype = prototypes[base_type][name]
        local items = prototype and prototype.items_to_place_this
        return items and items[1] and items[1].name
    end

    if base_type == "recipe" then
        local product = prototypes.recipe[name].main_product
        return product and product.type == "item" and product.name or nil
    end

    if base_type == "equipment" then
        local result = prototypes.equipment[name].take_result
        return result and result.name
    end
end

return ledger
