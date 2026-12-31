local _,S=...
local ui=S.ui
local label,button=ui.label,ui.button
local gold,light,muted,green,red="|cffffd100","|cfffff4d8","|cffcbbfa9","|cff80ff80","|cffff987d"
local list=ui.panel(12,101,584,475)
local info=ui.panel(598,101,382,475)
list:Hide(); info:Hide()
S.ClassicUI.header(list,5,30)
S.ClassicUI.header(info,5,39)
label(list,15,8,300,24,"GameFontNormalSmall"):SetText("Куда лететь по порядку")
label(list,330,8,100,24,"GameFontNormalSmall","RIGHT"):SetText("Репутация")
label(list,440,8,126,24,"GameFontNormalSmall","RIGHT"):SetText("Ячеек в сумках")
local ROWS,LINES=10,7
local page,pages,first,last=1,1,1,1
local selected,current,route
local lines={}

local function plural(n,one,few,many)
 local a,b=n%10,n%100
 return n.." "..(a==1 and b~=11 and one or a>=2 and a<=4 and (b<12 or b>14) and few or many)
end
local function quests(n) return plural(n,"задание","задания","заданий") end
local function where(o)
 return o.mail>0 and (o.bank>0 and "почта и банк" or "почта") or o.bank>0 and "банк" or o.need==0 and "сумки" or "нет"
