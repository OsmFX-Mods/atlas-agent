-- WHIP v1.6.3 public server events. Every listener is local and accepts only whip_core.
local RESOURCE = 'whip_core'
local NAME = 'whipfx'
local whip = exports.whip_core
local data = Atlas.frameworkData.whipfx
local C, M = Atlas.characters, Atlas.money
local common = AtlasLib.common
local generation = 0

local function active() return Atlas.enabled and Atlas.adapterActive(NAME) end

local function listen(event, fn)
    AddEventHandler(RESOURCE .. ':' .. event, function(e)
        if active() and GetInvokingResource() == RESOURCE and type(e) == 'table' then fn(e) end
    end)
end

AddEventHandler('whip_core:onReady', function(e)
    if GetInvokingResource() == RESOURCE and type(e) == 'table' and e.reason == 'coreStarted' then
        Atlas.retryAdapter(NAME)
    end
end)

local function current(e)
    local p = Atlas.players[e.source]
    return p and p.char and (not e.charId or p.char == data.char(e.charId)) and p or nil
end

-- WHIP has several jobs. Use its most recently clocked-on job; off duty use the
-- lowest job id so that a restart or iteration order cannot change the primary job.
local function jobOf(src)
    local job = whip:GetPlayerJob(src)
    if job then return job.key, job.roleLevel, true end
    local selected
    for id, entry in pairs(whip:GetPlayerJobs(src) or {}) do
        if not selected or id < selected.jobId then selected = entry end
    end
    if selected then return selected.key, selected.roleLevel, false end
    return nil, nil, false
end

local function load(src, id, sheet, name, isNew, resumed)
    local char = data.char(id)
    if not char or not GetPlayerName(src) then return end
    local previous = Atlas.players[src]
    if previous and previous.char == char then return end
    if previous and previous.char then C.unload(previous, 'switch') end
    local job, grade, duty = jobOf(src)
    local p = C.load(src, {
        char = char, name = name or sheet.fullName, job = job, grade = grade, duty = duty,
        dead = sheet.isDead == true, isNew = isNew, resumed = resumed,
    })
    if p then p.state = { isdead = sheet.isDead == true } end
end

listen('player:loaded', function(e)
    if not e.phantom and type(e.player) == 'table' then
        load(e.source, e.charId, e.player, e.name, e.newCharacter, false)
    end
end)

listen('player:logout', function(e)
    local p = current(e)
    if p then C.unload(p, e.why == 'disconnect' and 'drop' or 'logout') end
end)

listen('character:deleted', function(e)
    local id = data.char(e.charId)
    if not id then return end
    CreateThread(function()
        if active() and whip:IsCharacterDeleted(e.charId) then
            Atlas.emit('character.delete', { char = id })
        end
    end)
end)

listen('character:renamed', function(e)
    local p = current(e)
    if p and type(e.name) == 'string' then Atlas.setChar(p.src, p.char, e.name) end
end)

local function updateJob(src)
    local job, grade, duty = jobOf(src)
    local p = Atlas.players[src]
    if p and p.char then
        if p.duty and not duty then C.setDuty(src, false) end
        C.setJob(src, job, grade)
        if duty then C.setDuty(src, true) end
    end
end

for _, event in ipairs({ 'hired', 'fired', 'roleChanged', 'clockedOn', 'clockedOff' }) do
    listen('job:' .. event, function(e)
        local p = current(e)
        if p then updateJob(p.src) end
    end)
end

for _, event in ipairs({ 'updated', 'deleted' }) do
    listen('job:' .. event, function()
        for _, src in ipairs(Atlas.playerList) do updateJob(src) end
    end)
end

listen('player:died', function(e)
    local p = current(e)
    if p then C.setState(p.src, 'isdead', true, tonumber(e.killer)) end
end)

listen('player:revived', function(e)
    local p = current(e)
    if not p or not p.dead then return end
    if e.how == 'respawned' then C.respawn(p.src) end
    C.setState(p.src, 'isdead', false)
    -- WHIP names a revive from the admin tools; it does not say which admin did it.
    if e.reason == 'revive:admin' or e.reason == 'revive:self' then
        Atlas.adminAction('revive', p.src, nil, e.reason == 'revive:self' and 'revived themselves' or nil)
    end
end)

local function caller(by)
    if not AtlasConfig.attribute then return nil end
    local resource = type(by) == 'string' and by:match('^by ([%w_.%-]+)$')
    if resource and resource ~= RESOURCE then return { res = resource, kind = 'script' } end
    local who = M.who()
    if who and who.res == RESOURCE then return { kind = 'framework' } end
    return who
end

local function moneyReason(reason)
    -- Shop labels are owner-editable (including slashes). The purchase receipt carries the shop id.
    if type(reason) == 'string' and reason:find('^Shop purchase: ') then return 'WHIP shop purchase' end
    return reason
end

-- WHIP takes a used item itself and reports it as a plain pocket removal in the same tick as
-- item:used, in either order. Pair the two so a use that consumed the item is counted as spent.
local uses, takes = {}, {}

