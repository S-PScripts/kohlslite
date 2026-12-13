-- KohlsLiteRW by TS2021
-- For Kohls Admin House X
-- How KohlsLite should have been if I was smart
-- NOTE: This will NOT be a full remake as that would genuinely take MONTHS
-- VIBE-CODED
-- Hello

if not game:IsLoaded() then game.Loaded:Wait() end

-- ==========================================
-- 1. CONSTANTS, SERVICES & STATE
-- ==========================================
local SCRIPTNAME = "KOHLSLITE"
local KLVERSION = "RW"
local PREFIX = "."

Players = game:GetService("Players")
TextChatService = game:GetService("TextChatService")
RunService = game:GetService("RunService")
StarterGui = game:GetService("StarterGui")
Lighting = game:GetService("Lighting")
LocalPlayer = Players.LocalPlayer

local activeConnections = {}
local antiCooldowns = {}
local commands = {}
local antis_applied = {}

local main_frame = {
	legacyBehaviour = true -- in this refactor it will not be coded as 'antigear and unantigear', just 'antigear true/false'
}

local msettings = {
	joinlogs = true, -- join/leave logs
}

local ag_settings = {
	antigear = false, -- prevent players from using any tool unless contained in whiteListedGears
	blgears = false,  -- prevent players from using tools in bannedGears
	bannedGears = {
		"VampireVanquisher",
		"testing"
	},
	whiteListedGears = {
		"LinkedSword",
		"testing2"
	},
	gearWhitelisted = {}, -- players who bypass antigear and blgears
	aglogs = true,        -- prints + notifies when gearban triggered
}

local local_antis = {
	antimessage   = false,
	antiblind     = false,
	antigrayscale = false,
	antivoid      = false,
	antiskydive   = false,
}

-- ==========================================
-- 2. CORE & COMMAND HELPERS
-- ==========================================
function prompt(msg)
	local choice = nil
	local response = Instance.new("BindableFunction")

	function response.OnInvoke(answer)
		choice = (answer == "Yes")
	end

	StarterGui:SetCore("SendNotification", {
		Title = SCRIPTNAME .. " Manager",
		Text = msg,
		Duration = math.huge,
		Callback = response,
		Button1 = "Yes",
		Button2 = "No"
	})

	repeat task.wait() until choice ~= nil

	response:Destroy()
	return choice
end

function notify(msg, time)
	StarterGui:SetCore("SendNotification", {
		Title = SCRIPTNAME .. " " .. KLVERSION,
		Text = msg,
		Duration = time or 1
	})
end

function Chat(msg)
	TextChatService.TextChannels.RBXGeneral:SendAsync(msg)
end

function parse_boolean(bol)
	if type(bol) ~= "string" then return nil end
	bol = bol:lower()

	if bol == "true" or bol == "enabled" or bol == "on" then
		return true
	elseif bol == "false" or bol == "disabled" or bol == "off" then
		return false
	end
	return nil
end

