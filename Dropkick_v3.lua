--[[
    Captain Hub🧢 | Dropkick v3 (Half Punch)
    พุ่งจนถึงพื้นแล้วหยุด | กดปุ่มซ้ำระหว่างพุ่งเพื่อหยุด | เลี้ยวตามจอย/กล้อง | PC กด Q
]]

local ok, err = pcall(function()

-- ═════════════ CONFIG ═════════════
local CONFIG = {
    Key          = Enum.KeyCode.Q,
    LungeSpeed   = 55,     -- ความเร็วพุ่งแนวราบ
    LungeUp      = 22,     -- แรงยกตัวตอนเริ่ม
    FallAccel    = 90,     -- แรงดึงลงระหว่างพุ่ง (เพิ่ม = ลงพื้นเร็ว/พุ่งสั้นลง)
    MaxFallSpeed = 80,
    MinAirTime   = 0.15,   -- กันตรวจพื้นตอนเพิ่งออกตัว
    MaxTime      = 3,      -- กันพุ่งไม่หยุด (วินาที)
    StopOnLand   = true,   -- true = หยุดเมื่อถึงพื้น
    TurnSpeed    = 7,
    SteerMode    = "Both", -- "Joystick" | "Camera" | "Both"
    Cooldown     = 0.8,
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
local busy, stopReq, lastUse = false, false, 0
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

local function onGround(char, hum, root)
    rayParams.FilterDescendantsInstances = { char }
    local reach = hum.HipHeight + root.Size.Y / 2 + 1.5
    local r = Workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rayParams)
    return r ~= nil
end

local function setButton(active)
    if not btn then return end
    btn.Text = active and "Stop" or CONFIG.ButtonText
end

-- ═════════════ LOGIQUE ═════════════
local function dropkick()
    -- กดซ้ำระหว่างพุ่ง = หยุด
    if busy then
        stopReq = true
        return
    end
    if os.clock() - lastUse < CONFIG.Cooldown then return end

    local char, hum, root = getChar(), getHum(), getRoot()
    if not (char and hum and root) or hum.Health <= 0 then return end

    busy, stopReq = true, false
    lastUse = os.clock()
    setButton(true)

    local curDir = getWantDir(hum) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
    local vy = CONFIG.LungeUp

    local oldAutoRotate = hum.AutoRotate
    hum.AutoRotate = false

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = curDir * CONFIG.LungeSpeed + Vector3.new(0, vy, 0)
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.P = 2e4
    bg.D = 800
    bg.Parent = root

    local hit = {}
    local start = os.clock()
    local finished = false

    local conn
    conn = RunService.Heartbeat:Connect(function(dt)
        local el = os.clock() - start
        local landed = CONFIG.StopOnLand and el >= CONFIG.MinAirTime and vy <= 0
            and onGround(char, hum, root)

        if stopReq or landed or el >= CONFIG.MaxTime or not root.Parent or hum.Health <= 0 then
            finished = true
            conn:Disconnect()
            return
        end

        -- เลี้ยวตามทิศที่หัน
        local want = getWantDir(hum)
        if want then
            local diff = want - curDir
            if diff.Magnitude > 0.015 then
                local alpha = 1 - math.exp(-CONFIG.TurnSpeed * dt)
                local nd = curDir:Lerp(want, alpha)
                if nd.Magnitude > 0.001 then curDir = nd.Unit end
            end
        end

        -- แรงโน้มถ่วงระหว่างพุ่ง
        vy = math.max(vy - CONFIG.FallAccel * dt, -CONFIG.MaxFallSpeed)
        bv.Velocity = curDir * CONFIG.LungeSpeed + Vector3.new(0, vy, 0)

        local tilt = math.rad(CONFIG.TiltDeg) * math.min(el * 6, 1)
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

    while not finished do task.wait() end

    bv:Destroy()
    bg:Destroy()

    if root.Parent then
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        root.CFrame = CFrame.lookAt(root.Position, root.Position + curDir)
    end
    hum.AutoRotate = oldAutoRotate
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)

    busy, stopReq = false, false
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
notify("โหลด Dropkick v3 แล้ว: กดซ้ำระหว่างพุ่งเพื่อหยุด")
print(("[Dropkick v3] Speed=%d Up=%d Fall=%d StopOnLand=%s Key=%s")
    :format(CONFIG.LungeSpeed, CONFIG.LungeUp, CONFIG.FallAccel,
        tostring(CONFIG.StopOnLand), CONFIG.Key.Name))

end)

if not ok then
    warn("[Dropkick v3] ERROR: " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Dropkick Error", Text = tostring(err):sub(1, 150), Duration = 10,
        })
    end)
end
