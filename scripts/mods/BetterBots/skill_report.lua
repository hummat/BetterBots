-- Skill report (#122): renders the player's mission skill history as one
-- self-contained HTML file (inline CSS/JS/SVG, no network, no fonts) and opens
-- it in the system browser. The records are embedded as a JS literal produced
-- by the deterministic encoder below, so the file works from file:// offline.
local M = {}

local _mod
local _debug_log
local _debug_enabled
local _io -- Mods.lua.io backup
local _os -- Mods.lua.os backup
local _report_path
local _echo

local MAX_DEPTH = 32

-- `<`, `>` and `&` are escaped so no string can close the <script> element or
-- open an HTML comment; U+2028/U+2029 break JS string literals in old engines.
local STRING_ESCAPES = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
	["<"] = "\\u003c",
	[">"] = "\\u003e",
	["&"] = "\\u0026",
}

local function _escape_char(char)
	return STRING_ESCAPES[char] or string.format("\\u%04x", string.byte(char))
end

local function _encode_string(value)
	local escaped = value:gsub('[%c"\\<>&]', _escape_char)
	escaped = escaped:gsub("\226\128\168", "\\u2028")
	escaped = escaped:gsub("\226\128\169", "\\u2029")

	return '"' .. escaped .. '"'
end

local function _encode_number(value)
	if value ~= value or value == math.huge or value == -math.huge then
		return "null"
	end
	if value == math.floor(value) and math.abs(value) < 1e15 then
		return string.format("%d", value)
	end

	return string.format("%.10g", value)
end

local _encode_value

local function _encode_table(value, depth)
	if depth > MAX_DEPTH then
		return "null"
	end

	local key_count = 0
	for _ in pairs(value) do
		key_count = key_count + 1
	end

	local length = #value
	local parts = {}
	if key_count == length then
		-- Pure array (an empty table encodes as [] because every list in the
		-- record schema may be empty, while no object may).
		for i = 1, length do
			parts[i] = _encode_value(value[i], depth + 1)
		end

		return "[" .. table.concat(parts, ",") .. "]"
	end

	local keys = {}
	for key in pairs(value) do
		keys[#keys + 1] = tostring(key)
	end
	table.sort(keys)

	local lookup = {}
	for key, item in pairs(value) do
		lookup[tostring(key)] = item
	end
	for i = 1, #keys do
		local key = keys[i]
		parts[i] = _encode_string(key) .. ":" .. _encode_value(lookup[key], depth + 1)
	end

	return "{" .. table.concat(parts, ",") .. "}"
end

_encode_value = function(value, depth)
	local value_type = type(value)
	if value_type == "string" then
		return _encode_string(value)
	elseif value_type == "number" then
		return _encode_number(value)
	elseif value_type == "boolean" then
		return value and "true" or "false"
	elseif value_type == "table" then
		return _encode_table(value, depth)
	end

	return "null"
end

-- Deterministic JSON-compatible encoding (sorted object keys) that is also safe
-- to embed verbatim inside an HTML <script> element.
function M.encode(value)
	return _encode_value(value, 0)
end

local function _log(key, message, level)
	if _debug_log and _debug_enabled and _debug_enabled() then
		_debug_log(key, _os and _os.time() or 0, message, 0, level or "info")
	end
end

-- The HTML template keeps its CSS/JS lines whole; only the template is exempt
-- from the line-length check (631), the Lua code around it stays checked.
-- luacheck: push ignore 631
local HTML_HEAD = [==[<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark light">
<title>BetterBots - Player skill report</title>
<style>
:root {
	--bg: #0e0d0b;
	--panel: #171512;
	--panel-2: #1e1b17;
	--line: #2d2924;
	--grid: #26231e;
	--text: #ece5d6;
	--muted: #a79e8c;
	--faint: #7d7566;
	--accent: #d9a441;
	--won: #62c391;
	--lost: #ec6a58;
	--unknown: #9a9283;
	--k-other: #6e685d;
	--k-elite: #d9a441;
	--k-special: #5fb0de;
	--k-monster: #d277c4;
	--downs: #e5a145;
	--deaths: #ec6a58;
	--dmg: #cf8b70;
	--band: rgba(217, 164, 65, 0.16);
	--hit: #6fb6e8; --weak: #e3b35a; --dodge: #62c3a8; --block: #9aa6e6; --tough: #ec8a58;
	--dt-melee: #cf8b70; --dt-ranged: #a58bdc; --dt-other: #6e685d;
	--d1: #5d5a52; --d2: #7e7559; --d3: #a88a45; --d4: #d0772f; --d5: #e54b35;
	--font: "Segoe UI", system-ui, -apple-system, Roboto, "Helvetica Neue", Arial, sans-serif;
	--display: Bahnschrift, "DIN Alternate", "Roboto Condensed", "Arial Narrow", var(--font);
}
@media (prefers-color-scheme: light) {
	:root {
		--bg: #f3efe6; --panel: #fffdf8; --panel-2: #f7f2e7; --line: #ddd5c4; --grid: #ebe5d8;
		--text: #1f1c17; --muted: #5e574a; --faint: #6f6757; --accent: #7f5508; --dmg: #a5573f;
		--won: #1f8a57; --lost: #c23b2a; --unknown: #7a7262;
		--k-other: #b1a993; --k-elite: #c08a1e; --k-special: #2f7fb0; --k-monster: #a54a98;
		--downs: #c07a12; --deaths: #c23b2a; --band: rgba(154, 106, 16, 0.14);
		--d1: #c9c2b2; --d2: #bba779; --d3: #c39337; --d4: #d0702a; --d5: #c8361f;
		--hit: #2f7fb0; --weak: #946208; --dodge: #1d8269; --block: #4c5cb4; --tough: #c2582a;
		--dt-melee: #a5573f; --dt-ranged: #6c4fb0; --dt-other: #b1a993;
	}
}
* { box-sizing: border-box; }
html, body { margin: 0; background: var(--bg); color: var(--text); }
body { font: 14px/1.45 var(--font); font-variant-numeric: tabular-nums; }
.wrap { max-width: 1240px; margin: 0 auto; padding: 28px 24px 48px; }
header.top { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 8px 24px;
	border-bottom: 1px solid var(--line); padding-bottom: 14px; margin-bottom: 22px; }
.brand { font: 600 13px/1 var(--display); letter-spacing: .16em; text-transform: uppercase; color: var(--accent); }
h1 { font: 600 26px/1.15 var(--display); margin: 6px 0 0; letter-spacing: .01em; }
.meta { color: var(--muted); font-size: 13px; }
h2 { font: 600 13px/1.2 var(--display); text-transform: uppercase; letter-spacing: .12em; color: var(--muted); margin: 0; }
.card { background: var(--panel); border: 1px solid var(--line); border-radius: 6px; padding: 16px 18px 14px; min-width: 0; }
.card-head { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 6px 16px; margin-bottom: 10px; }
.sub { color: var(--muted); font-size: 12.5px; }
.hero { display: grid; grid-template-columns: minmax(240px, 320px) 1fr; gap: 18px; margin-bottom: 18px; }
.score-card { display: flex; flex-direction: column; gap: 6px; border-top: 3px solid var(--accent); }
.score-label { color: var(--muted); font-size: 13px; }
.score-value { font: 600 76px/0.95 var(--display); letter-spacing: -.01em; margin: 2px 0; }
.score-value small { font-size: 22px; color: var(--muted); font-weight: 500; margin-left: 4px; }
.trend { font-weight: 600; font-size: 15px; }
.trend.up { color: var(--won); } .trend.down { color: var(--lost); } .trend.flat { color: var(--muted); }
.trend .why { color: var(--muted); font-weight: 400; font-size: 13px; }
.score-foot { color: var(--muted); font-size: 12.5px; margin-top: auto; padding-top: 8px; border-top: 1px solid var(--line); }
.kpis { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 1px; background: var(--line);
	border: 1px solid var(--line); border-radius: 6px; overflow: hidden; }
.kpi { background: var(--panel); padding: 14px 16px; }
.kpi .k { color: var(--muted); font-size: 12.5px; }
.kpi .v { font: 600 28px/1.1 var(--display); margin-top: 4px; }
.kpi .n { color: var(--faint); font-size: 12px; margin-top: 2px; }
.controls { display: inline-flex; border: 1px solid var(--line); border-radius: 5px; overflow: hidden; }
.controls button { font: inherit; font-size: 12.5px; color: var(--muted); background: transparent; border: 0; padding: 5px 11px; cursor: pointer; }
.controls button + button { border-left: 1px solid var(--line); }
.controls button[aria-pressed="true"] { background: var(--panel-2); color: var(--text); box-shadow: inset 0 -2px 0 var(--accent); }
.controls button:focus-visible, .chart:focus-visible, a:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
.legend { display: flex; flex-wrap: wrap; gap: 4px 14px; color: var(--muted); font-size: 12.5px; margin: 2px 0 6px; }
.legend span { display: inline-flex; align-items: center; gap: 6px; white-space: nowrap; }
.legend svg { flex: none; }
.sw { width: 11px; height: 11px; border-radius: 2px; display: inline-block; }
.chart { position: relative; width: 100%; border-radius: 4px; }
.chart svg { display: block; overflow: visible; }
.grid2 { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 18px; margin-top: 18px; }
.stack { margin-top: 18px; }
svg text { fill: var(--muted); font-size: 12px; font-family: var(--font); }
svg .axis-line { stroke: var(--line); }
svg .gridline { stroke: var(--grid); }
svg .lane-label { fill: var(--faint); font-size: 11.5px; }
.empty-chart { color: var(--muted); padding: 28px 8px; text-align: center; font-size: 13px; }
.tip { position: fixed; z-index: 10; pointer-events: none; background: var(--panel-2); color: var(--text); border: 1px solid var(--line);
	border-radius: 5px; padding: 8px 10px; font-size: 12.5px; line-height: 1.5; box-shadow: 0 6px 22px rgba(0,0,0,.35); max-width: 280px; display: none; }
.tip b { font-weight: 600; }
.tip .row { display: flex; justify-content: space-between; gap: 14px; }
.tip .row span:first-child { color: var(--muted); }
.table-wrap { overflow-x: auto; border-radius: 4px; }
table { border-collapse: collapse; width: 100%; font-size: 13px; white-space: nowrap; }
th, td { text-align: left; padding: 7px 8px; border-bottom: 1px solid var(--line); }
td .sub-num { color: var(--muted); font-size: 12px; margin-left: 6px; }
th { color: var(--muted); font-weight: 500; font-size: 12px; text-transform: uppercase; letter-spacing: .06em; }
td.num, th.num { text-align: right; }
tbody tr:hover { background: var(--panel-2); }
.pill { display: inline-flex; align-items: center; gap: 6px; }
.dot { width: 9px; height: 9px; border-radius: 50%; display: inline-block; }
.diff { display: inline-flex; gap: 2px; vertical-align: middle; margin-right: 6px; }
.diff i { width: 5px; height: 11px; border-radius: 1px; background: var(--line); display: inline-block; }
.muted { color: var(--muted); }
.delta-up { color: var(--won); } .delta-down { color: var(--lost); }
.empty { text-align: center; padding: 64px 24px; }
.empty .glyph { margin: 0 auto 18px; width: 72px; height: 72px; }
.empty h2 { font-size: 15px; color: var(--text); margin-bottom: 10px; }
.empty p { color: var(--muted); max-width: 520px; margin: 6px auto; }
code { font-family: Consolas, "SFMono-Regular", Menlo, monospace; font-size: 12.5px; background: var(--panel-2); border: 1px solid var(--line); padding: 1px 5px; border-radius: 3px; }
footer { color: var(--faint); font-size: 12px; margin-top: 26px; border-top: 1px solid var(--line); padding-top: 12px; }
.note { margin-top: 8px; color: var(--muted); font-size: 12.5px; }
.section-head { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 4px 16px;
	margin: 34px 0 12px; padding-top: 16px; border-top: 1px solid var(--line); }
.section-head h2 { font-size: 17px; color: var(--text); letter-spacing: .08em; }
.kpis.wide { grid-template-columns: repeat(5, minmax(0, 1fr)); }
.kpis.wide .kpi .v { font-size: 24px; }
@media (max-width: 860px) {
	.hero { grid-template-columns: 1fr; }
	.kpis.wide { grid-template-columns: repeat(2, minmax(0, 1fr)); }
	.grid2 { grid-template-columns: 1fr; }
}
@media (max-width: 520px) {
	.wrap { padding: 18px 12px 36px; }
	h1 { font-size: 21px; }
	.score-value { font-size: 60px; }
	.card { padding: 14px 12px 12px; }
	.kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); }
	.kpi .v { font-size: 23px; }
}
@media (prefers-reduced-motion: no-preference) {
	.controls button { transition: background-color .12s, color .12s; }
}
</style>
</head>
<body>
<div class="wrap">
<header class="top">
	<div>
		<div class="brand">BetterBots</div>
		<h1>Player skill report</h1>
	</div>
	<div class="meta" id="meta"></div>
</header>
<main id="app"></main>
<footer id="foot">Skill score 0-100: your operative level sets the prior, live performance (damage taken, knockdowns, kill share) moves it by up to 35 points. Generated by BetterBots; refreshed after every tracked mission.</footer>
</div>
<div class="tip" id="tip" role="status" aria-live="polite"></div>
<script>
var BB_DATA = ]==]