local function getPlayer(plr)
	plr = plr:lower()
	local players = Players:GetPlayers()

	for _, v in ipairs(players) do -- exact username/display name match
		if v.Name:lower() == plr or v.DisplayName:lower() == plr then
			return v
		end
	end

	for _, v in ipairs(players) do -- partial username match
		if string.sub(v.Name:lower(), 1, #plr) == plr then
			return v
		end
	end

	for _, v in ipairs(players) do -- partial display name match
		if string.sub(v.DisplayName:lower(), 1, #plr) == plr then
			return v
		end
	end

	if plr == "me" then
		return LocalPlayer
	end

	return nil
end

function resolve_targets(sender, target_str)
	if not target_str or target_str == "me" then
		return {sender}
	elseif target_str == "all" then
		return Players:GetPlayers()
	elseif target_str == "others" then
		local list = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= sender then
				table.insert(list, p)
			end
		end
		return list
	else
		local found = getPlayer(target_str)
		return found and {found} or nil
	end
end

function addcmd(config)
	commands[config.name:lower()] = config

	if config.alias then
		for _, aliasName in ipairs(config.alias) do
			commands[aliasName:lower()] = config
		end
	end
end

function register_bool_cmd(tbl, key, label, description, aliases, custom_arg, onToggle)
	local cmd_name = type(key) == "table" and key[1] or key
	local tbl_key  = type(key) == "table" and key[2] or key

	addcmd {
		name = cmd_name,
		name_arg = custom_arg or (cmd_name .. " <true/false>"),
		alias = aliases or {},
		description = description or ("Enables/disables " .. label),
		func = function(sender, args)
			local att = parse_boolean(args and args[1])

			if att ~= nil then
				if att == tbl[tbl_key] then
					return notify(label .. " is already " .. (tbl[tbl_key] and "enabled" or "disabled"))
				end
				tbl[tbl_key] = att
			elseif main_frame.legacyBehaviour then
				tbl[tbl_key] = not tbl[tbl_key]
			else
				return notify("Please add the 2nd argument: true/false")
			end

			if onToggle then
				onToggle(tbl[tbl_key])
			end

			notify(label .. " has been " .. (tbl[tbl_key] and "enabled" or "disabled"))
		end
	}
end

-- ==========================================
-- 3. ANTI-GEAR & GEARBAN HELPERS
-- ==========================================
function isGearWL(plr)
	return plr == LocalPlayer or table.find(ag_settings.gearWhitelisted, plr.Name) ~= nil
end

function isBlockedTool(toolName)
	if table.find(ag_settings.whiteListedGears, toolName) then
		return false
	end
	if ag_settings.antigear then
		return true
	end
	return ag_settings.blgears and table.find(ag_settings.bannedGears, toolName) ~= nil
end

function check_antigear(plr)
	if isGearWL(plr) then return end
	if not (ag_settings.antigear or ag_settings.blgears) then return end

	local function scanContainer(container)
		if not container then return false end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") and isBlockedTool(item.Name) then
				Chat("ungear " .. plr.Name)
				if ag_settings.aglogs then
					notify(plr.Name .. " had a blacklisted tool: " .. item.Name)
					print(plr.Name .. " had a blacklisted tool: " .. item.Name)
				end
				return true
			end
		end
		return false
	end

	if scanContainer(plr:FindFirstChild("Backpack")) then return end
	scanContainer(plr.Character)
end

function scanAllPlayers(isEnabled)
	if not isEnabled then return end
	for _, plr in ipairs(Players:GetPlayers()) do
		check_antigear(plr)
	end
end

function gear_role(gearid, gn)
	if not LocalPlayer:FindFirstChildOfClass("Backpack") then return false end
	Chat("gear me " .. gearid)
	return LocalPlayer.Backpack:WaitForChild(gn, 3)
end

function gearban_player(plr)
	if not LocalPlayer.Character then return notify("No character found to perform gearban on " .. plr.Name) end
	local pos = LocalPlayer.Character.HumanoidRootPart.CFrame

	local tool = gear_role(82357101, "PortableJustice")
	if not tool then return notify("Time-out in obtaining Portable Justice; do you have admin?") end

	if not plr.Character then return notify(plr.Name .. " is missing Character; cannot perform gearban") end
	Chat("unff " .. plr.Name)
	Chat("speed " .. plr.Name .. " 0")

	LocalPlayer.Character.HumanoidRootPart.CFrame = plr.Character.HumanoidRootPart.CFrame

	tool.Parent = LocalPlayer.Character
	tool.MouseClick:FireServer(plr.Character)
	task.wait(1)

	Chat("reload " .. plr.Name)
	tool:Destroy()
	LocalPlayer.Character.HumanoidRootPart.CFrame = pos
	Chat("ungear me")

	notify("Successfully gearbanned " .. plr.Name)
end

function ungearban_player(plr)
	if not LocalPlayer.Character then return notify("No character found to perform ungearban on " .. plr.Name) end
	local pos = LocalPlayer.Character.HumanoidRootPart.CFrame

	local tool = gear_role(71037101, "DaggerOfShatteredDimensions")
	if not tool then return notify("Time-out in obtaining DOSD; do you have admin?") end

	if not plr.Character then return notify(plr.Name .. " is missing Character; cannot perform ungearban") end
	Chat("speed " .. plr.Name .. " 0")

	LocalPlayer.Character.HumanoidRootPart.CFrame = plr.Character.HumanoidRootPart.CFrame

	tool.Parent = LocalPlayer.Character
	task.wait(0.5)
	LocalPlayer.Character.DaggerOfShatteredDimensions.Remote:FireServer(Enum.KeyCode.Q)
	task.wait(1.5)

	Chat("reload " .. plr.Name)
	tool:Destroy()
	LocalPlayer.Character.HumanoidRootPart.CFrame = pos
	Chat("ungear me")

	notify("Successfully ungearbanned " .. plr.Name)
end

-- ==========================================
-- 4. PLAYER ANTI RULES & LOOP
-- ==========================================
local antiRules = {
	kill      = { cmd = "reset",      cd = 0.6, fn = function(p, c, h) return h and h.Health <= 0 end },
	jail      = { cmd = "unjail",     fn = function(p, c, h, f) return f and f:FindFirstChild(p.Name .. "'s jail") end },
	punish    = { cmd = "unpunish",   fn = function(p) return Lighting:FindFirstChild(p.Name) end },
	freeze    = { cmd = "thaw",       fn = function(p, c) return c and c:FindFirstChild("ice") end },
	fire      = { cmd = "unfire",     fn = function(p, c, h, f, t) return t and t:FindFirstChild("Fire") end },
	glow      = { cmd = "unglow",     fn = function(p, c, h, f, t) return t and t:FindFirstChild("PointLight") end },
	ff        = { cmd = "unff",       fn = function(p, c) return c and c:FindFirstChild("ForceField") end },
	dog       = { cmd = "undog",      fn = function(p, c) return c and c:FindFirstChildWhichIsA("Seat", true) end },
	clone     = { cmd = "unclone",    fn = function(p, c, h, f) return f and f:FindFirstChild(p.Name) end },
	addon     = { cmd = "reset",      cd = 0.6, fn = function(p, c)
		local a = c and c:FindFirstChild("Addon")
		if a then a:Destroy() return true end
		return false
	end },
	name      = { cmd = "unname",     fn = function(p, c) return c and c:FindFirstChildOfClass("Model") end },
	char      = { cmd = "unchar",     fn = function(p) return p.UserId ~= p.CharacterAppearanceId end },
	particles = { cmd = "unparticle", fn = function(p, c, h, f, t) return t and t:FindFirstChildOfClass("ParticleEmitter") end },
	smoke     = { cmd = "unsmoke",    fn = function(p, c, h, f, t) return t and t:FindFirstChildOfClass("Smoke") end },
	sparkles  = { cmd = "unsparkles", fn = function(p, c, h, f, t) return t and t:FindFirstChildOfClass("Sparkles") end },
	spin      = { cmd = "unspin",     fn = function(p, c, h, f, t) return t and t:FindFirstChild("SPINNER") end },
	swag      = { cmd = "normal",     fn = function(p, c) return c and c:FindFirstChild("EpicCape") end },
	size      = { cmd = "unsize",     fn = function(p, c, h, f, t) return t and math.abs(t.Size.Y - 2) > 0.05 end },
	sit       = { cmd = "unsit",      fn = function(p, c, h) return h and h.Sit end },
	stun      = { cmd = "unstun",     fn = function(p, c, h) return h and h.PlatformStand end },
	seizure   = { cmd = "unseizure",  fn = function(p, c) return c and c:FindFirstChild("Seizure") end },
	rocket    = { cmd = "reset",      cd = 0.6, fn = function(p, c) return c and c:FindFirstChild("Rocket") end },
	fly       = { cmd = "unfly", postCmd = "clip", fn = function(p, c, h)
		return c and not c:FindFirstChild("Seizure") and h and h:GetState().Name == "PlatformStanding"
	end },
	health    = { cmd = "health",     arg = " 100", fn = function(p, c, h) return h and h.Health > 0 and math.abs(h.Health - 100) > 0.1 end },
	jump      = { cmd = "normaljump", fn = function(p, c, h) return h and math.abs(h.JumpPower - 50) > 0.1 end },
	speed     = { cmd = "speed",      arg = " 16", fn = function(p, c, h) return h and math.abs(h.WalkSpeed - 16) > 0.1 end },
	setgrav   = { cmd = "respawn",    cd = 0.6, fn = function(p, c, h, f, t) return t and t:FindFirstChildOfClass("BodyForce") end },
}

function canTriggerAnti(key, plrName, cd)
	local id = key .. "_" .. plrName
	local now = os.clock()
	if antiCooldowns[id] and (now - antiCooldowns[id]) < (cd or 0.5) then
		return false
	end
	antiCooldowns[id] = now
	return true
end

function getAdminFolder()
	for _, child in ipairs(workspace.Terrain:GetChildren()) do
		local folder = child:FindFirstChild("Folder")
		if folder then return folder end
	end
	return nil
end

function reg_plr_anti(anti_type, aliases)
	local key = "anti" .. anti_type:lower()

	addcmd {
		name = key,
		name_arg = key .. " <player/all/others> <true/false>",
		alias = aliases or {},
		description = "Adds or removes " .. key .. " on player(s)",
		func = function(sender, args)
			local list = antis_applied[key]
			local arg1 = args and args[1] and args[1]:lower()
			local arg2 = args and args[2] and args[2]:lower()

			local target_str = "me"
			local state = nil

			local arg1_bool = parse_boolean(arg1)
			if arg1_bool ~= nil then
				state = arg1_bool
			elseif arg1 then
				target_str = arg1
				if arg2 then
					state = parse_boolean(arg2)
					if state == nil then
						return notify("Invalid boolean: use true/false")
					end
				end
			end

			local targets = resolve_targets(sender, target_str)
			if not targets or #targets == 0 then
				return notify("Player not found: " .. tostring(target_str))
			end

			local changed = {}
			for _, plr in ipairs(targets) do
				local idx = table.find(list, plr.Name)
				local desired = state

				if desired == nil then
					if not main_frame.legacyBehaviour then
						return notify("Please add the 2nd argument: true/false")
					end
					desired = (idx == nil)
				end

				if desired and not idx then
					table.insert(list, plr.Name)
					table.insert(changed, plr.Name .. " (enabled)")
				elseif not desired and idx then
					table.remove(list, idx)
					table.insert(changed, plr.Name .. " (disabled)")
				end
			end

			if #changed == 0 then
				notify("No changes made (target(s) already in that state)")
			else
				notify(key .. " updated: " .. table.concat(changed, ", "))
			end
		end
	}
end

for antiName in pairs(antiRules) do
	antis_applied["anti" .. antiName] = {}
	reg_plr_anti(antiName)
end

local lastAntiCheck = 0
anti_loop = RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if (now - lastAntiCheck) < 0.1 then return end
	lastAntiCheck = now
	local adminFolder = getAdminFolder()

	for antiName, rule in pairs(antiRules) do
		local key = "anti" .. antiName
		for _, plrName in ipairs(antis_applied[key]) do
			local plr = Players:FindFirstChild(plrName)
			if plr then
				local char = plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local torso = char and (char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
				if rule.fn(plr, char, hum, adminFolder, torso) and canTriggerAnti(key, plrName, rule.cd) then
					Chat(rule.cmd .. " " .. plrName .. (rule.arg or ""))
					if rule.postCmd then
						Chat(rule.postCmd .. " " .. plrName)
					end
				end
			end
		end
	end
end)

-- ==========================================
-- 5. COMMAND REGISTRATION
-- ==========================================
addcmd {
	name = "anti",
	name_arg = "anti<type> <player/all/others> <true/false>",
	alias = {},
	description = "Adds or removes an anti to a player",
	func = function(sender, args)
		notify("Please specify an anti type (e.g. antikill).")
	end
}

addcmd {
	name = "gearwhitelist",
	name_arg = "gearwhitelist <player>",
	alias = {"gearwl", "gwl"},
	description = "Gear-whitelist a player",
	func = function(sender, args)
		if not args[1] then return notify("Enter the username or display name of the player to whitelist.") end

		local RealPlr = getPlayer(args[1])
		if not RealPlr then return notify("Unable to find player starting with: " .. args[1]) end
		if RealPlr == LocalPlayer then return notify("You don't need to whitelist yourself as you are whitelisted by default.") end

		if not isGearWL(RealPlr) then
			table.insert(ag_settings.gearWhitelisted, RealPlr.Name)
			notify(RealPlr.Name .. " has been whitelisted.")
		else
			notify(RealPlr.Name .. " is already gear-whitelisted.")
		end
	end
}

addcmd {
	name = "ungearwhitelist",
	name_arg = "ungearwhitelist <player>",
	alias = {"ungearwl", "ungwl"},
	description = "Remove gear-whitelist from a player",
	func = function(sender, args)
		if not args[1] then return notify("Enter the username or display name of the player to un-whitelist.") end

		local RealPlr = getPlayer(args[1])
		if not RealPlr then return notify("Unable to find player starting with: " .. args[1]) end
		if RealPlr == LocalPlayer then return notify("You cannot un-whitelist yourself.") end

		local idx = table.find(ag_settings.gearWhitelisted, RealPlr.Name)
		if idx then
			table.remove(ag_settings.gearWhitelisted, idx)
			notify(RealPlr.Name .. " has been un-whitelisted.")
			check_antigear(RealPlr)
		else
			notify(RealPlr.Name .. " is not already gear-whitelisted.")
		end
	end
}

addcmd {
	name = "gearban",
	name_arg = "gearban <player>",
	alias = {"gban"},
	description = "Prevents a player using tools via the Portable Justice",
	func = function(sender, args)
		if not args[1] then return notify("Enter the username or display name of the player to gearban.") end

		local RealPlr = getPlayer(args[1])
		if not RealPlr then return notify("Unable to find player starting with: " .. args[1]) end
		if RealPlr == LocalPlayer then
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			notify("You have been gearbanned.")
		else
			if StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) == false then
				return notify("Ungearban yourself BEFORE trying to gearban someone.")
			end
			gearban_player(RealPlr)
		end
	end
}

addcmd {
	name = "ungearban",
	name_arg = "ungearban <player>",
	alias = {"ungb", "ungban"},
	description = "Ungearbans a player via the Dagger Of Shattered Dimensions",
	func = function(sender, args)
		if not args[1] then return notify("Enter the username or display name of the player to ungearban.") end

		local RealPlr = getPlayer(args[1])
		if not RealPlr then return notify("Unable to find player starting with: " .. args[1]) end
		if RealPlr == LocalPlayer then
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
			notify("You have been ungearbanned.")
		else
			if StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) == false then
				return notify("Ungearban YOURSELF before trying to ungearban someone.")
			end
			ungearban_player(RealPlr)
		end
	end
}

