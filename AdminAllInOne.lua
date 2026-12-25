-- All in one: runs in a server Script (works with loadstring)
local Players = game:GetService("Players")

-- Add friends' UserIds here if they should be admin too
local ADMINS = {
	-- [123456789] = true,
}

local STATUE_NAME = "Statue" -- name of your statue in Workspace
local BAG_NAME = "Bag"       -- name of your bag in Workspace

local votes = {} -- [voter UserId] = target UserId

local function isAdmin(player)
	local isOwner = game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
	return isOwner or ADMINS[player.UserId] == true
end

-- Shows a text box only on this player's screen
local function showText(player, text, seconds)
	local playerGui = player:FindFirstChild("PlayerGui")
	if not playerGui then return end

	local gui = Instance.new("ScreenGui")
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.6, 0.3)
	label.Position = UDim2.fromScale(0.2, 0.15)
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Text = text
	label.Parent = gui

	gui.Parent = playerGui
	task.delay(seconds or 6, function()
		gui:Destroy()
	end)
end

local function findPlayer(text)
	if not text then return nil end
	for _, p in Players:GetPlayers() do
		if p.Name:lower():sub(1, #text) == text or p.DisplayName:lower():sub(1, #text) == text then
			return p
		end
	end
	return nil
end

-- Marker you can see through walls (only on your screen)
local function markItem(player, itemName)
	local item = workspace:FindFirstChild(itemName, true)
	if not item then
		showText(player, "No " .. itemName .. " found", 3)
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Adornee = item
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(100, 40)
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 220, 0)
	label.TextStrokeTransparency = 0
	label.TextScaled = true
	label.Text = "⭐ " .. itemName
	label.Parent = gui

	gui.Parent = player.PlayerGui
	task.delay(30, function()
		gui:Destroy()
	end)
end

local function teleportTo(player, itemName)
	local item = workspace:FindFirstChild(itemName, true)
	if item and player.Character then
		player.Character:PivotTo(item:GetPivot() + Vector3.new(0, 5, 0))
	end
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
			showText(player, "You voted for " .. target.DisplayName, 3)
		end
		return
	end

	-- Checked on the server so others can't fake admin
	if not isAdmin(player) then return end

	if cmd == "win" then
		win(player)
	elseif cmd == "immune" then
		player:SetAttribute("Immune", not player:GetAttribute("Immune"))
		showText(player, "Immune: " .. tostring(player:GetAttribute("Immune")), 3)
	elseif cmd == "find" then
		markItem(player, STATUE_NAME)
		markItem(player, BAG_NAME)
	elseif cmd == "statue" then
		teleportTo(player, STATUE_NAME)
	elseif cmd == "bag" then
		teleportTo(player, BAG_NAME)
	elseif cmd == "votes" then
		showVotes(player)
	elseif cmd == "resetvotes" then
		table.clear(votes)
		showText(player, "Votes cleared", 3)
	end
end

local function makeMenu(player)
	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminUI"
	gui.ResetOnSpawn = false

	local function button(parent, text, onClick)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 36)
		b.BackgroundColor3 = Color3.fromRGB(230, 120, 20)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.TextSize = 18
		b.Text = text
		b.Parent = parent
		-- MouseButton1Click is used because Activated never fires on the server
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	local panel = Instance.new("ScrollingFrame")
	panel.Size = UDim2.new(0, 180, 0.5, 0)
	panel.Position = UDim2.new(0, 10, 0.3, 0)
	panel.BackgroundTransparency = 0.5
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.CanvasSize = UDim2.new()
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UIListLayout", panel).Padding = UDim.new(0, 4)

	local toggle = button(gui, "Menu", function()
		panel.Visible = not panel.Visible
	end)
	toggle.Size = UDim2.fromOffset(100, 36)
	toggle.Position = UDim2.new(0, 10, 0.3, -42)

	local showMain

	local function clear()
		for _, child in panel:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function showPlayers()
		clear()
		button(panel, "< Back", function() showMain() end)
		for _, p in Players:GetPlayers() do
			if p ~= player then
				button(panel, p.DisplayName, function()
					run(player, "vote", p.UserId)
					showMain()
				end)
			end
		end
	end

	function showMain()
		clear()
		button(panel, "Vote", showPlayers)
		if not isAdmin(player) then return end

		local commands = {
			{"Win", "win"}, {"Immunity", "immune"}, {"Find Items", "find"},
			{"Go to Statue", "statue"}, {"Go to Bag", "bag"},
			{"See Votes", "votes"}, {"Reset Votes", "resetvotes"},
		}
		for _, c in commands do
			button(panel, c[1], function()
				run(player, c[2])
			end)
		end
	end

	showMain()
	gui.Parent = player:WaitForChild("PlayerGui")
end

Players.PlayerAdded:Connect(makeMenu)
for _, player in Players:GetPlayers() do
	task.spawn(makeMenu, player)
end

Players.PlayerRemoving:Connect(function(player)
	votes[player.UserId] = nil
end)
