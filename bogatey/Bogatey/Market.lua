local _,B=...
local A=C_AuctionHouse
local job,open,neutral
local function history()
 local realm=GetRealmName()
 if not realm or realm=="" then
  local rules=Enum and Enum.GameRule
  local function active(k) return rules and rules[k] and C_GameRules and C_GameRules.IsGameRuleActive(rules[k]) end
  realm=(active("RPRuleset") and "RP" or "")..(active("PvPRuleset") and "PvP" or "PvE")
 end
 local key=table.concat({GetCurrentRegion(),realm,UnitFactionGroup("player") or "?",neutral and "N" or "F"},"/")
 BogateyDB[key]=BogateyDB[key] or {}
 return BogateyDB[key]
end
B.history=history
function B.fee() return neutral and .15 or .05 end
local function median(t)
 table.sort(t)
 return (t[math.ceil(#t/2)]+t[math.floor(#t/2)+1])/2
end
function B.evaluate(h,id)
 local latest=h[#h]
 local item=latest and latest.items[id]
 local x={qty=latest and not latest.partial and 0,score=0,signal="—"}
 if not item then return x end
 x.price,x.qty,x.score=item.price,item.qty,1
 local stocks,prices={},{}
 for i=1,#h-1 do
  local s=h[i].items[id]
  if s and not h[i].partial and (h[i].missing or 0)==0 and latest.at-h[i].at>=900 and latest.at-h[i].at<=604800 then
   table.insert(stocks,s.qty)
   table.insert(prices,s.price)
  end
 end
 if #stocks<3 then
  x.signal=time()-latest.at>7200 and "Обнови" or ("История "..#stocks.."/3")
  return x
 end
 local normal=median(stocks)
 x.normal=math.floor(median(prices))
 x.stock=normal
 local ratio=item.price/x.normal
 x.ratio=ratio
 x.detail=("Обычно %d шт.   •   Цена %+d%%"):format(normal,math.floor(100*ratio+0.5)-100)
 if latest.partial or (latest.missing or 0)>0 then x.signal="Оценка"
 elseif time()-latest.at>7200 then x.signal="Обнови"
 elseif ratio>3 or item.qty<3 then x.signal="Риск"; x.score=.2
 elseif normal>=10 and item.qty<=normal*.6 and ratio>=1 then
  x.signal="|cff64edbaДефицит|r"; x.score=2+1-item.qty/normal
 elseif item.qty<=normal*.6 then x.signal="Мало"
 else x.signal="Обычно" end
 return x
end
function B.list(p,party)
 local h=history()
 local out={}
 for id,r in pairs(B.catalog) do
  if B.allowed(r,p,party) then
   local x=B.evaluate(h,id)
   if not x.qty and not neutral and Auctionator and Auctionator.API then
    local auctionator=Auctionator.API.v1
    if auctionator then
     local ok,age=pcall(auctionator.GetAuctionAgeByItemID,"Bogatey",id)
     if ok and age and age<=2 then
      local got,c=pcall(auctionator.GetAuctionPriceByItemID,"Bogatey",id)
      if got and c and c>0 then x.price=c; x.signal="Кэш "..age.." д."; x.score=1 end
     end
    end
   end
   x.r=B.route(r,p,party)
   table.insert(out,x)
  end
 end
 table.sort(out,function(a,b)
  local ap,bp=a.r.party or 1,b.r.party or 1
  if ap~=bp then return ap>bp end
  if a.score~=b.score then return a.score>b.score end
  if a.price~=b.price then return (a.price or 0)>(b.price or 0) end
  if a.r.level~=b.r.level then return a.r.level>b.r.level end
  return a.r.id<b.r.id
 end)
 return out,h[#h],neutral
end
local function finish(msg)
 job=nil
 B.message=msg
 B.refresh()
end
function B.busy() return job~=nil end
function B.isOpen() return open end
local function save(j)
 if not next(j.items) then return finish("Цены не получены. Закрой другие поиски и повтори сканирование.") end
 local h=history()
 local count=0
 for _ in pairs(j.items) do count=count+1 end
 local partial=j.failed>0
 local last=h[#h]
 if last and time()-last.at<900 and not (last.full and not j.page) then
  if partial and not last.partial then return finish("Часть товаров не ответила. Сохранён предыдущий полный снимок.") end
  table.remove(h)
 end
 table.insert(h,{at=time(),full=j.page~=nil,items=j.items,partial=partial,count=count})
 while #h>48 do table.remove(h,1) end
 finish(nil)
end

-- Browse requests share the client's results list. Match returned IDs before accepting a price.
local request
local function batch(j)
 j.keys,j.ids,j.set,j.index,j.waits={},{},{},0,0
 for i=j.cursor,math.min(j.cursor+79,#j.all) do
  local id=j.all[i]
  table.insert(j.ids,id)
  j.set[id]=true
  if A.MakeItemKey then table.insert(j.keys,A.MakeItemKey(id)) end
 end
 if not (A.MakeItemKey and A.SearchForItemKeys) then j.index=1 end
 request(j)
end
local function more(j)
 j.cursor=j.cursor+#j.ids
 if j.cursor>#j.all then return save(j) end
 C_Timer.After(.5,function() if job==j then batch(j) end end)
end
local function advance(j,failed)
 if failed then j.failed=j.failed+1 end
 j.index=j.index+1
 j.waits=0
 if j.index>#j.ids then return more(j) end
 C_Timer.After(.35,function() request(j) end)
end
local function fallback(j)
 j.pending=nil
 j.index=1
 j.waits=0
 if not A.SendBrowseQuery then return finish("Поиск по названию недоступен в этом клиенте.") end
 request(j)
end
request=function(j)
 if job~=j then return end
 if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
  j.waits=j.waits+1
  if j.waits>40 then return finish("Аукцион занят. Дождись завершения других поисков и повтори.") end
  B.message="Жду очереди аукциона…"
  B.refresh()
  return C_Timer.After(.35,function() request(j) end)
 end
 local id=j.ids[j.index]
 local token={}
 j.pending=token
 local ok,result
 if id then
  local name=C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and C_Item.GetItemInfo then name=C_Item.GetItemInfo(id) end
  if not name and GetLocale()=="ruRU" then name=(B.catalog[id] and B.catalog[id].name) or B.consumables[id] end
  if not name then j.pending=nil; return advance(j,true) end
  B.message=("Поиск по названию   %d / %d    %s"):format(j.index,#j.ids,name)
  B.refresh()
  ok,result=pcall(A.SendBrowseQuery,{searchString=name,sorts={},filters={},itemClassFilters={}})
 else
  B.message=("Аукцион   •   %d–%d из %d"):format(j.cursor,j.cursor+#j.ids-1,#j.all)
  B.refresh()
  ok,result=pcall(A.SearchForItemKeys,j.keys,{})
 end
 if job~=j or j.pending~=token then return end
 local function missed()
  if job~=j or j.pending~=token then return end
  j.pending=nil
  if not id then return fallback(j) end
  j.timeouts=j.timeouts+1
  if j.timeouts>=3 then
   if next(j.items) then j.failed=j.failed+1; return save(j) end
   return finish("Аукцион не ответил на три поиска. Переоткрой аукцион и повтори.")
  end
  advance(j,true)
 end
 if not ok or result==false then return missed() end
 C_Timer.After(id and 4 or 5,missed)
end
local function onBrowse()
 local j=job
 if not j or not j.pending then return end
 local id=j.ids[j.index]
 local rows=A.GetBrowseResults() or {}
 local found={}
 for _,row in ipairs(rows) do
  local key=row.itemKey and row.itemKey.itemID
  if not j.set[key] or (id and key~=id) then
   if not id then return end
  elseif (row.minPrice or 0)>0 and (row.totalQuantity or 0)>0 then
   found[key]={price=row.minPrice,qty=row.totalQuantity}
  end
 end
 if id then
  if #rows>0 and not found[id] then return end
  j.pending=nil
  j.timeouts=0
  j.items[id]=found[id]
  advance(j,false)
 elseif next(found) then
  j.pending=nil
  for k,v in pairs(found) do j.items[k]=v end
  more(j)
 end
end
function B.scan()
 if job then return finish("Поиск остановлен. Предыдущие цены сохранены.") end
 if not open then return finish("Сначала открой аукцион у аукциониста.") end
 A=C_AuctionHouse
 if not (A and A.GetBrowseResults) then return finish("Функции поиска аукциона недоступны.") end
 local j={ids={},keys={},items={},index=0,waits=0,failed=0,timeouts=0}
 job=j
 j.all,j.cursor={},1
 for id in pairs(B.watch()) do
  table.insert(j.all,id)
  if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
 end
 table.sort(j.all)
 batch(j)
end
local function pageRequest(j)
 if j~=job then return end
 if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
  j.waits=j.waits+1
  if j.waits>45 then return finish("Очередь занята. Полный обзор остановлен.") end
  return C_Timer.After(.4,function() pageRequest(j) end)
 end
 j.waits=0
 local token={}
 j.pending=token
 B.message=("Весь рынок   •   Страница %d   •   Получено %d строк"):format(j.page,j.lines)
 if B.progress then B.progress() end
 local ok,v
 if j.page==1 then ok,v=pcall(A.SendBrowseQuery,{searchString="",filters={},sorts={},itemClassFilters={}})
 else ok,v=pcall(A.RequestMoreBrowseResults) end
 if not ok or v==false then return finish("Запрос страницы отклонён. Попробуй быстрый поиск.") end
 C_Timer.After(12,function()
  if job==j and j.pending==token then finish("Нет ответа на страницу "..j.page..". Последний снимок сохранён.") end
 end)
end
local function readPage(j,added,rows)
 if not j.pending then return end
 if j.page>1 and not added then return finish("Поиск изменился. Полный обзор прерван.") end
 j.pending=nil
 if not added or type(rows)~="table" then
  rows=A.GetBrowseResults() or {}
  j.items={}; j.lines=0
 end
 for _,row in ipairs(rows) do
  local k=row.itemKey
  if k and k.itemID and k.itemID>0 and (k.itemSuffix or 0)==0 and (k.battlePetSpeciesID or 0)==0
   and (row.totalQuantity or 0)>0 and (row.minPrice or 0)>0 then
   local id=k.itemID
   local class=C_Item.GetItemInfoInstant and select(6,C_Item.GetItemInfoInstant(id))
   if j.watch[id] or class==0 or class==7 or class==5 or class==9 then
    local prev=j.items[id]
    if not prev or prev.price>row.minPrice then
     j.items[id]={price=row.minPrice,qty=row.totalQuantity}
    end
   end
  end
 end
 j.lines=j.lines+#rows
 if A.HasFullBrowseResults() then return save(j) end
 if #rows==0 or j.page>=1000 then return finish("Обзор не завершён. Цены не заменены.") end
 j.page=j.page+1
 C_Timer.After(.35,function() pageRequest(j) end)
end
function B.full()
 if job then return finish("Поиск остановлен.") end
 if not open then return finish("Открой аукцион.") end
 A=C_AuctionHouse
 if not (A and A.GetBrowseResults and A.HasFullBrowseResults and A.RequestMoreBrowseResults) then return B.scan() end
 job={page=1,lines=0,waits=0,items={},failed=0,watch=B.watch()}
 B.refresh()
 pageRequest(job)
end
local events=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_LOGIN","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_BROWSE_RESULTS_UPDATED","AUCTION_HOUSE_BROWSE_RESULTS_ADDED","SKILL_LINES_CHANGED","PLAYER_LEVEL_UP"}) do
 events:RegisterEvent(e)
end
events:SetScript("OnEvent",function(_,e,data)
 if e=="PLAYER_LOGIN" then
  BogateyDB=BogateyDB or {}
 elseif e=="AUCTION_HOUSE_SHOW" then
  open=true
  local faction=UnitFactionGroup("npc")
  neutral=faction and faction~=UnitFactionGroup("player") or false
  for _,id in ipairs({35,976,2255}) do
   local name=C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
   if name and (name==GetSubZoneText() or name==GetMinimapZoneText()) then neutral=true end
  end
  B.message=nil
  B.refresh()
 elseif e=="AUCTION_HOUSE_CLOSED" then
  open=false
  finish(job and "Поиск прерван при закрытии аукциона." or nil)
 elseif e=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
  if job and job.page then readPage(job,false) else onBrowse() end
 elseif e=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
  if job and job.page then readPage(job,true,data) end
 else C_Timer.After(.3,B.refresh) end
end)
