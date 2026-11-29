local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

-- Ayarlar
local NAPE_PART_NAME = "Nape"
local MIN_HOOK_DISTANCE = 25
local MAX_HOOK_DISTANCE = 210
local STRIKE_DISTANCE = 28
local MIN_FLY_SPEED = 60
local MAX_FLY_SPEED = 350
local PULL_SPEED = 155
local RETREAT_SPEED = 125
local RETREAT_DURATION = 0.70
local ATTACK_DELAY = 0.20
local IDLE_KEEPALIVE_INTERVAL = 0.35
local FAIL_CHECK_WINDOW = 0.85
local HOOK_COOLDOWN = 0.85
local SCAN_INTERVAL = 0.65
local GRAB_CHECK_INTERVAL = 0.20
local BLADE_CHECK_INTERVAL = 0.20
local ESCAPE_INTERVAL = 0.14
local ESCAPE_HOLD_TIME = 0.045
local OVERHEAD_HEIGHT = 125
local OVERHEAD_REACH_DIST = 22
local BLADE_RELOAD_INTERVAL = 0.35
local REFILL_ESCALATION_DELAY = 1.15
local TOP_REFILL_INTERVAL = 0.60
local BLADE_RETREAT_BACK_DIST = 115
local BLADE_RETREAT_HEIGHT = 110
local RESPAWN_CHECK_INTERVAL = 0.55
local BLADE_RELOAD_KEY = Enum.KeyCode.R
local TOGGLE_KEY = Enum.KeyCode.G

-- Acilis Ayarlari (Istenenler Acik, Digerleri Kapali)
local espEnabled = true
local autoEnabled = true
local autoEscapeEnabled = true
local overheadStrikeEnabled = true
local nineTitansWeakSpotEnabled = false
local autoReloadBladesEnabled = true
local autoRespawnEnabled = true

local state = "HOOK_NAPE"
local currentTargetNape = nil
local currentAttackPart = nil
local currentTitanModel = nil
local clearedWeakSpots = {}

local stateStartTime = tick()
local lastAttackTime = 0
local lastKeepaliveTime = 0
local lastHookTime = 0
local lastGrabKeyPress = 0
local lastGrabCheck = 0
local lastBladeCheck = 0
local lastBladeReloadTime = 0
local lastTopRefillTime = 0
local lastRespawnAttempt = 0
local deadSince = nil
local outOfBladesSince = nil
local bladeRetreatDir = nil
local lastScan = 0
local hooksAttached = false
local wasGrabbedLastFrame = false
local cachedGrabbedState = false
local cachedHasBlade = true
local cachedUsableTool = nil
local reachedOverhead = false
local retreatDir = Vector3.new(0, 0.35, 1).Unit

local waitingKillCheck = false
local m1FiredAt = 0
local aliveCountBeforeM1 = 0

local cachedNapes = {}
local napeMetaMap = {}
local savedCollide = {}

local function getGuiParent()
	local target = nil
	pcall(function()
		if typeof(gethui) == "function" then
			target = gethui()
		end
	end)
	if not target then
		pcall(function()
			target = game:GetService("CoreGui")
		end)
	end
	if not target then
		target = player:FindFirstChildWhichIsA("PlayerGui") or player:WaitForChild("PlayerGui", 5)
	end
	return target
end

local guiParent = getGuiParent()
if not guiParent then
	warn("[TitanExec v18 Mobile] GUI parent bulunamadi.")
	return
end

pcall(function()
	local old = guiParent:FindFirstChild("TitanExecGui")
	if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "TitanExecGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999999
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 224, 0, 326)
frame.Position = UDim2.new(0, 14, 0.24, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 20)
title.Position = UDim2.new(0, 8, 0, 4)
title.BackgroundTransparency = 1
title.Text = "TITAN EXEC v18 MOBILE"
title.TextColor3 = Color3.fromRGB(245, 245, 250)
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 16)
statusLabel.Position = UDim2.new(0, 8, 0, 22)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Durum: v18 Hazir (Mobil)"
statusLabel.TextColor3 = Color3.fromRGB(160, 190, 255)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = frame

local function makeButton(yPos, text, bgColor, textSize)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -16, 0, 30)
	btn.Position = UDim2.new(0, 8, 0, yPos)
	btn.BackgroundColor3 = bgColor
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = textSize or 11
	btn.Text = text
	btn.Parent = frame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
	return btn
end

local espBtn = makeButton(42, "Nape ESP: ACIK", Color3.fromRGB(46, 125, 50), 11)
local autoBtn = makeButton(76, "Oto Kesme: ACIK", Color3.fromRGB(46, 125, 50), 11)
local nineBtn = makeButton(110, "9 Titan Zayif Nokta: KAPALI", Color3.fromRGB(75, 78, 88), 11)
local reloadBtn = makeButton(144, "Oto Kilic Yenile: ACIK", Color3.fromRGB(46, 125, 50), 11)
local respawnBtn = makeButton(178, "Oto Yeniden Baslat: ACIK", Color3.fromRGB(46, 125, 50), 11)
local overheadBtn = makeButton(212, "Ustten Saldiri: ACIK", Color3.fromRGB(46, 125, 50), 11)

-- Uçma Hızı Kaydırmalı Slider Bölümü
local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -16, 0, 16)
speedLabel.Position = UDim2.new(0, 8, 0, 246)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = "Ucma Hizi: " .. tostring(PULL_SPEED)
speedLabel.TextColor3 = Color3.fromRGB(225, 230, 240)
speedLabel.Font = Enum.Font.GothamSemibold
speedLabel.TextSize = 11
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = frame

local sliderTrack = Instance.new("TextButton")
sliderTrack.Size = UDim2.new(1, -16, 0, 16)
sliderTrack.Position = UDim2.new(0, 8, 0, 266)
sliderTrack.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
sliderTrack.BorderSizePixel = 0
sliderTrack.AutoButtonColor = false
sliderTrack.Text = ""
sliderTrack.Parent = frame
Instance.new("UICorner", sliderTrack).CornerRadius = UDim.new(1, 0)

local sliderFill = Instance.new("Frame")
sliderFill.Size = UDim2.new((PULL_SPEED - MIN_FLY_SPEED) / (MAX_FLY_SPEED - MIN_FLY_SPEED), 0, 1, 0)
sliderFill.BackgroundColor3 = Color3.fromRGB(70, 145, 255)
sliderFill.BorderSizePixel = 0
sliderFill.Parent = sliderTrack
Instance.new("UICorner", sliderFill).CornerRadius = UDim.new(1, 0)

