--[[
    Combined Spawner & Customization GUI
    Features: Pets, Toys, Pet Wear, Body Color, Tricks, RP Name
    UPDATED: Custom names only (no auto-generate) + Friendship levels
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local playerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Load core modules
local Fsys = require(ReplicatedStorage:WaitForChild("Fsys"))
local Load = Fsys.load
local ClientData = Load("ClientData")
local RouterClient = Load("RouterClient")
local UIManager = Load("UIManager")
local InventoryDB = Load("InventoryDB")
local KindDB = Load("KindDB")
local DownloadClient = Load("DownloadClient")
local AnimationManager = Load("AnimationManager")
local PetRigs = Load("new:PetRigs")
local AilmentsClient = Load("new:AilmentsClient")
local PetEntityManager = Load("PetEntityManager")
local NeonVFXHelper = Load("NeonVFXHelper")
local EquippedPets = Load("EquippedPets")
local PetAccessoryEquipHelper = Load("PetAccessoryEquipHelper")

-- ================================================================
-- SPAWNING SYSTEM FROM THE DOCUMENT
-- ================================================================

-- High tier pets list from document
local HighTierPets = {
    "Bat Dragon", "Shadow Dragon", "Giraffe", "Frost Dragon", "Owl", "Parrot", "Crow",
    "Evil Unicorn", "African Wild Dog", "Balloon Unicorn", "Hedgehog", "Diamond Butterfly",
    "Blazing Lion", "Dalmatian", "Orchid Butterfly", "Arctic Reindeer", "Giant Panda",
    "Cryptid", "Cow", "Haetae", "Pelican", "Strawberry Shortcake Bat Dragon",
    "Peppermint Penguin", "Monkey King", "Turtle", "Chocolate Chip Bat Dragon", "Mini Pig",
    "Flamingo", "Dragonfruit Fox", "Hot Doggo", "Kangaroo", "Albino Monkey", "Elephant",
    "Cabbit", "Candyfloss Chick", "Goose", "Blue Dog", "Sugar Glider", "Crocodile",
    "Caterpillar", "Lion", "Border Collie", "Dango Penguins", "Undead Jousting Horse",
    "Mermicorn", "Frost Unicorn", "Irish Water Spaniel", "Fairy Bat Dragon", "Jekyll Hydra"
}

-- Newness order tracking from document
local NewnessGroups = {
    mega_neon_flyable_rideable = 990000,
    mega_neon_flyable = 980000,
    mega_neon_rideable = 970000,
    mega_neon = 960000,
    neon_flyable_rideable = 950000,
    neon_flyable = 940000,
    neon_rideable = 930000,
    neon = 920000,
    flyable_rideable = 910000,
    flyable = 900000,
    rideable = 890000,
    regular = 880000
}

local NextToyOrder = 60000
local isSpawning = false
local isSpawningHighTier = false

-- REMOVED: auto name generator - now uses exact user input
-- No more GenerateUniquePetName function!

-- Helper function to get property group
local function GetPropertyGroup(properties)
    local isMega = properties.mega_neon or false
    local isNeon = properties.neon or false
    local canFly = properties.flyable or false
    local canRide = properties.rideable or false

    if isMega then
        if canFly and canRide then return "mega_neon_flyable_rideable"
        elseif canFly then return "mega_neon_flyable"
        elseif canRide then return "mega_neon_rideable"
        else return "mega_neon" end
    elseif isNeon then
        if canFly and canRide then return "neon_flyable_rideable"
        elseif canFly then return "neon_flyable"
        elseif canRide then return "neon_rideable"
        else return "neon" end
    else
        if canFly and canRide then return "flyable_rideable"
        elseif canFly then return "flyable"
        elseif canRide then return "rideable"
        else return "regular" end
    end
end

-- Helper functions for finding pets/toys/wear
local function GetPetByName(petName)
    for _, petInfo in pairs(InventoryDB.pets) do
        if petInfo.name:lower() == petName:lower() then
            return petInfo.id
        end
    end
    return false
end

local function GetToyByName(toyName)
    for _, toyInfo in pairs(InventoryDB.toys) do
        if toyInfo.name:lower() == toyName:lower() then
            return toyInfo.id
        end
    end
    return false
end

local function GetPetWearByName(wearName)
    for _, wearInfo in pairs(InventoryDB.pet_accessories or {}) do
        if wearInfo.name and wearInfo.name:lower() == wearName:lower() then
            return wearInfo.id
        end
    end
    for _, wearInfo in pairs(InventoryDB.pet_wear or {}) do
        if wearInfo.name and wearInfo.name:lower() == wearName:lower() then
            return wearInfo.id
        end
    end
    return false
end

-- ================================================================
-- FAKE PET SYSTEM (bypass real server)
-- ================================================================
local activePets = {}
local equippedPet = nil
local mountedPet = nil
local mountTrack = nil
local petModelCache = {}
local SpawnedItems = {}

local function genUID()
    return HttpService:GenerateGUID(false)
end

local function updateData(path, func)
    local data = ClientData.get(path)
    local cloned = table.clone(data)
    ClientData.predict(path, func(cloned))
end

local function findIndex(arr, pred)
    for i, v in pairs(arr) do
        if pred(v, i) then return i end
    end
end

local function getPetModel(kind)
    if petModelCache[kind] then return petModelCache[kind] end
    local model = DownloadClient.promise_download_copy("Pets", kind):expect()
    petModelCache[kind] = model
    return model
end

-- ================================================================
-- NEON MAKER FUNCTIONS
-- ================================================================

local function applyNeonToModel(petModel, petData, isMega)
    if not petModel then return end
    local pm = petModel:FindFirstChild("PetModel") or petModel
    local kindData = KindDB[petData.id]
    if not kindData or not kindData.neon_parts then return end
    for partName, config in pairs(kindData.neon_parts) do
        local part = PetRigs.get(pm).get_geo_part(pm, partName)
        if part then
            part.Material = Enum.Material.Neon
            if isMega then
                local h, s, v = config.Color:ToHSV()
                part.Color = Color3.fromHSV(h, math.min(s * 1.3, 1), math.min(v * 1.4, 1))
            else
                part.Color = config.Color
            end
        end
    end
end

local function playFusionEffect(petWrapper, isMega)
    if not petWrapper then return end
    pcall(function()
        if isMega then
            NeonVFXHelper.play_fusion_vfx(petWrapper, "mega_neon")
        else
            NeonVFXHelper.play_fusion_vfx(petWrapper, "neon")
        end
    end)
end

-- ================================================================
-- PET WEAR SPAWNING & EQUIPPING
-- ================================================================

local function spawnPetWear(wearId)
    local uniqueId = genUID()
    local wearEntry = InventoryDB.pet_accessories and InventoryDB.pet_accessories[wearId]
    if not wearEntry then
        warn("Pet wear ID not found: " .. tostring(wearId))
        return nil
    end

    set_thread_identity(2)
    local inventory = ClientData.get("inventory")
    local newWear = {
        unique = uniqueId,
        category = "pet_accessories",
        id = wearId,
        kind = wearEntry.kind,
        newness_order = math.random(1, 900000),
        properties = {},
    }
    
    if not inventory.pet_accessories then
        inventory.pet_accessories = {}
    end
    inventory.pet_accessories[uniqueId] = newWear
    ClientData.predict("inventory", inventory)
    set_thread_identity(8)

    SpawnedItems[uniqueId] = true
    
    task.spawn(function()
        task.wait(0.3)
        local equipFunc = RouterClient.get("ToolAPI/Equip")
        if equipFunc then
            equipFunc:InvokeServer(uniqueId)
        end
    end)

    return newWear
end

local function equipPetWearToCurrentPet(wearId, wearEntry)
    local wrappers = ClientData.get("pet_char_wrappers")
    if not wrappers or #wrappers == 0 then
        warn("No pet equipped to put wear on!")
        return false
    end
    
    local petModel = wrappers[#wrappers].char
    if not petModel or not petModel:IsDescendantOf(workspace) then
        warn("Pet model not found!")
        return false
    end
    
    local success, accessoryAsset = pcall(function()
        return DownloadClient.promise_download_copy("PetAvatarResources", wearEntry.model_handle):expect()
    end)
    
    if not success or not accessoryAsset then
        warn("Failed to download accessory model for:", wearEntry.name)
        return false
    end
    
    local equipSuccess = pcall(function()
        PetAccessoryEquipHelper.equip_accessory({
            pet_model = petModel,
            accessory_base_asset = accessoryAsset,
            accessory_item_entry = wearEntry,
            play_poof_effect = true,
            is_mannequin = false,
        })
    end)
    
    return equipSuccess
end

local function addPetWearByName(wearName)
    local wearId = GetPetWearByName(wearName)
    if not wearId then
        warn("Pet wear not found: " .. wearName)
        return false
    end
    
    local wearEntry = InventoryDB.pet_accessories and InventoryDB.pet_accessories[wearId]
    if not wearEntry then
        warn("Pet wear entry missing for: " .. wearName)
        return false
    end
    
    local newWear = spawnPetWear(wearId)
    if not newWear then
        warn("Failed to spawn pet wear: " .. wearName)
        return false
    end
    
    task.spawn(function()
        task.wait(0.2)
        equipPetWearToCurrentPet(wearId, wearEntry)
    end)
    
    return true
end

-- ================================================================
-- CREATE ITEM FUNCTION - MODIFIED: NO AUTO NAMES!
-- ================================================================
local function createItem(itemId, category, properties)
    local uniqueId = genUID()
    local itemKindData = KindDB[itemId]

    if not itemKindData then
        warn("Item ID not found: " .. itemId)
        return nil
    end

    properties = properties or {}
    local newnessOrder = NextToyOrder

    if category == "pets" then
        local groupKey = GetPropertyGroup(properties)
        NewnessGroups[groupKey] = NewnessGroups[groupKey] - 1
        newnessOrder = NewnessGroups[groupKey]

        if not properties.ailments_completed then
            properties.ailments_completed = 0
        end

        -- REMOVED: Auto name generation - now uses whatever is in properties.rp_name
        -- If no name provided, leave as empty string (user can set via RP Name box)
        if not properties.rp_name then
            properties.rp_name = ""
        end
    else
        NextToyOrder = NextToyOrder - 1
        newnessOrder = NextToyOrder
    end

    local itemData = {
        unique = uniqueId,
        category = category,
        id = itemId,
        kind = itemKindData.kind,
        newness_order = newnessOrder,
        properties = properties,
        _source = "spawner"
    }

    local identity = get_thread_identity and get_thread_identity() or 8
    set_thread_identity(2)
    local inventory = ClientData.get("inventory")
    if inventory and inventory[category] then
        inventory[category][uniqueId] = itemData
    end
    set_thread_identity(identity)

    if category == "pets" then
        activePets[uniqueId] = {
            data = itemData,
            model = nil
        }
    end

    SpawnedItems[uniqueId] = true

    task.defer(function()
        if UIManager and UIManager.apps and UIManager.apps.BackpackApp then
            UIManager.apps.BackpackApp:refresh_rendered_items()
        end
    end)

    return itemData
end

-- Global spawn functions - MODIFIED: accepts custom name
_G.spawn_pet = function(petName, options)
    if isSpawning then
        warn("Already spawning a pet. Please wait...")
        return nil
    end
    
    isSpawning = true
    options = options or {}
    local petId = GetPetByName(petName)
    local result = nil
    
    if petId then
        -- Use the custom RP name from options, or empty string
        local customRpName = options.rp_name or ""
        
        result = createItem(petId, "pets", {
            pet_trick_level = options.trick_level or 5,
            mega_neon = options.mega_neon or false,
            neon = options.neon or false,
            rideable = options.rideable or false,
            flyable = options.flyable or false,
            age = options.age or math.random(1, 6),
            ailments_completed = 0,
            rp_name = customRpName,  -- EXACT name from user, no auto generation!
            friendship_level = options.friendship_level or 1
        })
    end
    
    task.wait(0.1)
    isSpawning = false
    return result
end

_G.spawn_toy = function(toyName)
    if isSpawning then
        warn("Already spawning an item. Please wait...")
        return nil
    end
    
    isSpawning = true
    local toyId = GetToyByName(toyName)
    local result = nil
    
    if toyId then
        result = createItem(toyId, "toys", {})
    end
    
    task.wait(0.1)
    isSpawning = false
    return result
end

_G.spawn_high_tier_pets = function(options)
    if isSpawningHighTier then
        warn("Already spawning high tier pets. Please wait...")
        return {}
    end
    
    isSpawningHighTier = true
    options = options or {}
    local spawnedPets = {}
    
    for _, petName in ipairs(HighTierPets) do
        local petData = _G.spawn_pet(petName, options)
        if petData then
            table.insert(spawnedPets, petData)
        end
        task.wait(0.05)
    end
    
    isSpawningHighTier = false
    return spawnedPets
end

-- ================================================================
-- ADD/REMOVE WRAPPERS & STATE MANAGERS
-- ================================================================
local function addCharWrapper(petModel, petData)
    updateData("pet_char_wrappers", function(w)
        table.insert(w, {
            char = petModel,
            mega_neon = petData.properties.mega_neon or false,
            neon = petData.properties.neon or false,
            player = LocalPlayer,
            entity_controller = LocalPlayer,
            controller = LocalPlayer,
            rp_name = petData.properties.rp_name or "",
            pet_trick_level = petData.properties.pet_trick_level or 0,
            pet_unique = petData.unique,
            pet_id = petData.id,
            location = { full_destination_id = "housing", destination_id = "housing", house_owner = LocalPlayer },
            pet_progression = { age = petData.properties.age or 1, percentage = math.random() },
            are_colors_sealed = false,
            is_pet = true,
        })
        for idx, wrap in ipairs(w) do wrap.unique = idx; wrap.index = idx end
        return w
    end)
end

local function addStateManager(petModel)
    updateData("pet_state_managers", function(s)
        table.insert(s, { char = petModel, player = LocalPlayer, store_key = "pet_state_managers", is_sitting = false, chars_connected_to_me = {}, states = {} })
        return s
    end)
end

local function removeCharWrapper(petUnique)
    updateData("pet_char_wrappers", function(w)
        local idx = findIndex(w, function(v) return v.pet_unique == petUnique end)
        if idx then table.remove(w, idx) end
        for i, v in ipairs(w) do v.unique = i; v.index = i end
        return w
    end)
end

local function removeStateManager(petModel)
    updateData("pet_state_managers", function(s)
        local idx = findIndex(s, function(v) return v.char == petModel end)
        if idx then table.remove(s, idx) end
        return s
    end)
end

local function clearPetState(petModel)
    updateData("pet_state_managers", function(s)
        local idx = findIndex(s, function(v) return v.char == petModel end)
        if idx then
            local new = table.clone(s)
            new[idx] = table.clone(new[idx])
            new[idx].states = {}
            return new
        end
        return s
    end)
end

local function setPetState(petModel, stateId)
    updateData("pet_state_managers", function(s)
        local idx = findIndex(s, function(v) return v.char == petModel end)
        if idx then
            local new = table.clone(s)
            new[idx] = table.clone(new[idx])
            new[idx].states = { { id = stateId } }
            return new
        end
        return s
    end)
end

local function clearPlayerState()
    updateData("state_manager", function(st)
        local c = table.clone(st)
        c.states = {}; c.is_sitting = false
        return c
    end)
end

local function setPlayerState(stateId)
    updateData("state_manager", function(st)
        local c = table.clone(st)
        c.states = { { id = stateId } }; c.is_sitting = true
        return c
    end)
end

-- Mounting logic
local function attachToPet(petModel)
    local char = LocalPlayer.Character
    if not char or not char.PrimaryPart then return false end
    local ridePos = petModel:FindFirstChild("RidePosition", true)
    if not ridePos then return false end
    local att = Instance.new("Attachment")
    att.Parent = ridePos
    att.Position = Vector3.new(0,1.237,0)
    att.Name = "SourceAttachment"
    local constraint = Instance.new("RigidConstraint")
    constraint.Name = "StateConnection"
    constraint.Attachment0 = att
    constraint.Attachment1 = char.PrimaryPart.RootAttachment
    constraint.Parent = char
    return true
end

local function mount(petUnique, playerState, petState)
    local pet = activePets[petUnique]
    if not pet or not pet.model then return end
    local char = LocalPlayer.Character
    if not char or not char.Humanoid then return end
    mountedPet = petUnique
    setPetState(pet.model, petState)
    setPlayerState(playerState)
    pet.model:ScaleTo(2)
    attachToPet(pet.model)
    if mountTrack then mountTrack:Stop(); mountTrack:Destroy() end
    mountTrack = char.Humanoid.Animator:LoadAnimation(AnimationManager.get_track("PlayerRidingPet"))
    char.Humanoid.Sit = true
    for _, part in pairs(char:GetDescendants()) do
        if part:IsA("BasePart") and not part.Massless then
            part.Massless = true
            part:SetAttribute("HaveMass", true)
        end
    end
    mountTrack:Play()
end

local function unmount()
    if not mountedPet then return end
    local pet = activePets[mountedPet]
    if pet and pet.model then
        if mountTrack then mountTrack:Stop(); mountTrack:Destroy(); mountTrack = nil end
        local att = pet.model:FindFirstChild("SourceAttachment", true)
        if att then att:Destroy() end
        local char = LocalPlayer.Character
        if char then
            for _, part in pairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part:GetAttribute("HaveMass") then
                    part.Massless = false
                end
            end
        end
        clearPetState(pet.model)
        clearPlayerState()
        pet.model:ScaleTo(1)
    end
    mountedPet = nil
end

local function ridePet(unique) mount(unique, "PlayerRidingPet", "PetBeingRidden") end
local function flyPet(unique) mount(unique, "PlayerFlyingPet", "PetBeingFlown") end

-- Equip/Unequip
local function unequip(petData)
    local pet = activePets[petData.unique]
    if not pet or not pet.model then return end
    if mountedPet == petData.unique then unmount() end
    removeCharWrapper(petData.unique)
    removeStateManager(pet.model)
    pet.model:Destroy()
    pet.model = nil
    if equippedPet and equippedPet.unique == petData.unique then equippedPet = nil end
end

local function equip(petData)
    if petData.category ~= "pets" then return end
    if equippedPet then unequip(equippedPet) end
    for _, w in pairs(ClientData.get("pet_char_wrappers") or {}) do
        if w.controller == LocalPlayer then
            pcall(function() OriginalRouterGet("ToolAPI/Unequip"):InvokeServer(w.pet_unique) end)
        end
    end
    if not activePets[petData.unique] then
        activePets[petData.unique] = { data = petData, model = nil }
    end
    local model = getPetModel(petData.kind):Clone()
    model.Parent = workspace
    activePets[petData.unique].model = model
    
    if petData.properties.neon or petData.properties.mega_neon then
        applyNeonToModel(model, petData, petData.properties.mega_neon or false)
    end
    
    equippedPet = petData
    
    task.defer(function()
        addCharWrapper(model, petData)
        addStateManager(model)
        
        if petData.properties.neon or petData.properties.mega_neon then
            task.wait(0.2)
            local wrapper = nil
            for _, w in pairs(ClientData.get("pet_char_wrappers") or {}) do
                if w.pet_unique == petData.unique then
                    wrapper = w
                    break
                end
            end
            if wrapper then
                playFusionEffect(wrapper, petData.properties.mega_neon or false)
            end
        end
    end)
end

-- Hook RouterClient
local OriginalRouterGet = RouterClient.get

function RouterClient.get(endpoint)
    if endpoint == "ToolAPI/Equip" then
        return {
            InvokeServer = function(_, uid, ...)
                local pet = activePets[uid]
                if pet then 
                    equip(pet.data)
                    return true, { action = "equip", is_server = true } 
                end
                return OriginalRouterGet("ToolAPI/Equip"):InvokeServer(uid, ...)
            end
        }
    elseif endpoint == "ToolAPI/Unequip" then
        return {
            InvokeServer = function(_, uid)
                local pet = activePets[uid]
                if pet then unequip(pet.data); return true, { action = "unequip", is_server = true } end
                return OriginalRouterGet("ToolAPI/Unequip"):InvokeServer(uid)
            end
        }
    elseif endpoint == "AdoptAPI/RidePet" then
        return {
            InvokeServer = function(_, data) 
                if activePets[data.pet_unique] then 
                    ridePet(data.pet_unique) 
                end 
            end
        }
    elseif endpoint == "AdoptAPI/FlyPet" then
        return {
            InvokeServer = function(_, data) 
                if activePets[data.pet_unique] then 
                    flyPet(data.pet_unique) 
                end 
            end
        }
    elseif endpoint == "AdoptAPI/ExitSeatStatesYield" then
        return {
            InvokeServer = function() unmount() end
        }
    elseif endpoint == "AdoptAPI/ExitSeatStates" then
        return {
            FireServer = function() unmount() end
        }
    elseif endpoint == "SettingsAPI/SetPetRoleplayName" then
        return {
            InvokeServer = function(_, petUniqueId, newName)
                local pet = activePets[petUniqueId]
                if not pet then
                    return OriginalRouterGet("SettingsAPI/SetPetRoleplayName"):InvokeServer(petUniqueId, newName)
                end
                
                local identity = get_thread_identity and get_thread_identity() or 8
                set_thread_identity(2)
                
                local inventory = ClientData.get("inventory")
                if inventory and inventory.pets and inventory.pets[petUniqueId] then
                    inventory.pets[petUniqueId].properties.rp_name = newName
                end
                
                if pet.data then
                    pet.data.properties.rp_name = newName
                end
                
                local wrappers = ClientData.get("pet_char_wrappers")
                for _, wrapper in pairs(wrappers) do
                    if wrapper.pet_unique == petUniqueId then
                        wrapper.rp_name = newName
                        task.spawn(function()
                            local label = wrapper.char and wrapper.char:FindFirstChild("NameTag", true)
                            if label then
                                local text = label:FindFirstChildWhichIsA("TextLabel")
                                if text then
                                    local displayName = EquippedPets.get_name_from_wrapper(wrapper)
                                    text.Text = displayName
                                end
                            end
                        end)
                        break
                    end
                end
                
                set_thread_identity(identity)
                return true
            end
        }
    else
        return OriginalRouterGet(endpoint)
    end
end

-- Unequip all real pets on load
task.spawn(function()
    for _, w in pairs(ClientData.get("pet_char_wrappers") or {}) do
        pcall(function() OriginalRouterGet("ToolAPI/Unequip"):InvokeServer(w.pet_unique) end)
    end
end)

-- ================================================================
-- PET TRICKS FUNCTIONS
-- ================================================================

local function doPetTrick(trickName)
    local entities = PetEntityManager.get_local_owned_pet_entities()
    if not entities or #entities == 0 then
        warn("No pet equipped!")
        return false
    end
    
    local entity = entities[#entities]
    local petModel = entity.base.pet_model
    if not petModel then
        warn("Pet model not found!")
        return false
    end
    
    local trickAnimations = {
        ["Sit"] = "Sit",
        ["Lay Down"] = "LayDown",
        ["Joy"] = "Joy",
        ["Jump"] = "Jump",
        ["Twirl Around"] = "Twirl",
        ["Triple Flip"] = "TripleFlip"
    }
    
    local animName = trickAnimations[trickName] or trickName
    
    local track = AnimationManager.get_track(animName)
    if not track then
        warn("Animation track not found:", animName)
        return false
    end
    
    local animator = petModel:FindFirstChildWhichIsA("Animator", true)
    if not animator then
        local ac = petModel:FindFirstChildOfClass("AnimationController")
        if not ac then
            ac = Instance.new("AnimationController")
            ac.Parent = petModel
        end
        animator = ac:FindFirstChildOfClass("Animator")
        if not animator then
            animator = Instance.new("Animator")
            animator.Parent = ac
        end
    end
    
    for _, playingTrack in ipairs(animator:GetPlayingAnimationTracks()) do
        playingTrack:Stop()
    end
    
    local success = pcall(function()
        local animTrack = animator:LoadAnimation(track)
        animTrack:Play()
    end)
    
    return success
end

local function unlockAllTricks()
    local entities = PetEntityManager.get_local_owned_pet_entities()
    if not entities or #entities == 0 then
        warn("No pet equipped!")
        return false
    end
    
    local entity = entities[#entities]
    if entity.base.char_wrapper and entity.base.char_wrapper.pet_progression then
        entity.base.char_wrapper.pet_progression.age = 6
        return true
    end
    return false
end

-- ================================================================
-- CREATE GUI
-- ================================================================

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PetSpawnerGUI"
screenGui.Parent = playerGui
screenGui.ResetOnSpawn = false

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 340, 0, 480)
mainFrame.Position = UDim2.new(0.5, -170, 0.4, -240)
mainFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
mainFrame.BackgroundTransparency = 0
mainFrame.BorderSizePixel = 0
mainFrame.Parent = screenGui

local uiCorner = Instance.new("UICorner")
uiCorner.CornerRadius = UDim.new(0, 12)
uiCorner.Parent = mainFrame

local uiStroke = Instance.new("UIStroke")
uiStroke.Color = Color3.fromRGB(170, 0, 255)
uiStroke.Thickness = 3
uiStroke.Parent = mainFrame

-- Title
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0, 35)
titleLabel.Position = UDim2.new(0, 0, 0, 5)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "✨ PET SPAWNER ✨"
titleLabel.Font = Enum.Font.FredokaOne
titleLabel.TextSize = 20
titleLabel.TextColor3 = Color3.fromRGB(240, 240, 255)
titleLabel.Parent = mainFrame

-- RP Name Box
local rpBox = Instance.new("TextBox")
rpBox.Size = UDim2.new(0.55, 0, 0, 28)
rpBox.Position = UDim2.new(0.05, 0, 0, 45)
rpBox.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
rpBox.TextColor3 = Color3.fromRGB(255, 255, 255)
rpBox.TextSize = 13
rpBox.Font = Enum.Font.FredokaOne
rpBox.PlaceholderText = "Custom Pet Name"
rpBox.Text = ""
rpBox.ClearTextOnFocus = false
rpBox.Parent = mainFrame
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = rpBox

local applyRpBtn = Instance.new("TextButton")
applyRpBtn.Size = UDim2.new(0.3, 0, 0, 28)
applyRpBtn.Position = UDim2.new(0.65, 0, 0, 45)
applyRpBtn.Text = "Apply"
applyRpBtn.BackgroundColor3 = Color3.fromRGB(80, 80, 100)
applyRpBtn.Font = Enum.Font.FredokaOne
applyRpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
applyRpBtn.TextSize = 13
applyRpBtn.Parent = mainFrame
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = applyRpBtn

applyRpBtn.MouseButton1Click:Connect(function()
    local newName = rpBox.Text
    if newName and newName ~= "" then
        local wrappers = ClientData.get("pet_char_wrappers")
        if wrappers and #wrappers > 0 then
            local petUnique = wrappers[#wrappers].pet_unique
            if petUnique then
                local setRpFunc = RouterClient.get("SettingsAPI/SetPetRoleplayName")
                if setRpFunc then
                    setRpFunc:InvokeServer(petUnique, newName)
                    game.StarterGui:SetCore("SendNotification", { Title = "✅ Name Set!", Text = newName, Duration = 2 })
                end
            end
        end
    end
end)

-- Tab Frame
local tabFrame = Instance.new("Frame")
tabFrame.Size = UDim2.new(1, 0, 0, 35)
tabFrame.Position = UDim2.new(0, 0, 0, 80)
tabFrame.BackgroundTransparency = 1
tabFrame.Parent = mainFrame

local tabs = {"Pets", "Toys", "PW", "Tricks"}
local tabButtons = {}
local contents = {}

for i, name in ipairs(tabs) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.25, 0, 1, 0)
    btn.Position = UDim2.new((i-1) * 0.25, 0, 0, 0)
    btn.Text = name
    btn.BackgroundColor3 = i == 1 and Color3.fromRGB(80, 80, 100) or Color3.fromRGB(60, 60, 80)
    btn.Font = Enum.Font.FredokaOne
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 14
    btn.Parent = tabFrame
    Instance.new("UICorner").CornerRadius = UDim.new(0, 6)
    Instance.new("UICorner").Parent = btn
    
    local content = Instance.new("ScrollingFrame")
    content.Size = UDim2.new(1, 0, 1, -125)
    content.Position = UDim2.new(0, 0, 0, 120)
    content.BackgroundTransparency = 1
    content.Visible = (i == 1)
    content.CanvasSize = UDim2.new(0, 0, 0, 0)
    content.AutomaticCanvasSize = Enum.AutomaticSize.Y
    content.ScrollBarThickness = 4
    content.Parent = mainFrame
    
    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 6)
    layout.Parent = content
    
    Instance.new("UIPadding").PaddingTop = UDim.new(0, 5)
    Instance.new("UIPadding").Parent = content
    
    tabButtons[name] = btn
    contents[name] = content
    
    btn.MouseButton1Click:Connect(function()
        for _, b in pairs(tabButtons) do b.BackgroundColor3 = Color3.fromRGB(60, 60, 80) end
        btn.BackgroundColor3 = Color3.fromRGB(80, 80, 100)
        for _, c in pairs(contents) do c.Visible = false end
        content.Visible = true
    end)
end

-- ================================================================
-- PETS TAB
-- ================================================================
local petCont = contents["Pets"]

local petInput = Instance.new("TextBox")
petInput.Size = UDim2.new(1, 0, 0, 35)
petInput.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
petInput.TextColor3 = Color3.fromRGB(255, 255, 255)
petInput.TextSize = 14
petInput.Font = Enum.Font.FredokaOne
petInput.PlaceholderText = "Enter Pet Name (e.g., Frost Dragon)"
petInput.Text = ""
petInput.Parent = petCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = petInput

-- F/R/N/M Buttons
local flagFrame = Instance.new("Frame")
flagFrame.Size = UDim2.new(1, 0, 0, 35)
flagFrame.BackgroundTransparency = 1
flagFrame.Parent = petCont

local flags = {F=false, R=false, N=false, M=false}
local flagColors = {F=Color3.fromRGB(0,200,255), R=Color3.fromRGB(255,50,150), N=Color3.fromRGB(0,255,100), M=Color3.fromRGB(170,0,255)}

for i, letter in ipairs({"F","R","N","M"}) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.22, 0, 1, 0)
    btn.Position = UDim2.new(0.02 + (i-1)*0.245, 0, 0, 0)
    btn.Text = letter
    btn.BackgroundColor3 = Color3.fromRGB(60,60,70)
    btn.Font = Enum.Font.FredokaOne
    btn.TextColor3 = Color3.fromRGB(255,255,255)
    btn.TextSize = 18
    btn.Parent = flagFrame
    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 8)
    btnCorner.Parent = btn
    local btnStroke = Instance.new("UIStroke")
    btnStroke.Color = flagColors[letter]
    btnStroke.Thickness = 2
    btnStroke.Transparency = 0.5
    btnStroke.Parent = btn
    
    btn.MouseButton1Click:Connect(function()
        if letter == "M" and flags["N"] then return end
        if letter == "N" and flags["M"] then return end
        flags[letter] = not flags[letter]
        btn.BackgroundColor3 = flags[letter] and Color3.fromRGB(100,100,100) or Color3.fromRGB(60,60,70)
        TweenService:Create(btnStroke, TweenInfo.new(0.3), {Color=flags[letter] and Color3.fromRGB(0,255,0) or flagColors[letter], Transparency=flags[letter] and 0.2 or 0.5}):Play()
    end)
