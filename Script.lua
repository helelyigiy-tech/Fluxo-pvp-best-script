-- [[ AOID DELTA MOBILE MENU v4 | TABBED UI + THEMES + NEW MODULES ]]
-- GitHub Raw linki ile tek satirda calisir:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/KULLANICI/REPO/main/script.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil
local CoreGui = pcall(function() return game:GetService("CoreGui") end) and game:GetService("CoreGui") or nil
local VirtualUser = pcall(function() return game:GetService("VirtualUser") end) and game:GetService("VirtualUser") or nil

local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local prevMouseIconEnabled = UserInputService.MouseIconEnabled
if isMobile then
    pcall(function() UserInputService.MouseIconEnabled = false end)
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local environment = (getgenv and getgenv()) or _G

if environment.SilentAimState and type(environment.SilentAimState.Unload) == "function" then
    pcall(environment.SilentAimState.Unload)
end

for _, root in ipairs({playerGui, CoreGui}) do
    if root then
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("ScreenGui") and (
                child.Name == "VisualSettings"
                or child.Name:find("Aoid")
                or child.Name:find("Neverlose")
                or child.Name:find("NL_")
            ) then
                pcall(function() child:Destroy() end)
            end
        end
    end
end

local MouseModule, originalGet
do
    local ok, mod = pcall(function()
        return require(ReplicatedStorage:WaitForChild("ZexisShared", 5):WaitForChild("Modules", 5):WaitForChild("Mouse", 5))
    end)
    if ok and mod and type(mod.Get) == "function" then
        MouseModule = mod
        originalGet = mod.Get
    end
end

local random = Random.new()

local themes = {
    {name = "CYAN",   color = Color3.fromRGB(56, 189, 248),  glow = Color3.fromRGB(14, 116, 144)},
    {name = "RED",    color = Color3.fromRGB(251, 72, 108),  glow = Color3.fromRGB(159, 18, 57)},
    {name = "PURPLE", color = Color3.fromRGB(168, 85, 247),  glow = Color3.fromRGB(107, 33, 168)},
    {name = "GREEN",  color = Color3.fromRGB(52, 211, 153),  glow = Color3.fromRGB(6, 95, 70)},
    {name = "GOLD",   color = Color3.fromRGB(250, 204, 21),  glow = Color3.fromRGB(146, 64, 14)}
}
local themeIdx = 1

local settings = {
    -- Aim
    Enabled = true,
    AutoFire = false,
    AutoReload = true,
    NoRecoil = true,
    WallCheck = true,
    TeamCheck = true,
    RandomParts = false,
    Chance = 85,
    FOV = 160,
    Part = "Head",

    -- Visuals
    ESP = true,
    ESPBox = true,
    ESPSkeleton = true,
    ESPSnaplines = false,
    TargetTracer = true,
    ESPHeadDot = true,
    ESPHP = true,
    ESPDistance = true,
    ESPWeapon = true,
    HighlightESP = true,
    Tracers = true,
    Ring = true,
    FOVFill = false,
    Hitmarker = true,
    HitEffect = true,
    HitSound = true,
    KillSound = true,
    Transparency = 0,
    RGB = false,
    Color = themes[1].color,

    -- Movement
    SpinBot = false,
    SpinSpeed = 12,
    SpeedBoost = false,
    SpeedValue = 22,
    AutoJump = false,

    -- Guard
    SafeMode = true,
    AntiKick = true,
    AntiAFK = true
}

environment.SilentAimState = settings

local active = true
local connections = {}
local playerWatchConns = {}
local highlights = {}
local tracerParts = {}
local espObjects = {}
local linePool = {}
local lastHealthByPlayer = {}
local lastHitTick, lastKillTick, lastTracerTick, lastAutoFire, lastReloadTick, lastHmTick, lastJumpTick = 0, 0, 0, 0, 0, 0, 0
local lastKnownAmmo = nil
local originalWalkSpeed = nil
local lastCamLook = nil
local spinAngle = 0
local latestTargetPos = nil

local function connect(signal, callback)
    if not signal then return nil end
    local c = signal:Connect(callback)
    table.insert(connections, c)
    return c
end

local function onTap(guiObj, callback)
    if not guiObj then return end
    local lastFire = 0
    local function fire()
        local now = os.clock()
        if now - lastFire < 0.12 then return end
        lastFire = now
        task.spawn(callback)
    end

    if guiObj:IsA("GuiButton") then
        connect(guiObj.Activated, fire)
    else
        connect(guiObj.InputEnded, function(input)
            if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                fire()
            end
        end)
    end
end

local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props) do
        obj[k] = v
    end
    obj.Parent = parent
    return obj
end

local function tween(inst, info, props)
    if not inst then return end
    pcall(function() TweenService:Create(inst, info, props):Play() end)
end

local oldTracers = Workspace:FindFirstChild("ZexisTracers")
if oldTracers then pcall(function() oldTracers:Destroy() end) end
local worldFolder = new("Folder", {Name = "ZexisTracers"}, Workspace)

-- Sesler
local hitSoundObj = new("Sound", {Name = "AoidHitSound", SoundId = "rbxassetid://9119561046", Volume = 1.25}, SoundService)
local killSoundObj = new("Sound", {Name = "AoidKillSound", SoundId = "rbxassetid://6026984224", Volume = 1.5}, SoundService)

local function playHitSound()
    if not settings.HitSound or not hitSoundObj then return end
    if os.clock() - lastHitTick < 0.06 then return end
    lastHitTick = os.clock()
    pcall(function() hitSoundObj:Play() end)
end

local function playKillSound()
    if not settings.KillSound or not killSoundObj then return end
    if os.clock() - lastKillTick < 0.1 then return end
    lastKillTick = os.clock()
    pcall(function() killSoundObj:Play() end)
end

-- ANA GUI
local guiParent = (CoreGui and pcall(function() return CoreGui:GetChildren() end)) and CoreGui or playerGui
local gui = new("ScreenGui", {
    Name = "AoidDeltaSafeGui",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 2147483647,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, guiParent)

-- FOV Çemberi
local circle = new("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(settings.FOV * 2, settings.FOV * 2),
    BackgroundColor3 = settings.Color,
    BackgroundTransparency = 0.9,
    ZIndex = 4
}, gui)
new("UICorner", {CornerRadius = UDim.new(1, 0)}, circle)
local outline = new("UIStroke", {Thickness = 1.8, Color = settings.Color}, circle)

-- Hitmarker UI
local hitFlashGui = new("Frame", {
    Name = "HitmarkerUI",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(36, 36),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 99999
}, gui)

