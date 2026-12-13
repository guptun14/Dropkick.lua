--[[
    Captain Hub🧢 | Dropkick v4 (Half Punch)
    บินแนวนอน เท้านำ หัวตาม | เลี้ยวตามจอย/กล้อง | หยุดเมื่อถึงพื้น/ชนกำแพง/กดปุ่ม Stop
]]

local ok, err = pcall(function()

-- ═════════════ CONFIG ═════════════
local CONFIG = {
    Key          = Enum.KeyCode.Q,       -- เริ่มบิน
    StopKey      = Enum.KeyCode.E,       -- หยุดบิน (PC)

    FlySpeed     = 85,    -- ความเร็วบิน (studs/s) ปรับให้เท่าคลิป
    LaunchUp     = 28,    -- แรงพุ่งขึ้นตอนเริ่ม
    LaunchTime   = 0.25,  -- ช่วงพุ่งขึ้น (วินาที)
    GlideDrop    = 7,     -- ค่อยๆ ลดระดับหลังพุ่ง (studs/s) เพิ่ม = ตกเร็วขึ้น
    MaxTime      = 2.5,   -- บินนานสุด
    MinFlight    = 0.3,   -- ก่อนเวลานี้ยังไม่เช็คพื้น

    GroundDist   = 4.5,   -- ระยะที่ถือว่าถึงพื้น
    WallDist     = 5,     -- ระยะที่ถือว่าชนกำแพง
    TurnSpeed    = 7,     -- ความไวในการเลี้ยว
    SteerMode    = "Both",-- "Joystick" | "Camera" | "Both"
    Cooldown     = 0.8,

    HitRange     = 7,
    TargetBots   = true,
    TargetPlayers= true,
    TeamCheck    = false,

    Accent       = Color3.fromRGB(255, 170, 0),
    ButtonPos    = UDim2.new(0, 14, 0.62, 0),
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
local flying, stopReq, lastUse = false, false, 0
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

-- ท่าบิน: เท้านำหน้า หัวอยู่ด้านหลัง หน้าหงายขึ้น
local function flyCFrame(pos, dir)
    local vY = -dir                      -- ทิศหัว = ด้านหลัง
    local vZ = Vector3.new(0, -1, 0)     -- หลังตัว (local +Z) ชี้ลง = หน้าหงายฟ้า
    local vX = vY:Cross(vZ)
    return CFrame.fromMatrix(pos, vX, vY, vZ)
end

-- ═════════════ LOGIQUE ═════════════
local function dropkick()
    if flying or os.clock() - lastUse < CONFIG.Cooldown then return end
    local char, hum, root = getChar(), getHum(), getRoot()
    if not (char and hum and root) or hum.Health <= 0 then return end

    flying, stopReq = true, false
    lastUse = os.clock()

    local curDir = getWantDir(hum) or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)

    local oldAutoRotate = hum.AutoRotate
    hum.AutoRotate = false
    hum.PlatformStand = true

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = curDir * CONFIG.FlySpeed + Vector3.new(0, CONFIG.LaunchUp, 0)
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.P = 3e4
    bg.D = 1000
    bg.CFrame = flyCFrame(root.Position, curDir)
    bg.Parent = root

    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { char }

    local hit = {}
    local start = os.clock()

    local conn
    conn = RunService.Heartbeat:Connect(function(dt)
        if not root.Parent or hum.Health <= 0 then
            stopReq = true
            return
        end
        local el = os.clock() - start
        if el >= CONFIG.MaxTime then stopReq = true end

        -- เลี้ยวตามทิศที่หัน
        local want = getWantDir(hum)
        if want and (want - curDir).Magnitude > 0.015 then
            local alpha = 1 - math.exp(-CONFIG.TurnSpeed * dt)
            local nd = curDir:Lerp(want, alpha)
            if nd.Magnitude > 0.001 then curDir = nd.Unit end
        end

        local vy = (el < CONFIG.LaunchTime) and CONFIG.LaunchUp or -CONFIG.GlideDrop
        bv.Velocity = curDir * CONFIG.FlySpeed + Vector3.new(0, vy, 0)
        bg.CFrame = flyCFrame(root.Position, curDir)

        -- ถึงพื้น / ชนกำแพง -> หยุด
        if el >= CONFIG.MinFlight then
            if Workspace:Raycast(root.Position, Vector3.new(0, -CONFIG.GroundDist, 0), rp) then
                stopReq = true
            end
            local w = Workspace:Raycast(root.Position, curDir * CONFIG.WallDist, rp)
            if w and not (w.Instance.Parent and w.Instance.Parent:FindFirstChildOfClass("Humanoid")) then
                stopReq = true
            end
        end

        -- เตะโดนเป้า
        for _, t in ipairs(getTargets(root.Position)) do
            if t.mag <= CONFIG.HitRange and not hit[t.char] then
                hit[t.char] = true
                for _, n in ipairs({ "RightFoot", "Right Leg", "LeftFoot", "Left Leg" }) do
                    local foot = char:FindFirstChild(n)
                    if foot and fti then
                        pcall(fti, foot, t.root, 0)
                        pcall(fti, foot, t.root, 1)
                    end
                end
                pcall(function() t.root.AssemblyLinearVelocity = curDir * 60 + Vector3.new(0, 25, 0) end)
            end
        end
    end)

    repeat task.wait() until stopReq
    pcall(function() conn:Disconnect() end)
    bv:Destroy()
    bg:Destroy()

    -- ลุกกลับมายืน
    if root.Parent then
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        local p = root.Position + Vector3.new(0, 2, 0)
        root.CFrame = CFrame.lookAt(p, p + curDir)
    end
    hum.PlatformStand = false
    hum.AutoRotate = oldAutoRotate
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    flying = false
end

local function stopFlight()
    if flying then stopReq = true end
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

local function makeButton(text, pos, textColor)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(92, 38)
    b.Position = pos
    b.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
    b.Text = text
    b.TextColor3 = textColor
    b.Font = Enum.Font.GothamBold
    b.TextSize = 14
    b.AutoButtonColor = false
    b.Parent = gui
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    local s = Instance.new("UIStroke", b)
    s.Color = CONFIG.Accent
    s.Thickness = 1.5
    local sc = Instance.new("UIScale", b)
    b.MouseButton1Click:Connect(function()
        sc.Scale = 0.85
        TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            { Scale = 1 }):Play()
    end)
    return b
