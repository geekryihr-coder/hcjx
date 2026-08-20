--[[
    РАБОЧЕЕ МЕНЮ ДЛЯ STEAL A BRAINROT (FULLY FUNCTIONAL)
    by DeltaUser
    Исправлено:
    - Все функции (Noclip, Fly, Speedhack, Teleport к игрокам, авто-теп к базе)
    - Отображение списка игроков с обновлением
    - Кнопка свернуть (минус) + закрыть (крестик)
    - Fly: работает на ПК (WASD+Пробел/Shift) и на телефонах (кнопки на экране)
    - Исправлен полёт: персонаж двигается, BodyVelocity корректно обновляется
    - При сворачивании меню скрывается, можно вызвать клавишей Insert
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local character = player.Character or player.CharacterAdded:Wait()
local humanoid = character:WaitForChild("Humanoid")
local rootPart = character:WaitForChild("HumanoidRootPart")

-- === ПЕРЕМЕННЫЕ СОСТОЯНИЯ ===
local noclipEnabled = false
local flyEnabled = false
local flySpeed = 50
local speedhackEnabled = false
local speedhackSpeed = 16
local selectedPlayer = nil
local autoTeleportToBase = false
local basePosition = nil
local baseObject = nil

-- Переменные для полёта
local flyBodyVelocity = nil
local flyBodyGyro = nil
local flyConnection = nil
-- Для мобильного управления
local flyMobileButtons = {} -- таблица с кнопками
local flyMobileActive = false

-- === ФУНКЦИИ ПОЛЁТА (с поддержкой мобильных) ===
local function createMobileFlyControls()
    if flyMobileActive then return end
    flyMobileActive = true
    
    local screenGui = playerGui:FindFirstChild("FlyControls")
    if screenGui then screenGui:Destroy() end
    local controls = Instance.new("ScreenGui")
    controls.Name = "FlyControls"
    controls.ResetOnSpawn = false
    controls.Parent = playerGui
    
    local function makeButton(text, position, size)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, size or 60, 0, size or 60)
        btn.Position = position
        btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        btn.BackgroundTransparency = 0.4
        btn.Text = text
        btn.TextSize = 30
        btn.Font = Enum.Font.GothamBold
        btn.TextColor3 = Color3.fromRGB(0, 0, 0)
        btn.Parent = controls
        btn.ZIndex = 1000
        return btn
    end
    
    -- Кнопки направления (вперёд, назад, влево, вправо) – по центру экрана
    local center = UDim2.new(0.5, -30, 0.5, -30)
    local upBtn = makeButton("▲", UDim2.new(0.5, -30, 0.5, -120), 60)
    local downBtn = makeButton("▼", UDim2.new(0.5, -30, 0.5, 60), 60)
    local leftBtn = makeButton("◄", UDim2.new(0.5, -120, 0.5, -30), 60)
    local rightBtn = makeButton("►", UDim2.new(0.5, 60, 0.5, -30), 60)
    -- Кнопки высоты (вверх/вниз) – справа
    local ascendBtn = makeButton("⬆", UDim2.new(1, -80, 0.5, -100), 50)
    local descendBtn = makeButton("⬇", UDim2.new(1, -80, 0.5, 50), 50)
    
    flyMobileButtons = {
        up = upBtn,
        down = downBtn,
        left = leftBtn,
        right = rightBtn,
        ascend = ascendBtn,
        descend = descendBtn
    }
    
    -- Состояния нажатий
    local keys = {
        up = false, down = false, left = false, right = false,
        ascend = false, descend = false
    }
    
    for name, btn in pairs(flyMobileButtons) do
        btn.MouseButton1Down:Connect(function()
            keys[name] = true
        end)
        btn.MouseButton1Up:Connect(function()
            keys[name] = false
        end)
        btn.MouseButton1Leave:Connect(function()
            keys[name] = false
        end)
    end
    
    -- Обновление направления в RenderStepped (будет добавлено в основной цикл)
    return keys
end

local function destroyMobileFlyControls()
    local controls = playerGui:FindFirstChild("FlyControls")
    if controls then controls:Destroy() end
    flyMobileActive = false
    flyMobileButtons = {}
end

local function startFly(speed)
    -- Остановить предыдущий полёт
    if flyBodyVelocity then flyBodyVelocity:Destroy(); flyBodyVelocity = nil end
    if flyBodyGyro then flyBodyGyro:Destroy(); flyBodyGyro = nil end
    if flyConnection then flyConnection:Disconnect(); flyConnection = nil end
    
    local root = character:WaitForChild("HumanoidRootPart")
    -- Создаём BodyVelocity
    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = Vector3.new(0, 0, 0)
    bv.Parent = root
    flyBodyVelocity = bv
    
    -- BodyGyro для стабилизации
    local bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.CFrame = root.CFrame
    bg.Parent = root
    flyBodyGyro = bg
    
    -- Для мобильных устройств создаём кнопки
    local mobileKeys = nil
    if UserInputService.TouchEnabled then
        mobileKeys = createMobileFlyControls()
    end
    
    local camera = Workspace.CurrentCamera
    flyConnection = RunService.RenderStepped:Connect(function()
        if not flyEnabled then
            bv.Velocity = Vector3.new(0,0,0)
            return
        end
        
        local moveDir = Vector3.new(0,0,0)
        local forward = camera.CFrame.LookVector
        local right = camera.CFrame.RightVector
        local up = Vector3.new(0,1,0)
        
        if UserInputService.TouchEnabled and mobileKeys then
            -- Управление через кнопки
            if mobileKeys.up then moveDir = moveDir + forward end
            if mobileKeys.down then moveDir = moveDir - forward end
            if mobileKeys.left then moveDir = moveDir - right end
            if mobileKeys.right then moveDir = moveDir + right end
            if mobileKeys.ascend then moveDir = moveDir + up end
            if mobileKeys.descend then moveDir = moveDir - up end
        else
            -- Клавиатура
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + forward end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - forward end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - right end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + right end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + up end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir = moveDir - up end
        end
        
        if moveDir.Magnitude > 0 then
            moveDir = moveDir.Unit * speed
        end
        bv.Velocity = moveDir
        bg.CFrame = root.CFrame
    end)
end

local function stopFly()
    if flyBodyVelocity then flyBodyVelocity:Destroy(); flyBodyVelocity = nil end
    if flyBodyGyro then flyBodyGyro:Destroy(); flyBodyGyro = nil end
    if flyConnection then flyConnection:Disconnect(); flyConnection = nil end
    destroyMobileFlyControls()
    flyEnabled = false
end

-- === ОБНОВЛЕНИЕ ПЕРСОНАЖА ===
local function onCharacterAdded(newChar)
    character = newChar
    humanoid = character:WaitForChild("Humanoid")
    rootPart = character:WaitForChild("HumanoidRootPart")
    
    if noclipEnabled then
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
    end
    if flyEnabled then
        startFly(flySpeed)
    end
    if speedhackEnabled then
        humanoid.WalkSpeed = speedhackSpeed
    end
end
player.CharacterAdded:Connect(onCharacterAdded)

-- === НОКЛИП ===
local function setNoclip(state)
    noclipEnabled = state
    if not character then return end
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = not state
        end
    end
end

-- === ПОИСК БАЗЫ ===
local function findBase()
    local base = Workspace:FindFirstChild("Base")
    if not base then
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("BasePart") and obj.Name == "Base" then
                base = obj
                break
            end
        end
    end
    return base
end

-- === АВТО-ТЕП К БАЗЕ ===
local function setupAutoTeleportToBase(state)
    autoTeleportToBase = state
    if state then
        local base = findBase()
        if base then
            basePosition = base.Position
            baseObject = base
            base.AncestryChanged:Connect(function()
                if not base.Parent then
                    if autoTeleportToBase and basePosition then
                        rootPart.CFrame = CFrame.new(basePosition)
                        basePosition = nil
                        baseObject = nil
                    end
                end
            end)
            base:GetPropertyChangedSignal("Position"):Connect(function()
                if autoTeleportToBase then
                    basePosition = base.Position
                end
            end)
        else
            warn("База не найдена!")
        end
    end
end

-- === ТЕЛЕПОРТ К ИГРОКУ ===
local function teleportToPlayer(targetPlayer)
    if not targetPlayer then return end
    local targetChar = targetPlayer.Character
    if not targetChar then return end
    local targetRoot = targetChar:FindFirstChild("HumanoidRootPart")
    if targetRoot then
        rootPart.CFrame = targetRoot.CFrame + Vector3.new(0, 2, 0)
    end
end

-- === ЦВЕТА ===
local accentColors = {
    Color3.fromRGB(130, 130, 140),
    Color3.fromRGB(90, 140, 220),
    Color3.fromRGB(90, 190, 120),
    Color3.fromRGB(200, 90, 90),
    Color3.fromRGB(180, 120, 220),
}
local currentAccent = accentColors[1]
local accentListeners = {}

local function applyAccent(color)
    currentAccent = color
    for _, fn in ipairs(accentListeners) do
        fn(color)
    end
end

-- === GUI ===
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SABMenu"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- Основное окно
local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.new(0, 420, 0, 340)
main.Position = UDim2.new(0.5, -210, 0.5, -170)
main.BackgroundColor3 = Color3.fromRGB(28, 28, 30)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = screenGui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 10)
mainCorner.Parent = main

