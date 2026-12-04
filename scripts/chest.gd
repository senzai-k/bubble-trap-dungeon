extends Node3D
# 宝箱とミミック。ミミックはふたの隙間から小さな泡が漏れている。
#  ミミックを開けると、分厚いシャボン玉に閉じ込められる。GUM_CHANCE の確率で、かわりにフーセンガムの呪いを受ける (player.apply_gum)。

const FX = preload("res://scripts/fx.gd")

const GUM_CHANCE := 0.4
const RENEW_T := 3.0          # ギャラリーで、開けてからまた現れるまでの秒数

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
var gum := false          # このミミックはフーセンガムを吐く (開けたときに決まる。force_gum でテストから決められる)
var force_gum := -1       # 0 = 閉じ込め / 1 = フーセンガム (-1 = 確率で決める)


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
				game.notice("泡のグローブがふたの上をつるんと滑った… 宝箱を開けられない!", 2.5)
			return
		game.set_prompt("E : 宝箱を開ける")
		if Input.is_action_just_pressed("interact"):
			_open(p)


# ギャラリーでは、開けて 3 秒ほどたつと、また新しい宝箱 (ミミックも同じ) が現れる
func _renew() -> void:
	if not is_inside_tree() or game == null or not game.gallery_mode:
		return
	var p = game.player
	# すぐそばに立っているときは、ようすを見てから
	if Vector2(p.global_position.x - position.x, p.global_position.z - position.z).length() < 1.2:
		get_tree().create_timer(1.0, false).timeout.connect(_renew)
		return
	visible = true
	opened = false
	hp = 3
	trap_t = -1.0
	gum = false
	lid.rotation.x = 0.0
	if mimic:
		add_to_group("target")
		leak_t = 0.0
		leak.visible = true
		trap_bub.visible = false
	FX.pop(game.level, global_position + Vector3(0, 0.6, 0), Color(0.75, 0.9, 1.0), 0.6)
	game.sfx.play_at("blub", global_position, -8.0)


func _open(p) -> void:
	opened = true
	if game.gallery_mode:
		get_tree().create_timer(RENEW_T, false).timeout.connect(_renew)
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", 1.9, 0.3)
	if mimic:
		remove_from_group("target")
		leak.visible = false
		trap_t = 0.55
		gum = randf() < GUM_CHANCE if force_gum < 0 else force_gum == 1
		game.sfx.play("debuff")
		if gum:
			trap_bub.material_override.set_shader_parameter("tint", FX.kind_color("gum"))
			game.message("ミミックだ! 箱の中からピンクのフーセンガムが飛び出した…! 離れろ!")
		else:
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
				game.notice("「泡除けの護符」を手に入れた! (Q: 閉じ込められたとき即脱出)")
			"ember":
				game.add_ember()
			"remedy":
				p.remedies += 1
				game.notice("「泡ほどきの香水」を手に入れた! (R: 体についた泡が、ランダムに 1 つ〜全部ほどける)", 4.0)
			"spread":
				p.spread_t = 30.0
				game.notice("「散弾針」を手に入れた! 30秒間、針を3本ずつ投げられる!")
			"shield":
				p.shield = mini(p.shield + 2, 3)
				game.notice(tr("「泡の盾」を手に入れた! シャボン玉を %d 回はじき返せる。") % p.shield)
		FX.pop(game.level, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.5), 0.5)


func _spring(p, d: float) -> void:
	game.sfx.play_at("blub", global_position)
	if d < 2.7 and not p.captured and p.invuln <= 0.0 and gum and not p.has_status("gum") and not p.swallowed and p.squeeze == null:
		p.apply_gum()
		FX.pop(game.level, global_position + Vector3(0, 1.0, 0), FX.kind_color("gum"), 1.0)
	elif d < 2.7 and not p.captured and p.invuln <= 0.0 and not gum:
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
		game.message("間一髪、ミミックのフーセンガムをかわした!" if gum else "間一髪、ミミックのシャボン玉をかわした!")


func on_needle(_dir: Vector3) -> void:
	if not mimic or opened:
		return
	hp -= 1
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.7, 0.9), 0.3)
	if hp <= 0:
		game.add_kill(self)
		FX.pop(game.level, aim_point(), Color(1.0, 0.7, 0.9), 1.2)
		game.sfx.play_at("bigpop", global_position)
		if randf() < 0.4:
			game.notice("ミミックを見破って倒した! 気力の薬を落とした。")
			game.level.spawn_pickup("potion", position)
		else:
			game.message("ミミックを見破って倒した!")
		if game.gallery_mode:
			# 見学室では、倒しても少しするとまた現れる
			opened = true
			remove_from_group("target")
			visible = false
			get_tree().create_timer(RENEW_T, false).timeout.connect(_renew)
			return
		queue_free()
