local _,S=...
-- The game shows the mailbox and the bank only while they are open. Keep the last
-- seen contents so writs stored there are neither bought again nor forgotten.
local visit,seen,shut,bankSeen

function S.loadStock()
 local db=SnabCharacterDB
 db.inbox=db.inbox or {items={}}
 db.bank=db.bank or {items={}}
 S.inbox,S.bank=db.inbox.items,db.bank.items
end

-- Calls back for every known item in the listed letters until told to stop.
local function eachAttachment(shown,callback)
 for i=1,shown do
  local cod=select(6,GetInboxHeaderInfo(i))
  -- Cash on delivery is not owned until it is paid for.
  if not cod or cod==0 then
   for j=1,ATTACHMENTS_MAX_RECEIVE or 16 do
    -- Current clients return name, item ID, texture, count. Older ones omit the ID.
    local name,second,third,fourth=GetInboxItem(i,j)
    local link=GetInboxItemLink(i,j)
    local id=link and tonumber(link:match("item:(%d+)")) or (name and tonumber(second))
    if id and S.watch[id] and callback(id,tonumber(second==id and fourth or third) or 1,i,j) then return end
   end
  end
 end
end
local function inboxCounts(shown)
 local found={}
 eachAttachment(shown,function(id,n) found[id]=(found[id] or 0)+n end)
 return found
end

-- The client lists only part of a full mailbox. An item missing from a partial list
-- is dropped only if it was visible earlier during the same visit.
local function readInbox()
 if not visit or not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem and GetInboxItemLink) then return end
 local shown,total=GetInboxNumItems()
 shown=shown or 0
 local hidden=math.max(0,(total or shown)-shown)
 local found=inboxCounts(shown)
 for id in pairs(S.watch) do
  local old,now=S.inbox[id] or 0,found[id] or 0
  local n=now
  if hidden>0 then
   local before=seen and seen[id] or 0
   n=now<before and math.max(now,old-(before-now)) or math.max(old,now)
  end
  S.inbox[id]=n>0 and n or nil
  -- A purchase that has arrived is no longer on its way.
  local e=S.mail[id]
  if e and n>old then
   e.count=e.count-(n-old)
   if e.count<=0 then S.mail[id]=nil end
  end
 end
 seen=found
 S.mailOpen=true
 SnabCharacterDB.inbox.at=time()
 SnabCharacterDB.inbox.hidden=hidden
end