local sliderKnob = Instance.new("Frame")
sliderKnob.Size = UDim2.new(0, 20, 0, 20)
sliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
sliderKnob.Position = UDim2.new((PULL_SPEED - MIN_FLY_SPEED) / (MAX_FLY_SPEED - MIN_FLY_SPEED), 0, 0.5, 0)
sliderKnob.BackgroundColor3 = Color3.fromRGB(245, 248, 255)
sliderKnob.BorderSizePixel = 0
sliderKnob.Parent = sliderTrack
Instance.new("UICorner", sliderKnob).CornerRadius = UDim.new(1, 0)

local draggingSlider = false

local function updateSpeedFromAlpha(alpha)
	alpha = math.clamp(alpha, 0, 1)
	local newSpeed = math.floor(MIN_FLY_SPEED + (MAX_FLY_SPEED - MIN_FLY_SPEED) * alpha + 0.5)
	PULL_SPEED = newSpeed
	RETREAT_SPEED = math.max(70, math.floor(newSpeed * 0.80 + 0.5))

	sliderFill.Size = UDim2.new(alpha, 0, 1, 0)
	sliderKnob.Position = UDim2.new(alpha, 0, 0.5, 0)
	speedLabel.Text = "Ucma Hizi: " .. tostring(PULL_SPEED)
end

local function updateSpeedFromInputX(inputX)
	local trackLeft = sliderTrack.AbsolutePosition.X
	local trackWidth = sliderTrack.AbsoluteSize.X
	if trackWidth <= 0 then return end
	updateSpeedFromAlpha((inputX - trackLeft) / trackWidth)
end

sliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		draggingSlider = true
		frame.Draggable = false
		updateSpeedFromInputX(input.Position.X)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not draggingSlider then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		updateSpeedFromInputX(input.Position.X)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if draggingSlider then
			draggingSlider = false
			frame.Draggable = true
		end
	end
end)

local function setStatus(txt)
	pcall(function()
		statusLabel.Text = "Durum: " .. tostring(txt)
	end)
end

-- MOBIL GUI BUTON TETIKLEYICI
local function sendTouchAt(x, y, holdSec)
	if not VirtualInputManager then return end
	pcall(function()
		VirtualInputManager:SendTouchEvent(1, Enum.UserInputState.Begin.Value, x, y)
		task.delay(holdSec or 0.04, function()
			pcall(function()
				VirtualInputManager:SendTouchEvent(1, Enum.UserInputState.End.Value, x, y)
			end)
		end)
	end)
end

local function forceTapGuiButton(btn)
	if not btn then return end
	local firedAny = false

	pcall(function()
		if typeof(firesignal) == "function" then
			firesignal(btn.Activated)
			firesignal(btn.MouseButton1Click)
			firesignal(btn.MouseButton1Down)
			firesignal(btn.MouseButton1Up)
			firedAny = true
		end
	end)

	pcall(function()
		if typeof(getconnections) == "function" then
			for _, ev in ipairs({ btn.Activated, btn.MouseButton1Click, btn.MouseButton1Down }) do
				local okC, conns = pcall(getconnections, ev)
				if okC and typeof(conns) == "table" then
					for _, conn in ipairs(conns) do
						pcall(function()
							if typeof(conn.Fire) == "function" then
								conn:Fire()
							elseif typeof(conn.Function) == "function" then
								conn.Function()
							end
						end)
						firedAny = true
					end
				end
			end
		end
	end)

	if VirtualInputManager then
		pcall(function()
			local inset = GuiService:GetGuiInset()
			local cx = btn.AbsolutePosition.X + (btn.AbsoluteSize.X * 0.5)
			local cy = btn.AbsolutePosition.Y + (btn.AbsoluteSize.Y * 0.5) + inset.Y
			sendTouchAt(cx, cy, 0.05)
		end)
	end
	return firedAny
end

local function isUiVisible(obj)
	local cur = obj
	while cur and cur ~= game do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		if cur:IsA("ScreenGui") and not cur.Enabled then
			return false
		end
		cur = cur.Parent
	end
	return true
end

local function isRespawnUiCandidate(obj)
	if not obj or not (obj:IsA("TextButton") or obj:IsA("ImageButton")) then
		return false
	end
	if obj:IsDescendantOf(gui) or not isUiVisible(obj) then
		return false
	end

	local rawText = obj:IsA("TextButton") and (obj.Text or "") or ""
	local combined = string.lower(obj.Name .. " " .. rawText)

	for _, child in ipairs(obj:GetDescendants()) do
		if child:IsA("TextLabel") then
			combined = combined .. " " .. string.lower(child.Text or "")
		end
	end

	return string.find(combined, "respawn")
		or string.find(combined, "deploy")
		or string.find(combined, "spawn")
		or string.find(combined, "restart")
		or string.find(combined, "retry")
		or string.find(combined, "play")
		or string.find(combined, "yeniden")
		or string.find(combined, "dog")
		or string.find(combined, "doğ")
		or string.find(combined, "basla")
		or string.find(combined, "başla")
end

local function findVisibleRespawnButtons()
	local matches = {}
	local pGui = player:FindFirstChildWhichIsA("PlayerGui")
	if not pGui then return matches end

	for _, obj in ipairs(pGui:GetDescendants()) do
		if isRespawnUiCandidate(obj) then
			table.insert(matches, obj)
		end
	end
	return matches
end

-- MOBIL YENIDEN BASLATMA
local function triggerMobileRespawn(forceNow)
	if not autoRespawnEnabled then return end
	local now = tick()
	if not forceNow and (now - lastRespawnAttempt) < RESPAWN_CHECK_INTERVAL then return end
	lastRespawnAttempt = now
	setStatus("Mobil Yeniden Baslatiliyor...")

	local buttons = findVisibleRespawnButtons()
	for _, btn in ipairs(buttons) do
		forceTapGuiButton(btn)
	end

	for _, rootObj in ipairs({ ReplicatedStorage, player }) do
		for _, desc in ipairs(rootObj:GetDescendants()) do
			if desc:IsA("RemoteEvent") then
				local n = string.lower(desc.Name)
				if string.find(n, "respawn") or string.find(n, "spawn") or string.find(n, "deploy") or string.find(n, "reset") then
					pcall(function()
						desc:FireServer()
					end)
				end
			end
		end
	end

	if #buttons == 0 and deadSince and (now - deadSince) >= 1.5 then
		local char = player.Character
		if char then
			pcall(function()
				char:BreakJoints()
			end)
		end
		deadSince = now
	end
