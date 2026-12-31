local _,S=...
-- Groups complete writs by zone, orders the zones and splits them into trips that
-- fit the bags. Every writ needs its blank and its item in the bags until hand-in.
S.goods={}
for _,r in pairs(S.quests) do S.goods[r.options[1].id]=r end

function S.zoneName(map)
 local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
 return info and info.name and info.name~="" and info.name or S.zones[map].name
end

-- Crossing the sea always costs more than any distance within a continent.
local SEA=30000
local function gap(a,b)
 if a.land~=b.land then return SEA end
 return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end

-- The order must not change halfway through a trip, so the start only moves in a
-- resting area or at a mailbox.
local capital={Alliance={land=0,x=-8800,y=630},Horde={land=1,x=1600,y=-4400}}
function S.markStart()
 if not (UnitPosition and ((IsResting and IsResting()) or S.mailOpen)) then return end
 local x,y,_,land=UnitPosition("player")
 if issecretvalue and (issecretvalue(x) or issecretvalue(land)) then return end
 if x and y and (land==0 or land==1) then SnabCharacterDB.routeFrom={x=x,y=y,land=land} end
end

local function nearest(list,from)
 local best,bestGap
 for i,z in ipairs(list) do
  local d=gap(from,z.at)
  if not bestGap or d<bestGap or (d==bestGap and z.map<list[best].map) then best,bestGap=i,d end
 end
 return best,bestGap