local hmBars = {}
for _, rot in ipairs({45, -45}) do
    local bar = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(24, 3),
        BackgroundColor3 = settings.Color,
        BorderSizePixel = 0,
        Rotation = rot,
        ZIndex = 100000
    }, hitFlashGui)
    table.insert(hmBars, bar)
end

local hmToken = 0
local function triggerHitFlash(isKill)
    if not settings.Hitmarker and not settings.HitEffect then return end
    if os.clock() - lastHmTick < 0.04 then return end
    lastHmTick = os.clock()
    hmToken += 1
    local myToken = hmToken

    local col = isKill and Color3.fromRGB(255, 65, 65) or settings.Color
    for _, b in ipairs(hmBars) do
        b.BackgroundColor3 = col
    end

    if settings.Hitmarker then
        hitFlashGui.Size = isKill and UDim2.fromOffset(42, 42) or UDim2.fromOffset(32, 32)
        hitFlashGui.Visible = true
        task.delay(0.18, function()
            if myToken == hmToken and hitFlashGui then
                hitFlashGui.Visible = false
            end
        end)
    end
end

local function spawnBulletTracer(targetPos, accentColor)
    if not settings.Tracers or typeof(targetPos) ~= "Vector3" or not worldFolder then return end
    if #tracerParts > 25 then return end
    local now = os.clock()
    if now - lastTracerTick < 0.07 then return end
    lastTracerTick = now

    local cam = Workspace.CurrentCamera
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local origin = (hrp and (hrp.Position + Vector3.new(0, 1.4, 0))) or (cam and cam.CFrame.Position)
    if not origin then return end

    local delta = targetPos - origin
    local dist = delta.Magnitude
    if dist < 0.5 then return end
    local len = math.clamp(dist, 0.5, 1500)

    local beam = new("Part", {
        Name = "BulletTracer",
        Anchored = true,
        CanCollide = false,
        CanTouch = false,
        CanQuery = false,
        Material = Enum.Material.Neon,
        Color = accentColor or settings.Color,
        Transparency = 0.2,
        Size = Vector3.new(0.1, 0.1, len),
        CFrame = CFrame.lookAt(origin, targetPos) * CFrame.new(0, 0, -len * 0.5)
    }, worldFolder)

    table.insert(tracerParts, beam)
    tween(beam, TweenInfo.new(0.22), {Transparency = 1})
    task.delay(0.24, function()
        for i, v in ipairs(tracerParts) do
            if v == beam then table.remove(tracerParts, i); break end
        end
        pcall(function() beam:Destroy() end)
    end)
end

local function spawnHitEffect(pos)
    if not settings.HitEffect or typeof(pos) ~= "Vector3" or not worldFolder then return end

    local ring = new("Part", {
        Name = "HitMarkerPart",
        Shape = Enum.PartType.Ball,
        Anchored = true,
        CanCollide = false,
        CanTouch = false,
        CanQuery = false,
        Material = Enum.Material.Neon,
        Color = settings.Color,
        Transparency = 0.15,
        Size = Vector3.new(0.4, 0.4, 0.4),
        Position = pos
    }, worldFolder)
    tween(ring, TweenInfo.new(0.2), {Size = Vector3.new(1.5, 1.5, 1.5), Transparency = 1})
    task.delay(0.22, function() pcall(function() ring:Destroy() end) end)

    for _ = 1, 2 do
        local off = Vector3.new(math.random(-3, 3) * 0.1, math.random(1, 4) * 0.1, math.random(-3, 3) * 0.1)
        local p = new("Part", {
            Shape = Enum.PartType.Ball,
            Anchored = true,
            CanCollide = false,
            CanTouch = false,
            CanQuery = false,
            Material = Enum.Material.Neon,
            Color = Color3.new(1, 1, 1),
            Size = Vector3.new(0.22, 0.22, 0.22),
            Position = pos + off
        }, worldFolder)
        tween(p, TweenInfo.new(0.24), {
            Position = pos + off + Vector3.new(off.X, -0.4, off.Z),
            Size = Vector3.new(0.05, 0.05, 0.05),
            Transparency = 1
        })
        task.delay(0.26, function() pcall(function() p:Destroy() end) end)
    end
end

local espLayer = new("Frame", {Name = "ESPLayer", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6}, gui)
local lineLayer = new("Frame", {Name = "LineLayer", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 7}, gui)

-- Sağ Üst Dokunmatik NL Butonu
local toggleBtn = new("TextButton", {
    Name = "MenuToggleBtn",
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -18, 0, 16),
    Size = UDim2.fromOffset(78, 38),
    BackgroundColor3 = Color3.fromRGB(13, 18, 30),
    Text = "NL",
    TextColor3 = settings.Color,
    Font = Enum.Font.GothamBlack,
    TextSize = 17,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 999999
}, gui)
new("UICorner", {CornerRadius = UDim.new(0, 10)}, toggleBtn)
local toggleStroke = new("UIStroke", {Color = settings.Color, Thickness = 1.8}, toggleBtn)
new("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 34, 56)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 15, 25))
    }),
    Rotation = 90
}, toggleBtn)

-- Şık Sekmeli Ana Menü
local centerWin = new("Frame", {
    Name = "CenterWin",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(472, 388),
    BackgroundColor3 = Color3.fromRGB(9, 13, 22),
    BackgroundTransparency = 0.02,
    BorderSizePixel = 0,
    Active = true,
    Visible = true,
    ZIndex = 500
}, gui)
new("UICorner", {CornerRadius = UDim.new(0, 14)}, centerWin)
local winStroke = new("UIStroke", {Color = settings.Color, Thickness = 1.8}, centerWin)
new("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 23, 38)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 11, 19))
    }),
    Rotation = 135
}, centerWin)

local header = new("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundColor3 = Color3.fromRGB(14, 20, 34),
    BorderSizePixel = 0,
    Active = true,
    ZIndex = 505
}, centerWin)
new("UICorner", {CornerRadius = UDim.new(0, 14)}, header)

local headerBottomMask = new("Frame", {
    Position = UDim2.new(0, 0, 1, -10),
    Size = UDim2.new(1, 0, 0, 10),
    BackgroundColor3 = Color3.fromRGB(14, 20, 34),
    BorderSizePixel = 0,
    ZIndex = 504
}, header)

local headerDivider = new("Frame", {
    Position = UDim2.new(0, 10, 1, -1),
    Size = UDim2.new(1, -20, 0, 1),
    BackgroundColor3 = Color3.fromRGB(28, 39, 62),
    BorderSizePixel = 0,
    ZIndex = 506
}, header)

