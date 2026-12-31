-- Run with Lua 5.1 from this project directory.
local S,frames,events={}, {}, {}
local function noop() end
local function yes() return true end
local M={}
function M:SetScript(k,v) self.scripts[k]=v end
function M:GetScript(k) return self.scripts[k] end
function M:RegisterEvent(k) events[k]=self end
function M:Hide() self.shown=false end
function M:Show() self.shown=true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function M:IsShown() return self.shown end
function M:GetFrameLevel() return 5 end
function M:GetWidth() return 1600 end
function M:GetHeight() return 1000 end
function M:SetText(t) self.text=t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function M:SetChecked(v) self.checked=v end
function M:GetChecked() return self.checked end
function M:GetText() return self.text end
function CreateFrame(kind,name)
 local p=setmetatable({scripts={},shown=true,kind=kind},{__index=function(_,k) return M[k] or noop end})
 frames[#frames+1]=p
 return p
end
M.CreateFontString=CreateFrame
M.CreateTexture=CreateFrame
UIParent=CreateFrame()
Minimap=CreateFrame()
GameTooltip=CreateFrame()
SlashCmdList={}
UISpecialFrames={}
local timers={}
C_Timer={After=function(t,f) timers[#timers+1]={t,f} end}
local function flush(limit)
 local todo=timers; timers={}
 for _,v in ipairs(todo) do if v[1]<=limit then v[2]() else timers[#timers+1]=v end end
end
local function event(k,...)
 events[k].scripts.OnEvent(events[k],k,...)
end
local function click(name)
 for _,f in ipairs(frames) do
  if f.kind=="Button" and f.text==name then return f.scripts.OnClick(f) end
 end
 error(name)
end
local function toggleCheck(caption)
 for _,f in ipairs(frames) do
  if f.kind=="CheckButton" and f.caption.text==caption then
   f:SetChecked(not f:GetChecked())
   return f.scripts.OnClick(f)
  end
 end
 error(caption)
end
local function hasLabel(text)
 for _,f in ipairs(frames) do
  if f.shown and type(f.text)=="string" and f.text:find(text,1,true) then return true end
 end
end
local level=60
local side="Alliance"
local inventory={}
local flags={[94004]=true}
function UnitLevel() return level end
function UnitFactionGroup() return side end
function GetRealmName() return "Forever" end
function GetCurrentRegion() return 3 end
function GetLocale() return "ruRU" end
function time() return 100000 end
C_QuestLog={IsQuestFlaggedCompleted=function(q) return flags[q] end,IsOnQuest=function(q) return q==94237 end}
C_Container={GetContainerNumSlots=function(b) return b==0 and #inventory or 0 end,GetContainerItemInfo=function(b,i) return inventory[i] end}
C_CurrencyInfo={GetCurrencyInfo=function(id) assert(id==3402); return {quantity=300} end}
C_Reputation={GetFactionDataByID=function(id) assert(id==(side=="Alliance" and 2586 or 2587));return {currentStanding=3200,currentReactionThreshold=3000,nextReactionThreshold=9000} end}
C_Item={}
local results,full,offers,request={},false,{}
local A={SendBrowseQuery=function() request="browse" end,GetBrowseResults=function() return results end,
 HasFullBrowseResults=function() return full end,RequestMoreBrowseResults=function() request="more" end,
 MakeItemKey=function(id) return {itemID=id} end,SendSearchQuery=function(key) request=key.itemID end,
 GetNumCommoditySearchResults=function() return #offers end,GetCommoditySearchResultInfo=function(id,n) return offers[n] end}
local orders,lotRows={},{}
A.ConfirmCommoditiesPurchase=function(id,n) orders[#orders+1]={id,n} end
A.StartCommoditiesPurchase=function(id,n) request={id,n} end
A.CancelCommoditiesPurchase=noop
A.PlaceBid=function(id,cost) orders[#orders+1]={id,cost} end
A.GetNumItemSearchResults=function() return #lotRows end
A.GetItemSearchResultInfo=function(key,i) return lotRows[i] end
C_AuctionHouse=A
function hooksecurefunc(obj,k,fn)
 local orig=obj[k];obj[k]=function(...) orig(...);fn(...) end
end
local function row(id,qty,price) return {itemKey={itemID=id},totalQuantity=qty,minPrice=price} end
for l in io.lines("Snabzhenie/Snabzhenie.toc") do
 if l:find("%.lua$") then assert(loadfile("Snabzhenie/"..l))("Snabzhenie",S) end
end
event("PLAYER_LOGIN")
SlashCmdList.SNABZHENIE()
assert(#S.catalog==180 and #S.list()==30)
local cnt,rep,n=0,0,0
for _,r in ipairs(S.catalog) do
 assert(S.byID[r.id]==r)
 if r.quest then
  assert(S.quests[r.quest]==r)
  cnt=cnt+1; rep=rep+r.rep
 else n=n+#r.options end
end
assert(cnt==150 and n==96 and rep==34875)
S.search:SetText("ШЕРСТЬ")
assert(#S.list()==1 and S.list()[1].r.id==248688)
S.search:SetText("")
assert(not hasLabel("По выгоде") and not hasLabel("По расходам"))
assert(not S.list()[1].recommended)
click("Не выполнены (149)")
assert(hasLabel("Не выполнено"))
toggleCheck("Только в сумках")
assert(#S.list()==1 and S.list()[1].active)
toggleCheck("Только в сумках")
toggleCheck("Учитывать сумки");assert(not S.useBags)
toggleCheck("Учитывать сумки");assert(S.useBags)
assert(S.finished==1 and #S.list()==149)
assert(S.active[94237] and S.quests[94237].options[1].qty==200)
level=10; local low=S.list();assert(#low==149 and not low[44].locked and low[45].locked);level=60
event("QUEST_TURNED_IN",94237)
flush(1)
assert(S.finished==2 and #S.list()==148 and S.done[94237])
click("Выполнены (2)")
assert(#S.list()==2 and not S.list()[1].recommended and S.list()[2].done)
assert(hasLabel("Выполнено этим персонажем") and not hasLabel("Найти в Auctionator"))
click("Не выполнены (148)")
assert(#S.list()==148 and S.pending==148)
for _,x in ipairs(S.list()) do assert(not x.done) end
for _,r in ipairs(S.catalog) do
 S.tab=r.quest and (S.done[r.quest] and 3 or 2) or 1
 S.search:SetText(tostring(r.id)); S.refresh()
 assert(#S.list()>=1)
end
click("Ящики")
S.scan();assert(not S.busy)
event("AUCTION_HOUSE_SHOW")
click("Сканировать")
assert(S.busy and request=="browse")
results={row(248684,1,700),row(2589,40,9),row(123456,1,1)}
event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
flush(1)
assert(request=="more" and not S.scanned)
full=true
event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{row(2318,22,20),row(264012,1,133),row(3383,1,42)})
assert(S.scanned and not S.busy and not S.prices[123456])
local crate=S.byID[248684]
local x=S.evaluate(crate)
assert(x.best.id==2589 and x.cost==1060 and x.net==810 and x.rate==162)
assert(S.list()[1].r==crate and S.list()[1].recommended)
assert(hasLabel("Лучшая цена"))
-- More expensive total, but lower cost per unit. Unknown prices cannot win.
S.prices[248687]={price=1000,qty=3}
S.prices[2775]={price=50,qty=12}
local ranked=S.list()
assert(ranked[1].cost==1500 and ranked[1].rate==100 and ranked[1].recommended)
assert(ranked[2].cost==1060 and ranked[2].rate==162 and not ranked[2].recommended)
assert(not ranked[3].rate)
S.prices[248687],S.prices[2775]=nil,nil
click("Не выполнены (148)")
local artisan=S.byID[264159]
S.prices[artisan.id]={price=150,qty=1}
S.prices[artisan.options[1].id]={price=60,qty=1}
assert(S.list()[1].r==artisan and S.list()[1].rate==.7)
level=10
assert(S.list()[1].r.id==264012 and S.list()[1].rate==1)
level=60
event("QUEST_TURNED_IN",artisan.quest)
assert(S.list()[1].r.id==264012 and S.list()[1].recommended)
click("Выполнены (3)")
assert(#S.list()==3 and not S.list()[1].recommended)
click("Ящики")
print("OK: best reward ratio, level gates, unknown costs, visible statuses, history and checkboxes")
local w=S.evaluate(S.byID[264012])
assert(w.cost==175 and w.net==175 and w.rate==1)
S.scan(x)
assert(request==2589)
offers={{unitPrice=21,quantity=39},{unitPrice=9,quantity=1}}
event("COMMODITY_SEARCH_RESULTS_UPDATED",2589)
flush(1);assert(request==2318)
offers={{unitPrice=20,quantity=22}}
event("COMMODITY_SEARCH_RESULTS_UPDATED",2318)
assert(not S.busy)
x=S.evaluate(crate)
assert(x.best.id==2318 and x.cost==1100)
inventory={{itemID=248684,stackCount=1},{itemID=2589,stackCount=25},{itemID=2589,stackCount=10}}
event("BAG_UPDATE_DELAYED");flush(1)
x=S.evaluate(crate)
assert(x.best.id==2589 and x.cost==93 and x.net==-157 and x.best.need==5)
S.useBags=false;assert(S.evaluate(crate).cost==1100)
S.useBags=true
local snapshot=S.prices
S.scan(); A.SendBrowseQuery({});assert(not S.busy and snapshot==S.prices)
S.scan();event("AUCTION_HOUSE_CLOSED");flush(20)
assert(not S.busy and S.prices==snapshot)
event("AUCTION_HOUSE_SHOW");S.scan();flush(20)
assert(not S.busy and S.prices==snapshot)
S.prices[2589]={qty=3,price=4}; S.prices[2318]=nil
assert(not S.evaluate(crate).cost)
inventory[#inventory+1]={itemID=2589,stackCount=5}
S.inventory();assert(S.evaluate(crate).cost==0)
assert(S.chain()[1][1]==98247)
side="Horde";flags={};SnabCharacterDB=nil
event("PLAYER_LOGIN");S.refresh()
assert(S.finished==0 and S.chain()[3][1]==100363 and not S.scanned)
local names
Auctionator={API={v1={GetAuctionAgeByItemID=function(_,id) return id==2589 and 1 or 5 end,
 GetAuctionPriceByItemID=function() return 2 end,
 MultiSearchExact=function(_,terms) names=terms end}}}
S.loadMarket()
assert(S.cached and S.prices[2589].price==2 and not S.prices[2318])
inventory={};S.inventory()
S.shop(S.evaluate(crate)); assert(#names==2 and names[2]=="Льняной материал")
print("OK: 180 rows, 96 bundles, 150 quest IDs, both factions, UI, inventory, two-page scan, depth pricing, interruptions, cache and search")
assert(S.packageHint(248549) and S.packageHint(262890) and S.packageHint(248779))
inventory={{itemID=248770,stackCount=2},{itemID=248768,stackCount=1},{itemID=262888,stackCount=3}}
S.inventory()
assert(S.ready==3 and S.readyFavor==40 and S.envelopes==3)
print("OK: sealed crates and sealed writs")

-- Reputation plan: live thresholds, totals, quantity-aware purchases and history.
local function setRank(left,rank)
 C_Reputation.GetFactionDataByID=function(id)
  assert(id==2587)
  return {reaction=rank or 5,currentStanding=9000-left,currentReactionThreshold=3000,nextReactionThreshold=9000}
 end
end
setRank(100)
inventory={};S.inventory()
S.prices={};S.useBags=false;flags={};S.sync()
local function offer(id,price)
 local r=S.byID[id]
 S.prices[id]={price=1,qty=1}
 S.prices[r.options[1].id]={price=price-1,qty=r.options[1].qty}
end
offer(264012,175);offer(264159,210)
local rep=S.reputation()
assert(rep.earned==5900 and rep.left==100 and rep.target=="Уважение")
local p=S.plan(rep)
assert(#p.rows==1 and p.rows[1].r.id==264012 and p.cost==175 and p.gain==175)
assert(p.blanks==1 and p.goods==1 and p.short==0)
SnabMarketDB["3/Forever/Horde/F"]={at=time(),prices=S.prices}
S.window:Show()
click("План заданий")
assert(S.planning and hasLabel("До «Уважение» осталось 100") and hasLabel("Хватит до ранга"))
setRank(400);event("UPDATE_FACTION")
p=S.plan(S.reputation());assert(#p.rows==2 and p.gain==475 and p.cost==385 and p.short==0)
assert(hasLabel("До «Уважение» осталось 400"))
click("Найти товары этой страницы в Auctionator")
assert(#names==4 and S.window:IsShown() and S.compact)
click("Полное окно");click("К списку")
assert(not S.planning)
setRank(750)
S.bags={[262917]=1,[262902]=1,[248684]=2}
p=S.plan(S.reputation())
assert(p.short==225 and p.receipts.n==5)
-- Ready container, owned receipts and empty crates reduce subsequent purchases.
assert(p.receipts.buy==4 and p.receipts.boxes==3 and p.receipts.favor==60)
S.bags={}; S.prices={}
offer(264037,3)
S.bags[264037]=1;S.bags[8069]=160
setRank(120)
p=S.plan(S.reputation())
assert(p.blanks==0 and p.goods==40 and p.cost==80 and p.short==0)
S.prices[8069].qty=39
p=S.plan(S.reputation());assert(p.short==120 and #p.rows==0)
S.bags[8069]=200
p=S.plan(S.reputation());assert(p.ready==1 and p.cost==0 and p.goods==0)
flags[94237]=true;S.sync()
p=S.plan(S.reputation());assert(#p.rows==0)
offer(264012,175);offer(264159,210)
setRank(4100)
C_QuestLog.IsOnQuest=function(id) return id==100363 end
C_QuestLog.GetQuestObjectives=function() return {{numRequired=3,numFulfilled=2}} end
p=S.plan(S.reputation())
assert(p.bonus==4000 and p.cost==175 and #p.rows==1 and p.gain==4175)
C_QuestLog.ReadyForTurnIn=function() return true end
setRank(2500)
p=S.plan(S.reputation());assert(p.bonus==4000 and p.cost==0 and #p.rows==0)
setRank(0,8)
assert(S.reputation().max and #S.plan(S.reputation()).rows==0)
click("План заданий")
assert(hasLabel("Максимальный ранг"))
C_Reputation.GetFactionDataByID=function() end
event("UPDATE_FACTION");assert(hasLabel("Репутация неизвестна"))
GetFactionInfoByID=function() return "Faction","desc",5,3000,9000,6450 end
assert(S.reputation().left==2550)
print("OK: reputation bar, basket, Auctionator page, missing stock, turn-in bonuses and maximum rank")

-- Compare the tier algorithm with all subsets of a small mixed catalogue.
S.bags={};flags={};S.sync()
local pool={264012,264013,264014,264065,264066,264067,264159,264160}
math.randomseed(13)
for trial=1,36 do
 S.prices={}
 local prices={}
 for i,id in ipairs(pool) do
  prices[i]=math.random(2,450)
  offer(id,prices[i])
 end
 local remaining=trial%4
 C_QuestLog.ReadyForTurnIn=function() return remaining==0 end
 C_QuestLog.GetQuestObjectives=function() return {{numRequired=3,numFulfilled=3-remaining}} end
 local goal=math.random(1,6000)
 local bestGap,bestCost=math.huge,math.huge
 for mask=0,2^#pool-1 do
  local gain,cost,num=0,0,0
  for i,id in ipairs(pool) do
   if math.floor(mask/2^(i-1))%2==1 then
    gain=gain+S.byID[id].rep
    cost=cost+prices[i]
    num=num+1
   end
  end
  if num>=remaining then gain=gain+4000 end
  local gap=math.max(0,goal-gain)
  if gap<bestGap or (gap==bestGap and cost<bestCost) then bestGap,bestCost=gap,cost end
 end
 local actual=S.plan({left=goal,rank=5})
 assert(actual.short==bestGap and actual.cost==bestCost)
end
print("OK: minimum cost matched exhaustive search in 36 scenarios")
-- Full catalogue: enforce the uniqueness invariant behind the prefix calculation.
local seen={}
inventory={};S.inventory();S.prices={}
for _,r in ipairs(S.catalog) do
 if r.quest then
  assert(#r.options==1 and not seen[r.id] and not seen[r.options[1].id])
  seen[r.id]=true; seen[r.options[1].id]=true
  offer(r.id,40)
 end
end
C_QuestLog.IsOnQuest=function() return false end
S.sync()
local fullPlan=S.plan({left=21000,rank=7})
assert(fullPlan.gain>=21000 and fullPlan.short==0 and #fullPlan.rows>8)
local qids={}
for _,x in ipairs(fullPlan.rows) do assert(not qids[x.r.quest]);qids[x.r.quest]=true end
print("OK: 150 distinct blanks and goods, full-catalogue plan for 21000 reputation")

-- Crate plan, including repeat fills, shared empty stock, and auction searches.
local mats={}
for _,r in ipairs(S.catalog) do if not r.quest then
 for _,o in ipairs(r.options) do assert(not mats[o.id]); mats[o.id]=true end
end end
local function resetMarket()
 S.prices={}; inventory={}; S.inventory()
end
local function stock(id,qty,price) S.prices[id]={price=price,qty=qty} end
resetMarket()
local friendly={rank=5,left=100,target="Уважение"}
stock(248684,8,90);stock(2589,40,1);stock(2318,60,3)
local cp=S.cratePlan(friendly,5,25)
assert(cp.fill==4 and cp.gain==20 and cp.boxes==4 and cp.goods==100 and cp.cost==580 and cp.net==-420)
assert(#cp.rows==2 and cp.rows[1].best.id==2589 and cp.rows[2].best.id==2318)
S.shopRows(cp.rows);assert(#names==3)
inventory={{itemID=248684,stackCount=1},{itemID=2318,stackCount=8},{itemID=248765,stackCount=1}}
S.inventory()
cp=S.cratePlan(friendly,5,25)
assert(cp.ready==5 and cp.fill==3 and cp.boxes==2 and cp.goods==72 and cp.cost==316)
cp=S.cratePlan(friendly,5,nil)
assert(cp.receipts==2 and cp.buy==2 and cp.empty==2 and cp.fill==4 and cp.boxes==5 and cp.success)
assert(cp.rows[#cp.rows].receipt and cp.rows[#cp.rows].n==2)
S.shopRows(cp.rows);assert(#names==3)
resetMarket()
stock(248684,3,200);stock(2589,400,1)
cp=S.cratePlan(friendly,0,nil)
assert(cp.fill==0 and cp.empty==0 and cp.unavailable==2)
cp=S.cratePlan(friendly,10,nil)
assert(cp.fill==1 and cp.empty==1 and cp.unavailable==1)
cp=S.cratePlan(friendly,30,nil)
assert(cp.fill==0 and cp.empty==2 and cp.boxes==2 and cp.cost==400)
S.bags[262917]=1;S.bags[262902]=1
cp=S.cratePlan(friendly,0,nil)
assert(cp.stamped==1 and cp.buy==0 and cp.empty==1 and cp.fill==0)
assert(S.cratePlan({rank=4,left=500},0,nil).error)
assert(S.cratePlan({rank=8,max=true,left=0},100,nil).error)
assert(S.cratePlan(friendly,nil,20).error)
resetMarket()
stock(248684,3,20)
S.prices[2589]={qty=120,price=1,levels={{1,40},{20,80}}}
stock(2318,40,3)
cp=S.cratePlan(friendly,0,15)
assert(cp.fill==3 and cp.cost==220 and cp.goods==80)
cp=S.cratePlan(friendly,0,18)
assert(cp.short==3 and cp.fill==3)
cp=S.cratePlan(friendly,0,0)
assert(cp.fill==0 and #cp.rows==0)
-- More costly single fill leaves enough empty crates for the rank.
resetMarket()
stock(248684,1,1);stock(2589,40,1)
stock(248692,1,100);stock(2776,10,40)
cp=S.cratePlan({rank=5,left=50},10,nil)
assert(cp.fill==1 and cp.empty==1 and cp.success)
setRank(100);C_CurrencyInfo.GetCurrencyInfo=function()return {quantity=10}end
SnabMarketDB["3/Forever/Horde/F"]={at=time(),prices=S.prices}
S.window:Show()
click("План ящиков")
assert(S.planning and S.boxMode and hasLabel("Ящик и наполнение"))
S.targetInput:SetText("25");click("Рассчитать")
assert(S.favorMode and hasLabel("Баланс — 25 обяз.") and hasLabel("После сдачи"))
click("До ранга");assert(not S.favorMode and hasLabel("У торговца купить накладных"))
click("План заданий");assert(S.planning and not S.boxMode)
click("К списку");assert(not S.planning)
print("OK: crate UI, page search, shared box allocation, caps, sealed crates, receipts, partial stock and price depth")
-- Match an independent exact-quantity reference for all six reward sizes.
for trial=1,100 do
 resetMarket()
 local target=math.random(1,300)
 local costs={[0]=0}
 for _,id in ipairs({248682,248683,248688,248692,248697,248707,248708,248713}) do
  local r=S.byID[id]
  local o=r.options[1]
  local qty=math.random(0,5)
  local base=math.random(1,199)
  local rate=math.random(1,14)
  stock(id,qty,base);stock(o.id,qty*o.qty,rate)
  for n=1,qty do
   for amount=target-1,0,-1 do
    if costs[amount] then
     local new=math.min(target,amount+r.favor)
     costs[new]=math.min(costs[new] or math.huge,costs[amount]+base+rate*o.qty)
    end
   end
  end
 end
 local endpoint=target
 while not costs[endpoint] do endpoint=endpoint-1 end
 local actual=S.cratePlan(friendly,0,target)
 assert(actual.cost==costs[endpoint] and actual.short==target-endpoint,trial)
end
print("OK: crate plan matched 100 reference baskets")

-- Auctionator must leave the page and current purchase visible, even after
-- prices change, mail is delivered, or the window is reopened.
resetMarket()
S.undock()
setRank(5000)
S.useBags=true
C_QuestLog.IsOnQuest=function() return false end
S.sync()
for _,r in ipairs(S.catalog) do if r.quest then offer(r.id,100+r.id%37) end end
SnabMarketDB["3/Forever/Horde/F"]={at=time(),prices=S.prices}
click("План заданий")
-- The catalogue, the plan and the route each have their own pager.
local arrow,pagers=nil,0
for _,b in ipairs(frames) do
 if b.kind=="Button" and b.text==">" then
  pagers=pagers+1
  if pagers==2 then arrow=b end
 end
end
arrow.scripts.OnClick(arrow)
local slot
for _,b in ipairs(frames) do
 if b.kind=="Button" and b.shown and rawget(b,"row") then slot=b;break end
end
assert(slot and hasLabel("Страница 2 из"))
local id,material,qty=slot.row.base.id,slot.row.best.id,slot.row.best.need
slot.scripts.OnClick(slot)
assert(S.compact and S.window:IsShown() and slot.row.r.id==id and S.awaiting(id)==0)
lotRows={{auctionID=456789,quantity=1,buyoutAmount=1}}
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=id})
event("AUCTION_HOUSE_PURCHASE_COMPLETED",456789)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",456789)
assert(S.awaiting(id)==1 and slot.row.r.id==id and slot.row.base.need==0)
slot.scripts.OnClick(slot)
assert(#names==1 and names[1]==S.watch[material])
A.ConfirmCommoditiesPurchase(material,qty)
event("COMMODITY_PURCHASE_FAILED")
assert(S.awaiting(material)==0)
A.ConfirmCommoditiesPurchase(material,qty)
event("COMMODITY_PURCHASE_SUCCEEDED")
event("COMMODITY_PURCHASED",material,qty)
assert(S.awaiting(material)==qty and slot.row.cost==0 and slot.row.mail==qty+1)
S.window:Hide(); S.window:Show()
assert(S.compact and slot.row.r.id==id and hasLabel("Страница 2 из"))
inventory={{itemID=id,stackCount=1},{itemID=material,stackCount=qty}}
event("BAG_UPDATE_DELAYED");flush(1)
assert(S.awaiting(id)==0 and S.awaiting(material)==0 and slot.row.mail==0 and slot.row.cost==0)
event("AUCTION_HOUSE_CLOSED")
assert(not S.compact and S.window:IsShown() and slot.row.r.id==id and hasLabel("Страница 2 из"))
print("OK: page 2 and selected writ pinned through purchases, errors, mail, reopen and AH close")

-- Full queue: preflight reprices the second stack and switches to cheaper leather.
event("AUCTION_HOUSE_SHOW")
resetMarket()
orders={}
stock(248684,4,50);stock(2589,80,1);stock(2318,80,3)
click("План ящиков")
S.targetInput:SetText("20");click("Рассчитать")
local function sendResults()
 flush(1)
 assert(S.bulk and S.bulk.state=="search")
 if request==248684 then
  offers={{unitPrice=1,quantity=99,containsOwnerItem=true},{unitPrice=50,quantity=4}}
 elseif request==2589 then
  offers={{unitPrice=1,quantity=40},{unitPrice=20,quantity=40}}
 elseif request==2318 then
  offers={{unitPrice=3,quantity=80}}
 else error(tostring(request)) end
 event("COMMODITY_SEARCH_RESULTS_UPDATED",request)
end
local function nextOffer()
 for i=1,10 do
  if S.bulk.state=="ready" then return end
  sendResults()
 end
 error("queue stuck")
end
click("Массовая закупка")
nextOffer()
assert(#orders==0 and S.bulk.entry.id==248684 and S.bulk.n==2 and #S.bulk.list==3)
S.bulkClick()
assert(request[1]==248684 and request[2]==2)
event("COMMODITY_PRICE_UPDATED",51,102)
assert(not S.bulk and #orders==0 and S.awaiting(248684)==0)
click("Массовая закупка")
for _,e in ipairs({{248684,2,100},{2589,40,40},{2318,20,60}}) do
 nextOffer()
 assert(S.bulk.entry.id==e[1] and S.bulk.n==e[2])
 local before=#orders
 S.bulkClick()
 event("COMMODITY_PRICE_UPDATED",e[3]/e[2],e[3])
 assert(S.bulk.state=="confirm" and #orders==before)
 S.bulkClick(); S.bulkClick()
 assert(#orders==before+1 and S.bulk.state=="sent" and S.awaiting(e[1])==0)
 event("COMMODITY_PURCHASE_SUCCEEDED")
 assert(S.awaiting(e[1])==e[2])
end
assert(not S.bulk and #orders==3 and S.liveBoxPlan().cost==0)
inventory={{itemID=248684,stackCount=1}}
S.inventory()
assert(S.awaiting(248684)==1 and S.have(248684)==2)
SlashCmdList.SNABZHENIE("resetmail");assert(not next(S.mail))
print("OK: combined crate queue, exact quantities, price increases, cheaper alternative, manual confirmation, partial collection")
-- Individual lots must be revalidated at click time. Stop on other AH queries.
resetMarket()
stock(248684,5,50);stock(2589,80,1)
S.targetInput:SetText("15");click("Рассчитать")
local function items()
 flush(1)
 assert(request==248684)
 lotRows={{auctionID=8,quantity=1,buyoutAmount=55},{auctionID=9,quantity=1,buyoutAmount=50},
  {auctionID=10,quantity=1,buyoutAmount=10,containsAccountItem=true}}
 event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=248684})
end
click("Массовая закупка")
items();sendResults();items()
assert(S.bulk.auction==9 and S.bulk.price==50 and #orders==3)
lotRows[2].buyoutAmount=80
S.bulkClick()
assert(not S.bulk and #orders==3)
click("Массовая закупка");items();sendResults();items()
S.bulkClick()
assert(orders[4][1]==9 and orders[4][2]==50)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",9)
assert(S.awaiting(248684)==1 and S.bulk.entry.id==2589)
A.SendBrowseQuery({})
assert(not S.bulk)
click("Массовая закупка");event("AUCTION_HOUSE_CLOSED");flush(30)
assert(not S.bulk and #orders==4)
print("OK: cheapest individual buyout, changed listing, interruption and cancellation")
-- All pages are included, even when starting the queue from the second page.
SlashCmdList.SNABZHENIE("resetmail")
event("AUCTION_HOUSE_SHOW")
resetMarket()
local goal=10
for i=1,10 do
 local r=S.catalog[i]
 stock(r.id,1,25)
 stock(r.options[1].id,r.options[1].qty,5)
 goal=goal+r.favor
end
S.targetInput:SetText(tostring(goal));click("Рассчитать")
arrow.scripts.OnClick(arrow)
assert(hasLabel("Страница 2 из 2"))
click("Массовая закупка")
assert(#S.bulk.list==20 and hasLabel("Страница 2 из 2"))
click("Остановить закупку");flush(30)
assert(not S.bulk and hasLabel("Страница 2 из 2") and #orders==4)
-- No spending on expired quotes, inventory changes or a lost connection.
resetMarket()
stock(248684,4,50);stock(2589,80,1)
S.targetInput:SetText("15");click("Рассчитать")
click("Массовая закупка");nextOffer();S.bulkClick()
event("COMMODITY_PRICE_UPDATED",50,50)
flush(30)
assert(not S.bulk and #orders==4)
click("Массовая закупка");nextOffer();S.bulkClick()
event("COMMODITY_PRICE_UPDATED",50,50)
inventory={{itemID=248684,stackCount=1}}
S.bulkClick()
assert(not S.bulk and #orders==4)
print("OK: 20 positions across both pages, preserved page, expiry and changed inventory")

-- Compare full delivery costs for the same reward. An inexpensive empty box
-- can be the most expensive option once its ingredients are priced.
resetMarket()
stock(248682,1,1);stock(2447,20,20)
stock(248684,1,50);stock(2589,40,1)
S.targetInput:SetText("15");click("Рассчитать")
local priced=S.liveBoxPlan()
assert(priced.rows[1].r.id==248684 and priced.boxCost==50 and priced.fillCost==40 and priced.cost==90)
assert(hasLabel("Ящики × 1     "..S.money(50)) and hasLabel("Наполнение × 40 шт.     "..S.money(40)))
S.shop(priced.rows[1])
assert(S.compact and hasLabel("Ящики "..S.money(50).."   +   Наполнение "..S.money(40).."   •   Всего "..S.money(90)))
click("Полное окно")
-- An existing material or incoming purchase reduces only the unfilled amount.
inventory={{itemID=2589,stackCount=11}}
S.inventory()
S.mail[2589]={bag=11,count=9,at=time()}
priced=S.liveBoxPlan()
assert(priced.goods==20 and priced.fillCost==20 and priced.cost==70)
SlashCmdList.SNABZHENIE("resetmail")
resetMarket()
stock(248684,4,50);stock(2589,80,1);stock(2318,80,3)
S.targetInput:SetText("20");click("Рассчитать")
local wallet=115
function GetMoney() return wallet end
local now=100000
function time() return now end
click("Массовая закупка");nextOffer()
local g=S.bulk.entry.group
assert(g.fill==2 and g.empty==0 and g.boxCost==100 and g.fillCost==100)
assert(hasLabel("На эту партию не хватает "..S.money(85)))
assert(hasLabel("Докупить для этой партии   "..S.money(200)))
-- The quote is lower than the estimate. Retain the full material budget.
now=now+18
S.bulkClick()
event("COMMODITY_PRICE_UPDATED",45,90)
assert(hasLabel("Сейчас к оплате   "..S.money(90)))
assert(hasLabel("Докупить для этой партии   "..S.money(190)) and hasLabel("На эту партию не хватает "..S.money(75)))
-- Stale ingredient prices trigger another search instead of buying a box.
now=now+13
S.bulkClick()
assert(#orders==4 and S.bulk.checking and S.bulk.entry.id==2589)
flush(1)
offers={{unitPrice=30,quantity=80}}
event("COMMODITY_SEARCH_RESULTS_UPDATED",2589)
nextOffer()
assert(S.bulk.entry.group.fillCost==120 and S.bulk.remaining==220 and #orders==4)
click("Остановить закупку")
-- Changing an ingredient need while the empty-box quantity stays unchanged
-- invalidates the displayed total, even if the empty-box quote is unchanged.
wallet=1000
click("Массовая закупка");nextOffer();S.bulkClick()
event("COMMODITY_PRICE_UPDATED",50,100)
inventory={{itemID=2318,stackCount=5}}
S.bulkClick()
assert(not S.bulk and #orders==4)
print("OK: filled cost comparison, compact breakdown, wallet warning, price refresh and ingredient change")
-- Separate filled boxes and empty boxes reserved for reputation receipts.
resetMarket()
setRank(50)
stock(248684,4,50);stock(2589,80,1)
click("До ранга")
click("Массовая закупка");nextOffer()
g=S.bulk.entry.group
assert(g.fill==1 and g.empty==1 and g.boxCost==100 and g.fillCost==40 and S.bulk.remaining==140)
assert(hasLabel("Заполнить 1    •    Под накладные 1"))
click("Остановить закупку")
C_CurrencyInfo.GetCurrencyInfo=function()return {quantity=15}end
S.refresh()
click("Массовая закупка");nextOffer()
assert(S.bulk.entry.group.empty==1 and S.bulk.remaining==50 and hasLabel("Оставить пустыми, материалы не нужны"))
click("Остановить закупку")
assert(#orders==4)
print("OK: distinct filling and receipt budgets, including empty-only orders")

-- Hand-in places: every writ has one, inside a known zone.
local perZone={}
for quest in pairs(S.quests) do
 local p=S.places[quest]
 assert(p and S.zones[p.map] and p.npc~="" and p.x>0 and p.x<100 and p.y>0 and p.y<100,quest)
 perZone[p.map]=(perZone[p.map] or 0)+1
end
local zoneCount=0
for map in pairs(S.zones) do zoneCount=zoneCount+1; assert(perZone[map],map) end
assert(zoneCount==30)

-- Mailbox and bank contents. Letters are {itemID,count,cod=}, listed is the visible part.
local letters,listed,stored,freeSlots,resting={},nil,{},0,true
GetInboxNumItems=function() return math.min(#letters,listed or #letters),#letters end
GetInboxHeaderInfo=function(i) return nil,nil,"Аукцион","",0,letters[i].cod or 0,29 end
GetInboxItemLink=function(i,j) local m=j==1 and letters[i]; return m and "|cffffffff|Hitem:"..m[1]..":0|h[x]|h|r" or nil end
GetInboxItem=function(i,j) local m=j==1 and letters[i]; if m then return "x",m[1],134400,m[2] end end
Enum=Enum or {}
Enum.BankType={Character=0,Account=2}
C_Bank={CanUseBank=yes,FetchPurchasedBankTabIDs=function(kind) return kind==0 and {6} or {15} end}
C_Container={
 GetContainerNumSlots=function(b) return b==0 and #inventory or S.bankOpen and (b==6 or b==15) and 98 or 0 end,
 GetContainerItemInfo=function(b,i) if b==0 then return inventory[i] elseif b==6 then return stored[i] end end,
 GetContainerNumFreeSlots=function(b) return b==0 and freeSlots or 0,0 end}
IsResting=function() return resting end
local px,py,pland=-8800,630,0
UnitPosition=function() return px,py,0,pland end
local wallclock=time()
time=function() return wallclock end
local pinned
UiMapPoint={CreateFromCoordinates=function(map,x,y) return {map=map,x=x,y=y} end}
C_Map=C_Map or {}
C_Map.SetUserWaypoint=function(p) pinned=p end

S.undock()
if S.planning then click("К списку") end
side="Alliance";flags={};level=60
C_Reputation.GetFactionDataByID=function(id) assert(id==2586);return {reaction=5,currentStanding=3200,currentReactionThreshold=3000,nextReactionThreshold=9000} end
SnabCharacterDB=nil
event("AUCTION_HOUSE_CLOSED")
C_QuestLog.IsOnQuest=function() return false end
event("PLAYER_LOGIN")
local function parts(quest) local r=S.quests[quest]; return r.id,r.options[1].id,r.options[1].qty end
local function kit(target,quest)
 local blank,item,n=parts(quest)
 target[#target+1]={blank,1,itemID=blank,stackCount=1}
 target[#target+1]={item,n,itemID=item,stackCount=n}
end
local function settle() flush(3) end
local function openMail() event("MAIL_SHOW"); event("MAIL_INBOX_UPDATE"); settle() end
local function names(route)
 local out={}
 for i,t in ipairs(route.trips) do
  local z={}
  for _,v in ipairs(t.zones) do z[#z+1]=v.map end
  out[i]=table.concat(z,",")
 end
 return table.concat(out," | ")
end

inventory={};freeSlots=40
S.window:Show();S.inventory()
click("Маршрут")
assert(S.routing and hasLabel("Почта не проверена") and hasLabel("Банк не проверен"))
assert(#S.route().trips==0)
-- Stranglethorn twice, Duskwood, Winterspring in the bags, mailbox and bank.
kit(inventory,94217);kit(letters,94226);kit(letters,94214);kit(stored,94333)
event("BAG_UPDATE_DELAYED");openMail()
event("BANKFRAME_OPENED");flush(1);settle();event("BANKFRAME_CLOSED")
local way=S.route()
assert(way.kits==4 and names(way)=="1431,1434,1452",names(way))
assert(way.rep==175*3+300 and way.trips[1].slots==8 and way.trips[1].fetch==6 and way.lack==0)
assert(hasLabel("Тернистая долина") and hasLabel("взять сейчас") and hasLabel("на почте 4, в банке 2"))
assert(hasLabel("Почта проверена 0 мин. назад") and hasLabel("Банк проверен 0 мин. назад"))
-- Stored items are not bought again, yet are not reported as carried.
local stash=S.evaluate(S.byID[S.quests[94333].id])
assert(stash.cost==0 and stash.bank==2 and stash.mail==0 and S.away(stash)=="В банке")
assert(S.away(S.evaluate(S.quests[94226]))=="На почте" and not S.away(S.evaluate(S.quests[94217])))
print("OK: 150 hand-in places, zones by region, mailbox and bank contents")

-- Collecting a letter moves the items without counting them twice.
event("MAIL_SHOW");event("MAIL_INBOX_UPDATE")
local taken=table.remove(letters,1)
inventory[#inventory+1]=taken
event("MAIL_INBOX_UPDATE");event("BAG_UPDATE_DELAYED");settle()
assert(S.have(taken[1])==1 and S.awaiting(taken[1])==0 and S.bags[taken[1]]==1)
event("MAIL_CLOSED");flush(3);assert(not S.mailOpen)
-- A purchase is on its way until the mailbox shows it, then counts once.
local late,lateItem=parts(94238)
S.mail[late]={count=1,at=time(),bag=0};S.mail[lateItem]={count=1,at=time(),bag=0}
assert(S.awaiting(late)==1)
kit(letters,94238);openMail()
assert(S.awaiting(late)==1 and not S.mail[late] and S.inbox[late]==1)
event("MAIL_CLOSED");flush(3)
-- Cash on delivery is not ours.
local codBlank,codItem=parts(94220)
letters[#letters+1]={codBlank,1,cod=5000};letters[#letters+1]={codItem,1}
openMail()
assert(S.have(codBlank)==0 and S.have(codItem)==1)
assert(#S.route().partial==1 and S.route().partial[1].missing=="Нет бланка")
event("MAIL_CLOSED");flush(3)
-- A crowded mailbox lists only its top. Older letters are remembered.
listed=1;openMail()
assert(S.have(lateItem)==1 and SnabCharacterDB.inbox.hidden==#letters-1 and hasLabel("не видно"))
local top=table.remove(letters,1);inventory[#inventory+1]=top;listed=0
event("MAIL_INBOX_UPDATE");event("BAG_UPDATE_DELAYED");settle()
assert(S.awaiting(top[1])==0 and S.have(top[1])==1 and S.have(lateItem)==1)
listed=nil;event("MAIL_CLOSED");flush(3)
print("OK: collected letters, purchases on the way, cash on delivery and a crowded mailbox")

-- Trips respect the bags. Everything complete is handed in exactly once.
letters={};stored={};inventory={};SnabCharacterDB=nil;S.mail={}
event("PLAYER_LOGIN")
for quest in pairs(S.quests) do kit(letters,quest) end
freeSlots=50;openMail();event("MAIL_CLOSED");flush(3)
way=S.route()
assert(way.kits==150 and way.room==50 and way.rep==34875)
local seenKit,total={},0
for i,t in ipairs(way.trips) do
 assert(t.slots<=50 and #t.kits>0)
 for _,k in ipairs(t.kits) do
  assert(not seenKit[k.r.id] and k.trip==i);seenKit[k.r.id]=true;total=total+1
 end
end
assert(total==150 and #way.trips>=6)
local land,crossed=nil,0
for _,t in ipairs(way.trips) do for _,z in ipairs(t.zones) do
 local now=S.zones[z.map].land
 if land and now~=land then crossed=crossed+1 end
 land=now
end end
assert(crossed==1 and S.zones[way.trips[1].zones[1].map].region==1)
local before=names(way)
-- Flying does not reshuffle the order, resting in another town does.
resting=false;px,py,pland=-7000,-3900,1
event("BAG_UPDATE_DELAYED");settle();assert(names(S.route())==before)
resting=true;event("BAG_UPDATE_DELAYED");settle()
assert(S.route().trips[1].zones[1].map==1446)
px,py,pland=-8800,630,0;event("BAG_UPDATE_DELAYED");settle();assert(names(S.route())==before)
-- A pinned zone goes first and the choice survives a restart.
S.refresh()
for _,b in ipairs(frames) do if b.kind=="Button" and rawget(b,"key")=="1/1434" then b.scripts.OnClick(b);break end end
click("Начать с этой локации")
assert(SnabCharacterDB.routeStart==1434 and S.route().trips[1].zones[1].map==1434)
event("PLAYER_LOGIN");assert(S.route().pinned==1434)
S.refresh();click("Вернуть обычный порядок")
assert(names(S.route())==before)
-- A row puts the waypoint on its recipient.
local aim
for _,b in ipairs(frames) do if b.kind=="Button" and b.shown and rawget(b,"kit") then aim=b;break end end
aim.scripts.OnClick(aim)
local spot=aim.kit.place
assert(pinned.map==spot.map and math.abs(pinned.x*100-spot.x)<.001 and hasLabel("Метка на карте"))
print("OK: 150 writs in trips within the bags, stable order, pinned start and waypoint")

-- Bags full of writs for a later trip: the plan says what has to leave.
letters={};stored={};inventory={};SnabCharacterDB=nil
event("PLAYER_LOGIN")
for _,q in ipairs({94217,94226,94235,94244,94253}) do kit(letters,q) end
for _,q in ipairs({94333,94342,94351,94360}) do kit(inventory,q) end
freeSlots=4;openMail();event("MAIL_CLOSED");flush(3)
way=S.route()
assert(way.room==12 and #way.trips==2 and way.trips[1].zones[1].map==1434 and way.trips[1].slots==10)
assert(way.lack==6 and hasLabel("разложи в банке") and not hasLabel("освободи"))
for _,b in ipairs(frames) do if b.kind=="Button" and rawget(b,"key")=="trip1" then b.scripts.OnClick(b);break end end
assert(hasLabel("Кнопка у банка поменяет их на нужные") and hasLabel("Убери"))
-- Slots taken by the player's own things are the player's to free.
local writs=inventory;inventory={};freeSlots=2;S.inventory();S.refresh()
assert(S.route().lack==8 and hasLabel("освободи 8 ячеек") and hasLabel("освободи ещё 8 ячеек"))
inventory=writs;freeSlots=4;S.inventory();S.refresh()
local tipLines={}
local tip=setmetatable({AddLine=function(_,v) tipLines[#tipLines+1]=v end},{__index=function() return noop end})
S.routeTip(tip,(parts(94217)));assert(tipLines[1]:find("Коротышка Джон Мифрил",1,true) and tipLines[2]:find("Бери с собой",1,true))
tipLines={};S.routeTip(tip,select(2,parts(94333)));assert(tipLines[2]:find("Ходка 2",1,true))
tipLines={};S.routeTip(tip,select(2,parts(94212)));assert(#tipLines==0)
-- Handing in removes the writ, and the next trip moves up.
for _,q in ipairs({94217,94226,94235,94244,94253}) do event("QUEST_TURNED_IN",q) end
letters={};openMail();event("MAIL_CLOSED");flush(3)
way=S.route();assert(#way.trips==1 and way.trips[1].zones[1].map==1452 and way.trips[1].fetch==0)
assert(hasLabel("Всё собрано, можно вылетать"))
click("К списку");assert(not S.routing)
-- The game's mailbox marks only the letters of the first trip.
letters={};inventory={};for _,q in ipairs({94217,94333}) do kit(letters,q) end
S.sync();flags={};SnabCharacterDB=nil;event("PLAYER_LOGIN");freeSlots=2
InboxFrame={pageNum=1,IsShown=yes}
for i=1,7 do _G["MailItem"..i.."Button"]=CreateFrame("Button");_G["MailItem"..i.."Button"].CreateTexture=function() local m=CreateFrame();m.SetShown=function(f,v) f.shown=v end;_G["mark"..i]=m;return m end end
local paging
InboxFrame_Update=noop
hooksecurefunc=function(name,fn) assert(name=="InboxFrame_Update" and not paging);paging=fn end
openMail()
assert(mark1.shown and mark2.shown)
-- With more writs the first trip goes to Duskwood, so the marks move to its letters.
for _,q in ipairs({94226,94235,94244,94253,94214,94223,94232,94241,94250,94319,94328,94337}) do kit(letters,q) end
openMail()
way=S.route()
assert(way.trips[1].zones[1].map==1431 and S.tripOf(S.quests[94214])==1 and S.tripOf(S.quests[94217])>1 and S.tripOf(S.quests[94333])>1)
assert(not mark1.shown and not mark2.shown and not mark7)
-- Turning the page redraws them. Letters 13 and 14 belong to 94214.
assert(letters[13][1]==S.quests[94214].id)
InboxFrame.pageNum=2;paging()
assert(mark6.shown and mark7.shown and not mark1.shown and not mark5)
InboxFrame.pageNum=1;paging()
assert(not mark6.shown and not mark7.shown)
print("OK: full bags, later trips, item tooltips, hand-in and mailbox marks")

-- One click collects the letters of the first trip and leaves the others.
local requests,visible,answer=0,nil,"ok"
listed=nil
hooksecurefunc=noop;InboxFrame=nil
local function mailbox(n) visible=n;listed=n and math.min(n,#letters) or nil end
C_Mail={IsCommandPending=function() return false end}
CheckInbox=function() requests=requests+1;mailbox(visible);event("MAIL_INBOX_UPDATE") end
TakeInboxItem=function(i,j)
 assert(j==1 and letters[i] and not letters[i].cod)
 if answer=="silent" then return end
 if answer=="refuse" or freeSlots==0 then return event("MAIL_FAILED") end
 inventory[#inventory+1]=table.remove(letters,i);freeSlots=freeSlots-1
 if listed then listed=listed-1 end
 event("MAIL_INBOX_UPDATE");event("BAG_UPDATE_DELAYED")
end
local function grab(text) for _,b in ipairs(frames) do if b.kind=="Button" and b.shown and type(b.text)=="string" and b.text:find("^"..(text or "Забрать с почты")) then return b end end end
local function press(text) local b=assert(grab(text));b.scripts.OnClick(b) end
local function start(own,mail,free)
 letters={};inventory={};stored={};SnabCharacterDB=nil;S.mail={};S.notice=nil;answer="ok";requests=0;mailbox(nil)
 event("PLAYER_LOGIN")
 for _,q in ipairs(own) do kit(inventory,q) end
 for _,q in ipairs(mail) do kit(letters,q) end
 freeSlots=free
end
local function run(limit) for i=1,limit do if not S.collecting() then break end;wallclock=wallclock+1;flush(3) end end
local duskwood,winterspring={94214,94223,94232,94241,94250},{94333,94342,94351,94360}
local function mixed() local out={};for i=1,5 do out[#out+1]=winterspring[i];out[#out+1]=duskwood[i] end;return out end
start({},mixed(),10);openMail()
if not S.routing then click("Маршрут") end
letters[#letters+1]={(parts(94214)),1,cod=500}
assert(S.route().room==10 and grab().text=="Забрать с почты   •   10")
press();assert(hasLabel("Остановить"));run(50)
assert(not S.collecting() and freeSlots==0 and #letters==9 and letters[9].cod)
for _,q in ipairs(duskwood) do local a,b,n=parts(q);assert(S.bags[a]==1 and S.bags[b]==n) end
for _,q in ipairs(winterspring) do assert(not S.bags[(parts(q))] and S.inbox[(parts(q))]==1) end
settle();assert(hasLabel("Забрано с почты 10 из 10") and hasLabel("Всё собрано, можно вылетать") and not grab())
assert(requests==0)
-- Little space: whole writs only, never half of one.
start({},mixed(),3);openMail();S.refresh()
assert(grab().text=="Забрать с почты   •   2");press();run(50);settle()
assert(#inventory==2 and S.byID[inventory[1][1]].options[1].id==inventory[2][1] and hasLabel("не хватило места"))
start({},mixed(),1);openMail();S.refresh();assert(grab().text=="Забрать с почты: нет места")
-- Closing the mailbox or pressing again stops at once.
start({},mixed(),10);openMail();S.refresh();press();run(3);assert(S.collecting())
event("MAIL_CLOSED");local had=#inventory;assert(not S.collecting());flush(3);flush(3);flush(3)
assert(#inventory==had and had>0 and had<10 and hasLabel("Почта закрыта") and grab().text=="Забрать с почты: открой ящик")
openMail();press();run(1);press("Остановить   •");had=#inventory;run(5);settle()
assert(#inventory==had and hasLabel("Остановлено"))
-- A refused item is tried twice and skipped, a silent server ends the attempt.
start({},{94214},10);openMail();S.refresh();answer="refuse";press();run(50);settle()
assert(#inventory==0 and hasLabel("забери вручную"))
start({},{94214},10);openMail();S.refresh();answer="silent";press();run(50);settle()
assert(#inventory==0 and hasLabel("Почта не отвечает"))
-- A crowded mailbox. The addon knows the hidden purchases, waits for the refresh and goes on.
local function bought() for _,m in ipairs(letters) do S.mail[m[1]]={count=m[2],at=time(),bag=0} end end
start({},mixed(),10);mailbox(12);bought();openMail();S.refresh()
assert(SnabCharacterDB.inbox.hidden==6 and grab().text=="Забрать с почты   •   10")
press();run(20)
assert(S.collecting():find("6 из 10   •   жду письма",1,true) and #inventory==6 and requests==0)
run(200);settle();assert(#inventory==10 and requests==1 and hasLabel("Забрано с почты 10 из 10"))
-- No visible letter belongs to the trip, so waiting would change nothing. Offer the upper ones for the bank.
start({},{94333,94342,94351,94360,94319,94328,94337,94214,94223,94232,94241,94250},10);mailbox(12);bought();openMail()
SnabCharacterDB.routeStart=1431;S.refresh()
assert(grab("Забрать верхние для банка").text=="Забрать верхние для банка   •   10")
press("Забрать верхние для банка");run(30);settle()
assert(#inventory==10 and requests==0 and hasLabel("Открой банк и нажми «Разложить»"))
for _,q in ipairs(duskwood) do assert(not S.bags[(parts(q))]) end
S.refresh();assert(grab("Нет места: сначала разложи вещи в банке"))
print("OK: one-click collection of the first trip, space, stops, refusals and a crowded mailbox")

-- Bank: real slots, a cursor and stacks that stay locked for a moment.
event("MAIL_CLOSED");flush(3);flush(3)
local boxes,cursor,refuse,moved
local swaps=0
local function put(b,item,n) for slot=1,boxes[b].size do if not boxes[b][slot] then boxes[b][slot]={itemID=item,stackCount=n};return true end end end
local function free(b) local n=0;for i=1,boxes[b].size do if not boxes[b][i] then n=n+1 end end;return n end
local function open(b) return boxes[b] and (b<5 or S.bankOpen) end
C_Container={
 GetContainerNumSlots=function(b) return open(b) and boxes[b].size or 0 end,
 GetContainerItemInfo=function(b,i) return open(b) and boxes[b][i] or nil end,
 GetContainerNumFreeSlots=function(b) return open(b) and free(b) or 0,open(b) and boxes[b].kind or 0 end,
 PickupContainerItem=function(b,i)
  assert(open(b) and i<=boxes[b].size)
  if not cursor then
   local item=boxes[b][i]
   if item and not item.isLocked then item.isLocked=true;cursor={b,i,item} end
   return
  end
  local from,other=cursor,boxes[b][i];cursor=nil
  assert(not other or (S.byID[other.itemID] or S.goods[other.itemID]) and not other.isLocked,"never swaps the player's own things")
  assert(not boxes[b].kind,"never uses special bags")
  if refuse then from[3].isLocked=nil;return end
  if other then other.isLocked=true;swaps=swaps+1 end
  C_Timer.After(.05,function()
   from[3].isLocked=nil;if other then other.isLocked=nil end
   boxes[from[1]][from[2]]=other;boxes[b][i]=from[3];moved=moved+1;event("BAG_UPDATE_DELAYED")
  end)
 end}
CursorHasItem=function() return cursor~=nil end
ClearCursor=function() if cursor then cursor[3].isLocked=nil end;cursor=nil end
C_Bank.FetchPurchasedBankTabIDs=function(kind) return kind==0 and {6,7} or {15} end
TakeInboxItem=function(i)
 if free(0)==0 and free(1)==0 then return event("MAIL_FAILED") end
 local m=table.remove(letters,i);if not put(0,m[1],m[2]) then put(1,m[1],m[2]) end
 if listed then listed=listed-1 end
 event("MAIL_INBOX_UPDATE");event("BAG_UPDATE_DELAYED")
end
local function has(b,q) local n=0;local x,y=parts(q);for i=1,boxes[b].size do local v=boxes[b][i];if v and (v.itemID==x or v.itemID==y) then n=n+1 end end;return n end
local function where(q) return has(0,q)+has(1,q),has(6,q)+has(7,q)+has(15,q) end
local function fresh(bag,bank)
 letters={};SnabCharacterDB=nil;S.mail={};S.notice=nil;answer="ok";requests=0;mailbox(nil);cursor=nil;refuse=nil;moved=0;swaps=0
 boxes={[0]={size=bag},[1]={size=0},[2]={size=4,kind=32},[6]={size=bank},[7]={size=0},[15]={size=4}}
 event("PLAYER_LOGIN")
end
local function give(b,quests) for _,q in ipairs(quests) do local x,y,n=parts(q);assert(put(b,x,1) and put(b,y,n)) end end
local function visitBank() event("BANKFRAME_OPENED");flush(1);settle();settle() end
local function leaveBank() event("BANKFRAME_CLOSED");settle();settle() end
local function work(limit) for i=1,limit or 2000 do if not (S.sorting() or S.collecting()) then break end;if i%5==0 then wallclock=wallclock+1 end;flush(3) end;settle();settle() end
-- Bags hold later writs and a blank without its item, the bank holds the first trip.
fresh(12,40);give(0,winterspring);put(0,(parts(94319)),1);put(0,2589,20);give(6,{94214,94223,94232});give(15,{94241})
event("BAG_UPDATE_DELAYED");settle();S.refresh()
assert(grab("Разложить вещи: открой банк"))
visitBank()
assert(S.route().trips[1].zones[1].map==1431 and grab("Разложить").text=="Разложить   •   взять 8, убрать 9",grab("Разложить").text)
press("Разложить");assert(hasLabel("Остановить   •   0 из 17"));work()
for _,q in ipairs({94214,94223,94232,94241}) do local x,y=where(q);assert(x==2 and y==0,q) end
for _,q in ipairs(winterspring) do local x,y=where(q);assert(x==0 and y==2 and has(15,q)==0,q) end
assert(free(2)==4 and select(2,where(94319))==1 and moved+swaps==17 and hasLabel("Разложено 17 из 17") and hasLabel("Всё собрано, можно вылетать"))
local cloth;for i=1,12 do cloth=cloth or (boxes[0][i] and boxes[0][i].itemID==2589) end;assert(cloth)
assert(grab("Сумки уже разложены"))
-- After hand-in the next trip becomes the first one, and the same button fetches it.
for _,q in ipairs({94214,94223,94232,94241}) do event("QUEST_TURNED_IN",q) end
for i=1,12 do if boxes[0][i] and boxes[0][i].itemID~=2589 then boxes[0][i]=nil end end
leaveBank();S.refresh();assert(grab("Разложить вещи: открой банк"));visitBank();press("Разложить");work()
for _,q in ipairs(winterspring) do assert(where(q)==2) end
leaveBank()
-- Not one empty slot on either side: things change places one for one.
fresh(14,10);give(0,winterspring);give(0,{94319});for i=1,4 do put(0,2589,20) end;give(6,duskwood)
visitBank();assert(free(0)==0 and free(6)==0 and SnabCharacterDB.bank.free==0)
assert(#S.route().trips[1].kits==5 and grab("Разложить").text=="Разложить   •   взять 10, убрать 10" and hasLabel("Кнопка у банка поменяет"))
press("Разложить");work()
assert(moved==10 and swaps==10 and hasLabel("Разложено 20 из 20") and hasLabel("Всё собрано, можно вылетать"))
for _,q in ipairs(duskwood) do assert(where(q)==2) end;for _,q in ipairs(winterspring) do assert(where(q)==0) end
leaveBank()
-- The account bank changes places only with items it accepts.
ItemLocation={CreateFromBagAndSlot=function(_,b,i) return {b,i} end}
for _,accepts in ipairs({true,false}) do
 C_Bank.IsItemAllowedInBankType=function(kind,at) assert(kind==2 and boxes[at[1]][at[2]]);return accepts end
 fresh(10,1);boxes[15].size=10;give(0,winterspring);give(0,{94319});put(6,2589,20);give(15,duskwood)
 visitBank();press("Разложить");work()
 for _,q in ipairs(duskwood) do assert(where(q)==(accepts and 2 or 0)) end;assert(has(15,94333)==(accepts and 2 or 0))
 assert(hasLabel(accepts and "Разложено 20 из 20" or "нет места"));leaveBank()
end
-- With both sides full the letters cannot be collected yet. The first trip leaves them
-- for later, takes what can be had now, and keeps the nearest of the rest in the bags.
fresh(12,8);give(0,{94214,94223});give(0,winterspring);give(6,{94217,94226,94235,94244})
for _,q in ipairs({94232,94241,94250}) do kit(letters,q) end
openMail();event("MAIL_CLOSED");settle();settle();visitBank()
way=S.route()
for _,k in ipairs(way.trips[1].kits) do assert(k.letters==0) end
assert(way.trips[1].slots==12 and way.kits==13 and #way.trips[1].zones==2)
press("Разложить");work();assert(swaps==8 and hasLabel("Всё собрано, можно вылетать"))
for _,q in ipairs({94214,94223,94217,94226,94235,94244}) do assert(where(q)==2,q) end
leaveBank()
-- The first hand-ins free slots, and the postponed letters move up at the next mailbox.
event("QUEST_TURNED_IN",94214);event("QUEST_TURNED_IN",94223)
for i=1,12 do local v=boxes[0][i];for _,q in ipairs({94214,94223}) do local x,y=parts(q);if v and (v.itemID==x or v.itemID==y) then boxes[0][i]=nil end end end
event("BAG_UPDATE_DELAYED");settle();openMail();S.refresh()
assert(grab("Забрать с почты").text=="Забрать с почты   •   4");press();work()
local got=0;for _,q in ipairs({94232,94241,94250}) do if where(q)==2 then got=got+1 end end;assert(got==2 and free(0)==0)
event("MAIL_CLOSED");settle();settle()
-- A few empty slots in the bank take the farthest writs, never more than fit.
fresh(12,12);give(0,winterspring);give(0,{94217,94226});give(6,duskwood);SnabCharacterDB.routeStart=1431
visitBank();press("Разложить");work()
assert(hasLabel("Разложено 22 из 22") and swaps==10 and free(6)==0)
for _,q in ipairs(duskwood) do assert(where(q)==2) end
leaveBank()
-- A stack split over slots moves whole, a personal spare stack stays.
fresh(12,40);give(0,{94333});local spare=select(2,parts(94333));put(0,spare,50);give(6,duskwood);SnabCharacterDB.routeStart=1431
visitBank();press("Разложить");work()
assert(where(94333)==1);local kept;for i=1,12 do kept=kept or (boxes[0][i] and boxes[0][i].stackCount==50) end;assert(kept)
leaveBank()
-- Closing the bank, holding an item and refusals.
fresh(12,40);give(0,winterspring);give(6,duskwood);visitBank();press("Разложить");flush(3);flush(3);flush(3)
event("BANKFRAME_CLOSED");local at=moved;assert(not S.sorting());settle();settle();settle()
assert(moved<=at+1 and moved<18 and hasLabel("Банк закрыт"))
visitBank();cursor={0,1,{}};press("Разложить");local held=cursor;for i=1,20 do flush(3) end;assert(cursor==held and S.sorting())
cursor=nil;work();assert(hasLabel("Разложено"));for _,q in ipairs(duskwood) do assert(where(q)==2) end
leaveBank()
fresh(12,40);give(6,{94214});visitBank();refuse=true;press("Разложить");work();assert(moved==0 and hasLabel("игра не дала переложить"))
leaveBank()
-- The whole way from a crowded mailbox: collect, sort at the bank, repeat until ready.
fresh(12,60)
for _,q in ipairs(winterspring) do kit(letters,q) end;for _,q in ipairs({94319,94328,94337}) do kit(letters,q) end;for _,q in ipairs(duskwood) do kit(letters,q) end
mailbox(10);bought()
local rounds=0
repeat
 rounds=rounds+1;assert(rounds<10)
 openMail();for i=1,2 do S.refresh();local b=grab("Забрать");if b and not b.text:find(":") then b.scripts.OnClick(b);work() end end
 event("MAIL_CLOSED");settle();settle()
 visitBank();local b=grab("Разложить   •");if b then b.scripts.OnClick(b);work() end;leaveBank()
until hasLabel("Всё собрано, можно вылетать")
for _,q in ipairs(duskwood) do assert(where(q)==2) end
print("OK: bank sorting, next trip, tight space, spare stacks, interruptions and the way from a crowded mailbox")
