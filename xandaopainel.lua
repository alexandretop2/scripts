--[[
    ═══════════════════════════════════════════
    ⚡ PAINEL DO XANDÃO
    Nitro • Pulo • Aderência • FOV • Fumaça • Limitador • Marchas • Configs
    ───────────────────────────────────────────
    Desenvolvedor: Xandão
    Versão: 1.7 | Público
    ═══════════════════════════════════════════
]]
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

pcall(function()
    local old = playerGui:FindFirstChild("PainelXandao")
    if old then old:Destroy() end
end)

-- ─────────────────────────────────────────────
-- 1. SETUP
-- ─────────────────────────────────────────────
local menuKey = Enum.KeyCode.J
local nitroKey = Enum.KeyCode.LeftShift
local jumpKey = Enum.KeyCode.LeftControl
local isBindingKey = false
local bindingType = nil

local BOOST_FORCE = 1000
local nitroDirection = "Frente" -- Opções: "Frente", "Trás", "Esquerda", "Direita"
local JUMP_FORCE = 50
local isBoosting = false
local boostConn = nil
local activeForce = nil
local activeAtt = nil

local nitroEnabled = true
local jumpEnabled = false
local nitroEffectEnabled = true
local nitroBtnExists = false
local jumpBtnExists = false
local menuBtnExists = false

local nitroColor1Hex = "#FF5500"
local nitroColor2Hex = "#FFAA00"

-- Variáveis de Fumaça
local smokeEnabled = true
local smokeTextureId = ""
local smokeSpeed = 5
local smokeRate = 20
local smokeTransparency = 0.5
local smokeSize = 3
local smokeLifetime = 2
local smokeRotSpeed = 0
local smokeColor1Hex = "#FFFFFF"
local smokeColor2Hex = "#AAAAAA"

-- Variáveis de Limitador de Velocidade
local speedLimiterEnabled = false
local maxSpeedKmh = 100 -- Valor padrão em KM/H
local STUDS_TO_KMH = 1.09728
local limiterConn = nil

-- Variáveis de Câmbio / Auto-Manual para Curvas
local autoGearEnabled = false
local autoGearMaxGears = 8
local autoGearCurrentGear = 1
local autoGearShiftUpKey = Enum.KeyCode.E
local autoGearShiftDownKey = Enum.KeyCode.Q
local autoGearModeKey = Enum.KeyCode.M -- opcional, se o jogo alternar Auto/Manual por tecla
local autoGearToggleManualOnEnable = true
local autoGearCooldown = 0.20
local autoGearDownBonus = 16 -- antecipa redução mesmo com RPM alto (TCS/ABS)
local autoGearSlipBonus = 14 -- ajuda a descer marcha na entrada/meio de curva
local autoGearUpshiftTable = { 75, 115, 150, 185, 220, 255, 290, 999 }
local autoGearDownshiftTable = { 0, 58, 96, 130, 162, 195, 228, 260 }
local autoGearConn = nil
local lastGearShiftTime = 0
local lastForwardSpeedKmh = 0
local gearManualSwitched = false


local currentFriction = 1.0
local adhesionEnabled = false
local adhesionConn = nil
local originalWheelPhys = {}

local ORIGINAL_FOV = 70
pcall(function()
    if workspace.CurrentCamera then
        ORIGINAL_FOV = workspace.CurrentCamera.FieldOfView
    end
end)
local currentFOV = ORIGINAL_FOV
local fovConn = nil

local menuScale = 1
local importCodeText = ""

local ADHESION_PRESETS = {
    ["Drift"] = 0.35,
    ["Corrida"] = 1.4,
    ["Sem Aderência"] = 0.05,
}

local function hexToColor3(hex)
    if type(hex) ~= "string" then return nil end
    hex = hex:gsub("#", ""):gsub("%s", "")
    if #hex ~= 6 then return nil end
    local r = tonumber(hex:sub(1, 2), 16)
    local g = tonumber(hex:sub(3, 4), 16)
    local b = tonumber(hex:sub(5, 6), 16)
    if not r or not g or not b then return nil end
    return Color3.fromRGB(r, g, b)
end

local function makeDraggable(guiObject)
    local dragging, dragStart, startPos
    guiObject.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = guiObject.Position
            local conn
            conn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if conn then conn:Disconnect() end
                end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                      or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            if math.abs(delta.X) > 4 or math.abs(delta.Y) > 4 then
                guiObject.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end
    end)
end

local floatingGui = Instance.new("ScreenGui")
floatingGui.Name = "PainelXandao"
floatingGui.ResetOnSpawn = false
floatingGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
floatingGui.IgnoreGuiInset = true
floatingGui.Parent = playerGui

-- ─────────────────────────────────────────────
-- 2. VEÍCULO, FUMAÇA E CÂMBIO
-- ─────────────────────────────────────────────
local function getVehicleRoot()
    local char = player.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or not hum.SeatPart then return nil end
    local seat = hum.SeatPart
    if not (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then return nil end
    return seat.AssemblyRootPart or seat
end

local function getCarModel()
    local root = getVehicleRoot()
    if not root then return nil end
    local current = root
    for _ = 1, 10 do
        if not current then break end
        if current:IsA("Model") then
            if current:FindFirstChild("Body") or current:FindFirstChild("FR")
            or current:FindFirstChild("FL") then
                return current
            end
        end
        current = current.Parent
    end
    return root:FindFirstAncestorOfClass("Model") or root.Parent
end

local function sendKeyTap(keyCode)
    if not VirtualInputManager or not keyCode then return end
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
        task.delay(0.03, function()
            pcall(function()
                VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
            end)
        end)
    end)
end

local function trySetCarManualMode(enableManual)
    local car = getCarModel()
    if car then
        pcall(function()
            for _, name in ipairs({ "Manual", "ManualMode", "IsManual", "ManualGear" }) do
                local attr = car:GetAttribute(name)
                if type(attr) == "boolean" then
                    car:SetAttribute(name, enableManual)
                end
            end
            for _, inst in ipairs(car:GetDescendants()) do
                if inst:IsA("BoolValue") then
                    local lower = inst.Name:lower()
                    if lower:find("manual") or lower:find("auto") then
                        if lower:find("auto") then
                            inst.Value = not enableManual
                        else
                            inst.Value = enableManual
                        end
                    end
                end
            end
        end)
    end

    if autoGearToggleManualOnEnable and autoGearModeKey then
        if enableManual and not gearManualSwitched then
            sendKeyTap(autoGearModeKey)
            gearManualSwitched = true
        elseif not enableManual and gearManualSwitched then
            sendKeyTap(autoGearModeKey)
            gearManualSwitched = false
        end
    end
