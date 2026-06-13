extends Node2D

const TILE := 64
const GRID_W := 8
const GRID_H := 6
const ORIGIN := Vector2(80, 80)

const DODGE_TIME := 2.0
const DODGE_STEPS := 3
const ATTACK_DMG := 3
const COUNTER_DMG := 5
var _dodge_total_time: float = DODGE_TIME
var safe_cells: Array[Vector2i] = []

var turn_manager: TurnManager
var player_unit: Unit
var enemy_unit: Unit
var units: Array[Unit] = []

var player_moved: bool = false
var player_acted: bool = false

var reachable_cells: Array[Vector2i] = []
var hovered_cell: Vector2i = Vector2i(-1, -1)
var input_locked: bool = false
var result_text: String = ""

var telegraph_cells: Array[Vector2i] = []
var parry_cell: Vector2i = Vector2i(-1, -1)
var dodge_active: bool = false
var dodge_time_left: float = 0.0
var dodge_steps_left: int = 0
var _dodge_moving: bool = false
var telegraph_flash: float = 0.0
var _pending_kind: AttackKind = AttackKind.PLUS

enum AttackKind { PLUS, BREATH, CHARGE }
const BREATH_DEPTH := 2
const CHARGE_TIME := 3.0
const CHARGE_STEPS := 4

signal dodge_finished

func _ready() -> void:
	turn_manager = TurnManager.new()
	add_child(turn_manager)
	turn_manager.board = self
	player_unit = _spawn_unit(Vector2i(2, 3), 0)
	enemy_unit = _spawn_unit(Vector2i(6, 3), 1)
	enemy_unit.max_hp = 9
	enemy_unit.hp = 9
	enemy_unit.move_range = 2
	turn_manager.player_units = [player_unit]
	turn_manager.enemy_units = [enemy_unit]
	turn_manager.phase_changed.connect(_on_phase_changed)
	turn_manager.start_game()

func _spawn_unit(cell: Vector2i, team: int) -> Unit:
	var u := Unit.new()
	u.team = team
	u.grid_pos = cell
	add_child(u)
	u.position = cell_to_world(cell)
	units.append(u)
	return u

# --- coords ---
func cell_to_world(cell: Vector2i) -> Vector2:
	return ORIGIN + Vector2(cell.x * TILE + TILE / 2.0, cell.y * TILE + TILE / 2.0)

func world_to_cell(world: Vector2) -> Vector2i:
	var local := world - ORIGIN
	return Vector2i(int(local.x / TILE), int(local.y / TILE))

func on_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_W and cell.y >= 0 and cell.y < GRID_H

func unit_at(cell: Vector2i) -> Unit:
	for u in units:
		if is_instance_valid(u) and u.is_alive() and u.grid_pos == cell:
			return u
	return null

# --- phases ---
func _on_phase_changed(_p) -> void:
	if turn_manager.phase != TurnManager.Phase.PLAYER_TURN:
		reachable_cells = []
	queue_redraw()

func begin_player_turn() -> void:
	player_moved = false
	player_acted = false
	_recompute_reachable()
	queue_redraw()

func _recompute_reachable() -> void:
	reachable_cells = []
	if player_moved or not is_instance_valid(player_unit) or not player_unit.is_alive():
		return
	for y in GRID_H:
		for x in GRID_W:
			var c := Vector2i(x, y)
			var dist: int = abs(c.x - player_unit.grid_pos.x) + abs(c.y - player_unit.grid_pos.y)
			if dist > 0 and dist <= player_unit.move_range and unit_at(c) == null:
				reachable_cells.append(c)

# --- input ---
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hc := world_to_cell(get_global_mouse_position())
		if hc != hovered_cell:
			hovered_cell = hc
			queue_redraw()

	if dodge_active:
		if event is InputEventKey and event.pressed and not event.echo:
			var dir := _wasd_dir(event.keycode)
			if dir != Vector2i.ZERO:
				_try_dodge_step(dir)
		return

	if turn_manager.phase != TurnManager.Phase.PLAYER_TURN or input_locked:
		return
	if not is_instance_valid(player_unit) or not player_unit.is_alive():
		return

	if event.is_action_pressed("ui_accept"):
		turn_manager.end_player_turn()
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c := world_to_cell(get_global_mouse_position())
		if not on_grid(c):
			return
		var target := unit_at(c)
		if target != null and target.team == 1 and _adjacent(player_unit.grid_pos, c) and not player_acted:
			_attack(target)
		elif reachable_cells.has(c) and not player_moved:
			_move_player(c)

