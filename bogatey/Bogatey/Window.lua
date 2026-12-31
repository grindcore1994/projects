local _,B=...
local f=CreateFrame("Frame","BogateyWindow",UIParent,"PortraitFrameTemplate")
f:SetSize(692,620)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart",f.StartMoving)
f:SetScript("OnDragStop",f.StopMovingOrSizing)
f:Hide()
table.insert(UISpecialFrames,"BogateyWindow")
local function bg(parent,r,g,b)
 local t=parent:CreateTexture(nil,"BACKGROUND")
 t:SetAllPoints()
 t:SetColorTexture(r,g,b,.98)
 return t
end
if f.SetTitle then f:SetTitle("Богатей") elseif f.TitleText then f.TitleText:SetText("Богатей") end
if f.SetPortraitToAsset then f:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Coin_01") end
local function panel(y,h)
 local box=CreateFrame("Frame",nil,f,"BackdropTemplate")
 box:SetPoint("TOPLEFT",11,-y)
 box:SetSize(670,h)
 B.ClassicUI.panel(box)
 return box
end
local function text(parent,x,y,w,h,font,align)
 local t=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
 t:SetPoint("TOPLEFT",x,-y)
 t:SetSize(w,h)
 t:SetJustifyH(align or "LEFT")
 return t
end
local function button(x,y,w,title,fn)
 local b=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
 b:SetPoint("TOPLEFT",x,-y)
 b:SetSize(w,26)
 b:SetText(title)
 b:SetScript("OnClick",fn)
 return b
end
local profile=text(f,68,31,600,34)
local status=text(f,22,579,648,29,"GameFontHighlightSmall","CENTER")
local mode,page,selected=1,1,nil
local modes={"Соло","2–3 игрока","5 игроков"}
local sizes={1,3,5}
local tabs={}
local composition=text(f,22,101,86,26,"GameFontNormal")
composition:SetText("Состав")
for i,label in ipairs(modes) do
 local tab=CreateFrame("Button","BogateyMode"..i,f)
 tabs[i]=tab
 tab:SetSize(113,28)
 tab:SetPoint("TOPLEFT",101+(i-1)*117,-100)
 tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 tab.mark=tab:CreateTexture(nil,"ARTWORK")
 tab.mark:SetPoint("LEFT",0,0)
 tab.mark:SetSize(19,19)
 tab.mark:SetTexture("Interface\\Buttons\\UI-RadioButton")
 tab.label=text(tab,21,0,92,28)
 tab.label:SetText(label)
 tab:SetScript("OnClick",function()
  mode,page,selected=i,1,nil
  B.refresh()
 end)
end
local scan=button(460,100,115,"Сканировать",B.scan)
local full=button(575,100,100,"Весь рынок",B.full)
function B.progress() status:SetText(B.message) end
local board=panel(136,257)
B.ClassicUI.header(board,5,24)
local summary=text(f,23,397,462,26,"GameFontNormal")
local pager=text(f,550,397,64,26,nil,"CENTER")
local prev=button(511,397,35,"<",function() page=page-1; B.refresh() end)
local nextPage=button(618,397,35,">",function() page=page+1; B.refresh() end)
local card=panel(430,112)
B.ClassicUI.header(card,5,26)
local badge=card:CreateTexture(nil,"ARTWORK")
badge:SetSize(42,42)
B.ClassicUI.slot(card,badge,42)
badge:SetPoint("TOPLEFT",15,-15)
local title=text(card,70,7,586,26,"GameFontNormal")
local tip=text(card,70,32,584,45)
local detail=text(card,70,77,584,24,"GameFontHighlightSmall")
local headers={}
local columns={{52,193,"Товар"},{251,148,"Где добыть"},{403,102,"Цена за шт."},{506,65,"Кол-во"},{572,99,"Запас"}}
for i,c in ipairs(columns) do
 headers[i]=text(board,c[1]-11,6,c[2],23,"GameFontNormalSmall",i>2 and "CENTER" or "LEFT")
