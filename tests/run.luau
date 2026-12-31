-- Headless test runner. Run from the repo root: lune run tests/run

local process = require("@lune/process")

local suites = {
	{ Name = "config", Tests = require("./specs/config_spec") },
	{ Name = "rollmath", Tests = require("./specs/rollmath_spec") },
	{ Name = "format", Tests = require("./specs/format_spec") },
	{ Name = "income_window", Tests = require("./specs/income_window_spec") },
	{ Name = "hunt", Tests = require("./specs/hunt_spec") },
	{ Name = "codex_fill", Tests = require("./specs/codex_fill_spec") },
	{ Name = "beginner luck", Tests = require("./specs/beginner_luck_spec") },
	{ Name = "first_upgrade", Tests = require("./specs/first_upgrade_spec") },
	{ Name = "pending_buys", Tests = require("./specs/pending_buys_spec") },
	{ Name = "codex_pages", Tests = require("./specs/codex_pages_spec") },
	{ Name = "best_find", Tests = require("./specs/best_find_spec") },
	{ Name = "collection_goals", Tests = require("./specs/collection_goals_spec") },
	{ Name = "relicvfx", Tests = require("./specs/relicvfx_spec") },
	{ Name = "model_review", Tests = require("./specs/model_review_spec") },
	{ Name = "relic_vfx_picks", Tests = require("./specs/relic_vfx_picks_spec") },
	{ Name = "distribution", Tests = require("./specs/distribution_spec") },
	{ Name = "luck_odds", Tests = require("./specs/luck_odds_spec") },
	{ Name = "data", Tests = require("./specs/data_spec") },
	{ Name = "login_calendar", Tests = require("./specs/login_calendar_spec") },
	{ Name = "gift_rewards", Tests = require("./specs/gift_rewards_spec") },
	{ Name = "rarewait", Tests = require("./specs/rarewait_spec") },
	{ Name = "economy", Tests = require("./specs/economy_spec") },
	{ Name = "income", Tests = require("./specs/income_spec") },
	{ Name = "rebirth", Tests = require("./specs/rebirth_spec") },
	{ Name = "autosell", Tests = require("./specs/autosell_spec") },
	{ Name = "size", Tests = require("./specs/size_spec") },
	{ Name = "collection", Tests = require("./specs/collection_spec") },
	{ Name = "progress_objective", Tests = require("./specs/progress_objective_spec") },
	{ Name = "reward_presentation", Tests = require("./specs/reward_presentation_spec") },
	{ Name = "balance_trials", Tests = require("./specs/balance_trials_spec") },
	{ Name = "playtest_analytics", Tests = require("./specs/playtest_analytics_spec") },
	{ Name = "softcap_rarity", Tests = require("./specs/softcap_rarity_spec") },
	{ Name = "codex", Tests = require("./specs/codex_spec") },
	{ Name = "presentation", Tests = require("./specs/presentation_spec") },
	{ Name = "settings", Tests = require("./specs/settings_spec") },
	{ Name = "afk", Tests = require("./specs/afk_spec") },
	{ Name = "world", Tests = require("./specs/world_spec") },
	{ Name = "base_decor", Tests = require("./specs/base_decor_spec") },
	{ Name = "shrine_materials", Tests = require("./specs/shrine_materials_spec") },
	{ Name = "skills", Tests = require("./specs/skills_spec") },
	{ Name = "skill_cards", Tests = require("./specs/skill_cards_spec") },
	{ Name = "showcase", Tests = require("./specs/showcase_spec") },
	{ Name = "models", Tests = require("./specs/models_spec") },
	{ Name = "roll", Tests = require("./specs/roll_spec") },
	{ Name = "items", Tests = require("./specs/items_spec") },
	{ Name = "sprint", Tests = require("./specs/sprint_spec") },
	{ Name = "terrain", Tests = require("./specs/terrain_spec") },
	{ Name = "streak", Tests = require("./specs/streak_spec") },
	{ Name = "spirit_types", Tests = require("./specs/spirit_types_spec") },
	{ Name = "spirit_flee", Tests = require("./specs/spirit_flee_spec") },
	{ Name = "zoneevents", Tests = require("./specs/zoneevents_spec") },
	{ Name = "offerings", Tests = require("./specs/offerings_spec") },
	{ Name = "mastery", Tests = require("./specs/mastery_spec") },
	{ Name = "feats", Tests = require("./specs/feats_spec") },
	{ Name = "cosmetic_perks", Tests = require("./specs/cosmetic_perks_spec") },
	{ Name = "curse", Tests = require("./specs/curse_spec") },
	{ Name = "bounties", Tests = require("./specs/bounties_spec") },
	{ Name = "seal_ladder", Tests = require("./specs/seal_ladder_spec") },
	{ Name = "shop", Tests = require("./specs/shop_spec") },
	{ Name = "tester_codes", Tests = require("./specs/tester_codes_spec") },
	{ Name = "receipts", Tests = require("./specs/receipts_spec") },
	{ Name = "zone_gates", Tests = require("./specs/zone_gates_spec") },
	{ Name = "badges", Tests = require("./specs/badges_spec") },
	{ Name = "ui_coverage", Tests = require("./specs/ui_coverage_spec") },
	{ Name = "launch", Tests = require("./specs/launch_spec") },
	{ Name = "social", Tests = require("./specs/social_spec") },
}

local passed, failed = 0, 0
for _, suite in suites do
	for _, test in suite.Tests do
		local ok, err = pcall(test.Run)
		if ok then
			passed += 1
			print(`  PASS  {suite.Name}: {test.Name}`)
		else
			failed += 1
			print(`  FAIL  {suite.Name}: {test.Name}\n        {err}`)
		end
	end
end

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