-- Title bar
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 40)
titleBar.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
titleBar.BorderSizePixel = 0
titleBar.Parent = main

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 10)
titleCorner.Parent = titleBar

local titleFix = Instance.new("Frame")
titleFix.Size = UDim2.new(1, 0, 0, 12)
titleFix.Position = UDim2.new(0, 0, 1, -12)
titleFix.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
titleFix.BorderSizePixel = 0
titleFix.Parent = titleBar

local accentBar = Instance.new("Frame")
accentBar.Size = UDim2.new(1, 0, 0, 3)
accentBar.Position = UDim2.new(0, 0, 1, -3)
accentBar.BackgroundColor3 = currentAccent
accentBar.BorderSizePixel = 0
accentBar.Parent = titleBar
table.insert(accentListeners, function(c)
    TweenService:Create(accentBar, TweenInfo.new(0.2), {BackgroundColor3 = c}):Play()
end)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -100, 1, 0)
titleLabel.Position = UDim2.new(0, 12, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "MENU  •  by DeltaUser"
titleLabel.TextColor3 = Color3.fromRGB(225, 225, 228)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 14
titleLabel.Parent = titleBar

-- Кнопки управления окном
local function createWindowButton(text, posX, color, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 26, 0, 26)
    btn.Position = UDim2.new(1, posX, 0, 7)
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255,255,255)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 14
    btn.Parent = titleBar
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn
    btn.MouseButton1Click:Connect(callback)
    return btn