end

-- 9 BUYUK TITAN TANIMLAMA
local NINE_TITAN_PATTERNS = {
	{ label = "Atak", keys = { "attack", "atak", "eren" } },
	{ label = "Disi", keys = { "female", "disi", "dişi", "annie" } },
	{ label = "Zirhli", keys = { "armored", "armor", "zirhli", "zırhlı", "reiner" } },
	{ label = "Dev", keys = { "colossal", "colossus", "dev", "kolosal", "bertolt", "armin" } },
	{ label = "Canavar", keys = { "beast", "canavar", "monkey", "maymun", "zeke" } },
	{ label = "Cekic", keys = { "warhammer", "hammer", "cekic", "çekiç", "tybur" } },
	{ label = "Kurucu", keys = { "founding", "founder", "kurucu", "ymir" } },
	{ label = "Cene", keys = { "jaw", "cene", "çene", "porco", "marcel", "falco" } },
	{ label = "Araba", keys = { "cart", "araba", "pieck" } },
}

local function detectNineTitanType(model)
	if not model then return false, "" end
	local combined = string.lower(model.Name)
	if model.Parent and model.Parent ~= Workspace then
		combined = combined .. " " .. string.lower(model.Parent.Name)
	end

	local okAttr, attrs = pcall(function() return model:GetAttributes() end)
	if okAttr and typeof(attrs) == "table" then
		for k, v in pairs(attrs) do
			combined = combined .. " " .. string.lower(tostring(k)) .. " " .. string.lower(tostring(v))
		end
	end

	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("StringValue") then
			combined = combined .. " " .. string.lower(child.Name) .. " " .. string.lower(child.Value)
		elseif child:IsA("BoolValue") and child.Value == true then
			combined = combined .. " " .. string.lower(child.Name)
		end
	end

	for _, entry in ipairs(NINE_TITAN_PATTERNS) do
		for _, kw in ipairs(entry.keys) do
			if string.find(combined, kw, 1, true) then
				return true, entry.label
			end
		end
	end

	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local pn = string.lower(desc.Name)
			if string.find(pn, "weak") or string.find(pn, "zayif") or string.find(pn, "armor") or string.find(pn, "zirh") or string.find(pn, "crystal") then
				return true, "9-Titan"
			end
		end
	end

	return false, ""
end

local function isWeakSpotPart(part)
	if not part or not part:IsA("BasePart") then return false end
	if part.Name == NAPE_PART_NAME or part.Transparency >= 0.98 or part.LocalTransparencyModifier >= 0.95 then return false end
	if clearedWeakSpots[part] then return false end

	local n = string.lower(part.Name)
	if string.find(n, "weak")
		or string.find(n, "zayif")
		or string.find(n, "zayıf")
		or string.find(n, "armor")
		or string.find(n, "zirh")
		or string.find(n, "zırh")
		or string.find(n, "crystal")
		or string.find(n, "kristal")
		or string.find(n, "knee")
		or string.find(n, "diz")
		or string.find(n, "ankle")
		or string.find(n, "bilek")
		or string.find(n, "eye")
		or string.find(n, "goz")
		or string.find(n, "göz")
		or string.find(n, "joint")
		or string.find(n, "eklem")
		or string.find(n, "core")
		or string.find(n, "plate")
		or string.find(n, "shield") then
		return true
	end

	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("BoolValue") then
			local cn = string.lower(child.Name)
			if string.find(cn, "broken") and child.Value == true then
				return false
			end
			if (string.find(cn, "weak") or string.find(cn, "armor") or string.find(cn, "active")) and child.Value == true then
				return true
			end
		elseif child:IsA("NumberValue") or child:IsA("IntValue") then
			local cn = string.lower(child.Name)
			if (string.find(cn, "health") or string.find(cn, "hp") or string.find(cn, "durability")) and child.Value > 0 then
				return true
			end
		end
	end

	return false
end