end

local function detectCarGear()
    local car = getCarModel()
    if car then
        for _, name in ipairs({ "Gear", "CurrentGear", "Marcha" }) do
            local attr = car:GetAttribute(name)
            if type(attr) == "number" and attr >= 1 then
                return math.clamp(math.floor(attr), 1, autoGearMaxGears)
            end
        end
        for _, desc in ipairs(car:GetDescendants()) do
            if desc:IsA("IntValue") or desc:IsA("NumberValue") then
                local lower = desc.Name:lower()
                if lower == "gear" or lower == "currentgear" or lower == "marcha" then
                    if desc.Value >= 1 then
                        return math.clamp(math.floor(desc.Value), 1, autoGearMaxGears)
                    end
                end
            end
        end
    end
    return math.clamp(autoGearCurrentGear, 1, autoGearMaxGears)
end

local function shiftGear(direction)
    local now = os.clock()
    if now - lastGearShiftTime < autoGearCooldown then
        return
    end
    local current = detectCarGear()
    if direction == "Down" then
        if current <= 1 then return end
        lastGearShiftTime = now
        autoGearCurrentGear = current - 1
        sendKeyTap(autoGearShiftDownKey)
    elseif direction == "Up" then
        if current >= autoGearMaxGears then return end
        lastGearShiftTime = now
        autoGearCurrentGear = current + 1
        sendKeyTap(autoGearShiftUpKey)
    end
end

local function computeTargetGear(speedKmh, lateralKmh, decelKmhPerSec)
    local gear = detectCarGear()
    local brakingOrCornering = (decelKmhPerSec > 18) or (lateralKmh > 14)

    local downBonus = 0
    if decelKmhPerSec > 18 then downBonus += autoGearDownBonus end
    if lateralKmh > 12 then downBonus += autoGearSlipBonus end

    while gear > 1 do
        local threshold = (autoGearDownshiftTable[gear] or 0) + downBonus
        if speedKmh < threshold then
            gear -= 1
        else
            break
        end
    end

    if not brakingOrCornering then
        while gear < autoGearMaxGears do
            local upThreshold = autoGearUpshiftTable[gear] or 999
            if speedKmh > upThreshold then
                gear += 1
            else
                break
            end
        end
    end

    return math.clamp(gear, 1, autoGearMaxGears)
end

local function stopAutoGear()
    autoGearEnabled = false
    if autoGearConn then
        autoGearConn:Disconnect()
        autoGearConn = nil
    end
    lastForwardSpeedKmh = 0
    trySetCarManualMode(false)
end

local function startAutoGear()
    if autoGearConn then
        autoGearConn:Disconnect()
        autoGearConn = nil
    end
    autoGearEnabled = true
    autoGearCurrentGear = detectCarGear()
    lastForwardSpeedKmh = 0
    trySetCarManualMode(true)

    autoGearConn = RunService.Heartbeat:Connect(function(dt)
        if not autoGearEnabled then return end
        local root = getVehicleRoot()
        if not root then
            lastForwardSpeedKmh = 0
            return
        end

        local vel = root.AssemblyLinearVelocity
        local forwardSpeedKmh = math.max(0, vel:Dot(root.CFrame.LookVector) * STUDS_TO_KMH)
        local lateralSpeedKmh = math.abs(vel:Dot(root.CFrame.RightVector) * STUDS_TO_KMH)
        local decel = dt > 0 and ((lastForwardSpeedKmh - forwardSpeedKmh) / dt) or 0
        lastForwardSpeedKmh = forwardSpeedKmh

        local current = detectCarGear()
        local target = computeTargetGear(forwardSpeedKmh, lateralSpeedKmh, decel)

        if target < current then
            shiftGear("Down")
        elseif target > current then
            shiftGear("Up")
        end
    end)
end

local function getWheels()
    local car = getCarModel()
    if not car then return {} end
    local wheels = {}
    local names = {"FR", "FL", "RR", "RL"}
    for _, name in ipairs(names) do
        local wheelModel = car:FindFirstChild(name, true)
        if wheelModel then
            local wheelPart = wheelModel:FindFirstChild("Wheel", true)
            if wheelPart and wheelPart:IsA("BasePart") then
                table.insert(wheels, wheelPart)
            elseif wheelModel:IsA("BasePart") then
                table.insert(wheels, wheelModel)
            end
        end
    end
    if #wheels == 0 then
        for _, desc in ipairs(car:GetDescendants()) do
            if desc.Name == "Wheel" and desc:IsA("BasePart") then
                table.insert(wheels, desc)
            end
        end
    end
    return wheels
end

local function getSmokeParticles()
    local car = getCarModel()
    if not car then return {} end
    local smokes = {}
    
    for _, desc in ipairs(car:GetDescendants()) do
        if desc:IsA("ParticleEmitter") then
            if desc.Name == "Smoke" or desc.Parent.Name == "Attachment" or desc.Name:lower():find("smoke") or desc.Name:lower():find("fuma") then
                table.insert(smokes, desc)
            end
        end
    end
    return smokes
end

local function applySmokeSettings()
    local smokes = getSmokeParticles()
    local c1 = hexToColor3(smokeColor1Hex) or Color3.fromRGB(255, 255, 255)
    local c2 = hexToColor3(smokeColor2Hex) or Color3.fromRGB(170, 170, 170)
    local colorSeq = ColorSequence.new({
        ColorSequenceKeypoint.new(0, c1),
        ColorSequenceKeypoint.new(1, c2),
    })

    for _, pe in ipairs(smokes) do
        pe.Enabled = smokeEnabled
        if smokeTextureId ~= "" then
            local formattedId = smokeTextureId
            if not formattedId:find("rbxassetid://") and tonumber(formattedId) then
                formattedId = "rbxassetid://" .. formattedId
            end
            pe.Texture = formattedId
        end
        pe.Speed = NumberRange.new(smokeSpeed)
        pe.Rate = smokeRate
        pe.Transparency = NumberSequence.new(smokeTransparency)
        pe.Size = NumberRange.new(smokeSize)
        pe.Lifetime = NumberRange.new(smokeLifetime)
        pe.RotSpeed = NumberRange.new(smokeRotSpeed)
        pe.Color = colorSeq
    end
    return #smokes
