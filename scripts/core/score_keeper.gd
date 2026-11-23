class_name ScoreKeeper
extends RefCounted
## Score, combo multiplier and in-memory high score.

const MAX_MULTIPLIER: int = 5
const KILLS_PER_MULTIPLIER: int = 3
const COMBO_WINDOW: float = 5.0

var score: int = 0
var high_score: int = 0
var combo: int = 0
var multiplier: int = 1
var combo_timer: float = 0.0


func register_kill(base_points: int) -> int:
	## Award points for one kill and return the multiplied amount.
	combo += 1
	multiplier = mini(1 + combo / KILLS_PER_MULTIPLIER, MAX_MULTIPLIER)
	combo_timer = COMBO_WINDOW
	var awarded: int = base_points * multiplier
	score += awarded
	_update_high_score()
	return awarded


func break_combo() -> void:
	## Called when the player is hit or too much time passes between kills.
	combo = 0
	multiplier = 1
	combo_timer = 0.0


func update_combo(delta: float) -> bool:
	## Age the combo window; report true on the tick that breaks an active combo.
	if combo <= 0 or delta <= 0.0 or not is_finite(delta):
		return false
	combo_timer -= delta
	if combo_timer > 0.0:
		return false
	break_combo()
	return true


func award_bonus(points: int) -> void:
	## Flat bonus (wave clear, pickup, survival).  Non-positive values are ignored.
	if points <= 0:
		return
	score += points
	_update_high_score()


func reset() -> void:
	## Reset the run score while preserving the session high score.
	score = 0
	combo = 0
	multiplier = 1
	combo_timer = 0.0


func _update_high_score() -> void:
	if score > high_score:
		high_score = score
