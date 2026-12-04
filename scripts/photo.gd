extends Node
# 撮影モード: 通常の迷宮でもギャラリーでも使える、スクリーンショットや動画を撮るための機能。
#   H : 画面の表示 (ぜんぶ → 文字やゲージを隠す → 泡の膜などの画面の効果も隠す → ぜんぶ)
#   P : 時間を止める      N : (止めている間) コマ送り      B : スロー再生
#   I : 敵と仕掛けだけを止める (自分は動ける)
#   F : フリーカメラ      G : カメラの固定 (位置も向きも → 位置だけ固定して自分を追う → もどす)
#   ホイール: ズーム   Z / X: 傾き   R: ズームと傾きをもどす
#   O : 自分の体を隠す    Y : 撮影用の明かり    U : 構図の線    F2 : 画面を保存    F1 : 操作の一覧
#   ギャラリーでは 1〜9 で好きな泡をつけ、0 でぜんぶはずせる (- はフーセンガム、^ はうとうと催眠)

const FX = preload("res://scripts/fx.gd")

enum { CAM_PLAYER, CAM_FREE, CAM_FIXED, CAM_FOLLOW }

const SLOW := [1.0, 0.5, 0.25, 0.1]
const FLY_SPEED := 7.0
const LIGHT_ENERGY := [0.0, 0.9, 2.0]
const AMBIENT := [0.5, 0.95, 1.6]
const STEP_FRAMES := 4            # コマ送り1回で進むフレーム数 + 1
const FOV_STD := 72.0
const FOV_MIN := 14.0
const FOV_MAX := 110.0
const GALLERY_KEYS := {KEY_1: "capture", KEY_2: "bind", KEY_3: "heavy", KEY_4: "float", KEY_5: "shrink",
	KEY_6: "sticky", KEY_7: "blind", KEY_8: "allure", KEY_9: "hypno", KEY_0: "", KEY_MINUS: "gum", KEY_EQUAL: "doze"}

var game
var cam: Camera3D
var light: OmniLight3D
var ui_level := 0                 # 0 ぜんぶ表示, 1 文字やゲージを隠す, 2 画面の効果も隠す
var cam_mode := CAM_PLAYER
var frozen := false               # 時間を止めている
var stage_stopped := false        # 敵と仕掛けだけ止めている
var slow_i := 0
var light_i := 0
var grid_on := false
var help_on := false
var cam_yaw := 0.0
var cam_pitch := 0.0
var cam_roll := 0.0
var cam_fov := FOV_STD
var step_left := 0                # コマ送り中の残りフレーム
var saving := false
var last_saved := ""              # 最後に保存したファイル (テスト用)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.far = 200.0
	cam.fov = FOV_STD
	add_child(cam)
	light = OmniLight3D.new()
	light.omni_range = 22.0
	light.omni_attenuation = 0.8
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.97, 0.93)
	light.light_energy = 0.0
	light.visible = false
	add_child(light)


# 撮影の機能を何か使っているか (画面の表示を隠すのは含まない)
func active() -> bool:
	return cam_mode != CAM_PLAYER or frozen or stage_stopped or slow_i != 0 or light_i != 0 or game.player.photo_hidden


func cam_active() -> bool:
	return cam_mode != CAM_PLAYER


# フリーカメラの間は、移動やジャンプの入力はカメラが使う
func blocks_player() -> bool:
	return cam_mode == CAM_FREE


# 敵と仕掛けを止めている間は、針が宙で止まってしまうので投げられない
func blocks_needle() -> bool:
	return stage_stopped


# マウスの動きとホイールを、撮影のカメラが使っているか
func takes_mouse() -> bool:
	return cam_mode != CAM_PLAYER


func _playing() -> bool:
	return game.state == game.PLAY


# ---- キー ----

