-- All in one: runs in a server Script (works with loadstring)
local Players = game:GetService("Players")

-- Add friends' UserIds here if they should be admin too
local ADMINS = {
	-- [123456789] = true,
}

local STATUE_NAME = "StatueScript" -- script inside your statue
local BAG_NAME = "BagScript"       -- script inside your bag

local AUTOWIN_DELAY = 10 -- seconds between automatic wins

local CHALLENGES_NAME = "challenge" -- folder or model name, lowercase here

local votes = {}   -- [voter UserId] = target UserId
local voteLog = {} -- every vote, oldest first
local autoWin = {} -- [admin UserId] = true while on
local esp = {}     -- [admin UserId] = { [item name] = list of markers }

local EVERYONE_IS_ADMIN = true -- set to false to limit admin buttons again

local function isAdmin(player)
	if EVERYONE_IS_ADMIN then return true end
	local isOwner = game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
	-- anyone testing in Studio is admin
	local testing = game:GetService("RunService"):IsStudio()
	return testing or isOwner or ADMINS[player.UserId] == true
end

-- Shows a text box only on this player's screen
local function showText(player, text, seconds)
	local playerGui = player:FindFirstChild("PlayerGui")
	if not playerGui then return end

	local old = playerGui:FindFirstChild("AdminMessage")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminMessage"
	gui.DisplayOrder = 10
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.6, 0.3)
	label.Position = UDim2.fromScale(0.2, 0.15)
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamMedium
	label.Text = text
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 12)
	local limit = Instance.new("UITextSizeConstraint", label)
	limit.MaxTextSize = 28
	label.Parent = gui

	gui.Parent = playerGui
	task.delay(seconds or 6, function()
		gui:Destroy()
	end)
end

-- the model or part that holds a script with this name
local function itemOf(object, scriptName)
	if object.Name ~= scriptName or not object:IsA("LuaSourceContainer") then return nil end
	local holder = object.Parent
	while holder and holder ~= workspace do
		if holder:IsA("PVInstance") then return holder end
		holder = holder.Parent
	end
	return nil
end

local function labelOf(scriptName)
	return scriptName == STATUE_NAME and "Statue" or "Bag"
end

-- ESP: outline + name + distance, only on this admin's screen
local function clearEsp(player, itemName)
	local mine = esp[player.UserId]
	if not mine or not mine[itemName] then return end
	for _, m in mine[itemName] do
		m.highlight:Destroy()
		m.billboard:Destroy()
	end
	mine[itemName] = nil
end

local function refreshEsp(player, itemName)
	local playerGui = player:FindFirstChild("PlayerGui")
	local mine = esp[player.UserId]
	if not playerGui or not mine or not mine[itemName] then return 0 end
	local list = mine[itemName]

	-- pick up new or respawned items
	for _, object in workspace:GetDescendants() do
		local item = itemOf(object, itemName)
		if item and not list[item] then
			local color = itemName == STATUE_NAME and Color3.fromRGB(255, 220, 0) or Color3.fromRGB(0, 220, 255)

			local highlight = Instance.new("Highlight")
			highlight.Adornee = item
			highlight.FillColor = color
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.Parent = playerGui

			local billboard = Instance.new("BillboardGui")
			billboard.Adornee = item
			billboard.AlwaysOnTop = true
			billboard.Size = UDim2.fromOffset(140, 30)
			billboard.ResetOnSpawn = false
			local label = Instance.new("TextLabel", billboard)
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextColor3 = color
			label.TextStrokeTransparency = 0
			label.TextSize = 16
			label.Font = Enum.Font.GothamBold
			billboard.Parent = playerGui

			list[item] = {highlight = highlight, billboard = billboard, label = label}
		end
	end

	local count = 0
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for item, m in list do
		if not item:IsDescendantOf(workspace) then
			m.highlight:Destroy()
			m.billboard:Destroy()
			list[item] = nil
		else
			count += 1
			local distance = root and math.floor((item:GetPivot().Position - root.Position).Magnitude)
			m.label.Text = labelOf(itemName) .. (distance and (" [" .. distance .. "]") or "")
		end
	end
	return count
end

local function toggleEsp(player, itemName)
	esp[player.UserId] = esp[player.UserId] or {}
	if esp[player.UserId][itemName] then
		clearEsp(player, itemName)
		return false
	end
	esp[player.UserId][itemName] = {}
	if refreshEsp(player, itemName) == 0 then
		showText(player, "No " .. labelOf(itemName) .. " yet, will mark it when it appears", 3)
	end
	return true
