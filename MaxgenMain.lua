
--========================================================
-- MAXGEN AUTO FARM PANEL
-- Jenis: LocalScript
-- Letakkan: StarterPlayer > StarterPlayerScripts
--
-- Semua pemain dapat menggunakan Auto Farm.
-- Sistem waktu, ADMIN, dan aktivasi sistem dihapus.
--========================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

--------------------------------------------------------
-- PENGATURAN
--------------------------------------------------------

local JOB_NAME = "Job"
local VEHICLE_NAME = "BP"
local BEAM_NAME = "DeliveryBeam"

local stepSize = 20
local STEP_MIN = 10
local STEP_MAX = 300
local STEP_INC = 10

local STEP_DELAY = 0.1
local ARRIVE_DISTANCE = 4
local BEAM_GRACE = 1.5
local JOB_OFFSET = Vector3.new(0, 0, 0)

--------------------------------------------------------
-- UTILITAS
--------------------------------------------------------

local function new(class, props, parent)
	local obj = Instance.new(class)

	for key, value in pairs(props) do
		obj[key] = value
	end

	obj.Parent = parent
	return obj
end

local function tween(obj, goal, duration)
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(
			duration or 0.2,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		goal
	)

	tw:Play()
	return tw
end

--------------------------------------------------------
-- STATUS AUTO FARM
--------------------------------------------------------

local enabled = false
local currentRun = 0
local cache = {}

local setStatus = function() end

local function active(runId)
	return enabled and runId == currentRun
end

local function getChar()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")

	if hum and root and hum.Health > 0 then
		return char, hum, root
	end
end

--------------------------------------------------------
-- PENCARIAN OBJECT
--------------------------------------------------------

local function find(name, class)
	local cached = cache[name]

	if cached and cached:IsDescendantOf(workspace) then
		return cached
	end

	cache[name] = nil

	local lowerName = name:lower()

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA(class) and obj.Name:lower() == lowerName then
			cache[name] = obj
			return obj
		end
	end
end

local function waitFor(name, class, timeout, runId)
	local startTime = os.clock()

	while active(runId) and os.clock() - startTime < timeout do
		local obj = find(name, class)

		if obj then
			return obj
		end

		task.wait(0.3)
	end
end

local function findBeam()
	local lowerName = BEAM_NAME:lower()

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Beam") and obj.Name:lower() == lowerName then
			return obj
		end
	end
end

local function waitBeam(timeout, runId)
	local startTime = os.clock()

	while active(runId) and os.clock() - startTime < timeout do
		local beam = findBeam()

		if beam then
			return beam
		end

		task.wait(0.3)
	end
end

--------------------------------------------------------
-- KENDARAAN
--------------------------------------------------------

local function getSeat(bp)
	return bp:FindFirstChildWhichIsA("VehicleSeat", true)
		or bp:FindFirstChildWhichIsA("Seat", true)
end

local function sit(bp, runId)
	local seat = getSeat(bp)

	if not seat then
		return false
	end

	for _ = 1, 6 do
		if not active(runId) then
			return false
		end

		local _, hum, root = getChar()

		if not hum then
			return false
		end

		if hum.SeatPart and hum.SeatPart:IsDescendantOf(bp) then
			return true
		end

		root.CFrame = seat.CFrame * CFrame.new(0, 2, 0)
		task.wait(0.4)
	end

	local _, hum = getChar()

	return hum ~= nil
		and hum.SeatPart ~= nil
		and hum.SeatPart:IsDescendantOf(bp)
end

--------------------------------------------------------
-- TARGET BEAM
--------------------------------------------------------

local function beamTarget(beam, char, bp)
	if not beam or not beam.Parent then
		return nil
	end

	local a0 = beam.Attachment0
	local a1 = beam.Attachment1

	local function valid(attachment)
		return attachment
			and not attachment:IsDescendantOf(char)
			and not attachment:IsDescendantOf(bp)
	end

	local attachment =
		(valid(a1) and a1)
		or (valid(a0) and a0)
		or a1
		or a0

	if attachment then
		return attachment.WorldPosition
	end

	return nil
end

--------------------------------------------------------
-- PERMUKAAN TANAH
--------------------------------------------------------

