local fx = load_module('tests/fivem.lua')

local hooks, removed, items
local held = {} -- held[src]: the slots GetInventoryItems answers for a player

local function boot(convars)
    convars = convars or {}
    convars['atlas:token'] = 'atl_live_x'
    hooks, removed, items = {}, 0, {}
    local ox = {
        removeHooks = function() removed = removed + 1 end,
        registerHook = function(_, name, fn, opts) hooks[name] = { fn = fn, opts = opts } end,
        Items = function() return items end,
        GetInventoryItems = function(_, src) return held[src] end,
    }
    fx.boot({
        convars = convars, resources = { ox_inventory = 'started' }, provided = { ox_inventory = ox },
        load = { 'server/adapters/detect.lua', 'server/adapters/ox_inventory.lua' },
    })
    fx.advance(200)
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

local function online(src, char)
    fx.addPlayer(src, {})
    Atlas.ensurePlayer(src)
    if char then Atlas.setChar(src, char, char) end
end

describe('ox_inventory hooks', function()
    it('registers the hooks it needs and clears older ones first', function()
        boot()
        expect(removed).toBe(1)
        for _, name in ipairs({ 'swapItems', 'buyItem', 'craftItem', 'usingItem', 'createItem', 'openShop', 'openInventory' }) do
            expect(hooks[name] ~= nil).toBe(true)
        end
        expect(hooks.openInventory.opts.typeFilter).toEqual({ stash = true })
        fx.teardown()
    end)

    it('leaves out createItem and shop visits when switched off', function()
        boot({ ['atlas:ox_createitem'] = 0, ['atlas:place_visits'] = 0 })
        expect(hooks.createItem).toBeNil()
        expect(hooks.openShop).toBeNil()
        expect(hooks.openInventory).toBeNil()
        fx.teardown()
    end)

    it('turns a swap into item.move events and lets the action through', function()
        boot()
        online(1, 'CHAR0001')
        local allowed = hooks.swapItems.fn({
            source = 1, fromInventory = 1, toInventory = 'motel_1', fromType = 'player', toType = 'stash',
            fromSlot = { name = 'water', count = 3 }, count = 2, action = 'move',
        })
        expect(allowed).toBe(true)
        local ev = events('item.move')[1]
        expect(ev.src).toBe(1)
        expect(ev.data.from.id).toBe('CHAR0001')
        expect(ev.data.to).toEqual({ kind = 'stash', id = 'motel_1' })
        fx.teardown()
    end)

    it('still allows the action when building the event fails', function()
        boot()
        online(1)
        local emit = Atlas.emit
        Atlas.emit = function() error('boom') end
        local allowed = hooks.buyItem.fn({ source = 1, itemName = 'water', count = 1, price = 5, shopType = 'General' })
        Atlas.emit = emit
        expect(allowed).toBe(true)
        expect(Atlas.drops.ox_hook_error).toBe(1)
        fx.teardown()
    end)

    it('passes straight through while disabled', function()
        boot()
        Atlas.enabled = false
        expect(hooks.swapItems.fn({})).toBe(true)
        expect(Atlas.lastSeq()).toBe(0)
        fx.teardown()
    end)

    it('records purchases, crafting and item use', function()
        boot()
        online(1)
        hooks.buyItem.fn({ source = 1, itemName = 'water', count = 2, price = 5, shopType = 'General', shopId = 3 })
        hooks.craftItem.fn({ source = 1, benchId = 'b1', recipe = { name = 'lockpick', ingredients = { scrap = 2 } } })
        hooks.usingItem.fn({ source = 1, item = { name = 'bandage' }, consume = 0.5 })
        hooks.usingItem.fn({ source = 1, item = {} })
        expect(events('item.buy')[1].data.shop).toBe('General:3')
        expect(events('item.craft')[1].data.recipe).toBe('b1:lockpick')
        -- A use counts when the game says it finished
        expect(#events('item.use')).toBe(0)
        TriggerEvent('ox_inventory:usedItem', 1, 'bandage', 3)
        local use = events('item.use')
        expect(#use).toBe(1)
        expect(use[1].data).toEqual({ item = 'bandage', count = 0.5 })
        fx.teardown()
    end)

    it('does not make an item up when a weapon or a tool is used and stays', function()
        boot()
        online(1, 'CHAR0001')
        held[1] = { { name = 'WEAPON_MUSKET', count = 1 }, { name = 'water', count = 3 } }
        Atlas.itemLedger.check(1) -- starting point
        -- A weapon has no consume value: ox_inventory takes nothing from the stack
        hooks.usingItem.fn({ source = 1, item = { name = 'WEAPON_MUSKET' } })
        TriggerEvent('ox_inventory:usedItem', 1, 'WEAPON_MUSKET', 2)
        -- Water is drunk: one leaves the stack
        hooks.usingItem.fn({ source = 1, item = { name = 'water' }, consume = 1 })
        TriggerEvent('ox_inventory:usedItem', 1, 'water', 3)
        held[1] = { { name = 'WEAPON_MUSKET', count = 1 }, { name = 'water', count = 2 } }
        Atlas.itemLedger.check(1)
        expect(#events('item.create')).toBe(0)
        expect(#events('item.remove')).toBe(0)
        local use = events('item.use')
        expect(#use).toBe(2)
        expect(use[1].data).toEqual({ item = 'WEAPON_MUSKET', count = 1 })
        expect(use[2].data).toEqual({ item = 'water', count = 1 })
        fx.teardown()
    end)

    it('does not count a use the player cancelled', function()
        boot()
        online(1)
        hooks.usingItem.fn({ source = 1, item = { name = 'water' }, consume = 1 })
        fx.advance(5000)
        expect(#events('item.use')).toBe(0)
        fx.teardown()
    end)

    it('names the script that created an item from the stack', function()
        boot()
        online(1, 'CHAR0001')
        fx.state.stack = '> handler (@atlas-agent/server/adapters/ox_inventory.lua:20)\n> ref (@ox_inventory/modules/hooks/server.lua:80)\n> AddItem (@ox_inventory/modules/inventory/server.lua:1178)\n> fn (@job_fishing/server/main.lua:42)\n'
        Atlas.attribution.addCore('ox_inventory', 'inventory')
        hooks.createItem.fn({ item = { name = 'fish' }, inventoryId = 1, count = 3 })
        local ev = events('item.create')[1]
        expect(ev.res).toBe('job_fishing')
        expect(ev.data.origin).toBe('server/main.lua:42')
        expect(ev.data.caller).toBe('script')
        fx.teardown()
    end)

    it('does not count an item twice when a shop or a craft made it', function()
        boot()
        online(1, 'CHAR0001')
        fx.state.stack = '> ref (@ox_inventory/modules/hooks/server.lua:80)\n> Metadata (@ox_inventory/modules/items/server.lua:224)\n> fn (@ox_inventory/modules/shops/server.lua:246)\n'
        hooks.createItem.fn({ item = { name = 'water' }, inventoryId = 1, count = 1 })
        expect(#events('item.create')).toBe(0)
        fx.teardown()
    end)

    it('marks a staff command, and reports what a script took through the ledger', function()
        boot()
        online(1, 'CHAR0001')
        Atlas.attribution.addCore('ox_inventory', 'inventory')
        fx.state.stack = '> ref (@ox_inventory/modules/hooks/server.lua:80)\n> fn (@ox_inventory/server.lua:630)\n> cb (@ox_lib/imports/addCommand/server.lua:90)\n'
        hooks.createItem.fn({ item = { name = 'water' }, inventoryId = 1, count = 2 })
        expect(events('item.create')[1].data.caller).toBe('staff_command')

        held[1] = { { name = 'water', count = 5 }, { name = 'water', count = 1 }, { name = 'money', count = 900 } }
        Atlas.itemLedger.check(1)
        hooks.createItem.fn({ item = { name = 'water' }, inventoryId = 1, count = 2 }) -- seen, so not unexplained
        held[1] = { { name = 'water', count = 3 }, { name = 'money', count = 100 } }
        Atlas.itemLedger.check(1)
        local rm = events('item.remove')
        expect(#rm).toBe(1)
        expect(rm[1].data).toEqual({ item = 'water', count = 5, from = { kind = 'player', id = 'CHAR0001' }, inferred = true })
        fx.teardown()
    end)

    it('records item creation for players and skips money items', function()
        boot()
        online(1, 'CHAR0001')
        hooks.createItem.fn({ item = { name = 'water' }, inventoryId = 1, count = 2 })
        hooks.createItem.fn({ item = { name = 'money' }, inventoryId = 1, count = 500 })
        local ev = events('item.create')
        expect(#ev).toBe(1)
        expect(ev[1].data.to).toEqual({ kind = 'player', id = 'CHAR0001' })
        expect(ev[1].src).toBe(1)
        fx.teardown()
    end)

    it('skips the money items a framework mirrors as accounts', function()
        boot()
        online(1, 'CHAR0001')
        Atlas.framework = { name = 'esx', inventoryAccounts = { 'money', 'black_money' } }
        hooks.createItem.fn({ item = { name = 'black_money' }, inventoryId = 1, count = 500 })
        hooks.createItem.fn({ item = { name = 'water' }, inventoryId = 1, count = 1 })
        expect(#events('item.create')).toBe(1)
        Atlas.framework = nil
        hooks.createItem.fn({ item = { name = 'black_money' }, inventoryId = 1, count = 500 })
        expect(#events('item.create')).toBe(2)
        fx.teardown()
    end)

    it('records shop and stash visits as place.visit', function()
        boot()
        online(1)
        hooks.openShop.fn({ source = 1, shopType = 'General', shopId = 2 })
        hooks.openInventory.fn({ source = 1, inventoryId = 'police_locker' })
        local ev = events('place.visit')
        expect(ev[1].data).toEqual({ place_ref = 'shop:General:2', kind = 'shop' })
        expect(ev[2].data).toEqual({ place_ref = 'stash:police_locker', kind = 'stash' })
        fx.teardown()
    end)

    it('sends the item catalog sorted, with the name as label when none is set', function()
        boot()
        fx.teardown()
        hooks, removed = {}, 0
        items = { water = { label = 'Water', weight = 100 }, bread = { weight = 'x' }, [5] = {}, junk = 'no' }
        fx.boot({
            convars = { ['atlas:token'] = 'atl_live_x' }, resources = { ox_inventory = 'started' },
            provided = { ox_inventory = { removeHooks = function() end, registerHook = function() end, Items = function() return items end } },
            load = { 'server/adapters/detect.lua', 'server/adapters/ox_inventory.lua' },
        })
        fx.advance(200)
        local entries = events('items.catalog')[1].data.entries
        expect(entries).toEqual({ { 'bread', 'bread', 0 }, { 'water', 'Water', 100 } })
        fx.teardown()
    end)

    it('splits a large catalog into chunks of 500', function()
        boot()
        fx.teardown()
        local big = {}
        for i = 1, 1200 do big['item' .. i] = { label = 'I' .. i, weight = 1 } end
        fx.boot({
            convars = { ['atlas:token'] = 'atl_live_x' }, resources = { ox_inventory = 'started' },
            provided = { ox_inventory = { removeHooks = function() end, registerHook = function() end, Items = function() return big end } },
            load = { 'server/adapters/detect.lua', 'server/adapters/ox_inventory.lua' },
        })
        fx.advance(200)
        local chunks = events('items.catalog')
        expect(#chunks).toBe(3)
        expect(#chunks[1].data.entries).toBe(500)
        expect(#chunks[3].data.entries).toBe(200)
        fx.teardown()
    end)
end)