local HTML_TAIL = [==[;
</script>
<script>
(function () {
"use strict";
var NS = "http://www.w3.org/2000/svg";
var DIFFICULTY = ["", "Sedition", "Uprising", "Malice", "Heresy", "Damnation"];
var RESULT_LABEL = { won: "Won", lost: "Lost", unknown: "Unfinished" };
var MODE_LABEL = { off: "Off", match: "Match", compensate: "Compensate" };
var data = BB_DATA || {};
var all = (data.records || []).filter(function (r) { return r && typeof r === "object"; });
var app = document.getElementById("app");
var tip = document.getElementById("tip");
var windowSize = all.length > 50 ? 50 : 0;
var refocusRange = false;
var MIN_SLOTS = 10;
var charts = [];
var hoverIndex = null;

function num(v) { return typeof v === "number" && isFinite(v) ? v : null; }
function pts(v) { v = num(v); return v === null ? null : v * 100; }
function fmt(v, digits) { v = num(v); return v === null ? "-" : v.toFixed(digits || 0); }
function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; }
function s(tag, attrs, parent) {
	var e = document.createElementNS(NS, tag);
	for (var k in attrs) if (attrs[k] !== null && attrs[k] !== undefined) e.setAttribute(k, attrs[k]);
	if (parent) parent.appendChild(e);
	return e;
}
function txt(parent, x, y, str, attrs) { var t = s("text", Object.assign({ x: x, y: y }, attrs || {}), parent); t.textContent = str; return t; }
function date(r) { var t = num(r.ended_at); return t === null ? null : new Date(t * 1000); }
function shortDate(d) { return d ? d.toLocaleDateString(undefined, { day: "numeric", month: "short" }) : "-"; }
function longDate(d) { return d ? d.toLocaleString(undefined, { weekday: "short", day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }) : "unknown time"; }
function missionName(r) {
	if (r.mission_label) return String(r.mission_label);
	if (r.mission) return String(r.mission).replace(/^(dm|cm|km|lm|fm|hm|op)_/, "").replace(/_/g, " ").replace(/\b\w/g, function (c) { return c.toUpperCase(); });
	return "Unknown mission";
}
function diffName(r) { var c = num(r.challenge); return c && DIFFICULTY[c] ? DIFFICULTY[c] : (c ? "Difficulty " + c : "Unknown"); }
function resultKey(r) { return r.result === "won" || r.result === "lost" ? r.result : "unknown"; }
function minutes(r) { var d = num(r.duration_s); return d && d > 0 ? d / 60 : null; }
function dmgPerMin(r) { var m = minutes(r), d = num(r.damage_taken); return m && d !== null ? d / m : null; }
var COMBAT_KEYS = ["shots", "swings", "dodges", "blocks", "toughness_breaks", "damage_taken_melee", "special_clear_n"];
function hasCombat(r) { return COMBAT_KEYS.some(function (k) { return num(r[k]) !== null; }); }
function perMin(r, key) { var m = minutes(r), v = num(r[key]); return m && v !== null ? v / m : null; }
function pct(v) { v = num(v); return v === null ? "-" : Math.round(v * 100) + "%"; }
function rateFmt(v) { v = num(v); return v === null ? "-" : v.toFixed(v < 1 ? 2 : 1); }
function secs(v) { v = num(v); return v === null ? "-" : v.toFixed(1) + " s"; }
function median(list) { var v = list.filter(function (x) { return num(x) !== null; }).sort(function (a, b) { return a - b; }); return v.length ? v[Math.floor((v.length - 1) / 2)] : null; }
function duration(r) { var d = num(r.duration_s); if (d === null) return "-"; var m = Math.floor(d / 60); return m + ":" + String(Math.round(d % 60)).padStart(2, "0"); }
function mean(list) { var t = 0, n = 0; list.forEach(function (v) { if (num(v) !== null) { t += v; n++; } }); return n ? t / n : null; }
function niceStep(range, ticks) {
	var raw = range / Math.max(ticks, 1), mag = Math.pow(10, Math.floor(Math.log10(raw))), f = raw / mag;
	return (f >= 5 ? 10 : f >= 2 ? 5 : f >= 1 ? 2 : 1) * mag;
}
function niceMax(v, ticks) { if (!(v > 0)) return 1; var st = niceStep(v, ticks); return Math.ceil(v / st) * st; }

function visible() { return windowSize ? all.slice(-windowSize) : all; }
function offset() { return all.length - visible().length; }

// ---------- header + hero ----------
function renderMeta() {
	var meta = document.getElementById("meta");
	var gen = num(data.generated_at);
	var parts = [all.length + (all.length === 1 ? " mission" : " missions")];
	var last = all[all.length - 1];
	if (last && last.archetype) parts.push(String(last.archetype).replace(/_/g, " ") + (num(last.level) ? " level " + last.level : ""));
	if (gen !== null) parts.push("updated " + longDate(new Date(gen * 1000)));
	meta.textContent = parts.join(" / ");
}

function trendInfo() {
	var last = all[all.length - 1], cur = pts(last.score_end);
	var prev = all.slice(Math.max(0, all.length - 6), all.length - 1).map(function (r) { return pts(r.score_end); });
	var base = mean(prev);
	if (cur === null || base === null) return null;
	var n = prev.filter(function (v) { return v !== null; }).length;
	return { delta: cur - base, n: n };
}

function kpi(parent, label, value, note) {
	var k = el("div", "kpi");
	k.appendChild(el("div", "k", label));
	k.appendChild(el("div", "v", value));
	if (note) k.appendChild(el("div", "n", note));
	parent.appendChild(k);
}

function renderHero() {
	var last = all[all.length - 1];
	var hero = el("section", "hero");
	var sc = el("div", "card score-card");
	sc.appendChild(el("div", "score-label", "Skill score after your last mission"));
	var v = el("div", "score-value");
	var cur = pts(last.score_end);
	v.textContent = cur === null ? "-" : Math.round(cur);
	var unit = el("small", null, "/ 100"); v.appendChild(unit);
	sc.appendChild(v);
	var tr = trendInfo();
	var t = el("div", "trend");
	if (tr) {
		var d = Math.round(tr.delta);
		t.className = "trend " + (d > 0 ? "up" : d < 0 ? "down" : "flat");
		t.textContent = (d > 0 ? "\u25B2 +" + d : d < 0 ? "\u25BC " + d : "\u25B6 \u00B10") + " ";
		t.appendChild(el("span", "why", "vs. average of previous " + (tr.n === 1 ? "mission" : tr.n + " missions")));
	} else {
		t.className = "trend flat";
		t.textContent = "First tracked mission";
		t.appendChild(el("span", "why", " \u2014 the trend appears after the next one"));
	}
	sc.appendChild(t);
	var foot = el("div", "score-foot");
	foot.textContent = missionName(last) + " \u00B7 " + diffName(last) + " \u00B7 " + RESULT_LABEL[resultKey(last)] +
		(pts(last.prior) !== null ? " \u00B7 level prior " + Math.round(pts(last.prior)) : "");
	sc.appendChild(foot);
	hero.appendChild(sc);

	var recent = all.slice(-10);
	var lastN = recent.length === 1 ? "last mission" : "last " + recent.length + " missions";
	var kp = el("div", "kpis");
	var won = all.filter(function (r) { return r.result === "won"; }).length;
	var decided = all.filter(function (r) { return r.result === "won" || r.result === "lost"; }).length;
	kpi(kp, "Missions tracked", String(all.length), decided ? won + " won, " + (decided - won) + " lost" : "no finished missions");
	kpi(kp, "Win rate", decided ? Math.round(100 * won / decided) + "%" : "-", decided < all.length ? (all.length - decided) + " unfinished excluded" : "all missions");
	var share = mean(recent.map(function (r) { return num(r.kill_share); }));
	kpi(kp, "Kill share", share === null ? "-" : Math.round(share * 100) + "%", lastN + " \u00B7 even split 25%");
	var dpm = mean(recent.map(dmgPerMin));
	kpi(kp, "Damage taken / min", dpm === null ? "-" : fmt(dpm, 0), lastN);
	var downs = mean(recent.map(function (r) { return num(r.knockdowns); }));
	kpi(kp, "Knockdowns / mission", downs === null ? "-" : fmt(downs, 1), lastN);
	var kills = mean(recent.map(function (r) { return num(r.kills); }));
	kpi(kp, "Kills / mission", kills === null ? "-" : fmt(kills, 0), lastN);
	hero.appendChild(kp);
	app.appendChild(hero);
}

// ---------- shared chart frame ----------
function card(parent, title, sub) {
	var c = el("section", "card");
	var h = el("div", "card-head");
	var left = el("div");
	left.appendChild(el("h2", null, title));
	if (sub) left.appendChild(el("div", "sub", sub));
	h.appendChild(left);
	c.appendChild(h);
	parent.appendChild(c);
	return { card: c, head: h };
}

function legend(parent, items) {
	var lg = el("div", "legend");
	items.forEach(function (it) {
		var span = el("span");
		if (it.svg) span.appendChild(it.svg()); else { var sw = el("i", "sw"); sw.style.background = it.color; span.appendChild(sw); }
		span.appendChild(document.createTextNode(it.label));
		lg.appendChild(span);
	});
	parent.appendChild(lg);
	return lg;
}

function markerSvg(kind) {
	return function () { var g = s("svg", { width: 12, height: 12, viewBox: "-6 -6 12 12" }); marker(g, 0, 0, kind, 4.5); return g; };
}
function lineSvg(color, dash) {
	return function () { var g = s("svg", { width: 18, height: 10 }); s("line", { x1: 0, x2: 18, y1: 5, y2: 5, stroke: color, "stroke-width": 2, "stroke-dasharray": dash }, g); return g; };
}
function bandSvg() {
	return function () { var g = s("svg", { width: 14, height: 12 }); s("rect", { x: 0, y: 1, width: 14, height: 10, fill: "var(--band)", rx: 2 }, g); return g; };
}

function marker(parent, x, y, kind, r) {
	if (kind === "lost") {
		return s("path", { d: "M" + (x - r) + "," + (y - r * 0.8) + "L" + (x + r) + "," + (y - r * 0.8) + "L" + x + "," + (y + r) + "Z", fill: "var(--lost)", stroke: "var(--panel)", "stroke-width": 1.2 }, parent);
	}
	if (kind === "unknown") {
		return s("circle", { cx: x, cy: y, r: r * 0.85, fill: "var(--panel)", stroke: "var(--unknown)", "stroke-width": 2 }, parent);
	}
	return s("circle", { cx: x, cy: y, r: r, fill: "var(--won)", stroke: "var(--panel)", "stroke-width": 1.2 }, parent);
}

// Builds an SVG sized in CSS pixels for a per-mission chart (x = mission slot).
function frame(host, height, pad) {
	host.textContent = "";
	var w = Math.max(240, Math.floor(host.clientWidth));
	var svg = s("svg", { width: w, height: height, role: "img" }, host);
	var n = visible().length;
	var plotW = w - pad.l - pad.r;
	// At least MIN_SLOTS slots, filled from the left, so a short history reads
	// as the start of a timeline instead of a few stretched marks.
	var step = plotW / Math.max(n, MIN_SLOTS);
	return {
		svg: svg, w: w, h: height, pad: pad, n: n, step: step,
		x: function (i) { return pad.l + step * (i + 0.5); },
		bottom: height - pad.b,
	};
}

function yAxis(f, y, ticks, label) {
	var g = s("g", {}, f.svg);
	ticks.forEach(function (v) {
		var yy = y(v);
		s("line", { x1: f.pad.l, x2: f.w - f.pad.r, y1: yy, y2: yy, "class": "gridline" }, g);
		txt(g, f.pad.l - 8, yy + 4, label ? label(v) : String(v), { "text-anchor": "end" });
	});
	return g;
}

function xAxis(f) {
	var list = visible(), g = s("g", {}, f.svg);
	s("line", { x1: f.pad.l, x2: f.w - f.pad.r, y1: f.bottom, y2: f.bottom, "class": "axis-line" }, g);
	var maxLabels = Math.max(2, Math.floor((f.w - f.pad.l - f.pad.r) / 72));
	var every = Math.max(1, Math.ceil(list.length / maxLabels));
	for (var i = list.length - 1; i >= 0; i -= every) {
		var x = f.x(i);
		s("line", { x1: x, x2: x, y1: f.bottom, y2: f.bottom + 4, "class": "axis-line" }, g);
		txt(g, x, f.bottom + 17, shortDate(date(list[i])), { "text-anchor": "middle" });
	}
}

function hoverLayer(f, host) {
	var rule = s("rect", { x: 0, y: f.pad.t, width: Math.max(2, f.step), height: f.bottom - f.pad.t, fill: "var(--text)", opacity: 0, "pointer-events": "none" }, f.svg);
	host.tabIndex = 0;
	function pick(evt) {
		var box = f.svg.getBoundingClientRect();
		var i = Math.floor((evt.clientX - box.left - f.pad.l) / f.step);
		if (i < 0 || i >= f.n) return clearHover();
		setHover(i, evt.clientX, evt.clientY);
	}
	host.onpointermove = pick;
	host.onpointerdown = pick;
	host.onpointerleave = clearHover;
	host.onblur = clearHover;
	host.onkeydown = function (evt) {
		if (evt.key !== "ArrowLeft" && evt.key !== "ArrowRight" && evt.key !== "Home" && evt.key !== "End") return;
		evt.preventDefault();
		var i = hoverIndex === null ? f.n - 1 : hoverIndex + (evt.key === "ArrowLeft" ? -1 : evt.key === "ArrowRight" ? 1 : 0);
		if (evt.key === "Home") i = 0;
		if (evt.key === "End") i = f.n - 1;
		i = Math.max(0, Math.min(f.n - 1, i));
		var box = f.svg.getBoundingClientRect();
		setHover(i, box.left + f.x(i), box.top + f.pad.t + 10);
	};
	return function (i) {
		if (i === null) { rule.setAttribute("opacity", 0); return; }
		rule.setAttribute("x", f.x(i) - Math.max(2, f.step) / 2);
		rule.setAttribute("width", Math.max(2, f.step));
		rule.setAttribute("opacity", 0.07);
	};
}

function setHover(i, cx, cy) {
	hoverIndex = i;
	charts.forEach(function (c) { if (c.highlight) c.highlight(i); });
	var r = visible()[i];
	tip.textContent = "";
	tip.appendChild(el("div", null, null)).appendChild(el("b", null, missionName(r)));
	tip.appendChild(el("div", "muted", longDate(date(r)) + " \u00B7 mission " + (offset() + i + 1)));
	function row(k, v) { var d = el("div", "row"); d.appendChild(el("span", null, k)); d.appendChild(el("span", null, v)); tip.appendChild(d); }
	row("Result", RESULT_LABEL[resultKey(r)] + " \u00B7 " + duration(r));
	row("Difficulty", diffName(r) + (r.circumstance && r.circumstance !== "default" ? " \u00B7 " + String(r.circumstance).replace(/_/g, " ") : ""));
	row("Score", fmt(pts(r.score_end)) + " (range " + fmt(pts(r.score_min)) + "\u2013" + fmt(pts(r.score_max)) + ")");
	row("Level prior", fmt(pts(r.prior)));
	row("Kills", fmt(r.kills) + " (E " + fmt(r.kills_elite) + " / S " + fmt(r.kills_special) + " / M " + fmt(r.kills_monster) + ")");
	row("Kill share", num(r.kill_share) === null ? "-" : Math.round(r.kill_share * 100) + "%");
	row("Damage taken / min", fmt(dmgPerMin(r)));
	row("Knockdowns / deaths", fmt(r.knockdowns) + " / " + fmt(r.deaths));
	if (hasCombat(r)) {
		row("Accuracy / weakspot", pct(r.ranged_accuracy) + " / " + pct(r.ranged_weakspot_rate));
		row("Melee hit / weakspot", pct(r.melee_hit_rate) + " / " + pct(r.melee_weakspot_rate));
		row("Dodge / block / break per min", rateFmt(perMin(r, "dodges")) + " / " + rateFmt(perMin(r, "blocks")) + " / " + rateFmt(perMin(r, "toughness_breaks")));
		row("Damage melee / ranged / other", fmt(r.damage_taken_melee) + " / " + fmt(r.damage_taken_ranged) + " / " + fmt(r.damage_taken_other));
		row("Special clear time", secs(r.special_clear_s));
	}
	row("Bot adaptation", MODE_LABEL[r.mode] || "-");
	tip.style.display = "block";
	var tw = tip.offsetWidth, th = tip.offsetHeight;
	var left = cx + 16, top = cy - th / 2;
	if (left + tw > window.innerWidth - 8) left = cx - tw - 16;
	if (left < 8) left = 8;
	top = Math.max(8, Math.min(window.innerHeight - th - 8, top));
	tip.style.left = left + "px";
	tip.style.top = top + "px";
}
function clearHover() {
	hoverIndex = null;
	tip.style.display = "none";
	charts.forEach(function (c) { if (c.highlight) c.highlight(null); });
}

// ---------- score trend ----------
function drawTrend(host) {
	var list = visible();
	var narrow = host.clientWidth < 520;
	var f = frame(host, narrow ? 212 : 262, { t: 12, r: narrow ? 12 : 64, b: 26, l: 40 });
	var plotBottom = f.bottom - 36; // two lanes under the plot
	var lo = 100;
	list.forEach(function (r) {
		[r.score_min, r.score_end, r.prior].forEach(function (v) { v = pts(v); if (v !== null && v < lo) lo = v; });
	});
	lo = Math.max(0, Math.floor((lo - 4) / 10) * 10);
	var hi = 100;
	var y = function (v) { return f.pad.t + (hi - v) / (hi - lo) * (plotBottom - f.pad.t); };
	var ticks = []; for (var t = lo; t <= hi; t += (hi - lo > 50 ? 20 : 10)) ticks.push(t);
	yAxis({ svg: f.svg, pad: f.pad, w: f.w }, y, ticks);

	// min/max band, split at missing values; an isolated mission gets a short bar
	var seg = [];
	function flushBand() {
		if (seg.length === 1) {
			var w = f.step * 0.3;
			seg = [{ x: seg[0].x - w, a: seg[0].a, b: seg[0].b }, { x: seg[0].x + w, a: seg[0].a, b: seg[0].b }];
		}
		if (seg.length) {
			var d = "M" + seg.map(function (p) { return p.x + "," + y(p.b); }).join("L") + "L" +
				seg.slice().reverse().map(function (p) { return p.x + "," + y(p.a); }).join("L") + "Z";
			s("path", { d: d, fill: "var(--band)" }, f.svg);
		}
		seg = [];
	}
	list.forEach(function (r, i) {
		var a = pts(r.score_min), b = pts(r.score_max);
		if (a === null || b === null) { flushBand(); return; }
		seg.push({ x: f.x(i), a: a, b: b });
	});
	flushBand();

	// level prior as a step line
	var pd = "", lastPrior = null, pen = false;
	list.forEach(function (r, i) {
		var p = pts(r.prior);
		if (p === null) { pen = false; return; }
		var x0 = f.x(i) - f.step / 2, x1 = f.x(i) + f.step / 2;
		pd += (pen ? "L" + x0 + "," + y(p) : "M" + x0 + "," + y(p)) + "L" + x1 + "," + y(p);
		pen = true; lastPrior = p;
	});
	if (pd) s("path", { d: pd, fill: "none", stroke: "var(--muted)", "stroke-width": 1.5, "stroke-dasharray": "5 4" }, f.svg);

	// score line
	var ld = "", on = false, lastPt = null;
	list.forEach(function (r, i) {
		var v = pts(r.score_end);
		if (v === null) { on = false; return; }
		ld += (on ? "L" : "M") + f.x(i) + "," + y(v);
		on = true; lastPt = [f.x(i), y(v), v];
	});
	if (ld) s("path", { d: ld, fill: "none", stroke: "var(--text)", "stroke-width": 1.8, "stroke-linejoin": "round", opacity: 0.85 }, f.svg);
	var mr = Math.max(2.5, Math.min(5, f.step * 0.32));
	list.forEach(function (r, i) {
		var v = pts(r.score_end);
		if (v !== null) marker(f.svg, f.x(i), y(v), resultKey(r), mr);
	});

	// direct labels just right of the newest mission (desktop)
	if (!narrow) {
		var lx = f.x(list.length - 1) + f.step / 2 + 8;
		if (lastPt) txt(f.svg, lx, lastPt[1] + 4, Math.round(lastPt[2]) + " score", { fill: "var(--text)", "font-weight": 600 });
		if (lastPrior !== null && (!lastPt || Math.abs(y(lastPrior) - lastPt[1]) > 14)) txt(f.svg, lx, y(lastPrior) + 4, "prior");
	}

	// difficulty + mode lanes
	var laneH = 12, l1 = plotBottom + 8, l2 = l1 + laneH + 4;
	txt(f.svg, f.pad.l - 8, l1 + 10, "diff", { "text-anchor": "end", "class": "lane-label" });
	txt(f.svg, f.pad.l - 8, l2 + 10, "bots", { "text-anchor": "end", "class": "lane-label" });
	var cw = Math.max(1, f.step - (f.step > 6 ? 2 : 0.5));
	list.forEach(function (r, i) {
		var c = num(r.challenge);
		var x0 = f.x(i) - cw / 2;
		s("rect", { x: x0, y: l1, width: cw, height: laneH, rx: 1.5, fill: c ? "var(--d" + Math.max(1, Math.min(5, c)) + ")" : "var(--grid)" }, f.svg);
		if (c && f.step >= 16) txt(f.svg, f.x(i), l1 + 10, String(c), { "text-anchor": "middle", "font-size": 10, fill: c >= 3 ? "#14110d" : "var(--text)", "font-weight": 600 });
		if (r.mode === "match") s("rect", { x: x0, y: l2, width: cw, height: laneH, rx: 1.5, fill: "var(--accent)", opacity: 0.85 }, f.svg);
		else if (r.mode === "compensate") s("rect", { x: x0 + 0.75, y: l2 + 0.75, width: Math.max(0.5, cw - 1.5), height: laneH - 1.5, rx: 1.5, fill: "none", stroke: "var(--accent)", "stroke-width": 1.5 }, f.svg);
		else s("rect", { x: x0, y: l2 + laneH / 2 - 0.5, width: cw, height: 1, fill: "var(--line)" }, f.svg);
	});
	xAxis(f);
	f.svg.setAttribute("aria-label", "Skill score at the end of each of the last " + list.length + " missions, with level prior, in-mission range, difficulty and bot adaptation mode");
	return hoverLayer(f, host);
}

// ---------- small multiples ----------
function barsChart(host, opts) {
	var list = visible();
	var f = frame(host, 190, { t: 10, r: 12, b: 26, l: 40 });
	var maxV = 0;
	list.forEach(function (r) {
		var tot = 0;
		opts.series.forEach(function (sr) { var v = num(sr.value(r)); if (v !== null && v > 0) tot += v; });
		if (tot > maxV) maxV = tot;
		if (opts.ref !== undefined && opts.ref !== null && opts.ref > maxV) maxV = opts.ref;
	});
	var ticksN = 4;
	var hi = opts.integer ? Math.max(ticksN, niceMax(maxV, ticksN)) : niceMax(maxV, ticksN);
	var stp = opts.integer ? Math.max(1, niceStep(hi, ticksN)) : niceStep(hi, ticksN);
	var y = function (v) { return f.pad.t + (1 - v / hi) * (f.bottom - f.pad.t); };
	var ticks = []; for (var t = 0; t <= hi + 1e-9; t += stp) ticks.push(t);
	yAxis(f, y, ticks, opts.tick);
	var bw = Math.max(1, Math.min(28, f.step * 0.72));
	list.forEach(function (r, i) {
		var acc = 0, any = false;
		opts.series.forEach(function (sr) {
			var v = num(sr.value(r));
			if (v === null || v <= 0) { if (v !== null) any = true; return; }
			any = true;
			s("rect", { x: f.x(i) - bw / 2, y: y(acc + v), width: bw, height: Math.max(0.5, y(acc) - y(acc + v)), fill: sr.color }, f.svg);
			acc += v;
		});
		if (!any) txt(f.svg, f.x(i), f.bottom - 4, "\u00B7", { "text-anchor": "middle" });
	});
	if (opts.ref !== undefined && opts.ref !== null) {
		s("line", { x1: f.pad.l, x2: f.w - f.pad.r, y1: y(opts.ref), y2: y(opts.ref), stroke: "var(--muted)", "stroke-width": 1.3, "stroke-dasharray": "5 4" }, f.svg);
	}
	xAxis(f);
	f.svg.setAttribute("aria-label", opts.aria);
	return hoverLayer(f, host);
}

function shareChart(host) {
	var list = visible();
	var f = frame(host, 190, { t: 10, r: 12, b: 26, l: 40 });
	var maxV = 0.25;
	list.forEach(function (r) { var v = num(r.kill_share); if (v !== null && v > maxV) maxV = v; });
	var hi = Math.min(1, Math.ceil((maxV + 0.02) * 10) / 10);
	var y = function (v) { return f.pad.t + (1 - v / hi) * (f.bottom - f.pad.t); };
	var ticks = []; for (var t = 0; t <= hi + 1e-9; t += hi > 0.6 ? 0.2 : 0.1) ticks.push(t);
	yAxis(f, y, ticks, function (v) { return Math.round(v * 100) + "%"; });
	s("line", { x1: f.pad.l, x2: f.w - f.pad.r, y1: y(0.25), y2: y(0.25), stroke: "var(--muted)", "stroke-width": 1.3, "stroke-dasharray": "5 4" }, f.svg);
	var d = "", on = false;
	list.forEach(function (r, i) {
		var v = num(r.kill_share);
		if (v === null) { on = false; return; }
		d += (on ? "L" : "M") + f.x(i) + "," + y(v); on = true;
	});
	if (d) s("path", { d: d, fill: "none", stroke: "var(--k-special)", "stroke-width": 1.8, "stroke-linejoin": "round" }, f.svg);
	var mr = Math.max(2, Math.min(3.5, f.step * 0.25));
	list.forEach(function (r, i) {
		var v = num(r.kill_share);
		if (v !== null) s("circle", { cx: f.x(i), cy: y(v), r: mr, fill: "var(--k-special)", stroke: "var(--panel)", "stroke-width": 1 }, f.svg);
	});
	xAxis(f);
	f.svg.setAttribute("aria-label", "Your share of team kills per mission, with the even split of 25 percent");
	return hoverLayer(f, host);
}

// Line per series over the mission slots; a nil value breaks the line, so a
// gap reads as "no data", never as zero. opts.hi/opts.step fix the y scale.
function linesChart(host, opts) {
	var list = visible();
	var f = frame(host, 190, { t: 10, r: 12, b: 26, l: 40 });
	var hi = opts.hi;
	if (!hi) {
		var maxV = 0;
		list.forEach(function (r) { opts.series.forEach(function (sr) { var v = num(sr.value(r)); if (v !== null && v > maxV) maxV = v; }); });
		hi = niceMax(maxV, 4);
	}
	var stp = opts.step || niceStep(hi, 4);
	var y = function (v) { return f.pad.t + (1 - v / hi) * (f.bottom - f.pad.t); };
	var ticks = []; for (var t = 0; t <= hi + 1e-9; t += stp) ticks.push(t);
	yAxis(f, y, ticks, opts.tick);
	var mr = Math.max(2, Math.min(3.5, f.step * 0.25));
	opts.series.forEach(function (sr) {
		var d = "", on = false;
		list.forEach(function (r, i) {
			var v = num(sr.value(r));
			if (v === null) { on = false; return; }
			d += (on ? "L" : "M") + f.x(i) + "," + y(v); on = true;
		});
		if (d) s("path", { d: d, fill: "none", stroke: sr.color, "stroke-width": 1.8, "stroke-linejoin": "round", "stroke-dasharray": sr.dash }, f.svg);
		list.forEach(function (r, i) {
			var v = num(sr.value(r));
			if (v === null) return;
			if (sr.dash) s("circle", { cx: f.x(i), cy: y(v), r: mr * 0.85, fill: "var(--panel)", stroke: sr.color, "stroke-width": 1.6 }, f.svg);
			else s("circle", { cx: f.x(i), cy: y(v), r: mr, fill: sr.color, stroke: "var(--panel)", "stroke-width": 1 }, f.svg);
		});
	});
	xAxis(f);
	f.svg.setAttribute("aria-label", opts.aria);
	return hoverLayer(f, host);
}

// ---------- combat ----------
function combatTiles(parent, r) {
	var kp = el("div", "kpis wide");
	var tracked = hasCombat(r), none = "not tracked in this mission";
	function ratio(label, value, part, whole, unit, partUnit) {
		var p = num(part), w = num(whole), note;
		if (!tracked || w === null) note = none;
		else if (num(value) === null) note = w === 0 ? "no " + unit : "only " + w + " " + unit + " (10 needed)";
		else note = (p === null ? "-" : p) + " of " + w + " " + partUnit;
		kpi(kp, label, pct(value), note);
	}
	ratio("Ranged accuracy", r.ranged_accuracy, r.shots_hit, r.shots, "shots", "shots hit");
	ratio("Ranged weakspots", r.ranged_weakspot_rate, r.shots_weakspot, r.shots_hit, "hits", "hits");
	ratio("Melee hit rate", r.melee_hit_rate, r.swings_hit, r.swings, "swings", "swings connected");
	ratio("Melee weakspots", r.melee_weakspot_rate, r.swings_weakspot, r.swings_hit, "hits", "hits");
	var cn = num(r.special_clear_n), cs = num(r.special_clear_s);
	kpi(kp, "Special clear time", secs(cs), !tracked || cn === null ? none : cs === null ? cn + " specials timed (3 needed)" : "median of " + cn + " specials");
	function rate(label, key, note) {
		var v = num(r[key]);
		kpi(kp, label, rateFmt(perMin(r, key)), !tracked || v === null ? none : note(v));
	}
	rate("Dodges / min", "dodges", function (v) { return v + " dodges (" + fmt(r.dodges_melee) + " melee, " + fmt(r.dodges_ranged) + " ranged)"; });
	rate("Blocks / min", "blocks", function (v) { return v + " blocks"; });
	rate("Toughness breaks / min", "toughness_breaks", function (v) { return v + (v === 1 ? " break" : " breaks"); });
	var dm = num(r.damage_taken_melee), dr = num(r.damage_taken_ranged), dother = num(r.damage_taken_other);
	var dt = (dm || 0) + (dr || 0) + (dother || 0);
	function share(v) { return dt > 0 ? Math.round(100 * v / dt) + "% of damage taken" : "no damage taken"; }
	kpi(kp, "Melee damage taken", fmt(dm), !tracked || dm === null ? none : share(dm));
	kpi(kp, "Ranged damage taken", fmt(dr), !tracked || dr === null ? none : share(dr) + (dother ? " \u00B7 other " + fmt(dother) : ""));
	parent.appendChild(kp);
}

function renderCombat() {
	var last = all[all.length - 1];
	var head = el("div", "section-head");
	head.appendChild(el("h2", null, "Combat"));
	app.appendChild(head);
	if (!all.some(hasCombat)) {
		var c = el("section", "card");
		c.appendChild(el("div", "empty-chart", "No combat stats recorded yet. Missions you finish from now on add aim, melee, defense and special clear time here."));
		app.appendChild(c);
		return;
	}
	head.appendChild(el("div", "sub", "Last mission: " + missionName(last) + " \u00B7 " + shortDate(date(last)) + ". Missions recorded before combat tracking show as gaps."));
	combatTiles(app, last);
	var pctTick = function (v) { return Math.round(v * 100) + "%"; };
	var grid = el("div", "grid2"); app.appendChild(grid);

	var aim = card(grid, "Aim", "Shots that hit, and hits on a weakspot. Gaps: under 10 shots or hits.");
	legend(aim.card, [{ label: "Accuracy", svg: lineSvg("var(--hit)") }, { label: "Weakspot rate", svg: lineSvg("var(--weak)", "5 3") }]);
	var ah = el("div", "chart"); aim.card.appendChild(ah);
	charts.push({ host: ah, draw: function () {
		return linesChart(ah, { aria: "Ranged accuracy and ranged weakspot rate per mission", hi: 1, step: 0.25, tick: pctTick, series: [
			{ color: "var(--hit)", value: function (r) { return r.ranged_accuracy; } },
			{ color: "var(--weak)", dash: "5 3", value: function (r) { return r.ranged_weakspot_rate; } },
		] });
	} });

	var mel = card(grid, "Melee", "Swings that hit an enemy, and hits on a weakspot. Gaps: under 10 swings or hits.");
	legend(mel.card, [{ label: "Hit rate", svg: lineSvg("var(--hit)") }, { label: "Weakspot rate", svg: lineSvg("var(--weak)", "5 3") }]);
	var mh = el("div", "chart"); mel.card.appendChild(mh);
	charts.push({ host: mh, draw: function () {
		return linesChart(mh, { aria: "Melee hit rate and melee weakspot rate per mission", hi: 1, step: 0.25, tick: pctTick, series: [
			{ color: "var(--hit)", value: function (r) { return r.melee_hit_rate; } },
			{ color: "var(--weak)", dash: "5 3", value: function (r) { return r.melee_weakspot_rate; } },
		] });
	} });

	var def = card(grid, "Defense", "Per minute. Fewer toughness breaks is better.");
	legend(def.card, [{ label: "Dodges", svg: lineSvg("var(--dodge)") }, { label: "Blocks", svg: lineSvg("var(--block)") }, { label: "Toughness breaks", svg: lineSvg("var(--tough)", "5 3") }]);
	var dh = el("div", "chart"); def.card.appendChild(dh);
	charts.push({ host: dh, draw: function () {
		return linesChart(dh, { aria: "Dodges, blocks and toughness breaks per minute for each mission", series: [
			{ color: "var(--dodge)", value: function (r) { return perMin(r, "dodges"); } },
			{ color: "var(--block)", value: function (r) { return perMin(r, "blocks"); } },
			{ color: "var(--tough)", dash: "5 3", value: function (r) { return perMin(r, "toughness_breaks"); } },
		] });
	} });

	var dts = card(grid, "Damage taken by attack type", "Health damage per mission. Lower is better.");
	legend(dts.card, [{ label: "Melee", color: "var(--dt-melee)" }, { label: "Ranged", color: "var(--dt-ranged)" }, { label: "Other", color: "var(--dt-other)" }]);
	var dth = el("div", "chart"); dts.card.appendChild(dth);
	charts.push({ host: dth, draw: function () {
		return barsChart(dth, { aria: "Damage taken per mission, stacked by melee, ranged and other attacks", series: [
			{ color: "var(--dt-melee)", value: function (r) { return r.damage_taken_melee; } },
			{ color: "var(--dt-ranged)", value: function (r) { return r.damage_taken_ranged; } },
			{ color: "var(--dt-other)", value: function (r) { return r.damage_taken_other; } },
		] });
	} });

	var cmed = median(all.map(function (r) { return r.special_clear_s; }));
	var sc = card(el("div", "stack"), "Special clear time", "Median seconds from a special's spawn to your kill. Lower is better. Gaps: under 3 specials timed.");
	app.appendChild(sc.card.parentNode);
	var scItems = [{ label: "Special clear time (s)", color: "var(--k-special)" }];
	if (cmed !== null) scItems.push({ label: "Your median (" + cmed.toFixed(1) + " s)", svg: lineSvg("var(--muted)", "5 4") });
	legend(sc.card, scItems);
	var sch = el("div", "chart"); sc.card.appendChild(sch);
	sc.card.appendChild(el("div", "note", "Timed from the special's spawn, so it includes its approach, not only your reaction."));
	charts.push({ host: sch, draw: function () {
		return barsChart(sch, { aria: "Median special clear time in seconds per mission", ref: cmed, series: [{ color: "var(--k-special)", value: function (r) { return r.special_clear_s; } }] });
	} });
}

// ---------- newest mission curve ----------
function drawCurve(host, r) {
	host.textContent = "";
	var samples = (r.samples || []).filter(function (p) { return p && num(p[0]) !== null && num(p[1]) !== null; });
	if (samples.length < 2) {
		host.appendChild(el("div", "empty-chart", "No in-mission samples were recorded for this mission."));
		return null;
	}
	var narrow = host.clientWidth < 520;
	var w = Math.max(240, Math.floor(host.clientWidth)), h = narrow ? 200 : 230;
	var pad = { t: 12, r: narrow ? 16 : 64, b: 30, l: 40 };
	var svg = s("svg", { width: w, height: h, role: "img" }, host);
	var tMax = Math.max(samples[samples.length - 1][0], num(r.duration_s) || 0, 1);
	var lo = 100;
	samples.forEach(function (p) { lo = Math.min(lo, p[1] * 100); });
	if (pts(r.prior) !== null) lo = Math.min(lo, pts(r.prior));
	lo = Math.max(0, Math.floor((lo - 4) / 10) * 10);
	var x = function (t) { return pad.l + t / tMax * (w - pad.l - pad.r); };
	var y = function (v) { return pad.t + (100 - v) / (100 - lo) * (h - pad.b - pad.t); };
	var ticks = []; for (var t = lo; t <= 100; t += (100 - lo > 50 ? 20 : 10)) ticks.push(t);
	yAxis({ svg: svg, pad: pad, w: w }, y, ticks);
	s("line", { x1: pad.l, x2: w - pad.r, y1: h - pad.b, y2: h - pad.b, "class": "axis-line" }, svg);
	var mstep = niceStep(tMax / 60, Math.max(2, Math.floor((w - pad.l - pad.r) / 70)));
	if (mstep < 1) mstep = 1;
	for (var m = 0; m * 60 <= tMax + 1e-6; m += mstep) {
		var xx = x(m * 60);
		s("line", { x1: xx, x2: xx, y1: h - pad.b, y2: h - pad.b + 4, "class": "axis-line" }, svg);
		txt(svg, xx, h - pad.b + 17, m + (m === 0 ? " min" : ""), { "text-anchor": "middle" });
	}
	var area = "M" + x(samples[0][0]) + "," + y(lo);
	var line = "";
	samples.forEach(function (p, i) { var pt = x(p[0]) + "," + y(p[1] * 100); area += "L" + pt; line += (i ? "L" : "M") + pt; });
	area += "L" + x(samples[samples.length - 1][0]) + "," + y(lo) + "Z";
	s("path", { d: area, fill: "var(--band)" }, svg);
	var p = pts(r.prior);
	if (p !== null) {
		s("line", { x1: pad.l, x2: w - pad.r, y1: y(p), y2: y(p), stroke: "var(--muted)", "stroke-width": 1.5, "stroke-dasharray": "5 4" }, svg);
	}
	s("path", { d: line, fill: "none", stroke: "var(--accent)", "stroke-width": 2.2, "stroke-linejoin": "round" }, svg);
	var last = samples[samples.length - 1];
	marker(svg, x(last[0]), y(last[1] * 100), resultKey(r), 5);
	if (!narrow) {
		txt(svg, w - pad.r + 10, y(last[1] * 100) + 4, Math.round(last[1] * 100) + " end", { fill: "var(--text)", "font-weight": 600 });
		if (p !== null && Math.abs(y(p) - y(last[1] * 100)) > 14) txt(svg, w - pad.r + 10, y(p) + 4, "prior");
	}
	svg.setAttribute("aria-label", "Skill score during " + missionName(r) + ", from " + Math.round(samples[0][1] * 100) + " to " + Math.round(last[1] * 100));
	return null;
}

// ---------- table ----------
function renderTable(parent) {
	var c = card(parent, "Recent missions", "Newest first. Score change is end of mission vs. start.");
	var wrap = el("div", "table-wrap");
	wrap.tabIndex = 0;
	wrap.setAttribute("role", "region");
	wrap.setAttribute("aria-label", "Recent missions table");
	var table = el("table");
	var head = el("thead"), hr = el("tr");
	[["When"], ["Mission"], ["Difficulty"], ["Result"], ["Time", "num"], ["Score", "num"], ["Change", "num"], ["Kills (E / S / M)", "num"], ["Share", "num"], ["Dmg / min", "num"], ["Downs / Deaths", "num"], ["Bots"]].forEach(function (h) {
		var th = el("th", h[1] || null, h[0]); th.scope = "col"; hr.appendChild(th);
	});
	head.appendChild(hr); table.appendChild(head);
	var body = el("tbody");
	all.slice(-15).reverse().forEach(function (r) {
		var tr = el("tr");
		function td(v, cls) { var d = el("td", cls || null); if (v instanceof Node) d.appendChild(v); else d.textContent = v; tr.appendChild(d); return d; }
		td(shortDate(date(r)), "muted");
		td(missionName(r));
		var dv = el("span", "pill"), bars = el("span", "diff"), c = num(r.challenge) || 0;
		for (var i = 1; i <= 5; i++) { var b = el("i"); if (i <= c) b.style.background = "var(--d" + Math.min(5, c) + ")"; bars.appendChild(b); }
		dv.appendChild(bars); dv.appendChild(document.createTextNode(diffName(r)));
		td(dv);
		var rk = resultKey(r), rs = el("span", "pill"), dot = el("i", "dot"); dot.style.background = "var(--" + rk + ")";
		rs.appendChild(dot); rs.appendChild(document.createTextNode(RESULT_LABEL[rk])); td(rs);
		td(duration(r), "num");
		td(fmt(pts(r.score_end)), "num");
		var ch = pts(r.score_end) !== null && pts(r.score_start) !== null ? Math.round(pts(r.score_end) - pts(r.score_start)) : null;
		td(ch === null ? "-" : (ch > 0 ? "+" + ch : String(ch)), "num " + (ch > 0 ? "delta-up" : ch < 0 ? "delta-down" : "muted"));
		var kc = td(fmt(r.kills), "num");
		kc.appendChild(el("span", "sub-num", "(" + fmt(r.kills_elite) + " / " + fmt(r.kills_special) + " / " + fmt(r.kills_monster) + ")"));
		td(num(r.kill_share) === null ? "-" : Math.round(r.kill_share * 100) + "%", "num");
		td(fmt(dmgPerMin(r)), "num");
		td(fmt(r.knockdowns) + " / " + fmt(r.deaths), "num");
		td(MODE_LABEL[r.mode] || "-", "muted");
		body.appendChild(tr);
	});
	table.appendChild(body);
	wrap.appendChild(table);
	c.card.appendChild(wrap);
}

// ---------- empty state ----------
function renderEmpty() {
	var c = el("section", "card empty");
	var g = s("svg", { "class": "glyph", viewBox: "0 0 72 72", "aria-hidden": "true" });
	s("rect", { x: 6, y: 10, width: 60, height: 52, rx: 4, fill: "none", stroke: "var(--line)", "stroke-width": 2 }, g);
	s("path", { d: "M14 50 L26 40 L36 44 L48 28 L58 32", fill: "none", stroke: "var(--accent)", "stroke-width": 2.5, "stroke-dasharray": "4 4", "stroke-linecap": "round" }, g);
	c.appendChild(g);
	c.appendChild(el("h2", null, "No missions recorded yet"));
	var p1 = el("p"); p1.textContent = "Finish a mission with skill tracking enabled and this report fills in: your skill score, its trend over time, kills, damage taken and knockdowns per mission.";
	c.appendChild(p1);
	var p2 = el("p"); p2.innerHTML = "Tracking is on with the <b>Skill tracking</b> option in the BetterBots mod settings. The hub, training grounds and the shooting range are not recorded. Open this report in game with <code>/bb_skill_report</code>.";
	c.appendChild(p2);
	app.appendChild(c);
}

// ---------- layout ----------
function render() {
	app.textContent = "";
	charts = [];
	hoverIndex = null;
	tip.style.display = "none";
	renderMeta();
	if (!all.length) { renderEmpty(); return; }
	renderHero();

	var tc = card(app, "Skill score over missions", "End-of-mission score. Shaded band: lowest to highest score within the mission.");
	if (all.length > 20) {
		var ctl = el("div", "controls"); ctl.setAttribute("role", "group"); ctl.setAttribute("aria-label", "Missions shown");
		[[20, "Last 20"], [50, "Last 50"], [0, "All " + all.length]].forEach(function (o) {
			if (o[0] && o[0] >= all.length) return;
			var b = el("button", null, o[1]); b.type = "button";
			b.setAttribute("aria-pressed", String(windowSize === o[0]));
			b.onclick = function () { windowSize = o[0]; refocusRange = true; render(); };
			ctl.appendChild(b);
		});
		tc.head.appendChild(ctl);
		if (refocusRange) { refocusRange = false; ctl.querySelector('[aria-pressed="true"]').focus(); }
	}
	legend(tc.card, [
		{ label: "Won", svg: markerSvg("won") },
		{ label: "Lost", svg: markerSvg("lost") },
		{ label: "Unfinished", svg: markerSvg("unknown") },
		{ label: "Level prior", svg: lineSvg("var(--muted)", "5 4") },
		{ label: "In-mission range", svg: bandSvg() },
		{ label: "Difficulty 1\u20135", svg: function () { var g = s("svg", { width: 40, height: 11 }); for (var i = 1; i <= 5; i++) s("rect", { x: (i - 1) * 8, y: 0, width: 7, height: 11, rx: 1, fill: "var(--d" + i + ")" }, g); return g; } },
		{ label: "Bots: match / compensate", svg: function () { var g = s("svg", { width: 26, height: 11 }); s("rect", { x: 0, y: 0, width: 11, height: 11, rx: 1.5, fill: "var(--accent)", opacity: 0.85 }, g); s("rect", { x: 15.75, y: 0.75, width: 9.5, height: 9.5, rx: 1.5, fill: "none", stroke: "var(--accent)", "stroke-width": 1.5 }, g); return g; } },
	]);
	var trendHost = el("div", "chart"); tc.card.appendChild(trendHost);
	if (all.length === 1) tc.card.appendChild(el("div", "note", "One mission so far. Each new mission adds a point here."));
	charts.push({ host: trendHost, draw: function () { return drawTrend(trendHost); } });

	var newest = all[all.length - 1];
	var cc = card(el("div", "stack"), "Last mission, minute by minute", missionName(newest) + " \u00B7 " + diffName(newest) + " \u00B7 " + RESULT_LABEL[resultKey(newest)] + " \u00B7 " + duration(newest));
	app.appendChild(cc.card.parentNode);
	legend(cc.card, [{ label: "Skill score", svg: lineSvg("var(--accent)") }, { label: "Level prior", svg: lineSvg("var(--muted)", "5 4") }]);
	var curveHost = el("div", "chart"); cc.card.appendChild(curveHost);
	charts.push({ host: curveHost, draw: function () { return drawCurve(curveHost, newest); } });

	var grid = el("div", "grid2"); app.appendChild(grid);
	var k = card(grid, "Kills per mission", "Stacked by enemy type.");
	legend(k.card, [{ label: "Other", color: "var(--k-other)" }, { label: "Elite", color: "var(--k-elite)" }, { label: "Special", color: "var(--k-special)" }, { label: "Monster", color: "var(--k-monster)" }]);
	var kh = el("div", "chart"); k.card.appendChild(kh);
	charts.push({ host: kh, draw: function () {
		return barsChart(kh, {
			aria: "Kills per mission, stacked by other, elite, special and monster",
			series: [
				{ color: "var(--k-other)", value: function (r) { var t = num(r.kills); if (t === null) return null; return Math.max(0, t - (num(r.kills_elite) || 0) - (num(r.kills_special) || 0) - (num(r.kills_monster) || 0)); } },
				{ color: "var(--k-elite)", value: function (r) { return r.kills_elite; } },
				{ color: "var(--k-special)", value: function (r) { return r.kills_special; } },
				{ color: "var(--k-monster)", value: function (r) { return r.kills_monster; } },
			],
		});
	} });

	var sh = card(grid, "Kill share", "Your kills as a share of the whole team's.");
	legend(sh.card, [{ label: "Kill share", svg: lineSvg("var(--k-special)") }, { label: "Even split (25%)", svg: lineSvg("var(--muted)", "5 4") }]);
	var shh = el("div", "chart"); sh.card.appendChild(shh);
	charts.push({ host: shh, draw: function () { return shareChart(shh); } });

	var dmed = (function () { var v = all.map(dmgPerMin).filter(function (x) { return x !== null; }).sort(function (a, b) { return a - b; }); return v.length ? v[Math.floor((v.length - 1) / 2)] : null; })();
	var dm = card(grid, "Damage taken per minute", "Health damage. Lower is better.");
	var dmItems = [{ label: "Damage taken / min", color: "var(--dmg)" }];
	if (dmed !== null) dmItems.push({ label: "Your median (" + Math.round(dmed) + ")", svg: lineSvg("var(--muted)", "5 4") });
	legend(dm.card, dmItems);
	var dmh = el("div", "chart"); dm.card.appendChild(dmh);
	charts.push({ host: dmh, draw: function () {
		return barsChart(dmh, { aria: "Damage taken per minute for each mission", ref: dmed, series: [{ color: "var(--dmg)", value: dmgPerMin }] });
	} });

	var kd = card(grid, "Knockdowns and deaths", "Per mission. Lower is better.");
	legend(kd.card, [{ label: "Knockdowns", color: "var(--downs)" }, { label: "Deaths", color: "var(--deaths)" }]);
	var kdh = el("div", "chart"); kd.card.appendChild(kdh);
	charts.push({ host: kdh, draw: function () {
		return barsChart(kdh, { aria: "Knockdowns and deaths per mission", integer: true, series: [{ color: "var(--downs)", value: function (r) { return r.knockdowns; } }, { color: "var(--deaths)", value: function (r) { return r.deaths; } }] });
	} });

	renderCombat();

	var tableHost = el("div", "stack"); app.appendChild(tableHost);
	renderTable(tableHost);
	drawAll();
}

function drawAll() {
	charts.forEach(function (c) { c.highlight = c.draw(); });
}

var lastWidth = window.innerWidth, pending = false;
window.addEventListener("resize", function () {
	if (pending || window.innerWidth === lastWidth) return;
	pending = true;
	requestAnimationFrame(function () { pending = false; lastWidth = window.innerWidth; clearHover(); drawAll(); });
});
render();
})();
</script>
</body>
</html>
]==]
-- luacheck: pop