end

local pos = CONFIG.ButtonPos
local btnKick = makeButton("Dropkick", pos, Color3.new(1, 1, 1))
local btnStop = makeButton("Stop",
    UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + 46),
    Color3.fromRGB(255, 90, 90))

btnKick.MouseButton1Click:Connect(function() task.spawn(dropkick) end)
btnStop.MouseButton1Click:Connect(stopFlight)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == CONFIG.Key then
        task.spawn(dropkick)
    elseif input.KeyCode == CONFIG.StopKey then
        stopFlight()
    end
end)

-- ═════════════ INIT ═════════════
notify("โหลด Dropkick v4 แล้ว | " .. CONFIG.Key.Name .. " = บิน, " .. CONFIG.StopKey.Name .. " = หยุด")
print(("[Dropkick v4] Speed=%d MaxTime=%.1fs Turn=%d Steer=%s | Key=%s Stop=%s")
    :format(CONFIG.FlySpeed, CONFIG.MaxTime, CONFIG.TurnSpeed, CONFIG.SteerMode,
        CONFIG.Key.Name, CONFIG.StopKey.Name))

end)

if not ok then
    warn("[Dropkick v4] ERROR: " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Dropkick Error", Text = tostring(err):sub(1, 150), Duration = 10,
        })
    end)
end
