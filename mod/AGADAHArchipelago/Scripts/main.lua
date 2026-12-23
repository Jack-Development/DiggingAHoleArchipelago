--[[
Archipelago mod for A Game About Digging A Hole (UE4SS Lua).

How it works
  Each "Progressive ..." item unlocks the next upgrade of that kind in the shop.
  Until then its button shows a padlock and cannot be used. Buying an unlocked
  upgrade works as in the normal game, and also sends a check.

  Talks to the Archipelago client through two text files, see client.py.
]]

local VERSION = "0.3.0"
local MOD = "[AGADAH-AP] "
local BASE = 7340000
local PLAYER_CLASS = "CubicDestruction_FirstPersonCharacter_C"
local TICK_MS = 50

local ok_config, config = pcall(require, "config")
if not ok_config or type(config) ~= "table" then config = { show_messages = true, message_seconds = 5, lock_icon = true } end

local DIR = os.getenv("AGADAH_BRIDGE_DIR") or ((os.getenv("LOCALAPPDATA") or ".") .. "\\AGADAH_Archipelago")
local SEP = os.getenv("AGADAH_BRIDGE_DIR") and "/" or "\\"

-- order matters: it defines the ids (same table as data.py)
-- (the game also has Health and Light upgrades, but hides both from the shop)
local UPGRADES = {
    { var = "LVL_Drill",     refresh = "RefreshDrill",   item = "Progressive Digging Tool", enabled = "Enb_Drill",
      price = "TextBlock_DrillMoney",     text = "TextBlock_DescDrill",   cost = { 5, 30, 100, 300, 600, 1500 } },
    { var = "LVL_Inventory", refresh = "RefreshInv",     item = "Progressive Inventory",    enabled = "Enb_Inv",
      price = "TextBlock_InventoryMoney", text = "TextBlock_DescInv",     cost = { 6, 30, 100, 300, 600, 1500 } },
    { var = "LVL_Battery",   refresh = "RefreshBattery", item = "Progressive Battery",      enabled = "Enb_Bat",
      price = "TextBlock_BatteryMoney",   text = "TextBlock_DescBattery", cost = { 6, 30, 100, 300, 600, 1500 } },
    { var = "LVL_Jetpack",   refresh = "RefreshJetpack", item = "Progressive Jetpack",      enabled = "Enb_Jetpack",
      price = "TextBlock_JetpackMoney",   text = "TextBlock_DescJetpack", cost = { 6, 30, 100, 300, 600, 1500 } },
}
local MAX = 6
local ORES = { "1stStone", "1stCoal", "1stIron", "1stCopper", "1stSilver", "1stGold", "1stPlatinum", "1stDiamond" }
local DEEPEST_CHECK = 11 -- 110 m

local function log(text) print(MOD .. text .. "\n") end

-- files
local function read_file(name)
    local f = io.open(DIR .. SEP .. name, "rb")
    if not f then return nil end
    local text = f:read("a")
    f:close()
    if not text or not text:find("\nend=1%s*$") then return nil end
    local data = {}
    for key, value in text:gmatch("([%w_]+)=([^\r\n]*)") do data[key] = value end
    return data
end

local function write_file(name, lines)
    local f = io.open(DIR .. SEP .. name, "wb")
    if not f then return false end
    f:write(table.concat(lines, "\n"), "\nend=1\n")
    f:close()
    return true
end