end

-- Age Dropdown
local ageFrame = Instance.new("Frame")
ageFrame.Size = UDim2.new(1, 0, 0, 30)
ageFrame.BackgroundTransparency = 1
ageFrame.Parent = petCont

local ageLabel = Instance.new("TextLabel")
ageLabel.Size = UDim2.new(0.4, 0, 1, 0)
ageLabel.BackgroundTransparency = 1
ageLabel.Text = "Age: Random"
ageLabel.Font = Enum.Font.FredokaOne
ageLabel.TextSize = 13
ageLabel.TextColor3 = Color3.fromRGB(200,200,220)
ageLabel.TextXAlignment = Enum.TextXAlignment.Left
ageLabel.Parent = ageFrame

local selectedAge = nil
local ageBtn = Instance.new("TextButton")
ageBtn.Size = UDim2.new(0.25, 0, 1, 0)
ageBtn.Position = UDim2.new(0.45, 0, 0, 0)
ageBtn.Text = "▼"
ageBtn.BackgroundColor3 = Color3.fromRGB(60,60,80)
ageBtn.Font = Enum.Font.FredokaOne
ageBtn.TextColor3 = Color3.fromRGB(255,255,255)
ageBtn.TextSize = 14
ageBtn.Parent = ageFrame
Instance.new("UICorner").CornerRadius = UDim.new(0, 6)
Instance.new("UICorner").Parent = ageBtn