local titleAccent = new("Frame", {
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.new(0, 14, 0.5, 0),
    Size = UDim2.fromOffset(4, 20),
    BackgroundColor3 = settings.Color,
    BorderSizePixel = 0,
    ZIndex = 507
}, header)
new("UICorner", {CornerRadius = UDim.new(1, 0)}, titleAccent)

new("TextLabel", {
    Position = UDim2.fromOffset(24, 0),
    Size = UDim2.new(0.55, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "AOID  •  NEVERLOSE v4",
    TextColor3 = Color3.fromRGB(244, 247, 255),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBlack,
    TextSize = 13,
    ZIndex = 507
}, header)

local statusBadge = new("TextLabel", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -48, 0.5, 0),
    Size = UDim2.fromOffset(118, 24),
    BackgroundColor3 = Color3.fromRGB(20, 29, 48),
    Text = "GUARD • ACTIVE",
    TextColor3 = settings.Color,
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    BorderSizePixel = 0,
    ZIndex = 508
}, header)
new("UICorner", {CornerRadius = UDim.new(0, 7)}, statusBadge)
local badgeStroke = new("UIStroke", {Color = Color3.fromRGB(36, 51, 80), Thickness = 1}, statusBadge)

local closeBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -12, 0.5, 0),
    Size = UDim2.fromOffset(28, 28),
    Text = "✕",
    TextColor3 = Color3.fromRGB(235, 240, 255),
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    BackgroundColor3 = Color3.fromRGB(30, 38, 56),
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 510
}, header)
new("UICorner", {CornerRadius = UDim.new(0, 8)}, closeBtn)

-- Sekme Çubuğu
local tabBar = new("Frame", {
    Name = "TabBar",
    Position = UDim2.fromOffset(12, 52),
    Size = UDim2.new(1, -24, 0, 32),
    BackgroundColor3 = Color3.fromRGB(13, 18, 31),
    BorderSizePixel = 0,
    ZIndex = 506
}, centerWin)
new("UICorner", {CornerRadius = UDim.new(0, 9)}, tabBar)
new("UIStroke", {Color = Color3.fromRGB(26, 36, 56), Thickness = 1}, tabBar)

local tabNames = {"AIM", "VISUALS", "MOVE", "GUARD"}
local tabFrames = {}
local tabButtons = {}
local currentTab = "AIM"

for idx, tName in ipairs(tabNames) do
    local tBtn = new("TextButton", {
        Size = UDim2.new(0.25, -4, 1, -4),
        Position = UDim2.new((idx - 1) * 0.25, 2, 0, 2),
        BackgroundColor3 = (tName == currentTab) and Color3.fromRGB(24, 43, 72) or Color3.fromRGB(17, 23, 38),
        Text = tName,
        TextColor3 = (tName == currentTab) and settings.Color or Color3.fromRGB(165, 178, 206),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Active = true,
        ZIndex = 508
    }, tabBar)
    new("UICorner", {CornerRadius = UDim.new(0, 7)}, tBtn)
    tabButtons[tName] = tBtn

    local tPage = new("ScrollingFrame", {
        Name = "Page_" .. tName,
        Position = UDim2.fromOffset(12, 92),
        Size = UDim2.new(1, -24, 1, -102),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = settings.Color,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = (tName == currentTab),
        ZIndex = 507
    }, centerWin)
    tabFrames[tName] = tPage
end

local function switchTab(name)
    currentTab = name
    for _, n in ipairs(tabNames) do
        local isSel = (n == name)
        tabFrames[n].Visible = isSel
        tabFrames[n].CanvasPosition = Vector2.zero
        tabButtons[n].BackgroundColor3 = isSel and Color3.fromRGB(24, 43, 72) or Color3.fromRGB(17, 23, 38)
        tabButtons[n].TextColor3 = isSel and settings.Color or Color3.fromRGB(165, 178, 206)
    end
end

for _, n in ipairs(tabNames) do
    onTap(tabButtons[n], function() switchTab(n) end)
end

-- Menü Aç / Kapa Kontrolü
local menuOpen = true
local function setMenu(state)
    menuOpen = state
    centerWin.Visible = state
    if state then
        centerWin.Position = UDim2.fromScale(0.5, 0.5)
    end
    toggleBtn.BackgroundColor3 = state and Color3.fromRGB(20, 38, 64) or Color3.fromRGB(13, 18, 30)
end

local function flipMenu()
    setMenu(not menuOpen)
end

onTap(toggleBtn, flipMenu)
onTap(closeBtn, function() setMenu(false) end)

connect(UserInputService.InputBegan, function(input, processed)
    if not processed and (input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.Insert) then
        flipMenu()
    end
end)

-- Sürükleme (Header üzerinden akıcı drag)
local dragging = false
local dragInput = nil
local dragOrigin = Vector2.zero
local winOrigin = UDim2.fromScale(0.5, 0.5)

connect(header.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragInput = input
        dragOrigin = input.Position
        winOrigin = centerWin.Position
    end
end)

connect(UserInputService.InputChanged, function(input)
    if dragging and input == dragInput and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragOrigin
        local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local maxX = math.max(120, vp.X * 0.5)
        local maxY = math.max(120, vp.Y * 0.5)
        local nx = math.clamp(winOrigin.X.Offset + delta.X, -maxX, maxX)
        local ny = math.clamp(winOrigin.Y.Offset + delta.Y, -maxY, maxY)
        centerWin.Position = UDim2.new(winOrigin.X.Scale, nx, winOrigin.Y.Scale, ny)
    end
end)

connect(UserInputService.InputEnded, function(input)
    if input == dragInput then
        dragging = false
        dragInput = nil
    end
end)

-- Sekme İçi Grid Yardımcıları
local tabSlots = {AIM = 0, VISUALS = 0, MOVE = 0, GUARD = 0}
local toggleSyncs = {}
local numSyncs = {}

local function nextTabSlot(tabName)
    local i = tabSlots[tabName]
    tabSlots[tabName] += 1
    local col = i % 2
    local row = math.floor(i / 2)
    return UDim2.fromOffset(col * 228, row * 36)
end

local function makeCell(tabName, title)
    local parentPage = tabFrames[tabName]
    local cell = new("Frame", {
        Position = nextTabSlot(tabName),
        Size = UDim2.fromOffset(220, 30),
        BackgroundColor3 = Color3.fromRGB(16, 22, 36),
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 512
    }, parentPage)
    new("UICorner", {CornerRadius = UDim.new(0, 8)}, cell)
    new("UIStroke", {Color = Color3.fromRGB(27, 37, 58), Thickness = 1}, cell)

    new("TextLabel", {
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.fromOffset(128, 30),
        BackgroundTransparency = 1,
        Text = title,
        TextColor3 = Color3.fromRGB(232, 238, 252),
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 513
    }, cell)

    return cell