# 撮影のキーなら true
func handle_key(code: Key) -> bool:
	if not _playing() or saving:
		return false
	match code:
		KEY_H:
			set_ui_level((ui_level + 1) % 3)
		KEY_F1:
			if ui_level != 0:
				set_ui_level(0)
				help_on = true
			else:
				help_on = not help_on
		KEY_P:
			set_frozen(not frozen)
		KEY_N:
			if frozen:
				step_left = STEP_FRAMES
				get_tree().paused = false
		KEY_B:
			slow_i = (slow_i + 1) % SLOW.size()
			Engine.time_scale = SLOW[slow_i]
			_note(tr("スロー: %s 倍速") % str(SLOW[slow_i]))
		KEY_I:
			set_stage_stopped(not stage_stopped)
		KEY_F:
			set_cam_mode(CAM_PLAYER if cam_mode == CAM_FREE else CAM_FREE)
		KEY_G:
			match cam_mode:
				CAM_FIXED:
					set_cam_mode(CAM_FOLLOW)
				CAM_FOLLOW:
					set_cam_mode(CAM_PLAYER)
				_:
					set_cam_mode(CAM_FIXED)
		KEY_R:
			cam_roll = 0.0
			cam_fov = FOV_STD
		KEY_O:
			set_hidden(not game.player.photo_hidden)
		KEY_Y:
			set_light((light_i + 1) % LIGHT_ENERGY.size())
		KEY_U:
			grid_on = not grid_on
		KEY_F2:
			save_shot()
		_:
			if game.sandbox() and GALLERY_KEYS.has(code):
				give_bubble(GALLERY_KEYS[code])
				return true
			return false
	return true


func _note(text: String) -> void:
	if ui_level == 0:
		game.hud.show_toast(text, 1.6)


func set_ui_level(v: int) -> void:
	ui_level = v
	get_tree().call_group("sign3d", "set_visible", v == 0)
	# 隠すときも、少しの間だけ戻し方を出す
	game.hud.show_toast(["画面の表示: ぜんぶ表示", "画面の表示: 文字とゲージを隠した (H で次へ)", "画面の表示: 泡の膜などの効果も隠した (H で戻す)"][v], 1.4)


func set_frozen(on: bool) -> void:
	if on == frozen:
		return
	frozen = on
	step_left = 0
	get_tree().paused = on
	_note("時間を止めた (P で動かす / N でコマ送り)" if on else "時間が動き出した")