local ages = {"Newborn", "Junior", "Pre-Teen", "Teen", "Post-Teen", "Full Grown"}
local ageDropdown = Instance.new("Frame")
ageDropdown.Size = UDim2.new(0.25, 0, 0, 150)
ageDropdown.Position = UDim2.new(0.45, 0, 0, 30)
ageDropdown.BackgroundColor3 = Color3.fromRGB(30,30,40)
ageDropdown.Visible = false
ageDropdown.Parent = ageFrame
local ageScroll = Instance.new("ScrollingFrame")
ageScroll.Size = UDim2.new(1, 0, 1, 0)
ageScroll.BackgroundTransparency = 1
ageScroll.Parent = ageDropdown
local ageLayout = Instance.new("UIListLayout")
ageLayout.Parent = ageScroll

for i, age in ipairs(ages) do
    local opt = Instance.new("TextButton")
    opt.Size = UDim2.new(1, 0, 0, 25)
    opt.Text = age
    opt.BackgroundColor3 = Color3.fromRGB(45,45,55)
    opt.Font = Enum.Font.FredokaOne
    opt.TextColor3 = Color3.fromRGB(255,255,255)
    opt.TextSize = 12
    opt.Parent = ageScroll
    opt.MouseButton1Click:Connect(function()
        selectedAge = i
        ageLabel.Text = "Age: " .. age
        ageDropdown.Visible = false
    end)
