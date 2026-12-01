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

-- Networks covered by a scope: { all_surfaces = bool, surface_name = string, network_id = number? }
function ledger.resolve(groups, scope)
    local networks = {}
    for _, group in pairs(groups) do
        if scope.all_surfaces or group.surface.name == scope.surface_name then
            for _, network in pairs(group.networks) do
                if not scope.network_id or network.network_id == scope.network_id then
                    networks[#networks + 1] = network
                end
            end
        end
    end
    return networks
end

-- ========================================================================
-- Health
-- ========================================================================

function ledger.network_summary(network)
    local summary = {
        roboports = 0,
        to_charge = 0,
        logistic_available = network.available_logistic_robots,
        logistic_total = network.all_logistic_robots,
        construction_available = network.available_construction_robots,
        construction_total = network.all_construction_robots,
        storage_chests = 0,
        storage_slots = 0,
        storage_free = 0
    }

    for _, cell in pairs(network.cells) do
        summary.roboports = summary.roboports + 1
        summary.to_charge = summary.to_charge + cell.to_charge_robot_count
    end

    -- Characters also expose storage points; only real chests count towards capacity.
    for _, storage in pairs(network.storages) do
        if storage.type == "logistic-container" then
            local inventory = storage.get_inventory(defines.inventory.chest)
            summary.storage_chests = summary.storage_chests + 1
            summary.storage_slots = summary.storage_slots + #inventory
            summary.storage_free = summary.storage_free + inventory.count_empty_stacks()
        end
    end

    return summary
end

function ledger.merge_summaries(summaries)
    local merged = {}
    for _, summary in pairs(summaries) do
        for key, value in pairs(summary) do merged[key] = (merged[key] or 0) + value end
    end
    return merged
end

-- Problems worth flagging, as locale keys under logistic-ledger.issue-*.
function ledger.issues(summary)
    local issues = {}

    if (summary.storage_chests or 0) == 0 then
        issues[#issues + 1] = "no-storage"
    elseif summary.storage_free <= summary.storage_slots * 0.1 then
        issues[#issues + 1] = "storage-full"
    end

    if (summary.logistic_total or 0) == 0 then
        issues[#issues + 1] = "no-robots"
    elseif summary.logistic_available == 0 then
        issues[#issues + 1] = "robots-busy"
    end

    local robots = (summary.logistic_total or 0) + (summary.construction_total or 0)
    if (summary.to_charge or 0) > math.max(10, robots * 0.1) then
        issues[#issues + 1] = "charging"
    end

    return issues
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

-- Counts of one item per quality: { [quality name] = count }, only qualities that are present.
function ledger.item_qualities(networks, name)
    local counts = {}
    for quality in pairs(prototypes.quality) do
        local count = 0
        for _, network in pairs(networks) do
            count = count + network.get_item_count({ name = name, quality = quality })
        end
        if count > 0 then counts[quality] = count end
    end
    return counts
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

-- Flattens contents into grid entries: one per item, or one per item and quality when split.
function ledger.entries(contents, split_qualities, matches, sort)
    local entries = {}

    for name, qualities in pairs(contents) do
        if matches(name) then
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

-- What requester, buffer and personal logistic points ask for, and how much of that is still missing.
function ledger.demand(networks, name, qualities)
    local demand = { requesters = 0, requested = 0, contained = 0, incoming = 0, missing = 0 }

    for _, network in pairs(networks) do
        for _, point in pairs(network.requester_points) do
            local requested, quality = 0, nil
            if point.enabled then
                for _, filter in pairs(point.filters or {}) do
                    if filter.name == name and filter.count > 0 and (not filter.quality or qualities[filter.quality]) then
                        requested = requested + filter.count
                        quality = filter.quality
                    end
                end
            end

            if requested > 0 then
                local contained = point.owner.get_item_count({ name = name, quality = quality })
                local incoming = 0
                for _, entry in pairs(point.targeted_items_deliver) do
                    if entry.name == name and (not quality or entry.quality == quality) then
                        incoming = incoming + entry.count
                    end
                end

                demand.requesters = demand.requesters + 1
                demand.requested = demand.requested + requested
                demand.contained = demand.contained + math.min(contained, requested)
                demand.incoming = demand.incoming + incoming
                demand.missing = demand.missing + math.max(0, requested - contained - incoming)
            end
        end
    end

    return demand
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

-- Side by side supply per network, for scopes that cover several networks.
function ledger.compare(networks, name, qualities)
    local rows = {}

    for _, network in pairs(networks) do
        local counts, total = {}, 0
        for _, mode in pairs(ledger.supply_modes) do counts[mode] = 0 end

        for quality in pairs(qualities) do
            local item = { name = name, quality = quality }
            total = total + network.get_item_count(item)
            local supply = network.get_supply_counts(item)
            for _, mode in pairs(ledger.supply_modes) do counts[mode] = counts[mode] + supply[mode] end
        end

        if total > 0 then
            rows[#rows + 1] = { network = network, counts = counts, total = total }
        end
    end

    table.sort(rows, function(a, b) return a.total > b.total end)
    return rows
end

-- The figure a watchlist pin tracks: the network total, or the stock of one supply mode.
function ledger.watch_count(networks, name, quality, mode)
    local total = 0
    local qualities = quality and { [quality] = true } or prototypes.quality

    for _, network in pairs(networks) do
        for quality_name in pairs(qualities) do
            local item = { name = name, quality = quality_name }
            if mode == "total" then
                total = total + network.get_item_count(item)
            else
                total = total + network.get_supply_counts(item)[mode]
            end
        end
    end

    return total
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
