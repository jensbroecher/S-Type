class_name BossHardpoint
extends Area3D

## Shootable weak point on the dreadnought (railgun turret or belly reactor).
## Bullets call take_damage(); the owning boss decides how the hit resolves.

var boss: Node = null
var turret: Node = null
var kind: String = "turret"  # "turret" | "reactor"
var hp: int = 1
var max_hp: int = 1
var alive: bool = true


func _ready() -> void:
	add_to_group("boss_hardpoint")
	body_entered.connect(_on_body_entered)


func take_damage(amount: int) -> void:
	if not alive or boss == null or not is_instance_valid(boss):
		return
	boss.damage_hardpoint(self, amount)


func disable() -> void:
	alive = false
	monitoring = false
	set_deferred("monitorable", false)
	set_deferred("monitoring", false)


## Temporarily turns the hardpoint off (used while the ship is cloaked during
## its opening flyover) without consuming its HP.
func set_enabled(enabled: bool) -> void:
	if not alive:
		return
	set_deferred("monitoring", enabled)
	set_deferred("monitorable", enabled)
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", not enabled)


func _on_body_entered(body: Node3D) -> void:
	if not alive:
		return
	if body.name == "Player" and body.has_method("take_hit"):
		body.take_hit(1)
