-- V5: Universal Auto-Skill (via Client.Ui.PressSlot) + Auto-Punch + Auto-Aim
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local lp = Players.LocalPlayer
local Client = lp:WaitForChild("PlayerScripts"):WaitForChild("Client")
local Ui = require(Client:WaitForChild("Ui"))
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

getgenv().AutoFarm = true
getgenv().AttackRange = 35
getgenv().UseSkills = true

-- 1. Cari musuh terdekat (Player/NPC hidup & tidak KO)
local function getNearestTarget()
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return nil end

    local nearest, minDist = nil, getgenv().AttackRange
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("Humanoid") and obj.Health > 0 then
            local model = obj.Parent
            if model and model ~= char and model:GetAttribute("KO") ~= true then
                local tRoot = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso")
                if tRoot then
                    local dist = (tRoot.Position - root.Position).Magnitude
                    if dist < minDist then
                        minDist = dist
                        nearest = model
                    end
                end
            end
        end
    end
    return nearest
end

-- 2. Auto-Aim (Arahkan karakter ke target)
RunService.Heartbeat:Connect(function()
    if not getgenv().AutoFarm then return end
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local target = getNearestTarget()

    if root and target then
        local tRoot = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Torso")
        if tRoot then
            local lookPos = Vector3.new(tRoot.Position.X, root.Position.Y, tRoot.Position.Z)
            root.CFrame = CFrame.new(root.Position, lookPos)
        end
    end
end)

-- 3. Auto-Punch Loop
task.spawn(function()
    while task.wait(0.22) do
        if not getgenv().AutoFarm then continue end
        local target = getNearestTarget()
        if target then
            pcall(function()
                -- Kirim event serangan/punch lewat Net
                if Net.Punch then
                    Net.Punch:FireServer(target)
                elseif Net.Request then
                    Net.Request:FireServer("Punch", target)
                end
            end)
        end
    end
end)

-- 4. Universal Auto-Skill Loop (Slot 1, 2, 3)
task.spawn(function()
    while task.wait(0.35) do
        if not getgenv().AutoFarm or not getgenv().UseSkills then continue end
        local target = getNearestTarget()
        if target then
            for slot = 1, 3 do
                task.spawn(function()
                    pcall(function()
                        Ui.PressSlot(slot, true)
                        task.wait(0.15) -- Tahan sebentar untuk skill tipe hold/beam
                        Ui.PressSlot(slot, false)
                    end)
                end)
                task.wait(0.15)
            end
        end
    end
end)

print("V5 Loaded! Universal Auto-Skill aktif untuk semua Power.")