end

local function teleportTo(player, itemName)
	if not player.Character then return end
	for _, object in workspace:GetDescendants() do
		local item = itemOf(object, itemName)
		if item then
			player.Character:PivotTo(item:GetPivot() + Vector3.new(0, 5, 0))
			return
		end
	end
	showText(player, "No " .. labelOf(itemName) .. " found", 3)
end

local function win(player)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	local wins = stats:FindFirstChild("Wins")
	if not wins then
		wins = Instance.new("IntValue")
		wins.Name = "Wins"
		wins.Parent = stats
	end
	wins.Value += 1

	for _, p in Players:GetPlayers() do
		showText(p, "🏆 " .. player.DisplayName .. " wins!", 5)
	end
end

local function showVotes(admin)
	local lines = {}
	for voterId, targetId in votes do
		local voter = Players:GetPlayerByUserId(voterId)
		local target = Players:GetPlayerByUserId(targetId)
		if voter and target then
			table.insert(lines, voter.DisplayName .. " → " .. target.DisplayName)
		end
	end
	showText(admin, #lines > 0 and table.concat(lines, "\n") or "No votes yet", 8)
end

local function showMyVoters(player)
	local names = {}
	for voterId, targetId in votes do
		local voter = Players:GetPlayerByUserId(voterId)
		if targetId == player.UserId and voter then
			table.insert(names, voter.DisplayName)
		end
	end
	showText(player, #names > 0 and ("Voted for you (" .. #names .. "):\n" .. table.concat(names, "\n")) or "Nobody has voted for you", 8)
end

local function showLog(player)
	local first = math.max(1, #voteLog - 9) -- last 10
	local lines = {}
	for i = first, #voteLog do
		table.insert(lines, voteLog[i])
	end
	showText(player, #lines > 0 and table.concat(lines, "\n") or "Vote log is empty", 10)
end

-- parts with a TouchInterest somewhere under Challenges
local function challengeParts()
	local parts = {}
	for _, object in workspace:GetDescendants() do
		if object:IsA("TouchTransmitter") and object.Parent:IsA("BasePart") then
			local holder = object.Parent
			while holder and holder ~= workspace do
				if holder.Name:lower() == CHALLENGES_NAME then
					table.insert(parts, object.Parent)
					break
				end
				holder = holder.Parent
			end
		end
	end
	return parts
end

local function toggleAutoWin(player)
	local id = player.UserId
	if autoWin[id] then
		autoWin[id] = nil
		return false
	end
	local token = {} -- stops an old loop if toggled off and on again
	autoWin[id] = token
	task.spawn(function()
		while autoWin[id] == token and player.Parent do
			local parts = challengeParts()
			if #parts == 0 then
				showText(player, "No TouchInterest under Challenges yet", 3)
			end
			for _, part in parts do
				if autoWin[id] ~= token then break end
				if player.Character and part:IsDescendantOf(workspace) then
					player.Character:PivotTo(part.CFrame)
					task.wait(1)
				end
			end
			task.wait(AUTOWIN_DELAY)
		end
	end)
	return true
end

local function run(player, cmd, targetId)
	-- Everyone can vote
	if cmd == "vote" then
		if type(targetId) ~= "number" then return end
		local target = Players:GetPlayerByUserId(targetId)
		if not target then return end
		if target:GetAttribute("Immune") then
			showText(player, target.DisplayName .. " is immune!", 3)
		else
			votes[player.UserId] = targetId
			table.insert(voteLog, os.date("!%H:%M:%S") .. "  " .. player.DisplayName .. " → " .. target.DisplayName)
			showText(player, "You voted for " .. target.DisplayName, 3)
		end
		return
	end

	-- Checked on the server so others can't fake admin
	if not isAdmin(player) then return end

	if cmd == "win" then
		win(player)
	elseif cmd == "autowin" then
		return toggleAutoWin(player)
	elseif cmd == "immune" then
		player:SetAttribute("Immune", not player:GetAttribute("Immune"))
		return player:GetAttribute("Immune")
	elseif cmd == "statueesp" then
		return toggleEsp(player, STATUE_NAME)
	elseif cmd == "bagesp" then
		return toggleEsp(player, BAG_NAME)
	elseif cmd == "statue" then
		teleportTo(player, STATUE_NAME)
	elseif cmd == "bag" then
		teleportTo(player, BAG_NAME)
	elseif cmd == "myvoters" then
		showMyVoters(player)
	elseif cmd == "votes" then
		showVotes(player)
	elseif cmd == "votelog" then
		showLog(player)
	elseif cmd == "resetvotes" then
		table.clear(votes)
		table.clear(voteLog)
		showText(player, "Votes cleared", 3)
	end
end

local function isOn(player, cmd)
	local mine = esp[player.UserId] or {}
	if cmd == "autowin" then return autoWin[player.UserId] ~= nil end
	if cmd == "immune" then return player:GetAttribute("Immune") == true end
	if cmd == "statueesp" then return mine[STATUE_NAME] ~= nil end
	if cmd == "bagesp" then return mine[BAG_NAME] ~= nil end
	return nil -- not a toggle
end

local function round(object)
	Instance.new("UICorner", object).CornerRadius = UDim.new(0, 8)
end

local function makeMenu(player)
	local playerGui = player:WaitForChild("PlayerGui")
	if playerGui:FindFirstChild("AdminUI") then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminUI"
	gui.ResetOnSpawn = false

	local function button(parent, text, onClick)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 36)
		b.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 16
		b.Text = text
		round(b)
		b.Parent = parent
		-- MouseButton1Click is used because Activated never fires on the server
		b.MouseButton1Click:Connect(function() onClick(b) end)
		return b
	end

	local window = Instance.new("Frame")
	window.AnchorPoint = Vector2.new(0, 0.5)
	window.Position = UDim2.new(0, 10, 0.5, 20)
	window.Size = UDim2.new(0, 210, 0.6, 0)
	window.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
	window.Visible = false
	round(window)
	window.Parent = gui

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 36)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(255, 160, 50)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.Parent = window

	local panel = Instance.new("ScrollingFrame")
	panel.Position = UDim2.fromOffset(8, 40)
	panel.Size = UDim2.new(1, -16, 1, -48)
	panel.BackgroundTransparency = 1
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.CanvasSize = UDim2.new()
	panel.Parent = window
	local layout = Instance.new("UIListLayout", panel)
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	local toggle = button(gui, "☰ Menu", function()
		window.Visible = not window.Visible
	end)
	toggle.Size = UDim2.fromOffset(100, 36)
	toggle.AnchorPoint = Vector2.new(0, 1)
	toggle.Position = UDim2.new(0, 10, 0.2, 14)
	toggle.BackgroundColor3 = Color3.fromRGB(230, 120, 20)

	local order = 0
	local function add(text, onClick)
		order += 1
		local b = button(panel, text, onClick)
		b.LayoutOrder = order
		return b
	end

	local function clear(heading)
		title.Text = heading
		order = 0
		for _, child in panel:GetChildren() do
			if child:IsA("TextButton") then child:Destroy() end
		end
	end

	local showMain

	local function showPlayers()
		clear("Vote for...")
		add("< Back", function() showMain() end)
		for _, p in Players:GetPlayers() do
			if p ~= player then
				add(p.DisplayName, function()
					run(player, "vote", p.UserId)
					showMain()
				end)
			end
		end
	end

	function showMain()
		clear(isAdmin(player) and "Admin Panel" or "Menu")
		add("Vote", showPlayers)
		if not isAdmin(player) then return end

		local commands = {
			{"Win", "win"}, {"Auto Win", "autowin"}, {"Immunity", "immune"},
			{"Statue ESP", "statueesp"}, {"Bag ESP", "bagesp"},
			{"Go to Statue", "statue"}, {"Go to Bag", "bag"},
			{"Who Voted Me", "myvoters"}, {"Current Votes", "votes"},
			{"Vote Log", "votelog"}, {"Reset Votes", "resetvotes"},
		}
		for _, c in commands do
			local function paint(b)
				local on = isOn(player, c[2])
				if on == nil then return end
				b.Text = c[1] .. (on and ": ON" or ": OFF")
				b.BackgroundColor3 = on and Color3.fromRGB(40, 150, 80) or Color3.fromRGB(50, 50, 62)
			end
			paint(add(c[1], function(b)
				run(player, c[2])
				paint(b)
			end))
		end
	end

	showMain()
	gui.Parent = playerGui
end

-- keeps ESP distances and new items up to date
task.spawn(function()
	while task.wait(0.5) do
		for userId, mine in esp do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				for itemName in mine do
					refreshEsp(player, itemName)
				end
			end
		end
	end
end)

Players.PlayerAdded:Connect(makeMenu)
for _, player in Players:GetPlayers() do
	task.spawn(makeMenu, player)
end

Players.PlayerRemoving:Connect(function(player)
	votes[player.UserId] = nil
	autoWin[player.UserId] = nil
	esp[player.UserId] = nil
end)
