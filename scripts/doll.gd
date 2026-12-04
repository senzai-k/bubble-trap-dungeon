extends Node3D
# ギャラリーの分身: いまの自分の姿 (キャラクター・ポーズ・体についた泡) を、そのままその場に残す。
#  キャラクターを切り替えてから置けば、いろいろなキャラクターを並べられる。当たり判定はなく、罠にもかからない (飾り)。
#  シャボン玉に包まれた姿は、泡の中でゆっくりもがきながら、ぷかぷか浮き沈みする。

const FX = preload("res://scripts/fx.gd")
const Motion = preload("res://scripts/motion.gd")
const PlayerScript = preload("res://scripts/player.gd")

var game
var body: Node3D = null      # 人形 (player.gd と同じ作り)
var bubbled := false
var t := 0.0
var base_y := 0.0


# いまのプレイヤーの姿を写し取る。呼ぶ前に、この Node を木に入れておくこと
func copy_from(p) -> String:
	global_position = p.global_position
	base_y = global_position.y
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
	var err: String = body.apply_skin(p.skin_path) if p.skin_path != "" else ""
	body.motion = p.motion.duplicate(true)
	body.fit = p.fit.duplicate(true)
	body.model.scale = p.model.scale
	# 置いたときの表情のまま
	body.set_face_now(p.face_now)
	bubbled = p.captured and not p.swallowed and p.squeeze == null
	# 向きと姿勢
	body.tilt.transform = p.tilt.transform
	body.tilt.visible = true
	body.model.visible = true
	for pair in [[body.arm_r, p.arm_r], [body.arm_l, p.arm_l], [body.leg_r, p.leg_r], [body.leg_l, p.leg_l]]:
		(pair[0] as Node3D).rotation = (pair[1] as Node3D).rotation
	for jn in p.joints:
		(body.joints[jn] as Node3D).rotation = (p.joints[jn] as Node3D).rotation
	# 体についた泡
	for i in p.bind_bubbles.size():
		_copy_look(body.bind_bubbles[i], p.bind_bubbles[i])
	for i in p.sticky_bits.size():
		_copy_look(body.sticky_bits[i], p.sticky_bits[i])
	for i in p.sleep_bubbles.size():
		_copy_look(body.sleep_bubbles[i], p.sleep_bubbles[i])
	for pair in [[body.leg_ball, p.leg_ball], [body.head_bubble, p.head_bubble], [body.allure_ring, p.allure_ring],
			[body.hypno_ring, p.hypno_ring], [body.confuse_fx, p.confuse_fx], [body.float_ring, p.float_ring],
			[body.gum_bubble, p.gum_bubble], [body.nose_bubble, p.nose_bubble]]:
		_copy_look(pair[0], pair[1])
	if p.confuse_fx.visible:
		var q: Label3D = body.confuse_marks[0]
		q.visible = true
		q.modulate.a = 0.95
		q.outline_modulate.a = 0.85
		q.position = Vector3(-0.22, 0.38, 0)
	body.shield_bubble.visible = false
	body.cap_bubble.visible = bubbled
	if bubbled:
		body.cap_bubble.transform = p.cap_bubble.transform
		body.cap_bubble.scale = p.cap_bubble.scale
		body.cap_mat.set_shader_parameter("tint", p.cap_tint)
		body.cap_mat.set_shader_parameter("tint_amount", p.cap_tint_amount)
	body._pose_skin()
	return err


func _copy_look(to: Node3D, from: Node3D) -> void:
	to.visible = from.visible
	to.transform = from.transform


func _process(delta: float) -> void:
	if body == null or not bubbled:
		return
	t += delta
	# 泡の中で、ゆっくり回りながら少しだけもがく
	var bw: Vector3 = body.motion["body"]
	body.tilt.rotation = Vector3(sin(t * 0.9) * bw.x * 0.6, body.tilt.rotation.y + delta * bw.y * 0.4, cos(t * 0.7) * bw.z * 0.6)
	var amp := 0.18 + 0.18 * maxf(sin(t * 0.8), 0.0)
	var pose := Motion.pose(body.motion, "struggle", t, amp)
	for jn in pose:
		body._joint_node(jn).rotation = pose[jn]
	body._pose_skin()
	global_position.y = base_y + sin(t * 1.6) * 0.1
