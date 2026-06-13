class_name TurnManager
extends Node

enum Phase { PLAYER_TURN, ENEMY_TURN, DODGE, GAME_OVER }

signal phase_changed(phase: Phase)

var phase: Phase = Phase.PLAYER_TURN
var round_number: int = 0
var player_units: Array[Unit] = []
var enemy_units: Array[Unit] = []
var board = null

func start_game() -> void:
	round_number = 0
	_begin_player_turn()

func _begin_player_turn() -> void:
	round_number += 1
	print("=== Round %d : Player Turn ===" % round_number)
	_set_phase(Phase.PLAYER_TURN)
	if board:
		board.begin_player_turn()

func end_player_turn() -> void:
	if phase != Phase.PLAYER_TURN:
		return
	_enemy_turn()

func _enemy_turn() -> void:
	_set_phase(Phase.ENEMY_TURN)
	print("--- Enemy Turn ---")
	for enemy in enemy_units.duplicate():
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		await board.enemy_move(enemy)
		var stages: int = board.choose_attack(enemy)
		for stage in range(stages):
			var intent = board.make_stage_intent(enemy, stage)
			await board.windup(intent)
			_set_phase(Phase.DODGE)
			await board.run_dodge_window(intent)
			await board.resolve_intent(intent)
			board.clear_telegraph()
			if _check_end():
				return
			if stage < stages - 1:
				await board.stage_gap()
		_set_phase(Phase.ENEMY_TURN)
	if _check_end():
		return
	_begin_player_turn()

func _check_end() -> bool:
	var players_alive := false
	for u in player_units:
		if is_instance_valid(u) and u.is_alive():
			players_alive = true
	var enemies_alive := false
	for u in enemy_units:
		if is_instance_valid(u) and u.is_alive():
			enemies_alive = true
	if not players_alive:
		_end(false); return true
	if not enemies_alive:
		_end(true); return true
	return false

func _end(player_won: bool) -> void:
	_set_phase(Phase.GAME_OVER)
	if board:
		board.show_result(player_won)

func _set_phase(p: Phase) -> void:
	phase = p
	phase_changed.emit(p)