end

local function addToggle(tabName, title, key)
    local cell = makeCell(tabName, title)
    local btn = new("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(72, 20),
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Active = true,
        ZIndex = 515
    }, cell)
    new("UICorner", {CornerRadius = UDim.new(0, 6)}, btn)

    local function sync()
        local on = settings[key]
        btn.Text = on and "ON" or "OFF"
        btn.BackgroundColor3 = on and Color3.fromRGB(14, 134, 162) or Color3.fromRGB(34, 43, 63)
    end
    toggleSyncs[key] = sync
    sync()

    local function toggleVal()
        settings[key] = not settings[key]
        sync()
    end
    onTap(btn, toggleVal)
    onTap(cell, toggleVal)
end

local function refreshAllUI()
    for _, fn in pairs(toggleSyncs) do pcall(fn) end
    for _, fn in pairs(numSyncs) do pcall(fn) end
end

local function addNumber(tabName, title, key, minVal, maxVal, isInt)
    local cell = makeCell(tabName, title)
    local box = new("TextBox", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(72, 20),
        BackgroundColor3 = Color3.fromRGB(28, 36, 54),
        TextColor3 = Color3.fromRGB(245, 248, 255),
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        Text = tostring(settings[key]),
        ClearTextOnFocus = false,
        BorderSizePixel = 0,
        ZIndex = 515
    }, cell)
    new("UICorner", {CornerRadius = UDim.new(0, 6)}, box)

    numSyncs[key] = function()
        box.Text = tostring(settings[key])
    end

    connect(box.FocusLost, function()
        local n = tonumber(box.Text)
        if n and n == n then
            n = math.clamp(n, minVal, maxVal)
            settings[key] = isInt and math.floor(n + 0.5) or n
        end
        box.Text = tostring(settings[key])
    end)
end

-- AIM SEKMESİ
addToggle("AIM", "Silent Aim", "Enabled")
addToggle("AIM", "Auto Fire", "AutoFire")
addToggle("AIM", "Auto Reload", "AutoReload")
addToggle("AIM", "No Recoil", "NoRecoil")
addToggle("AIM", "Wall Check", "WallCheck")
addToggle("AIM", "Team Check", "TeamCheck")
addToggle("AIM", "Random Part", "RandomParts")
addNumber("AIM", "Hit Chance", "Chance", 0, 100, true)
addNumber("AIM", "FOV Radius", "FOV", 10, 1000, true)

local parts = {
    "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso",
    "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"
}
local partIdx = 1
local partCell = makeCell("AIM", "Target Part")
local partBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(28, 36, 54),
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    Text = settings.Part,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, partCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, partBtn)

local function nextPart()
    partIdx = partIdx % #parts + 1
    settings.Part = parts[partIdx]
    partBtn.Text = settings.Part
end
onTap(partBtn, nextPart)
onTap(partCell, nextPart)

-- VISUALS SEKMESİ
addToggle("VISUALS", "ESP Master", "ESP")
addToggle("VISUALS", "ESP Box", "ESPBox")
addToggle("VISUALS", "ESP Skeleton", "ESPSkeleton")
addToggle("VISUALS", "ESP Head Dot", "ESPHeadDot")
addToggle("VISUALS", "ESP Snaplines", "ESPSnaplines")
addToggle("VISUALS", "Target Tracer", "TargetTracer")
addToggle("VISUALS", "ESP HP", "ESPHP")
addToggle("VISUALS", "ESP Dist", "ESPDistance")
addToggle("VISUALS", "ESP Weapon", "ESPWeapon")
addToggle("VISUALS", "ESP Highlight", "HighlightESP")
addToggle("VISUALS", "Bullet Tracers", "Tracers")
addToggle("VISUALS", "FOV Circle", "Ring")
addToggle("VISUALS", "FOV Fill", "FOVFill")
addToggle("VISUALS", "Hitmarker", "Hitmarker")
addToggle("VISUALS", "Hit Effect", "HitEffect")
addToggle("VISUALS", "Hit Sound", "HitSound")
addToggle("VISUALS", "Kill Sound", "KillSound")
addToggle("VISUALS", "Rainbow", "RGB")

local themeCell = makeCell("VISUALS", "Theme Color")
local themeBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(28, 36, 54),
    TextColor3 = themes[themeIdx].color,
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    Text = themes[themeIdx].name,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, themeCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, themeBtn)

local function nextTheme()
    themeIdx = themeIdx % #themes + 1
    settings.RGB = false
    settings.Color = themes[themeIdx].color
    themeBtn.Text = themes[themeIdx].name
    themeBtn.TextColor3 = themes[themeIdx].color
    if toggleSyncs.RGB then toggleSyncs.RGB() end
end
onTap(themeBtn, nextTheme)
onTap(themeCell, nextTheme)

-- MOVE SEKMESİ
addToggle("MOVE", "Spin Bot", "SpinBot")
addNumber("MOVE", "Spin Speed", "SpinSpeed", 1, 60, true)
addToggle("MOVE", "Speed Boost", "SpeedBoost")
addNumber("MOVE", "Walk Speed", "SpeedValue", 16, 40, true)
addToggle("MOVE", "Auto Jump", "AutoJump")

-- GUARD SEKMESİ
addToggle("GUARD", "Anti-Kick Guard", "AntiKick")
addToggle("GUARD", "Safe Guard", "SafeMode")
addToggle("GUARD", "Anti-AFK", "AntiAFK")

local legitCell = makeCell("GUARD", "Legit Profile")
local legitBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(24, 82, 122),
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    Text = "APPLY",
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, legitCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, legitBtn)

local function applyLegitPreset()
    settings.SafeMode = true
    settings.AntiKick = true
    settings.AutoFire = false
    settings.SpinBot = false
    settings.SpeedBoost = false
    settings.WallCheck = true
    settings.Chance = 75
    settings.FOV = 120
    refreshAllUI()
end
onTap(legitBtn, applyLegitPreset)
onTap(legitCell, applyLegitPreset)

local rageCell = makeCell("GUARD", "Full Profile")
local rageBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(132, 34, 96),
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    Text = "APPLY",
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, rageCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, rageBtn)

