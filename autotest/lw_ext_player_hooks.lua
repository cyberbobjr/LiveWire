-- LiveWire Extended, a player's session through the interface (pzdev, solo). Follows a player
-- report of 2026-11-30: a map house with a floor, its board linked to an inverter, the room
-- lights moved from the prewired 20 A breakers to 15 A breakers the player installs, then the
-- board unlinked and linked again.
--
-- Every gameplay step goes through the game's own right-click menu (the menu is built by the
-- game for the object, the option is found by its text and its handler is called as a click
-- does): the character walks, the timed actions run with their real length. The inverter is
-- placed with the furniture action. Game time then runs for more than an hour so that the
-- ten-minute and hourly events of the mod fire by themselves.
--
-- Fixtures, not player gestures: sandbox options, the teleport to the house, the items put
-- in the inventory, Electrical 10, zombies removed, and an inverter kept on without a power
-- source (holdPower). A menu option invoked by code proves its handler, not the mouse.
local H = {}
local S = { lines = {}, ok = true, tasks = {}, i = 0 }
local X = LiveWire.Extended

local function rec(ok, name, detail)
    if not ok then S.ok = false end
    S.lines[#S.lines + 1] = (ok and "PASS " or "FAIL ") .. name .. " - " .. tostring(detail or "")
end
local function info(name, detail) S.lines[#S.lines + 1] = "INFO " .. name .. " - " .. tostring(detail or "") end

-- ---------------------------------------------------------------- tasks
-- { name, run = fn, wait = seconds after the character is idle, until_ = fn, timeout = seconds }
local function task(t) S.tasks[#S.tasks + 1] = t end
local inverterEnding
-- Tasks inserted right after the running one, in order.
local function nextTasks(list)
    for k = #list, 1, -1 do table.insert(S.tasks, S.i + 1, list[k]) end
end

local function idle()
    local p = S.player
    if ISTimedActionQueue.isPlayerDoingAction(p) then return false end
    local q = ISTimedActionQueue.getTimedActionQueue(p)
    return not q or not q.queue or #q.queue == 0
end

local function noZombies()
    local p = S.player
    local zs = getCell():getZombieList()
    for i = zs:size() - 1, 0, -1 do
        local z = zs:get(i)
        if z and math.abs(z:getX() - p:getX()) < 80 and math.abs(z:getY() - p:getY()) < 80 then
            z:removeFromWorld(); z:removeFromSquare()
        end
    end
end

-- ---------------------------------------------------------------- the game's right-click menu
local function findOption(menu, want, depth)
    for _, opt in ipairs(menu.options or {}) do
        if want == "*first" then
            if not opt.notAvailable then return opt, menu end
        elseif string.sub(tostring(opt.name), 1, #want) == want then
            return opt, menu
        end
    end
    if depth <= 0 or want == "*first" then return nil end
    for _, opt in ipairs(menu.options or {}) do
        if opt.subOption then
            local sub = menu:getSubMenu(opt.subOption)
            if sub then
                local f, m = findOption(sub, want, depth - 1)
                if f then return f, m end
            end
        end
    end
    return nil
end

local function names(menu)
    local out = {}
    for _, opt in ipairs(menu.options or {}) do out[#out + 1] = tostring(opt.name) end
    return table.concat(out, " / ")
end

-- Right-click `obj`, follow `path` (option texts or prefixes; "*first" = first available
-- option) and select the last one. Returns true, or false and the reason.
local function click(obj, path)
    local num = S.player:getPlayerNum()
    local s = obj:getSquare()
    local x = isoToScreenX(num, s:getX() + 0.5, s:getY() + 0.5, s:getZ())
    local y = isoToScreenY(num, s:getX() + 0.5, s:getY() + 0.5, s:getZ())
    local menu = ISWorldObjectContextMenu.createMenu(num, { obj }, x, y)
    if not menu then return false, "no menu" end
    local cur, ok, why = menu, false, nil
    for n, want in ipairs(path) do
        local opt, owner = findOption(cur, want, 4)
        if not opt then why = "no option '" .. want .. "' among: " .. names(cur); break end
        if n == #path then
            if opt.notAvailable then
                why = "greyed out: " .. tostring(opt.name) .. " (" .. tostring(opt.toolTip and opt.toolTip.description) .. ")"
            elseif not opt.onSelect then
                why = "option without action: " .. tostring(opt.name)
            else
                opt.onSelect(opt.target, opt.param1, opt.param2, opt.param3, opt.param4, opt.param5, opt.param6,
                    opt.param7, opt.param8, opt.param9, opt.param10)
                ok = true
            end
        elseif opt.subOption then
            cur = owner:getSubMenu(opt.subOption)
            if not cur then why = "no submenu under " .. tostring(opt.name); break end
        else
            why = "no submenu under " .. tostring(opt.name); break
        end
    end
    menu:closeAll()
    return ok, why
end

-- A click as a task: the character then does the action; the result is logged.
local function clickTask(label, obj, path, opts)
    local t = { name = label, wait = 0.6, run = function()
        local ok, why = click(obj, path)
        if ok then info("click", label)
        elseif opts and opts.optional then info("click not possible: " .. label, why)
        else rec(false, "click: " .. label, why) end
    end }
    for k, v in pairs(opts or {}) do t[k] = v end
    return t
end

-- ---------------------------------------------------------------- world helpers
local function roomSquares(def)
    local out, cell = {}, getCell()
    local rooms = def:getRooms()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        local rects = room:getRects()
        for j = 0, rects:size() - 1 do
            local r = rects:get(j)
            for y = r:getY(), r:getY() + r:getH() - 1 do
                for x = r:getX(), r:getX() + r:getW() - 1 do
                    local sq = cell:getGridSquare(x, y, room:getZ())
                    if sq then out[#out + 1] = sq end
                end
            end
        end
    end
    return out
end

local function findHouse()
    local p = S.player
    local px, py = p:getX(), p:getY()
    local list = getWorld():getMetaGrid():getBuildings()
    local best, bestD
    for i = 0, list:size() - 1 do
        local def = list:get(i)
        local d = (def:getX() + def:getW() / 2 - px) ^ 2 + (def:getY() + def:getH() / 2 - py) ^ 2
        if d < 600 * 600 and (not bestD or d < bestD) then
            local up, ground = false, false
            local rooms = def:getRooms()
            for k = 0, rooms:size() - 1 do
                local z = rooms:get(k):getZ()
                if z >= 1 then up = true end
                if z == 0 then ground = true end
            end
            if up and ground and def:getW() >= 6 and def:getH() >= 6 then best, bestD = def, d end
        end
    end
    return best
end

local function loaded(def, margin)
    local cell = getCell()
    for _, c in ipairs({ { def:getX() - margin, def:getY() - margin }, { def:getX2() + margin, def:getY() - margin },
        { def:getX() - margin, def:getY2() + margin }, { def:getX2() + margin, def:getY2() + margin } }) do
        if not cell:getGridSquare(c[1], c[2], 0) then return false end
    end
    return true
end

local function houseBoard(def)
    local found
    for _, sq in ipairs(roomSquares(def)) do
        local o = X.Panel.onSquare(sq)
        if o and o:hasModData() and o:getModData().LWXHouse then found = o end
    end
    return found
end

local function freeGround(x, y)
    local cell = getCell()
    for r = 0, 6 do
        for dy = -r, r do
            for dx = -r, r do
                local sq = cell:getGridSquare(x + dx, y + dy, 0)
                if sq and sq:isFree(false) and not sq:getRoom() and not LiveWire.Marks.firstOnSquare(sq) then return sq end
            end
        end
    end
    return nil
end

local function holdPower(inv)
    local orig = LiveWire.Sim.updateAnchor
    LiveWire.Sim.updateAnchor = function(dev, on) return orig(dev, (dev and dev.id == inv.id) or on) end
    inv.state = "on"
    LiveWire.Sim.updateAnchor(inv, true); LiveWire.Registry.grid(inv.grid).powered = true
end

local function switches(def)
    local out, seen = {}, {}
    for _, sq in ipairs(roomSquares(def)) do
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if instanceof(o, "IsoLightSwitch") and not o:getCanBeModified() then
                local key = X.Adapters.identity(o)
                if key and not seen[key] then
                    seen[key] = true
                    out[#out + 1] = { key = key, sw = o, z = sq:getZ() }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

-- ---------------------------------------------------------------- reports
local function count(t) return S.player:getInventory():getCountTypeRecurse(t) end
local function inventory(label)
    info(label, "15A=" .. count("LiveWire.Breaker15") .. " 20A=" .. count("LiveWire.Breaker20")
        .. " 30A=" .. count("LiveWire.Breaker30") .. " wire=" .. count("Base.ElectricWire"))
end

local function record() return X.Panel.recordAt(S.bsq) end

local function slots(label)
    local r = record()
    if not r then info(label, "board not linked (no record)"); return end
    info(label, #r.slots .. " breakers, inverter state " .. tostring(LiveWire.Registry.device(S.inv.id) and LiveWire.Registry.device(S.inv.id).state))
    for _, s in ipairs(r.slots) do
        info(label, "module " .. s.pos .. " " .. s.amps .. "A prewired=" .. tostring(s.prewired == true)
            .. " off=" .. tostring(s.off) .. " tripped=" .. tostring(s.tripped) .. " load=" .. tostring(s.load)
            .. "W points=" .. X.Breakers.pointCount(s))
    end
end

local function lights(label)
    local on, dead = 0, 0
    for _, r in ipairs(S.rooms) do
        local sw = r.sw
        local p = X.Points.point(r.key)
        local slot = p and X.Points.slotOf(p)
        local blocked = X.Points.blocked(sw)
        if sw:isActivated() then on = on + 1 end
        if blocked then dead = dead + 1 end
        info(label, r.key .. " on=" .. tostring(sw:isActivated()) .. " cut=" .. tostring(blocked)
            .. " power=" .. tostring(sw:getSquare():haveElectricity())
            .. " wired=" .. (p and ("module " .. tostring(p.pos) .. (slot and (" " .. slot.amps .. "A") or " NO BREAKER")) or "no"))
    end
    info(label, on .. " of " .. #S.rooms .. " rooms lit, " .. dead .. " cut")
    return on, dead
end

-- Switch on by the vanilla menu every room light that is off.
local function switchOnTasks()
    local list = {}
    for _, r in ipairs(S.rooms) do
        if not r.sw:isActivated() then
            -- a room without a bulb offers no "Turn On": not a failure of the session
            list[#list + 1] = clickTask("Turn On " .. r.key, r.sw, { getText("ContextMenu_Turn_On") }, { optional = true })
        end
    end
    return list
end

local function itemName(fullType)
    local it = getScriptManager():FindItem(fullType)
    return it and it:getDisplayName() or fullType
end

-- Items lying on the floor of square `sq`, counted by full type.
local function onFloor(sq)
    local out = {}
    local list = sq:getWorldObjects()
    for i = 0, list:size() - 1 do
        local item = list:get(i):getItem()
        if item then out[item:getFullType()] = (out[item:getFullType()] or 0) + 1 end
    end
    return out
end

-- params.case = "inverter": the inverter is picked up with the furniture action, the game
-- runs until the mod forgets the board by itself (hourly), and what the board held must lie
-- on the floor under it.
inverterEnding = function()
    task({ name = "pick the inverter up", timeout = 120, wait = 1, run = function()
        inventory("before picking the inverter up")
        luautils.walkAdj(S.player, S.asq, true)
        ISTimedActionQueue.add(ISMoveablesAction:new(S.player, S.asq, "pickup", "batman_livewire_01_12", S.invObj, nil, nil, nil))
    end })
    task({ name = "inverter in the inventory", run = function()
        rec(count("Base.Mov_LiveWire_Inverter") >= 1, "inverter picked up by the furniture action", count("Base.Mov_LiveWire_Inverter"))
        rec(record() ~= nil, "the board is still remembered right after")
        S.hour = getGameTime():getWorldAgeHours()
        UIManager.getSpeedControls():SetCurrentGameSpeed(4)
    end })
    task({ name = "until the mod forgets the board", run = function() end, timeout = 400,
        until_ = function() return record() == nil or getGameTime():getWorldAgeHours() - S.hour >= 1.3 end })
    task({ name = "after the board was forgotten", wait = 2, run = function()
        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
        info("game time elapsed", string.format("%.2f h", getGameTime():getWorldAgeHours() - S.hour))
        rec(record() == nil, "the board was forgotten by the hourly check")
        local floor = onFloor(S.bsq)
        info("on the floor under the board", "15A=" .. tostring(floor["LiveWire.Breaker15"] or 0) .. " 20A="
            .. tostring(floor["LiveWire.Breaker20"] or 0) .. " 30A=" .. tostring(floor["LiveWire.Breaker30"] or 0)
            .. " wire=" .. tostring(floor["Base.ElectricWire"] or 0))
        rec((floor["LiveWire.Breaker15"] or 0) == 2, "my two 15 A breakers lie on the floor under the board", floor["LiveWire.Breaker15"])
        rec((floor["Base.ElectricWire"] or 0) > 0, "the wire lies on the floor under the board", floor["Base.ElectricWire"])
        rec(S.lastNote == "IGUI_LWX_BoardOrphaned", "the player nearby is told", S.lastNote)
        local drained = X.Data.table().drainedHouses
        info("house marked drained", tostring(drained and drained[X.Buildings.key(S.house)]))
        inventory("inventory (nothing given to the player)")
        rec(getLuaDebuggerErrorCount() == S.errors, "no Lua error", getLuaDebuggerErrorCount() - S.errors)
    end })
end

-- ---------------------------------------------------------------- the session
local function plan()
    task({ name = "travel", run = function() end, wait = 3, timeout = 60,
        until_ = function() return loaded(S.house, 24) end })

    task({ name = "find the house board, place the inverter", run = function()
        local board = houseBoard(S.house)
        rec(board ~= nil, "the house got a board when it loaded", X.Buildings.key(S.house))
        if not board then S.tasks = {}; return end
        S.board, S.bsq = board, board:getSquare()
        info("house board", board:getSprite():getName() .. " at " .. S.bsq:getX() .. "," .. S.bsq:getY() .. "," .. S.bsq:getZ())
        S.rooms = switches(S.house)
        info("rooms with a wall switch", #S.rooms)
        local asq = freeGround(S.bsq:getX(), S.bsq:getY() - 6) or freeGround(S.bsq:getX() - 6, S.bsq:getY())
        if not asq then rec(false, "free ground for the inverter"); S.tasks = {}; return end
        S.asq = asq
        local name = "batman_livewire_01_12"
        local props = ISMoveableSpriteProps.new(getSprite(name))
        local item = S.player:getInventory():AddItem("Base.Mov_LiveWire_Inverter")
        luautils.walkAdj(S.player, asq, true)
        ISTimedActionQueue.add(ISMoveablesAction:new(S.player, asq, "place", name, nil,
            props:getFaceDirectionFromSpriteName(name), item, nil))
    end, wait = 1, timeout = 120 })

    task({ name = "inverter placed", run = function()
        local objs = S.asq:getObjects()
        for i = 0, objs:size() - 1 do
            local m = LiveWire.Marks.get(objs:get(i))
            if m then S.invObj, S.inv = objs:get(i), LiveWire.Registry.device(m.id) end
        end
        rec(S.inv ~= nil, "inverter placed by the furniture action")
        if not S.inv then S.tasks = {}; return end
        holdPower(S.inv)
        nextTasks({ clickTask("board: Link to an inverter", S.board,
            { getText("ContextMenu_LWX_LinkPanel"), "*first" }, { timeout = 120 }) })
    end })

    task({ name = "linked", run = function()
        local r = record()
        rec(r ~= nil and r.prewired == true, "board linked through its menu, prewired", r and #r.slots)
        if not r then S.tasks = {}; return end
        slots("prewired")
        nextTasks(switchOnTasks())
    end })

    task({ name = "baseline", wait = 3, run = function()
        local on = lights("baseline: prewired, lights switched on by the menu")
        S.baseOn = on
        rec(on > 0, "rooms lit on the prewired breakers", on .. "/" .. #S.rooms)
        -- ground floor: remove the prewired breakers of the room lights; upper floor: unwire them
        local list, removed = {}, {}
        local r = record()
        for _, room in ipairs(S.rooms) do
            local pt = X.Points.point(room.key)
            local slot = pt and X.Points.slotOf(pt)
            if slot and room.z == 0 and not removed[pt.pos] then
                removed[pt.pos] = true
                list[#list + 1] = clickTask("board: remove the breaker of module " .. pt.pos, S.board,
                    { getText("ContextMenu_LWX_RemoveBreaker", tostring(pt.pos), itemName(slot.type)) }, { timeout = 120 })
            elseif slot and room.z ~= 0 then
                list[#list + 1] = clickTask("switch " .. room.key .. ": unwire from module " .. pt.pos, room.sw,
                    { getText("ContextMenu_LWX_DisconnectPoint", tostring(pt.pos)) }, { timeout = 120 })
            end
        end
        nextTasks(list)
    end })

    task({ name = "install my 15 A breakers", run = function()
        inventory("after removing and unwiring")
        slots("after removing and unwiring")
        S.before = {}
        for _, s in ipairs(record().slots) do S.before[s.pos] = true end
        S.player:getInventory():AddItems("LiveWire.Breaker15", 2)
        local path = { getText("ContextMenu_LWX_InstallBreaker"), itemName("LiveWire.Breaker15") }
        nextTasks({ clickTask("board: install a 15 A breaker (1)", S.board, path, { timeout = 120 }),
            clickTask("board: install a 15 A breaker (2)", S.board, path, { timeout = 120 }) })
    end })

    task({ name = "wire the room lights to my breakers", run = function()
        local mine = {}
        for _, s in ipairs(record().slots) do
            if not S.before[s.pos] then mine[#mine + 1] = s end
        end
        rec(#mine == 2, "two 15 A breakers installed through the menu", #mine)
        if #mine < 2 then S.tasks = {}; return end
        S.mine = mine
        local list = {}
        for _, room in ipairs(S.rooms) do
            local slot = room.z ~= 0 and mine[2] or mine[1]
            list[#list + 1] = clickTask("switch " .. room.key .. ": wire to module " .. slot.pos, room.sw,
                { getText("ContextMenu_LWX_ConnectPoint"), "*first", X.Menu.slotLabel(slot) }, { timeout = 120 })
        end
        nextTasks(list)
    end })

    task({ name = "after rewiring", wait = 3, run = function()
        slots("after rewiring on my 15 A breakers")
        inventory("after rewiring")
        lights("after rewiring, before touching the switches")
        nextTasks(switchOnTasks())
    end })

    task({ name = "lights on my breakers", wait = 3, run = function()
        local on, dead = lights("lights on my 15 A breakers, switched on by the menu")
        rec(on == S.baseOn and dead == 0, "the same rooms lit on the 15 A breakers", on .. "/" .. S.baseOn .. ", " .. dead .. " cut")
        if S.case == "inverter" then
            -- the other ending: the player picks the inverter up instead of unlinking the board
            for k = #S.tasks, S.i + 1, -1 do table.remove(S.tasks, k) end
            inverterEnding()
            return
        end
        S.hour = getGameTime():getWorldAgeHours()
        UIManager.getSpeedControls():SetCurrentGameSpeed(4)
    end })

    task({ name = "an hour and a quarter of game time", run = function() end, timeout = 400,
        until_ = function() return getGameTime():getWorldAgeHours() - S.hour >= 1.25 end })

    task({ name = "after the game events", wait = 2, run = function()
        UIManager.getSpeedControls():SetCurrentGameSpeed(1)
        info("game time elapsed", string.format("%.2f h", getGameTime():getWorldAgeHours() - S.hour))
        slots("after 1 h 15 of game time (loads measured by the mod itself)")
        local on, dead = lights("after 1 h 15 of game time")
        rec(on == S.baseOn and dead == 0, "the lights still work after the hourly events", on .. "/" .. S.baseOn)
        local r = record()
        local total = 0
        for _, s in ipairs(S.mine) do total = total + (s.load or 0) end
        rec(r ~= nil and total > 0, "my 15 A breakers show a load", total .. " W")
        nextTasks({ clickTask("board: Open the breaker board", S.board, { getText("ContextMenu_LWX_OpenBoard") }) })
    end })

    task({ name = "board window", wait = 2, run = function() takeScreenshot("board-window-15A.png") end })

    task({ name = "unlink", wait = 1, run = function()
        inventory("before unlinking")
        nextTasks({ clickTask("board: Unlink the breaker board", S.board, { getText("ContextMenu_LWX_UnlinkPanel") }, { timeout = 120 }) })
    end })

    task({ name = "link again", wait = 2, run = function()
        rec(record() == nil, "board unlinked through its menu")
        inventory("after unlinking")
        rec(count("LiveWire.Breaker15") == 2, "my two 15 A breakers came back when unlinking by the menu", count("LiveWire.Breaker15"))
        local drained = X.Data.table().drainedHouses
        info("house marked drained", tostring(drained and drained[X.Buildings.key(S.house)]))
        nextTasks({ clickTask("board: Link to an inverter (again)", S.board,
            { getText("ContextMenu_LWX_LinkPanel"), "*first" }, { timeout = 120 }) })
    end })

    task({ name = "after linking again", wait = 3, run = function()
        slots("after linking again")
        rec(S.lastNote == "IGUI_LWX_BoardEmpty", "the empty board warns when linked again", S.lastNote)
        lights("after linking again, before touching the switches")
        nextTasks(switchOnTasks())
    end })

    task({ name = "end", wait = 3, run = function()
        lights("after linking again, switched on by the menu")
        rec(getLuaDebuggerErrorCount() == S.errors, "no Lua error", getLuaDebuggerErrorCount() - S.errors)
    end })
end

function H.start(ctx)
    S.player, S.ctx = getPlayer(), ctx
    S.case = ctx.params and ctx.params.case
    S.errors = getLuaDebuggerErrorCount()
    local p = S.player
    rec(X ~= nil and X.Data and X.Data.registered == true, "sub-mod loaded and provider registered")
    getSandboxOptions():getOptionByName("LiveWireExtended.HouseBoardPercent"):setValue(100)
    getSandboxOptions():getOptionByName("ElecShutModifier"):setValue(0)
    getSandboxOptions():getOptionByName("LiveWire.ConsumptionProfile"):setValue(2)
    SandboxVars.LiveWire.ConsumptionProfile = 2
    p:setPerkLevelDebug(Perks.Electricity, 10)
    p:setGodMod(true)
    p:setInvisible(true)
    local inv = p:getInventory()
    inv:AddItems("Base.ElectricWire", 300)
    if count("LiveWire.VoltageTester") == 0 then inv:AddItem("LiveWire.VoltageTester") end
    inv:AddItem("Base.Screwdriver")
    local orig = LiveWire.notify
    LiveWire.notify = function(pl, key, args, bad)
        info("message shown", tostring(key) .. " " .. tostring(args and args[1] or ""))
        S.lastNote = key
        return orig(pl, key, args, bad)
    end
    local def = findHouse()
    if not def then rec(false, "two-floor house within 600 squares"); return true end
    S.house = def
    info("house", string.format("%d,%d %dx%d", def:getX(), def:getY(), def:getW(), def:getH()))
    p:setX(def:getX() - 4); p:setY(def:getY() + math.floor(def:getH() / 2))
    p:setLastX(p:getX()); p:setLastY(p:getY())
    plan()
    return true
end

function H.done(ctx)
    if not S.house then return true end
    noZombies()
    local now = getTimestampMs()
    local t = S.tasks[S.i]
    if t then
        local elapsed = (now - S.at) / 1000
        local waiting = not idle() or (t.until_ and not t.until_())
        if waiting and elapsed < (t.timeout or 60) then S.idleAt = nil; return false end
        if waiting then
            rec(false, "task finished in time: " .. tostring(t.name), string.format("%.0f s", elapsed))
            ISTimedActionQueue.clear(S.player)
        end
        S.idleAt = S.idleAt or now
        if (now - S.idleAt) / 1000 < (t.wait or 0.6) then return false end
    end
    S.i = S.i + 1
    local nextTask = S.tasks[S.i]
    if not nextTask then return true end
    S.at, S.idleAt = now, nil
    nextTask.run()
    return false
end

function H.result(ctx)
    return { ok = S.ok, summary = "LiveWire Extended player session", lines = S.lines }
end
return H
