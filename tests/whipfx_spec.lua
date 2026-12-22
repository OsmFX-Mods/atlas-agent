local fx = load_module('tests/fivem.lua')
local state

local function boot(opts)
    state = {
        ready = true, players = {}, jobs = {}, duty = {}, accounts = {}, deleted = {}, vehicles = {},
    }
    fx.boot({
        convars = { ['atlas:token'] = 'atl_live_x', ['atlas:framework'] = opts and opts.framework },
        resources = { whip_core = 'started' },
        provided = { whip_core = {
            IsReady = function() return state.ready end,
            GetPlayers = function() return state.players end,
            GetPlayerJob = function(_, src) return state.duty[src] end,
            GetPlayerJobs = function(_, src) return state.jobs[src] end,
            GetItemDefs = function() return { cash = { label = 'Banknotes' }, water = { name = 'Water', weight = 1 } } end,
            IsCharacterDeleted = function(_, id) return state.deleted[id] end,
            GetBankAccount = function(_, id) return state.accounts[id] end,
            GetShop = function() return { settings = { currency = 'tokens' } } end,
            GetVehicle = function(_, id) return state.vehicles[id] end,
        } },
        load = {
            'server/db.lua', 'server/sources.lua', 'server/adapters/detect.lua', 'server/framework.lua',
            'server/characters.lua', 'server/money.lua', 'server/staff.lua',
            'server/adapters/whipfx_data.lua', 'server/adapters/whipfx.lua',
        },
    })
end

local function event(name, payload, invoker)
    fx.state.invoker = invoker or 'whip_core'
    TriggerEvent('whip_core:' .. name, payload)
    fx.state.invoker = nil
end

local function player(src, id, isNew, dead)
    fx.addPlayer(src, { aces = { ['whip.devtools'] = src == 1 } })
    local sheet = { charId = id, fullName = 'Test Player', isDead = dead }
    state.players[src] = sheet
    event('player:loaded', { source = src, charId = id, newCharacter = isNew, player = sheet })
end

