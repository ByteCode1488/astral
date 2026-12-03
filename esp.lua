if not LPH_OBFUSCATED then
	LPH_JIT = LPH_JIT or function(...)
		return ...
	end
	LPH_JIT_MAX = LPH_JIT_MAX or function(...)
		return ...
	end
	LPH_NO_VIRTUALIZE = LPH_NO_VIRTUALIZE or function(...)
		return ...
	end
	LPH_NO_UPVALUES = LPH_NO_UPVALUES or function(f)
		return function(...)
			return f(...)
		end
	end
	LPH_ENCSTR = LPH_ENCSTR or function(...)
		return ...
	end
	LPH_ENCNUM = LPH_ENCNUM or function(...)
		return ...
	end
	LPH_ENCFUNC = LPH_ENCFUNC or function(func, k1, k2)
		if k1 ~= k2 then
			return print("LPH_ENCFUNC mismatch")
		end
		return func
	end
	LPH_CRASH = LPH_CRASH or function()
		return print(debug.traceback())
	end
end
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local WtS = Camera.WorldToViewportPoint
local UIContainer = gethui and gethui() or CoreGui
local BootstrapPlayers = Players
local LPHNoVirtualize = LPH_NO_VIRTUALIZE
local Instance = Instance or _G.Instance or game.Instance or (function()
	local ok, r = pcall(function()
		return _G.Instance
	end)
	if ok and r then
		return r
	end
end)()

-- Drawing API (Real / Synapse / ScriptWare / Fluxus)
local Drawing = Drawing or (getgenv and getgenv().Drawing)
if not Drawing then
	error("[SensoryESP] Drawing API not available in this environment")
end
local PlayerStatus = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("PlayerStatus"))
local ESP = {}
local ChamsContainer
local MeshChamsFolder
local PlayerRemovingConnection
local InputBeganConnection
local CurrentRunId = HttpService:GenerateGUID(false)
if getgenv().SensoryESP_Unload then
	pcall(getgenv().SensoryESP_Unload)
end
local oldChams = UIContainer:FindFirstChild("SensoryESP_Chams")
if oldChams then
	pcall(function()
		oldChams:Destroy()
	end)
end
local oldMeshFolder = Workspace:FindFirstChild("SensoryESP_MeshChams")
if oldMeshFolder then
	pcall(function()
		oldMeshFolder:Destroy()
	end)
end

--// ---------- Drawing helpers ----------
-- Rajdhani is not a built-in Drawing font. Closest available:
--   0 = UI, 1 = System, 2 = Plex, 3 = Monospace
-- Plex (2) gives the cleanest condensed look similar to Rajdhani.
local RAJDHANI = 2
local function FontId(_name)
	return RAJDHANI
end
local function NewLine()
	local l = Drawing.new("Line")
	l.Visible = false;
	l.Thickness = 1
	l.Color = Color3.fromRGB(255, 255, 255);
	l.Transparency = 1
	return l
end
local function NewText(txt)
	local t = Drawing.new("Text")
	t.Visible = false;
	t.Center = false
	t.Outline = true;
	t.OutlineColor = Color3.fromRGB(0, 0, 0)
	t.Font = RAJDHANI;
	t.Size = 12
	t.Color = Color3.fromRGB(255, 255, 255);
	t.Transparency = 1
	if txt then
		t.Text = txt
	end
	return t
end
local function NewSquare()
	local s = Drawing.new("Square")
	s.Visible = false;
	s.Filled = true;
	s.Thickness = 0
	s.Color = Color3.fromRGB(255, 255, 255);
	s.Transparency = 1
	return s
end
local function NewTriangle()
	local tr = Drawing.new("Triangle")
	tr.Visible = false;
	tr.Filled = true
	tr.Color = Color3.fromRGB(255, 255, 255);
	tr.Transparency = 1
	return tr
end
local function DrawLine(line, p1, p2, thickness, color, transparency)
	line.From = Vector2.new(p1.X, p1.Y)
	line.To = Vector2.new(p2.X, p2.Y)
	line.Thickness = thickness
	line.Color = color
	line.Transparency = transparency or 1
	line.Visible = true
end
local function PlaceText(t, str, pos, size, color, outline, outlineColor, center)
	t.Text = str
	t.Position = Vector2.new(pos.X, pos.Y)
	t.Size = size
	t.Color = color
	t.Outline = outline
	if outlineColor then
		t.OutlineColor = outlineColor
	end
	t.Center = center or false
	t.Font = RAJDHANI
	t.Visible = true
end

--// ---------- MeshCham artifacts cleanup ----------
local function IsMeshChamArtifact(obj)
	if not obj then
		return false
	end
	if obj:GetAttribute("SensoryESP_MeshCham") == true then
		return true
	end
	if obj:IsA("Model") and obj.Name == "ChamShells" then
		return true
	end
	if obj:IsA("BasePart") and obj.Name:match("^ChamShell_") then
		return true
	end
	if obj:IsA("Highlight") and obj.Name == "ChamShellHighlight" then
		return true
	end
	return false
end
local function CleanupMeshChams(root)
	if not root then
		return
	end
	for _, obj in ipairs(root:GetDescendants()) do
		if IsMeshChamArtifact(obj) then
			pcall(function()
				obj:Destroy()
			end)
		end
	end
end
local function CleanupCharacterMeshChams(character)
	if not character then
		return
	end
	for _, child in ipairs(character:GetChildren()) do
		if IsMeshChamArtifact(child) then
			pcall(function()
				child:Destroy()
			end)
		end
	end
end
CleanupMeshChams(Workspace)
for _, player in ipairs(BootstrapPlayers:GetPlayers()) do
	CleanupCharacterMeshChams(player.Character)
end
local function EnsureRootInstances()
	if not ChamsContainer or not ChamsContainer.Parent then
		ChamsContainer = Instance.new("Folder")
		ChamsContainer.Name = "SensoryESP_Chams"
		ChamsContainer.Parent = UIContainer
	end
	if not MeshChamsFolder or not MeshChamsFolder.Parent then
		MeshChamsFolder = Instance.new("Folder")
		MeshChamsFolder.Name = "SensoryESP_MeshChams"
		MeshChamsFolder.Parent = Workspace
	end
end

