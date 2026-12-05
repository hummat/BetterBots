-- Dev preview for the skill report: renders a synthetic history and writes it
-- to /tmp so the HTML can be inspected in a browser outside the game.
-- Usage (repo root): lua scripts/render_skill_report.lua [record_count] [out_path]
local SkillReport = dofile("scripts/mods/BetterBots/skill_report.lua")

local count = tonumber(arg and arg[1]) or 40
local out_path = arg and arg[2] or "/tmp/bb-skill-report.html"

-- Deterministic LCG so the preview is stable between runs.
local seed = 12345
local function rand()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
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
end

local html = SkillReport.render(records, { generated_at = records[#records] and records[#records].ended_at or start_t })
local file = assert(io.open(out_path, "w"))
file:write(html)
file:close()
print(string.format("wrote %s (%d records, %d bytes)", out_path, #records, #html))