local function findNextWeakSpot(titanModel, fromPos)
	if not nineTitansWeakSpotEnabled or not titanModel or not titanModel.Parent then
		return nil
	end

	local bestPart = nil
	local bestDist = math.huge

	for _, desc in ipairs(titanModel:GetDescendants()) do
		if desc:IsA("BasePart") and isWeakSpotPart(desc) then
			local d = (fromPos - desc.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestPart = desc
			end
		end
	end

	return bestPart
end

local function sendKey(keyCode, isDown)
	pcall(function()
		if VirtualInputManager then
			VirtualInputManager:SendKeyEvent(isDown, keyCode, false, game)
		elseif typeof(keypress) == "function" and typeof(keyrelease) == "function" then
			if isDown then keypress(keyCode.Value) else keyrelease(keyCode.Value) end
		end
	end)
end

local function pressKeyOnce(keyCode, holdTime)
	sendKey(keyCode, true)
	task.delay(holdTime or ESCAPE_HOLD_TIME, function()
		sendKey(keyCode, false)
	end)
end

local function setNoClip(char, enabled)
	if not char then return end
	if enabled then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if savedCollide[part] == nil then
					savedCollide[part] = part.CanCollide
				end
				part.CanCollide = false
			end
		end
	else
		for part, wasCollidable in pairs(savedCollide) do
			if part and part.Parent then
				part.CanCollide = wasCollidable
			end
		end
		table.clear(savedCollide)
	end
end

local function releaseHooks()
	if not hooksAttached then return end
	hooksAttached = false
	sendKey(Enum.KeyCode.Q, false)
	sendKey(Enum.KeyCode.E, false)
end

local function clearKillCheck()
	waitingKillCheck = false
	aliveCountBeforeM1 = 0
end

local function resetCombatState()
	releaseHooks()
	clearKillCheck()
	table.clear(savedCollide)
	table.clear(clearedWeakSpots)
	deadSince = nil
	outOfBladesSince = nil
	bladeRetreatDir = nil
	state = "HOOK_NAPE"
	currentTargetNape = nil
	currentAttackPart = nil
	currentTitanModel = nil
	wasGrabbedLastFrame = false
	cachedGrabbedState = false
	reachedOverhead = false
	stateStartTime = tick()
end

local function enterRetreat(root, targetPos)
	releaseHooks()
	clearKillCheck()
	reachedOverhead = false
	state = "RETREAT"
	stateStartTime = tick()
	local away = root and targetPos and (root.Position - targetPos) or Vector3.new(0, 0, 1)
	if away.Magnitude < 0.1 then
		away = Vector3.new(0, 0, 1)
	end
	local upBias = overheadStrikeEnabled and 0.65 or 0.35
	retreatDir = (away.Unit + Vector3.new(0, upBias, 0)).Unit
	setStatus("Fail - Uzaklasiyor")
end

local function refreshUI()
	espBtn.Text = espEnabled and "Nape ESP: ACIK" or "Nape ESP: KAPALI"
	espBtn.BackgroundColor3 = espEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(75, 78, 88)

	autoBtn.Text = autoEnabled and "Oto Kesme: ACIK" or "Oto Kesme: KAPALI"
	autoBtn.BackgroundColor3 = autoEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(165, 45, 45)

	nineBtn.Text = nineTitansWeakSpotEnabled and "9 Titan Zayif Nokta: ACIK" or "9 Titan Zayif Nokta: KAPALI"
	nineBtn.BackgroundColor3 = nineTitansWeakSpotEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(75, 78, 88)

	reloadBtn.Text = autoReloadBladesEnabled and "Oto Kilic Yenile: ACIK" or "Oto Kilic Yenile: KAPALI"
	reloadBtn.BackgroundColor3 = autoReloadBladesEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(75, 78, 88)

	respawnBtn.Text = autoRespawnEnabled and "Oto Yeniden Baslat: ACIK" or "Oto Yeniden Baslat: KAPALI"
	respawnBtn.BackgroundColor3 = autoRespawnEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(75, 78, 88)

	overheadBtn.Text = overheadStrikeEnabled and "Ustten Saldiri: ACIK" or "Ustten Saldiri: KAPALI"
	overheadBtn.BackgroundColor3 = overheadStrikeEnabled and Color3.fromRGB(46, 125, 50) or Color3.fromRGB(75, 78, 88)

	reachedOverhead = false
	outOfBladesSince = nil
	bladeRetreatDir = nil
	currentAttackPart = nil

	if not autoEnabled then
		releaseHooks()
		clearKillCheck()
		setNoClip(player.Character, false)
		state = "HOOK_NAPE"
		currentTargetNape = nil
		currentAttackPart = nil
		currentTitanModel = nil
		wasGrabbedLastFrame = false
		setStatus("Oto Kesme Kapali")
	else
		state = "HOOK_NAPE"
		stateStartTime = tick()
		hooksAttached = false
		clearKillCheck()
		setStatus("Hedef Araniyor...")
	end
end

espBtn.MouseButton1Click:Connect(function()
	espEnabled = not espEnabled
	refreshUI()
end)

autoBtn.MouseButton1Click:Connect(function()
	autoEnabled = not autoEnabled
	refreshUI()
end)

nineBtn.MouseButton1Click:Connect(function()
	nineTitansWeakSpotEnabled = not nineTitansWeakSpotEnabled
	currentAttackPart = nil
	refreshUI()
end)

reloadBtn.MouseButton1Click:Connect(function()
	autoReloadBladesEnabled = not autoReloadBladesEnabled
	refreshUI()
end)

respawnBtn.MouseButton1Click:Connect(function()
	autoRespawnEnabled = not autoRespawnEnabled
	refreshUI()
	if autoRespawnEnabled then
		triggerMobileRespawn(true)
	end
end)

overheadBtn.MouseButton1Click:Connect(function()
	overheadStrikeEnabled = not overheadStrikeEnabled
	refreshUI()
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == TOGGLE_KEY then
		autoEnabled = not autoEnabled
		refreshUI()
	end
end)

local function bindCharacter(char)
	if not char then return end
	resetCombatState()
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 3)
	if hum then
		hum.Died:Connect(function()
			deadSince = tick()
			if autoRespawnEnabled then
				triggerMobileRespawn(true)
			end
		end)
	end
	if autoEnabled then
		setStatus("Yeni Karakter - Hedef Araniyor")
	end
end

if player.Character then
	bindCharacter(player.Character)
else
	deadSince = tick()
	task.defer(function()
		if autoRespawnEnabled then
			triggerMobileRespawn(true)
		end
	end)
end

player.CharacterAdded:Connect(function(newChar)
	camera = Workspace.CurrentCamera
	bindCharacter(newChar)
end)

player.CharacterRemoving:Connect(function()
	deadSince = tick()
	if autoRespawnEnabled then
		triggerMobileRespawn(true)
	end
end)

-- KILIC DAYANIKLILIK / KIRILMA KONTROLU, MOBIL/R YENILEME VE USTTEN YENIDEN DOLDURMA
local function isBladeToolName(nameStr)
	local n = string.lower(tostring(nameStr or ""))
	return string.find(n, "sword")
		or string.find(n, "blade")
		or string.find(n, "kilic")
		or string.find(n, "kılıç")
		or string.find(n, "odm")
		or string.find(n, "gear")
		or string.find(n, "saber")
		or string.find(n, "katana")
end

local function isSingleBladeUsable(tool)
	if not tool or not tool:IsA("Tool") then return false end

	for _, obj in ipairs(tool:GetDescendants()) do
		if obj:IsA("BoolValue") then
			local n = string.lower(obj.Name)
			if (string.find(n, "broken") or string.find(n, "kirik") or string.find(n, "empty") or string.find(n, "destroyed")) and obj.Value == true then
				return false
			end
		elseif obj:IsA("IntValue") or obj:IsA("NumberValue") then
			local n = string.lower(obj.Name)
			if string.find(n, "durability")
				or string.find(n, "blade")
				or string.find(n, "uses")
				or string.find(n, "charge")
				or string.find(n, "count")
				or string.find(n, "ammo")
				or string.find(n, "health")
				or string.find(n, "hp") then
				if obj.Value <= 0 then
					return false
				end
			end
		end
	end

	local okAttr, attrs = pcall(function() return tool:GetAttributes() end)
	if okAttr and typeof(attrs) == "table" then
		for k, v in pairs(attrs) do
			local lk = string.lower(tostring(k))
			if typeof(v) == "boolean" and (string.find(lk, "broken") or string.find(lk, "empty")) and v == true then
				return false
			elseif typeof(v) == "number" and (string.find(lk, "durability") or string.find(lk, "blade") or string.find(lk, "uses") or string.find(lk, "charge") or string.find(lk, "ammo")) then
				if v <= 0 then
					return false
				end
			end
		end
	end

	local hasBladePart = false
	local hasVisibleBladePart = false
	for _, obj in ipairs(tool:GetDescendants()) do
		if obj:IsA("BasePart") then
			local pn = string.lower(obj.Name)
			if string.find(pn, "blade") or string.find(pn, "edge") or string.find(pn, "bicak") then
				hasBladePart = true
				if obj.Transparency < 0.95 then
					hasVisibleBladePart = true
				end
			end
		end
	end
	if hasBladePart and not hasVisibleBladePart then
		return false
	end

	return true