register_bool_cmd(
	ag_settings,
	"antigear",
	"Anti-gear",
	"Enables/disables anti-gear (prevent players from using any tools, unless whitelisted)",
	nil,
	nil,
	scanAllPlayers
)

register_bool_cmd(
	ag_settings,
	{"bltools", "blgears"},
	"Blacklisted tool access",
	"Enables/disables blacklisted tool access",
	nil,
	nil,
	scanAllPlayers
)

register_bool_cmd(
	ag_settings,
	{"antigearlogs", "aglogs"},
	"Anti gear logs",
	"Enables/disables anti gear/blacklisted tool logs",
	{"alogs"},
	"alogs <true/false>"
)

register_bool_cmd(
	msettings,
	"joinlogs",
	"Join/leave logs",
	"Enables/disables join/leave logs",
	{"jlogs"},
	"jlogs <true/false>"
)

register_bool_cmd(local_antis, "antimessage",   "Anti-message",   "Blocks admin messages and hints",      {"antimsg"})
register_bool_cmd(local_antis, "antiblind",     "Anti-blind",     "Removes blind screen effects",         {})
register_bool_cmd(local_antis, "antigrayscale", "Anti-grayscale", "Removes grayscale camera effects",     {"antigray"})
register_bool_cmd(local_antis, "antivoid",      "Anti-void",      "Prevents falling into the void",       {})
register_bool_cmd(local_antis, "antiskydive",   "Anti-skydive",   "Prevents being launched into the sky", {})