end

local function getNitroParticles()
    local car = getCarModel()
    if not car then return {} end
    local list = {}
    local body = car:FindFirstChild("Body") or car
    for _, desc in ipairs(body:GetDescendants()) do
        if desc.Name == "NitroFire" and desc:IsA("ParticleEmitter") then
            table.insert(list, desc)
        end
    end
    if #list == 0 then
        for _, desc in ipairs(car:GetDescendants()) do
            if desc.Name == "NitroFire" and desc:IsA("ParticleEmitter") then
                table.insert(list, desc)
            end
        end
    end
    return list
end

-- ─────────────────────────────────────────────
-- 3. SISTEMAS
-- ─────────────────────────────────────────────
local function getNitroVector(root)
    if not root then return Vector3.zero end
    if nitroDirection == "Trás" then
        return -root.CFrame.LookVector * BOOST_FORCE
    elseif nitroDirection == "Esquerda" then
        return -root.CFrame.RightVector * BOOST_FORCE
    elseif nitroDirection == "Direita" then
        return root.CFrame.RightVector * BOOST_FORCE
    else
        return root.CFrame.LookVector * BOOST_FORCE
    end
end

local function applyNitroColors()
    local c1 = hexToColor3(nitroColor1Hex) or Color3.fromRGB(255, 85, 0)
    local c2 = hexToColor3(nitroColor2Hex) or Color3.fromRGB(255, 170, 0)
    local seq = ColorSequence.new({
        ColorSequenceKeypoint.new(0, c1),
        ColorSequenceKeypoint.new(1, c2),
    })
    for _, pe in ipairs(getNitroParticles()) do
        pe.Color = seq
    end
end

local function setNitroParticlesEnabled(enabled)
    if not nitroEffectEnabled then enabled = false end
    local particles = getNitroParticles()
    for _, pe in ipairs(particles) do
        pe.Enabled = enabled
        if enabled then applyNitroColors() end
    end
    return #particles
end

local function stopBoost()
    isBoosting = false
    if boostConn then boostConn:Disconnect() boostConn = nil end
    if activeForce then pcall(function() activeForce:Destroy() end) activeForce = nil end
    if activeAtt then pcall(function() activeAtt:Destroy() end) activeAtt = nil end
    setNitroParticlesEnabled(false)
end

local function startBoost()
    if not nitroEnabled then return false end
    stopBoost()
    local root = getVehicleRoot()
    if not root then return false end
    for _, c in ipairs(root:GetChildren()) do
        if c.Name == "HubBoostForce" or c.Name == "HubBoostAtt" then
            pcall(function() c:Destroy() end)
        end
    end
    activeAtt = Instance.new("Attachment")
    activeAtt.Name = "HubBoostAtt"
    activeAtt.Parent = root
    
    activeForce = Instance.new("VectorForce")
    activeForce.Name = "HubBoostForce"
    activeForce.Attachment0 = activeAtt
    activeForce.RelativeTo = Enum.ActuatorRelativeTo.World
    activeForce.Force = getNitroVector(root)
    activeForce.ApplyAtCenterOfMass = true
    activeForce.Parent = root
    
    setNitroParticlesEnabled(true)
    isBoosting = true
    boostConn = RunService.Heartbeat:Connect(function()
        if not isBoosting or not nitroEnabled then stopBoost() return end
        local r = getVehicleRoot()
        if not r or not activeForce then stopBoost() return end
        activeForce.Force = getNitroVector(r)
    end)
    return true
end

local function applyJump()
    if not jumpEnabled then return false end
    local root = getVehicleRoot()
    if not root then return false end
    root:ApplyImpulse(Vector3.new(0, JUMP_FORCE * 80, 0))
    return true
end

-- LÓGICA DO LIMITADOR DE VELOCIDADE
local function getCurrentSpeedKmh()
    local root = getVehicleRoot()
    if not root then return 0 end
    local studsPerSec = root.AssemblyLinearVelocity.Magnitude
    return math.floor(studsPerSec * STUDS_TO_KMH)
end

local function startSpeedLimiter()
    if limiterConn then return end
    limiterConn = RunService.Heartbeat:Connect(function()
        if not speedLimiterEnabled then return end
        local root = getVehicleRoot()
        if not root then return end
        
        local currentVel = root.AssemblyLinearVelocity
        local currentStudsPerSec = currentVel.Magnitude
        local currentKmh = currentStudsPerSec * STUDS_TO_KMH
        
        if currentKmh > maxSpeedKmh and maxSpeedKmh > 0 then
            local maxStudsPerSec = maxSpeedKmh / STUDS_TO_KMH
            root.AssemblyLinearVelocity = currentVel.Unit * maxStudsPerSec
        end
    end)
end

local function stopSpeedLimiter()
    if limiterConn then
        limiterConn:Disconnect()
        limiterConn = nil
    end
end

local function applyFrictionToWheels(friction)
    local wheels = getWheels()
    if #wheels == 0 then return 0 end
    friction = math.clamp(tonumber(friction) or 1, 0, 4)
    for _, w in ipairs(wheels) do
        if not originalWheelPhys[w] then
            pcall(function()
                if w.CustomPhysicalProperties then
                    originalWheelPhys[w] = w.CustomPhysicalProperties
                else
                    originalWheelPhys[w] = PhysicalProperties.new(w.Material)
                end
            end)
        end
        pcall(function()
            local old = originalWheelPhys[w]
            local density, elasticity, frictionWeight, elasticityWeight = 0.7, 0.5, 2, 1
            if old then
                density = old.Density
                elasticity = old.Elasticity
                frictionWeight = math.max(old.FrictionWeight or 1, 2)
                elasticityWeight = old.ElasticityWeight or 1
            end
            w.CustomPhysicalProperties = PhysicalProperties.new(
                density, friction, elasticity, frictionWeight, elasticityWeight
            )
        end)
    end
    return #wheels
end

local function restoreWheelPhysics()
    local count = 0
    for wheel, phys in pairs(originalWheelPhys) do
        if wheel and wheel.Parent then
            pcall(function() wheel.CustomPhysicalProperties = phys end)
            count = count + 1
        end
    end
    originalWheelPhys = {}
    return count
