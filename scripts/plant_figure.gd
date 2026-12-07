extends RefCounted
# 植物の中ボス アルラウネ (plant_boss.gd) の、ふだんの姿 (モデルを選んでいないとき)。すべてコードで作る。
#  下半身は大きな花 (花びらが開いたり閉じたりする)、上半身はおっとりした顔の女の人。
#  build() が作った部品の辞書を返す。動かすのは plant_boss.gd の _animate (腕・花びらの開き・ゆれ)。
#   rig["root"]    すべての親 (向きを変える)
#   rig["bulb"]    下半身の花 (大きさ・高さをモデルの設定で変える)
#   rig["petals"]  花びら [{"pivot": Node3D, "inner": bool}]
#   rig["core"]    花の中心 (むき出しのとき光る)
#   rig["upper"]   上半身 (モデルを使うときは隠す)
#   rig["arm_r"] / ["arm_l"]  腕の付け根 (rotation で動かす)    rig["hand_r"] / ["hand_l"]  手の先
#   rig["head"]    頭                                            rig["skin_mats"]  光らせる材質

const FX = preload("res://scripts/fx.gd")

const PETALS_OUT := 9
const PETALS_IN := 7
const TOP_Y := 2.1              # 花の上の端 (花びらが閉じているとき)。モデルを置く高さの目安