addcmd {
	name = "kick",
	name_arg = "kick",
	alias = {"selfkick"},
	description = "Kick yourself from the game",
	func = function(sender, args)
		local reason = #args > 0 and table.concat(args, " ") or "You have been kicked."
		local mk = prompt("Kick yourself from the game?")
		if mk then
			LocalPlayer:Kick(reason)
		end
	end
}

addcmd {
	name = "cmdlist",
	name_arg = "cmdlist",
	alias = {"cmds"},
	description = "Prints command list",
	func = function(sender, args)
		for k, v in pairs(commands) do
			if k == v.name:lower() then
				print(v.name_arg .. " - " .. v.description)
			end
		end
	end
}

-- ==========================================
-- 6. EVENT HOOKS & INITIALIZATION
-- ==========================================
local msgNames = { MessageGUI = true, Message = true, HintGUI = true }

local_gui_anti = LocalPlayer:WaitForChild("PlayerGui").DescendantAdded:Connect(function(obj)
	if local_antis.antiblind and obj.Name == "EFFECTGUIBLIND" then
		task.defer(obj.Destroy, obj)
	elseif local_antis.antimessage and msgNames[obj.Name] then
		task.defer(obj.Destroy, obj)
	end
end)

local_cam_anti = workspace.CurrentCamera.ChildAdded:Connect(function(obj)
	if local_antis.antigrayscale and obj.Name == "GrayScale" then
		task.defer(obj.Destroy, obj)
	end
end)