end
ageBtn.MouseButton1Click:Connect(function() ageDropdown.Visible = not ageDropdown.Visible end)

-- NEW: Friendship Level Dropdown
local friendFrame = Instance.new("Frame")
friendFrame.Size = UDim2.new(1, 0, 0, 30)
friendFrame.BackgroundTransparency = 1
friendFrame.Parent = petCont

local friendLabel = Instance.new("TextLabel")
friendLabel.Size = UDim2.new(0.4, 0, 1, 0)
friendLabel.BackgroundTransparency = 1
friendLabel.Text = "Friendship: ★★☆☆☆ (2)"
friendLabel.Font = Enum.Font.FredokaOne
friendLabel.TextSize = 13
friendLabel.TextColor3 = Color3.fromRGB(200,200,220)
friendLabel.TextXAlignment = Enum.TextXAlignment.Left
friendLabel.Parent = friendFrame

local selectedFriendship = 2
local friendBtn = Instance.new("TextButton")
friendBtn.Size = UDim2.new(0.25, 0, 1, 0)
friendBtn.Position = UDim2.new(0.45, 0, 0, 0)
friendBtn.Text = "▼"
friendBtn.BackgroundColor3 = Color3.fromRGB(60,60,80)
friendBtn.Font = Enum.Font.FredokaOne
friendBtn.TextColor3 = Color3.fromRGB(255,255,255)
friendBtn.TextSize = 14
friendBtn.Parent = friendFrame
Instance.new("UICorner").CornerRadius = UDim.new(0, 6)
Instance.new("UICorner").Parent = friendBtn