-- Bot performance tables are for offline analysis; the page never reads them,
-- so the report leaves them out instead of embedding a second copy.
local function _report_records(records)
	local result = {}
	for i = 1, #records do
		local record = records[i]
		if record.bot_performance ~= nil then
			local copy = {}
			for key, value in pairs(record) do
				if key ~= "bot_performance" then
					copy[key] = value
				end
			end
			record = copy
		end
		result[i] = record
	end

	return result
end

-- opts.generated_at: os.time() stamp shown in the header (defaults to now when
-- an os table is available; omitted otherwise so output stays deterministic).
function M.render(records, opts)
	opts = opts or {}
	local generated_at = opts.generated_at
	if generated_at == nil and _os then
		generated_at = _os.time()
	end

	local payload = {
		v = 1,
		generated_at = generated_at,
		records = _report_records(records or {}),
	}

	return HTML_HEAD .. M.encode(payload) .. HTML_TAIL
end

function M.write(records)
	local path = _report_path and _report_path()
	if not (path and _io) then
		_log("skill_report:unavailable", "skill report not written (no report path or io)", "warning")
		return nil
	end

	local file, open_err = _io.open(path, "w")
	if not file then
		if _mod then
			_mod:warning(
				"BetterBots: skill report could not open " .. tostring(path) .. " (" .. tostring(open_err) .. ")"
			)
		end
		return nil
	end

	local ok, write_err = file:write(M.render(records))
	file:close()
	if not ok then
		if _mod then
			_mod:warning(
				"BetterBots: skill report write failed for " .. tostring(path) .. " (" .. tostring(write_err) .. ")"
			)
		end
		return nil
	end

	_log("skill_report:write", "skill report written (" .. #(records or {}) .. " records) to " .. path)

	return path
end

-- `start` takes a Windows path; the relative ./dump fallback has no browser target.
local function _windows_path(path)
	if not (path:match("^%a:[\\/]") or path:sub(1, 2) == "\\\\") then
		return nil
	end
	return (path:gsub("/", "\\"))
end

-- Opens the last written report. Writes nothing; the report is refreshed by
-- SkillHistory after every recorded mission.
function M.open()
	local path = _report_path and _report_path()
	if not path then
		if _echo then
			_echo("BetterBots: skill report location unavailable")
		end
		return false
	end

	if _io then
		local probe = _io.open(path, "r")
		if not probe then
			if _echo then
				_echo("BetterBots: no skill report yet; finish a tracked mission first (" .. path .. ")")
			end
			return false
		end
		probe:close()
	end

	local opened = false
	local windows_path = _os and _os.execute and _windows_path(path)
	if windows_path then
		-- Application.open_url_in_browser ignores file:// URLs: under Proton it made no
		-- portal call while an https URL opened (2026-12-05 probe). `start` hands the
		-- file to the shell's .html handler: the default browser on Windows,
		-- winebrowser and xdg-open under Proton.
		local status = _os.execute('start "" "' .. windows_path .. '"')
		opened = status == 0 or status == true
		if opened then
			_log("skill_report:open", "skill report sent to the system browser: " .. windows_path)
		elseif _mod then
			_mod:warning(
				"BetterBots: skill report could not be opened (start returned "
					.. tostring(status)
					.. "); open "
					.. path
					.. " in a browser"
			)
		end
	end

	if _echo then
		_echo("BetterBots: skill report: " .. path)
	end

	return opened
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_io = deps.io
	_os = deps.os
	_report_path = deps.report_path
	_echo = deps.echo
end

return M
