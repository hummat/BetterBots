-- player_adaptation.lua — reads the local human's progression and gear so BetterBots
-- profile bots can scale with the player (#122): level and talent points, weapon power,
-- blessing/perk count and rank, curio traits and perks. Also prunes a template's talent
-- build to a smaller point budget while keeping it valid in the tree.
-- Leaf module: no BetterBots deps, no hooks. bot_profiles.lua drives it.

local M = {}

M.WEAPON_SLOTS = { "slot_primary", "slot_secondary" }
M.ATTACHMENT_SLOTS = { "slot_attachment_1", "slot_attachment_2", "slot_attachment_3" }
M.MAX_WEAPON_POWER = 500

-- Node types kept while their path from the start node still fits the budget:
-- combat ability, blitz (`tactical`) and aura (talent_builder_view/layouts/*_tree.lua).
M.PROTECTED_NODE_TYPES = { ability = true, tactical = true, aura = true }

-- Items.expertise_level (utilities/items.lua:700, expertise_multiplier = 10 at :14):
--   power = max(0, floor((stats_rating - 80) / 6) * 10)
-- The inverse of bot_profiles' total_stat_points = power / 10 * 6 + 80, so a bot built
-- from this power reads back the same value. Capped at the 500 Omnissiah maximum
-- (Items.max_expertise_level, items.lua:722-724).
function M.power_from_stats_rating(rating)
	if type(rating) ~= "number" then
		return nil
	end
	local power = math.floor((rating - 80) / 6) * 10
	return math.max(0, math.min(M.MAX_WEAPON_POWER, power))
end

-- The rating Items.expertise_level reads for a weapon: Items.total_stats_value sums
-- base_stats[i].value * 100 (items.lua:661-683); an item without base_stats falls back
-- to baseItemLevel (the use_base_item_level branch, items.lua:691-695).
function M.weapon_stats_rating(item)
	if type(item) ~= "table" then
		return nil
	end
	local base_stats = item.base_stats
	if type(base_stats) == "table" and #base_stats > 0 then
		local total = 0
		for i = 1, #base_stats do
			total = total + (tonumber(base_stats[i].value) or 0)
		end
		return math.floor(total * 100 + 0.5)
	end
	return tonumber(item.baseItemLevel)
end

function M.weapon_power(item)
	return M.power_from_stats_rating(M.weapon_stats_rating(item))
end

-- Trait and perk entries carry their rank in `rarity` (Items.item_perk_rating and
-- item_trait_rating index RankSettings[entry.rarity], items.lua:1682-1724).
-- max_rank is nil when no entry carries a numeric rarity.
function M.entries_summary(entries)
	local count, max_rank = 0, nil
	if type(entries) == "table" then
		for i = 1, #entries do
			count = count + 1
			local rank = tonumber(entries[i].rarity)
			if rank and (not max_rank or rank > max_rank) then
				max_rank = rank
			end
		end
	end
	return { count = count, max_rank = max_rank }
end

local function _slot_summary(item, with_power)
	if type(item) ~= "table" then
		return nil
	end
	return {
		power = with_power and M.weapon_power(item) or nil,
		traits = M.entries_summary(item.traits),
		perks = M.entries_summary(item.perks),
	}
end

-- Builds the snapshot from a human profile as ProfileUtils.character_to_profile fills it:
-- current_level / talent_points from backend progression (profile_utils.lua:654-663),
-- loadout[slot] = MasterItems.get_item_instance(...) (profile_utils.lua:683-686).
-- Missing talent_points falls back to the level: FullSolo writes talentPoints = level
-- (FullSoloOffline router.lua:820-831), which is the backend's rule.
function M.snapshot_from_profile(profile)
	if type(profile) ~= "table" then
		return nil
	end
	local level = tonumber(profile.current_level)
	if not level or level < 1 then
		return nil
	end
	level = math.floor(level)

	local talent_points = tonumber(profile.talent_points)
	if not talent_points or talent_points <= 0 then
		talent_points = level
	end

	local archetype = profile.archetype
	local archetype_name = type(archetype) == "table" and archetype.name or archetype

	local slots = {}
	local loadout = type(profile.loadout) == "table" and profile.loadout or {}
	for _, slot_name in ipairs(M.WEAPON_SLOTS) do
		slots[slot_name] = _slot_summary(loadout[slot_name], true)
	end
	for _, slot_name in ipairs(M.ATTACHMENT_SLOTS) do
		slots[slot_name] = _slot_summary(loadout[slot_name], false)
	end

	return {
		level = level,
		talent_points = math.floor(talent_points),
		archetype_name = type(archetype_name) == "string" and archetype_name or nil,
		slots = slots,
	}
end

-- PlayerManager.local_player (foundation/managers/player/player_manager.lua:490) and
-- HumanPlayer.profile (managers/player/human_player.lua:127-129).
function M.snapshot()
	local player_manager = Managers and Managers.player
	local player = player_manager and player_manager:local_player(1)
	local profile = player and player:profile()
	return M.snapshot_from_profile(profile)
end

-- Target power for one bot weapon slot: the human's same slot, else the mean over the
-- human's weapons that report one, else nil (caller falls back to its own table).
function M.weapon_power_for_slot(snapshot, slot_name)
	local slots = snapshot and snapshot.slots
	if not slots then
		return nil
	end
	local own = slots[slot_name]
	if own and own.power then
		return own.power
	end
	local sum, n = 0, 0
	for _, weapon_slot in ipairs(M.WEAPON_SLOTS) do
		local summary = slots[weapon_slot]
		if summary and summary.power then
			sum = sum + summary.power
			n = n + 1
		end
	end
	if n == 0 then
		return nil
	end
	return math.floor(sum / n / 10 + 0.5) * 10
end

local function _merge_max(into, summary)
	into.count = math.max(into.count, summary.count)
	if summary.max_rank and (not into.max_rank or summary.max_rank > into.max_rank) then
		into.max_rank = summary.max_rank
	end
end

-- Trait/perk caps for one bot slot: { traits = {count, max_rank}, perks = {...} } or nil
-- (keep the template). Weapons use the human's same slot. Curios use the same attachment
-- slot, else the max over the human's curios; a human without any curio caps at zero.
function M.override_caps_for_slot(snapshot, slot_name)
	local slots = snapshot and snapshot.slots
	if not slots then
		return nil
	end
	local own = slots[slot_name]
	if own then
		return { traits = own.traits, perks = own.perks }
	end

	local is_attachment = false
	for _, attachment_slot in ipairs(M.ATTACHMENT_SLOTS) do
		if attachment_slot == slot_name then
			is_attachment = true
			break
		end
	end
	if not is_attachment then
		return nil
	end

	local caps = { traits = { count = 0 }, perks = { count = 0 } }
	for _, attachment_slot in ipairs(M.ATTACHMENT_SLOTS) do
		local summary = slots[attachment_slot]
		if summary then
			_merge_max(caps.traits, summary.traits)
			_merge_max(caps.perks, summary.perks)
		end
	end
	return caps
end

-- Keeps the first cap.count entries in template order and clamps each rarity to
-- cap.max_rank. Entries are copied; returns the new list.
function M.trim_entries(entries, cap)
	local out = {}
	if type(entries) ~= "table" then
		return out
	end
	local limit = cap and cap.count or #entries
	local max_rank = cap and cap.max_rank
	for i = 1, math.min(#entries, limit) do
		local entry = entries[i]
		local rarity = entry.rarity
		if max_rank and type(rarity) == "number" and rarity > max_rank then
			rarity = max_rank
		end
		out[i] = { id = entry.id, rarity = rarity, value = entry.value }
	end
	return out
end

local function _node_cost(node, tier)
	return (node.cost or 0) * (tonumber(tier) or 1)
end

-- Breadth-first layers from the start node through `members` (widget -> true): a member
-- joins once one parent is reached (every parent when requirements.all_parents_chosen),
-- the rule scripts/profile_talent_check.lua enforces. Returns widget -> depth.
local function _reach(by_widget, start_widget, members)
	local depth = { [start_widget] = 0 }
	local round = 0
	local progressed = true
	while progressed do
		progressed = false
		round = round + 1
		local added = {}
		for widget in pairs(members) do
			if depth[widget] == nil then
				local node = by_widget[widget]
				local parents = node.parents or {}
				local all_required = node.requirements and node.requirements.all_parents_chosen
				local ok = false
				if all_required and #parents > 0 then
					ok = true
					for _, parent in ipairs(parents) do
						if depth[parent] == nil then
							ok = false
							break
						end
					end
				else
					for _, parent in ipairs(parents) do
						if depth[parent] ~= nil then
							ok = true
							break
						end
					end
				end
				if ok then
					added[#added + 1] = widget
				end
			end
		end
		for _, widget in ipairs(added) do
			depth[widget] = round
			progressed = true
		end
	end
	return depth
end

local function _count_reached(depth, members, skip)
	local n = 0
	for widget in pairs(members) do
		if widget ~= skip and depth[widget] ~= nil then
			n = n + 1
		end
	end
	return n
end

-- Removal order: off-path picks first, then unprotected before protected, farthest from
-- the start node first, then lower on the tree (larger y), then widget name.
local function _removal_before(a, b)
	if a.unreachable ~= b.unreachable then
		return a.unreachable
	end
	if a.protected ~= b.protected then
		return not a.protected
	end
	if a.depth ~= b.depth then
		return a.depth > b.depth
	end
	if a.y ~= b.y then
		return a.y > b.y
	end
	return a.widget < b.widget
end

-- Trims `template_talents` ({ talent_name = tier }) to `budget` points of `layout`
-- (a talent_builder_view/layouts/*_tree.lua table). Only nodes of this layout are
-- pruned; other names (another tree, off-tree) pass through. A build already within
-- budget comes back unchanged. Removal only ever drops picks, so exclusive groups stay
-- as valid as the template, and each removal keeps every remaining pick reachable from
-- the start node. Deterministic.
-- Returns kept_talents, info = { kept, total, cost, budget, removed = { talent_name, ... } }.
function M.prune_talents(layout, template_talents, budget)
	local kept = {}
	for talent_name, tier in pairs(template_talents or {}) do
		kept[talent_name] = tier
	end
	local info = { kept = 0, total = 0, cost = 0, budget = budget, removed = {} }

	if type(layout) ~= "table" or type(layout.nodes) ~= "table" then
		return kept, info
	end

	local by_widget, node_by_talent = {}, {}
	local start_widget
	for _, node in ipairs(layout.nodes) do
		if node.widget_name then
			by_widget[node.widget_name] = node
			if node.type == "start" and not start_widget then
				start_widget = node.widget_name
			end
			if node.talent and not node_by_talent[node.talent] then
				node_by_talent[node.talent] = node
			end
		end
	end

	local members, talent_by_widget = {}, {}
	local cost = 0
	for talent_name, tier in pairs(kept) do
		local node = node_by_talent[talent_name]
		if node then
			members[node.widget_name] = true
			talent_by_widget[node.widget_name] = talent_name
			cost = cost + _node_cost(node, tier)
			info.total = info.total + 1
		end
	end
	info.kept = info.total

	if type(budget) ~= "number" or cost <= budget or not start_widget then
		info.cost = cost
		return kept, info
	end

	while cost > budget do
		local depth = _reach(by_widget, start_widget, members)
		local reached_count = _count_reached(depth, members, nil)
		local candidates = {}
		for widget in pairs(members) do
			if widget ~= start_widget then
				local node = by_widget[widget]
				candidates[#candidates + 1] = {
					widget = widget,
					unreachable = depth[widget] == nil,
					protected = M.PROTECTED_NODE_TYPES[node.type] == true,
					depth = depth[widget] or math.huge,
					y = tonumber(node.y) or 0,
				}
			end
		end
		table.sort(candidates, _removal_before)

		local chosen
		for _, candidate in ipairs(candidates) do
			if candidate.unreachable then
				chosen = candidate
				break
			end
			members[candidate.widget] = nil
			local after = _reach(by_widget, start_widget, members)
			members[candidate.widget] = true
			if _count_reached(after, members, candidate.widget) == reached_count - 1 then
				chosen = candidate
				break
			end
		end
		if not chosen then
			break
		end

		local widget = chosen.widget
		local talent_name = talent_by_widget[widget]
		cost = cost - _node_cost(by_widget[widget], kept[talent_name])
		members[widget] = nil
		kept[talent_name] = nil
		info.removed[#info.removed + 1] = talent_name
		info.kept = info.kept - 1
	end

	info.cost = cost
	return kept, info
end

return M