end
-- Shortest open path through at most seven zones: nearest neighbour, then 2-opt.
local function path(list,from)
 local order={}
 while #list>0 do
  local z=table.remove(list,(nearest(list,from)))
  order[#order+1]=z
  from=z.at
 end
 return order
end
local function shorten(order,from)
 local function at(i) return i==0 and from or order[i].at end
 local better=true
 while better do
  better=false
  for i=1,#order-1 do
   for j=i+1,#order do
    local old,new=gap(at(i-1),at(i)),gap(at(i-1),at(j))
    if j<#order then
     old=old+gap(at(j),at(j+1))
     new=new+gap(at(i),at(j+1))
    end
    if new<old-1 then
     local a,b=i,j
     while a<b do order[a],order[b]=order[b],order[a]; a=a+1; b=b-1 end
     better=true
    end
   end
  end
 end
 return order
end
-- Finish the nearest region before moving on. A pinned zone always goes first.
local function arrange(zones,from,pinned)
 local regions,order={},{}
 for _,z in ipairs(zones) do
  local g=regions[z.at.region] or {}
  regions[z.at.region]=g
  g[#g+1]=z
 end
 local function visit(id)
  for _,z in ipairs(shorten(path(regions[id],from),from)) do
   order[#order+1]=z
   from=z.at
  end
  regions[id]=nil
 end
 if pinned then
  local g=regions[pinned.at.region]
  for i,z in ipairs(g) do if z==pinned then table.remove(g,i); break end end
  order[1]=pinned
  from=pinned.at
  visit(pinned.at.region)
 end
 while next(regions) do
  local best,bestGap
  for id,g in pairs(regions) do
   local _,d=nearest(g,from)
   if not bestGap or d<bestGap or (d==bestGap and id<best) then best,bestGap=id,d end
  end
  visit(best)
 end
 return order
end

local function slots(o)
 if o.qty==1 then return 1 end
 local size=C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(o.id)
 return math.ceil(o.qty/(size and size>0 and size or o.qty))
end
local function add(group,kit)
 group.kits[#group.kits+1]=kit
 group.rep=group.rep+kit.r.rep
 group.slots=group.slots+kit.slots
 group.fetch=group.fetch+kit.fetch
end
local function sum(kits)
 local n=0
 for _,k in ipairs(kits) do n=n+k.slots end
 return n
end

function S.route()
 local level=UnitLevel("player")
 local byMap,zones={},{}
 local route={trips={},partial={},kits=0,rep=0,room=S.free}
 for _,r in ipairs(S.catalog) do
  if r.quest and not S.done[r.quest] and level>=r.level then
   local o=r.options[1]
   local kit={r=r,place=S.places[r.quest],base=S.cost(r.id,1,true),item=S.cost(o.id,o.qty,true)}
   local blank,goods=kit.base.need==0,kit.item.need==0
   if blank then
    -- Parts already carried free their slots if another trip needs the space.
    -- Spare stacks of the same item stay where they are.
    route.room=route.room+math.min(S.used[r.id] or 0,1)+math.min(S.used[o.id] or 0,slots(kit.item))
   end
   if blank and goods then
    kit.slots,kit.fetch,kit.letters=0,0,0
    for _,part in ipairs({kit.base,kit.item}) do
     local n=slots(part)
     kit.slots=kit.slots+n
     if S.away(part) then kit.fetch=kit.fetch+n end
     if part.mail>0 then kit.letters=kit.letters+n end
    end
    local z=byMap[kit.place.map]
    if not z then
     z={map=kit.place.map,at=S.zones[kit.place.map],kits={},rep=0,slots=0,fetch=0}
     byMap[z.map]=z
     zones[#zones+1]=z
    end
    add(z,kit)
    route.kits=route.kits+1
    route.rep=route.rep+r.rep
   elseif blank or goods then
    kit.missing=blank and "Нет товара" or "Нет бланка"
    route.partial[#route.partial+1]=kit
   end
  end
 end
 -- With nearly full bags plan for the space that has to be freed anyway.
 route.room=math.max(10,route.room)
 for _,z in ipairs(zones) do
  table.sort(z.kits,function(a,b)
   if (a.fetch==0)~=(b.fetch==0) then return a.fetch==0 end
   if a.place.npc~=b.place.npc then return a.place.npc<b.place.npc end
   return a.r.id<b.r.id
  end)
 end
 table.sort(route.partial,function(a,b)
  if a.missing~=b.missing then return a.missing>b.missing end
  return a.r.name<b.r.name
 end)
 local pinned=byMap[SnabCharacterDB.routeStart or 0]
 route.pinned=pinned and pinned.map
 local from=SnabCharacterDB.routeFrom or capital[UnitFactionGroup("player")] or capital.Alliance
 local order=arrange(zones,from,pinned)
 -- Letters need an empty slot in the bags or in the bank. With both full they wait
 -- until the first hand-ins, so the first trip is made of what can be had now.
 local stored=SnabCharacterDB.bank.free
 local letters=stored and S.free+stored or math.huge
 local function split(first)
  local trip
  for _,z in ipairs(order) do
   local rest,wait=z.kits,{}
   if first then
    rest={}
    local left=letters
    for _,kit in ipairs(z.kits) do
     if kit.letters<=left then left=left-kit.letters; rest[#rest+1]=kit else wait[#wait+1]=kit end
    end
   end
   while #rest>0 do
    if not trip then
     if first and #route.trips>0 then break end
     trip={zones={},kits={},rep=0,slots=0,fetch=0}
     route.trips[#route.trips+1]=trip
    end
    local whole=trip.slots+sum(rest)<=route.room
    -- A zone is split only when it does not fit into empty bags.
    if whole or #trip.kits==0 then
     local part={map=z.map,trip=#route.trips,kits={},rep=0,slots=0,fetch=0}
     local later={}
     for _,kit in ipairs(rest) do
      if whole or #part.kits==0 or part.slots+kit.slots<=route.room then
       add(part,kit); add(trip,kit)
       kit.trip=#route.trips
       letters=letters-kit.letters
      else later[#later+1]=kit end
     end
     trip.zones[#trip.zones+1]=part
     rest=later
    end
    if not whole then trip=nil end
   end
   for _,kit in ipairs(wait) do rest[#rest+1]=kit end
   z.kits=rest
  end
 end
 split(true)
 split()
 -- What the first trip still lacks in free slots has to leave the bags.
 local first=route.trips[1]
 route.lack=first and math.max(0,first.fetch-S.free) or 0
 return route
end

-- The writ an item belongs to, unless it is just a potion or a gun in the bags.
function S.writOf(id)
 local r=S.byID[id]
 if r and r.quest then return r end
 r=S.goods[id]
 if r and S.have(r.id)>0 then return r end
end
function S.tripOf(r,route)
 for _,trip in ipairs((route or S.route()).trips) do
  for _,kit in ipairs(trip.kits) do if kit.r==r then return kit.trip end end
 end
end

function S.waypoint(place)
 if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return false end
 if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(place.map) then return false end
 C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.map,place.x/100,place.y/100))
 if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
 return true
end
