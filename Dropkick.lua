--[[
    Captain Hub🧢 | Dropkick (Half Punch)
    ปุ่ม Dropkick ลอยบนจอ (มือถือ) + กด Q (PC) | พุ่งเตะไปข้างหน้า
]]

local ok, err = pcall(function()

-- ═════════════ CONFIG ═════════════
local CONFIG = {
    Key          = Enum.KeyCode.Q,
    LungeSpeed   = 70,     -- ความเร็วพุ่ง (studs/s)
    LungeUp      = 18,     -- แรงกระโดดขึ้นตอนเริ่ม
    LungeTime    = 0.45,   -- เวลาพุ่ง (วินาที)
    Cooldown     = 1.2,
    HitRange     = 7,      -- ระยะที่นับว่าโดนเตะ
    TiltDeg      = 75,     -- องศาเอนตัวตอนเตะ (วางตัวแนวนอน)
    TargetBots   = true,
    TargetPlayers= true,
    TeamCheck    = false,
    ButtonText   = "Dropkick",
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

-- ═════════════ LOGIQUE ═════════════
local function dropkick()
    if busy or os.clock() - lastUse < CONFIG.Cooldown then return end
    local char, hum, root = getChar(), getHum(), getRoot()
    if not (char and hum and root) or hum.Health <= 0 then return end

    busy = true
    lastUse = os.clock()

    local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
    if look.Magnitude < 0.01 then look = Vector3.new(0, 0, -1) end
    look = look.Unit

    -- ล็อกเป้าที่ใกล้ที่สุดในกรวยด้านหน้า (ถ้ามี)
    local aim = look
    for _, t in ipairs(getTargets(root.Position)) do
        local dir = t.root.Position - root.Position
        local flat = Vector3.new(dir.X, 0, dir.Z)
        if flat.Magnitude > 0.1 and flat.Magnitude <= 35 and flat.Unit:Dot(look) > 0.5 then
            aim = flat.Unit
            break
        end
    end

    local oldAutoRotate, oldPlat = hum.AutoRotate, hum.PlatformStand
    hum.AutoRotate = false

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = aim * CONFIG.LungeSpeed + Vector3.new(0, CONFIG.LungeUp, 0)
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.P = 2e4
    bg.D = 800
    bg.Parent = root

    local hit = {}
    local start = os.clock()
    local conn
    conn = RunService.Heartbeat:Connect(function()
        local el = os.clock() - start
        if el >= CONFIG.LungeTime or not root.Parent then
            conn:Disconnect()
            return
        end
        local a = el / CONFIG.LungeTime
        -- แรงขึ้นช่วงต้น แล้วลดลงให้ตกลงมาเตะ
        local up = CONFIG.LungeUp * (1 - a * 1.8)
        bv.Velocity = aim * CONFIG.LungeSpeed + Vector3.new(0, up, 0)

        -- เอนตัวแนวนอนแบบเตะ
        local tilt = math.rad(CONFIG.TiltDeg) * math.min(a * 3, 1)
        bg.CFrame = CFrame.lookAt(root.Position, root.Position + aim) * CFrame.Angles(-tilt, 0, 0)

        -- ตรวจโดนเป้า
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
                -- ดันเป้าออกไปทางที่เตะ (ฝั่งเรา)
                pcall(function() t.root.AssemblyLinearVelocity = aim * 60 + Vector3.new(0, 25, 0) end)
            end
        end
    end)

    task.wait(CONFIG.LungeTime)
    pcall(function() conn:Disconnect() end)
    bv:Destroy()
    bg:Destroy()

    -- ลุกกลับ: ตั้งตัวให้ตรง
    if root.Parent then
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
    end
    hum.AutoRotate = oldAutoRotate
    hum.PlatformStand = oldPlat
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    busy = false
end

-- ═════════════ GUI ═════════════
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
btn.Position = UDim2.new(0, 14, 0.62, 0)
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

-- ลากปุ่มย้ายตำแหน่งได้ (กดค้างแล้วลาก) / แตะเพื่อเตะ
local dragging, moved, dragStart, startPos = false, false, nil, nil
btn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging, moved = true, false
        dragStart, startPos = input.Position, btn.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = input.Position - dragStart
        if d.Magnitude > 8 then moved = true end
        if moved then
            btn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end
end)
btn.MouseButton1Click:Connect(function()
    if moved then return end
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
notify("โหลด Dropkick แล้ว: กดปุ่ม Dropkick หรือ " .. CONFIG.Key.Name)
print(("[Dropkick] พร้อมใช้ | Speed=%d Range=%d Cooldown=%.1fs Key=%s")
    :format(CONFIG.LungeSpeed, CONFIG.HitRange, CONFIG.Cooldown, CONFIG.Key.Name))

end)

if not ok then
    warn("[Dropkick] ERROR: " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Dropkick Error", Text = tostring(err):sub(1, 150), Duration = 10,
        })
    end)
end
