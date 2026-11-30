extends SubViewportContainer
# キャラクターのプレビュー (小さな別の世界に、プレイヤーと同じ作りの人形を立たせる)。
#  ドラッグで回せて、ホイールでズームできる。キャラクターの一覧 (skin_list.gd) で使う。

const FX = preload("res://scripts/fx.gd")
const Motion = preload("res://scripts/motion.gd")
const PlayerScript = preload("res://scripts/player.gd")

var viewport: SubViewport
var cam: Camera3D
var doll: Node3D = null
var skin := ""              # いま人形が着ているモデル (絶対パス。"" は標準の体)
var cam_yaw := 0.45
var cam_dist := 4.2
var dragging := false
var t := 0.0
var _view_size := Vector2i(500, 600)


func _init(view_size: Vector2i = Vector2i(500, 600)) -> void:
	_view_size = view_size


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_input)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = _view_size
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.18, 0.32)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.82, 0.95)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI * 0.8, 0)
	sun.light_energy = 0.9
	viewport.add_child(sun)
	var floor_mat := FX.mat(Color(0.34, 0.3, 0.5), 0.9)
	FX.mesh(viewport, FX.cyl(1.1, 1.1, 0.04, 40), floor_mat, Vector3(0, -0.02, 0))
	FX.mesh(viewport, FX.torus(1.02, 1.1), FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.5, 0.6), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.2, 1))
	cam = Camera3D.new()
	cam.fov = 40.0
	viewport.add_child(cam)


# 人形をそのモデルにする。失敗したらエラーの文を返す (そのときは標準の体になる)
func show_skin(path: String) -> String:
	if doll == null:
		doll = PlayerScript.new()
		viewport.add_child(doll)
		doll.setup_as_doll()
		cam.make_current()
		skin = ""
	if path == skin:
		return ""
	var err: String = doll.apply_skin(path)
	if err != "":
		doll.apply_skin("")
		skin = ""
		return err
	skin = path
	return ""


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(1.6, cam_dist * 0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(6.0, cam_dist / 0.9)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		dragging = false
		return
	if doll == null:
		return
	t += delta
	doll.preview_pose("idle", t, 1.0, false)
	var center := Vector3(0, 0.92, 0)
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.25, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)
