extends Control
## Lightweight arcade HUD.
##
## Renders a plain snapshot dictionary so the view never mutates gameplay state.
## Bars and labels are driven by ratios/flags computed in the core HudModel.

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
	score_label.text = "SCORE %06d" % int(data.get("score", 0))
	high_label.text = "HI %06d" % int(data.get("high_score", 0))
	var combo: int = int(data.get("combo", 0))
	var multiplier: int = maxi(int(data.get("multiplier", 1)), 1)
	combo_label.text = "" if combo < 2 else "COMBO %d x%d" % [combo, multiplier]
	var total: int = maxi(int(data.get("total_waves", 1)), 1)
	wave_label.text = "WAVE %d/%d" % [int(data.get("wave", 0)), total]
	enemies_label.text = "ENEMIES %d" % int(data.get("enemies_remaining", 0))

	shield_bar.max_value = 1.0
	shield_bar.value = clampf(float(data.get("shield_ratio", 0.0)), 0.0, 1.0)
	fuel_bar.max_value = 1.0
	fuel_bar.value = clampf(float(data.get("fuel_ratio", 0.0)), 0.0, 1.0)

	var parts: PackedStringArray = PackedStringArray()
	for flag in data.get("status_flags", []):
		parts.append(str(flag))
	alert_label.text = "  ".join(parts)
	var captions: Array = data.get("captions", [])
	caption_label.text = str(captions.back()) if not captions.is_empty() else ""
