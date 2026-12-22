local OutfitTiers = dofile("scripts/mods/BetterBots/outfit_tiers.lua")

-- Every class a built-in template uses, so no class ships without tier outfits.
local ARCHETYPES = {}
do
	local templates = dofile("scripts/mods/BetterBots/bot_profile_templates.lua").load(function(filename)
		return dofile("scripts/mods/BetterBots/" .. filename .. ".lua")
	end)
	local seen = {}
	for _, template in pairs(templates.DEFAULT_PROFILE_TEMPLATES) do
		if not seen[template.archetype] then
			seen[template.archetype] = true
			ARCHETYPES[#ARCHETYPES + 1] = template.archetype
		end
	end
	table.sort(ARCHETYPES)
end

describe("outfit_tiers", function()
	describe("tier_for_level", function()
		it("maps the tier boundaries", function()
			assert.equals("starter", OutfitTiers.tier_for_level(1))
			assert.equals("starter", OutfitTiers.tier_for_level(10))
			assert.equals("mid", OutfitTiers.tier_for_level(11))
			assert.equals("mid", OutfitTiers.tier_for_level(24))
			assert.equals("endgame", OutfitTiers.tier_for_level(25))
			assert.equals("endgame", OutfitTiers.tier_for_level(30))
		end)

		it("treats a missing level as endgame", function()
			assert.equals("endgame", OutfitTiers.tier_for_level(nil))
		end)
	end)

	describe("overrides_for", function()
		it("returns nil for the endgame tier so the template look stays", function()
			assert.is_nil(OutfitTiers.overrides_for("veteran", "male", "endgame"))
		end)

		it("returns nil for nil or unknown archetypes", function()
			assert.is_nil(OutfitTiers.overrides_for(nil, "male", "starter"))
			assert.is_nil(OutfitTiers.overrides_for("no_such_class", "male", "starter"))
		end)

		it("covers starter and mid gear for every shipped archetype", function()
			for _, archetype in ipairs(ARCHETYPES) do
				for _, tier in ipairs({ "starter", "mid" }) do
					local overrides = OutfitTiers.overrides_for(archetype, "male", tier)
					assert.is_string(overrides.slot_gear_head, archetype)
					assert.is_string(overrides.slot_gear_upperbody, archetype)
					assert.is_string(overrides.slot_gear_lowerbody, archetype)
				end
			end
		end)

		it("never returns body slots", function()
			for _, archetype in ipairs(ARCHETYPES) do
				for _, tier in ipairs({ "starter", "mid" }) do
					local overrides = OutfitTiers.overrides_for(archetype, "female", tier)
					for slot_name in pairs(overrides) do
						assert.is_nil(string.find(slot_name, "^slot_body_"), archetype .. " " .. slot_name)
						assert.is_truthy(string.find(slot_name, "^slot_gear_"), archetype .. " " .. slot_name)
					end
				end
			end
		end)

		it("gives ogryn breed gear only to ogryn", function()
			for _, archetype in ipairs(ARCHETYPES) do
				for _, tier in ipairs({ "starter", "mid" }) do
					local overrides = OutfitTiers.overrides_for(archetype, "male", tier)
					for slot_name, item_id in pairs(overrides) do
						local is_ogryn_item = string.find(item_id, "/player/ogryn/", 1, true) ~= nil
						if archetype ~= "ogryn" then
							assert.is_false(is_ogryn_item, archetype .. " " .. slot_name)
						end
					end
				end
			end
		end)

		it("returns a fresh copy the caller may mutate", function()
			local first = OutfitTiers.overrides_for("zealot", "female", "starter")
			local original_upperbody = first.slot_gear_upperbody
			first.slot_gear_upperbody = "mutated"
			first.slot_body_torso = "mutated"

			local second = OutfitTiers.overrides_for("zealot", "female", "starter")
			assert.are_not.equal(first, second)
			assert.equals(original_upperbody, second.slot_gear_upperbody)
			assert.is_nil(second.slot_body_torso)
			assert.equals(original_upperbody, OutfitTiers.TIERS.zealot.starter.default.slot_gear_upperbody)
		end)

		it("serves both genders and falls back to the shared outfit for nil gender", function()
			local male = OutfitTiers.overrides_for("broker", "male", "starter")
			local female = OutfitTiers.overrides_for("broker", "female", "starter")
			local unknown = OutfitTiers.overrides_for("broker", nil, "starter")
			assert.same(male, female)
			assert.same(male, unknown)
		end)

		it("prefers a gender-specific entry over the default", function()
			local mid = OutfitTiers.TIERS.psyker.mid
			mid.female = { slot_gear_head = "female_head" }
			local ok, err = pcall(function()
				local female = OutfitTiers.overrides_for("psyker", "female", "mid")
				local male = OutfitTiers.overrides_for("psyker", "male", "mid")
				assert.same({ slot_gear_head = "female_head" }, female)
				assert.equals(mid.default.slot_gear_head, male.slot_gear_head)
			end)
			mid.female = nil
			assert(ok, err)
		end)
	end)

	describe("body_overrides_for", function()
		local HUMAN = "content/items/characters/player/human/"

		it("returns nil for endgame, unknown tiers and unknown archetypes", function()
			assert.is_nil(OutfitTiers.body_overrides_for("veteran", "male", "endgame"))
			assert.is_nil(OutfitTiers.body_overrides_for("veteran", "male", nil))
			assert.is_nil(OutfitTiers.body_overrides_for(nil, "male", "starter"))
			assert.is_nil(OutfitTiers.body_overrides_for("no_such_class", "male", "mid"))
		end)

		it("leaves the Sister body to the template, since her tier gear hides arms and legs", function()
			assert.is_string(OutfitTiers.overrides_for("dauntless", "female", "starter").slot_gear_upperbody)
			assert.is_nil(OutfitTiers.body_overrides_for("dauntless", "female", "starter"))
		end)

		it("pairs human tier gear with gendered arms and empty legs", function()
			for _, archetype in ipairs({ "veteran", "zealot", "psyker", "adamant", "broker" }) do
				for _, tier in ipairs({ "starter", "mid" }) do
					assert.same({
						slot_body_arms = HUMAN .. "attachment_base/male_arms",
						slot_body_legs = HUMAN .. "gear_legs/empty_legs",
					}, OutfitTiers.body_overrides_for(archetype, "male", tier))
					assert.same({
						slot_body_arms = HUMAN .. "attachment_base/female_arms",
						slot_body_legs = HUMAN .. "gear_legs/empty_legs",
					}, OutfitTiers.body_overrides_for(archetype, "female", tier))
				end
			end
		end)

		it("leaves arms to the template when the gender is unknown", function()
			assert.same(
				{ slot_body_legs = HUMAN .. "gear_legs/empty_legs" },
				OutfitTiers.body_overrides_for("veteran", nil, "starter")
			)
			assert.is_nil(OutfitTiers.body_overrides_for("cryptic", nil, "starter"))
		end)

		it("uses breed-specific body parts for ogryn and cryptic", function()
			assert.same({
				slot_body_arms = "content/items/characters/player/ogryn/attachment_base/male_arms",
				slot_body_legs = HUMAN .. "gear_legs/empty_legs",
			}, OutfitTiers.body_overrides_for("ogryn", "male", "mid"))
			assert.same({
				slot_body_arms = HUMAN .. "cryptic_base_arms/base_arms_01",
				slot_body_legs = HUMAN .. "cryptic_base_legs/base_legs_01",
			}, OutfitTiers.body_overrides_for("cryptic", "male", "starter"))
		end)

		it("returns only body slots", function()
			for _, archetype in ipairs(ARCHETYPES) do
				local body = OutfitTiers.body_overrides_for(archetype, "male", "starter")
				for slot_name in pairs(body or {}) do
					assert.is_truthy(string.find(slot_name, "^slot_body_"), archetype .. " " .. slot_name)
				end
			end
		end)

		it("returns a fresh copy the caller may mutate", function()
			local first = OutfitTiers.body_overrides_for("zealot", "female", "starter")
			first.slot_body_arms = "mutated"
			first.slot_body_legs = "mutated"

			local second = OutfitTiers.body_overrides_for("zealot", "female", "starter")
			assert.equals(HUMAN .. "attachment_base/female_arms", second.slot_body_arms)
			assert.equals(HUMAN .. "gear_legs/empty_legs", second.slot_body_legs)
			assert.equals(HUMAN .. "gear_legs/empty_legs", OutfitTiers.BODY.zealot.default.slot_body_legs)
			assert.equals(HUMAN .. "attachment_base/female_arms", OutfitTiers.BODY.zealot.female.slot_body_arms)
		end)
	end)
end)
