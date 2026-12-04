extends SubViewportContainer
# 部屋づくりの左下の詳細パネルの、3D の見た目。選んだもの (にマウスを乗せたもの) の小さな模型を、ゆっくり回して見せる。
#  模型は preview_models.gd が作る。ドラッグで回せて、ホイールでズームできる。
#  作った模型は取っておいて (見えるものだけ出す)、同じものを選び直してもまた作らない。

const FX = preload("res://scripts/fx.gd")
const PreviewGame = preload("res://scripts/preview_game.gd")
const PreviewModels = preload("res://scripts/preview_models.gd")

var ch := "."                 # いま出している記号
var viewport: SubViewport
var cam: Camera3D
var stage: Node3D
var game_stub: Node
var models: Dictionary = {}   # 記号 -> {"root": 模型, "center": 中心, "radius": 大きさ}
var skin := ""                # 人形 (記号 0) が着るモデル
var cam_yaw := 0.6
var zoom := 1.0
var dragging := false
var drag_off := 0.0          # 正面から写すものを、ドラッグでずらした量
var clock := 0.0
var _view_size := Vector2i(280, 280)


func _init(view_size: Vector2i = Vector2i(280, 280)) -> void:
	_view_size = view_size


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_input)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = _view_size
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.14, 0.27)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.98)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI * 0.8, 0)
	sun.light_energy = 0.9
	viewport.add_child(sun)
	stage = Node3D.new()
	viewport.add_child(stage)
	game_stub = PreviewGame.new()
	stage.add_child(game_stub)
	cam = Camera3D.new()
	cam.fov = 38.0
	viewport.add_child(cam)
	cam.make_current()
	show_item(ch)


# 記号 c の模型を出す (人形は skin_path のモデルを着る)
func show_item(c: String, skin_path: String = "") -> void:
	if viewport == null:
		ch = c
		skin = skin_path
		return
	if c == "0" and skin_path != skin and models.has("0"):
		(models["0"]["root"] as Node3D).queue_free()
		models.erase("0")
	skin = skin_path
	if models.has(ch):
		(models[ch]["root"] as Node3D).visible = false
	ch = c
	if not models.has(c):
		var root := PreviewModels.build(stage, c, game_stub, skin)
		models[c] = {"root": root, "center": Vector3.ZERO, "radius": 1.3, "swing": PreviewModels.view_swing(c), "age": 0.0}
		_measure(c)
	(models[c]["root"] as Node3D).visible = true
	zoom = 1.0
	drag_off = 0.0


# 模型の大きさを測りなおす (ふくらんで出てくるものがあるので、出して少しの間は測りつづける)
func _measure(c: String) -> void:
	var m: Dictionary = models[c]
	var box := PreviewModels.bounds(m["root"])
	m["center"] = box.get_center()
	m["radius"] = maxf(box.size.length() * 0.5, 2.2 if not (m["swing"] as Array).is_empty() else 1.3)


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(0.45, zoom * 0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(1.8, zoom / 0.9)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012
		drag_off = clampf(drag_off - event.relative.x * 0.012, -1.3, 1.3)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		dragging = false
		return
	if not models.has(ch):
		return
	clock += delta
	if float(models[ch]["age"]) < 1.0:
		models[ch]["age"] = float(models[ch]["age"]) + delta
		_measure(ch)
	if not dragging:
		cam_yaw += delta * 0.5
	var m: Dictionary = models[ch]
	var yaw := cam_yaw
	var swing: Array = m["swing"]
	if not swing.is_empty():
		yaw = float(swing[0]) + sin(clock * 0.6) * float(swing[1]) * (0.0 if dragging else 1.0) + drag_off
	var center: Vector3 = m["center"]
	var dist: float = float(m["radius"]) / tan(deg_to_rad(cam.fov) * 0.5) * 1.08 * zoom
	cam.position = center + Vector3(sin(yaw), 0.42, cos(yaw)).normalized() * dist
	cam.look_at(center)