func set_stage_stopped(on: bool) -> void:
	if on == stage_stopped or game.level == null:
		return
	stage_stopped = on
	if on:
		# 止めても床や壁の当たり判定は残るようにする
		for co in game.level.find_children("*", "CollisionObject3D", true, false):
			(co as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		game.level.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		game.level.process_mode = Node.PROCESS_MODE_PAUSABLE
	_note("敵と仕掛けを止めた (I で動かす)" if on else "敵と仕掛けが動き出した")


func set_hidden(on: bool) -> void:
	var p = game.player
	p.photo_hidden = on
	# 時間が止まっていても、すぐに反映する
	p.tilt.visible = not on
	if on:
		p.cap_bubble.visible = false
		p.shield_bubble.visible = false
	else:
		p.cap_bubble.visible = p.captured and not p.swallowed and p.squeeze == null
	_note("自分の体を隠した (O で戻す)" if on else "自分の体を表示した")


func set_light(i: int) -> void:
	light_i = i
	light.light_energy = LIGHT_ENERGY[i]
	light.visible = i > 0
	game.env.ambient_light_energy = AMBIENT[i]
	_note(tr("撮影の明かり: %s") % tr(["なし", "弱", "強"][i]))


func set_cam_mode(m: int) -> void:
	if m == cam_mode:
		return
	var from: Camera3D = cam if cam_mode != CAM_PLAYER else game.player.camera
	if cam_mode == CAM_PLAYER:
		# いまの画面の位置と向きから始める
		cam.global_transform = from.global_transform
		var e := from.global_transform.basis.get_euler()
		cam_pitch = e.x
		cam_yaw = e.y
		cam_roll = 0.0
		cam_fov = from.fov
	cam_mode = m
	if m == CAM_PLAYER:
		game.player.camera.current = true
		cam_roll = 0.0
		cam_fov = FOV_STD
		_note("カメラをもどした")
		return
	cam.current = true
	cam.fov = cam_fov
	match m:
		CAM_FREE:
			_note("フリーカメラ (WASD・SPACE・SHIFT で移動 / F でもどる)")
		CAM_FIXED:
			_note("カメラを固定した (G で「自分を追う」固定へ)")
		CAM_FOLLOW:
			_note("カメラの位置を固定して、自分を追う (G でもどる)")


# ギャラリー: 数字キーで好きな泡をつける ("" はぜんぶはずす)。時間を止めていても見た目が変わる
func give_bubble(kind: String) -> void:
	var p = game.player
	if p.frozen:
		return
	p.ban_free = true      # 撮影用に自分でつける泡は、出禁の設定を受けない
	_put_bubble(p, kind)
	p.ban_free = false
	if frozen:
		p.refresh_pose(0.4)
		if p.photo_hidden:
			set_hidden(true)


func _put_bubble(p, kind: String) -> void:
	match kind:
		"":
			p.clear_bubbles()
		"capture":
			if p.captured:
				return
			p.invuln = 0.0
			p.capture(14.0, "", {"force": true})
			if frozen:
				p.cap_bubble.scale = Vector3.ONE * p.cap_r()
		"bind":
			if p.captured:
				p.escape()
			p.invuln = 0.0
			p.add_bind(1)
		"gum", "doze":
			# フーセンガム / うとうと催眠 (鼻ちょうちん): 泡の中なら、いったん出てからつける
			if p.captured:
				p.escape()
			p.invuln = 0.0
			p.status.erase("gum")
			p.status.erase("doze")
			if kind == "gum":
				p.apply_gum()
			else:
				p._start_doze()
		_:
			if p.captured:
				p.status[kind] = p.stick_dur(float(p.STATUS_DUR.get(kind, 6.0)))
			else:
				p.invuln = 0.0
				p.apply_status(kind)


# ---- 毎フレーム ----

func _input(event: InputEvent) -> void:
	if game == null or not _playing():
		return
	var mouse_on := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and mouse_on:
		if cam_mode == CAM_FREE:
			cam_yaw -= event.relative.x * 0.0028 * (cam_fov / FOV_STD)
			cam_pitch = clampf(cam_pitch - event.relative.y * 0.0028 * (cam_fov / FOV_STD), -1.55, 1.55)
		elif cam_mode == CAM_PLAYER and frozen:
			# 時間を止めている間はプレイヤーが入力を受けないので、ここでまわりを回す
			var p = game.player
			p.yaw -= event.relative.x * 0.0028
			p.pitch = clampf(p.pitch - event.relative.y * 0.0028, -1.4 if p.first_person else -1.25, 1.3 if p.first_person else 0.5)
	elif event is InputEventMouseButton and event.pressed:
		var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
		var down: bool = event.button_index == MOUSE_BUTTON_WHEEL_DOWN
		if not up and not down:
			return
		if cam_mode != CAM_PLAYER:
			cam_fov = clampf(cam_fov * (0.92 if up else 1.087), FOV_MIN, FOV_MAX)
		elif frozen and not game.player.first_person:
			game.player.cam_dist = clampf(game.player.cam_dist * (0.88 if up else 1.136), game.player.CAM_MIN, game.player.CAM_MAX)


func _process(delta: float) -> void:
	if game == null or game.player == null:
		return
	# スロー中でも、カメラは同じ速さで動かす
	var real := delta / maxf(Engine.time_scale, 0.01)
	if step_left > 0 and _playing():
		# (秒で数えると、1フレームが長いときに何も進まないうちに止まってしまうので、フレームで数える)
		step_left -= 1
		if step_left == 0 and frozen:
			get_tree().paused = true
	var p = game.player
	if frozen and _playing() and get_tree().paused:
		p.update_camera(real)
	if light_i > 0:
		var view: Camera3D = cam if cam_mode != CAM_PLAYER else p.camera
		light.global_position = view.global_position + Vector3(0, 0.6, 0)
	if cam_mode == CAM_PLAYER or not _playing():
		return
	if Input.is_physical_key_pressed(KEY_Z):
		cam_roll += real * 0.8
	if Input.is_physical_key_pressed(KEY_X):
		cam_roll -= real * 0.8
	match cam_mode:
		CAM_FREE:
			var basis := Basis.from_euler(Vector3(cam_pitch, cam_yaw, 0))
			var mv := basis.x * Input.get_axis("move_l", "move_r") + basis.z * Input.get_axis("move_f", "move_b")
			if Input.is_physical_key_pressed(KEY_SPACE):
				mv += Vector3.UP
			if Input.is_physical_key_pressed(KEY_SHIFT):
				mv += Vector3.DOWN
			var spd := FLY_SPEED * (0.25 if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 1.0)
			if mv.length() > 1.0:
				mv = mv.normalized()
			var np := cam.global_position + mv * spd * real
			# 迷宮から遠くへは行かないように
			var lv = game.level
			np.x = clampf(np.x, -12.0, lv.w * 4.0 + 12.0)
			np.z = clampf(np.z, -12.0, lv.h * 4.0 + 12.0)
			np.y = clampf(np.y, -5.0, 22.0)
			cam.global_position = np
		CAM_FOLLOW:
			var to: Vector3 = p.global_position + Vector3(0, 1.0 * p.size_scale + p.float_y * 0.5, 0) - cam.global_position
			if to.length() > 0.2:
				var want_yaw := atan2(-to.x, -to.z)
				var want_pitch := atan2(to.y, Vector2(to.x, to.z).length())
				var k := 1.0 - exp(-real * 8.0)
				cam_yaw = lerp_angle(cam_yaw, want_yaw, k)
				cam_pitch = lerpf(cam_pitch, clampf(want_pitch, -1.5, 1.5), k)
				# 移動の向きは、画面の見え方に合わせる
				p.yaw = cam_yaw
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(cam_pitch, cam_yaw, cam_roll)), cam.global_position)
	cam.fov = cam_fov
	if cam_mode == CAM_FIXED:
		p.yaw = cam_yaw


