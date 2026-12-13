--[[
    Captain Hub🧢 | Dropkick v2 (Half Punch)
    ปุ่มคงที่ | พุ่งแล้วเลี้ยวตามจอยหรือกล้องได้ | PC กด Q
]]

local ok, err = pcall(function()

-- ═════════════ CONFIG ═════════════
local CONFIG = {
    Key          = Enum.KeyCode.Q,
    LungeSpeed   = 55,     -- ความเร็วพุ่ง (เพิ่ม = พุ่งไกลขึ้น)
    LungeTime    = 0.55,   -- เวลาพุ่ง (เพิ่ม = พุ่งไกลขึ้น)
    LungeUp      = 14,     -- แรงยกตัวตอนเริ่ม
    TurnSpeed    = 7,      -- ความไวในการเลี้ยวตามทิศที่หัน (เพิ่ม = เลี้ยวไวขึ้น)
    SteerMode    = "Both", -- "Joystick" | "Camera" | "Both"
    Cooldown     = 1.2,
    HitRange     = 7,
    TiltDeg      = 75,
    TargetBots   = true,
    TargetPlayers= true,
    TeamCheck    = false,
    ButtonText   = "Dropkick",
    ButtonPos    = UDim2.new(0, 14, 0.62, 0),
    Accent       = Color3.fromRGB(255, 170, 0),
}

-- ═════════════ SERVICES ═════════════
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local StarterGui       = game:GetService("StarterGui")
local CoreGui          = game:GetService("CoreGui")
local Workspace        = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- ═════════════ ÉTAT ═════════════
local busy, lastUse = false, 0
local fti = firetouchinterest

-- ═════════════ UTILITAIRES ═════════════
local function getChar() return LocalPlayer.Character end
local function getHum()
    local c = getChar()
    return c and c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
    local c = getChar()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function notify(t)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = "Dropkick", Text = t, Duration = 3 })
    end)
end

local function flat(v)
    local f = Vector3.new(v.X, 0, v.Z)
    if f.Magnitude < 0.001 then return nil end
    return f.Unit
end

local function getTargets(origin)
    local list, myChar = {}, getChar()
    local function add(char)
        local hum = char:FindFirstChildOfClass("Humanoid")
        local root = char:FindFirstChild("HumanoidRootPart")
        if hum and root and hum.Health > 0 and char ~= myChar then
            list[#list + 1] = { char = char, hum = hum, root = root,
                mag = (root.Position - origin).Magnitude }
        end
    end
    if CONFIG.TargetPlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character then
                local same = CONFIG.TeamCheck and LocalPlayer.Team ~= nil and LocalPlayer.Team == p.Team
                if not same then add(p.Character) end
            end
        end
    end
    if CONFIG.TargetBots then
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("Humanoid") and d.Parent and d.Parent:IsA("Model")
                and not Players:GetPlayerFromCharacter(d.Parent) then
                add(d.Parent)
            end
        end
    end
    table.sort(list, function(a, b) return a.mag < b.mag end)
    return list
end

-- ทิศที่ผู้เล่นต้องการ: จอย > กล้อง
local function getWantDir(hum)
    local cam = Workspace.CurrentCamera
    local mode = CONFIG.SteerMode
    if mode ~= "Camera" then
        local m = flat(hum.MoveDirection)
        if m then return m end
    end
    if mode ~= "Joystick" and cam then
        return flat(cam.CFrame.LookVector)
    end
    return nil
end

