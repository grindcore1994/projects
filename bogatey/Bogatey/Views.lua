local _,B=...
B.views={"Хочу заработать","Фарм","Рынок","Крафт","Перепродажа","Избранное","Журнал"}
B.headers={
 {"Товар","Место","Цена","Балл","Прогноз"},
 {"Товар","Место","За шт.","Запас","Сигнал"},
 {"Товар","Медиана","За шт.","Запас","Сигнал"},
 {"Рецепт","Затраты","Выручка","Выход","Прибыль"},
 {"Товар","Цель","Покупка","Запас","Разница"},
 {"Товар","Медиана","За шт.","Запас","Сигнал"},
 {"Место","Время","Баланс","Лут","В час"}}
local function stats(x,h)
 local sum,n,down,prev,lo,hi=0,0,0
 for _,s in ipairs(h) do
  local it=s.items[x.id]
  if it and time()-s.at<=604800 then
   sum=sum+it.price;n=n+1
   if prev and it.qty<prev then down=down+1 end
   prev=it.qty
   lo=math.min(lo or it.price,it.price)
   hi=math.max(hi or it.price,it.price)
  end
 end
 x.n=n
 x.avg=n>0 and math.floor(sum/n) or nil
 x.down=down
 x.low,x.high=lo,hi
 local score=x.price and 25 or 0
 if x.stock then
  score=score+math.min(30,math.max(0,30*(1-x.qty/x.stock)))+math.min(20,down*5)
  score=score+math.min(15,math.max(0,30*(x.ratio-1)))
 end
 if x.rate and x.rate>0 then score=score+10 end
 if x.signal=="Риск" or x.signal=="Обнови" or x.signal=="Оценка" then score=score*.3 end
 x.rating=math.floor(score)
end
function B.describe(x)
 local m=B.money
 if not x.avg then return x.detail or "Для истории цен нужен снимок аукциона." end
 return "7 дн.   Мин. "..m(x.low).."   Сред. "..m(x.avg).."   Макс. "..m(x.high).."   Снижений запаса: "..x.down
end
function B.build(view,party,filter,minutes)
 local farm,last,neutral=B.list(B.profile(),party)
 local h=B.history()
 local items=last and last.items or {}
 local c=B.char()
 local out,byID={},{}
 local m=B.money
 local function push(x) out[#out+1]=x end
 for _,x in ipairs(farm) do
  x.id=x.r.id
  byID[x.id]=x
  x.rate=B.rate(x.r,party)
  stats(x,h)
  x.name=B.name(x.id)
  x.title=x.r.zone.."  •  ур. "..x.r.level.."+  •  "..x.r.requirement..(x.r.party and "  •  от "..x.r.party.." чел." or "")
  x.tip=x.r.tip
  x.detail=B.describe(x)
  if view==1 then
   x.cells={x.name,x.r.zone,m(x.price),x.rating,x.rate and m(math.floor(x.rate*minutes/60)) or "Нет замера"}
   x.rank=(x.rate and x.rate>0 and 1000000+x.rate or x.rating*1000+x.r.level)+(x.r.party and 500 or 0)
   push(x)
  elseif view==2 and (filter==1 or (filter==2 and x.r.prof) or (filter==3 and not x.r.prof)) then
   x.cells={x.name,x.r.zone,m(x.price),x.qty or "—",x.signal}
   push(x)
  end
 end
 if view==1 then
  table.sort(out,function(a,b) if a.rank==b.rank then return a.id<b.id end return a.rank>b.rank end)
  while #out>3 do table.remove(out) end
 elseif view==3 or view==5 or view==6 then
  local watch=B.watch()
  if view~=6 then for id in pairs(items) do watch[id]=true end end
  for id in pairs(view==6 and c.stars or watch) do
   local x=byID[id] or B.evaluate(h,id)
   x.id=id
   if not x.n then stats(x,h) end
   local consumable=B.consumables[id] or (C_Item.GetItemInfoInstant and select(6,C_Item.GetItemInfoInstant(id))==0)
   local gain=x.normal and math.floor(x.normal*(1-B.fee()))-x.price
   if (view==5 and gain and gain>0 and x.ratio<=.8 and x.ratio>=.25 and x.qty>=3 and not last.partial and time()-last.at<7200)
    or view==6 or (view==3 and (filter==1 or filter==2 and consumable or filter==3 and x.score>2)) then
    x.name=B.name(id)
    x.rank=view==5 and gain or (x.score*1000000+(x.price or 0))
    x.cells={x.name,m(x.normal),m(x.price),x.qty or "—",view==5 and m(gain) or x.signal}
    x.title=x.name.."   •   "..x.n.." снимк. за неделю"
    x.tip=view==5 and "Разница за штуку при продаже по медиане после комиссии. Проверь объём дешёвых лотов вручную." or
     ((x.detail and not x.r and x.detail.."   " or "").."Запас может снижаться из-за отмены лотов. Продажи не подтверждены.")
    x.detail=B.describe(x)
    push(x)
   end
  end
 elseif view==4 then
  for _,r in ipairs(B.recipes()) do
   local cost,gain,parts=B.margin(r,items,B.fee())
   local x={id=r.id,name=r.name,rank=gain or -1e12}
   x.cells={r.name,m(cost),m(gain and gain+cost),r.n,m(gain)}
   x.title=r.prof.."   •   "..r.name
   x.tip=parts
   x.detail=gain and "За одно создание по минимальным ценам. Комиссия учтена, залог и повторные выставления не учтены." or "Нет цены или нужного количества. Проверь аукцион после открытия профессии."
   push(x)
  end
 elseif view==7 then
  if filter==2 then
   for i,s in ipairs(c.sales or {}) do
    push({id=0,name=s.name,title="Почта аукциона",tip="Последний непустой снимок писем о продаже. Залог вычтен из выплаты.",detail=date("%d.%m %H:%M",c.mailAt),cells={s.name,date("%d.%m %H:%M",c.mailAt),m(s.net),"",""}})
   end
  else
   for _,s in ipairs(c.runs) do
    local x={id=s.id,name=B.name(s.id)}
    x.cells={s.zone,B.clock(s.elapsed),m(s.cash),m(s.value),m(s.elapsed>0 and math.floor((s.cash+s.value)*3600/s.elapsed) or nil)}
    x.title=date("%d.%m %H:%M",s.at).."   •   "..x.name.."   •   "..s.party.." чел."
    local parts={}
    for id,n in pairs(s.loot) do table.insert(parts,n.." × "..B.name(id)) end
    x.tip=#parts>0 and table.concat(parts,", ") or "Добычи нет"
    x.detail="Без оценки: "..s.unknown.." шт.   •   В прогноз входят сессии от 5 минут."
    push(x)
   end
  end
 end
 if view>=3 and view<=6 then
  table.sort(out,function(a,b) if a.rank==b.rank then return a.id<b.id end return a.rank>b.rank end)
 end
 return out,last,neutral
end
