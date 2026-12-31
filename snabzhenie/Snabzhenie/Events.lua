local _,S=...
local f=CreateFrame("Frame")
local queued
local function update()
 if queued then return end
 queued=true
 C_Timer.After(.2,function()
  queued=nil
  S.sync()
  S.inventory()
  S.markStart()
  S.refresh()
  S.markInbox()
 end)
end
S.changed=update
local function toggle()
 if S.window:IsShown() then S.window:Hide() else S.window:Show() end
end
SLASH_SNABZHENIE1="/snab"
SLASH_SNABZHENIE2="/снаб"
SlashCmdList.SNABZHENIE=function(msg)
 if msg=="resetmail" and SnabCharacterDB then
  S.stopBulk()
  S.mail={}; SnabCharacterDB.mail=S.mail
  S.notice="Отметки ожидаемых покупок очищены."
  S.refresh()
 else toggle() end
end
S.ClassicUI.launcher({
 title="Снабженец",command="/snab",icon="Interface\\Icons\\INV_Crate_07",
 degrees=145,key="angle",db=function() return SnabCharacterDB end,click=toggle,
 details=function(t)
  t:AddLine("Сдано заданий: "..(S.finished or 0).."/150",.5,1,.75)
 end
})

local function tip(t,data)
 if not SnabCharacterDB or t~=GameTooltip then return end
 local id=data and data.id
 if issecretvalue and issecretvalue(id) then return end
 if not id then
  local _,link,item=t:GetItem()
  if issecretvalue and (issecretvalue(item) or issecretvalue(link)) then return end
  id=item or (link and tonumber(link:match("item:(%d+)")))
 end
 if type(id)~="number" then return end
 local package=S.packageHint(id)
 if package then t:AddLine("Снабженец   •   "..package,1,.82,.4,true); return end
 local r=S.byID[id]
 if not r then return S.routeTip(t,id) end
 local x=S.evaluate(r)
 if x.done then
  t:AddLine("Снабженец   •   Уже сдано этим персонажем",.46,1,.73)
  return
 end
 t:AddLine(r.quest and ("Снабженец   •   +"..r.rep.." репутации   •   Кошель до "..S.money(r.coin))
  or ("Снабженец   •   +"..r.favor.." обяз.   •   "..S.money(r.coin)),1,.81,.45)
 if x.best.cost or r.quest then
  t:AddLine(S.watch[x.best.id].." × "..x.best.qty.."   •   Докупить "..x.best.need,.8,.93,1,true)
 end
 if x.cost then t:AddLine("Расходы на покупку   "..S.money(x.cost),.55,1,.77) end
 S.routeTip(t,id)
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
 TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,tip)
elseif GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetItem") then
 GameTooltip:HookScript("OnTooltipSetItem",tip)
end

for _,e in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","BAG_UPDATE_DELAYED","QUEST_LOG_UPDATE",
 "QUEST_TURNED_IN","PLAYER_LEVEL_UP","CURRENCY_DISPLAY_UPDATE","UPDATE_FACTION",
 "AUCTION_HOUSE_PURCHASE_COMPLETED","COMMODITY_PURCHASE_SUCCEEDED","COMMODITY_PURCHASE_FAILED",
 "COMMODITY_PRICE_UPDATED","COMMODITY_PRICE_UNAVAILABLE","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
 "AUCTION_HOUSE_BROWSE_RESULTS_ADDED","COMMODITY_SEARCH_RESULTS_UPDATED","ITEM_SEARCH_RESULTS_UPDATED"}) do
 f:RegisterEvent(e)
end
for _,e in ipairs({"COMMODITY_PURCHASED","ITEM_SEARCH_RESULTS_ADDED","MAIL_SHOW","MAIL_INBOX_UPDATE","MAIL_CLOSED","MAIL_FAILED",
 "BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED"}) do
 if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then pcall(f.RegisterEvent,f,e) end
end
f:SetScript("OnEvent",function(_,event,arg,qty)
 if event=="PLAYER_LOGIN" then
  SnabMarketDB=SnabMarketDB or {}
  SnabCharacterDB=SnabCharacterDB or {}
  SnabCharacterDB.done=SnabCharacterDB.done or {}
  SnabCharacterDB.mail=SnabCharacterDB.mail or {}
  S.mail=SnabCharacterDB.mail
  S.useBags=SnabCharacterDB.useBags~=false
  S.loadStock()
  S.sync()
  S.inventory()
  S.loadMarket()
  return
 end
 if not SnabCharacterDB then return end
 if S.stockEvent(event) then update() end
 S.trackPurchase(event,arg,qty)
 S.bulkEvent(event,arg,qty)
 if event=="QUEST_TURNED_IN" then
  if S.quests[arg] then
   SnabCharacterDB.done[arg]=true
   S.releaseOrder()
   S.sync()
   S.refresh()
  end
  update()
 elseif event=="BAG_UPDATE_DELAYED" or event=="QUEST_LOG_UPDATE" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_LEVEL_UP" then
  update()
 elseif event=="CURRENCY_DISPLAY_UPDATE" or event=="UPDATE_FACTION" then
  S.refresh()
 else S.auctionEvent(event,arg) end
end)
