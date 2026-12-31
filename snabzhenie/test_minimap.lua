StaticPopupDialogs={}
vendorPath=vendorPath or "/Applications/World of Warcraft/_forever_/Interface/AddOns/ForeverVendorSniper"
local frames,handlers={},{}
local methods={}
local noop=function() end
local function obj()
 return setmetatable({scripts={},shown=true},{__index=function(_,k) return methods[k] or noop end})
end
function CreateFrame(kind,name)
 local f=obj()
 if name then frames[name]=f end
 return f
end
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
function methods:GetFrameLevel() return 1 end
function methods:GetWidth() return 140 end
function methods:GetHeight() return 140 end
function methods:GetCenter() return 100,100 end
function methods:GetEffectiveScale() return .5 end
function methods:SetPoint(anchor,p,other,x,y) self.x,self.y=x,y end
function methods:RegisterEvent(e) handlers[e]=self end
methods.CreateTexture=obj
methods.CreateFontString=obj
UIParent,Minimap,GameTooltip=obj(),obj(),obj()
UISpecialFrames,SlashCmdList={},{}
function GetBuildInfo() return "1.60.1","71542" end
function GetCursorPosition() return 50,87 end
function GetCoinTextureString(c) return tostring(c) end
C_AuctionHouse={}
C_Timer={After=noop}
local saved,all={},{}
local function load(name,dir,file,namespace)
 assert(loadfile(dir.."/"..file..".lua"))(name,namespace)
end
for _,cfg in ipairs({{"Bogatey","../PIPELINE/Bogatey",210},{"Snabzhenie","Snabzhenie",145},{"ForeverVendorSniper",assert(vendorPath),250}}) do
 local name,path,deg=unpack(cfg)
 local ns={}
 load(name,path,"ClassicUI",ns)
 if name=="ForeverVendorSniper" then
  load(name,path,name,ns)
  local main=handlers.ADDON_LOADED
  main.scripts.OnEvent(main,"ADDON_LOADED",name)
  assert(FVS_DB and FVS_Profit)
  local b=frames[name.."MinimapButton"]
  b.scripts.OnClick()
  assert(frames.ForeverVendorSniperSummary:IsShown())
  b.scripts.OnClick()
  assert(not frames.ForeverVendorSniperSummary:IsShown())
  local called=0
  SlashCmdList.FOREVERVENDORSNIPER=function(msg) assert(msg=="");called=called+1 end
  main.scripts.OnEvent(main,"AUCTION_HOUSE_SHOW")
  b.scripts.OnClick()
  assert(called==1)
  saved[name]=FVS_DB
 else
  saved[name]={}
  ns.ClassicUI.launcher({db=function()return saved[name] end,key="minimapAngle",click=noop,icon="icon",title=name,command="/test",degrees=deg})
 end
 local b=frames[name.."MinimapButton"]
 local c=b.scripts
 assert(math.abs(b.x-75*math.cos(math.rad(deg)))<.001)
 for _,p in ipairs(all) do assert((p[1]-b.x)^2+(p[2]-b.y)^2>32^2) end
 all[#all+1]={b.x,b.y}
 c.OnEnter(b);c.OnLeave(b);c.OnDragStart(b);c.OnUpdate(b);c.OnDragStop(b)
 assert(saved[name].minimapAngle and not c.OnUpdate and math.abs(b.y-75)<.001)
 b.y=0;c.OnEvent(b,"UI_SCALE_CHANGED");assert(math.abs(b.y-75)<.001)
 c.OnDragStart(b);c.OnHide(b);assert(not c.OnUpdate)
end
print("OK: 3 distinct launchers, drag, restore, vendor summary and scanner tab action")
