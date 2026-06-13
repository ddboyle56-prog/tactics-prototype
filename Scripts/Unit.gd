class_name Unit
extends Node2D

const SIZE := 56

@export var team: int = 0
var grid_pos: Vector2i = Vector2i.ZERO
var max_hp: int = 6
var hp: int = 6
var move_range: int = 3

func _ready() -> void:
	hp = max_hp
	queue_redraw()

func _draw() -> void:
	var col := Color(0.4, 0.7, 1.0) if team == 0 else Color(1.0, 0.4, 0.4)
	var half := SIZE / 2.0
	draw_rect(Rect2(-half, -half, SIZE, SIZE), col)
	draw_rect(Rect2(-half, -half, SIZE, SIZE), Color.BLACK, false, 2.0)

func is_alive() -> bool:
	return hp > 0

func take_damage(amount: int) -> void:
	hp = max(hp - amount, 0)
	print("%s takes %d (hp %d/%d)" % ["Player" if team == 0 else "Enemy", amount, hp, max_hp])
	var t := create_tween()
	modulate = Color(2, 2, 2)
	t.tween_property(self, "modulate", Color.WHITE, 0.2)

func move_to(world_pos: Vector2) -> void:
	var t := create_tween()
	t.tween_property(self, "position", world_pos, 0.12)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished

func snap_to(world_pos: Vector2) -> void:
	var t := create_tween()
	t.tween_property(self, "position", world_pos, 0.06).set_trans(Tween.TRANS_LINEAR)
	await t.finished

func die() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.25)
	await t.finished
	queue_free()