local friendshipLevels = {"★☆☆☆☆ (1)", "★★☆☆☆ (2)", "★★★☆☆ (3)", "★★★★☆ (4)", "★★★★★ (5)"}
local friendDropdown = Instance.new("Frame")
friendDropdown.Size = UDim2.new(0.25, 0, 0, 150)
friendDropdown.Position = UDim2.new(0.45, 0, 0, 30)
friendDropdown.BackgroundColor3 = Color3.fromRGB(30,30,40)
friendDropdown.Visible = false
friendDropdown.Parent = friendFrame
local friendScroll = Instance.new("ScrollingFrame")
friendScroll.Size = UDim2.new(1, 0, 1, 0)
friendScroll.BackgroundTransparency = 1
friendScroll.Parent = friendDropdown
local friendLayout = Instance.new("UIListLayout")
friendLayout.Parent = friendScroll

for i, level in ipairs(friendshipLevels) do
    local opt = Instance.new("TextButton")
    opt.Size = UDim2.new(1, 0, 0, 25)
    opt.Text = level
    opt.BackgroundColor3 = Color3.fromRGB(45,45,55)
    opt.Font = Enum.Font.FredokaOne
    opt.TextColor3 = Color3.fromRGB(255,255,255)
    opt.TextSize = 12
    opt.Parent = friendScroll
    opt.MouseButton1Click:Connect(function()
        selectedFriendship = i
        friendLabel.Text = "Friendship: " .. level
        friendDropdown.Visible = false
    end)
