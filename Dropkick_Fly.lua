--[[
    Captain Hub🧢 | Dropkick Fly (Half Punch) - โหมดบิน
    กดครั้งแรก = บินพุ่งเตะ | ถึงพื้นหยุดเอง | กดปุ่มอีกครั้ง (Stop) = หยุด
]]

local ok, err = pcall(function()

-- ═════════════ CONFIG ═════════════
local CONFIG = {
    Key           = Enum.KeyCode.Q,
    FlySpeed      = 55,     -- ความเร็วบิน
    LiftStart     = 16,     -- แรงยกตอนเริ่มออกตัว
    LiftTime      = 0.25,   -- ช่วงเวลายกตัว (วินาที)
    PitchSteer    = true,   -- true = ก้มเงยกล้องเพื่อบินขึ้น/ลง
    PitchSpeed    = 45,     -- ความแรงขึ้น/ลงตามกล้อง
    Descent       = 6,      -- ค่าตกลงช้าๆ ตลอดการบิน (0 = บินระดับเดิม)
    TurnSpeed     = 7,      -- ความไวเลี้ยว
    SteerMode     = "Both", -- "Joystick" | "Camera" | "Both"
    GroundGrace   = 0.35,   -- เวลารอก่อนเริ่มเช็กพื้น (กันหยุดทันทีตอนออกตัว)
    GroundDist    = 4.2,    -- ระยะเช็กพื้นใต้ตัว (studs)
    MaxTime       = 15,     -- บินนานสุด (วินาที) กันค้าง
    Cooldown      = 0.6,
    HitRange      = 7,
    RehitDelay    = 0.6,
    TiltDeg       = 75,
    TargetBots    = true,
    TargetPlayers = true,
    TeamCheck     = false,
    ButtonText    = "Dropkick",
    StopText      = "Stop",
    ButtonPos     = UDim2.new(0, 14, 0.62, 0),
    Accent        = Color3.fromRGB(255, 170, 0),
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
local busy, stopRequested, lastUse = false, false, 0
local fti = firetouchinterest
local btn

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

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function onGround(char, root)
    rayParams.FilterDescendantsInstances = { char }
    local res = Workspace:Raycast(root.Position, Vector3.new(0, -CONFIG.GroundDist, 0), rayParams)
    return res ~= nil
end

local function setButton(flying)
    if btn then btn.Text = flying and CONFIG.StopText or CONFIG.ButtonText end
end

-- ═════════════ LOGIQUE ═════════════
local function dropkick()
    -- กดซ้ำระหว่างบิน = หยุด
    if busy then
        stopRequested = true
        return
    end
    if os.clock() - lastUse < CONFIG.Cooldown then return end
    local char, hum, root = getChar(), getHum(), getRoot()
    if not (char and hum and root) or hum.Health <= 0 then return end

    busy, stopRequested = true, false
    setButton(true)

    local cam = Workspace.CurrentCamera
    local curDir = getWantDir(hum) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
    local oldAutoRotate = hum.AutoRotate
    hum.AutoRotate = false

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = curDir * CONFIG.FlySpeed + Vector3.new(0, CONFIG.LiftStart, 0)
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.P = 2e4
    bg.D = 800
    bg.Parent = root

    local hit = {}
    local start = os.clock()
    local done = false
    local conn
    conn = RunService.Heartbeat:Connect(function(dt)
        local el = os.clock() - start

        -- เงื่อนไขหยุด: กดปุ่ม / ถึงพื้น / หมดเวลา / ตัวละครหาย
        if stopRequested or el >= CONFIG.MaxTime or not root.Parent or hum.Health <= 0
            or (el >= CONFIG.GroundGrace and onGround(char, root)) then
            done = true
            conn:Disconnect()
            return
        end

        -- เลี้ยวตามทิศ
        local want = getWantDir(hum)
        if want then
            if (want - curDir).Magnitude > 0.015 then
                local alpha = 1 - math.exp(-CONFIG.TurnSpeed * dt)
                local nd = curDir:Lerp(want, alpha)
                if nd.Magnitude > 0.001 then curDir = nd.Unit end
            end
        end

        -- แกนตั้ง: ยกตัวช่วงต้น + ก้มเงยตามกล้อง + ตกช้าๆ
        local vy = -CONFIG.Descent
        if el < CONFIG.LiftTime then
            vy = vy + CONFIG.LiftStart * (1 - el / CONFIG.LiftTime)
        end
        if CONFIG.PitchSteer and cam then
            vy = vy + cam.CFrame.LookVector.Y * CONFIG.PitchSpeed
        end
        bv.Velocity = curDir * CONFIG.FlySpeed + Vector3.new(0, vy, 0)

        -- เอนตัวแนวนอนท่าเตะ
        local tilt = math.rad(CONFIG.TiltDeg) * math.min(el * 4, 1)
        bg.CFrame = CFrame.lookAt(root.Position, root.Position + curDir) * CFrame.Angles(-tilt, 0, 0)

        -- ตรวจโดนเป้า
        local now = os.clock()
        for _, t in ipairs(getTargets(root.Position)) do
            if t.mag <= CONFIG.HitRange and (not hit[t.char] or now - hit[t.char] > CONFIG.RehitDelay) then
                hit[t.char] = now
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

    while not done do task.wait() end

    pcall(function() conn:Disconnect() end)
    bv:Destroy()
    bg:Destroy()

    -- ลงพื้น: ตั้งตัวตรงแล้วลุก
    if root.Parent then
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        root.CFrame = CFrame.lookAt(root.Position, root.Position + curDir)
    end
    hum.AutoRotate = oldAutoRotate
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)

    lastUse = os.clock()
    busy, stopRequested = false, false
    setButton(false)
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

btn = Instance.new("TextButton")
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
notify("โหลด Dropkick Fly: กดเพื่อบิน กดซ้ำเพื่อหยุด")
print(("[Dropkick Fly] Speed=%d Descent=%d Pitch=%s Steer=%s Key=%s")
    :format(CONFIG.FlySpeed, CONFIG.Descent, tostring(CONFIG.PitchSteer), CONFIG.SteerMode, CONFIG.Key.Name))

end)

if not ok then
    warn("[Dropkick Fly] ERROR: " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Dropkick Error", Text = tostring(err):sub(1, 150), Duration = 10,
        })
    end)
end
