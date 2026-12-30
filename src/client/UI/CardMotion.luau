-- How the big picture cards move (Dec 30, Denis: the Upgrades and Items menus "look kinda clunky and
-- lifeless"): shared by the Upgrades menu and the Backpack's Items and Slips tabs so they feel alike.
--   art      the picture in three layers, so idle floating, squashes and flights never fight over the
--            same property: Holder (placed by the menu), Float (idle), Image (squash, hop, pour).
--   deal     cards arrive one after another, like dealt cards.
--   burst, ring, fly   particles on a layer over the cards; one loop moves them all.
-- Low effects (the player's own choice): no motion, only the results. Phones on Auto keep it all with
-- fewer particles: most players are on phones, and a still menu is what felt dead.

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local CardMotion = {}

export type Art = { Holder: Frame, Float: Frame, Image: ImageLabel, Lively: number }

local CENTER = UDim2.fromScale(0.5, 0.5)
local FULL = UDim2.fromScale(1, 1)
-- The picture stands on its lower edge, so a squash presses it down onto the card.
local FOOT = UDim2.fromScale(0.5, 1)
-- No more particles than this at once (holding an upgrade makes some with every rank).
local MAX_PIECES = 90
local CALL_EVERY = 3.4
local PRELOAD_AFTER = 4

function CardMotion.calm(): boolean
	return Settings.Get("Effects") == "Low"
end

-- How many of `count` particles to show: all, half on phones, none on Low.
function CardMotion.pieces(count: number): number
	return if CardMotion.calm() then 0 elseif Settings.LowEffects() then math.ceil(count / 2) else count
end

function CardMotion.art(parent: Instance, key: string, zIndex: number?): Art?
	local holder = UIKit.create("Frame", {
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		ZIndex = zIndex or 2,
	})
	local float = UIKit.create("Frame", {
		Name = "Float",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = CENTER,
		Size = FULL,
		Parent = holder,
	})
	local image = Icons.image(float, key, 0)
	if not image then
		holder:Destroy()
		return nil
	end
	image.ScaleType = Enum.ScaleType.Stretch
	image.AnchorPoint = Vector2.new(0.5, 1)
	image.Position = FOOT
	image.Size = FULL
	holder.Parent = parent
	return { Holder = holder, Float = float, Image = image, Lively = 0 }
end

-- Loads the pictures (IconAssets keys) a little after joining, so a menu's first opening has them.
function CardMotion.preload(keys: { string })
	task.delay(PRELOAD_AFTER, function()
		local labels = {}
		local function add(image: string?)
			if image then
				table.insert(labels, UIKit.create("ImageLabel", { Image = image }))
			end
		end
		add(UIKit.Images.Rays)
		add(UIKit.Images.Star)
		add(UIKit.Images.Arrow)
		for _, key in keys do
			add(Icons.id(key))
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, labels)
		for _, label in labels do
			label:Destroy()
		end
	end)
end

-- One frame of idle floating: `lively` 0 still, 1 floating, more = excited. Changes of it ease in.
function CardMotion.idle(art: Art, clock: number, seed: number, lively: number, dt: number)
	art.Lively += (lively - art.Lively) * math.min(1, dt * 5)
	local beat = clock * 2 + seed * 1.7
	art.Float.Position = UDim2.fromScale(0.5, 0.5 - 0.035 * art.Lively * math.sin(beat))
	art.Float.Rotation = 5 * art.Lively * math.sin(beat * 0.6 + 1)
end

-- Squeezed flat and back, like something soft that was just hit. `strength` 1 = clearly visible.
-- `quick`: over in half the time, for squashes that follow each other closely (at the usual speed the
-- next one lands on the way back and cancels the last).
function CardMotion.squash(art: Art, strength: number, quick: boolean?)
	if not CardMotion.calm() then
		local speed = if quick then 1.8 else 1
		Spring.impulse(art.Image, 4.2 * speed, 0.26, { Size = UDim2.fromScale(4.5 * speed * strength, -5.5 * speed * strength) })
	end
end

-- A small jump.
function CardMotion.hop(art: Art, strength: number)
	if not CardMotion.calm() then
		Spring.impulse(art.Image, 3.6, 0.38, { Position = UDim2.fromScale(0, -4.2 * strength), Size = UDim2.fromScale(-1.6 * strength, 2.6 * strength) })
	end
end

-- Every few seconds the cards you can use call for a tap, one after the other. True in the frame card
-- number `turn` calls; `before` and `now` are the menu's clock last frame and this one.
function CardMotion.calls(before: number, now: number, turn: number): boolean
	local at = turn * 0.13
	return (before - at) // CALL_EVERY ~= (now - at) // CALL_EVERY
end

---------------------------------------------------------------------------------------------
-- Arriving. A card fills its slot (CENTER of it, full size), so nothing else has to know.
---------------------------------------------------------------------------------------------
local deals: { [GuiObject]: number } = setmetatable({}, { __mode = "k" }) :: any

-- `card` flies into its place from `from` (offset) after `delay` seconds; hidden until its turn.
function CardMotion.deal(card: GuiObject, delay: number, from: Vector2)
	local token = (deals[card] or 0) + 1
	deals[card] = token
	local scale = Motion.scaleOf(card)
	Spring.stop(card)
	if scale then
		Spring.stop(scale)
	end
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	if CardMotion.calm() or not scale then
		card.Position = CENTER
		card.Rotation = 0
		card.Visible = true
		if scale then
			scale.Scale = 1
		end
		return
	end
	card.Visible = false
	local function go()
		if deals[card] ~= token then
			return
		end
		card.Visible = true
		card.Position = CENTER + UDim2.fromOffset(from.X, from.Y)
		card.Rotation = if from.X == 0 then math.random(-5, 5) else math.sign(from.X) * 6
		scale.Scale = 0.7
		Spring.target(card, 3.2, 0.62, { Position = CENTER, Rotation = 0 })
		Spring.target(scale, 3.4, 0.5, { Scale = 1 })
	end
	if delay > 0 then
		task.delay(delay, go)
	else
		go()
	end
end

---------------------------------------------------------------------------------------------
-- Particles.
---------------------------------------------------------------------------------------------
type Piece = { Gui: GuiObject, Age: number, Life: number, Step: (number) -> (), Done: (() -> ())? }
local pieces: { Piece } = {}
local loop: RBXScriptConnection? = nil

local function moveAll(dt: number)
	for index = #pieces, 1, -1 do
		local piece = pieces[index]
		piece.Age += dt
		local gone = not piece.Gui.Parent
		if piece.Age >= piece.Life or gone then
			table.remove(pieces, index)
			piece.Gui:Destroy()
			if piece.Done and not gone then
				piece.Done()
			end
		elseif piece.Age >= 0 then
			piece.Gui.Visible = true
			piece.Step(piece.Age / piece.Life)
		end
	end
	if #pieces == 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- Runs `step(0..1)` on `gui` for `life` seconds after `delay`, then destroys it and calls `done`.
local function run(gui: GuiObject, life: number, delay: number, step: (number) -> (), done: (() -> ())?)
	gui.Visible = false
	table.insert(pieces, { Gui = gui, Age = -delay, Life = life, Step = step, Done = done })
	if not loop then
		loop = RunService.RenderStepped:Connect(moveAll)
	end
end

-- Where the middle of `gui` is on `layer`, in the layer's own offset units (a menu is scaled).
-- `width`: the layer's width in those units.
function CardMotion.pointOn(layer: GuiObject, gui: GuiObject, width: number): Vector2?
	if layer.AbsoluteSize.X <= 0 or width <= 0 then
		return nil
	end
	local perUnit = layer.AbsoluteSize.X / width
	return (gui.AbsolutePosition + gui.AbsoluteSize / 2 - layer.AbsolutePosition) / perUnit
end

local function picture(layer: Instance, image: string, color: Color3, size: number): ImageLabel
	return UIKit.create("ImageLabel", {
		Name = "Spark",
		Image = image,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		ZIndex = 50,
		Parent = layer,
	})
end

-- Stars shoot out of `at` and fall.
function CardMotion.burst(layer: Instance, at: Vector2, count: number, reach: number, size: number, color: Color3)
	local shown = math.min(CardMotion.pieces(count), MAX_PIECES - #pieces)
	for index = 1, shown do
		local spark = picture(layer, UIKit.Images.Star, color, size)
		local angle = (index + math.random() * 0.7) / shown * math.pi * 2
		local far = reach * (0.65 + math.random() * 0.6)
		local toward = Vector2.new(math.cos(angle), math.sin(angle)) * far
		local turn = math.random(-220, 220)
		run(spark, 0.45 + math.random() * 0.25, 0, function(t: number)
			local out = 1 - (1 - t) ^ 3
			local small = size * (1 - t * t)
			spark.Position = UDim2.fromOffset(at.X + toward.X * out, at.Y + toward.Y * out + reach * 0.55 * t * t)
			spark.Size = UDim2.fromOffset(small, small)
			spark.Rotation = turn * out
		end)
	end
end

-- One star that blinks up at `at` and is gone.
function CardMotion.twinkle(layer: Instance, at: Vector2, size: number, color: Color3)
	if CardMotion.calm() or #pieces >= MAX_PIECES then
		return
	end
	local star = picture(layer, UIKit.Images.Star, color, 0)
	star.Position = UDim2.fromOffset(at.X, at.Y)
	run(star, 0.6, 0, function(t: number)
		local now = size * math.sin(math.pi * t)
		star.Size = UDim2.fromOffset(now, now)
		star.Rotation = 90 * t
	end)
end

-- A ring that opens and thins out.
function CardMotion.ring(layer: Instance, at: Vector2, size: number, color: Color3, thickness: number?)
	if CardMotion.calm() or #pieces >= MAX_PIECES then
		return
	end
	local thick = thickness or 7
	local stroke = UIKit.create("UIStroke", { Color = color, Thickness = thick })
	local ring = UIKit.create("Frame", {
		Name = "Ring",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		ZIndex = 49,
		Parent = layer,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke })
	run(ring, 0.38, 0, function(t: number)
		local out = 1 - (1 - t) ^ 3
		local now = size * (0.25 + 0.75 * out)
		ring.Size = UDim2.fromOffset(now, now)
		stroke.Thickness = thick * (1 - t)
		stroke.Transparency = t * t
	end)
end

-- `count` copies of `image` swoop from `from` to `to` one after another; `landed(index)` as each arrives.
function CardMotion.fly(layer: Instance, from: Vector2, to: Vector2, count: number, size: number, image: string, landed: (number) -> ())
	local shown = math.min(CardMotion.pieces(count), MAX_PIECES - #pieces)
	if shown <= 0 then
		landed(1)
		return
	end
	local across = to - from
	local side = Vector2.new(-across.Y, across.X)
	for index = 1, shown do
		local mote = picture(layer, image, Color3.new(1, 1, 1), size)
		-- Each on its own bow, left and right of the straight line.
		local bend = from:Lerp(to, 0.35) + side * ((if index % 2 == 0 then 1 else -1) * (0.12 + math.random() * 0.22))
		run(mote, 0.2 + math.random() * 0.03, (index - 1) * 0.035, function(t: number)
			local eased = t * t * (1.6 - 0.6 * t)
			local at = from:Lerp(bend, eased):Lerp(bend:Lerp(to, eased), eased)
			local now = size * (1 - 0.45 * eased)
			mote.Position = UDim2.fromOffset(at.X, at.Y)
			mote.Size = UDim2.fromOffset(now, now)
		end, function()
			landed(index)
		end)
	end
end

return CardMotion