func _wasd_dir(keycode: int) -> Vector2i:
	match keycode:
		KEY_W, KEY_UP: return Vector2i(0, -1)
		KEY_S, KEY_DOWN: return Vector2i(0, 1)
		KEY_A, KEY_LEFT: return Vector2i(-1, 0)
		KEY_D, KEY_RIGHT: return Vector2i(1, 0)
	return Vector2i.ZERO

func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return abs(a.x - b.x) + abs(a.y - b.y) == 1

func _move_player(cell: Vector2i) -> void:
	input_locked = true
	reachable_cells = []
	queue_redraw()
	await player_unit.move_to(cell_to_world(cell))
	player_unit.grid_pos = cell
	player_moved = true
	input_locked = false
	_recompute_reachable()
	queue_redraw()

func _attack(target: Unit) -> void:
	input_locked = true
	player_acted = true
	target.take_damage(ATTACK_DMG)
	await get_tree().create_timer(0.15).timeout
	if not target.is_alive():
		_kill(target)
		turn_manager._check_end()
	input_locked = false
	queue_redraw()

# --- enemy turn hooks ---
func enemy_move(enemy: Unit) -> void:
	for _i in range(enemy.move_range):
		var nxt := _step_toward(enemy, player_unit.grid_pos)
		if nxt == enemy.grid_pos:
			break
		await enemy.move_to(cell_to_world(nxt))
		enemy.grid_pos = nxt

func _step_toward(enemy: Unit, target: Vector2i) -> Vector2i:
	var diff: Vector2i = target - enemy.grid_pos
	var sx: int = sign(diff.x)
	var sy: int = sign(diff.y)
	var cand: Array[Vector2i] = []
	if abs(diff.x) >= abs(diff.y):
		if sx != 0: cand.append(enemy.grid_pos + Vector2i(sx, 0))
		if sy != 0: cand.append(enemy.grid_pos + Vector2i(0, sy))
	else:
		if sy != 0: cand.append(enemy.grid_pos + Vector2i(0, sy))
		if sx != 0: cand.append(enemy.grid_pos + Vector2i(sx, 0))
	for c in cand:
		if on_grid(c) and unit_at(c) == null:
			return c
	return enemy.grid_pos

func choose_attack(_enemy: Unit) -> int:
	var r: int = randi() % 3
	if r == 0:
		_pending_kind = AttackKind.PLUS
	elif r == 1:
		_pending_kind = AttackKind.BREATH
	else:
		_pending_kind = AttackKind.CHARGE
	return 2 if _pending_kind == AttackKind.BREATH else 1

func make_stage_intent(enemy: Unit, stage: int) -> Dictionary:
	match _pending_kind:
		AttackKind.BREATH:
			return _breath_intent(enemy, stage)
		AttackKind.CHARGE:
			return _charge_intent(enemy)
		_:
			return _plus_intent(enemy)

func _charge_intent(enemy: Unit) -> Dictionary:
	# The whole board is danger except a small safe pocket you must scramble into.
	var center: Vector2i = _safe_pocket_center(enemy)
	var safe: Array[Vector2i] = [center]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = center + d
		if on_grid(c):
			safe.append(c)
	var cells: Array[Vector2i] = []
	for y in GRID_H:
		for x in GRID_W:
			var cc := Vector2i(x, y)
			if not safe.has(cc):
				cells.append(cc)
	var intent := _finish_intent(enemy, cells, Vector2i(-1, -1), "CHARGED NOVA")
	safe_cells = safe
	intent["windup"] = 1.0           # long charge-up before the window opens
	intent["dodge_time"] = CHARGE_TIME
	intent["dodge_steps"] = CHARGE_STEPS
	queue_redraw()
	return intent