end

-- Кнопка "Свернуть" (минус)
createWindowButton("_", -60, Color3.fromRGB(80,80,80), function()
    main.Visible = false
end)

-- Кнопка "Закрыть" (крестик)
createWindowButton("X", -34, Color3.fromRGB(180,70,70), function()
    screenGui:Destroy()
    stopFly()
end)

-- === ВКЛАДКИ ===
local tabHolder = Instance.new("Frame")
tabHolder.Name = "TabHolder"
tabHolder.Size = UDim2.new(0, 120, 1, -50)
tabHolder.Position = UDim2.new(0, 8, 0, 46)
tabHolder.BackgroundTransparency = 1
tabHolder.Parent = main

local tabLayout = Instance.new("UIListLayout")
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabHolder

local pageHolder = Instance.new("Frame")
pageHolder.Name = "PageHolder"
pageHolder.Size = UDim2.new(1, -140, 1, -50)
pageHolder.Position = UDim2.new(0, 132, 0, 46)
pageHolder.BackgroundColor3 = Color3.fromRGB(34, 34, 37)
pageHolder.BorderSizePixel = 0
pageHolder.Parent = main

local pageCorner = Instance.new("UICorner")
pageCorner.CornerRadius = UDim.new(0, 8)
pageCorner.Parent = pageHolder

local tabNames = {"Noclip", "Fly", "Teleport", "Speed", "Misc"}
local pages = {}
local tabButtons = {}

local function setActiveTab(name)
    for n, pg in pairs(pages) do
        pg.Visible = (n == name)
    end
    for n, btn in pairs(tabButtons) do
        local active = (n == name)
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = active and currentAccent or Color3.fromRGB(44, 44, 48)
        }):Play()
    end
end

table.insert(accentListeners, function(c)
    for n, btn in pairs(tabButtons) do
        if pages[n].Visible then
            TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = c}):Play()
        end
    end
