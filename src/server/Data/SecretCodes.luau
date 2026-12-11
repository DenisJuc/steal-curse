-- Codes that must not reach clients (shared Config replicates to everyone). Same format as
-- Config.Codes; CodeService checks both, TitleService lists their titles once earned.

return {
	-- Dec 10: Denis's tester friends get the "Tester" title (cosmetic only for now; titles carry no
	-- stats). Hidden in the Wardrobe until earned. Share it with testers only.
	-- LAUNCH TODO (Denis, Dec 10): give Tester holders a generous permanent luck buff when the game
	-- drops (needs Denis's OK on the size; titles have no buff hook yet, so it needs one, e.g. in
	-- MultiplierService reading data.ItemRewards.Title_Tester).
	SHRINETESTER = { Title = "Tester" },

	-- Dec 11 tester grant codes (Denis's friends, the 2nd playtest). Only while
	-- Config.TesterGrants.Enabled; turn that OFF for the public launch (tests/specs/rebirth_spec.luau
	-- guards it). Pass codes work once per player and are saved; product codes can be used again.
	-- The Q7R prefix keeps them from being guessed.
	Q7RALLPASSES = {
		Passes = { "AutoEquip", "DoubleLuck", "FasterSeal", "MoreIncome", "StarterPack", "GoldenPedestal" },
	},
	Q7RAUTOEQUIP = { Passes = { "AutoEquip" }, Label = "Auto Equip" },
	Q7RDOUBLELUCK = { Passes = { "DoubleLuck" }, Label = "x2 Luck" },
	Q7RFASTERSEAL = { Passes = { "FasterSeal" }, Label = "Faster Seal" },
	Q7RMOREINCOME = { Passes = { "MoreIncome" }, Label = "More Income" },
	Q7RSTARTERPACK = { Passes = { "StarterPack" }, Label = "Starter Pack" },
	Q7RGOLDENPEDESTAL = { Passes = { "GoldenPedestal" }, Label = "Golden Pedestal" },
	Q7RLUCKPOTION = { Product = "LuckPotion", Label = "Luck Potion" },
	Q7RPOTIONBUNDLE = { Product = "PotionBundle", Label = "Potion Bundle" },
	Q7RSERVERLUCK = { Product = "ServerLuck", Label = "Server Luck" },
	Q7RBLOODMOON = { Product = "EventBloodMoon", Label = "Blood Moon" },
	Q7RSPIRITSTORM = { Product = "EventSpiritStorm", Label = "Spirit Storm" },
	Q7RSTARFALL = { Product = "EventStarFall", Label = "Star Fall" },
}