end
friendBtn.MouseButton1Click:Connect(function() friendDropdown.Visible = not friendDropdown.Visible end)

-- Spawn Buttons
local spawnBtn = Instance.new("TextButton")
spawnBtn.Size = UDim2.new(0.48, 0, 0, 40)
spawnBtn.Position = UDim2.new(0.01, 0, 0, 0)
spawnBtn.Text = "🐾 Spawn Pet"
spawnBtn.BackgroundColor3 = Color3.fromRGB(0, 100, 200)
spawnBtn.Font = Enum.Font.FredokaOne
spawnBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
spawnBtn.TextSize = 14
spawnBtn.Parent = petCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = spawnBtn

local highBtn = Instance.new("TextButton")
highBtn.Size = UDim2.new(0.48, 0, 0, 40)
highBtn.Position = UDim2.new(0.51, 0, 0, 0)
highBtn.Text = "⭐ High Tier"
highBtn.BackgroundColor3 = Color3.fromRGB(200, 0, 200)
highBtn.Font = Enum.Font.FredokaOne
highBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
highBtn.TextSize = 14
highBtn.Parent = petCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = highBtn

spawnBtn.MouseButton1Click:Connect(function()
    local name = petInput.Text
    if name == "" then
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="Enter a pet name!", Duration=2})
        return
    end
    
    -- Get custom RP name from the RP box
    local customName = rpBox.Text or ""
    
    local item = _G.spawn_pet(name, {
        mega_neon = flags.M,
        neon = flags.N,
        rideable = flags.R,
        flyable = flags.F,
        age = selectedAge or math.random(1, 6),
        trick_level = 5,
        rp_name = customName,  -- EXACT name from user, NO auto generation!
        friendship_level = selectedFriendship
    })
    
    if item then
        if flags.M or flags.N then
            task.spawn(function()
                task.wait(0.5)
                local pet = activePets[item.unique]
                if pet and pet.model then
                    applyNeonToModel(pet.model, pet.data, flags.M)
                    for _, w in pairs(ClientData.get("pet_char_wrappers") or {}) do
                        if w.pet_unique == item.unique then
                            playFusionEffect(w, flags.M)
                            break
                        end
                    end
                end
            end)
        end
        game.StarterGui:SetCore("SendNotification", {Title="✅ Spawned!", Text=name .. " (★" .. selectedFriendship .. ")", Duration=2})
    end
end)

