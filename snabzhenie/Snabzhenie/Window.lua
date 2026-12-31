local _,S=...
local f=CreateFrame("Frame","SnabzhenieWindow",UIParent,"PortraitFrameTemplate")
S.window=f
f:Hide()
f:SetSize(992,632)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart",f.StartMoving)
f:SetScript("OnDragStop",f.StopMovingOrSizing)
table.insert(UISpecialFrames,"SnabzhenieWindow")
if f.SetTitle then f:SetTitle("Снабженец") elseif f.TitleText then f.TitleText:SetText("Снабженец") end
if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\Icons\\INV_Crate_07") end
local gold,light,muted,green,red="|cffffd100","|cfffff4d8","|cffcbbfa9","|cff80ff80","|cffff987d"
local function money(v)
 if not v then return "—" end
 if v==0 then return green.."0|r" end
 if math.abs(v)<.005 then return v<0 and "−<0,01м" or "<0,01м" end
 if math.abs(v)<100 and v~=math.floor(v) then
  return (("%.2f"):format(v):gsub("%.",",")).."|cffec9e6dм|r"
 end
 local n=math.floor(math.abs(v)+.5)
 if GetCoinTextureString then return (v<0 and "−" or "")..GetCoinTextureString(n,11) end
 local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
 return (v<0 and "−" or "")..(g>0 and g..gold.."з|r " or "")..
  (s>0 and s.."|cffcaced7с|r " or "")..(c>0 and c.."|cffec9e6dм|r" or "")
end
S.money=money
local function label(p,x,y,w,h,font,align)
 local l=p:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
 l:SetPoint("TOPLEFT",x,-y)
 l:SetSize(w,h)
 l:SetJustifyH(align or "LEFT")
 return l
end
local function paint(p,r,g,b,a)
 local t=p:CreateTexture(nil,"BACKGROUND")
 t:SetAllPoints()
 t:SetColorTexture(r,g,b,a or 1)
 return t
end
local function panel(x,y,w,h)
 local p=CreateFrame("Frame",nil,f,"BackdropTemplate")
 p:SetSize(w,h)
 p:SetPoint("TOPLEFT",x,-y)
 S.ClassicUI.panel(p)
 return p
end
local function button(p,x,y,w,title,fn)
 local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
 b:SetSize(w,26)
 b:SetPoint("TOPLEFT",x,-y)
 b:SetText(title)
 b:SetScript("OnClick",fn)
 return b
end
local function hint(b,title,body)
 b:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  GameTooltip:SetText(title,1,.82,.4)
  GameTooltip:AddLine(body,1,1,1,true)
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function icon(b,id,size)
 b.icon=b:CreateTexture(nil,"ARTWORK")
 b.icon:SetPoint("LEFT",6,0)
 b.icon:SetSize(size,size)
 S.ClassicUI.slot(b,b.icon,size)
 b.icon:SetTexture(id)
