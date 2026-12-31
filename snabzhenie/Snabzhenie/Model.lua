local _,S=...
S.tab=1
S.onlyOwned=false
S.query=""
S.done={}
S.active={}
S.bags={}
S.mail={}
-- S.mail holds purchases still on their way. S.inbox and S.bank are the contents
-- last seen in the open mailbox and bank, see Stock.lua.
S.inbox={}
S.bank={}
S.free=0
S.used={}
function S.awaiting(id)
 local e=S.mail[id]
 return (e and e.count or 0)+(S.inbox[id] or 0)
end
function S.banked(id) return S.bank[id] or 0 end
function S.have(id)
 return (S.bags[id] or 0)+S.awaiting(id)+S.banked(id)
end
S.prices={}
S.useBags=true
local function lower(s)
 return (s:gsub("[A-Z]",string.lower):gsub("Ё","ё"):gsub("\208[\144-\175]",function(c)
  local b=c:byte(2)
  if b<160 then return string.char(208,b+32) end
  return string.char(209,b-32)
 end):gsub("ё","е"))
end
for _,r in ipairs(S.catalog) do
 local parts={S.watch[r.id],r.rank,r.profession or "",r.id,r.quest or ""}
 for _,o in ipairs(r.options) do
  parts[#parts+1]=o.name
  parts[#parts+1]=o.id
 end
 r.search=lower(table.concat(parts," "))
end

function S.sync()
 local Q=C_QuestLog or {}
 local completed=Q.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
 local on=Q.IsOnQuest
 S.noHistory=not completed
 S.done=SnabCharacterDB.done
 S.finished,S.remaining,S.pending=0,0,0
 for id,r in pairs(S.quests) do
  if completed and completed(id) then S.done[id]=true end
  S.active[id]=on and on(id) or false
  if S.done[id] then S.finished=S.finished+1 else S.pending=S.pending+1; S.remaining=S.remaining+r.rep end
 end
end

-- Only the common and uncommon rewards at the four available ranks are published.
S.sealed={[248765]=5,[248766]=10,[248767]=15,[248768]=20,
 [248770]=10,[248771]=20,[248772]=30,[248773]=40}
function S.packageHint(id)
 if not id then return end
 if id==248549 then return "Прочитай этикетку, чтобы узнать содержимое ящика." end
 if id==248206 or (id>=262887 and id<=262890) then
  return "Открой конверт. Задание внутри неизвестно и может оказаться уже выполненным."
 end
 if id>=248765 and id<=248779 then
  local amount=S.sealed[id]
  if amount then return "Ящик заполнен. За сдачу +"..amount.." обяз. и "..S.money(amount*50).."." end
  return "Ящик заполнен. Размер награды не подтверждён."
 end
end
function S.inventory()
 local bag={}
 S.free,S.used=0,{}
 local reagents=Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
 for b=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
  local free,kind=0,0
  if C_Container.GetContainerNumFreeSlots then free,kind=C_Container.GetContainerNumFreeSlots(b) end
  -- Only ordinary bags can take any writ or finished item.
  local ordinary=(kind or 0)==0 and b~=reagents
  if ordinary then S.free=S.free+(free or 0) end
  for slot=1,C_Container.GetContainerNumSlots(b) do
   local item=C_Container.GetContainerItemInfo(b,slot)
   if item and item.itemID then
    bag[item.itemID]=(bag[item.itemID] or 0)+(item.stackCount or 1)
    if ordinary then S.used[item.itemID]=(S.used[item.itemID] or 0)+1 end
   end
  end
 end
 -- Reconcile incoming purchases with actual bag gains, including partial mail collection.
 for id,e in pairs(S.mail) do
  local now=bag[id] or 0
  -- While the mailbox is open its contents are read directly.
  if not S.mailOpen then e.count=e.count-math.max(0,now-e.bag) end
  e.bag=now
  if e.count<=0 or time()-e.at>86400 then
   S.mail[id]=nil
   if S.notice and S.notice:find("^Куплено") then S.notice=nil end
  end
 end
 S.bags=bag
 S.ready,S.readyFavor,S.envelopes=0,0,bag[248206] or 0
 for id=248765,248779 do
  local n=bag[id] or 0
  S.ready=S.ready+n
  S.readyFavor=S.readyFavor+n*(S.sealed[id] or 0)
 end
 for id=262887,262890 do S.envelopes=S.envelopes+(bag[id] or 0) end
end

-- A missing listing and a completely owned stack have different meanings.
function S.cost(id,n,forceBags)
 local have=S.have(id)
 local need=math.max(0,n-((forceBags or S.useBags) and have or 0))
 local p=S.prices[id]
 local away=math.max(0,n-(S.bags[id] or 0))
 local bank=math.min(away,S.banked(id))
 local x={id=id,qty=n,have=have,need=need,price=p,bank=bank,mail=math.min(away-bank,S.awaiting(id))}
 if need==0 then x.cost=0
 elseif not p then x.reason=S.scanned and "Нет лотов" or "Нет цены"
 elseif p.qty and p.qty<need then x.reason="Мало ("..p.qty..")"
 elseif p.levels then
  local total=0
  for _,l in ipairs(p.levels) do
   local take=math.min(need,l[2])
   total=total+take*l[1]
   need=need-take
   if need==0 then x.cost=total; break end
  end
  if not x.cost then x.reason="Мало лотов" end
 else x.cost=p.price*need end
 return x
end
-- Where the owned part outside the bags is, or nil.
function S.away(x)
 if x.mail>0 then return x.bank>0 and "На почте и в банке" or "На почте" end
 if x.bank>0 then return "В банке" end
end
function S.evaluate(r,forceBags)
 local x={r=r,done=r.quest and S.done[r.quest],active=r.quest and S.active[r.quest],
  owned=(S.bags[r.id] or 0)>0,base=S.cost(r.id,1,forceBags),options={},locked=UnitLevel("player")<r.level}
 for i,o in ipairs(r.options) do
  local item=S.cost(o.id,o.qty,forceBags)
  x.options[i]=item
  if not x.best or (item.cost and (not x.best.cost or item.cost<x.best.cost)) then x.best=item end
 end
 x.mail=x.base.mail+x.best.mail
 x.bank=x.base.bank+x.best.bank
 if x.base.cost and x.best.cost then
  x.cost=x.base.cost+x.best.cost
  x.net=x.cost-(r.quest and 0 or r.coin)
  x.rate=x.net/(r.quest and r.rep or r.favor)
 end
 return x
end
-- One row per delivery. The cheapest valid bundle determines its unit cost.
-- Completed quests belong to the history only, never to the recommendations.
function S.list()
 local result={}
 local q=lower(S.query):match("^%s*(.-)%s*$")
 for _,r in ipairs(S.catalog) do
  local tab=not r.quest and 1 or (S.done[r.quest] and 3 or 2)
  if S.tab==tab and r.search:find(q,1,true) then
   local x=S.evaluate(r)
   if tab==3 or not S.onlyOwned or x.owned or x.active then
    result[#result+1]=x
   end
  end
 end
 table.sort(result,function(a,b)
  if S.tab==3 then
   if a.r.name~=b.r.name then return a.r.name<b.r.name end
  else
   if a.locked~=b.locked then return not a.locked end
   if a.rate~=b.rate then return (a.rate or math.huge)<(b.rate or math.huge) end
   if a.cost~=b.cost then return (a.cost or math.huge)<(b.cost or math.huge) end
  end
  if a.r.level~=b.r.level then return a.r.level<b.r.level end
  return a.r.id<b.r.id
 end)
 local first=result[1]
 if first and first.rate and not first.locked and not first.done then first.recommended=true end
 return result
end
function S.chain()
 local offset=UnitFactionGroup("player")=="Horde" and 1 or 0
 local completed=(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
 local steps={{98247,"Транспортная этикетка","Заполни первый ящик и принеси этикетку в лагерь.",2000,50},
 {100360,"Вы приняты!","Сдай ещё 3 заполненных ящика. Награда включает запечатанное задание подмастерья.",3000,25},
 {100362,"Особые заказы","Выполни 3 задания мастера. Награда включает запечатанное задание на выбор.",4000,30}}
 for _,step in ipairs(steps) do
  step[1]=step[1]+offset
  step.done=completed and completed(step[1])
 end
 return steps
end

-- Read the live thresholds. Faction progress is cumulative and may be negative.
local ranks={"Ненависть","Враждебность","Неприязнь","Равнодушие","Дружелюбие","Уважение","Почтение","Превознесение"}
local function rankName(n)
 return n and (_G["FACTION_STANDING_LABEL"..n] or ranks[n])
end
function S.reputation()
 local horde=UnitFactionGroup("player")=="Horde"
 local id=horde and 2587 or 2586
 local name=horde and "Дуротарские снабжение и логистика" or "Азеротское торговое управление"
 local d=C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(id)
 if not d and GetFactionInfoByID then
  local _,_,reaction,lo,hi,value=GetFactionInfoByID(id)
  d={reaction=reaction,currentReactionThreshold=lo,nextReactionThreshold=hi,currentStanding=value}
 end
 local r={name=name}
 if not d then return r end
 local lo,hi,value=d.currentReactionThreshold,d.nextReactionThreshold,d.currentStanding
 r.rank=d.reaction
 r.current=rankName(r.rank)
 if r.rank==8 then r.max=true; r.left=0; return r end
 if not (lo and hi and value and hi>lo and value>=lo and value<hi) then return r end
 r.earned=value-lo
 r.span=hi-lo
 r.left=hi-value
 r.target=rankName(r.rank and r.rank+1)
 return r
end

-- Count a camp reward only when the character's quest log confirms its state.
local function campBonus()
 local Q=C_QuestLog or {}
 if not Q.IsOnQuest then return end
 for i,step in ipairs(S.chain()) do
  local id=step[1]
  if not step.done and Q.IsOnQuest(id) then
   if (Q.ReadyForTurnIn and Q.ReadyForTurnIn(id)) or (Q.IsComplete and Q.IsComplete(id)) then return 0,step[4],step[2] end
   if i==3 and Q.GetQuestObjectives then
    for _,obj in ipairs(Q.GetQuestObjectives(id) or {}) do
     if obj.numRequired==3 and obj.numFulfilled and obj.numFulfilled>=0 and obj.numFulfilled<=3 then
      return 3-obj.numFulfilled,step[4],step[2]
     end
    end
   end
  end
 end
end

local function cheaper(a,b)
 if a.cost~=b.cost then return a.cost<b.cost end
 if a.active~=b.active then return not not a.active end
 return a.r.id<b.r.id
end
-- All 150 writs use distinct blanks and distinct turn-in items. For any fixed
-- count in a reward tier, the cheapest prefix is therefore optimal.
function S.plan(rep)
 local plan={rows={},cost=0,gain=0,blanks=0,goods=0,ready=0,short=rep.left,unknown=0}
 if not rep.left or rep.max or S.noHistory then return plan end
 plan.stamped=math.min(S.bags[262917] or 0,math.ceil(rep.left/50))
 local target=math.max(0,rep.left-plan.stamped*50)
 local need,bonus,quest=campBonus()
 local groups={[175]={},[225]={},[300]={}}
 local level=UnitLevel("player")
 for _,r in ipairs(S.catalog) do
  if r.quest and not S.done[r.quest] and r.level<=level then
   local x=S.evaluate(r,true)
   if x.cost then
    local g=groups[r.rep]
    g[#g+1]=x
   else plan.unknown=plan.unknown+1 end
  end
 end
 local function prefix(g)
  table.sort(g,cheaper)
  local sums={[0]=0}
  for i,x in ipairs(g) do sums[i]=sums[i-1]+x.cost end
  return sums
 end
 local a,b,c=groups[175],groups[225],groups[300]
 local pa,pb,pc=prefix(a),prefix(b),prefix(c)
 local bestGap,bestCost,bestCount,bestOver=math.huge,math.huge,math.huge,math.huge
 local na,nb,nc
 -- Fix counts for two tiers, then take the fewest 300-point quests that
 -- reach the target, either on base reputation or with the active bonus.
 for i=0,#a do
  for j=0,#b do
   local left=target-i*175-j*225
   local k=math.max(0,math.ceil(left/300))
   if need then k=math.min(k,math.max(0,need-i-j,math.ceil((left-bonus)/300))) end
   k=math.min(k,#c)
   local count=i+j+k
   local extra=need and count>=need and bonus or 0
   local gap=math.max(0,left-300*k-extra)
   local over=math.max(0,300*k+extra-left)
   local cost=pa[i]+pb[j]+pc[k]
   if gap<bestGap or (gap==bestGap and (cost<bestCost or
     (cost==bestCost and (count<bestCount or (count==bestCount and over<bestOver))))) then
    bestGap,bestCost,bestCount,bestOver=gap,cost,count,over
    na,nb,nc=i,j,k
    plan.bonus=extra
   end
  end
 end
 local function add(group,n)
  for i=1,n do
   local x=group[i]
   plan.rows[#plan.rows+1]=x
   plan.blanks=plan.blanks+x.base.need
   plan.goods=plan.goods+x.best.need
   if x.cost==0 and not S.away(x) then plan.ready=plan.ready+1 end
  end
 end
 add(a,na); add(b,nb); add(c,nc)
 table.sort(plan.rows,cheaper)
 plan.cost=bestCost
 plan.gain=plan.stamped*50+na*175+nb*225+nc*300+plan.bonus
 plan.short=bestGap
 if plan.bonus>0 then plan.quest=quest end
 if plan.short>0 and rep.rank and rep.rank>=5 then
  local n=math.ceil(plan.short/50)
  local have=0
  for _,r in ipairs(S.catalog) do
   if not r.quest then have=have+S.have(r.id) end
  end
  local buy=math.max(0,n-(S.bags[262902] or 0))
  plan.receipts={n=n,boxes=math.max(0,n-have),buy=buy,favor=buy*15}
 end
 return plan
end

-- A crate is repeatable. Each of the 96 materials belongs to only one
-- crate, but different fillings and receipts share the supply of empty boxes.
local function bundles(id,qty)
 local owned=S.have(id)
 local p=S.prices[id]
 local index,stock,price=0,owned,0
 return function()
  local n,cost=qty,0
  while n>0 do
   if stock==0 then
    if not p then return end
    index=index+1
    if p.levels then
     local l=p.levels[index]
     if not l then return end
     price,stock=l[1],l[2]
    elseif index==1 and p.price then price,stock=p.price,p.qty or math.huge
    else return end
   end
   local count=math.min(n,stock)
   n=n-count; stock=stock-count; cost=cost+count*price
  end
  return cost
 end
end

local function crateSupply(target,receipts)
 local supply,empty={},{}
 local level=UnitLevel("player")
 for _,r in ipairs(S.catalog) do
  if not r.quest and level>=r.level then
   local nextBox=bundles(r.id,1)
   local limit=math.ceil(target/r.favor)
   local options={}
   for k=1,limit+receipts do
    local box=nextBox()
    if not box then break end
    -- Keep empty stock as price runs for the receipt allocation.
    if receipts>0 then
     local last=empty[#empty]
     if last and last.r==r and last.price==box then last.n=last.n+1
     else empty[#empty+1]={r=r,price=box,start=k,n=1} end
    end
    if k==1 then
     for _,o in ipairs(r.options) do
      local take=bundles(o.id,o.qty)
      options[#options+1]={o=o,take=take,cost=take()}
     end
    end
    if k<=limit then
     local best
     for _,v in ipairs(options) do
      if v.cost and (not best or v.cost<best.cost) then best=v end
     end
     if best then
      supply[#supply+1]={r=r,k=k,o=best.o,box=box,fill=best.cost}
      best.cost=best.take()
     elseif receipts==0 then break end
    end
   end
  end
 end
 table.sort(empty,function(a,b)
  if a.price~=b.price then return a.price<b.price end
  return a.r.id<b.r.id
 end)
 return supply,empty
end

-- Merge equal rewards, then minimize purchase cost for each reachable total.
-- Sorted marginal prices make each prefix convex, so the best predecessor
-- in each residue class is monotone. Keep the chosen counts for reconstruction.
local function chooseFills(supply,goal,shadow)
 local groups={}
 for _,v in ipairs(supply) do
  local step=v.r.favor/5
  groups[step]=groups[step] or {}
  v.cost=v.fill+math.max(v.box,shadow)
  local g=groups[step]
  g[#g+1]=v
 end
 local units=math.ceil(goal/5)
 local cap=units+7
 local dp={[0]=0}
 local trace={}
 for step=1,8 do
  local g=groups[step]
  if g then
   table.sort(g,function(a,b)
    if a.cost~=b.cost then return a.cost<b.cost end
    if a.r.id~=b.r.id then return a.r.id<b.r.id end
    return a.k<b.k
   end)
   local sums={[0]=0}
   for i=1,math.min(#g,math.ceil(units/step)) do sums[i]=sums[i-1]+g[i].cost end
   local nextDP,take={},{}
   for offset=0,step-1 do
    local prev={}
    for t=offset,cap,step do if dp[t] then prev[#prev+1]=t end end
    local function solve(lo,hi,l,h)
     if lo>hi or l>h then return end
     local mid=math.floor((lo+hi)/2)
     local total=mid*step+offset
     if prev[l]>hi*step+offset or prev[h]+#sums*step<lo*step+offset then return end
     local best,chosen
     for pos=l,h do
      local from=prev[pos]
      if from>total then break end
      local n=(total-from)/step
      if sums[n] then
       local value=dp[from]+sums[n]
       if not best or value<best then best=value;chosen=pos end
      end
     end
     if chosen then
      nextDP[total]=best
      take[total]=(total-prev[chosen])/step
     end
     solve(lo,mid-1,l,chosen or h)
     solve(mid+1,hi,chosen or l,h)
    end
    if #prev>0 then solve(0,math.floor((cap-offset)/step),1,#prev) end
   end
   dp=nextDP;trace[step]=take
  end
 end
 local t
 for k=units,cap do if dp[k] and (not t or dp[k]<dp[t]) then t=k end end
 if not t then
  for k=units-1,0,-1 do if dp[k] then t=k;break end end
 end
 local chosen={}
 for step=8,1,-1 do
  if trace[step] then
   local n=trace[step][t]
   for i=1,n do chosen[#chosen+1]=groups[step][i] end
   t=t-step*n
  end
 end
 return chosen
end

local function assignCrates(chosen,empty,n)
 local used,byMaterial,blank={}, {}, {}
 local p={rows={},cost=0,boxCost=0,fillCost=0,coins=0,gain=0,fill=0,boxes=0,goods=0,empty=0}
 for _,v in ipairs(chosen) do
  local id=v.r.id
  used[id]=(used[id] or 0)+1
  local line=byMaterial[v.o.id]
  if not line then
   line={r=v.r,o=v.o,n=0}
   p.rows[#p.rows+1]=line
   byMaterial[v.o.id]=line
  end
  line.n=line.n+1
  p.fill=p.fill+1
  p.gain=p.gain+v.r.favor
  p.coins=p.coins+v.r.coin
 end
 local last=0
 for _,run in ipairs(empty) do
  if p.empty>=n then break end
  local avail=run.n-math.max(0,(used[run.r.id] or 0)-run.start+1)
  local count=math.min(n-p.empty,avail)
  if count>0 then
   local line=blank[run.r.id]
   if not line then
    line={r=run.r,n=0,receipt=true}
    p.rows[#p.rows+1]=line
    blank[run.r.id]=line
   end
   line.n=line.n+count
   p.empty=p.empty+count
   last=run.price
  end
 end
 -- Allocate each physical stack once even across different fillings.
 local taken={}
 for _,x in ipairs(p.rows) do
  local id=x.r.id
  local before=taken[id] or 0
  local old=S.cost(id,before,true)
  local total=S.cost(id,before+x.n,true)
  taken[id]=before+x.n
  x.base={id=id,qty=x.n,have=math.max(0,total.have-before),need=total.need-old.need,cost=total.cost-old.cost}
  x.base.mail=math.max(0,total.mail-old.mail)
  x.base.bank=math.max(0,total.bank-old.bank)
  x.cost=x.base.cost
  p.boxes=p.boxes+x.base.need
  p.boxCost=p.boxCost+x.base.cost
  if x.o then
   x.best=S.cost(x.o.id,x.o.qty*x.n,true)
   x.cost=x.cost+x.best.cost
   p.goods=p.goods+x.best.need
   p.fillCost=p.fillCost+x.best.cost
  end
  x.mail=x.base.mail+(x.best and x.best.mail or 0)
  x.bank=x.base.bank+(x.best and x.best.bank or 0)
 end
 p.cost=p.boxCost+p.fillCost
 p.net=p.cost-p.coins
 return p,last
end

function S.cratePlan(rep,balance,goal)
 if not balance then return {rows={},error="Игра не передала баланс обязательств."} end
 local n,stamped,buy=0,0,0
 if not goal then
  if rep.max then return {rows={},error="Максимальный ранг. Выбери цель по обязательствам."} end
  if not rep.left or not rep.rank then return {rows={},error="Игра не передала ранг фракции. Можно задать цель по обязательствам."} end
  if rep.rank<5 then return {rows={},error="Накладные доступны с дружелюбия. Пока можно копить обязательства и проходить цепочку лагеря."} end
  local total=math.ceil(rep.left/50)
  stamped=math.min(total,S.bags[262917] or 0)
  n=total-stamped
  buy=math.max(0,n-(S.bags[262902] or 0))
  goal=buy*15
 end
 local ready=S.readyFavor or 0
 local target=math.max(0,goal-balance-ready)
 local supply,empty=crateSupply(target,n)
 -- Bound achievable conversions before spending on any filling. The k
 -- highest rewards give an upper bound attainable with k boxes, since
 -- supplies of distinct materials do not overlap.
 local wanted=n
 if n>0 then
  local stock=0
  for _,run in ipairs(empty) do stock=stock+run.n end
  local counts={}
  for _,v in ipairs(supply) do counts[v.r.favor]=(counts[v.r.favor] or 0)+1 end
  local funds=balance+ready+15*(S.bags[262902] or 0)
  local possible=math.min(n,stock,math.floor(funds/15))
  for favor=40,5,-5 do
   for k=1,counts[favor] or 0 do
    if stock<=possible or possible==n then break end
    stock=stock-1; funds=funds+favor
    possible=math.max(possible,math.min(n,stock,math.floor(funds/15)))
   end
  end
  n=possible
  buy=math.max(0,n-(S.bags[262902] or 0))
  goal=buy*15
  target=math.max(0,goal-balance-ready)
 end
 local best,shadow=nil,0
 -- A box used for filling may displace a cheap empty box. Reprice the
 -- fillings at the last replacement cost, then compare actual baskets.
 local function trial(price)
  local chosen=chooseFills(supply,target,price)
  local p,last=assignCrates(chosen,empty,n)
  p.short=math.max(0,target-p.gain)
  p.missing=n-p.empty
  p.success=p.short==0 and p.missing==0
  p.possible=math.min(p.empty,(S.bags[262902] or 0)+math.floor((balance+ready+p.gain)/15))
  if not best or (p.success and not best.success) or
    (p.success==best.success and (p.possible>best.possible or
    (p.possible==best.possible and (p.short<best.short or (p.short==best.short and p.cost<best.cost))))) then best=p end
  return last
 end
 for i=1,3 do
  local price=trial(shadow)
  if target==0 or price<=shadow then break end
  shadow=price
 end
 if best.missing>0 and target>0 then
  -- With scarce boxes prefer fewer fillings, preserving stock for receipts.
  local bound=1
  for _,v in ipairs(supply) do bound=bound+v.fill+v.box end
  trial(bound)
 end
 best.unavailable=wanted-n
 best.target=goal
 best.required=target
 best.balance=balance
 best.ready=ready
 best.stamped=stamped
 best.receipts=n
 best.buy=buy
 return best
end