--// ---------- Config ----------
local ESPConfig = {
	Enabled = false,
	Keybind = {
		Enabled = false,
		Key = Enum.KeyCode.Insert
	},
	Players = false,
	LocalPlayer = false,
	LimitFPS = 70,
	DynamicBoxes = true,
	DynamicBoxesCheap = false,
	DynamicBoxesIncludeAll = false,
	VisibilityCheckRate = 0.3,
	Boxes = false,
	BoxType = "Normal",
	BoxColor = Color3.fromRGB(255, 255, 255),
	BoxThickness = 1,
	Outlines = {
		Style = "Full",
		Color = Color3.fromRGB(0, 0, 0),
		Thickness = 1
	},
	BoxFill = {
		Enabled = false,
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 0.9,
		Gradient = {
			Enabled = false,
			Color1 = Color3.fromRGB(180, 255, 255),
			Color2 = Color3.fromRGB(0, 255, 255),
			Color3 = Color3.fromRGB(0, 120, 255),
			Rotation = 0,
			Animated = false,
			Speed = 64,
			Direction = "Right",
		}
	},
	HealthBar = {
		Enabled = false,
		Position = "Left",
		SideGap = 2,
		Width = 2,
		ShowText = false,
		TextFollowBar = false,
		HideWhenFullHP = false,
		FollowGradientColorText = false,
		Font = "Rajdhani",
		TextSize = 9,
		Outline = {
			Style = "Full",
			Color = Color3.fromRGB(0, 0, 0)
		},
		Gradient = {
			Enabled = false,
			Color1 = Color3.fromRGB(0, 255, 0),
			Color2 = Color3.fromRGB(255, 255, 0),
			Color3 = Color3.fromRGB(255, 0, 0),
		}
	},
	Names = false,
	TextSize = 12,
	TextColor = Color3.fromRGB(255, 255, 255),
	TextOutline = false,
	TextOutlineStyle = "Full",
	TextGap = 3,
	Font = "Rajdhani",
	TeamIndicator = {
		Enabled = false,
		Position = "Right",
		UseTeamColor = false,
		Color = Color3.fromRGB(255, 255, 255),
		Compact = false,
		TextSize = 10,
	},
	FriendlyIndicator = {
		Enabled = false,
		Position = "Right",
		CheckTeam = false,
		CheckFriends = false,
		Text = "[F]",
		Color = Color3.fromRGB(0, 255, 0),
	},
	Weapon = {
		Enabled = false,
		Gap = 1,
		OutlineStyle = "Full",
		Font = "Rajdhani",
		TextSize = 12,
		Color = Color3.fromRGB(255, 255, 255),
		InventoryPath = "ReplicatedStorage.Players.%NAME%.Inventory",
		UseToolFallback = false,
	},
	Flags = {
		Enabled = false,
		Position = "Right",
		Gap = 2,
		SideGap = 4,
		TextGap = 2,
		OutlineStyle = "Full",
		Font = "Rajdhani",
		TextSize = 9,
		Options = {
			Idle = false,
			Moving = false,
			Jumping = false,
			Swimming = false
		},
		Colors = {
			Idle = Color3.fromRGB(255, 255, 255),
			Moving = Color3.fromRGB(255, 255, 255),
			Jumping = Color3.fromRGB(255, 255, 255),
			Swimming = Color3.fromRGB(65, 65, 255),
		}
	},
	Skeleton = {
		Enabled = false,
		Color = Color3.fromRGB(255, 255, 255),
		Outline = false,
		OutlineColor = Color3.fromRGB(0, 0, 0),
		Gradient = {
			Enabled = false,
			Color1 = Color3.fromRGB(255, 255, 255),
			Color2 = Color3.fromRGB(100, 200, 255)
		},
	},
	OffScreenArrows = {
		Enabled = false,
		Size = 14,
		Color = Color3.fromRGB(255, 255, 255),
		OrbitRadius = 100,
		ArrowMode = "Camera",
		Outline = false,
		OutlineColor = Color3.fromRGB(0, 0, 0),
		Names = {
			Enabled = false,
			Font = "Rajdhani",
			TextSize = 9,
			Color = Color3.fromRGB(255, 255, 255),
			Outline = true,
			OutlineColor = Color3.fromRGB(0, 0, 0),
			Side = "Bottom",
			Gap = 4,
		},
		Distance = {
			Enabled = false,
			Font = "Rajdhani",
			TextSize = 9,
			Color = Color3.fromRGB(255, 255, 255),
			Outline = false,
			OutlineColor = Color3.fromRGB(0, 0, 0),
			Side = "Bottom",
			Gap = 2,
		},
	},
	Distance = {
		Enabled = false,
		Unit = "Meters",
		StudsPerMeter = 3,
		Ending = "m",
		Gap = 3,
		OutlineStyle = "Full",
		Font = "Rajdhani",
		TextSize = 12,
		Color = Color3.fromRGB(255, 255, 255),
	},
	Chams = {
		Enabled = false,
		Type = "MeshChams",
		Highlight = {
			FillColor = Color3.fromRGB(255, 255, 255),
			FillTransparency = 1,
			OutlineColor = Color3.fromRGB(255, 255, 255),
			OutlineTransparency = 0,
			VisibleCheck = false,
		},
		Adornment = {
			Color = Color3.fromRGB(59, 144, 204),
			VisibleColor = Color3.fromRGB(59, 204, 90),
			Transparency = 0.7,
			AlwaysOnTop = false,
			VisibleCheck = false,
		},
		MeshChams = {
			FillColor = Color3.fromRGB(59, 144, 204),
			FillTransparency = 0.6,
			OutlineColor = Color3.fromRGB(255, 255, 255),
			OutlineTransparency = 0,
			VisibleCheck = false,
		},
	},
	Directories = {
        -- put your custom directories here (same format as original)
    }
}
local function DeepCopy(tbl)
	if type(tbl) ~= "table" then
		return tbl
	end
	local c = {}
	for k, v in pairs(tbl) do
		c[k] = DeepCopy(v)
	end
	return c
end
local function DeepMerge(base, override)
	if type(override) ~= "table" then
		return base
	end
	for k, v in pairs(override) do
		if type(v) == "table" and type(base[k]) == "table" then
			DeepMerge(base[k], v)
		else
			base[k] = v
		end
	end
	return base
end
local DefaultESPConfig = DeepCopy(ESPConfig)
local function ColorToHex(color)
	local r = math.clamp(math.floor(color.R * 255 + 0.5), 0, 255)
	local g = math.clamp(math.floor(color.G * 255 + 0.5), 0, 255)
	local b = math.clamp(math.floor(color.B * 255 + 0.5), 0, 255)
	return string.format("#%02X%02X%02X", r, g, b)
end
local function CompactTeamName(teamName)
	if type(teamName) ~= "string" or teamName == "" then
		return ""
	end
	local parts = {}
	for part in teamName:gmatch("[^%s%-_]+") do
		if part ~= "" then
			table.insert(parts, part)
		end
	end
	if # parts == 0 then
		return teamName
	end
	if # parts == 1 then
		local s = parts[1]
		return # s <= 4 and s:upper() or s:sub(1, 1):upper()
	end
	local c = {}
	for _, p in ipairs(parts) do
		table.insert(c, p:sub(1, 1):upper())
	end
	return table.concat(c)
end

--// ---------- Skeleton bones ----------
local SKELETON_BONE_DEFS = {
	{
		"UpperTorso",
		"LowerTorso"
	},
	{
		"Head",
		"UpperTorso"
	},
	{
		"UpperTorso",
		"LeftUpperArm"
	},
	{
		"LeftUpperArm",
		"LeftLowerArm"
	},
	{
		"LeftLowerArm",
		"LeftHand"
	},
	{
		"UpperTorso",
		"RightUpperArm"
	},
	{
		"RightUpperArm",
		"RightLowerArm"
	},
	{
		"RightLowerArm",
		"RightHand"
	},
	{
		"LowerTorso",
		"LeftUpperLeg"
	},
	{
		"LeftUpperLeg",
		"LeftLowerLeg"
	},
	{
		"LeftLowerLeg",
		"LeftFoot"
	},
	{
		"LowerTorso",
		"RightUpperLeg"
	},
	{
		"RightUpperLeg",
		"RightLowerLeg"
	},
	{
		"RightLowerLeg",
		"RightFoot"
	},
}
local function GetBonePosition(character, boneName)
	local part = character:FindFirstChild(boneName)
	if part then
		return part.Position
	end
	if boneName == "Head" then
		part = character:FindFirstChild("Head")
	elseif boneName == "UpperTorso" then
		part = character:FindFirstChild("Torso")
	elseif boneName == "LowerTorso" then
		part = character:FindFirstChild("Torso")
		if part then
			return (part.CFrame * CFrame.new(0, - 1.2, 0)).Position
		end
	elseif boneName == "LeftUpperArm" then
		part = character:FindFirstChild("Left Arm") or character:FindFirstChild("LeftArm")
	elseif boneName == "LeftLowerArm" then
		part = character:FindFirstChild("Left Arm") or character:FindFirstChild("LeftArm")
		if part then
			return (part.CFrame * CFrame.new(0, - 0.8, 0)).Position
		end
	elseif boneName == "LeftHand" then
		part = character:FindFirstChild("Left Arm") or character:FindFirstChild("LeftArm")
		if part then
			return (part.CFrame * CFrame.new(0, - 1.5, 0)).Position
		end
	elseif boneName == "RightUpperArm" then
		part = character:FindFirstChild("Right Arm") or character:FindFirstChild("RightArm")
	elseif boneName == "RightLowerArm" then
		part = character:FindFirstChild("Right Arm") or character:FindFirstChild("RightArm")
		if part then
			return (part.CFrame * CFrame.new(0, - 0.8, 0)).Position
		end
	elseif boneName == "RightHand" then
		part = character:FindFirstChild("Right Arm") or character:FindFirstChild("RightArm")
		if part then
			return (part.CFrame * CFrame.new(0, - 1.5, 0)).Position
		end
	elseif boneName == "LeftUpperLeg" then
		part = character:FindFirstChild("Left Leg") or character:FindFirstChild("LeftLeg")
	elseif boneName == "LeftLowerLeg" then
		part = character:FindFirstChild("Left Leg") or character:FindFirstChild("LeftLeg")
		if part then
			return (part.CFrame * CFrame.new(0, - 0.8, 0)).Position
		end
	elseif boneName == "LeftFoot" then
		part = character:FindFirstChild("Left Leg") or character:FindFirstChild("LeftLeg")
		if part then
			return (part.CFrame * CFrame.new(0, - 1.5, 0)).Position
		end
	elseif boneName == "RightUpperLeg" then
		part = character:FindFirstChild("Right Leg") or character:FindFirstChild("RightLeg")
	elseif boneName == "RightLowerLeg" then
		part = character:FindFirstChild("Right Leg") or character:FindFirstChild("RightLeg")
		if part then
			return (part.CFrame * CFrame.new(0, - 0.8, 0)).Position
		end
	elseif boneName == "RightFoot" then
		part = character:FindFirstChild("Right Leg") or character:FindFirstChild("RightLeg")
		if part then
			return (part.CFrame * CFrame.new(0, - 1.5, 0)).Position
		end
	end
	return part and part.Position
end

