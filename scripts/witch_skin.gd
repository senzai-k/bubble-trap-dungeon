extends RefCounted
# 泡の魔女と分身に、好きなキャラクターのモデル (skins フォルダ) を使う。
#  選ぶのはキャラクター一覧の「魔女のモデルにする」。モデルの名前は settings.cfg の [player] witch_skin に保存する。
#  モデルが見つからないとき (消した・人から設定をもらったなど) は、ふだんの魔女の姿のまま。
#  人形は player.gd と同じ作り。動きは、タイムラインの動き (clips.gd) の魔女の場面 (ふだん・技・後半・最後・気絶) に当てはめたクリップ。
#  割り当てがなければ、そのモデルのモーションの設定の「待機」。大きさ・高さ・まわりの泡の大きさも、モデルごとに決められる (clips.gd の "witch")。

const PlayerScript = preload("res://scripts/player.gd")
const Clips = preload("res://scripts/clips.gd")

const SCALE := 1.2          # 魔女の姿 (fig) の中での大きさ。fig はもともと 1.7 倍

# 魔女のモデルの人形を parent の下に作る。使わない設定・読み込めないときは null
static func build(game, parent: Node3D, alpha: float = 1.0) -> Node3D:
	if game == null or not game.has_method("witch_skin_path"):
		return null
	var path: String = game.witch_skin_path()
	if path == "":
		return null
	# 人形のカメラが、いまの画面のカメラを横取りしないようにする
	var view: Camera3D = parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	var body: Node3D = PlayerScript.new()
	parent.add_child(body)
	body.setup_as_doll()
	body.collision_layer = 0
	body.collision_mask = 0
	body.lantern.visible = false
	body.camera.current = false
	if view != null:
		view.make_current()
	if body.apply_skin(path) != "":
		body.queue_free()
		return null
	body.shield_bubble.visible = false
	body.cap_bubble.visible = false
	var w: Dictionary = body.clips["witch"]
	body.scale = Vector3.ONE * SCALE * float(w["scale"])
	body.position.y = float(w["y"])
	body.preview_pose("idle", 0.0, 1.0, false)
	if alpha < 1.0:
		# 分身・幻影は透ける (Forward+ のとき。互換描画では透けない)
		for gi in body.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).transparency = clampf(1.0 - alpha, 0.0, 0.9)
	return body


# 魔女のまわりの泡 (オーラ・バリア) の大きさの倍率
static func aura_mult(doll: Node3D) -> float:
	return float(doll.clips["witch"]["aura"]) if doll != null else 1.0


# 魔女の姿勢を毎フレーム決める。state = idle / cast / rage / final / stun、stage = 魔女の段階 (1〜3)。
#  場面が変わったら、前の姿勢から少しずつ (BLEND 秒で) つなぐ。bob は、割り当てがないときの待機の時間
const BLEND := 0.25

static func animate(doll: Node3D, state: String, stage: int, delta: float, bob: float) -> void:
	var cs: Dictionary = doll.clips
	var slot := Clips.witch_state_slot(cs, state, stage)
	if String(doll.get_meta("wslot", "?")) != slot:
		var from := {}
		for jn in Clips.TRACKS:
			var node: Node3D = doll._joint_node(jn)
			if node != null:
				from[jn] = node.rotation
		doll.set_meta("wfrom", from)
		doll.set_meta("wfrom_tilt", doll.tilt.rotation)
		doll.set_meta("wslot", slot)
		doll.set_meta("wclock", 0.0)
	var clock := float(doll.get_meta("wclock", 0.0)) + delta
	doll.set_meta("wclock", clock)
	var c: Dictionary = Clips.slot_clip(cs, slot) if slot != "" else {}
	if c.is_empty():
		doll.preview_pose("idle", bob, 1.0, false)
	else:
		doll.preview_clip(c, clock)
	if clock < BLEND:
		var k := clampf(clock / BLEND, 0.0, 1.0)
		var from: Dictionary = doll.get_meta("wfrom", {})
		for jn in from:
			var node: Node3D = doll._joint_node(jn)
			if node != null:
				node.rotation = (from[jn] as Vector3).lerp(node.rotation, k)
		doll.tilt.rotation = (doll.get_meta("wfrom_tilt", Vector3.ZERO) as Vector3).lerp(doll.tilt.rotation, k)
		doll._pose_skin()