end
local rows={}
for i=1,6 do
 local b=CreateFrame("Button","BogateyRow"..i,board)
 rows[i]=b
 b:SetPoint("TOPLEFT",6,-(30+(i-1)*37))
 b:SetSize(658,35)
 b.tint=bg(b,.1,.08,.05)
 b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 b.icon=b:CreateTexture(nil,"ARTWORK")
 b.icon:SetPoint("LEFT",3,0)
 b.icon:SetSize(28,28)
 B.ClassicUI.slot(b,b.icon,28)
 b.cells={}
 for k,c in ipairs(columns) do
  b.cells[k]=text(b,c[1]-17,0,c[2],35,k==5 and "GameFontHighlightSmall" or "GameFontHighlight",k>2 and "CENTER" or "LEFT")
 end
 b:SetScript("OnClick",function(self) selected=self.index; B.refresh() end)
end
local function money(c)
 if not c then return "—" end
 if c<0 then return "|cffff6655−|r"..money(-c) end
 if GetCoinTextureString then return GetCoinTextureString(c,12) end
 local g,s=math.floor(c/10000),math.floor(c/100)%100
 return (g>0 and g.."|cffffca52з|r " or "")..(s>0 and s.."|cffdde5efс|r " or "")..(c%100).."|cffe99761м|r"
end
B.money=money
local view,filter,minutes=2,1,30
local nav,choice={},nil
local left=14
for i,name in ipairs(B.views) do
 local w=({139,66,72,73,125,103,84})[i]
 local b=button(left,67,w,name,function()
  view,filter,page,selected=i,1,1,nil
  B.refresh()
 end)
 nav[i]=b
 left=left+w
end
B.nav=nav
local filters={[2]={"Все","Профессии","Без профессии"},[3]={"Все товары","Расходники","Дефицит"},[7]={"Сессии","Продажи"}}
local option=button(18,546,149,"",function()
 if view==1 then minutes=({[15]=30,[30]=60,[60]=120,[120]=15})[minutes]
 elseif filters[view] then filter=filter%#filters[view]+1 end
 page,selected=1,nil
 B.refresh()
end)
local fav=button(177,546,150,"В избранное",function()
 if not choice then return end
 local stars=B.char().stars
 stars[choice.id]=not stars[choice.id] or nil
 B.refresh()
end)
local map=button(338,546,140,"На карте",function() if choice and choice.r then B.map(choice.r) end end)
local start=button(489,546,183,"Начать фарм",function()
 if choice and choice.r and not B.char().active then
  B.begin(choice.r,sizes[mode]); f:Hide()
 end
end)
local search=CreateFrame("EditBox",nil,f,"SearchBoxTemplate")
search:SetSize(184,23)
search:SetPoint("TOPLEFT",256,-101)
search:SetAutoFocus(false)
local query=""
search:HookScript("OnTextChanged",function(self)
 query=self:GetText() or ""
 page,selected=1,nil
 B.refresh()
end)
local info=text(f,25,100,225,27,"GameFontNormal")
local empty=text(board,50,59,570,145,"GameFontNormal","CENTER")
local noData={[4]="Открой окно профессии и дождись списка изученных рецептов. Затем обнови цены у аукциониста.",
 [5]="Нужны четыре снимка рынка и скидка от 20% относительно прошлых цен. Сейчас подходящих лотов нет.",
 [6]="Выбери товар на другой вкладке и нажми «В избранное».",
 [7]="Заверши первую сессию фарма, чтобы увидеть статистику."}
local function icon(id)
 return id and id>0 and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
