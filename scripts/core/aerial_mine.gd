class_name AerialMine
extends RefCounted
## A mine left behind by the fighter that arms after a delay and detonates on contact.

const DEFAULT_TTL: float = 8.0
const DEFAULT_ARM_DELAY: float = 1.0
const DEFAULT_BLAST_RADIUS: float = 1.0

var position: Vector3 = Vector3.ZERO
var ttl: float = DEFAULT_TTL
var arm_delay: float = DEFAULT_ARM_DELAY
var blast_radius: float = DEFAULT_BLAST_RADIUS
var damage: int = 2
var active: bool = true
var armed: bool = false
var detonated: bool = false


func _init(
		mine_position: Vector3 = Vector3.ZERO,
		lifetime: float = DEFAULT_TTL,
		arm_time: float = DEFAULT_ARM_DELAY,
		radius: float = DEFAULT_BLAST_RADIUS,
		hit_damage: int = 2) -> void:
	position = mine_position
	ttl = maxf(lifetime, 0.0)
	arm_delay = maxf(arm_time, 0.0)
	blast_radius = maxf(radius, 0.0)
	damage = hit_damage
	armed = arm_delay <= 0.0


func advance(delta: float) -> void:
	## Age the mine, arm it after the delay, and expire it when TTL runs out.
	if not active or detonated:
		return
	if delta <= 0.0:
		return
	if not armed:
		arm_delay -= delta
		if arm_delay <= 0.0:
			armed = true
			arm_delay = 0.0
	ttl -= delta
	if ttl <= 0.0:
		active = false


func trigger() -> bool:
	## Detonate if armed; return true when a detonation occurs.
	if not active or not armed or detonated:
		return false
	detonated = true
	active = false
	return true


func remaining_ttl() -> float:
	return maxf(ttl, 0.0)


func is_armed() -> bool:
	return armed and active
