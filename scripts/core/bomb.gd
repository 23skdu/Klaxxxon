class_name Bomb
extends RefCounted
## A dropped bomb that falls under gravity and detonates after its fuse or on impact.

const DEFAULT_FUSE: float = 2.0
const DEFAULT_BLAST_RADIUS: float = 1.5
const DEFAULT_GRAVITY: float = 6.0

var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var fuse: float = DEFAULT_FUSE
var blast_radius: float = DEFAULT_BLAST_RADIUS
var damage: int = 2
var gravity: float = DEFAULT_GRAVITY
var active: bool = true
var exploded: bool = false


func _init(
		origin: Vector3 = Vector3.ZERO,
		initial_velocity: Vector3 = Vector3.ZERO,
		fuse_time: float = DEFAULT_FUSE,
		radius: float = DEFAULT_BLAST_RADIUS,
		hit_damage: int = 2,
		grav: float = DEFAULT_GRAVITY) -> void:
	position = origin
	velocity = initial_velocity
	fuse = maxf(fuse_time, 0.0)
	blast_radius = maxf(radius, 0.0)
	damage = hit_damage
	gravity = grav


func advance(delta: float) -> void:
	## Integrate gravity and fuse; mark exploded when the fuse expires.
	if not active or exploded:
		return
	if delta <= 0.0:
		return
	velocity.y -= gravity * delta
	position += velocity * delta
	fuse -= delta
	if fuse <= 0.0:
		exploded = true
		active = false


func remaining_fuse() -> float:
	return maxf(fuse, 0.0)


func detonate() -> void:
	## Force an immediate explosion.
	if active:
		exploded = true
		active = false


func deactivate() -> void:
	active = false
	exploded = false