end
-- Number of blanks and items to collect, by place.
local function toCollect(kits)
 local mail,bank=0,0
 for _,k in ipairs(kits) do
  for _,o in ipairs({k.base,k.item}) do
   if o.mail>0 then mail=mail+1 end
   if o.bank>0 then bank=bank+1 end
  end
 end
 local parts={}
 if mail>0 then parts[#parts+1]="на почте "..mail end
 if bank>0 then parts[#parts+1]="в банке "..bank end
 return #parts>0 and gold..table.concat(parts,", ").."|r" or green.."всё в сумках|r"
end

local function pager(parent,y,width,turn)
 local prev=button(parent,10,y,45,"<",function() turn(-1) end)
 local nxt=button(parent,width-55,y,45,">",function() turn(1) end)
 parent:EnableMouseWheel(true)
 parent:SetScript("OnMouseWheel",function(_,d) turn(d>0 and -1 or 1) end)
 return prev,nxt,label(parent,60,y-2,width-120,29,"GameFontHighlightSmall","CENTER")
end
local prev,nxt,count=pager(list,437,584,function(d)
 page=math.max(1,math.min(pages,page+d)); S.refresh()
end)
local prevLine,nextLine,lineCount=pager(info,356,382,function(d)
 first=math.max(1,math.min(last,first+d)); S.refresh()
end)
local empty=label(list,35,120,514,150,"GameFontHighlight","CENTER")
local rows={}
for i=1,ROWS do
 local b=CreateFrame("Button",nil,list)
 rows[i]=b
 b:SetPoint("TOPLEFT",8,-36-(i-1)*39.5)
 b:SetSize(568,39)
 b.bg=ui.paint(b,.1,.1,.1)
 b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 b.title=label(b,12,1,330,19)
 b.title:SetWordWrap(false)
 b.sub=label(b,12,19,330,17,"GameFontHighlightSmall")
 b.sub:SetWordWrap(false)
 b.rep=label(b,345,0,77,39,"GameFontNormal","RIGHT")
 b.slots=label(b,440,0,116,39,"GameFontHighlight","RIGHT")
 b:SetScript("OnClick",function(self) selected=self.key; first=1; S.refresh() end)
end
local title=label(info,15,6,350,38,"GameFontNormalLarge")
local meta=label(info,15,47,350,34,"GameFontHighlightSmall")
for i=1,LINES do
 local b=CreateFrame("Button",nil,info)
 lines[i]=b
 b:SetSize(362,38)
 b:SetPoint("TOPLEFT",10,-83-(i-1)*39)
 ui.paint(b,.16,.12,.08,i%2==0 and .85 or .45)
 ui.icon(b,134400,27)
 b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
 b.title=label(b,40,1,214,19)
 b.title:SetWordWrap(false)
 b.sub=label(b,40,19,214,17,"GameFontHighlightSmall")
 b.sub:SetWordWrap(false)
 b.state=label(b,256,1,99,36,"GameFontHighlightSmall","RIGHT")
 b:SetScript("OnClick",function(self)
  local p=self.kit.place
  S.notice=S.waypoint(p) and ("Метка на карте   •   "..S.zoneName(p.map)..", "..p.npc) or "Игра не дала поставить метку на этой карте."
  S.progress()
 end)
 b:SetScript("OnEnter",function(self)
  local k=self.kit
  GameTooltip:SetOwner(self,"ANCHOR_LEFT")
  GameTooltip:SetText(S.watch[k.r.id],1,.82,.22,true)
  GameTooltip:AddLine(S.zoneName(k.place.map)..", "..k.place.npc..("   %.1f, %.1f"):format(k.place.x,k.place.y),1,1,1,true)
  GameTooltip:AddLine("Бланк — "..where(k.base),.87,.78,.62)
  GameTooltip:AddLine(S.watch[k.item.id].." × "..k.item.qty.." — "..where(k.item),.87,.78,.62,true)
  GameTooltip:AddLine("Нажми, чтобы поставить метку на карте.",.5,1,.6)
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local note=label(info,16,388,350,42,"GameFontHighlightSmall")
local pin=button(info,16,436,350,"",function()
 if not (current and current.map) then return end
 local db=SnabCharacterDB
 db.routeStart=route.pinned~=current.map and current.map or nil
 page=1
 S.refresh()
end)
ui.hint(pin,"Первая остановка","Поставить эту локацию в начало маршрута. Остальные выстроятся от неё, ближайшие первыми.")
-- One button for the mailbox and the bank, whichever is open.
local grab=button(info,16,436,350,"",function()
 if S.collecting() or S.sorting() then S.stopCollecting(); S.stopSorting(); S.refresh()
 elseif S.bankReady() then S.sort(route)
 else S.collect(route.trips[1]) end
end)
ui.hint(grab,"Вещи первой ходки","У почты заберёт бланки и товары этой ходки. У банка положит в него вещи для следующих ходок и достанет нужное сейчас. Остальное не тронет.")
local function drawGrab(trip)
 local busy=S.collecting() or S.sorting()
 local parts,noSpace=S.collectable(trip)
 local out,take,skipped=S.sortable(route)
 local mail,moves=#parts+noSpace>0,#out+#take
 local text,on
 if busy then text,on="Остановить   •   "..busy,true
 elseif S.bankReady() then
  local what={}
  if #take>0 then what[#what+1]="взять "..#take end
  if #out>0 then what[#what+1]="убрать "..#out end
  on=moves>0
  text=on and "Разложить   •   "..table.concat(what,", ") or skipped>0 and "Разложить: в сумках нет места" or "Сумки уже разложены"
 elseif S.bankOpen and moves>0 then text="В банке нет доступных вкладок"
 elseif S.mailReady() and mail then
  local upper=S.blocking(parts)
  on=#parts>0
  text=#upper>0 and "Забрать верхние для банка   •   "..#upper or on and "Забрать с почты   •   "..#parts or
   #out>0 and "Нет места: сначала разложи вещи в банке" or "Забрать с почты: нет места"
 elseif mail and moves>0 then text="Открой почту или банк"
 elseif mail then text="Забрать с почты: открой ящик"
 elseif moves>0 then text="Разложить вещи: открой банк"
 else return end
 grab:SetText(text)
 grab:SetEnabled(on and true or false)
 grab:Show()
end

-- Slots the player has to free. Writs for later trips do not count, the bank takes them.
local function shortage()
 return math.max(0,route.lack-(select(4,S.sortable(route))))
end

-- One flat list: a heading per trip, its zones, then incomplete sets.
local function build()
 local flat={}
 for i,trip in ipairs(route.trips) do
  flat[#flat+1]={key="trip"..i,index=i,trip=trip,kits=trip.kits,rep=trip.rep,slots=trip.slots}
  for _,z in ipairs(trip.zones) do
   flat[#flat+1]={key=i.."/"..z.map,index=i,map=z.map,kits=z.kits,rep=z.rep,slots=z.slots}
  end
 end
 if #route.partial>0 then flat[#flat+1]={key="partial",partial=true,kits=route.partial} end
 return flat
end
-- The first trip lists what to collect, then what has to leave the bags.
local function detail(x)
 if x.index~=1 or not x.trip then return x.kits end
 local out={}
 for _,k in ipairs(x.kits) do if k.fetch>0 then out[#out+1]=k end end
 if route.lack>0 then
  for i,trip in ipairs(route.trips) do
   if i>1 then
    for _,k in ipairs(trip.kits) do if k.fetch<k.slots then out[#out+1]=k end end
   end
  end
  for _,k in ipairs(route.partial) do
   if k.base.need==0 and (S.bags[k.base.id] or S.bags[k.item.id]) then out[#out+1]=k end
  end
 end
 for _,k in ipairs(x.kits) do if k.fetch==0 then out[#out+1]=k end end
 return out
end
local function state(x,k)
 if x.partial then return red..k.missing.."|r" end
 if x.index==1 and k.trip~=1 then return red.."Убери\nв банк|r" end
 if k.fetch==0 then return green.."В сумках|r" end
 local a,b=where(k.base),where(k.item)
 if a==b then return gold.."Забрать\n"..a.."|r" end
 return muted.."бланк |r"..(S.away(k.base) and gold or green)..a.."|r\n"..muted.."товар |r"..(S.away(k.item) and gold or green)..b.."|r"
end
local function drawInfo(x)
 for _,b in ipairs(lines) do b:Hide() end
 for _,l in ipairs({title,meta,note,lineCount}) do l:SetText("") end
 pin:Hide(); grab:Hide(); prevLine:Hide(); nextLine:Hide()
 if not x then return end
 local data=detail(x)
 last=math.max(1,math.ceil(#data/LINES))
 first=math.min(first,last)
 for i,b in ipairs(lines) do
  local k=data[(first-1)*LINES+i]
  b.kit=k
  if k then
   local place=k.place
   b.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(k.item.id) or 134400)
   b.title:SetText(light..k.r.name.."|r")
   b.sub:SetText(muted..(x.map and place.npc..("   %.1f, %.1f"):format(place.x,place.y) or S.zoneName(place.map)).."|r")
   b.state:SetText(state(x,k))
   b:Show()
  end
 end
 if last>1 then
  prevLine:Show(); nextLine:Show()
  prevLine:SetEnabled(first>1); nextLine:SetEnabled(first<last)
  lineCount:SetText("Страница "..first.." из "..last)
 end
 if x.partial then
  title:SetText("Не хватает предметов")
  meta:SetText(muted.."Есть только бланк или только товар. В маршрут эти задания не входят, докупить их можно через «План заданий».|r")
 elseif x.map then
  title:SetText(S.zoneName(x.map))
  meta:SetText(quests(#x.kits).."   •   "..green.."+"..x.rep.." репутации|r\n"..toCollect(x.kits))
  note:SetText(muted.."Нажми на задание, чтобы поставить метку на карте. Бланки применяй уже на месте, чтобы не занимать журнал.|r")
  pin:SetText(route.pinned==x.map and "Вернуть обычный порядок" or "Начать с этой локации")
  pin:Show()
 else
  title:SetText("Ходка "..x.index)
  meta:SetText(quests(#x.kits).."   •   "..green.."+"..x.rep.." репутации|r\n"..toCollect(x.kits))
  if x.index==1 then drawGrab(x.trip) end
  if x.index>1 then
   note:SetText(muted.."Пока оставь на почте или в банке. Почта открывается у любого ящика, поэтому за этой партией не обязательно возвращаться.|r")
  elseif shortage()>0 then
   note:SetText(red.."Не хватает места: освободи ещё "..plural(shortage(),"ячейку","ячейки","ячеек")..".|r\n"..muted.."Свободно "..S.free..", забрать нужно "..x.trip.fetch..".|r")
  elseif route.lack>0 then
   note:SetText(gold.."Место занято вещами для следующих ходок. Кнопка у банка поменяет их на нужные.|r")
  else
   note:SetText((x.trip.fetch>0 and gold.."Забери отмеченное и вылетай.|r" or green.."Всё собрано, можно вылетать.|r").."\n"..muted.."Свободно ячеек "..S.free..", займёшь ещё "..x.trip.fetch..".|r")
  end
 end
end

function S.showRoute(on)
 if not on then list:Hide(); info:Hide(); return end
 list:Show(); info:Show()
 route=S.route()
 local data=build()
 current=nil
 for _,x in ipairs(data) do if x.key==selected then current=x end end
 current=current or data[1]
 selected=current and current.key
 pages=math.max(1,math.ceil(#data/ROWS))
 page=math.min(page,pages)
 for i,b in ipairs(rows) do
  local x=data[(page-1)*ROWS+i]
  if not x then b:Hide() else
   b:Show()
   b.key=x.key
   if x==current then b.bg:SetColorTexture(.40,.25,.07,1)
   elseif x.map then b.bg:SetColorTexture(.16,.12,.08,i%2==0 and .85 or .45)
   else b.bg:SetColorTexture(.24,.17,.08,.95) end
   if x.partial then
    b.title:SetText(red.."Не хватает предметов|r")
    b.sub:SetText(muted..quests(#x.kits).." без бланка или товара|r")
    b.rep:SetText(""); b.slots:SetText("")
   else
    b.title:SetText(x.map and "    "..light..S.zoneName(x.map).."|r"..(route.pinned==x.map and gold.."   •   первая|r" or "") or
     gold.."Ходка "..x.index.."|r"..(x.index==1 and "   •   взять сейчас" or ""))
    b.sub:SetText((x.map and "    " or "")..quests(#x.kits).."   •   "..toCollect(x.kits)..
     (x.trip and x.index==1 and route.lack>0 and (shortage()>0 and red.."   •   освободи "..plural(shortage(),"ячейку","ячейки","ячеек") or gold.."   •   разложи в банке").."|r" or ""))
    b.rep:SetText("+"..x.rep)
    b.slots:SetText(x.map and x.slots or x.slots.." из "..route.room)
   end
  end
 end
 empty:SetText(#data>0 and "" or "Нет заданий, для которых есть и бланк, и товар.\n\nЕсли они лежат на почте или в банке, открой почтовый ящик и банк. Аддон запомнит, что там есть.")
 if pages>1 then prev:Show(); nxt:Show() else prev:Hide(); nxt:Hide() end
 prev:SetEnabled(page>1); nxt:SetEnabled(page<pages)
 count:SetText(route.kits>0 and ("Готово к сдаче "..quests(route.kits).."   •   +"..route.rep.." репутации"..(pages>1 and "\nСтраница "..page.." из "..pages or "")) or "")
 drawInfo(current)
end

local function ago(at)
 local m=math.max(0,math.floor((time()-at)/60))
 if m<60 then return m.." мин. назад" end
 if m<2880 then return math.floor(m/60).." ч. назад" end
 return math.floor(m/1440).." дн. назад"
end
function S.routeStatus()
 local inbox,bank=SnabCharacterDB.inbox,SnabCharacterDB.bank
 local text=(inbox.at and "Почта проверена "..ago(inbox.at) or red.."Почта не проверена, открой ящик|r").."   •   "..
  (bank.at and "Банк проверен "..ago(bank.at) or red.."Банк не проверен, открой его|r")
 if (inbox.hidden or 0)>0 then
  text=text.."   •   "..gold.."Ещё "..plural(inbox.hidden,"письмо","письма","писем").." не видно, сначала разбери верхние|r"
 end
 return text
end

-- Marks in the game's own mailbox: letters for the first trip get a tick.
local marks,hooked={}
local function markInbox()
 -- The mail window may load after this addon.
 if not hooked and type(InboxFrame_Update)=="function" then
  hooked=true
  hooksecurefunc("InboxFrame_Update",S.markInbox)
 end
 if not (InboxFrame and InboxFrame:IsShown() and S.mailOpen) then return end
 local take
 for i=1,INBOXITEMS_TO_DISPLAY or 7 do
  local b=_G["MailItem"..i.."Button"]
  if b then
   local index=((InboxFrame.pageNum or 1)-1)*(INBOXITEMS_TO_DISPLAY or 7)+i
   local found=false
   for j=1,ATTACHMENTS_MAX_RECEIVE or 16 do
    local link=GetInboxItemLink(index,j)
    local id=link and tonumber(link:match("item:(%d+)"))
    if id and S.watch[id] then
     if not take then
      take={}
      local trip=S.route().trips[1]
      for _,k in ipairs(trip and trip.kits or {}) do
       if S.away(k.base) then take[k.base.id]=true end
       if S.away(k.item) then take[k.item.id]=true end
      end
     end
     found=found or take[id]
    end
   end
   if found and not marks[i] then
    marks[i]=b:CreateTexture(nil,"OVERLAY",nil,7)
    marks[i]:SetSize(20,20)
    marks[i]:SetPoint("TOPRIGHT",6,6)
    marks[i]:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
   end
   if marks[i] then marks[i]:SetShown(found and true or false) end
  end
 end
end
S.markInbox=markInbox

-- Item tooltips in the bags, bank and mailbox.
function S.routeTip(t,id)
 local r=S.writOf(id)
 if not r or S.done[r.quest] then return end
 local p=S.places[r.quest]
 t:AddLine("Сдать   "..S.zoneName(p.map)..", "..p.npc..(" (%.1f, %.1f)"):format(p.x,p.y),1,.82,.4,true)
 local trip=S.tripOf(r)
 if trip==1 then t:AddLine("Ходка 1   •   Бери с собой сейчас",.5,1,.6)
 elseif trip then t:AddLine("Ходка "..trip.."   •   Пока оставь на почте или в банке",1,.6,.5) end
end
