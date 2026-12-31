class_name RestedComfort
extends RefCounted

## Valheim-style Comfort & Rested buff calculator.
## Resting sheltered near a lit fire for 10 seconds grants the Rested buff
## (+50% stamina regen, +25% HP regen) lasting (8 + comfort * 2) minutes.

signal rested_gained(comfort: int, duration_s: float)
signal rested_expired

const COMFORT_SHELTER: int = 1
const COMFORT_LIT_FIRE: int = 2
const COMFORT_ITEM_SCORES: Dictionary = {
	"bed": 1,
	"camp_chair": 1,
	"banner": 1,
	"trophy_shrine": 2,
}

const RESTING_TRIGGER_S: float = 10.0
const BASE_DURATION_MIN: float = 8.0
const MIN_PER_COMFORT: float = 2.0
const RESTED_STAMINA_REGEN_MULT: float = 1.50
const RESTED_HP_REGEN_MULT: float = 1.25

var _comfort: int = 0
var _resting_progress_s: float = 0.0
var _rested_remaining_s: float = 0.0
var _rested_comfort: int = 0
var _is_resting: bool = false


static func compute_comfort(
	sheltered: bool,
	near_fire: bool,
	comfort_items: Array[String]
) -> int:
	var score: int = 0
	if sheltered:
		score += COMFORT_SHELTER
	if near_fire:
		score += COMFORT_LIT_FIRE
	var counted: Dictionary = {}
	for raw_item: String in comfort_items:
		var item_key: String = raw_item.strip_edges().to_lower()
		if item_key.is_empty() or counted.has(item_key):
			continue
		if COMFORT_ITEM_SCORES.has(item_key):
			counted[item_key] = true
			score += int(COMFORT_ITEM_SCORES[item_key])
	return score


static func get_rested_duration_for_comfort(comfort_score: int) -> float:
	var clamped: int = maxi(0, comfort_score)
	return (BASE_DURATION_MIN + float(clamped) * MIN_PER_COMFORT) * 60.0


func tick(
	delta: float,
	sheltered: bool,
	near_fire: bool,
	comfort_items: Array[String] = []
) -> void:
	_comfort = compute_comfort(sheltered, near_fire, comfort_items)
	var resting_now: bool = sheltered and near_fire
	_is_resting = resting_now

	if not is_finite(delta) or delta <= 0.0:
		return

	if resting_now:
		_resting_progress_s = minf(RESTING_TRIGGER_S, _resting_progress_s + delta)
		if _resting_progress_s >= RESTING_TRIGGER_S:
			var target_dur: float = get_rested_duration_for_comfort(_comfort)
			var was_rested: bool = _rested_remaining_s > 0.0
			if not was_rested or target_dur > _rested_remaining_s + 0.001:
				_rested_remaining_s = target_dur
				_rested_comfort = _comfort
				rested_gained.emit(_comfort, target_dur)
		return

	_resting_progress_s = 0.0
	if _rested_remaining_s > 0.0:
		_rested_remaining_s = maxf(0.0, _rested_remaining_s - delta)
		if _rested_remaining_s <= 0.0:
			_rested_comfort = 0
			rested_expired.emit()


func is_rested() -> bool:
	return _rested_remaining_s > 0.0


func is_resting() -> bool:
	return _is_resting


func get_resting_progress() -> float:
	return clampf(_resting_progress_s / RESTING_TRIGGER_S, 0.0, 1.0)


func get_comfort() -> int:
	return _comfort


func get_rested_comfort() -> int:
	return _rested_comfort if is_rested() else 0


func get_rested_remaining_s() -> float:
	return _rested_remaining_s


func get_stamina_regen_mult() -> float:
	return RESTED_STAMINA_REGEN_MULT if is_rested() else 1.0


func get_hp_regen_mult() -> float:
	return RESTED_HP_REGEN_MULT if is_rested() else 1.0


func clear() -> void:
	_comfort = 0
	_resting_progress_s = 0.0
	_rested_remaining_s = 0.0
	_rested_comfort = 0
	_is_resting = false


func to_dict() -> Dictionary:
	return {
		"comfort": _comfort,
		"resting_progress_s": _resting_progress_s,
		"rested_remaining_s": _rested_remaining_s,
		"rested_comfort": _rested_comfort,
	}


func from_dict(d: Dictionary) -> void:
	var c_val: Variant = d.get("comfort", 0)
	_comfort = maxi(0, int(c_val)) if (typeof(c_val) == TYPE_INT or typeof(c_val) == TYPE_FLOAT) else 0

	var prog: float = float(d.get("resting_progress_s", 0.0))
	_resting_progress_s = clampf(prog, 0.0, RESTING_TRIGGER_S) if is_finite(prog) else 0.0

	var rem: float = float(d.get("rested_remaining_s", 0.0))
	_rested_remaining_s = maxf(0.0, rem) if is_finite(rem) else 0.0

	var rc_val: Variant = d.get("rested_comfort", 0)
	var rc: int = maxi(0, int(rc_val)) if (typeof(rc_val) == TYPE_INT or typeof(rc_val) == TYPE_FLOAT) else 0
	_rested_comfort = rc if _rested_remaining_s > 0.0 else 0
	_is_resting = false
