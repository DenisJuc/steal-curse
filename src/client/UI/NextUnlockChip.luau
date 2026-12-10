-- "Next unlock" chip at the top center: "Pedestals unlock in 4 rolls" with a thin progress bar,
-- from HudUnlocks.Next(). It explains the roll-only start: more of the shrine is always on its
-- way. Updates with every check (each roll), moves on when an entry unlocks (HudUnlocks plays the
-- banner) and disappears once everything is open. It used to sit above ROLL, where it crowded the
-- roll reel and the tutorial bubble; up top it is clear of both. The discovery feed starts under
-- it (the screen's "TopChipHeight" attribute), and it steps aside while a menu is open.

local TweenService = game:GetService("TweenService")

local HudUnlocks = require(script.Parent.HudUnlocks)
local UIKit = require(script.Parent.UIKit)

local NextUnlockChip = {}

local WIDTH, HEIGHT = 300, 30
local TOP = 8

function NextUnlockChip.Start(screen: ScreenGui)
	local colors = UIKit.Colors
	local chip = UIKit.create("Frame", {
		Name = "NextUnlockChip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundColor3 = colors.Panel,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Visible = false,
		Parent = screen,
	}, {
		UIKit.corner(HEIGHT // 2),
		UIKit.stroke(Color3.fromRGB(255, 215, 120), 1, 0.4),
	})
	UIKit.scaler(chip)
	local track = UIKit.create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = Color3.fromRGB(60, 50, 80),
		BorderSizePixel = 0,
		Parent = chip,
	}, { UIKit.corner(2) })
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.fromRGB(255, 215, 120),
		BorderSizePixel = 0,
		Parent = track,
	}, { UIKit.corner(2) })
	local label = UIKit.label({
		Name = "Text",
		Position = UDim2.fromOffset(0, 1),
		Size = UDim2.new(1, 0, 1, -6),
		TextSize = 17,
		TextColor3 = Color3.fromRGB(245, 235, 210),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = chip,
	})

	local menuOpen = false
	local hasNext = false
	-- A reveal card (or the roll's paper) reaching up over the chip (Dec 10 phone pass: on phones
	-- the discovery card's top edge sat under the chip, which drew across it).
	local covered = false
	local function place()
		local shown = hasNext and not menuOpen
		chip.Visible = shown and not covered
		-- Room the discovery feed leaves at the top for the chip, in screen pixels (after UIScale).
		-- Kept while the chip only steps aside for a card, so the feed doesn't jump.
		screen:SetAttribute("TopChipHeight", if shown then TOP + chip.AbsoluteSize.Y + 6 else 0)
	end
	chip:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	UIKit.watchMenus(screen, function(open: boolean)
		menuOpen = open
		place()
	end)

	local function shownOnScreen(gui: GuiObject): boolean
		local node: Instance? = gui
		while node and node ~= screen do
			if node:IsA("GuiObject") and not node.Visible then
				return false
			end
			node = node.Parent
		end
		return true
	end
	local function overlapsChip(gui: GuiObject): boolean
		local a, aSize = chip.AbsolutePosition, chip.AbsoluteSize
		local b, bSize = gui.AbsolutePosition, gui.AbsoluteSize
		return a.X < b.X + bSize.X and b.X < a.X + aSize.X and a.Y < b.Y + bSize.Y and b.Y < a.Y + aSize.Y
	end
	local function isCovered(): boolean
		for _, name in { "RevealCard", "RevealBand" } do
			local cover = screen:FindFirstChild(name)
			if cover and cover:IsA("GuiObject") and cover.Visible and overlapsChip(cover) then
				return true
			end
		end
		local reel = screen:FindFirstChild("RollReel")
		if reel then
			for _, part in reel:GetDescendants() do
				if
					(part.Name == "Paper" or part.Name == "RelicName")
					and part:IsA("GuiObject")
					and shownOnScreen(part)
					and overlapsChip(part)
				then
					return true
				end
			end
		end
		return false
	end
	task.spawn(function()
		while chip.Parent do
			if hasNext and not menuOpen then
				local now = isCovered()
				if now ~= covered then
					covered = now
					place()
				end
			elseif covered then
				covered = false
				place()
			end
			task.wait(0.1)
		end
	end)

	local shownId: string? = nil
	local function refresh()
		local nextUnlock = HudUnlocks.Next()
		if not nextUnlock then
			hasNext = false
			shownId = nil
			place()
			return
		end
		local verb = if string.sub(nextUnlock.Label, -1) == "s" then "unlock" else "unlocks"
		local text = `{nextUnlock.Label} {verb} in {nextUnlock.Remaining} {nextUnlock.Unit}`
		if label.Text ~= text then
			label.Text = text
		end
		if shownId ~= nextUnlock.Id then
			-- A new target: restart the bar from empty.
			fill.Size = UDim2.fromScale(0, 1)
			shownId = nextUnlock.Id
		end
		TweenService:Create(fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(nextUnlock.Progress, 1) }):Play()
		hasNext = true
		place()
	end
	HudUnlocks.Changed:Connect(refresh)
end

return NextUnlockChip