--// ---------- Create ESP object ----------
local CreateESPObj = LPHNoVirtualize(function(name)
	local esp = {
		Visible = false,
		Lines = {},
		Outlines = {},
		CornerLines = {},
		CornerOutlines = {},
		Flags = {},
		Bones = {},
		BoneOutlines = {},
		Adornments = {},
		LastVisCheck = 0,
		CachedModelVisible = true,
	}
	for i = 1, 4 do
		esp.Lines[i] = NewLine();
		esp.Outlines[i] = NewLine()
	end
	for i = 1, 8 do
		esp.CornerLines[i] = NewLine();
		esp.CornerOutlines[i] = NewLine()
	end
	esp.BoxFill = NewSquare()
	esp.Text = NewText(name)
	esp.DistanceText = NewText()
	esp.WeaponText = NewText()
	esp.HealthText = NewText()
	esp.HealthBarBg = NewSquare()
	esp.HealthBar = NewSquare()
	esp.TeamText = NewText()
	esp.FriendlyText = NewText()
	for i = 1, 5 do
		esp.Flags[i] = NewText()
	end
	for i = 1, # SKELETON_BONE_DEFS do
		esp.Bones[i] = NewLine();
		esp.BoneOutlines[i] = NewLine()
	end
	esp.ArrowTriangle = NewTriangle()
	esp.ArrowOutline = NewTriangle()
	esp.ArrowName = NewText()
	esp.ArrowDist = NewText()
	local function safeRemove(o)
		if o then
			pcall(function()
				o:Remove()
			end)
		end
	end
	esp.Destroy = function()
		for _, t in ipairs(esp.Lines) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.Outlines) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.CornerLines) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.CornerOutlines) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.Flags) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.Bones) do
			safeRemove(t)
		end
		for _, t in ipairs(esp.BoneOutlines) do
			safeRemove(t)
		end
		safeRemove(esp.BoxFill)
		safeRemove(esp.Text);
		safeRemove(esp.DistanceText);
		safeRemove(esp.WeaponText)
		safeRemove(esp.HealthText);
		safeRemove(esp.HealthBarBg);
		safeRemove(esp.HealthBar)
		safeRemove(esp.TeamText);
		safeRemove(esp.FriendlyText)
		safeRemove(esp.ArrowTriangle);
		safeRemove(esp.ArrowOutline)
		safeRemove(esp.ArrowName);
		safeRemove(esp.ArrowDist)
		if esp.Highlight then
			pcall(function()
				esp.Highlight:Destroy()
			end)
		end
		if esp.MeshShell then
			pcall(function()
				esp.MeshShell:Destroy()
			end)
		end
		for _, a in ipairs(esp.Adornments) do
			pcall(function()
				a:Destroy()
			end)
		end
	end
	return esp
end)

--// ---------- 2D bounding box ----------
local Get2DBoundingBox = LPHNoVirtualize(function(instance)
	local rootPart
	if instance:IsA("Model") then
		rootPart = instance:FindFirstChild("HumanoidRootPart") or instance:FindFirstChild("Torso") or instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart")
	elseif instance:IsA("BasePart") then
		rootPart = instance
	end
	if not rootPart then
		return false, nil, nil
	end
	local position, onScreen = Camera:WorldToViewportPoint(rootPart.Position)
	if not onScreen then
		return false, nil, nil
	end
	if not ESPConfig.DynamicBoxes then
		local humanoid = instance:IsA("Model") and instance:FindFirstChild("Humanoid")
		if humanoid then
			local isR6 = humanoid.RigType == Enum.HumanoidRigType.R6
			local topOffset = isR6 and 2.8 or 3.0
			local bottomOffset = isR6 and 3.0 or 3.5
			local top2D = Camera:WorldToViewportPoint(rootPart.Position + Vector3.new(0, topOffset, 0))
			local bot2D = Camera:WorldToViewportPoint(rootPart.Position - Vector3.new(0, bottomOffset, 0))
			local height = math.abs(top2D.Y - bot2D.Y)
			return true, Vector2.new(position.X, (top2D.Y + bot2D.Y) / 2), Vector2.new(height * 0.65, height)
		end
		local cf, size
		if instance:IsA("Model") then
			cf, size = instance:GetBoundingBox()
		else
			cf, size = instance.CFrame, instance.Size
		end
		local minX, minY, maxX, maxY = math.huge, math.huge, - math.huge, - math.huge
		local corners = {
			cf * Vector3.new(size.X / 2, size.Y / 2, size.Z / 2),
			cf * Vector3.new(- size.X / 2, size.Y / 2, size.Z / 2),
			cf * Vector3.new(size.X / 2, - size.Y / 2, size.Z / 2),
			cf * Vector3.new(- size.X / 2, - size.Y / 2, size.Z / 2),
			cf * Vector3.new(size.X / 2, size.Y / 2, - size.Z / 2),
			cf * Vector3.new(- size.X / 2, size.Y / 2, - size.Z / 2),
			cf * Vector3.new(size.X / 2, - size.Y / 2, - size.Z / 2),
			cf * Vector3.new(- size.X / 2, - size.Y / 2, - size.Z / 2),
		}
		for _, c in ipairs(corners) do
			local s = Camera:WorldToViewportPoint(c)
			if s.X < minX then
				minX = s.X
			end;
			if s.X > maxX then
				maxX = s.X
			end
			if s.Y < minY then
				minY = s.Y
			end;
			if s.Y > maxY then
				maxY = s.Y
			end
		end
		return true, Vector2.new((minX + maxX) / 2, (minY + maxY) / 2), Vector2.new(maxX - minX, maxY - minY)
	end
	local minX, minY, maxX, maxY = math.huge, math.huge, - math.huge, - math.huge
	local parts = {}
	if instance:IsA("Model") then
		for _, v in ipairs(instance:GetChildren()) do
			if v:IsA("BasePart") and (ESPConfig.DynamicBoxesIncludeAll or (v.Name ~= "HumanoidRootPart" and v.Transparency ~= 1)) then
				table.insert(parts, v)
			end
		end
	else
		table.insert(parts, instance)
	end
	if # parts == 0 then
		return false, nil, nil
	end
	if ESPConfig.DynamicBoxesCheap then
		for _, p in ipairs(parts) do
			local cf, sz = p.CFrame, p.Size / 2
			local a = Camera:WorldToViewportPoint(cf * Vector3.new(sz.X, sz.Y, sz.Z))
			local b = Camera:WorldToViewportPoint(cf * Vector3.new(- sz.X, - sz.Y, - sz.Z))
			if a.X < minX then
				minX = a.X
			end;
			if a.X > maxX then
				maxX = a.X
			end
			if a.Y < minY then
				minY = a.Y
			end;
			if a.Y > maxY then
				maxY = a.Y
			end
			if b.X < minX then
				minX = b.X
			end;
			if b.X > maxX then
				maxX = b.X
			end
			if b.Y < minY then
				minY = b.Y
			end;
			if b.Y > maxY then
				maxY = b.Y
			end
		end
	else
		for _, p in ipairs(parts) do
			local cf, size = p.CFrame, p.Size
			local corners = {
				cf * Vector3.new(size.X / 2, size.Y / 2, size.Z / 2),
				cf * Vector3.new(- size.X / 2, size.Y / 2, size.Z / 2),
				cf * Vector3.new(size.X / 2, - size.Y / 2, size.Z / 2),
				cf * Vector3.new(- size.X / 2, - size.Y / 2, size.Z / 2),
				cf * Vector3.new(size.X / 2, size.Y / 2, - size.Z / 2),
				cf * Vector3.new(- size.X / 2, size.Y / 2, - size.Z / 2),
				cf * Vector3.new(size.X / 2, - size.Y / 2, - size.Z / 2),
				cf * Vector3.new(- size.X / 2, - size.Y / 2, - size.Z / 2),
			}
			for _, c in ipairs(corners) do
				local s = Camera:WorldToViewportPoint(c)
				if s.X < minX then
					minX = s.X
				end;
				if s.X > maxX then
					maxX = s.X
				end
				if s.Y < minY then
					minY = s.Y
				end;
				if s.Y > maxY then
					maxY = s.Y
				end
			end
		end
	end
	return true, Vector2.new((minX + maxX) / 2, (minY + maxY) / 2), Vector2.new(maxX - minX, maxY - minY)
end)

