if isClient() then return end
-- LiveWire Extended: breaker boards on the authority (D-35). Linked through LWX_Linked;
-- the record keeps the board size and its breakers:
--   panels["x,y,z"] = { x, y, z, inv = inverterId, size = 8|16|24, slots = { ... } }
require "LiveWireExtended/LWX_Linked"
require "LiveWireExtended/LWX_Panel"
require "LiveWireExtended/LWX_Breakers"
require "LiveWireExtended/LWX_Connect"

local X = LiveWire.Extended
local P = X.Panel
local PS = {}
X.Panels = PS

P.kind.onLink = function(record, dev, key, obj)
    record.size = P.size(obj) or 8
    record.slots = {}
    -- a weatherproof box remembers the side of its wall (P.siteOf, also read by the clients)
    local spr = obj and obj:getSprite()
    local dx, dy = P.acrossWall(spr and spr:getName())
    record.wall = dx and { dx, dy } or nil
    -- D-44, D-62: no radius anymore, the inverter powers the site of the board's wall face
    X.Connect.connectSite(dev, P.siteOf(record), key)
end

local previousForget = P.kind.onForget
P.kind.onForget = function(record, key)
    if previousForget then previousForget(record, key) end
    local e = record.inv and X.Data.entry(record.inv)
    if e and e.areas then
        X.Connect.commit(record.inv, function(entry)
            for k, a in pairs(entry.areas) do
                if a.via == key then entry.areas[k] = nil end
            end
        end)
    end
end

function PS.link(character, obj, invObj)
    if not P.isPanel(obj) then return false end
    return X.Linked.link(character, obj, invObj)
end

-- A prewired breaker of a house board went to a player: its house is drained, its board is
-- never prewired again (LWX_HousesServer), so that linking it again cannot make breakers out
-- of nothing.
local function drain(record)
    if not record.house then return end
    local t = X.Data.table()
    t.drainedHouses = t.drainedHouses or {}
    t.drainedHouses[record.house] = true
end

-- Every breaker and twilight switch of the board, handed out one by one through give(fullType),
-- the prewired breakers of a house board too (drain). Returns the number of breakers.
local function handOut(record, give)
    local n, drained = 0, false
    for _, slot in ipairs(record.slots or {}) do
        give(slot.type)
        n = n + 1
        if slot.prewired then drained = true end
        if slot.twilight then give(X.Breakers.TWILIGHT_ITEM) end
    end
    if drained then drain(record) end
    return n
end

-- They come back to the player when the board leaves its link (unlinked or picked up).
function PS.giveBack(record, character)
    if not character then return end
    local n = handOut(record, function(fullType) LiveWire.API.giveItem(character, fullType) end)
    if n > 0 then LiveWire.notify(character, "IGUI_LWX_BreakersBack", { tostring(n) }) end
    -- the wire of the appliances wired to its breakers (LWX_PointsServer, onForget)
    LiveWire.API.returnWires(character, record.pointWires)
end
P.kind.onPickedUp = PS.giveBack
P.kind.onUnlinked = PS.giveBack

