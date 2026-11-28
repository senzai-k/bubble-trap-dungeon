extends Node3D
# 感圧板: 踏むと足元からシャボン玉がふくらむ / 追尾する泡が飛び出す
#  mode 2: 隠しスイッチ。よく見ると石畳が1枚だけほんのり違う色。踏むと即座に包まれる。

const FX = preload("res://scripts/fx.gd")

var game
var mode := 0
var state := 0  # 0 待機, 1 作動中, 2 再装填
var t := 0.0
var plate: MeshInstance3D
var rune_mat: StandardMaterial3D
var bub: MeshInstance3D
var found := false
var dome_t := -1.0
const DOME_TIME := 0.4
const DOME_R0 := 1.5
const DOME_R1 := 3.6


func _ready() -> void:
	if mode == 2:
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.96, 1.96)
		plate = FX.mesh(self, pm, game.level.floor_mat_alt, Vector3(0, 0.012, 0))
		rune_mat = FX.mat(Color(1.0, 0.55, 0.85), 0.4, 0.0, 0.0)
		var rm := FX.mesh(plate, FX.torus(0.45, 0.55), rune_mat, Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(1, 0.05, 1))
		rm.visible = false
		rm.name = "Rune"
	else:
		# 床とほぼ同じ石の板。ほんのり光る細い紋様の輪だけが目印 (よく見ないと気づかない)
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.7, 2.7)
		plate = FX.mesh(self, pm, game.level.floor_mat, Vector3(0, 0.014, 0))
		var c := Color(0.75, 0.6, 0.7) if mode == 0 else Color(0.62, 0.55, 0.78)
		rune_mat = FX.mat(Color(c.r, c.g, c.b, 0.55), 0.6, 0.0, 0.1)
		FX.mesh(plate, FX.torus(1.12, 1.2), rune_mat, Vector3(0, 0.004, 0), Vector3.ZERO, Vector3(1, 0.03, 1))
	bub = FX.bubble(1.0, Color(0.85, 0.95, 1.0), 0.12, 0.05)
	bub.visible = false
	add_child(bub)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	if dome_t >= 0.0:
		_dome(delta, p, d)
	match state:
		0:
			var on: bool
			if mode == 2:
				on = absf(pp.x - position.x) < 1.05 and absf(pp.z - position.z) < 1.05 and pp.y < 0.3
				if found:
					rune_mat.emission_energy_multiplier = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.004)
			else:
				on = d < 1.35 and pp.y < 0.3
				rune_mat.emission_energy_multiplier = 0.08 + 0.07 * sin(Time.get_ticks_msec() * 0.002)
			if on and not p.captured and not p.frozen:
				state = 1
				t = 0.12 if mode != 2 else 0.06
				plate.position.y = 0.004 if mode != 2 else 0.006
				rune_mat.emission_energy_multiplier = 5.0
				game.sfx.play("click")
				if mode == 2:
					_reveal()
		1:
			t -= delta
			if t <= 0.0:
				_fire(p, d)
				state = 2
				t = 5.0
		2:
			t -= delta
			if t <= 0.0:
				state = 0
				plate.position.y = 0.014 if mode != 2 else 0.012


func _reveal() -> void:
	if found:
		return
	found = true
	plate.get_node("Rune").visible = true


func _fire(p, d: float) -> void:
	if mode == 0 or mode == 2:
		# 足元から泡のドームが一気にふくらむ (範囲内にいる間はずっと危ない)
		game.sfx.play_at("blub", global_position, 2.0)
		dome_t = 0.0
		bub.visible = true
		bub.position = Vector3(0, 0.2, 0)
		bub.scale = Vector3.ONE * DOME_R0
	else:
		# 追尾する泡が5つ飛び出す
		var kinds: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["heavy"]))
		for i in 5:
			var a := TAU * i / 5.0 + randf()
			var k: String = kinds[randi() % kinds.size()]
			game.level.shoot(k, global_position + Vector3(cos(a) * 0.6, 0.7, sin(a) * 0.6), Vector3(cos(a) * 2.6, 2.2, sin(a) * 2.6), 0.4, 6.5, 2.0, 12.0)
		game.sfx.play_at("blub", global_position)


func _dome(delta: float, p, d: float) -> void:
	dome_t += delta
	var u := clampf(dome_t / DOME_TIME, 0.0, 1.0)
	var r := lerpf(DOME_R0, DOME_R1, u)
	bub.scale = Vector3.ONE * r
	if d < r + 0.3 and p.global_position.y < r + 0.5 and not p.captured and p.invuln <= 0.0 and not p.frozen:
		var msg := "感圧板から膨らんだ泡のドームに包み込まれた!" if mode == 0 else "カチッ… 隠しスイッチだ! 足元からシャボン玉が膨らんで包み込まれた!"
		p.capture(16.0, msg)
		_end_dome(false)
		return
	if u >= 1.0:
		_end_dome(true)


# 外れたドームははじけて、小さな泡をまわりにばら撒く
func _end_dome(scatter: bool) -> void:
	dome_t = -1.0
	bub.visible = false
	FX.pop(game.level, global_position + Vector3(0, 1.2, 0), Color(0.85, 0.95, 1.0), 2.4)
	game.sfx.play_at("bigpop", global_position, -3.0)
	if not scatter:
		return
	var kinds: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"]))
	for i in 8:
		var a := TAU * i / 8.0
		var k: String = kinds[randi() % kinds.size()]
		var dir := Vector3(cos(a), 0, sin(a))
		game.level.shoot(k, global_position + dir * 2.6 + Vector3(0, 0.9, 0), dir * 6.0, 0.32, 1.6, 0.0, 10.0)
