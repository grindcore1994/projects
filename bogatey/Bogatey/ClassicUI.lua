-- Bundled locally so every addon works alone, including without LibStub.
local addon,ns=...
local UI={}
ns.ClassicUI=UI

function UI.panel(p)
 p:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=15,
  insets={left=3,right=3,top=3,bottom=3}})
 p:SetBackdropColor(1,.93,.8,1)
 p:SetBackdropBorderColor(.85,.68,.39,1)
end

function UI.header(parent,top,height)
 local bg=parent:CreateTexture(nil,"BACKGROUND")
 bg:SetPoint("TOPLEFT",5,-top)
 bg:SetPoint("TOPRIGHT",-5,-top)
 bg:SetHeight(height)
 bg:SetColorTexture(.24,.16,.075,.86)
 local line=parent:CreateTexture(nil,"BORDER")
 line:SetPoint("TOPLEFT",bg,"BOTTOMLEFT",0,0)
 line:SetPoint("TOPRIGHT",bg,"BOTTOMRIGHT",0,0)
 line:SetHeight(1)
 line:SetColorTexture(.78,.57,.25,.68)
end

function UI.slot(parent,icon,size)
 icon:SetTexCoord(.07,.93,.07,.93)
 local rim=parent:CreateTexture(nil,"OVERLAY")
 rim:SetPoint("CENTER",icon,"CENTER")
 rim:SetSize(size*1.65,size*1.65)
 rim:SetTexture("Interface\\Buttons\\UI-Quickslot2")
 return rim
end

function UI.launcher(cfg)
 local b=CreateFrame("Button",addon.."MinimapButton",Minimap)
 b:SetSize(32,32)
 b:SetFrameLevel(Minimap:GetFrameLevel()+10)
 b:SetFrameStrata("MEDIUM")
 b:RegisterForClicks("LeftButtonUp")
 b:RegisterForDrag("LeftButton")
 b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
 local bg=b:CreateTexture(nil,"BACKGROUND")
 bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
 bg:SetSize(24,24)
 bg:SetPoint("CENTER",-1,1)
 local pic=b:CreateTexture(nil,"ARTWORK")
 pic:SetTexture(cfg.icon)
 pic:SetTexCoord(.08,.92,.08,.92)
 pic:SetSize(20,20)
 pic:SetPoint("CENTER",-1,1)
 local ring=b:CreateTexture(nil,"OVERLAY")
 ring:SetSize(54,54)
 ring:SetPoint("TOPLEFT")
 ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
 local function place(angle)
  local x,y=math.cos(angle),math.sin(angle)
  if GetMinimapShape and GetMinimapShape()=="SQUARE" then
   local m=math.max(math.abs(x),math.abs(y))
   x,y=x/m,y/m
  end
  b:ClearAllPoints()
  b:SetPoint("CENTER",Minimap,"CENTER",x*(Minimap:GetWidth()/2+5),y*(Minimap:GetHeight()/2+5))
 end
 local function restore()
  local db=cfg.db()
  local angle=db and db[cfg.key]
  place(type(angle)=="number" and angle or math.rad(cfg.degrees))
 end
 b:RegisterEvent("PLAYER_ENTERING_WORLD")
 b:RegisterEvent("UI_SCALE_CHANGED")
 b:SetScript("OnEvent",restore)
 b:SetScript("OnShow",restore)
 b:SetScript("OnClick",cfg.click)
 b:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_LEFT")
  GameTooltip:SetText(cfg.title.."   "..cfg.command,1,.82,0)
  GameTooltip:AddLine(cfg.hint or "ЛКМ — открыть или закрыть",1,1,1,true)
  if cfg.details then cfg.details(GameTooltip) end
  GameTooltip:AddLine("Перетащи вдоль края миникарты",.82,.78,.68)
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
 b:SetScript("OnDragStart",function(self)
  GameTooltip:Hide()
  self:SetScript("OnUpdate",function()
   local db=cfg.db()
   local mx,my=Minimap:GetCenter()
   if not db or not mx or not my then return end
   local x,y=GetCursorPosition()
   local scale=Minimap:GetEffectiveScale()
   local angle=math.atan2(y/scale-my,x/scale-mx)
   db[cfg.key]=angle
   place(angle)
  end)
 end)
 local function stop(self) self:SetScript("OnUpdate",nil) end
 b:SetScript("OnDragStop",stop)
 b:SetScript("OnHide",stop)
 restore()
 return b
end
