extends Node3D
# 部屋づくりで置くキャラクター (飾り)。当たり判定はなく、罠にも敵にもかからない。
#  cfg: {"who": "@" いま使っているキャラクター / "" 標準の体 / モデルのキー (フォルダ/ファイル名),
#        "pose": POSES のどれか, "dir": 向き 0〜7 (0 = 地図の上。時計まわり)}
#  モデルが見つからないとき (人からもらった部屋など) は、標準の体になる。

const FX = preload("res://scripts/fx.gd")
const Motion = preload("res://scripts/motion.gd")
const SkinLoader = preload("res://scripts/skin_loader.gd")
const FaceBook = preload("res://scripts/face_book.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const PlayerScript = preload("res://scripts/player.gd")

# ようす -> 表情の設定の場面
const FACE_OF := {"stand": "normal", "bubble": "bubble", "sleep": "sleep", "bound": "status", "foot": "status", "squeeze": "squeeze"}

var game
var cfg: Dictionary = {"who": "@", "pose": "stand", "dir": 4}
var air := false
var body: Node3D = null
var t := 0.0
var missing := false        # 指定のモデルがなくて、標準の体になった
var films: Array = []       # 膜に挟まれているとき: {node, mat, side}


# 指定からモデルのファイルを探す ([パス, 見つからなかったか])
static func resolve(who: String, current: String) -> Array:
	if who == "@":
		return [current, false]
	if who == "":
		return ["", false]
	for path in SkinLoader.list_skins():
		if Motion.key_of(path) == who:
			return [path, false]
	return ["", true]


func _ready() -> void:
	add_to_group("room_char")
	t = randf() * 6.0
	var found := resolve(String(cfg.get("who", "@")), game.player.skin_path)
	missing = found[1]
	# 人形のカメラが、いまの画面のカメラを横取りしないようにする
	var view: Camera3D = get_viewport().get_camera_3d()
	body = PlayerScript.new()
	add_child(body)
	body.setup_as_doll()
	body.collision_layer = 0
	body.collision_mask = 0
	body.lantern.visible = false
	body.camera.current = false
	if view != null:
		view.make_current()
	var path: String = found[0]
	if path != "" and body.apply_skin(path) != "":
		missing = true
	body.shield_bubble.visible = false
	var pose := String(cfg.get("pose", "stand"))
	body.set_face_now(FaceBook.weights_for(body.face_set, FACE_OF.get(pose, "normal")))
	body.tilt.visible = true
	body.model.visible = true
	body.tilt.rotation = Vector3(0, _yaw(), 0)
	body.tilt.position.y = 0.95
	var inside := pose == "bubble" or pose == "sleep"
	body.cap_bubble.visible = inside
	if inside:
		body.cap_bubble.scale = Vector3.ONE * body.cap_r()
		body.cap_bubble.position = body._cap_at(0.95)
	if pose == "bound":
		for b in body.bind_bubbles:
			(b as Node3D).visible = true
			(b as Node3D).scale = Vector3.ONE * 0.26
	body.leg_ball.visible = pose == "foot"
	if pose == "foot":
		body.leg_ball.scale = Vector3.ONE * 0.46
	if pose == "squeeze":
		_build_films()
	_animate(0.0)


func _yaw() -> float:
	return -float(int(cfg.get("dir", 4))) * PI * 0.25


func _build_films() -> void:
	var yaw := _yaw()
	var side_dir := Vector3(cos(yaw), 0, -sin(yaw))
	var mesh := Squeeze.membrane_mesh()
	var tints := [Color(0.68, 0.9, 1.0), Color(1.0, 0.8, 0.95)]
	for i in 2:
		var d: Vector3 = side_dir * (1.0 if i == 0 else -1.0)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := Squeeze.membrane_mat(tints[i], d, 0.4)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 2.0
		add_child(node)
		var z := d.cross(Vector3.UP).normalized()
		node.basis = Basis(d, z.cross(d).normalized(), z)
		films.append({"node": node, "mat": mat, "dir": d})


func _process(delta: float) -> void:
	t += delta
	_animate(delta)


func _animate(_delta: float) -> void:
	if body == null:
		return
	var pose := String(cfg.get("pose", "stand"))
	var joints: Dictionary = {}
	var lift := 0.0
	match pose:
		"bubble":
			# 泡の中で、ゆっくり漂いながら少しだけもがく
			var bw: Vector3 = body.motion["body"]
			var spin := t * float(bw.y) * 0.35
			body.tilt.rotation = Vector3(sin(t * 0.9) * bw.x * 0.5, _yaw() + sin(spin * 0.5) * 0.9, cos(t * 0.7) * bw.z * 0.5)
			joints = Motion.pose(body.motion, "struggle", t, 0.16 + 0.16 * maxf(sin(t * 0.8), 0.0))
			lift = 0.18 + sin(t * 1.6) * 0.12
		"sleep":
			joints = Motion.pose(body.motion, "idle", t * 0.5, 0.6)
			body.tilt.rotation = Vector3(-0.28 + sin(t * 1.3) * 0.07, _yaw(), sin(t * 0.7) * 0.06)
			lift = 0.14 + sin(t * 1.2) * 0.09
			for i in body.sleep_bubbles.size():
				var zb: MeshInstance3D = body.sleep_bubbles[i]
				zb.visible = true
				var u := fposmod(t * 0.6 + i / 3.0, 1.0)
				zb.position = Vector3(0.15 + u * 0.25, 1.75 + u * 0.7, 0.05)
				zb.scale = Vector3.ONE * (0.05 + 0.03 * i) * (0.4 + u)
		"squeeze":
			joints = Motion.pose(body.motion, "squeeze", t, 0.25 + 0.35 * maxf(sin(t * 1.1), 0.0))
			body.tilt.rotation = Vector3(0, _yaw() + sin(t * 2.1) * 0.05, sin(t * 2.4) * 0.05)
		"foot":
			joints = Motion.pose(body.motion, "idle", t, 1.0)
			joints["leg_r"] = Vector3(0.05, 0, 0.06)
			joints["leg_l"] = Vector3(0.05, 0, -0.06)
		_:
			joints = Motion.pose(body.motion, "idle", t, 1.0)
	for jn in joints:
		body._joint_node(jn).rotation = joints[jn]
	body.position.y = lift
	body._pose_skin()
	if not films.is_empty():
		# 膜がむにゅむにゅと押したりゆるめたりする (体は変形させず、膜のほうがへこむ)
		var a: Vector3 = global_position + Vector3(0, 0.3, 0)
		for i in films.size():
			var f: Dictionary = films[i]
			var node: MeshInstance3D = f["node"]
			var turn := 1.0 if i == 0 else -1.0
			var push := sin(t * 2.3) * 0.05 * turn + sin(t * 5.1 + i) * 0.015
			node.global_position = global_position + Vector3(0, 0.98 + push * 0.6, 0) + (f["dir"] as Vector3) * (1.05 + push)
			var squash := 1.0 + sin(t * 4.2 + i * 2.0) * 0.03
			node.scale = Vector3(0.85, 1.4 * squash, 1.25 * (2.0 - squash))
			Squeeze.set_body(f["mat"], a, a + Vector3(0, 1.28, 0), 0.34)
