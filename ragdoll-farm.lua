-- ==========================================
-- DEFEAT RAGDOLLS FOR POWERS! - V7 (SETLOADOUT SWAP)
-- ==========================================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RequestRemote = Remotes:WaitForChild("Request")
local ProgressRemote = Remotes:WaitForChild("Progress")

-- Ambil modul asli milik game
local ClientFolder = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
local FistsModule = require(ClientFolder:WaitForChild("Fists"))
local Ui = require(ClientFolder:WaitForChild("Ui"))
local PlayerState = require(ClientFolder:WaitForChild("PlayerState"))

-- State Toggle
getgenv().AutoFarm = false
getgenv().AutoSkill = false
getgenv().AutoSwap = false
getgenv().AutoCollect = false
getgenv().AntiAFK = true

-- Konfigurasi Siklus Waktu
local FARM_DURATION = 30
local LOOT_MAX_DURATION = 15

-- State Machine ("FARM" | "LOOT")
local currentPhase = "FARM"
local currentTarget = nil
local pendingCoins = {}
local pendingGems = {}
local swapIndex = 1

local function hasPendingLoot()
    return (#pendingCoins > 0) or (#pendingGems > 0)
end

-- ==========================================
-- 1. SCAN OWNED POWERS (HANYA POWER YANG DIMILIKI)
-- ==========================================
local function getOwnedPowers()
    local owned = {}
    local seen = {}

    if type(PlayerState.state) == "table" and type(PlayerState.state.powers) == "table" then
        for _, pName in ipairs(PlayerState.state.powers) do
            if type(pName) == "string" and pName ~= "" and not seen[pName] then
                local isOwned = true
                if type(PlayerState.Owns) == "function" then
                    local ok, res = pcall(PlayerState.Owns, pName)
                    if ok then isOwned = (res == true) end
                end
                if isOwned then
                    seen[pName] = true
                    table.insert(owned, pName)
                end
            end
        end
    end

    if type(PlayerState.state) == "table" and type(PlayerState.state.power) == "string" then
        local cur = PlayerState.state.power
        if cur ~= "" and not seen[cur] then
            seen[cur] = true
            table.insert(owned, cur)
        end
    end

    return owned
end

local function equipPower(powerName)
    if type(powerName) ~= "string" or powerName == "" then return end
    local activeSlot = 1
    if type(Ui.ActiveSlot) == "function" then
        local ok, slot = pcall(Ui.ActiveSlot)
        if ok and tonumber(slot) then
            activeSlot = tonumber(slot)
        end
    end

    -- Tembak remote resmi SetLoadout (mendukung format number maupun string slot)
    RequestRemote:FireServer("SetLoadout", activeSlot, powerName)
    if type(Ui.Equip) == "function" then
        pcall(Ui.Equip, powerName)
    end
end

-- ==========================================
-- 2. CARI RAGDOLL TERDEKAT (TANPA BRING/SUMMON)
-- ==========================================
local function getNearestRagdoll()
    local ragdolls = workspace:FindFirstChild("Ragdolls")
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (ragdolls and root) then return nil end

    local nearest = nil
    local shortestDist = math.huge

    for _, npc in ipairs(ragdolls:GetChildren()) do
        if npc:IsA("Model") and not npc:GetAttribute("KO") and not npc:GetAttribute("Dormant") and not npc:GetAttribute("Loose") then
            local hum = npc:FindFirstChildOfClass("Humanoid")
            local targetPart = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("UpperTorso") or npc:FindFirstChild("Torso")
            if hum and hum.Health > 0 and targetPart then
                local dist = (targetPart.Position - root.Position).Magnitude
                if dist < shortestDist then
                    shortestDist = dist
                    nearest = npc
                end
            end
        end
    end
    return nearest
end

-- ==========================================
-- 3. STATE MACHINE CONTROLLER (30s FARM / 15s LOOT)
-- ==========================================
task.spawn(function()
    while task.wait(0.2) do
        if not getgenv().AutoCollect then
            currentPhase = "FARM"
            continue
        end
        if not getgenv().AutoFarm then
            currentPhase = "LOOT"
            continue
        end

        -- FASE 1: FARMING (30 DETIK)
        currentPhase = "FARM"
        local farmStart = os.clock()
        while (os.clock() - farmStart) < FARM_DURATION do
            if not (getgenv().AutoFarm and getgenv().AutoCollect) then break end
            task.wait(0.25)
        end

        if not (getgenv().AutoFarm and getgenv().AutoCollect) then continue end

        -- FASE 2: LOOTING (MAKSIMAL 15 DETIK, LANGSUNG KELUAR JIKA HABIS)
        if hasPendingLoot() then
            currentPhase = "LOOT"
            currentTarget = nil
            local lootStart = os.clock()

            while (os.clock() - lootStart) < LOOT_MAX_DURATION do
                if not (getgenv().AutoFarm and getgenv().AutoCollect) then break end
                if not hasPendingLoot() then
                    break
                end
                task.wait(0.1)
            end

            currentPhase = "FARM"
        end
    end
end)

-- ==========================================
-- 4. AUTO FARM: MOVEMENT + FISTS.PRESS()
-- ==========================================
RunService.Heartbeat:Connect(function()
    if not getgenv().AutoFarm or currentPhase ~= "FARM" then
        currentTarget = nil
        return
    end

    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (root and hum and hum.Health > 0) then return end

    if not currentTarget or not currentTarget.Parent or currentTarget:GetAttribute("KO") then
        currentTarget = getNearestRagdoll()
    else
        local tHum = currentTarget:FindFirstChildOfClass("Humanoid")
        if not tHum or tHum.Health <= 0 then
            currentTarget = getNearestRagdoll()
        end
    end

    if currentTarget then
        local tPart = currentTarget:FindFirstChild("HumanoidRootPart") or currentTarget:FindFirstChild("UpperTorso") or currentTarget:FindFirstChild("Torso")
        if tPart then
            local targetPos = tPart.Position
            local offsetPos = targetPos - (tPart.CFrame.LookVector * 3.5)
            root.CFrame = CFrame.lookAt(Vector3.new(offsetPos.X, targetPos.Y, offsetPos.Z), targetPos)
            root.AssemblyLinearVelocity = Vector3.zero
        end
    end
end)

task.spawn(function()
    while task.wait(0.15) do
        if not getgenv().AutoFarm or currentPhase ~= "FARM" then continue end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (hum and hum.Health > 0) then continue end

        if currentTarget then
            pcall(FistsModule.Press)
            task.wait(0.05)
            pcall(FistsModule.Release)
        end
    end
end)

-- ==========================================
-- 5. AUTO SKILL + AUTO SWAP POWER (ANTI TUMPANG TINDIH)
-- ==========================================
task.spawn(function()
    while task.wait(0.25) do
        if not getgenv().AutoSkill or currentPhase ~= "FARM" then continue end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (hum and hum.Health > 0) then continue end

        if currentTarget or getNearestRagdoll() then
            -- Eksekusi Move 1, 2, 3 secara berurutan agar tidak tumpang tindih
            for slot = 1, 3 do
                if currentPhase ~= "FARM" or not getgenv().AutoSkill then break end
                pcall(function()
                    Ui.PressSlot(slot, true)
                end)
                task.wait(0.16)
                pcall(function()
                    Ui.PressSlot(slot, false)
                end)
                task.wait(0.12)
            end

            -- Setelah Move 1-3 selesai, baru swap ke Power berikutnya untuk reset cooldown
            if getgenv().AutoSwap and currentPhase == "FARM" and getgenv().AutoSkill then
                local ownedPowers = getOwnedPowers()
                if #ownedPowers > 1 then
                    task.wait(0.2) -- Jeda singkat agar animasi skill terakhir selesai sebelum ganti kit
                    swapIndex = (swapIndex % #ownedPowers) + 1
                    local nextPower = ownedPowers[swapIndex]

                    if type(PlayerState.state) == "table" and PlayerState.state.power == nextPower then
                        swapIndex = (swapIndex % #ownedPowers) + 1
                        nextPower = ownedPowers[swapIndex]
                    end

                    equipPower(nextPower)
                    task.wait(0.45) -- Jeda sinkronisasi server & kit baru sebelum lanjut spam skill
                end
            end
        end
    end
end)

-- ==========================================
-- 6. AUTO COLLECT QUEUE & WORKER (AKTIF SAAT FASE LOOT)
-- ==========================================
if not getgenv()._RagdollCollectV7 then
    getgenv()._RagdollCollectV7 = true
    ProgressRemote.OnClientEvent:Connect(function(eventType, data)
        if not getgenv().AutoCollect or type(data) ~= "table" then return end
        local now = workspace:GetServerTimeNow()

        if eventType == "Drop" and type(data.coins) == "table" then
            for _, coin in ipairs(data.coins) do
                if type(coin.id) == "number" then
                    table.insert(pendingCoins, {
                        id = coin.id,
                        at = (typeof(coin.at) == "Vector3") and coin.at or nil,
                        landAt = (type(coin.landAt) == "number") and coin.landAt or (now + 0.15)
                    })
                end
            end
        elseif eventType == "GemDrop" and type(data.id) == "number" then
            local gemPos = (typeof(data.at) == "Vector3" and data.at) or (typeof(data.pos) == "Vector3" and data.pos) or nil
            table.insert(pendingGems, {
                id = data.id,
                at = gemPos,
                landAt = (type(data.landAt) == "number") and data.landAt or (now + 0.25)
            })
        end
    end)
end

local function moveAndClaim(targetPos, claimFn)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    if typeof(targetPos) == "Vector3" and (root.Position - targetPos).Magnitude > 10 then
        root.CFrame = CFrame.new(targetPos + Vector3.new(0, 2, 0))
        root.AssemblyLinearVelocity = Vector3.zero
        task.wait(0.08)
    end
    pcall(claimFn)
    task.wait(0.04)
end

task.spawn(function()
    while task.wait(0.1) do
        if not getgenv().AutoCollect or currentPhase ~= "LOOT" then continue end
        if not hasPendingLoot() then continue end

        local now = workspace:GetServerTimeNow()

        if #pendingCoins > 0 then
            local first = table.remove(pendingCoins, 1)
            if first.landAt > now then
                task.wait(math.clamp(first.landAt - now + 0.05, 0.05, 1.5))
            end

            local batchIds = { first.id }
            local anchorPos = first.at

            if anchorPos then
                for i = #pendingCoins, 1, -1 do
                    local item = pendingCoins[i]
                    if item.at and (item.at - anchorPos).Magnitude <= 14 then
                        table.remove(pendingCoins, i)
                        table.insert(batchIds, item.id)
                    end
                end
            end

            moveAndClaim(anchorPos, function()
                RequestRemote:FireServer("Claim", batchIds)
            end)

        elseif #pendingGems > 0 then
            local gem = table.remove(pendingGems, 1)
            if gem.landAt > now then
                task.wait(math.clamp(gem.landAt - now + 0.05, 0.05, 1.5))
            end

            moveAndClaim(gem.at, function()
                RequestRemote:FireServer("ClaimGem", gem.id)
            end)
        end
    end
end)

-- ==========================================
-- 7. ANTI-AFK (PREVENT 20-MINUTE IDLE KICK)
-- ==========================================
if not getgenv()._RagdollAntiAFKV7 then
    getgenv()._RagdollAntiAFKV7 = true
    LocalPlayer.Idled:Connect(function()
        if not getgenv().AntiAFK then return end
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end)
end

-- ==========================================
-- 8. MONOCHROME MOBILE UI
-- ==========================================
local targetParent = (gethui and gethui()) or CoreGui
local existing = targetParent:FindFirstChild("RagdollMonochromeUI")
if existing then existing:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RagdollMonochromeUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = targetParent

local EXPANDED_SIZE = UDim2.fromOffset(230, 295)
local MINIMIZED_SIZE = UDim2.fromOffset(230, 34)

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = EXPANDED_SIZE
MainFrame.Position = UDim2.new(0.5, -115, 0.22, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 8)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(55, 55, 60)
MainStroke.Thickness = 1.2
MainStroke.Parent = MainFrame

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 34)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
Header.BorderSizePixel = 0
Header.Parent = MainFrame

local HeaderCorner = Instance.new("UICorner")
HeaderCorner.CornerRadius = UDim.new(0, 8)
HeaderCorner.Parent = Header

local HeaderCover = Instance.new("Frame")
HeaderCover.Size = UDim2.new(1, 0, 0, 8)
HeaderCover.Position = UDim2.new(0, 0, 1, -8)
HeaderCover.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
HeaderCover.BorderSizePixel = 0
HeaderCover.Parent = Header

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -65, 1, 0)
Title.Position = UDim2.fromOffset(12, 0)
Title.BackgroundTransparency = 1
Title.Font = Enum.Font.Code
Title.Text = "RAGDOLL // FARM V7"
Title.TextColor3 = Color3.fromRGB(240, 240, 240)
Title.TextSize = 13
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.fromOffset(24, 24)
MinBtn.Position = UDim2.new(1, -54, 0.5, -12)
MinBtn.BackgroundColor3 = Color3.fromRGB(32, 32, 36)
MinBtn.Font = Enum.Font.Code
MinBtn.Text = "-"
MinBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
MinBtn.TextSize = 14
MinBtn.Parent = Header

local MinCorner = Instance.new("UICorner")
MinCorner.CornerRadius = UDim.new(0, 5)
MinCorner.Parent = MinBtn

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.fromOffset(24, 24)
CloseBtn.Position = UDim2.new(1, -28, 0.5, -12)
CloseBtn.BackgroundColor3 = Color3.fromRGB(32, 32, 36)
CloseBtn.Font = Enum.Font.Code
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
CloseBtn.TextSize = 12
CloseBtn.Parent = Header

local CloseCorner = Instance.new("UICorner")
CloseCorner.CornerRadius = UDim.new(0, 5)
CloseCorner.Parent = CloseBtn

local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -20, 1, -44)
Content.Position = UDim2.fromOffset(10, 40)
Content.BackgroundTransparency = 1
Content.Parent = MainFrame

