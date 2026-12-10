-- Codes that must not reach clients (shared Config replicates to everyone). Same format as
-- Config.Codes; CodeService checks both, TitleService lists their titles once earned.

return {
	-- Dec 10: Denis's tester friends get the "Tester" title (cosmetic only for now; titles carry no
	-- stats). Hidden in the Wardrobe until earned. Share it with testers only.
	-- LAUNCH TODO (Denis, Dec 10): give Tester holders a generous permanent luck buff when the game
	-- drops (needs Denis's OK on the size; titles have no buff hook yet, so it needs one, e.g. in
	-- MultiplierService reading data.ItemRewards.Title_Tester).
	SHRINETESTER = { Title = "Tester" },
}