end)

-- === ФАБРИКИ ЭЛЕМЕНТОВ ===
local function createToggle(parent, text, order, default, callback)
    callback = callback or function() end
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, -20, 0, 32)
    holder.BackgroundTransparency = 1
    holder.LayoutOrder = order
    holder.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -60, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(215, 215, 220)
    label.Font = Enum.Font.Gotham
    label.TextSize = 14
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = holder

    local switchBg = Instance.new("Frame")
    switchBg.Size = UDim2.new(0, 44, 0, 22)
    switchBg.Position = UDim2.new(1, -44, 0.5, -11)
    switchBg.BackgroundColor3 = default and currentAccent or Color3.fromRGB(58, 58, 62)
    switchBg.Parent = holder

    local switchCorner = Instance.new("UICorner")
    switchCorner.CornerRadius = UDim.new(1, 0)
    switchCorner.Parent = switchBg

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = default and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.Parent = switchBg

    local knobCorner = Instance.new("UICorner")
    knobCorner.CornerRadius = UDim.new(1, 0)
    knobCorner.Parent = knob

    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, 0, 1, 0)
    button.BackgroundTransparency = 1
    button.Text = ""
    button.Parent = switchBg

    local state = default or false

    local function updateVisual()
        local tweenInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        TweenService:Create(switchBg, tweenInfo, {
            BackgroundColor3 = state and currentAccent or Color3.fromRGB(58, 58, 62)
        }):Play()
        TweenService:Create(knob, tweenInfo, {
            Position = state and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        }):Play()
    end

    button.MouseButton1Click:Connect(function()
        state = not state
        updateVisual()
        callback(state)
    end)

    table.insert(accentListeners, function(c)
        if state then
            TweenService:Create(switchBg, TweenInfo.new(0.2), {BackgroundColor3 = c}):Play()
        end
    end)

    return holder
end

local function createSlider(parent, text, order, min, max, suffix, callback)
    suffix = suffix or ""
    callback = callback or function() end
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, -20, 0, 46)
    holder.BackgroundTransparency = 1
    holder.LayoutOrder = order
    holder.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 0, 18)
    label.BackgroundTransparency = 1
    label.Text = text .. ": " .. tostring(min) .. suffix
    label.TextColor3 = Color3.fromRGB(215, 215, 220)
    label.Font = Enum.Font.Gotham
    label.TextSize = 14
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = holder

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 6)
    track.Position = UDim2.new(0, 0, 0, 26)
    track.BackgroundColor3 = Color3.fromRGB(52, 52, 56)
    track.Parent = holder

    local trackCorner = Instance.new("UICorner")
    trackCorner.CornerRadius = UDim.new(1, 0)
    trackCorner.Parent = track

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = currentAccent
    fill.Parent = track

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(1, 0)
    fillCorner.Parent = fill

    table.insert(accentListeners, function(c)
        TweenService:Create(fill, TweenInfo.new(0.2), {BackgroundColor3 = c}):Play()
    end)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = UDim2.new(0, -7, 0.5, -7)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.Parent = track

    local knobCorner = Instance.new("UICorner")
    knobCorner.CornerRadius = UDim.new(1, 0)
    knobCorner.Parent = knob

    local dragging = false

    local function setFromX(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        fill.Size = UDim2.new(rel, 0, 1, 0)
        knob.Position = UDim2.new(rel, -7, 0.5, -7)
        local value = math.floor(min + (max - min) * rel)
        label.Text = text .. ": " .. tostring(value) .. suffix
        callback(value)
    end

    local dragBtn = Instance.new("TextButton")
    dragBtn.Size = UDim2.new(1, 0, 1, 0)
    dragBtn.BackgroundTransparency = 1
    dragBtn.Text = ""
    dragBtn.Parent = track

    dragBtn.MouseButton1Down:Connect(function()
        dragging = true
        setFromX(UserInputService:GetMouseLocation().X)
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            setFromX(input.Position.X)
        end
    end)

    return holder
end

-- === СПИСОК ИГРОКОВ (с обновлением) ===
local function createPlayerList(parent, order)
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, -20, 0, 150)
    holder.BackgroundColor3 = Color3.fromRGB(26, 26, 29)
    holder.LayoutOrder = order
    holder.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = holder

    local list = Instance.new("ScrollingFrame")
    list.Size = UDim2.new(1, -10, 1, -10)
    list.Position = UDim2.new(0, 5, 0, 5)
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.ScrollBarThickness = 3
    list.CanvasSize = UDim2.new(0, 0, 0, 0)
    list.AutomaticCanvasSize = Enum.AutomaticSize.Y
    list.Parent = holder

    local function refresh()
        list:ClearAllChildren()
        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 4)
        layout.Parent = list

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player then
                local row = Instance.new("TextButton")
                row.Size = UDim2.new(1, 0, 0, 28)
                row.BackgroundColor3 = (selectedPlayer == plr) and currentAccent or Color3.fromRGB(38, 38, 42)
                row.Text = "  " .. plr.Name
                row.TextXAlignment = Enum.TextXAlignment.Left
                row.TextColor3 = Color3.fromRGB(220, 220, 225)
                row.Font = Enum.Font.Gotham
                row.TextSize = 13
                row.Parent = list

                local rc = Instance.new("UICorner")
                rc.CornerRadius = UDim.new(0, 5)
                rc.Parent = row

                row.MouseButton1Click:Connect(function()
                    selectedPlayer = plr
                    refresh()
                end)
            end
        end
    end

    refresh()
    Players.PlayerAdded:Connect(refresh)
    Players.PlayerRemoving:Connect(refresh)

    return holder
