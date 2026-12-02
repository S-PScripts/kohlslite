FCSPEED2 = 60
FCSPEEDed = FCSPEED2
FC_ASM = true
FC_MULTIPLER = 2

selected = nil
local FC_ControlModule = nil
if IsOnMobile then
	pcall(function()
		FC_ControlModule = require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule"):WaitForChild("ControlModule"))
	end)
end

function getNextMovement(deltaTime)
	if UserInputService:GetFocusedTextBox() then return CFrame.new() end

	local nextMove = Vector3.new()

	if IsOnMobile and FC_ControlModule then
		local moveVec = FC_ControlModule:GetMoveVector()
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

fc2camera = nil
function onSelected(speaker)
	local char = speaker.Character
	if not char or not getRoot(char) then return end

    fc2camera = Instance.new("Part", workspace)
    fc2camera.CanCollide = false
    fc2camera.Anchored = true
    fc2camera.Transparency = 1
    fc2camera.Name = randomString()
    fc2camera.Position = getRoot(char).Position + Vector3.new(0, 5, 0)

	local root = fc2camera
	-- currentPos = root.Position
		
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

local mouse = LocalPlayer:GetMouse()
mouse.Button1Down:Connect(function()
	if FC_ASM then
		FCSPEEDed = FCSPEED2 * FC_MULTIPLER
	end
end)
mouse.Button1Up:Connect(function()
	FCSPEEDed = FCSPEED2
end)

function ResetCamera(speaker)
    local hrp = speaker.Character and getRoot(speaker.Character)
	if fc2camera and hrp then 
        fc2camera.Position = hrp.Position + Vector3.new(0, 5, 0)
    end
end

addcmd("freecam2", {"fc2"}, function(args, speaker)
    execCmd("unfc2")
    if args[1] then
        FCSPEED2 = tonumber(args[1]) or FCSPEED2
        FCSPEEDed = FCSPEED2
    end
    onSelected(speaker)
end)

addcmd("fcspeed2", {"fcsp2"}, function(args, speaker)
    FCSPEED2 = tonumber(args[1]) or 60
    FCSPEEDed = FCSPEED2
end)

addcmd("fcmf", {"fcmovefaster"}, function(args,speaker)
    FC_ASM = parseBoolean(args[1], not FC_ASM)
end)

addcmd("fcmfmulti", {"fcmfmultiplier"}, function(args,speaker)
    FC_MULTIPLER = tonumber(args[1]) or 2
end)

addcmd("unfreecam2", {"unfc2"}, function(args, speaker)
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
end)

addcmd("resetcam2", {"rc2"}, function(args, speaker)
    ResetCamera(speaker)
end)
