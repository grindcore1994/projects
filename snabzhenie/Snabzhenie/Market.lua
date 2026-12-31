local _,S=...
local A=C_AuctionHouse
local job
S.priceRevision=0
local function market()
 local realm=GetRealmName()
 if not realm or realm=="" then
  local function rule(k)
   return Enum and Enum.GameRule and Enum.GameRule[k] and C_GameRules and C_GameRules.IsGameRuleActive(Enum.GameRule[k])
  end
  realm=(rule("RPRuleset") and "RP" or "")..(rule("PvPRuleset") and "PvP" or "PvE")
 end
 return table.concat({GetCurrentRegion(),realm,UnitFactionGroup("player") or "?",S.neutral and "N" or "F"},"/")
end
function S.loadMarket()
 local m=SnabMarketDB[market()]
 S.scanned=m and m.at
 S.prices=m and m.prices or {}
 S.cached=false
 if m or S.neutral then return end
 local auctionator=Auctionator and Auctionator.API and Auctionator.API.v1
 if not (auctionator and auctionator.GetAuctionAgeByItemID and auctionator.GetAuctionPriceByItemID) then return end
 for id in pairs(S.watch) do
  local ok,days=pcall(auctionator.GetAuctionAgeByItemID,"Snabzhenie",id)
  if ok and days and days<=1 then
   local got,p=pcall(auctionator.GetAuctionPriceByItemID,"Snabzhenie",id)
   if got and p and p>0 then S.prices[id]={price=p,age=days}; S.cached=true end
  end
 end
end
local function finish(message)
 job=nil
 S.busy=false
 S.notice=message
 S.refresh()
end
-- Protect the previous snapshot when another addon starts a different search.
if hooksecurefunc and A then
 for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery","RequestMoreBrowseResults","SearchForItemKeys"}) do
  if A[method] then hooksecurefunc(A,method,function()
   if job and not job.sending then finish("Другой поиск прервал сканирование. Предыдущие цены сохранены.") end
  end) end
 end
end
local function send(j)
 if job~=j then return end
 if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
  j.wait=j.wait+1
  if j.wait>60 then return finish("Очередь аукциона занята. Повтори позже.") end
  return C_Timer.After(.4,function() send(j) end)
 end
 j.wait=0
 local token={}
 j.token=token
 local ok,v
 j.sending=true
 if j.ids then
  j.id=j.ids[j.page]
  S.notice="Проверяю лоты "..j.page.."/"..#j.ids.."   "..S.watch[j.id]
  ok,v=pcall(A.SendSearchQuery,A.MakeItemKey(j.id),{},true)
 else
  S.notice="Сканирую аукцион   •   Страница "..j.page.."   •   Найдено товаров: "..j.count
  if j.page==1 then ok,v=pcall(A.SendBrowseQuery,{searchString="",filters={},sorts={},itemClassFilters={}})
  else ok,v=pcall(A.RequestMoreBrowseResults) end
 end
 j.sending=false
 if job~=j or j.token~=token then return end
 if not ok or v==false then return finish("Аукцион отклонил запрос. Дождись завершения других поисков.") end
 S.progress()
 C_Timer.After(15,function()
  if job==j and j.token==token then finish("Нет ответа от аукциона. Предыдущие цены сохранены.") end
 end)
end
local function nextPage(j)
 j.token=nil
 j.page=j.page+1
 C_Timer.After(.4,function() send(j) end)
