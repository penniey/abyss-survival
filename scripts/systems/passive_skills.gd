class_name PassiveSkills
extends RefCounted

## Valheim-style 1-100 skills-by-doing passive progression system.
## Purely passive stat multipliers (damage, stamina efficiency, gather yield)
## with a soft -5% death penalty protected by a No-Skill-Drain grace window.

signal xp_gained(skill_id: String, level: int, xp: float)
signal skill_leveled_up(skill_id: String, new_level: int)
signal death_penalty_applied

const SKILL_IDS: Array[String] = [
	"swords",
	"greatswords",
	"bows",
	"axes",
	"pickaxes",
	"blocking",
	"running",
	"gliding",
]

const MIN_LEVEL: int = 1
const MAX_LEVEL: int = 100
const DEATH_PENALTY_RATIO: float = 0.05
const NO_SKILL_DRAIN_DURATION_S: float = 600.0

const DAMAGE_MULT_MAX: float = 1.65
const STAMINA_MULT_MIN: float = 0.65
const GATHER_MULT_MAX: float = 1.80

var _skills: Dictionary = {}
var no_skill_drain_remaining_s: float = 0.0


func _init() -> void:
	reset()


func reset() -> void:
	_skills.clear()
	for skill_id: String in SKILL_IDS:
		_skills[skill_id] = {
			"level": MIN_LEVEL,
			"xp": 0.0,
		}
	no_skill_drain_remaining_s = 0.0


static func xp_for_next_level(level: int) -> float:
	var clamped: int = clampi(level, MIN_LEVEL, MAX_LEVEL)
	return roundf(20.0 + pow(float(clamped), 1.55) * 6.0)


static func is_valid_skill(skill_id: String) -> bool:
	return SKILL_IDS.has(skill_id.strip_edges().to_lower())


func add_xp(skill_id: String, xp: float) -> bool:
	var key: String = skill_id.strip_edges().to_lower()
	if not _skills.has(key):
		return false
	if not is_finite(xp) or xp <= 0.0:
		return false

	var entry: Dictionary = _skills[key] as Dictionary
	var level: int = clampi(int(entry.get("level", MIN_LEVEL)), MIN_LEVEL, MAX_LEVEL)
	if level >= MAX_LEVEL:
		entry["level"] = MAX_LEVEL
		entry["xp"] = 0.0
		return false

	var cur_xp: float = maxf(0.0, float(entry.get("xp", 0.0))) + xp
	var leveled_up: bool = false
	var need: float = xp_for_next_level(level)

	while level < MAX_LEVEL and cur_xp >= need:
		cur_xp -= need
		level += 1
		leveled_up = true
		need = xp_for_next_level(level)

	if level >= MAX_LEVEL:
		cur_xp = 0.0

	entry["level"] = level
	entry["xp"] = cur_xp
	xp_gained.emit(key, level, cur_xp)
	if leveled_up:
		skill_leveled_up.emit(key, level)
	return leveled_up


func get_level(skill_id: String) -> int:
	var key: String = skill_id.strip_edges().to_lower()
	if not _skills.has(key):
		return MIN_LEVEL
	return clampi(int((_skills[key] as Dictionary).get("level", MIN_LEVEL)), MIN_LEVEL, MAX_LEVEL)


func get_xp(skill_id: String) -> float:
	var key: String = skill_id.strip_edges().to_lower()
	if not _skills.has(key):
		return 0.0
	var val: float = float((_skills[key] as Dictionary).get("xp", 0.0))
	return val if (is_finite(val) and val > 0.0) else 0.0


func get_level_progress(skill_id: String) -> float:
	var key: String = skill_id.strip_edges().to_lower()
	if not _skills.has(key):
		return 0.0
	var level: int = get_level(key)
	if level >= MAX_LEVEL:
		return 1.0
	var need: float = maxf(1.0, xp_for_next_level(level))
	return clampf(get_xp(key) / need, 0.0, 1.0)


func _level_ratio(skill_id: String) -> float:
	var key: String = skill_id.strip_edges().to_lower()
	if not _skills.has(key):
		return 0.0
	var level: int = get_level(key)
	return float(level - MIN_LEVEL) / float(MAX_LEVEL - MIN_LEVEL)


func get_damage_mult(skill_id: String) -> float:
	return lerpf(1.0, DAMAGE_MULT_MAX, _level_ratio(skill_id))