local function applyRagePreset()
    settings.Enabled = true
    settings.AutoFire = true
    settings.AutoReload = true
    settings.NoRecoil = true
    settings.Chance = 100
    settings.FOV = 240
    refreshAllUI()
end
onTap(rageBtn, applyRagePreset)
onTap(rageCell, applyRagePreset)

local panicCell = makeCell("GUARD", "Panic Hide")
local panicBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(161, 98, 7),
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 9,
    Text = "HIDE",
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, panicCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, panicBtn)

local function triggerPanic()
    settings.ESP = false
    settings.HighlightESP = false
    settings.Tracers = false
    settings.Ring = false
    settings.AutoFire = false
    settings.SpinBot = false
    refreshAllUI()
    setMenu(false)
end
onTap(panicBtn, triggerPanic)
onTap(panicCell, triggerPanic)

local unloadCell = makeCell("GUARD", "Script")
local unloadBtn = new("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -6, 0.5, 0),
    Size = UDim2.fromOffset(72, 20),
    BackgroundColor3 = Color3.fromRGB(153, 27, 27),
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 10,
    Text = "UNLOAD",
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Active = true,
    ZIndex = 515
}, unloadCell)
new("UICorner", {CornerRadius = UDim.new(0, 6)}, unloadBtn)

local maxRows = 1
for _, count in pairs(tabSlots) do
    local r = math.ceil(count / 2)
    if r > maxRows then maxRows = r end
end
centerWin.Size = UDim2.fromOffset(472, math.clamp(98 + maxRows * 36 + 14, 210, 396))

-- Hasar / Öldürme Dinleyicileri
local function getHP(hum)
    local health = hum:GetAttribute("Health")
    if type(health) == "number" then return math.max(0, health) end
    return math.max(0, hum.Health)
end

local function onEnemyHealthDelta(other, hum)
    if not active or not hum or other == player then return end
    local curHp = getHP(hum)
    local prevHp = lastHealthByPlayer[other]
    if type(prevHp) == "number" and curHp < prevHp then
        local killed = (curHp <= 0 and prevHp > 0)
        playHitSound()
        triggerHitFlash(killed)
        local root = hum.Parent and (hum.Parent:FindFirstChild("Head") or hum.Parent:FindFirstChild("HumanoidRootPart"))
        if root then
            spawnHitEffect(root.Position)
        end
        if killed then
            playKillSound()
        end
    end
    lastHealthByPlayer[other] = curHp
end

local function bindPlayerHealth(other)
    if other == player then return end
    if playerWatchConns[other] then
        for _, c in ipairs(playerWatchConns[other]) do pcall(function() c:Disconnect() end) end
    end
    playerWatchConns[other] = {}

    local function attachChar(char)
        if not char then return end
        local hum = char:WaitForChild("Humanoid", 5)
        if not hum then return end
        lastHealthByPlayer[other] = getHP(hum)
        table.insert(playerWatchConns[other], hum.HealthChanged:Connect(function()
            onEnemyHealthDelta(other, hum)
        end))
        table.insert(playerWatchConns[other], hum:GetAttributeChangedSignal("Health"):Connect(function()
            onEnemyHealthDelta(other, hum)
        end))
    end

    if other.Character then
        task.spawn(attachChar, other.Character)
    end
    table.insert(playerWatchConns[other], other.CharacterAdded:Connect(function(char)
        task.spawn(attachChar, char)
    end))
end

for _, plr in ipairs(Players:GetPlayers()) do
    bindPlayerHealth(plr)
end
connect(Players.PlayerAdded, bindPlayerHealth)
connect(Players.PlayerRemoving, function(plr)
    lastHealthByPlayer[plr] = nil
    if playerWatchConns[plr] then
        for _, c in ipairs(playerWatchConns[plr]) do pcall(function() c:Disconnect() end) end
        playerWatchConns[plr] = nil
    end
end)

-- Anti-Kick Guard & Anti-AFK
local function engageGuardFallback()
    if not settings.AntiKick then return end
    settings.AutoFire = false
    settings.SpinBot = false
    settings.SpeedBoost = false
    settings.AutoJump = false
    settings.SafeMode = true
    refreshAllUI()
end

connect(GuiService.ErrorMessageChanged, function(msg)
    if active and settings.AntiKick and type(msg) == "string" and #msg > 0 then
        engageGuardFallback()
    end
end)

connect(player.Idled, function()
    if active and settings.AntiAFK and VirtualUser then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end)

-- Silent Aim Mantığı
local aliases = {
    UpperTorso = "Torso", LowerTorso = "Torso",
    LeftUpperArm = "Left Arm", RightUpperArm = "Right Arm",
    LeftUpperLeg = "Left Leg", RightUpperLeg = "Right Leg"
}

local function eligible(other)
    if other == player then return nil end
    if settings.TeamCheck and player.Team and other.Team == player.Team
        and not player.Neutral and not other.Neutral then return nil end
    local model = other.Character
    local humanoid = model and model:FindFirstChildOfClass("Humanoid")
    if not humanoid then return nil end
    if getHP(humanoid) <= 0 or humanoid:GetAttribute("Dead") == true then return nil end
    local own = player.Character
    local map = own and own:GetAttribute("CurrentMap")
    if map ~= nil and model:GetAttribute("CurrentMap") ~= map then return nil end
    return model
end

local function resolve(model, name)
    local part = model:FindFirstChild(name)
    if not part and aliases[name] then part = model:FindFirstChild(aliases[name]) end
    return part and part:IsA("BasePart") and part or nil
end

local function choosePart(model)
    if not settings.RandomParts then return resolve(model, settings.Part) end
    local available, seen = {}, {}
    for _, name in ipairs(parts) do
        local part = resolve(model, name)
        if part and not seen[part] then
            seen[part] = true
            table.insert(available, part)
        end
    end
    if #available > 0 then return available[random:NextInteger(1, #available)] end
    return nil
end

local function findTarget(range)
    local camera, own = Workspace.CurrentCamera, player.Character
    if not camera or not own then return nil end
    local center = camera.ViewportSize / 2
    local bestDistance, result = settings.FOV, nil
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {own, worldFolder}
    params.IgnoreWater = true

    for _, other in ipairs(Players:GetPlayers()) do
        local model = eligible(other)
        if not model then continue end
        local part = choosePart(model)
        if not part then continue end
        local position = part.Position
        local delta = position - camera.CFrame.Position
        if delta.Magnitude > range or delta.Magnitude < 0.001 then continue end
        local projected, visible = camera:WorldToViewportPoint(position)
        if not visible or projected.Z <= 0 then continue end
        local distance = (Vector2.new(projected.X, projected.Y) - center).Magnitude
        if distance >= bestDistance then continue end
        if settings.WallCheck or settings.SafeMode or settings.AntiKick then
            local hit = Workspace:Raycast(camera.CFrame.Position, delta, params)
            if hit and not hit.Instance:IsDescendantOf(model) then continue end
        end
        bestDistance, result = distance, position
    end
    latestTargetPos = result
    return result