end

local function startAdhesionLock()
    if adhesionConn then return end
    adhesionConn = RunService.Heartbeat:Connect(function()
        if not adhesionEnabled then return end
        for _, w in ipairs(getWheels()) do
            pcall(function()
                local props = w.CustomPhysicalProperties
                if not props or math.abs(props.Friction - currentFriction) > 0.01 then
                    applyFrictionToWheels(currentFriction)
                end
            end)
        end
    end)
end

local function stopAdhesionLock()
    if adhesionConn then
        adhesionConn:Disconnect()
        adhesionConn = nil
    end
end

local function applyFOV(value)
    currentFOV = math.clamp(tonumber(value) or 70, 1, 120)
    pcall(function()
        local cam = workspace.CurrentCamera
        if cam then
            cam.FieldOfView = currentFOV
        end
    end)
end

local function startFOVLock()
    if fovConn then
        fovConn:Disconnect()
        fovConn = nil
    end
    fovConn = RunService.RenderStepped:Connect(function()
        local cam = workspace.CurrentCamera
        if cam then
            cam.FieldOfView = currentFOV
        end
    end)
end

local function createFloatingButton(name, text, color, callback, isHold)
    local old = floatingGui:FindFirstChild(name)
    if old then old:Destroy() end
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(0, 60, 0, 60)
    btn.Position = UDim2.new(0.85, 0, 0.7, 0)
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextSize = 24
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = true
    btn.Parent = floatingGui
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 255, 255)
    stroke.Thickness = 1.5
    stroke.Transparency = 0.6
    stroke.Parent = btn
    makeDraggable(btn)
    if isHold then
        btn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                callback(true)
            end
        end)
        btn.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                callback(false)
            end
        end)
        btn.MouseButton1Down:Connect(function() callback(true) end)
        btn.MouseButton1Up:Connect(function() callback(false) end)
    else
        btn.Activated:Connect(function() callback() end)
        btn.MouseButton1Click:Connect(function() callback() end)
    end
    return btn
end

-- ─────────────────────────────────────────────
-- 4. CONFIGS (código)
-- ─────────────────────────────────────────────
local ui = {}
local nitroKeyBtn, jumpKeyBtn, menuKeyBtn
local exportCodeBox

local function getCurrentSettings()
    return {
        nitroForce = BOOST_FORCE,
        nitroDirection = nitroDirection,
        jumpForce = JUMP_FORCE,
        friction = currentFriction,
        adhesionEnabled = adhesionEnabled,
        fov = currentFOV,
        nitroColor1 = nitroColor1Hex,
        nitroColor2 = nitroColor2Hex,
        nitroEnabled = nitroEnabled,
        jumpEnabled = jumpEnabled,
        nitroEffect = nitroEffectEnabled,
        menuScale = menuScale,
        nitroKey = nitroKey.Name,
        jumpKey = jumpKey.Name,
        menuKey = menuKey.Name,
        -- Smoke Configs
        smokeEnabled = smokeEnabled,
        smokeTextureId = smokeTextureId,
        smokeSpeed = smokeSpeed,
        smokeRate = smokeRate,
        smokeTransparency = smokeTransparency,
        smokeSize = smokeSize,
        smokeLifetime = smokeLifetime,
        smokeRotSpeed = smokeRotSpeed,
        smokeColor1 = smokeColor1Hex,
        smokeColor2 = smokeColor2Hex,
        -- Limiter Configs
        speedLimiterEnabled = speedLimiterEnabled,
        maxSpeedKmh = maxSpeedKmh,
        -- AutoGear Configs
        autoGearEnabled = autoGearEnabled,
        autoGearMaxGears = autoGearMaxGears,
        autoGearCooldown = autoGearCooldown,
        autoGearDownBonus = autoGearDownBonus,
        autoGearSlipBonus = autoGearSlipBonus,
        autoGearToggleManualOnEnable = autoGearToggleManualOnEnable,
        autoGearShiftUpKey = autoGearShiftUpKey.Name,
        autoGearShiftDownKey = autoGearShiftDownKey.Name,
        autoGearModeKey = autoGearModeKey.Name,
    }
end

local function applySettings(data)
    if type(data) ~= "table" then return false end
    BOOST_FORCE = tonumber(data.nitroForce) or BOOST_FORCE
    if data.nitroDirection then nitroDirection = data.nitroDirection end
    JUMP_FORCE = tonumber(data.jumpForce) or JUMP_FORCE
    currentFriction = math.clamp(tonumber(data.friction) or currentFriction, 0, 4)
    adhesionEnabled = data.adhesionEnabled == true
    if data.fov then applyFOV(data.fov) end
    nitroColor1Hex = data.nitroColor1 or nitroColor1Hex
    nitroColor2Hex = data.nitroColor2 or nitroColor2Hex
    nitroEnabled = data.nitroEnabled ~= false
    jumpEnabled = data.jumpEnabled == true
    nitroEffectEnabled = data.nitroEffect ~= false
    menuScale = tonumber(data.menuScale) or 1
    
    -- Smoke
    smokeEnabled = data.smokeEnabled ~= false
    smokeTextureId = data.smokeTextureId or smokeTextureId
    smokeSpeed = tonumber(data.smokeSpeed) or smokeSpeed
    smokeRate = tonumber(data.smokeRate) or smokeRate
    smokeTransparency = tonumber(data.smokeTransparency) or smokeTransparency
    smokeSize = tonumber(data.smokeSize) or smokeSize
    smokeLifetime = tonumber(data.smokeLifetime) or smokeLifetime
    smokeRotSpeed = tonumber(data.smokeRotSpeed) or smokeRotSpeed
    smokeColor1Hex = data.smokeColor1 or smokeColor1Hex
    smokeColor2Hex = data.smokeColor2 or smokeColor2Hex

    -- Limitador
    speedLimiterEnabled = data.speedLimiterEnabled == true
    maxSpeedKmh = tonumber(data.maxSpeedKmh) or maxSpeedKmh

    -- AutoGear
    autoGearMaxGears = math.clamp(tonumber(data.autoGearMaxGears) or autoGearMaxGears, 2, 12)
    autoGearCooldown = math.clamp(tonumber(data.autoGearCooldown) or autoGearCooldown, 0.05, 1.5)
    autoGearDownBonus = tonumber(data.autoGearDownBonus) or autoGearDownBonus
    autoGearSlipBonus = tonumber(data.autoGearSlipBonus) or autoGearSlipBonus
    autoGearToggleManualOnEnable = data.autoGearToggleManualOnEnable ~= false

    pcall(function()
        if data.nitroKey and Enum.KeyCode[data.nitroKey] then nitroKey = Enum.KeyCode[data.nitroKey] end
        if data.jumpKey and Enum.KeyCode[data.jumpKey] then jumpKey = Enum.KeyCode[data.jumpKey] end
        if data.menuKey and Enum.KeyCode[data.menuKey] then menuKey = Enum.KeyCode[data.menuKey] end
        if data.autoGearShiftUpKey and Enum.KeyCode[data.autoGearShiftUpKey] then autoGearShiftUpKey = Enum.KeyCode[data.autoGearShiftUpKey] end
        if data.autoGearShiftDownKey and Enum.KeyCode[data.autoGearShiftDownKey] then autoGearShiftDownKey = Enum.KeyCode[data.autoGearShiftDownKey] end
        if data.autoGearModeKey and Enum.KeyCode[data.autoGearModeKey] then autoGearModeKey = Enum.KeyCode[data.autoGearModeKey] end
    end)
    applyNitroColors()
    applySmokeSettings()
    
    if speedLimiterEnabled then
        startSpeedLimiter()
    else
        stopSpeedLimiter()
    end

    if adhesionEnabled then
        applyFrictionToWheels(currentFriction)
        startAdhesionLock()
    else
        stopAdhesionLock()
        restoreWheelPhysics()
    end

    if data.autoGearEnabled == true then
        startAutoGear()
    else
        stopAutoGear()
    end
    return true
