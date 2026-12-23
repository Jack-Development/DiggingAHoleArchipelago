local last_index = -1

local function on_clear()
    last_index = -1
    for _, code in pairs(ITEM_CODES) do Tracker:FindObjectForCode(code).AcquiredCount = 0 end
    for _, path in pairs(LOCATION_PATHS) do
        local section = Tracker:FindObjectForCode(path)
        section.AvailableChestCount = section.ChestCount
    end
end

local function on_item(index, id)
    if index <= last_index then return end
    last_index = index
    local code = ITEM_CODES[id]
    if code then
        local item = Tracker:FindObjectForCode(code)
        item.AcquiredCount = item.AcquiredCount + 1
    end
end

local function on_location(id)
    local path = LOCATION_PATHS[id]
    if path then Tracker:FindObjectForCode(path).AvailableChestCount = 0 end
end

Archipelago:AddClearHandler("clear", on_clear)
Archipelago:AddItemHandler("item", on_item)
Archipelago:AddLocationHandler("location", on_location)