local function surfaceY(pos, ignore, baseY)
	local params = RaycastParams.new()

	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true

	local hit =
		workspace:Raycast(
			Vector3.new(pos.X, baseY + 6, pos.Z),
			Vector3.new(0, -150, 0),
			params
		)
		or workspace:Raycast(
			Vector3.new(pos.X, baseY + 60, pos.Z),
			Vector3.new(0, -250, 0),
			params
		)

	return hit and hit.Position.Y or nil
end

--------------------------------------------------------
-- NOCLIP SEMENTARA
--------------------------------------------------------

local noclipSaved = {}

local function setNoclip(on, char, bp)
	if on then
		for _, root in ipairs({char, bp}) do
			for _, obj in ipairs(root:GetDescendants()) do
				if obj:IsA("BasePart") and noclipSaved[obj] == nil then
					noclipSaved[obj] = obj.CanCollide
					obj.CanCollide = false
				end
			end
		end
	else
		for part, original in pairs(noclipSaved) do
			if part.Parent then
				part.CanCollide = original
			end
		end

		table.clear(noclipSaved)
	end
end

--------------------------------------------------------
-- BERDIRI DI JOB
--------------------------------------------------------

local function standAtJob(job)
	local char, hum, root = getChar()

	if not char then
		return
	end

	local top =
		job.Position
		+ job.CFrame.UpVector * (job.Size.Y / 2)

	local shift = job.CFrame:VectorToWorldSpace(JOB_OFFSET)

	local rise =
		hum.HipHeight
		+ root.Size.Y / 2
		+ (hum.RigType == Enum.HumanoidRigType.R6 and 2 or 0)
		+ 0.3

	local pos = top + shift + Vector3.new(0, rise, 0)

	local look = Vector3.new(
		job.CFrame.LookVector.X,
		0,
		job.CFrame.LookVector.Z
	)

	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end

	hum.Sit = false
	hum.PlatformStand = false

	char:PivotTo(CFrame.lookAt(pos, pos + look))

	pcall(function()
		root.AssemblyLinearVelocity = Vector3.zero
	end)

	hum:ChangeState(Enum.HumanoidStateType.GettingUp)
end

--------------------------------------------------------
-- MENGIKUTI DELIVERY BEAM
--------------------------------------------------------

