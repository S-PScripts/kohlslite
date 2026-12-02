local FCSPEED2 = 60
local FCSPEEDed = FCSPEED2
local FC_ASM = true
local FC_MULTIPLER = 2

local selected = nil
local fc2camera = nil

local controlModule = nil
if IsOnMobile then
	pcall(function()
		controlModule = require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule"):WaitForChild("ControlModule"))
	end)
end

local function getNextMovement(deltaTime)
	if UserInputService:GetFocusedTextBox() then return CFrame.new() end

	local nextMove = Vector3.new()

	if IsOnMobile and controlModule then
		local moveVec = controlModule:GetMoveVector()
		nextMove = nextMove + Vector3.new(moveVec.X, 0, moveVec.Z)
	else
		-- Left/Right
		if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			nextMove = nextMove + Vector3.new(-1, 0, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			nextMove = nextMove + Vector3.new(1, 0, 0)
		end
		-- Forward/Back
		if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
			nextMove = nextMove + Vector3.new(0, 0, -1)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
			nextMove = nextMove + Vector3.new(0, 0, 1)
		end
		-- Up/Down
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
			nextMove = nextMove + Vector3.new(0, 1, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			nextMove = nextMove + Vector3.new(0, -1, 0)
		end
	end

	if nextMove.Magnitude > 1 then
		nextMove = nextMove.Unit
	end

	return CFrame.new(nextMove * (FCSPEEDed * deltaTime))
end

local function onSelected(speaker)
	local char = speaker.Character
	if not char or not getRoot(char) then return end

	fc2camera = Instance.new("Part", workspace)
	fc2camera.CanCollide = false
	fc2camera.Anchored = true
	fc2camera.Transparency = 1
	fc2camera.Name = randomString()
	fc2camera.Position = getRoot(char).Position + Vector3.new(0, 5, 0)

	local root = fc2camera
	local c = workspace.CurrentCamera
	c.CameraSubject = root
	getRoot(char).Anchored = true

	selected = RunService.RenderStepped:Connect(function(delta)
		local look = c.CFrame.LookVector
		local move = getNextMovement(delta)
		local pos = root.Position
		root.CFrame = CFrame.new(pos, pos + look) * move
	end)
end

local function ResetCamera(speaker)
	local hrp = speaker.Character and getRoot(speaker.Character)
	if fc2camera and hrp then
		fc2camera.Position = hrp.Position + Vector3.new(0, 5, 0)
	end
end

local mouse = LocalPlayer:GetMouse()
mouse.Button1Down:Connect(function()
	if FC_ASM and not IsOnMobile then
		FCSPEEDed = FCSPEED2 * FC_MULTIPLER
	end
end)
mouse.Button1Up:Connect(function()
	FCSPEEDed = FCSPEED2
end)

local Plugin = {
	["PluginName"] = "Freecam2",
	["PluginDescription"] = "Alternative part-based freecam with speed boost and mobile support",
	["Commands"] = {
		["freecam2"] = {
			["ListName"] = "freecam2 / fc2 [speed]",
			["Description"] = "Enables part-based freecam with optional speed",
			["Aliases"] = {"fc2"},
			["Function"] = function(args, speaker)
				execCmd("unfc2")
				if args[1] then
					FCSPEED2 = tonumber(args[1]) or FCSPEED2
					FCSPEEDed = FCSPEED2
				end
				onSelected(speaker)
			end
		},
		["fcspeed2"] = {
			["ListName"] = "fcspeed2 / fcsp2 [speed]",
			["Description"] = "Sets the freecam2 movement speed",
			["Aliases"] = {"fcsp2"},
			["Function"] = function(args, speaker)
				FCSPEED2 = tonumber(args[1]) or 60
				FCSPEEDed = FCSPEED2
			end
		},
		["fcmf"] = {
			["ListName"] = "fcmf / fcmovefaster [true/false]",
			["Description"] = "Toggles holding left-click to move faster in freecam2",
			["Aliases"] = {"fcmovefaster"},
			["Function"] = function(args, speaker)
				FC_ASM = parseBoolean(args[1], not FC_ASM)
			end
		},
		["fcmfmulti"] = {
			["ListName"] = "fcmfmulti / fcmfmultiplier [number]",
			["Description"] = "Sets the speed multiplier when holding left-click",
			["Aliases"] = {"fcmfmultiplier"},
			["Function"] = function(args, speaker)
				FC_MULTIPLER = tonumber(args[1]) or 2
			end
		},
		["unfreecam2"] = {
			["ListName"] = "unfreecam2 / unfc2",
			["Description"] = "Disables freecam2 and returns camera to character",
			["Aliases"] = {"unfc2"},
			["Function"] = function(args, speaker)
				if selected then
					selected:Disconnect()
					selected = nil
				end
				if fc2camera then
					fc2camera:Destroy()
					fc2camera = nil
				end
				local char = speaker.Character
				local hum = char and char:FindFirstChildWhichIsA("Humanoid")
				local root = char and getRoot(speaker.Character)
				if root then root.Anchored = false end
				if hum then
					workspace.CurrentCamera.CameraSubject = hum
				end
			end
		},
		["resetcam2"] = {
			["ListName"] = "resetcam2 / rc2",
			["Description"] = "Resets freecam2 position back to your character",
			["Aliases"] = {"rc2"},
			["Function"] = function(args, speaker)
				ResetCamera(speaker)
			end
		}
	}
}

return Plugin