local function events(etype)
    Atlas.jsReady = true
    Atlas.flush()
    local out = {}
    for _, call in ipairs(fx.triggered('atlas:internal:batch')) do
        for _, ev in ipairs(call[1]) do
            if ev.type == etype then out[#out + 1] = ev end
        end
    end
    return out
end

describe('WHIP adapter', function()
    after_each(fx.teardown)

    it('waits for readiness, resumes real characters, and clears them on stop', function()
        boot()
        state.ready = false
        player(1, 10)
        state.players[999] = { charId = 500, fullName = 'Test phantom' }
        fx.tick()
        expect(Atlas.framework).toBeNil()
        state.ready = true
        fx.advance(1001)
        expect(Atlas.framework.name).toBe('whipfx')
        expect(Atlas.players[1].char).toBe('whipfx:10')
        expect(Atlas.players[1].staff).toBe('admin')
        expect(Atlas.players[999]).toBeNil()
        expect(events('session.char_start')[1].data.resumed).toBe(true)
        expect(#events('character.create')).toBe(0)
        expect(events('items.catalog')[1].data.entries).toEqual({ { 'water', 'Water', 1000 } })
        fx.state.resources.whip_core = 'stopped'
        TriggerEvent('onResourceStop', 'whip_core')
        expect(Atlas.players[1].char).toBeNil()
        expect(#Atlas.sources('prices')).toBe(0)
    end)

    it('retries when WHIP finishes starting after the normal adapter window', function()
        boot()
        state.ready = false
        fx.advance(32000)
        expect(Atlas.framework).toBeNil()
        state.ready = true
        event('onReady', { reason = 'coreStarted' }, 'other_resource')
        fx.advance(200)
        expect(Atlas.framework).toBeNil()
        event('onReady', { reason = 'coreStarted' })
        fx.advance(200)
        expect(Atlas.framework.name).toBe('whipfx')
    end)

    it('honours explicit framework selection', function()
        boot({ framework = 'none' })
        fx.tick()
        expect(Atlas.framework).toBeNil()
        expect(#Atlas.sources('places')).toBe(0)
    end)

    it('tracks jobs, duty, character switches, and verified deletion', function()
        boot()
        fx.advance(200)
        state.jobs[1] = { [9] = { jobId = 9, key = 'taxi' }, [3] = { jobId = 3, key = 'police', roleLevel = 2 } }
        player(1, 10, true)
        expect(Atlas.players[1].job).toBe('police')
        state.duty[1] = state.jobs[1][9]
        event('job:clockedOn', { source = 1, charId = 10 })
        expect(Atlas.players[1].job).toBe('taxi')
        expect(Atlas.players[1].duty).toBe(true)
        state.duty[1] = nil
        event('job:clockedOff', { source = 1, charId = 10 })
        expect(Atlas.players[1].job).toBe('police')
        expect(#events('duty.change')).toBe(2)
        player(1, 11)
        event('player:logout', { source = 1, charId = 10 })
        expect(Atlas.players[1].char).toBe('whipfx:11')
        expect(#events('character.create')).toBe(1)
        state.deleted[10] = true
        event('character:deleted', { charId = 10 }, 'other_resource')
        event('character:deleted', { charId = 11 })
        event('character:deleted', { charId = 10 })
        fx.tick()
        local deleted = events('character.delete')
        expect(#deleted).toBe(1)
        expect(deleted[1].data.char).toBe('whipfx:10')
    end)

    it('marks respawn separately from revive and ignores an existing death on load', function()
        boot()
        fx.advance(200)
        player(1, 10, false, true)
        event('player:revived', { source = 1, charId = 10, how = 'respawned' })
        event('player:died', { source = 1, charId = 10 })
        event('player:died', { source = 1, charId = 10 })
        event('player:revived', { source = 1, charId = 10, how = 'revived' })
        expect(#events('combat.death')).toBe(1)
        expect(#events('medical.respawn')).toBe(1)
        expect(#events('medical.revive')).toBe(1)
    end)

    it('keeps the owner on delegated debits and separates character balances from shared accounts', function()
        boot()
        fx.advance(200)
        player(1, 10)
        state.accounts[9] = { type = 'savings', ownerCharId = 20 }
        event('bank:balanceChanged', { type = 'withdraw', accountId = 9, actorCharId = 10, amount = 5 })
        event('bank:balanceChanged', { type = 'transfer', fromAccountType = 'savings', toAccountType = 'personal',
            fromOwnerCharId = 10, toOwnerCharId = 10, amount = 12 })
        event('bank:balanceChanged', { type = 'transfer', fromAccountId = 5, fromAccountType = 'shared',
            toAccountType = 'personal', toOwnerCharId = 10, amount = 7, fromBalance = 50, toBalance = 130 })
        fx.tick()
        local money, accounts = events('money.change'), events('account.change')
        expect(#money).toBe(2)
        expect(money[1].actor.char).toBe('whipfx:10')
        expect(money[1].data.balance_after).toBeNil()
        expect(money[2].actor.char).toBe('whipfx:20')
        expect(money[2].src).toBeNil()
        expect(money[2].data.delta).toBe(-5)
        expect(accounts[1].data.account_id).toBe('whipfx:5')
        expect(accounts[1].data.delta).toBe(-7)
    end)

    it('does not attribute a debit after its account changes owner in flight', function()
        boot()
        fx.advance(200)
        state.accounts[9] = { type = 'personal', ownerCharId = 20 }
        event('bank:balanceChanged', { type = 'withdraw', accountId = 9, actorCharId = 10, amount = 5 })
        event('bank:accountChanged', { accountId = 9, what = 'owner' })
        fx.tick()
        expect(#events('money.change')).toBe(0)
    end)

    it('does not create items for buys and gives and reports cash and hashed vehicle ownership', function()
        boot()
        fx.advance(200)
        player(1, 10)
        player(2, 20)
        event('item:removed', { source = 1, item = 'cash', amount = 6, count = 90, by = 'by third_party' })
        event('item:added', { source = 1, item = 'water', amount = 1, count = 1 })
        event('item:added', { source = 1, item = 'water', amount = 2, by = 'by third_party' })
        event('item:given', { source = 1, target = 2, item = 'water', amount = 1 })
        event('item:used', { source = 2, item = 'water' })
        event('shop:purchased', { source = 1, charId = 10, shopId = 99, paymentMethod = 'cash',
            items = { { itemKey = 'water', amount = 1, price = 7 } } })
        state.vehicles[40] = { model = 'sultan', plate = ' X11 ' }
        event('vehicle:created', { vehicleId = 40, ownerCharId = 10 })
        event('vehicle:ownerChanged', { vehicleId = 40, from = 10, to = 20 })
        fx.tick()
        expect(#events('item.create')).toBe(1)
        expect(events('item.move')[1].data.to.id).toBe('whipfx:20')
        expect(events('item.use')[1].data.keeps_item).toBe(true)
        expect(events('item.buy')[1].data.currency).toBe('tokens')
        expect(events('money.change')[1].res).toBe('third_party')
        expect(events('money.change')[1].data.balance_after).toBe(90)
        expect(events('vehicle.acquire')[1].data.plate_hash).toBe(fx.joaat('X11') & 0xffffffff)
        expect(events('vehicle.transfer')[1].data.from_char).toBe('whipfx:10')
    end)

    it('counts a use as spent when WHIP takes the item in the same tick, in either order', function()
        boot()
        fx.advance(200)
        player(1, 10)
        event('item:used', { source = 1, item = 'water' })
        event('item:removed', { source = 1, item = 'water', amount = 1, count = 0 })
        event('item:removed', { source = 1, item = 'bread', amount = 1, count = 0, reason = 'used', by = 'by whip_core' })
        event('item:used', { source = 1, item = 'bread' })
        event('item:used', { source = 1, item = 'phone' })
        fx.tick()
        event('item:removed', { source = 1, item = 'water', amount = 1, count = 0 })
        fx.tick()
        local uses = {}
        for _, ev in ipairs(events('item.use')) do uses[ev.data.item] = ev.data end
        expect(uses.water.keeps_item).toBeNil()
        expect(uses.water.count).toBe(1)
        expect(uses.bread.keeps_item).toBeNil()
        expect(uses.phone.keeps_item).toBe(true)
        expect(#events('item.use')).toBe(3)
        expect(#events('item.remove')).toBe(0)
    end)

    it('reports admin revives and Item Browser grants as staff actions', function()
        boot()
        fx.advance(200)
        local actions = {}
        Atlas.adminAction = function(action, target, by, detail) actions[#actions + 1] = { action, target, detail } end
        player(1, 10)
        event('player:died', { source = 1, charId = 10 })
        event('player:revived', { source = 1, charId = 10, how = 'revived', reason = 'revive:admin' })
        event('item:added', { source = 1, item = 'water', amount = 2, count = 2, reason = 'admin Item Browser' })
        expect(actions[1]).toEqual({ 'revive', 1 })
        local created = events('item.create')[1]
        expect(created.data.caller).toBe('staff_command')
        expect(created.data.reason).toBe('whip_item_browser')
    end)

    it('pages aggregate cash and bank, groups stock by holder, and reports failed stock reads', function()
        boot()
        local calls = {}
        Atlas.db.query = function(sql, params)
            calls[#calls + 1] = { sql, params }
            if sql:find('SUM%(b.balance%)') then return { { charId = 12, cash = '75', bank = '500' } } end
            if sql:find('SUM%(amount%)') then return { { holder = 12, item = 'water', count = '3' } } end
            return { { charId = 12 }, { charId = 15 } }
        end
        local d = Atlas.frameworkData.whipfx
        local money, cursor, count = d.money.page(nil, 11, 2)
        expect(money).toEqual({ { 'whipfx:12', 75, 500, 0 } })
        expect(cursor).toBe(12)
        expect(count).toBe(1)
        local kind = d.census()[1]
        local census, nextCursor = kind.page(nil, nil, 10)
        expect(nextCursor).toBe(15)
        expect(json.decode(census[1][2])).toEqual({ { name = 'water', count = 3 } })
        expect(census[2]).toEqual({ 'whipfx:15', '[]' })
        expect(calls[3][2]).toEqual({ 12, 15 })
        Atlas.db.query = function(sql)
            if not sql:find('SUM%(amount%)') then return { { charId = 12 } } end
        end
        expect(kind.page(nil, nil, 10)).toBeNil()
    end)
end)
