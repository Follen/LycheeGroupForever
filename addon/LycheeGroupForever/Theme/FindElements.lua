local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local main=A.ElementDefaults.main
local function Map(base,extra)
 local result={};for name,kind in pairs(base) do result[name]=kind end
 for name,kind in pairs(extra or {}) do result[name]=kind end;return result
end
local kinds={
 box={root="box"},panel={root="box",surface="surface"},text={root="text"},texture={root="texture"},
 button={root="roundedBox",label="text",surface="surface",fill="surface",hover="surface"},
 number={root="box",surface="surface",fill="surface",outline="surface",focus="surface",inner="surface",box="text",input="text",placeholder="text"},
 list={root="box",clip="box",canvas="box",slider="box",["slider/thumb"]="texture",indicator="box",["indicator/fill"]="surface"},
 row={root="box",title="text",label="text",meta="text",surface="surface",alternate="surface",hover="surface",selected="surface",mark="texture",noteDot="texture"},
 search={root="box",surface="surface",hover="surface",focus="surface",icon="texture"},
 selection={root="box",surface="surface",fill="surface"},
}
kinds.iconButton=Map(kinds.button,{icon="texture"})
kinds.ownIconButton=Map(kinds.button,{icon="texture",elementIcon="texture"})
kinds.choice=Map(kinds.button,{focus="surface",focusInner="surface",["arrows/1"]="texture",["arrows/2"]="texture"})
kinds.notice={root="box",surface="surface",fill="surface",text="text",close="roundedBox",["close/icon"]="texture",["close/label"]="text",["close/fill"]="surface",["close/hover"]="surface"}
kinds.category=Map(kinds.row,{symbol="texture",chevron="texture"})
kinds.activity=Map(kinds.row,{icon="texture",multiSelect="box",["multiSelect/fill"]="surface",["multiSelect/mark"]="shape",["multiSelect/mark/strokes/1"]="texture",["multiSelect/mark/strokes/2"]="texture"})
local members={icon="texture",leaderIcon="texture",leader="text",count="text",membersButton="roundedBox",["membersButton/label"]="text",["membersButton/fill"]="surface",["membersButton/hover"]="surface",roster="box",tooltipArea="box"}
for index=1,5 do
 members["roster/slots/"..index.."/icon"]="texture"
 members["roster/slots/"..index.."/role"]="texture"
end
for index=1,3 do
 members["roster/counts/"..index.."/icon"]="texture"
 members["roster/counts/"..index.."/text"]="text"
end
kinds.result=Map(Map(kinds.row,members),{activity="text",level="text",comment="text",members="text",age="text",marks="box"})
local function Header(columns)
 local slots={root="box"}
 for key in columns:gmatch("%S+") do
  slots["columns:"..key]="text";slots["columnButton:"..key]="box";slots["columnHandle:"..key]="box";slots["columnLine:"..key]="texture"
 end
 return slots
end
kinds.resultsHeader=Header("activity leader members level comment age")
local function Add(kind,names,template)
 for name in names:gmatch("%S+") do main["find."..name]={scope="find",slotKinds=kinds[kind],template=template or nil} end
end
Add("box","frame rail main quickFilters emptyPanel importantFilters filterViewport filterBody filterFooter")
Add("panel","surface filterPanel picker difficultySurface")
Add("list","categories results activities")
Add("button","filterToggle start sidebarToggle quickLogic quickIdentity clearFilters filterDone pickerConfirm")
Add("ownIconButton","searchClear")
Add("ownIconButton","quickRole",true)
Add("iconButton","refresh filterClose pickerClose")
Add("choice","roleChoice socialChoice tierChoice")
Add("number","filterField",true)
Add("box","filterRange",true)
Add("button","difficulty",true)
Add("text","searchHint context resultCount emptyText emptyHelp filterTitle filterStatus filterRolesLabel filterRangeTitle filterRangeHint membersLabel roleLabel filterError picker.title searchInput")
Add("texture","searchIcon filterChevron sidebarIcon quickIdentityIcon quickIdentityFunnel busyIcon")
Add("search","search")
Add("category","category",true)
Add("activity","activity",true)
Add("result","result",true)
main["find.result"].base={root={height="findResultRowHeight"},alternate={color="rowAlternate",radius="findResultRowRadius"}}
main["find.result"].states={hover={hover={color="rowHover",radius="findResultRowRadius",shown=true}}}
Add("resultsHeader","resultsHeader")
Add("selection","difficultySelection")
Add("notice","limitNotice")
main["find.filterScrim"]={scope="find",slotKinds={root="box",fill="texture"}}
main["find.filterScrollBar"]={scope="find",slotKinds={root="box",thumb="texture"}}