end

local function generateConfigCode()
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(getCurrentSettings())
    end)
    if ok and encoded then return encoded end
    return ""
end

local function loadConfigFromCode(code)
    if type(code) ~= "string" then return false end
    code = code:gsub("^%s+", ""):gsub("%s+$", "")
    if code == "" then return false end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(code)
    end)
    if not ok or type(data) ~= "table" then return false end
    return applySettings(data)
end

-- ─────────────────────────────────────────────
-- 5. UI
-- ─────────────────────────────────────────────
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()
local Window = Rayfield:CreateWindow({
   Name = "⚡ Painel do Xandão",
   Icon = 0,
   LoadingTitle = "Painel do Xandão",
   LoadingSubtitle = "by Xandão",
   ShowText = "Xandão",
   Theme = "Default",
   ToggleUIKeybind = "J",
   DisableRayfieldPrompts = false,
   DisableBuildWarnings = false,
   ConfigurationSaving = { Enabled = false },
   Discord = { Enabled = false },
   KeySystem = false,
})

-- NITRO
local NitroTab = Window:CreateTab("⚡ Nitro", 4483362458)
NitroTab:CreateSection("Sistema")
ui.nitroToggle = NitroTab:CreateToggle({
   Name = "Ativar Nitro", CurrentValue = true, Flag = "NitroSystem",
   Callback = function(Value) nitroEnabled = Value if not Value then stopBoost() end end,
})
ui.nitroEffectToggle = NitroTab:CreateToggle({
   Name = "Efeito de Partículas (NitroFire)", CurrentValue = true, Flag = "NitroEffect",
   Callback = function(Value) nitroEffectEnabled = Value if not Value then setNitroParticlesEnabled(false) end end,
})

NitroTab:CreateSection("Força e Direção")
ui.nitroForceInput = NitroTab:CreateInput({
   Name = "Força do Nitro", CurrentValue = tostring(BOOST_FORCE), PlaceholderText = "1000",
   RemoveTextAfterFocusLost = false, Flag = "NitroForce",
   Callback = function(Text) local v = tonumber(Text) if v then BOOST_FORCE = math.max(v, 0) end end,
})

ui.nitroDropdown = NitroTab:CreateDropdown({
   Name = "Direção do Nitro",
   Options = {"Frente", "Trás", "Esquerda", "Direita"},
   CurrentOption = {"Frente"},
   MultipleOptions = false,
   Flag = "NitroDirection",
   Callback = function(Option)
       if type(Option) == "table" then
           nitroDirection = Option[1] or "Frente"
       else
           nitroDirection = Option
       end
   end,
})

NitroTab:CreateSection("Cores")
ui.nitroColor1 = NitroTab:CreateColorPicker({
   Name = "Cor Primária", Color = hexToColor3(nitroColor1Hex) or Color3.fromRGB(255, 85, 0), Flag = "NitroColor1",
   Callback = function(Value)
      nitroColor1Hex = string.format("#%02X%02X%02X", math.floor(Value.R*255), math.floor(Value.G*255), math.floor(Value.B*255))
      applyNitroColors()
   end,
})
ui.nitroColor2 = NitroTab:CreateColorPicker({
   Name = "Cor Secundária", Color = hexToColor3(nitroColor2Hex) or Color3.fromRGB(255, 170, 0), Flag = "NitroColor2",
   Callback = function(Value)
      nitroColor2Hex = string.format("#%02X%02X%02X", math.floor(Value.R*255), math.floor(Value.G*255), math.floor(Value.B*255))
      applyNitroColors()
   end,
})

NitroTab:CreateSection("Controles")
NitroTab:CreateButton({
   Name = "📌 Criar / Remover Botão Flutuante",
   Callback = function()
      if nitroBtnExists then
         local old = floatingGui:FindFirstChild("FloatingNitro")
         if old then old:Destroy() end
         nitroBtnExists = false
      else
         createFloatingButton("FloatingNitro", "⚡", Color3.fromRGB(230, 120, 0), function(state)
            if state then startBoost() else stopBoost() end
         end, true)
         nitroBtnExists = true
      end
   end,
})
nitroKeyBtn = NitroTab:CreateButton({
   Name = "⌨️ Tecla Nitro: [" .. nitroKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "nitro" end,
})

-- ABA LIMITADOR DE VELOCIDADE
local LimiterTab = Window:CreateTab("🛑 Limitador", 4483362458)
LimiterTab:CreateSection("Ativação")
ui.limiterToggle = LimiterTab:CreateToggle({
   Name = "Ativar Limitador de Velocidade", CurrentValue = false, Flag = "LimiterEnabled",
   Callback = function(Value)
      speedLimiterEnabled = Value
      if Value then
         startSpeedLimiter()
      else
         stopSpeedLimiter()
      end
   end,
})