end

local replacement
if MouseModule and originalGet then
    replacement = function(self, range, ...)
        local results = table.pack(originalGet(self, range, ...))
        local cap = (settings.SafeMode or settings.AntiKick) and math.min(settings.Chance, 88) or settings.Chance
        if active and settings.Enabled and typeof(results[1]) == "Vector3"
            and random:NextNumber(0, 100) < cap then
            local ok, position = pcall(findTarget, type(range) == "number" and range or 500)
            if ok and position then
                results[1] = position
                spawnBulletTracer(position, settings.RGB and Color3.fromHSV((os.clock() * 0.15) % 1, 1, 1) or settings.Color)
            end
        end
        return table.unpack(results, 1, results.n)
    end
    MouseModule.Get = replacement
end

-- Scope & Reload Yardımcıları
local function isScoped(cam)
    if not cam then return false end
    if cam.FieldOfView < 62 then return true end
    local char = player.Character
    if char then
        for _, attr in ipairs({"Scoped", "Aiming", "IsAiming", "Zoomed", "ADS"}) do
            if char:GetAttribute(attr) == true then return true end
        end
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then
                for _, attr in ipairs({"Scoped", "Aiming", "IsAiming", "Zoomed", "ADS"}) do
                    if tool:GetAttribute(attr) == true then return true end
                end
            end
        end
    end
    return false
end

local function triggerReload()
    local reloadCooldown = (settings.SafeMode or settings.AntiKick) and 1.4 or 0.9
    if os.clock() - lastReloadTick < reloadCooldown then return end
    lastReloadTick = os.clock()

    local char = player.Character
    if char then
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then
                local rem = tool:FindFirstChildWhichIsA("RemoteEvent", true)
                if rem and (rem.Name:lower():find("reload") or rem.Name:lower():find("r")) then
                    pcall(function() rem:FireServer() end)
                end
            end
        end
    end

    if VirtualInputManager and not isMobile then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.R, false, game)
            task.delay(0.05, function()
                pcall(function()
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.R, false, game)
                end)
            end)
        end)
    end
end

local function checkAutoReload()
    if not settings.AutoReload then return end
    local char = player.Character
    if not char then return end

    local ammoEmpty = false
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") then
            for _, attr in ipairs({"Ammo", "CurrentAmmo", "Magazine", "Mag", "Clip"}) do
                local val = tool:GetAttribute(attr)
                if type(val) == "number" then
                    if lastKnownAmmo and lastKnownAmmo > 0 and val == 0 then
                        ammoEmpty = true
                    end
                    lastKnownAmmo = val
                    if val <= 0 then
                        ammoEmpty = true
                    end
                end
            end
            for _, child in ipairs(tool:GetDescendants()) do
                if (child:IsA("IntValue") or child:IsA("NumberValue"))
                    and (child.Name:lower():find("ammo") or child.Name:lower():find("mag") or child.Name:lower():find("clip")) then
                    if child.Value <= 0 then
                        ammoEmpty = true
                    end
                end
            end
        end
    end

    if ammoEmpty then
        triggerReload()
    end
end

-- ESP 2D Yardımcıları
local lineCursor = 0
local function resetLines() lineCursor = 0 end

local function draw2DLine(p1, p2, color, thickness)
    if not p1 or not p2 then return end
    local diff = p2 - p1
    local len = diff.Magnitude
    if len < 2 then return end
    lineCursor += 1
    local frame = linePool[lineCursor]
    if not frame then
        frame = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = 7}, lineLayer)
        linePool[lineCursor] = frame
    end
    local mid = (p1 + p2) * 0.5
    frame.Position = UDim2.fromOffset(mid.X, mid.Y)
    frame.Size = UDim2.fromOffset(len, thickness or 1.5)
    frame.Rotation = math.deg(math.atan2(diff.Y, diff.X))
    frame.BackgroundColor3 = color
    frame.Visible = true
end

local function hideUnusedLines()
    for i = lineCursor + 1, #linePool do
        if linePool[i] then linePool[i].Visible = false end
    end
end

local function getEspEntry(plr)
    if espObjects[plr] then return espObjects[plr] end
    local box = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, ZIndex = 6}, espLayer)
    local stroke = new("UIStroke", {Thickness = 1.5, Color = settings.Color}, box)
    local headDot = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = settings.Color,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 7
    }, espLayer)
    new("UICorner", {CornerRadius = UDim.new(1, 0)}, headDot)

    local hpBg = new("Frame", {BackgroundColor3 = Color3.fromRGB(20, 20, 28), BorderSizePixel = 0, Visible = false, ZIndex = 6}, espLayer)
    local hpFill = new("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 0, 1, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(60, 255, 120),
        BorderSizePixel = 0,
        ZIndex = 7
    }, hpBg)
    local hpText = new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 1),
        Size = UDim2.fromOffset(210, 14),
        BackgroundTransparency = 1,
        TextColor3 = Color3.new(1, 1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        Visible = false,
        ZIndex = 8
    }, espLayer)
    espObjects[plr] = {Box = box, Stroke = stroke, HeadDot = headDot, HPBg = hpBg, HPFill = hpFill, HPText = hpText}
    return espObjects[plr]
end

local function hideEspEntry(entry)
    if not entry then return end
    if entry.Box then entry.Box.Visible = false end
    if entry.HeadDot then entry.HeadDot.Visible = false end
    if entry.HPBg then entry.HPBg.Visible = false end
    if entry.HPText then entry.HPText.Visible = false end
end

local function projectPart(cam, char, names)
    for _, name in ipairs(names) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            local pt, vis = cam:WorldToViewportPoint(part.Position)
            if vis and pt.Z > 0 then return Vector2.new(pt.X, pt.Y) end
        end
    end
    return nil
end

local function getEquippedToolName(model)
    local tool = model and model:FindFirstChildWhichIsA("Tool")
    return tool and tool.Name or nil
end

