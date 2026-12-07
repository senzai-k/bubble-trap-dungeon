extends Node3D
# 拾えるもの・踏むもの: 鍵 / 薬 / 泡ほどきの香水 / 灯火(チェックポイント) / 魔法陣(出口) / ゴール

const FX = preload("res://scripts/fx.gd")

var game
var kind := "key"
var vis: Node3D
var t := 0.0
var lit := false
var flame_mat: StandardMaterial3D
var light: OmniLight3D
var used := false
var sealed := false      # 出口の魔法陣が封じられている (封印の間。seal_gate.gd が解く)
# kind = "warp" (ギャラリーの移動の光): arena があればその戦いの場へ ("" ならギャラリーへ戻る)、なければ warp_to へ
var arena := ""
var warp_to := Vector3.INF
var warp_yaw := 0.0
var warp_cd := 0.0
var back_t := 0.0        # ギャラリーの香水: 取ったあと、また現れるまでの秒数
var gate_cfg := {}       # kind = "gate" (部屋づくりのゲート): 行き先の設定 ({"to": 部屋の名前}。空なら一覧の次の部屋)


func _ready() -> void:
	vis = Node3D.new()
	add_child(vis)
	t = randf() * 6.0
	match kind:
		"key":
			var m := FX.mat(Color(1.0, 0.9, 0.5), 0.15, 0.4, 2.5)
			FX.mesh(vis, FX.sphere(0.24, 14), m, Vector3(0, -0.08, 0))
			FX.mesh(vis, FX.cyl(0.0, 0.2, 0.4, 14), m, Vector3(0, 0.22, 0))
			var halo := FX.bubble(0.5, Color(1.0, 0.9, 0.6), 0.2, 0.04)
			vis.add_child(halo)
			vis.position.y = 1.1
			_add_light(Color(1.0, 0.9, 0.5), 1.0)
		"potion":
			var glass := FX.mat(Color(1.0, 0.35, 0.5), 0.1, 0.0, 1.8)
			FX.mesh(vis, FX.sphere(0.2, 12), glass)
			FX.mesh(vis, FX.cyl(0.07, 0.07, 0.18, 8), glass, Vector3(0, 0.22, 0))
			FX.mesh(vis, FX.cyl(0.09, 0.09, 0.06, 8), FX.mat(Color(0.5, 0.35, 0.2)), Vector3(0, 0.33, 0))
			vis.position.y = 0.8
		"remedy":
			# 泡ほどきの香水: むらさきの小びんと、まわりを回る小さな泡
			var glass := FX.mat(Color(0.72, 0.55, 1.0, 0.85), 0.1, 0.0, 1.6)
			FX.mesh(vis, FX.sphere(0.19, 14), glass, Vector3.ZERO, Vector3.ZERO, Vector3(1.15, 0.85, 1.15))
			FX.mesh(vis, FX.cyl(0.05, 0.06, 0.14, 8), glass, Vector3(0, 0.2, 0))
			FX.mesh(vis, FX.sphere(0.075, 10), FX.mat(Color(1.0, 0.85, 0.45), 0.3, 0.6, 0.8), Vector3(0, 0.32, 0))
			for i in 4:
				var b := FX.bubble(0.07 + 0.015 * i, Color(0.86, 0.76, 1.0), 0.45, 0.06)
				b.position = Vector3(cos(i * 1.57) * 0.34, -0.06 + 0.1 * i, sin(i * 1.57) * 0.34)
				vis.add_child(b)
			vis.position.y = 0.85
			_add_light(Color(0.75, 0.6, 1.0), 0.7)
		"ember":
			# 灯火のかけら: 泡に包まれた小さな炎
			var fm := FX.mat(Color(1.0, 0.65, 0.25), 0.2, 0.0, 4.0)
			FX.mesh(vis, FX.sphere(0.14, 12), fm, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.5, 1))
			FX.mesh(vis, FX.sphere(0.08, 8), FX.mat(Color(1.0, 0.95, 0.6), 0.2, 0.0, 5.0), Vector3(0, -0.03, 0))
			var shell := FX.bubble(0.36, Color(1.0, 0.8, 0.5), 0.25, 0.05)
			vis.add_child(shell)
			vis.position.y = 1.0
			_add_light(Color(1.0, 0.7, 0.35), 0.8)
		"checkpoint":
			var stone := FX.mat(Color(0.5, 0.5, 0.58), 0.7)
			FX.mesh(self, FX.cyl(0.35, 0.5, 0.9, 10), stone, Vector3(0, 0.45, 0))
			FX.mesh(self, FX.cyl(0.5, 0.4, 0.15, 10), stone, Vector3(0, 0.95, 0))
			flame_mat = FX.mat(Color(0.35, 0.35, 0.4), 0.4, 0.0, 0.1)
			FX.mesh(vis, FX.sphere(0.26, 12), flame_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.35, 1))
			vis.position.y = 1.4
			_add_light(Color(1.0, 0.8, 0.4), 0.0)
		"portal", "goal", "warp", "gate":
			var c := Color(0.5, 0.8, 1.0) if kind == "portal" else Color(1.0, 0.85, 0.4)
			if kind == "gate":
				c = Color(1.0, 0.62, 0.86)
			if kind == "warp":
				c = Color(1.0, 0.55, 0.75) if arena == "boss" else (Color(1.0, 0.7, 0.4) if arena != "" else Color(0.85, 0.6, 1.0))
			var m := FX.mat(c, 0.3, 0.0, 2.5)
			FX.mesh(self, FX.torus(1.2, 1.45), m, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
			FX.mesh(self, FX.cyl(1.15, 1.15, 0.03, 24), FX.mat(Color(c.r, c.g, c.b, 0.35), 0.3, 0.0, 1.2), Vector3(0, 0.05, 0))
			var beam := FX.mat(Color(c.r, c.g, c.b, 0.12), 0.5, 0.0, 1.0)
			beam.cull_mode = BaseMaterial3D.CULL_DISABLED
			FX.mesh(self, FX.cyl(1.0, 1.15, 4.5, 20), beam, Vector3(0, 2.25, 0))
			for i in 5:
				var b := FX.bubble(randf_range(0.12, 0.25), c, 0.3, 0.05)
				b.position = Vector3(randf_range(-0.8, 0.8), randf_range(0.3, 3.5), randf_range(-0.8, 0.8))
				vis.add_child(b)
			_add_light(c, 1.6)


# 部屋づくりの条件で出口・ゲートが閉じているか。閉じている間は小さくしぼみ、近づくと理由を出す
func _room_shut(delta: float, d: float, p) -> bool:
	var shut: bool = game.room_locked()
	scale = scale.lerp(Vector3.ONE * (0.45 if shut else 1.0), minf(1.0, delta * 5.0))
	if shut and d < 2.6 and not p.frozen:
		game.set_prompt(game.room_lock_text())
	return shut


func _add_light(c: Color, energy: float) -> void:
	light = OmniLight3D.new()
	light.add_to_group("scene_light")
	light.light_color = c
	light.light_energy = energy
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position.y = 1.5
	add_child(light)


func _process(delta: float) -> void:
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	# 高さが大きく違えば届かない (泡の大塔では、上の足場の真下に魔法陣や灯火がある)
	if absf(pp.y - position.y) > 2.4:
		d = 999.0
	match kind:
		"key":
			vis.rotation.y = t * 1.5
			vis.position.y = 1.1 + sin(t * 2.0) * 0.12
			if d < 1.2 and not p.frozen:
				p.keys += 1
				game.room_keys += 1
				game.sfx.play("pickup")
				game.notice("「虹のしずく」を手に入れた! 虹の膜の扉を開けられる。")
				FX.pop(game.level, global_position + Vector3(0, 1.1, 0), Color(1.0, 0.9, 0.5), 0.5)
				queue_free()
		"ember":
			vis.rotation.y = t * 2.0
			vis.position.y = 1.0 + sin(t * 2.6) * 0.12
			if d < 1.2 and not p.frozen and not p.captured:
				if p.arms_bound():
					# 泡のグローブではつかめない (その場に残るので、あとで拾える)
					game.set_prompt("両手が泡のグローブに包まれていて、灯火のかけらをつかめない")
				else:
					FX.pop(game.level, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.75, 0.4), 0.5)
					game.add_ember()
					queue_free()
		"potion":
			vis.rotation.y = t
			vis.position.y = 0.8 + sin(t * 2.3) * 0.08
			if d < 1.1 and not p.frozen and not p.captured:
				if p.hp >= p.max_hp - 1.0:
					game.set_prompt("気力は満タンだ (薬はあとで取りに来られる)")
				else:
					p.heal(35.0)
					game.level.drunk_potions.append(position)
					game.sfx.play("heal")
					game.notice("気力の薬を飲んだ。気力が回復した!")
					queue_free()
		"remedy":
			vis.rotation.y = t * 1.3
			vis.position.y = 0.85 + sin(t * 2.1) * 0.09
			if back_t > 0.0:
				back_t -= delta
				if back_t <= 0.0:
					vis.visible = true
				return
			if d < 1.1 and not p.frozen and not p.captured:
				if p.remedies >= p.REMEDY_MAX:
					game.set_prompt("泡ほどきの香水は、もう持ちきれない")
				else:
					p.remedies += 1
					game.sfx.play("pickup")
					game.notice("「泡ほどきの香水」を手に入れた! (R: 体についた泡が、ランダムに 1 つ〜全部ほどける)", 4.0)
					FX.pop(game.level, global_position + Vector3(0, 0.85, 0), Color(0.82, 0.7, 1.0), 0.5)
					if game.gallery_mode:
						# 見学室では、少しするとまた現れる
						back_t = 5.0
						vis.visible = false
					else:
						game.level.taken_remedies.append(position)
						queue_free()
		"checkpoint":
			if lit:
				vis.scale = Vector3.ONE * (1.0 + sin(t * 9.0) * 0.06)
			elif d < 1.8 and not p.frozen and not p.captured:
				lit = true
				flame_mat.albedo_color = Color(1.0, 0.8, 0.35)
				flame_mat.emission = Color(1.0, 0.75, 0.3)
				flame_mat.emission_energy_multiplier = 4.0
				light.light_energy = 1.8
				p.heal(50.0)
				game.set_respawn(position + Vector3(0, 0, 0.0), self)
				game.sfx.play("heal")
				game.notice("「泡除けの灯火」をともした。力尽きたときはここから再開できる。")
		"portal":
			vis.rotation.y = t * 0.6
			var shut: bool = _room_shut(delta, d, p)
			if d < 1.2 and not used and not sealed and not shut and not p.frozen and not p.captured:
				used = true
				game.next_floor()
		"gate":
			vis.rotation.y = t * 0.6
			var shut: bool = _room_shut(delta, d, p)
			if d < 1.2 and not used and not shut and not p.frozen and not p.captured and game.state == game.PLAY:
				used = true
				game.room_gate(gate_cfg)
		"goal":
			vis.rotation.y = t * 0.6
			if d < 1.2 and not used and not p.frozen and not p.captured:
				used = true
				game.show_clear()
		"warp":
			vis.rotation.y = t * 0.8
			warp_cd = maxf(0.0, warp_cd - delta)
			if d < 1.2 and warp_cd <= 0.0 and not p.frozen and not p.captured and game.state == game.PLAY:
				warp_cd = 2.0
				if warp_to != Vector3.INF:
					game.gallery_jump(warp_to, warp_yaw)
				else:
					# 戻ってくる場所: 光の1マス半手前 (北)
					game.gallery_travel(arena, position + Vector3(0, 0, -6.0))