-- ═════════════ LOGIQUE ═════════════
local function dropkick()
    if busy or os.clock() - lastUse < CONFIG.Cooldown then return end
    local char, hum, root = getChar(), getHum(), getRoot()
    if not (char and hum and root) or hum.Health <= 0 then return end

    busy = true
    lastUse = os.clock()

    local curDir = getWantDir(hum) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)

    local oldAutoRotate = hum.AutoRotate
    hum.AutoRotate = false

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = curDir * CONFIG.LungeSpeed + Vector3.new(0, CONFIG.LungeUp, 0)
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.P = 2e4
    bg.D = 800
    bg.Parent = root

    local hit = {}
    local start = os.clock()
    local conn
    conn = RunService.Heartbeat:Connect(function(dt)
        local el = os.clock() - start
        if el >= CONFIG.LungeTime or not root.Parent then
            conn:Disconnect()
            return
        end
        local a = el / CONFIG.LungeTime

        -- เลี้ยวตามทิศที่หัน (frame-rate independent)
        local want = getWantDir(hum)
        if want then
            local diff = want - curDir
            if diff.Magnitude > 0.015 then
                local alpha = 1 - math.exp(-CONFIG.TurnSpeed * dt)
                local nd = curDir:Lerp(want, alpha)
                if nd.Magnitude > 0.001 then curDir = nd.Unit end
            end
        end

        local up = CONFIG.LungeUp * (1 - a * 1.8)
        bv.Velocity = curDir * CONFIG.LungeSpeed + Vector3.new(0, up, 0)

        local tilt = math.rad(CONFIG.TiltDeg) * math.min(a * 3, 1)
        bg.CFrame = CFrame.lookAt(root.Position, root.Position + curDir) * CFrame.Angles(-tilt, 0, 0)

        for _, t in ipairs(getTargets(root.Position)) do
            if t.mag <= CONFIG.HitRange and not hit[t.char] then
                hit[t.char] = true
                for _, partName in ipairs({ "RightFoot", "Right Leg", "LeftFoot", "Left Leg" }) do
                    local foot = char:FindFirstChild(partName)
                    if foot and fti then
                        pcall(fti, foot, t.root, 0)
                        pcall(fti, foot, t.root, 1)
                    end
                end
                pcall(function() t.root.AssemblyLinearVelocity = curDir * 60 + Vector3.new(0, 25, 0) end)
            end
        end
    end)

    task.wait(CONFIG.LungeTime)
    pcall(function() conn:Disconnect() end)
    bv:Destroy()
    bg:Destroy()

    if root.Parent then
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        root.CFrame = CFrame.lookAt(root.Position, root.Position + curDir)
    end
    hum.AutoRotate = oldAutoRotate
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    busy = false
end

-- ═════════════ GUI (ปุ่มคงที่) ═════════════
local function getGuiParent()
    local okC, c = pcall(function() return CoreGui end)
    if okC and c then return c end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local parent = getGuiParent()
pcall(function()
    for _, v in ipairs(parent:GetChildren()) do
        if v.Name == "CaptainDropkick" then v:Destroy() end
    end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "CaptainDropkick"
gui.ResetOnSpawn = false
gui.DisplayOrder = 998
gui.Parent = parent

local btn = Instance.new("TextButton")
btn.Size = UDim2.fromOffset(92, 38)
btn.Position = CONFIG.ButtonPos
btn.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
btn.Text = CONFIG.ButtonText
btn.TextColor3 = Color3.new(1, 1, 1)
btn.Font = Enum.Font.GothamBold
btn.TextSize = 14
btn.AutoButtonColor = false
btn.Parent = gui
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", btn)
stroke.Color = CONFIG.Accent
stroke.Thickness = 1.5
local scale = Instance.new("UIScale", btn)

btn.MouseButton1Click:Connect(function()
    scale.Scale = 0.85
    TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
        { Scale = 1 }):Play()
    task.spawn(dropkick)
end)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == CONFIG.Key then task.spawn(dropkick) end
end)

-- ═════════════ INIT ═════════════
notify("โหลด Dropkick v2 แล้ว: กดปุ่ม Dropkick หรือ " .. CONFIG.Key.Name)
print(("[Dropkick v2] Speed=%d Time=%.2fs Turn=%d Steer=%s Key=%s")
    :format(CONFIG.LungeSpeed, CONFIG.LungeTime, CONFIG.TurnSpeed, CONFIG.SteerMode, CONFIG.Key.Name))

end)

if not ok then
    warn("[Dropkick v2] ERROR: " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Dropkick Error", Text = tostring(err):sub(1, 150), Duration = 10,
        })
    end)
end