func _safe_pocket_center(enemy: Unit) -> Vector2i:
	# A pocket 2-3 tiles from the player — far enough to force a scramble,
	# near enough to reach inside the step budget.
	var p: Vector2i = player_unit.grid_pos
	for _attempt in range(20):
		var ox: int = randi() % 5 - 2
		var oy: int = randi() % 5 - 2
		var d: int = abs(ox) + abs(oy)
		if d < 2 or d > 3:
			continue
		var c: Vector2i = p + Vector2i(ox, oy)
		if on_grid(c) and c != enemy.grid_pos:
			return c
	for d2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c2: Vector2i = p + d2
		if on_grid(c2) and c2 != enemy.grid_pos:
			return c2
	return p

func _finish_intent(enemy: Unit, cells: Array[Vector2i], pc: Vector2i, move_name: String) -> Dictionary:
	telegraph_cells = cells
	parry_cell = pc
	telegraph_flash = 0.0
	print("Enemy telegraphs %s ; parry tile %s" % [move_name, pc])
	queue_redraw()
	return { "attacker": enemy, "cells": cells, "parry": pc, "damage": ATTACK_DMG }

func _plus_intent(enemy: Unit) -> Dictionary:
	var center: Vector2i = player_unit.grid_pos
	var cells: Array[Vector2i] = [center]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = center + d
		if on_grid(c):
			cells.append(c)
	var dx: int = sign(enemy.grid_pos.x - center.x)
	var dy: int = sign(enemy.grid_pos.y - center.y)
	if dx == 0: dx = 1
	if dy == 0: dy = -1
	var pc: Vector2i = center + Vector2i(dx, dy)
	if not on_grid(pc) or unit_at(pc) != null:
		pc = _fallback_parry(center)
	return _finish_intent(enemy, cells, pc, "Plus Strike")

func _breath_intent(enemy: Unit, stage: int) -> Dictionary:
	# Re-aims at the player's CURRENT tile each sweep — so sweep 2 tracks your dodge.
	var origin: Vector2i = enemy.grid_pos
	var dir: Vector2i = _primary_dir(player_unit.grid_pos - origin)
	var perp: Vector2i = Vector2i(dir.y, dir.x)
	var cells: Array[Vector2i] = []
	for depth in range(1, BREATH_DEPTH + 1):
		var half: int = depth - 1
		for j in range(-half, half + 1):
			var c: Vector2i = origin + dir * depth + perp * j
			if on_grid(c) and not cells.has(c):
				cells.append(c)
	# Parry only on the final sweep: slip to the dragon's flank and counter.
	var pc: Vector2i = Vector2i(-1, -1)
	if stage == 1:
		pc = origin + perp
		if not on_grid(pc) or unit_at(pc) != null:
			pc = origin - perp
		if not on_grid(pc) or unit_at(pc) != null:
			pc = _fallback_parry(player_unit.grid_pos)
	return _finish_intent(enemy, cells, pc, "Dragon Breath (sweep %d/2)" % (stage + 1))

func stage_gap() -> void:
	await get_tree().create_timer(0.4).timeout
	
func _primary_dir(diff: Vector2i) -> Vector2i:
	if abs(diff.x) >= abs(diff.y):
		return Vector2i(sign(diff.x), 0) if diff.x != 0 else Vector2i(1, 0)
	return Vector2i(0, sign(diff.y)) if diff.y != 0 else Vector2i(0, 1)

