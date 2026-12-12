extends Node
# 部屋づくりの詳細パネルの 3D の見た目 (room_preview.gd / preview_models.gd) 用の、game の代用品。
#  罠や敵のスクリプトは、_ready で game.level などを見て姿を作る。ここでは本物の game を使わずに、
#  姿を作るのに要るものだけを返す (効果音・メッセージは何もしない。処理 (_process) は止めて置くので、動かない)。

var level: Node3D
var player = null
var boss = null
var photo = null
var floor_index := 1
var rates_rev := 0
var sfx: Object
var stat_pops := 0
var stat_kills := 0


func add_kill(_n = null) -> void:
	stat_kills += 1


class Quiet extends RefCounted:
	func play(_a = null, _b = null, _c = null) -> void:
		pass

	func play_at(_a = null, _b = null, _c = null, _d = null) -> void:
		pass


class FakeLevel extends Node3D:
	var def: Dictionary = {}
	var floor_mat: ShaderMaterial
	var floor_mat_alt: ShaderMaterial
	var floor_mat_dark: ShaderMaterial
	var wall_mat: ShaderMaterial
	var tiles: Dictionary = {}
	var hollows: Dictionary = {}
	var wind_safe: Array = []
	var floor_no := 1

	func _init() -> void:
		var stone := preload("res://shaders/stone.gdshader")
		floor_mat = _mat(stone, Color(0.46, 0.42, 0.56), Color(0.4, 0.37, 0.5))
		floor_mat_alt = _mat(stone, Color(0.56, 0.45, 0.58), Color(0.5, 0.4, 0.52))
		floor_mat_dark = _mat(stone, Color(0.38, 0.35, 0.47), Color(0.33, 0.3, 0.42))
		wall_mat = _mat(stone, Color(0.62, 0.58, 0.74), Color(0.5, 0.46, 0.64))

	func _mat(sh: Shader, a: Color, b: Color) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("base_color", Vector3(a.r, a.g, a.b))
		m.set_shader_parameter("accent_color", Vector3(b.r, b.g, b.b))
		m.set_shader_parameter("tile", 2.0)
		return m

	func ceil_h(_c = null) -> float:
		return 5.0

	func cell_of(p: Vector3) -> Vector2i:
		return Vector2i(int(floor(p.x / 4.0)), int(floor(p.z / 4.0)))

	func floor_h(_p = null) -> float:
		return 0.0

	func solid_at(_p = null, _r = 0.0) -> bool:
		return false

	func solid_cell(_c = null) -> bool:
		return false

	func blocked_at(_p = null, _r = 0.0) -> bool:
		return false

	func los(_a = null, _b = null) -> bool:
		return false

	func center(c: Vector2i, y: float = 0.0) -> Vector3:
		return Vector3((c.x + 0.5) * 4.0, y, (c.y + 0.5) * 4.0)


func _init() -> void:
	sfx = Quiet.new()
	level = FakeLevel.new()
	add_child(level)


func bubble_kinds(_target: String, list: Array) -> Array:
	return list


func custom_kinds(_target: String) -> bool:
	return false


func sub_kind(kind: String) -> String:
	return kind


func over_quiet() -> bool:
	return false


func is_banned(_kind: String) -> bool:
	return false


func opt(_key: String) -> int:
	return 0


func message(_text = "", _sec = 0.0) -> void:
	pass


func notice(_text = "", _sec = 0.0) -> void:
	pass


func set_prompt(_text = "") -> void:
	pass
