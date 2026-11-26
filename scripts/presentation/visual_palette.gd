extends RefCounted
## Shared palette and shape coding for every gameplay view.
##
## Accessibility palettes are applied through one lookup so color never becomes
## the only carrier of gameplay meaning: `shape()` returns a stable silhouette
## id for each entity kind and altitude band.

const ROLE_COLORS: Dictionary = {
	"player": Color(0.35, 0.95, 1.0, 1.0),
	"floor": Color(0.055, 0.13, 0.26, 1.0),
	"wall": Color(0.10, 0.34, 0.48, 1.0),
	"wall_edge": Color(0.45, 0.93, 1.0, 0.8),
	"window": Color(1.0, 0.78, 0.32, 0.9),
	"shot": Color(1.0, 0.95, 0.55, 1.0),
	"enemy_shot": Color(1.0, 0.35, 0.30, 1.0),
	"tracer": Color(1.0, 0.35, 0.30, 1.0),
	"bomb": Color(0.40, 0.85, 1.0, 1.0),
	"mine": Color(0.55, 1.0, 0.65, 1.0),
	"popup": Color(1.0, 0.95, 0.45, 1.0),
	"warning": Color(1.0, 0.55, 0.25, 1.0),
	"shadow": Color(0.0, 0.0, 0.0, 0.35),
	"enemy_scout": Color(0.95, 0.55, 0.25, 1.0),
	"enemy_gunner": Color(1.0, 0.30, 0.35, 1.0),
	"enemy_escort": Color(0.85, 0.45, 1.0, 1.0),
	"enemy_boss": Color(1.0, 0.85, 0.20, 1.0),
	"enemy_space_bird": Color(1.0, 0.42, 0.08, 1.0),
	"phoenix_wing": Color(1.0, 0.72, 0.12, 1.0),
	"fireball_core": Color(1.0, 0.95, 0.48, 1.0),
	"fireball_glow": Color(1.0, 0.28, 0.05, 0.85),
	"hazard_mine": Color(1.0, 0.35, 0.30, 1.0),
	"hazard_gate": Color(1.0, 0.75, 0.25, 1.0),
	"hazard_silo": Color(1.0, 0.50, 0.18, 1.0),
	"hazard_volcano": Color(1.0, 0.32, 0.08, 1.0),
	"lava_core": Color(1.0, 0.94, 0.42, 1.0),
	"lava_glow": Color(1.0, 0.30, 0.04, 0.92),
	"pickup_fuel": Color(0.40, 0.90, 1.0, 1.0),
	"pickup_shield": Color(0.45, 1.0, 0.70, 1.0),
	"pickup_rapid_fire": Color(1.0, 0.70, 0.25, 1.0),
	"pickup_score": Color(1.0, 0.90, 0.40, 1.0),
}

const PALETTE_TINTS: Dictionary = {
	"default": Color(1.0, 1.0, 1.0, 1.0),
	"deuteranopia": Color(1.0, 0.86, 0.72, 1.0),
	"protanopia": Color(0.80, 0.92, 1.0, 1.0),
	"tritanopia": Color(1.0, 0.78, 0.92, 1.0),
}

const SHAPES: Dictionary = {
	"scout": "diamond", "gunner": "square", "escort": "triangle",
	"boss": "hexagon", "space_bird": "phoenix", "mine": "ring",
	"gate": "bar", "silo": "silo", "volcano": "volcano", "fuel": "droplet",
	"shield": "shield", "rapid_fire": "arrow", "score": "star", "player": "ship",
}


static func tint(palette: String) -> Color:
	## Tint applied to backdrop textures for the selected palette.
	return PALETTE_TINTS.get(palette, PALETTE_TINTS["default"])


static func color(palette: String, role: String) -> Color:
	## Role color adjusted for the selected colorblind palette.
	var base: Color = ROLE_COLORS.get(role, ROLE_COLORS["player"])
	var bias: Color = tint(palette)
	return Color(
		clampf(base.r * bias.r, 0.0, 1.0),
		clampf(base.g * bias.g, 0.0, 1.0),
		clampf(base.b * bias.b, 0.0, 1.0),
		base.a)


static func shape(kind: String) -> String:
	## Stable non-color code for an entity kind, including altitude suffixes.
	var base: String = kind
	if base.begins_with("altitude_"):
		base = "scout"
	return SHAPES.get(base, "diamond")


static func altitude_mark(altitude: int) -> String:
	## Caption/silhouette suffix so altitude is readable without color.
	return ["LOW", "MID", "HIGH"][clampi(altitude, 0, 2)]