local_ws_msg_anti = workspace.Terrain.DescendantAdded:Connect(function(obj)
	if local_antis.antimessage and obj.Name == "Message" then
		task.defer(obj.Destroy, obj)
	end
end)

local_pos_anti = RunService.Heartbeat:Connect(function()
	if not (local_antis.antivoid or local_antis.antiskydive) then return end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local pos = hrp.Position
	if (local_antis.antivoid and pos.Y < -7) or (local_antis.antiskydive and pos.Y > 256) then
		hrp.CFrame = CFrame.new(pos.X, 5, pos.Z)
		hrp.AssemblyLinearVelocity = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
	end
end)

function build_gear_bl(plr)
	local function hookBackpack(bp)
		if not bp:IsA("Backpack") then return end
		check_antigear(plr)
		if activeConnections[plr] then
			table.insert(activeConnections[plr], bp.ChildAdded:Connect(function(child)
				if child:IsA("Tool") then
					check_antigear(plr)
				end
			end))
		end
	end

	local function hookCharacter(char)
		check_antigear(plr)
		if activeConnections[plr] then
			table.insert(activeConnections[plr], char.ChildAdded:Connect(function(child)
				if child:IsA("Tool") then
					check_antigear(plr)
				end
			end))
		end

		local bp = plr:FindFirstChildOfClass("Backpack") or plr:WaitForChild("Backpack", 5)
		if bp then hookBackpack(bp) end
	end

	if activeConnections[plr] then
		table.insert(activeConnections[plr], plr.CharacterAdded:Connect(hookCharacter))
	end

	if plr.Character then
		task.spawn(hookCharacter, plr.Character)
	end