--// ---------- Update ESP object ----------
local UpdateESPObj = LPHNoVirtualize(function(espObj, position, size, name, distanceStuds, instance, isCheap, nonHuman, noStatus, configOverride, onScreen)
	local cfgCache = {}
	local function GetCfg(path)
		local cached = cfgCache[path]
		if cached ~= nil then
			return cached
		end
		local keys = path:split(".")
		local cur = configOverride
		local found = true
		for _, k in ipairs(keys) do
			if type(cur) == "table" and cur[k] ~= nil then
				cur = cur[k]
			else
				found = false;
				break
			end
		end
		if found then
			cfgCache[path] = cur;
			return cur
		end
		local def = ESPConfig
		for _, k in ipairs(keys) do
			def = def[k]
		end
		cfgCache[path] = def
		return def
	end
	local _now = tick()
	local humanoid = not nonHuman and instance:FindFirstChild("Humanoid") or nil
	local isDead = (humanoid and humanoid.Health <= 0)
	local chamsEnabled = GetCfg("Chams.Enabled")

    -- 3D chams (unchanged - still Instance-based)
	if chamsEnabled and not isDead then
		local chamType = GetCfg("Chams.Type")
		if chamType == "Highlight" and (instance:IsA("Model") or instance:IsA("BasePart")) then
			if espObj.MeshShell then
				espObj.MeshShell:Destroy();
				espObj.MeshShell = nil;
				espObj.MeshHighlight = nil
			end
			if not espObj.Highlight then
				espObj.Highlight = Instance.new("Highlight")
			end
			local h = espObj.Highlight
			h.Parent = ChamsContainer;
			h.Adornee = instance
			h.FillColor = GetCfg("Chams.Highlight.FillColor")
			h.FillTransparency = GetCfg("Chams.Highlight.FillTransparency")
			h.OutlineColor = GetCfg("Chams.Highlight.OutlineColor")
			h.OutlineTransparency = GetCfg("Chams.Highlight.OutlineTransparency")
			h.DepthMode = GetCfg("Chams.Highlight.VisibleCheck") and Enum.HighlightDepthMode.Occluded or Enum.HighlightDepthMode.AlwaysOnTop
			h.Enabled = true
			for _, a in ipairs(espObj.Adornments) do
				a.Visible = false
			end
		elseif chamType == "Adornment" then
			if espObj.Highlight then
				espObj.Highlight:Destroy();
				espObj.Highlight = nil
			end
			if espObj.MeshShell then
				espObj.MeshShell:Destroy();
				espObj.MeshShell = nil;
				espObj.MeshHighlight = nil
			end
			local parts = instance:IsA("Model") and instance:GetChildren() or {
				instance
			}
			local idx = 0
			local visCheck = GetCfg("Chams.Adornment.VisibleCheck")
			local visRate = GetCfg("VisibilityCheckRate") or 0.1
			local shouldUpdate = (_now - (espObj.LastVisCheck or 0)) > visRate
			if visCheck and shouldUpdate then
				espObj.LastVisCheck = _now
				local ignore = {
					UIContainer
				}
				if LocalPlayer.Character then
					table.insert(ignore, LocalPlayer.Character)
				end
				if instance:IsA("Model") then
					for _, v in ipairs(instance:GetDescendants()) do
						table.insert(ignore, v)
					end
				else
					table.insert(ignore, instance)
				end
				local root = instance:IsA("Model") and (instance.PrimaryPart or instance:FindFirstChild("HumanoidRootPart") or instance:FindFirstChildWhichIsA("BasePart")) or instance
				if root and root:IsA("BasePart") then
					espObj.CachedModelVisible = (# Camera:GetPartsObscuringTarget({
						root.Position
					}, ignore) == 0)
				end
			end
			local finalColor = (visCheck and espObj.CachedModelVisible) and GetCfg("Chams.Adornment.VisibleColor") or GetCfg("Chams.Adornment.Color")
			for _, p in ipairs(parts) do
				if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
					idx = idx + 1
					local a = espObj.Adornments[idx]
					if not a then
						a = Instance.new("BoxHandleAdornment");
						a.Name = "Cham"
						a.Parent = ChamsContainer;
						espObj.Adornments[idx] = a
					end
					a.Adornee = p;
					a.Size = p.Size;
					a.Color3 = finalColor
					a.Transparency = GetCfg("Chams.Adornment.Transparency")
					a.AlwaysOnTop = GetCfg("Chams.Adornment.AlwaysOnTop")
					a.ZIndex = 10;
					a.Visible = true
				end
			end
			for i = idx + 1, # espObj.Adornments do
				espObj.Adornments[i].Visible = false
			end
		elseif chamType == "MeshChams" then
			local playerOwner = Players:GetPlayerFromCharacter(instance)
			if not playerOwner then
				if espObj.MeshShell then
					espObj.MeshShell:Destroy();
					espObj.MeshShell = nil;
					espObj.MeshHighlight = nil
				end
			else
				if espObj.Highlight then
					espObj.Highlight:Destroy();
					espObj.Highlight = nil
				end
				for _, a in ipairs(espObj.Adornments) do
					a.Visible = false
				end
				if not espObj.MeshShell or not espObj.MeshShell.Parent then
					if espObj.MeshShell then
						espObj.MeshShell:Destroy();
						espObj.MeshShell = nil;
						espObj.MeshHighlight = nil
					end
					CleanupCharacterMeshChams(instance)
					local r6 = {
						"Head",
						"Torso",
						"Left Arm",
						"Right Arm",
						"Left Leg",
						"Right Leg"
					}
					local r15 = {
						"Head",
						"UpperTorso",
						"LowerTorso",
						"LeftUpperArm",
						"LeftLowerArm",
						"LeftHand",
						"RightUpperArm",
						"RightLowerArm",
						"RightHand",
						"LeftUpperLeg",
						"LeftLowerLeg",
						"LeftFoot",
						"RightUpperLeg",
						"RightLowerLeg",
						"RightFoot"
					}
					local hum = instance:FindFirstChild("Humanoid")
					local isR15 = hum and (hum.RigType == Enum.HumanoidRigType.R15)
					local bodyParts = isR15 and r15 or r6
					local shell = Instance.new("Model")
					shell.Name = "ChamShells"
					shell:SetAttribute("SensoryESP_MeshCham", true)
					shell:SetAttribute("SensoryESP_RunId", CurrentRunId)
					shell.Parent = instance
					for _, pn in ipairs(bodyParts) do
						local real = instance:FindFirstChild(pn)
						if real and real:IsA("BasePart") then
							local s = Instance.new("Part")
							s.Name = "ChamShell_" .. pn
							s:SetAttribute("SensoryESP_MeshCham", true)
							s:SetAttribute("SensoryESP_RunId", CurrentRunId)
							s.Size = real.Size * 1.015;
							s.Transparency = 0.9999999
							s.CastShadow = false;
							s.CanCollide = false;
							s.CanQuery = false;
							s.CanTouch = false
							s.Anchored = false;
							s.Massless = true;
							s.CFrame = real.CFrame
							s.Parent = shell
							local w = Instance.new("Weld")
							w.Part0 = s;
							w.Part1 = real;
							w.C0 = CFrame.new();
							w.C1 = CFrame.new();
							w.Parent = s
						end
					end
					local hl = Instance.new("Highlight")
					hl.Name = "ChamShellHighlight"
					hl:SetAttribute("SensoryESP_MeshCham", true)
					hl:SetAttribute("SensoryESP_RunId", CurrentRunId)
					hl.Adornee = shell;
					hl.Parent = shell
					espObj.MeshShell = shell;
					espObj.MeshHighlight = hl
				end
				if espObj.MeshHighlight then
					local hl = espObj.MeshHighlight
					hl.FillColor = GetCfg("Chams.MeshChams.FillColor")
					hl.FillTransparency = GetCfg("Chams.MeshChams.FillTransparency")
					hl.OutlineColor = GetCfg("Chams.MeshChams.OutlineColor")
					hl.OutlineTransparency = GetCfg("Chams.MeshChams.OutlineTransparency")
					hl.DepthMode = GetCfg("Chams.MeshChams.VisibleCheck") and Enum.HighlightDepthMode.Occluded or Enum.HighlightDepthMode.AlwaysOnTop
					hl.Enabled = true
				end
			end
		end
	else
		if espObj.Highlight then
			espObj.Highlight:Destroy();
			espObj.Highlight = nil
		end
		for _, a in ipairs(espObj.Adornments) do
			a.Visible = false
		end
		if espObj.MeshShell then
			espObj.MeshShell:Destroy();
			espObj.MeshShell = nil;
			espObj.MeshHighlight = nil
		end
	end

    -- off-screen arrow (Triangle)
	local hideArrow = function()
		espObj.ArrowTriangle.Visible = false;
		espObj.ArrowOutline.Visible = false
		espObj.ArrowName.Visible = false;
		espObj.ArrowDist.Visible = false
	end
	if GetCfg("OffScreenArrows.Enabled") and instance:IsA("Model") then
		local rp = instance.PrimaryPart or instance:FindFirstChild("HumanoidRootPart") or instance:FindFirstChildWhichIsA("BasePart")
		if rp then
			local sp = Camera:WorldToViewportPoint(rp.Position)
			local vp = Camera.ViewportSize
			local cx, cy = vp.X / 2, vp.Y / 2
			local onVp = sp.Z > 0 and sp.X >= 0 and sp.X <= vp.X and sp.Y >= 0 and sp.Y <= vp.Y
			if not onVp then
				local orbit = GetCfg("OffScreenArrows.OrbitRadius")
				local nx, ny, rot
				if GetCfg("OffScreenArrows.ArrowMode") == "Compass" then
					local pr = LocalPlayer.Character and (
                        LocalPlayer.Character:FindFirstChild("HumanoidRootPart") or LocalPlayer.Character:FindFirstChild("Torso") or LocalPlayer.Character:FindFirstChildWhichIsA("BasePart"))
					local fromPos = pr and pr.Position or Camera.CFrame.Position
					local toT = (Vector3.new(rp.Position.X, 0, rp.Position.Z) - Vector3.new(fromPos.X, 0, fromPos.Z)).Unit
					local rel = pr and pr.CFrame:VectorToObjectSpace(toT) or toT
					nx, ny = rel.X, rel.Z
					rot = math.deg(math.atan2(rel.Z, rel.X)) + 90
				else
					local dir = (rp.Position - Camera.CFrame.Position).Unit
					local vd = Camera.CFrame:VectorToObjectSpace(dir)
					nx, ny = vd.X, - vd.Y
					rot = math.deg(math.atan2(- vd.Y, vd.X)) + 90
				end
				local d = math.sqrt(nx * nx + ny * ny)
				if d > 0.001 then
					nx, ny = nx / d, ny / d
				else
					nx, ny = 0, - 1
				end
				local ax, ay = cx + nx * orbit, cy + ny * orbit
				local sz = GetCfg("OffScreenArrows.Size")
				local col = GetCfg("OffScreenArrows.Color")
				local rad = math.rad(rot)
                -- three triangle points (apex points outward)
				local tipX, tipY = ax + math.cos(rad - math.pi / 2) * sz, ay + math.sin(rad - math.pi / 2) * sz
				local lX, lY = ax + math.cos(rad + 2 * math.pi / 3 - math.pi / 2) * sz, ay + math.sin(rad + 2 * math.pi / 3 - math.pi / 2) * sz
				local rX, rY = ax + math.cos(rad - 2 * math.pi / 3 - math.pi / 2) * sz, ay + math.sin(rad - 2 * math.pi / 3 - math.pi / 2) * sz
				if GetCfg("OffScreenArrows.Outline") then
					local oc = GetCfg("OffScreenArrows.OutlineColor")
					local osz = sz + 2
					local oax = ax;
					local oay = ay
					espObj.ArrowOutline.PointA = Vector2.new(oax + math.cos(rad - math.pi / 2) * osz, oay + math.sin(rad - math.pi / 2) * osz)
					espObj.ArrowOutline.PointB = Vector2.new(oax + math.cos(rad + 2 * math.pi / 3 - math.pi / 2) * osz, oay + math.sin(rad + 2 * math.pi / 3 - math.pi / 2) * osz)
					espObj.ArrowOutline.PointC = Vector2.new(oax + math.cos(rad - 2 * math.pi / 3 - math.pi / 2) * osz, oay + math.sin(rad - 2 * math.pi / 3 - math.pi / 2) * osz)
					espObj.ArrowOutline.Color = oc
					espObj.ArrowOutline.Visible = true
				else
					espObj.ArrowOutline.Visible = false
				end
				espObj.ArrowTriangle.PointA = Vector2.new(tipX, tipY)
				espObj.ArrowTriangle.PointB = Vector2.new(lX, lY)
				espObj.ArrowTriangle.PointC = Vector2.new(rX, rY)
				espObj.ArrowTriangle.Color = col
				espObj.ArrowTriangle.Visible = true
				local textY = ay + sz + 4
				if GetCfg("OffScreenArrows.Names.Enabled") and name ~= "" then
					local nSz = GetCfg("OffScreenArrows.Names.TextSize")
					local nGap = GetCfg("OffScreenArrows.Names.Gap") or 4
					local nSide = GetCfg("OffScreenArrows.Names.Side")
					local pos
					if nSide == "Top" then
						pos = Vector2.new(ax, ay - sz - nGap - nSz)
					elseif nSide == "Left" then
						pos = Vector2.new(ax - sz - nGap, ay - nSz / 2)
					elseif nSide == "Right" then
						pos = Vector2.new(ax + sz + nGap, ay - nSz / 2)
					else
						pos = Vector2.new(ax, textY)
					end
					PlaceText(espObj.ArrowName, name, pos, nSz, GetCfg("OffScreenArrows.Names.Color"), GetCfg("OffScreenArrows.Names.Outline"), GetCfg("OffScreenArrows.Names.OutlineColor"), true)
					if nSide == "Bottom" then
						textY = textY + nSz + 1
					end
				else
					espObj.ArrowName.Visible = false
				end
				if GetCfg("OffScreenArrows.Distance.Enabled") then
					local dSz = GetCfg("OffScreenArrows.Distance.TextSize")
					local dGap = GetCfg("OffScreenArrows.Distance.Gap") or 2
					local dSide = GetCfg("OffScreenArrows.Distance.Side")
					local dUnit = GetCfg("Distance.Unit")
					local dVal = (dUnit == "Meters") and math.floor(distanceStuds / GetCfg("Distance.StudsPerMeter")) or math.floor(distanceStuds)
					local pos
					if dSide == "Top" then
						pos = Vector2.new(ax, ay - sz - dGap - dSz)
					elseif dSide == "Left" then
						pos = Vector2.new(ax - sz - dGap, ay - dSz / 2)
					elseif dSide == "Right" then
						pos = Vector2.new(ax + sz + dGap, ay - dSz / 2)
					else
						pos = Vector2.new(ax, textY)
					end
					PlaceText(espObj.ArrowDist, dVal .. GetCfg("Distance.Ending"), pos, dSz, GetCfg("OffScreenArrows.Distance.Color"), GetCfg("OffScreenArrows.Distance.Outline"), GetCfg("OffScreenArrows.Distance.OutlineColor"), true)
				else
					espObj.ArrowDist.Visible = false
				end
			else
				hideArrow()
			end
		else
			hideArrow()
		end
	else
		hideArrow()
	end
	if not onScreen or not position or not size then
        -- hide all 2D
		for _, l in ipairs(espObj.Lines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.Outlines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.CornerLines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.CornerOutlines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.Flags) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.Bones) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.BoneOutlines) do
			l.Visible = false
		end
		espObj.Text.Visible = false;
		espObj.DistanceText.Visible = false;
		espObj.WeaponText.Visible = false
		espObj.HealthText.Visible = false;
		espObj.HealthBar.Visible = false;
		espObj.HealthBarBg.Visible = false
		espObj.BoxFill.Visible = false;
		espObj.TeamText.Visible = false;
		espObj.FriendlyText.Visible = false
		return
	end

    -- name
	if GetCfg("Names") then
		espObj.Text.Text = name
	end
	local textOutlineStyle = GetCfg("TextOutlineStyle")
	if GetCfg("TextOutline") == false then
		textOutlineStyle = "None"
	end
	local textOutlineColor = GetCfg("TextOutlineColor") or GetCfg("Outlines.Color")
	local outlineEnabled = textOutlineStyle ~= "None"
	local t = GetCfg("BoxThickness")
	local oT = GetCfg("Outlines.Thickness")
	local textSize = GetCfg("TextSize")
	local textColor = GetCfg("TextColor")
	local boxColor = GetCfg("BoxColor")
	espObj.Text.Size = textSize
	espObj.Text.Color = textColor
	espObj.Text.Outline = outlineEnabled
	espObj.Text.OutlineColor = textOutlineColor
	espObj.Text.Font = RAJDHANI
	local px, py = math.floor(position.X), math.floor(position.Y)
	local sx, sy = math.floor(size.X), math.floor(size.Y)
	local x, y = math.floor(px - sx / 2), math.floor(py - sy / 2)

    -- health for layout
	local health, maxHealth, healthPercent = 100, 100, 1
	if humanoid then
		health = humanoid.Health;
		maxHealth = humanoid.MaxHealth
		healthPercent = math.clamp(health / maxHealth, 0, 1)
	end
	local topOffset, bottomOffset, leftOffset, rightOffset = 0, 0, 0, 0
	if GetCfg("HealthBar.Enabled") and instance:IsA("Model") and humanoid then
		local hpPos = GetCfg("HealthBar.Position")
		local thickness = GetCfg("HealthBar.Width") + 2 + GetCfg("HealthBar.SideGap")
		local textExtra = (GetCfg("HealthBar.ShowText") and health < maxHealth) and 20 or 0
		if hpPos == "Top" then
			topOffset = thickness
		elseif hpPos == "Bottom" then
			bottomOffset = thickness
		elseif hpPos == "Left" then
			leftOffset = thickness + textExtra
		elseif hpPos == "Right" then
			rightOffset = thickness + textExtra
		end
	end
	if isCheap then
		for i = 1, 4 do
			espObj.Lines[i].Visible = false;
			espObj.Outlines[i].Visible = false
		end
		espObj.HealthBar.Visible = false;
		espObj.HealthBarBg.Visible = false
		espObj.HealthText.Visible = false;
		espObj.WeaponText.Visible = false
		for _, l in ipairs(espObj.Flags) do
			l.Visible = false
		end
		local dUnit = GetCfg("Distance.Unit")
		local dVal = (dUnit == "Meters") and math.floor(distanceStuds / GetCfg("Distance.StudsPerMeter")) or math.floor(distanceStuds)
		PlaceText(espObj.Text, name .. " " .. dVal .. GetCfg("Distance.Ending"), Vector2.new(px - 50, py - textSize / 2), textSize, textColor, outlineEnabled, textOutlineColor)
		espObj.Text.Visible = GetCfg("Names")
		espObj.DistanceText.Visible = false
		espObj.BoxFill.Visible = false
		for _, l in ipairs(espObj.CornerLines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.CornerOutlines) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.Bones) do
			l.Visible = false
		end
		for _, l in ipairs(espObj.BoneOutlines) do
			l.Visible = false
		end
		espObj.TeamText.Visible = false;
		espObj.FriendlyText.Visible = false
		return
	end
	local boxesEnabled = GetCfg("Boxes")
	local boxType = GetCfg("BoxType") or "Normal"
	local useCorner = boxType == "Corner"
	local outlineStyle = GetCfg("Outlines.Style")
	if GetCfg("Outlines.Enabled") == false then
		outlineStyle = "None"
	end
	local hasOutline = outlineStyle ~= "None"
	local oColor = GetCfg("Outlines.Color")
	if useCorner then
		for i = 1, 4 do
			espObj.Lines[i].Visible = false;
			espObj.Outlines[i].Visible = false
		end
		local cw = math.max(math.floor(sx * 0.25), t * 3)
		local ch = math.max(math.floor(sy * 0.25), t * 3)
		local seg = {
			{
				{
					x,
					y
				},
				{
					x + cw,
					y
				}
			},
			{
				{
					x,
					y
				},
				{
					x,
					y + ch
				}
			},
			{
				{
					x + sx - cw,
					y
				},
				{
					x + sx,
					y
				}
			},
			{
				{
					x + sx,
					y
				},
				{
					x + sx,
					y + ch
				}
			},
			{
				{
					x,
					y + sy
				},
				{
					x + cw,
					y + sy
				}
			},
			{
				{
					x,
					y + sy - ch
				},
				{
					x,
					y + sy
				}
			},
			{
				{
					x + sx - cw,
					y + sy
				},
				{
					x + sx,
					y + sy
				}
			},
			{
				{
					x + sx,
					y + sy - ch
				},
				{
					x + sx,
					y + sy
				}
			},
		}
		for i = 1, 8 do
			if boxesEnabled then
				DrawLine(espObj.CornerLines[i], Vector2.new(seg[i][1][1], seg[i][1][2]), Vector2.new(seg[i][2][1], seg[i][2][2]), t, boxColor)
				if hasOutline then
					local a, b = seg[i][1], seg[i][2]
					local dx = (b[1] - a[1]);
					local dy = (b[2] - a[2])
					DrawLine(espObj.CornerOutlines[i], Vector2.new(a[1], a[2]), Vector2.new(b[1], b[2]), t + oT * 2, oColor)
					espObj.CornerOutlines[i].Transparency = 0.4
				else
					espObj.CornerOutlines[i].Visible = false
				end
			else
				espObj.CornerLines[i].Visible = false;
				espObj.CornerOutlines[i].Visible = false
			end
		end
	else
		for i = 1, 8 do
			espObj.CornerLines[i].Visible = false;
			espObj.CornerOutlines[i].Visible = false
		end
		local corners = {
			{
				Vector2.new(x, y),
				Vector2.new(x + sx, y)
			},
			{
				Vector2.new(x, y + sy),
				Vector2.new(x + sx, y + sy)
			},
			{
				Vector2.new(x, y),
				Vector2.new(x, y + sy)
			},
			{
				Vector2.new(x + sx, y),
				Vector2.new(x + sx, y + sy)
			},
		}
		for i = 1, 4 do
			if boxesEnabled then
				DrawLine(espObj.Lines[i], corners[i][1], corners[i][2], t, boxColor)
				if hasOutline then
                    -- draw outline slightly larger
					local o = oT
					local a, b = corners[i][1], corners[i][2]
					local off = Vector2.new(0, 0)
					if i == 1 then
						off = Vector2.new(- o, - o)
					elseif i == 2 then
						off = Vector2.new(- o, o)
					elseif i == 3 then
						off = Vector2.new(- o, 0)
					elseif i == 4 then
						off = Vector2.new(o, 0)
					end
					DrawLine(espObj.Outlines[i], a + off, b + off, t + oT * 2, oColor)
					espObj.Outlines[i].Transparency = 0.4
				else
					espObj.Outlines[i].Visible = false
				end
			else
				espObj.Lines[i].Visible = false;
				espObj.Outlines[i].Visible = false
			end
		end
	end

    -- boxfill
	if GetCfg("BoxFill.Enabled") and boxesEnabled then
		local fill = espObj.BoxFill
		fill.Position = Vector2.new(x, y);
		fill.Size = Vector2.new(sx, sy)
		local col = GetCfg("BoxFill.Color")
		if GetCfg("BoxFill.Gradient.Enabled") then
            -- simulate gradient: blend the three colors
			local c1 = GetCfg("BoxFill.Gradient.Color1")
			local c2 = GetCfg("BoxFill.Gradient.Color2")
			local c3 = GetCfg("BoxFill.Gradient.Color3")
			col = c1:Lerp(c2, 0.5):Lerp(c3, 0.5)
		end
		fill.Color = col
		fill.Transparency = GetCfg("BoxFill.Transparency")
		fill.Visible = true
	else
		espObj.BoxFill.Visible = false
	end

    -- name text (with team/friendly tag emulation as separate Text)
	local nameY = y - textSize - (GetCfg("TextGap") or 0) - topOffset
	local teamOwner = instance:IsA("Model") and Players:GetPlayerFromCharacter(instance) or nil
	espObj.TeamText.Visible = false
	espObj.FriendlyText.Visible = false
	local leftWidth, rightWidth = 0, 0
	local teamTagStr, teamTagColor
	if GetCfg("TeamIndicator.Enabled") and teamOwner then
		local pt = PlayerStatus.GetTeam(teamOwner)
		if pt and pt ~= "MainMenu" then
			teamTagColor = GetCfg("TeamIndicator.UseTeamColor") and (pt == "CT" and Color3.fromRGB(0, 150, 255) or Color3.fromRGB(255, 50, 50)) or GetCfg("TeamIndicator.Color")
			local nm = GetCfg("TeamIndicator.Compact") and CompactTeamName(pt) or pt
			teamTagStr = "[" .. nm .. "]"
		end
	end
	local friendlyStr, friendlyColor
	if teamOwner and GetCfg("FriendlyIndicator.Enabled") then
		local lpt = PlayerStatus.GetTeam(LocalPlayer)
		local tpt = PlayerStatus.GetTeam(teamOwner)
		local isF = false
		if GetCfg("FriendlyIndicator.CheckTeam") and lpt and tpt and lpt == tpt and lpt ~= "MainMenu" then
			isF = true
		end
		if not isF and GetCfg("FriendlyIndicator.CheckFriends") then
			local ok, r = pcall(function()
				return LocalPlayer:IsFriendsWith(teamOwner.UserId)
			end)
			if ok and r then
				isF = true
			end
		end
		if isF then
			friendlyStr = GetCfg("FriendlyIndicator.Text");
			friendlyColor = GetCfg("FriendlyIndicator.Color")
		end
	end
	if GetCfg("Names") then
        -- measure name text to position tags (approximate; Drawing doesn't expose reliable measure)
		local nameLen = # name * textSize * 0.55
		local teamLen = teamTagStr and (# teamTagStr * GetCfg("TeamIndicator.TextSize") * 0.55) or 0
		local friendlyLen = friendlyStr and (# friendlyStr * textSize * 0.55) or 0
		local totalLeft = (GetCfg("TeamIndicator.Position") == "Left" and teamLen or 0) + (GetCfg("FriendlyIndicator.Position") == "Left" and friendlyLen or 0)
		local totalRight = (GetCfg("TeamIndicator.Position") == "Right" and teamLen or 0) + (GetCfg("FriendlyIndicator.Position") == "Right" and friendlyLen or 0)
		local totalWidth = nameLen + totalLeft + totalRight + 2
		local startX = px - totalWidth / 2
		local cursorX = startX
		if teamTagStr and GetCfg("TeamIndicator.Position") == "Left" then
			PlaceText(espObj.TeamText, teamTagStr, Vector2.new(cursorX, nameY), GetCfg("TeamIndicator.TextSize"), teamTagColor, outlineEnabled, textOutlineColor)
			cursorX = cursorX + teamLen + 2
		end
		if friendlyStr and GetCfg("FriendlyIndicator.Position") == "Left" then
			PlaceText(espObj.FriendlyText, friendlyStr, Vector2.new(cursorX, nameY), textSize, friendlyColor, outlineEnabled, textOutlineColor)
			cursorX = cursorX + friendlyLen + 2
		end
		PlaceText(espObj.Text, name, Vector2.new(cursorX, nameY), textSize, textColor, outlineEnabled, textOutlineColor)
		cursorX = cursorX + nameLen + 2
		if teamTagStr and GetCfg("TeamIndicator.Position") == "Right" then
			PlaceText(espObj.TeamText, teamTagStr, Vector2.new(cursorX, nameY), GetCfg("TeamIndicator.TextSize"), teamTagColor, outlineEnabled, textOutlineColor)
			cursorX = cursorX + teamLen + 2
		end
		if friendlyStr and GetCfg("FriendlyIndicator.Position") == "Right" then
			PlaceText(espObj.FriendlyText, friendlyStr, Vector2.new(cursorX, nameY), textSize, friendlyColor, outlineEnabled, textOutlineColor)
		end
		espObj.Text.Visible = true
	else
		espObj.Text.Visible = false
	end

    -- distance
	local distGap = GetCfg("Distance.Gap") or 0
	local currentBottomY = y + sy + distGap + bottomOffset
	if GetCfg("Distance.Enabled") then
		local dUnit = GetCfg("Distance.Unit")
		local dVal = (dUnit == "Meters") and math.floor(distanceStuds / GetCfg("Distance.StudsPerMeter")) or math.floor(distanceStuds)
		PlaceText(espObj.DistanceText, dVal .. GetCfg("Distance.Ending"), Vector2.new(px, currentBottomY), GetCfg("Distance.TextSize") or textSize, GetCfg("Distance.Color"), outlineEnabled, textOutlineColor, true)
		currentBottomY = currentBottomY + (GetCfg("Distance.TextSize") or textSize) + (GetCfg("Weapon.Gap") or 0)
	else
		espObj.DistanceText.Visible = false
	end

    -- weapon
	if GetCfg("Weapon.Enabled") then
		local wn
		local h = instance:FindFirstChild("Holding")
		if h then
			if h:IsA("ValueBase") then
				if h.Value then
					wn = tostring(h.Value)
				end
			else
				wn = h.Name
			end
		end
		if (not wn or wn == "" or wn == "nil") and GetCfg("Weapon.UseToolFallback") then
			local tool = instance:FindFirstChildWhichIsA("Tool")
			if tool then
				wn = tool.Name
			end
		end
		if wn and wn ~= "" and wn ~= "nil" then
			PlaceText(espObj.WeaponText, wn, Vector2.new(px, currentBottomY), GetCfg("Weapon.TextSize") or textSize, GetCfg("Weapon.Color"), outlineEnabled, textOutlineColor, true)
		else
			espObj.WeaponText.Visible = false
		end
	else
		espObj.WeaponText.Visible = false
	end

    -- healthbar (2 squares)
	if GetCfg("HealthBar.Enabled") and instance:IsA("Model") and humanoid then
		local hpPos = GetCfg("HealthBar.Position")
		local isHoriz = (hpPos == "Top" or hpPos == "Bottom")
		local hpW = GetCfg("HealthBar.Width")
		local hpGap = GetCfg("HealthBar.SideGap")
		local hpOutlineStyle = GetCfg("HealthBar.Outline.Style")
		if GetCfg("HealthBar.Outline.Enabled") == false then
			hpOutlineStyle = "None"
		end
		local bg = espObj.HealthBarBg
		local fg = espObj.HealthBar
		if isHoriz then
			local barWidth = math.floor((sx + 1) * healthPercent)
			bg.Size = Vector2.new(sx + 3, hpW + 2)
			if hpPos == "Top" then
				bg.Position = Vector2.new(x - 1, y - oT - hpGap - hpW - 1)
			else
				bg.Position = Vector2.new(x - 1, y + sy + oT + hpGap)
			end
			fg.Size = Vector2.new(barWidth, hpW)
			fg.Position = Vector2.new(bg.Position.X + 1, bg.Position.Y + 1)
		else
			local barHeight = math.floor((sy + 1) * healthPercent)
			bg.Size = Vector2.new(hpW + 2, sy + 3)
			if hpPos == "Left" then
				bg.Position = Vector2.new(x - oT - hpGap - hpW - 1, y - 1)
			else
				bg.Position = Vector2.new(x + sx + oT + hpGap, y - 1)
			end
			fg.Size = Vector2.new(hpW, barHeight)
			fg.Position = Vector2.new(bg.Position.X + 1, bg.Position.Y + (sy + 1) - barHeight + 1)
		end
		bg.Color = GetCfg("HealthBar.Outline.Color")
		bg.Visible = hpOutlineStyle ~= "None"
		local gradEnabled = GetCfg("HealthBar.Gradient.Enabled")
		local showText = GetCfg("HealthBar.ShowText")
		if GetCfg("HealthBar.HideWhenFullHP") and health >= maxHealth then
			showText = false
		end
		local followColor = showText and GetCfg("HealthBar.FollowGradientColorText")
		local hColor = Color3.fromHSV(healthPercent * 0.3, 1, 1)
		if gradEnabled then
			local c1 = GetCfg("HealthBar.Gradient.Color1")
			local c2 = GetCfg("HealthBar.Gradient.Color2")
			local c3 = GetCfg("HealthBar.Gradient.Color3")
			if healthPercent > 0.5 then
				local r = (1 - healthPercent) * 2
				hColor = c1:Lerp(c2, r)
			else
				local r = (0.5 - healthPercent) * 2
				hColor = c2:Lerp(c3, r)
			end
		end
		fg.Color = hColor
		fg.Visible = true
		if showText then
			local txt = tostring(math.floor(health))
			local textCol = followColor and hColor or GetCfg("TextColor")
			local tpos
			if isHoriz then
				local barW = math.floor((sx + 1) * healthPercent)
				local barLeft = x + barW - 1
				if GetCfg("HealthBar.TextFollowBar") then
					tpos = Vector2.new(barLeft, bg.Position.Y + hpW / 2 + 1)
				else
					tpos = Vector2.new(x + sx, bg.Position.Y + hpW / 2 + 1)
				end
			else
				local barH = math.floor((sy + 1) * healthPercent)
				local barTop = y + (sy + 1) - barH
				local tx = (hpPos == "Left") and (bg.Position.X - 2) or (bg.Position.X + hpW + 4)
				local ty = GetCfg("HealthBar.TextFollowBar") and barTop or y
				tpos = Vector2.new(tx, ty)
			end
			PlaceText(espObj.HealthText, txt, tpos, GetCfg("HealthBar.TextSize") or textSize, textCol, hpOutlineStyle ~= "None", textOutlineColor, isHoriz)
		else
			espObj.HealthText.Visible = false
		end
	else
		espObj.HealthBarBg.Visible = false;
		espObj.HealthBar.Visible = false
		espObj.HealthText.Visible = false
	end

    -- flags
	for _, l in ipairs(espObj.Flags) do
		l.Visible = false
	end
	if GetCfg("Flags.Enabled") and instance:IsA("Model") and not noStatus and humanoid then
		local state = humanoid:GetState()
		local isMoving = humanoid.MoveDirection.Magnitude > 0
		local isJumping = (state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Freefall)
		local isSwimming = state == Enum.HumanoidStateType.Swimming
		local flags = {}
		if isMoving and isJumping and GetCfg("Flags.Options.Moving") and GetCfg("Flags.Options.Jumping") then
			table.insert(flags, {
				text = "Moving & Jumping",
				color = GetCfg("Flags.Colors.Moving")
			})
		elseif isJumping and GetCfg("Flags.Options.Jumping") then
			table.insert(flags, {
				text = "Jumping",
				color = GetCfg("Flags.Colors.Jumping")
			})
		elseif isMoving and GetCfg("Flags.Options.Moving") then
			table.insert(flags, {
				text = "Moving",
				color = GetCfg("Flags.Colors.Moving")
			})
		elseif isSwimming and GetCfg("Flags.Options.Swimming") then
			table.insert(flags, {
				text = "Swimming",
				color = GetCfg("Flags.Colors.Swimming")
			})
		elseif GetCfg("Flags.Options.Idle") then
			table.insert(flags, {
				text = "Idle",
				color = GetCfg("Flags.Colors.Idle")
			})
		end
		local isRight = GetCfg("Flags.Position") == "Right"
		local fx = isRight and (x + sx + GetCfg("Flags.SideGap") + rightOffset) or (x - 100 - GetCfg("Flags.SideGap") - leftOffset)
		local fy = y - (GetCfg("Flags.Gap") or 2)
		local fsz = GetCfg("Flags.TextSize")
		local fgap = GetCfg("Flags.TextGap")
		for i, d in ipairs(flags) do
			local lbl = espObj.Flags[i]
			if lbl then
				PlaceText(lbl, d.text, Vector2.new(fx, fy + (i - 1) * (fsz + fgap)), fsz, d.color, GetCfg("Flags.OutlineStyle") ~= "None", textOutlineColor, not isRight)
			end
		end
	end

    -- skeleton
	if GetCfg("Skeleton.Enabled") and instance:IsA("Model") then
		local skelOutline = GetCfg("Skeleton.Outline")
		local skelColor = GetCfg("Skeleton.Color")
		local skelOutColor = GetCfg("Skeleton.OutlineColor")
		local bonePos = {}
		for _, def in ipairs(SKELETON_BONE_DEFS) do
			for _, bn in ipairs(def) do
				if bonePos[bn] == nil then
					local wp = GetBonePosition(instance, bn)
					if wp then
						local sp, on = WtS(Camera, wp)
						bonePos[bn] = (on and Vector2.new(sp.X, sp.Y)) or false
					else
						bonePos[bn] = false
					end
				end
			end
		end
		for i, def in ipairs(SKELETON_BONE_DEFS) do
			local pA, pB = bonePos[def[1]], bonePos[def[2]]
			if pA and pB then
				if skelOutline then
					DrawLine(espObj.BoneOutlines[i], pA, pB, 3, skelOutColor)
				else
					espObj.BoneOutlines[i].Visible = false
				end
				DrawLine(espObj.Bones[i], pA, pB, 1, skelColor)
			else
				espObj.Bones[i].Visible = false
				espObj.BoneOutlines[i].Visible = false
			end
		end
	else
		for _, b in ipairs(espObj.Bones) do
			b.Visible = false
		end
		for _, b in ipairs(espObj.BoneOutlines) do
			b.Visible = false
		end
	end
end)

--// ---------- Directory scanning (unchanged) ----------
local TrackedInstances = {}
local function GetInstanceFromPath(path)
	local parts = string.split(path, ".")
	local cur = game
	for _, p in ipairs(parts) do
		if cur == game and (p == "Workspace" or p == "workspace") then
			cur = Workspace
		elseif cur == game and p == "Players" then
			cur = Players
		else
			local f = cur:FindFirstChild(p)
			if f then
				cur = f
			else
				return nil
			end
		end
	end
	return cur ~= game and cur or nil
end
local function CheckContains(instance, list)
	if type(list) ~= "table" or # list == 0 then
		return true
	end
	if # list == 1 and list[1] == "" then
		return true
	end
	for _, name in ipairs(list) do
		local found = false
		for _, c in ipairs(instance:GetChildren()) do
			if c.Name == name then
				found = true;
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end
local function CheckNames(instance, list)
	if type(list) ~= "table" or # list == 0 then
		return true
	end
	if # list == 1 and list[1] == "" then
		return true
	end
	for _, n in ipairs(list) do
		if instance.Name == n then
			return true
		end
	end
	return false
end
local function CheckBlockNames(inst, list)
	if not list or # list == 0 then
		return false
	end
	local cur = inst
	while cur and cur ~= game do
		for _, n in ipairs(list) do
			if n ~= "" and cur.Name:find(n) then
				return true
			end
		end
		cur = cur.Parent
	end
	return false
end
local ScanDirectories = LPHNoVirtualize(function()
	local newTracked = {}
	if ESPConfig.Players then
		for _, player in ipairs(Players:GetPlayers()) do
			if not ESPConfig.LocalPlayer and player == LocalPlayer then
				continue
			end
			if player.Character then
				local h = player.Character:FindFirstChild("Humanoid")
				if h and h.Health > 0 and PlayerStatus.IsPlayerInGame(player) then
					newTracked[player.Character] = {
						name = player.Name,
						Cheap = false
					}
				end
			end
		end
	end
	for key, config in pairs(ESPConfig.Directories) do
		local displayName
		if type(config) == "table" and config.DisplayName and config.DisplayName ~= "" then
			displayName = config.DisplayName
		elseif type(key) == "string" then
			displayName = key
		end
		if type(config) == "string" then
			local inst = GetInstanceFromPath(config)
			if inst then
				newTracked[inst] = {
					name = displayName or inst.Name,
					Cheap = false
				}
			end
		elseif type(config) == "table" then
			if not config.Path then
				continue
			end
			local inst = GetInstanceFromPath(config.Path)
			if not inst then
				continue
			end
			local isCheap = config.Cheap or false
			local nonHuman = config.NonHuman or false
			local noStatus = config.NoStatus or false
			local custom = config.Config or {}
			local recursive = config.Recursive or false
			if config.Multiple then
				local list = recursive and inst:GetDescendants() or inst:GetChildren()
				for _, child in ipairs(list) do
					if (child:IsA("Model") or child:IsA("BasePart")) then
						local hasAnc = false
						local p = child.Parent
						while p and p ~= inst and p ~= game do
							if newTracked[p] then
								hasAnc = true;
								break
							end
							p = p.Parent
						end
						if not hasAnc and CheckNames(child, config.Names) and CheckContains(child, config.Contains) and not CheckBlockNames(child, config.BlockNames) then
							local h = child:FindFirstChild("Humanoid")
							if nonHuman or (not h or h.Health > 0) then
								local nm = (displayName and displayName ~= "") and displayName or child.Name
								newTracked[child] = {
									name = nm,
									Cheap = isCheap,
									NonHuman = nonHuman,
									NoStatus = noStatus,
									Config = custom
								}
							end
						end
					end
				end
			else
				if CheckNames(inst, config.Names) and CheckContains(inst, config.Contains) and not CheckBlockNames(inst, config.BlockNames) then
					local h = inst:FindFirstChild("Humanoid")
					if nonHuman or (not h or h.Health > 0) then
						local nm = (displayName and displayName ~= "") and displayName or inst.Name
						newTracked[inst] = {
							name = nm,
							Cheap = isCheap,
							NonHuman = nonHuman,
							NoStatus = noStatus,
							Config = custom
						}
					end
				end
			end
		end
	end
	for inst, data in pairs(newTracked) do
		if not TrackedInstances[inst] then
			TrackedInstances[inst] = {
				espObj = CreateESPObj(data.name),
				name = data.name,
				Cheap = data.Cheap,
				NonHuman = data.NonHuman,
				NoStatus = data.NoStatus,
				Config = data.Config,
			}
		else
			TrackedInstances[inst].name = data.name
			TrackedInstances[inst].Cheap = data.Cheap
			TrackedInstances[inst].NonHuman = data.NonHuman
			TrackedInstances[inst].NoStatus = data.NoStatus
			TrackedInstances[inst].Config = data.Config
		end
	end
	for inst, data in pairs(TrackedInstances) do
		if not newTracked[inst] or not inst.Parent then
			data.espObj:Destroy();
			TrackedInstances[inst] = nil
		end
	end
end)

--// ---------- Render loop ----------
local lastScan, lastRender = 0, 0
local function RuntimeStep()
	if not ESPConfig.Enabled then
		for inst, data in pairs(TrackedInstances) do
			if data.espObj then
				local dc = DeepCopy(data.Config or {})
				dc.Chams = dc.Chams or {}
				dc.Chams.Enabled = false
				UpdateESPObj(data.espObj, nil, nil, "", 0, inst, data.Cheap, data.NonHuman, data.NoStatus, dc, false)
			end
		end
		return
	end
	local now = tick()
	if ESPConfig.LimitFPS and ESPConfig.LimitFPS > 0 then
		if now - lastRender < (1 / ESPConfig.LimitFPS) then
			return
		end
		lastRender = now
	end
	if now - lastScan > 1 then
		lastScan = now
		ScanDirectories()
	end
	for inst, data in pairs(TrackedInstances) do
		if not inst or not inst.Parent then
			data.espObj:Destroy();
			TrackedInstances[inst] = nil;
			continue
		end
		local h = not data.NonHuman and inst:FindFirstChild("Humanoid") or nil
		if h and h.Health <= 0 then
			data.espObj:Destroy();
			TrackedInstances[inst] = nil;
			continue
		end
		local root = inst:IsA("Model") and (inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart")) or (inst:IsA("BasePart") and inst)
		if root then
			local on, p2, s2 = Get2DBoundingBox(inst)
			local dist = (Camera.CFrame.Position - root.Position).Magnitude
			UpdateESPObj(data.espObj, p2, s2, data.name, dist, inst, data.Cheap, data.NonHuman, data.NoStatus, data.Config, on)
		else
			UpdateESPObj(data.espObj, nil, nil, data.name, 0, inst, data.Cheap, data.NonHuman, data.NoStatus, data.Config, false)
		end
	end
end

--// ---------- Lifecycle ----------
function ESP:Unload()
	for inst, data in pairs(TrackedInstances) do
		if data.espObj then
			data.espObj:Destroy()
		end
		TrackedInstances[inst] = nil
	end
	if PlayerRemovingConnection then
		PlayerRemovingConnection:Disconnect();
		PlayerRemovingConnection = nil
	end
	if InputBeganConnection then
		InputBeganConnection:Disconnect();
		InputBeganConnection = nil
	end
	if getgenv().SensoryESP_Loop then
		getgenv().SensoryESP_Loop:Disconnect();
		getgenv().SensoryESP_Loop = nil
	end
	if ChamsContainer then
		ChamsContainer:Destroy();
		ChamsContainer = nil
	end
	if MeshChamsFolder then
		MeshChamsFolder:Destroy();
		MeshChamsFolder = nil
	end
	CleanupMeshChams(Workspace)
	for _, p in ipairs(BootstrapPlayers:GetPlayers()) do
		CleanupCharacterMeshChams(p.Character)
	end
	getgenv().SensoryESP_UI = nil
end
function ESP:Load(config)
	self:Unload()
	ESPConfig = DeepMerge(DeepCopy(DefaultESPConfig), config or {})
	EnsureRootInstances()
	CurrentRunId = HttpService:GenerateGUID(false)
	lastScan = 0;
	lastRender = 0
	PlayerRemovingConnection = Players.PlayerRemoving:Connect(function(player)
		for inst, data in pairs(TrackedInstances) do
			if Players:GetPlayerFromCharacter(inst) == player then
				data.espObj:Destroy();
				TrackedInstances[inst] = nil
			end
		end
	end)
	InputBeganConnection = UserInputService.InputBegan:Connect(function(input, gpe)
		if not gpe and ESPConfig.Keybind.Enabled and input.KeyCode == ESPConfig.Keybind.Key then
			ESPConfig.Enabled = not ESPConfig.Enabled
		end
	end)
	getgenv().SensoryESP_Loop = RunService.RenderStepped:Connect(RuntimeStep)
	ScanDirectories()
	return self
end
function ESP:GetConfig()
	return ESPConfig
end
getgenv().SensoryESP_Unload = function()
	ESP:Unload()
end
return ESP
