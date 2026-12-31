local _,B=...
local T=C_TradeSkillUI
B.consumables={
 [118]="Слабое лечебное зелье",[858]="Простое лечебное зелье",[929]="Лечебное зелье",
 [1710]="Сильное лечебное зелье",[3928]="Мощное лечебное зелье",[13446]="Сильнейшее лечебное зелье",
 [2455]="Слабое зелье маны",[3385]="Простое зелье маны",[3827]="Зелье маны",[6149]="Сильное зелье маны",
 [13443]="Мощное зелье маны",[13444]="Сильнейшее зелье маны",[5634]="Зелье свободы действий",
 [2459]="Зелье скорости",[3825]="Эликсир стойкости",[8949]="Эликсир ловкости",
 [9187]="Эликсир великой ловкости",[13452]="Эликсир мангуста",[13454]="Сильный чародейский эликсир",
 [13457]="Сильное зелье защиты от огня",[13456]="Сильное зелье защиты от магии льда",
 [13928]="Кальмар-гриль",[13931]="Суп из ночного луциана",[12218]="Чудовищный омлет",
 [7676]="Артишоковый чай",[6451]="Плотные шёлковые бинты",[8545]="Плотные бинты из магической ткани",
 [14530]="Плотные бинты из рунической ткани",[12404]="Массивное точило",[7964]="Твёрдое точило"}
function B.name(id)
 return (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or
  (B.catalog[id] and B.catalog[id].name) or B.consumables[id] or ("#"..id)
end
function B.char()
 local db=BogateyDB
 db.chars=db.chars or {}
 local k=UnitGUID("player") or "loading"
 db.chars[k]=db.chars[k] or {books={},runs={},stars={}}
 return db.chars[k]
end
local function readRecipe(id)
 local a=T.GetRecipeInfo(id)
 if not a or not a.learned then return end
 local s=T.GetRecipeSchematic(id,false)
 if not s or not s.outputItemID or s.outputItemID<=0 then return end
 local r={id=s.outputItemID,name=a.name,n=math.max(1,s.quantityMin or 1),mats={}}
 for _,slot in ipairs(s.reagentSlotSchematics or {}) do
  if not Enum.CraftingReagentType or slot.reagentType==Enum.CraftingReagentType.Basic then
   local options=slot.reagents or {}
   if #options~=1 or not options[1].itemID then return end
   local key=options[1].itemID
   r.mats[key]=(r.mats[key] or 0)+(slot.quantityRequired or 1)
  end
 end
 if next(r.mats) then return r end
end
function B.readBook()
 T=C_TradeSkillUI
 if not T or not T.GetAllRecipeIDs or not T.GetBaseProfessionInfo or
  (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild()) then return end
 local base=T.GetBaseProfessionInfo()
 if not base or not base.professionName then return end
 local book={}
 for _,id in ipairs(T.GetAllRecipeIDs() or {}) do
  local ok,r=pcall(readRecipe,id)
  if ok and r then book[id]=r end
 end
 if next(book) then B.char().books[base.professionName]=book; B.refresh() end
end
function B.recipes()
 local out={}
 for prof,book in pairs(B.char().books) do
  for _,r in pairs(book) do
   if r.id then
    r.prof=prof
    table.insert(out,r)
   end
  end
 end
 return out
end
function B.watch()
 local ids={}
 for id in pairs(B.catalog) do ids[id]=true end
 for id in pairs(B.consumables) do ids[id]=true end
 for id in pairs(B.char().stars) do ids[id]=true end
 for _,r in ipairs(B.recipes()) do
  ids[r.id]=true
  for id in pairs(r.mats) do ids[id]=true end
 end
 return ids
end
function B.margin(r,items,fee)
 local cost,parts,missing=0,{},0
 for id,n in pairs(r.mats) do
  local x=items[id]
  if x and x.qty>=n then cost=cost+n*x.price else missing=missing+1 end
  table.insert(parts,n.." × "..B.name(id)..(not x and " (?)" or ""))
 end
 table.sort(parts)
 local revenue=items[r.id] and math.floor(items[r.id].price*r.n*(1-fee))
 return missing==0 and cost or nil,missing==0 and revenue and revenue-cost or nil,table.concat(parts,", ")
end
local serial=0
local e=CreateFrame("Frame")
e:RegisterEvent("TRADE_SKILL_SHOW")
e:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
e:SetScript("OnEvent",function()
 serial=serial+1
 local n=serial
 C_Timer.After(.6,function() if serial==n then B.readBook() end end)
end)