local function slot(list, src)
    list[src] = list[src] or {}
    return list[src]
end

local function noteTake(src, item, amount)
    local use = uses[src] and uses[src][item]
    if use then use.consumed = use.consumed + amount return end
    local mine = slot(takes, src)
    if not mine[item] then
        CreateThread(function()
            if takes[src] then takes[src][item] = nil end
        end)
    end
    mine[item] = (mine[item] or 0) + amount
end

local function noteUse(p, item)
    local mine = slot(uses, p.src)
    if mine[item] then return end
    local use = { consumed = takes[p.src] and takes[p.src][item] or 0 }
    if takes[p.src] then takes[p.src][item] = nil end
    mine[item] = use
    CreateThread(function()
        mine[item] = nil
        if use.consumed > 0 then
            Atlas.emit('item.use', { item = item, count = use.consumed }, p.src)
        else
            Atlas.emit('item.use', { item = item, count = 1, keeps_item = true }, p.src)
        end
    end)
end

AddEventHandler('playerDropped', function()
    uses[source], takes[source] = nil, nil
end)

local function pocketChange(e, added)
    local p = current(e)
    local amount = tonumber(e.amount)
    if not p or type(e.item) ~= 'string' or not amount or amount <= 0 then return end
    local delta = added and amount or -amount
    local reason = e.reason
    local staff
    if type(reason) == 'string' then
        if added and not e.by and reason:find('^admin command whip_giveitem,') then staff = 'whip_giveitem' end
        if added and not e.by and reason == 'admin Item Browser' then staff = 'whip_item_browser' end
        if not added and e.by == 'by whip_core' and reason:find('^admin command whip_removeitem,') then staff = 'whip_removeitem' end
    end
    local who = staff and { kind = 'staff_command' }
    if e.item == 'cash' then
        M.emit(p.src, p, 'cash', added and 'add' or 'remove', amount, delta, tonumber(e.count),
            staff or moneyReason(reason) or 'Sync cash with inventory', nil, who or caller(e.by))
        return
    end
    local own = not e.by or e.by == 'by whip_core'
    if not added and not staff and own and reason ~= 'destroyed by the player' and reason ~= 'retired' then
        noteTake(p.src, e.item, amount)
        return
    end
    if staff or not own or reason == 'destroyed by the player' or reason == 'retired' then
        -- Generic pocket changes also fire for buys, gives, uses and moving existing stock. Only
        -- the explicitly annotated mutations are recorded here.
        who = who or caller(e.by)
        reason = staff or reason
        local holder = { kind = 'player', id = p.char }
        Atlas.emit(added and 'item.create' or 'item.remove', {
            item = e.item, count = amount, to = added and holder or nil, from = not added and holder or nil,
            reason = reason, caller = who and who.kind, origin = who and who.origin,
        }, p.src, { res = who and who.res })
    end
end

listen('item:added', function(e) pocketChange(e, true) end)
listen('item:removed', function(e) pocketChange(e, false) end)

listen('item:given', function(e)
    local p, target = current(e), current({ source = e.target })
    if not p or not target or p == target or type(e.item) ~= 'string' or not (type(e.amount) == 'number' and e.amount > 0) then return end
    Atlas.emit('item.move', {
        -- "money" is the existing Atlas evidence key for cash carried as an item.
        item = e.item == 'cash' and 'money' or e.item, count = e.amount, action = 'give',
        from = { kind = 'player', id = p.char }, to = { kind = 'player', id = target.char },
        counterparty_char = target.char,
    }, p.src)
end)

listen('item:used', function(e)
    local p = current(e)
    if p and type(e.item) == 'string' and e.item ~= 'cash' then noteUse(p, e.item) end
end)

listen('shop:purchased', function(e)
    local p = current(e)
    if not p or type(e.items) ~= 'table' then return end
    local shop = whip:GetShop(e.shopId)
    local currency = e.paymentMethod == 'bank' and 'bank' or (shop and shop.settings and shop.settings.currency or 'cash')
    if currency == 'cash' then currency = 'money' end
    for _, item in ipairs(e.items) do
        if type(item.itemKey) == 'string' and item.itemKey ~= 'cash' then
            Atlas.emit('item.buy', {
                item = item.itemKey, count = item.amount, price_each = item.price,
                currency = currency, shop = 'whipfx:shop:' .. tostring(e.shopId),
            }, p.src)
        end
    end
end)

listen('shop:opened', function(e)
    local p = current(e)
    if p then Atlas.emit('place.visit', { kind = 'shop', place_ref = 'whipfx:shop:' .. tostring(e.shopId) }, p.src) end
end)

listen('container:opened', function(e)
    local p = current(e)
    if p then Atlas.emit('place.visit', { kind = 'stash', place_ref = 'whipfx:' .. tostring(e.containerId) }, p.src) end
end)

