LOOT_ITEM_SELF="You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE="You receive loot: %sx%d."
local B={}
Enum={}
function UnitGUID() return "test" end
function GetMoney() return 100 end
local scripts,queue={},{}
local methods={}
local function widget()
 return setmetatable({scripts={},shown=true},{__index=function(_,k) return methods[k] or function() end end})
end
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:SetShown(v) self.shown=v; if v and self.scripts.OnShow then self.scripts.OnShow() end end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
methods.CreateTexture=widget
methods.CreateFontString=widget
function CreateFrame(_,name)
 local f=widget()
 if name then _G[name]=f end
 table.insert(scripts,f.scripts)
 return f
end
UISpecialFrames,SlashCmdList={},{}
local now=100000
function time() return now end
date=os.date
function GetRealmName() return "PvP" end
function GetCurrentRegion() return 3 end
function UnitFactionGroup() return "Alliance" end
function UnitLevel() return 47 end
function GetProfessions() return 1,2,nil,4,5,6 end
function GetProfessionInfo(i)
 return "skill",nil,({194,265,0,247,210,146})[i],nil,nil,nil,({165,393,0,356,185,129})[i]
end
C_Map={}
C_Item={GetItemIconByID=function() end,GetItemNameByID=function() end}
C_Timer={After=function(t,f) table.insert(queue,{t,f}) end}
local function flush()
 while #queue>0 do
  table.sort(queue,function(a,b) return a[1]<b[1] end)
  table.remove(queue,1)[2]()
 end
