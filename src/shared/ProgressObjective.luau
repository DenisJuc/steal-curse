-- The single next-goal line on the HUD, from authoritative economy / Codex facts: Rebirth ready,
-- upgrades to buy, saving for Rebirth, filling the Index, or keep sealing.
-- Pure: Lune + server mirror. No fake quests or timers.

local ProgressObjective = {}

export type Objective = {
	Id: string,
	Kind: string,
	Text: string,
	Detail: string?,
	RelicId: string?,
}

export type Input = {
	CE: number?,
	RebirthCost: number?,
	Rebirths: number?,
	-- Pedestal income CE/sec (honest ETA toward Rebirth).
	IncomePerSec: number?,
	-- 0 = no affordable skill/pedestal shop buys left (upgrades exhausted).
	AffordableShopBuys: number?,
	DiscoveredCount: number?,
	CodexTotal: number?,
}

function ProgressObjective.pick(input: Input): Objective?
	-- Rebirth ready
	if type(input.CE) == "number" and type(input.RebirthCost) == "number" and input.CE + 1e-9 >= input.RebirthCost then
		local n = (input.Rebirths or 0) + 1
		return {
			Id = "Rebirth",
			Kind = "Rebirth",
			Text = `Rebirth {n} ready — permanent income & luck`,
			Detail = "Open Rebirth. Keep sealing after — rarer curses pay more on pedestals.",
		}
	end

	-- Shop still has affordable buys
	if type(input.AffordableShopBuys) == "number" and input.AffordableShopBuys > 0 then
		return {
			Id = "Upgrades",
			Kind = "Upgrade",
			Text = "Buy Luck & pedestal upgrades",
			Detail = "Spend Cursed Energy on Core Luck and pedestals — then seal again.",
		}
	end

	-- Saving toward Rebirth (CE shop quiet)
	if type(input.CE) == "number" and type(input.RebirthCost) == "number" then
		local frac = input.CE / math.max(1, input.RebirthCost)
		if frac >= 0.15 then
			local need = math.max(0, input.RebirthCost - input.CE)
			local rate = if type(input.IncomePerSec) == "number" then input.IncomePerSec else 0
			local eta = if rate > 1e-9 then need / rate else math.huge
			local etaText = if eta == math.huge then "…" else `{math.max(1, math.ceil(eta / 60))}m`
			return {
				Id = "RebirthSave",
				Kind = "RebirthSave",
				Text = `Save for Rebirth ({string.format("%.0f", frac * 100)}%)`,
				Detail = `~{etaText} at current income · Keep sealing and equipping stronger finds.`,
			}
		end
	end

	local discovered = input.DiscoveredCount or 0
	local total = input.CodexTotal or 0
	if total > 0 and discovered < total then
		return {
			Id = "Index",
			Kind = "Scan",
			Text = `Seal curses — Index {discovered}/{total}`,
			Detail = "Equip strong finds on pedestals. Rarer seals boost income; Luck improves odds.",
		}
	end

	return {
		Id = "Seal",
		Kind = "Scan",
		Text = "Keep sealing — chase rarer curses",
		Detail = "Equip better relics. Buy Luck when you can. Rebirth when it becomes the goal.",
	}
end

return ProgressObjective