end

-- === СОЗДАНИЕ ВКЛАДОК ===
for i, name in ipairs(tabNames) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = Color3.fromRGB(44, 44, 48)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(225, 225, 228)
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 13
    btn.LayoutOrder = i
    btn.Parent = tabHolder

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 6)
    btnCorner.Parent = btn

    tabButtons[name] = btn
    btn.MouseButton1Click:Connect(function()
        setActiveTab(name)
    end)

    local page = Instance.new("ScrollingFrame")
    page.Name = name .. "Page"
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 4
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = pageHolder

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 8)
    layout.Parent = page

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 10)
    padding.PaddingLeft = UDim.new(0, 6)
    padding.Parent = page

    pages[name] = page
end

-- === НАПОЛНЕНИЕ ВКЛАДОК ===

-- Noclip
createToggle(pages["Noclip"], "Noclip", 1, false, function(state)
    setNoclip(state)
end)

-- Fly
createToggle(pages["Fly"], "Fly", 1, false, function(state)
    flyEnabled = state
    if state then
        startFly(flySpeed)
    else
        stopFly()
    end
end)
createSlider(pages["Fly"], "Скорость полёта", 2, 0, 200, " шп", function(value)
    flySpeed = value
    if flyEnabled then
        -- перезапускаем с новой скоростью
        stopFly()
        startFly(flySpeed)
    end
end)

-- Teleport
local baseLabel = Instance.new("TextLabel")
baseLabel.Size = UDim2.new(1, -20, 0, 18)
baseLabel.BackgroundTransparency = 1
baseLabel.Text = "База:"
baseLabel.TextColor3 = Color3.fromRGB(215, 215, 220)
baseLabel.Font = Enum.Font.Gotham
baseLabel.TextSize = 14
baseLabel.TextXAlignment = Enum.TextXAlignment.Left
baseLabel.LayoutOrder = 1
baseLabel.Parent = pages["Teleport"]

createToggle(pages["Teleport"], "Авто-теп к закрытию базы", 2, false, function(state)
    setupAutoTeleportToBase(state)
end)

local plrLabel = Instance.new("TextLabel")
plrLabel.Size = UDim2.new(1, -20, 0, 18)
plrLabel.BackgroundTransparency = 1
plrLabel.Text = "Игроки:"
plrLabel.TextColor3 = Color3.fromRGB(215, 215, 220)
plrLabel.Font = Enum.Font.Gotham
plrLabel.TextSize = 14
plrLabel.TextXAlignment = Enum.TextXAlignment.Left
plrLabel.LayoutOrder = 3
plrLabel.Parent = pages["Teleport"]

createPlayerList(pages["Teleport"], 4)