local function numbers(text)
    local list = {}
    for n in (text or ""):gmatch("%d+") do list[#list + 1] = tonumber(n) end
    return list
end

-- state
local ap = nil -- last contents of ap_to_game.txt
local state = nil -- progress of the current Archipelago slot
local note = "Waiting for a save to load."
local heartbeat = os.time() * 100
local death_id = 0 -- time of the last death to report through DeathLink

local function save_state()
    local ids = {}
    for id in pairs(state.checks) do ids[#ids + 1] = id end
    table.sort(ids)
    state.dirty = not write_file("state_" .. state.session .. ".txt", {
        "bound=" .. (state.bound and 1 or 0),
        "applied=" .. state.applied,
        "goal=" .. (state.goal and 1 or 0),
        "checks=" .. table.concat(ids, ","),
    })
end

local function load_state(session)
    state = { session = session, bound = false, applied = 0, goal = false, checks = {}, got = {} }
    local saved = read_file("state_" .. session .. ".txt")
    if saved then
        state.bound = saved.bound == "1"
        state.applied = tonumber(saved.applied) or 0
        state.goal = saved.goal == "1"
        for _, id in ipairs(numbers(saved.checks)) do state.checks[id] = true end
    end
end

local function check(id)
    if state.checks[id] then return end
    state.checks[id] = true
    state.dirty = true
    log("check " .. id)
end

local function shop_id(upgrade, tier) return BASE + 1000 + (upgrade - 1) * 10 + tier end

local function recount()
    for i in ipairs(UPGRADES) do state.got[i] = 0 end
    for _, id in ipairs(state.items) do
        local i = id - BASE
        if UPGRADES[i] then state.got[i] = math.min(state.got[i] + 1, MAX) end
    end
end

local function write_out()
    heartbeat = heartbeat + 1
    local ids = {}
    if state and state.bound then
        for id in pairs(state.checks) do ids[#ids + 1] = id end
        table.sort(ids)
    end
    write_file("game_to_ap.txt", {
        "v=1", "hb=" .. heartbeat,
        "session=" .. (state and state.session or ""),
        "note=" .. note,
        "checks=" .. table.concat(ids, ","),
        "goal=" .. ((state and state.bound and state.goal) and 1 or 0),
        "death=" .. death_id,
    })
end

-- on-screen messages
local queue, toast, toast_until = {}, nil, 0
local last_message = nil
local MAX_PARTS = 5
local COLOURS = { -- linear RGB
    t = { R = 1.00, G = 1.00, B = 1.00, A = 1 },
    p = { R = 1.00, G = 0.62, B = 0.05, A = 1 }, -- player
    a = { R = 0.62, G = 0.25, B = 1.00, A = 1 }, -- progression
    u = { R = 0.15, G = 0.40, B = 1.00, A = 1 }, -- useful
    f = { R = 0.05, G = 0.80, B = 0.85, A = 1 }, -- filler
    x = { R = 1.00, G = 0.12, B = 0.08, A = 1 }, -- trap
}

local function valid(object) return object ~= nil and object:IsValid() end

local function make_toast()
    local game = FindFirstOf("GameInstance")
    if not valid(game) then return nil end
    local function class(name) return StaticFindObject("/Script/UMG." .. name) end
    local widget = StaticConstructObject(class("UserWidget"), game)
    widget.WidgetTree = StaticConstructObject(class("WidgetTree"), widget)
    local canvas = StaticConstructObject(class("CanvasPanel"), widget.WidgetTree)
    widget.WidgetTree.RootWidget = canvas
    local row = StaticConstructObject(class("HorizontalBox"), canvas)
    local slot = canvas:AddChildToCanvas(row)
    slot:SetAutoSize(true)
    slot:SetAnchors({ Minimum = { X = 0.5, Y = 0.12 }, Maximum = { X = 0.5, Y = 0.12 } })
    slot:SetAlignment({ X = 0.5, Y = 0 })
    local texts = {}
    for i = 1, MAX_PARTS do
        local text = StaticConstructObject(class("TextBlock"), row)
        text.Font.Size = 22
        text:SetShadowOffset({ X = 2, Y = 2 })
        text:SetShadowColorAndOpacity({ R = 0, G = 0, B = 0, A = 0.9 })
        row:AddChildToHorizontalBox(text):SetPadding({ Left = 4, Top = 0, Right = 4, Bottom = 0 })
        texts[i] = text
    end
    widget:AddToViewport(50)
    return { widget = widget, texts = texts }
end

-- message: parts separated by tabs, each starting with its colour letter
local function show(message)
    local parts = {}
    for part in message:gmatch("[^\t]+") do parts[#parts + 1] = part end
    for i, text in ipairs(toast.texts) do
        local part = parts[i]
        text:SetText(FText(part and part:sub(2) or ""))
        text:SetVisibility(part and 3 or 1)
        if part then
            text:SetColorAndOpacity({ SpecifiedColor = COLOURS[part:sub(1, 1)] or COLOURS.t, ColorUseRule = 0 })
        end
    end
end

local function say_parts(message)
    log((message:sub(2):gsub("\t.", " ")))
    if config.show_messages then queue[#queue + 1] = message end
end

local function say(text) say_parts("t" .. text) end

local function update_toast()
    if not config.show_messages then return end
    local now = os.clock()
    if now < toast_until then return end
    if #queue == 0 then
        if toast and toast_until > 0 then
            toast_until = 0
            if valid(toast.widget) then show("") end
        end
        return
    end
    local ok, err = pcall(function()
        if not toast or not valid(toast.widget) or not toast.widget:IsInViewport() then toast = make_toast() end
        if toast then
            show(table.remove(queue, 1))
            toast_until = now + (#queue > 2 and math.min(1.5, config.message_seconds) or config.message_seconds)
        end
    end)
    if not ok then
        config.show_messages = false
        log("On-screen messages turned off: " .. tostring(err))
    end
end

-- game
local player, shop_open = nil, false
local levels = {} -- from the previous tick
local lock_images = {}
local lock_labels = {}

local function find_player()
    if valid(player) then return player end
    player = nil
    local found = FindFirstOf(PLAYER_CLASS)
    if not valid(found) then return nil end
    local name = found:GetFullName()
    if not name:find("MainLevel", 1, true) then return nil end -- intro, menu and outro use the class too
    player, shop_open, levels, lock_images, lock_labels = found, false, {}, {}, {}
    log("Player found: " .. name)
    return player
end

local function is_fresh(p)
    if p.KeyAmount ~= 0 or p.KeyUsed ~= 0 or p["CrateOpened?"] then return false end
    for _, u in ipairs(UPGRADES) do if p[u.var] ~= 0 then return false end end
    for _, ore in ipairs(ORES) do if p[ore] then return false end end
    return true
end

local function give_money(p, amount)
    p.Money = p.Money + amount
    p:UpdateMoneyHUD()
end

local EFFECTS = {
    [11] = function(p) give_money(p, 50) end,
    [12] = function(p) give_money(p, 200) end,
    [13] = function(p) give_money(p, 750) end,
    [14] = function(p) p.DynamiteAmount = p.DynamiteAmount + 2; p:UpdateHUDDYNALAMP() end,
    [15] = function(p) p.LampAmount = p.LampAmount + 3; p:UpdateHUDDYNALAMP() end,
    [21] = function(p) p.CurBatteryLevel = p.CurBatteryLevel * 0.25; p:RefreshBatterLevel() end,
}

local function apply_items(p)
    local changed = false
    while state.applied < #state.items do
        state.applied = state.applied + 1
        local effect = EFFECTS[state.items[state.applied] - BASE]
        if effect then effect(p) end
        changed = true
    end
    if changed then state.dirty = true end
    return changed
end

-- shop
local COLLAPSED, SHOWN = 1, 3 -- ESlateVisibility; SHOWN lets clicks through to the button

local function mod_file(name)
    local here = debug.getinfo(1, "S").source:match("^@?(.*[\\/])Scripts[\\/][^\\/]*$")
    for _, folder in ipairs({ here or "", "ue4ss\\Mods\\AGADAHArchipelago\\" }) do
        local f = io.open(folder .. name, "rb")
        if f then f:close(); return folder .. name end
    end
end

-- nil if the picture cannot be loaded
local function make_lock(p, box)
    if not config.lock_icon then return nil end
    local ok, result = pcall(function()
        local path = mod_file("lock.png")
        if not path then error("lock.png not found") end
        local texture = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(p, path)
        if not valid(texture) then error("lock.png could not be loaded") end
        local image = StaticConstructObject(StaticFindObject("/Script/UMG.Image"), box)
        image:SetBrushFromTexture(texture, false)
        image:SetDesiredSizeOverride({ X = 30, Y = 30 })
        box:AddChildToHorizontalBox(image)
        return image
    end)
    if ok then return result end
    config.lock_icon = false
    log("Padlock picture turned off: " .. tostring(result))
end

local function text_colour(kind) return { SpecifiedColor = COLOURS[kind], ColorUseRule = 0 } end

-- A text block can only have one colour, so "Locked!" and the item name are two
-- extra blocks in the description's place. nil if that fails.
local function make_label(ui, u)
    local ok, result = pcall(function()
        local desc = ui[u.text]
        local row, slot = desc:GetParent(), desc.Slot
        local at, last = row:GetChildIndex(desc), row:GetChildrenCount() - 1
        local function layout(from)
            return {
                size = { Value = from.Size.Value, SizeRule = from.Size.SizeRule },
                pad = { Left = from.Padding.Left, Top = from.Padding.Top, Right = from.Padding.Right, Bottom = from.Padding.Bottom },
                h = from.HorizontalAlignment, v = from.VerticalAlignment,
            }
        end
        local moved = {}
        for c = at, last do
            local child = row:GetChildAt(c)
            moved[#moved + 1] = { widget = child, layout = layout(child.Slot) }
        end
        local function class(name) return StaticFindObject("/Script/UMG." .. name) end
        local holder = StaticConstructObject(class("VerticalBox"), row)
        local label = {}
        for i, line in ipairs({ { "Locked!", "t" }, { u.item, "a" } }) do
            local text = StaticConstructObject(class("TextBlock"), holder)
            text.Font.FontObject = desc.Font.FontObject
            text.Font.TypefaceFontName = desc.Font.TypefaceFontName
            text.Font.Size = desc.Font.Size
            text:SetText(FText(line[1]))
            text:SetColorAndOpacity(text_colour(line[2]))
            label[i] = text
        end
        -- widgets can only be appended, so take off the end of the row and put it back
        for i = #moved, 1, -1 do row:RemoveChild(moved[i].widget) end
        local function put(widget, l)
            local new = row:AddChildToHorizontalBox(widget)
            new:SetSize(l.size); new:SetPadding(l.pad)
            new:SetHorizontalAlignment(l.h); new:SetVerticalAlignment(l.v)
        end
        put(holder, moved[1].layout)
        for i = 2, #moved do put(moved[i].widget, moved[i].layout) end
        for _, widget in ipairs({ desc, label[1], label[2] }) do
            holder:AddChildToVerticalBox(widget):SetHorizontalAlignment(2)
        end
        return label
    end)
    if ok then return result end
    log("Plain lock text used for " .. u.item .. ": " .. tostring(result))
end

local function draw_locks(p, ui)
    local restyle = false
    for i, u in ipairs(UPGRADES) do
        local locked = p[u.var] < MAX and p[u.var] >= state.got[i]
        local price = ui[u.price]
        local box = price:GetParent()
        if locked and lock_images[i] == nil then lock_images[i] = make_lock(p, box) or false end
        local image = lock_images[i]
        if locked then
            if ui[u.enabled] then ui[u.enabled] = false; restyle = true end -- the game ignores clicks and greys it out
            if lock_labels[i] == nil then lock_labels[i] = make_label(ui, u) or false end
            if not lock_labels[i] then ui[u.text]:SetText(FText("Locked!\n" .. u.item)) end
            if not image then price:SetText(FText("LOCKED")) end
        end
        if lock_labels[i] then
            ui[u.text]:SetVisibility(locked and COLLAPSED or SHOWN)
            for _, text in ipairs(lock_labels[i]) do text:SetVisibility(locked and SHOWN or COLLAPSED) end
        end
        if image then
            for c = 0, box:GetChildrenCount() - 1 do -- the price and its $ sign
                box:GetChildAt(c):SetVisibility(locked and COLLAPSED or SHOWN)
            end
            image:SetVisibility(locked and SHOWN or COLLAPSED)
        end
    end
    if restyle then ui:RefreshBuyable() end
end

local function update_shop(p, items_changed, slow_tick)
    local ui, redraw = p.RefUpgradesUI, false
    for i, u in ipairs(UPGRADES) do
        local level, before = p[u.var], levels[i]
        if shop_open and before and level > before and level > state.got[i] then
            -- clicked in the instant before the padlock appeared: undo it
            p.Money = p.Money + u.cost[level]
            p[u.var] = before
            p[u.refresh](p)
            p:UpdateMoneyHUD()
            level, redraw = before, true
        end
        if level ~= before then redraw = true end
        levels[i] = level
        for tier = 1, level do check(shop_id(i, tier)) end
    end
    local open = p.UIUpgradesOpen
    if open and valid(ui) then
        if redraw or items_changed or not shop_open then ui:RefreshUpgradesUI() end
        local unguarded = false
        for i, u in ipairs(UPGRADES) do
            if p[u.var] >= state.got[i] and ui[u.enabled] then unguarded = true end
        end
        if redraw or items_changed or not shop_open or unguarded or slow_tick then draw_locks(p, ui) end
    end
    shop_open = open
end

-- moneybags and crates
local BOXES = {
    bag   = { title = "Moneybag", first = BASE + 1401, count = 3 },
    crate = { title = "Crate",    first = BASE + 1411, count = 2 },
}
local box_open = false
local seen_bags = {}

-- The game rerolls the third moneybag until it is far enough from the keys and caves.
-- In some worlds no such place exists and it never settles. So once the player has
-- opened two and no bag stays put any more, the checks that are left are sent.
local function release_missing_bags(p)
    local box, sent = BOXES.bag, 0
    for id = box.first, box.first + box.count - 1 do if state.checks[id] then sent = sent + 1 end end
    if sent >= box.count then return end
    local now, settled = {}, 0
    for _, bag in ipairs(FindAllOf("BP_MoneyBagPeep_C") or {}) do
        if valid(bag) then
            local name = bag:GetFullName()
            now[name] = true
            if seen_bags[name] then settled = settled + 1 end -- a rerolled bag has a new name each time
        end
    end
    seen_bags = now
    if sent >= 2 and settled == 0 and p:GetGameTimeSinceCreation() > 60 then
        log("no moneybags left in this world, sending the remaining checks")
        for id = box.first, box.first + box.count - 1 do check(id) end
    end
end

-- When the loot popup opens, swap the loot for the next unopened check of that kind.
local function update_boxes(p)
    local open = p["CrateUIOpen?"]
    if open and not box_open and valid(p.RefUICrate) then
        -- the game itself tells the two apart by this position test
        local at = p:K2_GetActorLocation()
        local box = (math.abs(at.X) < 700 and math.abs(at.Y) < 700) and BOXES.bag or BOXES.crate
        for id = box.first, box.first + box.count - 1 do
            if not state.checks[id] then
                local ui = p.RefUICrate
                ui.MoneyAmount, ui.DynamiteAmount, ui.LampAmount = 0, 0, 0
                for _, row in ipairs({ "MoneyBox", "DynamiteBox", "LampBox" }) do ui[row]:SetVisibility(COLLAPSED) end
                ui.TextBlock_313:SetText(FText(box.title .. "\n" .. (ap["box" .. id] or "Archipelago item")))
                check(id)
                break
            end
        end
    end
    box_open = open
end

-- DeathLink
local OPEN_MENUS = { "UIUpgradesOpen", "UISellOpen", "UISaveBookOpen", "inventoryopen", "PuaseUIOpen?",
                     "CrateUIOpen?", "KeyUIOpen?", "KeyTreasureUIOpen" }
local last_kill = nil -- id of the newest kill request seen
local kill_pending = false
local link_kill_time = nil -- set when this mod kills the player, so that death is not sent back
local was_dead = false

local function update_deathlink(p)
    local id, reason = (ap.kill or ""):match("^(%d+)|(.*)$")
    id = tonumber(id) or 0
    if last_kill and id > last_kill then
        kill_pending = true
        say(reason)
    end
    last_kill = id

    local dead = valid(p.RefYourDied) and p.RefYourDied:IsInViewport()
    if dead and not was_dead then
        if not (link_kill_time and os.clock() - link_kill_time < 3) then death_id = os.time() end
        link_kill_time, kill_pending = nil, false
    end
    was_dead = dead

    if kill_pending and not dead then
        for _, menu in ipairs(OPEN_MENUS) do if p[menu] then return end end
        kill_pending, link_kill_time = false, os.clock()
        p.CurHealth = 0
        p:Die()
    end
end

local function read_checks(p)
    for i, ore in ipairs(ORES) do if p[ore] then check(BASE + 1100 + i) end end
    for k = 1, math.min(p.KeyAmount, 2) do check(BASE + 1300 + k) end
    for k = 1, math.min(p.KeyUsed, 2) do check(BASE + 1310 + k) end
    -- same formula as the depth meter in the HUD
    local depth = 1 - math.floor(p:K2_GetActorLocation().Z / 100 * 1.47 + 0.5)
    for d = 1, math.min(depth // 10, DEEPEST_CHECK) do check(BASE + 1200 + d) end
    if p["CrateOpened?"] and not state.goal then
        state.goal = true
        state.dirty = true
        say("Goal complete!")
    end
end

local function read_ap()
    local data = read_file("ap_to_game.txt")
    if not data or data.v ~= "1" or not data.session or data.session == "" then return end
    if not state or state.session ~= data.session then
        load_state(data.session)
        last_message, last_kill = nil, nil
        shop_open = false
        log("Archipelago slot " .. data.session)
    end
    ap = data
    state.items = numbers(data.items)
    for _, id in ipairs(numbers(data.checked)) do state.checks[id] = true end
    recount()
    local newest = last_message or 0
    for i = 0, 9 do
        local number, text = (data["msg" .. i] or ""):match("^(%d+)|(.*)$")
        number = tonumber(number)
        if number and number > (last_message or 0) then
            if last_message then say_parts(text) end
            newest = math.max(newest, number)
        end
    end
    last_message = newest
end

local ticks, was_note = 0, nil

local function tick()
    ticks = ticks + 1
    if ticks % 10 == 1 then read_ap() end
    local p = find_player()
    if not p then
        note = "Waiting for a save to load."
    elseif not state then
        note = "Waiting for the Archipelago client."
    elseif valid(p.RefHUDMain) and valid(p.RefUpgradesUI) and p:GetGameTimeSinceCreation() > 3 then
        -- (the game loads its save 0.2 s of game time after the player appears)
        if not state.bound then
            if is_fresh(p) then
                state.bound = true
                state.dirty = true
                say("Archipelago connected. Happy digging!")
            else
                note = "This save was not started for this Archipelago slot. Choose New Game."
                if was_note ~= note then say(note) end
            end
        end
        if state.bound then
            note = ap.connected == "1" and "Playing." or "Playing (client is offline, checks are kept)."
            update_shop(p, apply_items(p), ticks % 4 == 0)
            update_boxes(p)
            if ticks % 40 == 0 then release_missing_bags(p) end
            read_checks(p)
            update_deathlink(p)
        end
    end
    was_note = note
    if state and state.dirty then save_state() end
    if ticks % 10 == 0 then write_out() end
    update_toast()
end

local last_error = nil
local function safe_tick()
    local ok, err = pcall(tick)
    if not ok and err ~= last_error then
        last_error = err
        log("ERROR " .. tostring(err))
    end
end

log("Version " .. VERSION .. " loaded. Bridge folder: " .. DIR)
LoopAsync(TICK_MS, function()
    ExecuteInGameThread(safe_tick)
    return false
end)
