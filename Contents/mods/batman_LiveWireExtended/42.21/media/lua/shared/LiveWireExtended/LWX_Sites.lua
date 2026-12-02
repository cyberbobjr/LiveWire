-- LiveWire Extended: the place ("site") a square belongs to (D-62), the one rule of the
-- breaker boards: where one may hang, and what it serves. Same answer on a client, in solo
-- and on a dedicated server, from engine data only (no other mod's API):
--   1. a room of the map (IsoMetaGrid:getRoomAt, which never returns an "emptyoutside" room,
--      IsoMetaChunk.java:273) gives its building: map houses, a cellar with the house over it
--      (X.Buildings.houseOf), rooms drawn by BuildingRoomsEditor. A derelict
--      room (no public grid, IsoGridSquare.isNoPower) stays inside;
--   2. else, on the ground or above, a closed and roofed world region (IsoWorldRegion
--      isPlayerRoom) is a player enclosure; the engine has one region per floor, the site
--      joins the closed and roofed regions stacked above and below it (a player house, every
--      floor), and the cellars dug under it that no map house covers (a Basement Building
--      cellar under a player house). The engine turns it into a
--      userDefined building outside a dedicated server only (IsoRegions.java:217): rooms
--      flagged RoomDef:isUserDefined() are read through their region on every side.
-- Sites are plain tables made on demand; a world region is never kept across calls (the
-- engine swaps its region buffers).
--   { kind = "building", def = BuildingDef, x, y, z }
--   { kind = "enclosure", region = IsoWorldRegion, x, y, z }
require "LiveWireExtended/LWX_Buildings"

local X = LiveWire.Extended
local S = {}
X.Sites = S

S.MAX_SQUARES = 2000   -- an enclosure walk stops there

local function regionAt(x, y, z)
    if z < 0 or not IsoRegions then return nil end
    local region = IsoRegions.getIsoWorldRegion(x, y, z)
    if region and region:isPlayerRoom() then return region end
    return nil
end

-- A cellar of its own: the building wholly under the ground at (x, y, z) that no map house
-- covers (X.Buildings.houseOf), or nil. A cellar dug by a mod under a player house, or under
-- nothing.
local function freeCellarAt(x, y, z)
    if z >= 0 then return nil end
    local room = getWorld():getMetaGrid():getRoomAt(x, y, z)
    local def = room and not room:isUserDefined() and room:getBuilding()
    if def and def:getMaxLevel() < 0 and X.Buildings.houseOf(def) == def then return def end
    return nil
end

-- Player enclosure standing over free cellar `def` (through the cellars stacked over it), as a
-- site seeded on its ground floor, or nil. Walls change: the seed square is kept a few seconds
-- only, never the region.
local OVER, OVER_TTL_MS = {}, 5000
local function searchOver(def)
    local B = X.Buildings
    local seen, queue, head = { [B.bounds(def)] = true }, { def }, 1
    local hit
    while queue[head] and not hit do
        local top = queue[head]:getMaxLevel()
        B.eachRoomSquare(queue[head], top, function(x, y)
            if top == -1 then
                if regionAt(x, y, 0) then hit = { x, y }; return true end
                return false
            end
            local up = freeCellarAt(x, y, top + 1)
            if up and not seen[B.bounds(up)] then
                seen[B.bounds(up)] = true
                queue[#queue + 1] = up
            end
            return false
        end)
        head = head + 1
    end
    return hit
end
local function enclosureOver(def)
    local now = getTimestampMs and getTimestampMs() or nil
    local ck = X.Buildings.bounds(def)
    local c = now and OVER[ck]
    local seed
    if c and now - c.at < OVER_TTL_MS then
        seed = c.seed
    else
        seed = searchOver(def) or false
        if now then OVER[ck] = { seed = seed, at = now } end
    end
    local region = seed and regionAt(seed[1], seed[2], 0)
    if not region then return nil end
    return { kind = "enclosure", region = region, x = seed[1], y = seed[2], z = 0 }
end

-- Site of square (x, y, z), or nil when the square is not inside. A cellar under a player
-- house (no map house over it) is a part of that house: its site is the enclosure over it.
function S.at(x, y, z)
    local room = getWorld():getMetaGrid():getRoomAt(x, y, z)
    if room and not room:isUserDefined() then
        local def = room:getBuilding()
        if def then
            local house = X.Buildings.houseOf(def)
            local over = house == def and def:getMaxLevel() < 0 and enclosureOver(def)
            if over then return over end
            return { kind = "building", def = house, x = x, y = y, z = z }
        end
    end
    local region = regionAt(x, y, z)
    if region then return { kind = "enclosure", region = region, x = x, y = y, z = z } end
    return nil
end


-- Squares of an enclosure: { { x, y, z } }, at most MAX_SQUARES. A walk over the squares of the
-- same region on a floor; a square whose square above or below lies in a closed and roofed
-- region brings that region in (the floors of one player house).
local STEPS = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
local function fill(site)
    local out, seen, queue, head = {}, {}, { { site.x, site.y, site.z, site.region } }, 1
    seen[site.x .. "," .. site.y .. "," .. site.z] = true
    while queue[head] and #out < S.MAX_SQUARES do
        local p = queue[head]
        head = head + 1
        out[#out + 1] = p
        for _, d in ipairs(STEPS) do
            local nx, ny, nz = p[1] + d[1], p[2] + d[2], p[3] + d[3]
            local k = nx .. "," .. ny .. "," .. nz
            if not seen[k] then
                local r = regionAt(nx, ny, nz)
                -- same floor: the same region only; another floor: any closed and roofed one
                if r and (d[3] ~= 0 or r == p[4]) then
                    seen[k] = true
                    queue[#queue + 1] = { nx, ny, nz, r }
                end
            end
        end
    end
    return out
end

-- First square of an enclosure (lowest floor, then smallest y, then x): its key and label.
local function corner(squares)
    local best = squares[1]
    for _, p in ipairs(squares) do
        if p[3] < best[3] or (p[3] == best[3] and (p[2] < best[2] or (p[2] == best[2] and p[1] < best[1]))) then
            best = p
        end
    end
    return best
end

-- Squares of the free cellars under enclosure squares `squares` (and of the cellars stacked
-- under them): { { x, y, z } }. A cellar counts with the enclosure S.at gives for it, so a
-- cellar reaching under two player houses belongs to one of them only.
local function cellarSquares(squares)
    local B = X.Buildings
    local ground, out, seen, queue, head = {}, {}, {}, {}, 1
    for _, p in ipairs(squares) do
        if p[3] == 0 then ground[p[1] .. "," .. p[2]] = true end
    end
    local function look(x, y, z)
        local def = freeCellarAt(x, y, z)
        if not def or seen[B.bounds(def)] then return end
        seen[B.bounds(def)] = true
        local over = enclosureOver(def)
        if over and ground[over.x .. "," .. over.y] then queue[#queue + 1] = def end
    end
    for _, p in ipairs(squares) do
        if p[3] == 0 then look(p[1], p[2], -1) end
    end
    while queue[head] do
        local def = queue[head]
        local low = def:getMinLevel()
        head = head + 1
        B.eachRoomSquare(def, nil, function(x, y, room)
            out[#out + 1] = { x, y, room:getZ() }
            if room:getZ() == low then look(x, y, low - 1) end
            return false
        end)
    end
    return out
end

-- Every square of an enclosure site: its floors (fill), then the cellars under it. The key and
-- the label of the site stay those of its floors (corner of fill): saved keys do not move.
local function whole(site)
    local squares = fill(site)
    for _, p in ipairs(cellarSquares(squares)) do squares[#squares + 1] = p end
    return squares
end

-- Stable key of a site: "b:x,y" for a building (X.Buildings.key), "e:x,y,z" for an enclosure
-- (its first square).
function S.key(site)
    if site.kind == "building" then return X.Buildings.key(site.def) end
    local c = corner(fill(site))
    return "e:" .. c[1] .. "," .. c[2] .. "," .. c[3]
end

-- Is square (x, y, z) a part of a map building outside its rooms: a yard or porch room
-- ("emptyoutside"), or a square on the edge of one of its rooms (a porch drawn in no room,
-- IsoMetaChunk.getAssociatedBuildingAt: rooms grown by one square)? Map data, the same on
-- every side.
function S.mapOutside(x, y, z)
    local grid = getWorld():getMetaGrid()
    return grid:getEmptyOutsideAt(x, y, z) ~= nil or grid:getAssociatedBuildingAt(x, y) ~= nil
end

-- Are sites a and b one place?
function S.same(a, b)
    if not a or not b or a.kind ~= b.kind then return false end
    if a.kind == "building" then return X.Buildings.key(a.def) == X.Buildings.key(b.def) end
    return S.key(a) == S.key(b)
end

-- Calls fn(x, y, z) once for every square of the site: the rooms of a building on every floor,
-- or the floors of an enclosure and the cellars under it.
function S.eachSquare(site, fn)
    if site.kind == "building" then
        for _, room in ipairs(X.Buildings.roomsOf(site.def)) do
            for _, r in ipairs(room.rects) do
                for y = r.y, r.y + r.h - 1 do
                    for x = r.x, r.x + r.w - 1 do fn(x, y, room.z) end
                end
            end
        end
        return
    end
    for _, p in ipairs(whole(site)) do fn(p[1], p[2], p[3]) end
end

-- Set of the squares of a site ("x,y,z" -> true), for repeated membership tests.
function S.squareSet(site)
    local set = {}
    S.eachSquare(site, function(x, y, z) set[x .. "," .. y .. "," .. z] = true end)
    return set
end

-- Rooms of a site as X.Buildings.roomsOf gives them ({ { z, rects = { { x, y, w, h } } } }):
-- an enclosure gives one room per floor, of one-row rectangles.
local function rowRects(rows)
    local rects = {}
    for y, xs in pairs(rows) do
        table.sort(xs)
        local start, last = xs[1], xs[1]
        for i = 2, #xs + 1 do
            local x = xs[i]
            if x ~= last + 1 then
                rects[#rects + 1] = { x = start, y = y, w = last - start + 1, h = 1 }
                start = x
            end
            last = x
        end
    end
    return rects
end

function S.rooms(site)
    if site.kind == "building" then return X.Buildings.roomsOf(site.def) end
    local floors, out = {}, {}
    for _, p in ipairs(whole(site)) do
        local rows = floors[p[3]] or {}
        floors[p[3]] = rows
        local row = rows[p[2]] or {}
        rows[p[2]] = row
        row[#row + 1] = p[1]
    end
    for z, rows in pairs(floors) do out[#out + 1] = { z = z, rects = rowRects(rows) } end
    return out
end

-- Powered area of a site for inverter `id` (X.Buildings.footprint), or nil.
function S.area(site, id)
    if site.kind == "building" then return X.Buildings.area(site.def, id) end
    local c = corner(fill(site))
    return X.Buildings.footprint(S.rooms(site), { x = c[1], y = c[2] }, id)
end
