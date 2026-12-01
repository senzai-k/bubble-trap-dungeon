extends Node3D
# 封印の間: 層の出口の魔法陣が、虹の膜に封じられている部屋 (ランダムの層の出口の部屋)。
#  まわりの 3 つの「封印の泡」(seal_orb.gd) を針で割ると膜がはじけて、魔法陣に入れるようになる。
#  封印の泡をひとつ割るたびに、魔法陣から床をはう泡の波紋が広がる (1 つ目は 1 回、2 つ目は 2 回…)。
#  波紋はジャンプで跳びこえる。当たると泡の効果を受ける。割った封印は、灯火へ戻っても割れたまま。

const FX = preload("res://scripts/fx.gd")
const OrbScript = preload("res://scripts/seal_orb.gd")

# 魔法陣 (部屋のまん中) から見た、封印の泡の場所
const ORB_AT := [Vector3(-8.0, 0, -8.0), Vector3(8.0, 0, -8.0), Vector3(0, 0, 8.5)]
const ORB_COLORS := [Color(1.0, 0.55, 0.75), Color(0.5, 0.95, 0.7), Color(0.65, 0.7, 1.0)]
const DOME_R := 2.5
const WAVE_SPEED := 5.5      # 波紋の広がる速さ (m/秒)
const WAVE_MAX := 15.0       # ここまで広がると消える
const WAVE_GAP := 1.1        # 続けて出る波紋の間隔 (秒)
const WAVE_JUMP := 0.4       # 足がこれより高ければ、跳びこえられる
const ROOM_HALF := 14.0      # 部屋 (7x7 マス) の半分の長さ

var game
var portal: Node3D = null    # 出口の魔法陣 (pickup.gd)
var orbs: Array = []
var left := 3
var opened := false
var greeted := false
var push_msg_cd := 0.0
var dome: MeshInstance3D
var dome_mat: ShaderMaterial
var board: Label3D
var waves: Array = []        # {r, node, mat, kind, hit}
var wave_queue := 0
var wave_t := 0.0
var t := 0.0


func _ready() -> void:
	dome = FX.bubble(DOME_R, Color(1.0, 0.85, 1.0), 0.15, 0.03)
	dome_mat = dome.material_override
	dome_mat.set_shader_parameter("rainbow", 1.0)
	dome_mat.set_shader_parameter("glow", 1.3)
	add_child(dome)
	# 封じていることがひと目でわかる、膜の根元の輪
	FX.mesh(self, FX.torus(DOME_R - 0.12, DOME_R + 0.1), FX.mat(Color(1.0, 0.82, 0.5), 0.3, 0.6, 1.2), Vector3(0, 0.07, 0), Vector3.ZERO, Vector3(1, 0.35, 1))
	board = Label3D.new()
	board.font = FX.ui_font()
	board.font_size = 56
	board.pixel_size = 0.006
	board.outline_size = 14
	board.modulate = Color(1.0, 0.92, 1.0)
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	board.position = Vector3(0, 3.7, 0)
	board.add_to_group("sign3d")
	add_child(board)
	var lv = game.level
	var hp := 2 if lv.floor_no == 0 else 3
	var shields: int = clampi(2 + lv.floor_no, 2, 4)
	for i in ORB_AT.size():
		var o: Node3D = OrbScript.new()
		o.set("game", game)
		o.set("gate", self)
		o.set("color", ORB_COLORS[i])
		o.set("hp", hp)
		o.set("shield_n", shields)
		o.set("turn", 1.0 if i % 2 == 0 else -1.0)
		o.position = ORB_AT[i]
		add_child(o)
		orbs.append(o)
	left = orbs.size()
	if portal != null:
		portal.set("sealed", true)
	_update_board()


func _update_board() -> void:
	if game.quiet():
		board.text = ""
	elif left > 0:
		board.text = tr("封印の泡 あと %d つ") % left
	else:
		board.text = "魔法陣が開いた!"


# 封印の泡が割れた
func on_orb_popped() -> void:
	left -= 1
	if left <= 0:
		_open()
		return
	_update_board()
	# 割った数だけ、波紋が続けて広がる
	wave_queue += orbs.size() - left
	wave_t = maxf(wave_t, 0.8)
	if left == orbs.size() - 1:
		game.message("封印の泡が割れた! 魔法陣から泡の波紋が広がってくる… ジャンプで跳びこえよう!", 4.0)
	else:
		game.message(tr("封印はあと %d つ! 波紋に気をつけて") % left, 3.0)


