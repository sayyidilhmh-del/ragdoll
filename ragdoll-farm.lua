-- ==========================================
-- DEFEAT RAGDOLLS FOR POWERS! - V3 (FIXED)
-- ==========================================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local M1Remote = Remotes:WaitForChild("M1")
local M1HitsRemote = Remotes:WaitForChild("M1Hits")
local RequestRemote = Remotes:WaitForChild("Request")
local ProgressRemote = Remotes:WaitForChild("Progress")

-- State Toggle
getgenv().AutoFarm = false
getgenv().AutoSkill = false
getgenv().AutoCollect = false

local currentTarget = nil

-- ==========================================
-- 1. CARI TARGET RAGDOLL TERDEKAT YANG HIDUP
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
-- 2. TELEPORT CHARACTER KE RAGDOLL & AUTO KILL
-- ==========================================
-- Kunci posisi karakter tepat di belakang ragdoll agar tidak terpental
RunService.Heartbeat:Connect(function()
    if not getgenv().AutoFarm then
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
            -- Posisikan karakter 3.5 stud di belakang ragdoll & menghadap ke ragdoll
            local targetPos = tPart.Position
            local offsetPos = targetPos - (tPart.CFrame.LookVector * 3.5)
            root.CFrame = CFrame.lookAt(Vector3.new(offsetPos.X, targetPos.Y, offsetPos.Z), targetPos)
            root.AssemblyLinearVelocity = Vector3.zero
        end
    end
end)

-- Loop serangan M1 + M1Hits ke semua ragdoll dalam jangkauan karakter
task.spawn(function()
    local swingId = 1000
    local comboIndex = 1

    while task.wait(0.18) do
        if not getgenv().AutoFarm then continue end
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local ragdolls = workspace:FindFirstChild("Ragdolls")
        if not (root and hum and hum.Health > 0 and ragdolls) then continue end

        local hitList = {}
        for _, npc in ipairs(ragdolls:GetChildren()) do
            if #hitList >= 5 then break end
            if npc:IsA("Model") and not npc:GetAttribute("KO") and not npc:GetAttribute("Dormant") then
                local nHum = npc:FindFirstChildOfClass("Humanoid")
                local hitPart = npc:FindFirstChild("UpperTorso") or npc:FindFirstChild("Torso") or npc:FindFirstChild("Head")
                if nHum and nHum.Health > 0 and hitPart then
                    if (hitPart.Position - root.Position).Magnitude <= 14 then
                        table.insert(hitList, {
                            p = hitPart,
                            r = math.random()
                        })
                    end
                end
            end
        end

        if #hitList > 0 then
            swingId = swingId + 1
            M1Remote:FireServer(comboIndex, swingId)
            M1HitsRemote:FireServer(swingId, hitList)
            comboIndex = (comboIndex % 4) + 1
        end
    end
end)

-- ==========================================
-- 3. AUTO SKILL (MOBILE TOUCHBUTTONS MOVE1-4)
-- ==========================================
local function triggerMobileMoves()
    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local touchGui = pgui and pgui:FindFirstChild("TouchButtons")
    if not touchGui then return end

    for _, moveName in ipairs({"MOVE1", "MOVE2", "MOVE3", "MOVE4"}) do
        local btn = touchGui:FindFirstChild(moveName, true)
        if btn and btn:IsA("GuiButton") and btn.Visible then
            -- Cek apakah skill sedang cooldown (biasanya ada TextLabel "Seconds" yang tidak kosong)
            local secLabel = btn:FindFirstChild("Seconds")
            local isCooldown = secLabel and secLabel:IsA("TextLabel") and secLabel.Text ~= ""
            if not isCooldown and firesignal then
                pcall(firesignal, btn.MouseButton1Down)
                task.wait(0.03)
                pcall(firesignal, btn.Activated)
                pcall(firesignal, btn.MouseButton1Up)
            end
        end
    end
end

task.spawn(function()
    while task.wait(0.45) do
        if not getgenv().AutoSkill then continue end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (hum and hum.Health > 0) then continue end

        -- Hanya spam skill kalau ada ragdoll di dekat kita
        if currentTarget or getNearestRagdoll() then
            triggerMobileMoves()
        end
    end
end)

-- ==========================================
-- 4. AUTO COLLECT (COIN & GEM + SNAP)
-- ==========================================
if not getgenv()._RagdollCollectV3 then
    getgenv()._RagdollCollectV3 = true
    ProgressRemote.OnClientEvent:Connect(function(eventType, data)
        if not getgenv().AutoCollect or type(data) ~= "table" then return end

        if eventType == "Drop" and type(data.coins) == "table" then
            local now = workspace:GetServerTimeNow()
            local claimIds = {}
            local maxWait = 0
            local dropPos = nil

            for _, coin in ipairs(data.coins) do
                if type(coin.id) == "number" then
                    table.insert(claimIds, coin.id)
                    if typeof(coin.at) == "Vector3" then
                        dropPos = coin.at
                    end
                    if type(coin.landAt) == "number" then
                        local diff = coin.landAt - now
                        if diff > maxWait then maxWait = diff end
                    end
                end
            end

            if #claimIds > 0 then
                task.delay(math.clamp(maxWait + 0.05, 0.1, 2.0), function()
                    if not getgenv().AutoCollect then return end
                    local char = LocalPlayer.Character
                    local root = char and char:FindFirstChild("HumanoidRootPart")
                    -- Jika AutoFarm mati dan koin jatuh agak jauh, snap sebentar ke titik koin
                    if root and dropPos and (root.Position - dropPos).Magnitude > 12 then
                        local oldCF = root.CFrame
                        root.CFrame = CFrame.new(dropPos + Vector3.new(0, 2, 0))
                        task.wait(0.05)
                        RequestRemote:FireServer("Claim", claimIds)
                        root.CFrame = oldCF
                    else
                        RequestRemote:FireServer("Claim", claimIds)
                    end
                end)
            end

        elseif eventType == "GemDrop" and type(data.id) == "number" then
            local now = workspace:GetServerTimeNow()
            local waitTime = (type(data.landAt) == "number") and math.clamp((data.landAt - now) + 0.05, 0.1, 2.0) or 0.4
            task.delay(waitTime, function()
                if getgenv().AutoCollect then
                    RequestRemote:FireServer("ClaimGem", data.id)
                end
            end)
        end
    end)
end

-- ==========================================
-- 5. MONOCHROME MOBILE UI
-- ==========================================
local targetParent = (gethui and gethui()) or CoreGui
local existing = targetParent:FindFirstChild("RagdollMonochromeUI")
if existing then existing:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RagdollMonochromeUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = targetParent

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.fromOffset(230, 195)
MainFrame.Position = UDim2.new(0.5, -115, 0.25, 0)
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
Title.Text = "RAGDOLL // FARM V3"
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
        updateVisual(getgenv()[envKey])
    end)
end

createToggle("AUTO FARM (TP + M1)", "AutoFarm")
createToggle("AUTO SKILL (MOVE 1-4)", "AutoSkill")
createToggle("AUTO COLLECT", "AutoCollect")

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    Content.Visible = not minimized
    HeaderCover.Visible = not minimized
    MinBtn.Text = minimized and "+" or "-"
    local targetSize = minimized and UDim2.fromOffset(230, 34) or UDim2.fromOffset(230, 195)
    TweenService:Create(MainFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = targetSize }):Play()
end)

CloseBtn.MouseButton1Click:Connect(function()
    getgenv().AutoFarm = false
    getgenv().AutoSkill = false
    getgenv().AutoCollect = false
    ScreenGui:Destroy()
end)