local teleportBtn = Instance.new("TextButton")
teleportBtn.Size = UDim2.new(1, -20, 0, 30)
teleportBtn.BackgroundColor3 = currentAccent
teleportBtn.Text = "Телепорт к выбранному"
teleportBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
teleportBtn.Font = Enum.Font.GothamBold
teleportBtn.TextSize = 14
teleportBtn.LayoutOrder = 5
teleportBtn.Parent = pages["Teleport"]
local teleBtnCorner = Instance.new("UICorner")
teleBtnCorner.CornerRadius = UDim.new(0, 6)
teleBtnCorner.Parent = teleportBtn

teleportBtn.MouseButton1Click:Connect(function()
    teleportToPlayer(selectedPlayer)
end)

-- Speed
createToggle(pages["Speed"], "Speedhack", 1, false, function(state)
    speedhackEnabled = state
    if humanoid then
        humanoid.WalkSpeed = state and speedhackSpeed or 16
    end
end)
createSlider(pages["Speed"], "Скорость ходьбы", 2, 16, 300, " шп", function(value)
    speedhackSpeed = value
    if speedhackEnabled and humanoid then
        humanoid.WalkSpeed = value
    end
end)

-- Misc
local colorLabel = Instance.new("TextLabel")
colorLabel.Size = UDim2.new(1, -20, 0, 18)
colorLabel.BackgroundTransparency = 1
colorLabel.Text = "Цвет темы:"
colorLabel.TextColor3 = Color3.fromRGB(215, 215, 220)
colorLabel.Font = Enum.Font.Gotham
colorLabel.TextSize = 14
colorLabel.TextXAlignment = Enum.TextXAlignment.Left
colorLabel.LayoutOrder = 1
colorLabel.Parent = pages["Misc"]

local colorRow = Instance.new("Frame")
colorRow.Size = UDim2.new(1, -20, 0, 34)
colorRow.BackgroundTransparency = 1
colorRow.LayoutOrder = 2
colorRow.Parent = pages["Misc"]

local colorRowLayout = Instance.new("UIListLayout")
colorRowLayout.FillDirection = Enum.FillDirection.Horizontal
colorRowLayout.Padding = UDim.new(0, 8)
colorRowLayout.Parent = colorRow

for _, color in ipairs(accentColors) do
    local swatch = Instance.new("TextButton")
    swatch.Size = UDim2.new(0, 30, 0, 30)
    swatch.BackgroundColor3 = color
    swatch.Text = ""
    swatch.Parent = colorRow

    local swatchCorner = Instance.new("UICorner")
    swatchCorner.CornerRadius = UDim.new(1, 0)
    swatchCorner.Parent = swatch

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 2
    stroke.Color = Color3.fromRGB(255, 255, 255)
    stroke.Transparency = (color == currentAccent) and 0.2 or 1
    stroke.Parent = swatch

    table.insert(accentListeners, function(c)
        stroke.Transparency = (c == color) and 0.2 or 1
    end)

    swatch.MouseButton1Click:Connect(function()
        applyAccent(color)
    end)
end

createToggle(pages["Misc"], "Auto Load Cfg", 3, false, function(state)
    print("Auto Load Cfg:", state)
end)

local infoLabel = Instance.new("TextLabel")
infoLabel.Size = UDim2.new(1, -20, 0, 40)
infoLabel.BackgroundTransparency = 1
infoLabel.Text = "Меню полностью функционально.\nУправление полётом: WASD+Пробел/Shift на ПК,\nкнопки на экране на телефоне."
infoLabel.TextColor3 = Color3.fromRGB(150, 150, 155)
infoLabel.Font = Enum.Font.Gotham
infoLabel.TextSize = 13
infoLabel.TextWrapped = true
infoLabel.TextXAlignment = Enum.TextXAlignment.Left
infoLabel.LayoutOrder = 4
infoLabel.Parent = pages["Misc"]

setActiveTab("Noclip")

-- === ГОРЯЧАЯ КЛАВИША INSERT ДЛЯ ПОКАЗА/СКРЫТИЯ ===
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Insert then
        main.Visible = not main.Visible
    end
end)

-- === ПРИ ЗАКРЫТИИ ОЧИЩАЕМ ПОЛЁТ ===
screenGui.AncestryChanged:Connect(function()
    if not screenGui.Parent then
        stopFly()
    end
end)

-- Инициализация (если полёт был включён при старте, но его нет)
stopFly()