end
function B.refresh()
 if not f:IsShown() or not BogateyDB then return end
 local p=B.profile()
 profile:SetText("Ур. "..p.level.."   •   "..(#p.summary>0 and table.concat(p.summary,"   /   ") or "Навыки не обнаружены"))
 local list,last,neutral=B.build(view,sizes[mode],filter,minutes)
 for i,b in ipairs(nav) do
  b:SetText((i==view and "|cffffdf62" or "|cffe8dece")..B.views[i].."|r")
  if i==view then b:LockHighlight() else b:UnlockHighlight() end
 end
 composition:SetShown(view<=2)
 for i,tab in ipairs(tabs) do
  tab:SetShown(view<=2)
  tab.mark:SetTexCoord(i==mode and .25 or 0,i==mode and .5 or .25,0,1)
  tab.label:SetTextColor(1,i==mode and .82 or 1,i==mode and .22 or 1)
 end
 info:SetShown(view>2)
 search:SetShown(view>2)
 if view>2 and query~="" then
  local subset={}
  local lower=strlower or string.lower
  for _,x in ipairs(list) do
   if lower(x.name or ""):find(lower(query),1,true) or tostring(x.id)==query then table.insert(subset,x) end
  end
  list=subset
 end
 info:SetText("Найдено: "..#list.."   •   Сбор "..math.floor(B.fee()*100+.5).."%")
 scan:SetText(B.busy() and "Остановить" or "Сканировать")
 full:SetEnabled(B.isOpen() and not B.busy() or false)
 scan:SetEnabled(B.isOpen() or false)
 local labels=B.headers[view]
 if view==7 and filter==2 then labels={"Продано","Почта","Выплата","",""} end
 for i,t in ipairs(headers) do t:SetText(labels[i]) end
 option:SetShown(view==1 or filters[view]~=nil)
 option:SetText(view==1 and ("Время: "..minutes.." мин.") or filters[view] and filters[view][filter] or "")
 local hints={modes[mode].."   •   Личный прогноз за "..minutes.." мин. после замера от 5 мин.",
  modes[mode].."   •   "..#list.." мест. Сначала маршруты выбранного состава.",
  "Медиана прошлых снимков за неделю. Цены за штуку.",
  "Сначала рецепты с максимальной расчётной прибылью.",
  "Скидка от 20%. Цель — медиана предыдущих снимков.",
  "Личный список наблюдения", "Баланс и стоимость лута считаются отдельно."}
 summary:SetText(hints[view])
 local pages=math.max(1,math.ceil(#list/6))
 page=math.max(1,math.min(page,pages))
 pager:SetText(page.." / "..pages)
 prev:SetEnabled(page>1)
 nextPage:SetEnabled(page<pages)
 local first=(page-1)*6+1
 if not selected or selected<first or selected>first+5 or not list[selected] then selected=first end
 choice=list[selected]
 empty:SetText(not choice and (view==7 and filter==2 and "Открой почту с письмами об успешных продажах." or noData[view] or "Подходящих записей пока нет. Измени фильтр или обнови цены.") or "")
 for i,b in ipairs(rows) do
  b.index=first+i-1
  local x=list[b.index]
  b:SetShown(x~=nil)
  if x then
   b.id=x.id
   b.record=x
   if x==choice then b.tint:SetColorTexture(.40,.25,.07,1)
   else b.tint:SetColorTexture(.16,.12,.08,i%2==0 and .85 or .45) end
   b.icon:SetTexture(icon(x.id))
   for k,v in ipairs(x.cells) do b.cells[k]:SetText(v) end
  end
 end
 local r=choice and choice.r
 badge:SetTexture(icon(choice and choice.id))
 title:SetText(choice and choice.title or B.views[view])
 tip:SetText(choice and choice.tip or "")
 detail:SetText(choice and choice.detail or "")
 fav:SetShown(choice~=nil and view~=7)
 fav:SetText(choice and B.char().stars[choice.id] and "Убрать из списка" or "В избранное")
 map:SetShown(r~=nil and B.path(r)~=nil)
 start:SetShown(r~=nil)
 start:SetEnabled(not B.char().active)
 start:SetText(B.char().active and "Сессия идёт" or "Начать фарм")
 local hint=B.isOpen() and "Нажми «Сканировать», чтобы проверить цены." or "Для сканирования открой аукцион."
 if last then hint=(neutral and "Нейтральный" or "Фракционный").." аукцион   •   "..date("%d.%m %H:%M",last.at)..(last.partial and "   •   Неполные данные" or "").."   •   С ценой: "..(last.count or "—") end
 status:SetText(B.message or hint)
end
for _,b in ipairs(rows) do
 b:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  if view==7 then
   GameTooltip:SetText("Журнал",1,.82,.22)
   if self.record then GameTooltip:AddLine(self.record.tip,1,1,1,true) end
   GameTooltip:Show()
   return
  end
  GameTooltip:SetText(B.name(self.id),1,.82,.22)
  local sample=B.sample(self.id)
  if sample then GameTooltip:AddLine(sample,1,.8,.4) end
  if self.record and self.record.rate then GameTooltip:AddLine("За час на игрока: "..money(self.record.rate),1,1,1) end
  if view==4 and self.record then GameTooltip:AddLine(self.record.tip,1,1,1,true) end
  local h=B.history()
  for i=#h,math.max(1,#h-6),-1 do
   local row=h[i].items[self.id]
   if row then GameTooltip:AddLine(date("%d.%m %H:%M",h[i].at).."    "..money(row.price).."    "..row.qty.." шт.",1,1,1) end
  end
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local hud=CreateFrame("Frame","BogateyTracker",UIParent,"BackdropTemplate")
hud:SetSize(284,146)
hud:SetPoint("RIGHT",-40,60)
hud:SetClampedToScreen(true)
hud:SetMovable(true)
hud:EnableMouse(true)
hud:RegisterForDrag("LeftButton")
hud:SetScript("OnDragStart",hud.StartMoving)
hud:SetScript("OnDragStop",hud.StopMovingOrSizing)
B.ClassicUI.panel(hud)
hud:Hide()
local label=text(hud,12,8,260,23,"GameFontNormal")
local totals=text(hud,12,30,260,72)
local function control(x,caption,fn)
 local b=CreateFrame("Button",nil,hud,"UIPanelButtonTemplate")
 b:SetSize(126,25)
 b:SetPoint("TOPLEFT",x,-109)
 b:SetText(caption)
 b:SetScript("OnClick",fn)
 return b
end
local pause=control(12,"Пауза",B.togglePause)
control(146,"Завершить",B.stop)
function B.tick()
 local s=B.char().active
 hud:SetShown(s~=nil)
 if not s then return end
 local t=B.duration(s)
 local cash,value,missing=B.total(s)
 label:SetText(B.clock(t).."   "..s.zone)
 totals:SetText("Баланс   "..money(cash).."\nЛут   "..money(value).."   •   без цены "..missing.."\nВ час   "..money(t>=60 and math.floor((cash+value)*3600/t) or nil))
 pause:SetText(s.start and "Пауза" or "Продолжить")
end
local dt=0
hud:SetScript("OnUpdate",function(_,d) dt=dt+d; if dt>=1 then dt=0; B.tick() end end)
f:SetScript("OnShow",B.refresh)
SLASH_BOGATEY1="/bog"
SLASH_BOGATEY2="/bogatey"
SLASH_BOGATEY3="/богатей"
SlashCmdList.BOGATEY=function() f:SetShown(not f:IsShown()) end

B.ClassicUI.launcher({
 title="Богатей",command="/bog",icon="Interface\\Icons\\INV_Misc_Coin_01",
 degrees=210,key="coinAngle",db=function() return BogateyDB end,click=SlashCmdList.BOGATEY
})

-- Keep price history in the tooltip so the main list stays compact.
local chart=CreateFrame("Frame",nil,UIParent)
chart:SetFrameStrata("TOOLTIP")
chart:SetSize(228,54)
chart:SetPoint("TOPLEFT",GameTooltip,"BOTTOMLEFT",0,0)
bg(chart,.06,.04,.02)
chart:Hide()
local bars={}
for i=1,20 do
 local bar=chart:CreateTexture(nil,"ARTWORK")
 bar:SetPoint("BOTTOMLEFT",7+(i-1)*11,5)
 bar:SetColorTexture(.93,.68,.26,1)
 bars[i]=bar
end
for _,b in ipairs(rows) do
 b:HookScript("OnEnter",function(self)
  if view==7 then return end
  local h=B.history()
  local samples,peak={},1
  for i=math.max(1,#h-19),#h do
   local v=h[i].items[self.id]
   samples[#samples+1]=v and v.price or 0
   peak=math.max(peak,samples[#samples])
  end
  if #samples<2 or peak==1 then return end
  for i,bar in ipairs(bars) do
   local v=samples[i] or 0
   bar:SetSize(8,math.max(1,43*v/peak))
   bar:SetShown(v>0)
  end
  chart:Show()
 end)
 b:HookScript("OnLeave",function() chart:Hide() end)
end
f:HookScript("OnHide",function() chart:Hide() end)
