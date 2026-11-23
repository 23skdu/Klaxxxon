extends Control
## Full-screen overlays for PAUSED, GAME_OVER and VICTORY states.
##
## The overlay is inert: it only renders state and never drives transitions.

@onready var title_label: Label = $Title
@onready var hint_label: Label = $Hint
@onready var score_label: Label = $ScoreLabel


func show_for(state: int) -> void:
	## Show the matching message, or hide completely during play/menu states.
	match state:
		GameStateMachine.State.PAUSED:
			visible = true
			title_label.text = "PAUSED"
			hint_label.text = "P TO RESUME  |  ESC FOR MENU"
		GameStateMachine.State.GAME_OVER:
			visible = true
			title_label.text = "GAME OVER"
			hint_label.text = "R TO RESTART  |  ESC FOR MENU"
		GameStateMachine.State.VICTORY:
			visible = true
			title_label.text = "VICTORY"
			hint_label.text = "R TO RESTART  |  ESC FOR MENU"
		_:
			visible = false


func set_score(score: int, high_score: int) -> void:
	## Update the result score line shown on end screens.
	score_label.text = "SCORE %06d   HI %06d" % [score, high_score]


func hide_overlay() -> void:
	visible = false
