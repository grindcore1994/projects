local _,B=...
local paths={
 [2592]={1433,34,41,38,34},[4306]={1417,31,29,34,28},[4338]={1446,61,24,63,30,60,32},
 [14047]={1422,38,54,39,52},[2319]={1437,13,57,18,53},[4234]={1434,31,13,33,12},
 [4304]={1444,56,59,54,56,52,58},[8167]={1446,67,24,67,30,69,38},[8170]={1449,68,31,70,43},
 [12203]={1444,68,47,70,45},[7067]={1417,36,58},[7068]={1417,25,30},[7070]={1417,67,29},
 [6358]={1437,8,59,11,54},[6359]={1434,24,26,22,32},[13422]={1446,67,23},
 [2772]={1417,23,36,32,22,47,19},[3858]={1446,49,26,43,27,39,30},[12363]={1452,61,37,65,41},
 [3356]={1417,41,40,52,45},[8831]={1446,40,72,48,65},[13468]={1452,57,44,63,52},
 [8150]={1418,44,12},[8153]={1425,23,58,26,55}}
paths[7974]=paths[8167]
local group={[4338]={1446,39,21},[4306]={1420,83,32},[2592]={1436,42,72}}
function B.path(r)
 if r.party==5 and group[r.id] then return group[r.id] end
 if r.id==4306 and r.party==2 then return {1417,20,65} end
 return paths[r.id]
end
local pins={}
local route
local function paint()
 for _,pin in ipairs(pins) do pin:Hide() end
 if not route or not WorldMapFrame or WorldMapFrame:GetMapID()~=route[1] then return end
 local canvas=WorldMapFrame:GetCanvas()
 for i=2,#route,2 do
  local n=i/2
  local pin=pins[n]
  if not pin then
   pin=CreateFrame("Frame",nil,canvas)
   pins[n]=pin
   pin:SetSize(26,26)
   pin:SetFrameLevel(canvas:GetFrameLevel()+80)
   local t=pin:CreateTexture(nil,"BACKGROUND")
   t:SetAllPoints()
   t:SetColorTexture(.22,.08,.01,.95)
   local label=pin:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
   label:SetPoint("CENTER")
   label:SetText(n)
  end
  pin:ClearAllPoints()
  pin:SetPoint("CENTER",canvas,"TOPLEFT",canvas:GetWidth()*route[i]/100,-canvas:GetHeight()*route[i+1]/100)
  pin:SetScale(1/WorldMapFrame:GetCanvasScale())
  pin:Show()
 end
end
local hooked=false
function B.map(r)
 route=B.path(r)
 if not route or not WorldMapFrame or InCombatLockdown() then return end
 if not hooked then
  hooked=true
  WorldMapFrame:HookScript("OnHide",function() route=nil; paint() end)
  local elapsed=0
  WorldMapFrame:HookScript("OnUpdate",function(_,dt)
   if not route then return end
   elapsed=elapsed+dt
   if elapsed>.25 then elapsed=0; paint() end
  end)
 end
 BogateyWindow:Hide()
 ShowUIPanel(WorldMapFrame)
 WorldMapFrame:SetMapID(route[1])
 paint()
end
function B.clock(s) return ("%02d:%02d:%02d"):format(math.floor(s/3600),math.floor(s/60)%60,s%60) end
function B.duration(s) return s.elapsed+(s.start and time()-s.start or 0) end
function B.togglePause()
 local s=B.char().active
 if not s then return end
 if s.start then
  s.elapsed=B.duration(s)
  s.cash=s.cash+GetMoney()-s.wallet
  s.start=nil
 else s.start=time();s.wallet=GetMoney() end
 B.tick()
