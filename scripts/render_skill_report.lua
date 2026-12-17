-- Dev preview for the skill report: renders a synthetic history and writes it
-- to /tmp so the HTML can be inspected in a browser outside the game.
-- Usage (repo root): lua scripts/render_skill_report.lua [record_count] [out_path] [combat]
-- combat: "partial" (default; the oldest ~30% predate combat tracking), "full" or "none".
local SkillReport = dofile("scripts/mods/BetterBots/skill_report.lua")
SkillReport.init({ template = dofile("scripts/mods/BetterBots/skill_report_template.lua") })

local count = tonumber(arg and arg[1]) or 40
local out_path = arg and arg[2] or "/tmp/bb-skill-report.html"
local combat_mode = arg and arg[3] or "partial"

-- Deterministic LCG so the preview is stable between runs.
local seed = 12345
local function rand()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

-- Combat fields per the skill record schema; ratios stay nil below the
-- tracker's sample thresholds (10 shots/hits/swings, 3 timed specials).
local function add_combat(record, progress, perf)
	local minutes = record.duration_s / 60
	local shots = record.duration_s % 9 == 0 and 6 or math.floor(minutes * (10 + rand() * 18))
	local shots_hit = math.floor(shots * clamp(0.42 + progress * 0.15 + perf * 0.1 + (rand() - 0.5) * 0.12, 0.15, 0.9))
	local swings = math.floor(minutes * (7 + rand() * 7))
	local swings_hit = math.floor(swings * clamp(0.6 + perf * 0.1 + (rand() - 0.5) * 0.15, 0.3, 0.95))
	local dodges_melee = math.floor(minutes * (1.2 + progress + rand()))
	local dodges_ranged = math.floor(minutes * (0.3 + rand() * 0.5))
	local melee_share = 0.45 + rand() * 0.25
	local ranged_share = (1 - melee_share) * (0.6 + rand() * 0.3)
	local damage_taken_melee = math.floor(record.damage_taken * melee_share)
	local damage_taken_ranged = math.floor(record.damage_taken * ranged_share)
	local special_clear_n = record.duration_s % 11 == 0 and 2 or math.floor(record.kills_special * (0.6 + rand() * 0.3))

	record.shots = shots
	record.shots_hit = shots_hit
	record.shots_weakspot = math.floor(shots_hit * (0.15 + progress * 0.1 + rand() * 0.15))
	record.shots_kill = math.floor(shots_hit * 0.3)
	record.swings = swings
	record.swings_hit = swings_hit
	record.swings_weakspot = math.floor(swings_hit * (0.08 + rand() * 0.2))
	record.swings_heavy = math.floor(swings * 0.2)
	record.melee_enemies_hit = math.floor(swings_hit * (1.4 + rand()))
	record.dodges = dodges_melee + dodges_ranged
	record.dodges_melee = dodges_melee
	record.dodges_ranged = dodges_ranged
	record.blocks = math.floor(minutes * (2 + rand() * 4))
	record.toughness_breaks = math.floor(minutes * clamp(0.25 - perf * 0.2 + (rand() - 0.5) * 0.2, 0, 1))
	record.damage_taken_melee = damage_taken_melee
	record.damage_taken_ranged = damage_taken_ranged
	record.damage_taken_other = record.damage_taken - damage_taken_melee - damage_taken_ranged
	record.special_clear_n = special_clear_n
	record.ranged_accuracy = shots >= 10 and shots_hit / shots or nil
	record.ranged_weakspot_rate = shots_hit >= 10 and record.shots_weakspot / shots_hit or nil
	record.melee_hit_rate = swings >= 10 and swings_hit / swings or nil
	record.melee_weakspot_rate = swings_hit >= 10 and record.swings_weakspot / swings_hit or nil
	if special_clear_n >= 3 then
		record.special_clear_s = math.floor((5 + rand() * 12 - progress * 4 - perf * 2) * 10 + 0.5) / 10
	end
end

local MISSIONS = {
	{ "dm_forge", "Ascension Riser 31" },
	{ "km_station", "Chasm Station HL-16-11" },
	{ "lm_cooling", "Refinery Delta-17" },
	{ "cm_habs", "Hab Dreyko" },
	{ "fm_cargo", "Smelter Complex HL-17-36" },
	{ "dm_rise", nil },
	{ "hm_strain", "Magistrati Oubliette TM8-707" },
}