LimiterTab:CreateSection("Configurar Limite (KM/H)")
LimiterTab:CreateParagraph({
   Title = "📏 Conversão Automática",
   Content = "1 Stud/s ≈ 1.097 KM/H. O script converte a velocidade do Roblox para KM/H em tempo real."
})

ui.limiterInput = LimiterTab:CreateInput({
   Name = "Limite Personalizado (KM/H)", CurrentValue = tostring(maxSpeedKmh), PlaceholderText = "Ex: 100",
   RemoveTextAfterFocusLost = false, Flag = "LimiterValue",
   Callback = function(Text)
      local val = tonumber(Text)
      if val then
         maxSpeedKmh = math.max(val, 0)
      end
   end,
})

LimiterTab:CreateButton({
   Name = "🎯 Limitar na Velocidade Atual",
   Callback = function()
      local cur = getCurrentSpeedKmh()
      maxSpeedKmh = cur
      if ui.limiterInput then
         pcall(function() ui.limiterInput:Set(tostring(cur)) end)
      end
      print("Limite de velocidade definido para " .. tostring(cur) .. " KM/H.")
   end,
})

-- ABA CÂMBIO / AUTO-MANUAL
local GearTab = Window:CreateTab("⚙️ Câmbio", 4483362458)
GearTab:CreateSection("Auto-Manual para Curvas")
ui.autoGearToggle = GearTab:CreateToggle({
   Name = "Marcha Automática (Modo Manual)", CurrentValue = false, Flag = "AutoGearEnabled",
   Callback = function(Value)
      if Value then
         startAutoGear()
      else
         stopAutoGear()
      end
   end,
})
ui.autoGearManualKeyToggle = GearTab:CreateToggle({
   Name = "Alternar Auto/Manual por Tecla ao Ativar", CurrentValue = true, Flag = "AutoGearManualKey",
   Callback = function(Value)
      autoGearToggleManualOnEnable = Value
   end,
})

GearTab:CreateSection("Agressividade (TCS / ABS)")
ui.autoGearDownSlider = GearTab:CreateSlider({
   Name = "Antecipar Redução em Frenagem", Range = {0, 40}, Increment = 2, Suffix = " km/h",
   CurrentValue = autoGearDownBonus, Flag = "AutoGearDownBonus",
   Callback = function(Value) autoGearDownBonus = Value end,
})
ui.autoGearSlipSlider = GearTab:CreateSlider({
   Name = "Antecipar Redução em Curva", Range = {0, 35}, Increment = 1, Suffix = " km/h",
   CurrentValue = autoGearSlipBonus, Flag = "AutoGearSlipBonus",
   Callback = function(Value) autoGearSlipBonus = Value end,
})
ui.autoGearCooldownSlider = GearTab:CreateSlider({
   Name = "Intervalo Mínimo Entre Trocas", Range = {0.08, 0.60}, Increment = 0.02, Suffix = " s",
   CurrentValue = autoGearCooldown, Flag = "AutoGearCooldown",
   Callback = function(Value) autoGearCooldown = Value end,
})
ui.autoGearMaxSlider = GearTab:CreateSlider({
   Name = "Máximo de Marchas", Range = {4, 10}, Increment = 1, Suffix = "x",
   CurrentValue = autoGearMaxGears, Flag = "AutoGearMaxGears",
   Callback = function(Value) autoGearMaxGears = Value end,
})

GearTab:CreateSection("Teclas do Câmbio")
GearTab:CreateButton({
   Name = "⬆️ Subir Marcha: [" .. autoGearShiftUpKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "gearUp" end,
})
GearTab:CreateButton({
   Name = "⬇️ Descer Marcha: [" .. autoGearShiftDownKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "gearDown" end,
})
GearTab:CreateButton({
   Name = "🔀 Tecla Auto/Manual: [" .. autoGearModeKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "gearMode" end,
})

-- ABA FUMAÇA
local SmokeTab = Window:CreateTab("🌫️ Fumaça", 4483362458)
SmokeTab:CreateSection("Ativação")
ui.smokeToggle = SmokeTab:CreateToggle({
   Name = "Ativar Fumaça das Rodas", CurrentValue = true, Flag = "SmokeEnabled",
   Callback = function(Value) smokeEnabled = Value applySmokeSettings() end,
})

SmokeTab:CreateSection("Aparência e ID")
SmokeTab:CreateParagraph({
   Title = "🆔 Textura Personalizada",
   Content = "Insira o ID de um decalque ou imagem do Roblox. Exemplo: 12345678"
})
ui.smokeIdInput = SmokeTab:CreateInput({
   Name = "ID da Textura da Fumaça", CurrentValue = smokeTextureId, PlaceholderText = "Cole o ID ou rbxassetid://...",
   RemoveTextAfterFocusLost = false, Flag = "SmokeID",
   Callback = function(Text) smokeTextureId = tostring(Text or "") applySmokeSettings() end,
})

SmokeTab:CreateParagraph({
   Title = "🎨 Gradiente de Cores",
   Content = "A cor inicial é a cor ao sair da roda, e a cor final é a cor da fumaça ao se dissipar."
})
ui.smokeColor1 = SmokeTab:CreateColorPicker({
   Name = "Cor Inicial", Color = hexToColor3(smokeColor1Hex) or Color3.fromRGB(255, 255, 255), Flag = "SmokeColor1",
   Callback = function(Value)
      smokeColor1Hex = string.format("#%02X%02X%02X", math.floor(Value.R*255), math.floor(Value.G*255), math.floor(Value.B*255))
      applySmokeSettings()
   end,
})
ui.smokeColor2 = SmokeTab:CreateColorPicker({
   Name = "Cor Final", Color = hexToColor3(smokeColor2Hex) or Color3.fromRGB(170, 170, 170), Flag = "SmokeColor2",
   Callback = function(Value)
      smokeColor2Hex = string.format("#%02X%02X%02X", math.floor(Value.R*255), math.floor(Value.G*255), math.floor(Value.B*255))
      applySmokeSettings()
   end,
})

