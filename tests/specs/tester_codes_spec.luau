-- Tester grant codes (Dec 11): every pass and every developer product has a code, each code names
-- real passes or products, and the code keys are the upper-case form CodeService looks up.

local Config = require("../../src/shared/Config")
local SecretCodes = require("../../src/server/Data/SecretCodes")
local expect = require("../lib/expect")

return {
	{
		Name = "tester codes cover every pass and product, and name real ones",
		Run = function()
			local passCovered, productCovered = {}, {}
			for code, reward in SecretCodes :: any do
				expect.equal(code, string.upper(string.gsub(code, "%s", "")), `{code} is upper-case with no spaces`)
				expect.truthy(#code <= 32, `{code} fits the 32-character limit`)
				if reward.Passes then
					for _, name in reward.Passes do
						expect.truthy(Config.GamePasses[name] ~= nil, `{code}: {name} is a game pass`)
						passCovered[name] = true
					end
				end
				if reward.Product then
					expect.truthy(Config.DevProducts[reward.Product] ~= nil, `{code}: {reward.Product} is a product`)
					productCovered[reward.Product] = true
				end
				expect.truthy(Config.Codes[code] == nil, `{code} is not also a public code`)
			end
			for name in Config.GamePasses do
				expect.truthy(passCovered[name], `a tester code gives the {name} pass`)
			end
			for name in Config.DevProducts do
				expect.truthy(productCovered[name], `a tester code gives {name}`)
			end
		end,
	},
}
