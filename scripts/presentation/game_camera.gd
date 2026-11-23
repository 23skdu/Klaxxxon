extends Camera2D
## Camera follow with frame-rate independent smoothing, altitude framing and
## configurable forward lookahead.
##
## The focus depth is clamped by `configure()`, while altitude reduces zoom a
## little so high-altitude enemies remain readable.  Reduced motion snaps
## directly to the computed focus instead of easing into it.

const Iso = preload("res://scripts/core/iso_projection.gd")
const InterpolationLib = preload("res://scripts/core/interpolation.gd")

const SMOOTHING_RATE: float = 12.0
const ALTITUDE_FOLLOW: float = 0.6
const ALTITUDE_ZOOM_STEP: float = 0.06
const MIN_ZOOM: float = 0.78

var min_depth: float = 0.0
var max_depth: float = 64.0
var lookahead: float = 4.0


func configure(minimum_depth: float, maximum_depth: float, forward_lookahead: float) -> void:
	## Set the allowed depth window and how far ahead of the ship to look.
	min_depth = minimum_depth
	max_depth = maxf(maximum_depth, minimum_depth)
	lookahead = maxf(forward_lookahead, 0.0)


func follow(player: Vector3, delta: float, reduced_motion: bool = false) -> void:
	## Ease toward the focus point using a delta-time-safe exponential alpha.
	var focus: Vector3 = InterpolationLib.camera_focus(player, lookahead, min_depth, max_depth)
	focus.y = player.y * ALTITUDE_FOLLOW
	var target: Vector2 = Iso.project(focus)
	var alpha: float = 1.0 if reduced_motion \
		else InterpolationLib.exponential_alpha(delta, SMOOTHING_RATE)
	position = position.lerp(target, InterpolationLib.clamp_alpha(alpha))
	var altitude: float = clampf(player.y, 0.0, 2.0)
	var zoom_value: float = maxf(1.0 - altitude * ALTITUDE_ZOOM_STEP, MIN_ZOOM)
	var zoom_alpha: float = 1.0 if reduced_motion else alpha
	zoom = zoom.lerp(Vector2.ONE * zoom_value, InterpolationLib.clamp_alpha(zoom_alpha))