SmokeTab:CreateSection("Ajustes Físicos")
SmokeTab:CreateParagraph({
   Title = "💨 Velocidade e Emissão",
   Content = "Velocidade: O quão rápido a fumaça se espalha no ar.\nQuantidade: Número de partículas geradas por segundo."
})
ui.smokeSpeedSlider = SmokeTab:CreateSlider({
   Name = "Velocidade da Fumaça", Range = {0, 50}, Increment = 1, Suffix = "",
   CurrentValue = smokeSpeed, Flag = "SmokeSpeed",
   Callback = function(Value) smokeSpeed = Value applySmokeSettings() end,
})

ui.smokeRateSlider = SmokeTab:CreateSlider({
   Name = "Quantidade (Emissão)", Range = {0, 200}, Increment = 5, Suffix = "/s",
   CurrentValue = smokeRate, Flag = "SmokeRate",
   Callback = function(Value) smokeRate = Value applySmokeSettings() end,
})

SmokeTab:CreateParagraph({
   Title = "👁️ Transparência e Tamanho",
   Content = "Transparência: 0 = Fumaça sólida/opaca | 1 = Fumaça invisível.\nTamanho: Largura física das nuvens de fumaça."
})
ui.smokeTransSlider = SmokeTab:CreateSlider({
   Name = "Transparência (Opacidade)", Range = {0, 1}, Increment = 0.05, Suffix = "",
   CurrentValue = smokeTransparency, Flag = "SmokeTrans",
   Callback = function(Value) smokeTransparency = Value applySmokeSettings() end,
})

ui.smokeSizeSlider = SmokeTab:CreateSlider({
   Name = "Tamanho", Range = {0.5, 20}, Increment = 0.5, Suffix = " studs",
   CurrentValue = smokeSize, Flag = "SmokeSize",
   Callback = function(Value) smokeSize = Value applySmokeSettings() end,
})

SmokeTab:CreateParagraph({
   Title = "⏳ Duração e Rotação",
   Content = "Tempo de Vida: Quantos segundos a partícula permanece visível no ar.\nRotação: Velocidade de rotação da textura enquanto voa."
})
ui.smokeLifeSlider = SmokeTab:CreateSlider({
   Name = "Tempo de Vida (Lifetime)", Range = {0.1, 10}, Increment = 0.1, Suffix = " s",
   CurrentValue = smokeLifetime, Flag = "SmokeLifetime",
   Callback = function(Value) smokeLifetime = Value applySmokeSettings() end,
})

ui.smokeRotSlider = SmokeTab:CreateSlider({
   Name = "Velocidade de Rotação", Range = {-180, 180}, Increment = 5, Suffix = "°/s",
   CurrentValue = smokeRotSpeed, Flag = "SmokeRotSpeed",
   Callback = function(Value) smokeRotSpeed = Value applySmokeSettings() end,
})

SmokeTab:CreateButton({
   Name = "🔄 Atualizar / Forçar Fumaças",
   Callback = function()
      local count = applySmokeSettings()
      print("Fumaça aplicada em " .. tostring(count) .. " emissores.")
   end,
})

-- PULO
local JumpTab = Window:CreateTab("🦘 Pulo", 4483362458)
JumpTab:CreateSection("Sistema")
ui.jumpToggle = JumpTab:CreateToggle({
   Name = "Ativar Pulo", CurrentValue = false, Flag = "JumpSystem",
   Callback = function(Value) jumpEnabled = Value end,
})
JumpTab:CreateSection("Força")
ui.jumpForceInput = JumpTab:CreateInput({
   Name = "Poder do Pulo", CurrentValue = tostring(JUMP_FORCE), PlaceholderText = "50",
   RemoveTextAfterFocusLost = false, Flag = "JumpForce",
   Callback = function(Text) local v = tonumber(Text) if v then JUMP_FORCE = math.max(v, 0) end end,
})
JumpTab:CreateSection("Controles")
JumpTab:CreateButton({
   Name = "📌 Criar / Remover Botão Flutuante",
   Callback = function()
      if jumpBtnExists then
         local old = floatingGui:FindFirstChild("FloatingJump")
         if old then old:Destroy() end
         jumpBtnExists = false
      else
         createFloatingButton("FloatingJump", "🦘", Color3.fromRGB(0, 150, 220), function() applyJump() end, false)
         jumpBtnExists = true
      end
   end,
})
jumpKeyBtn = JumpTab:CreateButton({
   Name = "⌨️ Tecla Pulo: [" .. jumpKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "jump" end,
})

-- ADERÊNCIA
local AdhesionTab = Window:CreateTab("🛞 Aderência", 4483362458)
AdhesionTab:CreateSection("Sistema")
ui.adhesionToggle = AdhesionTab:CreateToggle({
   Name = "Ativar Controle de Aderência", CurrentValue = false, Flag = "AdhesionEnabled",
   Callback = function(Value)
      adhesionEnabled = Value
      if Value then
         applyFrictionToWheels(currentFriction)
         startAdhesionLock()
      else
         stopAdhesionLock()
         restoreWheelPhysics()
      end
   end,
})
AdhesionTab:CreateSection("Friction (0 - 4)")
ui.frictionSlider = AdhesionTab:CreateSlider({
   Name = "Aderência (Friction)", Range = {0, 4}, Increment = 0.05, Suffix = "",
   CurrentValue = 1, Flag = "Friction",
   Callback = function(Value)
      currentFriction = Value
      if adhesionEnabled then applyFrictionToWheels(currentFriction) end
   end,
})
AdhesionTab:CreateSection("Presets")
AdhesionTab:CreateButton({
   Name = "🏎️ Corrida (alta aderência)",
   Callback = function()
      currentFriction = ADHESION_PRESETS["Corrida"]
      if ui.frictionSlider then ui.frictionSlider:Set(currentFriction) end
      if adhesionEnabled then applyFrictionToWheels(currentFriction) end
   end,
})
AdhesionTab:CreateButton({
   Name = "🌀 Drift (média-baixa)",
   Callback = function()
      currentFriction = ADHESION_PRESETS["Drift"]
      if ui.frictionSlider then ui.frictionSlider:Set(currentFriction) end
      if adhesionEnabled then applyFrictionToWheels(currentFriction) end
   end,
})
AdhesionTab:CreateButton({
   Name = "🧊 Sem Aderência",
   Callback = function()
      currentFriction = ADHESION_PRESETS["Sem Aderência"]
      if ui.frictionSlider then ui.frictionSlider:Set(currentFriction) end
      if adhesionEnabled then applyFrictionToWheels(currentFriction) end
   end,
})