local function vehicleEvent(e, owner, transfer)
    local char = data.char(owner)
    if not char then return end
    local row = whip:GetVehicle(e.vehicleId)
    if not row or type(row.model) ~= 'string' then return end
    Atlas.emit(transfer and 'vehicle.transfer' or 'vehicle.acquire', {
        vehicle_id = e.vehicleId, model = common.u32(GetHashKey(row.model)), plate_hash = data.plateHash(row.plate),
        owner_char = not transfer and char or nil, garage = row.garage,
        to_char = transfer and char or nil, from_char = transfer and data.char(e.from) or nil,
    }, Atlas.charToSrc[char])
end

listen('vehicle:created', function(e) vehicleEvent(e, e.ownerCharId, false) end)
listen('vehicle:ownerChanged', function(e) vehicleEvent(e, e.to, true) end)

local function catalog()
    local entries = {}
    for item, def in pairs(whip:GetItemDefs()) do
        if item ~= 'cash' then entries[#entries + 1] = { item, def.name or item, (tonumber(def.weight) or 0) * 1000 } end
    end
    table.sort(entries, function(a, b) return a[1] < b[1] end)
    for i = 1, #entries, 500 do
        Atlas.emit('items.catalog', { entries = { table.unpack(entries, i, math.min(i + 499, #entries)) } })
    end
end

Atlas.registerFramework({
    name = NAME,
    resources = { RESOURCE },
    inventoryAccounts = { 'cash' },
    inventory = RESOURCE,
    staffRole = function(src)
        if IsPlayerAceAllowed(tostring(src), 'whip.devtools') then return 'admin' end
    end,
    attach = function()
        if not whip:IsReady() then error('whip_core is still loading') end
        CreateThread(function()
            if not active() then return end
            for src, sheet in pairs(whip:GetPlayers({ light = true })) do
                load(src, sheet.charId, sheet, nil, false, true)
            end
            catalog()
            if Atlas.schedulePlacesImport then Atlas.schedulePlacesImport() end
            if Atlas.pricesCatalog then Atlas.pricesCatalog() end
        end)
    end,
    detach = function()
        generation = generation + 1
        for _, src in ipairs(Atlas.playerList) do
            local p = Atlas.players[src]
            if p and p.char then C.unload(p, 'logout') end
        end
    end,
})

-- Balance events run after WHIP's write. The payload supplies ownership for deposits and
-- transfers. Withdrawals omit it, so read it in a bounded background task.
local debitReads, pending = 0, {}

listen('bank:accountChanged', function(e)
    if e.accountId and (e.what == 'owner' or e.what == 'type' or e.what == 'closed') then pending[e.accountId] = nil end
end)
local function personal(kind) return kind == 'personal' or kind == 'savings' end

local function bankLeg(e, id, kind, owner, balance, delta, at, who, reason)
    reason = moneyReason(reason)
    if personal(kind) then
        local char = data.char(owner)
        if not char then return end
        local src = Atlas.charToSrc[char]
        M.emit(src, src and Atlas.players[src], 'bank', delta > 0 and 'add' or 'remove',
            math.abs(delta), delta, nil, reason, at, who, char)
    elseif data.accountKind(kind) and id then
        Atlas.emit('account.change', {
            account_id = 'whipfx:' .. id, kind = data.accountKind(kind), balance_after = tonumber(balance),
            delta = delta, reason = reason, by_char = data.char(e.actorCharId),
        }, nil, { at = at, res = who and who.res })
    end
end

listen('bank:balanceChanged', function(e)
    local amount = tonumber(e.amount)
    if not amount or amount <= 0 then return end
    local at, who = Atlas.now(), caller()
    if e.type == 'transfer' then
        if personal(e.fromAccountType) and personal(e.toAccountType) and e.fromOwnerCharId == e.toOwnerCharId then return end
        local reason = e.message or 'bank-transfer'
        bankLeg(e, e.fromAccountId, e.fromAccountType, e.fromOwnerCharId, e.fromBalance, -amount, at, who, reason)
        bankLeg(e, e.toAccountId, e.toAccountType, e.toOwnerCharId, e.toBalance, amount, at, who, reason)
    elseif e.type == 'deposit' then
        bankLeg(e, e.accountId, e.accountType, e.ownerCharId, e.newBalance, amount, at, who, e.message)
    elseif e.type == 'withdraw' and e.accountId then
        if debitReads >= 64 then Atlas.drop('whipfx_bank_lookup_capacity') return end
        debitReads = debitReads + 1
        local version = pending[e.accountId] or { reads = 0 }
        pending[e.accountId] = version
        version.reads = version.reads + 1
        local attached = generation
        CreateThread(function()
            local ok, account = pcall(whip.GetBankAccount, whip, e.accountId)
            debitReads = debitReads - 1
            version.reads = version.reads - 1
            local unchanged = pending[e.accountId] == version
            if unchanged and version.reads == 0 then pending[e.accountId] = nil end
            if not active() or attached ~= generation then return end
            if not unchanged or not ok or type(account) ~= 'table' then
                Atlas.drop('whipfx_bank_lookup_failed')
            else
                bankLeg(e, e.accountId, account.type, account.ownerCharId, e.newBalance, -amount, at, who, e.message)
            end
        end)
    end
end)
