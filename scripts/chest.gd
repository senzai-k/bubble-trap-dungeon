extends Node3D
# 宝箱とミミック。ミミックはふたの隙間から小さな泡が漏れている。

const FX = preload("res://scripts/fx.gd")

var game
var mimic := false
var opened := false
var hp := 3
var hit_radius := 0.7
var lid: Node3D
var leak: MeshInstance3D
var leak_t := 0.0
var trap_t := -1.0
var trap_bub: MeshInstance3D


func _ready() -> void:
	var wood := FX.mat(Color(0.5, 0.3, 0.15), 0.7)
	var gold := FX.mat(Color(1.0, 0.8, 0.3), 0.3, 0.8, 0.2)
	FX.mesh(self, FX.box(Vector3(1.1, 0.55, 0.75)), wood, Vector3(0, 0.275, 0))
	FX.mesh(self, FX.box(Vector3(1.16, 0.08, 0.8)), gold, Vector3(0, 0.55, 0))
	FX.mesh(self, FX.box(Vector3(0.12, 0.56, 0.78)), gold, Vector3(-0.4, 0.275, 0))
	FX.mesh(self, FX.box(Vector3(0.12, 0.56, 0.78)), gold, Vector3(0.4, 0.275, 0))
	lid = Node3D.new()
	lid.position = Vector3(0, 0.59, 0.375)
	add_child(lid)
	FX.mesh(lid, FX.cyl(0.375, 0.375, 1.1, 14), wood, Vector3(0, 0, -0.375), Vector3(0, 0, PI * 0.5), Vector3(1, 1, 1))
	FX.mesh(lid, FX.cyl(0.39, 0.39, 0.12, 14), gold, Vector3(-0.4, 0, -0.375), Vector3(0, 0, PI * 0.5))
	FX.mesh(lid, FX.cyl(0.39, 0.39, 0.12, 14), gold, Vector3(0.4, 0, -0.375), Vector3(0, 0, PI * 0.5))
	# 見た目は本物の宝箱とまったく同じ。ふたの隙間から漏れる小さな泡だけが見分け方
	FX.mesh(self, FX.sphere(0.1, 10), FX.mat(Color(0.4, 0.8, 1.0), 0.2, 0.3, 2.0), Vector3(0, 0.5, -0.4))
	if mimic:
		add_to_group("target")
		leak = FX.bubble(0.07, Color(0.85, 0.95, 1.0), 0.25, 0.05)
		leak.position = Vector3(0.2, 0.6, -0.3)
		add_child(leak)
		trap_bub = FX.bubble(1.0, Color(1.0, 0.75, 0.95), 0.25, 0.06)
		trap_bub.visible = false
		add_child(trap_bub)
	# 通路の開いている方を向く
	for d in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var dv: Vector3 = d
		if not game.level.solid_at(position + dv * 4.0):
			rotation.y = atan2(-dv.x, -dv.z)
			break


func aim_point() -> Vector3:
	return global_position + Vector3(0, 0.5, 0)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	if mimic and not opened:
		# 泡漏れ (見破るヒント)
		leak_t += delta
		var u := fposmod(leak_t, 2.4) / 2.4
		leak.visible = u < 0.5
		leak.position = Vector3(0.2 * sin(leak_t), 0.6 + u * 1.6, -0.3)
	if trap_t >= 0.0:
		trap_t -= delta
		if trap_t <= 0.0:
			trap_t = -1.0
			_spring(p, d)
	if opened:
		return
	if d < 2.2 and not p.captured and not p.frozen:
		# 泡のグローブ (両手が泡) では開けられない。ミミックも同じ反応にする (見分けられないように)
		if p.arms_bound():
			game.set_prompt("両手が泡のグローブに包まれていて、宝箱を開けられない")
			if Input.is_action_just_pressed("interact"):
				game.sfx.play("squeak", -6.0, 0.8)
				game.message("泡のグローブがふたの上をつるんと滑った… 宝箱を開けられない!", 2.5)
			return
		game.set_prompt("E : 宝箱を開ける")
		if Input.is_action_just_pressed("interact"):
			_open(p)


func _open(p) -> void:
	opened = true
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", 1.9, 0.3)
	if mimic:
		remove_from_group("target")
		leak.visible = false
		trap_t = 0.55
		game.sfx.play("debuff")
		game.message("ミミックだ! 箱の中からシャボン玉が膨れ上がる…! 離れろ!")
	else:
		game.sfx.play("pickup")
		var opts: Array = ["spread", "shield"]
		if p.charms < 3:
			opts.append("charm")
			opts.append("charm")
		opts.append("ember")
		if p.remedies < p.REMEDY_MAX:
			opts.append("remedy")
		match opts[randi() % opts.size()]:
			"charm":
				p.charms += 1
				game.message("「泡除けの護符」を手に入れた! (Q: 閉じ込められたとき即脱出)")
			"ember":
				game.add_ember()
			"remedy":
				p.remedies += 1
				game.message("「泡ほどきの香水」を手に入れた! (R: 体についた泡が、ランダムに 1 つ〜全部ほどける)", 4.0)
			"spread":
				p.spread_t = 30.0
				game.message("「散弾針」を手に入れた! 30秒間、針を3本ずつ投げられる!")
			"shield":
				p.shield = mini(p.shield + 2, 3)
				game.message(tr("「泡の盾」を手に入れた! シャボン玉を %d 回はじき返せる。") % p.shield)
		FX.pop(game.level, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.5), 0.5)


func _spring(p, d: float) -> void:
	game.sfx.play_at("blub", global_position)
	if d < 2.7 and not p.captured and p.invuln <= 0.0:
		p.capture(24.0, "ミミックの吐いた分厚いシャボン玉に閉じ込められた!")
	else:
		trap_bub.visible = true
		trap_bub.position = Vector3(0, 0.8, 0)
		trap_bub.scale = Vector3.ONE * 0.3
		var tw := create_tween()
		tw.tween_property(trap_bub, "scale", Vector3.ONE * 2.3, 0.3)
		tw.tween_callback(func() -> void:
			trap_bub.visible = false
			FX.pop(game.level, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.75, 0.95), 2.0)
			game.sfx.play_at("bigpop", global_position))
		game.message("間一髪、ミミックのシャボン玉をかわした!")


func on_needle(_dir: Vector3) -> void:
	if not mimic or opened:
		return
	hp -= 1
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.7, 0.9), 0.3)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, aim_point(), Color(1.0, 0.7, 0.9), 1.2)
		game.sfx.play_at("bigpop", global_position)
		if randf() < 0.4:
			game.message("ミミックを見破って倒した! 気力の薬を落とした。")
			game.level.spawn_pickup("potion", position)
		else:
			game.message("ミミックを見破って倒した!")
		queue_free()
