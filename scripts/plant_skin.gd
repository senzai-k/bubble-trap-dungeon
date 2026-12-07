extends RefCounted
# アルラウネ (plant_boss.gd) に、好きなキャラクターのモデル (skins フォルダ) を使う。上半身はモデル、下半身はコードで作った花。
#  選ぶのはキャラクター一覧の「アルラウネのモデルにする」。モデルの名前は settings.cfg の [player] plant_skin に保存する。
#  モデルが見つからないとき (消した・人から設定をもらったなど) は、ふだんのアルラウネの姿のまま。
#  人形は player.gd と同じ作り (witch_skin.gd と同じ)。動きは、タイムラインの動き (clips.gd) のアルラウネの場面 (ふだん・技・むき出し)。
#  割り当てがなければ、そのモデルのモーションの設定の「待機」。大きさ・高さ・花の大きさ・花の高さ・花の前後は、モデルごとに決められる (clips.gd の "plant")。

const PlayerScript = preload("res://scripts/player.gd")
const Clips = preload("res://scripts/clips.gd")
const PlantFigure = preload("res://scripts/plant_figure.gd")

const SCALE := 1.0          # アルラウネの姿 (fig) の中での大きさ
const BASE_Y := 0.9         # モデルの足もとの高さ (花のまんなか。足は花びらにかくれる)
const BLEND := 0.25


# アルラウネのモデルの人形を parent の下に作る。使わない設定・読み込めないときは null
static func build(game, parent: Node3D) -> Node3D:
	if game == null or not game.has_method("plant_skin_path"):
		return null
	var path: String = game.plant_skin_path()
	if path == "":
		return null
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
	place(body, null)
	body.preview_pose("idle", 0.0, 1.0, false)
	return body


# モデルと花の、大きさ・位置をモデルごとの設定にそろえる (rig = PlantFigure の部品。花の調整に使う)
#  values: 編集中の値を使うときに渡す (なければ、人形が読み込んだ値)
static func place(doll: Node3D, rig, values = null) -> void:
	var pl: Dictionary = values if values != null else doll.clips["plant"]
	doll.scale = Vector3.ONE * SCALE * float(pl["scale"])
	doll.position.y = BASE_Y + float(pl["y"])
	if rig != null:
		fit_flower(rig, pl)


static func fit_flower(rig: Dictionary, pl: Dictionary) -> void:
	var bulb: Node3D = rig["bulb"]
	bulb.scale = Vector3.ONE * float(pl["flower"])
	bulb.position = Vector3(0.0, float(pl["fy"]), float(pl["fz"]))


# 姿勢を毎フレーム決める。state = idle / cast / exposed。arm は、割り当てがないときの腕の上がりぐあい (0〜1)
static func animate(doll: Node3D, state: String, delta: float, bob: float, arm: float) -> void:
	var cs: Dictionary = doll.clips
	var slot := Clips.plant_state_slot(cs, state)
	if String(doll.get_meta("pslot", "?")) != slot:
		var from := {}
		for jn in Clips.TRACKS:
			var node: Node3D = doll._joint_node(jn)
			if node != null:
				from[jn] = node.rotation
		doll.set_meta("pfrom", from)
		doll.set_meta("pfrom_tilt", doll.tilt.rotation)
		doll.set_meta("pslot", slot)
		doll.set_meta("pclock", 0.0)
	var clock := float(doll.get_meta("pclock", 0.0)) + delta
	doll.set_meta("pclock", clock)
	var c: Dictionary = Clips.slot_clip(cs, slot) if slot != "" else {}
	if c.is_empty():
		doll.preview_pose("idle", bob, 1.0, false)
		# 割り当てがないときは、技のとき両腕を高くあげる
		var up := -2.3 * clampf(arm, 0.0, 1.0)
		if up < -0.05:
			for jn in ["arm_r", "arm_l"]:
				var node: Node3D = doll._joint_node(jn)
				if node != null:
					node.rotation.x = up
			doll._pose_skin()
	else:
		doll.preview_clip(c, clock)
	if clock < BLEND:
		var k := clampf(clock / BLEND, 0.0, 1.0)
		var from2: Dictionary = doll.get_meta("pfrom", {})
		for jn in from2:
			var node2: Node3D = doll._joint_node(jn)
			if node2 != null:
				node2.rotation = (from2[jn] as Vector3).lerp(node2.rotation, k)
		doll.tilt.rotation = (doll.get_meta("pfrom_tilt", Vector3.ZERO) as Vector3).lerp(doll.tilt.rotation, k)
		doll._pose_skin()