end

local function checkInventoryBlades(char)
	local now = tick()
	if (now - lastBladeCheck) < BLADE_CHECK_INTERVAL then
		return cachedHasBlade, cachedUsableTool
	end
	lastBladeCheck = now

	local backpack = player:FindFirstChildOfClass("Backpack")
	local bladeTools = {}
	local usableTools = {}

	if char then
		for _, item in ipairs(char:GetChildren()) do
			if item:IsA("Tool") and (isBladeToolName(item.Name) or #bladeTools == 0) then
				table.insert(bladeTools, item)
				if isSingleBladeUsable(item) then
					table.insert(usableTools, item)
				end
			end
		end
	end

	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and isBladeToolName(item.Name) then
				table.insert(bladeTools, item)
				if isSingleBladeUsable(item) then
					table.insert(usableTools, item)
				end
			end
		end
	end

	for _, container in ipairs({ player, char }) do
		if container then
			for _, obj in ipairs(container:GetDescendants()) do
				if obj:IsA("IntValue") or obj:IsA("NumberValue") then
					local n = string.lower(obj.Name)
					if (n == "blades" or n == "swords" or n == "bladecount" or n == "durability") and obj.Value <= 0 then
						cachedHasBlade = false
						cachedUsableTool = nil
						return false, nil
					end
				end
			end
		end
	end

	if #usableTools > 0 then
		cachedHasBlade = true
		cachedUsableTool = usableTools[1]
		return true, usableTools[1]
	end

	if #bladeTools == 0 then
		cachedHasBlade = true
		cachedUsableTool = nil
		return true, nil
	end

	cachedHasBlade = false
	cachedUsableTool = nil
	return false, nil
end

local function tapReloadUiButtons()
	local pGui = player:FindFirstChildWhichIsA("PlayerGui")
	if not pGui then return false end
	local tapped = false

	for _, obj in ipairs(pGui:GetDescendants()) do
		if not obj:IsDescendantOf(gui) and (obj:IsA("TextButton") or obj:IsA("ImageButton")) and isUiVisible(obj) then
			local rawText = obj:IsA("TextButton") and (obj.Text or "") or ""
			local combined = string.lower(obj.Name .. " " .. rawText)
			for _, child in ipairs(obj:GetDescendants()) do
				if child:IsA("TextLabel") then
					combined = combined .. " " .. string.lower(child.Text or "")
				end
			end
			if string.find(combined, "reload")
				or string.find(combined, "blade")
				or string.find(combined, "sword")
				or string.find(combined, "kilic")
				or string.find(combined, "kılıç")
				or string.find(combined, "swap")
				or string.find(combined, "change")
				or string.find(combined, "degis")
				or string.find(combined, "değiş")
				or string.find(combined, "yenile") then
				forceTapGuiButton(obj)
				tapped = true
			end
		end
	end
	return tapped
end

local function triggerTopRefill(char)
	local now = tick()
	if (now - lastTopRefillTime) < TOP_REFILL_INTERVAL then return end
	lastTopRefillTime = now
	setStatus("Geri Cekildi - Ustten Dolduruluyor")

	for _, rootObj in ipairs({ ReplicatedStorage, Workspace, char, player:FindFirstChildOfClass("Backpack") }) do
		if rootObj then
			for _, desc in ipairs(rootObj:GetDescendants()) do
				if desc:IsA("RemoteEvent") then
					local n = string.lower(desc.Name)
					if string.find(n, "resupply")
						or string.find(n, "refill")
						or string.find(n, "restock")
						or string.find(n, "reloadall")
						or string.find(n, "fullreload")
						or string.find(n, "tank")
						or string.find(n, "supply")
						or string.find(n, "blade")
						or string.find(n, "sword")
						or string.find(n, "reload") then
						pcall(function()
							desc:FireServer()
						end)
					end
				elseif desc:IsA("RemoteFunction") then
					local n = string.lower(desc.Name)
					if string.find(n, "resupply")
						or string.find(n, "refill")
						or string.find(n, "restock")
						or string.find(n, "supply")
						or string.find(n, "blade")
						or string.find(n, "reload") then
						pcall(function()
							desc:InvokeServer()
						end)
					end
				end
			end
		end
	end

	local pGui = player:FindFirstChildWhichIsA("PlayerGui")
	if pGui then
		for _, obj in ipairs(pGui:GetDescendants()) do
			if not obj:IsDescendantOf(gui) and (obj:IsA("TextButton") or obj:IsA("ImageButton")) and isUiVisible(obj) then
				local combined = string.lower(obj.Name .. " " .. (obj:IsA("TextButton") and (obj.Text or "") or ""))
				if string.find(combined, "resupply")
					or string.find(combined, "refill")
					or string.find(combined, "restock")
					or string.find(combined, "supply")
					or string.find(combined, "doldur")
					or string.find(combined, "yenile")
					or string.find(combined, "reload") then
					forceTapGuiButton(obj)
				end
			end
		end
	end
end

local function performBladeReload(char, hum)
	clearKillCheck()
	local now = tick()
	if not outOfBladesSince then
		outOfBladesSince = now
	end

	if (now - outOfBladesSince) < REFILL_ESCALATION_DELAY then
		setStatus("Kilic Kirildi - Geri Cekilip Yenileniyor")
		if (now - lastBladeReloadTime) >= BLADE_RELOAD_INTERVAL then
			lastBladeReloadTime = now
			tapReloadUiButtons()
			pressKeyOnce(BLADE_RELOAD_KEY, 0.06)
		end
	else
		tapReloadUiButtons()
		triggerTopRefill(char)
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack and hum then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and isBladeToolName(item.Name) and isSingleBladeUsable(item) then
				pcall(function()
					hum:EquipTool(item)
				end)
				break
			end
		end
	end
end

local function isNapeAlive(nape)
	if not nape or not nape.Parent then return false end
	local meta = napeMetaMap[nape]
	local hum = meta and meta.hum
	if not hum or not hum.Parent then
		local model = nape:FindFirstAncestorOfClass("Model")
		hum = model and model:FindFirstChildOfClass("Humanoid")
		if meta then meta.hum = hum end
	end
	return hum ~= nil and hum.Health > 0
end

local function setESP(nape, targeted, isNineTitan)
	if not nape or not nape.Parent then return end
	pcall(function()
		local hl = nape:FindFirstChild("ExecNapeHL")
		if not espEnabled then
			if hl and hl.Enabled then hl.Enabled = false end
			return
		end
		if not hl then
			hl = Instance.new("Highlight")
			hl.Name = "ExecNapeHL"
			hl.FillTransparency = 0.35
			hl.OutlineColor = Color3.new(1, 1, 1)
			hl.Parent = nape
		end
		local desiredColor = targeted and Color3.fromRGB(255, 25, 25)
			or (isNineTitan and Color3.fromRGB(255, 195, 0) or Color3.fromRGB(255, 145, 0))
		if hl.FillColor ~= desiredColor then
			hl.FillColor = desiredColor
		end
		if not hl.Enabled then
			hl.Enabled = true
		end
	end)
end

local function scanNapes()
	table.clear(cachedNapes)
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Name == NAPE_PART_NAME then
			local model = obj:FindFirstAncestorOfClass("Model")
			local hum = model and model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				local isNine, label = detectNineTitanType(model)
				napeMetaMap[obj] = {
					model = model,
					hum = hum,
					isNineTitan = isNine,
					titanLabel = label,
				}
				table.insert(cachedNapes, obj)
			else
				napeMetaMap[obj] = nil
				local hl = obj:FindFirstChild("ExecNapeHL")
				if hl then hl.Enabled = false end
			end
		end
	end
end

local function countAliveTitans()
	local alive = 0
	for _, nape in ipairs(cachedNapes) do
		if isNapeAlive(nape) then
			alive += 1
		end
	end
	return alive
end

local function findNearestNape(fromPos)
	local now = tick()
	if (now - lastScan) >= SCAN_INTERVAL then
		lastScan = now
		scanNapes()
	end

	local bestNape = nil
	local bestDist = math.huge

	for i = #cachedNapes, 1, -1 do
		local nape = cachedNapes[i]
		if isNapeAlive(nape) then
			local meta = napeMetaMap[nape]
			setESP(nape, false, meta and meta.isNineTitan)
			local d = (fromPos - nape.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestNape = nape
			end
		else
			napeMetaMap[nape] = nil
			local hl = nape and nape:FindFirstChild("ExecNapeHL")
			if hl then hl.Enabled = false end
			table.remove(cachedNapes, i)
		end
	end

	return bestNape, bestDist
end

-- TUTULMA SIRASINDA HEM EKRANDAKI HARF TUSUNU HEM DOKUNMA BUTONUNU BUL
local function getActiveEscapeKeyAndButton()
	local pGui = player:FindFirstChildWhichIsA("PlayerGui")
	if not pGui then return nil, nil end

	local foundKey = nil
	local foundBtn = nil

	for _, obj in ipairs(pGui:GetDescendants()) do
		if not obj:IsDescendantOf(gui) and isUiVisible(obj) then
			if (obj:IsA("TextButton") or obj:IsA("ImageButton")) then
				local rawText = obj:IsA("TextButton") and (obj.Text or "") or ""
				local combined = string.lower(obj.Name .. " " .. rawText)
				for _, child in ipairs(obj:GetDescendants()) do
					if child:IsA("TextLabel") then
						combined = combined .. " " .. string.lower(child.Text or "")
					end
				end
				if string.find(combined, "escape")
					or string.find(combined, "break")
					or string.find(combined, "free")
					or string.find(combined, "struggle")
					or string.find(combined, "tap")
					or string.find(combined, "kurtul")
					or string.find(combined, "bas") then
					foundBtn = foundBtn or obj
				end
			end

			if (obj:IsA("TextLabel") or obj:IsA("TextButton")) then
				local txt = string.gsub(obj.Text or "", "%s+", "")
				if #txt == 1 then
					local upper = string.upper(txt)
					if string.match(upper, "^[A-Z]$") then
						local okEnum, keyEnum = pcall(function()
							return Enum.KeyCode[upper]
						end)
						if okEnum and keyEnum then
							foundKey = foundKey or keyEnum
							if obj:IsA("TextButton") then
								foundBtn = foundBtn or obj
							end
						end
					end
				end
			end
		end
	end

	return foundKey, foundBtn
end

local function isPlayerGrabbed(char, root, hum)
	local now = tick()
	if (now - lastGrabCheck) < GRAB_CHECK_INTERVAL then
		return cachedGrabbedState
	end
	lastGrabCheck = now

	if hum and (hum.PlatformStand or hum.Sit or hum.WalkSpeed == 0) then
		cachedGrabbedState = true
		return true
	end
	if root and root.Anchored then
		cachedGrabbedState = true
		return true
	end

	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("Weld") or obj:IsA("WeldConstraint") or obj:IsA("Motor6D") then
			local ok, isExternal = pcall(function()
				local p0, p1 = obj.Part0, obj.Part1
				return (p0 and not p0:IsDescendantOf(char)) or (p1 and not p1:IsDescendantOf(char))
			end)
			if ok and isExternal then
				cachedGrabbedState = true
				return true
			end
		elseif obj:IsA("AlignPosition") or obj:IsA("RopeConstraint") or obj:IsA("BallSocketConstraint") then
			local ok, isExternal = pcall(function()
				local a0, a1 = obj.Attachment0, obj.Attachment1
				return (a0 and not a0:IsDescendantOf(char)) or (a1 and not a1:IsDescendantOf(char))
			end)
			if ok and isExternal then
				cachedGrabbedState = true
				return true
			end
		elseif obj:IsA("BoolValue") then
			local n = string.lower(obj.Name)
			if (string.find(n, "grab") or string.find(n, "caught") or string.find(n, "held") or string.find(n, "stun")) and obj.Value == true then
				cachedGrabbedState = true
				return true
			end
		elseif obj:IsA("ObjectValue") then
			local n = string.lower(obj.Name)
			if (string.find(n, "grab") or string.find(n, "holder") or string.find(n, "target")) and obj.Value ~= nil then
				cachedGrabbedState = true
				return true
			end
		end
	end

	if currentTargetNape and currentTargetNape.Parent then
		local meta = napeMetaMap[currentTargetNape]
		local titanModel = meta and meta.model or currentTargetNape:FindFirstAncestorOfClass("Model")
		if titanModel then
			for _, obj in ipairs(titanModel:GetDescendants()) do
				if obj:IsA("Weld") or obj:IsA("WeldConstraint") then
					local ok, holdsChar = pcall(function()
						local p0, p1 = obj.Part0, obj.Part1
						return (p0 and p0:IsDescendantOf(char)) or (p1 and p1:IsDescendantOf(char))
					end)
					if ok and holdsChar then
						cachedGrabbedState = true
						return true
					end
				elseif obj:IsA("ObjectValue") and obj.Value == char then
					cachedGrabbedState = true
					return true
				end
			end
		end
	end

	cachedGrabbedState = false
	return false
end

local function handleGrabbedState(char, root)
	releaseHooks()
	clearKillCheck()
	reachedOverhead = false
	setNoClip(char, false)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	setStatus("Tutuldu - Dokun/Tus Kurtuluyor")

	local now = tick()
	if (now - lastGrabKeyPress) < ESCAPE_INTERVAL then return end
	lastGrabKeyPress = now

	local uiKey, uiBtn = getActiveEscapeKeyAndButton()
	if uiBtn then
		forceTapGuiButton(uiBtn)
	end

	if uiKey then
		pressKeyOnce(uiKey, ESCAPE_HOLD_TIME)
	else
		local fallbackKeys = { Enum.KeyCode.E, Enum.KeyCode.Space, Enum.KeyCode.F }
		local chosenKey = fallbackKeys[(math.floor(now / ESCAPE_INTERVAL) % #fallbackKeys) + 1]
		pressKeyOnce(chosenKey, ESCAPE_HOLD_TIME)
	end

	local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local inset = GuiService:GetGuiInset()
	sendTouchAt(vp.X * 0.5, (vp.Y * 0.5) + inset.Y, ESCAPE_HOLD_TIME)
end

local function trySmartHook(targetPos, dist)
	if dist < MIN_HOOK_DISTANCE or dist > MAX_HOOK_DISTANCE then
		releaseHooks()
		return
	end

	camera = Workspace.CurrentCamera
	if camera then
		local toTarget = (targetPos - camera.CFrame.Position).Unit
		if camera.CFrame.LookVector:Dot(toTarget) < 0.72 then
			return
		end
	end

	local now = tick()
	if (now - lastHookTime) < HOOK_COOLDOWN then return end
	lastHookTime = now
	hooksAttached = true

	pressKeyOnce(Enum.KeyCode.Q, 0.14)
	pressKeyOnce(Enum.KeyCode.E, 0.14)
end

local function pulseTouchAndTool(char, targetPart, lightOnly)
	local tool = char and char:FindFirstChildOfClass("Tool")
	if tool then
		pcall(function() tool:Activate() end)
		if not lightOnly then
			if typeof(firetouchinterest) == "function" and targetPart then
				for _, part in ipairs(tool:GetDescendants()) do
					if part:IsA("BasePart") then
						pcall(function()
							firetouchinterest(part, targetPart, 0)
							firetouchinterest(part, targetPart, 1)
						end)
					end
				end
			end
			for _, desc in ipairs(tool:GetDescendants()) do
				if desc:IsA("RemoteEvent") then
					local n = string.lower(desc.Name)
					if string.find(n, "m1") or string.find(n, "hit") or string.find(n, "slash") or string.find(n, "swing") or string.find(n, "atk") or string.find(n, "attack") or string.find(n, "damage") then
						pcall(function() desc:FireServer(targetPart, targetPart and targetPart.Position) end)
					end
				end
			end
		end
	end

	local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local cx, cy = vp.X * 0.55, vp.Y * 0.55

	pcall(function()
		if VirtualInputManager then
			local inset = GuiService:GetGuiInset()
			local ty = cy + inset.Y
			sendTouchAt(cx, ty, 0.035)
			if not lightOnly then
				VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
				task.delay(0.035, function()
					pcall(function()
						VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
					end)
				end)
			end
		elseif not lightOnly and typeof(mouse1click) == "function" then
			mouse1click()
		end
	end)
end

local function performM1(char, targetPart, isWeakSpot)
	if isWeakSpot then
		waitingKillCheck = false
		setStatus("Zayif Nokta: " .. tostring(targetPart and targetPart.Name or "Nokta"))
	else
		scanNapes()
		aliveCountBeforeM1 = countAliveTitans()
		waitingKillCheck = true
		m1FiredAt = tick()
		setStatus("M1 Atildi - Kontrol")
	end

	pulseTouchAndTool(char, targetPart, false)

	local tool = char and char:FindFirstChildOfClass("Tool")
	local slashEv = ReplicatedStorage:FindFirstChild("TitanSlashEvent")
	if slashEv and slashEv:IsA("RemoteEvent") then
		pcall(function() slashEv:FireServer(targetPart, tool) end)
	end
end

RunService.Heartbeat:Connect(function()
	local ok, err = pcall(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")

		if autoRespawnEnabled then
			local isDeadOrMissing = (not root or not hum or hum.Health <= 0)
			if isDeadOrMissing then
				if not deadSince then
					deadSince = tick()
				end
				triggerMobileRespawn(false)
				return
			else
				deadSince = nil
				local visibleBtns = findVisibleRespawnButtons()
				if #visibleBtns > 0 then
					triggerMobileRespawn(false)
				end
			end
		else
			deadSince = nil
		end

		if not root or not hum or hum.Health <= 0 then
			return
		end

		local nearestNape = findNearestNape(root.Position)
		if not isNapeAlive(currentTargetNape) then
			releaseHooks()
			clearKillCheck()
			reachedOverhead = false
			currentAttackPart = nil
			currentTargetNape = nearestNape
			currentTitanModel = currentTargetNape and (napeMetaMap[currentTargetNape] and napeMetaMap[currentTargetNape].model or currentTargetNape:FindFirstAncestorOfClass("Model")) or nil
			state = "HOOK_NAPE"
			stateStartTime = tick()
		end

		local meta = currentTargetNape and napeMetaMap[currentTargetNape]
		local isNineTitan = meta and meta.isNineTitan or false
		local titanLabel = (meta and meta.titanLabel and #meta.titanLabel > 0) and meta.titanLabel or "9-Titan"

		if currentTargetNape and espEnabled then
			setESP(currentTargetNape, true, isNineTitan)
		end

		if not autoEnabled or not currentTargetNape then
			releaseHooks()
			clearKillCheck()
			reachedOverhead = false
			setNoClip(char, false)
			wasGrabbedLastFrame = false
			return
		end

		if autoEscapeEnabled and isPlayerGrabbed(char, root, hum) then
			wasGrabbedLastFrame = true
			handleGrabbedState(char, root)
			return
		elseif wasGrabbedLastFrame then
			wasGrabbedLastFrame = false
			enterRetreat(root, currentTargetNape.Position)
			return
		end

		setNoClip(char, true)

		-- KILICLAR KIRILDIYSA YENILENENE KADAR TITANDAN UZAGA VE YUKARIYA GERI CEKIL
		if autoReloadBladesEnabled then
			local hasBlade, nextUsableTool = checkInventoryBlades(char)
			if not hasBlade then
				releaseHooks()
				reachedOverhead = false

				if not bladeRetreatDir then
					local flatAway = Vector3.new(
						root.Position.X - currentTargetNape.Position.X,
						0,
						root.Position.Z - currentTargetNape.Position.Z
					)
					if flatAway.Magnitude < 0.1 then
						flatAway = -root.CFrame.LookVector
						flatAway = Vector3.new(flatAway.X, 0, flatAway.Z)
					end
					if flatAway.Magnitude < 0.1 then
						flatAway = Vector3.new(0, 0, 1)
					end
					bladeRetreatDir = flatAway.Unit
				end

				local safeRetreatPos = currentTargetNape.Position
					+ (bladeRetreatDir * BLADE_RETREAT_BACK_DIST)
					+ Vector3.new(0, BLADE_RETREAT_HEIGHT, 0)
				local toSafe = safeRetreatPos - root.Position

				if toSafe.Magnitude > 4 then
					root.AssemblyLinearVelocity = toSafe.Unit * math.max(RETREAT_SPEED, PULL_SPEED)
				else
					root.AssemblyLinearVelocity = Vector3.zero
				end

				performBladeReload(char, hum)
				return
			else
				if outOfBladesSince ~= nil then
					outOfBladesSince = nil
					bladeRetreatDir = nil
					reachedOverhead = false
					state = "HOOK_NAPE"
					stateStartTime = tick()
					setStatus("Kilic Yenilendi - Saldiriya Donuluyor")
				end
				if nextUsableTool and nextUsableTool.Parent ~= char then
					pcall(function() hum:EquipTool(nextUsableTool) end)
				end
			end
		else
			outOfBladesSince = nil
			bladeRetreatDir = nil
		end

		local now = tick()

		local activeTargetPart = currentTargetNape
		local attackingWeakSpot = false

		if nineTitansWeakSpotEnabled and isNineTitan and currentTitanModel then
			if not currentAttackPart or not currentAttackPart.Parent or not isWeakSpotPart(currentAttackPart) then
				if currentAttackPart then
					clearedWeakSpots[currentAttackPart] = true
				end
				currentAttackPart = findNextWeakSpot(currentTitanModel, root.Position)
			end
			if currentAttackPart and currentAttackPart.Parent then
				activeTargetPart = currentAttackPart
				attackingWeakSpot = true
			end
		else
			currentAttackPart = nil
		end

		local targetPos = activeTargetPart.Position
		local dist = (targetPos - root.Position).Magnitude

		if waitingKillCheck and not attackingWeakSpot then
			scanNapes()
			local aliveNow = countAliveTitans()
			if aliveNow < aliveCountBeforeM1 or not isNapeAlive(currentTargetNape) then
				clearKillCheck()
				reachedOverhead = false
				currentAttackPart = nil
				currentTargetNape = findNearestNape(root.Position)
				currentTitanModel = currentTargetNape and (napeMetaMap[currentTargetNape] and napeMetaMap[currentTargetNape].model or currentTargetNape:FindFirstAncestorOfClass("Model")) or nil
				state = "HOOK_NAPE"
				stateStartTime = now
				setStatus("Kesildi - Yeni Hedef")
				return
			elseif (now - m1FiredAt) >= FAIL_CHECK_WINDOW then
				clearKillCheck()
				enterRetreat(root, targetPos)
				return
			end
		end

		if state == "RETREAT" then
			releaseHooks()
			root.AssemblyLinearVelocity = retreatDir * RETREAT_SPEED
			if (now - stateStartTime) >= RETREAT_DURATION then
				reachedOverhead = false
				state = "HOOK_NAPE"
				stateStartTime = now
				setStatus("Hedefe Donuluyor")
			end
			return
		end

		local aimPos = targetPos + (-activeTargetPart.CFrame.LookVector * 2)
		if overheadStrikeEnabled then
			local overheadPos = aimPos + Vector3.new(0, OVERHEAD_HEIGHT, 0)
			if not reachedOverhead then
				setStatus("100-150 Stud Yukari Cikiyor")
				if (overheadPos - root.Position).Magnitude <= OVERHEAD_REACH_DIST then
					reachedOverhead = true
				else
					aimPos = overheadPos
				end
			else
				setStatus(attackingWeakSpot and (titanLabel .. ": Zayif Nokta") or "Ustten Enseye Iniyor")
			end
		else
			if attackingWeakSpot then
				setStatus(titanLabel .. " Zayif Nokta: " .. activeTargetPart.Name)
			else
				setStatus("Ense Hedefleniyor")
			end
		end

		local toGoal = aimPos - root.Position

		root.CFrame = CFrame.lookAt(root.Position, targetPos)
		camera = Workspace.CurrentCamera
		if camera then
			camera.CFrame = CFrame.lookAt(camera.CFrame.Position, targetPos)
		end

		trySmartHook(targetPos, dist)

		if toGoal.Magnitude > 1.5 then
			root.AssemblyLinearVelocity = toGoal.Unit * PULL_SPEED
		else
			root.AssemblyLinearVelocity = Vector3.zero
		end

		local canStrikeByMode = (not overheadStrikeEnabled) or reachedOverhead
		if canStrikeByMode and dist <= STRIKE_DISTANCE and (now - lastAttackTime) >= ATTACK_DELAY and not waitingKillCheck then
			lastAttackTime = now
			lastKeepaliveTime = now
			performM1(char, activeTargetPart, attackingWeakSpot)
			if attackingWeakSpot then
				task.delay(0.18, function()
					if activeTargetPart then
						clearedWeakSpots[activeTargetPart] = true
					end
					if currentAttackPart == activeTargetPart then
						currentAttackPart = nil
					end
				end)
			end
		elseif (now - lastKeepaliveTime) >= IDLE_KEEPALIVE_INTERVAL then
			lastKeepaliveTime = now
			pulseTouchAndTool(char, activeTargetPart, true)
		end
	end)

	if not ok then
		warn("[TitanExec v18 Mobile] Hata:", err)
		setStatus("Hata: Console'a bak")
	end
end)

print("[TitanExec v18 Mobile] Yuklendi.")
