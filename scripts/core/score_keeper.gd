class_name ScoreKeeper
extends RefCounted
## Score, combo multiplier and in-memory high score.

const MAX_MULTIPLIER: int = 5
const KILLS_PER_MULTIPLIER: int = 3

var score: int = 0
var high_score: int = 0
var combo: int = 0
var multiplier: int = 1


func register_kill(base_points: int) -> int:
	## Award points for one kill and return the multiplied amount.
	combo += 1
	multiplier = mini(1 + combo / KILLS_PER_MULTIPLIER, MAX_MULTIPLIER)
	var awarded: int = base_points * multiplier
	score += awarded
	_update_high_score()
	return awarded


func break_combo() -> void:
	## Called when the player is hit or too much time passes between kills.
	combo = 0
	multiplier = 1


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


func _update_high_score() -> void:
	if score > high_score:
		high_score = score