# ---- 保存 ----

func save_shot() -> void:
	if saving:
		return
	saving = true
	game.hud.set_photo_capturing(true)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	game.hud.set_photo_capturing(false)
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_")
	var fname := "bubble_%s_%03d.png" % [stamp, Time.get_ticks_msec() % 1000]
	var msg := ""
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(img.save_png_to_buffer(), fname, "image/png")
		last_saved = fname
		msg = "画像を保存した (ブラウザのダウンロード)"
	else:
		# 自動テスト中は、ピクチャ フォルダには書き込まない
		var testing := not OS.get_cmdline_user_args().is_empty()
		var base := "user://photos" if testing else OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("泡沫の迷宮")
		DirAccess.make_dir_recursive_absolute(base)
		var path := base.path_join(fname)
		if img.save_png(path) == OK:
			last_saved = path
			# (フォルダの場所には PC のユーザー名が入るので、画面には出さない)
			msg = "画像を保存した (ピクチャ フォルダの「泡沫の迷宮」)"
		else:
			msg = "画像を保存できなかった"
	game.sfx.play("click")
	game.hud.show_toast(msg, 2.2)
	saving = false


# ---- もどす ----

# カメラ・時間・敵の停止をもどす (層の移動や、タイトルへ戻るとき)。画面の表示と明かりはそのまま
func reset_camera() -> void:
	if cam_mode != CAM_PLAYER:
		cam_mode = CAM_PLAYER
		game.player.camera.current = true
	cam_roll = 0.0
	cam_fov = FOV_STD
	if frozen:
		frozen = false
		step_left = 0
		get_tree().paused = false
	if stage_stopped:
		set_stage_stopped(false)
	if slow_i != 0:
		slow_i = 0
		Engine.time_scale = 1.0


# ぜんぶもどす
func reset_all() -> void:
	reset_camera()
	if light_i != 0:
		set_light(0)
	if game.player.photo_hidden:
		set_hidden(false)
	grid_on = false
	help_on = false
	if ui_level != 0:
		ui_level = 0
		get_tree().call_group("sign3d", "set_visible", true)


# 左下の一覧の文
func help_text() -> String:
	var onoff := func(b: bool) -> String: return tr("オン") if b else tr("オフ")
	var cams := ["ふつう", "フリー", "固定", "固定して自分を追う"]
	var lines: Array = [
		tr("【撮影】  F1 : この一覧を出す / 隠す"),
		tr("H : 画面の表示を隠す    F2 : 画面を保存"),
		tr("P : 時間を止める [%s]    N : コマ送り") % onoff.call(frozen),
		tr("B : スロー [%s 倍速]    I : 敵と仕掛けを止める [%s]") % [str(SLOW[slow_i]), onoff.call(stage_stopped)],
		tr("F : フリーカメラ    G : カメラ固定    [%s]") % tr(cams[cam_mode]),
		tr("ホイール : ズーム    Z / X : 傾き    R : もどす"),
		tr("フリーカメラ中: WASD・SPACE・SHIFT で移動 (右クリックでゆっくり)"),
		tr("O : 自分を隠す    Y : 明かり    U : 構図の線"),
	]
	if game.sandbox():
		lines.append(tr("ギャラリー: 1 閉じ込め / 2 手錠・足かせ / 3 鈍足 / 4 浮遊 / 5 縮小"))
		lines.append(tr("6 粘着 / 7 泡視界 / 8 泡魅了 / 9 催眠 / 0 ぜんぶはずす"))
		lines.append(tr("- フーセンガム / ^ うとうと催眠 (鼻ちょうちん)"))
	return "\n".join(PackedStringArray(lines))