-- Spin Bot, Speed Boost & Auto Jump
local lastSpinTick = 0
connect(RunService.Heartbeat, function(dt)
    if not active then return end
    local t = os.clock()
    local char = player.Character
    local humLocal = char and char:FindFirstChildOfClass("Humanoid")
    local hrpLocal = char and char:FindFirstChild("HumanoidRootPart")

    if humLocal then
        if originalWalkSpeed == nil then
            originalWalkSpeed = humLocal.WalkSpeed
        end
        if settings.SpeedBoost and humLocal.Health > 0 then
            local maxSpd = settings.AntiKick and 24 or (settings.SafeMode and 28 or 40)
            pcall(function() humLocal.WalkSpeed = math.min(settings.SpeedValue, maxSpd) end)
        elseif originalWalkSpeed and humLocal.WalkSpeed ~= originalWalkSpeed and not settings.SpeedBoost then
            pcall(function() humLocal.WalkSpeed = originalWalkSpeed end)
        end

        if settings.AutoJump and humLocal.Health > 0 and humLocal.FloorMaterial ~= Enum.Material.Air then
            local jumpCd = (settings.SafeMode or settings.AntiKick) and 0.35 or 0.16
            if t - lastJumpTick > jumpCd then
                lastJumpTick = t
                pcall(function() humLocal.Jump = true end)
            end
        end
    end

    if settings.SpinBot and char and hrpLocal and humLocal and humLocal.Health > 0 then
        if humLocal.AutoRotate then
            humLocal.AutoRotate = false
        end
        local maxSpeed = settings.AntiKick and 14 or (settings.SafeMode and 18 or 60)
        local speedMul = math.min(settings.SpinSpeed, maxSpeed)
        spinAngle = (spinAngle + (dt * speedMul * 15)) % 360
        local pos = hrpLocal.Position
        local targetCF = CFrame.new(pos) * CFrame.Angles(0, math.rad(spinAngle), 0)
        pcall(function()
            if char.PrimaryPart then
                char:PivotTo(targetCF)
            else
                hrpLocal.CFrame = targetCF
            end
        end)
        lastSpinTick = t
    elseif humLocal and not humLocal.AutoRotate and (t - lastSpinTick > 0.25) then
        pcall(function() humLocal.AutoRotate = true end)
    end
end)

