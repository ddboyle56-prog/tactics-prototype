class_name EnemyMove
extends RefCounted

enum Kind { SLAM, CLEAVE }

var kind: Kind
var move_name: String
var damage: int
var parryable: bool

static func slam() -> EnemyMove:
	var m = EnemyMove.new()
	m.kind = Kind.SLAM
	m.move_name = "Slam"
	m.damage = 3
	m.parryable = true
	return m

static func cleave() -> EnemyMove:
	var m = EnemyMove.new()
	m.kind = Kind.CLEAVE
	m.move_name = "Cleave"
	m.damage = 3
	m.parryable = false
	return m

func get_threat_cells(attacker, board) -> Array[Vector2i]:
	match kind:
		Kind.SLAM:
			var cells: Array[Vector2i] = []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c: Vector2i = attacker.grid_pos + d
				if board.on_grid(c):
					cells.append(c)
			return cells
		Kind.CLEAVE:
			var line: Array[Vector2i] = []
			var dir: Vector2i = board.dir_to_nearest_player(attacker.grid_pos)
			for i in range(1, 4):
				var c2: Vector2i = attacker.grid_pos + dir * i
				if board.on_grid(c2):
					line.append(c2)
			return line
	return []