highBtn.MouseButton1Click:Connect(function()
    local customName = rpBox.Text or ""
    local options = {
        mega_neon = flags.M,
        neon = flags.N,
        rideable = flags.R,
        flyable = flags.F,
        age = selectedAge or math.random(1, 6),
        trick_level = 5,
        rp_name = customName,
        friendship_level = selectedFriendship
    }
    highBtn.Text = "Spawning..."
    local count = 0
    for _, petName in ipairs(HighTierPets) do
        local item = _G.spawn_pet(petName, options)
        if item then count = count + 1 end
        task.wait(0.03)
    end
    highBtn.Text = "✅ " .. count .. " spawned"
    task.wait(1)
    highBtn.Text = "⭐ High Tier"
    game.StarterGui:SetCore("SendNotification", {Title="✅ High Tier Spawned!", Text=count .. " pets added!", Duration=3})
end)

-- ================================================================
-- TOYS TAB (same as before)
-- ================================================================
local toyCont = contents["Toys"]

local toyInput = Instance.new("TextBox")
toyInput.Size = UDim2.new(1, 0, 0, 35)
toyInput.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
toyInput.TextColor3 = Color3.fromRGB(255, 255, 255)
toyInput.TextSize = 14
toyInput.Font = Enum.Font.FredokaOne
toyInput.PlaceholderText = "Enter Toy Name (e.g., Magic Wand)"
toyInput.Text = ""
toyInput.Parent = toyCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = toyInput

local toySpawnBtn = Instance.new("TextButton")
toySpawnBtn.Size = UDim2.new(0.48, 0, 0, 40)
toySpawnBtn.Position = UDim2.new(0.01, 0, 0, 0)
toySpawnBtn.Text = "🧸 Spawn Toy"
toySpawnBtn.BackgroundColor3 = Color3.fromRGB(200, 100, 0)
toySpawnBtn.Font = Enum.Font.FredokaOne
toySpawnBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toySpawnBtn.TextSize = 14
toySpawnBtn.Parent = toyCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = toySpawnBtn

local allToysBtn = Instance.new("TextButton")
allToysBtn.Size = UDim2.new(0.48, 0, 0, 40)
allToysBtn.Position = UDim2.new(0.51, 0, 0, 0)
allToysBtn.Text = "📦 Spawn Popular"
allToysBtn.BackgroundColor3 = Color3.fromRGB(140, 60, 255)
allToysBtn.Font = Enum.Font.FredokaOne
allToysBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
allToysBtn.TextSize = 14
allToysBtn.Parent = toyCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = allToysBtn

toySpawnBtn.MouseButton1Click:Connect(function()
    local name = toyInput.Text
    if name == "" then
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="Enter a toy name!", Duration=2})
        return
    end
    if _G.spawn_toy(name) then
        game.StarterGui:SetCore("SendNotification", {Title="✅ Toy Spawned!", Text=name, Duration=2})
    end
end)

allToysBtn.MouseButton1Click:Connect(function()
    local toys = {"Magic Wand", "Frisbee", "Plushie", "Balloon", "Pogo Stick", "Propeller"}
    for _, t in ipairs(toys) do _G.spawn_toy(t); task.wait(0.05) end
    game.StarterGui:SetCore("SendNotification", {Title="✅ Toys Spawned!", Text="Popular toys added!", Duration=2})
end)

-- ================================================================
-- PW TAB (Pet Wear)
-- ================================================================
local pwCont = contents["PW"]

local wearInput = Instance.new("TextBox")
wearInput.Size = UDim2.new(1, 0, 0, 35)
wearInput.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
wearInput.TextColor3 = Color3.fromRGB(255, 255, 255)
wearInput.TextSize = 14
wearInput.Font = Enum.Font.FredokaOne
wearInput.PlaceholderText = "Pet Wear Name (e.g., Crown, Hat)"
wearInput.Text = ""
wearInput.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = wearInput

local addWearBtn = Instance.new("TextButton")
addWearBtn.Size = UDim2.new(0.48, 0, 0, 40)
addWearBtn.Position = UDim2.new(0.01, 0, 0, 0)
addWearBtn.Text = "✨ Add Pet Wear"
addWearBtn.BackgroundColor3 = Color3.fromRGB(180, 100, 255)
addWearBtn.Font = Enum.Font.FredokaOne
addWearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
addWearBtn.TextSize = 13
addWearBtn.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = addWearBtn

local preppyWearBtn = Instance.new("TextButton")
preppyWearBtn.Size = UDim2.new(0.48, 0, 0, 40)
preppyWearBtn.Position = UDim2.new(0.51, 0, 0, 0)
preppyWearBtn.Text = "🌸 Add Preppy PW"
preppyWearBtn.BackgroundColor3 = Color3.fromRGB(255, 100, 180)
preppyWearBtn.Font = Enum.Font.FredokaOne
preppyWearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
preppyWearBtn.TextSize = 13
preppyWearBtn.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = preppyWearBtn

addWearBtn.MouseButton1Click:Connect(function()
    local name = wearInput.Text
    if name == "" then return end
    if addPetWearByName(name) then
        game.StarterGui:SetCore("SendNotification", {Title="✅ Wear Added!", Text=name, Duration=2})
    else
        game.StarterGui:SetCore("SendNotification", {Title="❌ Not Found", Text=name, Duration=2})
    end
end)

preppyWearBtn.MouseButton1Click:Connect(function()
    local wears = {"Unicorn Horn", "Pink Cat Ear Headphones", "Rainbow Maker", "2022 Birthday Cupcake Shoes"}
    for _, w in ipairs(wears) do addPetWearByName(w); task.wait(0.1) end
    game.StarterGui:SetCore("SendNotification", {Title="🌸 Preppy PW Added!", Text="4 preppy wears equipped!", Duration=3})
end)

-- Color Section
local colorHeader = Instance.new("TextLabel")
colorHeader.Size = UDim2.new(1, 0, 0, 25)
colorHeader.BackgroundTransparency = 1
colorHeader.Text = "— Pet Body Colour —"
colorHeader.Font = Enum.Font.FredokaOne
colorHeader.TextSize = 13
colorHeader.TextColor3 = Color3.fromRGB(180, 180, 220)
colorHeader.TextXAlignment = Enum.TextXAlignment.Center
colorHeader.Parent = pwCont

local colorBox = Instance.new("TextBox")
colorBox.Size = UDim2.new(1, 0, 0, 35)
colorBox.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
colorBox.TextColor3 = Color3.fromRGB(255, 255, 255)
colorBox.TextSize = 13
colorBox.Font = Enum.Font.FredokaOne
colorBox.PlaceholderText = "Hex colour e.g. FF90C8"
colorBox.Text = ""
colorBox.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = colorBox

