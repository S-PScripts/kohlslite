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
GAMEFOLDER = "_GameFolder"

local activeConnections = {}
local antiCooldowns = {}
local commands = {}
local antis_applied = {}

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

local ws_antis = {
    antidisco 	= false,
    antiflash 	= false,
    antifog 	= false,  -- combines fogend, fogstart, fogcolor
    antitime 	= false,
    antiambient = false,  -- combines ambient, outdoorambient, brightness
    antiilight 	= false,
    antitripmine = true,
    antiegg 	= false,
    antiplant 	= false,
}

local auto_stuff = {
    autoff = false,
    autogod = false,
    autochar = false,
    autocharlist = {},
    autocharid = LocalPlayer.UserId,
}

local admin = {
	perm = true,
	loopgrab = false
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

function getPlayer(plr)
	plr = plr:lower()

	if plr == "me" then
		return LocalPlayer
	end
	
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

	return nil
end

function resolve_targets(sender, target_str)
	local players = Players:GetPlayers()

	target_str = target_str and target_str:lower() or "me"
	if not target_str or target_str == "me" then
		return {sender}
	elseif target_str == "all" then
		return players
	elseif target_str == "others" then
		local list = {}
		for _, p in ipairs(players) do
			if p ~= sender then
				table.insert(list, p)
			end
		end
		return list
	elseif target_str == "random" then
		table.remove(players, table.find(players, sender))
		if #players == 0 then return {sender} end
		return {players[math.random(1,#players)]}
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

function register_toggle_pair(tbl, key, label, desc, aliases, onToggle)
	local baseCmd = type(key) == "table" and key[1] or key
	local stateKey = type(key) == "table" and key[2] or key
	local offCmd = "un" .. baseCmd

	local offAliases = {}
	for _, a in ipairs(aliases or {}) do
		table.insert(offAliases, "un" .. a)
	end

	local function applyState(enable)
		local statusWord = enable and "enabled" or "disabled"
		if tbl[stateKey] == enable then
			return notify(label .. " is already " .. statusWord)
		end
		tbl[stateKey] = enable
		if onToggle then
			onToggle(enable)
		end
		notify(label .. " has been " .. statusWord)
	end

	addcmd {
		name = baseCmd,
		name_arg = baseCmd,
		alias = aliases or {},
		description = "Enables " .. (desc or label),
		func = function() applyState(true) end
	}

	addcmd {
		name = offCmd,
		name_arg = offCmd,
		alias = offAliases,
		description = "Disables " .. (desc or label),
		func = function() applyState(false) end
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

	autoff = { prefix = "", cmd = "ff", fn = function(p, c) return c and not c:FindFirstChild("ForceField") end },
	autogod = { prefix = "", cmd = "god", fn = function(p, c, h) return h and tostring(h.MaxHealth) ~= "inf" end },
	char = { prefix = "", cmd = "char", cd = 0.6, arg = function() return " " .. tostring(auto_stuff.autocharid) end,
    fn = function(p) return p.CharacterAppearanceId ~= auto_stuff.autocharid end },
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

function getMainFolder()
    local main = workspace.Terrain:FindFirstChild(GAMEFOLDER)
    return main and main:FindFirstChild("Folder") or nil
end

function getPadsFolder()
    for _, child in ipairs(workspace.Terrain:GetChildren()) do
        local admin = child:FindFirstChild("Admin")
        if admin and admin:FindFirstChild("Pads") then
            return admin.Pads
        end
    end
    return nil
end

function onLightingToggle(enabled)
    if enabled then checkLighting() end
end

function onWorkspaceToggle(enabled)
    if not enabled then return end
    if (ws_antis.antidisco or ws_antis.antiflash) and workspace:FindFirstChild("LightEdit") then
        Chat("fix")
    end
    for objName, settingKey in pairs(clearTargets) do
        if ws_antis[settingKey] and workspace:FindFirstChild(objName) then
            workspace[objName]:Destroy()
            Chat("clr")
        end
    end
end

function set_anti_state(key, sender, target_str, desired)
	local list = antis_applied[key]
	target_str = (target_str and target_str ~= "") and target_str or "me"

	local targets = resolve_targets(sender, target_str)
	if not targets or #targets == 0 then
		return notify("Player not found: " .. tostring(target_str))
	end

	local changed = {}
	for _, plr in ipairs(targets) do
		local idx = table.find(list, plr.Name)
		if desired and not idx then
			table.insert(list, plr.Name)
			table.insert(changed, plr.Name)
		elseif not desired and idx then
			table.remove(list, idx)
			table.insert(changed, plr.Name)
		end
	end

	local action = desired and "enabled" or "disabled"
	if #changed == 0 then
		notify(key .. " already " .. action .. " for target(s)")
	else
		notify(key .. " " .. action .. " for: " .. table.concat(changed, ", "))
	end
end

function reg_plr_anti(ruleName, aliases, prefix)
    local pfx = prefix or "anti"
    local key = pfx .. ruleName:lower()
	local unkey = "un" .. key

	local unaliases = {}
	for _, a in ipairs(aliases or {}) do
		table.insert(unaliases, "un" .. a)
	end

	addcmd {
		name = key,
		name_arg = key .. " [player/all/others]",
		alias = aliases or {},
		description = "Enables " .. key .. " on player(s)",
		func = function(sender, args)
			set_anti_state(key, sender, args and args[1], true)
		end
	}

	addcmd {
		name = unkey,
		name_arg = unkey .. " [player/all/others]",
		alias = unaliases,
		description = "Disables " .. key .. " on player(s)",
		func = function(sender, args)
			set_anti_state(key, sender, args and args[1], false)
		end
	}
end

for antiName in pairs(antiRules) do
	antis_applied["anti" .. antiName] = {}
	reg_plr_anti(antiName)
end

register_toggle_pair(auto_stuff, "autoff", "Auto-FF", "Automatically reapplies ForceField")
register_toggle_pair(auto_stuff, "autogod", "Auto-God", "Automatically reapplies god mode")

local lastAntiCheck = 0
anti_loop = RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if (now - lastAntiCheck) < 0.1 then return end
	lastAntiCheck = now
	local adminFolder = getMainFolder()

	for antiName, rule in pairs(antiRules) do
		local key = (rule.prefix or "anti") .. antiName
		for _, plrName in ipairs(antis_applied[key]) do
			local plr = Players:FindFirstChild(plrName)
			if plr then
				local char = plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local torso = char and (char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
				if rule.fn(plr, char, hum, adminFolder, torso) and canTriggerAnti(key, plrName, rule.cd) then
					Chat(rule.cmd .. " " .. plrName .. (rule.arg or ""))
					if rule.postCmd then
						local argStr = type(rule.arg) == "function" and rule.arg(plr) or (rule.arg or "")
						Chat(rule.cmd .. " " .. plrName .. argStr)
						if rule.postCmd then Chat(rule.postCmd .. " " .. plrName) end
					end
				end
			end
		end
	end

end)

function checkLighting()
    if ws_antis.antifog then
        if Lighting.FogEnd ~= 100000 and canTriggerAnti("ws", "fogend", 0.5) then
            Chat("fogend 100000")
        end
        if Lighting.FogStart ~= 0 and canTriggerAnti("ws", "fogstart", 0.5) then
            Chat("fogstart 0")
        end
        if Lighting.FogColor ~= Color3.fromRGB(192, 192, 192) and canTriggerAnti("ws", "fogcolor", 0.5) then
            Chat("fogcolor 192 192 192")
        end
    end

    if ws_antis.antitime and Lighting.ClockTime ~= 14 and canTriggerAnti("ws", "time", 0.5) then
        Chat("time 14")
    end

    if ws_antis.antiambient then
        if Lighting.Ambient ~= Color3.new(0, 0, 0) and canTriggerAnti("ws", "ambient", 0.5) then
            Chat("ambient 0 0 0")
        end
        if Lighting.OutdoorAmbient ~= Color3.fromRGB(128, 128, 128) and canTriggerAnti("ws", "outamb", 0.5) then
            Chat("outdoorambient 128 128 128")
        end
        if Lighting.Brightness ~= 1 and canTriggerAnti("ws", "brightness", 0.5) then
            Chat("brightness 1")
        end
    end
end

Lighting.Changed:Connect(checkLighting)

clearTargets = {
    SubspaceTripmine = "antitripmine",
    EggBomb = "antiegg",
    BitePlant = "antiplant",
}

workspace.ChildAdded:Connect(function(obj)
    if (ws_antis.antidisco or ws_antis.antiflash) and obj.Name == "LightEdit" then
        if canTriggerAnti("ws", "lightedit", 0.5) then Chat("fix") end
    elseif ws_antis.antiilight then
        if obj.Name == "StarShard" or (obj.Name == "Part" and obj:FindFirstChild("Twinkle")) then
            task.defer(obj.Destroy, obj)
        end
    elseif clearTargets[obj.Name] and ws_antis[clearTargets[obj.Name]] then
        task.defer(obj.Destroy, obj)
        if canTriggerAnti("ws", "clr", 0.5) then Chat("clr") end
    end
end)

-- ==========================================
-- 5. COMMAND REGISTRATION
-- ==========================================
addcmd {
	name = "anti",
	name_arg = "anti<type> [player/all/others]",
	alias = {},
	description = "Enables an anti on player(s) (e.g. .antikill)",
	func = function(sender, args)
		notify("Specify an anti type without a space (e.g. .antikill me).")
	end
}

addcmd {
	name = "unanti",
	name_arg = "unanti<type> [player/all/others]",
	alias = {},
	description = "Disables an anti on player(s) (e.g. .unantikill)",
	func = function(sender, args)
		notify("Specify an anti type without a space (e.g. .unantikill me).")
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

addcmd {
	name = "gchar",
	name_arg = "gchar <player> <username>",
	alias = {},
	description = "Change character appearance of a player",
	func = function(sender, args)
		if #args ~= 2 then
			return notify("Invalid amount of arguments (usage: .gchar <player> <username>).")
		end

		local target = args[1]
		local username = args[2]

		local success, userId = pcall(function()
			return Players:GetUserIdFromNameAsync(username)
		end)

		if not success or not userId then
			return notify("Could not find Roblox user: " .. tostring(username))
		end

		local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local charpos = hrp and hrp.CFrame

		Chat("char " .. target .. " " .. userId)
		task.wait(0.5)

		local tLower = target:lower()
		if (tLower == "me" or tLower == "all") and charpos then
			local newHrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			if newHrp then
				newHrp.CFrame = charpos
			end
		end

		notify("Changed " .. target .. "'s appearance to " .. username .. ".")
	end
}

register_toggle_pair(
	ag_settings,
	"antigear",
	"Anti-gear",
	"Enables/disables anti-gear (prevent players from using any tools, unless whitelisted)",
	nil,
	scanAllPlayers
)

register_toggle_pair(
	ag_settings,
	{"bltools", "blgears"},
	"Blacklisted tool access",
	"Enables/disables blacklisted tool access",
	nil,
	scanAllPlayers
)

register_toggle_pair(
	ag_settings,
	{"antigearlogs", "aglogs"},
	"Anti gear logs",
	"Enables/disables anti gear/blacklisted tool logs",
	{"alogs"}
)

register_toggle_pair(
	msettings,
	"joinlogs",
	"Join/leave logs",
	"Enables/disables join/leave logs",
	{"jlogs"}
)

register_toggle_pair(local_antis, "antimessage",   "Anti-message",   "Blocks admin messages and hints",      {"antimsg"})
register_toggle_pair(local_antis, "antiblind",     "Anti-blind",     "Removes blind screen effects",         {})
register_toggle_pair(local_antis, "antigrayscale", "Anti-grayscale", "Removes grayscale camera effects",     {"antigray"})
register_toggle_pair(local_antis, "antivoid",      "Anti-void",      "Prevents falling into the void",       {})
register_toggle_pair(local_antis, "antiskydive",   "Anti-skydive",   "Prevents being launched into the sky", {})

register_toggle_pair(ws_antis, "antidisco", "Anti-disco", "Blocks disco lighting effects", {}, onWorkspaceToggle)
register_toggle_pair(ws_antis, "antiflash", "Anti-flash", "Blocks flash lighting effects", {}, onWorkspaceToggle)
register_toggle_pair(ws_antis, "antitripmine", "Anti-tripmine", "Removes Subspace Tripmines", {}, onWorkspaceToggle)
register_toggle_pair(ws_antis, "antiegg", "Anti-egg", "Removes EggBombs", {}, onWorkspaceToggle)
register_toggle_pair(ws_antis, "antiplant", "Anti-plant", "Removes BitePlants", {}, onWorkspaceToggle)
register_toggle_pair( ws_antis, "antiilight", "Anti-ilight", "Removes ilight parts", {})

register_toggle_pair(ws_antis, "antifog", "Anti-fog", "Resets fog start, end, and color", {}, onLightingToggle)
register_toggle_pair(ws_antis, "antitime", "Anti-time", "Locks time to 14:00", {}, onLightingToggle)
register_toggle_pair(ws_antis, "antiambient", "Anti-ambient", "Resets ambient, outdoor ambient, and brightness", {}, onLightingToggle)

register_toggle_pair(admin, "perm", "Permanent admin", "Automatically claims an admin pad", {"permadmin"})
register_toggle_pair(admin, "loopgrab", "Loopgrab", "Claims all admin pads and regens taken ones", {"lg"})

addcmd {
    name = "autochar",
    name_arg = "autochar [player/all/others] <username>",
    alias = {},
    description = "Locks character appearance of target(s) to a username",
    func = function(sender, args)
        if not args or #args == 0 then
            return notify("Usage: .autochar [player/all/others] <username>")
        end
        local target = #args >= 2 and args[1] or "me"
        local uname = #args >= 2 and args[2] or args[1]
        local ok, uid = pcall(function() return Players:GetUserIdFromNameAsync(uname) end)
        if not ok or not uid then return notify("User not found: " .. tostring(uname)) end
        auto_stuff.autocharid = uid
        set_anti_state("autochar", sender, target, true)
    end
}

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

padbusy = false
function touchPad(part, head)
    firetouchinterest(part, head, 0)
    RunService.Heartbeat:Wait()
    firetouchinterest(part, head, 1)
end

function Regen()
	pcall(function()
		if fireclickdetector and workspace.Terrain[GAMEFOLDER].Admin.Regen then
    		fireclickdetector(workspace.Terrain[GAMEFOLDER].Admin.Regen.ClickDetector, 0)
		end
	end)
end

function padDaemon()
    if padbusy or (not admin.perm and not admin.loopgrab) then return end
    local head = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head")
    local folder = getPadsFolder()
    if not head or not folder then return end

    padbusy = true
    pcall(function()
        local myPadName = LocalPlayer.Name .. "'s admin"
        if admin.loopgrab then
            local needsReset = false
            for _, p in ipairs(folder:GetChildren()) do
                local targetPart = p:FindFirstChild("Head")
                if targetPart and p.Name == "Touch to get admin" then
                    touchPad(targetPart, head)
                elseif p.Name ~= myPadName then
                    needsReset = true
                end
            end
            if needsReset and Regen then Regen() end
        elseif admin.perm and not folder:FindFirstChild(myPadName) then
            local free = folder:FindFirstChild("Touch to get admin")
            if free and free:FindFirstChild("Head") then
                touchPad(free.Head, head)
            end
        end
    end)
    padbusy = false
end

padsh = nil
if firetouchinterest then
	padsh = RunService.Heartbeat:Connect(padDaemon)
end
		
function execCmd(raw)
	if type(raw) ~= "string" or raw == "" then return end
	
	if raw:sub(1, #PREFIX) == PREFIX then
		raw = raw:sub(#PREFIX + 1)
	end

	local args = raw:split(" ")
	local cmdName = table.remove(args, 1):lower()
	local command = commands[cmdName]

	if command and command.func then
		command.func(LocalPlayer, args)
	else
		notify("Unknown command: " .. cmdName)
	end
end

TextChatService.MessageReceived:Connect(function(tbl)
	if not tbl.TextSource then return end
	local player = Players:GetPlayerByUserId(tbl.TextSource.UserId)
	if player ~= LocalPlayer then return end

	if tbl.Text:sub(1, #PREFIX) == PREFIX then
		execCmd(tbl.Text)
	end
end)

notify(SCRIPTNAME .. KLVERSION .. " EXECUTED SUCCESSFULLY.")
print(SCRIPTNAME .. KLVERSION .. " EXECUTED SUCCESSFULLY.")
print("Prefix: " .. PREFIX)
print("To see the command list, run " .. PREFIX .. "cmdlist")