-- FOV
local FOVTab = Window:CreateTab("📷 FOV", 4483362458)
FOVTab:CreateSection("Campo de Visão")
ui.fovSlider = FOVTab:CreateSlider({
   Name = "FOV", Range = {50, 120}, Increment = 1, Suffix = "°",
   CurrentValue = math.clamp(ORIGINAL_FOV, 50, 120), Flag = "FOV",
   Callback = function(Value) applyFOV(Value) end,
})

-- CONFIGS
local ConfigsTab = Window:CreateTab("💾 Configs", 4483362458)
ConfigsTab:CreateSection("Gerar e copiar")
ConfigsTab:CreateButton({
   Name = "⚙️ Gerar Código da Config Atual",
   Callback = function()
      local code = generateConfigCode()
      if exportCodeBox and code ~= "" then
         pcall(function() exportCodeBox:Set(code) end)
      end
   end,
})
exportCodeBox = ConfigsTab:CreateInput({
   Name = "Código gerado",
   CurrentValue = "",
   PlaceholderText = "Clique em Gerar Código...",
   RemoveTextAfterFocusLost = false,
   Flag = "ExportCode",
   Callback = function() end,
})
ConfigsTab:CreateButton({
   Name = "📋 Copiar Código",
   Callback = function()
      local code = generateConfigCode()
      if code ~= "" then
         pcall(function() if setclipboard then setclipboard(code) end end)
         pcall(function() if exportCodeBox then exportCodeBox:Set(code) end end)
      end
   end,
})
ConfigsTab:CreateSection("Carregar")
ConfigsTab:CreateInput({
   Name = "Colar código aqui",
   CurrentValue = "",
   PlaceholderText = "Cole o código do amigo...",
   RemoveTextAfterFocusLost = false,
   Flag = "ImportCode",
   Callback = function(Text)
      importCodeText = tostring(Text or "")
   end,
})
ConfigsTab:CreateButton({
   Name = "📂 Carregar Config",
   Callback = function()
      local code = importCodeText
      if code == "" then
         pcall(function()
            if Rayfield.Flags and Rayfield.Flags["ImportCode"] then
               local f = Rayfield.Flags["ImportCode"]
               code = tostring(f.CurrentValue or f.Value or "")
            end
         end)
      end
      if code ~= "" then
         loadConfigFromCode(code)
      end
   end,
})

-- AJUSTES
local SettingsTab = Window:CreateTab("⚙️ Ajustes", 4483362458)
SettingsTab:CreateSection("Mobile & Botão Flutuante")
SettingsTab:CreateButton({
   Name = "📱 Criar / Remover Botão para Abrir/Fechar Painel",
   Callback = function()
      if menuBtnExists then
         local old = floatingGui:FindFirstChild("FloatingMenu")
         if old then old:Destroy() end
         menuBtnExists = false
      else
         createFloatingButton("FloatingMenu", "⚙️", Color3.fromRGB(50, 50, 50), function()
            if Rayfield and Rayfield.ToggleUI then
                Rayfield:ToggleUI()
            end
         end, false)
         menuBtnExists = true
      end
   end,
})

SettingsTab:CreateSection("Teclas")
menuKeyBtn = SettingsTab:CreateButton({
   Name = "⌨️ Tecla Menu Extra: [" .. menuKey.Name .. "]",
   Callback = function() isBindingKey = true bindingType = "menu" end,
})

SettingsTab:CreateSection("Interface")
ui.menuScaleSlider = SettingsTab:CreateSlider({
   Name = "Escala do Menu", Range = {0.5, 2}, Increment = 0.05, Suffix = "x",
   CurrentValue = 1, Flag = "MenuScale",
   Callback = function(Value)
      menuScale = Value
      pcall(function()
         for _, g in ipairs({game:GetService("CoreGui"), playerGui}) do
            local rf = g:FindFirstChild("Rayfield") or g:FindFirstChild("RayfieldLibrary")
            if rf then
               local main = rf:FindFirstChild("Main", true)
               if main and main:IsA("GuiObject") then
                   main.Size = UDim2.new(0, math.floor(500 * Value), 0, math.floor(350 * Value))
                   break
               end
            end
         end
      end)
   end,
})

-- CRÉDITOS
local CreditsTab = Window:CreateTab("👑 Créditos", 4483362458)
CreditsTab:CreateSection("Desenvolvedor")
CreditsTab:CreateParagraph({
   Title = "Painel do Xandão",
   Content = "Desenvolvido por Xandão\n\nVersão 1.7 — Uso público\nObrigado por utilizar!",
})

-- ─────────────────────────────────────────────
-- 6. INPUT + INIT
-- ─────────────────────────────────────────────
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if isBindingKey and (input.UserInputType == Enum.UserInputType.Keyboard
        or input.UserInputType == Enum.UserInputType.Gamepad1
        or input.UserInputType == Enum.UserInputType.Gamepad2) then
        if bindingType == "nitro" then
            nitroKey = input.KeyCode
            pcall(function() nitroKeyBtn:Set("⌨️ Tecla Nitro: [" .. nitroKey.Name .. "]") end)
        elseif bindingType == "jump" then
            jumpKey = input.KeyCode
            pcall(function() jumpKeyBtn:Set("⌨️ Tecla Pulo: [" .. jumpKey.Name .. "]") end)
        elseif bindingType == "menu" then
            menuKey = input.KeyCode
            pcall(function() menuKeyBtn:Set("⌨️ Tecla Menu Extra: [" .. menuKey.Name .. "]") end)
        elseif bindingType == "gearUp" then
            autoGearShiftUpKey = input.KeyCode
        elseif bindingType == "gearDown" then
            autoGearShiftDownKey = input.KeyCode
        elseif bindingType == "gearMode" then
            autoGearModeKey = input.KeyCode
        end
        isBindingKey = false
        bindingType = nil
        return
    end
    if gameProcessed then return end
    if input.KeyCode == nitroKey and nitroEnabled then startBoost() end
    if input.KeyCode == jumpKey and jumpEnabled then applyJump() end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode == nitroKey then stopBoost() end
end)

startFOVLock()
applyFOV(currentFOV)