local function drive(bp, beam, runId)
	local char = player.Character

	if not char then
		return "karakter hilang"
	end

	local ignore = {bp}

	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end

	local seat = getSeat(bp)
	local pos0 = bp:GetPivot().Position

	local ground0 = surfaceY(pos0, ignore, pos0.Y)
	local hover = ground0
		and math.clamp(pos0.Y - ground0, 0.5, 8)
		or 3

	local lastGround = ground0 or (pos0.Y - hover)
	local holdY = pos0.Y

	setNoclip(true, char, bp)

	local holdConn = RunService.Heartbeat:Connect(function()
		if not bp.Parent then
			return
		end

		local cf = bp:GetPivot()

		if math.abs(cf.Position.Y - holdY) > 0.05 then
			bp:PivotTo(
				CFrame.new(cf.X, holdY, cf.Z) * cf.Rotation
			)
		end

		if seat then
			pcall(function()
				seat.AssemblyLinearVelocity = Vector3.zero
				seat.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end)

	local function run()
		local lostAt = nil

		while active(runId) do
			local c, hum = getChar()

			if not c then
				return "karakter hilang"
			end

			if not (
				hum.SeatPart
				and hum.SeatPart:IsDescendantOf(bp)
			) then
				return "turun dari BP"
			end

			if not (
				beam
				and beam.Parent
				and beam:IsDescendantOf(workspace)
			) then
				beam = findBeam()
			end

			if not beam then
				lostAt = lostAt or os.clock()

				if os.clock() - lostAt >= BEAM_GRACE then
					return "job selesai"
				end

				setStatus("Beam hilang, memastikan...")
				task.wait(0.1)
			else
				lostAt = nil

				local target = beamTarget(beam, c, bp)

				if target then
					local pos = bp:GetPivot().Position

					local flat = Vector3.new(
						target.X - pos.X,
						0,
						target.Z - pos.Z
					)

					local dist = flat.Magnitude

					if dist > ARRIVE_DISTANCE then
						setStatus("Mengikuti " .. BEAM_NAME)

						local dir = flat.Unit
						local newPos =
							pos + dir * math.min(stepSize, dist)

						local gy = surfaceY(
							newPos,
							ignore,
							lastGround
						)

						if gy then
							lastGround = gy
						end

						newPos = Vector3.new(
							newPos.X,
							lastGround + hover,
							newPos.Z
						)

						holdY = newPos.Y

						bp:PivotTo(
							CFrame.lookAt(newPos, newPos + dir)
						)
					else
						setStatus("Di titik tujuan, menunggu beam hilang")
					end
				end

				task.wait(STEP_DELAY)
			end
		end

		return "dihentikan"
	end

	local ok, result = pcall(run)

	holdConn:Disconnect()
	setNoclip(false)

	return ok and result or "error"
end

--------------------------------------------------------
-- LOOP AUTO FARM
--------------------------------------------------------

local function farmLoop(runId)
	while active(runId) do
		local char, hum = getChar()

		if not char then
			setStatus("Menunggu karakter...")
			task.wait(1)
		else
			if hum.SeatPart then
				hum.Sit = false
				hum.Jump = true
				task.wait(0.4)
			end

			local job = find(JOB_NAME, "BasePart")

			if job then
				setStatus("Teleport ke " .. JOB_NAME)
				standAtJob(job)
			else
				setStatus("Part " .. JOB_NAME .. " tidak ditemukan")
			end

			task.wait(1.5)

			local bp = waitFor(
				VEHICLE_NAME,
				"Model",
				8,
				runId
			)

			if bp then
				setStatus("Naik " .. VEHICLE_NAME)

				if sit(bp, runId) then
					local beam = waitBeam(10, runId)

					if beam then
						setStatus("Mengikuti " .. BEAM_NAME)

						local result = drive(bp, beam, runId)

						if active(runId) then
							setStatus("Selesai: " .. result)
						end

						task.wait(1)
					else
						setStatus(BEAM_NAME .. " belum muncul")
					end
				else
					setStatus("Gagal naik " .. VEHICLE_NAME)
				end
			else
				setStatus(VEHICLE_NAME .. " tidak ditemukan")
			end

			task.wait(0.5)
		end
	end
end

local function setEnabled(on)
	enabled = on
	currentRun += 1

	if on then
		local runId = currentRun
		task.spawn(farmLoop, runId)
	else
		setNoclip(false)
		setStatus("Berhenti")
	end
end

--------------------------------------------------------
-- GUI UTAMA
--------------------------------------------------------

local BG = Color3.fromRGB(20, 22, 28)
local CARD = Color3.fromRGB(30, 33, 42)
local TEXT = Color3.fromRGB(235, 237, 245)
local DIM = Color3.fromRGB(140, 146, 165)
local ACCENT = Color3.fromRGB(110, 120, 255)
local OFF = Color3.fromRGB(64, 68, 82)

local gui = new("ScreenGui", {
	Name = "MaxgenFarm",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

local WIN_W = 270
local WIN_H = 274

local window = new("Frame", {
	Size = UDim2.fromOffset(WIN_W, WIN_H),
	Position = UDim2.fromOffset(24, 90),
	BackgroundColor3 = BG,
	BorderSizePixel = 0,
}, gui)

new("UICorner", {
	CornerRadius = UDim.new(0, 14)
}, window)

new("UIStroke", {
	Color = Color3.fromRGB(55, 60, 78),
	Thickness = 1
}, window)

local winScale = new("UIScale", {
	Scale = 1
}, window)

--------------------------------------------------------
-- HEADER
--------------------------------------------------------

local header = new("Frame", {
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundTransparency = 1,
}, window)

local dot = new("Frame", {
	Size = UDim2.fromOffset(8, 8),
	Position = UDim2.fromOffset(16, 18),
	BackgroundColor3 = ACCENT,
	BorderSizePixel = 0,
}, header)

new("UICorner", {
	CornerRadius = UDim.new(1, 0)
}, dot)

new("TextLabel", {
	Size = UDim2.new(1, -100, 1, 0),
	Position = UDim2.fromOffset(32, 0),
	BackgroundTransparency = 1,
	Text = "MAXGEN FARM",
	TextColor3 = TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
}, header)

local minBtn = new("TextButton", {
	Size = UDim2.fromOffset(28, 28),
	Position = UDim2.new(1, -40, 0, 8),
	BackgroundColor3 = CARD,
	Text = "-",
	TextColor3 = TEXT,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	AutoButtonColor = true,
}, header)

new("UICorner", {
	CornerRadius = UDim.new(0, 8)
}, minBtn)

--------------------------------------------------------
-- KARTU STATUS
--------------------------------------------------------

local statusCard = new("Frame", {
	Size = UDim2.fromOffset(240, 56),
	Position = UDim2.fromOffset(15, 54),
	BackgroundColor3 = CARD,
	BorderSizePixel = 0,
}, window)

new("UICorner", {
	CornerRadius = UDim.new(0, 10)
}, statusCard)

new("TextLabel", {
	Size = UDim2.fromOffset(200, 16),
	Position = UDim2.fromOffset(12, 8),
	BackgroundTransparency = 1,
	Text = "STATUS",
	TextColor3 = DIM,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamMedium,
	TextSize = 10,
}, statusCard)

local statusLabel = new("TextLabel", {
	Size = UDim2.new(1, -24, 0, 22),
	Position = UDim2.fromOffset(12, 26),
	BackgroundTransparency = 1,
	Text = "Siap",
	TextColor3 = TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
}, statusCard)

setStatus = function(value)
	statusLabel.Text = value
end

--------------------------------------------------------
-- BARIS AUTO FARM
--------------------------------------------------------

local farmRow = new("Frame", {
	Size = UDim2.fromOffset(240, 44),
	Position = UDim2.fromOffset(15, 120),
	BackgroundColor3 = CARD,
	BorderSizePixel = 0,
}, window)

new("UICorner", {
	CornerRadius = UDim.new(0, 10)
}, farmRow)

new("TextLabel", {
	Size = UDim2.fromOffset(150, 44),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Text = "Auto Farm",
	TextColor3 = TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
}, farmRow)

local track = new("Frame", {
	Size = UDim2.fromOffset(46, 24),
	Position = UDim2.new(1, -58, 0.5, -12),
	BackgroundColor3 = OFF,
	BorderSizePixel = 0,
}, farmRow)

new("UICorner", {
	CornerRadius = UDim.new(1, 0)
}, track)

local knob = new("Frame", {
	Size = UDim2.fromOffset(18, 18),
	Position = UDim2.fromOffset(3, 3),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
}, track)

new("UICorner", {
	CornerRadius = UDim.new(1, 0)
}, knob)

local switchBtn = new("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
}, track)

local function renderSwitch(on)
	tween(track, {
		BackgroundColor3 = on and ACCENT or OFF
	})

	tween(knob, {
		Position = on
			and UDim2.fromOffset(25, 3)
			or UDim2.fromOffset(3, 3)
	})
end

switchBtn.MouseButton1Click:Connect(function()
	local on = not enabled

	renderSwitch(on)
	setEnabled(on)
end)

--------------------------------------------------------
-- BARIS LANGKAH
--------------------------------------------------------

local speedRow = new("Frame", {
	Size = UDim2.fromOffset(240, 44),
	Position = UDim2.fromOffset(15, 172),
	BackgroundColor3 = CARD,
	BorderSizePixel = 0,
}, window)

new("UICorner", {
	CornerRadius = UDim.new(0, 10)
}, speedRow)

new("TextLabel", {
	Size = UDim2.fromOffset(90, 44),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Text = "Langkah",
	TextColor3 = TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
}, speedRow)

local function stepBtn(text, x)
	local button = new("TextButton", {
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.new(1, x, 0.5, -14),
		BackgroundColor3 = BG,
		Text = text,
		TextColor3 = TEXT,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	}, speedRow)

	new("UICorner", {
		CornerRadius = UDim.new(0, 8)
	}, button)

	return button
end

local minus = stepBtn("-", -112)

local speedLabel = new("TextLabel", {
	Size = UDim2.fromOffset(44, 28),
	Position = UDim2.new(1, -80, 0.5, -14),
	BackgroundTransparency = 1,
	Text = tostring(stepSize),
	TextColor3 = ACCENT,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
}, speedRow)

local plus = stepBtn("+", -38)

minus.MouseButton1Click:Connect(function()
	stepSize = math.max(STEP_MIN, stepSize - STEP_INC)
	speedLabel.Text = tostring(stepSize)
end)

plus.MouseButton1Click:Connect(function()
	stepSize = math.min(STEP_MAX, stepSize + STEP_INC)
	speedLabel.Text = tostring(stepSize)
end)

--------------------------------------------------------
-- STATUS SISTEM (AKTIF UNTUK SEMUA)
--------------------------------------------------------

local GREEN = Color3.fromRGB(74, 222, 128)

local sysRow = new("Frame", {
	Size = UDim2.fromOffset(240, 36),
	Position = UDim2.fromOffset(15, 224),
	BackgroundColor3 = CARD,
	BorderSizePixel = 0,
}, window)

new("UICorner", {
	CornerRadius = UDim.new(0, 10)
}, sysRow)

new("TextLabel", {
	Size = UDim2.fromOffset(70, 36),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Text = "Sistem",
	TextColor3 = TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
}, sysRow)

new("TextLabel", {
	Size = UDim2.fromOffset(104, 36),
	Position = UDim2.fromOffset(72, 0),
	BackgroundTransparency = 1,
	Text = "AKTIF",
	TextColor3 = GREEN,
	TextXAlignment = Enum.TextXAlignment.Right,
	Font = Enum.Font.GothamBold,
	TextSize = 11,
}, sysRow)

local idLabel = new("TextLabel", {
	Size = UDim2.fromOffset(240, 12),
	Position = UDim2.fromOffset(15, 261),
	BackgroundTransparency = 1,
	Text = "Akses terbuka untuk semua pemain",
	TextColor3 = DIM,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.Gotham,
	TextSize = 9,
}, window)

--------------------------------------------------------
-- TOMBOL MENGAMBANG
--------------------------------------------------------

local float = new("TextButton", {
	Size = UDim2.fromOffset(46, 46),
	Position = UDim2.fromOffset(24, 90),
	BackgroundColor3 = ACCENT,
	Text = "M",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	Visible = false,
	AutoButtonColor = false,
}, gui)

new("UICorner", {
	CornerRadius = UDim.new(1, 0)
}, float)

new("UIStroke", {
	Color = Color3.fromRGB(255, 255, 255),
	Transparency = 0.7,
	Thickness = 1
}, float)

local floatScale = new("UIScale", {
	Scale = 1
}, float)

local isOpen = true

local function openWindow()
	isOpen = true

	float.Visible = false

	local screen = gui.AbsoluteSize

	window.Position = UDim2.fromOffset(
		math.clamp(
			window.Position.X.Offset,
			0,
			math.max(0, screen.X - WIN_W)
		),
		math.clamp(
			window.Position.Y.Offset,
			0,
			math.max(0, screen.Y - WIN_H)
		)
	)

	window.Visible = true
	winScale.Scale = 0.85

	tween(winScale, {
		Scale = 1
	}, 0.2)
end

local function closeWindow()
	isOpen = false

	tween(winScale, {
		Scale = 0.85
	}, 0.15)

	task.delay(0.15, function()
		if not isOpen then
			window.Visible = false
			float.Visible = true
			floatScale.Scale = 0.6

			tween(floatScale, {
				Scale = 1
			}, 0.2)
		end
	end)
end

minBtn.MouseButton1Click:Connect(closeWindow)

--------------------------------------------------------
-- GESER PANEL (MOUSE DAN SENTUH)
--------------------------------------------------------

local function makeDraggable(handle, target, onClick)
	local dragging = false
	local moved = false

	local startPoint
	local startPos

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then

			dragging = true
			moved = false

			startPoint = input.Position
			startPos = target.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false

					if not moved and onClick then
						onClick()
					end
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then

			local delta = input.Position - startPoint

			if delta.Magnitude > 6 then
				moved = true
			end

			local screen = gui.AbsoluteSize
			local width = target.Size.X.Offset
			local height = target.Size.Y.Offset

			local nx = math.clamp(
				startPos.X.Offset + delta.X,
				0,
				math.max(0, screen.X - width)
			)

			local ny = math.clamp(
				startPos.Y.Offset + delta.Y,
				0,
				math.max(0, screen.Y - height)
			)

			target.Position = UDim2.fromOffset(nx, ny)
		end
	end)
end

makeDraggable(header, window)
makeDraggable(float, float, openWindow)

--------------------------------------------------------
-- SINKRON POSISI PANEL
--------------------------------------------------------

window:GetPropertyChangedSignal("Position"):Connect(function()
	float.Position = window.Position
end)

float:GetPropertyChangedSignal("Position"):Connect(function()
	window.Position = float.Position
end)

--------------------------------------------------------
-- SELESAI
--------------------------------------------------------

renderSwitch(false)
setStatus("Siap")

print("[MAXGEN] LocalScript berhasil dimuat.")