end
function B.total(s)
 local cash=s.cash+(s.start and GetMoney()-s.wallet or 0)
 local h=B.history()
 local prices=h[#h] and h[#h].items or {}
 local loot,missing=0,0
 for id,n in pairs(s.loot) do
  if prices[id] then loot=loot+prices[id].price*n else missing=missing+n end
 end
 return cash,math.floor(loot*(1-B.fee())),missing
end
function B.begin(r,party)
 local c=B.char()
 if c.active then return end
 c.active={id=r.id,zone=r.zone,party=party,elapsed=0,start=time(),wallet=GetMoney(),cash=0,loot={}}
 B.tick()
 B.refresh()
end
function B.stop()
 local c=B.char()
 local s=c.active
 if not s then return end
 if s.start then B.togglePause() end
 s.cash,s.value,s.unknown=B.total(s)
 s.at=time()
 table.insert(c.runs,1,s)
 c.active=nil
 if #c.runs>60 then table.remove(c.runs) end
 B.tick()
 B.refresh()
end
function B.rate(r,party)
 local total,t=0,0
 for _,s in ipairs(B.char().runs) do
  if s.id==r.id and s.party==party and s.zone==r.zone and s.elapsed>=300 then
   total=total+s.value+s.cash
   t=t+s.elapsed
  end
 end
 if t>0 then return math.floor(total*3600/t) end
end
local function pattern(fmt)
 if not fmt then return end
 return "^"..fmt:gsub("%%(%d+)%$","%%"):gsub("([%.%+%-%?%*%(%)%[%]])","%%%1"):gsub("%%s","(.-)"):gsub("%%d","(%%d+)").."$"
end
local one,many=pattern(LOOT_ITEM_SELF),pattern(LOOT_ITEM_SELF_MULTIPLE)
local e=CreateFrame("Frame")
for _,ev in ipairs({"CHAT_MSG_LOOT","PLAYER_LOGOUT","PLAYER_ENTERING_WORLD","MAIL_INBOX_UPDATE"}) do e:RegisterEvent(ev) end
e:SetScript("OnEvent",function(_,ev,msg)
 local c=B.char()
 local s=c.active
 if ev=="PLAYER_ENTERING_WORLD" then B.tick()
 elseif ev=="PLAYER_LOGOUT" and s and s.start then B.togglePause()
 elseif ev=="MAIL_INBOX_UPDATE" and GetInboxInvoiceInfo and GetInboxNumItems then
  local mail={}
  for i=1,GetInboxNumItems() do
   local kind,name,_,bid,buy,deposit,cut=GetInboxInvoiceInfo(i)
   local _,_,_,amount=GetInboxHeaderInfo(i)
   if kind=="seller" and name and amount and amount>0 then
    table.insert(mail,{name=name,net=amount-(deposit or 0)})
   end
  end
  if #mail>0 then c.sales=mail;c.mailAt=time(); B.refresh() end
 elseif ev=="CHAT_MSG_LOOT" and s and s.start and type(msg)=="string" and not (issecretvalue and issecretvalue(msg)) then
  local link,n
  if many then link,n=msg:match(many) end
  if not link and one then link=msg:match(one) end
  local id=link and tonumber(link:match("item:(%d+)"))
  if id then s.loot[id]=(s.loot[id] or 0)+(tonumber(n) or 1) end
 end
end)

-- Count observations separately for each creature/object, without assuming
-- that an empty corpse or a different profession is the same sample.
local loot=CreateFrame("Frame")
loot:RegisterEvent("LOOT_OPENED")
loot:SetScript("OnEvent",function()
 local s=B.char().active
 if not s or not s.start or not GetLootSourceInfo or not GetLootSlotLink then return end
 local seen={}
 for i=1,GetNumLootItems() do
  local link=GetLootSlotLink(i)
  local id=link and tonumber(link:match("item:(%d+)"))
  local guid=GetLootSourceInfo(i)
  if type(guid)=="string" and not (issecretvalue and issecretvalue(guid)) then
   local npc=guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
   if npc then
    seen[guid]=seen[guid] or {npc=npc}
    if s.id==id then seen[guid].hit=true end
   end
  end
 end
 local c=B.char()
 c.samples=c.samples or {}
 c.samples[s.id]=c.samples[s.id] or {}
 local samples=c.samples[s.id]
 for _,v in pairs(seen) do
  local row=samples[v.npc] or {n=0,hits=0}
  row.n=row.n+1
  if v.hit then row.hits=row.hits+1 end
  samples[v.npc]=row
 end
end)
function B.sample(id)
 local samples=B.char().samples
 local best,key
 for npc,row in pairs(samples and samples[id] or {}) do
  if row.hits>0 and (not best or row.n>best.n) then best,key=row,npc end
 end
 if best then return ("NPC %s   •   в окнах добычи: %d / %d (%.1f%%)"):format(key,best.hits,best.n,100*best.hits/best.n) end
end