local changeColorBtn = Instance.new("TextButton")
changeColorBtn.Size = UDim2.new(0.48, 0, 0, 40)
changeColorBtn.Position = UDim2.new(0.01, 0, 0, 0)
changeColorBtn.Text = "🎨 Change Colour"
changeColorBtn.BackgroundColor3 = Color3.fromRGB(160, 80, 200)
changeColorBtn.Font = Enum.Font.FredokaOne
changeColorBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
changeColorBtn.TextSize = 13
changeColorBtn.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = changeColorBtn

local preppyColorBtn = Instance.new("TextButton")
preppyColorBtn.Size = UDim2.new(0.48, 0, 0, 40)
preppyColorBtn.Position = UDim2.new(0.51, 0, 0, 0)
preppyColorBtn.Text = "🌈 Preppy Pink"
preppyColorBtn.BackgroundColor3 = Color3.fromRGB(255, 155, 205)
preppyColorBtn.Font = Enum.Font.FredokaOne
preppyColorBtn.TextColor3 = Color3.fromRGB(80, 20, 50)
preppyColorBtn.TextSize = 13
preppyColorBtn.Parent = pwCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = preppyColorBtn

local function hexToColor3(hex)
    hex = hex:gsub("#",""):gsub("%s+","")
    if #hex ~= 6 then return nil end
    return Color3.fromRGB(tonumber(hex:sub(1,2),16), tonumber(hex:sub(3,4),16), tonumber(hex:sub(5,6),16))
end

changeColorBtn.MouseButton1Click:Connect(function()
    local col = hexToColor3(colorBox.Text)
    if not col then
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="Invalid hex! Use format: FF90C8", Duration=2})
        return
    end
    local wrappers = ClientData.get("pet_char_wrappers")
    if wrappers and #wrappers > 0 then
        local petModel = wrappers[#wrappers].char
        if petModel then
            local root = petModel:FindFirstChild("PetModel") or petModel
            local count = 0
            for _, part in pairs(root:GetDescendants()) do
                if part:IsA("BasePart") and part.Material ~= Enum.Material.Neon then
                    part.Color = col
                    count = count + 1
                end
            end
            game.StarterGui:SetCore("SendNotification", {Title="🎨 Color Applied!", Text="#" .. colorBox.Text .. " - " .. count .. " parts", Duration=2})
        end
    else
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="No pet equipped!", Duration=2})
    end
end)

preppyColorBtn.MouseButton1Click:Connect(function()
    local col = Color3.fromRGB(255, 144, 200)
    local wrappers = ClientData.get("pet_char_wrappers")
    if wrappers and #wrappers > 0 then
        local petModel = wrappers[#wrappers].char
        if petModel then
            local root = petModel:FindFirstChild("PetModel") or petModel
            for _, part in pairs(root:GetDescendants()) do
                if part:IsA("BasePart") and part.Material ~= Enum.Material.Neon then
                    part.Color = col
                end
            end
            game.StarterGui:SetCore("SendNotification", {Title="🌈 Preppy Pink!", Text="Pet colored preppy pink!", Duration=2})
        end
    else
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="No pet equipped!", Duration=2})
    end
end)

-- ================================================================
-- TRICKS TAB
-- ================================================================
local trickCont = contents["Tricks"]

local trickHeader = Instance.new("TextLabel")
trickHeader.Size = UDim2.new(0.6, 0, 0, 25)
trickHeader.Position = UDim2.new(0.05, 0, 0, 0)
trickHeader.BackgroundTransparency = 1
trickHeader.Text = "Equipped Pet Tricks"
trickHeader.Font = Enum.Font.FredokaOne
trickHeader.TextSize = 13
trickHeader.TextColor3 = Color3.fromRGB(180, 180, 220)
trickHeader.TextXAlignment = Enum.TextXAlignment.Left
trickHeader.Parent = trickCont

local unlockBtn = Instance.new("TextButton")
unlockBtn.Size = UDim2.new(0.35, 0, 0, 30)
unlockBtn.Position = UDim2.new(0.6, 0, 0, 0)
unlockBtn.Text = "🔓 Unlock All"
unlockBtn.BackgroundColor3 = Color3.fromRGB(40, 100, 60)
unlockBtn.Font = Enum.Font.FredokaOne
unlockBtn.TextColor3 = Color3.fromRGB(180, 255, 200)
unlockBtn.TextSize = 12
unlockBtn.Parent = trickCont
Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
Instance.new("UICorner").Parent = unlockBtn

local trickList = {"Sit", "Lay Down", "Joy", "Jump", "Twirl Around", "Triple Flip"}

for i, trick in ipairs(trickList) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.95, 0, 0, 35)
    btn.Position = UDim2.new(0.025, 0, 0, 35 + (i-1) * 40)
    btn.Text = "🎵 " .. trick
    btn.BackgroundColor3 = Color3.fromRGB(50, 40, 75)
    btn.Font = Enum.Font.FredokaOne
    btn.TextSize = 13
    btn.TextColor3 = Color3.fromRGB(210, 180, 255)
    btn.Parent = trickCont
    Instance.new("UICorner").CornerRadius = UDim.new(0, 8)
    Instance.new("UICorner").Parent = btn
    
    btn.MouseButton1Click:Connect(function()
        if doPetTrick(trick) then
            game.StarterGui:SetCore("SendNotification", {Title="🎵 " .. trick, Text="Pet is performing " .. trick .. "!", Duration=2})
        else
            game.StarterGui:SetCore("SendNotification", {Title="Error", Text="Equip a pet first!", Duration=2})
        end
    end)
end

unlockBtn.MouseButton1Click:Connect(function()
    if unlockAllTricks() then
        game.StarterGui:SetCore("SendNotification", {Title="🔓 Unlocked!", Text="All tricks unlocked! Age set to Full Grown.", Duration=2})
    else
        game.StarterGui:SetCore("SendNotification", {Title="Error", Text="Equip a pet first!", Duration=2})
    end
end)

-- ================================================================
-- DRAG FUNCTIONALITY
-- ================================================================
local dragging = false
local dragStart, startPos
mainFrame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = mainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
mainFrame.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- RGB border animation
local colors = {Color3.fromRGB(170,0,255), Color3.fromRGB(0,100,255), Color3.fromRGB(0,255,150), Color3.fromRGB(255,100,0), Color3.fromRGB(255,50,150)}
local idx = 1
task.spawn(function()
    while true do
        idx = idx % #colors + 1
        TweenService:Create(uiStroke, TweenInfo.new(3), {Color=colors[idx]}):Play()
        task.wait(3)
    end
end)

print("✅ FULL GUI LOADED!")
print("   - Custom names only (no auto-generation!)")
print("   - Age selector + Friendship level selector (1-5 stars)")
print("   - All features working!")
