-- Stand-in for the parts of the game and of UE4SS that the mod uses.
-- The shop, the refresh functions and the loot popup follow the rules of the game's own blueprints.
local clock = 0
local COST = {
  LVL_Drill={5,30,100,300,600,1500}, LVL_Inventory={6,30,100,300,600,1500}, LVL_Battery={6,30,100,300,600,1500},
  LVL_Jetpack={6,30,100,300,600,1500} }
local REF = {LVL_Drill="RefreshDrill",LVL_Inventory="RefreshInv",LVL_Battery="RefreshBattery",LVL_Jetpack="RefreshJetpack"}
local BAT = {[0]=100,200,400,800,1600,3000,5000}
local DRILL = {[0]=-1500,-1500,-1500,-3000,-5000,-8000,-10000}
local function obj(t) t = t or {}; t.IsValid = function() return true end; return t end
G = {z = 0}
function new_player()
  if G.p then G.p.IsValid = function() return false end end
  local p = obj{ Money=0,KeyAmount=0,KeyUsed=0,DynamiteAmount=0,LampAmount=0,CurBatteryLevel=100,MaxBatteryCapacity=100,CurHealth=100,MaxHealth=100,
    UIUpgradesOpen=false, MaxDiggingDepth=-1500, RefHUDMain=obj(), ["CrateOpened?"]=false, ["CrateUIOpen?"]=false }
  for k in pairs(COST) do p[k]=0 end
  for _,o in ipairs{"Stone","Coal","Iron","Copper","Silver","Gold","Platinum","Diamond"} do p["1st"..o]=false end
  local W={LVL_Drill={"Enb_Drill","TextBlock_DrillMoney","TextBlock_DescDrill"},LVL_Inventory={"Enb_Inv","TextBlock_InventoryMoney","TextBlock_DescInv"},LVL_Battery={"Enb_Bat","TextBlock_BatteryMoney","TextBlock_DescBattery"},LVL_Jetpack={"Enb_Jetpack","TextBlock_JetpackMoney","TextBlock_DescJetpack"}}
  local function widget() return obj{vis=4,SetText=function(w,t) w.t=t end,SetVisibility=function(w,v) w.vis=v end} end
  local ui=obj{W=W,price={}}
  for k,n in pairs(W) do
    local box=obj{kids={}}; box.GetChildrenCount=function() return #box.kids end; box.GetChildAt=function(_,c) return box.kids[c+1] end
    box.AddChildToHorizontalBox=function(_,w) box.kids[#box.kids+1]=w end
    ui[n[2]]=widget(); ui[n[3]]=widget();
    local desc,spacer,btn=ui[n[3]],widget(),widget()
    local function sl(v) return {Size={Value=v,SizeRule=1},Padding={Left=0,Top=0,Right=0,Bottom=0},HorizontalAlignment=2,VerticalAlignment=2} end
    btn.Slot,desc.Slot,spacer.Slot=sl(.3),sl(.5),sl(.05); btn.id="button"; desc.id="desc"; spacer.id="spacer"; desc.Font={Size=14}
    local r=obj{kids={btn,desc,spacer}}; ui[n[3]].GetParent=function() return r end; ui[k.."_row"]=r
    r.GetChildIndex=function(_,w) for i,x in ipairs(r.kids) do if x==w then return i-1 end end return -1 end
    r.GetChildrenCount=function() return #r.kids end; r.GetChildAt=function(_,c) return r.kids[c+1] end
    r.RemoveChild=function(_,w) for i,x in ipairs(r.kids) do if x==w then table.remove(r.kids,i) return end end error("not a child") end
    r.AddChildToHorizontalBox=function(_,w) r.kids[#r.kids+1]=w; return obj{SetSize=function(x,v) w.size=v.Value end,SetPadding=function() end,SetHorizontalAlignment=function() end,SetVerticalAlignment=function() end} end
    ui[n[2]].GetParent=function() return box end; box.kids={ui[n[2]],widget()}; ui[n[1]]=false
  end
  ui.RefreshBuyable=function() end
  ui.RefreshUpgradesUI=function() for k,c in pairs(COST) do local n=W[k]; local x=c[p[k]+1]; ui.price[k]=x or false; ui[n[2]].t=x or ""; ui[n[3]].t=x and "stats" or "Fully Upgraded!"; ui[n[1]]= x and p.Money>=x or false end end
  p.RefUpgradesUI=ui
  p.RefYourDied=obj{IsInViewport=function() return p.dead or false end}
  p.Die=function(s) s.dead=true; p.deaths=(p.deaths or 0)+1 end
  local c=obj{TextBlock_313=widget(),MoneyBox=widget(),DynamiteBox=widget(),LampBox=widget()}; p.RefUICrate=c
  p.RefMainSave = {IsValid=function() return false end}
  p.GetFullName=function() return "X /Game/Maps/MainLevel.MainLevel:PersistentLevel.C_1" end
  p.GetGameTimeSinceCreation=function() return clock - p.born end; p.born = clock
  p.K2_GetActorLocation=function() return {X=G.x or 0,Y=0,Z=G.z} end
  p.RefreshBattery=function(s) s.MaxBatteryCapacity=BAT[s.LVL_Battery] end
  p.RefreshDrill=function(s) s.MaxDiggingDepth=DRILL[s.LVL_Drill] end
  p.RefreshHealth=function(s) s.MaxHealth=100+50*s.LVL_Health end
  for _,n in ipairs{"RefreshInv","RefreshJetpack","RefreshLight","UpdateMoneyHUD","UpdateHUDDYNALAMP","RefreshBatterLevel","RefreshHealthBar"} do p[n]=function(s) assert(s==p) end end
  G.p = p; return p
end
function FindFirstOf(c) if c=="GameInstance" then return obj{} end; if c:find("Cubic") then return G.p end end
-- UMG stand-in that records what a toast looks like
function StaticFindObject(n) if n:find("KismetRendering") then return obj{ImportFileAsTexture2D=function(_,_,path) assert(io.open(path)); return obj{} end} end; return n end
function StaticConstructObject(c) local w=obj{Font={},lock=c:find("UMG.Image") and true or nil}
  for _,n in ipairs{"SetBrushFromTexture","SetDesiredSizeOverride","SetShadowOffset","SetShadowColorAndOpacity","SetAutoSize","SetAnchors","SetAlignment","AddToViewport","SetPadding"} do w[n]=function() end end
  w.IsInViewport=function() return true end; w.SetVisibility=function(x,v) x.vis=v end; w.SetText=function(x,t) x.t=t end
  w.AddChildToCanvas=function() return w end; w.kids={}; w.id=c:match("UMG%.(%w+)")
  w.AddChildToVerticalBox=function(x,k) x.kids[#x.kids+1]=k; return obj{SetHorizontalAlignment=function() end} end
  w.AddChildToHorizontalBox=function(x,k) TOAST=TOAST or {}; TOAST[#TOAST+1]=k; return w end
  w.SetColorAndOpacity=function(x,c) assert(c.SpecifiedColor.R); x.c=c.SpecifiedColor end; return w end
function toast_line() local o={}; for i=math.max(1,#(TOAST or {})-4),#(TOAST or {}) do local t=TOAST[i]; if t.vis~=1 then o[#o+1]=string.format("%s(%.2f,%.2f,%.2f)",t.t,t.c.R,t.c.G,t.c.B) end end return table.concat(o," ") end
function FText(s) return s end
function LoopAsync(ms,f) G.loop=f end
function ExecuteInGameThread(f) f() end
os.clock = function() return clock end
function step(dt) clock = clock + dt; G.loop() end
function run(seconds) for _=1,math.floor(seconds/0.05+0.5) do step(0.05) end end
LOG = {}
function print(text) LOG[#LOG+1] = text end
function open_shop() G.p.UIUpgradesOpen=true; G.p.RefUpgradesUI:RefreshUpgradesUI() end
function close_shop() G.p.UIUpgradesOpen=false end
function buy(k) -- same steps as the shop's button handler
  local p=G.p; local ui=p.RefUpgradesUI
  if not ui[ui.W[k][1]] then return false end
  p.Money=p.Money-ui.price[k]; p[k]=p[k]+1; p[REF[k]](p); ui:RefreshUpgradesUI(); return true
end
function row(k)
  local ui=G.p.RefUpgradesUI; local o={}
  for _,w in ipairs(ui[k.."_row"].kids) do
    if w.id=="VerticalBox" then local t={}; for _,x in ipairs(w.kids) do if x.vis~=1 then t[#t+1]=x.t..(x.c and string.format("<%.2f,%.2f,%.2f>",x.c.R,x.c.G,x.c.B) or "") end end o[#o+1]="{"..table.concat(t," / ").."}"..(w.size or "")
    else o[#o+1]=w.id=="desc" and w.t or w.id..(w.size and ":"..w.size or "") end
  end
  for _,w in ipairs(ui[ui.W[k][2]]:GetParent().kids) do if w.lock then o[#o+1]=w.vis==1 and "[no lock]" or "[LOCK]" end end
  return table.concat(o," | ")
end

BAGS=2; local tickn=0
function FindAllOf() tickn=tickn+1; local r={}; for i=1,BAGS do r[i]=obj{GetFullName=function() return "bag"..i end} end; r[#r+1]=obj{GetFullName=function() return "reroll"..tickn end}; return r end
function open_box(x) G.x=x; local p=G.p; local c=p.RefUICrate; c.MoneyAmount=500; c.DynamiteAmount=(x>700) and 3 or 0; c.LampAmount=c.DynamiteAmount; c.TextBlock_313.t="game text"; p["CrateUIOpen?"]=true end
function take_box() local p,c=G.p,G.p.RefUICrate; p.Money=p.Money+c.MoneyAmount; p.DynamiteAmount=p.DynamiteAmount+c.DynamiteAmount; p.LampAmount=p.LampAmount+c.LampAmount; p["CrateUIOpen?"]=false; if (G.x or 0)<700 then BAGS=math.max(BAGS-1,0) end G.x=0 end