func get_stamina_mult(skill_id: String) -> float:
	return lerpf(1.0, STAMINA_MULT_MIN, _level_ratio(skill_id))


func get_gather_mult(skill_id: String) -> float:
	return lerpf(1.0, GATHER_MULT_MAX, _level_ratio(skill_id))


func get_all_levels() -> Dictionary:
	var out: Dictionary = {}
	for skill_id: String in SKILL_IDS:
		out[skill_id] = get_level(skill_id)
	return out


func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if no_skill_drain_remaining_s > 0.0:
		no_skill_drain_remaining_s = maxf(0.0, no_skill_drain_remaining_s - delta)


func is_no_skill_drain_active() -> bool:
	return no_skill_drain_remaining_s > 0.0


func get_no_skill_drain_remaining_s() -> float:
	return no_skill_drain_remaining_s


func grant_no_skill_drain(duration_s: float = NO_SKILL_DRAIN_DURATION_S) -> void:
	if not is_finite(duration_s) or duration_s <= 0.0:
		return
	no_skill_drain_remaining_s = maxf(no_skill_drain_remaining_s, duration_s)


## Soft co-op death penalty: reduces each skill by 5% levels and resets partial XP,
## unless the No-Skill-Drain grace window is active. Activates grace on penalty.
func apply_death_penalty() -> bool:
	if is_no_skill_drain_active():
		return false

	for skill_id: String in SKILL_IDS:
		var entry: Dictionary = _skills[skill_id] as Dictionary
		var cur_level: int = clampi(int(entry.get("level", MIN_LEVEL)), MIN_LEVEL, MAX_LEVEL)
		var next_level: int = clampi(
			int(floorf(float(cur_level) * (1.0 - DEATH_PENALTY_RATIO))),
			MIN_LEVEL,
			MAX_LEVEL
		)
		entry["level"] = next_level
		entry["xp"] = 0.0

	no_skill_drain_remaining_s = NO_SKILL_DRAIN_DURATION_S
	death_penalty_applied.emit()
	return true


func to_dict() -> Dictionary:
	var skills_out: Dictionary = {}
	for skill_id: String in SKILL_IDS:
		var entry: Dictionary = _skills[skill_id] as Dictionary
		skills_out[skill_id] = {
			"level": clampi(int(entry.get("level", MIN_LEVEL)), MIN_LEVEL, MAX_LEVEL),
			"xp": get_xp(skill_id),
		}
	return {
		"skills": skills_out,
		"no_skill_drain_remaining_s": maxf(0.0, no_skill_drain_remaining_s),
	}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.is_empty():
		return

	var source_dict: Dictionary = d
	var raw_skills: Variant = d.get("skills", null)
	if raw_skills is Dictionary:
		source_dict = raw_skills as Dictionary

	for skill_id: String in SKILL_IDS:
		if not source_dict.has(skill_id):
			continue
		var raw_entry: Variant = source_dict[skill_id]
		if raw_entry is Dictionary:
			var ed: Dictionary = raw_entry as Dictionary
			var lvl_raw: Variant = ed.get("level", MIN_LEVEL)
			var lvl: int = MIN_LEVEL
			if typeof(lvl_raw) == TYPE_INT or typeof(lvl_raw) == TYPE_FLOAT:
				var lf: float = float(lvl_raw)
				if is_finite(lf):
					lvl = clampi(int(roundf(lf)), MIN_LEVEL, MAX_LEVEL)
			var xp_val: float = float(ed.get("xp", 0.0))
			var safe_xp: float = xp_val if (is_finite(xp_val) and xp_val > 0.0 and lvl < MAX_LEVEL) else 0.0
			_skills[skill_id] = {"level": lvl, "xp": safe_xp}
		elif typeof(raw_entry) == TYPE_INT or typeof(raw_entry) == TYPE_FLOAT:
			var lf: float = float(raw_entry)
			var lvl: int = clampi(int(roundf(lf)), MIN_LEVEL, MAX_LEVEL) if is_finite(lf) else MIN_LEVEL
			_skills[skill_id] = {"level": lvl, "xp": 0.0}

	var grace_raw: float = float(d.get("no_skill_drain_remaining_s", 0.0))
	no_skill_drain_remaining_s = maxf(0.0, grace_raw) if is_finite(grace_raw) else 0.0
