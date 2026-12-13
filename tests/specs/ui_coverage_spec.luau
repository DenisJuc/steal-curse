-- Full-screen layers on phones (Dec 13, Denis: "the spirit sight doesn't cover the full screen on
-- mobile, it's the same issue as the intro, make sure these bugs don't happen again").
-- A ScreenGui made the usual way stops at Roblox's safe area, which on a phone leaves a strip on
-- both sides: a dim, flash or veil on it never reaches the edges. New screens therefore come from
-- UIKit.overlayGui (whole window), and layers on the HUD screen use UIKit.coverWindow. Only the
-- files below may make a ScreenGui themselves, each for a reason. In Studio, UIKit.watchCoverage
-- also warns at run time about any painted full-screen layer that stops short.

local fs = require("@lune/fs")
local expect = require("../lib/expect")

local ROOTS = { "src/client", "src/first" }

-- File -> why it makes its own ScreenGui.
local ALLOWED = {
	["src/client/UI/UIKit.luau"] = "the helpers themselves and the safe-area probe",
	["src/client/Main.client.luau"] = "the HUD screen: buttons stay in the safe area, its full-screen layers use coverWindow",
	["src/client/UI/HuntHUD.luau"] = "the bind bar and hint: controls that stay in the safe area",
	["src/client/Intro/IntroController.luau"] = "Skip and captions stay in the safe area; its black layers bleed past it",
}

-- A file that cannot load UIKit (ReplicatedFirst) may make its own full-window screen, with the
-- same settings as UIKit.overlayGui.
local function setsWholeWindow(source: string): boolean
	return string.find(source, "ScreenInsets%s*=%s*Enum%.ScreenInsets%.None") ~= nil
		and string.find(source, "ClipToDeviceSafeArea%s*=%s*false") ~= nil
end

local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			walk(path, out)
		elseif string.match(name, "%.luau?$") then
			table.insert(out, path)
		end
	end
	return out
end

local function sources(): { string }
	local out = {}
	for _, root in ROOTS do
		walk(root, out)
	end
	return out
end

local function offenders(pattern: string): { string }
	local found = {}
	for _, path in sources() do
		local source = fs.readFile(path)
		if ALLOWED[path] or setsWholeWindow(source) then
			continue
		end
		local line = 0
		for text in string.gmatch(source .. "\n", "([^\n]*)\n") do
			line += 1
			if not string.match(text, "^%s*%-%-") and string.find(text, pattern) then
				table.insert(found, `{path}:{line}`)
			end
		end
	end
	return found
end

return {
	{
		Name = "client ScreenGuis come from UIKit.overlayGui (whole window) or an allowed file",
		Run = function()
			local found = offenders('new%("ScreenGui"%)')
			for _, pattern in { 'create%("ScreenGui"', 'make%("ScreenGui"' } do
				for _, hit in offenders(pattern) do
					table.insert(found, hit)
				end
			end
			expect.equal(#found, 0, `make full-screen layers with UIKit.overlayGui or UIKit.coverWindow: {table.concat(found, ", ")}`)
		end,
	},
	{
		Name = "no IgnoreGuiInset outside the allowed files (it alone leaves side strips on phones)",
		Run = function()
			local found = offenders("IgnoreGuiInset%s*=")
			expect.equal(#found, 0, `use UIKit.overlayGui instead: {table.concat(found, ", ")}`)
		end,
	},
	{
		Name = "full-screen dims, flashes and backdrops on a screen go through UIKit.coverWindow",
		Run = function()
			-- A layer named like a dim/flash/wash/veil/backdrop/cut with a 1x1 scale size.
			local found = {}
			for _, path in sources() do
				local source = fs.readFile(path)
				-- Layers on a whole-window screen are fine as they are.
				if string.find(source, "overlayGui%(") then
					continue
				end
				local init = 1
				while true do
					local start, finish, name, body = string.find(source, 'Name = "([%w]+)",(.-)\n%s*}%)', init)
					if not start then
						break
					end
					init = finish + 1
					-- Wrapped as coverWindow(UIKit.create("Frame", { Name = ... })): fine.
					local before = string.sub(source, math.max(1, start - 80), start)
					if string.find(before, "coverWindow%(") then
						continue
					end
					local kind = string.match(name, "(Dim)$")
						or string.match(name, "(Flash)$")
						or string.match(name, "(Wash)$")
						or string.match(name, "(Veil)$")
						or string.match(name, "(Backdrop)$")
						or string.match(name, "(Cut)$")
					if kind and string.find(body, "fromScale%(1, 1%)") then
						table.insert(found, `{path}: {name}`)
					end
				end
			end
			expect.equal(#found, 0, `wrap these in UIKit.coverWindow: {table.concat(found, ", ")}`)
		end,
	},
}