end
function S.scan(row)
 if S.bulk then return end
 if job then return finish("Сканирование остановлено. Предыдущие цены сохранены.") end
 if not S.open then return finish("Сначала открой аукцион у аукциониста.") end
 if not (A and A.SendBrowseQuery and A.RequestMoreBrowseResults and A.HasFullBrowseResults and A.GetBrowseResults) then
  return finish("Сканирование недоступно в этом клиенте.")
 end
 local j={page=1,prices={},wait=0,count=0,key=market()}
 if row then
  if not S.scanned then return finish("Сначала выполни обзор аукциона.") end
  if not (A.SendSearchQuery and A.MakeItemKey and A.GetCommoditySearchResultInfo and A.GetNumCommoditySearchResults) then
   return finish("Проверка отдельных лотов недоступна.")
  end
  j.ids={}
  for _,o in ipairs(row.options) do
   if o.need>1 and S.prices[o.id] then j.ids[#j.ids+1]=o.id end
  end
  if #j.ids==0 then return finish("Нет стопок для уточнения.") end
 end
 job=j
 S.busy=true
 S.refresh()
 send(j)
end
local function browse(j,added,rows)
 if not j.token then return end
 if j.page==1 and added then return finish("Поиск изменился. Предыдущие цены сохранены.") end
 if not added or type(rows)~="table" then
  rows=A.GetBrowseResults() or {}
  if not added and j.page>1 and #rows<=j.lines then return finish("Поиск изменился. Предыдущие цены сохранены.") end
  j.prices={}; j.count=0; j.lines=0
 end
 j.lines=j.lines+#rows
 for _,row in ipairs(rows) do
  local key=row.itemKey
  local id=key and key.itemID
  if S.watch[id] and (key.itemSuffix or 0)==0 and (row.totalQuantity or 0)>0 and (row.minPrice or 0)>0 then
   local old=j.prices[id]
   if not old then j.count=j.count+1 end
   if not old or row.minPrice<old.price then j.prices[id]={price=row.minPrice,qty=row.totalQuantity} end
  end
 end
 if A.HasFullBrowseResults() then
  if j.count==0 then return finish("Нет подходящих товаров. Предыдущие цены сохранены.") end
  SnabMarketDB[j.key]={at=time(),prices=j.prices}
  S.loadMarket()
  S.releaseOrder()
  return finish(nil)
 end
 if #rows==0 or j.page>=1500 then return finish("Сканирование прервано. Предыдущие цены сохранены.") end
 nextPage(j)
end
local function commodityPrices(id)
 local levels,total={},0
 for i=1,A.GetNumCommoditySearchResults(id) do
  local row=A.GetCommoditySearchResultInfo(id,i)
  if row and (row.unitPrice or 0)>0 and (row.quantity or 0)>0 and not row.containsOwnerItem and not row.containsAccountItem then
   levels[#levels+1]={row.unitPrice,row.quantity}
   total=total+row.quantity
  end
 end
 table.sort(levels,function(a,b) return a[1]<b[1] end)
 return {price=levels[1] and levels[1][1],qty=total,levels=levels}
end
local function detailed(j,id)
 if not j.token or id~=j.id then return end
 j.prices[id]=commodityPrices(id)
 if j.page<#j.ids then return nextPage(j) end
 for k,p in pairs(j.prices) do S.prices[k]=p end
 S.priceRevision=S.priceRevision+1
 finish("Уточнено по доступным лотам: "..#j.ids..". Другие цены — оценка по минимуму.")
end
function S.auctionEvent(event,arg)
 if event=="AUCTION_HOUSE_SHOW" then
  S.open=true
  local faction=UnitFactionGroup("npc")
  S.neutral=faction and faction~=UnitFactionGroup("player") or false
  for _,id in ipairs({35,976,2255}) do
   local name=C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
   if name and (name==GetSubZoneText() or name==GetMinimapZoneText()) then S.neutral=true end
  end
  S.loadMarket()
  finish(nil)
 elseif event=="AUCTION_HOUSE_CLOSED" then
  S.open=false
  S.undock()
  finish(job and "Аукцион закрыт. Поиск остановлен." or nil)
 elseif job and job.ids then
  if event=="COMMODITY_SEARCH_RESULTS_UPDATED" then detailed(job,arg)
  elseif event=="ITEM_SEARCH_RESULTS_UPDATED" and arg and arg.itemID==job.id then finish("Этот предмет продаётся поштучно. Проверь лоты вручную.") end
 elseif job and event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then browse(job,false)
 elseif job and event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then browse(job,true,arg) end
end
function S.shop(row)
 if not row then return end
 return S.shopRows({row})
end
function S.shopRows(rows)
 if S.busy or S.bulk then return end
 if not S.open then return finish("Открой аукцион для поиска покупок.") end
 local terms,seen={},{}
 for _,row in ipairs(rows) do
  if row.done or S.done[row.r.quest] or row.locked then return finish("Список изменился. Проверь выбранные задания.") end
  for _,o in ipairs({row.base,row.best}) do
   if o.need>0 and not seen[o.id] then
    seen[o.id]=true
    local name=C_Item.GetItemNameByID and C_Item.GetItemNameByID(o.id)
    if not name and GetLocale()=="ruRU" then name=S.watch[o.id] end
    if not name then return finish("Предмет ещё не загружен. Наведи на него курсор.") end
    terms[#terms+1]=name
   end
  end
 end
 if #terms==0 then return finish("Всё уже есть в сумках или куплено.") end
 local auctionator=Auctionator and Auctionator.API and Auctionator.API.v1
 if not (auctionator and auctionator.MultiSearchExact) then return finish("Для поиска по списку нужен Auctionator.") end
 if pcall(auctionator.MultiSearchExact,"Snabzhenie",terms) then
  S.notice="Поиск в Auctionator   •   "..table.concat(terms,", ")
  S.keepPlace(rows[1],#rows>1)
 else finish("Auctionator сейчас не готов к поиску.") end
end

-- Match successful purchases to their actual auction/item IDs. Searching,
-- bidding and asking for a commodity quote are never counted as purchases.
local auctions,commodity={},nil
local function remember(id,qty,auction)
 if not S.watch[id] or type(qty)~="number" or qty<=0 then return end
 local e=S.mail[id] or {count=0}
 e.at=time()
 e.count=e.count+qty
 e.bag=S.bags[id] or 0
 S.mail[id]=e
 S.priceRevision=S.priceRevision+1
 local p=S.prices[id]
 if p and p.qty then
  p.qty=math.max(0,p.qty-qty)
  local left=qty
  while p.levels and p.levels[1] and left>0 do
   local first=p.levels[1]
   local used=math.min(first[2],left)
   first[2]=first[2]-used
   left=left-used
   if first[2]<=0 then table.remove(p.levels,1) end
  end
  if p.levels then p.price=p.levels[1] and p.levels[1][1] end
 end
 S.notice="Куплено: "..S.watch[id].." × "..qty.."   •   Забери на почте"
 S.bulkPaid(id,qty,auction)
 S.refresh()
end
if A and hooksecurefunc then
 if A.CancelCommoditiesPurchase then
  hooksecurefunc(A,"CancelCommoditiesPurchase",function() commodity=nil end)
 end
 if A.ConfirmCommoditiesPurchase then
  hooksecurefunc(A,"ConfirmCommoditiesPurchase",function(id,n)
   commodity=S.watch[id] and {id=id,n=n,at=time()} or nil
  end)
 end
 if A.PlaceBid and A.GetAuctionInfoByID then
  hooksecurefunc(A,"PlaceBid",function(auction)
   local ok,row=pcall(A.GetAuctionInfoByID,auction)
   local id=ok and row and row.itemKey and row.itemKey.itemID
   if id and S.watch[id] then auctions[auction]={id=id,n=row.quantity or 1} end
  end)
 end
end
function S.trackPurchase(event,arg,qty)
 if event=="AUCTION_HOUSE_SHOW" then
  auctions={};commodity=nil
 elseif event=="ITEM_SEARCH_RESULTS_UPDATED" or event=="ITEM_SEARCH_RESULTS_ADDED" then
  if not (arg and S.watch[arg.itemID] and A and A.GetNumItemSearchResults and A.GetItemSearchResultInfo) then return end
  for i=1,A.GetNumItemSearchResults(arg) do
   local r=A.GetItemSearchResultInfo(arg,i)
   if r and r.auctionID then auctions[r.auctionID]={id=arg.itemID,n=r.quantity or 1} end
  end
 elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
  local info=auctions[arg]
  if info then auctions[arg]=nil;remember(info.id,info.n,arg) end
 elseif event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE" then
  commodity=nil
 elseif event=="COMMODITY_PURCHASED" or event=="COMMODITY_PURCHASE_SUCCEEDED" then
  local order=commodity
  if not order or time()-order.at>25 then return end
  if event=="COMMODITY_PURCHASED" and (arg~=order.id or qty~=order.n) then return end
  commodity=nil
  remember(order.id,order.n)
 end
end

-- One queue for the complete crate plan. Recheck the price ladder for each
-- selected item before spending, then recompute if a cheaper filling wins.
local function shoppingList(plan)
 local list,byID,groups={},{},{}
 for _,x in ipairs(plan.rows) do
  -- A box type may have several fillings and a separate empty reservation.
  -- Use the allocated costs so neither owned boxes nor cheap lots are reused.
  local id=x.r.id
  local group=groups[id] or {id=id,fill=0,empty=0,boxCost=0,fillCost=0}
  groups[id]=group
  group.boxCost=group.boxCost+x.base.cost
  if x.receipt then group.empty=group.empty+x.n
  else
   group.fill=group.fill+x.n
   group.fillCost=group.fillCost+x.best.cost
  end
  for _,o in ipairs({x.base,x.best}) do
   if o.need>0 then
    local entry=byID[o.id]
    if not entry then
     entry={id=o.id,n=0,cost=0,group=group}
     byID[o.id]=entry
     list[#list+1]=entry
    end
    entry.n=entry.n+o.need
    entry.cost=entry.cost+o.cost
   end
  end
 end
 return list
end
-- A long queue can outlive the first price check. Refresh only the materials
-- needed for the upcoming box type, avoiding a full rescan on every purchase.
local function staleMaterial(q)
 local first=q.list[1]
 if first.id~=first.group.id then return end
 for _,e in ipairs(q.list) do
  if e.group==first.group and e~=first and (not q.checked[e.id] or time()-q.checked[e.id]>=30) then
   return e
  end
 end
end
local function stop(message)
 local q=S.bulk
 if not q then return end
 S.bulk=nil
 if (q.state=="quote" or q.state=="confirm") and not q.auction and A.CancelCommoditiesPurchase then
  pcall(A.CancelCommoditiesPurchase)
 end
 S.notice=message or "Закупка остановлена. Подтверждённые покупки учтены."
 S.refresh()
end
S.stopBulk=stop
local function stage(q,state,message,timeout)
 q.state=state
 q.message=message
 q.token={}
 local token=q.token
 if timeout then
  C_Timer.After(timeout,function()
   if S.bulk==q and q.token==token then
    stop(state=="sent" and "Нет ответа о покупке. Проверь почту перед повторной закупкой." or "Время ожидания истекло. Запусти закупку ещё раз.")
   end
  end)
 end
 S.drawBulk()
end
local function call(q,fn,...)
 q.sending=true
 local ok,v=pcall(fn,...)
 q.sending=nil
 if not ok or v==false then stop("Клиент отклонил запрос. Попробуй поиск в Auctionator.") end
end
local function query(q)
 if S.bulk~=q or q.state~="wait" then return end
 if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
  return C_Timer.After(.4,function() query(q) end)
 end
 q.key=A.MakeItemKey(q.entry.id)
 stage(q,"search","Проверяю цены и количество…",15)
 local sort=Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price
 call(q,A.SendSearchQuery,q.key,sort and {{sortOrder=sort,reverseSort=false}} or {},true)
end
local function selectNext(q)
 local plan=S.liveBoxPlan()
 if plan.error then return stop(plan.error) end
 local list=shoppingList(plan)
 q.remaining=plan.cost
 q.list=list
 q.auction=nil
 q.price=nil
 q.entry=nil
 if #list==0 then
  local summary=q.count>0 and ("   •   Куплено "..q.count.." шт. за "..S.money(q.paid)) or ""
  return stop(((plan.unavailable>0 or plan.short>0) and "Не хватает доступных лотов для цели." or "Закупка завершена. Забери покупки на почте.")..summary)
 end
 -- Reprice only new choices. All other candidates still use their scan price.
 for _,e in ipairs(list) do
  if not q.checked[e.id] then q.entry=e;break end
 end
 q.entry=q.entry or staleMaterial(q)
 q.checking=q.entry~=nil
 q.entry=q.entry or list[1]
 q.n=q.entry.n
 q.have=S.have(q.entry.id)
 stage(q,"wait","Жду аукцион…",25)
 C_Timer.After(.4,function() query(q) end)
end
function S.startBulk()
 if S.busy or S.bulk or not S.boxMode or not S.planning then return end
 if not S.open then return finish("Сначала открой аукцион.") end
 if not (A and A.SendSearchQuery and A.MakeItemKey and A.GetNumCommoditySearchResults and A.GetCommoditySearchResultInfo) then
  return finish("Здесь недоступна проверка лотов. Используй поиск в Auctionator.")
 end
 S.inventory()
 S.notice=nil
 S.bulk={checked={},paid=0,count=0}
 S.refresh()
 selectNext(S.bulk)
end
local function liveItems(key)
 local lots={}
 if not (A.GetNumItemSearchResults and A.GetItemSearchResultInfo) then return lots end
 for i=1,A.GetNumItemSearchResults(key) do
  local r=A.GetItemSearchResultInfo(key,i)
  if r and r.auctionID and not r.containsOwnerItem and not r.containsAccountItem and
    (r.buyoutAmount or 0)>0 and (r.quantity or 1)==1 then
   lots[#lots+1]={r.buyoutAmount,1,id=r.auctionID}
  end
 end
 table.sort(lots,function(a,b) return a[1]<b[1] end)
 return lots
end
local function valid(q)
 if not S.open or not S.window:IsShown() or not S.boxMode or not S.planning then return false end
 local entry=q.entry
 if S.have(entry.id)~=q.have then return false end
 local list=shoppingList(S.liveBoxPlan())
 if #list~=#q.list then return false end
 for i,e in ipairs(list) do
  local old=q.list[i]
  if e.id~=old.id or e.n~=old.n or e.cost~=old.cost
     or e.group.fill~=old.group.fill or e.group.empty~=old.group.empty then return false end
 end
 return true
end
local function confirm(q,price)
 q.price=price
 q.at=time()
 stage(q,"confirm","Проверь сумму и подтверди покупку.",20)
end
local function searched(q,items)
 local e=q.entry
 local p
 if items then
  local lots=liveItems(q.key)
  p={levels=lots,qty=#lots,price=lots[1] and lots[1][1]}
 else p=commodityPrices(e.id) end
 S.prices[e.id]=p
 S.priceRevision=S.priceRevision+1
 q.checked[e.id]=time()
 S.refresh()
 if q.checking or p.qty<e.n or not valid(q) or staleMaterial(q) then return selectNext(q) end
 if items then
  if not A.PlaceBid then return stop("Выкуп отдельных лотов недоступен.") end
  q.auction=p.levels[1].id
  q.n=1
  confirm(q,p.price)
 else
  if not (A.StartCommoditiesPurchase and A.ConfirmCommoditiesPurchase) then
   return stop("Покупка стопок недоступна. Используй поиск в Auctionator.")
  end
  stage(q,"ready","Запроси у аукциона сумму за всю стопку.")
 end
end
-- Only this button handler can send an order. No timer or result handler buys.
function S.bulkClick()
 local q=S.bulk
 if not q or (q.state~="confirm" and q.state~="ready") then return end
 S.inventory()
 if not valid(q) then return stop("Список изменился. Проверь план и начни закупку заново.") end
 if staleMaterial(q) then
  if q.state=="confirm" and not q.auction and A.CancelCommoditiesPurchase then
   call(q,A.CancelCommoditiesPurchase)
   if S.bulk~=q then return end
  end
  return selectNext(q)
 end
 local id=q.entry.id
 if q.state=="ready" then
  stage(q,"quote","Запрашиваю итоговую цену…",12)
  return call(q,A.StartCommoditiesPurchase,id,q.n)
 end
 if time()-q.at>=20 then return stop("Цена устарела. Запроси заново.") end
 if GetMoney and GetMoney()<q.price then return stop("Не хватает денег для выкупа.") end
 if q.auction then
  local best=liveItems(q.key)[1]
  if not best or best.id~=q.auction or best[1]~=q.price then return stop("Лоты изменились. Обнови закупку.") end
  auctions[q.auction]={id=id,n=1}
  stage(q,"sent","Жду подтверждения выкупа…",25)
  call(q,A.PlaceBid,q.auction,q.price)
 else
  stage(q,"sent","Жду подтверждения покупки…",25)
  call(q,A.ConfirmCommoditiesPurchase,id,q.n)
 end
end
function S.bulkEvent(event,arg,amount)
 local q=S.bulk
 if not q then return end
 if event=="AUCTION_HOUSE_CLOSED" or event=="AUCTION_HOUSE_SHOW" then return stop() end
 if q.state=="search" then
  if event=="ITEM_SEARCH_RESULTS_UPDATED" and arg and arg.itemID==q.entry.id then searched(q,true)
  elseif event=="COMMODITY_SEARCH_RESULTS_UPDATED" and arg==q.entry.id then searched(q,false) end
 elseif event=="COMMODITY_PRICE_UPDATED" and not q.auction and (q.state=="quote" or q.state=="confirm") then
  if type(amount)~="number" or amount<=0 or amount>q.entry.cost or (q.price and amount~=q.price) then
   return stop("Цена изменилась. Проверь план перед новой закупкой.")
  end
  if q.state=="quote" then confirm(q,amount) end
 elseif (event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE") and not q.auction then
  stop("Аукцион не подтвердил цену или покупку. Обнови закупку.")
 end
end
function S.bulkPaid(id,n,auction)
 local q=S.bulk
 if not q or q.state~="sent" or q.entry.id~=id or q.n~=n or q.auction~=auction then return end
 q.paid=q.paid+q.price
 q.count=q.count+n
 stage(q,"paid","Покупка подтверждена.")
 selectNext(q)
end
if A and hooksecurefunc then
 for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery","SearchForItemKeys",
   "StartCommoditiesPurchase","ConfirmCommoditiesPurchase","CancelCommoditiesPurchase","PlaceBid"}) do
  if A[method] then hooksecurefunc(A,method,function()
   local q=S.bulk
   if q and not q.sending then
    if method=="StartCommoditiesPurchase" or method=="CancelCommoditiesPurchase" then q.state="interrupted" end
    stop("Другой запрос прервал закупку. Проверь список.")
   end
  end) end
 end
end