end
Minimap=widget()
GameTooltip=widget()
function Minimap:GetFrameLevel() return 5 end
function Minimap:GetWidth() return 150 end
function Minimap:GetHeight() return 150 end
function Minimap:GetCenter() return 100,100 end
function Minimap:GetEffectiveScale() return .5 end
function GetCursorPosition() return 50,90 end
function methods:SetPoint(_,_,_,x,y) self.px,self.py=x,y end
local requests,rows,searches=0,{},0
function GetLocale() return "ruRU" end
C_AuctionHouse={
 MakeItemKey=function(id) return {itemID=id} end,
 SearchForItemKeys=function(keys) assert(#keys<=80); requests=requests+1 end,
 GetBrowseResults=function() return rows end,
 SendBrowseQuery=function(q)
  searches=searches+1
  for id in pairs(B.watch()) do local r={name=B.name(id)}
   if q.searchString==r.name then
    rows={{itemKey={itemID=id},minPrice=555,totalQuantity=50}}
    C_Timer.After(.1,function() scripts[1].OnEvent(nil,"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end)
    return
   end
  end
  error("Unknown query")
 end}
for line in io.lines("Bogatey/Bogatey.toc") do
 if line:match("%.lua$") then assert(loadfile("Bogatey/"..line))("Bogatey",B) end
end
local function event(e) scripts[1].OnEvent(nil,e) end
event("PLAYER_LOGIN")
SlashCmdList.BOGATEY()
local p=B.profile()
local function ok(id,group) return B.allowed(B.catalog[id],p,group or 1) end
assert(ok(4304) and ok(4234) and ok(13422) and ok(4338))
assert(not ok(14047,5) and not ok(13468) and not ok(12363) and not ok(3858))
assert(not ok(8153) and ok(8153,3) and not ok(8150,3) and ok(8150,5))
p.skills[393]=229; assert(not ok(4304))
p.level=60; assert(not ok(13468) and not ok(12363))
p.skills[182]=300; p.skills[186]=275; assert(ok(13468) and ok(12363))
GetProfessions=nil
function GetNumSkillLines() return 1 end
function GetSkillLineInfo() return "Снятие шкур",false,false,265 end
p=B.profile(); assert(ok(4304) and not ok(13422))
B.scan(); assert(requests==0)
event("AUCTION_HOUSE_SHOW")
BogateyMode2.scripts.OnClick()
assert(B.catalog[BogateyRow1.id].party==2 or BogateyRow1.id==4338 or BogateyRow1.id==4304)
assert(B.route(B.catalog[4338],p,3).party==2)
BogateyMode3.scripts.OnClick()
assert(BogateyRow1.id==4338 and B.route(B.catalog[4338],p,5).zone=="Зул’Фаррак")
BogateyMode1.scripts.OnClick()
assert(not B.catalog[BogateyRow1.id].party)
B.scan(); assert(B.busy())
rows={{itemKey={itemID=99999},minPrice=50,totalQuantity=1}}
event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); assert(B.busy())
rows={{itemKey={itemID=4304},minPrice=200,totalQuantity=100}}
event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); flush()
local list,last=B.list(p,1)
assert(last.items[4304].price==200 and last.items[4304].qty==100)
B.scan(); assert(requests==2); flush()
assert(searches==59 and not B.busy())
list,last=B.list(p,1)
assert(last.count==59 and last.items[4304].price==555)
B.scan(); B.scan(); flush(); assert(not B.busy() and searches==59)
now=now+901; B.scan(); event("AUCTION_HOUSE_CLOSED"); flush()
assert(select(2,B.list(p,1))==last)
event("AUCTION_HOUSE_SHOW")
C_AuctionHouse.SendBrowseQuery=function() end
B.scan(); flush(); assert(not B.busy() and select(2,B.list(p,1))==last)
local h={}
for i=1,4 do h[i]={at=now-900*(4-i),items={[4304]={price=100,qty=100}}} end
h[4].items[4304].qty=35
assert(B.evaluate(h,4304).score>2)
h[4].items[4304].price=400
assert(B.evaluate(h,4304).signal=="Риск")
now=now+8000
assert(B.evaluate(h,4304).signal=="Обнови")
print("OK: batch, fallback, retry, cancellation, lost replies, group buttons, skills and history")

local coin=BogateyMinimapButton
local c=coin.scripts
c.OnClick(coin); assert(not BogateyWindow:IsShown())
c.OnClick(coin); assert(BogateyWindow:IsShown())
c.OnEnter(coin); c.OnLeave(coin)
c.OnDragStart(coin); c.OnUpdate(coin); c.OnDragStop(coin)
assert(not c.OnUpdate and math.abs(coin.px)<.001 and coin.py==80)
coin.py=0; c.OnEvent(coin,"PLAYER_ENTERING_WORLD"); assert(coin.py==80)
print("OK: minimap toggle, drag, scale and saved position")
for _,b in ipairs(B.nav) do b.scripts.OnClick() end
local c=B.char()
c.books.Test={{name="Test",id=3928,n=2,mats={[4304]=3}}}
local cost,gain=B.margin(c.books.Test[1],{[4304]={price=100,qty=10},[3928]={price=400,qty=10}},.05)
assert(cost==300 and gain==460)
assert(not B.margin(c.books.Test[1],{},.05))
local api=C_AuctionHouse
api.HasFullBrowseResults=function() return false end
api.RequestMoreBrowseResults=function()
 api.HasFullBrowseResults=function() return true end
 scripts[1].OnEvent(nil,"AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{{itemKey={itemID=3928},minPrice=400,totalQuantity=10}})
end
api.SendBrowseQuery=function()
 rows={{itemKey={itemID=4304},minPrice=100,totalQuantity=10}}
 event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end
B.full(); flush()
assert(not B.busy())
local crafts=B.build(4,1,1,30)
assert(#crafts==1 and crafts[1].rank==460)
B.begin(B.catalog[4304],1)
now=now+301
scripts[3].OnEvent(nil,"CHAT_MSG_LOOT","You receive loot: |Hitem:4304|h[Leather]|hx3.")
B.togglePause(); now=now+120
assert(B.duration(c.active)==301)
B.togglePause()
now=now+59
B.stop()
assert(c.runs[1].elapsed==360 and c.runs[1].value==285)
assert(B.rate(B.catalog[4304],1)==2850)
assert(B.build(1,1,1,30)[1].id==4304)
for _,b in ipairs(B.nav) do b.scripts.OnClick() end
for i=1,120 do c.stars[i]=true end
local batches=0
api.SearchForItemKeys=function(keys)
 assert(#keys<=80)
 batches=batches+1
 rows={{itemKey=keys[1],minPrice=500,totalQuantity=101}}
 event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end
B.scan();flush();assert(batches==3 and not B.busy())
print("OK: 7 screens, full pages, crafting, loot, paused time, projections, 3 batches")
C_TradeSkillUI={
 GetBaseProfessionInfo=function() return {professionName="Кожевничество"} end,
 GetAllRecipeIDs=function() return {1,2} end,
 GetRecipeInfo=function(id) return {learned=id==1,name="Тест"} end,
 GetRecipeSchematic=function() return {outputItemID=999,quantityMin=2,reagentSlotSchematics={{quantityRequired=3,reagents={{itemID=4304}}}}} end}
B.readBook()
assert(c.books["Кожевничество"][1].mats[4304]==3 and not c.books["Кожевничество"][2])
function GetInboxNumItems() return 1 end
function GetInboxInvoiceInfo() return "seller","Товар",nil,0,500,40,25 end
function GetInboxHeaderInfo() return nil,nil,nil,515 end
scripts[3].OnEvent(nil,"MAIL_INBOX_UPDATE")
assert(c.sales[1].net==475)
function GetLootSlotLink() return "|Hitem:4304|h[Leather]|h" end
function GetLootSourceInfo() return "Creature-0-0-0-0-5292-00000001" end
function GetNumLootItems() return 2 end
B.begin(B.catalog[4304],1)
scripts[4].OnEvent()
assert(B.sample(4304):find("1 / 1"))
B.stop()
local h=B.history()
for i=1,4 do h[#h+1]={at=now-(4-i)*900,items={[4304]={price=i==4 and 500 or 1000,qty=500}}} end
assert(B.build(5,1,1,30)[1].rank==450)
print("OK: profession import, sale invoice, loot sample, resale margin")
