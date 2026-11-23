extends GutTest
## Unit tests for scoring, combo multipliers and high score.

const Keeper = preload("res://scripts/core/score_keeper.gd")


func test_register_kill() -> void:
	var score: ScoreKeeper = Keeper.new()
	assert_eq(score.register_kill(100), 100)
	assert_eq(score.combo, 1)
	assert_eq(score.multiplier, 1)
	assert_eq(score.register_kill(100), 100)
	assert_eq(score.score, 200)
	assert_eq(score.register_kill(100), 200)
	assert_eq(score.multiplier, 2)
	assert_eq(score.score, 400)
	assert_eq(score.high_score, 400)
	for i in range(20):
		score.register_kill(10)
	assert_eq(score.multiplier, Keeper.MAX_MULTIPLIER)


func test_break_combo() -> void:
	var score: ScoreKeeper = Keeper.new()
	score.register_kill(10)
	score.register_kill(10)
	score.register_kill(10)
	assert_eq(score.multiplier, 2)
	score.break_combo()
	assert_eq(score.combo, 0)
	assert_eq(score.multiplier, 1)
	assert_eq(score.score, 40)


func test_award_bonus() -> void:
	var score: ScoreKeeper = Keeper.new()
	score.award_bonus(0)
	score.award_bonus(-50)
	assert_eq(score.score, 0)
	score.award_bonus(250)
	assert_eq(score.score, 250)
	assert_eq(score.high_score, 250)


func test_reset() -> void:
	var score: ScoreKeeper = Keeper.new()
	score.register_kill(100)
	score.award_bonus(50)
	score.reset()
	assert_eq(score.score, 0)
	assert_eq(score.combo, 0)
	assert_eq(score.multiplier, 1)
	assert_eq(score.high_score, 150)