end
local function itemHover(b)
 b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 b:SetScript("OnEnter",function(self)
  if not self.item then return end
  local o=self.item
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  GameTooltip:SetText(S.watch[o.id],1,.82,.4)
  if self.completed then
   GameTooltip:AddLine("Выполнено этим персонажем",.5,1,.5)
   GameTooltip:Show()
   return
  end
  GameTooltip:AddLine("ID "..o.id.."   •   В сумках "..(S.bags[o.id] or 0).."   •   Купить "..o.need,1,1,1)
  if o.mail>0 then GameTooltip:AddLine("На почте: "..o.mail,.5,1,.6) end
  if o.bank>0 then GameTooltip:AddLine("В банке: "..o.bank,.5,1,.6) end
  if o.price then
   local p=o.price
   GameTooltip:AddLine("Цена от "..money(p.price).."   •   "..(p.qty and ("Лотов, шт. "..p.qty) or ("Auctionator, "..p.age.." д.")),.8,.85,.9)
   if p.levels then GameTooltip:AddLine("Сумма по загруженным лотам",.4,1,.7) end
  end
  if self.info then GameTooltip:AddLine(self.info,.95,.8,.55,true) end
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
S.ui={label=label,paint=paint,panel=panel,button=button,hint=hint,icon=icon}
local who=label(f,72,25,284,19,"GameFontNormalSmall")
local balance=label(f,72,44,284,19,"GameFontHighlightSmall")
local standing=CreateFrame("StatusBar",nil,f)
standing:SetSize(258,21)
standing:SetPoint("TOPLEFT",362,-33)
standing:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
standing:SetStatusBarColor(.12,.42,.19)
paint(standing,.11,.08,.04)
local standingText=label(standing,0,0,258,21,"GameFontHighlight","CENTER")
local planPage=1
local left=panel(12,101,584,475)
local right=panel(598,101,382,475)
local page,selected,current=1,nil,nil
local pages=1
local function reset() page=1; selected=nil; S.releaseOrder() end
S.resetSelection=function() reset(); planPage=1 end
local function change() reset(); S.refresh() end
local function tab(n)
 S.tab=n; S.planning=false; S.routing=false; S.boxMode=false; S.onlyOwned=false; S.query=""
 S.search:SetText("")
 change()
end
local crates=button(f,19,66,103,"Ящики",function() tab(1) end)
local writLabel=label(f,134,66,127,26,"GameFontNormal")
writLabel:SetText("Задания мастера")
local pending=button(f,261,66,165,"",function() tab(2) end)
local completed=button(f,429,66,153,"",function() tab(3) end)
local function check(x,width,caption,fn)
 local b=CreateFrame("CheckButton",nil,f,"UICheckButtonTemplate")
 b:SetSize(25,25)
 b:SetPoint("TOPLEFT",x,-579)
 b.caption=label(b,26,0,width-26,25)
 b.caption:SetText(caption)
 b:SetHitRectInsets(0,25-width,0,0)
 b:SetScript("OnClick",fn)
 return b
end
local bags=check(19,163,"Учитывать сумки",function(self)
 S.useBags=not not self:GetChecked()
 SnabCharacterDB.useBags=S.useBags
 change()
end)
hint(bags,"Учитывать сумки","Вычитать из покупки всё, что уже есть у персонажа. Сними галочку для расчёта полной стоимости.")
local owned=check(186,163,"Только в сумках",function(self)
 S.onlyOwned=not not self:GetChecked()
 change()
end)
hint(owned,"Только в сумках","Показывать только имеющиеся ящики, бланки и принятые задания.")
local function openPlan(boxes)
 S.releaseOrder()
 S.planning=not (S.planning and S.boxMode==boxes)
 S.routing=false
 S.boxMode=S.planning and boxes
 S.notice=nil
 planPage=1
 S.search:ClearFocus()
 S.refresh()
end
local boxToggle=button(f,625,30,114,"План ящиков",function() openPlan(true) end)
local planToggle=button(f,741,30,120,"План заданий",function() openPlan(false) end)
local routeToggle=button(f,863,30,110,"Маршрут",function()
 S.releaseOrder()
 S.routing=not S.routing
 S.planning=false; S.boxMode=false; S.notice=nil
 S.search:ClearFocus()
 S.refresh()
end)
hint(routeToggle,"Маршрут сдачи","Купленные задания мастера по локациям. Показывает, что взять с собой сейчас, а что пока оставить на почте или в банке.")
hint(planToggle,"Задания мастера","Подобрать разовые задания до следующего ранга.")
hint(boxToggle,"Ящики","Рассчитать наборы для торговых обязательств или повышения репутации через накладные.")
local boxControls=CreateFrame("Frame",nil,f)
boxControls:SetSize(785,30)
boxControls:SetPoint("TOPLEFT",18,-64)
local rankPlan=button(boxControls,0,2,161,"До ранга",function()
 S.releaseOrder(); S.favorMode=false; planPage=1; S.targetInput:ClearFocus(); S.refresh()
end)
local function setTarget()
 local n=tonumber(S.targetInput:GetText())
 if not n or n<1 or n>9999 then
  S.notice="Введи желаемый баланс от 1 до 9999."; S.progress(); return
 end
 S.releaseOrder(); S.notice=nil; S.favorMode=true; S.favorGoal=math.floor(n); planPage=1
 S.targetInput:ClearFocus()
 S.refresh()
end
label(boxControls,178,1,186,28,"GameFontNormal"):SetText("Накопить обязательств")
local field=CreateFrame("EditBox",nil,boxControls,"InputBoxTemplate")
S.targetInput=field
field:SetSize(67,24); field:SetPoint("TOPLEFT",369,-3)
field:SetAutoFocus(false); field:SetNumeric(true); field:SetMaxLetters(4)
field:SetScript("OnEnterPressed",setTarget)
field:SetScript("OnEscapePressed",function(self) self:SetText(tostring(S.favorGoal)); self:ClearFocus() end)
local favorPlan=button(boxControls,445,2,144,"Рассчитать",setTarget)
local wallet=label(boxControls,604,1,174,28,"GameFontHighlight","RIGHT")
boxControls:Hide()
local searchLabel=label(f,590,65,48,26,"GameFontNormal")
searchLabel:SetText("Поиск")
local edit=CreateFrame("EditBox",nil,f,"InputBoxTemplate")
S.search=edit
edit:SetSize(169,25)
edit:SetPoint("TOPLEFT",637,-66)
edit:SetAutoFocus(false)
edit:SetMaxLetters(60)
edit:SetScript("OnTextChanged",function(self) S.query=self:GetText(); change() end)
edit:SetScript("OnEscapePressed",function(self) self:SetText(""); self:ClearFocus() end)
edit:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
local scan=button(f,815,66,158,"Сканировать",function() S.scan() end)
hint(scan,"Обзор аукциона","Открой аукцион и дождись завершения других поисков. Обзор использует минимальную цену за штуку. Уточни стоимость стопок в карточке справа.")
S.ClassicUI.header(left,5,30)
S.ClassicUI.header(right,5,39)
local listTitle=label(left,15,8,253,24,"GameFontNormalSmall")
local rewardLabel=label(left,270,8,78,24,"GameFontNormalSmall","RIGHT")
local costLabel=label(left,350,8,105,24,"GameFontNormalSmall","RIGHT")
local rateLabel=label(left,456,8,110,24,"GameFontNormalSmall","RIGHT")
local rows={}
local count=label(left,63,434,454,32,"GameFontHighlightSmall","CENTER")
local function move(d)
 page=math.max(1,math.min(pages,page+d)); selected=nil; S.refresh()
end
button(left,10,437,45,"<",function() move(-1) end)
button(left,529,437,45,">",function() move(1) end)
left:EnableMouseWheel(true)
left:SetScript("OnMouseWheel",function(_,d) move(d>0 and -1 or 1) end)
local empty=label(left,35,142,514,98,"GameFontHighlight","CENTER")
for i=1,10 do
 local b=CreateFrame("Button",nil,left)
 rows[i]=b
 b:SetPoint("TOPLEFT",8,-36-(i-1)*39.5)
 b:SetSize(568,39)
 b.bg=paint(b,.1,.1,.1)
 icon(b,134400,29)
 b.title=label(b,42,1,220,19)
 b.title:SetWordWrap(false)
 b.sub=label(b,42,19,222,17,"GameFontHighlightSmall")
 b.sub:SetWordWrap(false)
 b.reward=label(b,266,0,77,39,"GameFontNormal","RIGHT")
 b.cost=label(b,347,0,100,39,"GameFontHighlightSmall","RIGHT")
 b.rate=label(b,452,0,106,39,"GameFontNormal","RIGHT")
 b:SetScript("OnClick",function(self) selected=self.item.id; S.refresh() end)
 itemHover(b)
end
local title=label(right,15,6,350,38,"GameFontNormalLarge")
local meta=label(right,15,46,350,20,"GameFontHighlightSmall")
local reward=label(right,15,68,351,26)
local note=label(right,15,95,351,22,"GameFontNormalSmall")
local choices={}
for i=1,6 do
 local b=CreateFrame("Button",nil,right)
 choices[i]=b
 b:SetSize(362,39)
 b:SetPoint("TOPLEFT",10,-120-(i-1)*40)
 b.bg=paint(b,.11,.13,.15)
 icon(b,134400,27)
 b.title=label(b,40,0,236,21)
 b.title:SetWordWrap(false)
 b.sub=label(b,40,20,236,17,"GameFontHighlightSmall")
 b.amount=label(b,273,1,81,36,"GameFontHighlightSmall","RIGHT")
 itemHover(b)
end
local detail=label(right,16,207,350,148,"GameFontHighlight")
detail:SetJustifyV("TOP")
local total=label(right,16,360,350,28,"GameFontNormal")
local expl=label(right,16,388,350,43,"GameFontHighlightSmall")
local verify=button(right,11,436,161,"Уточнить лоты",function() if current then S.scan(current) end end)
local buy=button(right,175,436,197,"Найти в Auctionator",function() S.shop(current) end)
hint(verify,"Стоимость стопки","После сканирования проверяет цены по количеству для всех вариантов выбранного ящика или задания. Сумма использует доступные загруженные лоты.")
hint(buy,"Поиск без покупки","Открывает в Auctionator поиск бланка или ящика и самого дешёвого известного наполнения. Проверь количество перед покупкой.")
local status=label(f,21,602,950,19,"GameFontHighlightSmall")
local rule=label(f,350,579,451,25,"GameFontHighlightSmall","CENTER")
local chain=button(f,815,578,157,"Цепочка заданий",function() end)
chain:SetScript("OnEnter",function(self)
 GameTooltip:SetOwner(self,"ANCHOR_TOPRIGHT")
 GameTooltip:SetText("Разовые награды лагеря",1,.82,.4)
 for _,z in ipairs(S.chain()) do
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine((z.done and green.."Сдано   " or gold)..z[2].."|r")
  GameTooltip:AddLine(z[3],1,1,1,true)
  GameTooltip:AddLine("+"..z[4].." репутации   •   +"..z[5].." обязательств",.5,.9,.8)
 end
 GameTooltip:AddLine(" ")
 GameTooltip:AddLine("С дружелюбия можно обменять пустой ящик и поддельную накладную (15 обязательств) на 50 репутации.",.86,.8,.65,true)
 GameTooltip:Show()
end)
chain:SetScript("OnLeave",function() GameTooltip:Hide() end)
chain:SetScript("OnClick",chain:GetScript("OnEnter"))
local function texture(id)
 return C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
end
local function drawChoice(b,o,name,best)
 b.item=o
 b.completed=false
 b.icon:SetTexture(texture(o.id))
 b.title:SetText((best and green or light)..name.."|r")
 b.sub:SetText(muted..(S.away(o) and (S.away(o).." "..(o.mail+o.bank)) or ("В сумках "..o.have)).."   •   Нужно "..o.qty.."   •   Докупить "..o.need.."|r")
 b.amount:SetText(o.reason and red..o.reason.."|r" or money(o.cost))
 if best then b.bg:SetColorTexture(.17,.24,.085,.96) else b.bg:SetColorTexture(.16,.12,.08,.84) end
 b:Show()
end
local function drawDetail(x)
 for _,b in ipairs(choices) do b:Hide() end
 for _,l in ipairs({title,meta,reward,note,detail,total,expl}) do l:SetText("") end
 verify:Disable(); buy:Disable()
 verify:Hide(); buy:Hide()
 if not x then title:SetText(S.tab==3 and "История заданий" or "Нет подходящих вариантов"); return end
 local r=x.r
 title:SetText(r.name)
 meta:SetText(muted..r.rank.."   •   Ур. "..r.level.."   •   "..(r.quest and "Задание "..r.quest or "Ящик "..r.id).."|r")
 reward:SetText(r.quest and (green.."+"..r.rep.." репутации|r     Кошель до "..money(r.coin)) or
  (green.."+"..r.favor.." обязательств|r     "..money(r.coin)))
 if x.done then
  note:SetText(green.."Выполнено этим персонажем|r")
  detail:SetText("Сдано   "..r.options[1].name.." × "..r.options[1].qty.."\n\n"..r.profession.."\n\n"..muted.."Задание можно выполнить только один раз.|r")
  return
 end
 if x.locked then
  note:SetText(red.."Доступно с уровня "..r.level.."|r")
 elseif r.quest then
  note:SetText(gold.."Не выполнено|r"..(x.active and "   •   В журнале" or x.owned and "   •   Бланк в сумках" or ""))
 else
  note:SetText(x.best.cost and "Выбери один набор. Самый дешёвый выделен." or "Для заполнения нужен один из наборов")
 end
 drawChoice(choices[1],x.base,r.quest and "Бланк задания мастера" or "Пустой ящик",false)
 local canCheck=false
 local ordered={}
 for i,o in ipairs(x.options) do
  ordered[i]=o
  if o.need>1 and o.price then canCheck=true end
 end
 table.sort(ordered,function(a,b)
  if a==b then return false end
  if a==x.best then return true end
  if b==x.best then return false end
  return (a.cost or math.huge)<(b.cost or math.huge)
 end)
 for i,o in ipairs(ordered) do
  drawChoice(choices[i+1],o,S.watch[o.id],o==x.best and o.cost~=nil)
 end
 if r.quest then
  detail:SetText(muted.."Профессия   |r"..r.profession.."\n\n"..muted.."Сумма в кошеле случайная. В расчёт входит только стоимость бланка и предмета.|r")
 end
 if x.locked then return end
 if x.cost then
  total:SetText((x.recommended and green.."Лучшая цена|r    " or "")..money(x.rate)..(r.quest and " за 1 ед. репутации" or " за 1 обязательство"))
  expl:SetText((x.cost==0 and (x.mail>0 and "Куплено. Забери на почте." or x.bank>0 and "Забери из банка." or "Всё есть в сумках") or "Докупить на "..money(x.cost))..
   (r.quest and "" or "\nПосле вычета монет за сдачу   "..money(x.net)))
 else
  total:SetText("Пока нельзя сравнить цену")
  expl:SetText(S.scanned and "На аукционе не хватает товара для этой сдачи." or "Открой аукцион и нажми «Сканировать».")
 end
 if canCheck then verify:Show(); if not S.busy then verify:Enable() end end
 if x.cost and x.cost>0 then buy:Show(); if not S.busy then buy:Enable() end end
end
-- This view replaces the catalogue in place, keeping the launcher and scan button.
local shopping=panel(12,101,584,475)
local totals=panel(598,101,382,475)
shopping:Hide(); totals:Hide()
S.ClassicUI.header(shopping,5,30)
S.ClassicUI.header(totals,5,39)
local shoppingTitle=label(shopping,15,7,345,26,"GameFontNormal")
local shoppingReward=label(shopping,345,7,98,26,"GameFontNormalSmall","RIGHT")
local shoppingCost=label(shopping,445,7,119,26,"GameFontNormalSmall","RIGHT")
local planPages,visible=1,{}
-- Keep one stable shopping list while Auctionator changes its displayed results.
local lastData,order,focus,original
local function rowKey(x)
 return x.r.id.."/"..(x.receipt and "receipt" or (x.n and x.best.id or "item"))
end
function S.releaseOrder()
 S.stopBulk()
 order=nil;focus=nil
end
local function keepOrder(data)
 if order then
  table.sort(data,function(a,b)
   local ia,ib=order[rowKey(a)] or math.huge,order[rowKey(b)] or math.huge
   if ia~=ib then return ia<ib end
   return rowKey(a)<rowKey(b)
  end)
 end
 lastData=data
end
local function normalScale()
 return math.min(1,(UIParent:GetWidth()-12)/992,(UIParent:GetHeight()-12)/632)
end
function S.undock()
 if not S.compact then return end
 S.compact=false
 f:SetWidth(992); f:SetScale(normalScale())
 f:ClearAllPoints()
 if original and original[1] then f:SetPoint(unpack(original)) else f:SetPoint("CENTER") end
 original=nil
end
function S.keepPlace(x,wholePage)
 if not f:IsShown() then f:Show() end
 if not order then
  order={}
  for i,row in ipairs(lastData or {}) do order[rowKey(row)]=i end
 end
 if x then
  focus=not wholePage and rowKey(x) or nil
  if not S.planning then selected=x.r.id end
 end
 if not S.compact then
  original={f:GetPoint(1)}
  S.compact=true
  f:SetWidth(608)
  local scale=normalScale()
  local ah=AuctionHouseFrame
  local side="RIGHT"
  if ah and ah.GetRight and ah:GetRight() and ah:GetLeft() then
   local ratio=ah:GetEffectiveScale()/UIParent:GetEffectiveScale()
   local l,r=ah:GetLeft()*ratio,UIParent:GetWidth()-ah:GetRight()*ratio
   if l>r then side="LEFT" end
   scale=math.min(scale,math.max(.72,(math.max(l,r)-10)/608))
  end
  f:SetScale(scale)
  f:ClearAllPoints()
  f:SetPoint(side,UIParent,side,side=="RIGHT" and -4 or 4,0)
 end
 S.refresh()
end
local expand=button(f,441,31,151,"Полное окно",function() S.undock(); S.refresh() end)
local again=button(f,394,66,198,"",function()
 if S.planning then S.shopRows(visible) else S.shop(current) end
end)
local sideTitle=label(f,18,65,205,28,"GameFontNormal")
local mailInfo=CreateFrame("Frame",nil,f)
mailInfo:SetSize(160,24)
mailInfo:EnableMouse(true)
local mailLabel=label(mailInfo,0,0,160,24,"GameFontHighlightSmall","CENTER")
mailInfo:SetScript("OnEnter",function(self)
 GameTooltip:SetOwner(self,"ANCHOR_TOP")
 GameTooltip:SetText("Куплено, ждём в сумках",1,.82,.22)
 local lines={}
 for id,name in pairs(S.watch) do
  if S.awaiting(id)>0 then lines[#lines+1]=name.." × "..S.awaiting(id) end
 end
 table.sort(lines)
 for i=1,math.min(18,#lines) do GameTooltip:AddLine(lines[i],.6,1,.65) end
 if #lines>18 then GameTooltip:AddLine("Ещё позиций: "..(#lines-18)) end
 GameTooltip:AddLine("Отметки покупок хранятся до суток. Сброс — /snab resetmail.",.8,.8,.8,true)
 GameTooltip:Show()
end)
mailInfo:SetScript("OnLeave",function() GameTooltip:Hide() end)
local function layout()
 local compact=S.compact
 local mailCount=0
 for id in pairs(S.watch) do mailCount=mailCount+S.awaiting(id) end
 if mailCount>0 and (compact or S.planning) then
  mailInfo:ClearAllPoints()
  mailInfo:SetPoint("TOPLEFT",compact and 226 or 16,compact and -67 or -579)
  mailLabel:SetText(green.."На почте   "..mailCount.." шт.|r")
  mailInfo:Show()
 else mailInfo:Hide() end
 for _,b in ipairs({expand,again,sideTitle}) do
  if compact then b:Show() else b:Hide() end
 end
 for _,b in ipairs({standing,boxToggle,planToggle,routeToggle,scan,chain,rule}) do
  if compact then b:Hide() else b:Show() end
 end
 if compact then
  for _,b in ipairs({crates,writLabel,pending,completed,boxControls,searchLabel,edit,bags,owned,right,totals}) do b:Hide() end
  again:SetText(S.planning and "Найти всю страницу" or "Найти выбранное")
  sideTitle:SetText(S.planning and (S.boxMode and "План ящиков" or "План заданий") or (S.tab==1 and "Ящики" or "Задания мастера"))
  status:SetWidth(564);status:SetHeight(38)
  status:ClearAllPoints();status:SetPoint("TOPLEFT",21,-578)
 else
  status:SetWidth(950);status:SetHeight(19)
  status:ClearAllPoints();status:SetPoint("TOPLEFT",21,-602)
 end
end

local function turnPlan(d)
 planPage=math.max(1,math.min(planPages,planPage+d))
 S.refresh()
end
local planPrev=button(shopping,10,437,45,"<",function() turnPlan(-1) end)
local planNext=button(shopping,529,437,45,">",function() turnPlan(1) end)
local planCount=label(shopping,58,435,468,29,"GameFontHighlightSmall","CENTER")
local noPlan=label(shopping,32,115,520,170,"GameFontHighlight","CENTER")
shopping:EnableMouseWheel(true)
shopping:SetScript("OnMouseWheel",function(_,d) turnPlan(d>0 and -1 or 1) end)
local planRows={}
for i=1,8 do
 local b=CreateFrame("Button",nil,shopping)
 b:SetPoint("TOPLEFT",8,-37-(i-1)*49)
 b:SetSize(568,48)
 b.tint=paint(b,.16,.12,.08,i%2==0 and .85 or .45)
 icon(b,134400,31)
 b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 b.blank=label(b,45,1,302,23)
 b.blank:SetWordWrap(false)
 b.goods=label(b,45,23,302,23,"GameFontHighlightSmall")
 b.goods:SetWordWrap(false)
 b.rep=label(b,348,0,86,48,"GameFontNormal","RIGHT")
 b.cost=label(b,438,0,118,48,"GameFontHighlight","RIGHT")
 b:SetScript("OnClick",function(self) if self.row.cost>0 then S.shop(self.row) end end)
 b:SetScript("OnEnter",function(self)
  local x=self.row
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  GameTooltip:SetText(S.watch[x.r.id],1,.82,.22,true)
  for _,o in ipairs({x.base,x.best}) do
   GameTooltip:AddLine(S.watch[o.id],1,1,1,true)
   GameTooltip:AddLine("Нужно "..o.qty.."   •   Есть "..o.have.."   •   Купить "..o.need.."   "..money(o.cost),.87,.78,.62)
   if o.mail>0 then GameTooltip:AddLine("На почте: "..o.mail,.5,1,.6) end
   if o.bank>0 then GameTooltip:AddLine("В банке: "..o.bank,.5,1,.6) end
  end
  if x.n then
   GameTooltip:AddLine("Всего докупить на "..money(x.cost),.55,1,.75)
   GameTooltip:AddLine(x.receipt and "Не заполняй эти ящики. Используй накладные." or
    ("На каждый ящик нужно "..x.o.qty.." шт. Всего ящиков: "..x.n.."."),1,.82,.4,true)
  end
  GameTooltip:AddLine(x.cost>0 and "Нажми для поиска этой покупки в Auctionator." or x.mail>0 and "Куплено. Забери на почте." or x.bank>0 and "Забери из банка." or "Всё есть в сумках.",.5,1,.6)
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
 planRows[i]=b
end
local goal=label(totals,14,6,354,37,"GameFontNormalLarge")
local missing=label(totals,16,50,350,28,"GameFontHighlightLarge")
local stats=label(totals,16,84,349,88)
stats:SetJustifyV("TOP")
local spend=label(totals,16,172,350,28,"GameFontNormal")
local outcome=label(totals,16,207,350,60)
outcome:SetJustifyV("TOP")
local advice=label(totals,16,269,350,158,"GameFontHighlightSmall")
advice:SetJustifyV("TOP")
local findPage=button(totals,16,434,350,"Найти товары этой страницы в Auctionator",function() S.shopRows(visible) end)
local bulkStart=button(totals,16,399,350,"Массовая закупка",function() S.startBulk() end)
hint(bulkStart,"Закупить по всему плану","Собирает ящики и материалы со всех страниц. Сначала проверяет цены, затем предлагает выкупать стопки и отдельные лоты с подтверждением.")
local queue=panel(598,101,382,475)
queue:Hide()
S.ClassicUI.header(queue,5,39)
label(queue,16,5,350,38,"GameFontNormalLarge"):SetText("Массовая закупка")
local queueTitle=label(queue,16,47,350,52,"GameFontNormalLarge")
local queueQty=label(queue,16,101,350,22)
local queuePrice=label(queue,16,125,350,27,"GameFontNormal")
local queueUse=label(queue,16,157,350,22,"GameFontHighlightSmall")
local queueBoxes=label(queue,16,181,350,23)
local queueGoods=label(queue,16,205,350,23)
local queueGroup=label(queue,16,229,350,26,"GameFontNormal")
local queueTotal=label(queue,16,265,350,23)
local queuePaid=label(queue,16,290,350,23,"GameFontHighlightSmall")
local queueNext=label(queue,16,312,350,19,"GameFontHighlightSmall")
queueNext:SetWordWrap(false)
local queueHint=label(queue,16,331,350,51,"GameFontNormal")
local queueBuy=button(queue,16,386,350,"",function() S.bulkClick() end)
local queueStop=button(queue,16,429,350,"Остановить закупку",function() S.stopBulk() end)
-- A large goal can involve thousands of individual fills. Reuse the result
-- across unrelated bag, quest, currency and UI events, including page turns.
local cached
local function boxPlan(rep,balance)
 local goalValue=S.favorMode and S.favorGoal or nil
 local level=UnitLevel("player")
 if cached and cached.prices==S.prices and cached.revision==S.priceRevision
   and cached.level==level and cached.goal==goalValue and cached.balance==balance
   and cached.left==rep.left and cached.rank==rep.rank and cached.max==rep.max
   and cached.ready==S.readyFavor and cached.stamped==S.bags[262917] and cached.receipts==S.bags[262902] then
  local same=true
  for id,n in pairs(cached.owned) do
   if S.have(id)~=n or S.awaiting(id)~=cached.mail[id] or S.banked(id)~=cached.bank[id] then same=false; break end
  end
  if same then return cached.plan end
 end
 local plan=S.cratePlan(rep,balance,goalValue)
 cached={plan=plan,prices=S.prices,revision=S.priceRevision,level=level,goal=goalValue,balance=balance,
  left=rep.left,rank=rep.rank,max=rep.max,ready=S.readyFavor,stamped=S.bags[262917],receipts=S.bags[262902],owned={},mail={},bank={}}
 for id in pairs(S.watch) do cached.owned[id]=S.have(id); cached.mail[id]=S.awaiting(id); cached.bank[id]=S.banked(id) end
 return plan
end
function S.liveBoxPlan()
 local info=C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(3402)
 return boxPlan(S.reputation(),info and info.quantity)
end
function S.drawBulk()
 local q=S.bulk
 if not q then queue:Hide();return end
 totals:Hide()
 queue:Show()
 local e=q.entry
 queueTitle:SetText(e and S.watch[e.id] or "Собираю список…")
 queueQty:SetText(e and ("Нужно "..e.n.." шт.    •    "..(q.auction and "Лот по 1 шт." or "Вся стопка")) or "")
 queuePrice:SetText(q.price and ("Сейчас к оплате   "..money(q.price)) or e and ("Оценка за "..e.n.." шт.   "..money(e.cost)) or "")
 local hintText=q.checking and "Уточняю лоты и подбираю дешёвое наполнение…" or q.message or ""
 if e then
  local g=e.group
  -- The quote replaces the estimate for this stack only. Individual buyouts
  -- already contribute their exact price to the ladder for the whole batch.
  local saving=q.price and not q.auction and (e.cost-q.price) or 0
  local boxes=g.boxCost-(e.id==g.id and saving or 0)
  local goods=g.fillCost-(e.id~=g.id and saving or 0)
  local remaining=q.remaining-saving
  local use="Заполнить "..g.fill
  if g.empty>0 then use=use.."    •    Под накладные "..g.empty end
  queueUse:SetText(use)
  queueBoxes:SetText("Ящики этого вида   "..money(boxes))
  queueGoods:SetText(g.fill==0 and "Оставить пустыми, материалы не нужны" or
   (goods==0 and green.."Наполнение уже есть|r" or "Наполнение   "..money(goods)))
  queueGroup:SetText("Докупить для этой партии   "..money(boxes+goods))
  queueTotal:SetText("Осталось по всему плану   "..money(remaining))
  queuePaid:SetText("Позиций осталось "..#q.list.."    •    Потрачено "..money(q.paid))
  local nextItem=not q.checking and q.list[2]
  queueNext:SetText(nextItem and ("Далее   "..nextItem.n.." × "..S.watch[nextItem.id]) or "")
  local wallet=GetMoney and GetMoney()
  if wallet and not q.checking and (q.state=="ready" or q.state=="confirm") then
   if wallet<boxes+goods then
    hintText=red.."На эту партию не хватает "..money(boxes+goods-wallet).."|r"
   elseif wallet<remaining then
    hintText=red.."На весь план не хватает "..money(remaining-wallet).."|r"
   end
  end
 end
 queueHint:SetText(hintText)
 queueBuy:SetText(q.state=="confirm" and ("Купить "..q.n.." шт. за "..money(q.price)) or q.state=="ready" and ("Запросить цену за "..q.n.." шт.") or "Жду аукцион…")
 queueBuy:SetEnabled(q.state=="confirm" or q.state=="ready")
 queueStop:SetEnabled(q.state~="sent")
end
f:SetScript("OnHide",function() S.stopBulk() end)
local function purchase(o,name)
 local prefix=o.need>0 and gold.."Купить "..o.need.." × " or o.mail>0 and green.."Почта "..o.mail.." × " or o.bank>0 and green.."Банк "..o.bank.." × " or green.."Есть "..o.qty.." × "
 return prefix.."|r"..name
end
local function drawBoxSummary(p,rep)
 if p.error then
  goal:SetText("План ящиков"); missing:SetText(""); noPlan:SetText(p.error)
  return
 end
 local rank=not S.favorMode
 goal:SetText(rank and ("Цель — "..(rep.target or "следующий ранг")) or ("Баланс — "..p.target.." обяз."))
 missing:SetText(rank and ("Осталось "..rep.left.." ед. репутации") or ("Осталось накопить "..math.max(0,p.target-p.balance)))
 stats:SetText("Заполнить ящиков   "..gold..p.fill.."|r   •   +"..p.gain.." обяз.\n"..
  "Готовые в сумках   +"..p.ready.." обяз.\n"..
  (rank and ("Оставить пустыми   "..gold..p.empty.."|r\n") or "")..
  "Ящики × "..p.boxes.."     "..money(p.boxCost).."\nНаполнение × "..p.goods.." шт.     "..money(p.fillCost))
 spend:SetText("Всего   "..money(p.cost).."     После сдачи   "..money(p.net))
 local notes={}
 if rank then
  local gained=(p.stamped+p.empty)*50
  outcome:SetText("У торговца купить накладных   "..gold..p.buy.."|r за "..p.target.." обяз.\n"..
   green.."+"..gained.." репутации|r   "..(gained>=rep.left and "Хватит до ранга" or red.."Не хватит "..(rep.left-gained).."|r"))
  if p.stamped>0 then notes[#notes+1]="Сдай готовые грузы с накладной × "..p.stamped.."." end
  if p.unavailable>0 then notes[#notes+1]=red.."Неполный план. Не хватает лотов ещё на "..p.unavailable.." сдач с накладной.|r" end
  notes[#notes+1]="Сначала сдай заполненные ящики. Затем купи поддельные накладные и используй по одной на каждый оставленный пустым ящик."
 else
  outcome:SetText("После сдачи   "..green..(p.balance+p.ready+p.gain).." обязательств|r\n"..
   (p.short>0 and red.."Не хватит "..p.short..". Проверь лоты.|r" or green.."Цель достигнута после сдачи|r"))
  notes[#notes+1]="Цель — итоговый баланс. Уже накопленные обязательства и готовые ящики учтены. Обычная сдача даёт валюту и монеты."
 end
 notes[#notes+1]=muted.."Сумки, почта и банк учтены. Цены оценочные. Бонусы и разовые задания не включены.|r"
 advice:SetText(table.concat(notes,"\n\n"))
 if #p.rows==0 then
  if p.error then noPlan:SetText(p.error)
  elseif p.short>0 or p.unavailable>0 then noPlan:SetText("Нет полной комбинации. Обнови цены у аукциониста.")
  elseif rank then noPlan:SetText("Сдай готовые грузы с накладной. Покупки не нужны.")
  elseif p.balance>=p.target then noPlan:SetText("Нужная сумма уже есть. Укажи больший баланс для нового плана.")
  else noPlan:SetText("Достаточно сдать готовые ящики из сумок.") end
 end
end
local function drawPlan(rep,currency)
 local p
 shoppingCost:SetText(S.boxMode and "Ящик + набор" or "Докупить на")
 if S.boxMode then
  local balanceValue=currency and currency.quantity
  if not S.favorGoal then
   S.favorGoal=math.min(9999,(balanceValue or 0)+100)
   field:SetText(tostring(S.favorGoal))
  end
  if S.favorMode==nil then S.favorMode=rep.max or not rep.rank or rep.rank<5 end
  if S.favorMode then favorPlan:LockHighlight(); rankPlan:UnlockHighlight()
  else rankPlan:LockHighlight(); favorPlan:UnlockHighlight() end
  wallet:SetText("На счету   "..(balanceValue or "—"))
  p=boxPlan(rep,balanceValue)
  shoppingTitle:SetText("Ящик и наполнение")
  shoppingReward:SetText("Награда")
 else
  p=S.plan(rep)
  shoppingTitle:SetText("Задание мастера и товар для сдачи")
  shoppingReward:SetText("Репутация")
 end
 if S.boxMode then
  -- Keep the cached execution order independent of the pinned display order.
  local copy={}
  for k,v in pairs(p) do copy[k]=v end
  copy.rows={}
  for i,row in ipairs(p.rows) do copy.rows[i]=row end
  p=copy
 end
 keepOrder(p.rows)
 planPages=math.max(1,math.ceil(#p.rows/8))
 planPage=math.min(planPage,planPages)
 local first=(planPage-1)*8
 visible={}
 local need=false
 for i,b in ipairs(planRows) do
  local x=p.rows[first+i]
  b.row=x
  if not x then b:Hide() else
   b:Show()
   if rowKey(x)==focus then b.tint:SetColorTexture(.4,.25,.07,1)
   else b.tint:SetColorTexture(.16,.12,.08,i%2==0 and .85 or .45) end
   visible[#visible+1]=x
   if x.cost>0 then need=true end
   if S.boxMode then
    b.icon:SetTexture(texture(x.r.id))
    b.blank:SetText(light..x.n.." × "..x.r.name.."|r  "..(x.base.need>0 and gold.."купить "..x.base.need or x.base.mail>0 and green.."почта" or x.base.bank>0 and green.."банк" or green.."есть").."|r")
    if x.receipt then
     b.goods:SetText(gold.."Оставить пустыми   •   Накладные × "..x.n.."|r")
     b.rep:SetText("+"..(50*x.n).." реп.")
    else
     b.goods:SetText(x.best.qty.." × "..S.watch[x.best.id].."   "..(x.best.need>0 and gold.."купить "..x.best.need or x.best.mail>0 and green.."почта" or x.best.bank>0 and green.."банк" or green.."есть").."|r")
     b.rep:SetText("+"..(x.n*x.r.favor).." обяз.")
    end
   else
    b.icon:SetTexture(texture(x.best.id))
    b.blank:SetText(purchase(x.base,"бланк «"..x.r.name.."»"))
    b.goods:SetText(purchase(x.best,S.watch[x.best.id]))
    b.rep:SetText("+"..x.r.rep)
   end
   b.cost:SetText(x.cost>0 and money(x.cost) or S.away(x) and green..S.away(x).."|r" or green.."Всё есть|r")
  end
 end
 if S.boxMode and p.cost and p.cost>0 then bulkStart:Show(); bulkStart:SetEnabled(not S.busy) else bulkStart:Hide() end
 advice:SetHeight(S.boxMode and 126 or 158)
 if need then findPage:Show(); findPage:SetEnabled(not S.busy) else findPage:Hide() end
 if planPages>1 then planPrev:Show(); planNext:Show() else planPrev:Hide(); planNext:Hide() end
 planPrev:SetEnabled(planPage>1); planNext:SetEnabled(planPage<planPages)
 planCount:SetText(#p.rows>0 and ("Страница "..planPage.." из "..planPages..(S.bulk and "   •   Закупка по всем страницам" or need and "   •   Нажми на строку для поиска" or "   •   Покупки не нужны")) or "")
 goal:SetText(rep.target and ("Цель — "..rep.target) or "Следующий ранг")
 missing:SetText(rep.left and ("Осталось "..rep.left.." ед. репутации") or "")
 for _,v in ipairs({stats,spend,outcome,advice,noPlan}) do v:SetText("") end
 if S.boxMode then return drawBoxSummary(p,rep) end
 if rep.max then
  goal:SetText(rep.current); missing:SetText("Максимальный ранг")
  noPlan:SetText("Покупки для повышения репутации больше не нужны.")
  return
 elseif not rep.left or S.noHistory then
  noPlan:SetText(S.noHistory and "Игра не передала историю заданий." or "Игра ещё не передала данные о репутации этой фракции.")
  return
 end
 stats:SetText("Заданий мастера   "..#p.rows.."\nГотово к сдаче   "..green..p.ready.."|r\n\nДокупить бланков   "..gold..p.blanks.."|r\nДокупить товаров   "..gold..p.goods.." шт.|r")
 spend:SetText("Покупки для заданий   "..money(p.cost))
 if #p.rows==0 and p.unknown>0 and p.short>0 then
  stats:SetText("Нет полной цены ни для одного доступного задания. Сначала обнови цены у аукциониста.")
  spend:SetText("Стоимость пока неизвестна")
 end
 local result=green.."+"..p.gain.." репутации|r"
 if p.short>0 then result=result..red.."   •   Не хватит "..p.short.."|r"
 else result=result.."   •   "..green.."Хватит до ранга|r" end
 if p.quest then result=result.."\nВключено +"..p.bonus.." за «"..p.quest.."»." end
 if p.stamped>0 then result=result.."\nСдай готовые грузы с накладной × "..p.stamped.."." end
 outcome:SetText(result)
 local notes={}
 if p.unknown>0 and #p.rows>0 then
  notes[#notes+1]="Без цены или товара: "..p.unknown.." заданий. Проверь аукцион."
 end
 if p.receipts then
  local t=p.receipts
  notes[#notes+1]="Другой способ добрать остаток — ящики с накладной × "..t.n..". Докупить пустых ящиков: "..t.boxes..", поддельных накладных: "..t.buy.." ("..t.favor.." обяз.)."
  if currency and currency.quantity and currency.quantity<t.favor then notes[#notes+1]="Не хватает обязательств: "..(t.favor-currency.quantity).."." end
 elseif p.short>0 then
  notes[#notes+1]="Проверь разовые награды в «Цепочке заданий»."
 end
 if not p.quest and not S.chain()[3].done then
  notes[#notes+1]="Проверь «Особые заказы» перед покупкой. Бонус 4000 пока не учтён."
 end
 notes[#notes+1]=muted.."Цены ориентировочные, без кошелей и личных бонусов.|r"
 advice:SetText(table.concat(notes,"\n"))
 if #p.rows==0 then
  noPlan:SetText(p.short==0 and "Сдай готовые награды. Покупки не нужны." or
   (p.unknown>0 and "Не хватает цен или лотов.\nОткрой аукцион и нажми «Сканировать»." or "На текущем уровне нет доступных заданий мастера."))
 end
end

function S.progress()
 scan:SetText(S.busy and "Остановить" or "Сканировать")
 local source=S.cached and "Auctionator, до 1 дня • остатки неизвестны" or "Нет цен. Открой аукцион и нажми «Сканировать»."
 if S.scanned then
  local age=math.max(0,math.floor((time()-S.scanned)/60))
  source=(age>=60 and red.."Обнови цены|r   " or "")..(S.neutral and "Нейтральный аукцион" or "Аукцион").."   •   "..age.." мин. назад   •   По минимальным ценам, кроме уточнённых стопок"
 end
 if S.routing and not S.busy then source=S.routeStatus()
 elseif S.tab==3 and not S.planning and not S.busy then source="История этого персонажа. Выполненные задания нельзя сдать повторно." end
 local message=S.notice and gold..S.notice.."|r" or source
 if S.compact and (S.boxMode or (not S.planning and S.tab==1)) then
  local boxes,goods,fill=0,0,false
  local prefix="Выбрано"
  local subset={current}
  if S.planning then
   subset=visible
   prefix="Страница"
   for _,x in ipairs(visible) do
    if rowKey(x)==focus then subset={x};prefix="Выбрано";break end
   end
  end
  for _,x in ipairs(subset) do
   if not x.cost then break end
   boxes=boxes+x.base.cost
   if x.best then fill=true; goods=goods+x.best.cost end
  end
  if #subset>0 and subset[1].cost then
   local materials=fill and ("Наполнение "..money(goods)) or "Под накладные"
   message=prefix.."   •   Ящики "..money(boxes).."   +   "..materials.."   •   Всего "..money(boxes+goods).."\n"..message
  end
 end
 status:SetText(message)
end
function S.refresh()
 if not f:IsShown() or not SnabCharacterDB then return end
 scan:SetEnabled(not S.bulk)
 local rep=S.reputation()
 who:SetText(gold..rep.name.."|r")
 standing:SetMinMaxValues(0,rep.span or 1)
 standing:SetValue(rep.max and 1 or rep.earned or 0)
 standingText:SetText(rep.max and "Максимальный ранг" or (rep.left and ((rep.target and "До «"..rep.target.."»" or "До ранга").." осталось "..rep.left) or "Репутация неизвестна"))
 boxToggle:SetText(S.planning and S.boxMode and "К списку" or "План ящиков")
 planToggle:SetText(S.planning and not S.boxMode and "К списку" or "План заданий")
 routeToggle:SetText(S.routing and "К списку" or "Маршрут")
 local currency
 if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
  local ok,info=pcall(C_CurrencyInfo.GetCurrencyInfo,3402)
  if ok then currency=info end
 end
 local w,history=S.tab~=1,S.tab==3
 balance:SetText((rep.current or "")..(rep.earned and " "..rep.earned.."/"..rep.span or "").."    "..(currency and currency.quantity or "—").." обяз.")
 if S.planning and S.boxMode then
  crates:Hide(); writLabel:Hide(); pending:Hide(); completed:Hide(); boxControls:Show()
 else
  boxControls:Hide(); crates:Show(); writLabel:Show(); pending:Show(); completed:Show()
 end
 pending:SetText("Не выполнены ("..S.pending..")")
 completed:SetText("Выполнены ("..S.finished..")")
 for i,control in ipairs({crates,pending,completed}) do
  if not S.planning and not S.routing and i==S.tab then control:LockHighlight() else control:UnlockHighlight() end
 end
 S.showRoute(S.routing)
 if S.routing then
  for _,b in ipairs({left,right,edit,searchLabel,bags,owned,shopping,totals,queue}) do b:Hide() end
  rule:SetText("Задания, для которых есть и бланк, и товар")
  layout()
  S.progress()
  return
 end
 if S.planning then
  left:Hide(); right:Hide(); edit:Hide(); searchLabel:Hide()
  bags:Hide(); owned:Hide()
  shopping:Show(); totals:Show()
  rule:SetText(S.boxMode and "План ящиков   •   Сумки, почта и банк учтены" or "Все доступные задания   •   Сумки, почта и банк учтены")
  drawPlan(rep,currency)
  S.drawBulk()
  layout()
  S.progress()
  return
 end
 queue:Hide(); shopping:Hide(); totals:Hide()
 left:Show(); right:Show(); edit:Show(); searchLabel:Show()
 bags:SetChecked(S.useBags); owned:SetChecked(S.onlyOwned)
 if history then bags:Hide(); owned:Hide() else bags:Show(); owned:Show() end
 local data=S.list()
 keepOrder(data)
 local ranked=data[1] and data[1].recommended
 listTitle:SetText(order and "Порядок покупок закреплён" or history and "Выполненные задания" or ranked and "Сначала выгодные варианты" or w and "Задания мастера" or "Ящики")
 rewardLabel:SetText(w and "Репутация" or "Обязат.")
 costLabel:SetText(history and "" or "Докупить")
 rateLabel:SetText(history and "Статус" or w and "За 1 реп." or "За 1 обяз.")
 rule:SetText(history and ("Осталось получить за задания   "..S.remaining.." репутации") or
  w and "Цена за 1 реп. = (бланк + товар) / репутация" or "Цена за 1 обяз. = (ящик + набор − монеты) / обязательства")
 pages=math.max(1,math.ceil(#data/10))
 page=math.min(pages,page)
 for i,x in ipairs(data) do if x.r.id==selected then page=math.ceil(i/10); break end end
 local start=(page-1)*10
 current=data[start+1]
 for i=1,10 do
  local x=data[start+i]
  if x and x.r.id==selected then current=x end
 end
 for i,b in ipairs(rows) do
  local x=data[start+i]
  if not x then b:Hide() else
   local r=x.r
   b:Show()
   b.item=x.base
   b.info=(w or x.best.cost) and (S.watch[x.best.id].." × "..x.best.qty.."   •   "..r.rank) or "Цена набора пока неизвестна"
   b.icon:SetTexture(texture(r.id))
   if current==x then b.bg:SetColorTexture(.40,.25,.07,1)
   elseif i%2==0 then b.bg:SetColorTexture(.16,.12,.08,.85)
   else b.bg:SetColorTexture(.16,.12,.08,.45) end
   b.completed=x.done
   b.title:SetText((x.recommended and green or light)..r.name.."|r")
   local flag=""
   if x.done then flag=muted..r.profession
   elseif w then
    flag=gold.."Не выполнено|r"
    if S.away(x) then flag=flag..green.."   •   "..S.away(x)
    elseif x.locked then flag=flag..red.."   •   Ур. "..r.level
    elseif x.active then flag=flag.."   •   В журнале"
    elseif x.owned then flag=flag.."   •   Бланк в сумках" end
   elseif x.locked then flag=red.."Ур. "..r.level
   else
    flag=(x.mail>0 and green.."Почта|r   " or x.bank>0 and green.."Банк|r   " or x.owned and green.."В сумках|r   " or "")..muted..
     (x.best.cost and x.best.qty.." × "..S.watch[x.best.id] or "Наборов на выбор: "..#r.options)
   end
   b.sub:SetText(flag.."|r")
   b.reward:SetText("+"..(w and r.rep or r.favor))
   b.cost:SetText(history and "" or x.locked and "—" or money(x.cost))
   b.rate:SetText(history and green.."Выполнено|r" or x.locked and "—" or x.recommended and
    (green.."Лучшая цена|r\n"..money(x.rate)) or (x.rate and money(x.rate) or muted.."Нет цены|r"))
  end
 end
 local reason=S.query~="" and "Ничего не найдено. Очисти поиск." or
  history and "Выполненных заданий пока нет." or
  S.onlyOwned and "В сумках нет подходящих предметов." or "Все задания выполнены."
 empty:SetText(#data==0 and reason or "")
 local extra="Листай колесом"
 if S.tab==2 and S.envelopes>0 then extra="Запечатано заданий: "..S.envelopes
 elseif not w and S.ready>0 then extra="Готово: "..S.ready.." (от "..S.readyFavor.." обяз.)"
 elseif not w and S.bags[248549] then extra="Прочитай этикетку ящика" end
 count:SetText("Страница "..page.." из "..pages.."   •   Найдено "..#data.."   •   "..extra)
 drawDetail(current)
 layout()
 S.progress()
end
f:SetScript("OnShow",function()
 if not S.compact then f:SetScale(normalScale()) end
 S.sync(); S.inventory(); S.loadMarket(); S.refresh()
end)
