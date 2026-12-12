-- WHIP v1.6.3: query saved inventories and accounts without sending slot metadata or account labels.
local db = Atlas.db
local common = AtlasLib.common
local whip = exports.whip_core
local resources = { 'whip_core' }
local data = {}
local function active() return Atlas.adapterActive('whipfx') end
Atlas.frameworkData.whipfx = data

function data.char(id)
    id = math.tointeger(tonumber(id) or 0)
    return id and id > 0 and ('whipfx:%d'):format(id) or nil
end

function data.plateHash(plate)
    local clean = common.plate(plate)
    return clean and common.u32(GetHashKey(clean)) or 0
end

function data.accountKind(kind)
    if kind == 'business' then return 'business' end
    if kind == 'shared' then return 'shared' end
end

local function page(sql, params, key, map)
    local rows = db.query(sql, params)
    if type(rows) ~= 'table' then return nil end
    local out = {}
    for i, row in ipairs(rows) do out[i] = map(row) end
    return out, rows[#rows] and rows[#rows][key], #rows
end

-- WHIP saves banknotes in pocket slots and the bank holds multiple accounts per character.
-- Personal and savings accounts belong to their owner. Shared/business accounts are counted separately.
-- No supported timestamp covers both tables, so use paged full snapshots of committed data.
data.money = {
    fullOnly = true,
    count = function() return db.scalar('SELECT COUNT(*) FROM characters WHERE deleted IS NULL') end,
    page = function(_, cursor, limit)
        return page([[
            SELECT c.charId,
                (SELECT COALESCE(SUM(i.amount), 0) FROM character_inventory i
                    WHERE i.charId = c.charId AND i.item = 'cash') AS cash,
                (SELECT COALESCE(SUM(b.balance), 0) FROM bank_accounts b
                    WHERE b.ownerCharId = c.charId AND b.closedAt IS NULL
                        AND b.type IN ('personal', 'savings')) AS bank
            FROM characters c WHERE c.deleted IS NULL AND c.charId > ?
            ORDER BY c.charId LIMIT ?]], { cursor or 0, limit }, 'charId', function(r)
                return { data.char(r.charId), tonumber(r.cash) or 0, tonumber(r.bank) or 0, 0 }
            end)
    end,
}

-- Page holders first, then load only their item counts. This avoids JSON aggregation limits and
-- ensures that an emptied holder is represented by an empty inventory.
local function inventoryKind(kind, order, holders, key, where, items, itemKey, filter, holderID)
    return {
        kind = kind, order = order,
        count = function()
            return db.scalar(('SELECT COUNT(*) FROM %s WHERE %s'):format(holders, where))
        end,
        page = function(_, cursor, limit)
            local rows = db.query(('SELECT %s FROM %s WHERE %s AND %s > ? ORDER BY %s LIMIT ?')
                :format(key == 'vehicleId' and 'vehicleId, plate' or key, holders, where, key, key), { cursor or 0, limit })
            if type(rows) ~= 'table' then return nil end
            if #rows == 0 then return {}, nil, 0 end
            local ids, inventories = {}, {}
            for i, row in ipairs(rows) do
                ids[i] = row[key]
                inventories[tonumber(ids[i])] = {}
            end
            local placeholders = ('?,'):rep(#ids):sub(1, -2)
            local stock = db.query(([[SELECT %s AS holder, item, SUM(amount) AS count FROM %s
                WHERE %s IN (%s) AND item <> 'cash' AND %s GROUP BY %s, item ORDER BY %s, item]])
                :format(itemKey, items, itemKey, placeholders, filter, itemKey, itemKey), ids)
            if type(stock) ~= 'table' then return nil end
            for _, row in ipairs(stock) do
                local inv = inventories[tonumber(row.holder)]
                inv[#inv + 1] = { name = row.item, count = tonumber(row.count) }
            end
            local out = {}
            for i, row in ipairs(rows) do
                out[i] = { holderID(row), json.encode(inventories[tonumber(row[key])]) }
            end
            return out, ids[#ids], #ids
        end,
    }
end

local players = inventoryKind('player', 10, 'characters', 'charId', 'deleted IS NULL',
    'character_inventory', 'charId', '1 = 1', function(r) return data.char(r.charId) end)
local stashes = inventoryKind('stash', 20, 'containers', 'containerId', '1 = 1',
    'container_inventory', 'containerId', '1 = 1', function(r) return 'whipfx:' .. r.containerId end)
local function vehicleStorage(kind, order)
    return inventoryKind(kind, order, 'vehicles', 'vehicleId', 'ownerCharId > 0',
        'vehicle_inventory', 'vehicleId', "storageType = '" .. kind .. "'",
        function(r) return tostring(data.plateHash(r.plate)) end)
end
local trunk, glovebox = vehicleStorage('trunk', 30), vehicleStorage('glovebox', 40)
function data.census() return { players, stashes, trunk, glovebox } end

data.vehicles = {
    census = function()
        local rows = db.query('SELECT model, COUNT(*) AS n FROM vehicles WHERE ownerCharId > 0 GROUP BY model')
        if type(rows) ~= 'table' then return nil end
        local out = {}
        for i, row in ipairs(rows) do out[i] = { row.model, tonumber(row.n) } end
        return out
    end,
    owned = {
        count = function() return db.scalar('SELECT COUNT(*) FROM vehicles WHERE ownerCharId > 0') end,
        page = function(cursor, limit)
            return page([[SELECT vehicleId, ownerCharId, model, plate FROM vehicles
                WHERE ownerCharId > 0 AND vehicleId > ? ORDER BY vehicleId LIMIT ?]],
                { cursor or 0, limit }, 'vehicleId', function(r)
                    return { data.char(r.ownerCharId), common.u32(GetHashKey(r.model)), data.plateHash(r.plate) }
                end)
        end,
    },
}

Atlas.registerSource('accounts', {
    name = 'whipfx', resources = resources, enabled = active,
    read = function()
        local rows, err = db.query([[SELECT accountId, type, balance FROM bank_accounts
            WHERE closedAt IS NULL AND type IN ('business', 'shared')]])
        if type(rows) ~= 'table' then return nil, err end
        local out = {}
        for i, row in ipairs(rows) do
            out[i] = { 'whipfx:' .. row.accountId, data.accountKind(row.type), tonumber(row.balance) }
        end
        return out
    end,
})

Atlas.registerSource('places', {
    name = 'whipfx', resources = resources, enabled = active,
    read = function(add)
        for _, shop in pairs(whip:GetShops()) do add(shop.name, 'shop', shop) end
        for _, garage in pairs(whip:GetGarages()) do
            if not garage.private then add(garage.label or garage.name, 'garage', garage.coords or garage) end
        end
    end,
})

Atlas.registerSource('prices', {
    name = 'whipfx', resources = resources, enabled = active,
    read = function(emit)
        local entries = {}
        for _, shop in pairs(whip:GetShops()) do
            if not shop.settings or not shop.settings.currency or shop.settings.currency == 'cash' then
                local shopId = tostring(shop.shopId)
                if shop.mode == 'stocked' then
                    local prices = whip:GetShopPrices(shop.shopId)
                    for item, listing in pairs(type(prices) == 'table' and prices or {}) do
                        if item ~= 'cash' and listing.forSale and type(listing.price) == 'number' then
                            entries[#entries + 1] = { item, '', listing.price, shopId }
                        end
                    end
                else
                    for item, price in pairs(whip:GetShopCatalog(shop.shopId) or {}) do
                        if item ~= 'cash' and type(price) == 'number' then
                            entries[#entries + 1] = { item, '', price, shopId }
                        end
                    end
                end
            end
        end
        if #entries > 0 then emit('item', entries) end
    end,
})
