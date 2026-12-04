local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local API=A.API.Floating
A.Adapters=A.Adapters or {}
local B={};A.Adapters.DataBroker=B
local BROKER_NAME="LycheeGroupForever"
local events=CreateFrame("Frame")
local watched=setmetatable({},{__mode="k"})
local function Name() return API:GetSummary().text end
local function Click(_,button)
 if button=="LeftButton" then API:Toggle()
 elseif button=="RightButton" then API:Open("settings") end
end
local function Enter(frame)
 if not watched[frame] then
  watched[frame]=true
  frame:HookScript("OnHide",function(hidden)
   API:HidePopup(hidden,true)
  end)
 end
 API:ShowPopup(frame,frame)
end
local function Leave(frame)
 API:HidePopup(frame)
end
function B:Sync(status)
 local text=status.text
 self.object.text=type(text)=="string" and text~="" and text or Name()
end
function B:Initialize()
 events:UnregisterEvent("PLAYER_LOGIN")
 if self.object then events:UnregisterEvent("ADDON_LOADED");return true end
 local ldb=_G.LibStub and _G.LibStub:GetLibrary("LibDataBroker-1.1",true)
 if not ldb then
  events:RegisterEvent("ADDON_LOADED")
  return false
 end
 self.object=ldb:GetDataObjectByName(BROKER_NAME) or ldb:NewDataObject(BROKER_NAME,{
  type="data source",icon=A.Media("lychee-logo.tga"),text=Name(),OnClick=Click,OnEnter=Enter,OnLeave=Leave,
 })
 self.object.type="data source";self.object.icon=A.Media("lychee-logo.tga")
 self.object.iconCoords={20/128,106/128,19/128,105/128}
 self.object.OnClick,self.object.OnEnter,self.object.OnLeave=Click,Enter,Leave
 self.object.OnTooltipShow=nil
 events:UnregisterEvent("ADDON_LOADED")
 self.unsubscribe=API:Subscribe(function(status) B:Sync(status) end)
 return true
end
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function() B:Initialize() end)