end

function setupPlayer(plr, sil)
	if plr == LocalPlayer then return end
	if msettings.joinlogs and not sil then
		print(plr.Name .. " joined the server.")
		notify(plr.Name .. " joined the server.")
	end

	destroyPlayer(plr, true)
	activeConnections[plr] = {}

	build_gear_bl(plr)
end

function destroyPlayer(plr, sil)
	if activeConnections[plr] then
		for _, conn in ipairs(activeConnections[plr]) do
			conn:Disconnect()
		end
		activeConnections[plr] = nil
	end

	if msettings.joinlogs and not sil then
		print(plr.Name .. " left the server.")
		notify(plr.Name .. " left the server.")
	end
end

for _, v in ipairs(Players:GetPlayers()) do
	setupPlayer(v, true)
end

plrAdded = Players.PlayerAdded:Connect(setupPlayer)
plrRemoved = Players.PlayerRemoving:Connect(destroyPlayer)

antigear_ws = workspace.DescendantAdded:Connect(function(obj)
	if obj:IsA("Tool") then
		task.defer(function()
			local charOwner = obj.Parent and Players:GetPlayerFromCharacter(obj.Parent)
			if charOwner and isGearWL(charOwner) then
				return
			end

			if isBlockedTool(obj.Name) then
				Chat("ungear others"); Chat("clr")
				if ag_settings.aglogs then
					notify("Blocked tool found on workspace: " .. obj.Name)
					print("Blocked tool found on workspace: " .. obj.Name)
				end
			end
		end)
	end
end)

TextChatService.MessageReceived:Connect(function(tbl)
	if not tbl.TextSource then return end
	local player = Players:GetPlayerByUserId(tbl.TextSource.UserId)
	if player ~= LocalPlayer then return end
	local msg = tbl.Text

	if msg:sub(1, #PREFIX) ~= PREFIX then return end
	local content = msg:sub(#PREFIX + 1)
	local args = content:split(" ")
	local cmdName = table.remove(args, 1):lower()
	local command = commands[cmdName]

	if command and command.func then
		command.func(player, args)
	end
end)

notify(SCRIPTNAME .. KLVERSION .. " EXECUTED SUCCESSFULLY.")
print(SCRIPTNAME .. KLVERSION .. " EXECUTED SUCCESSFULLY.")
print("Prefix: " .. PREFIX)
print("To see the command list, run " .. PREFIX .. "cmdlist")