local elapsed = 0
connect(RunService.RenderStepped, function(dt)
    if not active then return end
    if isMobile and UserInputService.MouseIconEnabled then
        pcall(function() UserInputService.MouseIconEnabled = false end)
    end

    local t = os.clock()
    local activeCol = settings.RGB and Color3.fromHSV((t * 0.15) % 1, 1, 1) or settings.Color

    toggleBtn.TextColor3 = activeCol
    toggleStroke.Color = activeCol
    winStroke.Color = activeCol
    titleAccent.BackgroundColor3 = activeCol
    statusBadge.TextColor3 = activeCol
    statusBadge.Text = (settings.AntiKick and "GUARD • ON" or "GUARD • OFF") .. (settings.Enabled and " | AIM" or "")
    if tabButtons[currentTab] then
        tabButtons[currentTab].TextColor3 = activeCol
    end
    if tabFrames[currentTab] then
        tabFrames[currentTab].ScrollBarImageColor3 = activeCol
    end

    circle.Visible = settings.Ring
    circle.Size = UDim2.fromOffset(settings.FOV * 2, settings.FOV * 2)
    circle.BackgroundColor3 = activeCol
    circle.BackgroundTransparency = settings.FOVFill and 0.88 or 1
    outline.Transparency = settings.Transparency
    outline.Color = activeCol

    checkAutoReload()

    local cam = Workspace.CurrentCamera
    if cam and settings.NoRecoil then
        local curLook = cam.CFrame.LookVector
        if lastCamLook and lastCamLook:Dot(curLook) < 0.996 then
            lastCamLook = lastCamLook:Lerp(curLook, 0.35).Unit
        else
            lastCamLook = curLook
        end
    else
        lastCamLook = nil
    end

    local scoped = isScoped(cam)
    local fireInterval = (settings.SafeMode or settings.AntiKick) and (scoped and 0.26 or 0.30) or (scoped and 0.15 or 0.13)

    if settings.AutoFire and settings.Enabled and (t - lastAutoFire > fireInterval) then
        local targetPos = findTarget(500)
        if targetPos then
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local aimPoint = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

            if not isMobile and VirtualInputManager then
                pcall(function()
                    VirtualInputManager:SendMouseButtonEvent(aimPoint.X, aimPoint.Y, 0, true, game, 1)
                    task.delay(0.03, function()
                        pcall(function()
                            VirtualInputManager:SendMouseButtonEvent(aimPoint.X, aimPoint.Y, 0, false, game, 1)
                        end)
                    end)
                end)
            elseif VirtualUser then
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton1(aimPoint)
                end)
            end

            lastAutoFire = t
        end
    end

    resetLines()
    local bottomCenter = cam and Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y) or Vector2.zero
    local screenCenter = cam and (cam.ViewportSize * 0.5) or Vector2.zero
    local localChar = player.Character
    local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")

    if settings.TargetTracer and settings.Enabled and cam and typeof(latestTargetPos) == "Vector3" then
        local pt, vis = cam:WorldToViewportPoint(latestTargetPos)
        if vis and pt.Z > 0 then
            draw2DLine(screenCenter, Vector2.new(pt.X, pt.Y), activeCol, 1.8)
        end
    end

    elapsed += dt
    local refreshHighlights = false
    if elapsed >= 0.15 then
        elapsed = 0
        refreshHighlights = true
    end

    local current = {}
    for _, other in ipairs(Players:GetPlayers()) do
        local model = eligible(other)
        local hum = model and model:FindFirstChildOfClass("Humanoid")
        local root = model and model:FindFirstChild("HumanoidRootPart")
        if model and hum and root then
            current[other] = true
            local curHp = getHP(hum)
            lastHealthByPlayer[other] = curHp

            if refreshHighlights then
                if settings.HighlightESP then
                    local highlight = highlights[other]
                    if not highlight or highlight.Adornee ~= model then
                        if highlight then highlight:Destroy() end
                        highlights[other] = new("Highlight", {
                            Adornee = model,
                            DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                            FillColor = activeCol,
                            OutlineColor = Color3.new(1, 1, 1),
                            FillTransparency = 0.65,
                            OutlineTransparency = 0
                        }, gui)
                    else
                        highlight.FillColor = activeCol
                    end
                elseif highlights[other] then
                    highlights[other]:Destroy()
                    highlights[other] = nil
                end
            end

            local entry = getEspEntry(other)
            if settings.ESP and cam then
                local topPos = (model:FindFirstChild("Head") and model.Head.Position + Vector3.new(0, 0.6, 0)) or (root.Position + Vector3.new(0, 3, 0))
                local botPos = root.Position - Vector3.new(0, 3.2, 0)
                local topPt, topVis = cam:WorldToViewportPoint(topPos)
                local botPt, botVis = cam:WorldToViewportPoint(botPos)

                if (topVis or botVis) and (topPt.Z > 0 or botPt.Z > 0) then
                    local h = math.clamp(math.abs(botPt.Y - topPt.Y), 12, 850)
                    local w = math.clamp(h * 0.55, 8, 550)
                    local cx = (topPt.X + botPt.X) * 0.5
                    local cy = (topPt.Y + botPt.Y) * 0.5

                    if settings.ESPBox then
                        entry.Box.Position = UDim2.fromOffset(cx, cy)
                        entry.Box.Size = UDim2.fromOffset(w, h)
                        entry.Box.Visible = true
                        entry.Stroke.Color = activeCol
                    else
                        entry.Box.Visible = false
                    end

                    local pHead = projectPart(cam, model, {"Head"})
                    if settings.ESPHeadDot and pHead then
                        entry.HeadDot.Position = UDim2.fromOffset(pHead.X, pHead.Y)
                        entry.HeadDot.BackgroundColor3 = activeCol
                        entry.HeadDot.Visible = true
                    else
                        entry.HeadDot.Visible = false
                    end

                    if settings.ESPHP or settings.ESPDistance or settings.ESPWeapon then
                        local ratio = math.clamp(curHp / math.max(1, hum.MaxHealth), 0, 1)
                        if settings.ESPHP then
                            entry.HPBg.Position = UDim2.fromOffset(cx - w * 0.5 - 6, cy - h * 0.5)
                            entry.HPBg.Size = UDim2.fromOffset(3, h)
                            entry.HPBg.Visible = true
                            entry.HPFill.Size = UDim2.new(1, 0, ratio, 0)
                            entry.HPFill.BackgroundColor3 = Color3.fromRGB(255 * (1 - ratio), 255 * ratio, 90)
                        else
                            entry.HPBg.Visible = false
                        end

                        local partsText = {other.DisplayName}
                        if settings.ESPHP then
                            table.insert(partsText, string.format("[%d HP]", math.floor(curHp + 0.5)))
                        end
                        if settings.ESPDistance and localRoot then
                            local distStuds = (root.Position - localRoot.Position).Magnitude
                            table.insert(partsText, string.format("[%dm]", math.floor(distStuds * 0.28 + 0.5)))
                        end
                        if settings.ESPWeapon then
                            local toolName = getEquippedToolName(model)
                            if toolName then
                                table.insert(partsText, string.format("[%s]", toolName))
                            end
                        end

                        entry.HPText.Position = UDim2.fromOffset(cx, cy - h * 0.5 - 2)
                        entry.HPText.Text = table.concat(partsText, " ")
                        entry.HPText.Visible = true
                    else
                        entry.HPBg.Visible = false
                        entry.HPText.Visible = false
                    end

                    if settings.ESPSkeleton then
                        local pTorso = projectPart(cam, model, {"UpperTorso", "Torso"})
                        local pPelvis = projectPart(cam, model, {"LowerTorso", "HumanoidRootPart"})
                        local pLShoulder = projectPart(cam, model, {"LeftUpperArm", "Left Arm"})
                        local pRShoulder = projectPart(cam, model, {"RightUpperArm", "Right Arm"})
                        local pLHand = projectPart(cam, model, {"LeftHand", "LeftLowerArm", "Left Arm"})
                        local pRHand = projectPart(cam, model, {"RightHand", "RightLowerArm", "Right Arm"})
                        local pLHip = projectPart(cam, model, {"LeftUpperLeg", "Left Leg"})
                        local pRHip = projectPart(cam, model, {"RightUpperLeg", "Right Leg"})
                        local pLFoot = projectPart(cam, model, {"LeftFoot", "LeftLowerLeg", "Left Leg"})
                        local pRFoot = projectPart(cam, model, {"RightFoot", "RightLowerLeg", "Right Leg"})

                        draw2DLine(pHead, pTorso, activeCol, 1.5)
                        draw2DLine(pTorso, pPelvis, activeCol, 1.5)
                        draw2DLine(pTorso, pLShoulder, activeCol, 1.4)
                        draw2DLine(pLShoulder, pLHand, activeCol, 1.4)
                        draw2DLine(pTorso, pRShoulder, activeCol, 1.4)
                        draw2DLine(pRShoulder, pRHand, activeCol, 1.4)
                        draw2DLine(pPelvis, pLHip, activeCol, 1.4)
                        draw2DLine(pLHip, pLFoot, activeCol, 1.4)
                        draw2DLine(pPelvis, pRHip, activeCol, 1.4)
                        draw2DLine(pRHip, pRFoot, activeCol, 1.4)
                    end

                    if settings.ESPSnaplines then
                        draw2DLine(bottomCenter, Vector2.new(cx, cy), activeCol, 1.4)
                    end
                else
                    hideEspEntry(entry)
                end
            else
                hideEspEntry(entry)
            end
        else
            lastHealthByPlayer[other] = nil
        end
    end

    for other, entry in pairs(espObjects) do
        if not current[other] then hideEspEntry(entry) end
    end
    if refreshHighlights then
        for other, highlight in pairs(highlights) do
            if not current[other] then highlight:Destroy(); highlights[other] = nil end
        end
    end
    hideUnusedLines()
end)

settings.Unload = function()
    if not active then return end
    active = false
    settings.Enabled = false
    pcall(function() UserInputService.MouseIconEnabled = prevMouseIconEnabled end)
    local char = player.Character
    local humLocal = char and char:FindFirstChildOfClass("Humanoid")
    if humLocal then
        pcall(function()
            humLocal.AutoRotate = true
            if originalWalkSpeed then humLocal.WalkSpeed = originalWalkSpeed end
        end)
    end
    if MouseModule and originalGet and MouseModule.Get == replacement then
        MouseModule.Get = originalGet
    end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, list in pairs(playerWatchConns) do
        for _, c in ipairs(list) do pcall(function() c:Disconnect() end) end
    end
    for _, highlight in pairs(highlights) do pcall(function() highlight:Destroy() end) end
    for _, p in ipairs(tracerParts) do pcall(function() p:Destroy() end) end
    for _, l in ipairs(linePool) do pcall(function() l:Destroy() end) end
    pcall(function() worldFolder:Destroy() end)
    gui:Destroy()
    if environment.SilentAimState == settings then environment.SilentAimState = nil end
end
onTap(unloadBtn, settings.Unload)