func _fallback_parry(center: Vector2i) -> Vector2i:
	for d in [Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		var c: Vector2i = center + d
		if on_grid(c) and unit_at(c) == null:
			return c
	return Vector2i(-1, -1)

func run_dodge_window(intent: Dictionary) -> void:
	dodge_steps_left = intent.get("dodge_steps", DODGE_STEPS)
	dodge_time_left = intent.get("dodge_time", DODGE_TIME)
	_dodge_total_time = dodge_time_left
	dodge_active = true
	queue_redraw()
	await dodge_finished
	dodge_active = false
	queue_redraw()

func _process(delta: float) -> void:
	var need_redraw := false
	if telegraph_cells.size() > 0:
		telegraph_flash += delta
		need_redraw = true
	if dodge_active:
		dodge_time_left -= delta
		need_redraw = true
		if dodge_time_left <= 0.0:
			dodge_time_left = 0.0
			dodge_active = false
			dodge_finished.emit()
	if need_redraw:
		queue_redraw()

func windup(intent: Dictionary) -> void:
	var t: float = intent.get("windup", 0.0)
	if t > 0.0:
		await get_tree().create_timer(t).timeout

func _try_dodge_step(dir: Vector2i) -> void:
	if _dodge_moving or dodge_steps_left <= 0:
		return
	var target: Vector2i = player_unit.grid_pos + dir
	if not on_grid(target) or unit_at(target) != null:
		return
	_dodge_moving = true
	dodge_steps_left -= 1
	await player_unit.snap_to(cell_to_world(target))
	player_unit.grid_pos = target
	_dodge_moving = false
	queue_redraw()

func resolve_intent(intent: Dictionary) -> void:
	var atk: Unit = intent["attacker"]
	var cells: Array = intent["cells"]
	var pc: Vector2i = intent["parry"]
	var dmg: int = intent["damage"]
	var final_cell: Vector2i = player_unit.grid_pos
	await get_tree().create_timer(0.1).timeout

	if final_cell == pc:
		print("PARRY! Negated and countered for %d" % COUNTER_DMG)
		if is_instance_valid(atk) and atk.is_alive():
			atk.take_damage(COUNTER_DMG)
			if not atk.is_alive():
				_kill(atk)
	elif cells.has(final_cell):
		print("HIT for %d" % dmg)
		player_unit.take_damage(dmg)
		if not player_unit.is_alive():
			_kill(player_unit)
	else:
		print("Dodged clean.")
	await get_tree().create_timer(0.15).timeout

func clear_telegraph() -> void:
	telegraph_cells = []
	safe_cells = []
	parry_cell = Vector2i(-1, -1)
	queue_redraw()

func _kill(u: Unit) -> void:
	units.erase(u)
	turn_manager.player_units.erase(u)
	turn_manager.enemy_units.erase(u)
	u.die()

func show_result(player_won: bool) -> void:
	result_text = "VICTORY" if player_won else "DEFEAT"
	telegraph_cells = []
	reachable_cells = []
	dodge_active = false
	queue_redraw()

# --- render ---
func _draw() -> void:
	for y in GRID_H:
		for x in GRID_W:
			var r := _cell_rect(Vector2i(x, y))
			draw_rect(r, Color(0.15, 0.16, 0.2))
			draw_rect(r, Color(0.3, 0.32, 0.4), false, 1.0)
	for c in reachable_cells:
		draw_rect(_cell_rect(c), Color(0.3, 0.7, 1.0, 0.22))
	var pulse: float = 0.5 + 0.5 * sin(telegraph_flash * 8.0)
	for c in safe_cells:
		draw_rect(_cell_rect(c), Color(0.2, 0.8, 0.4, 0.28))
	for c in telegraph_cells:
		draw_rect(_cell_rect(c), Color(1.0, 0.25, 0.2, 0.35 + 0.25 * pulse))
	if parry_cell.x >= 0:
		var pr := _cell_rect(parry_cell)
		draw_rect(pr, Color(1.0, 0.95, 0.4, 0.35))
		draw_rect(pr, Color(1.0, 0.95, 0.4), false, 3.0)
	if on_grid(hovered_cell):
		draw_rect(_cell_rect(hovered_cell), Color(1, 1, 1, 0.08))
	if dodge_active:
		var bar_w: float = GRID_W * TILE
		var frac: float = dodge_time_left / _dodge_total_time
		draw_rect(Rect2(ORIGIN + Vector2(0, -34), Vector2(bar_w, 16)), Color(0.1, 0.1, 0.12))
		draw_rect(Rect2(ORIGIN + Vector2(0, -34), Vector2(bar_w * frac, 16)), Color(1.0, 0.7, 0.2))
		draw_string(ThemeDB.fallback_font, ORIGIN + Vector2(0, -44),
			"DODGE!   steps left: %d" % dodge_steps_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	if result_text != "":
		draw_string(ThemeDB.fallback_font, ORIGIN + Vector2(0, -62),
			result_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.GOLD)

func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(cell.x * TILE, cell.y * TILE), Vector2(TILE, TILE))
