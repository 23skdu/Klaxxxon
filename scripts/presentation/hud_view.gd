extends Control
## Lightweight arcade HUD.
##
## Renders a plain snapshot dictionary so the view never mutates gameplay state.
## Bars and labels are driven by ratios/flags computed in the core HudModel and
## only mutate text/values when changed to avoid redundant layout churn.

@onready var score_label: Label = $ScoreLabel
@onready var high_label: Label = $HighLabel
@onready var combo_label: Label = $ComboLabel
@onready var wave_label: Label = $WaveLabel
@onready var enemies_label: Label = $EnemiesLabel
@onready var shield_bar: ProgressBar = $ShieldBar
@onready var fuel_bar: ProgressBar = $FuelBar
@onready var alert_label: Label = $AlertLabel
@onready var caption_label: Label = $CaptionLabel


func render(data: Dictionary) -> void:
	## Refresh every HUD element from a snapshot dictionary.
	var score_str: String = str(data.get("score_text", "SCORE %06d" % int(data.get("score", 0))))
	_set_text(score_label, score_str)
	_set_text(high_label, "HI %06d" % int(data.get("high_score", 0)))
	var combo: int = int(data.get("combo", 0))
	var multiplier: int = maxi(int(data.get("multiplier", 1)), 1)
	var default_combo: String = "" if combo < 2 else "COMBO %d x%d" % [combo, multiplier]
	_set_text(combo_label, str(data.get("combo_text", default_combo)))
	var total: int = maxi(int(data.get("total_waves", 1)), 1)
	var default_wave: String = "WAVE %d/%d" % [int(data.get("wave", 0)), total]
	_set_text(wave_label, str(data.get("wave_text", default_wave)))
	_set_text(enemies_label, "ENEMIES %d" % int(data.get("enemies_remaining", 0)))

	shield_bar.max_value = 1.0
	var next_shield: float = clampf(float(data.get("shield_ratio", 0.0)), 0.0, 1.0)
	if not is_equal_approx(shield_bar.value, next_shield):
		shield_bar.value = next_shield
	fuel_bar.max_value = 1.0
	var next_fuel: float = clampf(float(data.get("fuel_ratio", 0.0)), 0.0, 1.0)
	if not is_equal_approx(fuel_bar.value, next_fuel):
		fuel_bar.value = next_fuel

	var parts: PackedStringArray = PackedStringArray()
	for flag in data.get("status_flags", []):
		parts.append(str(flag))
	_set_text(alert_label, "  ".join(parts))
	var captions: Array = data.get("captions", [])
	_set_text(caption_label, str(captions.back()) if not captions.is_empty() else "")


func _set_text(label: Label, value: String) -> void:
	if label.text != value:
		label.text = value