static func build(parent: Node3D) -> Dictionary:
	var rig := {}
	var root := Node3D.new()
	parent.add_child(root)
	rig["root"] = root

	# ---- 下半身の花 ----
	var bulb := Node3D.new()
	root.add_child(bulb)
	rig["bulb"] = bulb
	var out_mat := FX.mat(Color(1.0, 0.6, 0.78), 0.45, 0.0, 0.22)
	var in_mat := FX.mat(Color(1.0, 0.82, 0.9), 0.5, 0.0, 0.18)
	var green := FX.mat(Color(0.32, 0.62, 0.3), 0.7)
	# 萼 (がく)
	FX.mesh(bulb, FX.sphere(0.95, 20), green, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.0, 0.75, 1.0))
	var petals: Array = []
	for i in PETALS_OUT:
		var pv := Node3D.new()
		pv.position = Vector3(0, 0.45, 0)
		pv.rotation.y = TAU * float(i) / float(PETALS_OUT)
		bulb.add_child(pv)
		FX.mesh(pv, FX.sphere(0.5, 14), out_mat, Vector3(0, 1.15, 0), Vector3.ZERO, Vector3(1.1, 2.3, 0.34))
		petals.append({"pivot": pv, "inner": false})
	for i in PETALS_IN:
		var pv2 := Node3D.new()
		pv2.position = Vector3(0, 0.55, 0)
		pv2.rotation.y = TAU * (float(i) + 0.5) / float(PETALS_IN)
		bulb.add_child(pv2)
		FX.mesh(pv2, FX.sphere(0.5, 12), in_mat, Vector3(0, 0.95, 0), Vector3.ZERO, Vector3(0.9, 1.9, 0.3))
		petals.append({"pivot": pv2, "inner": true})
	rig["petals"] = petals
	# 花の中心 (むき出しになると光る)
	var core_mat := FX.mat(Color(1.0, 0.92, 0.45), 0.3, 0.0, 0.6)
	var core := FX.mesh(bulb, FX.sphere(0.5, 16), core_mat, Vector3(0, 1.05, 0))
	rig["core"] = core
	rig["core_mat"] = core_mat
	for i in 6:
		var a := TAU * float(i) / 6.0
		FX.mesh(bulb, FX.sphere(0.09, 8), core_mat, Vector3(cos(a) * 0.42, 1.5, sin(a) * 0.42))

	# ---- 上半身 ----
	var upper := Node3D.new()
	upper.position = Vector3(0, 1.55, 0)
	root.add_child(upper)
	rig["upper"] = upper
	var skin := FX.mat(Color(0.93, 0.98, 0.86), 0.55, 0.0, 0.08)
	var leaf := FX.mat(Color(0.35, 0.7, 0.36), 0.65, 0.0, 0.1)
	var hair := FX.mat(Color(0.5, 0.82, 0.45), 0.6, 0.0, 0.1)
	var dark := FX.mat(Color(0.12, 0.1, 0.16), 0.4)
	var blush := FX.mat(Color(1.0, 0.65, 0.72, 0.85), 0.5, 0.0, 0.3)
	var skin_mats: Array = [skin, leaf, hair]
	rig["skin_mats"] = skin_mats
	FX.mesh(upper, FX.capsule(0.36, 1.25), skin, Vector3(0, 0.62, 0))
	# 胸と腰の葉っぱ
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(upper, FX.sphere(0.2, 10), leaf, Vector3(0.17 * x, 0.92, -0.26), Vector3.ZERO, Vector3(1.0, 0.9, 0.8))
		FX.mesh(upper, FX.sphere(0.3, 10), leaf, Vector3(0.36 * x, 0.05, 0), Vector3(0, 0, 0.9 * x), Vector3(0.4, 1.0, 0.8))
	# 頭
	var head := Node3D.new()
	head.position = Vector3(0, 1.58, 0)
	upper.add_child(head)
	rig["head"] = head
	FX.mesh(head, FX.sphere(0.34, 18), skin)
	FX.mesh(head, FX.sphere(0.39, 16), hair, Vector3(0, 0.07, 0.08), Vector3.ZERO, Vector3(1.0, 0.95, 1.0))
	FX.mesh(head, FX.sphere(0.34, 16), skin, Vector3(0, -0.02, -0.07), Vector3.ZERO, Vector3(0.92, 0.95, 0.9))
	# 長い髪 (うしろにたれる)
	for k in 5:
		var hx := -0.26 + 0.13 * float(k)
		FX.mesh(head, FX.capsule(0.09, 1.2), hair, Vector3(hx, -0.55, 0.32), Vector3(0.12, 0, 0))
	# 目 (おっとりと閉じぎみ)・ほお・口
	for sx in [-1.0, 1.0]:
		var x2: float = sx
		FX.mesh(head, FX.sphere(0.05, 8), dark, Vector3(0.12 * x2, 0.0, -0.3), Vector3(0, 0, 0.15 * x2), Vector3(1.8, 0.45, 0.6))
		FX.mesh(head, FX.sphere(0.07, 8), blush, Vector3(0.2 * x2, -0.1, -0.27), Vector3.ZERO, Vector3(1.4, 0.8, 0.5))
	FX.mesh(head, FX.sphere(0.04, 8), FX.mat(Color(0.85, 0.35, 0.45), 0.4), Vector3(0, -0.15, -0.31), Vector3.ZERO, Vector3(1.5, 0.6, 0.6))
	# 頭の花かざり
	for k in 5:
		var a2 := TAU * float(k) / 5.0
		FX.mesh(head, FX.sphere(0.07, 8), out_mat, Vector3(cos(a2) * 0.1 + 0.2, 0.36 + sin(a2) * 0.05, -0.05), Vector3.ZERO, Vector3(1.0, 1.6, 0.6))
	# 腕
	for sx in [-1.0, 1.0]:
		var x3: float = sx
		var arm := Node3D.new()
		arm.position = Vector3(0.46 * x3, 1.15, 0)
		upper.add_child(arm)
		FX.mesh(arm, FX.capsule(0.11, 1.0), skin, Vector3(0, -0.5, 0))
		var hand := Node3D.new()
		hand.position = Vector3(0, -1.05, 0)
		arm.add_child(hand)
		FX.mesh(hand, FX.sphere(0.14, 10), skin)
		FX.mesh(hand, FX.sphere(0.07, 8), leaf, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1.4, 0.7, 0.7))
		if x3 > 0.0:
			rig["arm_r"] = arm
			rig["hand_r"] = hand
		else:
			rig["arm_l"] = arm
			rig["hand_l"] = hand
	return rig


# 花びらを開く (0 = とじる / 1 = ぜんぶ開く)。外がわの花びらほど大きく開く
static func set_open(rig: Dictionary, amount: float) -> void:
	var u := clampf(amount, 0.0, 1.0)
	for p in rig["petals"]:
		var inner: bool = p["inner"]
		var ang := lerpf(0.12, 0.45, u) if inner else lerpf(0.2, 1.35, u)
		(p["pivot"] as Node3D).rotation.x = ang
	var core: MeshInstance3D = rig["core"]
	core.scale = Vector3.ONE * lerpf(0.55, 1.05, u)


# 光らせる (ダメージを受けたとき)
static func set_flash(rig: Dictionary, amount: float) -> void:
	for m in rig["skin_mats"]:
		var sm: StandardMaterial3D = m
		sm.emission_enabled = amount > 0.0
		sm.emission = Color(1.0, 0.9, 0.9)
		sm.emission_energy_multiplier = amount * 3.0