func _open() -> void:
	opened = true
	wave_queue = 0
	for w in waves:
		(w["node"] as Node3D).queue_free()
	waves.clear()
	if portal != null and is_instance_valid(portal):
		portal.set("sealed", false)
	left = 0
	_update_board()
	var tw := create_tween()
	tw.tween_property(dome, "scale", Vector3.ONE * DOME_R * 1.5, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(func(a: float) -> void: dome_mat.set_shader_parameter("alpha_mul", a), 1.0, 0.0, 0.35)
	tw.tween_callback(dome.hide)
	for i in 9:
		var off := Vector3(randf_range(-2.0, 2.0), randf_range(0.4, 3.0), randf_range(-2.0, 2.0))
		FX.pop(game.level, global_position + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.4, 0.9))
	game.sfx.play("bigpop")
	game.sfx.play("heal", -4.0)
	game.message("虹の膜がはじけた! 魔法陣に入れるようになった!", 3.5)


# テスト用: 封印をいっぺんに解く
func open_now() -> void:
	if opened:
		return
	for o in orbs:
		if is_instance_valid(o):
			o.queue_free()
	left = 0
	_open()


# 波紋の泡の種類: その層の呪いの泡から (閉じ込める泡・弾く泡は使わない)
func _wave_kind() -> String:
	var pool: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"])).filter(
		func(k: String) -> bool: return not (k in ["capture", "return", "bounce", "rainbow"]))
	return pool[randi() % pool.size()] if not pool.is_empty() else "bind"


func _emit_wave() -> void:
	var kind := _wave_kind()
	var m := FX.mat(Color(FX.kind_color(kind), 0.85), 0.35, 0.0, 1.8)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := FX.mesh(self, FX.torus(0.93, 1.07), m, Vector3(0, 0.22, 0))
	waves.append({"r": DOME_R, "node": ring, "mat": m, "kind": kind, "hit": false})
	ring.scale = Vector3(DOME_R, 1.6, DOME_R)
	game.sfx.play_at("blub", global_position, -2.0)


func _process(delta: float) -> void:
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	var rel := Vector3(pp.x - global_position.x, 0, pp.z - global_position.z)
	var d := rel.length()
	push_msg_cd = maxf(0.0, push_msg_cd - delta)
	if opened:
		return
	dome.scale = Vector3.ONE * DOME_R * (1.0 + sin(t * 2.1) * 0.012)
	var inside := absf(rel.x) < ROOM_HALF and absf(rel.z) < ROOM_HALF
	if inside and not greeted and not p.frozen:
		greeted = true
		game.message("魔法陣は虹の膜に封じられている… まわりの 3 つの「封印の泡」を針で割ろう!", 4.5)
	# 膜には入れない (ぷるんと押し返される)
	if d < DOME_R + 0.35 and pp.y < DOME_R and not p.captured and not p.frozen:
		var out := rel / d if d > 0.05 else Vector3.BACK
		p.push(out * 7.0)
		if push_msg_cd <= 0.0:
			push_msg_cd = 5.0
			game.sfx.play_at("boing", global_position, -4.0)
			game.message("虹の膜に ぷるんと押し返された。先に「封印の泡」を割らないと入れない", 2.5)
	# 泡の波紋
	if wave_queue > 0:
		wave_t -= delta
		if wave_t <= 0.0:
			wave_t = WAVE_GAP
			wave_queue -= 1
			_emit_wave()
	var done: Array = []
	for w in waves:
		var before: float = w["r"]
		var r: float = before + WAVE_SPEED * delta
		w["r"] = r
		var ring: MeshInstance3D = w["node"]
		ring.scale = Vector3(r, 1.6, r)
		(w["mat"] as StandardMaterial3D).albedo_color.a = 0.85 * clampf((WAVE_MAX - r) / 3.0, 0.0, 1.0)
		if not w["hit"] and inside and d > before and d <= r:
			var feet: float = pp.y - global_position.y
			if feet < WAVE_JUMP and not p.captured and not p.frozen:
				w["hit"] = true
				p.hit_by_bubble(w["kind"], 11.0, rel / maxf(d, 0.01))
		if r >= WAVE_MAX:
			done.append(w)
	for w in done:
		(w["node"] as Node3D).queue_free()
		waves.erase(w)