-- The inverter of the board is gone (picked up, moved, destroyed, coupled): no player unlinked
-- the board, so its breakers, twilight switches and wire (its link and its wired appliances)
-- are left on the floor under it, and the players nearby are told.
function PS.leaveOnFloor(record)
    local sq = getCell():getGridSquare(record.x, record.y, record.z)
    if not sq then return end
    local function drop(fullType)
        sq:AddWorldInventoryItem(fullType, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
    end
    local n = handOut(record, drop)
    local wires = X.Linked.wires(record) + (tonumber(record.pointWires) or 0)
    for _ = 1, wires do drop(X.WIRE) end
    if n > 0 or wires > 0 then
        LiveWire.notifyNear(record.x, record.y, record.z, 20, "IGUI_LWX_BoardOrphaned", { tostring(n), tostring(wires) }, true)
    end
    X.log("board " .. record.x .. "," .. record.y .. "," .. record.z .. " lost its inverter: " .. n
        .. " breakers and " .. wires .. " wires left on the floor")
end
P.kind.onOrphaned = PS.leaveOnFloor

-- A board linked without a breaker (a crafted one, or a house board whose breakers were taken
-- out): its site is served, so nothing there has current until breakers are installed (D-37).
P.kind.onLinked = function(record, character)
    if #(record.slots or {}) == 0 then LiveWire.notify(character, "IGUI_LWX_BoardEmpty", {}, true) end
end

function PS.unlink(character, obj)
    if not P.isPanel(obj) then return false end
    return X.Linked.unlink(character, obj)
end

local function transmit()
    X.Data.touch()
    if isServer() then ModData.transmit(X.DATA_KEY) end
end

-- Install a breaker item of `fullType` in board `obj`, in module `at` or the first free one.
function PS.installBreaker(character, obj, fullType, at)
    local B = X.Breakers
    local ok, why, arg = B.checkInstall(character, obj, fullType, at)
    if not ok then
        LiveWire.notify(character, why, { arg }, true)
        return false
    end
    if not LiveWire.API.consume(character, fullType, 1) then return false end
    local t, pos = B.TYPES[fullType], why
    local record = P.recordAt(obj:getSquare())
    local slot = { type = fullType, pos = pos, poles = t.poles, amps = t.amps, volts = t.volts,
        label = "", off = false, tripped = false, points = {} }
    local slots, at = record.slots, #record.slots + 1
    for i, s in ipairs(slots) do
        if s.pos > pos then at = i; break end
    end
    table.insert(slots, at, slot)
    transmit()
    LiveWire.notify(character, "IGUI_LWX_BreakerInstalled", { tostring(t.amps), tostring(t.volts) })
    -- a new breaker controls nothing yet: say so now, not only when its lever is pulled
    LiveWire.notify(character, "IGUI_LWX_BreakerNoPoints", { tostring(pos) })
    X.log("breaker " .. fullType .. " installed at module " .. pos .. " of board " .. record.x .. "," .. record.y .. "," .. record.z)
    return true
end

-- Remove the breaker whose first module is `pos`; the item goes back to the character.
function PS.removeBreaker(character, obj, pos)
    local record = P.isPanel(obj) and P.recordAt(obj:getSquare())
    if not record then return false end
    local slot, i = X.Breakers.slotAt(record, tonumber(pos))
    if not slot then return false end
    if not LiveWire.API.screwdriver(character) then
        LiveWire.notify(character, "Tooltip_LW_NeedScrewdriver", {}, true)
        return false
    end
    table.remove(record.slots, i)
    if slot.prewired then drain(record) end
    local unwired = X.Breakers.pointCount(slot)  -- before its points are dropped
    if PS.onBreakerRemoved then PS.onBreakerRemoved(record, slot, character) end
    LiveWire.API.giveItem(character, slot.type)
    transmit()
    if unwired > 0 then
        -- in a served site, an appliance wired to no breaker has no current (D-37)
        LiveWire.notify(character, "IGUI_LWX_BreakerRemovedPoints", { tostring(unwired) }, true)
    else
        LiveWire.notify(character, "IGUI_LWX_BreakerRemoved", {})
    end
    X.log("breaker removed from module " .. slot.pos .. " of board " .. record.x .. "," .. record.y .. "," .. record.z)
    return true
end

-- Enlarge board `obj` one size on its spot (D-55). The authority checks the rules again,
-- takes the materials, puts the tile of the next size on the same face and updates the
-- record. Breakers, labels and wired appliances stay on the board.
function PS.enlarge(character, obj)
    local ok, why, arg = P.enlargeCheck(character, obj)
    local record = ok and P.recordAt(obj:getSquare())
    if ok and not record then ok, why = false, "Tooltip_LWX_PanelNotLinked" end
    if not ok then
        LiveWire.notify(character, why, { arg }, true)
        return false
    end
    local nextIndex = P.enlargedIndex(P.tileIndex(obj))
    for _, item in ipairs(P.ENLARGE_COST.items) do
        if not LiveWire.API.consume(character, item[1], item[2]) then return false end
    end
    obj:setSpriteFromName(X.Terminal.SHEET .. "_" .. nextIndex)
    if isServer() then obj:transmitUpdatedSpriteToClients() end
    record.size = P.SIZES[nextIndex]
    transmit()
    LiveWire.notify(character, "IGUI_LWX_Enlarged", { tostring(record.size) })
    X.log("board " .. record.x .. "," .. record.y .. "," .. record.z .. " enlarged to " .. record.size .. " modules")
    return true
end
