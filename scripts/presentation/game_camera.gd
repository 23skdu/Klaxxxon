extends Camera2D
## Camera follow with forward lookahead, altitude framing and depth clamping.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Interpolation = preload("res://scripts/core/interpolation.gd")

var min_depth: float = 0.0
var max_depth: float = 64.0
var lookahead: float = 4.0


func configure(minimum_depth: float, maximum_depth: float, forward_lookahead: float) -> void:
	## Set the allowed depth window and how far ahead of the ship to look.
	min_depth = minimum_depth
	max_depth = maxf(maximum_depth, minimum_depth)
	lookahead = forward_lookahead


func follow(player: Vector3, smoothing_alpha: float = 1.0) -> void:
	## Move the camera toward the clamped focus point.
	var focus: Vector3 = Interpolation.camera_focus(player, lookahead, min_depth, max_depth)
	var target: Vector2 = Iso.project(focus)
	position = position.lerp(target, Interpolation.clamp_alpha(smoothing_alpha))
