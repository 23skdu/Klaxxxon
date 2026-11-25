class_name Projectile
extends RefCounted
## A moving shot in world-grid space.  No Node, no scene tree, no renderer.

const DEFAULT_SPEED: float = 24.0
const DEFAULT_TTL: float = 3.0

var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var damage: int = 1
var ttl: float = DEFAULT_TTL
var active: bool = true


func _init(
		origin: Vector3 = Vector3.ZERO,
		direction: Vector3 = Vector3(0, 0, 1),
		speed: float = DEFAULT_SPEED,
		hit_damage: int = 1,
		lifetime: float = DEFAULT_TTL) -> void:
	reset(origin, direction, speed, hit_damage, lifetime)


func reset(
		origin: Vector3 = Vector3.ZERO,
		direction: Vector3 = Vector3(0, 0, 1),
		speed: float = DEFAULT_SPEED,
		hit_damage: int = 1,
		lifetime: float = DEFAULT_TTL) -> void:
	## Reinitialize a pooled projectile for steady-state zero-allocation combat.
	position = origin
	velocity = direction.normalized() * speed
	damage = hit_damage
	ttl = lifetime
	active = true


func advance(delta: float) -> void:
	## Integrate motion and lifetime.  Inactive shots are untouched.
	if not active:
		return
	position += velocity * delta
	ttl -= delta
	if ttl <= 0.0:
		active = false


func remaining_range() -> float:
	## How far the shot can still travel before expiring.
	return maxf(ttl, 0.0) * velocity.length()


func deactivate() -> void:
	## Mark the shot for removal without waiting for its TTL.
	active = false