local ListLayout = Instance.new("UIListLayout")
ListLayout.Padding = UDim.new(0, 8)
ListLayout.SortOrder = Enum.SortOrder.LayoutOrder
ListLayout.Parent = Content

local function createToggle(labelText, envKey)
    local Row = Instance.new("TextButton")
    Row.Size = UDim2.new(1, 0, 0, 42)
    Row.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
    Row.AutoButtonColor = false
    Row.Text = ""
    Row.Parent = Content

    local RowCorner = Instance.new("UICorner")
    RowCorner.CornerRadius = UDim.new(0, 6)
    RowCorner.Parent = Row

    local RowStroke = Instance.new("UIStroke")
    RowStroke.Color = Color3.fromRGB(45, 45, 50)
    RowStroke.Thickness = 1
    RowStroke.Parent = Row

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, -60, 1, 0)
    Label.Position = UDim2.fromOffset(12, 0)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.Code
    Label.Text = labelText
    Label.TextColor3 = Color3.fromRGB(210, 210, 210)
    Label.TextSize = 12
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Row

    local Track = Instance.new("Frame")
    Track.Size = UDim2.fromOffset(38, 20)
    Track.Position = UDim2.new(1, -48, 0.5, -10)
    Track.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
    Track.Parent = Row

    local TrackCorner = Instance.new("UICorner")
    TrackCorner.CornerRadius = UDim.new(1, 0)
    TrackCorner.Parent = Track

    local Knob = Instance.new("Frame")
    Knob.Size = UDim2.fromOffset(14, 14)
    Knob.Position = UDim2.fromOffset(3, 3)
    Knob.BackgroundColor3 = Color3.fromRGB(140, 140, 145)
    Knob.Parent = Track

    local KnobCorner = Instance.new("UICorner")
    KnobCorner.CornerRadius = UDim.new(1, 0)
    KnobCorner.Parent = Knob

    local function updateVisual(state)
        local tweenInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        if state then
            TweenService:Create(Track, tweenInfo, { BackgroundColor3 = Color3.fromRGB(235, 235, 235) }):Play()
            TweenService:Create(Knob, tweenInfo, { Position = UDim2.fromOffset(21, 3), BackgroundColor3 = Color3.fromRGB(15, 15, 18) }):Play()
            TweenService:Create(RowStroke, tweenInfo, { Color = Color3.fromRGB(180, 180, 185) }):Play()
            Label.TextColor3 = Color3.fromRGB(255, 255, 255)
        else
            TweenService:Create(Track, tweenInfo, { BackgroundColor3 = Color3.fromRGB(40, 40, 45) }):Play()
            TweenService:Create(Knob, tweenInfo, { Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.fromRGB(140, 140, 145) }):Play()
            TweenService:Create(RowStroke, tweenInfo, { Color = Color3.fromRGB(45, 45, 50) }):Play()
            Label.TextColor3 = Color3.fromRGB(180, 180, 185)
        end
    end

    updateVisual(getgenv()[envKey])

    Row.MouseButton1Click:Connect(function()
        getgenv()[envKey] = not getgenv()[envKey]
        if envKey == "AutoCollect" and not getgenv()[envKey] then
            table.clear(pendingCoins)
            table.clear(pendingGems)
        end
        updateVisual(getgenv()[envKey])
    end)
end

createToggle("AUTO FARM (TP + M1)", "AutoFarm")
createToggle("AUTO SKILL (MOVE 1-3)", "AutoSkill")
createToggle("AUTO SWAP POWERS", "AutoSwap")
createToggle("AUTO COLLECT", "AutoCollect")
createToggle("ANTI AFK", "AntiAFK")

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    Content.Visible = not minimized
    HeaderCover.Visible = not minimized
    MinBtn.Text = minimized and "+" or "-"
    local targetSize = minimized and MINIMIZED_SIZE or EXPANDED_SIZE
    TweenService:Create(MainFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = targetSize }):Play()
end)

CloseBtn.MouseButton1Click:Connect(function()
    getgenv().AutoFarm = false
    getgenv().AutoSkill = false
    getgenv().AutoSwap = false
    getgenv().AutoCollect = false
    getgenv().AntiAFK = false
    table.clear(pendingCoins)
    table.clear(pendingGems)
    ScreenGui:Destroy()
end)