local records = {}
local start_t = 1762000000
for i = 1, count do
	local progress = (i - 1) / math.max(count - 1, 1)
	local level = math.min(30, math.floor(18 + progress * 16))
	local prior = clamp(level / 30, 0, 1)
	local challenge = clamp(math.floor(3 + progress * 2.2 + (rand() - 0.5) * 1.4 + 0.5), 1, 5)
	local mission = MISSIONS[1 + math.floor(rand() * #MISSIONS)]
	local skill = -0.4 + progress * 0.45 + (rand() - 0.5) * 0.5 - (challenge - 3) * 0.12
	local perf = clamp(skill, -1, 1)
	local score_start = prior -- the score resets to the level prior at mission start
	local score_end = clamp(prior + 0.35 * perf, 0, 1)
	local roll = rand()
	local result = roll < 0.08 and "unknown" or ((perf + rand() * 0.6 > -0.15) and "won" or "lost")
	local duration_s = math.floor(result == "unknown" and (240 + rand() * 400) or (900 + rand() * 900))
	local team_kills = math.floor(duration_s / 60 * (28 + challenge * 6) * (0.8 + rand() * 0.4))
	local share = clamp(0.25 + perf * 0.12 + (rand() - 0.5) * 0.08, 0.05, 0.6)
	local kills = math.floor(team_kills * share)
	local downs = clamp(math.floor((0.4 - perf) * 2.2 * rand() + (challenge - 3) * 0.4), 0, 6)
	local deaths = downs > 2 and math.floor(rand() * 2) or 0
	local mode = i <= 14 and "off" or (i <= 28 and "match" or "compensate")

	local samples = nil
	if i > count - 50 then
		samples = {}
		local s = score_start
		local steps = math.min(60, math.floor(duration_s / 20))
		for step = 0, steps do
			local t = math.floor(step * duration_s / steps)
			local target = score_end + math.sin(step / 5 + i) * 0.04
			if step > steps * 0.55 and step < steps * 0.65 then
				target = target - 0.12 -- a rough fight mid-mission
			end
			s = s + (target - s) * 0.18
			samples[#samples + 1] = { t, math.floor(clamp(s, 0, 1) * 1000 + 0.5) / 1000 }
		end
		samples[#samples][2] = math.floor(score_end * 1000 + 0.5) / 1000
	end

	records[i] = {
		v = 1,
		ended_at = start_t + i * 51840 + math.floor(rand() * 7200),
		mission = mission[1],
		mission_label = mission[2],
		challenge = challenge,
		resistance = challenge,
		circumstance = rand() < 0.2 and "hunting_grounds" or "default",
		result = result,
		duration_s = duration_s,
		archetype = "veteran",
		level = level,
		mode = mode,
		prior = prior,
		score_start = score_start,
		score_end = score_end,
		score_mean = (score_start + score_end) / 2,
		score_min = clamp(math.min(score_start, score_end) - 0.03 - rand() * 0.08, 0, 1),
		score_max = clamp(math.max(score_start, score_end) + rand() * 0.04, 0, 1),
		perf_mean = perf,
		factor_mean = mode == "off" and 1 or 0.9,
		damage_taken = math.floor(duration_s / 60 * (45 - perf * 30 + challenge * 6) * (0.7 + rand() * 0.6)),
		knockdowns = downs,
		deaths = deaths,
		kills = kills,
		kills_elite = math.floor(kills * (0.06 + rand() * 0.05)),
		kills_special = math.floor(kills * (0.03 + rand() * 0.03)),
		kills_monster = rand() < 0.3 and 1 or 0,
		team_kills = team_kills,
		kill_share = (i % 13 == 0) and nil or share,
		revives = math.floor(rand() * 3),
		damage_dealt = (i % 7 == 0) and nil or kills * 240,
		samples = samples,
	}
	local has_combat = combat_mode == "full" or (combat_mode == "partial" and i > math.floor(count * 0.3))
	if has_combat then
		add_combat(records[i], progress, perf)
	end
end

local html = SkillReport.render(records, { generated_at = records[#records] and records[#records].ended_at or start_t })
local file = assert(io.open(out_path, "w"))
file:write(html)
file:close()
print(string.format("wrote %s (%d records, %d bytes)", out_path, #records, #html))