-- Forever has bank tabs, -1 is its keyring. The numbered bags are for older clients.
local function bankBags(ownOnly)
 local bags={}
 if C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType then
  for _,name in ipairs(ownOnly and {"Character"} or {"Character","Account"}) do
   local kind=Enum.BankType[name]
   local ok,tabs=pcall(C_Bank.FetchPurchasedBankTabIDs,kind)
   if kind and ok and type(tabs)=="table" then
    for _,b in ipairs(tabs) do bags[#bags+1]=b end
   end
  end
  return bags
 end
 bags[1]=BANK_CONTAINER or -1
 local first=(NUM_BAG_SLOTS or 4)+1
 for b=first,first+(NUM_BANKBAGSLOTS or 7)-1 do bags[#bags+1]=b end
 return bags
end
-- Only ordinary bags and tabs take any item.
local function ordinary(bags)
 local out={}
 local reagents=Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
 for _,b in ipairs(bags) do
  local _,kind=C_Container.GetContainerNumFreeSlots(b)
  if (kind or 0)==0 and b~=reagents then out[#out+1]=b end
 end
 return out
end
local function ownBags()
 local bags={}
 for b=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do bags[#bags+1]=b end
 return bags
end
local function emptySlot(bags)
 for _,b in ipairs(ordinary(bags)) do
  for slot=1,C_Container.GetContainerNumSlots(b) or 0 do
   if not C_Container.GetContainerItemInfo(b,slot) then return b,slot end
  end
 end
end
local function readBank()
 if not S.bankOpen then return end
 local found,size={},0
 for _,b in ipairs(bankBags()) do
  local n=C_Container.GetContainerNumSlots(b) or 0
  size=size+n
  for slot=1,n do
   local item=C_Container.GetContainerItemInfo(b,slot)
   local id=item and item.itemID
   if id and S.watch[id] then found[id]=(found[id] or 0)+(item.stackCount or 1) end
  end
 end
 -- No slots at all means the contents have not arrived yet.
 if size==0 then return end
 S.bank=found
 bankSeen=true
 -- Empty slots in the character's own tabs. The route depends on them, see Route.lua.
 local free=0
 for _,b in ipairs(ordinary(bankBags(true))) do free=free+(C_Container.GetContainerNumFreeSlots(b) or 0) end
 SnabCharacterDB.bank={at=time(),items=found,free=free}
end

-- Takes the letters of the first trip out of the open mailbox, one item at a time.
-- The list is fixed at the start, so the filling bags cannot reshuffle it.
local job,most,checked
function S.mailReady() return visit and seen and not shut and TakeInboxItem and true or false end
-- Whole writs only, as many as the free slots can take.
function S.collectable(trip)
 local left,parts,skipped=S.free,{},0
 for _,k in ipairs(trip and trip.kits or {}) do
  if k.base.mail>0 or k.item.mail>0 then
   if k.fetch<=left then
    left=left-k.fetch
    for _,o in ipairs({k.base,k.item}) do if o.mail>0 then parts[#parts+1]={id=o.id,n=o.mail} end end
   else skipped=skipped+1 end
  end
 end
 return parts,skipped
end
-- When other letters hide the ones for this trip, the visible writs can go to the bank.
function S.blocking(parts)
 local want,out={},{}
 if #parts==0 or not S.mailReady() or (SnabCharacterDB.inbox.hidden or 0)==0 then return out end
 for _,p in ipairs(parts) do want[p.id]=true end
 local found,byID=false,{}
 eachAttachment((GetInboxNumItems())or 0,function(id,n)
  if want[id] then found=true; return true end
  if #out<S.free and S.writOf(id) and not byID[id] then
   byID[id]=true
   out[#out+1]={id=id,n=n}
  end
 end)
 return found and {} or out
end
function S.collecting()
 if not job then return end
 return job.got.." из "..job.total..(job.wait and "   •   жду письма, "..math.max(0,job.wait-time()).." с" or "")
end
local function finish(reason)
 local j=job
 job=nil
 S.notice="Забрано с почты "..j.got.." из "..j.total..(reason and "   •   "..reason or "")
 S.changed()
end
function S.stopCollecting() if job then finish("Остановлено") end end

local step
local function later(delay)
 local j=job
 C_Timer.After(delay,function() if job==j then step() end end)
end
local function leftover()
 local j=job
 if j.refused>0 and j.got+j.refused==j.total then return "Остальное игра не отдала, забери вручную" end
 if (SnabCharacterDB.inbox.hidden or 0)>0 then return "Остальное скрыто под другими письмами. Нажми ещё раз, чтобы забрать верхние для банка" end
 return "Остальное ещё не пришло"
end
function step()
 local j=job
 local shown,total=GetInboxNumItems()
 shown=shown or 0
 local take=j.take
 if take then
  if (inboxCounts(shown)[take.id] or 0)<take.before then
   j.take=nil
   local want=j.want[take.id]-take.n
   j.want[take.id]=want>0 and want or nil
   if want<=0 then j.got=j.got+1 end
  elseif take.failed then
   j.take=nil
   S.inventory()
   if S.free==0 then return finish("Сумки полны") end
   -- The server refuses hasty requests as well, so try each item twice.
   j.tries[take.id]=(j.tries[take.id] or 0)+1
   if j.tries[take.id]>1 then j.want[take.id]=nil; j.refused=j.refused+1 end
   return later(1)
  elseif time()-take.at>10 then return finish("Почта не отвечает, нажми ещё раз")
  else return later(.2) end
 end
 if not next(j.want) then
  if j.toBank then return finish("Открой банк и нажми «Разложить»") end
  return finish(j.refused>0 and leftover() or j.skipped>0 and "На остальное не хватило места" or nil)
 end
 if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then return later(.2) end
 local index,slot
 eachAttachment(shown,function(id,n,i,k)
  if j.want[id] then
   index,slot=i,k
   j.take={id=id,n=n,at=time(),before=inboxCounts(shown)[id]}
   return true
  end
 end)
 if index then
  j.wait,j.checks=nil,0
  TakeInboxItem(index,slot)
  return later(.2)
 end
 -- Letters below the visible part move up when the server refreshes the list, once
 -- a minute at most. That helps only if some visible letters are gone by now.
 if j.toBank or (total or shown)<=shown or shown>=most or j.checks>=2 or not CheckInbox then return finish(leftover()) end
 if not j.wait then j.wait=math.max(time(),checked)+61
 elseif time()>=j.wait then
  j.wait,j.checks=nil,j.checks+1
  checked=time()
  CheckInbox()
  return later(3)
 end
 S.refresh()
 later(1)
end
function S.collect(trip)
 if job or not S.mailReady() then return end
 local parts,skipped=S.collectable(trip)
 local upper=S.blocking(parts)
 local toBank=#upper>0
 if toBank then parts=upper end
 if #parts==0 then return end
 job={want={},tries={},got=0,total=#parts,refused=0,skipped=skipped,checks=0,toBank=toBank}
 for _,p in ipairs(parts) do job.want[p.id]=p.n end
 S.notice=nil
 step()
 S.refresh()
end

-- Sorts the bags at the bank: writs for later trips go in, the first trip comes out.
-- Whole stacks are picked up and put down. Using an item here could start its quest
-- if the bank closed at that moment.
local sort
function S.bankReady() return S.bankOpen and bankSeen and C_Container.PickupContainerItem and true or false end
-- Returns what to put away, what to take, writs without space and the number of
-- items in the bags that are not needed now.
function S.sortable(route)
 local out,take,skipped={},{},0
 local function leave(kit)
  for _,o in ipairs({kit.base,kit.item}) do
   if (S.used[o.id] or 0)>0 then out[#out+1]={id=o.id,n=math.min(S.bags[o.id],o.qty)} end
  end
 end
 -- Goods without a blank may be there for the player's own use.
 for _,k in ipairs(route.partial) do if k.base.need==0 then leave(k) end end
 -- The farthest trips go first. If the bank is full, the nearest ones stay.
 for i=#route.trips,2,-1 do
  local kits=route.trips[i].kits
  for n=#kits,1,-1 do leave(kits[n]) end
 end
 local spare=#out
 local left=S.free+spare
 for _,k in ipairs(route.trips[1] and route.trips[1].kits or {}) do
  if k.base.bank>0 or k.item.bank>0 then
   if k.fetch<=left then
    left=left-k.fetch
    for _,o in ipairs({k.base,k.item}) do if o.bank>0 then take[#take+1]={id=o.id,n=o.bank} end end
   else skipped=skipped+1 end
  end
 end
 -- Every item taken makes room for one put away, the rest needs empty slots.
 local free=SnabCharacterDB.bank.free
 while free and #out>#take+free do table.remove(out) end
 return out,take,skipped,spare
end
function S.sorting() return sort and sort.done.." из "..sort.total end
local function endSort(reason)
 local j=sort
 sort=nil
 readBank()
 S.notice="Разложено "..j.done.." из "..j.total..(reason and "   •   "..reason or "")
 S.changed()
end
function S.stopSorting() if sort then endSort("Остановлено") end end

-- The smallest stack that is enough, otherwise the largest one.
local function stackOf(bags,part)
 local best
 for _,b in ipairs(bags) do
  for slot=1,C_Container.GetContainerNumSlots(b) or 0 do
   local item=C_Container.GetContainerItemInfo(b,slot)
   if item and item.itemID==part.id then
    local n=item.stackCount or 1
    local enough=n>=part.n
    if not best or (enough and (not best.enough or n<best.n)) or (not enough and not best.enough and n>best.n) then
     best={bag=b,slot=slot,n=n,enough=enough,locked=item.isLocked}
    end
   end
  end
 end
 return best
end

local sortStep
local function sortLater(delay)
 local j=sort
 C_Timer.After(delay,function() if sort==j then sortStep() end end)
end
-- The stack for the next part on the list. Parts the player has moved are dropped.
local function head(list,bags)
 while list[1] do
  local stack=stackOf(bags,list[1])
  if stack then return stack end
  table.remove(list,1)
  sort.total=sort.total-1
 end
end
-- The account bank does not accept every item.
local function canSwap(mine,stored)
 for _,b in ipairs(bankBags(true)) do if b==stored.bag then return true end end
 if not (C_Bank and C_Bank.IsItemAllowedInBankType and ItemLocation) then return false end
 local ok,allowed=pcall(function()
  return C_Bank.IsItemAllowedInBankType(Enum.BankType.Account,ItemLocation:CreateFromBagAndSlot(mine.bag,mine.slot))
 end)
 return ok and allowed
end
function sortStep()
 local j=sort
 local m=j.move
 if m then
  local item=C_Container.GetContainerItemInfo(m.from.bag,m.from.slot)
  local moved=not item or item.itemID~=m.id
  if not moved and time()-m.at<=3 then return sortLater(.1) end
  j.move=nil
  for _,x in ipairs(m.parts) do
   local part=x.list[1]
   if moved then part.n=part.n-x.n else part.tries=(part.tries or 0)+1 end
   if part.n<=0 then table.remove(x.list,1); j.done=j.done+1
   elseif (part.tries or 0)>1 then table.remove(x.list,1); j.refused=j.refused+1 end
  end
 end
 -- Leave the cursor alone while the player is holding something.
 if CursorHasItem and CursorHasItem() then return sortLater(.5) end
 local mine=head(j.out,ordinary(ownBags()))
 local stored=head(j.take,bankBags())
 local from,to,full
 if mine and stored and canSwap(mine,stored) then
  -- An item put down on another one changes places with it, no empty slot needed.
  from,to=stored,mine
 else
  for _,x in ipairs({{mine,bankBags(true),"В банке нет места"},{stored,ownBags(),"В сумках нет места"}}) do
   if x[1] and not to then
    local bag,slot=emptySlot(x[2])
    if bag then from,to=x[1],{bag=bag,slot=slot} else full=full or x[3] end
   end
  end
 end
 if not to then
  return endSort(full or j.refused>0 and "Остальное игра не дала переложить" or j.skipped>0 and "На остальное не хватило места" or nil)
 end
 if from.locked or to.locked then
  j.waits=(j.waits or 0)+1
  if j.waits>25 then return endSort("Банк не отвечает, нажми ещё раз") end
  return sortLater(.2)
 end
 j.waits=0
 local parts={}
 if from==mine or to==mine then parts[1]={list=j.out,n=mine.n} end
 if from==stored then parts[#parts+1]={list=j.take,n=stored.n} end
 C_Container.PickupContainerItem(from.bag,from.slot)
 C_Container.PickupContainerItem(to.bag,to.slot)
 if CursorHasItem and CursorHasItem() then ClearCursor() end
 j.move={from=from,id=(from==stored and j.take or j.out)[1].id,parts=parts,at=time()}
 sortLater(.1)
end
function S.sort(route)
 if sort or not S.bankReady() then return end
 local out,take,skipped=S.sortable(route)
 if #out+#take==0 then return end
 sort={out=out,take=take,skipped=skipped,done=0,total=#out+#take,refused=0}
 S.notice=nil
 sortStep()
 S.refresh()
end

-- Returns true when the known stock may have changed.
function S.stockEvent(event)
 if event=="MAIL_SHOW" then
  visit,seen,shut={},nil,nil
  most,checked=0,time()
  if S.notice and (S.notice:find("^Разложено") or S.notice:find("^Забрано с почты")) then S.notice=nil end
 elseif event=="MAIL_INBOX_UPDATE" then
  readInbox()
  if visit then most=math.max(most,(GetInboxNumItems())or 0) end
  return visit~=nil
 elseif event=="MAIL_FAILED" then
  if job and job.take then job.take.failed=true end
 elseif event=="MAIL_CLOSED" then
  shut=true
  if job then finish("Почта закрыта") else S.changed() end
  -- The answer to the last collected letter may arrive after the window closes.
  local old=visit
  C_Timer.After(2,function()
   if visit==old then visit=nil; S.mailOpen=nil end
  end)
 elseif event=="BANKFRAME_OPENED" then
  S.bankOpen,bankSeen=true,nil
  if S.notice and (S.notice:find("^Разложено") or S.notice:find("^Забрано с почты")) then S.notice=nil end
  C_Timer.After(.3,function() readBank(); S.changed() end)
 elseif event=="BANKFRAME_CLOSED" then
  S.bankOpen=nil
  if sort then endSort("Банк закрыт") else S.changed() end
 elseif event=="PLAYERBANKSLOTS_CHANGED" or event=="BAG_UPDATE_DELAYED" then
  readBank()
  return S.bankOpen
 end
end
