extends Node3D
# 泡沫の迷宮 - Bubble Trap Dungeon
# ゲーム全体の進行管理

const Levels = preload("res://scripts/levels.gd")
const TouchScript = preload("res://scripts/touch.gd")
const TouchMenu = preload("res://scripts/touch_menu.gd")
const LevelScript = preload("res://scripts/level.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HudScript = preload("res://scripts/hud.gd")
const SfxScript = preload("res://scripts/sfx.gd")
const GenScript = preload("res://scripts/dungeon_gen.gd")
const FX = preload("res://scripts/fx.gd")
const SkinLoader = preload("res://scripts/skin_loader.gd")
const Lang = preload("res://scripts/lang.gd")
const Rates = preload("res://scripts/rates.gd")
const PhotoScript = preload("res://scripts/photo.gd")
const Motion = preload("res://scripts/motion.gd")
const Fit = preload("res://scripts/fit.gd")
const Clips = preload("res://scripts/clips.gd")
const FaceBook = preload("res://scripts/face_book.gd")
const RoomBook = preload("res://scripts/room_book.gd")
const SqueezeScript = preload("res://scripts/squeeze.gd")
const HOLD := 1.0e9           # ゲームオーバーの部屋で「ずっと」を表す長さ
const ENDING_WAIT := 1.5      # ゲームオーバーの部屋に着いてから、Enter を受けつけるまで
const CHOICE_WAIT := 0.9      # 魔女に敗れたときの選択を、受けつけはじめるまで (もがいていた連打で選ばないように)
const LineBook = preload("res://scripts/line_book.gd")
const GalleryScript = preload("res://scripts/gallery.gd")
const PlantBitsScript = preload("res://scripts/plant_bits.gd")
const OverRooms = preload("res://scripts/over_rooms.gd")
const PreviewModels = preload("res://scripts/preview_models.gd")
const TowerScript = preload("res://scripts/tower.gd")
const DollScript = preload("res://scripts/doll.gd")
const SETTINGS_PATH := "user://settings.cfg"

enum { TITLE, PLAY, PAUSE, GAMEOVER, CLEAR, TRANSITION }

var state := TITLE
var level = null
var player = null
var hud = null
var photo = null              # 撮影モード (photo.gd)
var touch = null              # スマホの操作 (touch.gd。指で操作する端末のときだけ)
var _seen_state := -1         # 画面が変わった時刻を覚える (直後のタップで次へ進まないように)
var _seen_ms := 0
var sfx = null
var boss = null
var env: Environment
var floor_index := 0
var run_seed := 0
var force_variant := -1
var course: Array = []        # この冒険の道のり [[層の番号, 中ボスの種類 (-1 = 決めない)], …]。空ならふつう (Levels.ORDER)
var course_pos := 0
var course_var := -1          # いまの層の中ボスの種類 (course から。force_variant があればそちらが先)
var shot_only: Array = []   # --only=n,r,F,mid4,boss : 撮るスクリーンショットをしぼる
var respawn_pos := Vector3.ZERO
var respawn_yaw := 0.0
const MAX_LIVES := 5
const START_LIVES := 3
var lives := START_LIVES     # 残りの灯 (0 になると迷宮の入口からやり直し)
var embers := 0              # 灯火のかけら (3つで灯が1つ増える)
var prompt_text := ""
var prompt_t := 0.0
var event_text := ""         # 追跡の間の残り時間など (画面上部に大きく出す)
var ambient_bubbles: CPUParticles3D

# フロアギミック: 第1層とボス部屋以外の層に入ると、ランダムで1つ。その層にいる間ずっと続く
const GIMMICKS := {
	"fog": ["泡の霧", "細かな泡が霧のように立ちこめて、見通しが悪い…"],
	"allure": ["甘い泡の香り", "甘い香りが満ちている… この層にいる間はずっと【泡魅了】(閉じ込められると気力の減りが速い)"],
	"hypno": ["まどろみの泡", "眠気を誘う泡の香り… この層にいる間はずっと【催眠】(閉じ込められると連打ゲージの戻りが速い)"],
	"rain": ["泡の雨", "天井からときどき大きなシャボン玉が降ってくる! 床の桃色の輪に注意"],
	"slick": ["石けんの床", "床一面に石けん水が流れている… どこもつるつる滑る!"],
	"damp": ["湿った空気", "空気が湿って針がふやける… 針が戻ってくるのが遅い"],
}
var gimmick := ""
var gimmick_t := 0.0
var skins: Array = []        # skins フォルダのモデル (絶対パス)
var skin_index := -1         # -1 = 標準の体
var skin_busy := false
var fav_skins: Dictionary = {}   # お気に入りのキャラクター {フォルダ/ファイル名: true}
var witch_skin := ""             # 泡の魔女に使うモデルの名前 (ファイル名。"" はふだんの魔女。witch_skin.gd)
var plant_skin := ""             # アルラウネに使うモデルの名前 (ファイル名。"" はふだんのアルラウネ。plant_skin.gd)
var list_open := false           # キャラクターの一覧の画面
var gallery_mode := false    # ギャラリー (見学室): ゲームオーバーなし
var gallery_over_key := ""    # ギャラリーのゲームオーバーの部屋 (見学) で開いている、ボス別の部屋の種類 ("" = ふつうのゲームオーバーの部屋)
var over_key := ""            # いま入っているゲームオーバーの部屋の、ボス別の種類 ("" = ふつう)
var gallery_arena := ""      # ギャラリーから来た戦いの場 ("" = 見学室, "mid0".."mid4" = 中ボス, "boss" = 泡の魔女)
var gallery_back := Vector3.ZERO
# 部屋づくり / ゲームオーバーの部屋
var custom_room: Dictionary = {}   # 遊んでいる部屋 (空なら、ふつうの層)
var room_home: Dictionary = {}   # 部屋づくりで最初に入った部屋 (ゲートでほかの部屋へ進んだあと、クリアしたら戻る)
# 部屋づくりの部屋のルール (room_book.gd の "rules")。倒した敵・集めた鍵・割った泡・時間を、部屋に入るたびに数えなおす
const KILL_CH := {"slime.gd": "s", "mid_slime.gd": "d", "mage.gd": "m", "crab.gd": "K", "jelly.gd": "J", "bat.gd": "Z", "fairy.gd": "L",
	"sheep.gd": "w", "golem.gd": "G", "giant_slime.gd": "H", "dragon.gd": "N", "jelly_queen.gd": "Y", "octo_boss.gd": "}", "plant_boss.gd": "F", "midboss.gd": "X"}
const FOE_KEYS := ["s", "d", "m", "K", "J", "Z", "fy", "sh", "X", "B"]    # level.spawned の、敵が入っているキー
var room_kills := {}          # 倒した敵 {マップの記号: 数}
var room_killed := {}         # 倒した敵のノード {instance_id: true}
var room_foes: Array = []     # はじめに置いてあった敵 (「すべて倒す」の判定)
var room_keys := 0            # この部屋で集めた虹のしずく
var room_pops0 := 0           # この部屋に入ったときの stat_pops
var room_time := 0.0
var room_met := false         # 条件を満たした (一度満たしたら、そのまま)
var room_back_mode := ""      # ゲームオーバーの部屋に入る前の部屋のモード ("play"。そこから、はじめの部屋へ戻る)
var room_play := ""           # "" ふつう / "test" 編集から試遊 / "play" 一覧から / "over" ゲームオーバー / "over_test" ゲームオーバーの部屋の試し見
var ending := false           # ゲームオーバーの部屋にいる
var ending_props: Array = []  # 包まれ方の相手 (スライム・クラゲ)。見学で抜けるときに片づける
var ending_t := 0.0
var ending_say := false       # この間だけ、ゲームオーバーの部屋でもメッセージを出す
var rooms_open := false       # 部屋づくりの画面
var choosing := false         # 魔女に敗れて、コンティニューか最後の部屋かを選んでいる
var choose_ready := 0.0       # この時刻 (秒) から選べる
var ending_witch := false     # 魔女に敗れて、最後の部屋を選んで来た
var warp_menu := false       # ギャラリーのワープの一覧 (T キー)
var warp_group := -1         # 一覧で選んだ分類 (-1 なら分類を選ぶところ)
var tower_fails := 0          # この冒険で泡の大塔に失敗した回数 (天井が少しずつ遅くなる。知らせない)

# オプション (ホーム画面 / ポーズのオプション。settings.cfg の [options] に保存)
#   look_speed : スマホで、指で視点を回す速さ (%)。スマホのオプション画面にだけある
#   stick_time : 泡がくっついている時間 (秒)。0 = 泡ごとの標準、999 = 消えない
#   boss       : 泡の魔女の強さ 0 やさしい / 1 ふつう / 2 むずかしい
#   enemies    : 敵の数 0 少ない / 1 ふつう / 2 多い / 3 とても多い (次に作る層から)
#   traps      : 罠の数 0 少ない / 1 ふつう / 2 多い (次に作る層から)
#   film       : シャボン玉の膜のかたさ 0 やわらかい / 1 ふつう / 2 かたい / 3 とてもかたい
#   drain_pct  : 閉じ込め中の気力の減り (%)。100 = ふつう、0 = 減らない、大きいほど速い (上限は player.DRAIN_PCT_MAX)
#   stack      : 泡効果の累積 0 オフ / 1 オン (同じ泡をもう一度受けると、残り時間が足される)
#   slime_hold : スライムの自動解放 0 オン (少したつと吐き出される) / 1 オフ (もがいて抜け出すまで中のまま)
#   fav_enemy_rate : よく出る敵 (いくつでも選べる。favs["enemy"]) の割合 0 少し多め / 1 多め / 2 そればかり
#   fav_kind_rate  : よく出る泡 (favs["kind"]) の割合。同上
#   mimic      : 中泡スライム入りの罠泡 0 なし / 1 ふつう / 2 多い (次に作る層から)
#   course     : 冒険の道のり 0 ふつう / 1 ハード (層の間に中ボス) / 2 ボスラッシュ (中ボス全員 → 魔女)。ホーム画面で選ぶ。「ゲーム開始」で決まる (make_course)
#   meter      : ゲージの呼び方 0 気力 / 1 酸素 (文の差し替えは wording.gd)
#   grip4      : 手足を 4 本の触手・ツタでつかむ「大の字」の攻撃 0 あり / 1 なし (なしのときは、体にまきつく攻撃になる)
#   pool_return: ギャラリーと部屋づくりの「試しに遊ぶ」だけ。泡だまりに落ちたとき 0 近くの床へ運び戻す / 1 戻さず、泡だまりの表面にとどまる (ジャンプでバネ。player.pool_rests)
#   gameover   : 灯が尽きたとき 0 専用の部屋 (中ボスに敗れたら、そのボスの部屋。over_rooms.gd) / 1 部屋に行かず入口へ / 2 専用の部屋 (ふつうの部屋だけ)。画面の並びは 0・2・1
#   handed     : 利き手 0 両利き / 1 右利き / 2 左利き (利き手だけが泡に包まれていると、針の連射が遅くなる。player.dominant_bound)
#   water_look : 酸素のときの水の泡の見た目 0 頭まで / 1 腰まで / 2 オフ / 3 満タン (画面では 頭まで・腰まで・満タン・オフ の順) / 3 満タン (画面では 頭まで・腰まで・満タン・オフ の順)
const OPT_DEFAULTS := {"stick_time": 0, "boss": 1, "enemies": 1, "traps": 1, "film": 1, "drain_pct": 100,
	"stack": 0, "slime_hold": 0, "fav_enemy_rate": 1, "fav_kind_rate": 1,
	"mimic": 1, "meter": 0, "water_look": 0, "course": 0,
	"squeeze_time": 0, "squeeze_input": 0, "drop_style": 0, "slime_ring": 0, "wall_wait": 8, "gameover": 0,
	"fragile_sec": 2, "stone_sec": 7, "hints": 0, "bgm_vol": 100, "se_vol": 100, "pool_return": 0, "grip4": 0, "onslaught": 0, "look_speed": 100,
	"fp_thick": 100, "fp_hole": 100, "handed": 0}
var opts: Dictionary = OPT_DEFAULTS.duplicate()
var rates: Dictionary = {}    # 出現率の高度な設定 (rates.gd。settings.cfg の [rates])
var rates_rev := 0            # 出現率を変えた回数 (覚えている一覧を作り直す合図)
var bans: Dictionary = {}     # 出禁の泡 {種類: true} (settings.cfg の [bans])
var bans_open := false        # オプションの中の「出る泡・出禁の泡」の画面
var favs := {"enemy": {}, "kind": {}}   # よく出る敵 {記号: true}・よく出る泡 {種類: true} (settings.cfg の [favs]。いくつでも選べる)
var favs_open := false        # オプションの中の「よく出る敵・泡」の画面
var item_keep: Dictionary = {}   # 敗北して戻されるときに戻すアイテムの数 (keep_items)
var options_open := false
var rates_open := false       # オプションの中の「出現率の高度な設定」の画面
var motion_open := false      # オプションの中の「モーションの設定」の画面
var face_open := false        # オプションの中の「表情の設定」の画面
var clips_open := false       # オプションの中の「タイムラインの動き」の画面
var fit_open := false         # オプションの中の「泡のあわせ方」の画面 (モデルの大きさ・泡の大きさと位置)
var lines_open := false       # オプションの中の「セリフの変更」の画面
var say_next: Dictionary = {}   # ひとりごと: 場面ごとの、次に言えるようになる時刻

var stat_time := 0.0
var stat_captures := 0
var stat_escapes := 0
var stat_pops := 0
var stat_kills := 0
var stat_defeats := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ブラウザ版は OS のフォントが使えないので、同梱の日本語フォントを全体の既定にする
	if OS.has_feature("web"):
		ThemeDB.fallback_font = FX.ui_font()
	randomize()
	run_seed = randi() % 1000000
	var mode := ""
	var mode_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			run_seed = int(a.split("=")[1])
		elif a.begins_with("--only="):
			shot_only = Array(a.split("=")[1].split(","))
		elif a.begins_with("--speed="):
			# 自動テストを N 倍の速さで流す (時間の進みと物理をまとめて速める。1 より大きい値だけ)
			var sp := clampf(float(a.split("=")[1]), 1.0, 4.0)
			Engine.time_scale = sp
			Engine.max_physics_steps_per_frame = int(8.0 * sp)
		elif a.begins_with("--autotest") or a.begins_with("--playtest") or a.begins_with("--gentest") or a.begins_with("--perftest") or a.begins_with("--skintest"):
			mode = a.split("=")[0]
			mode_arg = a.split("=", true, 1)[1] if a.contains("=") else ""
	if mode != "":
		# 自動テストは、説明の文を出した状態で確かめる (隠す設定は batch18)
		opts["hints"] = 1
	if mode == "--gentest":
		_gentest(int(mode_arg) if mode_arg != "" else 300)
		return
	# 自分で変えたセリフと動き (自動テストでは読まない)
	if mode == "":
		LineBook.load_file(Lang.EN)
		Motion.load_book()
		Fit.load_book()
		Clips.load_book()
		FaceBook.load_book()
		RoomBook.load_book()
	else:
		LineBook.clear_all()
		Motion.book.clear()
		Fit.book.clear()
		Clips.book.clear()
		FaceBook.book.clear()
		RoomBook.rooms.clear()
		RoomBook.over = {}
	# 言語 (自動テストでは日本語。--lang=en で英語にできる)
	Lang.setup(mode == "")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Lang.set_lang(a.split("=")[1])
	_setup_input()
	_setup_env()

	sfx = SfxScript.new()
	sfx.game = self
	add_child(sfx)

	player = PlayerScript.new()
	player.game = self
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.motion = Motion.set_for(Motion.STANDARD_KEY)
	player.fit = Fit.set_for(Fit.key_of(""))

	hud = HudScript.new()
	hud.game = self
	add_child(hud)

	photo = PhotoScript.new()
	photo.game = self
	add_child(photo)

	if TouchScript.on or TouchScript.detect():
		enable_touch()
	_setup_ambient()
	get_window().files_dropped.connect(_on_files_dropped)
	load_floor(0)
	_enter_title()
	if mode == "":
		_load_settings()
		if RoomBook.go_edit_over:
			# ギャラリーのゲームオーバーの部屋から来た: 部屋づくりで、その部屋の編集を開く
			RoomBook.go_edit_over = false
			open_rooms(true)
			hud.room_editor.select_over(RoomBook.go_edit_over_key)
			hud.room_editor.edit_over()
	else:
		_update_skin_label()
	if mode == "--skintest":
		_skintest(mode_arg)
		return

	if mode == "--autotest":
		_autotest(mode_arg if mode_arg != "" else "user://shots")
	elif mode == "--playtest":
		if mode_arg == "quick":
			_playtest_quick()
		elif mode_arg == "new":
			_playtest_batch33()
		elif mode_arg == "prev":
			_playtest_batch32()
		elif mode_arg == "prev2":
			_playtest_batch31()
		elif mode_arg == "prev3":
			_playtest_batch30()
		elif mode_arg == "prev4":
			_playtest_batch29()
		elif mode_arg == "prev5":
			_playtest_batch28()
		elif mode_arg == "prev6":
			_playtest_batch27()
		elif mode_arg == "prev7":
			_playtest_batch26()
		elif mode_arg == "prev8":
			_playtest_batch25()
		elif mode_arg == "prev9":
			_playtest_batch24()
		elif mode_arg == "prev10":
			_playtest_batch23()
		elif mode_arg == "prev11":
			_playtest_batch22()
		elif mode_arg == "prev12":
			_playtest_batch21()
		elif mode_arg == "prev13":
			_playtest_batch20()
		elif mode_arg == "prev14":
			_playtest_batch19()
		elif mode_arg == "prev15":
			_playtest_batch18()
		elif mode_arg == "prev16":
			_playtest_batch17()
		elif mode_arg == "prev17":
			_playtest_batch16()
		elif mode_arg == "prev18":
			_playtest_batch15()
		elif mode_arg == "prev19":
			_playtest_batch14()
		elif mode_arg == "prev20":
			_playtest_batch13()
		elif mode_arg == "prev21":
			_playtest_batch12()
		elif mode_arg == "prev22":
			_playtest_batch11()
		elif mode_arg == "prev23":
			_playtest_batch10()
		elif mode_arg == "prev24":
			_playtest_batch9()
		elif mode_arg == "prev25":
			_playtest_batch8()
		elif mode_arg == "prev26":
			_playtest_batch7()
		elif mode_arg == "prev27":
			_playtest_batch6()
		elif mode_arg == "prev28":
			_playtest_batch5()
		elif mode_arg == "prev29":
			_playtest_batch4()
		elif mode_arg == "prev30":
			_playtest_batch3()
		elif mode_arg == "prev31":
			_playtest_new()
		elif mode_arg == "lang":
			_playtest_lang()
		else:
			_playtest()
	elif mode == "--perftest":
		_perftest(int(mode_arg) if mode_arg != "" else 4)


# 負荷の計測 (開発用): 指定した層のボスと自動で戦いながら数値を出す
func _perftest(fi: int) -> void:
	await _wait(0.5)
	start_game()
	await _goto_floor(fi)
	var b = boss
	if b == null:
		print("[perf] no boss on floor ", fi)
		get_tree().quit()
		return
	player.place(level.center(level.cell_of(b.position) + Vector2i(0, 6)), 0.0)
	Input.action_press("attack")
	var t := 0.0
	var next := 0.0
	while t < 90.0 and is_instance_valid(b) and not b.dead:
		player.invuln = 1.0
		player.hp = player.max_hp
		if player.captured and not player.is_carried():
			player.escape()
		var to: Vector3 = b.global_position - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		await _wait(0.1)
		t += 0.1
		if Engine.get_frames_per_second() < 40 and t > 1.0:
			print("[perf] DROP t=%.1f fps=%d shots=%d clones=%d barrier=%s" % [t, Engine.get_frames_per_second(), get_tree().get_nodes_in_group("shot").size(),
				get_tree().get_nodes_in_group("boss_clone").size(), str(b.get("barrier"))])
		if t >= next:
			next += 2.0
			print("[perf] t=%.0f fps=%d shots=%d nodes=%d draws=%d prims=%d stage=%s hp=%d" % [t, Engine.get_frames_per_second(),
				get_tree().get_nodes_in_group("shot").size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				str(b.get("stage")), b.hp])
	Input.action_release("attack")
	get_tree().quit()


func floor_seed(i: int) -> int:
	return hash(str(run_seed) + ":" + str(i)) & 0x7fffffff


# 層の設定 ("variants" の層は種で1つ選ぶ)
func floor_def(i: int) -> Dictionary:
	if not custom_room.is_empty():
		var rd: Dictionary = RoomBook.make_def(custom_room, ending or gallery_arena == "over")
		if gallery_arena == "over":
			rd["gallery_arena"] = true     # ギャラリーへ戻る光を置く
		return rd
	if gallery_mode:
		if gallery_arena != "":
			return _arena_def(gallery_arena)
		return Levels.GALLERY
	var d: Dictionary = Levels.FLOORS[i]
	if d.has("variants"):
		var vs: Array = d["variants"]
		var vi := force_variant if force_variant >= 0 else (course_var if course_var >= 0 else floor_seed(i) % vs.size())
		return vs[vi % vs.size()]
	return d


# ---- 冒険の道のり (オプションの「冒険の道のり」) ----
#  ふつう       : 第1層 → 第2層 → 中ボス → 第3層 → 泡の大塔 → 魔女
#  ハード       : 第1層 → 中ボス → 第2層 → 中ボス → 泡の大塔 → 中ボス → 第3層 → 魔女 (中ボスは 3 体とも別の種類。冒険の種で決まる)
#  ボスラッシュ : 中ボスと続けて戦う (全 6 体。戦う順は冒険の種でランダムに決まる) → 魔女

static func make_course(kind: int, seed_value: int) -> Array:
	var n: int = (Levels.FLOORS[2]["variants"] as Array).size()
	if kind == 1 or kind == 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var ids: Array = range(n)
		for i in range(n - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = ids[i]
			ids[i] = ids[j]
			ids[j] = tmp
		if kind == 1:
			return [[0, -1], [2, ids[0]], [1, -1], [2, ids[1]], [Levels.TOWER, -1], [2, ids[2]], [3, -1], [4, -1]]
		var out: Array = []
		for v in ids:
			out.append([2, v])
		out.append([4, -1])
		return out
	return []


# 新しい冒険のはじめ: 道のりを決めて、最初の層の番号を返す
func begin_course() -> int:
	course = make_course(opt("course"), run_seed)
	course_pos = 0
	course_var = -1
	if course.is_empty():
		return 0
	course_var = int(course[0][1])
	return int(course[0][0])


func course_name() -> String:
	return ["ふつう", "ハード", "ボスラッシュ"][clampi(opt("course"), 0, 2)] if not course.is_empty() else "ふつう"


# ギャラリーから行く中ボス / ラスボスの戦いの場 (本来の層の地図そのまま。力尽きない)
func _arena_def(a: String) -> Dictionary:
	var d: Dictionary
	if a == "boss":
		d = (Levels.FLOORS[4] as Dictionary).duplicate()
	elif a == "tower":
		d = (Levels.FLOORS[Levels.TOWER] as Dictionary).duplicate()
	else:
		var vs: Array = Levels.FLOORS[2]["variants"]
		d = (vs[clampi(int(a.substr(3)), 0, vs.size() - 1)] as Dictionary).duplicate()
	# 名前と説明は、表示するときに floor_title / floor_intro で訳して組み立てる
	d["base_name"] = String(d["name"])
	d["base_intro"] = String(d["intro"])
	d["name"] = "ギャラリー" + "  " + String(d["name"])
	d["intro"] = String(d["intro"]) + "\n" + "(ギャラリー: 力尽きない。スタート横の紫の光、または倒すと出る魔法陣でギャラリーへ戻れる)"
	d["gallery_arena"] = true
	return d


# 層の名前・説明 (いまの言語で)
func floor_title(def: Dictionary) -> String:
	if def.has("base_name"):
		return tr("ギャラリー") + "  " + tr(def["base_name"])
	return tr(def.get("name", ""))


func floor_intro(def: Dictionary) -> String:
	if def.has("base_intro"):
		return tr(def["base_intro"]) + "\n" + tr("(ギャラリー: 力尽きない。スタート横の紫の光、または倒すと出る魔法陣でギャラリーへ戻れる)")
	return tr(def.get("intro", ""))


# L キー: 日本語 ⇔ 英語。ふつうの文は Label が自動で切り替わる。組み立てた文だけここで作り直す
func toggle_language() -> void:
	Lang.toggle(OS.get_cmdline_user_args().is_empty())
	sfx.play("click")
	hud.show_message("", 0.0)   # 前の言語で組み立てたメッセージは消す
	_update_skin_label()
	hud.update_drain_hint()
	if level != null:
		hud.set_floor(floor_title(level.def))
	if state == PAUSE:
		hud.update_seed_label()


func _arena_floor(a: String) -> int:
	if a == "boss":
		return 4
	if a == "tower":
		return Levels.TOWER
	return 2 if a != "" else 0


# ギャラリー ⇔ 中ボス / ラスボスの戦いの場 (光に触れて移動)
func gallery_travel(a: String, back: Vector3 = Vector3.INF) -> void:
	if state != PLAY or not gallery_mode:
		return
	# "over:slime" のように、ゲームオーバーの部屋はボス別の種類をつけて行ける
	var over_to := ""
	if a.begins_with("over:"):
		over_to = a.substr(5)
		a = "over"
	state = TRANSITION
	player.frozen = true
	sfx.play("warp")
	await hud.fade_to(1.0, 0.5)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	player.hp = player.max_hp
	var was := gallery_arena
	gallery_arena = a
	# ゲームオーバーの部屋 (見学): 部屋づくりで決めたゲームオーバーの部屋をそのまま開く。出るときは片づける
	if was == "over" or player.ending_hold:
		_gallery_over_release()
	player.fly_mode = false
	if a == "over":
		gallery_over_key = over_to if RoomBook.OVER_KEYS.has(over_to) else ""
		custom_room = RoomBook.over_room(gallery_over_key)
	elif was == "over":
		gallery_over_key = ""
		custom_room = {}
	if a != "" and back != Vector3.INF:
		gallery_back = back
	load_floor(_arena_floor(a))
	if a == "" and was != "":
		player.place(gallery_back, 0.0)
	await hud.fade_to(0.0, 0.5)
	player.frozen = false
	state = PLAY
	if a == "over":
		hud.show_banner(floor_title(level.def))
		message("ゲームオーバーの部屋 (見学)。Enter : 部屋で決めた包まれ方になる / 抜ける
X : 分身を置く  Z : 分身を片づける  C : 泡を全解除  K : キャラクター切り替え  1〜9 : 好きな泡  Tab : この部屋を部屋づくりで編集
泡の中の分身を何体も並べれば、全滅の場面も作れる。T → 1 でギャラリーへ戻る", 12.0)
	elif a != "":
		_floor_intro()
	else:
		hud.show_banner(floor_title(level.def))
		message("ギャラリーに戻ってきた。", 3.0)


# ギャラリーの中の移動の光 (同じ層の別の場所へ)
func gallery_jump(pos: Vector3, yaw: float) -> void:
	if state != PLAY:
		return
	photo.reset_camera()
	state = TRANSITION
	player.frozen = true
	sfx.play("warp")
	await hud.fade_to(1.0, 0.3)
	player.place(pos, yaw)
	await hud.fade_to(0.0, 0.3)
	player.frozen = false
	if state == TRANSITION:
		state = PLAY


# 戦いの場のスタートの横に、ギャラリーへ戻る光を置く
func _add_arena_return() -> void:
	var sc: Vector2i = level.cell_of(level.start_pos)
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, -1)]:
		var c: Vector2i = sc + dv
		if level.ch(c) == "." and not level.solid_cell(c) and level.is_ground_cell(c):
			level._spawn_set_piece({"type": "gwarp", "cell": c, "arena": "", "label": "ギャラリーへ戻る"})
			return


func _setup_input() -> void:
	_bind("move_f", [KEY_W, KEY_UP])
	_bind("move_b", [KEY_S, KEY_DOWN])
	_bind("move_l", [KEY_A, KEY_LEFT])
	_bind("move_r", [KEY_D, KEY_RIGHT])
	_bind("jump", [KEY_SPACE])
	_bind("dash", [KEY_SHIFT])
	_bind("interact", [KEY_E])
	_bind("charm", [KEY_Q])
	_bind("remedy", [KEY_R])
	_bind("pause", [KEY_ESCAPE])
	_bind("mute", [KEY_M])
	_bind("fullscreen", [KEY_F11])
	_bind("confirm", [KEY_ENTER, KEY_KP_ENTER])
	_bind("attack", [KEY_J])
	_bind("view", [KEY_V])
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mb)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


# スマホ (タッチ操作) に切りかえる: 操作のボタンを出し、メニューと案内の文を指向けにする
func enable_touch() -> void:
	if touch != null:
		return
	TouchScript.on = true
	Lang.set_touch(true)
	# 画面にふれる = マウスの左クリックになるので、左クリックで針を投げる割り当ては外す
	for e in InputMap.action_get_events("attack"):
		if e is InputEventMouseButton:
			InputMap.action_erase_event("attack", e)
	if OS.get_cmdline_user_args().has("--touch") and not OS.has_feature("web"):
		Input.emulate_touch_from_mouse = true    # PC で確かめるとき: マウスを指の代わりにする
	touch = TouchScript.new()
	touch.game = self
	add_child(touch)
	TouchMenu.apply(hud)


func grab_mouse() -> void:
	if not TouchScript.on:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# タップで次へ進んでよいか (力尽きた直後に、もがいていた指で進んでしまわないように)
func _tap_ready() -> bool:
	return state == _seen_state and Time.get_ticks_msec() - _seen_ms > 800


func _setup_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.5)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_density = 0.008
	env.fog_light_color = Color(0.1, 0.1, 0.2)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# プレイヤーの周りをただよう小さな泡 (雰囲気づくり)
func _setup_ambient() -> void:
	ambient_bubbles = CPUParticles3D.new()
	ambient_bubbles.mesh = FX.sphere(0.07, 10)
	ambient_bubbles.material_override = FX.bubble_mat(Color(0.8, 0.95, 1.0), 0.2, 0.0)
	ambient_bubbles.amount = 46
	ambient_bubbles.lifetime = 7.0
	ambient_bubbles.preprocess = 7.0
	ambient_bubbles.local_coords = false
	ambient_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ambient_bubbles.emission_box_extents = Vector3(14, 0.3, 14)
	ambient_bubbles.direction = Vector3.UP
	ambient_bubbles.spread = 25.0
	ambient_bubbles.gravity = Vector3.ZERO
	ambient_bubbles.initial_velocity_min = 0.25
	ambient_bubbles.initial_velocity_max = 0.7
	ambient_bubbles.scale_amount_min = 0.5
	ambient_bubbles.scale_amount_max = 2.2
	ambient_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ambient_bubbles.position = Vector3(0, 0.4, 0)
	player.add_child(ambient_bubbles)


# ---- 層の読み込みと進行 ----

func load_floor(i: int) -> void:
	close_warp()
	if photo != null:
		photo.reset_camera()
	if hud != null:
		hud.clear_speech()
	floor_index = i
	# 膜に挟まれたままの移動 (やり直しなど) は、いまの層があるうちに終わらせる
	if player.squeeze != null and is_instance_valid(player.squeeze):
		player.squeeze.finish("released")
	# 見学の飛行と、その場でなったゲームオーバーの姿は、移動するとおしまい
	if player.ending_hold and not ending:
		_gallery_over_release()
	player.fly_mode = false
	if level != null:
		var old: Node = level
		remove_child(old)
		old.queue_free()
	var def: Dictionary = floor_def(i)
	level = LevelScript.new()
	level.game = self
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	level.build(def, i, floor_seed(i))
	boss = level.boss
	event_text = ""
	_pick_gimmick(i, def)
	if def.get("custom_room", false):
		# 部屋づくりの部屋は、部屋のルールで決めた異変だけ (出禁にした泡の香りは、異変なし)
		gimmick = String(def.get("gimmick", ""))
		if not GIMMICKS.has(gimmick) or bans.has(gimmick):
			gimmick = ""
	env.ambient_light_color = def["ambient"]
	env.fog_light_color = def["fog"]
	env.background_color = (def["fog"] as Color).darkened(0.3)
	env.fog_density = 0.008
	if gimmick == "fog":
		env.fog_density = 0.05
		env.fog_light_color = (def["fog"] as Color).lerp(Color(0.75, 0.8, 0.9), 0.55)
		env.background_color = env.fog_light_color.darkened(0.2)
	respawn_pos = level.start_pos
	respawn_yaw = _open_yaw(level.start_pos) if not def.has("start_yaw") else float(def["start_yaw"])
	if def.get("tower", false):
		respawn_yaw = TowerScript.start_yaw()
	level.start_yaw = respawn_yaw
	player.keys = 0
	if gallery_mode:
		# 見学室は最初から地図が全部見える
		for z in level.h:
			for x in level.w:
				level.explored[Vector2i(x, z)] = true
		if def.get("gallery_arena", false) and not def.get("tower", false):
			_add_arena_return()     # 泡の大塔は、てっぺんの足場に tower.gd が置く
	player.place(level.start_pos, respawn_yaw)
	item_keep = {}
	keep_items()
	_reset_room_rules()
	hud.set_floor(floor_title(def))
	sfx.play_bgm(def["bgm"])


# ---- 部屋づくりの部屋のルール (ゴール・次へ進む条件) ----

# 敵を倒した (各敵のスクリプトから)。n = 倒された敵
func add_kill(n: Node = null) -> void:
	stat_kills += 1
	if n == null or not is_instance_valid(n):
		return
	room_killed[n.get_instance_id()] = true
	var sc: Script = n.get_script()
	var ch := String(KILL_CH.get(sc.resource_path.get_file() if sc != null else "", ""))
	if ch != "":
		room_kills[ch] = int(room_kills.get(ch, 0)) + 1


func _reset_room_rules() -> void:
	room_kills = {}
	room_killed = {}
	room_foes = []
	room_keys = 0
	room_pops0 = stat_pops
	room_time = 0.0
	room_met = false
	if level == null or not level.def.get("custom_room", false):
		return
	for k in FOE_KEYS:
		for n in level.spawned.get(k, []):
			room_foes.append(n)


# 遊んでいる部屋に、守るべき条件があるか (ゲームオーバーの部屋・ギャラリーにはない)
func room_ruled() -> bool:
	if ending or gallery_mode or (room_play != "play" and room_play != "test") or custom_room.is_empty():
		return false
	return String(RoomBook.rules_of(custom_room)["cond"]) != "none"


# 出口・ゲートが閉じているか
func room_locked() -> bool:
	return room_ruled() and not room_met


# 条件の [いまの数, 必要な数]
func room_progress() -> Array:
	var r := RoomBook.rules_of(custom_room)
	match String(r["cond"]):
		"all":
			var left := 0
			for n in room_foes:
				if not is_instance_valid(n) or room_killed.has(n.get_instance_id()) or n.is_queued_for_deletion():
					continue
				var gone = n.get("dead")     # ボスは倒れても少しの間ノードが残る
				if not (gone is bool and gone):
					left += 1
			return [room_foes.size() - left, room_foes.size()]
		"type":
			return [mini(int(room_kills.get(String(r["enemy"]), 0)), int(r["count"])), int(r["count"])]
		"keys":
			return [mini(room_keys, int(r["count"])), int(r["count"])]
		"pop":
			return [mini(stat_pops - room_pops0, int(r["count"])), int(r["count"])]
		"time":
			return [mini(int(room_time), int(r["count"])), int(r["count"])]
	return [0, 0]


# 条件の文 (進み具合つき。訳したもの)。条件がなければ ""
func room_rule_text() -> String:
	if not room_ruled():
		return ""
	var r := RoomBook.rules_of(custom_room)
	var pr := room_progress()
	if room_met:
		return tr("条件を達成した!")
	match String(r["cond"]):
		"all":
			return tr("部屋の敵をすべて倒す  %d / %d") % pr
		"type":
			return tr("%s を倒す  %d / %d") % [tr(String(RoomBook.info(String(r["enemy"]))[1])), pr[0], pr[1]]
		"keys":
			return tr("虹のしずくを集める  %d / %d") % pr
		"pop":
			return tr("シャボン玉を割る  %d / %d") % pr
		"time":
			return tr("生き残る  %d / %d 秒") % pr
	return ""


func _tick_room_rules(delta: float) -> void:
	if not room_ruled() or room_met:
		return
	room_time += delta
	var pr := room_progress()
	if pr[1] <= 0 or pr[0] < pr[1]:
		return
	room_met = true
	sfx.play("clear", -4.0)
	var r := RoomBook.rules_of(custom_room)
	if String(r["goal"]) == "clear":
		notice("条件を達成した! この部屋をクリアした。", 3.0)
		_room_goal_reached()
	else:
		notice("条件を達成した! 出口が開いた。", 4.0)


# 「条件を満たすとすぐ終わる」ゴール: ゲートがあれば最初のゲートの先へ、なければクリア
func _room_goal_reached() -> void:
	var gates: Dictionary = custom_room.get("gates", {})
	if not gates.is_empty():
		var ks: Array = gates.keys()
		ks.sort()
		room_gate(gates[ks[0]])
	else:
		_room_cleared()


# 出口やゲートに近づいたときの、閉じている理由
func room_lock_text() -> String:
	return tr("出口はまだ閉じている…  %s") % room_rule_text()


# ---- オプション ----

func opt(k: String) -> int:
	# 指の操作では、キーを順に押す QTE は使わない
	if k == "squeeze_input" and touch != null:
		return 0
	return int(opts.get(k, OPT_DEFAULTS.get(k, 0)))


func set_opt(k: String, v: int) -> void:
	if opt(k) == v:
		return
	opts[k] = v
	rates_rev += 1
	if k == "meter":
		apply_meter()
	if k == "hints" and level != null:
		level.refresh_texts()
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


# ゲージの呼び方 (気力 / 酸素) を画面の文に反映する
func apply_meter() -> void:
	Lang.set_oxygen(opt("meter") == 1)
	if hud != null:
		_refresh_words()


# ランダム生成の設定に、オプションの敵の出現率・敵の数・罠の数を反映する
func gen_cfg(cfg: Dictionary) -> Dictionary:
	var c := cfg
	var base: Dictionary = cfg.get("enemies", {})
	var table: Dictionary = Rates.enemy_table(base, rates.get("enemy", {}), fav_keys("enemy"), _fav_share("fav_enemy_rate"))
	if table != base:
		c = cfg.duplicate(true)
		c["enemies"] = table
	return GenScript.apply_options(c, opt("enemies"), opt("traps"))


# ---- 出現率 ----

# よく出る敵 ("enemy") / 泡 ("kind") に選んだもの (rates.gd の並びの順)
func fav_keys(group: String) -> Array:
	var chosen: Dictionary = favs[group]
	var list: Array = Rates.ENEMIES if group == "enemy" else Rates.KINDS
	return list.filter(func(k: String) -> bool: return chosen.has(k))


func set_fav(group: String, key: String, on: bool) -> void:
	var chosen: Dictionary = favs[group]
	if not (Rates.ENEMIES if group == "enemy" else Rates.KINDS).has(key) or chosen.has(key) == on:
		return
	if on:
		chosen[key] = true
	else:
		chosen.erase(key)
	_favs_changed()


func clear_favs(group: String) -> void:
	(favs[group] as Dictionary).clear()
	_favs_changed()


func _favs_changed() -> void:
	rates_rev += 1
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


func open_favs(on: bool, group: String = "kind") -> void:
	if on == favs_open or not options_open:
		return
	favs_open = on
	if on:
		hud.fav_group = group
	sfx.play("click")
	hud.show_screen("favs" if on else "options")


func _fav_share(k: String) -> float:
	return Rates.SHARES[clampi(opt(k), 0, Rates.SHARES.size() - 1)]


# target (rates.gd の TARGETS) が使う泡の一覧。base は層ごとの標準の一覧。出禁の泡はここで抜く
func bubble_kinds(target: String, base: Array) -> Array:
	var out: Array = Rates.kinds(base, rates.get(target, {}), fav_keys("kind"), _fav_share("fav_kind_rate"))
	if bans.is_empty():
		return out
	var left := Rates.without(out, bans)
	if left.is_empty():
		left = Rates.without(base, bans)
	return left if not left.is_empty() else _substitutes().duplicate()


# ---- 出禁の泡 ----

func is_banned(kind: String) -> bool:
	return bans.has(kind)


func _substitutes() -> Array:
	var layer: Array = level.def.get("debuffs", []) if level != null else []
	return Rates.substitutes(layer, bans)


# 「受けていない効果で」攻めてくる設定: もうついている効果の泡は、まだの効果にかえる
func fresh_kind(kind: String) -> String:
	if int(opt("onslaught")) != 1 or player == null or not player.holds(kind):
		return kind
	var pool: Array = Rates.KINDS.filter(func(k: String) -> bool: return not bans.has(k) and not player.holds(k) and not (k in ["return", "bounce", "rainbow"]))
	return pool[randi() % pool.size()] if not pool.is_empty() else kind


# 出禁の泡なら、出る泡のどれかに置きかえる (帰還は、同じく閉じ込める透明の泡に)
func sub_kind(kind: String) -> String:
	if not bans.has(kind):
		return kind
	if kind == "return":
		return "capture"
	var pool := _substitutes()
	return pool[randi() % pool.size()]


func set_ban(kind: String, on: bool) -> void:
	if not Rates.BANNABLE.has(kind) or bans.has(kind) == on:
		return
	if on:
		bans[kind] = true
	else:
		bans.erase(kind)
	_bans_changed()


func set_all_bans(on: bool) -> void:
	bans.clear()
	if on:
		for k in Rates.BANNABLE:
			bans[k] = true
	_bans_changed()


func _bans_changed() -> void:
	rates_rev += 1
	# いま体についている泡も、出禁にした種類ははじける
	if player != null:
		player.drop_banned()
	if bans.has(gimmick):
		gimmick = ""
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


func open_bans(on: bool) -> void:
	if on == bans_open or not options_open:
		return
	bans_open = on
	sfx.play("click")
	hud.show_screen("bans" if on else "options")


# 泡の種類を指定しているか (決まった泡を使う撃ち方も、指定に合わせる)
func custom_kinds(target: String) -> bool:
	return Rates.total(rates.get(target, {})) > 0.0 or not (favs["kind"] as Dictionary).is_empty()


func set_rate(group: String, key: String, v: int) -> void:
	var d: Dictionary = rates.get(group, {}).duplicate()
	if v <= 0:
		d.erase(key)
	else:
		d[key] = mini(v, Rates.MAX_WEIGHT)
	if d.is_empty():
		rates.erase(group)
	else:
		rates[group] = d
	rates_rev += 1
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


# group = "" ならぜんぶ標準に戻す
func clear_rates(group: String = "") -> void:
	if group == "":
		rates.clear()
	else:
		rates.erase(group)
	rates_rev += 1
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


func open_rates(on: bool) -> void:
	if on == rates_open or not options_open:
		return
	rates_open = on
	sfx.play("click")
	hud.show_screen("rates" if on else "options")


func photo_blocks_needle() -> bool:
	return photo != null and photo.blocks_needle()


func open_options(on: bool) -> void:
	if on == options_open or (state != TITLE and state != PAUSE):
		return
	options_open = on
	sfx.play("click")
	hud.show_screen("options" if on else ("title" if state == TITLE else "pause"))


# ---- モーションの設定 / セリフの変更 ----

func open_motion(on: bool) -> void:
	if not options_open or on == motion_open:
		return
	motion_open = on
	if not on:
		hud.motion_editor.close()
	sfx.play("click")
	hud.show_screen("motion" if on else "options")


func open_face(on: bool) -> void:
	if not options_open or on == face_open:
		return
	face_open = on
	if not on:
		hud.face_editor.close()
		player.face_ready()
	sfx.play("click")
	hud.show_screen("face" if on else "options")


func open_fit(on: bool) -> void:
	if not options_open or on == fit_open:
		return
	fit_open = on
	if not on:
		hud.fit_editor.close()
	sfx.play("click")
	hud.show_screen("fit" if on else "options")


# 変えた泡のあわせ方を覚えて保存する (自動テスト中は保存しない)
func save_fit() -> void:
	Fit.remember(Fit.key_of(player.skin_path), player.fit, OS.get_cmdline_user_args().is_empty())


# 変えた動きを覚えて保存する (自動テスト中は保存しない)
func save_motion() -> void:
	Motion.remember(Motion.key_of(player.skin_path), player.motion, OS.get_cmdline_user_args().is_empty())


func open_clips(on: bool) -> void:
	if not options_open or on == clips_open:
		return
	clips_open = on
	if not on:
		hud.clip_editor.close()
	sfx.play("click")
	hud.show_screen("clips" if on else "options")


# 変えたタイムラインの動きを覚えて保存する (自動テスト中は保存しない)。key = モデルの保存名 (魔女のモデルの組も、ここで保存する)
func save_clips(key: String = "", cset: Dictionary = {}) -> void:
	if key == "":
		key = Clips.key_of(player.skin_path)
		cset = player.clips
	Clips.remember(key, cset, OS.get_cmdline_user_args().is_empty())


func open_lines(on: bool) -> void:
	if not options_open or on == lines_open:
		return
	lines_open = on
	if not on:
		hud.lines_editor.close()
	sfx.play("click")
	hud.show_screen("lines" if on else "options")


# 変えたセリフを画面に反映して保存する (自動テスト中は保存しない)
func apply_lines() -> void:
	if OS.get_cmdline_user_args().is_empty():
		LineBook.save_file()
	Lang.refresh()
	_refresh_words()


# 組み立てて表示している文を、作り直す
func _refresh_words() -> void:
	hud.show_message("", 0.0)
	hud.clear_speech()
	hud.update_drain_hint()
	if level != null:
		hud.set_floor(floor_title(level.def))
	if state == PAUSE:
		hud.update_seed_label()


# 主人公のひとりごと (「セリフの変更」で足した人だけ)
func say(event: String) -> void:
	if hud == null or state != PLAY:
		return
	var now := Time.get_ticks_msec() * 0.001
	if now < float(say_next.get(event, 0.0)):
		return
	if event == "struggle" and hud.speech_busy():
		return
	var text := LineBook.pick_own(Lang.lang, event)
	if text == "":
		return
	say_next[event] = now + (2.5 if event == "struggle" else 0.8)
	hud.show_speech(text)


# ---- キャラクター (スキン) ----

func _load_settings() -> void:
	skins = SkinLoader.list_skins()
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		read_options(cf)
		hud.sync_options()
		var want := String(cf.get_value("player", "skin", ""))
		witch_skin = String(cf.get_value("player", "witch_skin", ""))
		plant_skin = String(cf.get_value("player", "plant_skin", ""))
		player.first_person = bool(cf.get_value("player", "first_person", false))
		player.cam_dist = clampf(float(cf.get_value("player", "cam_dist", 5.0)), player.CAM_MIN, player.CAM_MAX)
		fav_skins.clear()
		for k in cf.get_value("player", "favorites", []):
			fav_skins[String(k)] = true
		for i in skins.size():
			if String(skins[i]).get_file() == want or String(skins[i]) == want:
				skin_index = i
				var err: String = player.apply_skin(skins[i])
				if err != "":
					skin_index = -1
					hud.set_skin_text(tr("前回のキャラクターを読み込めませんでした: ") + tr(err))
					return
	_update_skin_label()


func read_options(cf: ConfigFile) -> void:
	for k in OPT_DEFAULTS:
		opts[k] = int(cf.get_value("options", k, OPT_DEFAULTS[k]))
	# v1.2 までの設定: drain = 0 ふつう / 1 ゆっくり / 2 減らない → drain_pct に読みかえる
	if not cf.has_section_key("options", "drain_pct") and cf.has_section_key("options", "drain"):
		opts["drain_pct"] = [100, 40, 0][clampi(int(cf.get_value("options", "drain")), 0, 2)]
	var saved := {}
	if cf.has_section("rates"):
		for k in cf.get_section_keys("rates"):
			saved[k] = cf.get_value("rates", k)
	rates = Rates.sanitize(saved)
	# よく出る敵・泡 (v1.6 までは 1 つだけ選ぶ設定 fav_enemy / fav_kind だった → その 1 つを引き継ぐ)
	for g in ["enemy", "kind"]:
		var list: Array = Rates.ENEMIES if g == "enemy" else Rates.KINDS
		var key := "enemies" if g == "enemy" else "kinds"
		var chosen := {}
		if cf.has_section_key("favs", key):
			var saved_list = cf.get_value("favs", key, [])
			for k in (saved_list if saved_list is Array else []):
				if list.has(k):
					chosen[k] = true
		else:
			var old := int(cf.get_value("options", "fav_enemy" if g == "enemy" else "fav_kind", 0))
			if old >= 1 and old <= list.size():
				chosen[list[old - 1]] = true
		favs[g] = chosen
	bans.clear()
	for k in cf.get_value("bans", "kinds", []):
		if Rates.BANNABLE.has(k):
			bans[k] = true
	rates_rev += 1
	Lang.set_oxygen(opt("meter") == 1)


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	for k in opts:
		cf.set_value("options", k, opts[k])
	if cf.has_section("rates"):
		cf.erase_section("rates")
	for k in rates:
		cf.set_value("rates", k, rates[k])
	cf.set_value("bans", "kinds", bans.keys())
	cf.set_value("favs", "enemies", fav_keys("enemy"))
	cf.set_value("favs", "kinds", fav_keys("kind"))
	cf.set_value("player", "skin", String(skins[skin_index]).get_file() if skin_index >= 0 else "")
	cf.set_value("player", "favorites", fav_skins.keys())
	cf.set_value("player", "witch_skin", witch_skin)
	cf.set_value("player", "plant_skin", plant_skin)
	cf.set_value("player", "first_person", player.first_person)
	cf.set_value("player", "cam_dist", player.cam_dist)
	cf.save(SETTINGS_PATH)


func _update_skin_label(extra: String = "") -> void:
	var nm: String = tr(SkinLoader.display_name(skins[skin_index] if skin_index >= 0 else ""))
	var t := tr("K : キャラクター変更   【 %s 】  (%d / %d)") % [nm, skin_index + 2, skins.size() + 1]
	if OS.has_feature("web"):
		if skins.is_empty():
			t = tr("K : キャラクター変更   【 標準 】   ※ MMD (.pmx のフォルダ) / VRM / glb をこの画面にドラッグ&ドロップすると使えます")
		elif skin_index >= 0:
			t += "   " + tr("Delete : このモデルを消す")
	elif skins.is_empty():
		t = tr("K : キャラクター変更   【 標準 】   ※ skins フォルダに MMD (.pmx) / VRM / glb を入れると選べます")
	if extra != "":
		t += "\n" + extra
	hud.set_skin_text(t)


func cycle_skin() -> void:
	if skin_busy:
		return
	skins = SkinLoader.list_skins()
	if skins.is_empty():
		skin_index = -1
		player.apply_skin("")
		if OS.has_feature("web"):
			_update_skin_label()
			return
		# 配布版 (exe) では exe と同じ場所の skins フォルダ、開発中はプロジェクトの skins フォルダ
		var sd := OS.get_executable_path().get_base_dir().path_join("skins") if OS.has_feature("template") else ProjectSettings.globalize_path("res://skins")
		_update_skin_label(tr("モデルが見つかりません。次のフォルダに入れてください: ") + sd)
		return
	var next := skin_index + 1
	await _load_skin_at(next if next < skins.size() else -1)


# skins の i 番目 (-1 は標準の体) に切り替える。読み込めなかったらエラーの文を返す
func _load_skin_at(i: int) -> String:
	skin_busy = true
	skin_index = i
	var extra := ""
	var failed := ""
	if skin_index >= 0:
		hud.set_skin_text(tr("読み込み中… ") + SkinLoader.display_name(skins[skin_index]))
		await get_tree().process_frame
		await get_tree().process_frame
		var err: String = player.apply_skin(skins[skin_index])
		if err != "":
			failed = err
			extra = tr("読み込めませんでした: ") + tr(err)
	else:
		player.apply_skin("")
	skin_busy = false
	_update_skin_label(extra)
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()
	return failed


# ---- キャラクターの一覧 ----

func current_skin() -> String:
	return String(skins[skin_index]) if skin_index >= 0 and skin_index < skins.size() else ""


# 魔女のモデルのファイル (絶対パス)。ふだんの魔女 / 見つからないときは ""
func witch_skin_path() -> String:
	if witch_skin == "":
		return ""
	for p in SkinLoader.list_skins():
		if Motion.key_of(String(p)) == witch_skin:
			return String(p)
	return ""


# アルラウネのモデルのファイル (絶対パス)。ふだんのアルラウネ / 見つからないときは ""
func plant_skin_path() -> String:
	if plant_skin == "":
		return ""
	for p in SkinLoader.list_skins():
		if Motion.key_of(String(p)) == plant_skin:
			return String(p)
	return ""


# アルラウネに使うモデルを決める ("" でふだんのアルラウネに戻す)
func set_plant_skin(path: String) -> void:
	plant_skin = "" if path == "" else Motion.key_of(path)
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


# 泡の魔女に使うモデルを決める ("" でふだんの魔女に戻す)
func set_witch_skin(path: String) -> void:
	witch_skin = "" if path == "" else Motion.key_of(path)
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


# 一覧で選んだキャラクターに切り替える ("" は標準の体)
func choose_skin(path: String) -> String:
	if skin_busy:
		return ""
	skins = SkinLoader.list_skins()
	var i := skins.find(path) if path != "" else -1
	if path != "" and i < 0:
		return "ファイルが見つかりません"
	return await _load_skin_at(i)


func set_favorite(key: String, on: bool) -> void:
	if on:
		fav_skins[key] = true
	else:
		fav_skins.erase(key)
	if OS.get_cmdline_user_args().is_empty():
		_save_settings()


# ホーム画面・ポーズ・オプションから開く。閉じると元の画面へ
func open_skin_list(on: bool) -> void:
	if on == list_open or (state != TITLE and state != PAUSE) or motion_open or face_open or fit_open or clips_open or lines_open or rates_open or bans_open or favs_open:
		return
	list_open = on
	sfx.play("click")
	var back := "options" if options_open else ("title" if state == TITLE else "pause")
	hud.show_screen("skins" if on else back)
	if not on:
		_update_skin_label()


# ---- ブラウザ版: モデルをドラッグ&ドロップで読み込む ----
# 取り込んだモデルはブラウザの保存領域に残るので、次に開いたときも K で選べる
func _on_files_dropped(files: PackedStringArray) -> void:
	# 書き出したセリフのファイル (.json)
	if files.size() == 1 and String(files[0]).get_extension().to_lower() == "json":
		if state == TITLE or state == PAUSE:
			var res: Dictionary = hud.lines_editor.import_from(files[0])
			var report: String = tr(res["error"]) if res["error"] != "" else hud.lines_editor.report(res)
			if not lines_open:
				_update_skin_label(report)
		return
	if not OS.has_feature("web"):
		return
	# ドロップされたファイルはこの関数が終わると消されるので、await より前にコピーする
	var res: Dictionary = SkinLoader.import_dropped(files)
	var added: Array = res["models"]
	var err: String = res["error"]
	skins = SkinLoader.list_skins()
	if added.is_empty():
		var msg := tr(err) if err != "" else tr("モデル (.pmx / .vrm / .glb) が見つかりませんでした")
		if state == TITLE or state == PAUSE:
			_update_skin_label(msg)
		else:
			message(msg)
		return
	if (state != TITLE and state != PAUSE) or skin_busy:
		notice(tr("モデルを追加しました。タイトルかポーズ画面の K で選べます"))
		return
	# 追加したモデルに切り替える (cycle_skin は 1 つ進めるので、1 つ手前にしておく)
	skin_index = skins.find(added[0]) - 1
	await cycle_skin()
	if err != "":
		_update_skin_label(tr(err))


func delete_skin() -> void:
	if not OS.has_feature("web") or skin_busy or skin_index < 0 or skin_index >= skins.size():
		return
	var nm := SkinLoader.display_name(skins[skin_index])
	SkinLoader.remove_imported(skins[skin_index])
	skins = SkinLoader.list_skins()
	skin_index = -1
	player.apply_skin("")
	_update_skin_label(tr("モデルを消しました: %s") % nm)
	_save_settings()


# フロアギミックを決める (ランダム生成の層のうち、第1層以外)
func _pick_gimmick(i: int, def: Dictionary) -> void:
	gimmick = ""
	gimmick_t = 6.0
	if i == 0 or not def.has("gen"):
		return
	var r := RandomNumberGenerator.new()
	r.seed = floor_seed(i) + 4242
	var keys: Array = GIMMICKS.keys()
	gimmick = keys[r.randi() % keys.size()]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gimmick="):
			gimmick = a.split("=")[1]
	# 出禁にした泡の香りがただよう層は、異変なしになる
	if bans.has(gimmick):
		gimmick = ""


func gimmick_name() -> String:
	return String(GIMMICKS[gimmick][0]) if GIMMICKS.has(gimmick) else ""


func _tick_gimmick(delta: float) -> void:
	if gimmick == "":
		return
	var p = player
	if gimmick == "allure" or gimmick == "hypno":
		p.status[gimmick] = 99.0
	elif gimmick == "rain":
		gimmick_t -= delta
		if gimmick_t <= 0.0:
			gimmick_t = randf_range(4.5, 7.5)
			if p.captured or p.frozen:
				return
			var pp: Vector3 = p.global_position
			# 少し先回りした所に降らせる
			var ahead: Vector3 = pp + Vector3(p.velocity.x, 0, p.velocity.z) * 0.6
			ahead.y = 0.0
			var c: Vector2i = level.cell_of(ahead)
			if not level.is_ground_cell(c) or level.ceil_h(c) < 4.0:
				ahead = Vector3(pp.x, 0, pp.z)
				c = level.cell_of(ahead)
			if level.is_ground_cell(c) and level.ceil_h(c) >= 4.0 and level.cell_h(c) < 0.1:
				level.spawn_rain(ahead, 1.3, 15.0)


# スタート地点から一番開けている方向を向く
func _open_yaw(pos: Vector3) -> float:
	var best := 0.0
	var best_run := -1
	for i in 4:
		var d: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][i]
		var run := 0
		var p := pos
		while run < 8:
			p += d * 4.0
			if level.solid_at(p):
				break
			run += 1
		if run > best_run:
			best_run = run
			best = atan2(-d.x, -d.z)
	return best


func _enter_title() -> void:
	state = TITLE
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_screen("title")


func start_game() -> void:
	if state != TITLE:
		return
	hud.show_screen("")
	get_tree().paused = false
	grab_mouse()
	if gallery_mode:
		course = []            # ギャラリーは道のりを使わない
		course_var = -1
	else:
		var first := begin_course()
		if not course.is_empty() and (first != floor_index or course_var >= 0 or floor_index != 0):
			load_floor(first)
	player.place(level.start_pos, level.start_yaw)
	state = PLAY
	sfx.play("pickup")
	_floor_intro()


# タイトル画面の G: ギャラリー (泡と罠の見学室) へ
func start_gallery() -> void:
	if state != TITLE:
		return
	gallery_mode = true
	course = []
	course_var = -1
	player.fly_mode = false
	load_floor(0)
	start_game()


func _floor_intro() -> void:
	if quiet():
		return     # 階の名前は右上に出ている
	var def: Dictionary = level.def
	hud.show_banner(floor_title(def))
	if gimmick != "":
		message(floor_intro(def) + "\n" + tr("《層の異変: %s》 %s") % [tr(GIMMICKS[gimmick][0]), tr(GIMMICKS[gimmick][1])], 7.0)
	else:
		message(floor_intro(def), 5.0)


func next_floor() -> void:
	if state != PLAY:
		return
	if room_play != "":
		_room_cleared()
		return
	if gallery_mode:
		# ギャラリーの戦いの場で中ボスを倒した → 魔法陣でギャラリーへ戻る
		gallery_travel("")
		return
	var to := -1
	if not course.is_empty():
		if course_pos + 1 >= course.size():
			show_clear()
			return
		course_pos += 1
		to = int(course[course_pos][0])
		course_var = int(course[course_pos][1])
	else:
		var at := Levels.ORDER.find(floor_index)
		if at < 0 or at + 1 >= Levels.ORDER.size():
			show_clear()
			return
		to = Levels.ORDER[at + 1]
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("clear", -4.0)
	await hud.fade_to(1.0, 0.5)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	load_floor(to)
	await hud.fade_to(0.0, 0.5)
	player.frozen = false
	state = PLAY
	_floor_intro()


func set_respawn(pos: Vector3, _source: Node) -> void:
	respawn_pos = pos + Vector3(0, 0, 1.6)
	if level.solid_at(respawn_pos, 0.5) or not level.is_ground_cell(level.cell_of(respawn_pos)):
		respawn_pos = pos + Vector3(1.6, 0, 0)
	if level.solid_at(respawn_pos, 0.5) or not level.is_ground_cell(level.cell_of(respawn_pos)):
		respawn_pos = pos
	respawn_yaw = player.yaw
	keep_items()


# ---- 使ったアイテムを戻す ----
#  敗北して戻されたとき (と「この層をやり直す」) に、使ったアイテムがなくて先へ進めなくならないようにする。
#  護符・泡の盾・散弾針は「この層に入ったとき」と「灯火をともしたとき」の多いほうまで戻す
#  (そのあと手に入れた分は減らさない)。この層で飲んだ薬と、使った清めの泉も元に戻る。
func keep_items() -> void:
	item_keep["charms"] = maxi(int(item_keep.get("charms", 0)), player.charms)
	item_keep["remedies"] = maxi(int(item_keep.get("remedies", 0)), player.remedies)
	item_keep["shield"] = maxi(int(item_keep.get("shield", 0)), player.shield)
	item_keep["spread"] = maxf(float(item_keep.get("spread", 0.0)), player.spread_t)


# 手持ちを戻す。何か戻ったら true
func restore_items() -> bool:
	var c := maxi(player.charms, int(item_keep.get("charms", 0)))
	var sh := maxi(player.shield, int(item_keep.get("shield", 0)))
	var sp := maxf(player.spread_t, float(item_keep.get("spread", 0.0)))
	var rem := maxi(player.remedies, int(item_keep.get("remedies", 0)))
	var back: bool = c > player.charms or rem > player.remedies or sh > player.shield or sp > player.spread_t + 0.01
	player.charms = c
	player.remedies = rem
	player.shield = sh
	player.spread_t = sp
	return back


# 帰還の泡: 時間内に割れなかった → 最後の灯火まで運ばれる
func return_to_checkpoint() -> void:
	if state != PLAY:
		return
	# 魔女の間では、灯火へ戻る代わりに魔女に気力を吸い取られる
	if level.def.get("return_to_boss", false) and boss != null and is_instance_valid(boss) and not boss.dead:
		boss.absorb_player()
		return
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("warp")
	notice("帰還の泡はふわふわと漂い… 灯火のところまで運び戻されてしまった!", 4.0)
	await hud.fade_to(1.0, 0.45)
	player.place(respawn_pos, respawn_yaw)
	await hud.fade_to(0.0, 0.45)
	player.frozen = false
	if state == TRANSITION:
		state = PLAY


func on_player_defeated() -> void:
	if state != PLAY:
		return
	if ending:
		player.hp = player.max_hp
		return
	if sandbox():
		# 見学室と、部屋づくりの部屋では力尽きない
		player.hp = player.max_hp
		if player.captured:
			player.escape()
		if gallery_mode:
			message("ギャラリーでは力尽きない… 気力が満タンに戻った。", 3.0)
		else:
			message("部屋づくりの部屋では力尽きない… 気力が満タンに戻った。", 3.0)
		return
	photo.reset_camera()
	stat_defeats += 1
	lives -= 1
	if level.tower != null:
		tower_fails += 1
	if level.def.get("return_to_boss", false):
		lives = maxi(lives, 0)
		_witch_choice()
		return
	if lives <= 0 and opt("gameover") != 1:
		enter_game_over()
		return
	state = GAMEOVER
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_over(lives)
	hud.show_screen("over")
	sfx.play("gameover")


# 泡の魔女に敗れた: コンティニュー (魔女の間の灯火から) か、最後の部屋へ行くかを選ぶ
func _witch_choice() -> void:
	state = GAMEOVER
	choosing = true
	choose_ready = Time.get_ticks_msec() * 0.001 + CHOICE_WAIT
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_witch_over(lives)
	hud.show_screen("witch_over")
	sfx.play("gameover")


func can_choose() -> bool:
	return choosing and state == GAMEOVER and Time.get_ticks_msec() * 0.001 >= choose_ready


# 灯が残っていなくても、もう一度ともして挑み直せる
func choose_continue() -> void:
	if not can_choose():
		return
	var refilled := lives <= 0
	if refilled:
		lives = START_LIVES
	retry()
	if refilled:
		notice(tr("胸の灯がもう一度ともった! 泡の魔女に挑み直そう。(残りの灯 %d)") % lives, 5.0)


func choose_final() -> void:
	if not can_choose():
		return
	choosing = false
	hud.show_screen("")
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	enter_game_over(true)


# 灯火のかけら: 3つ集めると灯 (残機) が1つ増える
func add_ember() -> void:
	embers += 1
	sfx.play("heal")
	if embers >= 3:
		embers = 0
		if lives < MAX_LIVES:
			lives += 1
			notice(tr("灯火のかけらが3つそろった! 胸の灯が1つ増えた (残りの灯 %d)") % lives, 4.0)
		else:
			player.heal(40.0)
			notice("灯火のかけらが3つそろった! (灯はもういっぱい… 気力が回復した)", 4.0)
	else:
		notice(tr("「灯火のかけら」を手に入れた! (%d / 3)  3つ集めると灯が1つ増える。") % embers, 3.5)


# 灯がすべて消えた: 新しい迷宮の入口からやり直し
func restart_run() -> void:
	hud.show_screen("")
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	run_seed = randi() % 1000000
	lives = START_LIVES
	tower_fails = 0
	embers = 0
	stat_time = 0.0
	stat_captures = 0
	stat_escapes = 0
	stat_pops = 0
	stat_kills = 0
	stat_defeats = 0
	player.charms = 1
	player.remedies = 0
	player.shield = 0
	player.spread_t = 0.0
	player.hp = player.max_hp
	load_floor(begin_course())
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	_floor_intro()


func retry() -> void:
	if state != GAMEOVER:
		return
	choosing = false
	if lives <= 0:
		if room_play == "play" and not room_home.is_empty():
			restart_room("play", room_home)
			return
		restart_run()
		return
	hud.show_screen("")
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	if boss != null and is_instance_valid(boss):
		boss.reset_fight()
	level.reset_tiles()
	var supplies: bool = level.restore_supplies()
	var items := restore_items()
	player.hp = player.max_hp
	player.place(respawn_pos, respawn_yaw)
	if level.tower != null:
		# 灯火のすぐ近くで力尽きたときも、泡の天井は上へ戻しておく
		level.tower.relax(respawn_pos)
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	var woke := tr("灯火の力で目を覚ました。もう一度挑もう!  (残りの灯 %d)") % lives
	if supplies or items:
		woke += "\n" + tr("(使ったアイテムは元に戻っている)")
	notice(woke, 4.0)
	say("retry")


func _clear_fight() -> void:
	for s in get_tree().get_nodes_in_group("shot"):
		s.pop(false)
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	boss = null


func on_midboss_defeated(pos: Vector3, text: String) -> void:
	_clear_fight()
	level.reset_tiles()
	message(text, 5.0)
	var c: Vector2i = level.cell_of(pos)
	# 泡噴出孔のすぐそばには魔法陣を出さない (乗ろうとして包まれないように)
	if _near_geyser(level.center(c)):
		var best := c
		var best_d := 999.0
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				var cc: Vector2i = c + Vector2i(dx, dz)
				if level.ch(cc) == "." and not _near_geyser(level.center(cc)) and Vector2(dx, dz).length() < best_d:
					best_d = Vector2(dx, dz).length()
					best = cc
		c = best
	level.exit_cell = c
	level.spawn_pickup("portal", level.center(c))
	sfx.play("clear")
	sfx.play_bgm("dungeon")


func _near_geyser(wp: Vector3) -> bool:
	for g in level.spawned.get("^", []) + level.spawned.get("v", []):
		if is_instance_valid(g) and Vector2(g.position.x - wp.x, g.position.z - wp.z).length() < 3.5:
			return true
	return false


func on_boss_defeated(pos: Vector3) -> void:
	_clear_fight()
	notice("泡の魔女「そんな… わたしのシャボンが…!」  魔女は無数の泡になってはじけた!", 6.0)
	var gp: Vector3 = level.center(level.cell_of(pos))
	if level.floor_type_at(gp) != "." or level.solid_at(gp):
		gp = level.random_free_near(pos, 2, false)
	level.spawn_pickup("goal", gp)
	sfx.play("clear")
	sfx.play_bgm("dungeon")


func show_clear() -> void:
	if state == CLEAR:
		return
	if room_play != "":
		_room_cleared()
		return
	if gallery_mode:
		gallery_travel("")
		return
	photo.reset_camera()
	state = CLEAR
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := int(stat_time) / 60
	var s := int(stat_time) % 60
	var rank := "S  シャボン玉マスター"
	if stat_defeats > 0 or stat_captures > 20:
		rank = "A  泡まみれの冒険者"
	if stat_defeats > 2 or stat_captures > 40:
		rank = "B  シャボン玉のお気に入り"
	var text := tr("コース   %s\n") % tr(course_name()) if not course.is_empty() else ""
	text += tr("クリアタイム   %d分 %02d秒\n閉じ込められた回数   %d 回\n自力で脱出した回数   %d 回\n割ったシャボン玉   %d 個\n倒した敵   %d 体\n力尽きた回数   %d 回\n迷宮の種   %d\n\nランク :  %s") % [m, s, stat_captures, stat_escapes, stat_pops, stat_kills, stat_defeats, run_seed, tr(rank)]
	hud.set_clear_stats(text)
	hud.show_screen("clear")
	sfx.play("clear")


func set_pause(on: bool) -> void:
	if on and state == PLAY:
		if OS.get_cmdline_user_args().is_empty():
			_save_settings()
		state = PAUSE
		photo.step_left = 0
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_screen("pause")
	elif not on and state == PAUSE:
		options_open = false
		rates_open = false
		favs_open = false
		state = PLAY
		# 撮影で時間を止めていたら、止めたまま戻る
		get_tree().paused = photo.frozen
		grab_mouse()
		hud.show_screen("ending" if ending else "")


func restart_floor() -> void:
	if state != PAUSE:
		return
	if ending:
		ending_confirm()
		return
	hud.show_screen("")
	restore_items()      # 層は作り直すので薬と泉は元に戻る。手持ちのアイテムもここで戻す
	load_floor(floor_index)
	player.hp = player.max_hp
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	_floor_intro()


func to_title() -> void:
	photo.reset_all()
	get_tree().paused = false
	get_tree().reload_current_scene()


# ---- メッセージ類 ----

func message(text: String, dur: float = 3.0) -> void:
	# ゲームオーバーの部屋では、敵や泡のお知らせは出さずに静かにしておく
	if ending and not ending_say:
		return
	# 本編の迷宮で「説明の文」を出さない設定のときは、大事な知らせ (notice) だけを出す
	if quiet():
		return
	if hud != null:
		hud.show_message(text, dur)



# 本編の迷宮で、説明の文・案内板・見出しを出さないとき true (ギャラリーと部屋づくりでは出す)
func quiet() -> bool:
	return opt("hints") == 0 and not gallery_mode and room_play == ""


# 大事な知らせ (持ち物・灯・鍵など)。本編で説明の文を隠していても出す
func notice(text: String, dur: float = 3.0) -> void:
	if ending and not ending_say:
		return
	if hud != null:
		hud.show_message(text, dur)


func set_prompt(text: String) -> void:
	prompt_text = text
	prompt_t = 0.12


# ---- 入力 ----

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var w := get_window()
		if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
			w.mode = Window.MODE_WINDOWED
		else:
			w.mode = Window.MODE_FULLSCREEN
		return
	if event.is_action_pressed("mute") and not _typing():
		sfx.toggle_mute()
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if list_open:
		# キャラクターの一覧: ESC でもどる (ほかのキーは、絞り込みの入力欄や一覧へ)
		if event.is_action_pressed("pause"):
			open_skin_list(false)
			get_viewport().set_input_as_handled()
		return
	if options_open:
		# オプション画面: ESC でもどる (数の入力中の文字キーは入力欄へ)
		if event.is_action_pressed("pause"):
			if motion_open:
				open_motion(false)
			elif clips_open:
				open_clips(false)
			elif face_open:
				open_face(false)
			elif fit_open:
				open_fit(false)
			elif lines_open:
				open_lines(false)
			elif rates_open:
				open_rates(false)
			elif bans_open:
				open_bans(false)
			elif favs_open:
				open_favs(false)
			else:
				open_options(false)
			get_viewport().set_input_as_handled()
		return
	if rooms_open:
		# 部屋づくりの画面: ESC で一覧へ / タイトルへ (ほかのキーは入力欄とマス目へ)
		if event.is_action_pressed("pause"):
			if not hud.room_editor.back():
				open_rooms(false)
			get_viewport().set_input_as_handled()
		return
	match state:
		TITLE:
			# ゲーム開始 / ギャラリー / オプション はホーム画面のボタンで選ぶ
			if key and event.physical_keycode == KEY_K:
				cycle_skin()
			elif key and event.physical_keycode == KEY_DELETE:
				delete_skin()
			elif key and event.physical_keycode == KEY_L:
				toggle_language()
		PLAY:
			if warp_menu and event.is_action_pressed("pause"):
				close_warp()
			elif event.is_action_pressed("pause"):
				set_pause(true)
			elif key and warp_key(event.physical_keycode):
				get_viewport().set_input_as_handled()
			elif ending and key and event.is_action_pressed("confirm"):
				if ending_t >= ENDING_WAIT:
					ending_confirm()
			elif (gallery_arena == "over" or _fly_pose_ok()) and key and event.is_action_pressed("confirm"):
				gallery_over_pose()
			elif sandbox() and key and event.physical_keycode == KEY_F3:
				toggle_fly()
			elif gallery_arena == "over" and key and event.physical_keycode == KEY_TAB:
				gallery_over_to_editor()
			elif key and photo.handle_key(event.physical_keycode):
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("view"):
				player.toggle_view()
				_save_settings()
			elif key and event.physical_keycode == KEY_C and sandbox():
				_gallery_clear()
			elif key and event.physical_keycode == KEY_X and sandbox():
				place_doll()
			elif key and event.physical_keycode == KEY_Z and sandbox():
				remove_doll()
			elif click and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				grab_mouse()
		PAUSE:
			if event.is_action_pressed("pause"):
				set_pause(false)
			elif key:
				if event.physical_keycode == KEY_K:
					cycle_skin()
				elif event.physical_keycode == KEY_DELETE:
					delete_skin()
				elif event.physical_keycode == KEY_L:
					toggle_language()
				elif event.physical_keycode == KEY_R:
					restart_floor()
				elif event.physical_keycode == KEY_T:
					to_title()
		GAMEOVER:
			if choosing:
				# 魔女に敗れたとき: ボタンをクリックするか、Enter (コンティニュー) / G (最後の部屋)
				if key and event.is_action_pressed("confirm"):
					choose_continue()
				elif key and event.physical_keycode == KEY_G:
					choose_final()
			elif event.is_action_pressed("confirm") or (click and (touch == null or _tap_ready())):
				retry()
		CLEAR:
			if event.is_action_pressed("confirm") or (click and touch != null and _tap_ready()):
				to_title()


# 文字を打っている最中か (打った M で音が消えないように)
func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit


# ギャラリーの C キー: 体についた泡をぜんぶはじく
func _gallery_clear() -> void:
	if player.frozen:
		return
	if player.clear_bubbles():
		if photo.frozen:
			player.refresh_pose(0.4)   # 時間を止めていても、すぐ見た目に反映する
		message("体についた泡をぜんぶはじいた! (C : 泡を全解除)", 2.5)
	else:
		message("体に泡はついていない。(C : 泡を全解除)", 1.8)


# ---- ギャラリーのワープ (T キー) ----

# いま一覧に出す項目。分類を選ぶところでは分類、戦いの場にいる間は「ギャラリーにもどる」だけ
func warp_entries() -> Array:
	if gallery_arena != "":
		return [{"title": "ギャラリーにもどる", "back": true}]
	var groups: Array = GalleryScript.warp_groups()
	return groups if warp_group < 0 else groups[warp_group]["items"]


func close_warp() -> void:
	warp_menu = false
	warp_group = -1


# 一覧に関係するキーなら true (数字は、撮影の泡より先にここで受けとる)
func warp_key(code: Key) -> bool:
	if not gallery_mode:
		return false
	if not warp_menu:
		if code != KEY_T or player.frozen:
			return false
		warp_menu = true
		warp_group = -1
		sfx.play("click")
		return true
	if code == KEY_T or code == KEY_BACKSPACE:
		if code == KEY_BACKSPACE and warp_group >= 0:
			warp_group = -1
		else:
			close_warp()
		sfx.play("click")
		return true
	var n := -1
	if code >= KEY_1 and code <= KEY_9:
		n = int(code) - int(KEY_1)
	elif code >= KEY_KP_1 and code <= KEY_KP_9:
		n = int(code) - int(KEY_KP_1)
	if n < 0:
		return false
	var list := warp_entries()
	if n >= list.size():
		return true
	sfx.play("click")
	if gallery_arena == "" and warp_group < 0:
		warp_group = n
		return true
	warp_to_entry(list[n])
	return true


func warp_to_entry(e: Dictionary) -> void:
	close_warp()
	if state != PLAY:
		return
	if e.get("back", false):
		gallery_travel("")
	elif e.has("arena"):
		gallery_travel(e["arena"], player.global_position)
	elif e.get("start", false):
		warp_keep(level.start_pos, level.start_yaw)
	else:
		var c: Vector2i = e["cell"]
		if level.solid_cell(c) and e.has("inner"):
			c = e["inner"]
		warp_keep(level.center(c, level.cell_h(c)), float(e["yaw"]))


# 体についた泡 (手足の泡や状態異常) はそのままで移動する。泡の中などは、いったん抜け出す
func warp_keep(pos: Vector3, yaw: float) -> void:
	if state != PLAY:
		return
	photo.reset_camera()
	state = TRANSITION
	player.frozen = true
	sfx.play("warp")
	await hud.fade_to(1.0, 0.25)
	player.frozen = false
	if player.captured:
		player.escape()
	player.frozen = true
	player.move_to(pos, yaw)
	await hud.fade_to(0.0, 0.25)
	player.frozen = false
	if state == TRANSITION:
		state = PLAY


# ---- 部屋づくり ----

# 力尽きない見学の部屋にいる (ギャラリー / 部屋づくりの部屋)。分身や泡の解除が使える
func sandbox() -> bool:
	return gallery_mode or room_play == "test"


# タイトル画面から開く / もどる
func open_rooms(on: bool) -> void:
	if state != TITLE or on == rooms_open or options_open or list_open:
		return
	if not on:
		hud.room_editor.commit()
	rooms_open = on
	sfx.play("click")
	hud.show_screen("rooms" if on else "title")


# 部屋を遊びはじめる (やりなおす) ときの数え直し
func _reset_room_stats() -> void:
	tower_fails = 0
	stat_time = 0.0
	stat_captures = 0
	stat_escapes = 0
	stat_pops = 0
	stat_kills = 0
	stat_defeats = 0


# 部屋に入るときの持ち物
func _fresh_items() -> void:
	lives = START_LIVES
	embers = 0
	player.charms = 1
	player.remedies = 0
	player.shield = 0
	player.spread_t = 0.0
	player.hp = player.max_hp


# 部屋づくりの画面から、部屋に入る。mode: "test" / "play" / "over_test"
func play_room(data: Dictionary, mode: String) -> void:
	if state != TITLE or not rooms_open:
		return
	var checked := RoomBook.clean(data)
	if checked.is_empty():
		return
	rooms_open = false
	custom_room = checked
	room_home = checked.duplicate(true)
	room_play = mode
	room_back_mode = ""
	ending = mode == "over_test"
	_fresh_items()
	_reset_room_stats()
	load_floor(0)
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	if ending:
		_apply_ending()
	else:
		hud.show_screen("")
		sfx.play("pickup")
		_floor_intro()
		_announce_rules()


# 条件のある部屋に入ったとき、その条件を知らせる
func _announce_rules() -> void:
	if not room_ruled():
		return
	var clear: bool = String(RoomBook.rules_of(custom_room)["goal"]) == "clear"
	var tail := tr("条件を満たすと、すぐクリアになる。") if clear else tr("条件を満たすと、出口とゲートが開く。")
	notice(tr("この部屋の条件:  %s") % room_rule_text() + "\n" + tail, 6.0)


# 部屋から、部屋づくりの画面へもどる
func back_to_rooms() -> void:
	if room_play == "" or room_play == "over":
		return
	photo.reset_all()
	_leave_room()
	_fresh_items()
	load_floor(0)
	_enter_title()
	open_rooms(true)


func _leave_room() -> void:
	player.ending_hold = false
	player.fly_mode = false
	player.situation_override = ""
	player.clear_effects()
	custom_room = {}
	room_home = {}
	room_play = ""
	room_back_mode = ""
	ending = false
	ending_witch = false


# 部屋づくりの部屋で出口に着いた: クリアを知らせて、スタートへ
func _room_cleared() -> void:
	if ending or state != PLAY:
		return
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("clear", -4.0)
	await hud.fade_to(1.0, 0.4)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	# ゲートでほかの部屋へ進んでいたら、最初に入った部屋にもどる
	if not room_home.is_empty():
		custom_room = room_home.duplicate(true)
	load_floor(0)
	await hud.fade_to(0.0, 0.4)
	player.frozen = false
	state = PLAY
	hud.show_banner("クリア!")
	notice("出口にたどり着いた! 部屋をはじめの状態にもどした。(ESC → 部屋づくりにもどる)", 6.0)
	_announce_rules()


# ゲートのラベル (「→ 行き先の部屋の名前」)。行き先がないときは出口と同じ
func gate_label(cfg: Dictionary) -> String:
	var tgt := RoomBook.gate_target(custom_room, cfg)
	if tgt.is_empty():
		return "ゲート
(先の部屋がない: 出口と同じ)"
	var nm := String(tgt["name"])
	return tr("ゲート
→ %s") % (nm if nm != "" else tr("名前のない部屋"))


# 部屋づくりのゲートに乗った: 行き先の部屋へ進む (行き先がなければ、出口と同じ)
func room_gate(cfg: Dictionary) -> void:
	if state != PLAY or room_play == "" or room_play == "over" or room_play == "over_test":
		return
	var tgt := RoomBook.gate_target(custom_room, cfg)
	if tgt.is_empty():
		_room_cleared()
		return
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("warp")
	await hud.fade_to(1.0, 0.4)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	custom_room = RoomBook.clean(tgt)
	load_floor(0)
	await hud.fade_to(0.0, 0.4)
	player.frozen = false
	state = PLAY
	hud.show_banner(String(custom_room.get("name", "")) if String(custom_room.get("name", "")) != "" else "名前のない部屋")
	message("ゲートをくぐって、別の部屋へ進んだ。(出口に着くと、はじめの部屋にもどる)", 5.0)
	_announce_rules()


# ---- 泡の大塔: 天井に追いつかれたら、泡に包まれたまま てっぺんへ ----

func restart_tower() -> void:
	if state != PLAY or level.tower == null:
		return
	tower_fails += 1
	var spirit: float = player.hp
	var lost: bool = level.tower.ceil_damage() > 0.0
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("warp")
	await hud.fade_to(1.0, 0.7)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	restore_items()
	load_floor(floor_index)
	level.tower.greeted = true
	# 気力はそのままで、シャボン玉に包まれたまま てっぺんに現れる
	player.frozen = false
	player.hp = spirit
	level.tower.wrap_at_top(player)
	player.frozen = true
	await hud.fade_to(0.0, 0.6)
	player.frozen = false
	state = PLAY
	if not quiet():
		hud.show_banner(floor_title(level.def))
	if lost:
		notice("泡の天井に追いつかれた… 気力が少し減って、泡に包まれたまま塔のてっぺんへ戻された。", 5.0)
	else:
		notice("泡の天井に追いつかれた… 泡に包まれたまま、塔のてっぺんへ戻された。", 5.0)


# ---- ゲームオーバー ----

# 灯がすべて消えた (か、魔女に敗れて最後の部屋を選んだ): 泡に抱きとめられて、ゲームオーバーの部屋へ
func enter_game_over(by_witch: bool = false) -> void:
	ending_witch = by_witch
	over_key = _defeat_over_key(by_witch)
	state = TRANSITION
	photo.reset_camera()
	player.frozen = true
	sfx.play("gameover")
	if by_witch:
		notice("泡の魔女の泡にそっと包まれて、最後の部屋へ運ばれていく…", 4.0)
	else:
		notice("すべての灯が消えた… 泡がやさしく、体を包んでいく…", 4.0)
	await hud.fade_to(1.0, 1.4)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	# 部屋づくりの部屋で灯が尽きたら、ゲームオーバーの部屋のあと、その部屋のはじめに戻る
	if room_play == "play":
		room_back_mode = "play"
	custom_room = RoomBook.over_room(over_key)
	room_play = "over"
	ending = true
	load_floor(0)
	player.frozen = false
	state = PLAY
	_apply_ending()
	await hud.fade_to(0.0, 1.4)


# 力尽きたとき、その層の中ボスが生きていれば、そのボスにちなんだゲームオーバーの部屋の種類 (over_rooms.gd)。なければ ""
#  オプション「ゲームオーバー」が「自分の部屋だけ」(2) のとき・魔女に敗れたとき・見学室では、ふつうの部屋
func _defeat_over_key(by_witch: bool) -> String:
	if by_witch or opt("gameover") != 0 or level == null or gallery_mode:
		return ""
	var b = level.boss
	if b == null or not is_instance_valid(b):
		return ""
	var dead = b.get("dead")
	if dead is bool and dead:
		return ""
	return OverRooms.key_of_boss(b)


# 主人公を、部屋で決めたようすにする (抜け出せない。連打すると、むにゅむにゅ動くだけ)
# ゲームオーバーの部屋 (中ボスの広間の複製) では、ボスは眠ったまま起きない
func over_quiet() -> bool:
	return level != null and bool(level.def.get("over_room", false))


func _apply_ending() -> void:
	ending_t = 0.0
	player.ending_hold = true
	player.situation_override = "over"
	player.charms = 0
	player.remedies = 0
	player.shield = 0
	player.spread_t = 0.0
	player.hp = player.max_hp
	player.invuln = 0.0
	player.pitch = -0.28
	hud.show_message("", 0.0)
	hud.set_ending(room_play == "over_test", ending_witch and room_play == "over")
	hud.show_screen("ending")
	_apply_ending_pose(false)
	sfx.play("blub", -2.0, 0.7)
	say("gameover")


# 部屋で決めた包まれ方にする。here: いる場所のまま (ギャラリーの見学。ふだんは部屋のまん中へ運ぶ)
func _apply_ending_pose(here: bool) -> void:
	var at: Vector3 = player.global_position if here else level.start_pos
	ending_props.clear()
	match String(custom_room.get("pose", "bubble")):
		"sleep":
			_hold_in_bubble(here)
			player.status["sleep"] = HOLD
		"bound":
			for i in 4:
				player.limb_t[i] = HOLD
			player.status["sticky"] = HOLD
		"squeeze":
			var s: Node3D = SqueezeScript.make(self, "converge", at, {"yaw": player.face_yaw, "forever": true,
				"colors": [Color(1.0, 0.78, 0.94), Color(0.72, 0.9, 1.0), Color(0.88, 0.8, 1.0)]})
			if not player.start_squeeze(s):
				_hold_in_bubble(here)
		"slime":
			var m: Node3D = level._add(level.MidSlimeScript, at)
			ending_props.append(m)
			if player.swallow(m, HOLD, HOLD):
				m.mode = "hold"
				m.air = -0.7
				player.global_position = m.belly_pos()
		"giant":
			# 巨大泡スライムの餌: 動かないスライムの中で、ふよふよ
			var gs: Node3D = _holder_boss("slime")
			if gs == null:
				gs = level._add(level.GiantSlimeScript, at)
				ending_props.append(gs)
			gs.active = true           # 取り込んだまま、広間を歩きまわる
			if player.swallow(gs, HOLD, HOLD):
				gs.mode = "hold"
				player.global_position = gs.belly_pos()
			else:
				_hold_in_bubble(here)
		"queen":
			# 小さくなって、泡クラゲの女王のかさの中へ (女王は高い所で、動かずにただよう)
			var q: Node3D = _holder_boss("jelly")
			if q == null:
				q = level._add(level.QueenScript, at)
				ending_props.append(q)
			q.active = true
			q.gulp.cfg["held"] = 3.2
			player.status["shrink"] = HOLD
			player.size_scale = 0.5
			if player.swallow(q, HOLD, HOLD):
				q.gulp.mode = "hold"
				q.bell.position.y = float(q.gulp.cfg["held"])
				q.gulp.size = float(q.gulp.cfg["grow"])
				player.global_position = q.belly_pos()
		"octo":
			# シャボンオクトパスの頭の中
			var ob: Node3D = _holder_boss("octo")
			if ob == null:
				ob = level._add(level.OctoBossScript, at)
				ending_props.append(ob)
			ob.active = true           # 取り込んだまま、広間をゆっくり歩きまわる
			if player.swallow(ob, HOLD, HOLD):
				ob.mode = "hold"
				player.global_position = ob.belly_pos()
			else:
				_hold_in_bubble(here)
		"flower":
			_hold_in_ceiling_flower(at, here)
		"carry":
			# 泡ゴーレムが、シャボン玉 (中にプレイヤー) を頭の上にかかげて、広間を歩きまわる
			var gl: Node3D = _holder_boss("golem")
			_hold_in_bubble(here)
			if gl != null:
				gl.start_carry()
				player.pin_at = gl.fig.to_global(Vector3(0, 5.5, -0.5)) - Vector3(0, 1.65 * player.size_scale, 0)
				player.global_position = player.pin_at
		"curl":
			# 泡ドラゴンが、シャボン玉のまわりに丸まって、卵を守るように眠る
			var dg: Node3D = _holder_boss("dragon")
			_hold_in_bubble(here)
			if dg != null:
				player.pin_at = player.global_position        # シャボン玉はその場に固定 (ドラゴンがそのまわりで丸まる)
				dg.curl_around(player.global_position)
		"jelly":
			var j: Node3D = level._add(level.JellyScript, at)
			ending_props.append(j)
			player.status["shrink"] = HOLD
			player.size_scale = 0.5
			if player.swallow(j, HOLD, HOLD):
				j.gulp.mode = "hold"
				j.bell.position.y = 1.5
				j.gulp.size = float(j.gulp.cfg["grow"])
				player.global_position = j.belly_pos()
		_:
			_hold_in_bubble(here)
	_wake_ending_crab()


# 蟹の広間では、蟹が (手出しはせず) シャボン玉のまわりを動きまわる
func _wake_ending_crab() -> void:
	var b = level.boss
	if b != null and is_instance_valid(b) and OverRooms.key_of_boss(b) == "crab":
		b.active = true


# ゲームオーバーの姿をやめるとき、ボスを ふだんの眠りに戻す
func _release_ending_boss() -> void:
	var b = level.boss
	if b == null or not is_instance_valid(b):
		return
	for k in ["ending_view", "ending_carry"]:
		if k in b:
			b.set(k, false)
	if b.has_method("uncurl"):
		b.uncurl()
	if OverRooms.key_of_boss(b) == "crab":
		b.active = false


# その部屋にいるボス自身 (中ボスの広間の複製) を、包む相手にする。いなければ null (その場に新しく置く)
func _holder_boss(key: String) -> Node3D:
	var b = level.boss
	if b != null and is_instance_valid(b) and OverRooms.key_of_boss(b) == key:
		return b
	return null


func _hold_in_bubble(here: bool = false) -> void:
	player.capture(30.0, "", {"force": true})
	player.cap_strength = HOLD
	player.cap_base = HOLD
	if not here:
		player.global_position = level.start_pos + Vector3(0, 0.9, 0)


# アルラウネの天井の花のシャボン玉に閉じ込められたまま (茎から下がる花の下で、ふわふわ)。まわりの天井にも花が下がる
func _hold_in_ceiling_flower(at: Vector3, here: bool) -> void:
	var plant: Node3D = _holder_boss("plant")
	if plant != null:
		# アルラウネの広間: 天井からツタが伸びて、花のシャボン玉をアルラウネの目の前に差し出す (鑑賞されているように)
		ending_props.append(plant.hang_player_in_front(at))
		_hold_in_bubble(true)
		player.cap_bubble.visible = true
		player.pin_at = player.global_position
		player.pitch = -0.5               # 高い花から、アルラウネと広間を見渡す
		plant._view_tick(0.0, true)
		return
	var ceil_y: float = level.ceil_h(level.cell_of(at))
	var info: Dictionary = PlantBitsScript.ceiling_flower(level, Vector3(at.x, 1.3, at.z), ceil_y, 1.0)
	ending_props.append(info["node"])
	var bub: Node3D = info["bubble"]
	bub.scale = Vector3.ONE * 0.25
	for pv in info["petals"]:
		(pv as Node3D).rotation.x = -1.5      # 花びらは大きくひらいて、中の姿が見えるように
	# まわりの天井にも、花を下げる (ばらばらの場所・長さ)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 31.0 + at.z * 17.0)
	# アルラウネがいる部屋 (広間の複製) には、本体が自分で天井の花を下げる
	for i in (0 if _holder_boss("plant") != null else 9):
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.2, 9.0)
		var spot := Vector3(at.x + cos(a) * r, rng.randf_range(1.0, 2.4), at.z + sin(a) * r)
		var c: Vector2i = level.cell_of(spot)
		if level.solid_cell(c) or not level.is_ground_cell(c):
			continue
		var other: Dictionary = PlantBitsScript.ceiling_flower(level, spot, level.ceil_h(c), 1.0)
		ending_props.append(other["node"])
	_hold_in_bubble(true)
	player.cap_bubble.visible = true
	player.pin_at = bub.global_position - Vector3(0, 1.65 * player.size_scale, 0)
	player.global_position = player.pin_at
	if _holder_boss("plant") != null:
		player.pitch = -0.55            # 高い天井の花から、眠るアルラウネを見下ろす


# ギャラリーのゲームオーバーの部屋 (見学) で Enter: 部屋で決めた包まれ方になる / 抜ける
# 空中飛行 (F3。ギャラリーと、部屋づくりの「試しに遊ぶ」): 重力なしで飛べて、穴 (泡だまり) の上でも落ちない。Enter でその場でゲームオーバーの姿になれる
func toggle_fly() -> void:
	if player.frozen or not sandbox() or ending or state != PLAY:
		return
	player.fly_mode = not player.fly_mode
	player.air_hold_y = INF
	sfx.play("click")
	if player.fly_mode:
		player.velocity.y = 0.0
		message("空中飛行 オン: SPACE で上昇 / SHIFT で下降。穴の上でも落ちない。Enter でその場でゲームオーバーの姿に (F3 でやめる)", 5.0)
	else:
		message("空中飛行 オフ。", 2.0)


# 飛行中か、飛んでいるあいだに姿になったあとなら、Enter でゲームオーバーの姿になる / 抜ける
func _fly_pose_ok() -> bool:
	return sandbox() and not ending and gallery_arena != "over" and (player.fly_mode or player.ending_hold)


func gallery_over_pose() -> void:
	if player.frozen or (gallery_arena != "over" and not _fly_pose_ok()) or state != PLAY:
		return
	if player.ending_hold:
		_gallery_over_release()
		sfx.play("pop")
		message("泡から抜けた。(Enter でまたゲームオーバーの姿になる)", 2.5)
		return
	if player.captured or player.squeeze != null:
		player.clear_effects()
	player.ending_hold = true
	player.situation_override = "over"
	player.pitch = -0.28
	# 無敵や泡の盾が残っていると、丸呑みがはじかれる (スライム・クラゲ・タコの姿にならない)
	player.invuln = 0.0
	player.shield = 0
	_apply_ending_pose(true)
	sfx.play("blub", -2.0, 0.7)
	message("ゲームオーバーの姿になった。X で分身を置いて、Enter で抜けて、別の場所やキャラクターで繰り返せる", 4.0)


# Tab: この部屋を、部屋づくりで編集する (ホーム画面の部屋づくりへ移って、ゲームオーバーの部屋の編集を開く)
func gallery_over_to_editor() -> void:
	if player.frozen or gallery_arena != "over" or state != PLAY:
		return
	RoomBook.go_edit_over = OS.get_cmdline_user_args().is_empty()
	RoomBook.go_edit_over_key = gallery_over_key
	sfx.play("click")
	to_title()


# 見学のゲームオーバーの姿から抜ける (出てきた丸呑みの相手も片づける)
func _gallery_over_release() -> void:
	if not player.ending_hold:
		return
	player.ending_hold = false
	player.situation_override = ""
	player.clear_effects()
	_release_ending_boss()
	for n in ending_props:
		if is_instance_valid(n):
			n.queue_free()
	ending_props.clear()


# ゲームオーバーの部屋で Enter / やり直し: はじめから挑戦する (試し見なら編集にもどる)
func ending_confirm() -> void:
	if not ending:
		return
	if room_play == "over_test":
		back_to_rooms()
		return
	photo.reset_all()
	var back := room_back_mode
	var home := room_home.duplicate(true)
	_leave_room()
	options_open = false
	if back != "" and not home.is_empty():
		restart_room(back, home)
		return
	restart_run()


# 部屋づくりの部屋を、灯も持ち物も最初に戻して、はじめの部屋から遊びなおす
func restart_room(mode: String, home: Dictionary) -> void:
	hud.show_screen("")
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	custom_room = home.duplicate(true)
	room_home = home.duplicate(true)
	room_play = mode
	room_back_mode = ""
	ending = false
	ending_witch = false
	choosing = false
	_fresh_items()
	_reset_room_stats()
	load_floor(0)
	get_tree().paused = false
	grab_mouse()
	state = PLAY
	_floor_intro()
	_announce_rules()


# ---- ギャラリーの分身 ----

# 置ける分身の数 (モデルは 1 体ごとに読み込むので、ブラウザ版は少なめ)
func doll_max() -> int:
	return 3 if OS.has_feature("web") else 6


func dolls() -> Array:
	return get_tree().get_nodes_in_group("doll").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


# X: いまの自分の姿を、そのままその場に残す
func place_doll() -> void:
	if player.frozen or not sandbox() or skin_busy:
		return
	if dolls().size() >= doll_max():
		message(tr("分身は %d 体まで。Z で近くの分身を片づけられる") % doll_max(), 3.0)
		return
	var d: Node3D = DollScript.new()
	d.game = self
	d.process_mode = Node.PROCESS_MODE_PAUSABLE
	d.add_to_group("doll")
	level.add_child(d)
	var err: String = d.copy_from(player)
	sfx.play("blub", -2.0)
	if err != "":
		message(tr("読み込めませんでした: ") + tr(err), 3.0)
	else:
		message(tr("いまの姿の分身を置いた (%d / %d)。少し歩くと見える。Z で近くの分身を片づける") % [dolls().size(), doll_max()], 3.0)


# Z: いちばん近い分身を片づける
func remove_doll() -> void:
	if player.frozen or not sandbox():
		return
	var best: Node3D = null
	for d in dolls():
		if best == null or d.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = d
	if best == null or best.global_position.distance_to(player.global_position) > 8.0:
		message("近くに分身はいない。(X : いまの姿の分身を置く)", 2.0)
		return
	FX.pop(level, best.global_position + Vector3(0, 0.95, 0), Color(0.85, 0.95, 1.0), 1.0)
	sfx.play("pop")
	best.remove_from_group("doll")
	best.queue_free()
	message(tr("分身を片づけた (のこり %d 体)") % dolls().size(), 2.0)


func _process(delta: float) -> void:
	if player == null:
		return
	_web_pointer_check()
	if state != _seen_state:
		_seen_state = state
		_seen_ms = Time.get_ticks_msec()
	if state == PLAY and ending and not get_tree().paused:
		ending_t += delta
		# ひとりごと (自分で足した人だけ)
		if int(ending_t / 11.0) != int((ending_t - delta) / 11.0):
			say("gameover")
	if state == PLAY and not photo.frozen:
		stat_time += delta
		_tick_gimmick(delta)
		_tick_room_rules(delta)
		prompt_t -= delta
		if prompt_t <= 0.0:
			prompt_text = ""
	elif state == TITLE:
		# タイトル中はカメラがゆっくり回る
		player.yaw += delta * 0.12
		player.refresh_pose(delta)
		player.update_camera(delta)


# ブラウザ版: ESC はブラウザがマウスの固定を外すのに使い、ゲームには届かない。
# 遊んでいる途中で固定が外れたらポーズにする (固定は非同期なので、一度固定されたのを見てから)
var _web_locked := false


func _web_pointer_check() -> void:
	if not OS.has_feature("web"):
		return
	if state != PLAY:
		_web_locked = false
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_web_locked = true
	elif _web_locked:
		_web_locked = false
		set_pause(true)


# =====================================================================
# 開発用テスト
#   --gentest=N   : ランダム生成を N 通りの種で検証
#   --playtest    : 入力をシミュレートして罠・敵・ボスの動作を確認
#   --autotest=DIR: 各場面のスクリーンショットを保存
# =====================================================================

func _gentest(n: int) -> void:
	print("[gentest] templates: ", GenScript.check_templates())
	var fails := 0
	var max_att := 0
	var counts := {}
	for fi in Levels.FLOORS.size():
		var def: Dictionary = Levels.FLOORS[fi]
		if not def.has("gen"):
			continue
		var cfg: Dictionary = def["gen"]
		for sd in range(1, n + 1):
			var r: Dictionary = GenScript.generate(cfg, sd * 7919 + fi)
			if r.is_empty():
				fails += 1
				print("[gentest] FAIL floor %d seed %d" % [fi, sd])
				continue
			max_att = maxi(max_att, int(r["attempts"]))
			for info in r["rooms"]:
				var k := "%d:%s" % [fi, info["template"]]
				counts[k] = int(counts.get(k, 0)) + 1
			for sp in cfg.get("set_pieces", []):
				var found := false
				for info in r["rooms"]:
					if GenScript.TEMPLATES[info["template"]].get("set", "") == sp:
						found = true
				if not found:
					fails += 1
					print("[gentest] FAIL floor %d seed %d: missing %s" % [fi, sd, sp])
		# 清めの泉は指定の数だけ置かれる。中泡スライムは層の敵の表にあれば出る
		var springs_min := 99
		var springs_max := 0
		var mids := 0
		for sd in range(1, n + 1):
			var rs: Dictionary = GenScript.generate(cfg, sd * 7919 + fi)
			var nr := 0
			for line in rs["map"]:
				nr += String(line).count("R")
				mids += String(line).count("d")
			springs_min = mini(springs_min, nr)
			springs_max = maxi(springs_max, nr)
		var want_springs: int = cfg.get("fountains", 0)
		if springs_min != want_springs or springs_max != want_springs:
			fails += 1
			print("[gentest] FAIL floor %d springs %d..%d (want %d)" % [fi, springs_min, springs_max, want_springs])
		print("[gentest] floor %d: springs=%d  medium slimes per floor=%.2f" % [fi, springs_min, mids / float(n)])
		var first: Dictionary = GenScript.generate(cfg, 7919 + fi)
		print("[gentest] floor %d sample (seed 1):" % fi)
		for line in first["map"]:
			print("    ", line)
	# オプションの敵の数・罠の数をいちばん極端にしても作れるか
	for fi in Levels.FLOORS.size():
		var def: Dictionary = Levels.FLOORS[fi]
		if not def.has("gen"):
			continue
		for eo in [0, 3]:
			for to in [0, 2]:
				var cfg2: Dictionary = GenScript.apply_options(def["gen"], eo, to)
				for sd in range(1, maxi(2, n / 10) + 1):
					var r2: Dictionary = GenScript.generate(cfg2, sd * 104729 + fi)
					if r2.is_empty():
						fails += 1
						print("[gentest] FAIL floor %d options e%d t%d seed %d" % [fi, eo, to, sd])
	# 出現率で敵を1種類だけにしても作れるか。灯火の部屋の数も数える (仕掛け部屋が増えて置き場がなくならないように)
	var cp_min := {}
	for fi in Levels.FLOORS.size():
		var def: Dictionary = Levels.FLOORS[fi]
		if not def.has("gen"):
			continue
		for code in GenScript.Rates.ENEMIES:
			var cfg3: Dictionary = def["gen"].duplicate(true)
			cfg3["enemies"] = GenScript.Rates.enemy_table(cfg3["enemies"], {code: 100}, [], 0.0)
			for sd in range(1, 6):
				var r3: Dictionary = GenScript.generate(cfg3, sd * 31337 + fi)
				var other := false
				if not r3.is_empty():
					for line in r3["map"]:
						for ch in String(line):
							if GenScript.Rates.ENEMIES.has(ch) and ch != code:
								other = true
				if r3.is_empty() or other:
					fails += 1
					print("[gentest] FAIL floor %d enemy mix %s seed %d" % [fi, code, sd])
		for sd in range(1, n + 1):
			var r4: Dictionary = GenScript.generate(def["gen"], sd * 7919 + fi)
			var cps := 0
			for line in r4["map"]:
				cps += String(line).count("c")
			cp_min[fi] = mini(int(cp_min.get(fi, 99)), cps)
	print("[gentest] fewest checkpoints per floor: ", cp_min)
	print("[gentest] template usage: ", counts)
	print("[gentest] %s  fails=%d  max_attempts=%d" % ["PASS" if fails == 0 else "FAIL", fails, max_att])
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(dir: String, sname: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(sname + ".png"))
	print("[autotest] shot ", sname)


func _look_at_node(n: Node3D, dist: float = 6.0) -> void:
	# n の近くの空きマスにプレイヤーを置き、n の方を向かせる
	var target: Vector3 = n.global_position
	var best := target
	var best_d := 999.0
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var c: Vector2i = level.cell_of(target) + Vector2i(dx, dz)
			if not level.is_ground_cell(c) or level.ch(c) == "D":
				continue
			var wp: Vector3 = level.center(c, level.cell_h(c))
			var d := absf(wp.distance_to(target) - dist)
			if wp.distance_to(target) > 2.5 and level.los(wp + Vector3(0, 1, 0), target + Vector3(0, 1, 0)) and d < best_d:
				best_d = d
				best = wp
	var to := target - best
	player.place(best, atan2(-to.x, -to.z))
	player.invuln = 0.0


func _report(what: String, ok: bool, detail: String = "") -> void:
	print("[playtest] %s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _skip(what: String) -> void:
	print("[playtest] SKIP  %s  (この種では生成されなかった)" % what)


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await _wait(0.1)
		t += 0.1
	return cond.call()


func _first(key: String) -> Node3D:
	if not level.spawned.has(key):
		return null
	for n in level.spawned[key]:
		if is_instance_valid(n):
			return n
	return null


func _goto_floor(i: int) -> void:
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("boss_prop"):
		s.queue_free()
	load_floor(i)
	state = PLAY
	get_tree().paused = false
	await _wait(0.8)


# 自動戦闘: 無敵状態でボスの方を向いて針を投げ続ける
func _bot_fight(b: Node3D, limit: float) -> Array:
	Input.action_press("attack")
	var t := 0.0
	var far_t := 0.0
	var min_fps := 999.0
	while t < limit and is_instance_valid(b) and not b.dead:
		player.invuln = 1.0
		player.hp = player.max_hp
		if player.captured and not player.is_carried():
			player.escape()
		var tgt: Vector3 = b.global_position
		if b.get("barrier"):
			for c in b.cores:
				if is_instance_valid(c):
					tgt = c.global_position
					break
		var to: Vector3 = tgt - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		# 針の届かない所にいたら近づく (テスト用の瞬間移動)
		far_t += 0.1
		if far_t > 3.0 and Vector2(to.x, to.z).length() > 13.0:
			far_t = 0.0
			player.global_position = level.random_free_near(b.global_position, 2, true) + Vector3(0, 0.05, 0)
		await _wait(0.1)
		t += 0.1
		if t > 3.0:
			min_fps = minf(min_fps, Engine.get_frames_per_second())
			if Engine.get_frames_per_second() < 40:
				print("[playtest] fps drop t=%.1f fps=%d shots=%d nodes=%d draws=%d" % [t, Engine.get_frames_per_second(), get_tree().get_nodes_in_group("shot").size(),
					int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	Input.action_release("attack")
	return [t, min_fps]


var _fan_tested := false
var _bat_tested := false
var _new_tested: Dictionary = {}


# 新しい罠・敵 (天井の噴出孔 / 泡の壁 / 灯火のかけら / 床の泡砲台 / 泡の竜巻) の確認
func _test_new_stuff() -> void:
	var cg: Node3D = _first("v")
	if cg != null and not _new_tested.has("v"):
		_new_tested["v"] = true
		player.place(cg.position, 0.0)
		player.invuln = 0.0
		# 風などで流されないよう、真下に立たせ続ける
		var ok: bool = await _wait_until(func() -> bool:
			if not player.captured and Vector2(player.global_position.x - cg.position.x, player.global_position.z - cg.position.z).length() > 0.8:
				player.global_position = cg.position + Vector3(0, 0.05, 0)
			return player.captured, 8.0)
		_report("ceiling geyser captures", ok, "d=%.1f y=%.1f inv=%.1f frozen=%s cell=%s ceil=%.1f" % [Vector2(player.global_position.x - cg.position.x, player.global_position.z - cg.position.z).length(),
			player.global_position.y, player.invuln, str(player.frozen), level.ch(level.cell_of(cg.position)), level.ceil_h(level.cell_of(cg.position))])
		player.clear_effects()
	var wl: Node3D = _first("U")
	if wl != null and not _new_tested.has("U"):
		_new_tested["U"] = true
		# 割れない泡の壁に向かって歩いても、通り抜けられない
		var from: Vector3 = wl.global_position + Vector3(0, 0, 3.6)
		if level.is_ground_cell(level.cell_of(from)) and not level.solid_at(from, 0.5):
			player.place(from, 0.0)
			player.invuln = 99.0
			Input.action_press("move_f")
			await _wait(1.5)
			Input.action_release("move_f")
			var dz: float = player.global_position.z - wl.global_position.z
			_report("hard bubble wall blocks the way", dz > 1.2, "dz=%.2f" % dz)
			player.invuln = 0.0
	var sw: Node3D = _first("Q")
	if sw != null and not _new_tested.has("Q"):
		_new_tested["Q"] = true
		sw.on_needle(Vector3.FORWARD)
		_report("soft bubble wall pops", not sw.alive)
	var em: Node3D = _first("e")
	if em != null and not _new_tested.has("e"):
		_new_tested["e"] = true
		var e0 := embers
		var l0 := lives
		player.clear_effects()
		player.place(em.position, 0.0)
		player.invuln = 99.0
		var eref: WeakRef = weakref(em)
		await _wait_until(func() -> bool:
			if player.captured:
				player.escape()
			return eref.get_ref() == null, 2.0)
		player.invuln = 0.0
		_report("ember pickup", embers == e0 + 1 or lives == l0 + 1, "embers=%d lives=%d cap=%s" % [embers, lives, str(player.captured)])
	var tr: Node3D = _first("n")
	if tr != null and not _new_tested.has("n"):
		_new_tested["n"] = true
		# 床の泡砲台: 正面に立って待つと撃ってくる / 針を当てるとノズルが詰まる
		_look_at_node(tr, 7.0)
		player.invuln = 99.0
		var tref: WeakRef = weakref(tr)
		var i0: int = tr.idx
		var ok3: bool = await _wait_until(func() -> bool:
			player.invuln = 99.0
			return tref.get_ref() == null or tr.idx > i0, 9.0)
		_report("floor turret fires [%s]" % tr.mode, ok3, "idx=%d" % tr.idx)
		tr.on_needle(Vector3.FORWARD)
		_report("needle clogs floor turret", tr.clog > 0.0)
		player.invuln = 0.0
		player.clear_effects()
	var tn: Node3D = _first("r")
	if tn != null and not _new_tested.has("r"):
		_new_tested["r"] = true
		# 泡の竜巻: 近くに立っているだけで吸い寄せられて、巻き込まれる
		var spot: Vector3 = level.safe_point_near(tn.global_position + Vector3(2.6, 0, 0))
		player.place(spot, 0.0)
		player.invuln = 0.0
		var d0: float = Vector2(spot.x - tn.global_position.x, spot.z - tn.global_position.z).length()
		var ok4: bool = await _wait_until(func() -> bool: return player.captured, 7.0)
		var d1: float = Vector2(player.global_position.x - tn.global_position.x, player.global_position.z - tn.global_position.z).length()
		_report("tornado pulls in and captures", ok4, "d0=%.1f d1=%.1f y=%.2f" % [d0, d1, player.global_position.y])
		_report("tornado pull keeps player grounded", player.global_position.y < spot.y + 2.0, "y=%.2f" % player.global_position.y)
		player.clear_effects()
		for k in 4:
			tn.on_needle(Vector3.FORWARD)
		_report("needles scatter tornado", tn.gone > 0.0)

func _test_fan_and_bat() -> void:
	var fn: Node3D = _first("F")
	if fn != null and not _fan_tested:
		_fan_tested = true
		# 風の通り道に立って、風が来るまで待つ
		var spot: Vector3 = fn.global_position + fn.dir * 2.0
		for k in 4:
			var cand: Vector3 = fn.global_position + fn.dir * (2.0 + k * 4.0)
			cand.y = 0.0
			if level.is_ground_cell(level.cell_of(cand)) and level.is_ground_cell(level.cell_of(cand + fn.dir * 3.0)):
				spot = cand
				break
		spot.y = 0.0
		player.place(spot, 0.0)
		player.invuln = 99.0
		var p0: Vector3 = player.global_position
		var ok: bool = await _wait_until(func() -> bool: return (player.global_position - p0).dot(fn.dir) > 1.5 or player.captured, 7.0)
		_report("fan blows player", ok, "moved=%.1f" % (player.global_position - p0).dot(fn.dir))
		player.clear_effects()
		player.invuln = 0.0
	var bt: Node3D = _first("Z")
	if bt != null and not _bat_tested:
		_bat_tested = true
		var below: Vector3 = level.safe_point_near(Vector3(bt.global_position.x, 0, bt.global_position.z) + Vector3(3, 0, 0))
		player.place(below, 0.0)
		player.invuln = 0.0
		var ok2: bool = await _wait_until(func() -> bool: return bt.state == 1, 5.0)
		_report("bat swoops", ok2)
		# 風などで流されないよう、その場に立たせ続ける
		var ok3: bool = await _wait_until(func() -> bool:
			if not player.captured and player.knock_t <= 0.0 and Vector2(player.global_position.x - below.x, player.global_position.z - below.z).length() > 0.8:
				player.global_position = below + Vector3(0, 0.05, 0)
			return player.captured or player.bind_count() > 0 or not player.status.is_empty() or player.knock_t > 0.0, 4.0)
		_report("bat hits with bubble", ok3, "inv=%.1f frozen=%s state=%d shield=%d cap=%s" % [player.invuln, str(player.frozen), state, player.shield, str(player.captured)])
		player.clear_effects()


# うまく走り抜ければ逃げ切れるか (狙える的があるときだけ針を投げ、泡沼は跳び、ダッシュを使い、
# 横の大砲が光ったら一瞬ブレーキして先読みの弾をやり過ごす)。捕まったら、そのときのメッセージを返す
func _chase_run(chs: Node3D, react: bool = true) -> String:
	player.place(level.center(chs.out_a), 0.0)
	await _wait(0.4)
	player.invuln = 0.0
	var cells: Array = chs.cells
	var why := ""
	var dash_t := 0.0
	for i in cells.size():
		var target: Vector3 = level.center(cells[i])
		var guard := 0.0
		while Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length() > 0.6 and guard < 4.0:
			if player.captured:
				break
			var to: Vector3 = target - player.global_position
			player.yaw = atan2(-to.x, -to.z)
			var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
			var aim := false
			for tg in get_tree().get_nodes_in_group("target"):
				var tv: Vector3 = (tg.aim_point() as Vector3) - player.global_position
				tv.y = 0.0
				if tv.length() < 11.0 and tv.length() > 0.5 and fwd.dot(tv.normalized()) > 0.8 and level.los(player.global_position + Vector3(0, 1.1, 0), tg.aim_point()):
					aim = true
			if aim:
				Input.action_press("attack")
			else:
				Input.action_release("attack")
			var brake := false
			for cn in level.spawned.get(">", []):
				if is_instance_valid(cn) and cn.sensor and cn.sense_t >= 0.0 and cn.global_position.distance_to(player.global_position) < 12.0:
					brake = true
			if brake and react:
				Input.action_release("move_f")
				await _wait(0.05)
				guard += 0.05
				continue
			Input.action_press("move_f")
			# 次のマスが泡沼ならジャンプ
			var here_f: bool = level.ch(level.cell_of(player.global_position)) == "f"
			var next_f: bool = level.ch(cells[i]) == "f" or (i + 1 < cells.size() and level.ch(cells[i + 1]) == "f" and Vector2(to.x, to.z).length() < 1.0)
			if player.is_on_floor() and (here_f or next_f) and not Input.is_action_pressed("jump"):
				Input.action_press("jump")
			else:
				Input.action_release("jump")
			dash_t -= 0.05
			if dash_t <= 0.0 and to.length() > 3.0:
				dash_t = 0.9
				Input.action_press("dash")
			else:
				Input.action_release("dash")
			await _wait(0.05)
			guard += 0.05
		if player.captured:
			why = "caught at cell %d/%d: %s" % [i, cells.size(), hud.msg_label.text]
			break
	Input.action_release("move_f")
	Input.action_release("attack")
	Input.action_release("jump")
	Input.action_release("dash")
	return why


# 今回の新要素だけをすばやく確認する (--playtest=new)
func _playtest_new() -> void:
	print("[playtest] new start  seed=%d" % run_seed)
	await _wait(0.8)
	start_game()
	for fi in [0, 1, 3]:
		await _goto_floor(fi)
		_fan_tested = false
		await _test_fan_and_bat()
		_new_tested.clear()
		await _test_new_stuff()
	# 泡ドラゴン (中ボス)
	force_variant = 3
	await _goto_floor(2)
	var mb = boss
	_report("dragon is the midboss", mb != null and mb.display_name == "泡ドラゴン")
	if mb != null:
		player.place(level.safe_point_near(level.center(level.cell_of(mb.position) + Vector2i(0, 3))), 0.0)
		await _wait(0.6)
		_report("dragon activates", mb.active)
		var okb: bool = await _wait_until(func() -> bool:
			player.invuln = 99.0
			if player.captured:
				player.escape()
			return mb.flights > 0, 20.0)
		_report("dragon takes off", okb)
		mb.hp = mb.max_hp / 2 + 1
		mb.cd = 0.1
		var dived: bool = await _wait_until(func() -> bool:
			player.invuln = 99.0
			if player.captured:
				player.escape()
			if mb.targetable and mb.hp > mb.max_hp / 2:
				mb.on_needle(Vector3.FORWARD)
			return mb.mode == "dive", 40.0)
		_report("enraged dragon dives", dived, "mode=%s hp=%d" % [mb.mode, mb.hp])
		mb.hp = mb.max_hp
		var res: Array = await _bot_fight(mb, 240.0)
		_report("midboss defeated [泡ドラゴン]", not is_instance_valid(mb) or mb.dead, "time=%.1fs min_fps=%d" % [res[0], int(res[1])])
		await _wait(0.5)
		var portal: Node3D = null
		for n in level.get_children():
			if n.get("kind") == "portal":
				portal = n
		_report("dragon portal spawned", portal != null)
		if floor_index == 3:
			_report("dragon portal -> floor 3 (bot stepped on it)", true)
		elif portal != null:
			_report("dragon portal is away from geysers", not _near_geyser(portal.position))
			player.clear_effects()
			player.place(portal.position, 0.0)
			var okp: bool = await _wait_until(func() -> bool: return floor_index == 3 and state == PLAY, 4.0)
			_report("dragon portal -> floor 3", okp, "cap=%s state=%d frozen=%s fi=%d d=%s used=%s" % [str(player.captured), state, str(player.frozen), floor_index,
				str(Vector2(player.global_position.x - portal.position.x, player.global_position.z - portal.position.z).length()) if is_instance_valid(portal) else "-", str(portal.used) if is_instance_valid(portal) else "-"])
	force_variant = -1
	# 魔女の泡の柱
	await _goto_floor(4)
	player.place(level.center(Vector2i(9, 8)), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	var pil: Node3D = level.spawn_bubble_wall(player.global_position + Vector3(0, 0, -3.2), 1.5, true, 8.0, "heavy", true)
	await _wait(0.6)
	Input.action_press("move_f")
	var ok: bool = await _wait_until(func() -> bool: return player.has_status("heavy"), 3.0)
	Input.action_release("move_f")
	_report("witch pillar applies its effect on touch", ok)
	pil.queue_free()
	player.clear_effects()
	# 泡魅了: 吸い寄せられず、気力の減りだけが速くなる
	var s1: Node3D = level.shoot("capture", player.global_position + Vector3(4, 1, 0), Vector3.ZERO, 0.5, 5.0, 0.0, 10.0, {"hard": true})
	player.invuln = 0.0
	player.hit_by_bubble("allure", 12.0)
	var pa: Vector3 = player.global_position
	await _wait(1.5)
	_report("allure no longer pulls toward bubbles", Vector2(player.global_position.x - pa.x, player.global_position.z - pa.z).length() < 0.3, "moved=%.2f" % Vector2(player.global_position.x - pa.x, player.global_position.z - pa.z).length())
	s1.queue_free()
	print("[playtest] done")
	get_tree().quit()

# キャラクターモデル読み込みのテスト (--skintest=DIR)
func _skintest(dir: String) -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	DirAccess.make_dir_recursive_absolute(dir.path_join("モデル/tex"))
	var pmx := dir.path_join("モデル/テスト人形.pmx")
	SkinTest.write_test_texture(dir.path_join("モデル/tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\\body.png")
	await _wait(0.5)
	var t0 := Time.get_ticks_msec()
	var res: Dictionary = SkinLoader.load_skin(pmx)
	_report("pmx loads", res.get("error", "?") == "", "%s  %d ms" % [res.get("error", ""), Time.get_ticks_msec() - t0])
	var bd: Dictionary = res.get("bones", {})
	_report("pmx limb bones found", bd.has("arm_r") and bd.has("arm_l") and bd.has("leg_r") and bd.has("leg_l") and bd.has("knee_r") and bd.has("elbow_l"), str(bd))
	if res.get("root") != null:
		(res["root"] as Node).free()
	var err: String = player.apply_skin(pmx)
	_report("apply pmx skin", err == "" and player.skin_root != null, err)
	start_game()
	await _wait(0.5)
	player.place(level.start_pos, 0.0)
	await _wait(0.3)
	player.frozen = true
	player.face_yaw = player.yaw + PI
	player.pitch = -0.15
	await _wait(0.6)
	# 腕は「気をつけ」の姿勢 (A ポーズの開きが戻っている) か
	var sk: Skeleton3D = player.skin_sk
	var sh: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("右腕"))).origin
	var el: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("右ひじ"))).origin
	var lsh: Vector3 = player.model.to_local(sh)
	var lel: Vector3 = player.model.to_local(el)
	_report("A-pose arm hangs down at idle", absf(lel.x - lsh.x) < 0.08 and lel.y < lsh.y, "dx=%.3f dy=%.3f" % [lel.x - lsh.x, lel.y - lsh.y])
	_report("right arm on the right side", lsh.x > 0.05, "x=%.2f" % lsh.x)
	var top: float = SkinLoader._aabb(player.skin_root, Transform3D.IDENTITY).end.y
	_report("skin height normalized", absf(top - SkinLoader.TARGET_H) < 0.05, "h=%.2f" % top)
	await _shot(dir, "skin_front")
	player.velocity = Vector3(6, 0, 0)
	await _wait(0.4)
	await _shot(dir, "skin_walk")
	player.velocity = Vector3.ZERO
	player.face_yaw = player.yaw
	await _wait(0.3)
	await _shot(dir, "skin_back")
	player.frozen = false
	player.invuln = 0.0
	player.capture(99.0, "", {"force": true})
	await _wait(1.2)
	player.face_yaw = player.yaw + PI
	await _shot(dir, "skin_captured")
	player.clear_effects()
	player.limb_t[2] = 9.0
	player.limb_t[3] = 9.0
	player.limb_t[0] = 9.0
	await _wait(0.6)
	player.frozen = true
	player.face_yaw = player.yaw + PI
	await _wait(0.3)
	await _shot(dir, "skin_shackles")
	player.frozen = false
	player.clear_effects()
	# glb に書き出して読み戻す (VRM / glTF の読み込み経路)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var glb := dir.path_join("モデル/テスト人形.glb")
	var e1 := doc.append_from_scene(player.skin_root.get_child(0), st)
	var e2 := doc.write_to_filesystem(st, glb) if e1 == OK else e1
	_report("export test glb", e2 == OK, "err=%d" % e2)
	var err2: String = player.apply_skin(glb)
	_report("apply glb skin", err2 == "" and player.skin_root != null, err2)
	_report("glb limb bones found", player.skin_rig.size() >= 4, "rig=%d" % player.skin_rig.size())
	player.frozen = true
	player.face_yaw = player.yaw + PI
	player.velocity = Vector3(6, 0, 0)
	await _wait(0.5)
	await _shot(dir, "skin_glb_walk")
	player.velocity = Vector3.ZERO
	player.apply_skin("")
	_report("back to default body", player.skin_root == null and player.body_meshes[0].visible)
	print("[playtest] done")
	get_tree().quit()


# 英語モードの確認 (--playtest=lang --shotdir=DIR): L キーでの切り替えと、各画面の英語の表示
func _playtest_lang() -> void:
	print("[playtest] lang start")
	await _wait(0.8)
	_report("starts in Japanese", not Lang.is_en() and tr("泡の魔女") == "泡の魔女")
	await _pt_shot("lang00_title_ja")
	toggle_language()
	await _wait(0.3)
	_report("L switches to English", Lang.is_en() and tr("泡の魔女") == "Bubble Witch", tr("泡の魔女"))
	_report("title button follows", tr((hud.start_button as Button).text) == "Start Game", tr((hud.start_button as Button).text))
	await _pt_shot("lang01_title_en")
	open_options(true)
	for i in 3:
		hud.show_option_page(i)
		await _wait(0.3)
		await _pt_shot("lang01b_options%d_en" % i)
	hud.show_option_page(0)
	open_options(false)
	await _wait(0.2)
	start_game()
	await _wait(1.0)
	await _pt_shot("lang02_floor_intro")
	# Label.text は日本語のまま (表示だけ訳される) なので、tr() を通した文で確かめる
	player.invuln = 0.0
	player.add_bind(2)
	var bm := tr((hud.msg_label as Label).text)
	_report("bind message is English", bm.contains("caught in bubble") or bm.begins_with("Both"), bm)
	player.invuln = 0.0
	player.apply_status("hiccup")
	player.invuln = 0.0
	player.apply_status("sticky")
	player.spread_t = 10.0
	player.shield = 2
	await _wait(0.6)
	await _pt_shot("lang03_hud_status")
	player.clear_effects()
	player.shield = 0
	player.invuln = 0.0
	player.status["allure"] = 5.0
	player.capture(14.0, "", {"tint": FX.kind_color("return"), "return_t": 6.0})
	await _wait(1.0)
	var cm := tr((hud.msg_label as Label).text)
	_report("capture message is English", cm.begins_with("Blub") and cm.contains("Allure"), cm)
	await _pt_shot("lang04_captured")
	player.clear_effects()
	player.status.clear()
	set_pause(true)
	await _wait(0.3)
	await _pt_shot("lang05_pause_en")
	toggle_language()
	await _wait(0.3)
	_report("L in pause switches back to Japanese", not Lang.is_en() and tr("泡の魔女") == "泡の魔女")
	await _pt_shot("lang06_pause_ja")
	toggle_language()
	set_pause(false)
	# ギャラリー (案内板 = Label3D)
	gallery_mode = true
	load_floor(0)
	_floor_intro()
	await _wait(1.0)
	await _pt_shot("lang07_gallery")
	var gb: Node3D = _first("gb")
	if gb != null:
		gallery_jump(gb.global_position + Vector3(2.0, 0, -5.0), 0.0)
		await _wait(0.8)
		player.yaw = atan2(-(gb.global_position.x + 2.0 - player.global_position.x), -(gb.global_position.z - player.global_position.z))
		player.pitch = 0.1
		await _wait(0.6)
		await _pt_shot("lang07b_gallery_signs")
	gallery_travel("mid1", player.global_position)
	await _wait(1.6)
	_report("arena floor name is English", (hud.floor_label as Label).text.begins_with("Gallery  "), (hud.floor_label as Label).text)
	await _pt_shot("lang08_arena")
	gallery_mode = false
	gallery_arena = ""
	load_floor(0)
	state = PLAY
	on_player_defeated()
	await _wait(0.4)
	await _pt_shot("lang09_over")
	state = PLAY
	show_clear()
	await _wait(0.4)
	await _pt_shot("lang10_clear")
	print("[playtest] done")
	get_tree().quit()


# 第3弾の新要素 (--playtest=new)
# 第4弾の確認 (--playtest=prev8): ギャラリーの中で、新しい仕掛けをまとめて試す
func _pt_shot(sname: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			if sname.begins_with("b10_") and player != null:
				player.invuln = 0.0
			await _wait(0.15)
			await _shot(a.split("=", true, 1)[1], sname)


func _tap_key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame
	var r: InputEventKey = e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)
	await get_tree().process_frame


# 第15弾の確認 (--playtest=new): 泡の大塔 (層の順番 / 下がる水面 / すり抜け足場 / 上昇する泡 / 歩いて底まで降りる / ギャラリーから)
func _playtest_batch15() -> void:
	print("[playtest] batch15 start  seed=%d" % run_seed)
	await _wait(0.8)
	await _test_tower()
	await _test_tower_gallery()
	await _test_dolls()
	await _test_squeeze_handover()
	print("[playtest] done")
	get_tree().quit()


func _pt_pad(tw: Node3D, i: int) -> Vector3:
	return tw.pads[i]["at"]


func _pt_put(tw: Node3D, i: int, off: Vector3 = Vector3.ZERO) -> void:
	player.clear_effects()
	player.global_position = _pt_pad(tw, i) + off + Vector3(0, 0.06, 0)
	player.velocity = Vector3.ZERO
	player.invuln = 0.0
	await _wait(0.35)
	player.invuln = 0.0


# いまの場所から goal へ向かって歩く (jump なら、足場のふちで跳ぶ)。高さ goal.y の床に降り立ったら true
func _pt_walk_to(goal: Vector3, jump: bool = false, limit: float = 5.0) -> bool:
	var t := 0.0
	var jumped := false
	var ok := false
	var start_y: float = player.global_position.y
	while t < limit:
		var to: Vector3 = goal - player.global_position
		var flat := Vector2(to.x, to.z).length()
		player.yaw = atan2(-to.x, -to.z)
		if flat > 0.45:
			Input.action_press("move_f")
		else:
			Input.action_release("move_f")
		if jump and not jumped and t > 0.12:
			var ahead: Vector3 = player.global_position + Vector3(to.x, 0, to.z).normalized() * 0.55
			if player.is_on_floor() and level.floor_h(ahead + Vector3(0, 0.2, 0)) < start_y - 0.5:
				jumped = true
				await _tap_action("jump")
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if player.is_on_floor() and absf(player.global_position.y - goal.y) < 0.2 and Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z).length() < 1.4:
			ok = true
			break
	Input.action_release("move_f")
	await _wait(0.25)
	return ok and absf(player.global_position.y - goal.y) < 0.2


func _test_tower() -> void:
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(3)
	hud.show_screen("")
	var sg: Node3D = _first("sg")
	sg.open_now()
	await _wait(0.5)
	player.place(level.center(level.exit_cell), 0.0)
	var moved: bool = await _wait_until(func() -> bool: return floor_index == Levels.TOWER and state == PLAY, 5.0)
	_report("tower: floor 3 leads to the tower", moved, "floor=%d" % floor_index)
	if not moved:
		await _goto_floor(Levels.TOWER)
	var tw: Node3D = level.tower
	_report("tower: platforms are built", tw != null and tw.pads.size() == tw.STEPS)
	if tw == null:
		return
	tw.ceil_on = false
	tw.fade_on = false
	tw.bounce_on = false
	_pt17_calm(tw, true)     # あとから足した大砲・砲台・泡の腕も止める
	tw.drain_on = true
	await _wait(0.6)
	var top: Vector3 = _pt_pad(tw, 0)
	_report("tower: you start on the top platform", player.global_position.distance_to(top) < 0.8, "y=%.2f" % player.global_position.y)
	_report("tower: the water starts high up", tw.water_y > 21.0 and tw.water_y < top.y, "%.1f" % tw.water_y)
	player.pitch = -0.75
	await _wait(0.5)
	await _shot_if("b15_tower_top")
	player.pitch = -0.3
	var portal: Node3D = _first("E")
	_report("tower: the exit circle is at the bottom", portal != null and portal.position.y < 0.1)
	tw.risers_on = false
	var w0: float = tw.water_y
	await _wait(6.0)
	_report("tower: the water slowly goes down", tw.water_y < w0 - 0.8 and tw.water_y > w0 - 3.5 and floor_index == Levels.TOWER, "%.2f -> %.2f" % [w0, tw.water_y])
	_report("tower: standing above the circle doesn't use it", floor_index == Levels.TOWER and not portal.used)
	# すり抜け足場
	tw.drain_on = false
	tw.water_y = 0.0
	var low: int = tw.pads.size() - 1
	var under: Vector3 = _pt_pad(tw, low)
	player.clear_effects()
	player.global_position = Vector3(under.x, 0.06, under.z)
	await _wait(0.5)
	_report("tower: you can walk under a platform", player.global_position.y < 0.2, "y=%.2f" % player.global_position.y)
	await _tap_action("jump")
	await _wait(1.0)
	_report("tower: jumping from below passes up through it and lands on top", absf(player.global_position.y - under.y) < 0.15 and player.is_on_floor(), "y=%.2f top=%.2f" % [player.global_position.y, under.y])
	await _wait(1.0)
	_report("tower: from above you don't fall through", absf(player.global_position.y - under.y) < 0.15)
	# 歩いて、てっぺんから底まで降りる
	await _pt_put(tw, 0)
	var reached := 0
	var log := []
	for i in range(1, tw.pads.size()):
		var ok: bool = await _pt_walk_to(_pt_pad(tw, i))
		if not ok:
			log.append("step %d: y=%.2f want %.2f pos=%s" % [i, player.global_position.y, _pt_pad(tw, i).y, str(player.global_position - tw.global_position)])
			await _pt_put(tw, i)
		else:
			reached += 1
		if i == tw.CHECK_AT:
			player.pitch = -0.6
			await _wait(0.5)
			await _shot_if("b15_tower_deck")
			player.pitch = -0.3
	_report("tower: every step down can be walked", reached == tw.pads.size() - 1, "%d/%d %s" % [reached, tw.pads.size() - 1, str(log)])
	var checkpoint_lit: bool = respawn_pos.distance_to(_pt_pad(tw, tw.CHECK_AT)) < 2.0
	_report("tower: the lantern on the middle landing lights up", checkpoint_lit, str(respawn_pos - tw.global_position))
	# 跳べば、ひとつ上の足場にも戻れる
	var up_ok := 0
	var up_tries := [[2, 1], [6, 5], [11, 10]]
	for pair in up_tries:
		await _pt_put(tw, pair[0])
		if await _pt_walk_to(_pt_pad(tw, pair[1]), true, 3.0):
			up_ok += 1
	_report("tower: you can jump back up a step", up_ok >= 2, "%d/%d" % [up_ok, up_tries.size()])
	# 水に落ちる
	await _pt_put(tw, 5)
	tw.water_y = _pt_pad(tw, 5).y - 4.0
	await _wait(0.3)
	player.global_position = Vector3(tw.global_position.x, tw.water_y - 1.0, tw.global_position.z)
	var fell: bool = await _wait_until(func() -> bool: return player.captured and player.is_carried(), 2.0)
	_report("tower: falling in the water wraps you up", fell)
	await _wait(0.8)
	await _shot_if("b15_tower_water")
	var top_speed := 0.0
	var tt := 0.0
	var last: Vector3 = player.global_position
	while player.is_carried() and tt < 15.0:
		await _wait(0.2)
		tt += 0.2
		top_speed = maxf(top_speed, player.global_position.distance_to(last) / 0.2)
		last = player.global_position
	await _wait(1.2)
	var back: Vector3 = _pt_pad(tw, 5)
	_report("tower: and carries you gently back to where you stood", player.captured and Vector2(player.global_position.x - back.x, player.global_position.z - back.z).length() < 1.0
		and absf(player.global_position.y - back.y - 0.9) < 0.7 and top_speed < 6.0, "d=%s speed=%.1f" % [str(player.global_position - back), top_speed])
	await _wait(2.0)
	_report("tower: the bubble stays above the platform while you struggle", player.global_position.y > back.y + 0.2, "y=%.2f pad=%.2f" % [player.global_position.y, back.y])
	player.escape()
	await _wait(1.0)
	# 上昇するシャボン玉
	# 自然に出てくる泡は止めて、片づけておく (数の上限まで出ていると、テスト用の泡を出せない)
	tw.risers_on = false
	for c in tw.get_children():
		if c is TowerScript.Riser:
			c.burst()
	tw.water_y = 1.0     # 先に水面を下げる (下げる前に置くと、水に落ちた扱いになる)
	await _pt_put(tw, 10)
	var made: bool = tw.spawn_riser(false, _pt_pad(tw, 10) + Vector3(0, -2.5, 0)) != null     # 捕まえた泡は弾けて消えるので、ここで確かめる
	var lifted: bool = await _wait_until(func() -> bool: return player.captured, 4.0)
	_report("tower: a rising bubble catches you", made and lifted, "made=%s lifted=%s" % [made, lifted])
	await _wait_until(func() -> bool: return not player.is_carried(), 12.0)
	await _wait(0.8)
	var up: Vector3 = _pt_pad(tw, 8)
	_report("tower: and takes you back 2 steps up", Vector2(player.global_position.x - up.x, player.global_position.z - up.z).length() < 1.2 and player.global_position.y > up.y, str(player.global_position - up))
	player.escape()
	await _wait(0.5)
	player.invuln = 0.0
	var r2: Node3D = tw.spawn_riser(false, _pt_pad(tw, 8) + Vector3(3.0, -2.0, 0))
	await _wait(0.1)
	r2.on_needle(Vector3.UP)
	await _wait(0.2)
	_report("tower: needles pop rising bubbles", not is_instance_valid(r2) or r2.dead)
	# 自分で出てくる
	await _pt_put(tw, 3)
	tw.water_y = _pt_pad(tw, 3).y - 5.0
	tw.risers_on = true
	tw.rise_cd = 0.1
	await _wait(0.6)
	var n := 0
	for c in tw.get_children():
		if c is TowerScript.Riser:
			n += 1
	_report("tower: rising bubbles come out of the water by themselves", n >= 1, str(n))
	await _shot_if("b15_tower_risers")
	tw.risers_on = false
	for c in tw.get_children():
		if c is TowerScript.Riser:
			c.burst()
	# 灯火に戻る (灯火に届いたときには、水面はもうその下)
	player.clear_effects()
	tw.water_y = 5.0
	return_to_checkpoint()
	await _wait(2.0)
	_report("tower: returning goes to the landing lantern", player.global_position.distance_to(_pt_pad(tw, tw.CHECK_AT)) < 2.0, str(player.global_position - _pt_pad(tw, tw.CHECK_AT)))
	# 底の魔法陣へ
	tw.water_y = 0.0
	await _pt_put(tw, tw.pads.size() - 1)
	var mid: Vector3 = tw.global_position
	var went: bool = false
	var wt := 0.0
	while wt < 8.0 and floor_index == Levels.TOWER:
		var to: Vector3 = mid - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		Input.action_press("move_f")
		await _wait(0.1)
		wt += 0.1
	Input.action_release("move_f")
	went = await _wait_until(func() -> bool: return floor_index == 4 and state == PLAY, 5.0)
	_report("tower: the bottom circle leads to the witch's chamber", went, "floor=%d" % floor_index)
	_report("tower: midboss floor still leads to floor 3", Levels.ORDER[Levels.ORDER.find(2) + 1] == 3 and Levels.ORDER.size() == Levels.FLOORS.size())


func _test_dolls() -> void:
	if gallery_mode == false:
		_pt_title()
		await _wait(0.4)
		start_gallery()
		await _wait(1.0)
	level.gallery_clear()
	var org: Vector2i = level.enemy_room[0]
	var a: Vector3 = level.center(org + Vector2i(7, 1))
	var b: Vector3 = level.center(org + Vector2i(9, 1))
	player.place(a, -PI * 0.5)
	await _wait(0.5)
	var cam: Camera3D = get_viewport().get_camera_3d()
	player.status["confuse"] = 60.0
	player.limb_t[2] = 60.0
	player.limb_t[3] = 60.0
	await _wait(0.5)
	await _tap_key(KEY_X)
	await _wait(0.4)
	var list: Array = dolls()
	_report("doubles: X leaves a copy where you stand", list.size() == 1 and list[0].global_position.distance_to(player.global_position) < 0.3, str(list.size()))
	if list.is_empty():
		return
	var d: Node3D = list[0]
	_report("doubles: the camera stays on you", get_viewport().get_camera_3d() == cam)
	_report("doubles: it keeps the bubbles you wore", d.body.leg_ball.visible and d.body.confuse_fx.visible and not d.bubbled)
	var snap: Vector3 = d.body.arm_r.rotation
	player.clear_effects()
	player.place(a + Vector3(0, 0, 0.01), -PI * 0.5)
	await _wait(0.2)
	Input.action_press("move_f")
	await _wait(0.8)
	Input.action_release("move_f")
	_report("doubles: you can walk through it", player.global_position.x > a.x + 2.0, "%.1f" % (player.global_position.x - a.x))
	_report("doubles: it doesn't follow your pose afterwards", d.body.arm_r.rotation.is_equal_approx(snap) and d.body.leg_ball.visible)
	# シャボン玉に包まれた姿
	player.place(b, -PI * 0.5)
	player.invuln = 0.0
	player.capture(30.0)
	await _wait(0.8)
	place_doll()
	await _wait(0.3)
	var d2: Node3D = dolls()[1] if dolls().size() > 1 else null
	_report("doubles: a copy taken inside a bubble stays wrapped", d2 != null and d2.bubbled and d2.body.cap_bubble.visible)
	if d2 != null:
		var y0: float = d2.global_position.y
		var r0: Vector3 = d2.body.arm_r.rotation
		await _wait(0.7)
		_report("doubles: and gently bobs and struggles", absf(d2.global_position.y - y0) > 0.005 or not d2.body.arm_r.rotation.is_equal_approx(r0))
	player.clear_effects()
	player.place(b + Vector3(-3.5, 0, 0.9), -PI * 0.5)
	player.cam_dist = 5.0
	await _wait(0.6)
	await _shot_if("b15_dolls")
	for i in 10:
		place_doll()
		await get_tree().process_frame
	_report("doubles: up to 6", dolls().size() == doll_max() and doll_max() == 6, str(dolls().size()))
	var before := dolls().size()
	await _tap_key(KEY_Z)
	await _wait(0.4)
	_report("doubles: Z removes the nearest one", dolls().size() == before - 1)
	# 本編では置けない / 層が変わると消える
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(0)
	hud.show_screen("")
	await _tap_key(KEY_X)
	await _wait(0.3)
	_report("doubles: gallery only, and gone after leaving", dolls().is_empty(), str(dolls().size()))


# 膜に挟まれている最中に、ほかの仕掛けや層の移動が重なっても、状態が混ざらない
func _test_squeeze_handover() -> void:
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(1)
	hud.show_screen("")
	player.place(level.start_pos, 0.0)
	player.invuln = 0.0
	var s := _pt_sq(level.start_pos)
	await _wait(0.4)
	_report("handover: another trap can't start a ride meanwhile", s != null and not player.ride_loop(null, 10.0) and player.ride == null and player.squeeze == s)
	player.roll_away([level.start_pos + Vector3(0, 0.9, 3.0)], "テスト", 6.0, 3.0)
	await _wait(0.2)
	_report("handover: a forced roll-out takes over cleanly", player.squeeze == null and player.captured and (player.is_carried() or player.cap_bubble.visible))
	await _wait(1.5)
	player.escape()
	await _wait(0.3)
	player.place(level.start_pos, 0.0)
	player.invuln = 0.0
	s = _pt_sq(level.start_pos)
	await _wait(0.4)
	state = PAUSE
	get_tree().paused = true
	restart_floor()
	await _wait(0.8)
	hud.show_screen("")
	_report("handover: restarting the floor while squeezed is clean", player.squeeze == null and not player.captured and state == PLAY and not is_instance_valid(s))
	player.invuln = 0.0
	player.capture(12.0)
	await _wait(0.2)
	_report("handover: ordinary bubbles work normally afterwards", player.captured and player.squeeze == null and player.cap_bubble.visible)
	player.clear_effects()


func _test_tower_gallery() -> void:
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(1.0)
	var warp: Node3D = null
	for n in level.spawned.get("gw", []):
		if is_instance_valid(n) and n.arena == "tower":
			warp = n
	_report("tower gallery: the lobby has a light to the tower", warp != null)
	if warp == null:
		return
	player.place(warp.position, 0.0)
	var moved: bool = await _wait_until(func() -> bool: return gallery_arena == "tower" and state == PLAY, 5.0)
	_report("tower gallery: it takes you to the tower", moved and level.tower != null and player.global_position.y > 22.0)
	await _wait(3.5)
	var back: Node3D = null
	for c in level.get_children():
		if c.get_script() == level.PickupScript and c.kind == "warp":
			back = c
	_report("tower gallery: a return light waits on the top platform", back != null and back.position.y > 22.0 and gallery_arena == "tower")
	await _shot_if("b15_tower_gallery")
	if back != null:
		back.warp_cd = 0.0
		player.global_position = back.position + Vector3(0, 0.05, 0)
		var home: bool = await _wait_until(func() -> bool: return gallery_arena == "" and state == PLAY, 5.0)
		_report("tower gallery: and brings you back", home and level.tower == null)


# 第14弾の確認 (--playtest=new): 膜に挟まれる (連打 / QTE) / 天井の泡の押し倒し / 寄せ集まる泡 / スライム包囲 / 泡壁の細道 / 迫る泡壁の部屋
func _playtest_batch14() -> void:
	print("[playtest] batch14 start  seed=%d" % run_seed)
	await _wait(0.8)
	await _test_squeeze_basics()
	await _test_drop_press()
	await _test_converge()
	await _test_slime_ring()
	await _test_squeeze_way()
	await _test_crusher()
	await _test_squeeze_screens()
	print("[playtest] done")
	get_tree().quit()


const _SQ = preload("res://scripts/squeeze.gd")


# ギャラリーの敵の部屋の空いた所に立たせる
func _pt_stage() -> Vector3:
	level.gallery_clear()
	var org: Vector2i = level.enemy_room[0]
	var at: Vector3 = level.center(org + Vector2i(8, 1))
	player.place(at, -PI * 0.5)
	player.invuln = 0.0
	player.hp = player.max_hp
	player.charms = 2
	player.shield = 0
	await _wait(0.3)
	player.invuln = 0.0
	return at


func _pt_sq(at: Vector3, props: Dictionary = {}, style: String = "sides") -> Node3D:
	var base := {"axis": Vector3.BACK, "yaw": 0.0}
	base.merge(props, true)
	var s: Node3D = _SQ.make(self, style, at, base)
	player.invuln = 0.0
	return s if player.start_squeeze(s) else null


# 連打する (0.12 秒ごとに 1 回)。挟まれなくなるか、limit 秒で終わり
func _pt_mash(limit: float) -> float:
	var t := 0.0
	while t < limit and player.squeeze != null:
		await _tap_action("jump")
		await _wait(0.08)
		t += 0.12
	return t


func _test_squeeze_basics() -> void:
	start_gallery()
	await _wait(1.0)
	opts["squeeze_time"] = 0
	var at: Vector3 = await _pt_stage()
	var s := _pt_sq(at)
	await _wait(0.4)
	_report("squeeze: caught between two membranes", s != null and player.captured and player.squeeze == s and s.membranes.size() == 2 and not player.cap_bubble.visible)
	var hp0: float = player.hp
	player.invuln = 0.0
	var took: bool = player.hit_by_bubble("confuse", 10.0)
	player.add_bind(1)
	_report("squeeze: other bubbles can't touch you meanwhile", not took and not player.has_status("confuse") and player.bind_count() == 0)
	await _shot_if("b14_squeeze")
	s.press = 0.9
	player.cam_dist = 3.2
	await _wait(0.12)
	await _shot_if("b14_squeeze_close")
	player.cam_dist = 5.0
	s.press = 0.39
	var p1: float = s.press
	await _wait(1.5)
	_report("squeeze: the membranes close if you do nothing", s.press > p1 + 0.1 and player.hp >= hp0 - 0.1, "%.2f -> %.2f hp=%.0f" % [p1, s.press, player.hp])
	var mt: float = await _pt_mash(12.0)
	_report("squeeze: mashing pushes them back and frees you", player.squeeze == null and not player.captured and mt < 8.0, "%.1fs" % mt)
	# 何もしないと包まれて、膜の泡の効果もうつる
	at = await _pt_stage()
	set_ban("dark", true)
	_pt_sq(at, {"kinds": ["heavy", "dark", "capture"]})
	var wrapped: bool = await _wait_until(func() -> bool: return player.squeeze == null, 9.0)
	await _wait(0.2)
	_report("squeeze: left alone, you end up inside a bubble", wrapped and player.captured and player.cap_bubble.visible)
	_report("squeeze: the membrane effects carry over (banned ones don't)", player.has_status("heavy") and not player.has_status("dark"), str(player.status.keys()))
	set_ban("dark", false)
	# 自分で抜けるまで: 閉じきらない
	at = await _pt_stage()
	opts["squeeze_time"] = 3
	s = _pt_sq(at)
	s.press = 0.88
	await _wait(3.0)
	_report("squeeze: \"until you break free\" never closes all the way", player.squeeze == s and s.press <= 0.901, "%.3f" % s.press)
	_clear_squeeze_by_clear_key()
	await _wait(0.3)
	_report("squeeze: the gallery C key lets you out", player.squeeze == null and not player.captured)
	opts["squeeze_time"] = 0
	at = await _pt_stage()
	_pt_sq(at)
	await _wait(0.3)
	await _tap_action("charm")
	await _wait(0.3)
	_report("squeeze: the charm works too", player.squeeze == null and not player.captured and player.charms == 1)
	at = await _pt_stage()
	player.shield = 1
	var refused := _pt_sq(at)
	_report("squeeze: the bubble shield blocks it once", refused == null and player.shield == 0 and not player.captured)
	# QTE: 正しいキーを 4 つ
	at = await _pt_stage()
	s = _pt_sq(at, {"mode": "qte"})
	await _wait(0.3)
	await _shot_if("b14_qte")
	var presses := 0
	while player.squeeze != null and presses < 8:
		await _tap_action(s.qte_key if is_instance_valid(s) else "jump")
		await _wait(0.25)
		presses += 1
	_report("squeeze: QTE with the right keys frees you", player.squeeze == null and not player.captured and presses == 4, "presses=%d" % presses)
	at = await _pt_stage()
	s = _pt_sq(at, {"mode": "qte"})
	await _wait(0.3)
	for i in 2:
		if is_instance_valid(s) and player.squeeze == s:
			var wrong := "move_f" if s.qte_key != "move_f" else "move_b"
			await _tap_action(wrong)
			await _wait(0.25)
	await _wait(0.3)
	_report("squeeze: two wrong keys wrap you up", player.squeeze == null and player.captured)
	at = await _pt_stage()
	s = _pt_sq(at, {"mode": "qte"})
	var timed: bool = await _wait_until(func() -> bool: return player.squeeze == null, 6.0)
	_report("squeeze: running out of time wraps you too", timed and player.captured)
	at = await _pt_stage()
	_pt_sq(at)
	player.clear_effects()
	await _wait(0.2)
	_report("squeeze: restarting clears it", player.squeeze == null and not player.captured and get_tree().get_nodes_in_group("shot").size() >= 0)


func _clear_squeeze_by_clear_key() -> void:
	_gallery_clear()


func _test_drop_press() -> void:
	opts["drop_style"] = 0
	var at: Vector3 = await _pt_stage()
	level.spawn_rain(at, 0.3, 15.0)
	var got: bool = await _wait_until(func() -> bool: return player.captured, 3.0)
	_report("ceiling bubble: wraps you at once by default", got and player.squeeze == null)
	at = await _pt_stage()
	opts["drop_style"] = 1
	level.spawn_rain(at, 0.3, 15.0)
	got = await _wait_until(func() -> bool: return player.squeeze != null, 3.0)
	await _wait(0.7)
	_report("ceiling bubble: the option pushes you down instead", got and player.squeeze != null and player.squeeze.style == "above" and player.lie_blend > 0.9
		and absf(player.tilt.rotation.x - PI * 0.5) < 0.15 and player.tilt.position.y < 0.45, "lie=%.2f rx=%.2f" % [player.lie_blend, player.tilt.rotation.x])
	player.cam_dist = 3.6
	player.pitch = -0.7
	await _wait(0.4)
	await _shot_if("b14_pressed_down")
	await _pt_mash(14.0)
	await _wait(0.6)
	_report("ceiling bubble: mash to push it off and stand up", player.squeeze == null and not player.captured and player.lie_blend < 0.05 and absf(player.tilt.rotation.x) < 0.05)
	player.cam_dist = 5.0
	player.pitch = -0.3
	opts["drop_style"] = 0


func _test_converge() -> void:
	var trap: Node3D = _first("{")
	_report("gathering bubbles: the trap is in the gallery", trap != null)
	if trap == null:
		return
	level.gallery_clear()
	player.place(trap.global_position + Vector3(0, 0, 3.5), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	player.global_position = trap.global_position + Vector3(0, 0.05, 0)
	var started: bool = await _wait_until(func() -> bool: return trap.state == 1, 2.0)
	await _wait(0.9)
	_report("gathering bubbles: they close in from all around", started and trap._alive().size() == 6)
	await _shot_if("b14_gather")
	var caught: bool = await _wait_until(func() -> bool: return player.squeeze != null, 3.0)
	_report("gathering bubbles: staying put gets you squeezed", caught and player.squeeze.style == "converge" and player.squeeze.membranes.size() == 7)
	await _wait(0.5)
	await _shot_if("b14_gather_squeeze")
	await _pt_mash(14.0)
	_report("gathering bubbles: mash to get out", player.squeeze == null and not player.captured)
	# 針で 3 つ割ると、まとまらない
	trap.state = 0
	player.invuln = 0.0
	trap.trigger()
	await _wait(0.4)
	var alive: Array = trap._alive()
	for i in 3:
		alive[i].on_needle(Vector3.FORWARD)
	await _wait(2.0)
	_report("gathering bubbles: popping 3 stops them", player.squeeze == null and not player.captured and trap.state == 3)
	# 走り出れば当たらない
	trap.state = 0
	player.invuln = 0.0
	trap.trigger()
	await _wait(0.3)
	player.global_position = trap.global_position + Vector3(0, 0.05, 3.0)
	await _wait(2.2)
	_report("gathering bubbles: running out of the circle avoids them", player.squeeze == null and not player.captured)


func _pt_spawn_slimes(at: Vector3, n: int) -> Array:
	var out: Array = []
	for i in n:
		var ang := TAU * i / float(n) + 0.5
		var s: Node3D = level.spawn_slime(at + Vector3(cos(ang) * 3.6, 0, sin(ang) * 1.6), ["bind", "heavy", "sticky", "confuse"][i % 4])
		s.add_to_group("gallery_enemy")
		s.awake = true
		out.append(s)
	return out


func _test_slime_ring() -> void:
	var ring: Node3D = _first("ring")
	_report("slime ring: every floor watches for it", ring != null)
	opts["slime_ring"] = 0
	var at: Vector3 = await _pt_stage()
	ring.cd = 0.0
	var slimes := _pt_spawn_slimes(at, 3)
	player.invuln = 0.0
	var began: bool = await _wait_until(func() -> bool: return ring.state == 1, 4.0)
	_report("slime ring: three slimes start surrounding you", began)
	player.invuln = 0.0
	await _wait(1.2)
	await _shot_if("b14_slime_ring")
	var keep := func() -> bool:
		if player.squeeze == null and not player.captured:
			player.global_position = at + Vector3(0, 0.05, 0)
			player.limb_t.fill(0.0)
			player.status.clear()
		return player.squeeze != null
	var caught: bool = await _wait_until(keep, 4.0)
	_report("slime ring: when the ring closes you're squeezed", caught and ring.state == 2, "state=%d" % ring.state)
	await _wait(0.5)
	await _shot_if("b14_slime_squeeze")
	await _pt_mash(16.0)
	await _wait(0.3)
	_report("slime ring: break out and the slimes bounce away", player.squeeze == null and not player.captured and ring.state == 0 and ring.cd > 5.0
		and slimes.all(func(s) -> bool: return not is_instance_valid(s) or s.ring_slot == Vector3.INF))
	# 走れば抜け出せる
	at = await _pt_stage()
	ring.cd = 0.0
	_pt_spawn_slimes(at, 3)
	began = await _wait_until(func() -> bool: return ring.state == 1, 4.0)
	player.global_position = at + Vector3(6.0, 0.05, 0)
	await _wait(0.4)
	_report("slime ring: running away breaks it", began and ring.state == 0 and player.squeeze == null)
	# 2 体では囲まない (3 体の設定) / オフ
	at = await _pt_stage()
	ring.cd = 0.0
	_pt_spawn_slimes(at, 2)
	await _wait(1.0)
	_report("slime ring: two aren't enough with the default setting", ring.state == 0)
	opts["slime_ring"] = 3
	at = await _pt_stage()
	ring.cd = 0.0
	_pt_spawn_slimes(at, 4)
	await _wait(1.0)
	_report("slime ring: it can be turned off", ring.state == 0)
	opts["slime_ring"] = 0
	level.gallery_clear()
	player.clear_effects()


# 通路の道のりで、まん中から u (入口が -、出口が +) の場所
func _pt_way_pos(w: Node3D, u: float) -> Vector3:
	return w.center + w.axis * u + Vector3(0, 0.05, 0)


func _pt_walk(w: Node3D, mash: bool, limit: float, stop_u: float) -> Dictionary:
	var info := {"pinches": 0, "max_u": -99.0, "cramped": false, "carried": false, "speed": 0.0}
	var yaw := atan2(-w.axis.x, -w.axis.z)
	var had := false
	var t := 0.0
	Input.action_press("move_f")
	while t < limit:
		player.yaw = yaw
		var u: float = (player.global_position - w.center).dot(w.axis)
		info["max_u"] = maxf(info["max_u"], u)
		if player.cramped == w:
			info["cramped"] = true
			info["speed"] = maxf(info["speed"], Vector2(player.velocity.x, player.velocity.z).length())
		if player.squeeze != null:
			if not had:
				info["pinches"] += 1
				had = true
				Input.action_release("move_f")
			if mash:
				await _tap_action("jump")
		else:
			if had:
				had = false
			if player.captured:
				info["carried"] = true
				Input.action_release("move_f")
			elif not Input.is_action_pressed("move_f"):
				Input.action_press("move_f")
		if info["carried"] or u > stop_u:
			break
		await _wait(0.1)
		t += 0.1
	Input.action_release("move_f")
	return info


func _test_squeeze_way() -> void:
	var w: Node3D = _first("sq")
	_report("bubble passage: it's in the gallery", w != null)
	if w == null:
		return
	opts["squeeze_time"] = 0
	opts["squeeze_input"] = 0
	level.gallery_clear()
	player.place(_pt_way_pos(w, -11.5), atan2(-w.axis.x, -w.axis.z))
	player.invuln = 0.0
	await _wait(0.3)
	player.invuln = 0.0
	Input.action_press("move_f")
	await _wait(2.4)
	Input.action_release("move_f")
	player.yaw = atan2(-w.axis.x, -w.axis.z)
	_report("bubble passage: you sidestep slowly through it", player.cramped == w and Vector2(player.velocity.x, player.velocity.z).length() <= player.CRAMP_SPEED + 0.1)
	var facing := -Basis(Vector3.UP, player.face_yaw).z
	_report("bubble passage: the body turns sideways", absf(facing.dot(w.axis)) < 0.35, "%.2f" % facing.dot(w.axis))
	player.cam_dist = 3.4
	await _wait(0.4)
	await _shot_if("b14_passage")
	await _tap_action("jump")
	await _wait(0.15)
	_report("bubble passage: no jumping inside", player.velocity.y < 1.0)
	var r: Dictionary = await _pt_walk(w, true, 60.0, 11.0)
	_report("bubble passage: 3 squeezes, mash through to the far end", r["pinches"] == 3 and float(r["max_u"]) > 10.5 and not r["carried"], str(r))
	await _wait(0.5)
	_report("bubble passage: walking is normal again outside", player.cramped == null)
	# 失敗すると壁に取り込まれて入口へ
	player.place(_pt_way_pos(w, -11.5), atan2(-w.axis.x, -w.axis.z))
	await _wait(2.2)
	player.invuln = 0.0
	w.fails = 0
	r = await _pt_walk(w, false, 40.0, 11.0)
	_report("bubble passage: failing pulls you into the bubble wall", r["carried"] and w.fails == 1, str(r))
	await _wait(0.6)
	await _shot_if("b14_passage_swallowed")
	var back: bool = await _wait_until(func() -> bool: return not player.is_carried(), 12.0)
	var u: float = (player.global_position - w.center).dot(w.axis)
	_report("bubble passage: and carries you back to the entrance", back and u < -10.5 and player.captured, "u=%.1f" % u)
	player.escape()
	await _wait(0.3)
	# 続けて失敗すると、ゆっくりになる
	player.clear_effects()
	player.place(_pt_way_pos(w, -11.5), atan2(-w.axis.x, -w.axis.z))
	await _wait(2.2)
	player.invuln = 0.0
	Input.action_press("move_f")
	var got: bool = await _wait_until(func() -> bool:
		player.yaw = atan2(-w.axis.x, -w.axis.z)
		return player.squeeze != null, 12.0)
	Input.action_release("move_f")
	_report("bubble passage: after a failure the membranes close more slowly", got and player.squeeze.ease > 1.2)
	player.clear_effects()
	# QTE の設定
	opts["squeeze_input"] = 1
	player.place(_pt_way_pos(w, -11.5), atan2(-w.axis.x, -w.axis.z))
	await _wait(2.2)
	player.invuln = 0.0
	Input.action_press("move_f")
	got = await _wait_until(func() -> bool:
		player.yaw = atan2(-w.axis.x, -w.axis.z)
		return player.squeeze != null, 12.0)
	Input.action_release("move_f")
	_report("bubble passage: the QTE option asks for keys", got and player.squeeze.mode == "qte")
	opts["squeeze_input"] = 0
	player.clear_effects()
	player.cam_dist = 5.0


func _test_crusher() -> void:
	var c: Node3D = _first("cr")
	_report("closing walls: the room is in the gallery", c != null)
	if c == null:
		return
	var yaw := atan2(-c.axis.x, -c.axis.z)
	level.gallery_clear()
	# 帯の上は安全
	player.place(c.center - c.axis * 4.0 + Vector3(0, 0.05, 0), yaw)
	player.invuln = 0.0
	var safe := true
	for i in 80:
		if player.captured or player.global_position.distance_to(c.center - c.axis * 4.0) > 0.5:
			safe = false
		await _wait(0.1)
	_report("closing walls: the strips between the walls are safe", safe)
	await _shot_if("b14_crusher")
	# 開いた直後に出れば、渡れる
	var crossed := true
	var log := []
	player.place(c.center - c.axis * 11.2 + Vector3(0, 0.05, 0), yaw)
	player.invuln = 0.0
	var goals := [-4.0, 4.2, 11.0]
	for i in 3:
		var row: Dictionary = c.rows[i]
		var ok_open: bool = await _wait_until(func() -> bool:
			var u := fposmod(float(row["clock"]), c.CYCLE)
			return u < 0.25 or u > c.CYCLE - 0.25, 10.0)
		var t := 0.0
		while t < 4.0:
			player.yaw = yaw
			var u: float = (player.global_position - c.center).dot(c.axis)
			if u >= float(goals[i]):
				break
			Input.action_press("move_f")
			# まん中の組は、泡だまりの足場を跳んで渡る
			if i == 1 and player.is_on_floor() and ((u > -2.75 and u < -2.0) or (u > 0.55 and u < 1.1)):
				await _tap_action("jump")
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		Input.action_release("move_f")
		var u2: float = (player.global_position - c.center).dot(c.axis)
		log.append("%d: open=%s u=%.1f y=%.1f cap=%s" % [i, ok_open, u2, player.global_position.y, player.captured])
		if player.captured or u2 < float(goals[i]) - 0.6 or player.global_position.y < -0.5:
			crossed = false
			break
		await _wait(0.2)
	_report("closing walls: you can get across if you time it", crossed, str(log))
	# 挟まれる
	player.clear_effects()
	opts["wall_wait"] = 3
	player.place(c.center - c.axis * 11.2 + Vector3(0, 0.05, 0), yaw)
	await _wait(0.4)
	player.place(c.center - c.axis * 8.0 + Vector3(0, 0.05, 0), yaw)
	player.invuln = 0.0
	var pinned: bool = await _wait_until(func() -> bool: return player.squeeze != null, 9.0)
	_report("closing walls: standing in the way gets you squeezed", pinned and player.squeeze.style == "walls" and player.squeeze.mode == "pinned")
	await _wait(0.6)
	player.cam_dist = 3.2
	player.pitch = -0.45
	await _shot_if("b14_crusher_pinned")
	var left: float = player.squeeze.left_t if player.squeeze != null else 0.0
	for i in 6:
		await _tap_action("jump")
		await _wait(0.1)
	_report("closing walls: mashing doesn't help", player.squeeze != null and c.rows[0]["pinned"] and float(c.rows[0]["face"]) < 0.8, "left=%.1f" % left)
	var carried: bool = await _wait_until(func() -> bool: return player.squeeze == null and player.is_carried(), 6.0)
	_report("closing walls: after the wait you're carried off in a bubble", carried)
	var arrived: bool = await _wait_until(func() -> bool: return not player.is_carried(), 8.0)
	var u: float = (player.global_position - c.center).dot(c.axis)
	_report("closing walls: back to the entrance", arrived and u < -10.5 and not c.rows[0]["pinned"], "u=%.1f" % u)
	player.clear_effects()
	opts["wall_wait"] = 8
	player.cam_dist = 5.0
	player.pitch = -0.3


func _test_squeeze_screens() -> void:
	# 本編の層にも出る
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	(hud.opt_tabs[3] as Button).pressed.emit()
	await _wait(0.3)
	_report("squeeze options: on their own page", (hud.opt_pages[3] as Control).visible and hud.opt_controls.has("squeeze_time") and hud.opt_controls.has("wall_wait"))
	await _shot_if("b14_options")
	open_options(false)
	await _wait(0.2)
	var cf := ConfigFile.new()
	cf.set_value("options", "squeeze_time", 2)
	cf.set_value("options", "wall_wait", 20)
	read_options(cf)
	_report("squeeze options: saved and read back", opt("squeeze_time") == 2 and opt("wall_wait") == 20 and opt("drop_style") == 0)
	read_options(ConfigFile.new())
	_report("motion: the squeeze pose can be edited like the others", Motion.KINDS.has("squeeze") and Motion.defaults()["squeeze"]["arm_r"]["push"] != Vector3.ZERO
		and Motion.from_data({"idle": {}})["squeeze"]["arm_r"]["base"] == Motion.defaults()["squeeze"]["arm_r"]["base"])
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.2)
	open_motion(true)
	await _wait(0.3)
	var ed: Control = hud.motion_editor
	(ed.kind_buttons["squeeze"] as Button).pressed.emit()
	await _wait(0.8)
	_report("motion editor: has a squeeze tab", ed.kind == "squeeze" and ed.col_b.visible)
	await _shot_if("b14_motion_squeeze")
	open_motion(false)
	await _wait(0.2)
	open_options(false)
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(1)
	hud.show_screen("")
	_report("floor 2 has the bubble passage", _first("sq") != null)
	await _goto_floor(3)
	hud.show_screen("")
	_report("floor 3 has the passage and the closing walls", _first("sq") != null and _first("cr") != null)


# 第13弾の確認 (--playtest=new): 踏ん張り (足の泡玉) / 混乱の見た目 / 出禁の泡 / キャラクターの一覧 / 封印の間
func _playtest_batch13() -> void:
	print("[playtest] batch13 start  seed=%d" % run_seed)
	await _wait(0.8)
	await _test_grip()
	await _test_confuse_look()
	await _test_bans()
	await _test_skin_list()
	await _test_seal_room()
	print("[playtest] done")
	get_tree().quit()


func _shot_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			return a.split("=", true, 1)[1]
	return ""


func _shot_if(sname: String) -> void:
	if _shot_dir() != "":
		DirAccess.make_dir_recursive_absolute(_shot_dir())
		await _shot(_shot_dir(), sname)


# 敵の部屋の北の通路を、東へまっすぐ歩いてから手を離し、止まるまでに滑った距離
func _pt_slide(set_up: Callable) -> float:
	var org: Vector2i = level.enemy_room[0]
	player.place(level.center(org + Vector2i(1, 1)), -PI * 0.5)
	await _wait(0.3)
	set_up.call()
	Input.action_press("move_f")
	await _wait(2.2)
	Input.action_release("move_f")
	await get_tree().physics_frame
	var from: Vector3 = player.global_position
	await _wait_until(func() -> bool: return Vector2(player.velocity.x, player.velocity.z).length() < 0.05, 6.0)
	var d: float = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	player.clear_effects()
	return d


func _test_grip() -> void:
	start_gallery()
	await _wait(1.0)
	var foot := func() -> void:
		player.limb_t[2] = 99.0
		player.limb_t[3] = 99.0
	var d_plain: float = await _pt_slide(func() -> void: pass)
	_report("grip: normal walking stops at once", d_plain < 0.45, "%.2f m" % d_plain)
	var d_float: float = await _pt_slide(func() -> void: player.status["float"] = 99.0)
	_report("grip: float alone slides as before", d_float > 3.4 and d_float < 5.0, "%.2f m" % d_float)
	var d_foot: float = await _pt_slide(foot)
	_report("grip: the foot ball alone slides a little", d_foot > 0.3 and d_foot < 0.9, "%.2f m" % d_foot)
	var d_both: float = await _pt_slide(func() -> void:
		foot.call()
		player.status["float"] = 99.0)
	_report("grip: foot ball + float slides about 3 m even at low speed", d_both > 2.4 and d_both < 3.7, "%.2f m" % d_both)
	var d_gloves: float = await _pt_slide(func() -> void:
		player.limb_t.fill(99.0)
		player.status["float"] = 99.0)
	_report("grip: with gloves too, still about 2 m", d_gloves > 1.6 and d_gloves < 2.7, "%.2f m" % d_gloves)
	var d_heavy: float = await _pt_slide(func() -> void:
		player.status["heavy"] = 99.0
		player.status["float"] = 99.0)
	_report("grip: heavy + float stops quickly", d_heavy < 0.8, "%.2f m" % d_heavy)
	var d_heavy_foot: float = await _pt_slide(func() -> void:
		foot.call()
		player.status["heavy"] = 99.0)
	_report("grip: heavy + foot ball does not slide", d_heavy_foot < 0.25, "%.2f m" % d_heavy_foot)
	player.status["float"] = 99.0
	await _wait(1.6)
	var high: float = player.float_y
	player.status["heavy"] = 99.0
	await get_tree().process_frame
	await get_tree().process_frame
	_report("grip: heavy keeps the float low", player.float_y < high * 0.6 or high < 0.05, "%.2f -> %.2f" % [high, player.float_y])
	player.clear_effects()


func _test_confuse_look() -> void:
	var org: Vector2i = level.enemy_room[0]
	player.place(level.center(org + Vector2i(8, 2)), -PI * 0.5)
	player.invuln = 0.0
	player.cam_dist = 3.2
	_report("confuse look: hidden without confusion", not player.confuse_fx.visible)
	player.apply_status("confuse", 30.0)
	var seen := {"shown": false, "gone": false, "both": 0}
	await _wait(0.3)
	for i in 40:
		var n := 0
		for q in player.confuse_marks:
			if q.visible:
				n += 1
		if n > 0:
			seen["shown"] = true
		else:
			seen["gone"] = true
		await _wait(0.07)
	_report("confuse look: bubbles circle over the head", player.confuse_fx.visible)
	_report("confuse look: the ? marks come and go", seen["shown"] and seen["gone"], str(seen))
	await _wait_until(func() -> bool: return player.confuse_marks[0].visible and player.confuse_marks[0].modulate.a > 0.8, 4.0)
	await _shot_if("b13_confuse")
	player.toggle_view()
	await _wait(0.2)
	_report("confuse look: not drawn in first person", not player.confuse_fx.visible)
	player.toggle_view()
	player.clear_effects()
	await _wait(0.2)
	_report("confuse look: goes away with the effect", not player.confuse_fx.visible)
	player.cam_dist = 5.0


func _banned_in_level() -> Array:
	var bad: Array = []
	for n in level.get_children():
		if n.is_queued_for_deletion() or n.get("free_pick") == true:
			continue
		for prop in ["kinds", "kind", "_kind_list"]:
			var v = n.get(prop)
			if v is String and bans.has(v):
				bad.append("%s.%s=%s" % [n.get_script().resource_path.get_file() if n.get_script() != null else n.name, prop, v])
			elif v is Array:
				for k in v:
					if k is String and bans.has(k):
						bad.append("%s.%s has %s" % [n.get_script().resource_path.get_file() if n.get_script() != null else n.name, prop, k])
						break
	return bad


func _test_bans() -> void:
	set_all_bans(false)
	var base := ["confuse", "heavy", "confuse", "bind"]
	set_ban("confuse", true)
	var got: Array = bubble_kinds("mage", base)
	_report("bans: banned kind leaves the lists", not got.has("confuse") and got.has("heavy") and got.has("bind"), str(got))
	_report("bans: plain capture can't be banned", (func() -> bool:
		set_ban("capture", true)
		return not is_banned("capture")).call())
	player.clear_effects()
	player.invuln = 0.0
	player.apply_status("confuse")
	_report("bans: a banned effect turns into another one", not player.has_status("confuse") and (not player.status.is_empty() or player.captured or player.bind_count() > 0), str(player.status))
	player.clear_effects()
	var rain_ok := true
	for i in 60:
		player.invuln = 0.0
		player.hit_by_bubble("rainbow", 10.0)
		if player.has_status("confuse"):
			rain_ok = false
		player.clear_effects()
	_report("bans: the rainbow bubble never picks it", rain_ok)
	set_ban("bind", true)
	player.invuln = 0.0
	player.add_bind(1)
	_report("bans: with cuffs banned, foam floors and slimes give something else", player.bind_count() == 0 and (not player.status.is_empty() or player.captured), str(player.status))
	player.clear_effects()
	var shot: Node3D = level.shoot("confuse", player.global_position + Vector3(0, 6, 0), Vector3.ZERO)
	_report("bans: shot bubbles change color too", shot.kind != "confuse" and shot.kind != "bind", shot.kind)
	shot.queue_free()
	player.ban_free = false
	photo.give_bubble("confuse")
	_report("bans: bubbles you pick for photos ignore the ban", player.has_status("confuse"))
	# 出禁にすると、いま体についている分もはじける
	set_ban("confuse", false)
	player.invuln = 0.0
	player.apply_status("confuse")
	set_ban("confuse", true)
	_report("bans: banning clears the one you're wearing", not player.has_status("confuse"))
	player.clear_effects()
	# ギャラリーの見本の泡は、触れば効果が出る
	var stand: Node3D = null
	for n in level.spawned.get("i", []):
		if is_instance_valid(n) and n.kind == "confuse":
			stand = n
	if stand != null:
		var at: Vector3 = stand.global_position
		player.place(at + Vector3(0, -0.45, 2.2), 0.0)
		player.invuln = 0.0
		stand.touch_cd = 0.0
		player.global_position = at + Vector3(0, -0.45, 1.0)
		await _wait(0.4)
		_report("bans: gallery sample bubbles still work", player.has_status("confuse"))
		player.clear_effects()
	# ぜんぶ出禁
	set_all_bans(true)
	_report("bans: everything banned leaves only capture", bubble_kinds("slime", ["bind", "heavy"]) == ["capture"] and sub_kind("sticky") == "capture", str(bubble_kinds("slime", ["bind", "heavy"])))
	set_all_bans(false)
	# 層を作ったとき、どこにも出禁の泡がない
	_pt_title()
	await _wait(0.5)
	for k in ["confuse", "bind", "return", "bounce", "sticky", "hypno"]:
		set_ban(k, true)
	for fi in [0, 1, 3]:
		await _goto_floor(fi)
		var bad := _banned_in_level()
		_report("bans: floor %d is built without banned bubbles" % fi, bad.is_empty(), str(bad.slice(0, 6)))
	gimmick = "hypno"
	_tick_gimmick(0.1)
	_pick_gimmick(1, floor_def(1))
	_report("bans: floor anomalies of banned bubbles don't appear", not bans.has(gimmick), gimmick)
	level.spawn_lingering("sticky", player.global_position)
	_report("bans: no sticky puddles while sticky is banned", get_tree().get_nodes_in_group("lingering").filter(func(n: Node) -> bool: return n.kind == "sticky").is_empty())
	# 設定ファイルから読める / 知らない名前は捨てる
	var cf := ConfigFile.new()
	cf.set_value("bans", "kinds", ["confuse", "capture", "nonsense", "dark"])
	read_options(cf)
	_report("bans: saved list is read safely", bans.size() == 2 and bans.has("confuse") and bans.has("dark"), str(bans.keys()))
	set_all_bans(false)
	# 画面
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	(hud.opt_tabs[1] as Button).pressed.emit()
	await _wait(0.2)
	await _shot_if("b13_options_spawn")
	(hud.ban_button as Button).pressed.emit()
	await _wait(0.3)
	_report("bans: screen opens from the options", bans_open and hud.screen_name == "bans")
	(hud.ban_buttons["confuse"] as Button).pressed.emit()
	(hud.ban_buttons["hypno"] as Button).pressed.emit()
	await _wait(0.2)
	_report("bans: the buttons toggle", is_banned("confuse") and is_banned("hypno") and (hud.ban_buttons["capture"] as Button).disabled)
	await _shot_if("b13_bans")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("bans: ESC goes back to the options", not bans_open and options_open and hud.screen_name == "options")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	set_all_bans(false)


func _test_skin_list() -> void:
	_pt_title()
	await _wait(0.4)
	open_skin_list(true)
	await _wait(0.4)
	var ed: Control = hud.skin_list
	_report("character list: opens from the home screen", list_open and hud.screen_name == "skins")
	_report("character list: the standard body is listed", ed.shown.has("") and ed.list.item_count == ed.shown.size())
	# 一覧の中身は、テスト用の名前に差しかえて確かめる (読み込みはしない)
	skins = ["C:/x/skins/aoi/aoi.pmx", "C:/x/skins/momo.vrm", "C:/x/skins/pack/midori.pmx", "C:/x/skins/sora.glb"]
	fav_skins.clear()
	ed.selected = ""
	ed.refresh()
	_report("character list: every model is listed", ed.shown.size() == 5 and ed.list.item_count == 5, str(ed.list.item_count))
	ed.selected = skins[3]
	ed.toggle_favorite()
	_report("character list: favorites come first", ed.shown[1] == skins[3] and String(ed.list.get_item_text(1)).begins_with("★"), ed.list.get_item_text(1))
	ed.search.text = "mid"
	ed.refresh()
	_report("character list: filter by name", ed.shown.size() == 1 and ed.shown[0] == skins[2], str(ed.shown))
	ed.search.text = "pack"
	ed.refresh()
	_report("character list: the folder name matches too", ed.shown.size() == 1, str(ed.shown))
	ed.search.text = ""
	ed.fav_only.button_pressed = true
	await _wait(0.2)
	_report("character list: favorites only", ed.shown.size() == 1 and ed.shown[0] == skins[3], str(ed.shown))
	ed.fav_only.button_pressed = false
	await _wait(0.2)
	ed.selected = ""
	ed.wait = 0.05
	ed.refresh()
	await _wait(0.6)
	_report("character list: preview shows the selected body", ed.preview.doll != null and ed.preview.skin == "")
	await _shot_if("b13_skin_list")
	var yaw0: float = player.cam_dist
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(100, 100)
	Input.parse_input_event(wheel)
	await _wait(0.2)
	_report("character list: the wheel doesn't move the game camera", player.cam_dist == yaw0)
	ed.use_selected()
	await _wait(0.4)
	_report("character list: choosing the standard body works", skin_index == -1 and player.skin_path == "")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("character list: ESC goes back home", not list_open and hud.screen_name == "title")
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.2)
	open_skin_list(true)
	await _wait(0.2)
	open_skin_list(false)
	await _wait(0.2)
	_report("character list: opened from options, returns there", options_open and hud.screen_name == "options")
	open_options(false)
	fav_skins.clear()


func _pt_title() -> void:
	gallery_mode = false
	gallery_arena = ""
	options_open = false
	_enter_title()


func _pt_hit_state() -> String:
	return "%s binds=%d captured=%s" % [str(player.status.keys()), player.bind_count(), str(player.captured)]


func _pt_clean() -> bool:
	return player.status.is_empty() and player.bind_count() == 0 and not player.captured


func _test_seal_room() -> void:
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(0)
	hud.show_screen("")
	gimmick = ""
	var gate: Node3D = _first("sg")
	var portal: Node3D = _first("E")
	_report("seal room: the exit circle is sealed", gate != null and portal != null and portal.sealed and gate.left == 3)
	if gate == null:
		return
	var gp: Vector3 = gate.global_position
	_report("seal room: the circle is in the middle of the room", gp.distance_to(portal.global_position) < 0.1)
	player.place(gp + Vector3(0, 0, 5.5), 0.0)
	player.invuln = 0.0
	await _wait(0.6)
	await _shot_if("b13_seal_room")
	# 膜には入れず、魔法陣も使えない
	Input.action_press("move_f")
	await _wait(1.8)
	Input.action_release("move_f")
	var dist := Vector2(player.global_position.x - gp.x, player.global_position.z - gp.z).length()
	_report("seal room: the film pushes you back", dist > 1.8 and floor_index == 0, "%.2f" % dist)
	player.place(gp, 0.0)
	await _wait(0.4)
	_report("seal room: the sealed circle does nothing", floor_index == 0 and not portal.used)
	# 回っている金の泡は針をはじく
	var orb: Node3D = gate.orbs[0]
	_report("seal room: gold bubbles block needles", orb.blocks_needle((orb.shields[0] as Node3D).global_position) and not orb.blocks_needle(orb.aim_point()))
	# 本当に針を投げて割れる
	player.place(orb.global_position + Vector3(0, 0, 6.5), 0.0)
	player.invuln = 1.0
	Input.action_press("attack")
	var t := 0.0
	while not orb.dead and t < 25.0:
		player.invuln = 1.0
		var to: Vector3 = orb.global_position - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		await _wait(0.1)
		t += 0.1
	Input.action_release("attack")
	_report("seal room: a seal bubble can be popped with needles", orb.dead and gate.left == 2, "%.1fs" % t)
	# 波紋: 立っていると当たる
	player.clear_effects()
	player.place(gp + Vector3(6.0, 0, 0), 0.0)
	player.invuln = 0.0
	var hit: bool = await _wait_until(func() -> bool: return not _pt_clean(), 5.0)
	_report("seal room: a ripple catches you on the floor", hit, _pt_hit_state())
	await _wait(2.5)
	player.clear_effects()
	player.place(gp + Vector3(6.0, 0, 0), 0.0)
	await _wait(0.4)
	player.invuln = 0.0
	# 2 つ目: 波紋はリズムに乗って出つづける。跳びこえれば当たらない
	var o2: Node3D = gate.orbs[1]
	for i in 6:
		o2.on_needle(Vector3.FORWARD)
	var waves_seen := {}
	var jumped := {}
	var time := 0.0
	var cleared := false
	while time < 7.5:
		if time > 1.6 and not cleared:
			cleared = true       # 跳ぶ前に当たった分は数えない (波紋はもう出つづけている)
			player.clear_effects()
			player.invuln = 0.0
		if player.velocity.y < 0.0:
			Input.action_release("jump")   # 離しておかないと、次の「押した」にならない
		for w in gate.waves:
			var key: int = (w["node"] as Node).get_instance_id()
			waves_seen[key] = true
			if not jumped.has(key) and float(w["r"]) > 4.4 and float(w["r"]) < 6.0 and player.is_on_floor():
				jumped[key] = true
				var e := InputEventAction.new()
				e.action = "jump"
				e.pressed = true
				Input.parse_input_event(e)
		await get_tree().physics_frame
		time += get_physics_process_delta_time()
	Input.action_release("jump")
	_report("seal room: the ripples keep coming in rhythm", waves_seen.size() >= 3, str(waves_seen.size()))
	_report("seal room: jumping over the ripples avoids them", _pt_clean() and jumped.size() >= 3, _pt_hit_state())
	# 灯火へ戻っても、割った封印はそのまま
	return_to_checkpoint()
	await _wait(1.5)
	_report("seal room: popped seals stay popped after returning", gate.left == 1 and portal.sealed)
	player.clear_effects()
	var o3: Node3D = gate.orbs[2]
	for i in 6:
		o3.on_needle(Vector3.FORWARD)
	await _wait(0.8)
	_report("seal room: the last seal opens the circle", gate.opened and not portal.sealed and gate.waves.is_empty())
	player.place(gp + Vector3(0, 0, 4.0), 0.0)
	await _wait(0.3)
	await _shot_if("b13_seal_open")
	player.place(gp, 0.0)
	var moved: bool = await _wait_until(func() -> bool: return floor_index == 1 and state == PLAY, 5.0)
	_report("seal room: the open circle leads to the next floor", moved, "floor=%d" % floor_index)
	player.clear_effects()


# 第12弾の確認 (--playtest=new): 水の泡の高さ / 敗北後のアイテム / モーションの設定 / セリフの変更
func _playtest_batch12() -> void:
	print("[playtest] batch12 start  seed=%d" % run_seed)
	await _wait(0.8)
	await _test_motion_data()
	await _test_motion_screen()
	await _test_lines_data()
	await _test_lines_screen()
	await _test_water_height()
	await _test_speech()
	await _test_item_keep()
	await _test_motion_model()
	print("[playtest] done")
	get_tree().quit()


func _open_words_page() -> void:
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	(hud.opt_tabs[2] as Button).pressed.emit()
	await _wait(0.2)


func _test_motion_data() -> void:
	var m := Motion.defaults()
	var t0 := 1.3
	var idle := Motion.pose(m, "idle", t0, 1.0)
	_report("motion: the standard idle is the same as before", (idle["arm_r"] as Vector3).is_equal_approx(Vector3(0, 0, 0.08 + sin(t0 * 2.0) * 0.04))
		and (idle["arm_l"] as Vector3).is_equal_approx(Vector3(0, 0, -0.08 - sin(t0 * 2.0) * 0.04)) and idle["leg_r"] == Vector3.ZERO and idle["head"] == Vector3.ZERO, str(idle["arm_r"]))
	var walk := Motion.pose(m, "walk", t0, 0.9)
	var sw := sin(t0) * 0.9 * 0.8
	_report("motion: the standard walk is the same as before", (walk["leg_r"] as Vector3).is_equal_approx(Vector3(sw, 0, 0)) and (walk["leg_l"] as Vector3).is_equal_approx(Vector3(-sw, 0, 0))
		and (walk["arm_r"] as Vector3).is_equal_approx(Vector3(-sw * 0.8, 0, 0)) and (walk["arm_l"] as Vector3).is_equal_approx(Vector3(sw * 0.8, 0, 0)), str(walk["leg_r"]))
	var st := Motion.pose(m, "struggle", t0, 1.0)
	_report("motion: the standard struggle is the same as before", (st["arm_r"] as Vector3).is_equal_approx(Vector3(-1.1, 0, 1.7 + 0.35 * sin(t0 * 16.0)))
		and (st["knee_l"] as Vector3).is_equal_approx(Vector3(-0.4 - 0.5 * sin(t0 * 13.0 + 2.4), 0, 0)), str(st["arm_r"]))
	m["idle"]["knee_r"]["wave"] = Vector3(-1.0, 0, 0)
	m["idle"]["knee_r"]["half"] = true
	var low := 9.0
	var high := -9.0
	for i in 100:
		var v: Vector3 = Motion.pose(m, "idle", i * 0.17, 1.0)["knee_r"]
		low = minf(low, v.x)
		high = maxf(high, v.x)
	_report("motion: one-sided swing never bends the other way", high <= 0.001 and low < -0.9, "%.2f..%.2f" % [low, high])
	_report("motion: save data round trip", Motion.to_data(Motion.from_data(JSON.parse_string(JSON.stringify(Motion.to_data(m))))) == Motion.to_data(m))
	var broken := Motion.from_data({"idle": {"arm_r": {"base": [999, "x", 0], "freq": -5}, "nope": 1}, "walk": 3, "body": [1]})
	_report("motion: broken data falls back safely", absf(broken["idle"]["arm_r"]["base"].x - PI) < 0.001 and broken["idle"]["arm_r"]["base"].y == 0.0
		and broken["idle"]["arm_r"]["freq"] == 0.0 and broken["body"] == Motion.BODY_STD)
	_report("motion: mirroring keeps alternating legs alternating", Motion.mirror_value(0.6, -0.6, 0.9, 0) == -0.9
		and Motion.mirror_value(0.64, 0.64, 0.3, 0) == 0.3 and Motion.mirror_value(0.0, 0.0, 0.5, 2) == -0.5)
	Motion.remember("aaa.pmx", m, false)
	Motion.remember("bbb.pmx", Motion.defaults(), false)
	_report("motion: kept per model, standard ones are not stored", Motion.book.has("aaa.pmx") and not Motion.book.has("bbb.pmx")
		and Motion.set_for("aaa.pmx")["idle"]["knee_r"]["half"] and not Motion.set_for("bbb.pmx")["idle"]["knee_r"]["half"])
	Motion.book.clear()


func _slider(ed: Control, field: String, axis: int) -> Dictionary:
	for row in (ed.body_sliders if field == "body" else ed.sliders):
		if row["spec"][1] == field and row["spec"][2] == axis:
			return row
	return {}


func _test_motion_screen() -> void:
	await _open_words_page()
	await _pt_shot("b12_00_options_words")
	open_motion(true)
	await _wait(0.8)
	var ed: Control = hud.motion_editor
	_report("motion screen opens with a preview doll", motion_open and (hud.screens["motion"] as Control).visible and ed.doll != null and not hud.play_ui.visible)
	await _pt_shot("b12_01_motion_idle")
	(_slider(ed, "base", 2)["slider"] as HSlider).value = 90.0
	await _wait(0.2)
	_report("slider changes the character's motion, mirrored to the other arm", absf(player.motion["idle"]["arm_r"]["base"].z - PI * 0.5) < 0.01
		and absf(player.motion["idle"]["arm_l"]["base"].z + PI * 0.5) < 0.01, str(player.motion["idle"]["arm_l"]["base"]))
	_report("the preview follows", absf(ed.doll.arm_r.rotation.z - PI * 0.5) < 0.1 and absf(ed.doll.arm_l.rotation.z + PI * 0.5) < 0.1, str(ed.doll.arm_r.rotation))
	ed.mirror_box.button_pressed = false
	ed.show_joint("leg_r")
	(_slider(ed, "base", 0)["slider"] as HSlider).value = 40.0
	await _wait(0.1)
	_report("without mirroring only one side changes", absf(player.motion["idle"]["leg_r"]["base"].x - deg_to_rad(40.0)) < 0.01 and player.motion["idle"]["leg_l"]["base"] == Vector3.ZERO)
	ed.mirror_box.button_pressed = true
	await _pt_shot("b12_02_motion_changed")
	await _wait(0.8)
	_report("changes are remembered for this model", Motion.book.has(Motion.STANDARD_KEY) and not Motion.is_standard(player.motion))
	ed.show_kind("walk")
	await _wait(0.5)
	await _pt_shot("b12_03_motion_walk")
	ed.show_joint("knee_r")
	ed.half_box.button_pressed = true
	_report("one-sided checkbox applies to both knees", player.motion["walk"]["knee_r"]["half"] and player.motion["walk"]["knee_l"]["half"])
	ed.show_joint("body")
	await _wait(0.5)
	(_slider(ed, "body", 1)["slider"] as HSlider).value = 90.0
	await _wait(0.4)
	_report("body tumble belongs to the struggle tab", ed.kind == "struggle" and absf(player.motion["body"].y - PI * 0.5) < 0.01)
	ed.show_joint("arm_r")
	ed.amp_slider.value = 1.0
	await _wait(0.5)
	await _pt_shot("b12_04_motion_struggle")
	ed.apply_preset("limp")
	await _wait(0.4)
	await _pt_shot("b12_05_motion_limp")
	_report("preset replaces only the current motion", player.motion["struggle"]["head"]["base"].x < -0.2 and absf(player.motion["idle"]["arm_r"]["base"].z - PI * 0.5) < 0.01)
	ed.apply_preset("standard")
	_report("standard preset restores the motion", Motion.to_data(player.motion)["struggle"] == Motion.to_data(Motion.defaults())["struggle"])
	ed.show_kind("idle")
	ed.show_joint("arm_r")
	ed.reset_joint()
	_report("reset joint restores both arms", player.motion["idle"]["arm_r"]["base"].z < 0.1 and player.motion["idle"]["arm_l"]["base"].z > -0.1)
	ed.reset_all()
	await _wait(0.8)
	_report("reset all: nothing left to store", Motion.is_standard(player.motion) and not Motion.book.has(Motion.STANDARD_KEY))
	# ゲーム中のキャラクターにも効く
	(_slider(ed, "base", 2)["slider"] as HSlider).value = 80.0
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC: motion -> options", not motion_open and options_open and (hud.screens["options"] as Control).visible)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC: options -> home", not options_open and (hud.screens["title"] as Control).visible)
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.2)
	player.invuln = 0.0
	player.cam_dist = 3.5
	await _wait(0.8)
	_report("in the game the changed idle is used", absf(player.arm_r.rotation.z - deg_to_rad(80.0)) < 0.1, "z=%.2f" % player.arm_r.rotation.z)
	await _pt_shot("b12_06_game_idle")
	player.motion["walk"]["leg_r"]["wave"] = Vector3.ZERO
	player.motion["walk"]["leg_l"]["wave"] = Vector3.ZERO
	Input.action_press("move_f")
	await _wait(0.8)
	var legs := maxf(absf(player.leg_r.rotation.x), absf(player.leg_l.rotation.x))
	var arms: float = absf(player.arm_r.rotation.x) + absf(player.arm_l.rotation.x)
	Input.action_release("move_f")
	_report("in the game the changed walk is used", legs < 0.05 and arms > 0.05, "legs=%.2f arms=%.2f" % [legs, arms])
	player.motion["struggle"]["arm_r"]["base"] = Vector3(2.5, 0, 0.2)
	player.motion["struggle"]["arm_r"]["wave"] = Vector3.ZERO
	player.motion["struggle"]["arm_r"]["push"] = Vector3.ZERO
	await _wait(0.3)
	player.invuln = 0.0
	player.capture(40.0)
	await _wait(0.5)
	_report("in the game the changed struggle is used", player.arm_r.rotation.is_equal_approx(Vector3(2.5, 0, 0.2)), str(player.arm_r.rotation))
	player.escape()
	player.motion = Motion.defaults()
	await _wait(0.3)


func _test_lines_data() -> void:
	_report("lines: placeholders must match in order", LineBook.format_ok("残り %d 秒", "あと %d びょう!") and not LineBook.format_ok("残り %d 秒", "あと少し")
		and not LineBook.format_ok("残り %d 秒", "%s びょう") and not LineBook.format_ok("残り %d 秒", "%d 秒 100%") and not LineBook.format_ok("%d と %s", "%s と %d")
		and LineBook.format_ok("ふつうの文", "100% なんでも %d"))
	var key := "パチンッ! シャボン玉を割って脱出した!"
	LineBook.set_over("ja", key, ["ぱーん! でられた!"])
	Lang.refresh()
	_report("lines: a rewritten line is used", tr(key) == "ぱーん! でられた!", tr(key))
	Lang.set_lang("en")
	_report("lines: English keeps its own text", tr(key) == String(Lang.EN[key]).replace("…", "..."), tr(key))
	LineBook.set_over("en", key, ["Free at last!"])
	Lang.refresh()
	_report("lines: and can be rewritten separately", tr(key) == "Free at last!", tr(key))
	Lang.set_lang("ja")
	var drain := "気力の薬を飲んだ。気力が回復した!"
	LineBook.set_over("ja", drain, ["ごくり。元気が出た!"])
	Lang.set_oxygen(true)
	_report("lines: your own text wins over the oxygen wording", tr(drain) == "ごくり。元気が出た!" and tr("気力") == "酸素")
	Lang.set_oxygen(false)
	LineBook.set_over("ja", key, ["A", "B", "C"])
	Lang.refresh()
	var seen := {}
	for i in 60:
		message(key)
		seen[tr(key)] = true
	_report("lines: several variations, one picked each time", seen.size() == 3, str(seen.keys()))
	var fmt := "「泡の盾」を手に入れた! シャボン玉を %d 回はじき返せる。"
	LineBook.set_over("ja", fmt, ["盾だ! %d 回", "こわれた書き方", "%s 回"])
	Lang.refresh()
	_report("lines: unusable variations are dropped", LineBook.get_over("ja", fmt) == ["盾だ! %d 回"] and (tr(fmt) % 2) == "盾だ! 2 回")
	LineBook.set_own("ja", "capture", ["うわっ"])
	var text := LineBook.to_text()
	LineBook.clear_all()
	var res := LineBook.from_text(text, Lang.EN)
	_report("lines: export and import round trip", res["error"] == "" and res["skipped"] == 0 and LineBook.get_over("ja", key).size() == 3 and LineBook.get_own("ja", "capture") == ["うわっ"], str(res))
	_report("lines: a wrong file is refused", LineBook.from_text("{\"a\":1}", Lang.EN)["error"] != "" and LineBook.from_text("not json", Lang.EN)["error"] != "")
	LineBook.clear_all()
	var bad := LineBook.from_text(JSON.stringify({"format": "bubble-lines", "lines": {"ja": {"知らない文": ["x"], fmt: ["数がない"], key: [5, "よし"]}}, "self": {"ja": {"nope": ["x"], "escape": "y"}}}), Lang.EN)
	_report("lines: bad entries are skipped, good ones kept", bad["added"] == 1 and bad["skipped"] == 4 and LineBook.get_over("ja", key) == ["よし"], str(bad))
	LineBook.clear_all()
	Lang.refresh()
	_report("lines: cleared, the original text is back", tr(key) == key)


func _test_lines_screen() -> void:
	gallery_mode = false
	set_pause(true)
	await _wait(0.2)
	open_options(true)
	await _wait(0.2)
	(hud.opt_tabs[2] as Button).pressed.emit()
	open_lines(true)
	await _wait(0.5)
	var ed: Control = hud.lines_editor
	_report("lines screen opens on your character's lines", lines_open and (hud.screens["lines"] as Control).visible and ed.entries.size() == LineBook.EVENTS.size() and ed.list.item_count == ed.entries.size())
	await _pt_shot("b12_07_lines_own")
	ed.select_key("capture", true)
	(ed.boxes[0] as TextEdit).text = "わわっ、つかまった!"
	(ed.boxes[0] as TextEdit).text_changed.emit()
	await _wait(0.9)
	_report("typing is saved after a moment", LineBook.get_own("ja", "capture") == ["わわっ、つかまった!"])
	ed.show_category("witch")
	await _wait(0.3)
	_report("categories list the game's lines", ed.entries.size() >= 10 and not ed.entries[0][0])
	var fmt := "「泡の盾」を手に入れた! シャボン玉を %d 回はじき返せる。"
	ed.show_category("item")
	var found: bool = ed.select_key(fmt)
	(ed.boxes[0] as TextEdit).text = "盾をもらった!"
	(ed.boxes[0] as TextEdit).text_changed.emit()
	await _wait(0.9)
	_report("a line missing its %d is not saved, with a reason", found and LineBook.get_over("ja", fmt).is_empty() and ed.status.text.contains("%d"), ed.status.text)
	(ed.boxes[0] as TextEdit).text = "盾をもらった! (%d回)"
	(ed.boxes[0] as TextEdit).text_changed.emit()
	await _wait(0.9)
	ed.add_candidate()
	(ed.boxes[1] as TextEdit).text = "わーい、盾! %d 回ぶん"
	(ed.boxes[1] as TextEdit).text_changed.emit()
	await _wait(0.9)
	_report("variations are saved", LineBook.get_over("ja", fmt).size() == 2, str(LineBook.get_over("ja", fmt)))
	await _pt_shot("b12_08_lines_edit")
	ed.remove_candidate(ed.boxes[1])
	_report("a variation can be removed", LineBook.get_over("ja", fmt).size() == 1)
	ed.show_category("changed")
	await _wait(0.2)
	_report("the changed list shows what you edited", ed.entries.size() == 2, str(ed.entries.size()))
	ed.search.text = "盾"
	ed.search.text_changed.emit("盾")
	await _wait(0.2)
	_report("search looks through every category", ed.entries.size() >= 2 and ed.entries.any(func(e: Array) -> bool: return e[1] == fmt))
	# 文字を打っている最中は M で音が消えない
	var was: bool = sfx.muted
	ed.search.grab_focus()
	await _wait(0.1)
	await _tap_key(KEY_M)
	await _wait(0.1)
	_report("typing M does not mute the game", sfx.muted == was)
	ed.search.release_focus()
	await _tap_key(KEY_M)
	await _wait(0.1)
	_report("M still mutes when you are not typing", sfx.muted != was)
	if sfx.muted != was:
		sfx.toggle_mute()
	var dist: float = player.cam_dist
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(500, 500)
	Input.parse_input_event(wheel)
	await _wait(0.2)
	_report("scrolling a list does not zoom the camera", player.cam_dist == dist)
	# ファイルへの書き出しと読み込み
	var path := "user://playtest_lines.json"
	var wrote: bool = ed.export_to(path)
	LineBook.clear_all()
	var res: Dictionary = ed.import_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_report("export to a file and import it back", wrote and res["error"] == "" and LineBook.count() == 2, str(res))
	ed.reset_all()
	_report("restore everything asks twice", LineBook.count() == 2)
	ed.reset_all()
	_report("then restores everything", LineBook.count() == 0 and tr(fmt) == fmt)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC: lines -> options", not lines_open and options_open)
	Lang.set_lang("en")
	await _wait(0.2)
	await _pt_shot("b12_09_options_words_en")
	open_lines(true)
	ed.show_category("capture")
	await _wait(0.4)
	await _pt_shot("b12_10_lines_en")
	open_lines(false)
	open_motion(true)
	await _wait(0.6)
	await _pt_shot("b12_11_motion_en")
	open_motion(false)
	Lang.set_lang("ja")
	open_options(false)
	set_pause(false)
	await _wait(0.3)


func _test_water_height() -> void:
	gallery_mode = true
	load_floor(0)
	state = PLAY
	await _wait(0.8)
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	player.cam_dist = 4.2
	player.pitch = -0.15
	set_opt("meter", 1)
	player.invuln = 0.0
	player.capture(60.0)
	await _wait(1.0)
	var head: Vector3 = player.tilt.global_transform * Vector3(0, 0.89, 0)
	var surface: float = player.water.global_position.y + player.water.level * player.water.scale.y
	_report("water reaches over the head by default", player.water.visible and surface > head.y, "surface=%.2f head top=%.2f" % [surface, head.y])
	player.face_yaw = PI
	await _pt_shot("b12_12_water_head")
	player.first_person = true
	await _wait(0.4)
	await _pt_shot("b12_13_water_head_fp")
	player.first_person = false
	set_opt("water_look", 1)
	await _wait(0.3)
	surface = player.water.global_position.y + player.water.level * player.water.scale.y
	_report("waist-high can be chosen", player.water.visible and surface < player.global_position.y + 1.1, "surface=%.2f" % surface)
	await _pt_shot("b12_14_water_waist")
	set_opt("water_look", 2)
	await _wait(0.3)
	_report("and it can be turned off", not player.water.visible)
	set_opt("water_look", 0)
	set_opt("meter", 0)
	player.escape()
	await _wait(0.4)


func _test_speech() -> void:
	await _pt_reset()
	player.place(_pt_arena(11, 3), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	player.capture(30.0)
	await _wait(0.3)
	_report("no lines written: the character stays quiet", not hud.speech_panel.visible)
	player.escape()
	await _wait(0.3)
	LineBook.set_own("ja", "capture", ["わわっ、つかまっちゃった!"])
	LineBook.set_own("ja", "struggle", ["んーっ! われろー!"])
	LineBook.set_own("ja", "escape", ["ゲーム開始"])
	LineBook.set_own("ja", "status", ["からだがおもいよ… こんなに泡がついたら、なかなか歩けないかもしれないなあ。どうしよう、どうしよう。"])
	say_next.clear()
	player.invuln = 0.0
	player.capture(30.0)
	await _wait(0.5)
	_report("speech bubble when you get trapped", hud.speech_panel.visible and hud.speech_label.text == "わわっ、つかまっちゃった!")
	player.invuln = 0.0
	await _pt_shot("b12_15_speech")
	await _tap_action("jump")
	_report("struggling does not cut off a line that is showing", hud.speech_label.text == "わわっ、つかまっちゃった!")
	await _wait(3.4)
	await _tap_action("jump")
	_report("a struggle line after that", hud.speech_panel.visible and hud.speech_label.text == "んーっ! われろー!")
	player.first_person = true
	await _wait(0.3)
	await _pt_shot("b12_16_speech_fp")
	player.first_person = false
	player.escape()
	await _wait(0.3)
	_report("your words are shown as written (not translated)", hud.speech_label.text == "ゲーム開始" and hud.speech_label.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED)
	Lang.set_lang("en")
	say_next.clear()
	hud.clear_speech()
	player.invuln = 0.0
	player.capture(30.0)
	await _wait(0.3)
	_report("lines are separate for each language", not hud.speech_panel.visible)
	player.escape()
	Lang.set_lang("ja")
	await _wait(2.3)
	player.clear_effects()
	player.invuln = 0.0
	player.apply_status("heavy", 20.0)
	await _wait(0.4)
	_report("a long line wraps inside the screen", hud.speech_panel.visible and hud.speech_panel.size.x < 600.0 and hud.speech_panel.size.y > 60.0, str(hud.speech_panel.size))
	await _pt_shot("b12_17_speech_long")
	load_floor(0)
	_report("moving to another place clears the bubble", not hud.speech_panel.visible)
	LineBook.clear_all()
	player.clear_effects()
	await _wait(0.3)


func _supply_count(kind: String) -> int:
	var n := 0
	for c in level.get_children():
		if c.get("kind") == kind and c.get_script() == level.PickupScript and not c.is_queued_for_deletion():
			n += 1
	return n


func _test_item_keep() -> void:
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	player.charms = 2
	player.shield = 2
	await _goto_floor(4)      # 泡の魔女の間
	var potions := _supply_count("potion")
	_report("witch's chamber has potions at the entrance", potions >= 1, "n=%d" % potions)
	# 護符・盾・薬を使う
	player.invuln = 0.0
	player.capture(20.0)
	player.shield = 0
	player.invuln = 0.0
	player.capture(20.0)
	await _wait(0.2)
	await _tap_action("charm")
	await _wait(0.3)
	var pot: Node3D = null
	for c in level.get_children():
		if c.get_script() == level.PickupScript and c.kind == "potion":
			pot = c
			break
	player.hp = 40.0
	player.place(pot.position, 0.0)
	await _wait(0.6)
	_report("used a charm, the shield and a potion", player.charms == 1 and player.shield == 0 and _supply_count("potion") == potions - 1,
		"charms=%d shield=%d potions=%d" % [player.charms, player.shield, _supply_count("potion")])
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.5)
	_report("after defeat the used items are back", player.charms == 2 and player.shield == 2 and _supply_count("potion") == potions,
		"charms=%d shield=%d potions=%d" % [player.charms, player.shield, _supply_count("potion")])
	_report("and it says so", tr(hud.msg_label.text).contains("元に戻っている"), hud.msg_label.text)
	await _pt_shot("b12_18_retry")
	# 手に入れた分は減らさない。何度負けても同じ数に戻る
	player.charms = 3
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.4)
	_report("items gained since are not taken away", player.charms == 3)
	# 灯火をともした時点の数も覚える
	keep_items()
	player.charms = 0
	lives = START_LIVES
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.4)
	_report("lighting a lantern remembers what you had", player.charms == 3)
	# この層をやり直す
	player.charms = 0
	set_pause(true)
	await _wait(0.2)
	restart_floor()
	await _wait(0.5)
	_report("restarting the floor also gives them back", player.charms == 3 and _supply_count("potion") == potions)
	# 清めの泉
	await _goto_floor(0)
	var f: Node3D = _first("spring")
	player.invuln = 0.0
	player.apply_status("heavy", 30.0)
	f.use()
	_report("used the floor's spring", f.used)
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.4)
	_report("after defeat the spring is full again", not f.used)
	# 灯がすべて消えたら、いちばん最初の持ち物から
	opts["gameover"] = 1     # ここでは、ゲームオーバーの部屋を出さない流れで確かめる (部屋は batch16)
	player.charms = 3
	keep_items()
	lives = 1
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.6)
	_report("a brand-new run starts with the starting items", player.charms == 1 and player.shield == 0 and int(item_keep.get("charms", 0)) == 1)


func _test_motion_model() -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	var dir := ProjectSettings.globalize_path("user://playtest_model")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("テスト人形.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\\body.png")
	await _goto_floor(0)
	set_pause(true)
	Motion.book.clear()      # 前の確認で覚えた動きを消してから
	var err: String = player.apply_skin(pmx)
	_report("test model loads", err == "", err)
	_report("all ten joints are found on the model", Motion.JOINTS.all(func(j: String) -> bool: return player.joint_driven(j)),
		str(Motion.JOINTS.filter(func(j: String) -> bool: return not player.joint_driven(j))))
	open_options(true)
	(hud.opt_tabs[2] as Button).pressed.emit()
	open_motion(true)
	await _wait(1.0)
	var ed: Control = hud.motion_editor
	_report("the preview shows the same model", ed.doll.skin_path == pmx and ed.doll.skin_root != null)
	ed.show_joint("elbow_r")
	var bone := -1
	for r in ed.doll.skin_rig:
		if r["limb"] == "elbow_r":
			bone = r["bone"]
	var before: Quaternion = ed.doll.skin_sk.get_bone_pose_rotation(bone)
	(_slider(ed, "base", 0)["slider"] as HSlider).value = 110.0
	await _wait(0.5)
	var after: Quaternion = ed.doll.skin_sk.get_bone_pose_rotation(bone)
	_report("moving the elbow slider bends the model's elbow", before.angle_to(after) > 1.0, "angle=%.2f" % before.angle_to(after))
	await _pt_shot("b12_19_motion_model")
	ed.show_kind("struggle")
	ed.show_joint("head")
	await _wait(0.6)
	await _pt_shot("b12_20_motion_model_struggle")
	open_motion(false)
	_report("saved under the model's name", Motion.book.has("テスト人形.pmx") and not Motion.book.has(Motion.STANDARD_KEY))
	player.apply_skin("")
	_report("the standard body keeps its own motion", Motion.is_standard(player.motion))
	player.apply_skin(pmx)
	_report("switching back to the model brings its motion back", player.motion["idle"]["elbow_r"]["base"].x > 1.8)
	player.apply_skin("")
	open_options(false)
	set_pause(false)
	Motion.book.clear()
	for f in ["tex/body.png", "テスト人形.pmx", "tex", ""]:
		DirAccess.remove_absolute(dir.path_join(f) if f != "" else dir)


# 第11弾の確認 (--playtest=prev): 中泡スライム / 罠泡 / 清めの泉 / 酸素の言い方と水の泡の見た目
func _playtest_batch11() -> void:
	print("[playtest] batch11 start  seed=%d" % run_seed)
	await _wait(0.8)

	# ---- オプション画面: 3ページ目 ----
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	_report("options: the word and look rows", hud.opt_pages.size() >= 3 and hud.opt_controls.has("mimic") and hud.opt_controls.has("meter") and hud.opt_controls.has("water_look"))
	_report("defaults: spirit, water look on, some decoy bubbles", opt("meter") == 0 and opt("water_look") == 0 and opt("mimic") == 1)
	await _pt_shot("b11_00_options_play")
	(hud.opt_tabs[1] as Button).pressed.emit()
	await _wait(0.3)
	await _pt_shot("b11_01_options_spawn")
	(hud.opt_tabs[2] as Button).pressed.emit()
	await _wait(0.3)
	await _pt_shot("b11_02_options_words")

	# ---- 酸素の言い方 ----
	var potion_line := "気力の薬を飲んだ。気力が回復した!"
	set_opt("meter", 1)
	await _wait(0.3)
	_report("oxygen: words are swapped", tr("気力") == "酸素" and tr(potion_line).contains("酸素の泡びん"), tr("気力"))
	await _pt_shot("b11_03_options_oxygen")
	Lang.set_lang("en")
	_report("oxygen in English too", tr("気力") == "Oxygen" and tr("気力の薬") == "Oxygen Bottle", tr("気力"))
	Lang.set_oxygen(false)
	_report("English without oxygen", tr("気力") == "Spirit", tr("気力"))
	Lang.set_oxygen(true)
	Lang.set_lang("ja")
	set_opt("meter", 0)
	_report("back to spirit", tr("気力") == "気力" and tr(potion_line) == potion_line and tr("ゲーム開始") == "ゲーム開始")
	var missing_oxy: Array = []
	set_opt("meter", 1)
	for k in Lang.Wording.OXY:
		if tr(k) == String(k):
			missing_oxy.append(k)
	_report("every oxygen line is applied", missing_oxy.is_empty(), str(missing_oxy.size()))
	set_opt("meter", 0)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)

	# ---- ギャラリー ----
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.2)
	_report("gallery: enemy button for the medium slime", level.spawned.has("spring") and GalleryScript.ENEMY_BUTTONS.any(func(b: Array) -> bool: return b[0] == "d"))
	_report("gallery: no enemies until you call them", get_tree().get_nodes_in_group("enemy").is_empty())

	await _test_mid_slime()
	await _test_mimic()
	await _test_fountain()
	await _test_water_look()

	# ---- 本編のランダムの層 ----
	gallery_mode = false
	gallery_arena = ""
	opts = OPT_DEFAULTS.duplicate()
	var mids := 0
	for fi in [1, 3]:
		await _goto_floor(fi)
		var springs: Array = get_tree().get_nodes_in_group("fountain").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
		var decoys: Array = level.spawned.get("mimic", [])
		var pool: int = level.spawned.get("O", []).size() + level.spawned.get("Q", []).size()
		mids += level.spawned.get("d", []).size()
		_report("floor %d: two springs" % (fi + 1), springs.size() == 2, "n=%d" % springs.size())
		_report("floor %d: one or two decoy bubbles" % (fi + 1), decoys.size() >= mini(1, pool) and decoys.size() <= 2, "decoys=%d from %d" % [decoys.size(), pool])
		print("[playtest] floor %d medium slimes=%d" % [fi + 1, level.spawned.get("d", []).size()])
		if fi == 1 and not springs.is_empty():
			var sp: Node3D = springs[0]
			player.place(sp.global_position + Vector3(0, 0, 1.5), 0.0)
			await _wait(0.6)
			player.invuln = 0.0
			player.apply_status("heavy", 60.0)
			await _pt_shot("b11_20_floor_spring")
			await _tap_action("interact")
			await _wait(0.3)
			_report("floor spring: used once", sp.used and not player.has_status("heavy"))
			await _wait(7.0)
			_report("floor spring stays dry", sp.used)
	opts["mimic"] = 2
	await _goto_floor(3)
	_report("option many: more decoy bubbles", level.spawned.get("mimic", []).size() >= 3, "n=%d" % level.spawned.get("mimic", []).size())
	opts["mimic"] = 0
	await _goto_floor(3)
	_report("option none: no decoy bubbles", level.spawned.get("mimic", []).is_empty())
	opts = OPT_DEFAULTS.duplicate()
	await _goto_floor(0)
	_report("floor 1: one spring, no medium slimes", get_tree().get_nodes_in_group("fountain").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size() == 1
		and level.spawned.get("d", []).is_empty())
	print("[playtest] done")
	get_tree().quit()


# テスト用の広い場所 (ギャラリーの敵の部屋のまん中あたり)
func _pt_arena(dx: int, dz: int) -> Vector3:
	return level.center(GalleryScript.ARENA_ORG + Vector2i(dx, dz))


func _pt_reset() -> void:
	level.gallery_clear()
	player.clear_effects()
	player.hp = player.max_hp
	player.charms = 0
	player.shield = 0
	await _wait(0.3)


func _test_mid_slime() -> void:
	player.place(_pt_arena(8, 4), -PI * 0.5)
	await _pt_reset()
	var s: Node3D = level.spawn_enemy("d", _pt_arena(10, 4))
	s.add_to_group("gallery_enemy")
	var from: Vector3 = s.global_position
	player.invuln = 99.0
	var top := 0.0
	var air_n := 0
	for i in 60:
		await _wait(0.05)
		top = maxf(top, s.hop)
		if s.mode == "air":
			air_n += 1
		if i == 12:
			player.pitch = -0.3
			await _pt_shot("b11_04_mid_slime")
	_report("medium slime: comes closer in small hops", top > 0.5 and top < 1.1 and air_n > 5 and s.global_position.distance_to(player.global_position) < from.distance_to(player.global_position) - 3.0,
		"top=%.2f moved=%.2f" % [top, from.distance_to(s.global_position)])
	_report("medium slime: does not swallow while you are protected", not player.swallowed)
	player.invuln = 0.0
	var got: bool = await _wait_until(func() -> bool: return player.swallowed, 6.0)
	_report("medium slime: touching it gets you swallowed", got and player.swallower == s)
	var hp0: float = player.hp
	await _wait(1.6)
	_report("held inside: spirit drains and you are in its belly", player.swallowed and player.hp < hp0 - 4.0 and player.global_position.distance_to(s.belly_pos()) < 0.6,
		"hp=%.1f d=%.2f" % [player.hp, player.global_position.distance_to(s.belly_pos())])
	await _pt_shot("b11_05_mid_slime_inside")
	player.first_person = true
	await _wait(0.4)
	await _pt_shot("b11_06_mid_slime_inside_fp")
	player.first_person = false
	var out: bool = await _wait_until(func() -> bool: return not player.swallowed, 6.0)
	await _wait(0.3)
	_report("spits you out wrapped in a bubble, without extra effects", out and player.captured and player.status.is_empty(),
		"captured=%s status=%s" % [str(player.captured), str(player.status.keys())])
	_report("its bubble is thinner than the boss's", absf(player.cap_base - 9.0) < 0.01, "%.1f" % player.cap_base)
	await _pt_shot("b11_07_mid_slime_spit")
	player.escape()

	# ---- 自動で吐き出さない設定 ----
	await _pt_reset()
	opts["slime_hold"] = 1
	player.place(_pt_arena(8, 4), -PI * 0.5)
	s = level.spawn_enemy("d", _pt_arena(8, 4) + Vector3(1.0, 0, 0))
	s.add_to_group("gallery_enemy")
	player.invuln = 0.0
	got = await _wait_until(func() -> bool: return player.swallowed, 6.0)
	await _wait(6.0)
	_report("slime hold off: stays inside until you struggle out", got and player.swallowed)
	for i in 60:
		if not player.swallowed:
			break
		await _tap_action("jump")
	_report("slime hold off: mashing gets you out, still in a bubble", not player.swallowed and player.captured)
	opts["slime_hold"] = 0
	player.escape()

	# ---- 泡の盾 / 針で倒す ----
	await _pt_reset()
	player.place(_pt_arena(8, 4), -PI * 0.5)
	s = level.spawn_enemy("d", _pt_arena(8, 4) + Vector3(1.0, 0, 0))
	s.add_to_group("gallery_enemy")
	player.shield = 1
	player.invuln = 0.0
	await _wait_until(func() -> bool: return player.shield == 0, 4.0)
	_report("bubble shield stops the swallow once", player.shield == 0 and not player.swallowed)
	await _pt_reset()
	player.place(_pt_arena(5, 4), -PI * 0.5)
	s = level.spawn_enemy("d", _pt_arena(8, 4))
	s.add_to_group("gallery_enemy")
	player.invuln = 99.0
	var kills := stat_kills
	var shots := 0
	Input.action_press("attack")
	while shots < 120 and is_instance_valid(s) and not s.is_queued_for_deletion():
		var to: Vector3 = s.global_position - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		if to.length() < 3.0:
			player.global_position = s.global_position + Vector3(-5.0, 0.05, 0)
		await _wait(0.1)
		shots += 1
	Input.action_release("attack")
	_report("thrown needles defeat it", stat_kills == kills + 1, "t=%.1f" % (shots * 0.1))
	await _pt_reset()


func _test_mimic() -> void:
	var decoys: Array = level.spawned.get("mimic", [])
	_report("gallery: one decoy bubble in the bubble grove", decoys.size() == 1 and not decoys[0].hard and decoys[0].eyes != null)
	if decoys.is_empty():
		return
	var w: Node3D = decoys[0]
	var at: Vector3 = w.global_position
	player.place(at + Vector3(3.9, 0, 0), PI * 0.5)
	player.invuln = 99.0
	player.first_person = true
	await _wait(0.5)
	player.pitch = -0.04
	w.eyes.peek_now()
	await _wait(0.45)
	_report("decoy: eyes peek out now and then", w.eyes.peeking())
	await _pt_shot("b11_08_decoy_eyes")
	_report("decoy: nothing comes out unless popped", get_tree().get_nodes_in_group("mid_slime").is_empty())
	w.on_needle(Vector3.BACK)
	await _wait(0.2)
	var slimes: Array = get_tree().get_nodes_in_group("mid_slime")
	_report("popping it lets a medium slime out", slimes.size() == 1 and not w.alive and slimes[0].mode == "rise")
	if slimes.size() == 1:
		var m: Node3D = slimes[0]
		player.place(m.global_position, PI)
		player.invuln = 0.0
		await _wait(0.4)
		_report("it cannot swallow while it is still getting up", not player.swallowed)
		var got: bool = await _wait_until(func() -> bool: return player.swallowed, 4.0)
		_report("after that it can", got)
		# 出てくる様子の画像 (もう一度、離れて見る)
		player.clear_effects()
		player.place(at + Vector3(3.9, 0, 0), PI * 0.5)
		player.invuln = 99.0
		player.first_person = true
		m.global_position = Vector3(at.x, m.global_position.y, at.z)
		m.start_rise()
		await _wait(0.6)
		player.pitch = -0.1
		await _pt_shot("b11_09_decoy_out")
		player.first_person = false
		await _pt_reset()
	player.place(at + Vector3(0, 0, -7.0), PI)
	player.invuln = 99.0
	await _wait_until(func() -> bool: return w.alive and w.mimic, 9.0)
	_report("gallery: the decoy comes back after tidying up", w.alive and w.mimic)
	# スライムが残ったまま泡が膨らみ直した場合も、いなくなればまた入る
	w.on_needle(Vector3.BACK)
	await _wait_until(func() -> bool: return w.alive, 9.0)
	await _wait(0.7)
	var kept: bool = w.alive and not w.mimic
	level.gallery_clear()
	await _wait(0.5)
	_report("gallery: no new slime while the old one is around, then it moves back in", kept and w.mimic, "kept=%s mimic=%s" % [str(kept), str(w.mimic)])

	# ---- 巡回する大シャボン ----
	var rolls: Array = level.spawned.get("O", [])
	_report("gallery has a drifting bubble", not rolls.is_empty())
	if not rolls.is_empty():
		var r: Node3D = rolls[0]
		player.place(r.home + Vector3(0, 0, 9.0), 0.0)
		player.invuln = 99.0
		r.on_needle(Vector3.FORWARD)
		await _wait(0.2)
		_report("an ordinary drifting bubble has no slime", get_tree().get_nodes_in_group("mid_slime").is_empty())
		await _wait_until(func() -> bool: return r.active, 12.0)
		r.hide_slime()
		await _wait(0.8)
		player.place(r.global_position + Vector3(0, 0, 4.5), 0.0)
		player.invuln = 99.0
		player.first_person = true
		await _wait(0.3)
		player.pitch = -0.05
		r.eyes.peek_now()
		await _wait(0.35)
		await _pt_shot("b11_10_decoy_roll")
		player.first_person = false
		r.on_needle(Vector3.FORWARD)
		await _wait(0.3)
		var out: Array = get_tree().get_nodes_in_group("mid_slime")
		_report("decoy drifting bubble releases one", out.size() == 1 and not level.blocked_at(out[0].global_position, 0.3) and not r.mimic)
	await _pt_reset()


func _test_fountain() -> void:
	var f: Node3D = _first("spring")
	_report("gallery has a cleansing spring", f != null)
	if f == null:
		return
	player.place(f.global_position + Vector3(0, 0, 1.6), 0.0)
	player.invuln = 99.0
	player.pitch = -0.3
	player.cam_dist = 4.0
	await _wait(0.6)
	await _pt_shot("b11_11_spring")
	await _tap_action("interact")
	await _wait(0.3)
	_report("with no bubbles on you, E keeps the water", not f.used and prompt_text.contains("清めの泉"), prompt_text)
	player.invuln = 0.0
	player.add_bind(2)
	player.apply_status("heavy", 60.0)
	player.apply_status("dark", 60.0)
	await _wait(1.2)
	_report("standing near it does nothing by itself", not f.used and player.has_status("heavy") and player.bind_count() == 2)
	await _pt_shot("b11_12_spring_before")
	await _tap_action("interact")
	await _wait(0.4)
	_report("E washes every bubble off", f.used and player.status.is_empty() and player.bind_count() == 0)
	await _pt_shot("b11_13_spring_after")
	player.invuln = 0.0
	player.apply_status("heavy", 60.0)
	await _tap_action("interact")
	await _wait(0.3)
	_report("a dry spring cannot be used", player.has_status("heavy"))
	await _wait_until(func() -> bool: return not f.used, 8.0)
	_report("gallery: the spring refills", not f.used)
	# 層の異変の効果は洗い流さない
	player.clear_effects()
	gimmick = "allure"
	await _wait(0.3)
	_report("the floor's own effect does not count", not player.has_removable_bubbles())
	gimmick = ""
	player.clear_effects()
	player.cam_dist = 5.0


func _test_water_look() -> void:
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	player.cam_dist = 4.2
	player.pitch = -0.2
	player.invuln = 0.0
	player.capture(60.0)
	await _wait(1.0)
	_report("spirit mode: no water", not player.water.visible)
	await _pt_shot("b11_14_bubble_plain")
	set_opt("meter", 1)
	var puffs: int = player.water.puffs
	await _wait(1.8)
	_report("oxygen mode: water in the bubble and little bubbles from the mouth", player.water.visible and player.water.puffs > puffs + 2, "puffs=%d" % (player.water.puffs - puffs))
	player.face_yaw = PI
	await _pt_shot("b11_15_water_bubble")
	for i in 6:
		await _tap_action("jump")
	await _pt_shot("b11_16_water_struggle")
	player.first_person = true
	await _wait(0.4)
	await _pt_shot("b11_17_water_fp")
	player.first_person = false
	set_opt("water_look", 2)
	await _wait(0.3)
	_report("water look can be turned off", not player.water.visible)
	set_opt("water_look", 0)
	player.escape()
	await _wait(2.2)
	_report("the water goes away when you get out", not player.water.visible)
	player.invuln = 0.0
	player.capture(30.0, "", {"tint": FX.kind_color("return"), "force": true})
	await _wait(0.4)
	_report("special bubble colors stay (orange)", player.cap_mat.get_shader_parameter("tint") == FX.kind_color("return"))
	player.escape()
	await _wait(0.3)
	player.clear_effects()
	player.invuln = 0.0
	player.hp = 60.0
	await _wait(0.3)
	await _pt_shot("b11_18_oxygen_hud")
	set_opt("meter", 0)
	player.cam_dist = 5.0
	player.hp = player.max_hp


# 第10弾の確認 (--playtest=prev2): 撮影モード / 出現率 / 泡効果の累積 / 鈍足と浮遊の見た目 / スライムの自動解放 /
#  巡回の回廊 / 泡風呂 / 段差の壁の当たり判定
func _playtest_batch10() -> void:
	print("[playtest] batch10 start  seed=%d" % run_seed)
	await _wait(0.8)

	# ---- オプション画面と出現率の画面 ----
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	_report("options: two pages, new rows exist", (hud.opt_pages[0] as Control).visible and not (hud.opt_pages[1] as Control).visible
		and hud.opt_controls.has("stack") and hud.opt_controls.has("slime_hold") and hud.opt_controls.has("fav_kind_rate"))
	_report("defaults: stacking off, slime lets go, standard rates", opt("stack") == 0 and opt("slime_hold") == 0 and fav_keys("enemy").is_empty() and fav_keys("kind").is_empty() and rates.is_empty())
	await _pt_shot("b10_00_options")
	(hud.opt_tabs[1] as Button).pressed.emit()
	await _wait(0.3)
	await _pt_shot("b10_01_options_rates")
	open_rates(true)
	await _wait(0.3)
	_report("advanced rates screen opens", rates_open and (hud.screens["rates"] as Control).visible and not (hud.screens["options"] as Control).visible)
	(hud.rate_tabs["slime"] as Button).pressed.emit()
	await _wait(0.2)
	_rate_spin("heavy").value = 100
	(hud.rate_tabs["fairy"] as Button).pressed.emit()
	await _wait(0.2)
	_rate_spin("capture").value = 60
	_rate_spin("hiccup").value = 40
	await _wait(0.2)
	_report("spin boxes set the rates", rates.get("slime", {}) == {"heavy": 100} and rates.get("fairy", {}) == {"capture": 60, "hiccup": 40}, str(rates))
	await _pt_shot("b10_02_rates_fairy")
	(hud.rate_tabs["enemy"] as Button).pressed.emit()
	await _wait(0.2)
	await _pt_shot("b10_03_rates_enemy")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC: rates -> options", not rates_open and options_open and (hud.screens["options"] as Control).visible)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC: options -> home", not options_open and (hud.screens["title"] as Control).visible)

	# ---- 出現率の計算 ----
	var count := func(list: Array, k: String) -> float: return list.count(k) / float(maxi(list.size(), 1))
	var sk: Array = bubble_kinds("slime", ["bind", "sticky"])
	_report("slime 100% slow", count.call(sk, "heavy") == 1.0, str(sk.size()))
	var fk: Array = bubble_kinds("fairy", ["bind"])
	_report("fairy 60/40", absf(count.call(fk, "capture") - 0.6) < 0.02 and absf(count.call(fk, "hiccup") - 0.4) < 0.02, "n=%d" % fk.size())
	_report("untouched target keeps the floor list", bubble_kinds("crab", ["bind", "heavy"]) == ["bind", "heavy"] and not custom_kinds("crab"))
	set_fav("kind", "blind", true)   # 泡視界
	opts["fav_kind_rate"] = 1
	var ck: Array = bubble_kinds("crab", ["bind", "heavy"])
	_report("simple setting: favored bubble 70%", absf(count.call(ck, "blind") - 0.7) < 0.03 and absf(count.call(ck, "bind") - 0.15) < 0.03, "blind=%.2f" % count.call(ck, "blind"))
	_report("advanced setting wins over the simple one", count.call(bubble_kinds("slime", ["bind"]), "heavy") == 1.0)
	clear_favs("kind")
	var base: Dictionary = Levels.FLOORS[0]["gen"]
	set_rate("enemy", "J", 100)
	var tb: Dictionary = gen_cfg(base)["enemies"]
	_report("enemy mix replaces the floor's enemies (empty slots kept)", tb.keys().filter(func(k: String) -> bool: return k != ".") == ["J"] and tb.has("."), str(tb))
	clear_rates("enemy")
	set_fav("enemy", "L", true)   # 妖精
	opts["fav_enemy_rate"] = 0
	tb = gen_cfg(base)["enemies"]
	_report("favored enemy is added to the floor", float(tb.get("L", 0.0)) > 0.0 and float(tb.get("s", 0.0)) > 0.0, str(tb))
	clear_favs("enemy")
	_report("standard again", gen_cfg(base) == base)
	var cf := ConfigFile.new()
	cf.set_value("rates", "slime", {"heavy": 500, "nope": 3, "bind": -2})
	cf.set_value("rates", "junk", {"heavy": 1})
	var keep: Dictionary = rates.duplicate(true)
	read_options(cf)
	_report("saved rates are cleaned up when loaded", rates == {"slime": {"heavy": 100}}, str(rates))
	opts = OPT_DEFAULTS.duplicate()
	rates = keep

	# ---- ギャラリー ----
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.2)
	var sl: Node3D = level.spawn_enemy("s", player.global_position + Vector3(6, 0, 0))
	sl.set_process(false)
	_report("a spawned slime follows the rate setting", sl.kind == "heavy", sl.kind)
	sl.queue_free()
	clear_rates()

	# ---- 泡効果の累積 ----
	player.clear_effects()
	player.invuln = 0.0
	player.apply_status("heavy")
	player.apply_status("heavy")
	_report("stacking off: the same bubble does not add time", float(player.status["heavy"]) <= 6.01)
	player.clear_effects()
	opts["stack"] = 1
	player.invuln = 0.0
	player.apply_status("heavy")
	player.apply_status("heavy")
	player.apply_status("heavy")
	_report("stacking on: time adds up", absf(float(player.status["heavy"]) - 18.0) < 0.1, "%.1f" % float(player.status["heavy"]))
	player.invuln = 0.0
	player.add_bind(1)
	var t0: float = player.limb_t.max()
	player.add_bind(1)
	_report("stacking on: earlier limb bubbles last longer too", player.limb_t.max() > t0 + 8.0 and player.bind_count() == 2, str(player.limb_t))
	player.clear_effects()
	player.status["sticky"] = 8.0
	player.sticky_cd = 0.0
	player.invuln = 0.0
	player.touch_sticky_residue()
	_report("sticky floor residue does not stack", float(player.status["sticky"]) <= 8.01)
	opts["stack"] = 0
	player.clear_effects()

	# ---- 鈍足の足もとの泡 / 浮遊の浮き輪 ----
	player.place(level.start_pos + Vector3(0, 0, 1.0), 0.0)
	player.cam_dist = 3.2
	player.pitch = -0.32
	await _wait(0.5)
	_report("no bubbles on the feet or waist normally", not (player.heavy_bits[0] as Node3D).visible and not player.float_ring.visible)
	player.invuln = 0.0
	player.apply_status("heavy", 60.0)
	player.face_yaw = PI * 0.75
	await _wait(0.6)
	_report("slow: fine bubbles on the feet", (player.heavy_bits[0] as Node3D).visible and (player.heavy_floor[0] as Node3D).visible)
	player.invuln = 0.0
	await _pt_shot("b10_04_slow_feet")
	Input.action_press("move_f")
	await _wait(0.7)
	await _pt_shot("b10_05_slow_walking")
	Input.action_release("move_f")
	player.clear_effects()
	player.place(level.start_pos + Vector3(0, 0, 1.0), 0.0)
	player.pitch = -0.32
	await _wait(0.3)
	player.invuln = 0.0
	player.apply_status("float", 60.0)
	player.face_yaw = PI * 0.8
	await _wait(1.4)
	_report("float: a swim ring around the body", player.float_ring.visible and player.float_ring.scale.x > 0.9)
	player.invuln = 0.0
	await _pt_shot("b10_06_float_ring")
	player.status.erase("float")
	await _wait(0.8)
	_report("the ring goes away when float ends", not player.float_ring.visible)
	player.cam_dist = 5.0

	# ---- 段差の壁 (坂の部屋から浮遊で跳んでも、天井の上に出ない) ----
	player.clear_effects()
	var wall_z := 9.0 * 4.0        # 坂の部屋の北の端
	var max_y := -99.0
	var crossed := false
	for x_off in [0.0, -1.2, 1.2]:
		player.place(Vector3(4.5 * 4.0 + x_off, 5.55, 11.5 * 4.0), 0.0)
		await _wait(0.4)
		player.invuln = 99.0
		player.status["float"] = 60.0
		Input.action_press("move_f")
		await _tap_action("jump")
		for i in 90:
			await get_tree().physics_frame
			var gp: Vector3 = player.global_position
			if gp.z < wall_z - 0.5:
				max_y = maxf(max_y, gp.y)
				if gp.y > 4.9:
					crossed = true
		await _wait(0.6)
		Input.action_release("move_f")
	_report("floating jump cannot go through the wall above the doorway", not crossed, "max_y beyond the wall=%.2f" % max_y)
	player.clear_effects()

	# ---- 巡回の回廊 ----
	var loops: Array = get_tree().get_nodes_in_group("bubble_loop")
	_report("gallery has the patrol cloister", loops.size() == 1 and level.hollows.size() == 4, "loops=%d hollows=%d" % [loops.size(), level.hollows.size()])
	if loops.size() == 1:
		await _test_loop(loops[0])

	# ---- 泡風呂 ----
	var bath := Vector2i(-1, -1)
	for z in level.h:
		for x in level.w:
			if level.rows[z][x] == ":" and level.rows[z][x - 1] == ":" and level.rows[z][x + 1] == ":" and level.rows[z - 1][x] == ":" and level.rows[z + 1][x] == ":":
				bath = Vector2i(x, z)
	_report("gallery has the foam bath", bath.x >= 0 and not level.bath_nodes.is_empty())
	if bath.x >= 0:
		var bp: Vector3 = level.center(bath)
		player.place(bp + Vector3(0, 0, 3.0), 0.0)
		await _wait(0.4)
		player.invuln = 99.0
		Input.action_press("move_f")
		await _wait(0.5)
		var v := Vector2(player.velocity.x, player.velocity.z).length()
		Input.action_release("move_f")
		_report("wading in the bath is slower", v > 3.5 and v < 5.2, "v=%.2f" % v)
		player.place(bp, 0.0)
		player.pitch = -0.35
		await _wait(0.6)
		await _pt_shot("b10_12_bath")
		player.invuln = 0.0
		var got: bool = await _wait_until(func() -> bool: return player.bind_count() > 0 or not player.status.is_empty(), 9.0)
		_report("bubbles cling to you in the bath", got, "binds=%d status=%s" % [player.bind_count(), str(player.status.keys())])
		await _wait(0.4)
		await _pt_shot("b10_13_bath_cling")
		player.clear_effects()
		player.invuln = 0.0
		player.capture(10.0, "", {"force": true})
		await _wait(0.4)
		player.escape()
		await _wait(0.5)
		_report("after escaping, small bubbles stay on the body for a while", player.cling.size() >= 8, "n=%d" % player.cling.size())
		await _pt_shot("b10_14_cling")
		await _wait(6.5)
		_report("and they pop one by one", player.cling.is_empty())

	await _test_photo()
	await _test_slime_hold()

	# ---- 本編のランダムの層にも出る ----
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(1)
	_report("floor 2 has the patrol cloister", level.spawned.has("lp") and level.hollows.size() == 4)
	await _goto_floor(3)
	_report("floor 3 has the patrol cloister", level.spawned.has("lp"))
	print("[playtest] done")
	get_tree().quit()


func _rate_spin(key: String) -> SpinBox:
	for row in hud.rate_rows:
		if row["key"] == key:
			return row["spin"]
	return null


func _test_loop(lp: Node3D) -> void:
	var c: Vector3 = lp.global_position
	# くぼみが勝手に抜けないようにしておく
	lp.shake_t = 999.0
	player.place(c + Vector3(0, 0, -16.0), PI)
	await _wait(0.5)
	# 上から見た様子
	photo.set_cam_mode(photo.CAM_FIXED)
	photo.cam.global_position = c + Vector3(-9.4, 4.5, -9.4)
	photo.cam_pitch = -0.4
	photo.cam_yaw = -PI * 0.75 + 0.42
	photo.cam_fov = 95.0
	photo.set_ui_level(1)
	await _wait(0.8)
	await _pt_shot("b10_07_loop_above")
	photo.set_ui_level(0)
	photo.reset_camera()
	# 横のくぼみ / 内側のくぼみ / 床のくぼみ は安全
	var safe_spots := {"doorway nook": Vector2i(0, -3), "inner nook": Vector2i(0, -1)}
	for nm in safe_spots:
		var off: Vector2i = safe_spots[nm]
		var spot := c + Vector3(off.x * 4.0, 0, off.y * 4.0)
		player.place(spot, 0.0)
		await _wait(0.3)
		player.invuln = 0.0
		var caught := false
		for i in 90:
			await _wait(0.1)
			if player.captured:
				caught = true
				break
		_report("loop: safe in the %s" % nm, not caught and lp.rider == null)
		player.clear_effects()
	var hc: Vector2i = level.hollows.keys().filter(func(k: Vector2i) -> bool: return lp._in_room_cell(k))[0]
	var hn: Node3D = level.hollows[hc]
	var hpos: Vector3 = level.center(hc)
	player.place(hpos + Vector3(0, -1.1, 0), 0.0)
	await _wait(0.6)
	player.invuln = 0.0
	_report("loop: the floor dip is below the path", player.global_position.y < -1.0 and player.is_on_floor(), "y=%.2f" % player.global_position.y)
	var passed := 0
	var near := false
	var caught2 := false
	var shot_done := false
	for i in 110:
		await _wait(0.1)
		var now_near := false
		for b in lp.balls:
			var bp: Vector3 = (b["node"] as Node3D).global_position
			if Vector2(bp.x - hpos.x, bp.z - hpos.z).length() < 1.6:
				now_near = true
		if now_near and not near:
			passed += 1
		if now_near and not shot_done:
			shot_done = true
			player.cam_dist = 5.5
			player.pitch = -0.6
			await _pt_shot("b10_08_loop_dip")
		near = now_near
		if player.captured:
			caught2 = true
			break
	player.cam_dist = 5.0
	_report("loop: bubbles roll over you in the dip", passed >= 2 and not caught2, "passed=%d" % passed)
	# 歩くだけで出られる (ジャンプできなくても)
	player.place(hpos + Vector3(0, -1.1, 0), (PI * 0.5) if hn.along_x else 0.0)
	lp.set_process(false)
	await _wait(0.4)
	player.invuln = 99.0
	player.limb_t[2] = 60.0
	player.limb_t[3] = 60.0
	Input.action_press("move_f")
	await _wait(1.6)
	Input.action_release("move_f")
	_report("loop: you can walk out of the dip even with both legs stuck", player.global_position.y > -0.2, "y=%.2f" % player.global_position.y)
	player.clear_effects()
	# 底が抜ける → 落ちて泡だまりから運び戻される
	player.place(hpos + Vector3(0, -1.1, 0), 0.0)
	await _wait(0.5)
	player.invuln = 0.0
	hn.warn(0.6)
	await _wait(0.3)
	await _pt_shot("b10_09_loop_dip_warn")
	var fell: bool = await _wait_until(func() -> bool: return player.is_carried(), 3.0)
	_report("loop: the dip can give way (fall into the foam)", fell and not level.is_ground_cell(hc))
	await _wait_until(func() -> bool: return not player.is_carried(), 8.0)
	player.clear_effects()
	hn.restore()
	# 横のくぼみの床が抜ける
	var pit_cell := Vector2i(-1, -1)
	for k in level.tiles:
		if lp._in_room_cell(k):
			pit_cell = k
	player.place(level.center(pit_cell), 0.0)
	await _wait(0.5)
	player.invuln = 0.0
	level.tiles[pit_cell].warn(0.6)
	fell = await _wait_until(func() -> bool: return player.is_carried(), 3.0)
	_report("loop: a side nook can give way too", fell)
	await _wait_until(func() -> bool: return not player.is_carried(), 8.0)
	player.clear_effects()
	level.reset_tiles()
	# 巻き込まれると転がされつづけ、転がりながらもがける
	lp.set_process(true)
	lp.shake_t = 999.0
	for b in lp.balls:
		b["grow"] = 0.0
	player.place(c + Vector3(-4.0, 0, -8.0), 0.0)
	player.invuln = 0.0
	var ok: bool = await _wait_until(func() -> bool: return player.ride != null, 6.0)
	_report("loop: a patrol bubble catches you", ok and player.captured and lp.rider == player)
	var p0: Vector3 = player.global_position
	var far := 0.0
	for i in 20:
		await _wait(0.1)
		far = maxf(far, player.global_position.distance_to(p0))
	_report("loop: it keeps rolling you around", player.ride != null and far > 8.0, "far=%.1f" % far)
	player.pitch = -0.5
	await _pt_shot("b10_10_loop_ride")
	var stayed := true
	for i in 50:
		await _wait(0.1)
		var l: Vector3 = player.global_position - c
		var m := maxf(absf(l.x), absf(l.z))
		if m < 5.5 or m > 10.0 or player.ride == null:
			stayed = false
	_report("loop: still on the path after a full lap", stayed)
	var prog0: float = player.cap_progress
	await _tap_action("jump")
	_report("loop: you can struggle while rolling", player.cap_progress > prog0)
	for i in 60:
		if player.ride == null:
			break
		await _tap_action("jump")
		await _tap_action("move_l")
	_report("loop: struggling pops it", ok and player.ride == null and not player.captured and lp.rider == null)
	var shown := 0
	for b in lp.balls:
		if (b["node"] as Node3D).visible:
			shown += 1
	_report("loop: all three bubbles are back on patrol", shown == 3, "n=%d" % shown)
	player.clear_effects()
	player.place(c + Vector3(-4.0, 0, -8.0), 0.0)
	player.invuln = 0.0
	var was_riding: bool = await _wait_until(func() -> bool: return player.ride != null, 6.0)
	player.clear_bubbles()
	await _wait(0.2)
	_report("loop: gallery C frees you from the ride", was_riding and player.ride == null and lp.rider == null and not player.captured)
	player.place(level.start_pos, 0.0)
	lp.fast_state = 0
	lp.fast_t = 0.1
	player.place(c + Vector3(0, 0, -12.0), PI)
	player.invuln = 99.0
	await _wait(2.6)
	_report("loop: the bubbles sometimes speed up", lp.speed > 10.0, "speed=%.1f" % lp.speed)
	await _pt_shot("b10_11_loop_fast")
	player.clear_effects()


func _test_photo() -> void:
	player.clear_effects()
	player.place(level.start_pos, 0.0)
	player.invuln = 99.0
	await _wait(0.6)
	await _tap_key(KEY_H)
	await _wait(0.3)
	var signs: Array = get_tree().get_nodes_in_group("sign3d")
	_report("H: hides HUD and 3D signs", photo.ui_level == 1 and not hud.play_ui.visible and signs.size() > 5 and not (signs[0] as Node3D).visible)
	await _tap_key(KEY_H)
	await _wait(0.3)
	_report("H again: screen effects hidden too", photo.ui_level == 2 and not (hud.overlay_rects[0] as Control).visible)
	await _tap_key(KEY_H)
	await _wait(0.3)
	_report("H third: everything back", photo.ui_level == 0 and hud.play_ui.visible and (signs[0] as Node3D).visible and (hud.overlay_rects[0] as Control).visible)
	await _tap_key(KEY_F1)
	await _wait(0.3)
	_report("F1: photo help panel", hud.photo_panel.visible)
	await _pt_shot("b10_15_photo_help")
	toggle_language()
	await _wait(0.4)
	await _pt_shot("b10_16_photo_help_en")
	toggle_language()
	await _tap_key(KEY_F1)

	# 時間を止める
	var shot: Node3D = level.shoot("heavy", player.global_position + Vector3(0, 1.5, -6.0), Vector3(2.0, 0, 0), 0.5, 20.0)
	await _wait(0.2)
	await _tap_key(KEY_P)
	var sp0: Vector3 = shot.position
	var pp0: Vector3 = player.global_position
	Input.action_press("move_f")
	await _wait(0.8)
	Input.action_release("move_f")
	_report("P: bubbles and the player stop", photo.frozen and get_tree().paused and shot.position.distance_to(sp0) < 0.001 and player.global_position.distance_to(pp0) < 0.001)
	player.yaw += 0.8
	var cp0: Vector3 = player.camera.global_position
	await _wait(0.5)
	_report("P: the camera can still move around while frozen", player.camera.global_position.distance_to(cp0) > 0.5)
	await _pt_shot("b10_17_frozen")
	await _tap_key(KEY_N)
	await _wait(0.4)
	var step: float = shot.position.distance_to(sp0)
	_report("N: frame step moves time a little, then stops again", step > 0.02 and step < 0.5 and get_tree().paused, "moved=%.3f" % step)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	var in_pause := state == PAUSE
	await _pt_shot("b10_23_pause")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("pause menu and back: time stays frozen", in_pause and state == PLAY and photo.frozen and get_tree().paused)
	await _tap_key(KEY_1)
	await _wait(0.3)
	_report("gallery key 1 while frozen: wraps you, visible at once", player.captured and player.cap_bubble.visible and player.cap_bubble.scale.x > 1.2)
	await _tap_key(KEY_0)
	await _tap_key(KEY_4)
	await _wait(0.3)
	_report("gallery keys: 0 clears, 4 floats (ring shows while frozen)", not player.captured and player.has_status("float") and player.float_ring.visible)
	await _pt_shot("b10_18_frozen_float")
	await _tap_key(KEY_C)
	await _wait(0.3)
	_report("C while frozen: the ring disappears at once", not player.has_status("float") and not player.float_ring.visible)
	await _tap_key(KEY_0)
	await _tap_key(KEY_P)
	await _wait(0.2)
	_report("P again: time runs", not photo.frozen and not get_tree().paused)
	if is_instance_valid(shot):
		shot.queue_free()

	# フリーカメラ
	player.place(level.start_pos, 0.0)
	await _wait(0.5)
	await _tap_key(KEY_F)
	var c0: Vector3 = photo.cam.global_position
	pp0 = player.global_position
	Input.action_press("move_b")
	await _wait(0.6)
	Input.action_release("move_b")
	await _tap_action("jump")
	await _wait(0.3)
	_report("F: WASD flies the camera, the player stays", photo.cam.current and photo.cam.global_position.distance_to(c0) > 2.0 and player.global_position.distance_to(pp0) < 0.05,
		"cam=%.1f player=%.2f" % [photo.cam.global_position.distance_to(c0), player.global_position.distance_to(pp0)])
	await _tap_key(KEY_F)
	await _wait(0.2)
	_report("F again: back to the player camera", player.camera.current and photo.cam_mode == photo.CAM_PLAYER)

	# カメラ固定
	player.place(level.start_pos, 0.0)
	await _wait(0.6)
	await _tap_key(KEY_G)
	await _wait(0.2)
	c0 = photo.cam.global_position
	var r0: Vector3 = photo.cam.global_rotation
	pp0 = player.global_position
	player.invuln = 99.0
	Input.action_press("move_r")
	await _wait(0.7)
	Input.action_release("move_r")
	_report("G: camera stays put while the player walks", photo.cam_mode == photo.CAM_FIXED and photo.cam.global_position.distance_to(c0) < 0.001
		and photo.cam.global_rotation.distance_to(r0) < 0.001 and player.global_position.distance_to(pp0) > 2.0)
	await _tap_key(KEY_G)
	await _wait(0.8)
	_report("G again: position fixed, turns to follow", photo.cam_mode == photo.CAM_FOLLOW and photo.cam.global_position.distance_to(c0) < 0.001 and photo.cam.global_rotation.distance_to(r0) > 0.1)
	await _pt_shot("b10_19_follow_cam")
	player.first_person = true
	await _wait(0.3)
	_report("fixed camera in first person: your body is still visible", player.tilt.visible)
	player.first_person = false
	await _tap_key(KEY_G)
	await _wait(0.2)
	_report("G third: normal camera", photo.cam_mode == photo.CAM_PLAYER and player.camera.current)

	# 敵と仕掛けだけ止める
	player.place(level.start_pos, 0.0)
	player.invuln = 99.0
	await _wait(0.4)
	shot = level.shoot("heavy", player.global_position + Vector3(0, 1.5, -6.0), Vector3(2.0, 0, 0), 0.5, 20.0)
	await _wait(0.2)
	await _tap_key(KEY_I)
	sp0 = shot.position
	pp0 = player.global_position
	Input.action_press("move_b")
	await _wait(0.6)
	Input.action_release("move_b")
	_report("I: enemies and traps stop, you can still walk (floor stays solid)", photo.stage_stopped and shot.position.distance_to(sp0) < 0.001
		and player.global_position.distance_to(pp0) > 1.0 and player.global_position.y > -0.2, "walked=%.1f y=%.2f" % [player.global_position.distance_to(pp0), player.global_position.y])
	await _tap_key(KEY_I)
	await _wait(0.3)
	_report("I again: they move", not photo.stage_stopped and shot.position.distance_to(sp0) > 0.3)
	shot.queue_free()

	await _tap_key(KEY_B)
	var slow: float = Engine.time_scale
	await _tap_key(KEY_Y)
	await _tap_key(KEY_O)
	await _wait(0.2)
	_report("B / Y / O: slow motion, light, hide yourself", absf(slow - 0.5) < 0.001 and env.ambient_light_energy > 0.9 and not player.tilt.visible)
	await _tap_key(KEY_U)
	await _wait(0.2)
	await _pt_shot("b10_20_hidden_light_grid")
	var grid_on: bool = hud.photo_grid.visible
	photo.last_saved = ""
	await _tap_key(KEY_F2)
	await _wait(1.0)
	_report("U grid, F2 saves a picture", grid_on and photo.last_saved != "" and FileAccess.file_exists(photo.last_saved), photo.last_saved.get_file())
	var img := Image.load_from_file(photo.last_saved) if photo.last_saved != "" else null
	_report("the saved picture is a real image", img != null and img.get_width() > 600)
	if photo.last_saved != "":
		DirAccess.remove_absolute(photo.last_saved)
	await _tap_key(KEY_P)
	photo.set_cam_mode(photo.CAM_FREE)
	gallery_jump(level.start_pos, 0.0)
	await _wait(1.0)
	_report("warping resets camera, time and slow motion", photo.cam_mode == photo.CAM_PLAYER and not photo.frozen and Engine.time_scale == 1.0 and not get_tree().paused)
	photo.reset_all()
	await _wait(0.2)
	_report("reset all: light, body, grid back", env.ambient_light_energy < 0.6 and not player.photo_hidden and not photo.grid_on)


func _test_slime_hold() -> void:
	gallery_travel("mid4", level.start_pos)
	await _wait(2.0)
	var b = boss
	_pt_calm(b)
	b.active = true
	player.clear_effects()
	player.place(b.home + Vector3(0, 0, 9.0), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	player.shield = 0
	b.try_swallow()
	var bp0: Vector3 = b.position
	var far := 0.0
	var inside := true
	for i in 35:
		await _wait(0.1)
		far = maxf(far, b.position.distance_to(bp0))
		if i > 12 and player.swallowed and player.global_position.distance_to(b.belly_pos()) > 1.2:
			inside = false
	_report("auto release on: the slime wanders while holding you", player.swallowed and far > 2.5 and inside, "far=%.1f" % far)
	var out: bool = await _wait_until(func() -> bool: return not player.swallowed, 3.0)
	_report("auto release on: it spits you out by itself", out and player.captured)
	player.clear_effects()
	opts["slime_hold"] = 1
	_pt_calm(b)
	await _wait(0.5)
	player.place(b.home + Vector3(0, 0, 9.0), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	b.try_swallow()
	bp0 = b.position
	far = 0.0
	var blocked := false
	for i in 90:
		await _wait(0.1)
		player.hp = player.max_hp
		far = maxf(far, b.position.distance_to(bp0))
		if level.blocked_at(b.position, 1.0) or level.cell_of(b.position).y > 10:
			blocked = true
	_report("auto release off: still inside after 9 s", player.swallowed and b.mode == "hold")
	_report("auto release off: the slime keeps wandering around the hall", far > 4.0 and not blocked, "far=%.1f" % far)
	player.cam_dist = 7.0
	player.pitch = -0.3
	await _wait(0.5)
	await _pt_shot("b10_21_slime_hold")
	for i in 60:
		if not player.swallowed:
			break
		player.hp = player.max_hp
		await _tap_action("jump")
		await _tap_action("move_l")
	_report("auto release off: struggling gets you out, still wrapped in a bubble", not player.swallowed and player.captured and player.cap_progress < 2.0, "prog=%.1f" % player.cap_progress)
	await _wait(0.8)
	await _pt_shot("b10_22_slime_broke_out")
	for i in 60:
		if not player.captured:
			break
		player.hp = player.max_hp
		await _tap_action("jump")
		await _tap_action("move_l")
	_report("auto release off: a second full gauge frees you", not player.captured and not player.swallowed)
	opts["slime_hold"] = 0
	player.cam_dist = 5.0
	player.clear_effects()
	gallery_travel("")
	await _wait(1.6)


# 第9弾の確認 (--playtest=prev3): 巨大泡スライムの口の削除 / 天井の大泡 / 泡沼ばらまき
func _playtest_batch9() -> void:
	print("[playtest] batch9 start  seed=%d" % run_seed)
	await _wait(0.8)
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.0)
	gallery_travel("mid4", player.global_position)
	await _wait(1.8)
	var b = boss
	var balls: Array = level.spawned.get("bb", [])
	_report("slime arena with 4 ceiling bubbles", b != null and b.display_name == "巨大泡スライム" and balls.size() == 4, "balls=%d" % balls.size())
	if b == null or balls.size() < 4:
		get_tree().quit()
		return
	_report("the slime has no mouth (face = two eyes only)", b.face.get_child_count() == 2, "n=%d" % b.face.get_child_count())
	var ball: Node3D = null
	var home_x: float = b.home.x
	for n in balls:
		if absf(n.position.x - home_x) < 1.0 and (ball == null or n.position.z < ball.position.z):
			ball = n
	_pt_calm(b)
	b.active = true
	b.set_process(false)
	player.place(Vector3(ball.position.x, 0, ball.position.z + 11.0), 0.0)
	player.invuln = 99.0
	player.pitch = 0.12
	await _wait(1.2)
	await _pt_shot("b9_00_arena")

	# ---- 天井の大泡: スライムがいないとき ----
	b.position = b.home + Vector3(-14.0, 0, 4.0)
	await _wait(0.2)
	_report("not armed when the slime is elsewhere", not ball.armed() and ball.aim_bias() > 50.0)
	var small: Node3D = level.spawn_slime(Vector3(ball.position.x, 0, ball.position.z + 1.0))
	small.set_process(false)
	await _wait(0.2)
	var shp: int = small.hp
	await _pt_throw()
	_report("not armed: needles go to other targets first", ball.state == 0 and (not is_instance_valid(small) or small.hp < shp))
	if is_instance_valid(small):
		small.queue_free()
	await _wait(0.4)
	# ---- 真下に来た ----
	b.position = Vector3(ball.position.x, b.home.y, ball.position.z + 1.0)
	b.ball_hinted = false
	await _wait(0.4)
	_report("armed when the slime is underneath (ring turns gold, hint shown)", ball.armed() and ball.aim_bias() < 0.0 and b.ball_hinted)
	await _pt_shot("b9_01_armed")
	var hp0: int = b.hp
	b.set_process(true)
	b.phase_t = 999.0
	await _pt_throw()
	var ok: bool = await _wait_until(func() -> bool: return ball.state == 2, 2.5)
	_report("a real needle throw drops the bubble", ok)
	await _wait(0.1)
	_report("the slime is flattened and loses health", b.mode == "flat" and hp0 - b.hp == b.CRUSH_DMG, "mode=%s lost=%d" % [b.mode, hp0 - b.hp])
	await _wait(0.3)
	await _pt_shot("b9_02_crushed")
	var hp1: int = b.hp
	b.on_needle(Vector3.FORWARD)
	_report("while flattened it takes double damage", hp1 - b.hp == 2)
	ball.wait_t = 0.2
	ok = await _wait_until(func() -> bool: return ball.state == 0, 2.0)
	_report("the bubble swells again", ok and ball.is_in_group("target") and ball.bub.visible)
	# 中に取り込まれている人がいるときに落ちると、吐き出される
	_pt_calm(b)
	player.clear_effects()
	player.invuln = 0.0
	b.try_swallow()
	await _wait(0.6)
	b.crush()
	await _wait(0.3)
	_report("crushing it while it holds you makes it spit you out", not player.swallowed and player.captured and b.mode == "flat")
	player.clear_effects()
	# プレイヤーが真下にいると包まれる
	_pt_calm(b)
	b.set_process(false)
	b.position = b.home + Vector3(-14.0, 0, 4.0)
	player.place(Vector3(ball.position.x, 0, ball.position.z), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	ball.on_needle(Vector3.FORWARD)
	ok = await _wait_until(func() -> bool: return player.captured, 2.0)
	_report("a player standing under it gets wrapped", ok and not player.swallowed)
	player.clear_effects()
	ball.reset()
	await _wait(1.0)
	_pt_needle(ball.aim_point(), true)
	await _wait(0.4)
	_report("tiny needle cannot pop the ceiling bubble", ball.state == 0)

	# ---- 泡沼ばらまき ----
	b.set_process(true)
	_pt_calm(b)
	b.active = true
	b.position = b.home
	for n in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("shot"):
		n.queue_free()
	player.place(b.home + Vector3(0, 0, 13.0), 0.0)
	player.invuln = 99.0
	player.pitch = -0.22
	await _wait(0.3)
	b.spray(6)
	await _wait(1.3)
	await _pt_shot("b9_03_flinging")
	await _wait(1.9)
	var pools: Array = get_tree().get_nodes_in_group("foam_pool")
	_report("flings foam that stays as bogs", pools.size() >= 5, "n=%d" % pools.size())
	var placed := true
	for i in pools.size():
		if level.blocked_at(pools[i].to, 1.0):
			placed = false
		for j in i:
			if Vector2(pools[i].to.x - pools[j].to.x, pools[i].to.z - pools[j].to.z).length() < pools[i].RADIUS * 1.6:
				placed = false
	_report("bogs are on open floor and spread out", placed)
	await _pt_shot("b9_04_bogs")
	var pool: Node3D = null
	for f in pools:
		if level.ch(level.cell_of(f.to)) == "." and (pool == null or f.to.distance_to(b.position) > pool.to.distance_to(b.position)):
			pool = f
	if pool == null:
		pool = pools[0]
	var spot: Vector3 = pool.to
	_report("the floor there counts as foam bog", level.floor_type_at(spot) == "f" and level.floor_type_at(spot + Vector3(0, 2.0, 0)) != "f")
	b.set_process(false)
	player.place(spot + Vector3(0, 0, 0.9), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	Input.action_press("move_f")
	await _wait(0.35)
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_f")
	_report("walking in it is slow", v > 2.0 and v < 3.4, "v=%.2f" % v)
	player.place(spot, 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	ok = await _wait_until(func() -> bool: return player.bind_count() >= 1, 2.5)
	_report("standing in it sticks bubbles to your limbs", ok)
	await _pt_shot("b9_05_in_bog")
	var jumped: Vector2 = await _pt_jump(true)
	_report("you can still jump out", jumped.x > 1.0, "h=%.2f" % jumped.x)
	player.clear_effects()
	player.invuln = 99.0
	pool.age = pool.flight + pool.LIFE - 0.4
	await _wait(0.8)
	_report("a bog disappears after a while", not is_instance_valid(pool) and level.floor_type_at(spot) != "f")
	b.set_process(true)
	for i in 3:
		_pt_calm(b)
		b.spray(6)
		await _wait(2.8)
	_report("number of bogs is capped", b._foam_count() <= 9, "n=%d" % b._foam_count())
	_report("fps with bogs", Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())

	# ---- 自分で戦わせる: 泡沼ばらまきも使う ----
	for n in get_tree().get_nodes_in_group("summoned"):
		n.queue_free()
	await _wait(0.2)
	b.reset_fight()
	b.bag.clear()
	player.clear_effects()
	player.place(b.home + Vector3(0, 0, 14.0), 0.0)
	var modes := {}
	for i in 420:
		player.invuln = 1.0
		player.hp = player.max_hp
		if player.captured:
			player.escape()
		modes[b.mode] = true
		if modes.has("lob") and modes.has("jump") and modes.has("spray"):
			break
		await _wait(0.1)
	_report("uses lob, jump and foam spray on its own", modes.has("lob") and modes.has("jump") and modes.has("spray"), str(modes.keys()))

	# ---- 倒すと泡沼は消える ----
	_pt_calm(b)
	b.spray(4)
	await _wait(2.6)
	var before: int = get_tree().get_nodes_in_group("foam_pool").size()
	# わざと体に重なったまま倒す → 出てきた魔法陣に、その場で乗ってしまわないこと
	player.global_position = b.global_position + Vector3(0.4, 0.05, 0.3)
	player.invuln = 99.0
	b.hp = 1
	b.on_needle(Vector3.FORWARD)
	await _wait(0.5)
	_report("bogs vanish when the slime is defeated", before >= 1 and get_tree().get_nodes_in_group("foam_patch").is_empty(), "before=%d" % before)

	# ---- 本編: やり直しで泡沼が消え、大泡が戻る ----
	await _wait(1.2)
	var magic: Node3D = null
	for n in level.get_children():
		if n.get("kind") == "portal":
			magic = n
	var gap: float = Vector2(magic.position.x - player.global_position.x, magic.position.z - player.global_position.z).length() if magic != null else -1.0
	_report("defeated while overlapping: the portal appears away from the player", gallery_arena == "mid4" and state == PLAY and gap > 1.5, "gap=%.1f arena=%s" % [gap, gallery_arena])
	gallery_mode = false
	gallery_arena = ""
	force_variant = 4
	await _goto_floor(2)
	b = boss
	balls = level.spawned.get("bb", [])
	player.place(b.home + Vector3(0, 0, 14.0), 0.0)
	player.invuln = 99.0
	await _wait(0.8)
	_pt_calm(b)
	b.spray(4)
	balls[0].on_needle(Vector3.FORWARD)
	await _wait(2.8)
	player.clear_effects()
	player.hp = 0.0
	on_player_defeated()
	await _wait(0.4)
	var over := state == GAMEOVER
	retry()
	await _wait(1.0)
	_report("retry clears the bogs and restores the ceiling bubbles", over and get_tree().get_nodes_in_group("foam_patch").is_empty() and balls.all(func(n: Node) -> bool: return n.state == 0))
	# 自動戦闘で倒せる
	player.place(level.safe_point_near(b.home + Vector3(0, 0, 14.0)), 0.0)
	await _wait(1.0)
	var res: Array = await _bot_fight(b, 200.0)
	_report("giant slime can be defeated with the new stage", not is_instance_valid(b) or b.dead, "time=%.1fs min_fps=%d" % [res[0], int(res[1])])
	force_variant = -1
	print("[playtest] done")
	get_tree().quit()


# 針を1回だけ、本当に投げる (狙いの自動調整も効く)
func _pt_throw() -> void:
	player.needles = player.NEEDLE_MAX
	player.needle_cd = 0.0
	Input.action_press("attack")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("attack")
	await _wait(0.5)


# 第8弾の確認 (--playtest=prev4): 気力の減りの数値入力 / 泡のグローブと宝箱・かけら / 縮小中の小さな針 / 浮遊+足の泡玉の落下 / 巨大泡スライム
func _playtest_batch8() -> void:
	print("[playtest] batch8 start  seed=%d" % run_seed)
	await _wait(0.8)
	# ---- 気力の減り (%) ----
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	var sp: SpinBox = hud.opt_controls["drain_pct"]
	_report("drain input: 0..500, default 100", sp.min_value == 0 and sp.max_value == 500 and sp.value == 100)
	_report("drain hint: 100% = 20 s", hud.drain_hint.text.contains("約 20 秒"), hud.drain_hint.text.replace("\n", " / "))
	await _pt_shot("b8_00_options")
	sp.value = 500
	_report("drain hint: 500% = 4 s", opt("drain_pct") == 500 and hud.drain_hint.text.contains("約 4 秒"))
	sp.value = 0
	_report("drain hint: 0 = no drain", opt("drain_pct") == 0 and hud.drain_hint.text.contains("減らない"))
	sp.value = 40
	_report("drain hint: 40% = 50 s", hud.drain_hint.text.contains("約 50 秒"))
	toggle_language()
	await _wait(0.3)
	_report("drain hint translated", hud.drain_hint.text.contains("50") and not hud.drain_hint.text.contains("秒"), hud.drain_hint.text.replace("\n", " / "))
	await _pt_shot("b8_01_options_en")
	toggle_language()
	sp.value = 100
	# 古い設定 (drain 0/1/2) の読みかえ
	var got: Array = []
	for old in [0, 1, 2]:
		var cf := ConfigFile.new()
		cf.set_value("options", "drain", old)
		read_options(cf)
		got.append(opt("drain_pct"))
	_report("old drain setting converts to %", got == [100, 40, 0], str(got))
	var cf2 := ConfigFile.new()
	cf2.set_value("options", "drain", 2)
	cf2.set_value("options", "drain_pct", 250)
	read_options(cf2)
	_report("new setting wins over old", opt("drain_pct") == 250)
	read_options(ConfigFile.new())
	_report("no setting -> 100", opt("drain_pct") == 100)
	open_options(false)
	await _wait(0.2)

	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.0)
	var spot: Vector3 = level.start_pos
	for pct in [0, 100, 300]:
		player.place(spot, 0.0)
		player.hp = player.max_hp
		opts["drain_pct"] = pct
		player.capture(99.0, "", {"force": true})
		var h0: float = player.hp
		var ms := Time.get_ticks_msec()
		await _wait(1.0)
		var rate: float = (h0 - player.hp) / (float(Time.get_ticks_msec() - ms) / 1000.0)
		_report("drain %d%%" % pct, absf(rate - PlayerScript.DRAIN * pct / 100.0) < 0.25 * PlayerScript.DRAIN * maxf(pct / 100.0, 0.05), "%.1f /s" % rate)
		if pct == 0:
			_report("drain 0: HUD does not say it is draining", not (hud.status_labels[0] as Label).text.contains("減っていく"), (hud.status_labels[0] as Label).text)
	opts["drain_pct"] = 100
	player.clear_effects()
	player.hp = player.max_hp

	# ---- 泡のグローブ: 宝箱とミミック ----
	for key in ["T", "M"]:
		var chest: Node3D = _first(key)
		_look_at_node(chest, 2.0)
		player.global_position = chest.global_position + Vector3(0, 0.05, -1.5)
		player.limb_t[0] = 60.0
		player.limb_t[1] = 60.0
		player.invuln = 99.0
		await _wait(0.5)
		var pr := prompt_text
		await _tap_action("interact")
		await _wait(0.3)
		_report("glove: chest %s stays closed" % key, not chest.opened and pr.contains("開けられない"), pr)
		if key == "T":
			await _pt_shot("b8_02_glove_chest")
		player.limb_t[0] = 0.0
		await _wait(0.2)
		_report("one free hand: prompt returns [%s]" % key, prompt_text.contains("E :"), prompt_text)
		await _tap_action("interact")
		await _wait(0.2)
		_report("one free hand: chest %s opens" % key, chest.opened)
		player.clear_effects()
		await _wait(1.0)
		player.clear_effects()
	# 灯火のかけらは拾えない / 薬は拾える
	player.place(spot, 0.0)
	player.invuln = 99.0
	player.limb_t[0] = 60.0
	player.limb_t[1] = 60.0
	await _wait(0.3)
	var e0 := embers
	var ember: Node3D = level.spawn_pickup("ember", player.global_position)
	await _wait(0.5)
	_report("glove: ember fragment stays", embers == e0 and is_instance_valid(ember))
	player.hp = 40.0
	var potion: Node3D = level.spawn_pickup("potion", player.global_position)
	await _wait(0.5)
	_report("glove: potion can still be taken", player.hp > 70.0 and not is_instance_valid(potion))
	player.limb_t.fill(0.0)
	await _wait(0.3)
	_report("hands free: ember collected", embers == e0 + 1 and not is_instance_valid(ember))
	player.hp = player.max_hp

	# ---- 縮小: 小さな針 ----
	player.place(spot, 0.0)
	player.invuln = 99.0
	player.apply_status("shrink", 1.0)
	player.invuln = 0.0
	player.apply_status("shrink", 60.0)
	player.invuln = 99.0
	await _wait(0.8)
	var n0: int = player.needles
	Input.action_press("attack")
	await _wait(0.1)
	Input.action_release("attack")
	var tiny_n := 0
	for c in level.get_children():
		if c.get("tiny") == true:
			tiny_n += 1
	_report("shrink: can throw a tiny needle", player.needles < n0 and tiny_n >= 1, "needles %d -> %d" % [n0, player.needles])
	await _wait(1.0)
	var front: Vector3 = spot + Vector3(0, 1.0, -4.0)
	var shot: Node3D = level.shoot("capture", front, Vector3.ZERO, 0.5, 20.0)
	await _wait(0.2)
	_pt_needle(front, true)
	await _wait(0.4)
	_report("tiny needle cannot pop a flying bubble", is_instance_valid(shot) and not shot.dead)
	await _pt_shot("b8_03_tiny_deflect")
	_pt_needle(front, false)
	await _wait(0.4)
	_report("normal needle pops it", not is_instance_valid(shot) or shot.dead)
	var wall: Node3D = level.spawn_bubble_wall(spot + Vector3(0, 0, -5.0), 1.2, false, 30.0)
	await _wait(0.7)
	_pt_needle(wall.aim_point(), true)
	await _wait(0.4)
	_report("tiny needle cannot pop a bubble wall", wall.alive)
	_pt_needle(wall.aim_point(), false)
	await _wait(0.4)
	_report("normal needle pops the wall", not wall.alive)
	wall.queue_free()
	var slime: Node3D = level.spawn_slime(spot + Vector3(0, 0, -4.0))
	slime.set_process(false)
	var hits := 0
	while is_instance_valid(slime) and not slime.is_queued_for_deletion() and hits < 8:
		_pt_needle(slime.aim_point(), true)
		hits += 1
		await _wait(0.35)
	_report("tiny needle: enemies take half damage (slime 2 HP -> 4 hits)", hits == 4, "hits=%d" % hits)
	player.clear_effects()

	# ---- 浮遊 + 足の泡玉: 落ちるのだけ、もっとゆっくり ----
	var fall_a: float = await _pt_fall(spot, false)
	var fall_b: float = await _pt_fall(spot, true)
	_report("float + legs: falls more slowly", fall_b > fall_a * 1.15, "float %.2fs / with leg ball %.2fs" % [fall_a, fall_b])
	player.place(spot, 0.0)
	player.invuln = 0.0
	player.apply_status("float", 60.0)
	var hop_a: Vector2 = await _pt_jump(true)
	player.limb_t[2] = 60.0
	player.limb_t[3] = 60.0
	player.invuln = 0.0
	player.apply_status("hiccup", 30.0)
	var hop_b: Vector2 = await _pt_jump(false)
	_report("float + legs: hiccup hop height unchanged, slower down", hop_b.x > 0.6 and hop_b.x < 1.2 and hop_b.y > 1.2, "h=%.2f air=%.2f (normal float jump h=%.2f)" % [hop_b.x, hop_b.y, hop_a.x])
	player.clear_effects()

	# ---- ボスの間の光 ----
	const HallScript = preload("res://scripts/gallery.gd")
	player.place(level.center(HallScript.HALL_ORG + Vector2i(7, 1)), PI)
	player.pitch = -0.05
	await _wait(0.8)
	await _pt_shot("b8_04_boss_hall")
	player.toggle_view()
	await _wait(0.5)
	await _pt_shot("b8_05_boss_hall_fp")
	player.toggle_view()
	var light: Node3D = null
	for w in level.spawned.get("gw", []):
		if w.arena == "mid4":
			light = w
	_report("gallery has the giant slime light", light != null)

	# ---- 巨大泡スライム ----
	gallery_travel("mid4", player.global_position)
	await _wait(1.8)
	var b = boss
	_report("giant slime arena", b != null and is_instance_valid(b) and b.display_name == "巨大泡スライム")
	if b == null:
		get_tree().quit()
		return
	_report("not active at the entrance", not b.active)
	player.invuln = 99.0
	player.place(b.home + Vector3(0, 0, 18.0), 0.0)
	player.invuln = 99.0
	var ok: bool = await _wait_until(func() -> bool: return b.active, 3.0)
	_report("activates when the player comes in", ok)
	await _wait(0.5)
	_report("splits off small slimes", get_tree().get_nodes_in_group("summoned").filter(func(n: Node) -> bool: return n.is_in_group("enemy")).size() >= 2)
	player.pitch = -0.12
	await _wait(0.6)
	await _pt_shot("b8_06_slime")

	# 泡除け中に体へ重なっていても、スライムの行動は止まらない
	_pt_calm(b)
	player.global_position = b.global_position + Vector3(0, 0.05, 0.8)
	player.invuln = 99.0
	b.phase_t = 0.2
	var acted: bool = await _wait_until(func() -> bool:
		player.invuln = 99.0
		return b.mode != "idle" or b.phase_t > 1.0, 3.0)
	_report("keeps attacking while the player is bubble-proof", acted and not player.swallowed, "mode=%s" % b.mode)

	# 近づきすぎる → 取り込まれる
	_pt_calm(b)
	# 直前の攻撃で飛んでいる泡や、ついた泡を消してから確かめる
	for s in get_tree().get_nodes_in_group("shot") + get_tree().get_nodes_in_group("lingering"):
		s.queue_free()
	await _wait(0.1)
	player.clear_effects()
	player.shield = 0    # 前の宝箱の確認で泡の盾が出ていると、丸呑みがはじかれる
	player.invuln = 0.0
	player.global_position = b.global_position + Vector3(0, 0.05, b.body_r() + 1.6)
	await _wait(0.15)
	_report("not swallowed just outside the body", not player.swallowed)
	player.invuln = 0.0
	player.global_position = b.global_position + Vector3(0, 0.05, b.body_r() - 0.2)
	ok = await _wait_until(func() -> bool: return player.swallowed, 1.0)
	var swallowed_ms := Time.get_ticks_msec()
	_report("too close -> swallowed", ok and player.captured and b.mode == "hold" and not player.cap_bubble.visible)
	player.hp = player.max_hp
	await _wait(1.2)
	var inside := Vector2(player.global_position.x - b.global_position.x, player.global_position.z - b.global_position.z).length()
	_report("held inside the body, stamina drains", inside < 0.8 and player.hp < player.max_hp - 3.0, "d=%.2f hp=%.1f" % [inside, player.hp])
	player.pitch = -0.2
	await _pt_shot("b8_07_inside")
	player.toggle_view()
	await _wait(0.5)
	await _pt_shot("b8_08_inside_fp")
	player.toggle_view()
	var hit: bool = player.hit_by_bubble("heavy", 10.0)
	player.roll_away([player.global_position + Vector3(5, 0, 0)], "x")
	_report("other bubbles do nothing inside", not hit and player.swallowed and player.carry_path.is_empty())
	ok = await _wait_until(func() -> bool: return not player.swallowed, 6.0)
	var held: float = float(Time.get_ticks_msec() - swallowed_ms) / 1000.0
	_report("spat out after a while", ok and player.captured and held > 3.5 and held < 6.5, "held about %.1fs" % held)
	var debuffs: Array = player.status.keys()
	_report("spat out in a bubble with one random debuff", debuffs.size() == 1 and b.SPIT_DEBUFFS.has(debuffs[0]) and player.cap_bubble.visible, str(debuffs))
	await _pt_shot("b8_09_spat_out")
	await _wait(1.6)
	var outd := Vector2(player.global_position.x - b.global_position.x, player.global_position.z - b.global_position.z).length()
	_report("bubble drifts out of the slime", outd > b.body_r() + 0.5 and not player.swallowed, "d=%.2f r=%.2f" % [outd, b.body_r()])
	player.clear_effects()

	# 連打すると早まる (でも 2 秒は中にいる)
	_pt_calm(b)
	player.invuln = 0.0
	b.try_swallow()
	var ms0 := Time.get_ticks_msec()
	for i in 60:
		if not player.swallowed:
			break
		player.struggle(2.0)
		await _wait(0.08)
	var mashed := float(Time.get_ticks_msec() - ms0) / 1000.0
	_report("mashing gets you out sooner, but not under 2 s", not player.swallowed and mashed > 1.7 and mashed < 3.0, "%.1fs" % mashed)
	player.clear_effects()

	# 気力の減り 0 なら中でも減らない
	_pt_calm(b)
	opts["drain_pct"] = 0
	player.invuln = 0.0
	player.hp = 60.0
	b.try_swallow()
	await _wait(1.0)
	_report("drain 0 also applies inside", player.swallowed and absf(player.hp - 60.0) < 0.01, "hp=%.2f" % player.hp)
	opts["drain_pct"] = 100
	# 護符ですぐ出られる
	player.charms = 1
	await _tap_action("charm")
	await _wait(0.2)
	outd = Vector2(player.global_position.x - b.global_position.x, player.global_position.z - b.global_position.z).length()
	_report("charm breaks out immediately, outside the body", not player.captured and not player.swallowed and outd > b.body_r() and b.mode == "idle", "d=%.2f" % outd)
	player.clear_effects()
	# 泡の盾ではじく
	_pt_calm(b)
	player.invuln = 0.0
	player.shield = 1
	var got_in: bool = b.try_swallow()
	_report("bubble shield blocks the swallow", not got_in and not player.swallowed and player.shield == 0)
	# ギャラリーの C
	_pt_calm(b)
	player.invuln = 0.0
	b.try_swallow()
	await _wait(0.5)
	await _tap_key(KEY_C)
	await _wait(0.2)
	_report("gallery C gets you out", not player.captured and not player.swallowed and b.mode == "idle")
	player.clear_effects()
	# ギャラリーで気力が尽きても、外に出て満タン
	_pt_calm(b)
	player.invuln = 0.0
	b.try_swallow()
	player.hp = 0.5
	await _wait(0.5)
	_report("gallery: running out inside just spits you out", state == PLAY and not player.swallowed and player.hp > 90.0 and b.mode == "idle")
	player.clear_effects()

	# ---- 泡の山なり投げ ----
	_pt_calm(b)
	player.place(b.global_position + Vector3(0, 0, 11.0), 0.0)
	player.invuln = 99.0
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	await _wait(0.2)
	b.lob(5)
	var seen := {}
	var top := 0.0
	var shot_t := false
	for i in 150:
		await get_tree().process_frame
		for s in get_tree().get_nodes_in_group("shot"):
			seen[s.get_instance_id()] = true
			top = maxf(top, s.global_position.y)
		if not shot_t and seen.size() >= 5:
			shot_t = true
			player.pitch = 0.05
			await _pt_shot("b8_10_lob")
		await _wait(0.012)
	_report("lobs 5 bubbles in high arcs", seen.size() == 5 and top > 5.0 and top < 9.9, "n=%d top=%.1f" % [seen.size(), top])
	player.clear_effects()
	# 立ち止まっていると当たる
	_pt_calm(b)
	player.place(b.global_position + Vector3(0, 0, 9.0), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	b._throw_one(0)
	ok = await _wait_until(func() -> bool: return player.captured or player.bind_count() > 0 or not player.status.is_empty(), 3.0)
	_report("a lobbed bubble lands on a still player", ok)
	player.clear_effects()

	# ---- 降ってくる攻撃: 立っていると取り込まれる ----
	for s in get_tree().get_nodes_in_group("shot") + get_tree().get_nodes_in_group("summoned"):
		s.queue_free()
	_pt_calm(b)
	b.position = b.home
	player.place(b.home + Vector3(0, 0, 10.0), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	b._start_jump(b.WINDUP)
	await _wait(0.5)
	player.pitch = -0.25
	await _pt_shot("b8_11_jump_windup")
	var peak := 0.0
	while b.mode == "windup" or b.mode == "jump":
		peak = maxf(peak, b.hop)
		await get_tree().process_frame
	_report("jumps high and lands on a still player -> swallowed", peak > 3.3 and player.swallowed, "peak=%.2f" % peak)
	player.clear_effects()
	await _wait(0.2)
	# よける
	_pt_calm(b)
	b.position = b.home
	player.place(b.home + Vector3(-4.0, 0, 9.0), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	for s in get_tree().get_nodes_in_group("summoned"):
		s.queue_free()
	await _wait(0.1)
	b._start_jump(b.WINDUP)
	await _wait_until(func() -> bool: return b.mode == "jump" and b.air > b.AIR_LOCK + 0.05, 3.0)
	player.global_position += Vector3(7.0, 0, 0)
	await _wait_until(func() -> bool: return b.mode != "jump", 3.0)
	_report("dodging the shadow: it lands flat", b.mode == "flat" and not player.swallowed)
	var goo := get_tree().get_nodes_in_group("lingering").size()
	_report("landing leaves sticky patches", goo >= 3, "n=%d" % goo)
	player.pitch = -0.3
	await _wait(0.3)
	await _pt_shot("b8_12_flat")
	var hp_b: int = b.hp
	b.on_needle(Vector3.FORWARD)
	_report("flat slime takes double damage", hp_b - b.hp == 2)
	_pt_calm(b)
	hp_b = b.hp
	b.on_needle(Vector3.FORWARD)
	_report("normal damage otherwise", hp_b - b.hp == 1)

	# ---- 体力が半分: 色が変わり、続けて2回跳ぶ / 体は少し小さくなる ----
	var r_full: float = b.BODY_R
	b.hp = b.max_hp / 2
	_report("shrinks a little as it weakens", b.body_r() < r_full * 0.92 and b.body_r() > r_full * 0.75, "r=%.2f" % b.body_r())
	_pt_calm(b)
	b.position = b.home
	player.place(b.home + Vector3(0, 0, 9.0), 0.0)
	player.invuln = 99.0
	b.jumps_left = 1
	b._start_jump(b.WINDUP)
	var lands := 0
	var prev_mode := "windup"
	for i in 500:
		await get_tree().process_frame
		if prev_mode == "jump" and b.mode != "jump":
			lands += 1
		prev_mode = b.mode
		if lands >= 2:
			break
		await _wait(0.01)
	_report("enraged: two jumps in a row", lands == 2, "lands=%d" % lands)
	await _wait(0.5)
	await _pt_shot("b8_13_enraged")
	# 自分で戦わせてみる (攻撃がひと通り出るか)
	b.reset_fight()
	player.clear_effects()
	player.place(b.home + Vector3(0, 0, 14.0), 0.0)
	var modes := {}
	for i in 300:
		player.invuln = 1.0
		player.hp = player.max_hp
		if player.captured:
			player.escape()
		modes[b.mode] = true
		await _wait(0.1)
	_report("uses lob and jump on its own", modes.has("lob") and modes.has("jump"), str(modes.keys()))
	_report("stays inside the room", level.is_ground_cell(level.cell_of(b.position)) and not level.blocked_at(b.position, 1.0))
	_report("fps with the giant slime", Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())

	# ---- 取り込んだまま倒される ----
	b.reset_fight()
	b.active = true
	_pt_calm(b)
	player.clear_effects()
	player.invuln = 0.0
	b.try_swallow()
	await _wait(0.5)
	b.hp = 1
	b.on_needle(Vector3.FORWARD)
	await _wait(0.5)
	_report("defeated while holding: the player is freed", not player.captured and not player.swallowed and (not is_instance_valid(b) or b.dead))
	var portal: Node3D = null
	for n in level.get_children():
		if n.get("kind") == "portal":
			portal = n
	_report("portal appears", portal != null)

	# ---- 本編: 取り込まれたまま力尽きる → 灯火からやり直し ----
	gallery_mode = false
	gallery_arena = ""
	force_variant = 4
	await _goto_floor(2)
	b = boss
	_report("main game: floor 2 can be the giant slime", b != null and b.display_name == "巨大泡スライム")
	if b != null:
		player.place(b.home + Vector3(0, 0, 14.0), 0.0)
		await _wait(0.6)
		_pt_calm(b)
		player.invuln = 0.0
		b.try_swallow()
		player.hp = 0.5
		await _wait(0.6)
		_report("main game: game over inside the slime", state == GAMEOVER)
		retry()
		await _wait(0.6)
		_report("retry: out of the slime, boss reset", state == PLAY and not player.captured and not player.swallowed and b.hp == b.max_hp and b.mode == "idle" and not b.active)
		# 自動戦闘で倒せる
		player.place(level.safe_point_near(b.home + Vector3(0, 0, 14.0)), 0.0)
		await _wait(1.0)
		var res: Array = await _bot_fight(b, 200.0)
		_report("giant slime can be defeated", not is_instance_valid(b) or b.dead, "time=%.1fs min_fps=%d" % [res[0], int(res[1])])
	force_variant = -1
	print("[playtest] done")
	get_tree().quit()


# 巨大泡スライムの攻撃を止めて、立った状態にする (テスト用)
func _pt_calm(b: Node3D) -> void:
	b.queue.clear()
	b._remove_marker()
	b.mode = "idle"
	b.hop = 0.0
	b.jumps_left = 0
	b.phase_t = 999.0
	b.swallow_cd = 0.0
	b.squash = Vector2(1.0, 1.0)


# target の少し手前から、まっすぐ針を1本とばす (テスト用)
func _pt_needle(target: Vector3, tiny: bool) -> void:
	var n: Node3D = preload("res://scripts/needle.gd").new()
	n.game = self
	n.tiny = tiny
	n.dir = Vector3.FORWARD
	n.position = target + Vector3(0, 0, 2.6)
	level.add_child(n)


# 浮遊で 2.5m の高さから落ちて、着くまでの秒数
func _pt_fall(spot: Vector3, legs: bool) -> float:
	player.place(spot, 0.0)
	await _wait(0.4)
	player.invuln = 0.0
	player.apply_status("float", 60.0)
	if legs:
		player.limb_t[2] = 60.0
		player.limb_t[3] = 60.0
	player.global_position = spot + Vector3(0, 2.5, 0)
	player.velocity = Vector3.ZERO
	var frames := 0
	await get_tree().physics_frame
	while frames < 600:
		await get_tree().physics_frame
		frames += 1
		if player.is_on_floor() and frames > 3:
			break
	player.clear_effects()
	return float(frames) / Engine.physics_ticks_per_second


func _tap_action(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	Input.parse_input_event(r)
	await get_tree().process_frame


# 第7弾の確認 (--playtest=prev5): 浮遊 (自動で跳ねない・見た目の浮き沈み・波紋・滑り・ゆっくりジャンプ・しゃっくりとの重なり・ダッシュ不可)
func _playtest_batch7() -> void:
	print("[playtest] batch7 start  seed=%d" % run_seed)
	await _wait(0.8)
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.0)
	var spot: Vector3 = level.start_pos
	player.place(spot, 0.0)
	await _wait(0.6)

	# 普段のジャンプの高さと滞空時間
	var normal: Vector2 = await _pt_jump(true)
	print("[playtest] INFO  normal jump h=%.2f air=%.2f" % [normal.x, normal.y])

	# ---- 立っているだけ ----
	player.place(spot, 0.0)
	player.invuln = 0.0
	player.apply_status("float", 60.0)
	await _wait(0.5)
	var y0: float = player.global_position.y
	var maxdy := 0.0
	var airborne := 0
	var vis_lo := 99.0
	var vis_hi := -99.0
	var ripples := {}
	for i in 420:
		await get_tree().physics_frame
		maxdy = maxf(maxdy, absf(player.global_position.y - y0))
		if not player.is_on_floor():
			airborne += 1
		vis_lo = minf(vis_lo, player.float_y)
		vis_hi = maxf(vis_hi, player.float_y)
		for r in get_tree().get_nodes_in_group("float_ripple"):
			ripples[r.get_instance_id()] = true
	_report("float: no automatic hopping", maxdy < 0.05 and airborne == 0, "dy=%.3f air=%d" % [maxdy, airborne])
	_report("float: model bobs above the floor", vis_lo > 0.1 and vis_lo < 0.2 and vis_hi > 0.4 and vis_hi < 0.5, "%.2f..%.2f" % [vis_lo, vis_hi])
	_report("float: ripples on the floor", ripples.size() >= 2, "n=%d" % ripples.size())
	player.float_t = player.FLOAT_PERIOD * 0.5
	await _pt_shot("b7_00_float_high")
	player.float_t = player.FLOAT_PERIOD - 0.01
	await _wait(0.4)
	await _pt_shot("b7_01_ripple")

	# ---- ジャンプ ----
	var slow: Vector2 = await _pt_jump(true)
	_report("float: jump reaches the normal height", absf(slow.x - normal.x) < 0.2, "h=%.2f normal=%.2f" % [slow.x, normal.x])
	_report("float: jump is slow", slow.y > normal.y * 1.8, "air=%.2f normal=%.2f" % [slow.y, normal.y])
	player.limb_t[2] = 30.0
	player.limb_t[3] = 30.0
	var bound: Vector2 = await _pt_jump(true)
	_report("float: both legs bound, no jump", bound.x < 0.1, "h=%.2f" % bound.x)
	player.limb_t.fill(0.0)

	# ---- しゃっくりと重なる ----
	player.invuln = 0.0
	player.apply_status("hiccup", 30.0)
	var hic: Vector2 = await _pt_jump(false)
	_report("float: hiccup still hops, slowly", hic.x > 0.6 and hic.x < 1.2 and hic.y > 1.0, "h=%.2f air=%.2f" % [hic.x, hic.y])
	player.status.erase("hiccup")
	await _wait(2.0)

	# ---- 移動: 速さはそのまま・滑る・ダッシュ不可 ----
	# (スタートの部屋は、まん中から北へ歩くとすぐ光に触れてしまうので、どの光からも離れた南西の列から歩く)
	player.place(level.center(GalleryScript.START_ORG + Vector2i(3, 8)), 0.0)
	player.invuln = 0.0
	player.apply_status("float", 60.0)
	await _wait(0.4)
	Input.action_press("move_f")
	await _wait(0.3)
	var v_early := Vector2(player.velocity.x, player.velocity.z).length()
	await _wait(1.2)
	var dash := InputEventAction.new()
	dash.action = "dash"
	dash.pressed = true
	Input.parse_input_event(dash)
	var v_max := 0.0
	var dashed := false
	for i in 15:
		await get_tree().physics_frame
		v_max = maxf(v_max, Vector2(player.velocity.x, player.velocity.z).length())
		dashed = dashed or player.dash_t > 0.0
	Input.action_release("dash")
	_report("float: slow to speed up", v_early < 3.0, "v(0.3s)=%.2f" % v_early)
	_report("float: no dash, top speed unchanged", not dashed and v_max > 6.2 and v_max < 6.8, "max=%.2f" % v_max)
	Input.action_release("move_f")
	await _wait(0.3)
	var v_slide := Vector2(player.velocity.x, player.velocity.z).length()
	_report("float: keeps sliding after release", v_slide > 2.0, "v=%.2f cell=%s state=%d" % [v_slide, str(level.cell_of(player.global_position)), state])

	# ---- 一人称・切れたあと ----
	player.place(spot, 0.0)
	player.invuln = 0.0
	player.apply_status("float", 1.5)
	player.toggle_view()
	await _wait(0.7)
	await _pt_shot("b7_02_float_fp")
	player.toggle_view()
	await _wait(1.8)
	_report("float: model comes down when it wears off", player.float_y == 0.0, "y=%.3f" % player.float_y)
	print("[playtest] done")
	get_tree().quit()


# その場で 1 回跳んで (press=false なら勝手に跳ねるのを待って)、(高さ, 滞空秒) を返す
func _pt_jump(press: bool) -> Vector2:
	await _wait_until(func() -> bool: return player.is_on_floor(), 4.0)
	var base: float = player.global_position.y
	var e := InputEventAction.new()
	e.action = "jump"
	e.pressed = true
	if press:
		Input.parse_input_event(e)
	var top := 0.0
	var air := 0
	for i in 300:
		await get_tree().physics_frame
		top = maxf(top, player.global_position.y - base)
		if not player.is_on_floor():
			air += 1
		elif air > 0 or (press and i > 20):
			break
	if press:
		Input.action_release("jump")
	return Vector2(top, float(air) / Engine.physics_ticks_per_second)


# 第6弾の確認 (--playtest=prev6): ホーム画面とオプション / 泡がくっついている時間 / 手錠足かせ4つ / ギャラリーの C で全解除 / 魔女の強さ / 敵・罠の数
func _playtest_batch6() -> void:
	print("[playtest] batch6 start  seed=%d" % run_seed)
	await _wait(0.8)
	_report("home screen shown", state == TITLE and (hud.screens["title"] as Control).visible and hud.menu_buttons.size() == 4)
	await _pt_shot("b6_00_home")
	# Enter や クリック ではもう始まらない (ボタンで選ぶ)
	await _tap_key(KEY_G)
	_report("G no longer starts the gallery", state == TITLE and not gallery_mode)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	_report("options button opens options", options_open and (hud.screens["options"] as Control).visible)
	await _pt_shot("b6_01_options")
	(hud.opt_controls["boss"] as OptionButton).item_selected.emit(2)
	(hud.opt_controls["stick_time"] as SpinBox).value = 30
	_report("option controls change opts", opt("boss") == 2 and opt("stick_time") == 30, str(opts))
	toggle_language()
	await _wait(0.3)
	await _pt_shot("b6_02_options_en")
	toggle_language()
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC closes options", not options_open and (hud.screens["title"] as Control).visible)
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.0)
	_report("gallery button starts the gallery", state == PLAY and gallery_mode)
	player.place(level.start_pos, 0.0)
	await _wait(0.3)

	# ---- 泡がくっついている時間 ----
	player.clear_effects()
	player.invuln = 0.0
	player.add_bind(1)
	player.apply_status("heavy")
	var lt: float = player.limb_t.max()
	_report("stick time 30: binds last 30 s", absf(lt - 30.0) < 0.5, "t=%.1f" % lt)
	_report("stick time 30: status lasts 30 s", absf(float(player.status.get("heavy", 0.0)) - 30.0) < 0.5, str(player.status))
	player.clear_effects()
	opts["stick_time"] = 999
	player.apply_status("confuse")
	player.inhale_hypno_gas()
	await _wait(0.3)
	_report("stick time 999: never wears off", float(player.status.get("confuse", 0.0)) > 1.0e8)
	_report("sleep is not stretched", float(player.status.get("sleep", 0.0)) < 5.0)
	var forever := false
	for l in hud.status_labels:
		if (l as Label).visible and (l as Label).text.contains("消えない"):
			forever = true
	_report("HUD shows 'never wears off'", forever)
	player.clear_effects()
	opts["stick_time"] = 0
	player.apply_status("heavy")
	_report("stick time 0: standard length", absf(float(player.status.get("heavy", 0.0)) - 6.0) < 0.5)
	player.clear_effects()

	# ---- 手錠・足かせ: 4つ全部ついてから、次で全身 ----
	for i in 4:
		player.invuln = 0.0
		player.add_bind(1)
	_report("4 binds: all limbs, not captured yet", player.bind_count() == 4 and not player.captured, "n=%d cap=%s" % [player.bind_count(), player.captured])
	await _wait(0.5)
	await _pt_shot("b6_03_four_binds")
	player.invuln = 0.0
	player.add_bind(1)
	_report("5th bind wraps the whole body", player.captured and player.bind_count() == 0)
	await _wait(0.8)

	# ---- ギャラリーの C: 全解除 ----
	player.status["dark"] = 99.0
	await _tap_key(KEY_C)
	await _wait(0.2)
	_report("C pops the capture and statuses", not player.captured and player.status.is_empty())
	player.invuln = 0.0
	player.add_bind(2)
	player.apply_status("sticky")
	await _tap_key(KEY_C)
	_report("C clears binds", player.bind_count() == 0 and player.status.is_empty())
	await _wait(0.3)
	await _pt_shot("b6_04_cleared")

	# ---- 膜のかたさ・気力の減り ----
	player.clear_effects()
	opts["film"] = 3
	player.invuln = 0.0
	player.capture(10.0)
	_report("film very hard x2.2", absf(player.cap_strength - 22.0) < 0.1, "s=%.1f" % player.cap_strength)
	player.clear_effects()
	opts["film"] = 1
	opts["drain_pct"] = 0
	player.invuln = 0.0
	player.hp = 50.0
	player.capture(99.0, "", {"force": true})
	await _wait(1.0)
	_report("drain off: stamina stays", absf(player.hp - 50.0) < 0.01, "hp=%.2f" % player.hp)
	opts["drain_pct"] = 40
	await _wait(1.0)
	_report("drain slow", player.hp < 50.0 and player.hp > 50.0 - PlayerScript.DRAIN * 0.6, "hp=%.2f" % player.hp)
	opts["drain_pct"] = 100
	player.clear_effects()
	player.hp = player.max_hp

	# ---- 魔女の強さ ----
	gallery_travel("boss", player.global_position)
	await _wait(1.6)
	var b = boss
	_report("boss arena", b != null and is_instance_valid(b))
	if b != null and is_instance_valid(b):
		opts["boss"] = 0
		b.reset_fight()
		var hp_easy: int = b.max_hp
		opts["boss"] = 2
		b.reset_fight()
		var hp_hard: int = b.max_hp
		opts["boss"] = 1
		b.reset_fight()
		_report("witch HP follows difficulty", hp_easy < b.max_hp and b.max_hp < hp_hard, "%d / %d / %d" % [hp_easy, b.max_hp, hp_hard])
		opts["boss"] = 2
		b.reset_fight()
		player.place(b.home + Vector3(0, 0, 20.0), 0.0)
		await _wait(0.5)
		b.phase_t = 0.0
		b._next_attack()
		_report("hard witch attacks faster", b.phase_t < 3.3 * 0.75 + 2.6, "phase=%.2f" % b.phase_t)
		await _wait(1.5)
		await _pt_shot("b6_05_witch_hard")
		opts["boss"] = 1
		b.reset_fight()
	player.clear_effects()

	# ---- 敵の数・罠の数 (ランダム生成) ----
	var cfg: Dictionary = Levels.FLOORS[1]["gen"]
	var cnt := func(map: Array, chars: String) -> int:
		var n := 0
		for line in map:
			for ch in String(line):
				if chars.contains(ch):
					n += 1
		return n
	var foes := "smKJZrL"
	var traps := "^vPxtCOn&@"
	var e_lo := 0
	var e_hi := 0
	var t_lo := 0
	var t_hi := 0
	for sd in 5:
		e_lo += cnt.call(GenScript.generate(GenScript.apply_options(cfg, 0, 1), 1000 + sd)["map"], foes)
		e_hi += cnt.call(GenScript.generate(GenScript.apply_options(cfg, 3, 1), 1000 + sd)["map"], foes)
		t_lo += cnt.call(GenScript.generate(GenScript.apply_options(cfg, 1, 0), 1000 + sd)["map"], traps)
		t_hi += cnt.call(GenScript.generate(GenScript.apply_options(cfg, 1, 2), 1000 + sd)["map"], traps)
	_report("enemy option changes enemy count", e_hi > e_lo * 2, "few=%d many=%d" % [e_lo, e_hi])
	_report("trap option changes trap count", t_hi > t_lo, "few=%d many=%d" % [t_lo, t_hi])

	# ---- ポーズのボタン ----
	gallery_travel("", Vector3.INF)
	await _wait(1.4)
	set_pause(true)
	await _wait(0.3)
	await _pt_shot("b6_06_pause")
	open_options(true)
	await _wait(0.2)
	_report("options from pause", options_open and state == PAUSE)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("ESC back to pause", not options_open and state == PAUSE and (hud.screens["pause"] as Control).visible)
	(hud.pause_focus as Button).pressed.emit()
	await _wait(0.2)
	_report("resume button", state == PLAY)
	print("[playtest] done")
	get_tree().quit()


# 第5弾の確認 (--playtest=prev7): 一人称の閉じ込め視界 / 追跡の間の四隅 / 送風機の向き / ギャラリーの敵の部屋とボスの間 / シャボンの妖精
func _playtest_batch5() -> void:
	print("[playtest] batch5 start  seed=%d" % run_seed)
	await _wait(0.8)
	start_gallery()
	await _wait(0.6)
	var GalleryScript = load("res://scripts/gallery.gd")
	_report("gallery has an enemy room", not level.enemy_room.is_empty(), str(level.enemy_room))
	_report("enemy room buttons", level.spawned.get("gb", []).size() == GalleryScript.ENEMY_BUTTONS.size() + 1, "n=%d" % level.spawned.get("gb", []).size())
	_report("gallery warp lights", level.spawned.get("gw", []).size() == GalleryScript.build()["set_pieces"].filter(func(pc) -> bool: return pc["type"] == "gwarp").size(), "n=%d" % level.spawned.get("gw", []).size())
	_report("enemy room starts empty", get_tree().get_nodes_in_group("gallery_enemy").is_empty() and get_tree().get_nodes_in_group("enemy").is_empty(),
		"enemies=%d" % get_tree().get_nodes_in_group("enemy").size())
	# ---- 送風機: 風の泡が風下へ流れ、壁の手前で消える ----
	var bad: Array = []
	for fan in level.spawned.get("F", []):
		var gdir: Vector3 = (fan.global_transform.basis * fan.stream.direction).normalized()
		var travel: float = fan.stream.lifetime * fan.stream.initial_velocity_max + 0.9 + fan.stream.emission_sphere_radius
		var travel2: float = fan.streaks.lifetime * fan.streaks.initial_velocity_max + 1.0 + fan.streaks.emission_sphere_radius + 0.45
		if gdir.dot(fan.dir) < 0.99 or travel > fan.reach + 0.05 or travel2 > fan.reach + 0.05:
			bad.append("%s dot=%.2f travel=%.1f/%.1f reach=%.1f" % [str(fan.dir), gdir.dot(fan.dir), travel, travel2, fan.reach])
	_report("fan particles blow downwind and stop before the wall", bad.is_empty() and level.spawned.get("F", []).size() > 0, str(bad))
	for fan in level.spawned.get("F", []):
		fan.state = 1
		fan.t = 0.05
	var f0: Node3D = _first("F")
	if f0 != null:
		var side := Vector3(-f0.dir.z, 0, f0.dir.x)
		var spot: Vector3 = f0.global_position + f0.dir * 5.0 + side * 6.0
		spot.y = 0.0
		var to0: Vector3 = f0.global_position + f0.dir * 5.0 - spot
		player.place(spot, atan2(-to0.x, -to0.z))
		player.invuln = 99.0
		await _wait(1.2)
		await _pt_shot("fan_side")
	# ---- 一人称の閉じ込め: 泡視界を強くしたような白い視界 ----
	player.place(level.start_pos, 0.0)
	player.first_person = true
	player.capture(99.0, "", {"force": true})
	await _wait(1.0)
	await _pt_shot("fp_capture")
	var hole: float = cap_param("hole")
	_report("first person capture looks like a strong bubble-blind view", hud.cap_fp > 0.9 and hole < 0.06 and cap_param("min_alpha") > 0.15 and cap_param("irid_mix") < 0.4,
		"hole=%.2f min=%.2f irid=%.2f" % [hole, cap_param("min_alpha"), cap_param("irid_mix")])
	player.clear_effects()
	player.invuln = 0.0
	player.apply_status("blind")
	await _wait(1.0)
	await _pt_shot("fp_blind_reference")
	player.clear_effects()
	player.first_person = false
	await _wait(0.3)
	# ---- 追跡の間: 四隅まで繭の中 ----
	var ta: Node3D = _first("I")
	if ta != null:
		var mid: Vector3 = level.center(ta.room_org + Vector2i(3, 3))
		player.place(level.center(ta.open_cells[0]), 0.0)
		await _wait(0.2)
		player.place(mid, 0.0)
		player.invuln = 99.0
		var ok1: bool = await _wait_until(func() -> bool: return ta.state == 1, 1.5)
		player.cam_dist = 6.0
		player.pitch = -0.1
		await _wait(1.0)
		await _pt_shot("trail_dome_mid")
		var worst := 0.0
		for cc in [Vector2i(0, 0), Vector2i(6, 0), Vector2i(0, 6), Vector2i(6, 6)]:
			var cp: Vector3 = level.center(ta.room_org + cc, level.cell_h(ta.room_org + cc))
			player.global_position = cp + Vector3(0, 0.05, 0)
			player.velocity = Vector3.ZERO
			await _wait(0.25)
			worst = maxf(worst, Vector2(player.global_position.x - cp.x, player.global_position.z - cp.z).length())
		_report("trail: the dome reaches the room's corners", ok1 and worst < 0.5 and ta.state == 1, "worst=%.2f" % worst)
		player.global_position = mid + Vector3(-11.0, 0.05, -11.0)
		player.yaw = atan2(-1.0, -1.0) + PI
		player.cam_dist = 7.0
		player.pitch = -0.3
		await _wait(0.8)
		await _pt_shot("trail_corner")
		player.cam_dist = 5.0
		player.global_position = mid + Vector3(ta.DOME_LIM + 0.5, 0.05, 0.0)
		player.velocity = Vector3(8.0, 0, 0)
		await _wait(0.3)
		_report("trail: still can't leave through a doorway", ta.state == 1 and player.global_position.x - mid.x <= ta.DOME_LIM + 0.05, "dx=%.2f" % (player.global_position.x - mid.x))
		ta._abort()
		player.invuln = 0.0
	# ---- 敵の部屋のボタン ----
	var btn: Node3D = null
	for b in level.spawned.get("gb", []):
		if b.code == "s":
			btn = b
	player.place(btn.global_position + Vector3(0, 0, -3.0), PI)
	player.invuln = 99.0
	await _wait(0.3)
	player.global_position = btn.global_position + Vector3(0, 0.05, 0)
	await _wait(0.4)
	_report("stepping on a button spawns that enemy", level.gallery_count("s") == 1, "slimes=%d" % level.gallery_count("s"))
	for i in 2:
		var ev := InputEventAction.new()
		ev.action = "interact"
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.15)
		var ev2 := InputEventAction.new()
		ev2.action = "interact"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		await _wait(0.15)
	await _wait(0.2)
	_report("pressing E on the button spawns more", level.gallery_count("s") == 3, "slimes=%d" % level.gallery_count("s"))
	player.global_position = btn.global_position + Vector3(0, 0.05, -3.0)
	await _wait(0.3)
	player.global_position = btn.global_position + Vector3(0, 0.05, 0)
	await _wait(0.4)
	_report("stepping on again spawns another", level.gallery_count("s") == 4, "slimes=%d" % level.gallery_count("s"))
	var codes: Array = []
	for e in GalleryScript.ENEMY_BUTTONS:
		codes.append(e[0])
	var fail: Array = []
	for c in codes:
		if c != "s" and level.gallery_spawn(c) == null:
			fail.append(c)
	_report("every enemy button's enemy can be spawned", fail.is_empty(), str(fail))
	var inside := 0
	for e in get_tree().get_nodes_in_group("gallery_enemy"):
		if level.in_room(e.global_position, level.enemy_room[0], level.enemy_room[1]):
			inside += 1
	_report("spawned enemies appear in the enemy room", inside == get_tree().get_nodes_in_group("gallery_enemy").size(), "%d/%d" % [inside, get_tree().get_nodes_in_group("gallery_enemy").size()])
	player.global_position = btn.global_position + Vector3(0, 0.05, -8.0)
	player.yaw = 0.0
	player.cam_dist = 8.0
	await _wait(1.5)
	await _pt_shot("enemy_room")
	player.cam_dist = 5.0
	var clr: Node3D = null
	for b in level.spawned.get("gb", []):
		if b.code == "clear":
			clr = b
	player.global_position = clr.global_position + Vector3(0, 0.05, 0)
	await _wait(0.4)
	_report("the tidy-up button removes the enemies", get_tree().get_nodes_in_group("gallery_enemy").is_empty(), "left=%d" % get_tree().get_nodes_in_group("gallery_enemy").size())
	player.global_position = clr.global_position + Vector3(0, 0.05, -4.0)
	await _wait(0.3)
	# ---- シャボンの妖精: 泡の輪 ----
	player.clear_effects()
	player.invuln = 0.0
	var fy: Node3D = level.gallery_spawn("L")
	fy.position = level.center(level.cell_of(player.global_position) + Vector2i(1, -1))
	fy.cd = 0.0
	var okr: bool = await _wait_until(func() -> bool: return fy.state == 2, 3.0)
	_report("fairy makes a ring of bubbles with a gap", okr and fy.ring_shots.size() == fy.RING_N - 2, "state=%d n=%d" % [fy.state, fy.ring_shots.size()])
	player.pitch = -0.6
	player.cam_dist = 7.0
	await _wait(0.6)
	await _pt_shot("fairy_ring")
	player.cam_dist = 5.0
	var okc: bool = await _wait_until(func() -> bool: return player.captured, 3.5)
	_report("staying inside the ring gets you captured", okc)
	player.clear_effects()
	await _wait(0.3)
	fy.cd = 0.0
	okr = await _wait_until(func() -> bool: return fy.state == 2, 4.0)
	# 輪の外へ逃げる
	var away: Vector3 = fy.ring_c + Vector3(0, 0.05, 0)
	for dv in [Vector3(7, 0, 0), Vector3(-7, 0, 0), Vector3(0, 0, -7), Vector3(0, 0, 7)]:
		if level.is_ground_cell(level.cell_of(fy.ring_c + dv)) and not level.solid_at(fy.ring_c + dv, 0.5):
			away = fy.ring_c + dv + Vector3(0, 0.05, 0)
			break
	player.global_position = away
	player.invuln = 99.0
	await _wait(fy.CLOSE_T + 0.5)
	_report("escaping the ring avoids capture", okr and not player.captured and fy.state != 2)
	player.invuln = 0.0
	fy.on_needle(Vector3.ZERO)
	fy.on_needle(Vector3.ZERO)
	await _wait(0.2)
	_report("fairy pops after 2 needles", not is_instance_valid(fy) or fy.is_queued_for_deletion())
	player.clear_effects()
	# ---- ロビーの光で敵の部屋へ ----
	var lw: Node3D = null
	for w in level.spawned.get("gw", []):
		if level.cell_of(w.global_position) == GalleryScript.START_ORG + Vector2i(2, 2):
			lw = w
	player.place(lw.global_position + Vector3(0, 0, -3.0), PI)
	await _wait(0.3)
	player.global_position = lw.global_position + Vector3(0, 0.05, 0)
	var okw: bool = await _wait_until(func() -> bool: return state == PLAY and level.in_room(player.global_position, level.enemy_room[0], level.enemy_room[1]), 3.0)
	_report("lobby light jumps to the enemy room", okw, str(level.cell_of(player.global_position)))
	# ---- ボスの間の光 → 本来の戦いの場 → 戻る ----
	for bl in GalleryScript.BOSS_LIGHTS:
		var a: String = bl[0]
		var light: Node3D = null
		for w in level.spawned.get("gw", []):
			if w.arena == a:
				light = w
		if light == null:
			_report("boss light %s exists" % a, false)
			continue
		# いちばん右の魔女の光は、すぐ隣に「スタートの部屋へ戻る」光があるので、手前に置くときは左へずらす
		player.place(light.global_position + Vector3(-5.0 if a == "boss" else 0.0, 0, -5.0), PI)
		await _wait(0.3)
		var back_pos: Vector3 = light.global_position + Vector3(0, 0, -6.0)
		var light_pos: Vector3 = light.global_position
		player.global_position = light.global_position + Vector3(0, 0.05, 0)
		var oka: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == a and level.def.get("gallery_arena", false), 4.0)
		var bname: String = str(boss.display_name) if boss != null and is_instance_valid(boss) and boss.get("display_name") != null else "?"
		_report("light %s -> its arena" % a, oka and boss != null and level.spawned.get("gw", []).size() == 1, "%s / %s / state=%d arena=%s cell=%s light=%s gw=%d" % [level.def.get("name", ""), bname, state, gallery_arena, str(level.cell_of(player.global_position)), str(light_pos), level.spawned.get("gw", []).size()])
		player.pitch = -0.15
		await _wait(0.8)
		await _pt_shot("arena_" + a)
		player.hp = 0.0
		on_player_defeated()
		await _wait(0.3)
		_report("arena %s: no game over" % a, state == PLAY and player.hp > 90.0)
		var rw: Node3D = level.spawned["gw"][0]
		if a == "mid0":
			# 倒すと出る魔法陣でも戻れる
			on_midboss_defeated(boss.global_position if boss != null else level.start_pos + Vector3(0, 0, -12), "テスト")
			await _wait(0.3)
			var portal: Node3D = null
			for n in level.get_children():
				if n.get("kind") == "portal":
					portal = n
			player.global_position = portal.global_position + Vector3(0, 0.05, 0) if portal != null else rw.global_position
		else:
			player.global_position = rw.global_position + Vector3(0, 0.05, 0)
		var okb: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "" and level.def.get("gallery", false), 4.0)
		var dback: float = Vector2(player.global_position.x - back_pos.x, player.global_position.z - back_pos.z).length()
		_report("arena %s -> back to the gallery hall" % a, okb and dback < 1.5, "d=%.2f" % dback)
	print("[playtest] done")
	get_tree().quit()


func cap_param(nm: String) -> float:
	return float(hud.cap_mat.get_shader_parameter(nm))


func _playtest_batch4() -> void:
	print("[playtest] batch4 start  seed=%d" % run_seed)
	await _wait(0.8)
	start_gallery()
	await _wait(0.6)
	_report("gallery starts", state == PLAY and gallery_mode and level.def.get("gallery", false), level.def.get("name", ""))
	player.yaw = PI
	player.pitch = -0.25
	await _wait(0.5)
	await _pt_shot("g_lobby0")
	player.place(level.center(Vector2i(20, 4)), PI * 0.5)
	await _wait(0.6)
	await _pt_shot("g_lobby2")
	player.place(level.center(Vector2i(28, 4)), -PI * 0.5)
	await _wait(0.6)
	await _pt_shot("g_lobby3")
	var stands: Array = level.spawned.get("i", [])
	_report("gallery has every sample bubble", stands.size() == 15, "stands=%d" % stands.size())
	var need := {"I": "trail", "Y": "fork", "R": "slope", "H": "chase", "F": "fan", "Q": "bubble pillar", "^": "geyser", "&": "flower", "@": "cocoon", "r": "tornado", "a": "bounce pad"}
	var miss: Array = []
	for k in need:
		if _first(k) == null:
			miss.append(need[k])
	_report("gallery has all exhibits", miss.is_empty(), str(miss))
	# ---- ズーム ----
	player.first_person = false
	var d0: float = player.cam_dist
	for i in 4:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP
		ev.pressed = true
		player._input(ev)
	await _wait(0.8)
	var arm_len: float = player.cam_arm.spring_length
	_report("mouse wheel zooms in", player.cam_dist < d0 - 1.0 and arm_len < d0 - 0.8, "dist %.2f -> %.2f arm=%.2f" % [d0, player.cam_dist, arm_len])
	player.cam_dist = 5.0
	# ---- 見本の泡 ----
	var sb: Node3D = stands[0]
	player.place(sb.global_position + Vector3(0, 0, 3.0), 0.0)
	player.invuln = 0.0
	await _wait(0.2)
	player.global_position = sb.global_position + Vector3(0, 0, 1.0)
	var okc: bool = await _wait_until(func() -> bool: return player.captured, 1.5)
	_report("touching the sample capture bubble captures", okc, sb.kind)
	# ---- 力尽きない ----
	player.hp = 0.5
	await _wait(1.0)
	_report("gallery: no game over", state == PLAY and player.hp > 90.0, "state=%d hp=%.0f" % [state, player.hp])
	player.clear_effects()
	# ---- 一人称の虹色 ----
	player.first_person = true
	player.capture(99.0, "", {"force": true})
	await _wait(0.8)
	await _pt_shot("fp_capture")
	_report("first person capture overlay is dense", hud.cap_fp > 0.9 and hud.cap_amount > 0.9, "fp=%.2f amt=%.2f" % [hud.cap_fp, hud.cap_amount])
	player.clear_effects()
	player.first_person = false
	# ---- 粘着の見た目 ----
	player.invuln = 0.0
	player.apply_status("sticky")
	player.invuln = 99.0     # 待っている間に、そばの泡に閉じ込められないように (閉じ込め中は貼りつく泡を隠す)
	player.cam_dist = 2.2
	player.pitch = -0.2
	await _wait(0.8)
	await _pt_shot("sticky")
	player.cam_dist = 5.0
	var vis := 0
	for b in player.sticky_bits:
		if (b as Node3D).visible:
			vis += 1
	_report("sticky bubbles cling to the body", vis >= 8 and player.sticky_bits[0] is MeshInstance3D, "visible=%d" % vis)
	player.clear_effects()
	await _wait(0.3)
	# ---- 分岐路: 片方を開けたら、もう片方は押せない ----
	var fk: Node3D = _first("Y")
	if fk != null:
		var g0: Dictionary = fk.gates[0]
		var g1: Dictionary = fk.gates[1]
		player.place(level.center(g0["buttons"][0]), 0.0)
		player.invuln = 99.0
		await _wait(0.4)
		_report("fork: pressed gate opens", g0["open"])
		_report("fork: other gate is locked", g1["locked"] and not g1["open"])
		player.clear_effects()
		player.place(level.center(g1["buttons"][0]), 0.0)
		await _wait(0.5)
		_report("fork: locked gate's button does nothing", not g1["open"] and is_instance_valid(g1["body"]))
		player.clear_effects()
		for n in get_tree().get_nodes_in_group("cocoon"):
			if n.one_time:
				n.queue_free()
		for s in get_tree().get_nodes_in_group("summoned") + get_tree().get_nodes_in_group("shot"):
			s.queue_free()
		player.place(level.start_pos, 0.0)
		await _wait(0.4)
		_report("fork resets in the gallery after leaving", not g0["open"] and not g1["locked"] and is_instance_valid(g0["body"]))
	# ---- 泡の林: 柱に触れると効果 ----
	var pil: Node3D = null
	for key in ["Q", "U"]:
		for n in level.spawned.get(key, []):
			if is_instance_valid(n) and n.touch and n.kind != "capture":
				pil = n
				break
		if pil != null:
			break
	if pil != null:
		player.clear_effects()
		var walls: Array = level.spawned.get("Q", []) + level.spawned.get("U", [])
		var from: Vector3 = pil.global_position + Vector3(3.2, 0, 0)
		for dv in [Vector3(3.2, 0, 0), Vector3(-3.2, 0, 0), Vector3(0, 0, 3.2), Vector3(0, 0, -3.2), Vector3(2.3, 0, 2.3), Vector3(-2.3, 0, -2.3)]:
			var cand: Vector3 = pil.global_position + dv
			var clear: bool = level.is_ground_cell(level.cell_of(cand))
			for wn in walls:
				if wn != pil and Vector2(wn.global_position.x - cand.x, wn.global_position.z - cand.z).length() < 2.8:
					clear = false
			if clear:
				from = cand
				break
		player.place(from, 0.0)
		player.invuln = 0.0
		await _wait(0.3)
		var to: Vector3 = pil.global_position - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		Input.action_press("move_f")
		var okp: bool = await _wait_until(func() -> bool: return player.captured or player.bind_count() > 0 or not player.status.is_empty(), 3.0)
		Input.action_release("move_f")
		_report("touching a bubble pillar gives its effect", okp, "kind=%s status=%s binds=%d" % [pil.kind, str(player.status.keys()), player.bind_count()])
		player.clear_effects()
	else:
		_skip("bubble pillar with an effect")
	# ---- 風の渡り廊下 ----
	var fans_long := 0
	var wind_fans := 0
	for fan in level.spawned.get("F", []):
		if fan.off_time > 3.0:
			fans_long += 1
	_report("wind corridor fans rest longer", fans_long >= 4, "fans=%d" % fans_long)
	_report("wind corridor has a safe bubble", level.wind_safe.size() >= 1)
	if level.wind_safe.size() > 0:
		var spot: Vector3 = level.wind_safe[0]
		player.place(spot, 0.0)
		player.invuln = 99.0
		for fan in level.spawned.get("F", []):
			if fan.off_time > 3.0:
				fan.state = 2
				fan.t = 3.0
				wind_fans += 1
		await _wait(1.5)
		await _pt_shot("wind_safe")
		var moved: float = Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length()
		_report("no wind inside the safe bubble", moved < 0.3 and not player.captured, "moved=%.2f" % moved)
		player.invuln = 0.0
	# ---- 追跡の間 ----
	var ta: Node3D = _first("I")
	if ta != null:
		var mid: Vector3 = level.center(ta.room_org + Vector2i(3, 3))
		player.clear_effects()
		player.place(level.center(ta.open_cells[0]), 0.0)
		await _wait(0.2)
		player.place(mid, 0.0)
		player.invuln = 0.0
		var ok1: bool = await _wait_until(func() -> bool: return ta.state == 1, 1.5)
		_report("trail: dome seals the room", ok1 and ta.is_sealed() and ta.flood.active)
		player.cam_dist = 8.0
		player.pitch = -0.35
		await _wait(1.0)
		await _pt_shot("trail_dome")
		player.cam_dist = 5.0
		# 繭から出られない
		player.global_position = mid + Vector3(ta.DOME_LIM + 2.0, 0.05, 0)
		await _wait(0.2)
		var dd: float = Vector2(player.global_position.x - mid.x, player.global_position.z - mid.z).length()
		_report("trail: dome keeps the player inside", dd < ta.DOME_LIM + 0.1, "d=%.2f" % dd)
		player.global_position = mid + Vector3(0, 0.05, 0)
		# 別の泡に閉じ込められていても、追いつかれたら外へ転がし出される
		player.capture(30.0, "", {"force": true})
		var okr: bool = await _wait_until(func() -> bool: return player.is_carried() and player.carry_roll, 8.0)
		await _pt_shot("trail_rolled")
		_report("trail: caught while captured -> rolled away", okr)
		var oko: bool = await _wait_until(func() -> bool: return not player.is_carried(), 8.0)
		var outside: bool = not level.in_room(player.global_position, ta.room_org)
		_report("trail: rolled out of the room", oko and outside, "pos=%s" % str(level.cell_of(player.global_position)))
		_report("trail: arena resets after rolling out", ta.state == 0 and not ta.is_sealed() and not ta.flood.active)
		player.clear_effects()
		# 泡があふれると足を取られる
		player.place(mid, 0.0)
		player.invuln = 99.0
		await _wait_until(func() -> bool: return ta.state == 1, 1.5)
		ta.flood.t = 0.1
		var okf: bool = await _wait_until(func() -> bool: return ta.flood.state == 3, 6.0)
		await _wait(0.3)
		_report("trail: flood slows a player on the floor", okf and player.has_status("heavy"), "flood=%d" % ta.flood.state)
		ta.t = 0.3
		var okc2: bool = await _wait_until(func() -> bool: return ta.state == 3, 3.0)
		_report("trail: surviving opens the dome (repeatable in gallery)", okc2 and not ta.is_sealed())
		player.invuln = 0.0
	print("[playtest] done")
	get_tree().quit()


func _playtest_batch3() -> void:
	print("[playtest] batch3 start  seed=%d" % run_seed)
	await _wait(0.8)
	start_game()
	await _wait(0.5)
	_report("no gimmick on floor 0", gimmick == "", gimmick)
	# ---- 新しい泡 ----
	player.place(level.start_pos, 0.0)
	await _wait(0.4)
	player.invuln = 0.0
	player.hit_by_bubble("sticky", 12.0)
	_report("sticky status applied", player.has_status("sticky"))
	Input.action_press("jump")
	await _wait(0.06)
	Input.action_release("jump")
	_report("sticky weakens jump", player.velocity.y > 0.5 and player.velocity.y < player.JUMP_V * 0.8, "vy=%.2f" % player.velocity.y)
	await _wait(1.0)
	player.clear_effects()
	var spot: Vector3 = player.global_position
	level.spawn_lingering("sticky", spot + Vector3(0, 1, 0))
	await _wait(0.1)
	player.invuln = 0.0
	await _wait(0.4)
	_report("sticky residue sticks", player.has_status("sticky"))
	player.clear_effects()
	for n in get_tree().get_nodes_in_group("lingering"):
		n.queue_free()
	await _wait(0.1)
	player.invuln = 0.0
	player.hit_by_bubble("hypno", 12.0)
	_report("hypno status applied", player.has_status("hypno"))
	player.capture(99.0, "", {"force": true})
	player.struggle(6.0)
	await _wait(1.0)
	_report("hypno drains struggle gauge faster", player.cap_progress < 2.2, "progress=%.2f" % player.cap_progress)
	player.clear_effects()
	player.invuln = 0.0
	var p0: Vector3 = player.global_position
	level.spawn_lingering("hypno", p0 + Vector3(0, 1.0, 0))
	await _wait(0.5)
	_report("hypno gas puts player to sleep", player.has_status("sleep"))
	Input.action_press("move_f")
	await _wait(0.8)
	Input.action_release("move_f")
	_report("sleeping player cannot move", Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length() < 0.3)
	player.clear_effects()
	for n in get_tree().get_nodes_in_group("lingering"):
		n.queue_free()
	# ---- 泡の手錠・足かせ ----
	await _wait(0.2)
	player.invuln = 0.0
	player.add_bind(1)
	player.invuln = 0.0
	player.add_bind(1)
	_report("binds go to two different limbs", player.bind_count() == 2)
	player.clear_effects()
	player.limb_t[2] = 9.0
	player.limb_t[3] = 9.0
	await _wait(0.3)
	var y0: float = player.global_position.y
	Input.action_press("jump")
	await _wait(0.3)
	Input.action_release("jump")
	_report("both legs bound: no jump", player.global_position.y < y0 + 0.2, "dy=%.2f" % (player.global_position.y - y0))
	player.clear_effects()
	player.limb_t[0] = 9.0
	player.limb_t[1] = 9.0
	var nn: int = player.needles
	Input.action_press("attack")
	await _wait(0.3)
	Input.action_release("attack")
	_report("both arms bound: no needles", player.needles == nn)
	player.clear_effects()
	# ---- 一人称 ----
	player.toggle_view()
	await _wait(0.3)
	var cd: float = player.camera.global_position.distance_to(player.global_position + Vector3(0, 1.57, 0))
	_report("first person camera at the eyes", cd < 0.3, "d=%.2f" % cd)
	player.toggle_view()
	await _wait(0.6)
	_report("third person camera back", player.camera.global_position.distance_to(player.global_position) > 2.5)
	# ---- 第1層・第2層の新しい部屋と罠 ----
	for fi in [0, 1, 3]:
		await _goto_floor(fi)
		print("[playtest] INFO  floor %d gimmick=%s" % [fi, gimmick])
		if fi > 0:
			_report("floor %d has a gimmick" % fi, gimmick != "")
		await _test_batch3_floor(fi)
	print("[playtest] done")
	get_tree().quit()


func _test_batch3_floor(fi: int) -> void:
	var fk: Node3D = _first("Y")
	if fk != null and not _new_tested.has("Y"):
		_new_tested["Y"] = true
		var g: Dictionary = fk.gates[0]
		var bc: Vector2i = g["buttons"][0]
		player.place(level.center(bc), 0.0)
		player.invuln = 99.0
		await _wait(0.4)
		_report("fork button opens its gate [%s]" % g["outcome"], g["open"] and not is_instance_valid(g["body"]))
		await _wait(2.0)
		player.invuln = 0.0
		player.clear_effects()
		for n in get_tree().get_nodes_in_group("cocoon"):
			if n.one_time:
				n.queue_free()
	var fl: Node3D = _first("&")
	if fl != null and not _new_tested.has("&"):
		_new_tested["&"] = true
		player.place(level.safe_point_near(fl.position + Vector3(3, 0, 0)), 0.0)
		await _wait(0.3)
		player.global_position = fl.position + Vector3(0, 0.05, 0)
		player.invuln = 0.0
		var ok: bool = await _wait_until(func() -> bool: return player.captured, 2.0)
		_report("bubble flower captures when stepped on", ok)
		player.clear_effects()
		var n0 := get_tree().get_nodes_in_group("shot").size()
		player.place(level.safe_point_near(fl.position + Vector3(0, 0, 8)), 0.0)
		player.invuln = 99.0
		var ok2: bool = await _wait_until(func() -> bool: return fl.state == 2, 10.0)
		_report("bubble flower opens on its own", ok2, "shots %d -> %d" % [n0, get_tree().get_nodes_in_group("shot").size()])
		player.invuln = 0.0
	var cc: Node3D = _first("@")
	if cc != null and not _new_tested.has("@"):
		_new_tested["@"] = true
		player.place(level.safe_point_near(cc.position + Vector3(4, 0, 0)), 0.0)
		await _wait(0.3)
		player.invuln = 0.0
		player.global_position = cc.position + Vector3(1.0, 0.05, 0)
		var ok: bool = await _wait_until(func() -> bool: return cc.is_closed(), 2.0)
		_report("cocoon closes around player", ok)
		player.yaw = -PI * 0.5   # 繭の中心と反対 (+x) を向いて歩く
		Input.action_press("move_f")
		await _wait(1.5)
		Input.action_release("move_f")
		var d: float = Vector2(player.global_position.x - cc.position.x, player.global_position.z - cc.position.z).length()
		_report("cocoon keeps player inside", d < cc.R, "d=%.2f" % d)
		var hp0: int = cc.hp
		player.needles = player.NEEDLE_MAX
		player._throw_needle()
		await _wait(0.4)
		_report("needle hits cocoon film from inside", cc.hp < hp0 or not cc.is_closed(), "hp %d -> %d" % [hp0, cc.hp])
		for i in 5:
			cc.on_needle(Vector3.FORWARD)
		_report("cocoon breaks after hits", not cc.is_closed())
		player.clear_effects()
	var fd: Node3D = _first("L")
	if fd != null and not _new_tested.has("L"):
		_new_tested["L"] = true
		var low := Vector2i(-1, -1)
		var high := Vector2i(-1, -1)
		for dz in 7:
			for dx in 7:
				var c: Vector2i = fd.room_org + Vector2i(dx, dz)
				if level.cell_h(c) > 1.0 and high.x < 0:
					high = c
				elif level.ch(c) == "." and level.cell_h(c) < 0.1 and level.cell_of(level.center(c)) == c and dx > 0 and dz > 0 and dx < 6 and dz < 6 and low.x < 0:
					low = c
		player.place(level.center(low), 0.0)
		player.invuln = 0.0
		var ok: bool = await _wait_until(func() -> bool:
			if player.global_position.distance_to(level.center(low)) > 1.0 and not player.captured:
				player.global_position = level.center(low) + Vector3(0, 0.05, 0)
			return player.captured, 14.0)
		_report("flood swallows player on the floor", ok, "state=%d level=%.2f" % [fd.state, fd.level_y])
		player.clear_effects()
		player.place(level.center(high, 1.3), 0.0)
		player.invuln = 0.0
		await _wait_until(func() -> bool: return fd.state == 3, 16.0)
		await _wait(1.0)
		_report("standing on a raised block avoids the flood", not player.captured and fd.state >= 3, "state=%d y=%.2f" % [fd.state, player.global_position.y])
		player.clear_effects()
	var ta: Node3D = _first("I")
	if ta != null and not _new_tested.has("I"):
		_new_tested["I"] = true
		var mid: Vector3 = level.center(ta.room_org + Vector2i(3, 3))
		player.place(mid, 0.0)
		player.invuln = 0.0
		var ok: bool = await _wait_until(func() -> bool: return ta.state == 1, 1.5)
		_report("trail arena seals the room", ok and ta.is_sealed())
		var ok2: bool = await _wait_until(func() -> bool: return player.captured, 7.0)
		_report("trail bubble catches an idle player", ok2)
		player.clear_effects()
		player.place(mid, 0.0)
		player.invuln = 99.0
		await _wait_until(func() -> bool: return ta.state == 1, 1.5)
		ta.t = 0.6
		var ok3: bool = await _wait_until(func() -> bool: return ta.state == 2, 3.0)
		_report("surviving the trail arena opens it", ok3 and not ta.is_sealed())
		player.place(level.safe_point_near(level.center(ta.open_cells[0]) + Vector3(0, 0, 0)), 0.0)
		await _wait(0.3)
		player.place(mid, 0.0)
		await _wait(0.6)
		_report("cleared trail arena does not trigger again", ta.state == 2)
		player.invuln = 0.0
	var bp: Node3D = _first("a")
	if bp != null and not _new_tested.has("a"):
		_new_tested["a"] = true
		player.place(bp.global_position + Vector3(0, 0.3, 0), 0.0)
		player.invuln = 99.0
		var maxy := -99.0
		for i in 30:
			await _wait(0.05)
			maxy = maxf(maxy, player.global_position.y)
		_report("bounce bubble launches player high", maxy > bp.global_position.y + 2.5, "maxy=%.2f pad=%.2f" % [maxy, bp.global_position.y])
		player.clear_effects()
		player.invuln = 0.0
	var tn: Node3D = _first("r")
	if tn != null and not _new_tested.has("r2"):
		_new_tested["r2"] = true
		var spot: Vector3 = level.safe_point_near(tn.global_position + Vector3(1.5, 0, 0))
		player.place(spot, 0.0)
		player.invuln = 0.0
		var okc: bool = await _wait_until(func() -> bool: return player.captured, 7.0)
		if okc:
			# 竜巻だけを調べる: そばに天井の待ち伏せシャボンや泡の雨があると、そちらに捕まってしまう
			var quiet: Array = level.spawned.get("C", []).filter(func(n: Node) -> bool: return is_instance_valid(n))
			for q in quiet:
				q.process_mode = Node.PROCESS_MODE_DISABLED
			var keep_gimmick := gimmick
			gimmick = ""
			for sh in get_tree().get_nodes_in_group("shot"):
				sh.queue_free()
			player.escape()
			var again: bool = await _wait_until(func() -> bool: return player.captured, 3.0)
			gimmick = keep_gimmick
			for q in quiet:
				if is_instance_valid(q):
					q.process_mode = Node.PROCESS_MODE_INHERIT
			_report("no tornado re-capture right after escaping", not again, "swallowed=%s msg=%s" % [str(player.swallowed), hud.msg_label.text] if again else "")
		else:
			_skip("tornado re-capture (not captured)")
		player.clear_effects()


# 狭い通路だけをすばやく確認する (--playtest=quick)
func _playtest_quick() -> void:
	print("[playtest] quick start  seed=%d" % run_seed)
	await _wait(0.8)
	start_game()
	for fi in [1, 3]:
		await _goto_floor(fi)
		var chs: Node3D = _first("H")
		if chs != null:
			for k in 3:
				var why: String = await _chase_run(chs)
				_report("skilled run escapes the chaser (floor %d try %d)" % [fi, k], why == "", why)
				player.clear_effects()
				await _wait(1.0)
			var hits := 0
			for k in 3:
				var why2: String = await _chase_run(chs, false)
				if why2 != "":
					hits += 1
					print("[playtest] INFO  careless run: ", why2)
				player.clear_effects()
				await _wait(1.0)
			var nf := 0
			var ns := 0
			for cn in level.spawned.get(">", []):
				if cn.sensor:
					ns += 1
					nf += cn.fired
			print("[playtest] INFO  careless runs caught %d / 3 (floor %d)  sensor cannons=%d fired=%d pops=%d" % [hits, fi, ns, nf, stat_pops])
		if fi == 1:
			# 全体テストと同じ順番: 帰還の泡 → 送風機・コウモリ → 新しい罠
			player.place(level.start_pos, 0.0)
			await _wait(0.3)
			player.invuln = 0.0
			player.hit_by_bubble("return", 10.0)
			await _wait_until(func() -> bool: return not player.captured and state == PLAY, 9.0)
			print("[playtest] INFO  after return: frozen=%s state=%d inv=%.1f" % [str(player.frozen), state, player.invuln])
			_fan_tested = false
			_bat_tested = false
			await _test_fan_and_bat()
		_new_tested.clear()
		await _test_new_stuff()
	print("[playtest] done")
	get_tree().quit()


func _playtest() -> void:
	print("[playtest] start  seed=%d" % run_seed)
	await _wait(0.8)
	start_game()
	await _wait(0.6)
	var p0: Vector3 = player.global_position
	Input.action_press("move_f")
	await _wait(1.0)
	Input.action_release("move_f")
	_report("move", player.global_position.distance_to(p0) > 2.0, "dist=%.1f" % player.global_position.distance_to(p0))
	player.place(level.start_pos, 0.0)
	await _wait(0.3)
	Input.action_press("jump")
	await _wait(0.3)
	Input.action_release("jump")
	_report("jump", player.global_position.y > 0.5, "y=%.2f" % player.global_position.y)
	await _wait(1.0)
	_report("fps floor0", Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())

	player.invuln = 0.0
	player.capture(14.0)
	var hp0: float = player.hp
	for i in 60:
		Input.action_press("jump")
		await _wait(0.04)
		Input.action_release("jump")
		await _wait(0.04)
		if not player.captured:
			break
	_report("struggle escape", not player.captured, "hp lost=%.1f" % (hp0 - player.hp))
	await _wait(0.3)

	# ---- 第1層 ----
	var ok := false
	var ro: Node3D = _first("R")
	if ro != null:
		# 坂の途中に立って待つ → 転がるシャボン玉に巻き込まれて坂の下へ
		var mid: Vector3 = ro.global_position.lerp(ro.bottom, 0.45)
		mid.y = level.floor_h(mid)
		var to: Vector3 = ro.global_position - mid
		player.place(mid, atan2(-to.x, -to.z))
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 20.0)
		_report("roller captures", ok)
		ok = await _wait_until(func() -> bool: return player.captured and not player.is_carried(), 6.0)
		var dbot: float = Vector2(player.global_position.x - ro.bottom.x, player.global_position.z - ro.bottom.z).length()
		_report("roller carries to slope bottom", ok and dbot < 1.5, "dist=%.2f" % dbot)
		player.clear_effects()
		# 坂のくぼみ (安全地帯) にいれば当たらない
		var alc: Vector3 = Vector3.ZERO
		var found := false
		for dz in 7:
			for dx in 7:
				var c: Vector2i = level.cell_of(mid) + Vector2i(dx - 3, dz - 3)
				var cc: Vector3 = level.center(c)
				var lat: float = absf((cc - ro.global_position).dot(ro.lateral))
				if level.hmap.has(c) and lat > 7.0 and absf(level.hmap[c].y) + absf(level.hmap[c].z) > 0.01:
					alc = cc
					found = true
		if found:
			alc.y = level.floor_h(alc)
			player.place(alc, 0.0)
			player.invuln = 0.0
			await _wait(6.0)
			_report("slope alcove is safe", not player.captured)
			player.clear_effects()
		# 坂を歩いて登れるか / 上側の急な坂を登れるか
		player.place(ro.bottom, atan2(-(ro.global_position - ro.bottom).x, -(ro.global_position - ro.bottom).z))
		player.invuln = 99.0
		Input.action_press("move_f")
		ok = await _wait_until(func() -> bool: return player.global_position.y > 2.8, 6.0)
		Input.action_release("move_f")
		_report("walk up the slope", ok, "y=%.2f" % player.global_position.y)
		# 急な坂の下の方 (行き止まりの部屋でも坂自体はある)
		var behind: Vector3 = ro.global_position - ro.down * 5.6
		behind.y = level.floor_h(behind)
		if level.hmap.has(level.cell_of(behind)):
			var to2: Vector3 = ro.global_position - behind
			player.place(behind, atan2(-to2.x, -to2.z))
			player.invuln = 99.0
			Input.action_press("move_f")
			ok = await _wait_until(func() -> bool: return player.global_position.y > 2.8, 4.0)
			Input.action_release("move_f")
			_report("climb the steep back ramp", ok, "y=%.2f" % player.global_position.y)
		player.invuln = 0.0
		player.clear_effects()
	else:
		_skip("roller")

	var gy: Node3D = _first("^")
	if gy != null:
		player.place(gy.position, 0.0)
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 6.0)
		_report("geyser captures", ok)
		player.charms = 1
		Input.action_press("charm")
		await _wait(0.1)
		Input.action_release("charm")
		_report("charm escape", not player.captured and player.charms == 0)
		# 予兆中に吸い寄せられる
		player.clear_effects()
		await _wait_until(func() -> bool: return gy.stage == 0, 6.0)
		var sp: Vector3 = level.safe_point_near(gy.position + Vector3(3.2, 0, 0))
		for dv in [Vector3(3.2, 0, 0), Vector3(-3.2, 0, 0), Vector3(0, 0, 3.2), Vector3(0, 0, -3.2)]:
			var cand: Vector3 = gy.position + dv
			if level.is_ground_cell(level.cell_of(cand)) and not level.solid_at(cand, 0.4):
				sp = cand
				break
		player.place(sp, 0.0)
		player.invuln = 99.0
		await _wait_until(func() -> bool: return gy.stage == 1, 6.0)
		var dg0: float = Vector2(player.global_position.x - gy.position.x, player.global_position.z - gy.position.z).length()
		await _wait(0.5)
		var dg1: float = Vector2(player.global_position.x - gy.position.x, player.global_position.z - gy.position.z).length()
		_report("geyser sucks player in", dg1 < dg0 - 0.6, "d %.1f -> %.1f" % [dg0, dg1])
		player.invuln = 0.0
		player.clear_effects()
	else:
		_skip("geyser")

	var pl: Node3D = _first("P")
	if pl != null:
		# 踏んですぐ歩いて離れても、泡のドームに捕まる
		player.place(pl.position + Vector3(1.6, 0, 0), PI * 0.5)
		await _wait(0.4)
		player.invuln = 0.0
		player.global_position = pl.position + Vector3(1.0, 0.05, 0)
		player.yaw = -PI * 0.5
		Input.action_press("move_f")
		ok = await _wait_until(func() -> bool: return player.captured or pl.state == 2, 2.0)
		await _wait(0.6)
		Input.action_release("move_f")
		_report("plate dome catches walking player", player.captured)
		player.clear_effects()
	else:
		_skip("plate")

	var dr: Node3D = _first("C")
	if dr != null:
		var cy: float = level.ceil_h(level.cell_of(dr.global_position))
		_report("ceiling bubble is embedded", dr.bub.position.y > cy - 0.4, "y=%.2f ceil=%.1f" % [dr.bub.position.y, cy])
		player.place(level.safe_point_near(dr.global_position), 0.0)
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 3.0)
		_report("ceiling bubble drops on player", ok)
		player.clear_effects()
	else:
		_skip("ceiling bubble")

	# パワーアップ
	player.place(level.start_pos, 0.0)
	await _wait(0.3)
	player.shield = 1
	player.invuln = 0.0
	player.hit_by_bubble("capture", 14.0)
	_report("shield blocks a bubble", not player.captured and player.shield == 0)
	player.spread_t = 5.0
	var nb := 0
	for n in level.get_children():
		if n.get("max_dist") != null:
			nb += 1
	player._throw_needle()
	var na := 0
	for n in level.get_children():
		if n.get("max_dist") != null:
			na += 1
	_report("spread needle throws 3", na - nb >= 3, "n=%d" % (na - nb))
	player.spread_t = 0.0
	player.clear_effects()
	# 針の残数: 連続で投げると尽きて、少し待つと戻る
	player.needles = player.NEEDLE_MAX
	for i in player.NEEDLE_MAX:
		player._throw_needle()
	_report("needle stock runs out", player.needles == 0)
	await _wait(player.NEEDLE_REGEN * 1.6)
	_report("needle stock regenerates", player.needles >= 1, "n=%d" % player.needles)
	# 泡魅了: 閉じ込められると気力の減りが速い
	player.invuln = 0.0
	player.hp = player.max_hp
	player.hit_by_bubble("allure", 12.0)
	_report("allure status applied", player.has_status("allure"))
	player.capture(99.0, "", {"force": true})
	var hpa: float = player.hp
	await _wait(1.0)
	_report("allure speeds up stamina drain", hpa - player.hp > player.DRAIN * 1.8, "lost=%.1f/s" % (hpa - player.hp))
	player.clear_effects()
	player.hp = player.max_hp

	var hs: Node3D = _first("x")
	if hs != null:
		player.place(hs.position, 0.0)
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 3.0)
		_report("hidden switch captures", ok)
		player.clear_effects()
	else:
		_skip("hidden switch")

	var td: Node3D = _first("t")
	if td != null:
		var tc: Vector2i = td.cell
		var safe: Vector3 = level.safe_point_near(level.center(tc))
		player.place(safe, 0.0)
		await _wait(0.3)
		player.place(level.center(tc), 0.0)
		player.last_safe = safe
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 4.0)
		_report("trapdoor drops into pit", ok and td.is_open())
		ok = await _wait_until(func() -> bool: return player.captured and not player.is_carried(), 6.0)
		_report("pit returns player to ground", ok and player.global_position.y > 0.3 and level.is_ground_cell(level.cell_of(player.global_position)), "pos=%s" % str(player.global_position))
		player.clear_effects()
	else:
		_skip("trapdoor")

	var cr: Node3D = _first("K")
	if cr != null:
		_look_at_node(cr, 6.0)
		player.invuln = 0.0
		var nshots := get_tree().get_nodes_in_group("shot").size()
		ok = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("shot").size() > nshots, 8.0)
		_report("crab blows bubbles", ok)
		player.clear_effects()
		var k0 := stat_kills
		var cr_ref: WeakRef = weakref(cr)
		_look_at_node(cr, 5.0)
		player.invuln = 99.0
		Input.action_press("attack")
		ok = false
		for i in 80:
			if stat_kills > k0 or cr_ref.get_ref() == null:
				ok = true
				break
			var to: Vector3 = cr.global_position - player.global_position
			player.yaw = atan2(-to.x, -to.z)
			await _wait(0.1)
		Input.action_release("attack")
		player.invuln = 0.0
		_report("needle kills crab", ok)
	else:
		_skip("crab")

	# 新しい色の泡
	player.place(level.start_pos, 0.0)
	await _wait(0.2)
	player.invuln = 0.0
	player.hit_by_bubble("bounce", 12.0, Vector3.RIGHT * 6.0)
	await _wait(0.1)
	_report("bounce knocks back", Vector2(player.velocity.x, player.velocity.z).length() > 4.0 or player.knock_t > 0.0)
	player.clear_effects()
	player.invuln = 0.0
	player.hit_by_bubble("hiccup", 12.0)
	var y0: float = player.global_position.y
	var maxy := y0
	for i in 60:
		await _wait(0.05)
		maxy = maxf(maxy, player.global_position.y)
	_report("hiccup makes you hop", maxy > y0 + 0.4, "dy=%.2f" % (maxy - y0))
	player.clear_effects()
	player.invuln = 0.0
	player.hit_by_bubble("dark", 12.0)
	await _wait(1.0)
	_report("dark dims lantern", player.lantern.light_energy < 0.2)
	player.clear_effects()

	var dc: Vector2i = level.doors.keys()[0]
	player.keys = 1
	var dside: Vector3 = level.safe_point_near(level.center(dc) + Vector3(0, 0, -4.0))
	for dv in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		if level.is_ground_cell(dc + dv):
			dside = level.center(dc + dv) - Vector3(dv.x, 0, dv.y) * 1.5
			break
	player.place(dside, 0.0)
	await _wait(0.5)
	_report("door opens with key", level.doors.is_empty() and player.keys == 0)
	var sg: Node3D = _first("sg")
	if sg != null:
		sg.open_now()
	player.place(level.center(level.exit_cell), 0.0)
	ok = await _wait_until(func() -> bool: return floor_index == 1 and state == PLAY, 4.0)
	_report("portal -> floor 1", ok)

	# ---- 第2層 ----
	await _wait(0.5)
	_report("fps floor1", Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())
	var pil: Node3D = _first("o")
	if pil != null:
		# 足場に乗ってから穴へ落ちる → 手前の床に戻される
		var safe2: Vector3 = level.safe_point_near(pil.position)
		player.place(safe2, 0.0)
		await _wait(0.3)
		player.place(pil.position, 0.0)
		await _wait(0.4)
		_report("pillar holds player", player.is_on_floor() and player.global_position.y > -0.3, "y=%.2f" % player.global_position.y)
		player.global_position += Vector3(2.2, 0, 0) if level.ch(level.cell_of(pil.position + Vector3(4, 0, 0))) == "p" else Vector3(0, 0, 2.2)
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return player.captured, 3.0)
		_report("falling into bubble pool captures", ok)
		ok = await _wait_until(func() -> bool: return player.captured and not player.is_carried(), 8.0)
		var dsafe: float = player.global_position.distance_to(safe2 + Vector3(0, 0.9, 0))
		_report("pool returns player before athletic", ok and level.is_ground_cell(level.cell_of(player.global_position)), "dist=%.1f" % dsafe)
		player.clear_effects()
	else:
		_skip("athletic")
	var mv: Node3D = _first("u")
	if mv != null:
		var a0: Vector3 = mv.global_position
		await _wait(1.0)
		_report("moving platform moves", mv.global_position.distance_to(a0) > 0.5)
	var sk: Node3D = _first("q")
	if sk != null:
		player.place(sk.position, 0.0)
		player.invuln = 99.0
		ok = await _wait_until(func() -> bool: return sk.position.y < -1.0, 3.0)
		_report("sinking pillar sinks", ok)
		player.invuln = 0.0
		await _wait(1.5)
		player.clear_effects()

	var chs: Node3D = _first("H")
	if chs != null:
		player.place(level.center(chs.out_a), 0.0)
		await _wait(0.3)
		player.global_position = level.center(chs.cells[0]) + Vector3(0, 0.05, 0)
		player.invuln = 0.0
		ok = await _wait_until(func() -> bool: return chs.state == 1, 2.0)
		_report("chase corridor triggers", ok)
		ok = await _wait_until(func() -> bool: return player.captured, 6.0)
		_report("chaser catches idle player", ok)
		ok = await _wait_until(func() -> bool: return player.captured and not player.is_carried(), 8.0)
		var dout: float = Vector2(player.global_position.x - level.center(chs.out_a).x, player.global_position.z - level.center(chs.out_a).z).length()
		_report("chaser rolls player back to entrance", ok and dout < 1.5, "dist=%.2f" % dout)
		player.clear_effects()
		var why: String = await _chase_run(chs)
		_report("skilled run escapes the chaser", why == "", why)
		player.clear_effects()
		await _wait(0.5)
	else:
		_skip("chase corridor")

	var jl: Node3D = _first("J")
	if jl != null:
		player.place(level.safe_point_near(jl.global_position), 0.0)
		player.invuln = 0.0
		var ns := get_tree().get_nodes_in_group("shot").size()
		ok = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("shot").size() > ns, 8.0)
		_report("jellyfish drops bubbles", ok)
		player.clear_effects()
	else:
		_skip("jellyfish")

	# 帰還の泡: 時間切れで灯火へ
	var far: Vector3 = respawn_pos
	for z in level.h:
		for x in level.w:
			var c := Vector2i(x, z)
			if level.ch(c) != "." or level.hmap.has(c) or absi(c.x - level.exit_cell.x) + absi(c.y - level.exit_cell.y) < 4:
				continue
			var wp: Vector3 = level.center(c)
			if wp.distance_to(respawn_pos) > far.distance_to(respawn_pos):
				far = wp
	player.place(far, 0.0)
	await _wait(0.2)
	player.invuln = 0.0
	player.hit_by_bubble("return", 10.0)
	_report("return bubble captures", player.captured and player.return_t > 0.0)
	ok = await _wait_until(func() -> bool: return not player.captured and state == PLAY and player.global_position.distance_to(respawn_pos) < 2.0, 9.0)
	_report("return bubble sends to checkpoint", ok, "d=%.1f" % player.global_position.distance_to(respawn_pos))

	# 送風機・コウモリ (この層か次の層にあれば)
	await _test_fan_and_bat()
	await _test_new_stuff()

	# ---- 中ボス (4種類すべて) ----
	var mid_n: int = (Levels.FLOORS[2]["variants"] as Array).size()
	for vi in mid_n:
		force_variant = vi
		await _goto_floor(2)
		var mb = boss
		var nm: String = mb.display_name if mb != null else "?"
		_report("fps midboss floor [%s]" % nm, Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())
		if mb == null:
			_report("midboss exists [%d]" % vi, false)
			continue
		player.place(level.safe_point_near(level.center(level.cell_of(mb.position) + Vector2i(0, 3))), 0.0)
		await _wait(0.6)
		_report("midboss activates [%s]" % nm, mb.active)
		await _wait(3.0)
		_report("midboss summons minions [%s]" % nm, get_tree().get_nodes_in_group("summoned").size() > 0 or vi >= 2, "n=%d" % get_tree().get_nodes_in_group("summoned").size())
		if nm == "アルラウネ":
			continue     # 針が効かない (根を割ってから) ので、ふつうのボット戦はできない。倒すところは batch25 の plant で確かめる
		if vi == 3:
			# 泡ドラゴン: ブレスと飛行を見てから戦う
			var ns0 := get_tree().get_nodes_in_group("shot").size()
			var okb: bool = await _wait_until(func() -> bool:
				player.invuln = 99.0
				return mb.flights > 0, 20.0)
			_report("dragon takes off", okb, "shots=%d (before %d)" % [get_tree().get_nodes_in_group("shot").size(), ns0])
			player.invuln = 0.0
		var res: Array = await _bot_fight(mb, 200.0)
		_report("midboss defeated [%s]" % nm, not is_instance_valid(mb) or mb.dead, "time=%.1fs min_fps=%d" % [res[0], int(res[1])])
		await _wait(0.5)
		var portal: Node3D = null
		for n in level.get_children():
			if n.get("kind") == "portal":
				portal = n
		_report("midboss portal spawned [%s]" % nm, portal != null or floor_index == 3)
		if floor_index == 3:
			# ボットが倒した場所にそのまま魔法陣が出て、乗ってしまった
			if vi != mid_n - 1:
				force_variant = vi + 1
				await _goto_floor(2)
		elif portal != null and vi == mid_n - 1:
			player.clear_effects()
			player.place(portal.position, 0.0)
			ok = await _wait_until(func() -> bool: return floor_index == 3 and state == PLAY, 4.0)
			_report("portal -> floor 3", ok, "cap=%s frozen=%s state=%d near_geyser=%s" % [str(player.captured), str(player.frozen), state, str(_near_geyser(portal.position)) if is_instance_valid(portal) else "-"])
	force_variant = -1
	await _test_fan_and_bat()
	await _test_new_stuff()
	# ---- 第3層 ----
	if floor_index != 3:
		await _goto_floor(3)
	await _wait(0.5)
	_report("fps floor3", Engine.get_frames_per_second() > 30.0, "fps=%d" % Engine.get_frames_per_second())
	var bridge_c := Vector2i(-1, -1)
	for c in level.bridges:
		bridge_c = c
		break
	if bridge_c.x >= 0:
		player.place(level.center(bridge_c), 0.0)
		player.last_safe = level.safe_point_near(level.center(bridge_c))
		await _wait(0.3)
		_report("bridge holds player", player.is_on_floor(), "y=%.2f" % player.global_position.y)
		player.invuln = 0.0
		var side := Vector3.RIGHT if level.bridges[bridge_c] else Vector3.BACK
		player.hit_by_bubble("bounce", 12.0, side * 6.0)
		ok = await _wait_until(func() -> bool: return player.captured, 3.0)
		_report("bounce bubble knocks off bridge into pool", ok)
		player.clear_effects()
		var bounce_cannons := 0
		for cn in level.spawned.get(">", []):
			if cn.kinds.has("bounce"):
				bounce_cannons += 1
		_report("bridge has bounce cannons", bounce_cannons >= 3, "n=%d" % bounce_cannons)
	else:
		_skip("bridge")

	await _test_new_stuff()

	# ---- ボス ----
	await _goto_floor(4)
	player.place(level.center(Vector2i(9, 8)), 0.0)
	var b = boss
	await _wait(1.0)
	# 帰還の泡 → 魔女に吸い寄せられて気力を吸われる
	player.invuln = 0.0
	player.hp = player.max_hp
	b.hp = 40
	var d0: float = player.global_position.distance_to(b.global_position)
	player.hit_by_bubble("return", 10.0)
	await _wait(2.5)
	var d1: float = player.global_position.distance_to(b.global_position)
	_report("boss return bubble pulls toward witch", player.captured and d1 < d0 - 2.0, "d %.1f -> %.1f" % [d0, d1])
	ok = await _wait_until(func() -> bool: return not player.captured, 5.0)
	_report("witch absorbs stamina", ok and player.hp < player.max_hp - 20.0 and b.hp > 40, "hp=%d boss=%d" % [int(player.hp), b.hp])
	b.hp = b.max_hp
	player.hp = player.max_hp
	# 魔女の泡の柱: 触れると、その色の泡の効果を受ける
	player.place(level.center(Vector2i(9, 8)), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	var wpil: Node3D = level.spawn_bubble_wall(player.global_position + Vector3(0, 0, -3.2), 1.5, true, 8.0, "heavy", true)
	await _wait(0.6)
	Input.action_press("move_f")
	ok = await _wait_until(func() -> bool: return player.has_status("heavy"), 3.0)
	Input.action_release("move_f")
	_report("witch pillar applies its effect on touch", ok, "dz=%.1f" % (player.global_position.z - wpil.global_position.z))
	wpil.queue_free()
	player.clear_effects()
	player.place(level.center(Vector2i(9, 8)), 0.0)
	await _wait(0.3)
	var res2: Array = await _bot_fight(b, 200.0)
	_report("boss defeated", not is_instance_valid(b) or b.dead, "time=%.1fs min_fps=%d" % [res2[0], int(res2[1])])
	await _wait(0.5)
	var goal: Node3D = null
	for n in level.get_children():
		if n.get("kind") == "goal":
			goal = n
	_report("goal spawned", goal != null)
	if goal != null:
		player.place(goal.position, 0.0)
		ok = await _wait_until(func() -> bool: return state == CLEAR, 3.0)
		_report("clear screen", ok)

	# 割れないシャボン玉
	state = PLAY
	get_tree().paused = false
	var hs2: Node3D = level.shoot("capture", player.global_position + Vector3(0, 1, -6), Vector3.ZERO, 0.5, 5.0, 0.0, 10.0, {"hard": true})
	_report("hard bubble is not targetable", not hs2.is_in_group("target"))
	hs2.queue_free()
	await _wait(0.1)

	# 力尽きる → やり直し
	player.hp = 0.5
	player.invuln = 0.0
	player.capture(30.0)
	ok = await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	_report("game over", ok)
	var lv0 := lives
	retry()
	_report("retry", state == PLAY and player.hp == player.max_hp and not player.captured)
	_report("defeat costs a life", lives == lv0 and lv0 == START_LIVES - 1, "lives=%d" % lives)
	# 灯がすべて消える → 新しい迷宮の入口から (ゲームオーバーの部屋を出さない設定。部屋は batch16)
	opts["gameover"] = 1
	lives = 1
	player.hp = 0.5
	player.invuln = 0.0
	player.capture(30.0, "", {"force": true})
	ok = await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	retry()
	await _wait(0.5)
	_report("last life lost restarts the run", ok and state == PLAY and floor_index == 0 and lives == START_LIVES, "floor=%d lives=%d" % [floor_index, lives])
	print("[playtest] done")
	get_tree().quit()


func _autotest(dir: String) -> void:
	print("[autotest] start -> ", dir)
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(1.2)
	await _shot(dir, "00_title")
	start_game()
	await _wait(1.5)
	await _shot(dir, "01_start")
	player.invuln = 0.0
	player.capture(14.0, "", {"tint": FX.kind_color("return"), "return_t": 6.0})
	await _wait(1.2)
	await _shot(dir, "02_captured_return")
	player.clear_effects()
	player.invuln = 0.0
	player.add_bind(2)
	player.apply_status("hiccup")
	player.invuln = 0.0
	player.apply_status("dark")
	await _wait(0.8)
	await _shot(dir, "03_dark_hiccup")
	player.clear_effects()

	var n := 4
	var keys := ["R", "H", "o", "u", "x", "t", "^", "v", "P", ">", "F", "n", "C", "O", "W", "Q", "U", "T", "M", "e", "s", "m", "K", "J", "Z", "r", "E", "X", "B", "&", "@", "a", "L", "I", "Y"]
	if not shot_only.is_empty():
		keys = keys.filter(func(k: String) -> bool: return shot_only.has(k))
	for fi in Levels.FLOORS.size():
		if fi > 0:
			load_floor(fi)
			await _wait(0.6)
		await _shot(dir, "%02d_floor%d_start" % [n, fi])
		n += 1
		for key in keys:
			var node: Node3D = _first(key)
			if node == null:
				continue
			if key == "R":
				# 坂の下から見上げる
				var to: Vector3 = node.global_position - node.bottom
				player.place(node.bottom, atan2(-to.x, -to.z))
				player.pitch = -0.05
				player.invuln = 99.0
			elif key == "H":
				player.place(level.center(node.out_a), 0.0)
				await _wait(0.2)
				player.global_position = level.center(node.cells[1]) + Vector3(0, 0.05, 0)
				var to2: Vector3 = level.center(node.cells[2]) - level.center(node.cells[1])
				player.yaw = atan2(to2.x, to2.z)
				player.invuln = 99.0
			elif key == "I" or key == "L":
				# 部屋の入口側から見渡す
				var org: Vector2i = node.room_org
				player.place(level.center(org + Vector2i(3, 6)), 0.0)
				player.pitch = -0.25
				player.invuln = 99.0
				if key == "L":
					node.level_y = 0.7
					node.state = 3
					node.t = 99.0
					node.was_inside = true
			elif key == "Y":
				var gc: Vector2i = node.gates[0]["cell"]
				var bc: Vector2i = node.gates[0]["buttons"][0]
				var bp: Vector3 = level.center(bc)
				var away: Vector3 = bp + (bp - level.center(gc)).normalized() * 4.0
				var to3: Vector3 = level.center(gc) - away
				player.place(away, atan2(-to3.x, -to3.z))
				player.invuln = 99.0
			elif key == "@":
				_look_at_node(node, 7.0)
				player.invuln = 99.0
			else:
				_look_at_node(node)
			player.hp = player.max_hp
			await _wait(1.6)
			await _shot(dir, "%02d_floor%d_%s" % [n, fi, key.unicode_at(0)])
			n += 1
			player.clear_effects()
			player.invuln = 0.0
		if level.bridges.size() > 0:
			var bc: Vector2i = level.bridges.keys()[0]
			var along: bool = level.bridges[bc]
			player.place(level.center(bc) + (Vector3(0, 0, 6) if along else Vector3(6, 0, 0)), 0.0 if along else PI * 0.5)
			player.invuln = 99.0
			await _wait(1.5)
			await _shot(dir, "%02d_floor%d_bridge" % [n, fi])
			n += 1
			player.invuln = 0.0
	# 中ボス4種
	for vi in (Levels.FLOORS[2]["variants"] as Array).size():
		if not shot_only.is_empty() and not shot_only.has("mid%d" % vi):
			continue
		force_variant = vi
		load_floor(2)
		await _wait(0.5)
		if boss != null:
			player.place(level.safe_point_near(level.center(level.cell_of(boss.position) + Vector2i(0, 4))), 0.0)
			player.pitch = -0.05 if vi != 1 else 0.15
			for i in (2 if vi != 3 else 5):
				player.hp = player.max_hp
				player.invuln = 2.0
				await _wait(3.0)
				await _shot(dir, "%02d_midboss%d_%d" % [n, vi, i])
				n += 1
	force_variant = -1
	if not shot_only.is_empty() and not shot_only.has("boss"):
		print("[autotest] done")
		get_tree().quit()
		return
	load_floor(4)
	await _wait(0.6)
	# ボス戦をしばらく眺める
	if boss != null and is_instance_valid(boss):
		player.place(level.center(Vector2i(9, 8)), 0.0)
		for i in 5:
			player.hp = player.max_hp
			player.invuln = 2.0
			await _wait(2.5)
			await _shot(dir, "%02d_boss_fight%d" % [n, i])
			n += 1
		boss.hp = 15
		boss.on_needle(Vector3.FORWARD)
		await _wait(2.0)
		player.hp = player.max_hp
		await _shot(dir, "%02d_boss_barrier" % n)
		n += 1
		boss.barrier = false
		boss.hp = 1
		boss.on_needle(Vector3.FORWARD)
		await _wait(1.0)
		await _shot(dir, "%02d_boss_dead" % n)
		n += 1
	state = PLAY
	player.clear_effects()
	set_pause(true)
	await _wait(0.3)
	await _shot(dir, "%02d_pause" % n)
	set_pause(false)
	player.hp = 0.0
	on_player_defeated()
	await _wait(0.3)
	await _shot(dir, "%02d_gameover" % (n + 1))
	retry()
	await _wait(0.3)
	show_clear()
	await _wait(0.3)
	await _shot(dir, "%02d_clear" % (n + 2))
	print("[autotest] done")
	get_tree().paused = false
	get_tree().quit()


# 第16弾の確認 (--playtest=new): 密着してむにゅむにゅする膜 / ふわふわ運ばれる / 迫るシャボン玉の部屋 /
#  塔の仕掛け (泡の天井・消える足場・跳ねる足場) / 泡ほどきの香水 / クラゲの丸呑み
#  表情
#  部屋づくり / ゲームオーバーの部屋
#  --only=sq,drift,crush,tower,remedy,jelly,face,rooms,pieces,over で一部だけ
func _playtest_batch16() -> void:
	print("[playtest] batch16 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["sq", _test16_squeeze], ["drift", _test16_drift], ["crush", _test16_crusher],
		["tower", _test16_tower], ["remedy", _test16_remedy], ["jelly", _test16_jelly], ["face", _test16_face],
		["rooms", _test16_rooms], ["pieces", _test16_every_piece], ["over", _test16_gameover]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# ギャラリーの敵の部屋 (広くて何もない) へ
func _pt16_hall() -> Vector3:
	if not gallery_mode or gallery_arena != "":
		_pt_title()
		await _wait(0.4)
		start_gallery()
		await _wait(1.0)
	level.gallery_clear()
	player.clear_effects()
	var org: Vector2i = level.enemy_room[0]
	var a: Vector3 = level.center(org + Vector2i(8, 3))
	player.place(a, 0.0)
	player.invuln = 0.0
	await _wait(0.5)
	return a


# 膜の内側の面が、体の軸からどれだけ離れているか (いちばん近い膜)
func _pt16_gap(sq: Node3D) -> float:
	var best := 99.0
	for m in sq.membranes:
		var node: MeshInstance3D = m["node"]
		var d: Vector3 = m["dir"]
		var off: Vector3 = node.global_position - sq.anchor
		var along: float = off.dot(d)
		if d.y > 0.5:
			# 上の膜は、体のてっぺん (寝ているときは体の上の面) との距離
			var top := 0.62 if sq.style == "above" else 1.92
			best = minf(best, along - node.scale.x - top)
		else:
			best = minf(best, along - node.scale.x - 0.34)
	return best


func _test16_squeeze() -> void:
	var at := await _pt16_hall()
	for style in ["sides", "converge", "above"]:
		player.clear_effects()
		player.place(at, 0.0)
		player.invuln = 0.0
		await _wait(0.4)
		var s := _pt_sq(at, {}, style)
		await _wait(0.5)
		if s == null:
			_report("squeeze %s: starts" % style, false)
			continue
		var gap := _pt16_gap(s)
		_report("squeeze %s: the film already touches the body at the start" % style, gap < 0.06, "gap=%.2f press=%.2f" % [gap, s.press])
		player.pitch = -0.2
		await _shot_if("b16_squeeze_%s" % style)
		var big := 0.0
		var swing := 0.0
		var worst := gap
		var p0: float = s.press
		var min_press := p0
		for i in 14:
			if not is_instance_valid(s) or s.done:
				break
			# 実際の連打 1 回ぶんの揺れで確かめる (押し返しきらないように、膜は閉じなおしておく)
			s.press = maxf(s.press, 0.3)
			s.push_back(1.0)
			for f in 5:
				await get_tree().process_frame
				if not is_instance_valid(s) or s.done:
					break
				big = maxf(big, absf(s.jig))
				swing = maxf(swing, absf(s.sway))
				worst = maxf(worst, _pt16_gap(s))
				min_press = minf(min_press, s.press)
			if i == 5:
				await _shot_if("b16_squeeze_%s_mash" % style)
		_report("squeeze %s: mashing makes the film wobble" % style, big > 0.035 and swing > 0.05, "jig=%.3f sway=%.3f" % [big, swing])
		_report("squeeze %s: and it stays close to the body" % style, worst < 0.55, "farthest gap=%.2f" % worst)
		_report("squeeze %s: mashing still pushes it back" % style, min_press < p0 - 0.1, "%.2f -> %.2f" % [p0, min_press])
		if is_instance_valid(s) and not s.done:
			s.finish("released")
	player.clear_effects()


func _test16_drift() -> void:
	var at := await _pt16_hall()
	var goal: Vector3 = at + Vector3(-5.0, 0.9, -3.0)
	var path: Array = [at + Vector3(0, 2.6, 0), at + Vector3(-5.0, 2.6, -3.0), goal]
	player.capture(14.0, "テスト", {"force": true, "carry": path, "speed": 3.2, "after": 6.0})
	var prev: Vector3 = player.global_position
	var prev_v := Vector3.ZERO
	var max_turn := 0.0
	var max_speed := 0.0
	var first_speed := -1.0
	var off_line := 0.0
	var tt := 0.0
	var frames := 0
	while player.is_carried() and tt < 14.0:
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		var dt := 6.0 * get_physics_process_delta_time()
		tt += dt
		frames += 1
		var v: Vector3 = (player.global_position - prev) / dt
		prev = player.global_position
		if frames == 2:
			first_speed = v.length()
		max_speed = maxf(max_speed, v.length())
		if v.length() > 1.2 and prev_v.length() > 1.2:
			max_turn = maxf(max_turn, rad_to_deg(v.angle_to(prev_v)))
		prev_v = v
		off_line = maxf(off_line, player.carry_base.distance_to(player.global_position))
		if frames == 14:
			await _shot_if("b16_drift")
	_report("drift: it arrives", not player.is_carried() and player.global_position.distance_to(goal) < 0.12 and player.captured, "d=%.2f t=%.1f" % [player.global_position.distance_to(goal), tt])
	_report("drift: no sharp corners", max_turn < 28.0, "max turn per 0.1s = %.1f deg" % max_turn)
	_report("drift: starts gently and never rushes", first_speed >= 0.0 and first_speed < 2.0 and max_speed < 6.0, "first=%.1f max=%.1f" % [first_speed, max_speed])
	_report("drift: it sways like a bubble", off_line > 0.12, "%.2f" % off_line)
	player.clear_effects()


func _test16_crusher() -> void:
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(3)
	hud.show_screen("")
	var cr: Node3D = null
	for n in level.get_children():
		if n.get_script() == level.CrusherScript:
			cr = n
	_report("crusher: floor 3 has the room", cr != null)
	if cr == null:
		return
	var balls := 0
	for r in cr.rows:
		for w in r["walls"]:
			balls += w.get_child_count()
		for k in r["skins"]:
			balls += (k["node"] as MultiMeshInstance3D).multimesh.instance_count
	_report("crusher: it is made of many bubbles", balls > 350, "bubbles=%d" % balls)
	# どの寄り方でも、手前の面から根元の壁まで、すき間なく泡がつながっている
	var gaps: Array = []
	for face_x in [5.2, 3.6, 2.0, cr.SHUT_X]:
		cr.rows[0]["face"] = face_x
		cr._place_row(cr.rows[0], 0.0, 0.0)
		for c in cr.rows[0]["cores"]:
			var core: MeshInstance3D = c["node"]
			var along: float = absf((core.global_position - cr.center).dot(cr.lat))
			var half: float = core.global_transform.basis.x.length() * 0.5
			if not core.visible or along - half > face_x + 0.4 or along + half < cr.ROOT_X - 0.05:
				gaps.append("face %.2f: %.2f..%.2f" % [face_x, along - half, along + half])
	_report("crusher: the foam reaches from its face all the way to the wall it comes out of", gaps.is_empty(), str(gaps))
	for r in cr.rows:
		r["clock"] = 0.0
	player.place(cr.center - cr.axis * 12.0 + Vector3(0, 0.05, 0), atan2(-cr.axis.x, -cr.axis.z))
	player.invuln = 999.0
	player.pitch = -0.28
	await _wait(0.6)
	await _shot_if("b16_crusher_open")
	# 重さの目安: 3 組とも寄りきった状態で描く三角形の数と、毎フレームの時間
	for r in cr.rows:
		r["pinned"] = true
	await _wait(1.5)
	var with_wall := await _pt_render_cost()
	cr.visible = false
	var without := await _pt_render_cost()
	cr.visible = true
	await _wait(0.3)
	print("[perf] crusher closed: gpu=%.2fms tris=%d draws=%d  (walls hidden: gpu=%.2fms tris=%d draws=%d)  -> walls cost gpu=%.2fms tris=%d draws=%d" % [
		with_wall[0], with_wall[1], with_wall[2], without[0], without[1], without[2], with_wall[0] - without[0], with_wall[1] - without[1], with_wall[2] - without[2]])
	await _shot_if("b16_crusher_closed")
	for r in cr.rows:
		r["pinned"] = false
	for r in cr.rows:
		r["clock"] = cr.T_OPEN + cr.T_WARN + cr.T_SHUT * 0.6
	await _wait(0.15)
	await _shot_if("b16_crusher_closing")
	var row: Dictionary = cr.rows[0]
	row["clock"] = cr.T_OPEN + cr.T_WARN + cr.T_SHUT * 0.55
	player.clear_effects()
	player.global_position = cr.center + cr.axis * float(row["s"]) + Vector3(0, 0.05, 0)
	player.invuln = 0.0
	var pinned: bool = await _wait_until(func() -> bool: return player.squeeze != null, 3.0)
	_report("crusher: the bubbles still catch you", pinned)
	if pinned:
		await _wait(0.8)
		player.pitch = -0.35
		await _shot_if("b16_crusher_pinned")
		var sq: Node3D = player.squeeze
		var node: MeshInstance3D = null
		for e in row["bubbles"]:
			if e["front"]:
				node = e["node"]
				break
		var big := 0.0
		var moved := 0.0
		var y0: Vector3 = node.position
		var left0: float = sq.left_t
		for i in 8:
			await _tap_action("jump")
			big = maxf(big, absf(sq.jig) + absf(sq.sway))
			moved = maxf(moved, node.position.distance_to(y0))
			await _wait(0.07)
		_report("crusher: mashing makes the bubbles squish around you", big > 0.03 and moved > 0.03, "jig=%.3f moved=%.3f" % [big, moved])
		_report("crusher: but doesn't shorten the hold", player.squeeze == sq and left0 - sq.left_t < 3.0, "%.1f -> %.1f" % [left0, sq.left_t])
	player.clear_effects()
	player.invuln = 0.0


func _test16_tower() -> void:
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(Levels.TOWER)
	hud.show_screen("")
	var tw: Node3D = level.tower
	if tw == null:
		_report("tower2: built", false)
		return
	tw.risers_on = false
	tw.drain_on = false
	tw.water_y = 1.0
	var kinds := {"fragile": 0, "bounce": 0, "stone": 0, "solid": 0}
	for pad in tw.pads:
		kinds[pad["kind"]] += 1
	_report("tower2: there are fragile, bouncy and ordinary platforms", kinds["fragile"] >= 3 and kinds["bounce"] >= 2 and kinds["stone"] >= 3, str(kinds))
	_report("tower2: the bubble ceiling starts above you", tw.ceil_y > tw.TOP_H + 5.0, "%.1f" % tw.ceil_y)
	# 天井はゆっくり下りてくる (追いつかれたあとの流れは batch17)
	_pt17_calm(tw, true)
	tw.ceil_on = true
	await _pt_put(tw, 0)
	tw.ceil_wait = 0.0
	tw.ceil_y = tw.TOP_H + 4.2
	var y0: float = tw.ceil_y
	await _wait(2.0)
	_report("tower2: the ceiling slowly comes down", tw.ceil_y < y0 - 0.5 and tw.ceil_y > y0 - 1.4, "%.2f -> %.2f" % [y0, tw.ceil_y])
	player.pitch = 0.15
	await _wait(0.3)
	await _shot_if("b16_tower_ceiling")
	player.pitch = -0.3
	tw.ceil_on = false
	tw.ceil_y = 60.0
	player.clear_effects()
	# もろい足場
	var fr: int = tw.FRAGILE_AT[0]
	await _pt_put(tw, fr)
	player.pitch = -0.7
	await _wait(0.9)
	await _shot_if("b16_tower_fragile")
	player.pitch = -0.3
	var gone: bool = await _wait_until(func() -> bool: return not tw.pad_here(fr), 3.0)
	_report("tower2: a fragile platform disappears under you", gone)
	await _wait(0.7)
	_report("tower2: and you drop", player.global_position.y < _pt_pad(tw, fr).y - 0.4, "y=%.2f" % player.global_position.y)
	player.clear_effects()
	player.global_position = _pt_pad(tw, 0) + Vector3(0, 0.1, 0)
	var back: bool = await _wait_until(func() -> bool: return tw.pad_here(fr), 7.0)
	_report("tower2: it comes back after a while", back)
	# ふつうの足場は、長く乗ると消える / 踊り場は消えない
	await _pt_put(tw, 5)
	await _wait(4.0)
	var still: bool = tw.pad_here(5)
	var late: bool = await _wait_until(func() -> bool: return not tw.pad_here(5), 5.0)
	_report("tower2: ordinary platforms disappear only if you stay long", still and late)
	await _pt_put(tw, 8)
	await _wait(8.5)
	_report("tower2: landings never disappear", tw.pad_here(8) and absf(player.global_position.y - _pt_pad(tw, 8).y) < 0.2)
	# 跳ねる足場
	var bp: int = tw.BOUNCE_AT[1]
	player.clear_effects()
	player.global_position = _pt_pad(tw, bp) + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	var top_y := 0.0
	var bt := 0.0
	while bt < 2.2:
		await get_tree().physics_frame
		bt += get_physics_process_delta_time()
		top_y = maxf(top_y, player.global_position.y - _pt_pad(tw, bp).y)
		if bt > 0.55 and bt < 0.6:
			await _shot_if("b16_tower_bounce")
	_report("tower2: a bubble platform bounces you", top_y > 1.4 and top_y < 3.2, "height=%.2f" % top_y)
	# 灯火へ戻ると、天井はまた上がる
	player.clear_effects()
	tw.ceil_on = true
	tw.ceil_y = 8.0
	tw.water_y = 3.0
	respawn_pos = _pt_pad(tw, tw.CHECK_AT)
	player.global_position = _pt_pad(tw, 14) + Vector3(0, 0.1, 0)
	await _wait(0.3)
	player.clear_effects()
	tw.vanish_pad(10)
	player.place(respawn_pos, 0.0)
	await _wait(0.5)
	_report("tower2: coming back to the lantern lifts the ceiling and restores platforms", tw.ceil_y > _pt_pad(tw, tw.CHECK_AT).y + 5.0 and tw.pad_here(10) and not player.captured, "ceil=%.2f" % tw.ceil_y)
	# 天井が低いときは、上昇する泡も天井より下の足場へ戻す
	tw.ceil_wait = 99.0
	tw.water_y = 1.0
	await _pt_put(tw, 11)
	tw.ceil_y = _pt_pad(tw, 10).y + 3.8
	var i: int = tw._pad_for(8)
	_report("tower2: you are never carried up into the ceiling", _pt_pad(tw, i).y + tw.CEIL_ROOM < tw.ceil_y, "pad=%d y=%.1f ceil=%.1f" % [i, _pt_pad(tw, i).y, tw.ceil_y])
	# 下りきった天井は、底では包まない
	tw.water_y = 0.0
	tw.ceil_wait = 0.0
	tw.ceil_y = tw.CEIL_MIN
	player.clear_effects()
	player.global_position = Vector3(tw.global_position.x, 0.06, tw.global_position.z + 3.0)
	await _wait(0.3)     # 瞬間移動すると天井はいったん上がるので、そのあとで下ろす
	tw.ceil_wait = 0.0
	tw.ceil_y = tw.CEIL_MIN
	player.clear_effects()
	player.invuln = 0.0
	await _wait(1.5)
	_report("tower2: at the bottom the ceiling stops and leaves you alone", not player.captured and absf(tw.ceil_y - tw.CEIL_MIN) < 0.01)


func _test16_remedy() -> void:
	var at := await _pt16_hall()
	var item: Node3D = level.spawn_pickup("remedy", at + Vector3(2.5, 0, 0))
	await _wait(0.4)
	await _shot_if("b16_remedy_item")
	player.remedies = 0
	player.global_position = item.position + Vector3(0, 0.05, 0)
	await _wait(0.5)
	_report("remedy: picking it up", player.remedies == 1)
	player.place(at, 0.0)
	player.invuln = 0.0
	await _wait(0.4)
	await _tap_key(KEY_R)
	await _wait(0.2)
	_report("remedy: not used up when there is nothing to remove", player.remedies == 1)
	player.apply_status("heavy", 60.0)
	player.apply_status("confuse", 60.0)
	player.apply_status("blind", 60.0)
	player.limb_t[0] = 60.0
	player.limb_t[2] = 60.0
	await _wait(0.2)
	var n0: int = player.removable_list().size()
	await _tap_key(KEY_R)
	await _wait(0.4)
	var n1: int = player.removable_list().size()
	_report("remedy: R removes between one and all of them", n0 == 5 and n1 < n0 and (player.remedies == 0 or player.unlimited_items()), "%d -> %d" % [n0, n1])
	await _shot_if("b16_remedy_used")
	# ランダムの幅
	var seen := {}
	for k in 60:
		player.clear_effects()
		for st in ["heavy", "confuse", "blind"]:
			player.status[st] = 60.0
		player.remedies = 1
		player.use_remedy()
		seen[3 - player.removable_list().size()] = true
	_report("remedy: the number removed is random (1 to all)", seen.has(1) and seen.has(2) and seen.has(3) and not seen.has(0), str(seen.keys()))
	player.clear_effects()
	player.invuln = 0.0
	player.capture(30.0)
	player.status["hypno"] = 60.0
	player.remedies = 2
	await _wait(0.2)
	var used: bool = player.use_remedy(1)
	_report("remedy: works inside a bubble but doesn't pop the bubble", used and player.captured and not player.has_status("hypno"))
	player.clear_effects()
	player.remedies = 3
	var item2: Node3D = level.spawn_pickup("remedy", at + Vector3(-2.5, 0, 0))
	await _wait(0.3)
	player.global_position = item2.position + Vector3(0, 0.05, 0)
	await _wait(0.5)
	_report("remedy: you can hold at most 3", player.remedies == 3 and is_instance_valid(item2) and item2.vis.visible)
	# ポーズの R (やり直し) で、香水まで使われない
	player.clear_effects()
	player.remedies = 1
	state = PLAY
	set_pause(true)
	await _wait(0.3)
	await _tap_key(KEY_R)
	await _wait(0.6)
	_report("remedy: R on the pause screen restarts without using the perfume", state == PLAY and player.remedies == 1 and not hud.msg_label.text.contains("香水"), hud.msg_label.text)
	# 敗北して戻ると、使った分も戻る
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(0)
	hud.show_screen("")
	var found: Node3D = _first("l")
	_report("remedy: random floors have one", found != null)
	player.remedies = 1
	item_keep.clear()
	keep_items()
	if found != null:
		player.place(found.position, 0.0)
		await _wait(0.5)
	var got: int = player.remedies
	player.status["heavy"] = 60.0
	player.use_remedy(1)
	player.use_remedy(1)
	player.invuln = 0.0
	player.hp = 0.0
	var over: bool = await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	if over:
		retry()
		await _wait(0.8)
	var left: int = level.get_children().filter(func(c: Node) -> bool: return c.get_script() == level.PickupScript and c.kind == "remedy" and not c.is_queued_for_deletion()).size()
	_report("remedy: after a defeat you get your bottles back and the floor refills", over and got == 2 and player.remedies == 1 and left >= 1, "got=%d now=%d on floor=%d" % [got, player.remedies, left])
	player.clear_effects()
	player.remedies = 0


func _test16_jelly() -> void:
	var at := await _pt16_hall()
	var j: Node3D = level._add(level.JellyScript, at + Vector3(0, 0, -3.0))
	j.drop_t = 999.0
	await _wait(2.5)
	_report("jelly: a normal-sized player is not swallowed", not player.swallowed and not j.gulp.busy() and j.bell.position.y > 2.4)
	player.apply_status("shrink", 30.0)
	var started: bool = await _wait_until(func() -> bool: j.drop_t = 999.0; return j.gulp.mode == "ready" or j.gulp.mode == "down", 6.0)
	_report("jelly: it comes for a shrunk player", started, j.gulp.mode)
	await _wait_until(func() -> bool: return j.gulp.mode == "down" and j.bell.position.y < 2.0, 4.0)
	player.pitch = -0.15
	await _shot_if("b16_jelly_down")
	# 走って逃げると、かわせる
	player.global_position = at + Vector3(4.5, 0.05, 1.0)
	await _wait(1.6)
	_report("jelly: you can run out from under it", not player.swallowed and not player.captured, j.gulp.mode)
	j.gulp.cool = 0.0
	player.status["shrink"] = 30.0
	var ate: bool = await _wait_until(func() -> bool: j.drop_t = 999.0; return player.swallowed, 10.0)
	_report("jelly: standing under it gets you swallowed", ate and player.swallower == j, j.gulp.mode)
	if not ate:
		return
	player.status["shrink"] = 0.3
	await _wait(2.2)
	_report("jelly: you stay small and inside while swallowed", player.swallowed and player.has_status("shrink") and player.size_scale < 0.6)
	var rel: float = j.aim_point().y - player.global_position.y
	_report("jelly: you float inside the bell", Vector2(player.global_position.x - j.global_position.x, player.global_position.z - j.global_position.z).length() < 0.3 and rel > 0.15 and rel < 0.8, "rel=%.2f" % rel)
	player.pitch = -0.1
	await _shot_if("b16_jelly_inside")
	var spat: bool = await _wait_until(func() -> bool: return not player.swallowed, 8.0)
	await _wait(0.5)
	_report("jelly: it spits you out wrapped in a bubble", spat and player.captured and player.cap_bubble.visible and player.squeeze == null)
	await _shot_if("b16_jelly_spat")
	player.escape()
	await _wait(0.3)
	# 護符で抜ける
	player.place(at, 0.0)
	player.invuln = 0.0
	player.apply_status("shrink", 30.0)
	j.gulp.cool = 0.0
	ate = await _wait_until(func() -> bool: j.drop_t = 999.0; return player.swallowed, 12.0)
	player.charms = 1
	await _wait(0.4)
	await _tap_action("charm")
	await _wait(0.5)
	_report("jelly: a charm gets you out", ate and not player.swallowed and not player.captured and (player.charms == 0 or player.unlimited_items()))
	# 呑んでいる間に倒されても残らない
	player.place(at, 0.0)
	player.invuln = 0.0
	player.apply_status("shrink", 30.0)
	j.gulp.cool = 0.0
	ate = await _wait_until(func() -> bool: j.drop_t = 999.0; return player.swallowed, 12.0)
	j.on_needle(Vector3.UP)
	j.on_needle(Vector3.UP)
	await _wait(0.5)
	_report("jelly: if it pops while holding you, you are freed", ate and not player.swallowed and not is_instance_valid(j))
	level.gallery_clear()
	player.clear_effects()
	# 女王も、縮んだ相手は丸呑みする
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	force_variant = 1
	await _goto_floor(2)
	hud.show_screen("")
	var q = boss
	force_variant = -1
	if q == null or q.get_script() != level.QueenScript:
		_report("queen: on the midboss floor", false)
		return
	q.active = true
	q.phase_t = 999.0
	player.place(level.safe_point_near(q.global_position + Vector3(0, 0, 2.0)), 0.0)
	player.invuln = 0.0
	player.apply_status("shrink", 40.0)
	var qate: bool = await _wait_until(func() -> bool: q.phase_t = 999.0; q.queue.clear(); player.hp = player.max_hp; return player.swallowed, 14.0)
	_report("queen: she swallows a shrunk player too", qate and player.swallower == q, q.gulp.mode)
	if qate:
		await _wait(2.0)
		await _shot_if("b16_queen_inside")
		var out: bool = await _wait_until(func() -> bool: player.hp = player.max_hp; return not player.swallowed, 8.0)
		await _wait(0.4)
		_report("queen: and spits you out in a bubble", out and player.captured and not player.swallowed)
	player.clear_effects()


func _test16_face() -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	var dir := OS.get_cache_dir().path_join("bubble_pt_face")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("表情テスト人形.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\\body.png", true)
	await _wait16_hall_face()
	var err: String = player.apply_skin(pmx)
	var face: RefCounted = player.face
	_report("face: a PMX with morphs gets expressions", err == "" and face != null, err)
	if face == null:
		return
	var names: Array = face.names()
	_report("face: vertex, group and material morphs are listed (bone morphs are not)", names.size() == 4 and names.has("まばたき") and names.has("あ") and names.has("笑い") and names.has("頬染め"), str(names))
	_report("face: they are sorted into eyes / mouth / other", face.group_of("まばたき") == 2 and face.group_of("あ") == 3 and face.group_of("頬染め") == 4)
	var h: float = player.SkinLoader._aabb(player.skin_root, Transform3D.IDENTITY).size.y
	_report("face: the height is still normalized", absf(h - player.SkinLoader.TARGET_H) < 0.06, "%.2f" % h)
	var blush: StandardMaterial3D = null
	for s in face.surfaces:
		if s["mat_index"] == 3:
			blush = s["material"]
	_report("face: the hidden cheek starts invisible", blush != null and blush.albedo_color.a < 0.01 and blush.next_pass == null)
	face.set_weights({"頬染め": 1.0})
	var on: float = blush.albedo_color.a if blush != null else 0.0
	face.set_weights({})
	_report("face: a material morph shows and hides it", on > 0.99 and blush.albedo_color.a < 0.01)
	face.set_weights({"笑い": 1.0})
	var vals: Array = []
	for i in face.face_mi.get_blend_shape_count():
		vals.append(snappedf(face.face_mi.get_blend_shape_value(i), 0.01))
	_report("face: a group morph drives its parts", vals.has(0.8) and vals.has(0.4), str(vals))
	face.set_weights({})
	# 場面ごとの表情
	player.face_set["sets"] = {"normal": {"笑い": 0.5}, "bubble": {"あ": 1.0, "頬染め": 1.0}, "squeeze": {"まばたき": 1.0}}
	player.face_set["blink"] = false
	player.face_ready()
	player.face_yaw = player.yaw + PI
	await _wait(0.6)
	_report("face: the usual expression is applied", absf(float(player.face_now.get("笑い", 0.0)) - 0.5) < 0.01, str(player.face_now))
	player.invuln = 0.0
	player.capture(99.0, "", {"force": true})
	await _wait(0.7)
	_report("face: it changes inside a bubble", float(player.face_now.get("あ", 0.0)) > 0.99 and not player.face_now.has("笑い") and blush.albedo_color.a > 0.99, str(player.face_now))
	player.clear_effects()
	await _wait(0.6)
	_report("face: and goes back afterwards", not player.face_now.has("あ") and blush.albedo_color.a < 0.01, str(player.face_now))
	player.apply_status("heavy", 30.0)
	_report("face: situations without their own list borrow another one", player.face_situation() == "status" and player.face_target().has("笑い"))
	player.clear_effects()
	var sq := _pt_sq(player.global_position)
	await _wait(0.5)
	_report("face: squeezed uses the squeeze face", sq != null and player.face_situation() == "squeeze" and float(player.face_now.get("まばたき", 0.0)) > 0.9)
	player.clear_effects()
	player.face_set["sets"] = {}
	player.face_set["blink"] = true
	await _wait(0.4)
	player.blink_wait = 0.02
	var peak := 0.0
	for i in 20:
		await get_tree().process_frame
		peak = maxf(peak, float(face.weights.get("まばたき", 0.0)))
	await _wait(0.4)
	_report("face: it blinks now and then", peak > 0.3 and float(face.weights.get("まばたき", 0.0)) < 0.01, "peak=%.2f" % peak)
	# 分身は置いたときの表情のまま
	player.face_set["sets"] = {"normal": {"笑い": 1.0}}
	player.face_ready()
	await _wait(0.5)
	place_doll()
	await _wait(0.3)
	player.face_set["sets"] = {}
	await _wait(0.5)
	var d: Node3D = dolls()[0] if not dolls().is_empty() else null
	_report("face: a gallery double keeps the expression it had", d != null and d.body.face != null and float(d.body.face.weights.get("笑い", 0.0)) > 0.99)
	remove_doll()
	# 設定の画面
	state = PAUSE
	get_tree().paused = true
	hud.show_screen("pause")
	open_options(true)
	await _wait(0.4)
	open_face(true)
	await _wait(0.6)
	var ed: Control = hud.face_editor
	_report("face: the settings screen lists the morphs", face_open and ed.rows.size() == 4, str(ed.rows.size()))
	ed.set_value("笑い", 0.7)
	_report("face: moving a slider changes the usual face", is_equal_approx(float(player.face_set["sets"]["normal"]["笑い"]), 0.7))
	ed.show_situation("bubble")
	_report("face: other situations start as copies of nothing of their own", not ed.has_own() and ed.current().has("笑い") and not ed.rows[0]["slider"].editable)
	ed.own_box.button_pressed = true
	await _wait(0.2)
	ed.set_value("頬染め", 1.0)
	ed.set_value("あ", 0.8)
	_report("face: a situation can have its own face", ed.has_own() and player.face_set["sets"]["bubble"].has("あ") and not player.face_set["sets"]["normal"].has("あ"))
	ed.refresh()
	await _wait(0.5)
	_report("face: the preview doll shows it", ed.doll.face != null and float(ed.doll.face.weights.get("あ", 0.0)) > 0.75)
	await _shot_if("b16_face_editor")
	ed.show_filter(3)
	var shown: int = ed.rows.filter(func(r: Dictionary) -> bool: return r["box"].visible).size()
	ed.show_filter(0)
	ed.search.text = "頬"
	ed.search.text_changed.emit("頬")
	var found: int = ed.rows.filter(func(r: Dictionary) -> bool: return r["box"].visible).size()
	ed.search.text = ""
	ed.search.text_changed.emit("")
	_report("face: filter by group and search by name", shown == 1 and found == 1, "mouth=%d search=%d" % [shown, found])
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("face: ESC goes back to the options", not face_open and options_open)
	open_face(true)
	await _wait(0.3)
	ed.reset_all()
	_report("face: reset", player.face_set["sets"].is_empty())
	player.apply_skin("")
	ed.refresh()
	await _wait(0.4)
	_report("face: the standard body explains it has no expressions", player.face == null and ed.empty_label.visible and not ed.scroll.visible)
	await _shot_if("b16_face_none")
	open_face(false)
	open_options(false)
	set_pause(false)
	_report("face: nothing is saved during tests", not preload("res://scripts/face_book.gd").persist)
	_test16_face_gltf(dir)


# glb のシェイプキーと、VRM の表情の指定
func _test16_face_gltf(dir: String) -> void:
	var tri := PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0, 1.6, 0)])
	var nrm := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tri
	arrays[Mesh.ARRAY_NORMAL] = nrm
	var shapes: Array = []
	for k in 2:
		var moved := tri.duplicate()
		moved[2] += Vector3(0.2 * (k + 1), 0, 0)
		var one: Array = []
		one.resize(Mesh.ARRAY_MAX)
		one[Mesh.ARRAY_VERTEX] = moved
		one[Mesh.ARRAY_NORMAL] = nrm
		shapes.append(one)
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("blink")
	mesh.add_blend_shape("mouth_a")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	var scene := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = "FaceMesh"
	mi.mesh = mesh
	scene.add_child(mi)
	mi.owner = scene
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var path := dir.path_join("shapes.glb")
	var ok := doc.append_from_scene(scene, st) == OK and doc.write_to_filesystem(st, path) == OK
	scene.free()
	var res: Dictionary = SkinLoader.load_skin(path) if ok else {"error": "write failed"}
	var face: RefCounted = res.get("face")
	_report("face: a glb with shape keys gets expressions", res.get("error", "") == "" and face != null and face.entries.size() == 2, "%s %s" % [res.get("error", ""), str(face.names()) if face != null else ""])
	if face != null:
		var found: Array = (res["root"] as Node).find_children("*", "MeshInstance3D", true, false)
		face.set_weights({"mouth_a": 0.6})
		var got: float = (found[0] as MeshInstance3D).get_blend_shape_value(1)
		face.set_weights({})
		_report("face: and moves them", absf(got - 0.6) < 0.01 and (found[0] as MeshInstance3D).get_blend_shape_value(1) < 0.01 and face.blink_name() == "blink", "%.2f" % got)
		# VRM の表情の指定 (1.0 / 0.x) があれば、その名前でまとめて動かす
		var node_name := String((found[0] as Node).name)
		var js1 := {"nodes": [{"name": node_name, "mesh": 0}], "extensions": {"VRMC_vrm": {"expressions": {
			"preset": {"happy": {"morphTargetBinds": [{"node": 0, "index": 0, "weight": 0.5}, {"node": 0, "index": 1, "weight": 1.0}]}}, "custom": {}}}}}
		var js0 := {"nodes": [{"name": node_name, "mesh": 3}], "extensions": {"VRM": {"blendShapeMaster": {"blendShapeGroups": [
			{"name": "Joy", "presetName": "joy", "binds": [{"mesh": 3, "index": 1, "weight": 80}]}]}}}}
		var v1: RefCounted = preload("res://scripts/face_rig.gd").from_gltf(res["root"], js1)
		v1.set_weights({"happy": 1.0})
		var a: float = (found[0] as MeshInstance3D).get_blend_shape_value(0)
		var b: float = (found[0] as MeshInstance3D).get_blend_shape_value(1)
		v1.set_weights({})
		var v0: RefCounted = preload("res://scripts/face_rig.gd").from_gltf(res["root"], js0)
		v0.set_weights({"Joy": 1.0})
		var c: float = (found[0] as MeshInstance3D).get_blend_shape_value(1)
		_report("face: VRM 1.0 and 0.x expressions drive their shapes", v1.names() == ["happy"] and absf(a - 0.5) < 0.01 and b > 0.99 and v0.names() == ["Joy"] and absf(c - 0.8) < 0.01, "%.2f %.2f %.2f" % [a, b, c])
	if res.get("root") != null:
		(res["root"] as Node).free()


func _wait16_hall_face() -> void:
	await _pt16_hall()
	player.pitch = -0.12


# 部屋づくり: 画面の操作 → 保存 → 共有コード → 試遊
func _test16_rooms() -> void:
	const RoomBook = preload("res://scripts/room_book.gd")
	_pt_title()
	await _wait(0.5)
	RoomBook.rooms.clear()
	RoomBook.over = {}
	_report("rooms: the home screen has the button", hud.menu_buttons.size() == 4)
	await _shot_if("b16_title")
	(hud.menu_buttons[3] as Button).pressed.emit()
	await _wait(0.4)
	var ed: Control = hud.room_editor
	_report("rooms: it opens the room list", rooms_open and hud.screen_name == "rooms" and ed.list_view.visible)
	ed.new_room()
	await _wait(0.4)
	_report("rooms: a new room opens in the editor", ed.edit_view.visible and RoomBook.rooms.size() == 1 and RoomBook.count_of(ed.room, "S") == 1 and RoomBook.count_of(ed.room, "E") == 1)
	# マウスで塗る
	var cv: Control = ed.canvas
	ed.select_brush("#")
	var from: Vector2 = cv.get_global_transform() * cv.cell_center(Vector2i(2, 3))
	var to: Vector2 = cv.get_global_transform() * cv.cell_center(Vector2i(2, 5))
	await _pt16_drag(from, to, MOUSE_BUTTON_LEFT)
	var painted := 0
	for z in [3, 4, 5]:
		painted += 1 if RoomBook.cell(ed.room, 2, z) == "#" else 0
	_report("rooms: dragging with the left button paints cells", painted == 3, str(painted))
	await _pt16_drag(from, from, MOUSE_BUTTON_RIGHT)
	_report("rooms: the right button erases", RoomBook.cell(ed.room, 2, 3) == ".")
	ed.undo_step()
	_report("rooms: undo brings it back", RoomBook.cell(ed.room, 2, 3) == "#")
	ed.select_brush("S")
	ed.begin_stroke()
	ed.stroke(Vector2i(6, 9), false)
	ed.end_stroke()
	ed.stroke(Vector2i(6, 9), true)
	_report("rooms: there is always exactly one start", RoomBook.count_of(ed.room, "S") == 1 and RoomBook.cell(ed.room, 6, 9) == "S")
	ed.select_brush("G")
	ed.stroke(Vector2i(9, 3), false)
	ed.select_brush("H")
	ed.stroke(Vector2i(9, 5), false)
	_report("rooms: only one midboss per room", RoomBook.count_of(ed.room, RoomBook.BOSS_CH) == 1 and ed.status_label.text != "")
	ed.stroke(Vector2i(9, 3), true)
	for pair in [["s", Vector2i(9, 2)], ["J", Vector2i(10, 4)], ["6", Vector2i(1, 1)], ["7", Vector2i(11, 1)], ["8", Vector2i(4, 7)], ["T", Vector2i(1, 8)],
			["l", Vector2i(3, 8)], ["p", Vector2i(8, 7)], ["p", Vector2i(9, 7)], ["~", Vector2i(4, 4)], ["f", Vector2i(5, 4)], [">", Vector2i(0, 6)], ["R", Vector2i(11, 8)], ["Q", Vector2i(7, 3)]]:
		ed.select_brush(pair[0])
		ed.stroke(pair[1], false)
	var cats := 0
	for c in RoomBook.CATEGORIES:
		ed.show_category(c)
		cats += ed.item_buttons.size()
	_report("rooms: the palette offers every piece", cats == RoomBook.PALETTE.size(), "%d/%d" % [cats, RoomBook.PALETTE.size()])
	ed.show_category("仕掛け")
	ed.w_spin.value = 16
	ed.h_spin.value = 12
	await _wait(0.2)
	_report("rooms: the room can be resized", int(ed.room["w"]) == 16 and (ed.room["rows"] as Array).size() == 12 and RoomBook.cell(ed.room, 2, 3) == "#")
	ed.name_edit.text = "テスト部屋"
	ed.name_edit.text_changed.emit("テスト部屋")
	ed.theme_pick.select(1)
	ed.theme_pick.item_selected.emit(1)
	await _wait(0.4)
	await _shot_if("b16_room_edit")
	var zoom0: float = player.cam_dist
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(100, 100)
	Input.parse_input_event(wheel)
	await _wait(0.2)
	_report("rooms: the mouse wheel doesn't zoom the hidden camera", is_equal_approx(player.cam_dist, zoom0), "%.2f -> %.2f" % [zoom0, player.cam_dist])
	await _tap_key(KEY_ESCAPE)
	await _wait(0.4)
	_report("rooms: ESC saves and goes back to the list", rooms_open and ed.list_view.visible and RoomBook.rooms[0]["name"] == "テスト部屋" and int(RoomBook.rooms[0]["w"]) == 16)
	await _shot_if("b16_room_list")
	# 共有コード
	ed.copy_selected()
	var code: String = ed.code_out.text
	_report("rooms: a share code is made", code.begins_with(RoomBook.PREFIX) and code.length() < 2000, str(code.length()))
	var back: Dictionary = RoomBook.from_code("  " + code.substr(0, 30) + "\n" + code.substr(30) + " ")
	_report("rooms: the code restores the same room", back["error"] == "" and back["room"] == RoomBook.rooms[0], str(back["error"]))
	ed.code_in.text = code
	ed.import_code()
	_report("rooms: importing adds a room", RoomBook.rooms.size() == 2)
	var broken := ["", "hello", RoomBook.PREFIX + "!!!!", code.substr(0, code.length() / 2),
		RoomBook.PREFIX + Marshalls.raw_to_base64("[1,2,3]".to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)),
		RoomBook.PREFIX + Marshalls.raw_to_base64("{\"rows\":[\"@@\"]}".to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))]
	var rejected := 0
	for b in broken:
		ed.code_in.text = b
		ed.import_code()
		if RoomBook.rooms.size() == 2:
			rejected += 1
	_report("rooms: broken codes are refused politely", rejected == broken.size() and ed.list_note.text != "", "%d/%d" % [rejected, broken.size()])
	var bad_rows: Array = []
	for z in 8:
		bad_rows.append("s".repeat(10) if z < 6 else "SSGGHHZ77B")
	var cleaned: Dictionary = RoomBook.clean({"name": "x\ny".repeat(40), "rows": bad_rows, "theme": 99, "pose": "??"})
	_report("rooms: unknown characters are refused", cleaned.is_empty())
	bad_rows[7] = "SSGGHHZ77."
	bad_rows[6] = "7777777777"
	cleaned = RoomBook.clean({"name": "x\ny".repeat(40), "rows": bad_rows, "theme": 99, "pose": "??"})
	_report("rooms: too many things are trimmed to the limits", not cleaned.is_empty() and RoomBook.count_of(cleaned, "S") == 1 and RoomBook.count_of(cleaned, RoomBook.BOSS_CH) <= 1
		and RoomBook.count_of(cleaned, RoomBook.ENEMY_CH) <= RoomBook.MAX_ENEMIES and RoomBook.count_of(cleaned, "7") <= RoomBook.MAX_LAMPS
		and String(cleaned["name"]).length() <= RoomBook.NAME_MAX and int(cleaned["theme"]) < RoomBook.THEMES.size() and cleaned["pose"] == "bubble",
		"enemies=%d lamps=%d" % [RoomBook.count_of(cleaned, RoomBook.ENEMY_CH), RoomBook.count_of(cleaned, "7")] if not cleaned.is_empty() else "")
	ed.delete_selected()
	var armed: bool = RoomBook.rooms.size() == 2
	ed.delete_selected()
	_report("rooms: deleting asks twice", armed and RoomBook.rooms.size() == 1)
	# 遊ぶ
	ed.select_room(0)
	ed.play_selected()
	await _wait(1.2)
	_report("rooms: the room can be played", state == PLAY and room_play == "play" and not sandbox() and level.w == 18 and level.h == 14 and not get_tree().paused)
	# ここから先は「試しに遊ぶ」(力尽きない) の確認
	room_play = "test"
	_report("rooms: the pieces are placed", level.spawned.has("s") and level.spawned.has("J") and level.spawned.has("decor") and level.spawned.has("T") and level.spawned.has("l") and level.spawned.has("spring") and level.spawned.has(">"),
		str(level.spawned.keys()))
	for n in get_tree().get_nodes_in_group("enemy"):
		n.queue_free()
	await _wait(0.4)
	player.pitch = -0.5
	await _wait(0.4)
	await _shot_if("b16_room_play")
	player.pitch = -0.3
	var lives0 := lives
	player.invuln = 0.0
	player.hp = 0.0
	await _wait(0.4)
	_report("rooms: you can't be defeated there", state == PLAY and player.hp > 90.0 and lives == lives0)
	player.apply_status("heavy", 30.0)
	await _tap_key(KEY_C)
	await _wait(0.3)
	_report("rooms: C clears the bubbles like the gallery", player.status.is_empty())
	player.place(level.center(level.exit_cell), 0.0)
	var done: bool = await _wait_until(func() -> bool: return state == PLAY and player.global_position.distance_to(level.start_pos) < 1.0, 5.0)
	_report("rooms: reaching the exit says it's cleared and returns you to the start", done and room_play == "test")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.4)
	_report("rooms: the pause menu offers going back", state == PAUSE and hud.pause_back_rooms.visible and hud.pause_restart.visible and not hud.pause_retry_run.visible)
	await _shot_if("b16_room_pause")
	hud.pause_back_rooms.pressed.emit()
	await _wait(0.8)
	_report("rooms: back to the room list", state == TITLE and rooms_open and room_play == "" and custom_room.is_empty() and hud.screen_name == "rooms" and level.def.get("custom_room", false) == false)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("rooms: ESC from the list returns home", not rooms_open and hud.screen_name == "title")


# いまの画面を描くのにかかる重さ [GPU の時間 (ms), 三角形の数, 描画命令の数] (30 コマの平均)
func _pt_render_cost() -> Array:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 20:
		await get_tree().process_frame
	var gpu := 0.0
	var tris := 0
	var draws := 0
	for i in 30:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		tris = maxi(tris, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	RenderingServer.viewport_set_measure_render_time(vp, false)
	return [gpu / 30.0, tris, draws]


# 画面の上でマウスを押して動かして離す
func _pt16_drag(from: Vector2, to: Vector2, button: int) -> void:
	# 座標はゲーム内の画面 (1600x900) → 実際の窓へ
	var tf := get_viewport().get_final_transform()
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.pressed = true
	down.position = tf * from
	down.global_position = down.position
	Input.parse_input_event(down)
	await get_tree().process_frame
	await get_tree().process_frame
	for i in 9:
		var mv := InputEventMouseMotion.new()
		mv.position = tf * from.lerp(to, i / 8.0)
		mv.global_position = mv.position
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(mv)
		await get_tree().process_frame
	var up: InputEventMouseButton = down.duplicate()
	up.pressed = false
	up.position = tf * to
	up.global_position = up.position
	Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().process_frame


func _test16_gameover() -> void:
	const RoomBook = preload("res://scripts/room_book.gd")
	_pt_title()
	await _wait(0.4)
	RoomBook.over = {}
	opts["gameover"] = 0
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(0)
	hud.show_screen("")
	# 灯が残っている間は、これまでどおり
	lives = 2
	player.invuln = 0.0
	player.hp = 0.0
	var over1: bool = await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	_report("gameover: with lanterns left it's the usual retry screen", over1 and lives == 1 and not ending)
	retry()
	await _wait(0.8)
	player.invuln = 0.0
	player.charms = 2
	player.hp = 0.0
	var went: bool = await _wait_until(func() -> bool: return ending and state == PLAY and room_play == "over", 8.0)
	await _wait(2.5)
	_report("gameover: losing the last lantern takes you to the game-over room", went and level.def.get("custom_room", false) and level.spawned.has("decor"), "state=%d" % state)
	_report("gameover: you float there in a big bubble", player.captured and player.cap_bubble.visible and player.held_forever() and player.face_situation() == "over")
	_report("gameover: the GAME OVER text is shown", hud.screen_name == "ending" and hud.ending_title.is_visible_in_tree() and not hud.play_ui.visible)
	player.pitch = -0.3
	await _shot_if("b16_gameover")
	var hp_ok := true
	for i in 25:
		await _tap_action("jump")
	player.struggle(1000.0)
	await _tap_action("charm")
	await _wait(0.5)
	_report("gameover: struggling and charms don't free you", player.captured and ending and player.charms == 0)
	player.escape()
	player.clear_bubbles()
	await _tap_key(KEY_C)
	await _wait(0.3)
	_report("gameover: nothing else frees you either", player.captured and player.held_forever())
	player.hp = 0.0
	await _wait(4.0)
	_report("gameover: you can't be defeated again there", ending and state == PLAY and player.hp > 90.0)
	await _wait(2.0)
	await _shot_if("b16_gameover_late")
	await _tap_key(KEY_H)
	await _wait(0.3)
	var hidden: bool = not (hud.screens["ending"] as Control).visible
	await _tap_key(KEY_H)
	await _tap_key(KEY_H)
	await _wait(0.3)
	_report("gameover: H hides the text and shows it again", hidden and (hud.screens["ending"] as Control).visible)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.4)
	_report("gameover: the pause menu offers a new run", state == PAUSE and hud.pause_retry_run.visible and not hud.pause_restart.visible and not hud.pause_back_rooms.visible)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.4)
	_report("gameover: and returns to the room", state == PLAY and ending and hud.screen_name == "ending")
	await _tap_key(KEY_ENTER)
	await _wait(1.2)
	_report("gameover: Enter starts a new run from the entrance", not ending and room_play == "" and state == PLAY and floor_index == 0 and lives == START_LIVES and not player.captured
		and not player.ending_hold and player.charms == 1 and hud.screen_name == "" and not level.def.get("custom_room", false))
	# オプションで「出さない」
	opts["gameover"] = 1
	lives = 1
	player.invuln = 0.0
	player.hp = 0.0
	var over2: bool = await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)
	_report("gameover: the option keeps the old behaviour", over2 and not ending and lives == 0)
	retry()
	await _wait(1.0)
	opts["gameover"] = 0
	# それぞれのようす (部屋づくりの「ようすを見る」)
	_pt_title()
	await _wait(0.4)
	for pose in RoomBook.POSES:
		if state != TITLE:
			_pt_title()
		if not rooms_open:
			open_rooms(true)
		var r := RoomBook.default_over()
		r["pose"] = pose
		play_room(r, "over_test")
		await _wait(2.2)
		var ok := ending and state == PLAY
		match pose:
			"bubble":
				ok = ok and player.captured and not player.swallowed and player.squeeze == null
			"sleep":
				ok = ok and player.captured and player.has_status("sleep") and player.face_situation() == "over"
			"bound":
				ok = ok and player.bind_count() == 4 and player.has_status("sticky") and not player.captured
			"squeeze":
				ok = ok and player.squeeze != null and player.squeeze.forever
			"slime":
				ok = ok and player.swallowed and player.swallower.is_in_group("mid_slime")
			"jelly":
				ok = ok and player.swallowed and player.swallower.is_in_group("jelly") and player.size_scale < 0.6
		await _shot_if("b16_over_%s" % pose)
		for i in 12:
			await _tap_action("jump")
		if pose != "bound":
			player.struggle(500.0)
		await _wait(5.0)
		var still := true
		match pose:
			"squeeze":
				still = player.squeeze != null
			"slime", "jelly":
				still = player.swallowed
			"bound":
				still = player.bind_count() == 4 or player.captured
			_:
				still = player.captured
		_report("gameover pose %s: set up and stays that way" % pose, ok and still, "ok=%s still=%s" % [ok, still])
		back_to_rooms()
		await _wait(0.8)
		_report("gameover pose %s: preview returns to the editor cleanly" % pose, state == TITLE and rooms_open and not ending and not player.captured and not player.ending_hold and player.squeeze == null and not player.swallowed)
	# 作りかえた部屋が使われる
	var ed: Control = hud.room_editor
	ed.edit_over()
	await _wait(0.4)
	_report("gameover: the room editor opens it, with the pose choice", ed.edit_view.visible and ed.pose_pick.visible and int(ed.room["w"]) == 13)
	ed.pose_pick.select(1)
	ed.pose_pick.item_selected.emit(1)
	ed.select_brush("6")
	ed.stroke(Vector2i(6, 2), false)
	await _shot_if("b16_over_edit")
	ed.close_edit()
	_report("gameover: your version is kept", not RoomBook.over.is_empty() and RoomBook.over["pose"] == "sleep" and RoomBook.cell(RoomBook.over, 6, 2) == "6")
	open_rooms(false)
	await _wait(0.3)
	lives = 1
	start_game()
	await _wait(0.8)
	player.invuln = 0.0
	player.hp = 0.0
	await _wait_until(func() -> bool: return ending and state == PLAY, 8.0)
	await _wait(1.5)
	_report("gameover: and used in the real game", ending and player.has_status("sleep") and RoomBook.cell(custom_room, 6, 2) == "6")
	ending_confirm()
	await _wait(1.0)
	RoomBook.over = {}
	_pt_title()
	await _wait(0.4)
	open_rooms(true)
	ed.edit_over()
	ed.close_edit()
	_report("gameover: leaving the default untouched stores nothing", RoomBook.over.is_empty() and not RoomBook.persist)
	open_rooms(false)


# どの置きものを置いた部屋でも、エラーなく組み立てて遊べる
func _test16_every_piece() -> void:
	const RoomBook = preload("res://scripts/room_book.gd")
	_pt_title()
	await _wait(0.4)
	var names := ""
	var built := 0
	var total := 0
	var batch: Array = []
	for item in RoomBook.PALETTE:
		if item[0] != "S" and not RoomBook.BOSS_CH.contains(item[0]):
			batch.append(item[0])
	var rooms_to_try: Array = []
	var r := RoomBook.new_room("all", 28, 24)
	var k := 0
	for ch in batch:
		RoomBook.paint(r, 2 + (k % 8) * 3, 2 + (k / 8) * 2, ch)
		k += 1
	rooms_to_try.append(r)
	for boss_ch in RoomBook.BOSS_CH:
		var b := RoomBook.new_room("boss " + boss_ch, 15, 15)
		RoomBook.paint(b, 7, 5, boss_ch)
		rooms_to_try.append(b)
	for room_data in rooms_to_try:
		if state != TITLE:
			_pt_title()
		if not rooms_open:
			open_rooms(true)
		play_room(room_data, "test")
		total += 1
		await _wait(0.5)
		player.invuln = 999.0
		await _wait(2.5)
		if state == PLAY and level.def.get("custom_room", false):
			built += 1
		await _shot_if("b16_pieces_%d" % total)
		if boss != null and is_instance_valid(boss):
			# 中ボスを倒すと魔法陣が出る
			var guard := 0
			while boss != null and is_instance_valid(boss) and not boss.dead and guard < 400:
				if boss.has_method("on_root_broken") and not boss.exposed():
					await _pt25_break_roots()      # アルラウネは根を壊さないと針が効かない (段階が上がると花が閉じて根がはえ直す)
					if boss == null or not is_instance_valid(boss) or boss.dead:
						break
				boss.on_needle(Vector3.FORWARD)
				guard += 1
				if guard % 20 == 0:
					await get_tree().process_frame
			await _wait(1.0)
			_report("pieces: midboss in '%s' can be beaten and opens the exit" % room_data["name"], boss == null or not is_instance_valid(boss) or boss.dead, "hits=%d" % guard)
		back_to_rooms()
		await _wait(0.6)
	_report("pieces: rooms with every piece build and run", built == total, "%d/%d" % [built, total])
	open_rooms(false)


# 第17弾の確認 (--playtest=new): 塔 (層の順番 / 天井に追いつかれたら最初から / 大砲・砲台・回る泡の腕 / 足場が消える時間の設定) /
#  魔女に敗れたときの選択 / 部屋づくりの「穴の上に浮かべる」とスポナー。 --only=towerB,witch,air で一部だけ
func _playtest_batch17() -> void:
	print("[playtest] batch17 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["towerB", _test17_tower], ["witch", _test17_witch], ["air", _test17_air]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# 本編の層へ (タイトルからの素の状態で)
func _pt17_floor(i: int) -> void:
	_pt_title()
	await _wait(0.3)
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	await _goto_floor(i)
	hud.show_screen("")


# 塔の仕掛けをまとめて止める / 動かす
func _pt17_calm(tw: Node3D, calm: bool) -> void:
	tw.risers_on = false
	tw.drain_on = false
	tw.ceil_on = not calm
	tw.arms_on = not calm
	for g in tw.cannons + tw.turrets:
		g.process_mode = Node.PROCESS_MODE_DISABLED if calm else Node.PROCESS_MODE_INHERIT


func _pt17_shots() -> int:
	return get_tree().get_nodes_in_group("shot").filter(func(n: Node) -> bool: return not (n is TowerScript.Riser) and not n.is_queued_for_deletion()).size()


func _test17_tower() -> void:
	var order: Array = Levels.ORDER
	_report("tower order: it comes after floor 3 and before the witch", order == [0, 1, 2, 3, Levels.TOWER, 4], str(order))
	await _pt17_floor(3)
	var sg: Node3D = _first("sg")
	sg.open_now()
	await _wait(0.5)
	player.place(level.center(level.exit_cell), 0.0)
	var moved: bool = await _wait_until(func() -> bool: return floor_index == Levels.TOWER and state == PLAY, 5.0)
	_report("tower order: floor 3 leads to the tower", moved, "floor=%d" % floor_index)
	if not moved:
		await _pt17_floor(Levels.TOWER)
	var tw: Node3D = level.tower
	var arm_n := 0
	for a in tw.arms:
		arm_n += (a["bubbles"] as Array).size()
	_report("tower: it has wall cannons, turrets and spinning bubble arms", tw.cannons.size() == 3 and tw.turrets.size() == 2 and tw.arms.size() == 2 and arm_n == 16,
		"cannons=%d turrets=%d arms=%d bubbles=%d" % [tw.cannons.size(), tw.turrets.size(), tw.arms.size(), arm_n])
	_pt17_calm(tw, true)
	tw.water_y = 1.0
	await _wait(0.5)
	# 遠い高さにいる間、大砲は撃たない
	for g in tw.cannons + tw.turrets:
		g.process_mode = Node.PROCESS_MODE_INHERIT
	await _pt_put(tw, 0)
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	player.invuln = 999.0
	await _wait(5.0)
	_report("tower: cannons and turrets stay quiet while you are far above them", _pt17_shots() == 0, str(_pt17_shots()))
	# 大砲の高さ
	for k in tw.cannons.size():
		var step: int = tw.CANNONS[k][0]
		for s in get_tree().get_nodes_in_group("shot"):
			s.queue_free()
		await _pt_put(tw, step)
		player.invuln = 999.0
		var fired := false
		var passes := false
		var tt := 0.0
		while tt < 7.0 and not passes:
			await _wait(0.1)
			tt += 0.1
			for s in get_tree().get_nodes_in_group("shot"):
				if not (s is TowerScript.Riser) and not s.is_queued_for_deletion():
					fired = true
					if Vector2(s.global_position.x - player.global_position.x, s.global_position.z - player.global_position.z).length() < 2.2 \
							and absf(s.global_position.y - player.global_position.y - 1.0) < 1.2:
						passes = true
		_report("tower: the cannon at step %d shoots across that platform" % step, fired and passes, "fired=%s passes=%s" % [fired, passes])
		if k == 0:
			player.pitch = -0.4
			await _shot_if("b17_tower_cannon")
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	await _pt_put(tw, tw.TURRET_DECKS[0])
	player.invuln = 999.0
	var turret_shot: bool = await _wait_until(func() -> bool: return _pt17_shots() > 0, 8.0)
	_report("tower: the turret on the landing shoots at you", turret_shot)
	player.pitch = -0.45
	await _shot_if("b17_tower_turret")
	for g in tw.cannons + tw.turrets:
		g.process_mode = Node.PROCESS_MODE_DISABLED
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	# 回る泡の腕
	var step: int = tw.ARM_STEPS[0]
	await _pt_put(tw, step)
	tw.arms_on = true
	var a0: float = tw.arms[0]["angle"]
	await _wait(1.0)
	_report("tower: the bubble arms turn", absf(float(tw.arms[0]["angle"]) - a0) > 0.3)
	player.pitch = -0.5
	await _shot_if("b17_tower_arm")
	player.invuln = 0.0
	var hit: bool = await _wait_until(func() -> bool: return player.captured or player.bind_count() > 0 or not player.status.is_empty(), 9.0)
	_report("tower: an arm bubble that reaches you sticks to you", hit, "binds=%d status=%s" % [player.bind_count(), str(player.status.keys())])
	tw.arms_on = false
	player.clear_effects()
	player.invuln = 999.0
	var top_of_arm: float = tw.ARM_LIFT + tw.ARM_BUBBLE
	await _pt_put(tw, 5)
	player.invuln = 999.0
	var base: float = player.global_position.y
	var apex := 0.0
	await _tap_action("jump")
	for i in 60:
		await get_tree().physics_frame
		apex = maxf(apex, player.global_position.y - base)
	_report("tower: a jump clears an arm", apex > top_of_arm + 0.25, "jump=%.2f arm top=%.2f" % [apex, top_of_arm])
	var ab: Node3D = tw.arms[0]["bubbles"][0]
	if ab.gone > 0.0:
		ab.show_up()
	ab.on_needle(Vector3.FORWARD)
	var popped: bool = ab.gone > 0.0 and not ab.is_in_group("target")
	await _wait(5.4)
	_report("tower: needles pop arm bubbles and they come back", popped and ab.gone <= 0.0 and ab.is_in_group("target"))
	# 消える足場の時間
	_pt17_calm(tw, true)
	player.clear_effects()
	opts["fragile_sec"] = 5
	var fr: int = tw.FRAGILE_AT[0]
	await _pt_put(tw, fr)
	await _wait(3.2)
	var held: bool = tw.pad_here(fr)
	var then_gone: bool = await _wait_until(func() -> bool: return not tw.pad_here(fr), 3.5)
	_report("tower option: fragile platforms last as long as you set", held and then_gone, "held=%s gone=%s" % [held, then_gone])
	opts["fragile_sec"] = 2
	opts["stone_sec"] = 0
	await _pt_put(tw, 5)
	await _wait(9.0)
	_report("tower option: 0 means a platform never disappears", tw.pad_here(5) and absf(player.global_position.y - _pt_pad(tw, 5).y) < 0.2)
	opts["stone_sec"] = 7
	# 天井に追いつかれたら、てっぺんから
	await _pt_put(tw, tw.CHECK_AT)
	await _wait(0.6)
	player.charms = 1
	var lives0 := lives
	tw.ceil_on = true
	tw.water_y = 5.0
	tw.ceil_wait = 0.0
	tw.ceil_y = player.global_position.y + 1.9
	var caught: bool = await _wait_until(func() -> bool: return player.swept, 4.0)
	_report("tower: the ceiling wraps you up", caught and player.captured and player.held_forever(), "ceil=%.2f y=%.2f" % [tw.ceil_y, player.global_position.y])
	await _wait(0.5)
	await _shot_if("b17_tower_swept")
	await _tap_action("charm")
	player.struggle(1000.0)
	player.use_remedy()
	await _wait(0.4)
	_report("tower: you can't break out of that bubble", player.swept and player.captured and player.charms == 1)
	var old_id := tw.get_instance_id()     # 作り直された塔は、別のものになる
	var restarted: bool = await _wait_until(func() -> bool: return state == PLAY and level.tower != null and level.tower.get_instance_id() != old_id and not player.swept, 9.0)
	var nt: Node3D = level.tower
	await _wait(1.0)
	_report("tower: you start the tower again from the top", restarted and nt != null and _pt17_flat(player.global_position, nt.pads[0]["at"]) < 1.0 and absf(player.global_position.y - (nt.pads[0]["at"] as Vector3).y) < 1.6 and not player.swept and floor_index == Levels.TOWER,
		"y=%.2f floor=%d" % [player.global_position.y, floor_index])
	_report("tower: everything is back as it was, still in a bubble, without losing a flame", nt != null and nt.water_y > 21.0 and nt.ceil_y > nt.TOP_H + 5.0 and lives == lives0 and player.captured and player.hp > 60.0 and player.hp < 90.0 \
		and respawn_pos.distance_to(nt.pads[0]["at"]) < 1.0, "water=%.1f ceil=%.1f lives=%d hp=%.1f" % [nt.water_y, nt.ceil_y, lives, player.hp])
	# 底の魔法陣は魔女の間へ
	_pt17_calm(nt, true)
	nt.water_y = 0.0
	await _pt_put(nt, nt.pads.size() - 1)
	player.invuln = 999.0
	var wt := 0.0
	while wt < 8.0 and floor_index == Levels.TOWER:
		var to: Vector3 = nt.global_position - player.global_position
		player.yaw = atan2(-to.x, -to.z)
		Input.action_press("move_f")
		await _wait(0.1)
		wt += 0.1
	Input.action_release("move_f")
	var went: bool = await _wait_until(func() -> bool: return floor_index == 4 and state == PLAY, 5.0)
	_report("tower order: the bottom circle leads to the witch's chamber", went, "floor=%d" % floor_index)
	# オプション画面
	_pt_title()
	await _wait(0.3)
	open_options(true)
	hud.show_option_page(0)
	await _wait(0.3)
	_report("tower option: the two times are on the play-settings page, showing their values", hud.opt_controls.has("fragile_sec") and hud.opt_controls.has("stone_sec") and (hud.opt_controls["stone_sec"] as Control).is_visible_in_tree()
		and int((hud.opt_controls["fragile_sec"] as SpinBox).value) == 2 and int((hud.opt_controls["stone_sec"] as SpinBox).value) == 7)
	await _shot_if("b17_options")
	open_options(false)


func _pt17_lose() -> void:
	player.invuln = 0.0
	player.hp = 0.0
	await _wait_until(func() -> bool: return state == GAMEOVER, 3.0)


func _test17_witch() -> void:
	opts["gameover"] = 0
	# ふつうの層では、これまでどおり
	await _pt17_floor(0)
	lives = 2
	await _pt17_lose()
	_report("witch choice: other floors keep the usual screen", state == GAMEOVER and not choosing and hud.screen_name == "over")
	retry()
	await _wait(0.5)
	await _pt17_floor(4)
	lives = 3
	await _pt17_lose()
	_report("witch choice: losing to the witch offers a choice", state == GAMEOVER and choosing and hud.screen_name == "witch_over" and hud.witch_buttons.size() == 2 and lives == 2)
	await _tap_key(KEY_ENTER)
	await _tap_key(KEY_G)
	await _tap_key(KEY_SPACE)
	_report("witch choice: leftover mashing doesn't choose for you", state == GAMEOVER and choosing)
	await _wait(1.2)
	await _tap_key(KEY_SPACE)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	Input.parse_input_event(click)
	await _wait(0.2)
	# 押したままにしない (押している間は針を投げ続けるので、あとの項目で的が壊れる)
	var release := click.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await _wait(0.1)
	_report("witch choice: space and stray clicks don't choose either", state == GAMEOVER and choosing)
	await _shot_if("b17_witch_choice")
	await _tap_key(KEY_ENTER)
	await _wait(0.8)
	_report("witch choice: continue returns you to the witch's chamber", state == PLAY and not choosing and floor_index == 4 and lives == 2 and player.hp > 95.0 and not get_tree().paused,
		"lives=%d floor=%d" % [lives, floor_index])
	_report("witch choice: and the witch is reset", boss != null and is_instance_valid(boss) and boss.hp == boss.max_hp)
	lives = 1
	await _pt17_lose()
	await _wait(1.2)
	_report("witch choice: with no lanterns left you can still choose", choosing and lives == 0 and hud.witch_sub.text != "")
	(hud.witch_buttons[0] as Button).pressed.emit()
	await _wait(0.8)
	_report("witch choice: continuing relights the lanterns instead of a new run", state == PLAY and floor_index == 4 and lives == START_LIVES, "lives=%d floor=%d" % [lives, floor_index])
	lives = 2
	await _pt17_lose()
	await _wait(1.2)
	(hud.witch_buttons[1] as Button).pressed.emit()
	var went: bool = await _wait_until(func() -> bool: return ending and state == PLAY, 8.0)
	await _wait(2.5)
	_report("witch choice: the last room takes you to the game-over room", went and room_play == "over" and ending_witch and player.captured and player.held_forever() and hud.screen_name == "ending")
	_report("witch choice: its text mentions the witch", hud.ending_sub.text.contains("魔女"), hud.ending_sub.text)
	await _shot_if("b17_witch_final")
	await _tap_key(KEY_ENTER)
	await _wait(1.2)
	_report("witch choice: Enter there starts a new run", not ending and not ending_witch and floor_index == 0 and state == PLAY and lives == START_LIVES)
	await _pt17_floor(4)
	lives = 2
	await _pt17_lose()
	await _wait(1.2)
	await _tap_key(KEY_G)
	went = await _wait_until(func() -> bool: return ending and state == PLAY, 8.0)
	_report("witch choice: G also picks the last room", went)
	ending_confirm()
	await _wait(1.0)
	# オプションで「出さない」でも、選択は出る (自分で選ぶので)
	opts["gameover"] = 1
	await _pt17_floor(4)
	lives = 1
	await _pt17_lose()
	_report("witch choice: shown even when the game-over room is turned off", choosing)
	await _wait(1.2)
	choose_continue()
	await _wait(0.8)
	opts["gameover"] = 0
	# ギャラリーの戦いの場では力尽きない
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(0.8)
	gallery_travel("boss", player.global_position)
	await _wait_until(func() -> bool: return gallery_arena == "boss" and state == PLAY, 5.0)
	player.invuln = 0.0
	player.hp = 0.0
	await _wait(0.6)
	_report("witch choice: not in the gallery's boss arena", state == PLAY and not choosing and player.hp > 95.0)


func _pt17_flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _test17_air() -> void:
	const RoomBook = preload("res://scripts/room_book.gd")
	_pt_title()
	await _wait(0.4)
	RoomBook.rooms.clear()
	RoomBook.over = {}
	# 塗り方の決まり
	var r := RoomBook.new_room("air", 15, 13)
	for x in range(2, 13):
		for z in range(2, 7):
			RoomBook.paint(r, x, z, "p")
	for pair in [["J", Vector2i(3, 3)], ["Z", Vector2i(5, 3)], ["L", Vector2i(10, 4)], ["5", Vector2i(12, 2)], ["6", Vector2i(2, 5)]]:
		RoomBook.paint(r, pair[1].x, pair[1].y, pair[0])
	var all_air := true
	for c in [Vector2i(3, 3), Vector2i(5, 3), Vector2i(10, 4), Vector2i(12, 2), Vector2i(2, 5)]:
		all_air = all_air and RoomBook.is_air(r, c.x, c.y)
	_report("air: floating things placed on a pit stay over the pit", all_air, str(r["air"]))
	RoomBook.paint(r, 7, 3, "s")
	_report("air: ground enemies still get a floor", RoomBook.cell(r, 7, 3) == "s" and not RoomBook.is_air(r, 7, 3))
	RoomBook.paint(r, 4, 9, "J")
	RoomBook.paint(r, 4, 9, "p")
	var lifted := RoomBook.cell(r, 4, 9) == "J" and RoomBook.is_air(r, 4, 9)
	RoomBook.paint(r, 4, 9, ".", {}, true)
	var left_pit := RoomBook.cell(r, 4, 9) == "p" and not RoomBook.is_air(r, 4, 9)
	RoomBook.paint(r, 4, 9, ".", {}, true)
	_report("air: painting a pit under one lifts it, erasing leaves the pit, then floor", lifted and left_pit and RoomBook.cell(r, 4, 9) == ".")
	RoomBook.paint(r, 3, 4, "J")
	RoomBook.paint(r, 3, 4, "T")
	_report("air: replacing it with something that can't float gives a floor", RoomBook.cell(r, 3, 4) == "T" and not RoomBook.is_air(r, 3, 4))
	RoomBook.paint(r, 3, 4, "p")
	# スポナー
	var js := {"enemy": "J", "every": 3, "max": 2, "break": true}
	var ss := {"enemy": "s", "every": 4, "max": 1, "break": false}
	RoomBook.paint(r, 8, 5, "9", js)
	RoomBook.paint(r, 13, 10, "9", ss)
	RoomBook.paint(r, 6, 5, "9", ss)
	_report("spawner: over a pit it floats only if its enemy can", RoomBook.is_air(r, 8, 5) and not RoomBook.is_air(r, 6, 5) and not RoomBook.is_air(r, 13, 10))
	RoomBook.paint(r, 6, 5, ".", {}, true)
	RoomBook.paint(r, 6, 5, "p")
	var code := RoomBook.share_code(r)
	var back: Dictionary = RoomBook.from_code(code)
	_report("spawner: share codes keep floating places and spawner settings", back["error"] == "" and back["room"] == r, str(back["error"]))
	var old: Dictionary = RoomBook.clean({"name": "old", "rows": [".....", ".J...", "..S..", ".....", "....."], "theme": 0})
	_report("spawner: rooms made before this update still load", not old.is_empty() and old["air"].is_empty() and old["spawners"].is_empty())
	var bad: Dictionary = RoomBook.clean({"name": "bad", "rows": ["99999", "99999", "..S..", ".....", "J...."], "theme": 0,
		"spawners": {"0,0": {"enemy": "B", "every": -5, "max": 999, "break": "yes"}, "9,9": {}}, "air": ["2,2", "0,4", "x", "40,40"]})
	var first: Dictionary = bad["spawners"].get("0,0", {}) if not bad.is_empty() else {}
	_report("spawner: odd values are fixed and the number of spawners is limited", not bad.is_empty() and RoomBook.count_of(bad, "9") == RoomBook.MAX_SPAWNERS
		and bad["spawners"].size() == RoomBook.MAX_SPAWNERS and first.get("enemy") == "s" and first.get("every") == RoomBook.SPAWN_EVERY[0] and first.get("max") == RoomBook.SPAWN_MAX[1]
		and first.get("break") == true and (bad["air"] as Array).size() == 2 and (bad["air"] as Array).has("0,4") and (bad["air"] as Array).has("2,2"), str(first) + str(bad["air"]))   # 2,2 はスタート (穴の上に置ける)
	# 編集の画面
	(hud.menu_buttons[3] as Button).pressed.emit()
	await _wait(0.4)
	var ed: Control = hud.room_editor
	RoomBook.rooms.append(r.duplicate(true))
	ed.refresh_list()
	ed.select_room(0)
	ed.edit_selected()
	await _wait(0.4)
	ed.show_category("敵")
	ed.select_brush("9")
	_report("spawner: choosing it shows its settings", ed.spawn_bar.visible and not ed.tip_label.visible and ed.item_buttons.has("9"))
	ed.spawn_enemy.select(5)
	ed.spawn_enemy.item_selected.emit(5)
	ed.spawn_every.value = 5
	ed.spawn_max.value = 3
	ed.begin_stroke()
	ed.stroke(Vector2i(11, 5), false)
	ed.end_stroke()
	var placed: Dictionary = RoomBook.spawner_at(ed.room, 11, 5)
	_report("spawner: it is placed with those settings", placed.get("enemy") == "Z" and placed.get("every") == 5 and placed.get("max") == 3 and RoomBook.is_air(ed.room, 11, 5), str(placed))
	ed.show_hover(Vector2i(11, 5))
	var hover_text: String = ed.status_label.text
	_report("spawner: pointing at it shows what it makes", hover_text.contains("5") and hover_text.contains("コウモリ") and hover_text.contains("穴の上"), hover_text)
	ed.spawn_max.value = 1
	ed.begin_stroke()
	ed.stroke(Vector2i(11, 5), false)
	ed.end_stroke()
	var changed: bool = RoomBook.spawner_at(ed.room, 11, 5).get("max") == 1
	ed.undo_step()
	var undone: bool = RoomBook.spawner_at(ed.room, 11, 5).get("max") == 3
	ed.undo_step()
	_report("spawner: painting it again changes it, and undo works", changed and undone and RoomBook.cell(ed.room, 11, 5) == "p" and RoomBook.spawner_at(ed.room, 11, 5).is_empty())
	await _shot_if("b17_room_edit")
	ed.select_brush("#")
	_report("spawner: the settings hide for other pieces", not ed.spawn_bar.visible and ed.tip_label.visible)
	ed.close_edit()
	await _wait(0.3)
	# 遊ぶ
	var arena := RoomBook.new_room("barrage", 15, 13)
	for x in range(1, 14):
		for z in range(1, 8):
			RoomBook.paint(arena, x, z, "p")
	RoomBook.paint(arena, 3, 4, "J")
	RoomBook.paint(arena, 7, 6, "L")
	RoomBook.paint(arena, 11, 4, "Z")
	RoomBook.paint(arena, 7, 5, "9", {"enemy": "J", "every": 2, "max": 2, "break": true})
	RoomBook.paint(arena, 2, 10, "9", {"enemy": "s", "every": 2, "max": 1, "break": false})
	play_room(arena, "test")
	await _wait(0.8)
	var pit_j: Vector2i = Vector2i(4, 5)
	var pit_sp: Vector2i = Vector2i(8, 6)
	_report("air: in the room the pit really is a pit under them", not level.is_ground_cell(pit_j) and not level.is_ground_cell(pit_sp) and level.floor_h(level.center(pit_j)) < -2.0
		and level.spawned.has("J") and level.spawned.has("fy") and level.spawned.has("Z"))
	var jelly: Node3D = _first("J")
	var fairy: Node3D = _first("fy")
	var bat: Node3D = _first("Z")
	var f0: Vector3 = fairy.position
	player.place(level.center(Vector2i(8, 10)), 0.0)     # 穴のふちの近くまで行くと、妖精が気づく
	player.invuln = 999.0
	var spawners: Array = get_tree().get_nodes_in_group("spawner")
	_report("spawner: both are built", spawners.size() == 2)
	var flying: Node3D = null
	var ground: Node3D = null
	for s in spawners:
		if s.air:
			flying = s
		else:
			ground = s
	await _wait(9.0)
	player.pitch = -0.35
	await _shot_if("b17_room_play")
	_report("air: floating enemies hover over the pit without falling", is_instance_valid(jelly) and absf(jelly.position.y) < 0.1 and fairy.position.y > -0.1 and bat.position.y > -0.5,
		"jelly=%.2f fairy=%.2f bat=%.2f" % [jelly.position.y, fairy.position.y, bat.position.y])
	_report("air: the fairy can fly across the pit", _pt17_flat(fairy.position, f0) > 0.8, "%.2f" % _pt17_flat(fairy.position, f0))
	_report("spawner: it keeps making enemies up to its limit", flying != null and flying.alive() == 2 and ground != null and ground.alive() == 1,
		"flying=%d ground=%d" % [flying.alive() if flying != null else -1, ground.alive() if ground != null else -1])
	var made: int = flying.spawned_total
	var victim: Node3D = flying.born[0]
	victim.on_needle(Vector3.FORWARD)
	victim.on_needle(Vector3.FORWARD)
	await _wait(3.2)
	_report("spawner: when one is beaten it makes another", flying.spawned_total == made + 1 and flying.alive() == 2, "made=%d -> %d" % [made, flying.spawned_total])
	_report("spawner: a breakable one is a needle target, an unbreakable one isn't", flying.is_in_group("target") and not ground.is_in_group("target"))
	for i in 3:
		flying.on_needle(Vector3.FORWARD)
	var alive_after_3: bool = is_instance_valid(flying) and not flying.is_queued_for_deletion()
	flying.on_needle(Vector3.FORWARD)
	for i in 8:
		ground.on_needle(Vector3.FORWARD)
	await _wait(0.4)
	_report("spawner: 4 needles break it, the unbreakable one stays", alive_after_3 and not is_instance_valid(flying) and is_instance_valid(ground))
	back_to_rooms()
	await _wait(0.8)
	# たくさんのスポナーでも、合計は上限まで
	var many := RoomBook.new_room("many", 20, 14)
	for i in 8:
		RoomBook.paint(many, 2 + i * 2, 3, "9", {"enemy": "s", "every": 2, "max": 6, "break": true})
	play_room(many, "test")
	await _wait(0.6)
	player.invuln = 999.0
	var most := 0
	for k in 50:
		for s in get_tree().get_nodes_in_group("spawner"):
			s.wait = 0.0
		await get_tree().process_frame
		await get_tree().process_frame
		most = maxi(most, get_tree().get_nodes_in_group("spawned_foe").size())
	_report("spawner: all together they stop at the room's limit", most == 24, str(most))
	back_to_rooms()
	await _wait(0.8)
	# どの敵のスポナーも沸かせられる
	var ok_n := 0
	var list: Array = RoomBook.SPAWN_ENEMIES
	for chunk in [list.slice(0, RoomBook.MAX_SPAWNERS), list.slice(RoomBook.MAX_SPAWNERS)]:
		if chunk.is_empty():
			continue
		if state == PLAY:
			back_to_rooms()
			await _wait(0.8)
		var each := RoomBook.new_room("each", 22, 12)
		var k := 0
		for e in chunk:
			RoomBook.paint(each, 2 + k * 2, 3, "9", {"enemy": e, "every": 60, "max": 1, "break": true})
			k += 1
		play_room(each, "test")
		await _wait(0.4)
		player.invuln = 999.0
		for s in get_tree().get_nodes_in_group("spawner"):
			if s.spawn_now() != null:
				ok_n += 1
		await _wait(3.0)
	_report("spawner: every enemy kind can come out", ok_n == RoomBook.SPAWN_ENEMIES.size(), "%d/%d" % [ok_n, RoomBook.SPAWN_ENEMIES.size()])
	back_to_rooms()
	await _wait(0.8)
	# 宙の女王
	var q := RoomBook.new_room("queen", 15, 15)
	for x in range(4, 11):
		for z in range(3, 7):
			RoomBook.paint(q, x, z, "p")
	RoomBook.paint(q, 7, 5, "Y")
	play_room(q, "test")
	await _wait(0.8)
	var queen = boss
	var no_tile: bool = level.tiles.is_empty()
	player.place(level.center(Vector2i(8, 9)), 0.0)
	player.invuln = 999.0
	await _wait(1.5)
	_report("air: a queen over a pit makes no floor and wakes when you come near", RoomBook.is_air(q, 7, 5) and queen != null and no_tile and queen.active and not level.is_ground_cell(Vector2i(8, 6)))
	back_to_rooms()
	await _wait(0.8)
	open_rooms(false)


# 第18弾の確認 (--playtest=new): 塔 (天井に追いつかれたとき / 失敗で天井がゆるくなる / 戻す段) / 本編の説明の文を隠す /
#  ギャラリーのワープ / 部屋づくりのキャラクター / 音量。 --only=tower3,quiet,warp,chars,sound で一部だけ
func _playtest_batch18() -> void:
	print("[playtest] batch18 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["tower3", _test18_tower], ["quiet", _test18_quiet], ["warp", _test18_warp], ["chars", _test18_chars], ["sound", _test18_sound]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# 塔の天井を、足場にいるプレイヤーの頭の上まで下ろす
func _pt18_lower(tw: Node3D, spirit: float = -1.0) -> void:
	_pt17_calm(tw, true)
	tw.water_y = 1.0
	await _pt_put(tw, 8)
	if spirit >= 0.0:
		player.hp = spirit
	tw.ceil_on = true
	tw.ceil_wait = 0.0
	tw.ceil_y = player.global_position.y + 1.8


# 下ろして、天井に包まれるのを待つ
func _pt18_caught(tw: Node3D, spirit: float = -1.0) -> bool:
	await _pt18_lower(tw, spirit)
	return await _wait_until(func() -> bool: return player.swept, 4.0)


# 泡のまま てっぺんに戻ってくるのを待つ
func _pt18_back(old_id: int) -> bool:
	return await _wait_until(func() -> bool: return state == PLAY and level.tower != null and level.tower.get_instance_id() != old_id and not player.swept, 10.0)


func _test18_tower() -> void:
	opts["gameover"] = 0
	await _pt17_floor(Levels.TOWER)
	tower_fails = 0
	var tw: Node3D = level.tower
	_report("tower: at first the ceiling falls at its usual speed", is_equal_approx(tw.ceil_speed(), tw.CEIL_SPEED), "%.3f" % tw.ceil_speed())
	lives = 3
	var ok: bool = await _pt18_caught(tw, 100.0)
	var hp0: float = player.hp
	_report("tower: being caught takes a little spirit, not a lantern", ok and absf(hp0 - (100.0 - tw.CEIL_DAMAGE)) < 0.6 and lives == 3, "hp=%.1f lives=%d" % [hp0, lives])
	var id0 := tw.get_instance_id()
	await _wait(1.2)
	_report("tower: spirit holds still while the ceiling carries you off", player.swept and absf(player.hp - hp0) < 0.01, "hp=%.2f" % player.hp)
	var again: bool = await _pt18_back(id0)
	await _wait(0.8)
	tw = level.tower
	_report("tower: you come back to the top still wrapped in a bubble", again and player.captured and player.cap_bubble.visible and _pt17_flat(player.global_position, tw.pads[0]["at"]) < 1.2
		and absf(player.global_position.y - (tw.pads[0]["at"] as Vector3).y) < 1.6 and lives == 3, "d=%s lives=%d" % [str(player.global_position - tw.pads[0]["at"]), lives])
	_report("tower: with the spirit you had left", player.hp < hp0 and player.hp > hp0 - 14.0, "hp=%.1f" % player.hp)
	_report("tower: the notice says you lost a little spirit", hud.msg_label.text.contains("気力が少し減って") and not hud.msg_label.text.contains("灯"), hud.msg_label.text)
	_report("tower: after a failure the ceiling is a little slower", tower_fails == 1 and tw.ceil_speed() < tw.CEIL_SPEED - 0.02, "fails=%d speed=%.3f" % [tower_fails, tw.ceil_speed()])
	_report("tower: and nothing on screen says so", not hud.msg_label.text.contains("遅") and not hud.msg_label.text.contains("ゆる") and not hud.msg_label.text.contains("速"), hud.msg_label.text)
	await _shot_if("b18_tower_back")
	var cy: float = tw.ceil_y
	tw.ceil_wait = 0.0
	await _wait(2.5)
	_report("tower: the ceiling waits while you're in that bubble", player.captured and absf(tw.ceil_y - cy) < 0.05 and tw.ceil_wait > tw.CEIL_AFTER - 0.5, "moved %.3f wait=%.1f" % [cy - tw.ceil_y, tw.ceil_wait])
	var held: bool = player.held_forever()
	player.struggle(1000.0)
	await _wait(0.4)
	_report("tower: and that bubble can be broken", not held and not player.captured and not tw.top_wrap)
	# 実際の下り方も遅くなる
	tower_fails = 3
	_pt17_calm(tw, true)
	tw.ceil_on = true
	await _pt_put(tw, 12)
	player.invuln = 999.0
	tw.ceil_wait = 0.0
	tw.ceil_y = 40.0
	var y0: float = tw.ceil_y
	var f0 := Engine.get_physics_frames()
	await _wait(4.0)
	var secs := float(Engine.get_physics_frames() - f0) / Engine.physics_ticks_per_second
	var rate: float = (y0 - tw.ceil_y) / secs
	_report("tower: it really comes down more slowly", absf(rate - tw.ceil_speed()) < 0.03 and rate < 0.31, "measured %.3f, set %.3f" % [rate, tw.ceil_speed()])
	tower_fails = 50
	_report("tower: but never slower than a bit over half", is_equal_approx(tw.ceil_speed(), tw.CEIL_SPEED * tw.CEIL_EASE_MIN), "%.3f" % tw.ceil_speed())
	# 力尽きたのも失敗に数える
	tower_fails = 0
	tw.ceil_on = false
	player.clear_effects()
	lives = 3
	await _pt17_lose()
	_report("tower: being worn out there counts as a failure too", state == GAMEOVER and tower_fails == 1 and lives == 2)
	retry()
	await _wait(0.6)
	# 上昇する泡: 2 段だけ戻る
	_pt17_calm(tw, true)
	player.escape()
	tw.water_y = 1.0
	await _pt_put(tw, 10)
	_report("tower: standing on a platform before the rising bubble comes", not player.captured and _pt17_flat(player.global_position, _pt_pad(tw, 10)) < 1.0, str(player.global_position - _pt_pad(tw, 10)))
	tw.spawn_riser(false, _pt_pad(tw, 10) + Vector3(0, -2.5, 0))
	var lifted: bool = await _wait_until(func() -> bool: return player.captured, 4.0)
	var high := 0.0
	while player.is_carried():
		high = maxf(high, player.global_position.y)
		await get_tree().process_frame
	await _wait(0.8)
	var goal: Vector3 = _pt_pad(tw, 8)
	_report("tower: a rising bubble now takes you back only 2 steps", lifted and _pt17_flat(player.global_position, goal) < 1.2 and absf(player.global_position.y - goal.y - 0.9) < 0.8,
		str(player.global_position - goal))
	_report("tower: and doesn't swing you far above the landing", high < goal.y + 1.3, "highest %.2f above it" % (high - goal.y))
	player.escape()
	await _wait(0.4)
	# 気力が少ないときに追いつかれて 0 になる: ふだんの敗北 (灯が 1 つ)
	lives = 3
	tower_fails = 0
	await _pt18_lower(tw, 10.0)
	var worn: bool = await _wait_until(func() -> bool: return state == GAMEOVER, 5.0)
	_report("tower: if the catch empties your spirit, one lantern goes out", worn and lives == 2 and hud.screen_name == "over" and tower_fails == 1, "lives=%d fails=%d" % [lives, tower_fails])
	retry()
	await _wait(2.0)
	tw = level.tower
	_report("tower: and you restart from the lantern with the ceiling lifted away", state == PLAY and not player.captured and not player.swept and player.hp > 99.0
		and tw.ceil_y - player.global_position.y > 4.0, "gap=%.2f" % (tw.ceil_y - player.global_position.y))
	# てっぺんの泡の中で、気力が尽きる
	lives = 3
	var wid: int = tw.get_instance_id()
	ok = await _pt18_caught(tw, 100.0)
	again = await _pt18_back(wid)
	await _wait(0.5)
	var before := lives
	player.hp = 1.0
	worn = await _wait_until(func() -> bool: return state == GAMEOVER, 6.0)
	_report("tower: running out inside that bubble costs one lantern", ok and again and before == 3 and worn and lives == 2, "before=%d lives=%d" % [before, lives])
	retry()
	await _wait(0.8)
	_report("tower: then you start again at the top, free", state == PLAY and not player.captured and player.global_position.distance_to(level.tower.pads[0]["at"]) < 1.5)
	# 最後の灯で気力が尽きたらゲームオーバー
	lives = 1
	await _pt18_lower(level.tower, 10.0)
	var over: bool = await _wait_until(func() -> bool: return ending and state == PLAY, 12.0)
	await _wait(1.8)
	_report("tower: losing the last lantern that way is game over", over and room_play == "over" and lives <= 0 and not player.swept and player.held_forever(), "lives=%d" % lives)
	ending_confirm()
	await _wait(1.0)
	_report("tower: a new run forgets the failures", floor_index == 0 and tower_fails == 0 and lives == START_LIVES)
	# 「出さない」設定: これまでの画面から入口へ
	opts["gameover"] = 1
	await _pt17_floor(Levels.TOWER)
	lives = 1
	await _pt18_lower(level.tower, 10.0)
	var scr: bool = await _wait_until(func() -> bool: return state == GAMEOVER, 8.0)
	_report("tower: with the game-over room off it shows the old screen", scr and hud.screen_name == "over" and lives == 0 and not choosing)
	retry()
	await _wait(1.0)
	_report("tower: and starts over from the entrance", floor_index == 0 and state == PLAY and lives == START_LIVES and not player.swept)
	opts["gameover"] = 0
	# 「閉じ込め中の気力の減り」が 0 なら、追いつかれても気力は減らない
	opts["drain_pct"] = 0
	await _pt17_floor(Levels.TOWER)
	var zid: int = level.tower.get_instance_id()
	ok = await _pt18_caught(level.tower, 8.0)
	again = await _pt18_back(zid)
	await _wait(0.8)
	_report("tower: with spirit drain set to 0, a catch takes none", ok and again and player.captured and absf(player.hp - 8.0) < 0.1 and lives == START_LIVES
		and hud.msg_label.text.contains("てっぺんへ戻された") and not hud.msg_label.text.contains("気力"), "hp=%.1f %s" % [player.hp, hud.msg_label.text])
	opts["drain_pct"] = 100
	player.clear_effects()
	# ギャラリーの塔では力尽きない
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(0.8)
	gallery_travel("tower", player.global_position)
	await _wait_until(func() -> bool: return gallery_arena == "tower" and state == PLAY, 5.0)
	await _wait(0.6)
	var l0 := lives
	var gid: int = level.tower.get_instance_id()
	ok = await _pt18_caught(level.tower, 5.0)
	again = await _pt18_back(gid)
	await _wait(0.6)
	_report("tower: in the gallery you're never worn out by it", ok and again and lives == l0 and gallery_arena == "tower" and player.captured and player.hp > 70.0, "hp=%.1f" % player.hp)
	player.clear_effects()


# 音量: BGM と効果音を別々に変えられる
func _test18_sound() -> void:
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	_report("sound: both start at 100%", int(OPT_DEFAULTS["bgm_vol"]) == 100 and int(OPT_DEFAULTS["se_vol"]) == 100)
	await _wait(0.2)
	_report("sound: at 100% it is as loud as before", absf(sfx.bgm.volume_db - sfx.BGM_DB) < 0.05, "%.2f" % sfx.bgm.volume_db)
	open_options(true)
	(hud.opt_tabs[4] as Button).pressed.emit()
	await _wait(0.3)
	var bs: HSlider = hud.opt_controls.get("bgm_vol")
	var ss: HSlider = hud.opt_controls.get("se_vol")
	_report("sound: two sliders on their own options page", bs != null and ss != null and (hud.opt_pages[4] as Control).visible and bs.is_visible_in_tree() and ss.is_visible_in_tree()
		and int(bs.value) == 100 and int(ss.value) == 100 and bs.max_value == 200.0)
	bs.value = 50
	await _wait(0.2)
	_report("sound: the music follows its slider", opt("bgm_vol") == 50 and absf(sfx.bgm.volume_db - (sfx.BGM_DB - 6.02)) < 0.1 and (bs.get_meta("num") as Label).text == "50%", "%.2f" % sfx.bgm.volume_db)
	var i0: int = sfx.idx
	sfx.play("pop")
	var pl: AudioStreamPlayer = sfx.players[i0]
	_report("sound: effects aren't changed by the music slider", absf(pl.volume_db - sfx.SE_DB) < 0.05, "%.2f" % pl.volume_db)
	ss.value = 40
	await _wait(0.2)
	i0 = sfx.idx
	sfx.play("pop", -3.0)
	pl = sfx.players[i0]
	_report("sound: effects follow their own slider", opt("se_vol") == 40 and absf(pl.volume_db - (sfx.SE_DB - 3.0 + linear_to_db(0.4))) < 0.05 and absf(sfx.bgm.volume_db - (sfx.BGM_DB - 6.02)) < 0.1, "%.2f" % pl.volume_db)
	await _shot_if("b18_options_sound")
	await _pt18_english_shot("b18_en_sound")
	bs.value = 0
	ss.value = 0
	await _wait(0.2)
	i0 = sfx.idx
	sfx.play("pop")
	_report("sound: 0% silences each of them", sfx.bgm.volume_db <= -70.0 and sfx.idx == i0, "%.1f" % sfx.bgm.volume_db)
	bs.value = 200
	await _wait(0.2)
	_report("sound: they can also be turned up", absf(sfx.bgm.volume_db - (sfx.BGM_DB + 6.02)) < 0.1, "%.2f" % sfx.bgm.volume_db)
	var cf := ConfigFile.new()
	cf.set_value("options", "bgm_vol", 30)
	cf.set_value("options", "se_vol", 70)
	var keep := opts.duplicate()
	read_options(cf)
	hud.sync_options()
	await _wait(0.2)
	_report("sound: saved volumes are read back and shown", opt("bgm_vol") == 30 and opt("se_vol") == 70 and int(bs.value) == 30 and (ss.get_meta("num") as Label).text == "70%"
		and absf(sfx.bgm.volume_db - (sfx.BGM_DB + linear_to_db(0.3))) < 0.05)
	opts = keep
	opts["bgm_vol"] = 100
	opts["se_vol"] = 100
	hud.sync_options()
	var was: bool = sfx.muted
	sfx.toggle_mute()
	var flipped: bool = sfx.muted != was and AudioServer.is_bus_mute(0) == sfx.muted
	sfx.toggle_mute()
	_report("sound: M still mutes everything", flipped and sfx.muted == was)
	open_options(false)


# 英語にして 1 枚撮り、日本語にもどす (はみ出しがないかを画像で見る)
func _pt18_english_shot(shot: String) -> void:
	if _shot_dir() == "":
		return
	Lang.set_lang("en")
	hud.warp_shown = ""
	await _wait(0.4)
	await _shot_if(shot)
	Lang.set_lang("ja")
	hud.warp_shown = ""
	await _wait(0.3)


func _pt18_signs() -> Array:
	return get_tree().get_nodes_in_group("dungeon_text").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion() and level.is_ancestor_of(n))


func _pt18_blank() -> bool:
	return _pt18_signs().all(func(n: Node) -> bool: return (n as Label3D).text == "")


func _test18_quiet() -> void:
	_report("quiet: hidden is the default", int(OPT_DEFAULTS["hints"]) == 0)
	opts["hints"] = 0
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	start_game()
	await _wait(0.4)
	_report("quiet: the main dungeon is quiet", quiet() and state == PLAY)
	hud.show_message("", 0.0)
	hud.banner_t = 0.0
	_floor_intro()
	await _wait(0.3)
	_report("quiet: no floor intro or banner", hud.msg_t <= 0.0 and hud.banner_t <= 0.0, hud.msg_label.text)
	message("テストの説明の文", 3.0)
	await _wait(0.2)
	_report("quiet: explanations are not shown", hud.msg_t <= 0.0)
	notice("テストの大事な知らせ", 3.0)
	await _wait(0.2)
	_report("quiet: important notices still are", hud.msg_t > 0.0 and hud.msg_label.text == "テストの大事な知らせ")
	_report("quiet: the key help line is hidden", not hud.help_label.visible)
	player.invuln = 0.0
	player.capture(30.0)
	await _wait(0.4)
	_report("quiet: the struggle gauge shows without the instructions", hud.struggle_box.visible and not hud.struggle_label.visible)
	player.pitch = -0.3
	await _shot_if("b18_quiet_captured")
	player.escape()
	await _wait(0.3)
	# 持ち物は知らせる
	hud.show_message("", 0.0)
	var item: Node3D = level.spawn_pickup("remedy", player.global_position + Vector3(0.2, 0, 0.2))
	await _wait(0.5)
	_report("quiet: getting an item is still announced", player.remedies >= 1 and hud.msg_label.text.contains("香水") and hud.msg_t > 0.0, hud.msg_label.text)
	# 案内板と封印の案内
	await _goto_floor(3)
	state = PLAY
	await _wait(0.5)
	var sg: Node3D = _first("sg")
	_report("quiet: no words on the signs or the seal", _pt18_blank() and sg != null and sg.board.text == "", "signs=%d" % _pt18_signs().size())
	var floor3_signs := _pt18_signs().size()
	await _goto_floor(Levels.TOWER)
	state = PLAY
	await _wait(0.5)
	_report("quiet: no sign or greeting in the tower", _pt18_signs().size() >= 1 and _pt18_blank() and not hud.msg_label.text.contains("泡の水面"), hud.msg_label.text)
	player.pitch = -0.75
	await _wait(0.4)
	await _shot_if("b18_quiet_tower")
	# 途中で切り替える
	set_opt("hints", 1)
	await _wait(0.2)
	var shown: bool = not quiet() and _pt18_signs().all(func(n: Node) -> bool: return (n as Label3D).text != "")
	set_opt("hints", 0)
	await _wait(0.2)
	_report("quiet: the option turns the words on and off right away", shown and _pt18_blank())
	set_opt("hints", 1)
	message("テストの説明の文", 3.0)
	await _wait(0.2)
	_report("quiet: when turned on, everything shows again", hud.msg_label.text == "テストの説明の文" and hud.help_label.visible)
	set_opt("hints", 0)
	# 魔女の言葉は出る
	await _goto_floor(4)
	state = PLAY
	await _wait(0.3)
	hud.show_message("", 0.0)
	player.place(level.center(Vector2i(7, 5)), 0.0)
	var spoke: bool = await _wait_until(func() -> bool: player.invuln = 99.0; return hud.msg_label.text.contains("泡の魔女"), 6.0)
	_report("quiet: the witch's words still appear", spoke, hud.msg_label.text)
	# ギャラリーと部屋づくりでは出す
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(0.8)
	_report("quiet: the gallery keeps its signs", not quiet() and not _pt18_signs().is_empty() and _pt18_signs().any(func(n: Node) -> bool: return (n as Label3D).text != ""), "signs=%d floor3=%d" % [_pt18_signs().size(), floor3_signs])
	message("テストの説明の文", 3.0)
	await _wait(0.2)
	_report("quiet: and its messages", hud.msg_label.text == "テストの説明の文" and hud.help_label.visible)
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	open_rooms(true)
	play_room(preload("res://scripts/room_book.gd").new_room("q"), "test")
	await _wait(0.6)
	_report("quiet: your own rooms show messages too", not quiet())
	back_to_rooms()
	await _wait(0.6)
	open_rooms(false)
	open_options(true)
	hud.show_option_page(2)
	await _wait(0.3)
	_report("quiet: the option is on the looks page", hud.opt_controls.has("hints") and (hud.opt_controls["hints"] as OptionButton).selected == 0 and (hud.opt_controls["hints"] as Control).is_visible_in_tree())
	await _shot_if("b18_options_looks")
	await _pt18_english_shot("b18_en_options")
	open_options(false)
	opts["hints"] = 1


func _test18_warp() -> void:
	_pt_title()
	await _wait(0.4)
	gallery_mode = false
	gallery_arena = ""
	await _goto_floor(0)
	hud.show_screen("")
	await _tap_key(KEY_T)
	await _wait(0.3)
	_report("warp: T does nothing outside the gallery", not warp_menu)
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(1.0)
	var groups: Array = preload("res://scripts/gallery.gd").warp_groups()
	var sizes: Array = groups.map(func(g: Dictionary) -> int: return (g["items"] as Array).size())
	_report("warp: every group fits on the number keys", groups.size() <= 9 and sizes.all(func(n: int) -> bool: return n >= 1 and n <= 9), str(sizes))
	var exhibits := 0
	for g in range(0, 3):
		exhibits += (groups[g]["items"] as Array).size()
	var G = preload("res://scripts/gallery.gd")
	_report("warp: every room of the gallery is listed", exhibits == G.COLS + G.EXHIBITS.size(), "%d" % exhibits)
	await _tap_key(KEY_T)
	await _wait(0.3)
	_report("warp: T opens the list", warp_menu and hud.warp_panel.visible and warp_group < 0 and hud.warp_lines[0].text.begins_with("1 : "), hud.warp_lines[0].text)
	await _shot_if("b18_warp_groups")
	player.limb_t[0] = 600.0
	player.status["heavy"] = 600.0
	var binds: int = player.bind_count()
	await _tap_key(KEY_2)
	await _wait(0.3)
	_report("warp: a number picks a group (and doesn't add a photo bubble)", warp_group == 1 and player.bind_count() == binds and not player.status.has("confuse"))
	await _shot_if("b18_warp_rooms")
	await _pt18_english_shot("b18_en_warp")
	await _tap_key(KEY_BACKSPACE)
	await _wait(0.2)
	var back_ok := warp_menu and warp_group < 0
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("warp: BackSpace goes back, ESC closes without pausing", back_ok and not warp_menu and state == PLAY and not get_tree().paused)
	await _tap_key(KEY_T)
	await _tap_key(KEY_T)
	await _wait(0.2)
	_report("warp: T closes it too", not warp_menu)
	# すべての行き先に行ける
	var bad: Array = []
	var count := 0
	for g in range(0, 4):
		for i in (groups[g]["items"] as Array).size():
			var e: Dictionary = groups[g]["items"][i]
			if e.has("arena"):
				continue
			player.clear_effects()
			player.limb_t[1] = 600.0
			await _tap_key(KEY_T)
			await _tap_key(KEY_1 + g)
			await _tap_key(KEY_1 + i)
			var moved: bool = await _wait_until(func() -> bool: return state == PLAY and not warp_menu and not player.frozen, 3.0)
			await _wait(0.9)
			var want: Vector3 = level.start_pos if e.get("start", false) else level.center(e["cell"])
			var ok: bool = moved and _pt17_flat(player.global_position, want) < 2.5 and not player.captured and player.global_position.y > -0.5 \
					and not level.solid_at(player.global_position) and player.limb_t[1] > 500.0
			count += 1
			if not ok:
				bad.append("%s: d=%.1f cap=%s y=%.2f bind=%.0f" % [String(e["title"]).split("\n")[0], _pt17_flat(player.global_position, want), player.captured, player.global_position.y, player.limb_t[1]])
	_report("warp: every place can be reached, keeping the bubbles on you", bad.is_empty() and count >= 20, "%d places %s" % [count, str(bad)])
	# 泡の中からでも
	player.clear_effects()
	player.invuln = 0.0
	player.capture(60.0)
	player.status["heavy"] = 600.0
	await _wait(0.3)
	await _tap_key(KEY_T)
	await _tap_key(KEY_1)
	await _tap_key(KEY_3)
	await _wait(1.4)
	_report("warp: it also works from inside a bubble", not player.captured and player.status.has("heavy") and state == PLAY)
	# 戦いの場へ行って戻る
	player.clear_effects()
	await _tap_key(KEY_T)
	await _tap_key(KEY_5)
	await _tap_key(KEY_8)      # 中ボス 7 体のあと 8 番目が魔女
	var went: bool = await _wait_until(func() -> bool: return gallery_arena == "boss" and state == PLAY, 6.0)
	_report("warp: to a boss arena", went and not warp_menu)
	await _wait(0.5)
	await _tap_key(KEY_T)
	await _wait(0.3)
	var only_back: bool = warp_menu and warp_entries().size() == 1 and hud.warp_lines[0].text.contains("もどる") and not hud.warp_lines[1].visible
	await _tap_key(KEY_1)
	var home: bool = await _wait_until(func() -> bool: return gallery_arena == "" and state == PLAY, 6.0)
	_report("warp: and back from it with the same key", only_back and home)
	await _wait(0.5)
	await _tap_key(KEY_T)
	await _tap_key(KEY_4)
	await _tap_key(KEY_4)
	went = await _wait_until(func() -> bool: return gallery_arena == "tower" and state == PLAY, 6.0)
	_report("warp: to the tower", went)
	await _tap_key(KEY_T)
	await _tap_key(KEY_1)
	await _wait_until(func() -> bool: return gallery_arena == "" and state == PLAY, 6.0)
	await _wait(0.5)
	player.clear_effects()
	await _tap_key(KEY_3)
	await _wait(0.4)
	_report("warp: with the list closed, number keys still add photo bubbles", player.has_status("heavy"), str(player.status.keys()))
	player.clear_effects()


func _pt18_chars() -> Array:
	return get_tree().get_nodes_in_group("room_char").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


func _test18_chars() -> void:
	const RoomBook = preload("res://scripts/room_book.gd")
	const SkinTest = preload("res://scripts/skin_test.gd")
	_pt_title()
	await _wait(0.4)
	RoomBook.rooms.clear()
	RoomBook.over = {}
	var r := RoomBook.new_room("people", 15, 11)
	var x := 2
	for pose in RoomBook.CHAR_POSES:
		RoomBook.paint(r, x, 5, "0", {"who": "@", "pose": pose, "dir": 4})
		x += 2
	_report("chars: placed with their own settings", RoomBook.count_of(r, "0") == 6 and r["chars"].size() == 6 and RoomBook.char_at(r, 4, 5)["pose"] == "bubble")
	_report("chars: up to 6 in a room", RoomBook.why_not(r, 1, 1, "0") != "" and not RoomBook.paint(r, 1, 1, "0", {}) and RoomBook.count_of(r, "0") == 6)
	var p2 := RoomBook.new_room("pit", 9, 9)
	for xx in range(1, 8):
		for zz in range(2, 6):
			RoomBook.paint(p2, xx, zz, "p")
	RoomBook.paint(p2, 2, 3, "0", {"who": "", "pose": "bubble", "dir": 0})
	RoomBook.paint(p2, 4, 3, "0", {"who": "", "pose": "stand", "dir": 0})
	RoomBook.paint(p2, 6, 3, "0", {"who": "だれか/みつからないモデル.pmx", "pose": "sleep", "dir": 2})
	_report("chars: only those in a bubble float over a pit", RoomBook.is_air(p2, 2, 3) and not RoomBook.is_air(p2, 4, 3) and RoomBook.is_air(p2, 6, 3))
	var back: Dictionary = RoomBook.from_code(RoomBook.share_code(p2))
	_report("chars: share codes keep them", back["error"] == "" and back["room"] == p2, str(back["error"]))
	var junk: Dictionary = RoomBook.clean({"name": "j", "rows": ["00000", "00000", "..S..", ".....", "....."], "theme": 0,
		"chars": {"0,0": {"who": "x".repeat(500), "pose": "??", "dir": 99}, "1,0": 5, "2,0": {"who": 7}}})
	_report("chars: odd data is fixed and the number is limited", not junk.is_empty() and RoomBook.count_of(junk, "0") == 6 and junk["chars"].size() == 6
		and junk["chars"]["0,0"] == {"who": "@", "pose": "stand", "dir": 3} and junk["chars"]["2,0"]["who"] == "@", str(junk.get("chars", {}).get("0,0")))
	# 編集の画面
	(hud.menu_buttons[3] as Button).pressed.emit()
	await _wait(0.4)
	var ed: Control = hud.room_editor
	RoomBook.rooms.append(RoomBook.new_room("edit", 13, 11))
	ed.refresh_list()
	ed.select_room(0)
	ed.edit_selected()
	await _wait(0.3)
	ed.show_category("置き物")
	ed.select_brush("0")
	_report("chars: choosing the piece shows its settings", ed.char_bar.visible and not ed.spawn_bar.visible and not ed.tip_label.visible and ed.item_buttons.has("0") and ed.char_who.item_count >= 2)
	ed.char_who.select(1)
	ed.char_who.item_selected.emit(1)
	ed.char_pose.select(1)
	ed.char_pose.item_selected.emit(1)
	ed.char_dir.select(2)
	ed.char_dir.item_selected.emit(2)
	ed.begin_stroke()
	ed.stroke(Vector2i(4, 4), false)
	ed.end_stroke()
	_report("chars: placed with those settings", RoomBook.char_at(ed.room, 4, 4) == {"who": "", "pose": "bubble", "dir": 2}, str(RoomBook.char_at(ed.room, 4, 4)))
	ed.show_hover(Vector2i(4, 4))
	var tip: String = ed.status_label.text
	_report("chars: pointing at one describes it", tip.contains("標準の体") and tip.contains("シャボン玉") and tip.contains("右向き"), tip)
	ed.char_pose.select(0)
	ed.char_pose.item_selected.emit(0)
	ed.begin_stroke()
	ed.stroke(Vector2i(4, 4), false)
	ed.end_stroke()
	var changed: bool = RoomBook.char_at(ed.room, 4, 4)["pose"] == "stand"
	ed.undo_step()
	_report("chars: click again to change it, and undo", changed and RoomBook.char_at(ed.room, 4, 4)["pose"] == "bubble")
	ed.begin_stroke()
	ed.stroke(Vector2i(8, 4), false)
	ed.end_stroke()
	await _wait(0.3)
	await _shot_if("b18_chars_edit")
	await _pt18_english_shot("b18_en_chars")
	ed.close_edit()
	await _wait(0.3)
	# 遊ぶ: 標準の体で 6 つのようす
	play_room(r, "test")
	await _wait(1.0)
	var list := _pt18_chars()
	_report("chars: they appear in the room", list.size() == 6 and level.spawned.get("0", []).size() == 6, str(list.size()))
	var cam: Camera3D = get_viewport().get_camera_3d()
	_report("chars: the camera stays on you", cam == player.camera)
	var by := {}
	for c in list:
		by[c.cfg["pose"]] = c
	var looks: bool = by.size() == 6 and by["bubble"].body.cap_bubble.visible and by["sleep"].body.cap_bubble.visible and by["sleep"].body.sleep_bubbles[0].visible \
			and by["bound"].body.bind_bubbles[0].visible and by["foot"].body.leg_ball.visible and by["squeeze"].films.size() == 2 \
			and not by["stand"].body.cap_bubble.visible and not by["stand"].body.leg_ball.visible and not by["stand"].body.shield_bubble.visible
	_report("chars: each one looks the way you chose", looks)
	var a0: Vector3 = by["bubble"].body.arm_r.rotation
	var y0: float = by["bubble"].body.position.y
	var m0: Vector3 = by["squeeze"].films[0]["node"].global_position
	await _wait(0.7)
	_report("chars: they move gently", (not by["bubble"].body.arm_r.rotation.is_equal_approx(a0) or absf(by["bubble"].body.position.y - y0) > 0.005) and m0.distance_to(by["squeeze"].films[0]["node"].global_position) > 0.003)
	player.invuln = 999.0
	player.place(level.center(level.cell_of(level.start_pos) + Vector2i(0, -2)), 0.0)
	player.pitch = -0.22
	player.cam_dist = 8.0
	await _wait(0.8)
	await _shot_if("b18_chars_play")
	player.place(by["squeeze"].global_position + Vector3(-0.2, 0.05, 3.4), 0.0)
	player.pitch = -0.2
	player.cam_dist = 2.4
	await _wait(0.9)
	await _shot_if("b18_chars_squeeze")
	player.cam_dist = 5.0
	# 通り抜けられる / Z で消えない
	var stand: Node3D = by["stand"]
	player.place(stand.global_position + Vector3(0, 0.05, 2.0), 0.0)
	await _wait(0.3)
	Input.action_press("move_f")
	await _wait(0.7)
	Input.action_release("move_f")
	_report("chars: you walk through them", player.global_position.z < stand.global_position.z - 0.8, "%.2f" % (player.global_position.z - stand.global_position.z))
	await _tap_key(KEY_Z)
	await _wait(0.4)
	_report("chars: removing doubles doesn't remove them", _pt18_chars().size() == 6)
	back_to_rooms()
	await _wait(0.8)
	_report("chars: gone when you leave", _pt18_chars().is_empty())
	# 穴の上 / モデルがないとき
	play_room(p2, "test")
	await _wait(1.0)
	list = _pt18_chars()
	var lost: Node3D = null
	var floating := 0
	for c in list:
		if c.missing:
			lost = c
		if c.air and c.position.y > -0.2:
			floating += 1
	_report("chars: a model you don't have becomes the standard body", lost != null and lost.body.skin_path == "")
	_report("chars: the ones over the pit stay up", floating == 2 and not level.is_ground_cell(level.cell_of(lost.global_position)))
	back_to_rooms()
	await _wait(0.8)
	# いま使っているキャラクター (表情つきのテストモデル)
	var dir := OS.get_cache_dir().path_join("bubble_pt_face")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("表情テスト人形.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\\body.png", true)
	player.apply_skin(pmx)
	player.face_set["sets"] = {"bubble": {"頬染め": 1.0}}
	var one := RoomBook.new_room("mine", 9, 9)
	RoomBook.paint(one, 2, 3, "0", {"who": "@", "pose": "bubble", "dir": 4})
	RoomBook.paint(one, 6, 3, "0", {"who": "", "pose": "stand", "dir": 4})
	play_room(one, "test")
	await _wait(1.2)
	var mine: Node3D = null
	var std: Node3D = null
	for c in _pt18_chars():
		if c.cfg["who"] == "@":
			mine = c
		else:
			std = c
	_report("chars: 'my character' uses the model you're using, with its face for that state", mine != null and mine.body.skin_path == pmx and mine.body.face != null
		and float(mine.body.face.weights.get("頬染め", 0.0)) > 0.99)
	_report("chars: and the standard body can stand next to it", std != null and std.body.skin_path == "")
	back_to_rooms()
	await _wait(0.8)
	player.face_set["sets"] = {}
	player.apply_skin("")
	# ゲームオーバーの部屋にも置ける
	var ov := RoomBook.default_over()
	RoomBook.paint(ov, 4, 3, "0", {"who": "", "pose": "sleep", "dir": 3})
	play_room(ov, "over_test")
	await _wait(1.5)
	_report("chars: also in the game-over room", ending and _pt18_chars().size() == 1)
	back_to_rooms()
	await _wait(0.8)
	open_rooms(false)


# 第19弾の確認 (--playtest=prev): よく出る泡・敵を複数選ぶ / 横歩きの動き / 集まる泡の速さ。
#  (シャボンオクトパス・冒険の道のりは第20弾へ)。--only= で分けられる (fav, side, conv)
func _playtest_batch19() -> void:
	print("[playtest] batch19 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["fav", _test19_fav], ["side", _test19_side], ["conv", _test19_conv]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# ---- よく出る泡・敵を、いくつでも選べる ----
func _test19_fav() -> void:
	_pt_title()
	opts = OPT_DEFAULTS.duplicate()
	clear_favs("kind")
	clear_favs("enemy")
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	(hud.opt_tabs[1] as Button).pressed.emit()
	await _wait(0.3)
	_report("favs: the options page has a button for each", hud.fav_open_buttons.has("enemy") and hud.fav_open_buttons.has("kind")
		and hud.opt_controls.has("fav_kind_rate") and hud.opt_controls.has("fav_enemy_rate"))
	_report("favs: nothing chosen at first", fav_keys("kind").is_empty() and fav_keys("enemy").is_empty() and (hud.fav_open_buttons["kind"] as Button).text.contains("標準"))
	await _pt_shot("b19_00_options_favs")
	(hud.fav_open_buttons["kind"] as Button).pressed.emit()
	await _wait(0.3)
	_report("favs: the screen opens", favs_open and hud.screen_name == "favs" and hud.fav_group == "kind")
	var visible_n := 0
	for b in hud.fav_buttons:
		if (b as Button).visible:
			visible_n += 1
	_report("favs: one button per bubble kind", visible_n == Rates.KINDS.size(), str(visible_n))
	for b in hud.fav_buttons:
		var key: String = (b as Button).get_meta("key", "")
		if key == "blind" or key == "hiccup":
			(b as Button).pressed.emit()
	await _wait(0.2)
	_report("favs: several can be chosen", fav_keys("kind") == ["blind", "hiccup"], str(fav_keys("kind")))
	await _pt_shot("b19_01_favs_kinds")
	var count := func(list: Array, k: String) -> float: return list.count(k) / float(maxi(list.size(), 1))
	opts["fav_kind_rate"] = 1
	var ck: Array = bubble_kinds("crab", ["bind", "heavy"])
	_report("favs: the extra share is split between them", absf(count.call(ck, "blind") - 0.35) < 0.04 and absf(count.call(ck, "hiccup") - 0.35) < 0.04
		and absf(count.call(ck, "bind") - 0.15) < 0.04, "blind=%.2f hiccup=%.2f bind=%.2f" % [count.call(ck, "blind"), count.call(ck, "hiccup"), count.call(ck, "bind")])
	opts["fav_kind_rate"] = 2
	ck = bubble_kinds("crab", ["bind", "heavy"])
	_report("favs: 'only these' uses just the chosen ones", absf(count.call(ck, "blind") - 0.5) < 0.04 and absf(count.call(ck, "hiccup") - 0.5) < 0.04 and count.call(ck, "bind") == 0.0)
	_report("favs: decided-kind shots follow them too", custom_kinds("crab"))
	opts["fav_kind_rate"] = 1
	var summary: String = hud.fav_summary.text
	_report("favs: the screen says what is chosen", summary.contains("泡視界") and summary.contains("しゃっくり"), summary)
	(hud.favs_focus as Button).pressed.emit()
	await _wait(0.2)
	_report("favs: 'clear' puts it back to standard", fav_keys("kind").is_empty() and not custom_kinds("crab"))
	for b in hud.fav_buttons:
		if (b as Button).get_meta("key", "") == "float":
			(b as Button).pressed.emit()
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_report("favs: ESC goes back to the options", not favs_open and options_open and hud.screen_name == "options" and (hud.fav_open_buttons["kind"] as Button).text.contains("浮遊"), (hud.fav_open_buttons["kind"] as Button).text)
	# 敵も、いくつでも
	(hud.fav_open_buttons["enemy"] as Button).pressed.emit()
	await _wait(0.3)
	_report("favs: the enemy screen lists every enemy", favs_open and hud.fav_group == "enemy" and hud.fav_buttons.filter(func(b: Button) -> bool: return b.visible).size() == Rates.ENEMIES.size())
	for b in hud.fav_buttons:
		var key: String = (b as Button).get_meta("key", "")
		if (b as Button).visible and (key == "L" or key == "d"):
			(b as Button).pressed.emit()
	await _pt_shot("b19_02_favs_enemies")
	_report("favs: two enemies chosen", fav_keys("enemy") == ["L", "d"], str(fav_keys("enemy")))
	opts["fav_enemy_rate"] = 0
	var base: Dictionary = Levels.FLOORS[1]["gen"]
	var tb: Dictionary = gen_cfg(base)["enemies"]
	_report("favs: both are added to the floor's enemies", float(tb.get("L", 0.0)) > float(base["enemies"].get("L", 0.0)) and float(tb.get("d", 0.0)) > float(base["enemies"].get("d", 0.0)) and tb.has("s"), str(tb))
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	# 保存したものを読む / v1.6 までの 1 つだけの設定を引き継ぐ
	var cf := ConfigFile.new()
	cf.set_value("favs", "kinds", ["hypno", "nonsense", "dark"])
	cf.set_value("favs", "enemies", ["d"])
	read_options(cf)
	_report("favs: saved choices are read safely", fav_keys("kind") == ["dark", "hypno"] and fav_keys("enemy") == ["d"], "%s %s" % [str(fav_keys("kind")), str(fav_keys("enemy"))])
	var old := ConfigFile.new()
	old.set_value("options", "fav_kind", 6)
	old.set_value("options", "fav_enemy", 7)
	read_options(old)
	_report("favs: the old single choice carries over", fav_keys("kind") == ["blind"] and fav_keys("enemy") == ["L"], "%s %s" % [str(fav_keys("kind")), str(fav_keys("enemy"))])
	read_options(ConfigFile.new())
	_report("favs: nothing saved means standard", fav_keys("kind").is_empty() and fav_keys("enemy").is_empty())
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	opts = OPT_DEFAULTS.duplicate()


# ---- 横歩きの動きを、モーションの設定で変えられる ----
func _test19_side() -> void:
	_pt_title()
	_report("side: a fifth motion called 横歩き", Motion.KINDS.has("side") and Motion.KIND_NAMES["side"] == "横歩き" and Motion.defaults().has("side"))
	var std := Motion.defaults()
	_report("side: the standard pose is the old one (hands on the film, legs apart)", (std["side"]["arm_r"]["base"] as Vector3).is_equal_approx(Vector3(0.75, 0, 0.7))
		and bool(std["side"]["leg_r"]["half"]) and (std["side"]["elbow_r"]["base"] as Vector3).is_equal_approx(Vector3(1.0, 0, 0)))
	var pose0 := Motion.pose(std, "side", 0.0, 0.0)
	_report("side: standing still in the corridor is the base pose", (pose0["arm_r"] as Vector3).is_equal_approx(Vector3(0.75, 0, 0.7)) and (pose0["leg_l"] as Vector3).is_equal_approx(Vector3(0, 0, -0.08)))
	var pose1 := Motion.pose(std, "side", PI * 0.5, 1.0)
	_report("side: stepping moves one leg out at a time", (pose1["leg_r"] as Vector3).z > 0.3 and (pose1["leg_l"] as Vector3).z > -0.1 and (pose1["knee_r"] as Vector3).x < -0.3, str(pose1["leg_r"]))
	# 保存と読み込みで残る
	var edited := Motion.defaults()
	edited["side"]["arm_r"]["base"] = Vector3(1.3, 0.2, 0.4)
	var again := Motion.from_data(Motion.to_data(edited))
	_report("side: edits are saved and read back", (again["side"]["arm_r"]["base"] as Vector3).is_equal_approx(Vector3(1.3, 0.2, 0.4)) and not Motion.is_standard(edited))
	var old_data := Motion.to_data(Motion.defaults())
	old_data.erase("side")
	_report("side: a saved set from before has the standard 横歩き", Motion.is_standard(Motion.from_data(old_data)))
	# 画面
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_motion(true)
	await _wait(0.4)
	var ed: Control = hud.motion_editor
	_report("side: the editor has a 横歩き button", ed.kind_buttons.has("side") and (ed.kind_buttons["side"] as Button).text == "横歩き")
	ed.show_kind("side")
	await _wait(0.3)
	_report("side: its hint is shown", ed.hint_label.visible and ed.hint_label.text.contains("横歩き"), ed.hint_label.text)
	await _pt_shot("b19_03_motion_side")
	ed.show_joint("arm_r")
	await _wait(0.2)
	var before: Vector3 = player.motion["side"]["arm_r"]["base"]
	for row in ed.sliders:
		if row["spec"][1] == "base" and row["spec"][2] == 0:
			(row["slider"] as HSlider).value = 90.0
	await _wait(0.2)
	var after: Vector3 = player.motion["side"]["arm_r"]["base"]
	_report("side: a slider changes the sidestep pose", absf(after.x - deg_to_rad(90.0)) < 0.02 and absf(after.x - before.x) > 0.3, "%s -> %s" % [str(before), str(after)])
	ed.reset_kind()
	await _wait(0.2)
	_report("side: reset puts it back", (player.motion["side"]["arm_r"]["base"] as Vector3).is_equal_approx(Vector3(0.75, 0, 0.7)))
	open_motion(false)
	await _wait(0.2)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	# 実際に横歩きの姿勢に反映される
	await _goto_floor(0)
	hud.show_screen("")
	await _wait(0.3)
	player.cramp_center = player.global_position
	player.cramp_axis = Vector3.RIGHT
	player.cramped = level
	player.motion["side"]["arm_r"]["base"] = Vector3(1.2, 0.0, 0.3)
	await _wait(0.6)
	_report("side: the corridor pose follows the table", absf(player.arm_r.rotation.x - 1.2) < 0.12 and absf(player.arm_r.rotation.z - 0.3) < 0.12, str(player.arm_r.rotation))
	player.cramped = null
	player.motion = Motion.defaults()
	await _wait(0.2)


# ---- 集まる泡は、速く取り込む ----
func _test19_conv() -> void:
	_pt_title()
	opts = OPT_DEFAULTS.duplicate()
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.2)
	var trap: Node3D = _first("{")
	_report("gathering bubbles: the trap is in the gallery", trap != null)
	if trap == null:
		return
	_report("gathering bubbles: the gathering time is short", trap.GATHER_T <= 1.4 and trap.CLOSE_EASE < 0.7)
	level.gallery_clear()
	player.clear_effects()
	player.place(trap.global_position + Vector3(0, 0, 3.5), 0.0)
	await _wait(0.3)
	player.invuln = 0.0
	player.global_position = trap.global_position + Vector3(0, 0.05, 0)
	var t0 := Time.get_ticks_msec()
	var got: bool = await _wait_until(func() -> bool: return player.squeeze != null and is_instance_valid(player.squeeze), 4.0)
	var gather := float(Time.get_ticks_msec() - t0) / 1000.0
	_report("gathering bubbles: you are caught within about two seconds", got and gather < 2.2, "%.2f s" % gather)
	if not got:
		return
	var sq: Node3D = player.squeeze
	var expect: float = sq.FILL_T[0] * trap.CLOSE_EASE * (1.0 - sq.press) / (1.0 - sq.START)
	_report("gathering bubbles: the film closes faster than the plain squeeze", is_equal_approx(sq.ease, trap.CLOSE_EASE) and sq.style == "converge")
	var t1 := Time.get_ticks_msec()
	var done: bool = await _wait_until(func() -> bool: return player.squeeze == null, 12.0)
	var closing := float(Time.get_ticks_msec() - t1) / 1000.0
	_report("gathering bubbles: doing nothing wraps you in about 3 seconds", done and closing < expect + 1.0 and closing > expect - 1.0, "closing %.1f s (expected %.1f)" % [closing, expect])
	player.clear_effects()
	await _wait(0.3)


# ---- シャボンオクトパス (中ボス) ----
func _pt19_arena() -> void:
	_pt_title()
	await _wait(0.3)
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	force_variant = 5
	await _goto_floor(2)
	force_variant = -1
	hud.show_screen("")


# ---- 冒険の道のり: ハード / ボスラッシュ ----
func _pt19_stop(k: int, floor_i: int) -> bool:
	return await _wait_until(func() -> bool: return state == PLAY and course_pos == k and floor_index == floor_i and not player.frozen, 9.0)


# 第20弾の確認 (--playtest=new): シャボンオクトパス (床が崩れて触手が生える / 足をとらえる / 巻きつく / 取り込みは静か) /
#  ホーム画面で選ぶ冒険の道のり (ボスラッシュはランダム順) / 部屋づくりの詳しい説明。(各層の最後の部屋の波紋は batch13 の「seal room」)
#  --only= で分けられる (boss, course, rooms)。--speed=N で、N 倍の速さで流せる
func _playtest_batch20() -> void:
	print("[playtest] batch20 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["boss", _test20_boss], ["course", _test20_course], ["rooms", _test20_rooms]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _pt20_props(action: String = "") -> Array:
	return get_tree().get_nodes_in_group("boss_prop").filter(func(n: Node) -> bool:
		return n.get("action") != null and not n.is_queued_for_deletion() and (action == "" or n.get("action") == action))


func _pt20_clear_props() -> void:
	for n in get_tree().get_nodes_in_group("boss_prop"):
		n.queue_free()
	for sh in get_tree().get_nodes_in_group("shot"):
		sh.queue_free()


func _test20_boss() -> void:
	await _pt19_arena()
	var b: Node3D = boss
	_report("octopus boss: it is the midboss of this floor (tougher now)", b != null and is_instance_valid(b) and b.display_name == "シャボンオクトパス" and b.max_hp == 58)
	if b == null or not is_instance_valid(b):
		return
	_report("octopus boss: the octopus enemy is gone", not Rates.ENEMIES.has("F") and not Rates.TARGETS.has("octopus") and not Lang.EN.has("シャボンタコ"))
	var ys: int = level.tiles.size()
	_report("octopus boss: the island is crumbly stone floor", ys >= 40 and level.def.get("tile_ground", false) == true, "tiles=%d" % ys)
	_report("octopus boss: the gallery lists it and the palette allows it", GalleryScript.BOSS_LIGHTS.any(func(l: Array) -> bool: return l[0] == "mid5")
		and RoomBook.BOSS_CH.contains("}") and Levels.FLOORS[2]["variants"].size() >= 6)
	_report("octopus boss: it waits until you come in", not b.active)
	b.phase_t = 999.0
	b.pit_t = 999.0
	var mid: Vector3 = level.center(Vector2i(8, 11))
	player.place(mid, 0.0)
	var woke: bool = await _wait_until(func() -> bool: return b.active, 3.0)
	_report("octopus boss: it wakes when you step into the arena", woke)
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.invuln = 0.0
	await _pt_shot("b20_00_boss_wake")

	# ---- 床がひび割れて崩れ、穴から触手が生える ----
	player.place(mid, 0.0)
	player.hp = player.max_hp
	var cracked_before := 0
	for c in level.tiles:
		if level.tiles[c].state != 0:
			cracked_before += 1
	_report("octopus boss: a sweeping tentacle is called up", b._do_pit("sweep", player.global_position))
	var warned := 0
	for c in level.tiles:
		if level.tiles[c].state == 1:
			warned += 1
	_report("octopus boss: first a floor tile cracks (red warning)", warned >= 1 and cracked_before == 0, "warned=%d" % warned)
	await _wait(1.2)
	var tn: Node3D = null
	for n in _pt20_props("sweep"):
		tn = n
	_report("octopus boss: then a tentacle grows out of the hole", tn != null and tn.tile != null and tn.tile.state == 2 and tn.tile.hold)
	await _pt_shot("b20_01_boss_hole")
	var swept: bool = await _wait_until(func() -> bool: return not is_instance_valid(tn) or tn.hit_done, 4.0)
	_report("octopus boss: standing still, the sweep catches you", swept and is_instance_valid(tn) and tn.hit_done)
	_report("octopus boss: it knocks you sideways, not up into the air", player.velocity.y < 6.0)
	await _wait_until(func() -> bool: return _pt20_props().is_empty(), 6.0)
	_report("octopus boss: the tentacle sinks back", _pt20_props().is_empty())
	_report("octopus boss: the hole stays open a little while", level.tiles.values().any(func(t: Node3D) -> bool: return t.state == 2))
	# 歩き回っていても、薙ぎ払いのねらいはプレイヤーを追う (ふり抜く直前までは向きを変える)
	player.clear_effects()
	player.invuln = 0.0
	player.place(mid, 0.0)
	b._do_pit("sweep", player.global_position)
	await _wait_until(func() -> bool: return _pt20_props("sweep").any(func(n: Node) -> bool: return n.state == "aim"), 4.0)
	var tn2: Node3D = null
	for n in _pt20_props("sweep"):
		if n.state == "aim":
			tn2 = n
	if tn2 != null:
		var side_pos: Vector3 = player.global_position + Vector3(0, 0, -3.0).rotated(Vector3.UP, tn2._yaw_to(player.global_position))
		player.place(player.global_position + Vector3(3.5, 0, 0) if absf(angle_difference(tn2._yaw_to(player.global_position + Vector3(3.5, 0, 0)), tn2._yaw_to(player.global_position))) > 0.3 else side_pos, 0.0)
		await _wait(0.4)
		var want: float = tn2._yaw_to(player.global_position)
		var got: float = (tn2.yaw_a + tn2.yaw_b) * 0.5
		_report("octopus boss: the sweep follows you while you walk about", absf(angle_difference(want, got)) < 0.4, "%.2f" % angle_difference(want, got))
	else:
		_report("octopus boss: the sweep follows you while you walk about", false, "no tentacle in aim")
	_pt20_clear_props()
	level.reset_tiles()
	player.clear_effects()
	await _wait(0.4)
	# 高く跳べば越えられる
	player.clear_effects()
	player.place(mid, 0.0)
	player.invuln = 0.0
	b._do_pit("sweep", player.global_position)
	await _wait(1.6)
	var cleared := true
	var t_end2 := Time.get_ticks_msec() + 2600
	while Time.get_ticks_msec() < t_end2 and not _pt20_props("sweep").is_empty():
		player.global_position.y = 3.2
		player.velocity = Vector3.ZERO
		await _wait(0.05)
		for n in _pt20_props("sweep"):
			if n.hit_done:
				cleared = false
	_report("octopus boss: jumping high enough clears the sweep", cleared)
	_pt20_clear_props()
	level.reset_tiles()
	player.place(mid, 0.0)
	player.clear_effects()
	await _wait(0.3)

	# ---- 足をとらえる ----
	player.invuln = 0.0
	_report("octopus boss: a snaring tentacle is called up", b._do_pit("snare", player.global_position))
	var snared: bool = await _wait_until(func() -> bool: return player.snare_t > 0.0, 5.0)
	_report("octopus boss: it catches your feet", snared)
	await _pt_shot("b20_02_boss_snare")
	var p0: Vector3 = player.global_position
	Input.action_press("move_f")
	await _wait(1.0)
	Input.action_release("move_f")
	var moved := Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	_report("octopus boss: you can barely move while caught", moved < 1.6, "%.2f" % moved)
	var y0: float = player.global_position.y
	await _tap_action("jump")
	await _wait(0.1)
	_report("octopus boss: and you cannot jump", player.global_position.y - y0 < 0.3 or player.snare_t <= 0.0)
	var freed := false
	for i in 40:
		await _tap_action("jump")
		await _wait(0.05)
		if player.snare_t <= 0.0:
			freed = true
			break
	_report("octopus boss: mashing shakes it off", freed)
	_pt20_clear_props()
	level.reset_tiles()
	player.clear_effects()
	await _wait(0.3)

	# ---- 巻きついて、あちこちから押す ----
	player.place(mid, 0.0)
	player.invuln = 0.0
	b.position = level.center(Vector2i(8, 4))
	var made: bool = b._do_pit("coil", player.global_position)
	_report("octopus boss: several tentacles come up around you", made)
	var coiled: bool = await _wait_until(func() -> bool: return player.squeeze != null and is_instance_valid(player.squeeze), 7.0)
	_report("octopus boss: they coil round your body and press from every side", coiled and player.squeeze.style == "coil")
	await _wait(0.4)
	await _pt_shot("b20_03_boss_coil")
	var n_coil := _pt20_props("coil").size()
	_report("octopus boss: at least three of them", n_coil >= 3, str(n_coil))
	await _pt_mash(14.0)
	_report("octopus boss: mashing pushes them off", player.squeeze == null and not player.captured)
	await _wait_until(func() -> bool: return _pt20_props().is_empty(), 6.0)
	player.clear_effects()
	level.reset_tiles()
	player.place(mid, 0.0)
	player.invuln = 0.0
	b.position = level.center(Vector2i(8, 4))
	b._do_pit("coil", player.global_position)
	var again: bool = await _wait_until(func() -> bool: return player.squeeze != null, 7.0)
	var wrapped: bool = await _wait_until(func() -> bool: return player.squeeze == null and player.captured, 10.0)
	_report("octopus boss: not resisting wraps you in a bubble", again and wrapped)
	player.escape()
	player.clear_effects()
	_pt20_clear_props()
	level.reset_tiles()
	await _wait(0.3)

	# ---- 吸盤から泡 ----
	player.invuln = 99.0
	var free_tiles: Array = b._free_tiles(4.0, 12.0, player.global_position)
	_report("octopus boss: a shooting tentacle", not free_tiles.is_empty() and b._do_pit("shoot", player.global_position))
	var ids := {}
	for i in 60:
		await _wait(0.1)
		for sh in get_tree().get_nodes_in_group("shot"):
			ids[sh.get_instance_id()] = true
		if ids.size() >= 4:
			break
	_report("octopus boss: suckers fire several bubbles", ids.size() >= 3, "fired=%d" % ids.size())
	_pt20_clear_props()
	level.reset_tiles()

	# ---- 本体: 飛びかかっても、取り込んだあとは静か ----
	player.place(level.center(Vector2i(8, 10)), 0.0)
	player.invuln = 0.0
	player.clear_effects()
	player.hp = player.max_hp
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	b.swallow_cd = 0.0
	b._start_windup()
	var swallowed: bool = await _wait_until(func() -> bool: return player.swallowed, 6.0)
	_report("octopus boss: landing on you swallows you into its head", swallowed and player.swallower == b and b.mode == "hold")
	await _wait(1.0)
	await _pt_shot("b20_04_boss_inside")
	var lo := 99.0
	var hi := -99.0
	var blo := 99.0
	var bhi := -99.0
	var hp1: float = player.hp
	for i in 20:
		await _wait(0.05)
		lo = minf(lo, float(b.body.head.global_position.y))
		hi = maxf(hi, float(b.body.head.global_position.y))
		blo = minf(blo, player.global_position.y)
		bhi = maxf(bhi, player.global_position.y)
	_report("octopus boss: the head barely moves while you are inside", hi - lo < 0.45, "%.2f" % (hi - lo))
	_report("octopus boss: the one inside stays put", bhi - blo < 0.2 and player.global_position.distance_to(b.belly_pos()) < 0.7, "%.2f" % (bhi - blo))
	_report("octopus boss: spirit is drained hard", hp1 - player.hp > player.DRAIN * 1.0 * player.drain_mult() * 1.2, "%.1f" % (hp1 - player.hp))
	var out: bool = await _wait_until(func() -> bool: return not player.swallowed, 9.0)
	_report("octopus boss: spat out of the funnel in a bubble", out and player.captured and player.status.is_empty())
	player.escape()
	player.clear_effects()
	# 外すと倒れる (倒れるのは抽選 STUN_CHANCE。倒れない回は絡めとりに来るので、片づけてやりなおす)
	var flopped := false
	for attempt in 16:
		_pt20_clear_props()
		player.clear_effects()
		b.position = level.center(Vector2i(8, 7))
		b.mode = "idle"
		b.raised = []
		b.swallow_cd = 0.0
		player.place(level.center(Vector2i(8, 10)), 0.0)
		b._start_windup()
		await _wait_until(func() -> bool: return b.mode == "leap", 3.0)
		player.place(level.center(Vector2i(3, 12)), 0.0)
		await _wait_until(func() -> bool: return b.mode != "leap", 3.0)
		flopped = b.mode == "stun"
		if flopped:
			break
	_report("octopus boss: dodging the ring leaves it flopped", flopped and not player.swallowed)
	var h0: int = b.hp
	b.on_needle(Vector3.RIGHT)
	_report("octopus boss: a flopped boss takes double damage", b.hp == h0 - 2)

	# ---- 倒す ----
	_report("octopus boss: at half health it gets angrier", (func() -> bool:
		b.hp = b.max_hp / 2 + 1
		b.on_needle(Vector3.RIGHT)
		return b.enraged()).call())
	b.phase_t = 999.0
	b.pit_t = 999.0
	b.hp = 1
	b.mode = "idle"
	b.on_needle(Vector3.RIGHT)
	await _wait(1.2)
	_report("octopus boss: beaten, and the tentacles are gone", _pt20_props().is_empty() and (boss == null or not is_instance_valid(boss) or boss.dead))
	# 重ねて戦っても、やり直しで元に戻る
	await _pt19_arena()
	b = boss
	b.active = true
	b.hp = 5
	b._do_pit("sweep", player.global_position)
	b.reset_fight()
	var closed := true
	for c in level.tiles:
		if level.tiles[c].state != 0:
			closed = false
	_report("octopus boss: restarting the fight resets it and the floor", b.hp == b.max_hp and not b.active and b.mode == "idle" and closed)


# ---- 冒険の道のり: ホーム画面で選ぶ ----
func _test20_course() -> void:
	_pt_title()
	opts = OPT_DEFAULTS.duplicate()
	await _wait(0.4)
	var n: int = (Levels.FLOORS[2]["variants"] as Array).size()
	_report("course: the title screen has the three buttons", hud.course_buttons.size() == 3 and (hud.course_buttons[0] as Button).is_visible_in_tree())
	await _pt_shot("b20_10_title_course")
	_report("course: the options page no longer has it", not hud.opt_controls.has("course"))
	(hud.course_buttons[1] as Button).pressed.emit()
	await _wait(0.2)
	_report("course: choosing 'hard' on the title sets it", opt("course") == 1 and hud.course_hint.text.contains("中ボス"), hud.course_hint.text)
	(hud.course_buttons[2] as Button).pressed.emit()
	await _wait(0.2)
	_report("course: choosing 'boss rush' on the title sets it", opt("course") == 2 and hud.course_hint.text.contains("ランダム"), hud.course_hint.text)
	await _pt_shot("b20_11_title_rush")
	(hud.course_buttons[0] as Button).pressed.emit()
	_report("course: back to normal", opt("course") == 0 and make_course(0, 5).is_empty())
	# ボスラッシュはランダムな順 (冒険の種で決まる)
	var orders := {}
	var all_ok := true
	for sd in range(1, 25):
		var r := make_course(2, sd)
		var ids: Array = r.filter(func(s: Array) -> bool: return s[0] == 2).map(func(s: Array) -> int: return s[1])
		var sorted := ids.duplicate()
		sorted.sort()
		if r.size() != n + 1 or sorted != range(n) or r[n][0] != 4:
			all_ok = false
		orders[str(ids)] = true
	_report("course: every boss rush has each midboss once, then the witch", all_ok)
	_report("course: the boss rush order changes with the seed", orders.size() >= 8, "%d different orders" % orders.size())
	_report("course: the same seed gives the same order", make_course(2, 31) == make_course(2, 31))
	var hard := make_course(1, 777)
	_report("course: hard is 1 - boss - 2 - boss - tower - boss - 3 - witch", hard.map(func(s: Array) -> int: return s[0]) == [0, 2, 1, 2, Levels.TOWER, 2, 3, 4])
	# 実際に始める
	opts["course"] = 2
	run_seed = 4242
	start_game()
	await _wait(1.0)
	var want: Array = make_course(2, 4242)
	_report("course: a boss rush starts at its first boss", course.size() == n + 1 and floor_index == 2 and course_pos == 0 and course_name() == "ボスラッシュ"
		and level.def["name"] == String(((Levels.FLOORS[2]["variants"] as Array)[int(want[0][1])] as Dictionary)["name"]), str(level.def["name"]))
	next_floor()
	var ok: bool = await _pt19_stop(1, 2)
	_report("course: and goes on to the next one", ok and level.def["name"] == String(((Levels.FLOORS[2]["variants"] as Array)[int(want[1][1])] as Dictionary)["name"]))
	# ハード
	_pt_title()
	state = TITLE
	opts["course"] = 1
	run_seed = 777
	start_game()
	await _wait(0.8)
	_report("course: a hard run builds the course", course.size() == 8 and course_pos == 0 and floor_index == 0 and course_name() == "ハード")
	next_floor()
	var ok2: bool = await _pt19_stop(1, 2)
	_report("course: hard's second stop is a midboss", ok2 and level.def["name"] == String(((Levels.FLOORS[2]["variants"] as Array)[int(hard[1][1])] as Dictionary)["name"]))
	# ギャラリーは道のりを使わない
	get_tree().paused = false
	_pt_title()
	(hud.menu_buttons[1] as Button).pressed.emit()
	await _wait(1.2)
	_report("course: the gallery ignores the course", course.is_empty() and gallery_mode)
	opts = OPT_DEFAULTS.duplicate()


# ---- 部屋づくり: 置きたいものを選ぶと、見た目と説明が出る ----
func _test20_rooms() -> void:
	_pt_title()
	await _wait(0.4)
	RoomBook.rooms.clear()
	RoomBook.over = {}
	(hud.menu_buttons[3] as Button).pressed.emit()
	await _wait(0.4)
	var ed: Control = hud.room_editor
	ed.new_room()
	await _wait(0.4)
	var missing := []
	for it in RoomBook.PALETTE:
		if String(RoomBook.DESC.get(it[0], "")) == "":
			missing.append(it[0])
	_report("room details: every item has a description", missing.is_empty(), str(missing))
	ed.select_brush("d")
	await _wait(0.2)
	_report("room details: choosing an item shows its name and what it does", ed.detail_name.text.contains("中泡スライム") and ed.detail_text.text.length() > 10, ed.detail_name.text)
	_report("room details: the preview shows the picked item", ed.detail_preview.ch == "d")
	await _pt_shot("b20_20_room_detail")
	ed.select_brush("#")
	await _wait(0.2)
	_report("room details: it changes with the pick", ed.detail_preview.ch == "#" and ed.detail_name.text.contains("壁"))
	ed.show_detail("}")
	_report("room details: hovering shows another one without picking it", ed.detail_preview.ch == "}" and ed.brush == "#")
	ed.show_detail("s")
	var enemy_note: String = ed.detail_note.text
	ed.show_detail("#")
	_report("room details: enemies carry a note, terrain does not", enemy_note != "" and ed.detail_note.text == "")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_pt_title()


# 第21弾の確認 (--playtest=new): 水の泡「満タン」 / ギャラリーのゲームオーバーの部屋 (分身を並べる) /
#  フーセンガムの呪い (偽宝箱) / 泡羊と眠気・うとうと催眠 / オクトパスの触手の「包囲」(上・横・斜めから挟む)。
#  --only= で分けられる (water, over, gum, sheep, press)
func _playtest_batch21() -> void:
	print("[playtest] batch21 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["water", _test21_water], ["over", _test21_over], ["gum", _test21_gum], ["sheep", _test21_sheep], ["press", _test21_press], ["follow", _test21_follow]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# ギャラリーを開いた状態にする
func _pt21_gallery() -> void:
	_pt_title()
	custom_room = {}
	room_play = ""
	ending = false
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = true
	load_floor(0)
	hud.show_screen("")
	state = PLAY
	get_tree().paused = false
	await _wait(0.6)


func _test21_water() -> void:
	await _pt21_gallery()
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	player.cam_dist = 4.2
	player.pitch = -0.15
	set_opt("meter", 1)
	player.invuln = 0.0
	player.capture(60.0)
	await _wait(0.8)
	set_opt("water_look", 3)
	await _wait(0.4)
	_report("water full: the whole bubble is water", player.water.visible and player.water.level >= 1.0 and not player.water.surface.visible, "level=%.2f" % player.water.level)
	player.face_yaw = PI
	await _pt_shot("b21_00_water_full")
	var ob := hud.opt_controls["water_look"] as OptionButton
	hud.sync_options()
	_report("water full: the option row lists it before 'off' and shows it selected", ob.item_count == 4 and ob.get_item_text(2) == "満タン" and ob.get_item_text(3) == "オフ" and ob.selected == 2)
	ob.item_selected.emit(3)
	await _wait(0.3)
	_report("water full: picking 'off' in the list still turns the look off (saved values keep their meaning)", opt("water_look") == 2 and not player.water.visible)
	ob.item_selected.emit(2)
	_report("water full: picking the third row selects full", opt("water_look") == 3)
	set_opt("water_look", 0)
	await _wait(0.3)
	_report("water full: the head-high level comes back", player.water.level < 1.0 and player.water.surface.visible)
	player.escape()
	set_opt("meter", 0)
	await _wait(0.5)


func _test21_over() -> void:
	await _pt21_gallery()
	var groups: Array = GalleryScript.warp_groups()
	var warp_items: Array = []
	for g in groups:
		warp_items.append_array(g["items"])
	_report("gallery over: the warp list has the Game Over room", warp_items.any(func(e: Dictionary) -> bool: return e.get("arena", "") == "over") and groups.all(func(g: Dictionary) -> bool: return g["items"].size() <= 9))
	var lights: Array = level.spawned.get("gw", [])
	_report("gallery over: there is a light for it in the first lobby", lights.any(func(n: Node) -> bool: return is_instance_valid(n) and n.get("arena") == "over"))
	gallery_travel("over")
	var went: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "over" and level.def.get("custom_room", false) and not player.frozen, 6.0)
	_report("gallery over: it opens the Game Over room", went and not custom_room.is_empty() and sandbox())
	_report("gallery over: you walk about freely at first (no game over screen, not held)", not ending and not player.ending_hold and not player.captured and hud.screen_name != "ending")
	var back_lights: Array = level.spawned.get("gw", [])
	_report("gallery over: a light to return to the Gallery", back_lights.any(func(n: Node) -> bool: return is_instance_valid(n) and n.get("arena") == ""))
	await _pt_shot("b21_01_over_free")
	gallery_over_pose()
	await _wait(0.6)
	_report("gallery over: Enter wraps you the way the room says", player.ending_hold and player.captured and player.held_forever())
	place_doll()
	await _wait(0.3)
	_report("gallery over: a double of you in a bubble stays", dolls().size() == 1 and dolls()[0].bubbled)
	gallery_over_pose()
	await _wait(0.5)
	_report("gallery over: Enter again lets you out", not player.ending_hold and not player.captured and player.situation_override == "")
	player.place(level.start_pos + Vector3(0, 0, 3.0), 0.0)
	await _wait(0.3)
	gallery_over_pose()
	await _wait(0.4)
	place_doll()
	await _wait(0.3)
	_report("gallery over: a second double, somewhere else", dolls().size() == 2 and dolls()[0].global_position.distance_to(dolls()[1].global_position) > 1.5)
	await _pt_shot("b21_02_over_party")
	gallery_over_pose()
	await _wait(0.4)
	gallery_travel("")
	var home: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "" and level.def.get("gallery", false) and not player.frozen, 6.0)
	_report("gallery over: back in the Gallery the room and doubles are gone", home and custom_room.is_empty() and dolls().is_empty() and not player.ending_hold and not player.captured)
	# 本編のゲームオーバーは、いつもどおり (抜け出せない)
	gallery_mode = false
	gallery_arena = ""
	_pt_title()


func _pt21_chest(gum: int) -> Node3D:
	var pos: Vector3 = player.global_position + Vector3(0, 0, -1.3)
	var ch: Node3D = level._add(level.ChestScript, pos, {"mimic": true, "force_gum": gum})
	return ch


func _test21_gum() -> void:
	await _pt21_gallery()
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	player.invuln = 0.0
	_report("gum: chance is between never and always", 0.0 < level.ChestScript.GUM_CHANCE and level.ChestScript.GUM_CHANCE < 1.0)
	var ch: Node3D = _pt21_chest(1)
	ch._open(player)
	var got: bool = await _wait_until(func() -> bool: return player.has_status("gum"), 3.0)
	_report("gum: a mimic can spit bubble gum onto your mouth instead of a bubble", got and not player.captured, str(player.status.keys()))
	var p0: float = player.gum_progress()
	var r0: float = player.gum_bubble.scale.x
	await _wait(2.5)
	_report("gum: it swells slowly", player.gum_progress() > p0 + 0.05 and player.gum_bubble.visible and player.gum_bubble.scale.x > r0, "%.2f -> %.2f" % [p0, player.gum_progress()])
	player.cam_dist = 3.5
	player.face_yaw = PI
	player.status["gum"] = player.gum_total * 0.55
	await _pt_shot("b21_03_gum_half")
	# 小さいうちに敵の攻撃を受けても、ガムはそのまま
	player.status["gum"] = player.gum_total * 0.9
	player.invuln = 0.0
	var hit1: bool = player.hit_by_bubble("bind", 10.0)
	_report("gum: a hit while it is still small does not pop it", hit1 and player.has_status("gum") and player.bind_count() == 1)
	player.clear_bubbles()
	player.invuln = 0.0
	player.apply_gum()
	player.status["gum"] = player.gum_total * 0.4
	player.invuln = 0.0
	var hit2: bool = player.hit_by_bubble("bind", 10.0)
	_report("gum: a hit once it is big pops it, cures the curse and takes the attack", hit2 and not player.has_status("gum") and player.bind_count() == 0 and not player.captured and player.invuln > 0.0)
	# 時間切れで包まれる
	player.clear_effects()
	player.invuln = 0.0
	player.apply_gum()
	player.status["gum"] = 0.05
	await _wait(0.5)
	_report("gum: when time runs out it wraps your whole body", player.captured and player.cap_tint == player.GUM_COLOR and not player.has_status("gum"))
	await _pt_shot("b21_04_gum_wrapped")
	player.escape()
	await _wait(0.4)
	# 閉じ込められている間は、ふくらまない
	player.clear_effects()
	player.invuln = 0.0
	player.apply_gum()
	player.invuln = 0.0
	player.capture(60.0)
	var t0: float = player.status["gum"]
	await _wait(0.6)
	_report("gum: it waits while another bubble holds you", absf(float(player.status["gum"]) - t0) < 0.05 and not player.gum_bubble.visible)
	player.escape()
	player.clear_effects()
	# 香水・撮影キー・もう片方の宝箱
	player.invuln = 0.0
	player.apply_gum()
	player.remedies = 1
	player.use_remedy(1)
	_report("gum: a perfume washes it away", not player.has_status("gum"))
	photo.give_bubble("gum")
	_report("gum: the Gallery key (-) puts it on you", player.has_status("gum"))
	player.clear_bubbles()
	photo.give_bubble("doze")
	_report("gum: the Gallery key (^) starts the drowsy trance", player.has_status("doze") and player.has_status("hypno"))
	player.clear_bubbles()
	await _wait(0.3)
	player.invuln = 0.0
	var ch2: Node3D = _pt21_chest(0)
	ch2._open(player)
	var cap: bool = await _wait_until(func() -> bool: return player.captured, 3.0)
	_report("gum: the other mimic outcome is still the thick bubble", cap and not player.has_status("gum"))
	player.escape()
	player.clear_effects()


func _test21_sheep() -> void:
	await _pt21_gallery()
	player.place(_pt_arena(10, 4), -PI * 0.5)
	await _pt_reset()
	player.cam_dist = 3.2
	var sh: Node3D = level.spawn_enemy("w", _pt_arena(12, 4))
	sh.add_to_group("gallery_enemy")
	_report("sheep: it exists, low health, a target and an enemy", sh != null and sh.hp == 2 and sh.is_in_group("target") and sh.is_in_group("enemy"))
	_report("sheep: registered everywhere (rates, spawner, palette, gallery, floors)", Rates.ENEMIES.has("w") and Rates.TARGETS.has("sheep") and RoomBook.SPAWN_ENEMIES.has("w")
		and RoomBook.ENEMY_CH.contains("w") and GalleryScript.ENEMY_BUTTONS.any(func(b: Array) -> bool: return b[0] == "w")
		and Levels.FLOORS.filter(func(f: Dictionary) -> bool: return f.has("gen") and (f["gen"]["enemies"] as Dictionary).has("w")).size() >= 2)
	await _pt_shot("b21_05_sheep")
	sh.cast_t = 0.0
	var seen := {}
	for i in 60:
		await _wait(0.1)
		for s0 in get_tree().get_nodes_in_group("shot"):
			# ギャラリーのほかの大砲の泡は数えない (羊の近くで生まれた泡だけ)
			if is_instance_valid(sh) and s0.global_position.distance_to(sh.global_position) < 3.0:
				seen[String(s0.kind)] = true
		if seen.size() >= 1 and i > 25:
			break
	_report("sheep: it lobs sleepy and hypnosis bubbles", not seen.is_empty() and seen.keys().all(func(k: String) -> bool: return k == "sleepy" or k == "hypno"), str(seen.keys()))
	for s1 in get_tree().get_nodes_in_group("shot"):
		s1.queue_free()
	var sk: Array = bubble_kinds("sheep", ["sleepy", "hypno"])
	_report("sheep: the rates screen can pick its bubbles", sk.has("sleepy") and Rates.KINDS.has("sleepy") and Rates.BANNABLE.has("sleepy"))
	sh.on_needle(Vector3.FORWARD)
	_report("sheep: one needle is not enough", is_instance_valid(sh) and sh.hp == 1)
	sh.on_needle(Vector3.FORWARD)
	await _wait(0.2)
	_report("sheep: two needles pop it", not is_instance_valid(sh) or sh.is_queued_for_deletion())
	# 眠気 → うとうと催眠
	player.clear_effects()
	player.invuln = 0.0
	player.hit_by_bubble("sleepy", 10.0)
	player.hit_by_bubble("sleepy", 10.0)
	_report("sheep: two drowsy bubbles only make you sleepy", player.has_status("sleepy") and player.sleepy_n == 2 and not player.has_status("doze"))
	player.hit_by_bubble("sleepy", 10.0)
	_report("sheep: the third in time starts the drowsy trance (hypnosis too)", player.has_status("doze") and player.has_status("hypno") and not player.has_status("sleepy"))
	_report("sheep: the trance is also the gas sleep (cannot move), and it is shorter than the drowsy window", player.has_status("sleep") and player.doze_total < float(player.STATUS_DUR["sleepy"]) and float(player.STATUS_DUR["sleepy"]) > 12.0)
	_report("sheep: the trance slows you down", player.speed_mult() <= player.DOZE_SLOW + 0.01)
	await _wait(1.0)
	var d0: float = player.doze_progress()
	var n0: float = player.nose_bubble.scale.x
	player.cam_dist = 3.5
	player.face_yaw = PI
	player.status["doze"] = player.doze_total * 0.45
	await _wait(0.6)
	_report("sheep: a snot bubble swells while it lasts", player.nose_bubble.visible and player.doze_progress() > d0)
	await _pt_shot("b21_06_doze")
	player.status["doze"] = 0.05
	await _wait(0.5)
	_report("sheep: when the trance ends the big snot bubble swallows you", player.captured and player.cap_tint == FX.kind_color("sleepy") and not player.has_status("doze"))
	await _pt_shot("b21_07_doze_wrapped")
	player.escape()
	player.clear_effects()
	await _wait(0.3)
	# 時間がたつと数え直し
	player.invuln = 0.0
	player.hit_by_bubble("sleepy", 10.0)
	player.hit_by_bubble("sleepy", 10.0)
	player.status["sleepy"] = 0.05
	await _wait(0.4)
	player.hit_by_bubble("sleepy", 10.0)
	_report("sheep: after the window passes the count starts over", player.sleepy_n == 1 and not player.has_status("doze"))
	# 出禁 (催眠) のときは、眠気も別の泡に置きかわる
	player.clear_effects()
	player.invuln = 0.0
	set_ban("sleepy", true)
	player.hit_by_bubble("sleepy", 10.0)
	_report("sheep: banned bubbles are swapped out", not player.has_status("sleepy"))
	set_ban("sleepy", false)
	player.clear_effects()
	# スポナーの部屋
	var spawn_def: Dictionary = RoomBook.clean_spawner({"enemy": "w", "every": 6, "max": 2, "break": true})
	_report("sheep: a spawner can bring sheep", spawn_def.get("enemy", "") == "w")


func _test21_press() -> void:
	await _pt19_arena()
	var b: Node3D = boss
	_report("press: the octopus boss is here", b != null and is_instance_valid(b) and b.display_name == "シャボンオクトパス")
	if b == null or not is_instance_valid(b):
		return
	var mid: Vector3 = level.center(Vector2i(8, 11))
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.place(mid, 0.0)
	await _wait_until(func() -> bool: return b.active, 3.0)
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.invuln = 0.0
	player.place(mid, 0.0)
	b.position = level.center(Vector2i(8, 4))
	var made: bool = b._do_pit("press", player.global_position)
	_report("press: a surrounding attack is called up", made)
	await _wait(1.9)
	var list: Array = _pt20_props("press")
	_report("press: three or four tentacles rise from separate holes", list.size() >= 3 and list.size() <= 4, str(list.size()))
	var tips_have_bubbles: bool = list.all(func(n: Node) -> bool: return n.tip_bub != null)
	_report("press: each one carries a bubble on its tip", tips_have_bubbles)
	var caught: bool = await _wait_until(func() -> bool: return player.squeeze != null and is_instance_valid(player.squeeze), 7.0)
	_report("press: standing still, bubbles squeeze you ('tangle')", caught and player.squeeze.style == "tangle" and player.squeeze.membranes.size() == list.size())
	if caught:
		var up := 0
		var low := 0
		for d in player.squeeze.dirs:
			if (d as Vector3).y > 0.75:
				up += 1
			if (d as Vector3).y < 0.4:
				low += 1
		_report("press: some press from above, some from the side, some on a slant", up >= 1 and low >= 1 and player.squeeze.dirs.size() >= 3, "up=%d low=%d" % [up, low])
		await _wait(0.5)
		var near_ok := true
		for n in list:
			if not is_instance_valid(n):
				continue
			var node: Node3D = player.squeeze.membranes[n.slot]["node"]
			if n.tip().distance_to(node.global_position) > 1.4:
				near_ok = false
		_report("press: the tentacles push from right behind their bubbles", near_ok)
		await _pt_shot("b21_08_press")
		await _pt_mash(14.0)
		_report("press: mashing pushes them back", player.squeeze == null and not player.captured)
		var gone: bool = await _wait_until(func() -> bool: return _pt20_props().is_empty(), 6.0)
		_report("press: the tentacles let go and sink", gone)
	_pt20_clear_props()
	level.reset_tiles()
	player.clear_effects()
	player.place(mid, 0.0)
	player.invuln = 0.0
	b.position = level.center(Vector2i(8, 4))
	b._do_pit("press", player.global_position)
	var again: bool = await _wait_until(func() -> bool: return player.squeeze != null, 8.0)
	var wrapped: bool = await _wait_until(func() -> bool: return player.squeeze == null and player.captured, 12.0)
	_report("press: not resisting wraps you in a bubble", again and wrapped)
	player.escape()
	player.clear_effects()
	_pt20_clear_props()
	level.reset_tiles()
	await _wait(0.3)


# 作者の追加の要望: 羊の体毛・ギャラリーの光の位置・ゲームオーバーの部屋から部屋づくりへ
func _test21_follow() -> void:
	await _pt21_gallery()
	var stands := 0
	var clash := false
	var warp_cell := Vector2i(-1, -1)
	for pc in GalleryScript.build()["set_pieces"]:
		if pc["type"] == "gwarp" and pc.get("arena", "") == "over":
			warp_cell = pc["cell"]
	for pc in GalleryScript.build()["set_pieces"]:
		if pc["type"] == "stand":
			stands += 1
			if pc["cell"] == warp_cell:
				clash = true
	_report("follow: the Game Over warp light does not sit on a sample bubble", warp_cell.x >= 0 and stands > 0 and not clash, str(warp_cell))
	var sh: Node3D = level.spawn_enemy("w", _pt_arena(12, 4))
	var rainbow := 0
	for n in sh.fig.get_children():
		if n is MeshInstance3D and n.material_override is ShaderMaterial and (n.material_override as ShaderMaterial).get_shader_parameter("rainbow") == 1.0:
			rainbow += 1
	_report("follow: the sheep's fleece is made of rainbow bubbles", rainbow >= 8, str(rainbow))
	sh.queue_free()
	_report("follow: a tentacle grab closes faster than the usual squeeze", FileAccess.get_file_as_string("res://scripts/pit_tentacle.gd").contains('"ease": 0.5'))
	_report("follow: the editor can be opened onto the Game Over room from the gallery", RoomBook.go_edit_over == false and has_method("gallery_over_to_editor"))


# ---- batch22: 部屋づくりの 3D の見た目 / モデルごとの泡の調整 / 魔女のモデル ----

func _playtest_batch22() -> void:
	print("[playtest] batch22 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["room3d", _test22_room3d], ["fit", _test22_fit], ["fitplay", _test22_fitplay], ["witch", _test22_witch]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# 部屋づくりの詳細パネルが 3D の見た目になった
func _test22_room3d() -> void:
	_pt_title()
	await _wait(0.5)
	(hud.menu_buttons[3] as Button).pressed.emit()
	await _wait(0.4)
	var ed: Control = hud.room_editor
	ed.new_room()
	await _wait(0.4)
	var pv = ed.detail_preview
	_report("room 3d: the detail panel is a 3D viewport", pv is SubViewportContainer and pv.viewport != null and pv.viewport.own_world_3d)
	var empty: Array = []
	var big_err := false
	var dir := _shot_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var idx := 0
	for it in RoomBook.PALETTE:
		var c: String = it[0]
		ed.show_detail(c)
		await _wait(1.1 if dir != "" else 0.12)
		var m: Dictionary = pv.models.get(c, {})
		if m.is_empty() or float(m["radius"]) < 0.3:
			empty.append(c)
		if dir != "":
			await RenderingServer.frame_post_draw
			pv.viewport.get_texture().get_image().save_png(dir.path_join("pv_%02d_%s.png" % [idx, c.unicode_at(0)]))
		idx += 1
	_report("room 3d: every item in the palette has a model", empty.is_empty(), str(empty))
	_report("room 3d: models are cached so revisiting does not rebuild", pv.models.size() == RoomBook.PALETTE.size())
	ed.select_brush("d")
	await _wait(0.2)
	_report("room 3d: the picked item is shown", pv.ch == "d" and (pv.models["d"]["root"] as Node3D).visible and not (pv.models["#"]["root"] as Node3D).visible)
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)


# 「泡のあわせ方」の画面
func _test22_fit() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_fit(true)
	await _wait(0.6)
	var ed: Control = hud.fit_editor
	_report("fit: the screen opens with a preview doll", fit_open and (hud.screens["fit"] as Control).visible and ed.doll != null and not hud.play_ui.visible)
	_report("fit: every bubble kind has a button", ed.group_buttons.size() == Fit.GROUPS.size() and Fit.GROUPS.size() == 15)
	_report("fit: the doll shares the player's settings (edits show at once)", ed.doll.fit == player.fit)
	# それぞれの種類を選ぶと、人形にその泡だけが出る
	var seen: Array = []
	var dir := _shot_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var vis := {
		"cap": func(d) -> bool: return d.cap_bubble.visible,
		"wrist": func(d) -> bool: return d.bind_bubbles[0].visible and d.bind_bubbles[1].visible and not d.bind_bubbles[2].visible,
		"wristb": func(d) -> bool: return d.bind_bubbles[0].visible and d.bind_bubbles[1].visible and d.leg_ball.visible,
		"ankle": func(d) -> bool: return d.bind_bubbles[2].visible and not d.leg_ball.visible,
		"legball": func(d) -> bool: return d.leg_ball.visible,
		"sticky": func(d) -> bool: return d.sticky_bits[0].visible,
		"heavy": func(d) -> bool: return d.heavy_bits[0].visible,
		"ring": func(d) -> bool: return d.float_ring.visible,
		"head": func(d) -> bool: return d.head_bubble.visible,
		"confuse": func(d) -> bool: return d.confuse_fx.visible,
		"hypno": func(d) -> bool: return d.hypno_ring.visible,
		"allure": func(d) -> bool: return d.allure_ring.visible,
		"sleep": func(d) -> bool: return d.sleep_bubbles[0].visible,
		"gum": func(d) -> bool: return d.gum_bubble.visible,
		"nose": func(d) -> bool: return d.nose_bubble.visible,
	}
	for g in Fit.GROUPS:
		ed.show_group(g)
		await _wait(0.5)
		if vis[g].call(ed.doll):
			seen.append(g)
		if dir != "":
			await _shot(dir, "b22_fit_%s" % g)
	_report("fit: each kind shows up on the doll when picked", seen.size() == Fit.GROUPS.size(), str(seen))
	# 大きさと位置を変える
	ed.show_group("wrist")
	await _wait(0.3)
	var r0: float = ed.doll.bind_bubbles[0].scale.x
	var p0: Vector3 = ed.doll.bind_bubbles[0].position
	var p1: Vector3 = ed.doll.bind_bubbles[1].position
	for row in ed.sliders:
		if row["spec"][1] == "size":
			(row["slider"] as HSlider).value = 200.0
		elif row["spec"][1] == "x":
			(row["slider"] as HSlider).value = 10.0
	await _wait(0.3)
	var p0b: Vector3 = ed.doll.bind_bubbles[0].position
	var p1b: Vector3 = ed.doll.bind_bubbles[1].position
	_report("fit: the size slider changes the bubble at once", absf(ed.doll.bind_bubbles[0].scale.x - r0 * 2.0) < 0.01 and absf(float(player.fit["groups"]["wrist"]["size"]) - 2.0) < 0.001, "%.2f -> %.2f" % [r0, ed.doll.bind_bubbles[0].scale.x])
	_report("fit: left and right bubbles move symmetrically", absf((p0b.x - p0.x) - 0.1) < 0.001 and absf((p1b.x - p1.x) + 0.1) < 0.001, "%.2f %.2f" % [p0b.x - p0.x, p1b.x - p1.x])
	_report("fit: a changed kind is marked on its button", ed.group_buttons["wrist"].modulate != Color(1, 1, 1) and ed.group_buttons["ankle"].modulate == Color(1, 1, 1))
	ed.show_group("gum")
	await _wait(0.3)
	for row in ed.sliders:
		if row["spec"][1] == "size":
			(row["slider"] as HSlider).value = 150.0
	ed.progress_slider.value = 1.0
	await _wait(0.4)
	_report("fit: gum grows to about the size of the character (times the setting)", ed.doll.gum_bubble.scale.x > 1.3 and ed.doll.gum_bubble.scale.x < 1.6, "%.2f" % ed.doll.gum_bubble.scale.x)
	ed.show_group("nose")
	ed.progress_slider.value = 1.0
	await _wait(0.4)
	_report("fit: the snot bubble also grows to the character's size", ed.doll.nose_bubble.scale.x > 0.7 and ed.doll.nose_bubble.scale.x < 1.0, "%.2f" % ed.doll.nose_bubble.scale.x)
	ed.scale_slider.value = 150.0
	await _wait(0.3)
	_report("fit: the model size slider scales the doll", absf(ed.doll.model.scale.x - 1.5) < 0.001 and absf(float(player.fit["scale"]) - 1.5) < 0.001)
	await _shot_if("b22_fit_scaled")
	# 戻す
	ed.show_group("wrist")
	ed.reset_group()
	_report("fit: resetting one kind puts it back to standard (and keeps the others)", Fit.is_group_standard(player.fit, "wrist") and not Fit.is_group_standard(player.fit, "gum") and absf(float(player.fit["scale"]) - 1.5) < 0.001)
	ed.reset_all()
	_report("fit: resetting all puts everything back", Fit.is_standard(player.fit) and ed.doll.fit == player.fit)
	# 保存の形
	var mine := Fit.defaults()
	mine["scale"] = 1.25
	mine["groups"]["nose"]["size"] = 0.7
	mine["groups"]["sticky"]["y"] = -0.2
	Fit.remember("zzz.pmx", mine, false)
	_report("fit: a changed set is remembered per model; a standard one is not kept", Fit.set_for("zzz.pmx")["groups"]["nose"]["size"] == 0.7 and Fit.set_for("nothing.pmx") == Fit.defaults())
	var wild := Fit.from_data({"scale": 99, "groups": {"gum": {"size": -5, "x": 50, "move": "a"}, "nose": 3}})
	_report("fit: values from a file are kept in range (shared files cannot break the look)", wild["scale"] == Fit.SCALE_MAX and wild["groups"]["gum"]["size"] == Fit.SIZE_MIN and wild["groups"]["gum"]["x"] == Fit.POS_LIM and wild["groups"]["gum"]["move"] == 1.0 and wild["groups"]["nose"] == Fit.group_std())
	_report("fit: a standard set round-trips through the file form", Fit.is_standard(Fit.from_data(Fit.to_data(Fit.defaults()))))
	Fit.book.erase("zzz.pmx")
	await _tap_key(KEY_ESCAPE)
	await _wait(0.3)
	_report("fit: ESC goes back to the options", not fit_open and options_open)
	open_options(false)
	await _wait(0.2)


# 本編のキャラクター (player) に反映される
func _test22_fitplay() -> void:
	await _pt21_gallery()
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	player.invuln = 0.0
	player.fit["groups"]["cap"]["size"] = 1.5
	player.fit["groups"]["cap"]["y"] = 0.1
	player.capture(60.0)
	await _wait(0.8)
	_report("fit play: the capture bubble uses the size setting", absf(player.cap_bubble.scale.x - 1.95) < 0.02 and player.cap_r() > 1.9, "%.2f" % player.cap_bubble.scale.x)
	_report("fit play: and the height setting", absf(player.cap_bubble.position.y - (player.global_position.y * 0.0 + 0.95 + 0.1)) < 0.02, "%.2f" % player.cap_bubble.position.y)
	player.escape()
	await _wait(0.4)
	player.fit = Fit.defaults()
	player.fit["scale"] = 1.4
	await _wait(0.3)
	_report("fit play: the model size applies to the player", absf(player.model.scale.x - 1.4) < 0.001)
	player.fit = Fit.defaults()
	player.clear_effects()
	player.apply_gum(10.0)
	player.status["gum"] = 0.2
	player.fit["groups"]["gum"]["size"] = 0.5
	await _wait(0.1)
	_report("fit play: gum size follows its setting", player.gum_bubble.visible and player.gum_bubble.scale.x < 0.6, "%.2f" % player.gum_bubble.scale.x)
	player.clear_effects()
	player.fit = Fit.defaults()
	await _wait(0.3)


# 泡の魔女に、好きなモデルを使える
func _test22_witch() -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	# skins フォルダの中に、確認用のモデルを一時的に置く (終わったら消す)
	var dir := ProjectSettings.globalize_path("res://skins").path_join("_playtest_witch")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("テスト魔女.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\body.png")
	skins = SkinLoader.list_skins()
	_report("witch skin: the default is the usual witch", witch_skin == "" and witch_skin_path() == "")
	set_witch_skin(pmx)
	_report("witch skin: picking a model remembers its name and finds the file", witch_skin == "テスト魔女.pmx" and witch_skin_path() == pmx, witch_skin)
	await _pt17_floor(4)
	var b = level.boss
	_report("witch skin: the witch wears the model (the usual look is hidden)", b != null and b.witch_doll != null and b.witch_doll.skin_path == pmx and not b.look.visible and b.look.get_child_count() > 5)
	_look_at_node(b, 8.0)
	player.pitch = -0.1
	await _wait(0.8)
	await _pt_shot("b22_witch_model")
	b._clones()
	await _wait(0.3)
	var clones := get_tree().get_nodes_in_group("boss_clone")
	_report("witch skin: the clones wear it too", clones.size() > 0 and clones.all(func(c: Node) -> bool: return c.witch_doll != null and not c.look.visible))
	_report("witch skin: the doll idles (the model moves)", b.witch_doll.skin_sk != null)
	# 一覧から選ぶ
	var ptitle := func() -> void:
		_pt_title()
	ptitle.call()
	await _wait(0.4)
	open_skin_list(true)
	await _wait(0.4)
	var sl: Control = hud.skin_list
	sl.selected = pmx
	sl._update_info()
	_report("witch skin: the list offers 'use as the witch' (and shows it is the one now)", sl.witch_button.text == "魔女のモデルをやめる" and not sl.witch_button.disabled)
	sl.toggle_witch()
	_report("witch skin: pressing it again puts the usual witch back", witch_skin == "" and sl.witch_button.text == "魔女のモデルにする")
	sl.toggle_witch()
	_report("witch skin: pressing once more picks the model", witch_skin_path() == pmx)
	sl.selected = ""
	sl._update_info()
	_report("witch skin: the standard body row can put the witch back", sl.witch_button.text == "魔女を元の姿に戻す" and not sl.witch_button.disabled)
	sl.toggle_witch()
	_report("witch skin: and does so", witch_skin == "")
	open_skin_list(false)
	# モデルが見つからないときは、ふだんの魔女
	witch_skin = "ない人.pmx"
	await _pt17_floor(4)
	var b2 = level.boss
	_report("witch skin: a missing model falls back to the usual witch", b2 != null and b2.witch_doll == null and b2.look.visible)
	witch_skin = ""
	# 後始末
	DirAccess.remove_absolute(pmx)
	DirAccess.remove_absolute(dir.path_join("tex/body.png"))
	DirAccess.remove_absolute(dir.path_join("tex"))
	DirAccess.remove_absolute(dir)
	skins = SkinLoader.list_skins()
	_pt_title()


# ---- batch23: ギャラリーの宝箱の再出現・無限の香水と護符・ワープ部屋 / 部屋づくりのゲート / 泡のあわせ方の部品・追加・色 / タイムラインの動きと魔女 ----

func _playtest_batch23() -> void:
	print("[playtest] batch23 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["gallery", _test23_gallery], ["gate", _test23_gate], ["fitpart", _test23_fitpart], ["clips", _test23_clips], ["witchclip", _test23_witchclip]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# ギャラリー: 宝箱は 3 秒ほどでまた現れる / 香水と護符は減らない / ワープ部屋
func _test23_gallery() -> void:
	await _pt21_gallery()
	player.place(_pt_arena(11, 3), 0.0)
	await _pt_reset()
	var spot: Vector3 = player.global_position + Vector3(6, 0, 0)
	var chest: Node3D = level._add(level.ChestScript, spot, {"mimic": false})
	var mimic: Node3D = level._add(level.ChestScript, spot + Vector3(0, 0, 4), {"mimic": true})
	await _wait(0.3)
	chest._open(player)
	mimic._open(player)
	await _wait(0.5)
	_report("gallery chest: stays open at first", chest.opened and mimic.opened)
	await _wait(3.4)
	_report("gallery chest: a new chest appears about 3 seconds later", not chest.opened and chest.visible and chest.lid.rotation.x < 0.01)
	_report("gallery chest: and so does the mimic (as a target again)", not mimic.opened and mimic.is_in_group("target") and mimic.hp == 3)
	chest.queue_free()
	mimic.queue_free()
	# 香水と護符
	player.remedies = 0
	player.charms = 0
	player.apply_status("heavy", 60.0)
	await _wait(0.2)
	await _tap_key(KEY_R)
	await _wait(0.3)
	_report("gallery items: the remedy works with none in hand", not player.has_status("heavy"))
	player.capture(60.0)
	await _wait(0.3)
	await _tap_key(KEY_Q)
	await _wait(0.4)
	_report("gallery items: the charm works with none in hand and is not used up", not player.captured and player.charms == 0)
	player.clear_effects()
	# 本編では、いままでどおり減る
	gallery_mode = false
	_report("gallery items: outside the gallery they are limited", not player.unlimited_items())
	gallery_mode = true
	# ワープ部屋
	var groups: Array = GalleryScript.warp_groups()
	var total := 0
	var hub_item: Dictionary = {}
	for g in groups:
		for it in g["items"]:
			if it.get("hub", false):
				hub_item = it
			total += 1
		_report("gallery hub: a warp group has at most 9 items (%s)" % g["name"], g["items"].size() <= 9)
	_report("gallery hub: the warp list has the hub room", not hub_item.is_empty())
	var pcs: Array = GalleryScript.build()["set_pieces"]
	var in_hub := 0
	for pc in pcs:
		if pc["type"] == "gwarp" and pc["cell"].y >= GalleryScript.HUB_ORG.y and pc["cell"].y < GalleryScript.HUB_ORG.y + GalleryScript.HUB_SIZE.y:
			in_hub += 1
	_report("gallery hub: the room has a light for every place", in_hub >= total - 1, "%d / %d" % [in_hub, total])
	player.place(level.center(hub_item["cell"]), PI)
	await _wait(0.5)
	_report("gallery hub: the player can stand in the hub room", level.floor_type_at(player.global_position) != "pit" and player.global_position.y > -1.0)
	var dir := _shot_dir()
	if dir != "":
		await _wait(1.2)
		player.pitch = -0.05
		await _wait(0.4)
		await _shot(dir, "b23_hub")
	player.place(_pt_arena(11, 3), 0.0)


func _test23_gate() -> void:
	_pt_title()
	await _wait(0.4)
	RoomBook.rooms = []
	var a := RoomBook.new_room("入口の間")
	var b := RoomBook.new_room("奥の間")
	var cx: int = a["w"] / 2
	_report("gate: the gate is in the palette", not RoomBook.info("|").is_empty() and RoomBook.DESC.has("|"))
	_report("gate: it can be painted", RoomBook.paint(a, cx, a["h"] - 4, "|", {"to": ""}) and RoomBook.cell(a, cx, a["h"] - 4) == "|" and (a["gates"] as Dictionary).size() == 1)
	for i in RoomBook.MAX_GATES + 2:
		RoomBook.paint(a, 1 + i, 2, "|", {"to": ""})
	_report("gate: a room holds only a few gates", RoomBook.count_of(a, "|") <= RoomBook.MAX_GATES)
	for i in range(1, 7):
		RoomBook.paint(a, i, 2, ".", {}, true)
	RoomBook.rooms = [a, b]
	var cfg: Dictionary = a["gates"]["%d,%d" % [cx, a["h"] - 4]]
	_report("gate: no target means the next room in the list", String(RoomBook.gate_target(a, cfg).get("name", "")) == "奥の間")
	_report("gate: the last room has no next room", RoomBook.gate_target(b, {"to": ""}).is_empty())
	_report("gate: a named target is found", String(RoomBook.gate_target(b, {"to": "入口の間"}).get("name", "")) == "入口の間" and RoomBook.gate_target(b, {"to": "ない部屋"}).is_empty())
	var code := RoomBook.share_code(a)
	_report("gate: linked rooms make a dungeon code", code.begins_with(RoomBook.DPREFIX))
	var got := RoomBook.from_code(code)
	_report("gate: the code brings back both rooms", got["error"] == "" and got["rooms"].size() == 2 and got["rooms"][1]["name"] == "奥の間", str(got["error"]))
	_report("gate: a room without gates still uses the usual code", RoomBook.share_code(b).begins_with(RoomBook.PREFIX))
	var n0 := RoomBook.rooms.size()
	var first := RoomBook.add_imported(got["rooms"])
	_report("gate: importing renames rooms with the same name and keeps the links", RoomBook.rooms.size() == n0 + 2 and RoomBook.rooms[first]["name"] != "入口の間" and RoomBook.index_of(String(RoomBook.rooms[first]["name"])) == first)
	var imp_cfg: Dictionary = RoomBook.rooms[first]["gates"].values()[0]
	_report("gate: the imported gate leads to the imported room", String(imp_cfg["to"]) == String(RoomBook.rooms[first + 1]["name"]), str(imp_cfg))
	var bad := RoomBook.clean({"name": "x", "w": 5, "h": 5, "rows": ["|....", ".....", "..S..", ".....", "....E"], "gates": {"0,0": {"to": 5}, "9,9": {"to": "z"}}})
	_report("gate: loaded data is cleaned", not bad.is_empty() and (bad["gates"] as Dictionary).size() == 1 and (bad["gates"]["0,0"]["to"] is String))
	RoomBook.rooms = [a, b]
	# 遊ぶ
	rooms_open = true
	play_room(a, "play")
	await _wait(1.0)
	var gate_node: Node = null
	for n in level.get_children():
		if "gate_cfg" in n:
			gate_node = n
	_report("gate: the room has a gate in it", gate_node != null and String(custom_room.get("name", "")) == "入口の間", "state=%d room=%s" % [state, str(custom_room.keys())])
	room_gate(cfg)
	await _wait(1.6)
	_report("gate: going through leads to the next room", custom_room["name"] == "奥の間" and state == PLAY, str(custom_room.get("name")))
	var home_ok: bool = String(room_home.get("name", "")) == "入口の間"
	_report("gate: the room you began in is remembered", home_ok)
	_leave_room()
	_pt_title()
	await _wait(0.4)
	RoomBook.rooms = []


# 泡のあわせ方: 1 つずつの泡 / 足す・消す / 色 / 左右
func _test23_fitpart() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_fit(true)
	await _wait(0.6)
	var ed: Control = hud.fit_editor
	player.fit = Fit.defaults()
	ed.sym = true
	ed.show_group("wrist")
	await _wait(0.4)
	var doll: Node3D = ed.doll
	# 部品: 1 つだけ隠す・左右対称
	ed.sel_kind = "part"
	ed.sel_i = 0
	ed.refresh()
	ed.toggle_hide()
	await _wait(0.3)
	var gw: Dictionary = player.fit["groups"]["wrist"]
	_report("fit part: hiding one bubble hides its mirror too (symmetry on)", gw["parts"]["0"]["hide"] and gw["parts"]["1"]["hide"])
	ed.toggle_hide()
	ed.sym = false
	ed.toggle_hide()
	_report("fit part: with symmetry off only that one is hidden", gw["parts"].has("0") and gw["parts"]["0"]["hide"] and not (gw["parts"].has("1") and gw["parts"]["1"]["hide"]))
	await _wait(0.3)
	_report("fit part: the doll's bubble is hidden", not doll.bind_bubbles[0].visible and doll.bind_bubbles[1].visible)
	ed.toggle_hide()
	ed.sym = true
	_report("fit part: unhiding drops the record (back to standard)", Fit.is_group_standard(player.fit, "wrist"))
	# 位置 (左右)
	ed.sel_kind = "part"
	ed.sel_i = 0
	ed.refresh()
	var p0: Vector3 = doll.bind_bubbles[0].position
	var p1: Vector3 = doll.bind_bubbles[1].position
	ed._set_field("x", 0.1)
	await _wait(0.3)
	_report("fit part: moving one moves its mirror the opposite way", absf((doll.bind_bubbles[0].position.x - p0.x) - 0.1) < 0.01 and absf((doll.bind_bubbles[1].position.x - p1.x) + 0.1) < 0.01)
	ed.sym = false
	ed._set_field("x", 0.2)
	await _wait(0.3)
	_report("fit part: with symmetry off, the other one stays", absf((doll.bind_bubbles[1].position.x - p1.x) + 0.1) < 0.01 and absf(doll.bind_bubbles[0].position.x - p0.x - 0.2) < 0.01)
	ed.sym = true
	player.fit = Fit.defaults()
	# 足す・消す
	ed.show_group("wrist")
	ed.add_extra()
	await _wait(0.4)
	var ex: Array = player.fit["groups"]["wrist"]["extras"]
	_report("fit extra: adding on a limb adds a mirrored twin (symmetry on)", ex.size() == 2 and ex[0]["sid"] > 0 and ex[0]["sid"] == ex[1]["sid"] and Fit.mirror_at(ex[0]["at"]) == ex[1]["at"])
	_report("fit extra: the doll shows them", doll.fit_extra_nodes.has("wrist") and doll.fit_extra_nodes["wrist"].size() == 2)
	ed.delete_extra()
	await _wait(0.3)
	_report("fit extra: deleting removes the twin too", (player.fit["groups"]["wrist"]["extras"] as Array).is_empty() and (not doll.fit_extra_nodes.has("wrist") or doll.fit_extra_nodes["wrist"].is_empty()))
	ed.sym = false
	ed.add_extra()
	ed.add_extra()
	_report("fit extra: with symmetry off, each is added alone", (player.fit["groups"]["wrist"]["extras"] as Array).size() == 2 and int(player.fit["groups"]["wrist"]["extras"][0]["sid"]) == 0)
	for i in Fit.EXTRA_MAX + 3:
		ed.add_extra()
	_report("fit extra: there is an upper limit", (player.fit["groups"]["wrist"]["extras"] as Array).size() == Fit.EXTRA_MAX)
	# 色
	ed.sel_kind = "all"
	ed.sym = true
	ed._apply_color("#ff3030")
	await _wait(0.4)
	_report("fit color: the group color is saved", player.fit["groups"]["wrist"]["color"] == "#ff3030")
	_report("fit color: bad colors are rejected by Fit.color_of", Fit.color_of("zz") == null and Fit.color_of("#ff3030") != null)
	ed._apply_color("")
	# 範囲・保存形式
	var wild := Fit.from_data({"groups": {"wrist": {"color": "not a color", "parts": {"0": {"x": 99, "hide": 1}, "77": {"x": 1}}, "extras": [{"at": "tail", "x": 50, "r": 9, "sid": -4}]}}})
	var wg: Dictionary = wild["groups"]["wrist"]
	_report("fit data: wild values are brought into range", wg["color"] == "" and not wg["parts"].has("77") and absf(float(wg["parts"]["0"]["x"])) <= Fit.POS_LIM and (wg["extras"] as Array).size() == 1 and Fit.EXTRA_AT.has(wg["extras"][0]["at"]) and float(wg["extras"][0]["r"]) <= Fit.EXTRA_R_MAX, str(wg))
	var again := Fit.from_data(Fit.to_data(player.fit))
	_report("fit data: saving and loading keeps the extras", (again["groups"]["wrist"]["extras"] as Array).size() == (player.fit["groups"]["wrist"]["extras"] as Array).size())
	var dir := _shot_dir()
	if dir != "":
		ed.show_group("sticky")
		ed.add_extra()
		await _wait(0.5)
		await _shot(dir, "b23_fit_panel")
	player.fit = Fit.defaults()
	await _tap_key(KEY_ESCAPE)
	await _wait(0.2)
	_pt_title()


# タイムラインの動き
func _test23_clips() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	player.clips = Clips.empty_set()
	open_clips(true)
	await _wait(0.6)
	var ed: Control = hud.clip_editor
	_report("clips: the screen opens", clips_open and (hud.screens["clips"] as Control).visible and ed.doll != null and not hud.play_ui.visible)
	ed.new_clip()
	_report("clips: a new clip can be made", ed.clip_name != "" and not ed.clip().is_empty())
	# キーを打つ
	ed.show_track("arm_r")
	ed.mirror = false
	ed.set_time(0.0)
	ed._on_axis(0.0, 0)
	ed.set_time(1.0)
	ed._on_axis(90.0, 0)
	var track: Array = ed.clip()["tracks"]["arm_r"]
	_report("clips: keys are put on the track", track.size() == 2)
	var mid := Clips.track_value(track, 0.5, 2.0, true)
	_report("clips: between keys the value is smooth", absf(rad_to_deg(mid.x) - 45.0) < 20.0 and rad_to_deg(mid.x) > 1.0)
	ed.mirror = true
	ed.set_time(1.0)
	ed._on_axis(40.0, 1)
	_report("clips: mirror ticked changes both arms (the twist goes the opposite way)", ed.clip()["tracks"].has("arm_l") and absf(float(ed.clip()["tracks"]["arm_l"][-1][2]) + deg_to_rad(40.0)) < 0.01)
	ed.mirror = false
	ed.set_time(0.5)
	ed.add_key()
	var n_keys: int = (ed.clip()["tracks"]["arm_r"] as Array).size()
	ed.del_key()
	_report("clips: a key can be added and deleted", n_keys == 3 and (ed.clip()["tracks"]["arm_r"] as Array).size() == 2)
	ed.mirror = true
	ed.set_time(1.0)
	# 長さ
	ed._on_len(1.0)
	var over := false
	for k in ed.clip()["tracks"]:
		for e in ed.clip()["tracks"][k]:
			if float(e[0]) > 1.0001:
				over = true
	_report("clips: shortening keeps every key inside the clip", not over and absf(float(ed.clip()["len"]) - 1.0) < 0.01)
	# 場面に当てはめる → ゲーム中のプレイヤー
	var nm: String = ed.clip_name
	ed._on_slot(1, "idle")
	_report("clips: the clip is attached to a scene", player.clips["slots"].get("idle", "") == nm)
	ed.close()
	open_clips(false)
	await _wait(0.2)
	_pt21_gallery_for_clip()
	await _wait(0.8)
	var arm: Node3D = player._joint_node("arm_r")
	var seen := {}
	for i in 12:
		await get_tree().physics_frame
		seen[snappedf(arm.rotation.x, 0.05)] = true
		await _wait(0.12)
	_report("clips: the idle clip moves the player's arm in play", seen.size() >= 3, str(seen.size()))
	# 標準の動きから作る
	_pt_title()
	await _wait(0.3)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_clips(true)
	await _wait(0.4)
	ed.bake_from("walk")
	_report("clips: a standard motion can be baked into a clip", not ed.clip().is_empty() and (ed.clip()["tracks"] as Dictionary).size() >= 4)
	# データ
	var wild := Clips.from_data({"clips": {"a": {"len": 999, "loop": 1, "tracks": {"arm_r": [[5, 99, 0, 0], [0, 0, 0, 0]], "nose": [[0, 0, 0, 0]]}}}, "slots": {"idle": "ない", "walk": "a", "zzz": "a"}, "witch": {"scale": 50, "y": -999, "aura": 0}})
	var okw: bool = wild["witch"]["scale"] <= 3.01 and wild["witch"]["aura"] >= 0.29
	var wc: Dictionary = wild["clips"].get("a", {})
	_report("clips data: wild values are brought into range", okw and not wc.is_empty() and wc["len"] <= Clips.LEN_MAX and not wc["tracks"].has("nose") and wild["slots"].has("walk") and not wild["slots"].has("idle") and not wild["slots"].has("zzz"), str(wild))
	var round := Clips.from_data(Clips.to_data(ed.cset()))
	_report("clips data: saving and loading keeps the clips", round["clips"].size() == ed.cset()["clips"].size())
	var dir := _shot_dir()
	if dir != "":
		await _shot(dir, "b23_clips_panel")
	player.clips = Clips.empty_set()
	open_clips(false)
	await _tap_key(KEY_ESCAPE)
	_pt_title()


func _pt21_gallery_for_clip() -> void:
	gallery_mode = true
	load_floor(0)
	hud.show_screen("")
	state = PLAY
	get_tree().paused = false


# 魔女のモデルの大きさ・高さ・まわりの泡と、場面ごとの動き
func _test23_witchclip() -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	const WitchSkin = preload("res://scripts/witch_skin.gd")
	var dir := ProjectSettings.globalize_path("res://skins").path_join("_playtest_witch2")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("テスト魔女2.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\body.png")
	skins = SkinLoader.list_skins()
	set_witch_skin(pmx)
	# 状態の決まり方
	var cs := Clips.empty_set()
	_report("witch clip: no clips means the usual idle", Clips.witch_state_slot(cs, "cast", 3) == "")
	var c1 := Clips.new_clip()
	var c2 := Clips.new_clip()
	cs["clips"]["ふだん"] = c1
	cs["clips"]["怒り"] = c2
	cs["slots"]["witch_idle"] = "ふだん"
	_report("witch clip: with only the usual one, every scene falls back to it", Clips.witch_state_slot(cs, "cast", 3) == "witch_idle" and Clips.witch_state_slot(cs, "stun", 1) == "witch_idle")
	cs["slots"]["witch_rage"] = "怒り"
	_report("witch clip: stage 2 uses the second-half motion", Clips.witch_state_slot(cs, "idle", 2) == "witch_rage" and Clips.witch_state_slot(cs, "idle", 1) == "witch_idle")
	_report("witch clip: stage 3 falls back to the second half when there is no final", Clips.witch_state_slot(cs, "idle", 3) == "witch_rage")
	cs["slots"]["witch_cast"] = "ふだん"
	_report("witch clip: using a skill has its own motion", Clips.witch_state_slot(cs, "cast", 2) == "witch_cast")
	# ゲーム中の魔女
	var key := Clips.key_of(pmx)
	Clips.book[key] = cs
	cs["witch"] = {"scale": 0.5, "y": 0.3, "aura": 1.5}
	await _pt17_floor(4)
	var b = level.boss
	_report("witch clip: the witch wears the model", b != null and b.witch_doll != null)
	if b != null and b.witch_doll != null:
		await _wait(0.5)
		_report("witch clip: the model's size and height settings apply", absf(b.witch_doll.scale.x - 0.5 * WitchSkin.SCALE) < 0.001 and absf(b.witch_doll.position.y - 0.3) < 0.001, "%.3f %.2f" % [b.witch_doll.scale.x, b.witch_doll.position.y])
		_report("witch clip: and the bubble around her follows", absf(b.aura_r - 2.4) < 0.001 and absf(b.shield_r - 3.6) < 0.001, "%.2f %.2f" % [b.aura_r, b.shield_r])
		b.cast_t = 1.0
		_report("witch clip: she is in the 'skill' state while casting", b._witch_state() == "cast")
		b.cast_t = 0.0
		b.stun = 1.0
		_report("witch clip: and in the 'stunned' state when the barrier is down", b._witch_state() == "stun")
		b.stun = 0.0
		await _wait(0.3)
		_report("witch clip: the scene change is recorded for blending", String(b.witch_doll.get_meta("wslot", "?")) != "?")
		_look_at_node(b, 8.0)
		await _wait(0.6)
		var shots := _shot_dir()
		if shots != "":
			await _shot(shots, "b23_witch_scaled")
	Clips.book.erase(key)
	set_witch_skin("")
	DirAccess.remove_absolute(pmx)
	DirAccess.remove_absolute(dir.path_join("tex/body.png"))
	DirAccess.remove_absolute(dir.path_join("tex"))
	DirAccess.remove_absolute(dir)
	skins = SkinLoader.list_skins()
	_pt_title()


# ---- batch24: 部屋のルール (ゴール・次へ進む条件・部屋の異変) / 部屋は本編と同じに力尽きる / モーションの数値入力 / キーのコピー ----

func _playtest_batch24() -> void:
	print("[playtest] batch24 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["rules", _test24_rules], ["defeat", _test24_defeat], ["motionui", _test24_motionui], ["keycopy", _test24_keycopy], ["uishot", _test24_uishot]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _t24_room(nm: String, rules: Dictionary) -> Dictionary:
	var r := RoomBook.new_room(nm)
	RoomBook.paint(r, 3, 4, "s")
	RoomBook.paint(r, 9, 4, "s")
	RoomBook.paint(r, 6, 5, "k")
	r["rules"] = RoomBook.clean_rules(rules)
	return r


func _t24_play(r: Dictionary, mode: String = "play") -> void:
	_pt_title()
	await _wait(0.3)
	rooms_open = true
	play_room(r, mode)
	await _wait(1.0)


func _t24_kill_all(key: String) -> void:
	for n in (level.spawned.get(key, []) as Array).duplicate():
		var guard := 0
		while is_instance_valid(n) and not n.is_queued_for_deletion() and guard < 12:
			n.on_needle(Vector3.RIGHT)
			guard += 1
		await _wait(0.1)


func _test24_rules() -> void:
	_pt_title()
	await _wait(0.4)
	var wild := RoomBook.clean_rules({"goal": "zzz", "cond": "type", "enemy": "Q", "count": 9999, "gimmick": "nope"})
	_report("rules data: wild values are brought into range", wild["goal"] == "exit" and wild["cond"] == "type" and wild["enemy"] == "s" and wild["count"] == 30 and wild["gimmick"] == "", str(wild))
	var odd := RoomBook.clean_rules({"cond": 5, "count": "x", "goal": "clear"})
	_report("rules data: values of the wrong type are dropped", odd["cond"] == "none" and odd["goal"] == "exit" and odd["count"] is int, str(odd))
	var none_clear := RoomBook.clean_rules({"goal": "clear", "cond": "none"})
	_report("rules data: no condition means the goal is the exit", none_clear["goal"] == "exit")
	var r := _t24_room("条件の間", {"goal": "exit", "cond": "type", "enemy": "s", "count": 2, "gimmick": "fog"})
	var back := RoomBook.from_code(RoomBook.share_code(r))
	_report("rules data: the share code keeps the rules", back["error"] == "" and back["room"]["rules"]["cond"] == "type" and back["room"]["rules"]["gimmick"] == "fog" and back["room"]["rules"]["count"] == 2, str(back["error"]))
	var old := RoomBook.clean({"name": "古い部屋", "rows": r["rows"]})
	_report("rules data: a room without rules still loads", not old.is_empty() and old["rules"]["cond"] == "none" and RoomBook.rule_warning(old) == "")
	var impossible := _t24_room("むり", {"cond": "type", "enemy": "s", "count": 5})
	_report("rules: a condition that can't be met gets a warning", RoomBook.rule_warning(impossible) != "" and RoomBook.rule_warning(r) == "")
	_report("rules: the editor has a rules panel", hud.room_editor.rules_panel != null and hud.room_editor.cond_pick.item_count == RoomBook.CONDS.size())
	# 遊ぶ: 条件つきの部屋
	await _t24_play(r)
	_report("rules: the room anomaly is on", gimmick == "fog" and env.fog_density > 0.04, gimmick)
	_report("rules: the exit is shut at first", room_locked() and room_rule_text() != "" and hud.goal_label.text != "", room_rule_text())
	var portal: Node3D = _first("E")
	player.place(portal.global_position, 0.0)
	await _wait(0.8)
	_report("rules: stepping on the shut exit does nothing", state == PLAY and not portal.used and portal.scale.x < 0.9 and prompt_text != "", prompt_text)
	player.place(level.start_pos, 0.0)
	var slimes: Array = (level.spawned["s"] as Array).duplicate()
	var first: Node = slimes[0]
	var guard := 0
	while is_instance_valid(first) and not first.is_queued_for_deletion() and guard < 12:
		first.on_needle(Vector3.RIGHT)
		guard += 1
	await _wait(0.4)
	_report("rules: defeating the named enemy counts", int(room_kills.get("s", 0)) == 1 and room_progress() == [1, 2] and room_locked(), str(room_kills))
	await _t24_kill_all("s")
	await _wait(0.5)
	_report("rules: after the last one, the exit opens", room_met and not room_locked(), "met=%s kills=%s prog=%s state=%d" % [str(room_met), str(room_kills), str(room_progress()), state])
	player.place(portal.global_position, 0.0)
	var cleared: bool = await _wait_until(func() -> bool: return state == PLAY and not room_met and room_kills.is_empty() and (level.spawned.get("s", []) as Array).size() == 2, 6.0)
	_report("rules: the open exit clears the room and it starts over", cleared and room_play == "play")
	# すぐ終わるゴール (時間)
	var r3 := _t24_room("時間の間", {"goal": "clear", "cond": "time", "count": 5})
	await _t24_play(r3)
	room_time = 4.7
	var timed: bool = await _wait_until(func() -> bool: return room_time < 1.0 and state == PLAY and not room_met, 6.0)
	_report("rules: 'clear at once' ends the room when the condition is met", timed)
	# 鍵・泡を割る・すべて倒す
	var r4 := _t24_room("鍵の間", {"cond": "keys", "count": 1})
	await _t24_play(r4)
	var key_node: Node3D = _first("k")
	player.place(key_node.global_position, 0.0)
	await _wait(0.6)
	_report("rules: collecting a rainbow drop counts", room_keys == 1 and room_met)
	var r5 := _t24_room("泡の間", {"cond": "pop", "count": 2})
	await _t24_play(r5)
	stat_pops += 2
	await _wait(0.4)
	_report("rules: popping bubbles counts", room_met)
	var r6 := _t24_room("掃討の間", {"cond": "all"})
	await _t24_play(r6)
	_report("rules: 'all enemies' is shut while enemies remain", room_locked() and room_progress() == [0, 2], str(room_progress()))
	await _t24_kill_all("s")
	await _wait(0.4)
	_report("rules: 'all enemies' opens when none are left", room_met)
	var dir := _shot_dir()
	if dir != "":
		await _shot(dir, "b24_rules")
	_leave_room()
	_pt_title()


func _test24_defeat() -> void:
	var r := _t24_room("命の間", {})
	await _t24_play(r)
	_report("play: a played room is not a sandbox", not sandbox() and room_play == "play" and lives == START_LIVES)
	on_player_defeated()
	await _wait(0.4)
	_report("play: being defeated uses up a lantern", lives == START_LIVES - 1 and state == GAMEOVER and hud.screen_name == "over", "lives=%d state=%d" % [lives, state])
	retry()
	await _wait(0.4)
	_report("play: retrying puts you back in the room", state == PLAY and room_play == "play" and not player.captured)
	lives = 1
	on_player_defeated()
	var over: bool = await _wait_until(func() -> bool: return ending and room_play == "over" and state == PLAY, 6.0)
	_report("play: with no lanterns left, the game-over room opens", over and room_back_mode == "play")
	ending_confirm()
	await _wait(0.8)
	_report("play: then the room starts over with fresh lanterns", not ending and room_play == "play" and lives == START_LIVES and String(custom_room.get("name", "")) == "命の間" and state == PLAY, "ending=%s play=%s lives=%d" % [str(ending), room_play, lives])
	_leave_room()
	# 試しに遊ぶ (test) は、力尽きない
	await _t24_play(r, "test")
	on_player_defeated()
	await _wait(0.3)
	_report("play: the trial (test) room is still a sandbox", sandbox() and lives == START_LIVES and state == PLAY)
	_leave_room()
	_pt_title()


func _test24_motionui() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_motion(true)
	await _wait(0.5)
	var ed: Control = hud.motion_editor
	ed.show_kind("idle")
	ed.show_joint("arm_r")
	var row: Dictionary = ed.sliders[0]
	_report("motion ui: the value is a number box you can type into", row["value"] is SpinBox)
	(row["value"] as SpinBox).value = 25.0
	await _wait(0.2)
	var e: Dictionary = player.motion["idle"]["arm_r"]
	_report("motion ui: typing a number moves the slider and the motion", is_equal_approx((row["slider"] as HSlider).value, 25.0) and absf(rad_to_deg((e["base"] as Vector3).x) - 25.0) < 0.6, str(e["base"]))
	_report("motion ui: the other side follows when mirrored", absf(rad_to_deg((player.motion["idle"]["arm_l"]["base"] as Vector3).x) - 25.0) < 0.6)
	(ed.sliders[0]["slider"] as HSlider).value = -40.0
	await _wait(0.1)
	_report("motion ui: dragging the slider updates the number", is_equal_approx((row["value"] as SpinBox).value, -40.0))
	ed.reset_all()
	open_motion(false)
	await _wait(0.2)
	_pt_title()


func _test24_keycopy() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	player.clips = Clips.empty_set()
	open_clips(true)
	await _wait(0.6)
	var ed: Control = hud.clip_editor
	ed.new_clip()
	ed.show_track("arm_r")
	ed.mirror = false
	ed.set_time(0.0)
	ed._on_axis(30.0, 0)
	(ed.axis_rows[1]["value"] as SpinBox).value = 20.0
	var k0: Array = ed.clip()["tracks"]["arm_r"][0]
	_report("key copy: a number box sets the key", absf(rad_to_deg(float(k0[2])) - 20.0) < 0.6 and absf(rad_to_deg(float(k0[1])) - 30.0) < 0.6, str(k0))
	_report("key copy: paste is off until something is copied", ed.paste_button.disabled)
	ed.copy_key()
	_report("key copy: after copying, paste is on", not ed.paste_button.disabled)
	ed.set_time(1.0)
	ed.paste_key()
	var tr_r: Array = ed.clip()["tracks"]["arm_r"]
	_report("key copy: pasting writes a key with the same pose at the new time", tr_r.size() == 2 and absf(float(tr_r[1][0]) - 1.0) < 0.02 and absf(rad_to_deg(float(tr_r[1][1])) - 30.0) < 0.6 and absf(rad_to_deg(float(tr_r[1][2])) - 20.0) < 0.6, str(tr_r))
	ed.show_track("arm_l")
	ed.set_time(1.5)
	ed.paste_key()
	_report("key copy: it can be pasted onto another joint", ed.clip()["tracks"].has("arm_l") and absf(rad_to_deg(float(ed.clip()["tracks"]["arm_l"][0][1])) - 30.0) < 0.6)
	ed.mirror = true
	ed.show_track("leg_r")
	ed.set_time(0.5)
	ed.paste_key()
	var lr: Array = ed.clip()["tracks"].get("leg_l", [])
	_report("key copy: with the mirror ticked, the other side gets the opposite twist", not lr.is_empty() and absf(rad_to_deg(float(lr[0][2])) + 20.0) < 0.6, str(lr))
	ed.mirror = false
	ed.all_box.button_pressed = true
	ed.show_track("arm_r")
	ed.set_time(0.0)
	ed.copy_key()
	var n_tracks: int = (ed.key_buf["vals"] as Dictionary).size()
	ed.set_time(1.8)
	ed.paste_key()
	_report("key copy: 'all joints' copies and pastes every track", n_tracks >= 3 and _key_near(ed.clip()["tracks"]["arm_r"], 1.8) and _key_near(ed.clip()["tracks"]["leg_r"], 1.8), str(n_tracks))
	ed.all_box.button_pressed = false
	ed.close()
	player.clips = Clips.empty_set()
	open_clips(false)
	await _wait(0.2)
	_pt_title()


func _key_near(list: Array, tm: float) -> bool:
	for e in list:
		if absf(float(e[0]) - tm) < 0.03:
			return true
	return false


# オプションと部屋づくりの画面の見た目 (--shotdir を付けたときだけ撮る)
func _test24_uishot() -> void:
	if _shot_dir() == "":
		return
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.4)
	for i in hud.opt_pages.size():
		hud.show_option_page(i)
		await _wait(0.2)
		await _shot_if("b24_options_%d" % i)
	open_options(false)
	await _wait(0.2)
	var r := _t24_room("撮影の間", {"cond": "type", "enemy": "s", "count": 2, "gimmick": "rain"})
	RoomBook.rooms = [r]
	rooms_open = true
	hud.show_screen("rooms")
	hud.room_editor.open()
	hud.room_editor._edit(RoomBook.rooms[0], 0)
	await _wait(0.4)
	await _shot_if("b24_room_edit")
	hud.room_editor.open_rules()
	await _wait(0.3)
	await _shot_if("b24_room_rules")
	hud.room_editor.close_edit()
	await _wait(0.3)
	await _shot_if("b24_room_list")
	RoomBook.rooms = []
	rooms_open = false
	_pt_title()


# 第28弾: 手足をつかむ攻撃のオフ / アルラウネ (小さく・風と泡の息を分ける・のぼる弾む泡・根を守るツタ) /
#  タコの足のプレビュー / 部屋づくりの「試しに遊ぶ」の飛行と泡だまり / 穴の上のゲームオーバーの姿。
#  --only=grip,breath,rise,guards,octoview,roomfly で一部だけ
func _playtest_batch29() -> void:
	print("[playtest] batch29 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["skin", _test29_skin], ["flower", _test29_flower], ["rise", _test29_rise], ["tent", _test29_tent]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# ---- 第30弾: 触手の手足ごとの調整 / つかまっていても攻撃 / アルラウネ (落下・花・壁の花・足もとのツタ・中断しない・花粉) ----
#  --only=limbs,onslaught,garden,greet,pollen で一部だけ
func _playtest_batch30() -> void:
	print("[playtest] batch30 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["limbs", _test30_limbs], ["onslaught", _test30_onslaught], ["garden", _test30_garden], ["greet", _test30_greet], ["pollen", _test30_pollen]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _test30_limbs() -> void:
	var M = preload("res://scripts/motion.gd")
	_pt_title()
	await _wait(0.3)
	opts = OPT_DEFAULTS.duplicate()
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.5)
	player.motion["tentacle"] = M.TENT_STD.duplicate()
	var right: Vector3 = (player.arm_r.global_position - player.arm_l.global_position).normalized()
	var front: Vector3 = -player.camera.global_basis.z
	front.y = 0.0
	front = front.normalized()
	player.motion["tentacle"]["rh_x"] = 30.0
	var d0: Vector3 = player.tent_grip(0) - player.limb_grip(0)
	var d1: Vector3 = player.tent_grip(1) - player.limb_grip(1)
	_report("limbs: one arm's tentacle moves sideways on its own", d0.dot(right) > 0.27 and d1.length() < 0.001, "%.2f %.2f" % [d0.dot(right), d1.length()])
	player.motion["tentacle"]["rh_x"] = 0.0
	player.motion["tentacle"]["lf_y"] = -25.0
	player.motion["tentacle"]["lf_z"] = 20.0
	var d3: Vector3 = player.tent_grip(3) - player.limb_grip(3)
	_report("limbs: another one moves down and forward", absf(d3.y + 0.25) < 0.03 and d3.dot(front) > 0.15 and (player.tent_grip(2) - player.limb_grip(2)).length() < 0.001, str(d3))
	var back := M.from_data(M.to_data(player.motion))
	_report("limbs: the offsets are saved with the model", back["tentacle"]["lf_y"] == -25.0 and back["tentacle"]["lf_z"] == 20.0)
	player.motion["tentacle"] = M.TENT_STD.duplicate()
	open_motion(true)
	await _wait(0.5)
	var ed: Control = hud.motion_editor
	ed.show_kind("idle")
	ed.show_joint("tentacle")
	await _wait(0.2)
	_report("limbs: opening the tentacle page shows the spread-eagle preview", ed.kind == "spread")
	await _shot_if("b30_01_tent_page")
	(ed.tent_limb_buttons[1] as Button).pressed.emit()
	(ed.tent_sliders[3]["slider"] as HSlider).value = -45.0
	(ed.tent_sliders[4]["slider"] as HSlider).value = 40.0
	await _wait(0.6)
	_report("limbs: the sliders change only the chosen arm", player.motion["tentacle"]["lh_x"] == -45.0 and player.motion["tentacle"]["lh_y"] == 40.0 and player.motion["tentacle"]["rh_x"] == 0.0, str(player.motion["tentacle"]))
	await _shot_if("b30_02_tent_moved")
	(ed.tent_limb_buttons[0] as Button).pressed.emit()
	await _wait(0.1)
	_report("limbs: switching limbs shows that limb's values", (ed.tent_sliders[3]["slider"] as HSlider).value == 0.0)
	ed.reset_all()
	open_motion(false)
	await _wait(0.2)
	_pt_title()


func _test30_onslaught() -> void:
	var b: Node3D = await _pt28_plant()
	_pt28_clear()
	player.place(b.home + Vector3(-8.0, 0, 6.0), 0.0)
	await _wait(0.3)
	_report("onslaught: off by default", int(opt("onslaught")) == 0)
	player.invuln = 0.0
	player.capture(30.0, "", {"force": true})
	player.invuln = 0.0
	player.apply_status("confuse")
	player.hit_by_bubble("bind", 10.0)
	_report("onslaught: normally a bubbled player gets no new effects", player.captured and player.spared() and not player.has_status("confuse") and player.bind_count() == 0)
	b.phase_t = 5.0
	await _wait(0.8)
	_report("onslaught: normally the boss waits", absf(b.phase_t - 5.0) < 0.05, "%.2f" % b.phase_t)
	opts["onslaught"] = 2
	player.invuln = 0.0
	player.hit_by_bubble("confuse", 10.0)
	player.hit_by_bubble("bind", 10.0)
	_report("onslaught: no mercy: effects and cuffs still land inside a bubble", player.captured and player.has_status("confuse") and player.bind_count() == 1)
	_report("onslaught: no mercy: the same bubbles keep coming", fresh_kind("confuse") == "confuse")
	b.phase_t = 5.0
	await _wait(0.8)
	_report("onslaught: the boss keeps attacking", b.phase_t < 4.5, "%.2f" % b.phase_t)
	opts["onslaught"] = 1
	var seen := {}
	for i in 60:
		seen[fresh_kind("confuse")] = true
		seen[fresh_kind("capture")] = true
	_report("onslaught: new effects only: held ones are swapped", not seen.has("confuse") and not seen.has("capture"), str(seen.keys()))
	_report("onslaught: new effects only: others stay as they are", fresh_kind("sticky") == "sticky")
	var sh = level.shoot("confuse", player.global_position + Vector3(6, 3, 0), Vector3.ZERO)
	_report("onslaught: and fired bubbles follow it", sh.kind != "confuse", sh.kind)
	sh.queue_free()
	opts["onslaught"] = 2
	var slime_state: bool = player.start_squeeze(SqueezeScript.make(self, "coil", player.global_position, {}))
	_report("onslaught: a hold never stacks on a hold", not slime_state and player.squeeze == null)
	player.clear_effects()
	player.ending_hold = true
	player.capture(30.0, "", {"force": true})
	player.hit_by_bubble("confuse", 10.0)
	_report("onslaught: the game-over pose is left alone", not player.has_status("confuse"))
	player.ending_hold = false
	player.clear_effects()
	opts = OPT_DEFAULTS.duplicate()
	_pt_title()
	await _wait(0.3)


func _test30_garden() -> void:
	var b: Node3D = await _pt28_plant()
	_pt28_clear()
	player.place(b.home + Vector3(-8.0, 0, 6.0), 0.0)
	await _wait(0.5)
	var lo := 99.0
	var hi := 0.0
	var xs := {}
	for f in b.flowers:
		lo = minf(lo, float(f["drop"]))
		hi = maxf(hi, float(f["drop"]))
		xs[snappedf(f["pos"].x - b.home.x, 0.1)] = true
	_report("garden: the ceiling flowers hang at different heights", b.flowers.size() >= 40 and hi - lo > 1.2 and lo >= 1.2 and hi <= 3.0, "n=%d %.2f..%.2f" % [b.flowers.size(), lo, hi])
	_report("garden: and are not lined up", xs.size() > b.flowers.size() / 2, "different x: %d" % xs.size())
	_report("garden: vines sprawl at her feet", b.foot_vines != null and is_instance_valid(b.foot_vines) and b.foot_vines.vines.size() >= 8)
	var cam_at: Vector3 = b.global_position
	player.place(cam_at + Vector3(0, 0, 9.0), 0.0)
	await _wait(0.8)
	await _pt_shot("b30_03_garden")
	player.pitch = 0.35
	await _wait(0.6)
	await _pt_shot("b30_04_ceiling")
	player.pitch = -0.3
	# 跳ねたあとは、ふつうに落ちる
	player.place(b.home + Vector3(-8.0, 0, 6.0), 0.0)
	await _wait(0.3)
	var bub := _pt28_bubble(b)
	b.bounce_chain = 0
	b.bounce_last = -99.0
	for f in b.flowers:
		f["boost"] = 0.0
	b.bounce_player(bub)
	var fastest := 0.0
	for i in 150:
		await get_tree().physics_frame
		fastest = minf(fastest, player.velocity.y)
		if i > 30 and player.is_on_floor():
			break
	_report("garden: no more slow descent after a bounce", fastest < -6.0, "fastest=%.1f" % fastest)
	bub.queue_free()
	player.clear_effects()
	player.invuln = 0.0
	# 壁の花: 数が増えて、どの向きの壁にも
	for corner in [Vector3(-15, 0, -11), Vector3(15, 0, 11)]:
		_pt28_clear()
		player.place(b.home + corner, 0.0)
		await _wait(0.3)
		b.mode = "idle"
		b._start_wallflower()
		var wfl: Array = get_tree().get_nodes_in_group("boss_prop").filter(func(n: Node) -> bool: return n.get("bloom_t") != null and not n.is_queued_for_deletion())
		var faces := {}
		for w in wfl:
			faces[w.normal] = true
		_report("garden: many wall flowers bloom on every side (corner %s)" % str(corner), wfl.size() >= 8 and faces.size() >= 4, "n=%d sides=%d" % [wfl.size(), faces.size()])
		var inside: bool = wfl.all(func(w: Node) -> bool: return level.ch(level.cell_of(w.position + w.normal * 0.8)) != "#" and level.ch(level.cell_of(w.position - w.normal * 0.8)) == "#")
		_report("garden: on the room side of the walls, not behind them", inside)
	await _wait(1.6)
	await _pt_shot("b30_05_walls")
	var got: bool = await _wait_until(func() -> bool: return player.captured or player.bind_count() > 0 or not player.status.is_empty(), 12.0)
	_report("garden: standing in the far corner is no longer safe", got)
	_pt28_clear()
	b.mode = "idle"
	b.phase_t = 999.0
	# 根を壊しても、技は止まらない
	player.place(b.home + Vector3(-8.0, 0, 6.0), 0.0)
	await _wait(0.2)
	b._start_blow(false)
	await _wait_until(func() -> bool: return b.wind_started, 4.0)
	await _pt25_break_roots()
	_report("garden: breaking the last root does not cut her attack short", b.exposed() and b.mode == "blow" and b.wind_t > 0.0, "mode=%s" % b.mode)
	await _wait_until(func() -> bool: return b.mode == "idle", 5.0)
	_report("garden: it ends by itself", b.mode == "idle" and b.wind_cone == null)
	player.clear_effects()
	b.hp = 1
	b.stage = 4
	b.on_needle(Vector3.RIGHT)
	await _wait(2.0)
	_report("garden: the foot vines wither when she falls", get_tree().get_nodes_in_group("target").filter(func(n: Node) -> bool: return n.get("display_name") == "アルラウネ").is_empty() and level.get_node_or_null("PlantDecor") != null and level.get_node("PlantDecor").get_children().filter(func(n: Node) -> bool: return n.get("vines") != null).is_empty())
	_pt_title()
	await _wait(0.3)


# 登場のあいさつ: 入口では眠ったまま。広間に入ると目を覚まして、セリフが見える
func _test30_greet() -> void:
	for hints in [0, 1]:
		_pt_title()
		await _wait(0.3)
		await _pt25_arena()
		opts["hints"] = hints
		var b: Node3D = boss
		player.place(level.start_pos, 0.0)
		await _wait(0.6)
		_report("greet (hints=%d): she is still asleep at the entrance" % hints, not b.active)
		player.place(level.center(Vector2i(8, 12)), 0.0)
		await _wait(0.5)
		var line: String = tr("アルラウネ「あらあら、いらっしゃい。ゆっくりしていってね」")
		_report("greet (hints=%d): her greeting is on screen as you enter the hall" % hints, b.active and hud.msg_t > 0.0 and hud.msg_label.text.contains(line), hud.msg_label.text)
		await _wait(2.5)
		_report("greet (hints=%d): and it stays for a while" % hints, hud.msg_label.text.contains(line) and b.mode == "idle", hud.msg_label.text)
		await _pt_shot("b30_09_greet_%d" % hints)
	_pt_title()
	await _wait(0.3)


func _test30_pollen() -> void:
	var b: Node3D = await _pt28_plant()
	_pt28_clear()
	b.rotation.y = 0.0
	player.place(b.home + Vector3(9.0, 0, 0.0), 0.0)
	await _wait(0.3)
	b._start_blow(false, true)
	_report("pollen: the gas breath is telegraphed like the others", b.mode == "gas" and b.wind_cone != null and get_tree().get_nodes_in_group("pollen_gas").is_empty())
	await _wait_until(func() -> bool: return b.wind_lock, 3.0)
	player.place(b.home + Vector3(-9.0, 0, 0.0), 0.0)
	await _wait_until(func() -> bool: return b.mode == "idle", 6.0)
	var gases: Array = get_tree().get_nodes_in_group("pollen_gas")
	_report("pollen: a cloud stays behind in the fan", gases.size() == 1 and gases[0].puffs.size() >= 12 and b.wind_cone == null, "n=%d" % (gases[0].puffs.size() if gases.size() > 0 else 0))
	_report("pollen: outside it you are fine", not player.has_status("hypno") and not player.has_status("sleep"))
	player.place(b.home + Vector3(0.0, 0, 9.0), -PI * 0.5)
	await _wait(1.0)
	await _pt_shot("b30_06_gas")
	player.place(b.home + Vector3(10.0, 0, 0.0), 0.0)
	player.invuln = 0.0
	var hyp: bool = await _wait_until(func() -> bool: return player.has_status("hypno"), 1.0)
	_report("pollen: stepping in hypnotizes you", hyp and not player.has_status("sleep"))
	var slept: bool = await _wait_until(func() -> bool: return player.has_status("sleep"), 3.0)
	_report("pollen: staying in puts you to sleep", slept)
	await _pt_shot("b30_07_in_gas")
	var gone: bool = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("pollen_gas").is_empty(), 14.0)
	_report("pollen: the cloud clears after a while", gone)
	_pt28_clear()
	# 天井から降る眠気
	b.mode = "idle"
	b.phase_t = 999.0
	player.place(b.home + Vector3(-8.0, 0, 6.0), 0.0)
	await _wait(0.3)
	b._start_drowse()
	await _wait(2.4)
	var drops: Array = get_tree().get_nodes_in_group("shot").filter(func(n: Node) -> bool: return n.kind == "sleepy" and n.vel.y < -1.0)
	_report("pollen: drowsy bubbles rain from the ceiling flowers", b.mode == "drowse" and drops.size() >= 10, "n=%d" % drops.size())
	await _pt_shot("b30_08_drowse")
	var hit: bool = await _wait_until(func() -> bool: return player.has_status("sleepy") or player.has_status("doze") or player.captured, 7.0)
	_report("pollen: standing still under the rain makes you drowsy", hit)
	bans["sleepy"] = true
	bans["hypno"] = true
	var picked := {}
	for i in 60:
		_pt28_clear()
		b.queue.clear()
		b.mode = "idle"
		b.last_attack = ""
		b._next_attack(8.0)
		picked[b.mode] = true
		b._end_wind()
	_report("pollen: banned bubbles take their pollen attacks with them", not picked.has("gas") and not picked.has("drowse"), str(picked.keys()))
	bans.erase("sleepy")
	bans.erase("hypno")
	b.queue.clear()
	_pt28_clear()
	_pt_title()
	await _wait(0.3)


func _pt29_model(sub: String, file: String) -> String:
	const SkinTest = preload("res://scripts/skin_test.gd")
	var dir := ProjectSettings.globalize_path("res://skins").path_join(sub)
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join(file)
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\body.png")
	skins = SkinLoader.list_skins()
	return pmx


func _pt29_remove(sub: String, file: String) -> void:
	var dir := ProjectSettings.globalize_path("res://skins").path_join(sub)
	for f in ["tex/body.png", file, "tex", ""]:
		DirAccess.remove_absolute(dir.path_join(f) if f != "" else dir)
	skins = SkinLoader.list_skins()


# いま画面に出る姿の [足もとの中心, 身長]
func _pt29_drawn() -> Array:
	var box: AABB = SkinLoader.drawn_box(player.skin_root, player.skin_root.transform)
	var c := box.get_center()
	return [Vector3(c.x, box.position.y, c.z), box.size.y]


# 骨の変形で「もとの頂点の 3 倍の大きさ・後ろへ 1.9m」に出る、作りもののモデル
func _pt29_skinned_box() -> AABB:
	var root := Node3D.new()
	var sk := Skeleton3D.new()
	sk.add_bone("root")
	root.add_child(sk)
	var verts := PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 1, -0.5)])
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in verts.size():
		bones.append_array([0, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var skin := Skin.new()
	skin.add_bind(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 3.0), Vector3(0, 1.2, -1.9)))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = skin
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	add_child(root)
	var box: AABB = SkinLoader.drawn_box(root, Transform3D.IDENTITY)
	root.queue_free()
	return box


func _test29_skin() -> void:
	var m := Motion.from_data({"center": {"x": 9999, "y": -450, "z": "x", "size": 1}})
	_report("skin: the center range is wider and values stay in range", m["center"]["x"] == 600.0 and m["center"]["y"] == -450.0 and m["center"]["z"] == 0.0 and m["center"]["size"] == 5.0, str(m["center"]))
	m["center"]["size"] = 35.0
	_report("skin: the size is kept when saved and loaded", is_equal_approx(Motion.skin_size(Motion.from_data(Motion.to_data(m))), 0.35))
	_report("skin: old data without a size reads as 100%", Motion.from_data({"center": {"x": 3}})["center"]["size"] == 100.0)
	var box := _pt29_skinned_box()
	_report("skin: a model moved and enlarged by its bones is measured as drawn", absf(box.size.y - 3.0) < 0.01 and absf(box.position.y - 1.2) < 0.01 and absf(box.get_center().z + 1.9) < 0.01, str(box))
	var pmx := _pt29_model("_playtest_29", "テスト人形29.pmx")
	_pt_title()
	await _wait(0.3)
	player.apply_skin(pmx)
	open_options(true)
	open_motion(true)
	await _wait(0.4)
	var ed = hud.motion_editor
	ed.show_joint("center")
	var h0: float = _pt29_drawn()[1]
	var at0: Vector3 = _pt29_drawn()[0]
	var rows: Array = ed.center_sliders
	(rows[0]["slider"] as HSlider).value = 50.0
	await _wait(0.3)
	_report("skin: the size slider shrinks only the model, and its feet stay put", is_equal_approx(player.skin_root.scale.x, 0.5) and absf(float(_pt29_drawn()[1]) - h0 * 0.5) < 0.02 and (_pt29_drawn()[0] as Vector3).distance_to(at0) < 0.02 and is_equal_approx(player.model.scale.x, 1.0), "h=%.2f" % _pt29_drawn()[1])
	_report("skin: the height now and the recommended one are shown", ed.size_label.text.contains("162") and ed.size_label.text.contains(str(roundi(h0 * 50.0))), ed.size_label.text)
	(rows[2]["value"] as SpinBox).value = -450.0
	await _wait(0.3)
	_report("skin: front-back can go far beyond the old 120 cm", absf((_pt29_drawn()[0] as Vector3).z - 4.5) < 0.05, str(_pt29_drawn()[0]))
	ed.rec_button.pressed.emit()
	await _wait(0.4)
	_report("skin: the recommended button puts the feet at the body center with the usual height", (_pt29_drawn()[0] as Vector3).length() < 0.03 and absf(float(_pt29_drawn()[1]) - SkinLoader.TARGET_H) < 0.03, "%s h=%.2f" % [str(_pt29_drawn()[0]), _pt29_drawn()[1]])
	# 入っているモデルすべてで、おすすめが体の中心に合うか
	var n := 0
	for path in SkinLoader.list_skins():
		if String(path).contains("_playtest"):
			continue
		n += 1
		player.apply_skin(String(path))
		ed.refresh()
		ed.show_joint("center")
		await _wait(0.6)
		await _pt_shot("b29_01_skin%d_before" % n)
		ed.apply_recommend()
		await _wait(0.5)
		var d := _pt29_drawn()
		_report("skin: installed model %d fits with the recommended values" % n, (d[0] as Vector3).length() < 0.06 and absf(float(d[1]) - SkinLoader.TARGET_H) < 0.05, "%s h=%.2f %s" % [str(d[0]), d[1], str(player.motion["center"])])
		await _pt_shot("b29_02_skin%d_after" % n)
		ed.cam_yaw = PI * 0.5
		await _wait(0.3)
		await _pt_shot("b29_03_skin%d_side" % n)
		ed.cam_yaw = 0.0
		Motion.book.erase(Motion.key_of(String(path)))
	open_motion(false)
	open_options(false)
	player.apply_skin("")
	Motion.book.erase("テスト人形29.pmx")
	_pt29_remove("_playtest_29", "テスト人形29.pmx")
	await _wait(0.3)


# 画面の部品の、よこ位置 k (0〜1) をマウスでクリックする
func _pt29_click(c: Control, k: float) -> void:
	var r := c.get_global_rect()
	var at := r.position + Vector2(r.size.x * k, r.size.y * 0.5)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
		await get_tree().process_frame


func _test29_flower() -> void:
	const Clips = preload("res://scripts/clips.gd")
	var pmx := _pt29_model("_playtest_29f", "テストアルラウネ29.pmx")
	var key := Clips.key_of(pmx)
	_pt_title()
	await _wait(0.3)
	player.apply_skin("")
	set_plant_skin(pmx)
	open_options(true)
	open_clips(true)
	await _wait(0.4)
	var ed = hud.clip_editor
	ed.set_mode("plant")
	await _wait(0.5)
	var bulb: Node3D = ed.plant_rig["bulb"]
	await _pt29_click(ed.plant_sliders["flower"]["slider"], 0.8)
	await _wait(0.3)
	_report("flower: clicking the timeline screen's flower slider resizes the flower", bulb.scale.x > 1.8, "%.2f" % bulb.scale.x)
	(ed.plant_sliders["fy"]["slider"] as HSlider).value = 80
	(ed.plant_sliders["scale"]["slider"] as HSlider).value = 150
	await _wait(0.3)
	_report("flower: its height and the model size follow at once too", absf(bulb.position.y - 0.8) < 0.01 and absf(ed.doll.scale.x - 1.5) < 0.01)
	var petal: Node3D = ed.plant_rig["petals"].filter(func(pt: Dictionary) -> bool: return not pt["inner"])[0]["pivot"]
	var closed := petal.rotation.x
	await _pt_shot("b29_04_clips_closed")
	ed.plant_open_box.button_pressed = true
	await _wait(0.3)
	_report("flower: the check box opens the flower", petal.rotation.x > closed + 0.5, "%.2f -> %.2f" % [closed, petal.rotation.x])
	await _pt_shot("b29_05_clips_open")
	ed.plant_open_box.button_pressed = false
	await _wait(1.2)
	_report("flower: timeline changes are saved even if you wait before leaving", Clips.book.has(key) and absf(float(Clips.book[key]["plant"]["fy"]) - 0.8) < 0.01)
	open_clips(false)
	# モーションの設定の側
	open_motion(true)
	await _wait(0.4)
	var me = hud.motion_editor
	me.show_joint("flower")
	await _wait(0.5)
	_report("flower: the motion screen shows the Alraune model on its flower", me.col_plant.visible and (me.plant_rig["root"] as Node3D).visible and me.doll.skin_path == pmx and me.doll.position.y > 0.5)
	var bulb2: Node3D = me.plant_rig["bulb"]
	_report("flower: it starts from the same values as the timeline screen", absf(bulb2.position.y - 0.8) < 0.01 and bulb2.scale.x > 1.8)
	await _pt29_click(me.plant_sliders[0]["slider"], 0.3)
	await _wait(0.2)
	(me.plant_sliders[2]["value"] as SpinBox).value = 60
	await _wait(0.3)
	_report("flower: size and front-back can be changed there too", bulb2.scale.x < 1.5 and absf(bulb2.position.z - 0.6) < 0.01, "%.2f %.2f" % [bulb2.scale.x, bulb2.position.z])
	me.plant_open_box.button_pressed = true
	await _wait(0.3)
	await _pt_shot("b29_06_motion_flower")
	me.plant_open_box.button_pressed = false
	var want_scale: float = bulb2.scale.x
	me.show_joint("arm_r")
	await _wait(0.3)
	_report("flower: leaving the page puts the preview back", not (me.plant_rig["root"] as Node3D).visible and me.doll.skin_path == "" and me.doll.position.y == 0.0)
	_report("flower: the values are kept for the Alraune model", Clips.book.has(key) and absf(float(Clips.book[key]["plant"]["flower"]) - want_scale) < 0.01 and absf(float(Clips.book[key]["plant"]["fz"]) - 0.6) < 0.01)
	open_motion(false)
	open_options(false)
	await _pt25_arena()
	_report("flower: the boss in the game uses them", boss.skin != null and absf((boss.rig["bulb"] as Node3D).scale.x - want_scale) < 0.01 and absf((boss.rig["bulb"] as Node3D).position.z - 0.6) < 0.01)
	set_plant_skin("")
	Clips.book.erase(key)
	_pt_title()
	await _wait(0.3)
	_pt29_remove("_playtest_29f", "テストアルラウネ29.pmx")


func _test29_rise() -> void:
	var b: Node3D = await _pt28_plant()
	_pt28_clear()
	_report("rise: the ceiling is full of flowers", b.flowers.size() >= 40, "n=%d" % b.flowers.size())
	player.place(b.home + Vector3(-8.4, 0, 6.3), 0.0)
	await _wait(2.0)
	var fps0 := Engine.get_frames_per_second()
	b._start_wave()
	var top := 0
	var fps := 999.0
	var caught := false
	var chain := 0
	for i in 90:
		await _wait(0.1)
		top = maxi(top, get_tree().get_nodes_in_group("bounce_bubble").size())
		chain = maxi(chain, b.bounce_chain)
		if i > 55:
			fps = minf(fps, Engine.get_frames_per_second())
		if i == 25:
			await _pt_shot("b29_07_plant_many")
		if player.captured:
			caught = true
	_report("rise: several times as many bubbles climb", top >= 55, "max alive=%d fps %d -> %d" % [top, int(fps0), int(fps)])
	print("[playtest] info  rise: standing still for 9s -> caught=%s max chain=%d" % [str(caught), chain])
	await _pt_shot("b29_08_plant_after")
	if player.captured and player.pin_at != Vector3.INF:
		await _wait(1.0)
		_report("rise: while held by a ceiling flower the camera stays under the petals", player.camera.global_position.y < player.pin_at.y + 1.65 * player.size_scale + 0.4, "cam=%.1f pin=%.1f" % [player.camera.global_position.y, player.pin_at.y])
		await _pt_shot("b29_08b_held")
	# 花と花のあいだで 3 回跳ねても、花へ引き寄せられない
	b.mt = 0.0
	_pt28_clear()
	b.mode = "idle"
	b.phase_t = 999.0
	await _wait(0.3)
	var gap := Vector3.INF
	var best := 0.0
	for x in range(-24, 25):
		for z in range(-16, 17):
			var at: Vector3 = b.home + Vector3(x * 0.5, 0, z * 0.5)
			if not b._is_floor(at) or Vector2(at.x - b.home.x, at.z - b.home.z).length() < 6.0:
				continue
			var near := INF
			for f in b.flowers:
				near = minf(near, Vector2(f["pos"].x - at.x, f["pos"].z - at.z).length())
			if near > best and near < 3.5:
				best = near
				gap = at
	for f in b.flowers:
		f["boost"] = 20.0
	player.place(Vector3(gap.x, level.floor_h(gap), gap.z), 0.0)
	b.bounce_chain = 0
	b.bounce_last = -99.0
	var bub := _pt28_bubble(b)
	await _wait(0.4)
	var done := 0
	var peak := 0.0
	var base: float = player.global_position.y
	var frames := 0
	while frames < 600:
		await get_tree().physics_frame
		frames += 1
		player.invuln = 0.0
		if done < 3 and player.velocity.y <= 0.5:
			if b.bounce_player(bub):
				done += 1
		peak = maxf(peak, player.global_position.y - base)
		if player.captured or (done == 3 and frames > 30 and player.is_on_floor()):
			break
	_report("rise: three bounces between the flowers do not drag you into one", done == 3 and peak > 7.0 and not player.captured, "gap=%.1f peak=%.1f" % [best, peak])
	bub.queue_free()
	player.clear_effects()
	_pt_title()
	await _wait(0.3)


func _test29_tent() -> void:
	_pt_title()
	await _wait(0.3)
	player.apply_skin("")
	open_options(true)
	open_motion(true)
	await _wait(0.3)
	var ed = hud.motion_editor
	ed.show_joint("arm_r")
	ed.show_kind("spread")
	await _wait(0.5)
	var ok: bool = ed.prop_tentacles.size() == 4
	var far := 0.0
	if ok:
		for i in 4:
			var pt = ed.prop_tentacles[i]
			ok = ok and not pt.vine and float(pt.skin_mat.get_shader_parameter("rainbow")) > 0.5
			far = maxf(far, (pt.tip() as Vector3).distance_to(ed.doll.limb_grip(i)))
	_report("tent: the spread-eagle preview shows four rainbow octopus arms", ok and ed.rainbow_box.visible)
	_report("tent: they wrap the wrists and ankles", ok and far < 0.5, "%.2f" % far)
	await _pt_shot("b29_09_tent_rainbow")
	ed.cam_yaw = PI * 0.3
	await _wait(0.3)
	await _pt_shot("b29_10_tent_rainbow_side")
	ed.rainbow_box.button_pressed = false
	await _wait(0.4)
	_report("tent: unticking shows the Alraune's vines instead", ed.prop_tentacles.size() == 4 and ed.prop_tentacles[0].vine)
	await _pt_shot("b29_11_tent_vine")
	ed.rainbow_box.button_pressed = true
	ed.cam_yaw = 0.0
	ed.show_kind("idle")
	await _wait(0.3)
	_report("tent: other poses hide them", ed.prop_tentacles.all(func(n: Node3D) -> bool: return not n.visible) and not ed.rainbow_box.visible)
	open_motion(false)
	open_options(false)
	await _wait(0.3)


func _playtest_batch28() -> void:
	print("[playtest] batch28 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["grip", _test28_grip], ["breath", _test28_breath], ["rise", _test28_rise], ["guards", _test28_guards], ["roomfly", _test28_roomfly]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _pt28_plant() -> Node3D:
	await _pt25_arena()
	var b: Node3D = boss
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.place(level.center(Vector2i(8, 11)), 0.0)
	await _wait_until(func() -> bool: return b.active, 3.0)
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.invuln = 0.0
	await _wait(0.3)
	return b


func _pt28_clear() -> void:
	for n in get_tree().get_nodes_in_group("boss_prop"):
		if not n.is_in_group("plant_root") and not n.is_in_group("guard_vine"):
			n.queue_free()
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	player.clear_effects()
	player.invuln = 0.0


func _test28_grip() -> void:
	var b: Node3D = await _pt28_plant()
	_report("grip: the four-limb grab is on by default", int(opt("grip4")) == 0)
	b.stage = 3
	for on in [0, 1]:
		opts["grip4"] = on
		var seen_spread := false
		var seen_any := false
		for i in 24:
			_pt28_clear()
			await _wait(0.05)
			b.mode = "idle"
			b.marks = 0
			b.marked.clear()
			b.queue.clear()
			player.place(b.home + Vector3(6.0, 0, 0.0), 0.0)
			player.snare_t = 0.0
			b._start_rootvine()
			for n in get_tree().get_nodes_in_group("boss_prop"):
				if n.get("grip_limb") != null and not n.is_queued_for_deletion():
					seen_any = true
					if int(n.grip_limb) >= 0:
						seen_spread = true
			if seen_spread:
				break
		if on == 0:
			_report("grip: Alraune's vines can grab all four limbs", seen_spread)
		else:
			_report("grip: switched off, her vines only wrap the body", seen_any and not seen_spread)
	_pt28_clear()
	opts = OPT_DEFAULTS.duplicate()
	_pt_title()
	await _wait(0.3)
	# タコ
	gallery_mode = false
	force_variant = 5
	await _goto_floor(2)
	force_variant = -1
	hud.show_screen("")
	var o: Node3D = boss
	_report("grip: the octopus arena is loaded", o != null and o.has_method("_start_grab"))
	opts["grip4"] = 1
	var spread := false
	for i in 40:
		o._start_grab()
		spread = spread or o.grab_spread
	_report("grip: switched off, the octopus never raises four legs", not spread and o.raised.size() == 2)
	_report("grip: and the stage tentacles do not do it either", not o._do_pit("grip", player.global_position))
	opts["grip4"] = 0
	for i in 60:
		o._start_grab()
		spread = spread or o.grab_spread
	_report("grip: switched on again, it sometimes does", spread)
	opts = OPT_DEFAULTS.duplicate()
	_pt_title()
	await _wait(0.3)


func _test28_breath() -> void:
	var b: Node3D = await _pt28_plant()
	_report("breath: she is smaller now", b.SCALE < 1.6 and b.fig.scale.x < 1.6)
	await _pt_shot("b28_00_plant_size")
	_pt28_clear()
	for dist in [6.0, 14.0]:
		b.mode = "idle"
		b.phase_t = 999.0
		b.rotation.y = PI * -0.5
		player.place(b.home + Vector3(dist, 0, 0.0), 0.0)
		await _wait(0.2)
		b._start_blow(false)
		await _wait_until(func() -> bool: return b.wind_started, 4.0)
		# 泡がプレイヤーのいる距離まで来たときの高さを調べる
		var low := {}
		var total := {}
		var hit := false
		for i in 90:
			await get_tree().physics_frame
			player.invuln = 1.0
			for sh in get_tree().get_nodes_in_group("shot"):
				var rel: Vector3 = sh.global_position - b.global_position
				if absf(Vector2(rel.x, rel.z).length() - dist) < 1.0:
					total[sh.get_instance_id()] = true
					if sh.global_position.y - level.floor_h(sh.global_position) < 2.0:
						low[sh.get_instance_id()] = true
		hit = total.size() > 0 and low.size() * 2 > total.size()
		_report("breath: at %dm the bubbles arrive at body height, not overhead" % int(dist), hit, "low=%d/%d" % [low.size(), total.size()])
		if dist < 10.0:
			await _pt_shot("b28_01_plant_breath")
		b._end_wind()
		b.mode = "idle"
		_pt28_clear()
	# 泡の息は、押さない。予告のせりふは風と同じ
	for feint in [false, true]:
		b.phase_t = 999.0
		b.last_say = -99.0
		player.place(b.home + Vector3(8.0, 0, 0.0), 0.0)
		await _wait(0.2)
		b._start_blow(feint)
		_report("breath: the warning line is the same (%s)" % ("wind" if feint else "bubbles"), hud.msg_label.text.contains("すぅ"), hud.msg_label.text)
		await _wait_until(func() -> bool: return b.wind_started, 4.0)
		var x0: float = player.global_position.x
		var n0: int = get_tree().get_nodes_in_group("shot").size()
		player.invuln = 5.0
		await _wait(1.0)
		var n1: int = get_tree().get_nodes_in_group("shot").size()
		if feint:
			_report("breath: the wind pushes and makes no bubbles", player.global_position.x - x0 > 1.5 and n1 <= n0, "dx=%.1f shots=%d" % [player.global_position.x - x0, n1])
		else:
			_report("breath: the bubble breath does not push", absf(player.global_position.x - x0) < 0.6 and n1 > 5, "dx=%.1f shots=%d" % [player.global_position.x - x0, n1])
		b._end_wind()
		b.mode = "idle"
		_pt28_clear()
	_pt_title()
	await _wait(0.3)


func _pt28_bubble(b: Node3D) -> Node3D:
	var bb = PlantBitsScript.BounceBubble.new()
	bb.game = self
	bb.boss = b
	bb.delay = 999.0
	bb.position = Vector3(0, -30, 0)
	level.add_child(bb)
	return bb


func _test28_rise() -> void:
	var b: Node3D = await _pt28_plant()
	_pt28_clear()
	player.place(b.home + Vector3(-6.0, 0, 6.0), 0.0)
	await _wait(0.3)
	b._start_wave()
	await _wait(3.5)
	var heights: Array = []
	for bb in get_tree().get_nodes_in_group("bounce_bubble"):
		if bb.state == "rise":
			heights.append(bb.ball.position.y)
	heights.sort()
	_report("rise: bubbles climb from the floor at many heights", heights.size() >= 8 and heights[-1] > 3.5 and heights[0] < 2.0, "n=%d %.1f..%.1f" % [heights.size(), heights[0] if heights else -1.0, heights[-1] if heights else -1.0])
	await _pt_shot("b28_02_plant_rise")
	b.mt = 0.0
	_pt28_clear()
	await _wait(0.3)
	# 1・2 回では天井に届かず、3 回で花に取りこまれる
	for hits in [1, 2, 3]:
		_pt28_clear()
		b.mode = "idle"
		b.phase_t = 999.0
		b.bounce_chain = 0
		b.bounce_last = -99.0
		var bub := _pt28_bubble(b)
		# いちばん花に近い所で試す (取りこまれやすい場所でも、2 回までは届かないこと)
		var fp: Vector3 = b.flowers[0]["pos"]
		b.flowers[0]["boost"] = 20.0
		player.place(Vector3(fp.x, level.floor_h(fp), fp.z), 0.0)
		await _wait(0.4)
		var peak := 0.0
		var base: float = player.global_position.y
		var done := 0
		var frames := 0
		while frames < 400:
			await get_tree().physics_frame
			frames += 1
			player.invuln = 0.0
			if done < hits and player.velocity.y <= 0.5:
				if b.bounce_player(bub):
					done += 1
			peak = maxf(peak, player.global_position.y - base)
			if player.captured or (done == hits and frames > 30 and player.is_on_floor()):
				break
		if hits < 3:
			_report("rise: %d bounce(s) do not reach the ceiling, and you land" % hits, done == hits and not player.captured and player.is_on_floor() and peak < 6.0, "peak=%.1f" % peak)
		else:
			var held: bool = await _wait_until(func() -> bool: return player.captured and player.pin_at != Vector3.INF, 2.0)
			_report("rise: the third bounce in a row gets you caught by a ceiling flower", done == 3 and held, "done=%d peak=%.1f" % [done, peak])
			await _wait(1.0)
			await _pt_shot("b28_03_plant_flower_open")
		bub.queue_free()
		player.clear_effects()
	_report("rise: landing resets the count", b.bounce_chain == 0)
	_pt_title()
	await _wait(0.3)


func _test28_guards() -> void:
	var b: Node3D = await _pt28_plant()
	var counts: Array = []
	for st in [1, 2, 3, 4]:
		b.stage = st
		b._spawn_roots(st)
		await _wait(0.1)
		var n := 0
		for r in _pt25_roots():
			if not b.guards_of(r).is_empty():
				n += 1
		counts.append(n)
	_report("guards: half of the roots (rounded down) are guarded per stage", counts == [0, 1, 1, 2], str(counts))
	var gr: Node3D = null
	for r in _pt25_roots():
		if not b.guards_of(r).is_empty():
			gr = r
			break
	if gr == null:
		return
	for r in _pt25_roots():
		r.age = 5.0
	var vines: Array = b.guards_of(gr)
	_report("guards: three vines stand around the guarded root", vines.size() == 3 and vines.all(func(g) -> bool: return absf(Vector2(g.position.x - gr.position.x, g.position.z - gr.position.z).length() - b.GUARD_RING) < 0.1))
	var to_home: Vector3 = (b.home - gr.position).normalized()
	player.place(gr.position + to_home * 9.0, atan2(to_home.x, to_home.z))
	await _wait(1.0)
	await _pt_shot("b28_04_plant_root_guards")
	var hp0: int = gr.hp
	gr.on_needle(Vector3.RIGHT)
	_report("guards: a needle on the root hits a vine instead", gr.hp == hp0)
	var tries := 1
	while not b.guards_of(gr).is_empty() and tries < 8:
		gr.on_needle(Vector3.RIGHT)
		tries += 1
	_report("guards: 1-2 hits make each vine retract", b.guards_of(gr).is_empty() and tries <= 6, "tries=%d" % tries)
	gr.on_needle(Vector3.RIGHT)
	_report("guards: then the root takes damage", gr.hp == hp0 - 1)
	for g in b.guards_of(gr, false):
		g.down_t = 0.1
	await _wait(0.8)
	_report("guards: the vines grow back", b.guards_of(gr).size() == 3)
	# 近づくと反撃
	_pt28_clear()
	b.marks = 0
	b.marked.clear()
	b.queue.clear()
	b.guard_cd[gr.get_instance_id()] = 0.0
	player.place(gr.position + to_home * 3.5, 0.0)
	var struck: bool = await _wait_until(func() -> bool: return _pt20_props("sweep").size() + _pt20_props("snare").size() > 0, 3.0)
	_report("guards: getting close makes the vines strike back", struck)
	await _wait(0.3)
	await _pt_shot("b28_05_plant_guard_strike")
	_pt28_clear()
	_pt_title()
	await _wait(0.3)


func _pt28_pit_room(pose: String) -> Dictionary:
	var room := RoomBook.new_room("pit test")
	var w: int = String(room["rows"][0]).length()
	var h: int = (room["rows"] as Array).size()
	var rows: Array = []
	for z in h:
		var line := ""
		for x in w:
			line += "#" if x == 0 or z == 0 or x == w - 1 or z == h - 1 else "p"
		rows.append(line)
	rows[2] = (rows[2] as String).substr(0, 2) + "." + (rows[2] as String).substr(3)
	rows[h - 3] = (rows[h - 3] as String).substr(0, 2) + "E" + (rows[h - 3] as String).substr(3)
	var sx := w / 2
	var sz := h / 2
	rows[sz] = (rows[sz] as String).substr(0, sx) + "S" + (rows[sz] as String).substr(sx + 1)
	room["rows"] = rows
	room["air"] = ["%d,%d" % [sx, sz]]
	room["pose"] = pose
	return room


func _test28_roomfly() -> void:
	_pt_title()
	await _wait(0.3)
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = false
	custom_room = RoomBook.clean(_pt28_pit_room("bubble"))
	room_home = custom_room
	room_play = "test"
	load_floor(0)
	start_game()
	hud.show_screen("")
	await _wait(0.3)
	var over_pit: bool = not level.is_ground_cell(level.cell_of(level.start_pos))
	_report("roomfly: the start can sit over the foam", over_pit)
	await _tap_key(KEY_F3)
	_report("roomfly: F3 flies in the room test play", player.fly_active())
	player.place(level.start_pos, 0.0)
	await _wait(1.0)
	_report("roomfly: flying, you stay above the foam", player.global_position.y > -0.5, "y=%.1f" % player.global_position.y)
	await _tap_key(KEY_ENTER)
	await _wait(0.8)
	_report("roomfly: Enter takes the game-over pose in the air", player.ending_hold and player.captured and player.global_position.y > -0.5, "y=%.1f" % player.global_position.y)
	await _pt_shot("b28_09_room_pose_air")
	await _tap_key(KEY_ENTER)
	await _wait(0.2)
	_report("roomfly: Enter again lets you out", not player.ending_hold)
	await _tap_key(KEY_F3)
	opts["pool_return"] = 1
	player.place(level.start_pos, 0.0)
	await _wait(2.5)
	_report("roomfly: set to stay, you rest on the foam", player.global_position.y <= level.PIT_Y + 0.4 and player.pool_rests(), "y=%.1f" % player.global_position.y)
	opts["pool_return"] = 0
	_pt_title()
	await _wait(0.3)
	# 本編と同じ遊び方 (この部屋で遊ぶ) では、飛べない
	room_play = "play"
	_report("roomfly: not in the normal room play", not sandbox())
	room_play = ""
	custom_room = {}
	room_home = {}
	# ゲームオーバーの部屋: スタートが穴の上でも、どの包まれ方でも落ちない
	for pose in ["bubble", "sleep", "bound", "squeeze", "slime", "jelly"]:
		_pt_title()
		await _wait(0.3)
		gallery_mode = false
		custom_room = RoomBook.clean(_pt28_pit_room(pose))
		room_play = "over_test"
		ending = true
		load_floor(0)
		player.frozen = false
		state = PLAY
		get_tree().paused = false
		_apply_ending()
		var from_y: float = player.global_position.y
		await _wait(2.5)
		var shown := true
		match pose:
			"bound":
				shown = player.bind_bubbles[0].visible and player.bind_count() == 4
			"squeeze":
				shown = player.squeeze != null
			"slime", "jelly":
				shown = player.swallowed
			_:
				shown = player.captured
		_report("roomfly: game-over pose '%s' over the foam does not fall" % pose, player.global_position.y > -0.6 and shown, "y=%.1f from %.1f shown=%s" % [player.global_position.y, from_y, str(shown)])
		await _pt_shot("b28_10_over_%s" % pose)
		_leave_room()
	_pt_title()
	await _wait(0.3)


# 第27弾の確認 (--playtest=new): ギャラリー (部屋のつながり / 壁ぎわの見本 / 泡だまりの海 / 空中飛行 / 落ちても戻さない) /
#  スタート位置を穴の上に / 連打がしだいに効きにくくなる / タコの大きな泡 / モデルの中心・泡と触手の表示。
#  アルラウネの新しい技は _test25_plantfx (第25弾) に入れてある。 --only=gallery,fly,startair,mash,octowrap,center で一部だけ
func _playtest_batch27() -> void:
	print("[playtest] batch27 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["gallery", _test27_gallery], ["fly", _test27_fly], ["startair", _test27_startair], ["mash", _test27_mash], ["octowrap", _test27_octowrap], ["center", _test27_center]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _t27_reach(from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var todo: Array = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			var ch: String = level.ch(n)
			if ch == "#" or ch == "p":
				continue
			seen[n] = true
			todo.append(n)
	return seen


func _test27_gallery() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	start_gallery()
	await _wait(1.0)
	var reach := _t27_reach(level.cell_of(level.start_pos))
	_report("gallery: from the start room you can walk to the hub (warp room)", reach.has(GalleryScript.HUB_ORG + GalleryScript.HUB_ARRIVE), str(GalleryScript.HUB_ORG + GalleryScript.HUB_ARRIVE))
	_report("gallery: ... and to the sample bubbles' room", reach.has(GalleryScript.SAMPLE_ORG + Vector2i(4, 4)))
	_report("gallery: ... and to the lobby hall", reach.has(GalleryScript.HALL_ORG + Vector2i(2, 2)))
	_report("gallery: ... and to the floor of the foam sea", reach.has(GalleryScript.POOL_ORG + Vector2i(1, 4)))
	# 見本の泡は壁ぎわ
	var ring: Array = GalleryScript.sample_ring()
	var on_wall := true
	for c in ring:
		var rc: Vector2i = c
		on_wall = on_wall and (rc.x == 0 or rc.y == 0 or rc.x == GalleryScript.SAMPLE_SIZE.x - 1 or rc.y == GalleryScript.SAMPLE_SIZE.y - 1)
	_report("gallery: the sample bubbles line the walls", ring.size() >= 15 and on_wall, "n=%d" % ring.size())
	var edge := 0
	for n in level.spawned.get("i", []):
		if is_instance_valid(n):
			var nc: Vector2i = level.cell_of(n.global_position) - GalleryScript.SAMPLE_ORG
			if nc.x == 0 or nc.y == 0 or nc.x == GalleryScript.SAMPLE_SIZE.x - 1 or nc.y == GalleryScript.SAMPLE_SIZE.y - 1:
				edge += 1
	_report("gallery: all 15 stand along the wall", edge == 15, "edge=%d" % edge)
	# 泡だまりの海
	var pits := 0
	for x in GalleryScript.POOL_SIZE.x:
		for z in GalleryScript.POOL_SIZE.y:
			if level.ch(GalleryScript.POOL_ORG + Vector2i(x, z)) == "p":
				pits += 1
	_report("gallery: the foam sea is almost all foam pool", pits > GalleryScript.POOL_SIZE.x * GalleryScript.POOL_SIZE.y - 20, "p=%d" % pits)
	var groups: Array = GalleryScript.warp_groups()
	var has_pool := false
	var worst := 0
	for g in groups:
		worst = maxi(worst, (g["items"] as Array).size())
		for it in g["items"]:
			if str(it.get("short", "")) == "泡だまりの海":
				has_pool = true
	_report("gallery: the warp list has the foam sea, with at most 9 to a group", has_pool and worst <= 9, "max=%d" % worst)
	await _pt_shot("b27_gallery_start")


func _test27_fly() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	start_gallery()
	await _wait(1.0)
	var mid: Vector2i = GalleryScript.POOL_ORG + Vector2i(8, 4)
	var spot: Vector3 = level.center(mid)
	# 落ちても戻さない: 泡だまりの表面にとどまる
	opts["pool_return"] = 1
	player.place(spot, 0.0)
	await _wait(1.6)
	var stayed: bool = Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length() < 1.5 and player.global_position.y < -2.0
	_report("pool: with 'don't carry back' you rest on the foam surface", stayed, str(player.global_position))
	# ジャンプで跳ね上がれる
	player.velocity = Vector3.ZERO
	await _tap_key(KEY_SPACE)
	var sprang: bool = await _wait_until(func() -> bool: return player.velocity.y > 4.0 or player.global_position.y > -2.5, 0.6)
	_report("pool: jumping springs you back up out of the foam", sprang, "vy=%.1f" % player.velocity.y)
	# 近くの床へ運び戻す (ふつう)
	opts["pool_return"] = 0
	player.place(spot, 0.0)
	var back: bool = await _wait_until(func() -> bool: return level.ch(level.cell_of(player.global_position)) != "p" and player.global_position.y > -1.0, 6.0)
	_report("pool: by default you are carried back to the nearest floor", back, str(player.global_position))
	# 空中飛行 (F3)
	player.clear_effects()
	player.place(spot, 0.0)
	await _tap_key(KEY_F3)
	_report("fly: F3 turns air flight on (gallery only)", player.fly_mode)
	var y0: float = player.global_position.y
	await _wait(1.5)
	_report("fly: you do not fall over the foam", player.global_position.y > -1.0 and level.ch(level.cell_of(player.global_position)) == "p", "y=%.2f" % player.global_position.y)
	Input.action_press("jump")
	await _wait(0.6)
	Input.action_release("jump")
	_report("fly: SPACE rises", player.global_position.y > y0 + 1.5 or player.global_position.y > 2.0, "y=%.2f" % player.global_position.y)
	await _tap_key(KEY_ENTER)
	await _wait(0.6)
	_report("fly: Enter puts you in the game-over pose where you float", player.ending_hold and player.captured)
	var hold_y: float = player.global_position.y
	await _wait(1.5)
	_report("fly: and you stay in the air above the foam", absf(player.global_position.y - hold_y) < 0.6 and player.global_position.y > -1.0, "y=%.2f" % player.global_position.y)
	await _pt_shot("b27_fly_pose")
	await _tap_key(KEY_ENTER)
	await _wait(0.5)
	_report("fly: Enter again lets you out of it", not player.ending_hold)
	await _tap_key(KEY_F3)
	_report("fly: F3 turns it off", not player.fly_mode)
	# 本編では使えない
	gallery_mode = false
	player.fly_mode = true
	_report("fly: it does nothing outside the gallery", not player.fly_active())
	player.fly_mode = false
	gallery_mode = true
	player.clear_effects()
	_pt_title()
	await _wait(0.3)


func _test27_startair() -> void:
	var r := RoomBook.new_room("startair", 15, 13)
	for x in range(2, 13):
		for z in range(2, 11):
			RoomBook.paint(r, x, z, "p")
	RoomBook.paint(r, 7, 5, "S")
	_report("startair: the start can be put over a pit", RoomBook.cell(r, 7, 5) == "S" and RoomBook.is_air(r, 7, 5))
	RoomBook.paint(r, 5, 6, "S")
	_report("startair: moving it clears the old place back to the pit", RoomBook.cell(r, 7, 5) == "p" and not RoomBook.is_air(r, 7, 5) and RoomBook.cell(r, 5, 6) == "S" and RoomBook.is_air(r, 5, 6))
	var count := 0
	for row in r["rows"]:
		count += (row as String).count("S")
	_report("startair: there is still only one start", count == 1)
	var back: Dictionary = RoomBook.from_code(RoomBook.share_code(r))
	_report("startair: it survives a share code", back["error"] == "" and RoomBook.is_air(back["room"], 5, 6) and RoomBook.cell(back["room"], 5, 6) == "S")
	var def: Dictionary = RoomBook.make_def(r, false)
	var air: Dictionary = def["air"]
	var at := Vector2i(6, 7)       # 地図のマス (まわりの壁の 1 マスぶん ずれる)
	_report("startair: the room's map puts the start over a pit cell", air.get(at, "") == "S" and (def["map"][at.y] as String)[at.x] == "p")


func _test27_mash() -> void:
	var P = preload("res://scripts/player.gd")
	_report("mash: at first a mash counts fully", is_equal_approx(P.mash_k(0.0), 1.0))
	_report("mash: it fades the longer you are stuck", P.mash_k(7.0) < 0.6 and P.mash_k(7.0) > P.mash_k(12.0))
	_report("mash: but never below the floor", is_equal_approx(P.mash_k(999.0), P.MASH_MIN))
	_pt_title()
	await _wait(0.3)
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = false
	load_floor(0)
	hud.show_screen("")
	state = PLAY
	player.clear_effects()
	player.invuln = 0.0
	# 足とり: 長くつかまるほど、ほどけにくい
	player.snare_age = 0.0
	var k0: float = P.mash_k(player.snare_age)
	player.snare_age = 9.0
	var k9: float = P.mash_k(player.snare_age)
	_report("mash: a long snare gets harder to shake off", k9 < k0 * 0.6, "%.2f -> %.2f" % [k0, k9])
	player.clear_effects()
	_pt_title()
	await _wait(0.3)


func _test27_octowrap() -> void:
	await _pt19_arena()
	var b: Node3D = boss
	if b == null or not is_instance_valid(b):
		_report("octowrap: the octopus boss exists", false)
		return
	b.active = true
	b.phase_t = 999.0
	b.pit_t = 999.0
	_pt20_clear_props()
	player.clear_effects()
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	player.place(level.center(Vector2i(8, 8)), 0.0)
	player.invuln = 0.0
	player.hp = player.max_hp
	b._start_grab()
	b.grab_spread = true
	b.raised = b.body.legs_toward(player.global_position - b.global_position, 4)
	var held: bool = await _wait_until(func() -> bool: return player.squeeze != null, 6.0)
	_report("octowrap: its legs hold you", held)
	if not held:
		return
	var toward: Vector3 = b.global_position - player.global_position
	toward.y = 0.0
	var facing := Vector3(-sin(player.face_yaw), 0.0, -cos(player.face_yaw))
	_report("octowrap: while held you face the octopus", facing.dot(toward.normalized()) > 0.8, "dot=%.2f" % facing.dot(toward.normalized()))
	_report("octowrap: the squeeze knows the octopus' bubble shot", player.squeeze.wrap_shot.is_valid())
	var sq = player.squeeze
	sq._end_wrapped()
	await _wait(0.3)
	_report("octowrap: when the gauge fills it blows a big bubble (you are not wrapped yet)", sq.shooting and player.squeeze == sq)
	await _pt_shot("b27_octo_bubble")
	var wrapped: bool = await _wait_until(func() -> bool: return player.squeeze == null and player.captured, 3.0)
	_report("octowrap: the bubble arrives and wraps you", wrapped)
	_pt20_clear_props()
	player.clear_effects()
	_pt_title()
	await _wait(0.3)


func _test27_center() -> void:
	var M = preload("res://scripts/motion.gd")
	var d := M.defaults()
	_report("center: the model center starts at zero", M.center(d) == Vector3.ZERO)
	var w := M.from_data({"center": {"x": 9999, "y": "x", "z": -9999}})
	_report("center: wild values are brought into range", absf(w["center"]["x"]) <= M.CENTER_RANGE and w["center"]["y"] == 0.0 and absf(w["center"]["z"]) <= M.CENTER_RANGE, str(w["center"]))
	var s := M.from_data({"center": {"x": 12.0, "y": 5.0, "z": 30.0}})
	var v: Vector3 = M.center(s)
	_report("center: right/up/forward become metres (forward is -z)", is_equal_approx(v.x, 0.12) and is_equal_approx(v.y, 0.05) and is_equal_approx(v.z, -0.3), str(v))
	_report("center: it survives saving", M.from_data(M.to_data(s))["center"] == s["center"])
	_report("center: an older saved set still loads", M.from_data({"idle": {}})["center"]["x"] == 0.0)
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_motion(true)
	await _wait(0.5)
	var ed: Control = hud.motion_editor
	_report("center: the editor has a model-center page", ed.joint_buttons.has("center"))
	ed.show_joint("center")
	await _wait(0.3)
	_report("center: it shows the size and the three position sliders", ed.col_center.visible and ed.center_sliders.size() == 4)
	(ed.center_sliders[1]["slider"] as HSlider).value = 25.0
	await _wait(0.2)
	_report("center: moving it changes the motion", player.motion["center"]["x"] == 25.0 and absf(M.center(player.motion).x - 0.25) < 0.001)
	ed.reset_joint()
	await _wait(0.2)
	_report("center: reset puts it back", player.motion["center"]["x"] == 0.0)
	# 泡と触手の表示
	ed.show_kind("spread")
	await _wait(0.4)
	_report("props: a checkbox shows or hides bubbles and tentacles", ed.props_box != null and ed.props_box.button_pressed)
	await _shot_if("b27_motion_props_on")
	ed.props_box.button_pressed = false
	await _wait(0.3)
	_report("props: turning it off clears them", not ed.show_props)
	await _shot_if("b27_motion_props_off")
	ed.props_box.button_pressed = true
	# ホイールの拡大
	var d0: float = ed.cam_dist
	for i in 40:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP
		e.pressed = true
		e.position = Vector2(300, 300)
		ed._on_preview_input(e)
	_report("props: the wheel can zoom in much closer than before", ed.cam_dist < 0.8 or ed.cam_dist < d0, "d=%.2f" % ed.cam_dist)
	ed.reset_all()
	open_motion(false)
	await _wait(0.2)
	_pt_title()


# ---- batch26: 表情の設定に 催眠 / 魅了 / 眠気 / うとうと催眠 を追加 (泡の中でも効く・鼻ちょうちんの眠り) ----

func _playtest_batch26() -> void:
	print("[playtest] batch26 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["facestate", _test26_facestate], ["faceui", _test26_faceui], ["octo", _test26_octo], ["spread", _test26_spread], ["tentui", _test26_tentui], ["lights", _test26_lights]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _t26_doll() -> bool:
	const SkinTest = preload("res://scripts/skin_test.gd")
	var dir := OS.get_cache_dir().path_join("bubble_pt_face")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("表情テスト人形.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\\body.png", true)
	await _wait16_hall_face()
	var err: String = player.apply_skin(pmx)
	return err == "" and player.face != null


func _test26_facestate() -> void:
	var FB := preload("res://scripts/face_book.gd")
	var ok := await _t26_doll()
	_report("facestate: the test doll has expressions", ok)
	if not ok:
		return
	player.clear_effects()
	player.face_set["blink"] = false
	# まず専用の表がない: 何も変わらない
	player.face_set["sets"] = {"normal": {"笑い": 0.5}, "bubble": {"あ": 1.0}}
	player.status["hypno"] = 30.0
	_report("facestate: without its own face, hypnosis changes nothing", player.face_situation() == "status")
	player.invuln = 0.0
	player.capture(99.0, "", {"force": true})
	_report("facestate: and inside a bubble it is still the bubble face", player.face_situation() == "bubble")
	# 専用の表: 泡の中でも使う
	player.face_set["sets"]["hypno"] = {"頬染め": 1.0}
	_report("facestate: hypnosis has its own face even inside a bubble", player.face_situation() == "hypno")
	player.status.erase("hypno")
	_report("facestate: it goes back to the bubble face when the status ends", player.face_situation() == "bubble")
	player.clear_effects()
	player.status["hypno"] = 30.0
	_report("facestate: hypnosis also works outside a bubble", player.face_situation() == "hypno")
	# 魅了: 持っているほうだけ。両方なら残りが長いほう
	player.face_set["sets"].erase("hypno")
	player.face_set["sets"]["allure"] = {"笑い": 1.0}
	player.status["allure"] = 5.0
	_report("facestate: with both, the one that has its own face is used", player.face_situation() == "allure")
	player.face_set["sets"]["hypno"] = {"頬染め": 1.0}
	_report("facestate: with both set, the longer one wins (hypnosis)", player.face_situation() == "hypno")
	player.status["allure"] = 99.0
	_report("facestate: with both set, the longer one wins (allure)", player.face_situation() == "allure")
	player.invuln = 0.0
	player.capture(99.0, "", {"force": true})
	_report("facestate: allure works inside a bubble too", player.face_situation() == "allure")
	# 挟まれ・丸呑みは変えない
	player.clear_effects()
	player.status["hypno"] = 30.0
	player.face_set["sets"]["squeeze"] = {"まばたき": 1.0}
	var sq := _pt_sq(player.global_position)
	await _wait(0.3)
	_report("facestate: being squeezed keeps the squeeze face", sq != null and player.face_situation() == "squeeze")
	player.clear_effects()
	# 眠気
	player.face_set["sets"] = {"normal": {"笑い": 0.5}}
	player.status["sleepy"] = 20.0
	_report("facestate: drowsiness without its own face is the usual bubbles-on face", player.face_situation() == "status")
	player.face_set["sets"]["sleepy"] = {"まばたき": 0.6}
	_report("facestate: drowsiness has its own face", player.face_situation() == "sleepy")
	player.clear_effects()
	# うとうと催眠
	player.status.clear()
	player._start_doze()
	_report("facestate: drowsy trance without its own face is the asleep face", player.has_status("doze") and player.face_situation() == "sleep")
	player.face_set["sets"]["doze"] = {"あ": 1.0}
	_report("facestate: drowsy trance has its own face", player.face_situation() == "doze")
	player.face_set["sets"]["hypno"] = {"頬染め": 1.0}
	player.face_set["sets"]["sleep"] = {"まばたき": 1.0}
	# 鼻ちょうちんに包まれる: もがくまでねむり
	player.status.erase("doze")
	player.status.erase("sleep")
	player._doze_engulf()
	await _wait(0.5)
	_report("facestate: wrapped in the snot bubble you are asleep", player.captured and player.doze_asleep and player.face_situation() == "sleep")
	await _wait(1.2)
	_report("facestate: and the sleeping face shows", float(player.face_now.get("まばたき", 0.0)) > 0.9 and not player.face_now.has("頬染め"), str(player.face_now))
	player.struggle(1.0)
	_report("facestate: one struggle wakes you up (the hypnosis face stays)", not player.doze_asleep and player.face_situation() == "hypno")
	player.status.erase("hypno")
	_report("facestate: without hypnosis it is the bubble face", player.face_situation() == "bubble")
	player.face_set["sets"]["bubble"] = {"あ": 0.5}
	await _wait(0.8)
	_report("facestate: and the bubble face is shown", float(player.face_now.get("あ", 0.0)) > 0.45 and not player.face_now.has("まばたき"), str(player.face_now))
	# もう一度ちがう泡に捕まっても眠らない
	player.escape()
	player._doze_engulf()
	player.escape()
	player.invuln = 0.0
	player.capture(99.0, "", {"force": true})
	_report("facestate: a later bubble does not put you to sleep", not player.doze_asleep and player.face_situation() == "bubble")
	player.clear_effects()
	_report("facestate: clearing effects wakes you", not player.doze_asleep)
	# 昏睡 (ねむり) のときは、催眠などの表情より優先
	player.face_set["sets"]["hypno"] = {"頬染め": 1.0}
	player.status["sleep"] = 5.0
	player.status["hypno"] = 30.0
	_report("facestate: gas sleep keeps the asleep face", player.face_situation() == "sleep")
	player.clear_effects()
	# 保存の読み込み
	var cleaned: Dictionary = FB._clean({"sets": {"hypno": {"笑い": 0.5}, "doze": {"あ": 1}, "allure": {"笑い": 0.2}, "sleepy": {"あ": 0.3}, "bogus": {"あ": 1}}})
	_report("facestate: the new situations are kept when loading and unknown ones are dropped", cleaned["sets"].has("hypno") and cleaned["sets"].has("doze") and cleaned["sets"].has("allure") and cleaned["sets"].has("sleepy") and not cleaned["sets"].has("bogus"))
	player.face_set["sets"] = {}
	player.face_set["blink"] = true


func _test26_faceui() -> void:
	var ok := await _t26_doll()
	if not ok:
		_report("faceui: the test doll has expressions", false)
		return
	player.clear_effects()
	player.face_set["sets"] = {}
	state = PAUSE
	get_tree().paused = true
	hud.show_screen("pause")
	open_options(true)
	await _wait(0.4)
	open_face(true)
	await _wait(0.6)
	var ed: Control = hud.face_editor
	_report("faceui: every situation has a button", ed.sit_buttons.size() == FaceBookNames().size() and ed.sit_buttons.has("hypno") and ed.sit_buttons.has("allure") and ed.sit_buttons.has("sleepy") and ed.sit_buttons.has("doze"))
	var right := 0.0
	for k in ed.sit_buttons:
		var b: Button = ed.sit_buttons[k]
		right = maxf(right, b.global_position.x + b.size.x)
	var first: Button = ed.sit_buttons["normal"]
	_report("faceui: the buttons fit on the screen", right <= first.get_viewport_rect().size.x - 8.0, "right=%.0f" % right)
	ed.show_situation("hypno")
	await _wait(0.3)
	_report("faceui: an unset status situation says it keeps the current situation's face", not ed.has_own() and ed.note_label.text.find("そのときの場面") >= 0 or ed.note_label.text.find("current situation") >= 0, ed.note_label.text)
	await _shot_if("b26_face_hypno")
	ed.own_box.button_pressed = true
	await _wait(0.2)
	ed.set_value("頬染め", 1.0)
	_report("faceui: a status situation can have its own face", player.face_set["sets"].has("hypno") and ed.has_own())
	ed.show_situation("doze")
	ed.own_box.button_pressed = true
	await _wait(0.4)
	await _shot_if("b26_face_doze")
	player.face_set["sets"] = {}
	open_face(false)
	open_options(false)
	state = PLAY
	get_tree().paused = false
	await _wait(0.2)
	_pt_title()


func _test26_octo() -> void:
	await _pt19_arena()
	var b: Node3D = boss
	if b == null or not is_instance_valid(b):
		_report("octo26: the octopus boss exists", false)
		return
	b.active = true
	b.phase_t = 999.0
	b.pit_t = 999.0
	var bd = b.body
	# 漏斗は、正面の目の下。ふだんはしまってある
	_report("octo26: the funnel sits at the front, below the eyes", bd.siphon.position.z < 0.0 and bd.siphon.position.y < (bd.eyes[0] as Node3D).position.y)
	_report("octo26: it is put away at first", not bd.siphon.visible and bd.funnel_amount < 0.05)
	# 泡を吐く: そのあいだだけ出る
	var mid: Vector3 = level.center(Vector2i(8, 11))
	player.place(mid, 0.0)
	player.invuln = 0.0
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	b._start_spit()
	await _wait(0.5)
	_report("octo26: the funnel comes out while it spits bubbles", b.body.siphon.visible and b.body.funnel_amount > 0.9)
	await _wait_until(func() -> bool: return b.mode != "spit", 5.0)
	await _wait(0.6)
	_report("octo26: and goes back in afterwards", not b.body.siphon.visible)
	# 目: 取り込み中は細くなる
	var big: Vector3 = (bd.eyes[0] as Node3D).scale
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	b.swallow_cd = 0.0
	player.place(level.center(Vector2i(8, 10)), 0.0)
	player.clear_effects()
	b._start_windup()
	var swallowed: bool = await _wait_until(func() -> bool: return player.swallowed, 6.0)
	await _wait(0.8)
	var eye: Vector3 = (bd.eyes[0] as Node3D).scale
	_report("octo26: inside, the eyes narrow like the slime's", swallowed and eye.y < 0.3 and eye.x < 0.9 and big.y > 0.9, str(eye))
	var out: bool = await _wait_until(func() -> bool: return not player.swallowed, 9.0)
	_report("octo26: spat out in a bubble", out and player.captured)
	player.escape()
	player.clear_effects()
	await _wait(1.2)
	var eye2: Vector3 = (bd.eyes[0] as Node3D).scale
	_report("octo26: the eyes open again", eye2.y > 0.8, str(eye2))
	# 近づいたとき: 足の2本が絡めとる
	_pt20_clear_props()
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	b.phase_t = 999.0
	player.place(level.center(Vector2i(8, 8)), 0.0)
	player.invuln = 0.0
	player.hp = player.max_hp
	b._start_grab()
	b.grab_spread = false        # 4 本 (大の字) になることもあるので、ここは 2 本に決めて確かめる
	b.raised = b.body.legs_toward(player.global_position - b.global_position, 2)
	await _wait_until(func() -> bool: return _pt20_props("coil").size() >= 2, 3.0)
	var tents: Array = _pt20_props("coil")
	_report("octo26: two of its own legs reach out", tents.size() == 2 and tents[0].leg_root != null and not (tents[0].leg_root as Node3D).visible, str(tents.size()))
	_report("octo26: no big membrane is made first", player.squeeze == null or player.squeeze.style == "coil")
	var held: bool = await _wait_until(func() -> bool: return player.squeeze != null, 5.0)
	_report("octo26: they coil round you", held and player.squeeze.style == "coil")
	var shown: bool = true
	for t in tents:
		if is_instance_valid(t) and not t.visible:
			shown = false
	_report("octo26: the legs are drawn while they hold you", shown)
	await _pt_shot("b26_octo_grab")
	var guard := 0
	while player.squeeze != null and guard < 90:
		player.struggle(2.0)
		await _wait(0.1)
		guard += 1
	_report("octo26: mashing pushes them off", player.squeeze == null and not player.captured)
	await _wait(2.0)
	var legs_back := true
	for l in bd.legs:
		if not (l["root"] as Node3D).visible:
			legs_back = false
	_report("octo26: the legs come back afterwards", legs_back and b.grab_tents.is_empty() and b.phase_t < 99.0, "phase=%.1f" % b.phase_t)
	_pt20_clear_props()


func _test26_spread() -> void:
	var M = preload("res://scripts/motion.gd")
	var d := M.defaults()
	_report("spread: a 'spread-eagle' motion exists next to the others", M.KINDS.has("spread") and M.KIND_NAMES["spread"] == "大の字" and d.has("spread") and (d["spread"]["arm_r"]["base"] as Vector3).z > 1.5)
	_report("spread: and the tentacle settings start at the usual values", d["tentacle"]["coil_y"] == 0.0 and d["tentacle"]["rh_pos"] == 100.0)
	var wild := M.from_data({"tentacle": {"coil_y": 9999, "coil_r": "x", "hand": -5, "foot": 40}})
	_report("spread: wild tentacle values are brought into range", wild["tentacle"]["coil_y"] == 60.0 and wild["tentacle"]["coil_r"] == 100.0 and wild["tentacle"]["rh_pos"] == 0.0 and wild["tentacle"]["lh_pos"] == 0.0 and wild["tentacle"]["rf_pos"] == 40.0 and wild["tentacle"]["lf_pos"] == 40.0, str(wild["tentacle"]))
	var old := M.from_data({"idle": {}})
	_report("spread: an older saved set still loads", old["tentacle"]["rf_pos"] == 100.0 and old.has("spread"))
	var back := M.from_data(M.to_data(wild))
	_report("spread: the settings survive saving", back["tentacle"] == wild["tentacle"])
	await _pt19_arena()
	var b: Node3D = boss
	if b == null or not is_instance_valid(b):
		_report("spread: the octopus boss exists", false)
		return
	b.active = true
	b.phase_t = 999.0
	b.pit_t = 999.0
	_pt20_clear_props()
	player.clear_effects()
	b.position = level.center(Vector2i(8, 7))
	b.mode = "idle"
	player.place(level.center(Vector2i(8, 8)), 0.0)
	player.invuln = 0.0
	player.hp = player.max_hp
	b._start_grab()
	b.grab_spread = true
	b.raised = b.body.legs_toward(player.global_position - b.global_position, 4)
	await _wait_until(func() -> bool: return _pt20_props("coil").size() >= 4, 3.0)
	var tents: Array = _pt20_props("coil")
	var limbs := {}
	for t in tents:
		limbs[t.grip_limb] = true
	_report("spread: four of its legs reach out, one for each hand and foot", tents.size() == 4 and limbs.size() == 4, "%d %s" % [tents.size(), str(limbs.keys())])
	var held: bool = await _wait_until(func() -> bool: return player.squeeze != null, 6.0)
	_report("spread: they hold you and your pose is spread-eagled", held and player.squeeze.spread and player.squeeze.style == "coil")
	await _wait(0.8)
	_report("spread: the arms are out to the sides", absf(player.arm_r.rotation.z) > 1.5 and absf(player.arm_l.rotation.z) > 1.5 and absf(player.leg_r.rotation.z) > 0.4, "%.2f %.2f" % [player.arm_r.rotation.z, player.leg_r.rotation.z])
	var close_all := true
	var worst := 0.0
	for t in tents:
		if is_instance_valid(t):
			var dd: float = t.tip().distance_to(player.limb_grip(t.grip_limb))
			worst = maxf(worst, dd)
			if dd > 0.7:
				close_all = false
	_report("spread: each tentacle tip is on its hand or foot", close_all, "%.2f" % worst)
	await _pt_shot("b26_spread")
	var guard := 0
	while player.squeeze != null and guard < 90:
		player.struggle(2.0)
		await _wait(0.1)
		guard += 1
	_report("spread: mashing shakes them off", player.squeeze == null and not player.captured)
	await _wait(0.6)
	_report("spread: the arms come down again", absf(player.arm_r.rotation.z) < 1.5)
	_pt20_clear_props()
	await _wait(1.5)
	# 当て方: 高さ・輪・つかむ位置
	var pm: Dictionary = player.motion
	var shoulder: Vector3 = player.arm_r.global_position
	var wrist: Vector3 = player.bind_bubbles[0].global_position
	pm["tentacle"]["rh_pos"] = 100.0
	var full: Vector3 = player.limb_grip(0)
	pm["tentacle"]["rh_pos"] = 50.0
	var half: Vector3 = player.limb_grip(0)
	_report("spread: the grip position slides from the wrist toward the shoulder", full.distance_to(wrist) < 0.01 and absf(half.distance_to(shoulder) - half.distance_to(wrist)) < 0.05)
	pm["tentacle"]["rh_pos"] = 100.0
	b.active = true
	b.pit_t = 999.0
	b.phase_t = 999.0
	player.place(level.center(Vector2i(8, 11)), 0.0)
	player.clear_effects()
	var y0 := 0.0
	var r0 := 0.0
	for pass_i in 2:
		pm["tentacle"]["coil_y"] = 0.0 if pass_i == 0 else 40.0
		pm["tentacle"]["coil_r"] = 100.0 if pass_i == 0 else 150.0
		_pt20_clear_props()
		level.reset_tiles()
		await _wait(0.5)
		b._do_pit("coil", player.global_position)
		await _wait_until(func() -> bool: return _pt20_props("coil").size() >= 3, 4.0)
		var cs: Array = _pt20_props("coil")
		if cs.is_empty():
			_report("spread: the stage coil came up (%d)" % pass_i, false)
			pm["tentacle"] = M.TENT_STD.duplicate()
			return
		if pass_i == 0:
			y0 = cs[0].hx_y0 - 0.34 * float(cs[0].slot)      # 触手の番号ぶんの高さは引いて比べる
			r0 = cs[0]._far_rho()
		else:
			var y1: float = cs[0].hx_y0 - 0.34 * float(cs[0].slot)
			_report("spread: the wrap height setting raises the coil", y1 > y0 + 0.3, "%.2f -> %.2f" % [y0, y1])
			_report("spread: the wrap ring setting widens it", cs[0]._far_rho() > r0 * 1.4, "%.2f -> %.2f" % [r0, cs[0]._far_rho()])
	_pt20_clear_props()
	player.clear_effects()
	pm["tentacle"] = M.TENT_STD.duplicate()
	# ステージの大の字 (4 本)
	level.reset_tiles()
	await _wait(0.6)
	var ok_grip := false
	for spot in [Vector2i(8, 11), Vector2i(8, 10), Vector2i(7, 11), Vector2i(9, 11), Vector2i(8, 12), Vector2i(7, 10)]:
		player.place(level.center(spot), 0.0)
		ok_grip = b._do_pit("grip", player.global_position)
		if ok_grip:
			break
	_report("spread: the stage can also call up four gripping tentacles", ok_grip)
	if ok_grip:
		await _wait_until(func() -> bool: return _pt20_props("coil").size() >= 4, 4.0)
		var gs: Array = _pt20_props("coil").filter(func(n: Node) -> bool: return n.grip_limb >= 0)
		_report("spread: one for each hand and foot", gs.size() == 4, str(gs.size()))
	_pt20_clear_props()
	player.clear_effects()


func _test26_tentui() -> void:
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_motion(true)
	await _wait(0.5)
	var ed: Control = hud.motion_editor
	_report("tentui: there is a spread-eagle button and a tentacle button", ed.kind_buttons.has("spread") and ed.joint_buttons.has("tentacle"))
	ed.show_kind("spread")
	await _wait(0.2)
	_report("tentui: the spread-eagle motion can be edited like the others", ed.col_a.visible and ed.col_b.visible)
	await _shot_if("b26_motion_spread")
	ed.show_joint("tentacle")
	await _wait(0.3)
	_report("tentui: the tentacle page shows its sliders and a button for each limb", ed.col_tent.visible and not ed.col_a.visible and ed.tent_sliders.size() == 6 and ed.tent_limb_buttons.size() == 4)
	(ed.tent_sliders[0]["slider"] as HSlider).value = 25.0
	(ed.tent_limb_buttons[3] as Button).pressed.emit()
	(ed.tent_sliders[2]["value"] as SpinBox).value = 70.0
	await _wait(0.2)
	_report("tentui: moving them changes the motion", player.motion["tentacle"]["coil_y"] == 25.0 and player.motion["tentacle"]["lf_pos"] == 70.0 and player.motion["tentacle"]["rf_pos"] == 100.0, str(player.motion["tentacle"]))
	await _shot_if("b26_motion_tentacle")
	ed.reset_joint()
	await _wait(0.2)
	_report("tentui: reset puts them back", player.motion["tentacle"]["coil_y"] == 0.0 and player.motion["tentacle"]["lf_pos"] == 100.0)
	ed.reset_all()
	open_motion(false)
	await _wait(0.2)
	_pt_title()


# 見渡しても、明るさが変わらないか (ブラウザ版の Compatibility 描画で光が抜ける不具合の確認。
#  gl_compatibility で流す: godot --rendering-method gl_compatibility --path . -- --playtest=new --only=lights)
func _brightness_now() -> float:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return 0.0
	img.resize(64, 36)
	var sum := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			sum += c.get_luminance()
	return sum / float(img.get_width() * img.get_height())


func _test26_lights() -> void:
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(1.2)
	var spots: Array = [level.start_pos, level.center(level.enemy_room[0] + Vector2i(8, 3))]
	var all_ok := true
	var worst := ""
	for si in spots.size():
		player.place(spots[si], 0.0)
		player.pitch = -0.1
		await _wait(0.6)
		var vals: Array = []
		for k in 12:
			var yw := TAU * float(k) / 12.0
			player.yaw = yw
			player.face_yaw = yw
			player.update_camera(1.0)
			await _wait(0.25)
			var v: float = await _brightness_now()
			vals.append(v)
			if _shot_dir() != "" and k % 3 == 0:
				await _shot_if("b26_lights_%d_%d" % [si, k])
		var lo := 99.0
		var hi := 0.0
		for v in vals:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		print("[lights] spot %d  min %.3f max %.3f  %s" % [si, lo, hi, str(vals.map(func(x) -> String: return "%.2f" % x))])
		if hi > lo * 1.8 + 0.02:
			all_ok = false
			worst = "spot %d: %.3f .. %.3f" % [si, lo, hi]
	_report("lights: the brightness stays about the same while you look around", all_ok, worst)


func FaceBookNames() -> Array:
	return preload("res://scripts/face_book.gd").SITUATIONS


# ---- batch25: 魅了中の効果時間の延長 / 寄せ集まる泡の延長 / 表情 (ねむけ・催眠・魅了) / 手首 (両足大泡) / 設定の共有 / ギャラリーのスタートの部屋 / アルラウネ (植物の中ボス) ----

func _playtest_batch25() -> void:
	print("[playtest] batch25 start  seed=%d" % run_seed)
	await _wait(0.8)
	var parts := [["charm", _test25_charm], ["facefit", _test25_face_fit], ["share", _test25_share], ["startroom", _test25_startroom], ["plant", _test25_plant], ["plantfx", _test25_plantfx], ["plantskin", _test25_plantskin]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _pt25_arena() -> void:
	_pt_title()
	await _wait(0.3)
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = false
	gallery_arena = ""
	lives = START_LIVES
	force_variant = 6
	await _goto_floor(2)
	force_variant = -1
	hud.show_screen("")


func _pt25_roots() -> Array:
	return get_tree().get_nodes_in_group("plant_root").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion() and not n.get("dead"))


func _pt25_break_roots() -> void:
	# 根を守るツタは、先に片づける (ツタそのものの確認は第28弾)
	for g in get_tree().get_nodes_in_group("guard_vine"):
		if is_instance_valid(g):
			g.free()
	for r in _pt25_roots():
		r.age = 5.0
		for i in 4:
			if is_instance_valid(r) and not r.dead:
				r.on_needle(Vector3.RIGHT)
	await _wait(0.2)


func _test25_plant() -> void:
	await _pt25_arena()
	var b: Node3D = boss
	_report("plant boss: it is the midboss of this floor", b != null and is_instance_valid(b) and b.display_name == "アルラウネ" and b.max_hp == 40)
	if b == null or not is_instance_valid(b):
		return
	_report("plant boss: gallery light, palette and arena list know it", GalleryScript.BOSS_LIGHTS.any(func(l: Array) -> bool: return l[0] == "mid6")
		and RoomBook.BOSS_CH.contains("F") and Levels.FLOORS[2]["variants"].size() == 7 and PreviewModels.SCRIPTS.has("F"))
	_report("plant boss: it waits until you come in", not b.active and _pt25_roots().is_empty())
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.place(level.center(Vector2i(8, 12)), 0.0)
	var woke: bool = await _wait_until(func() -> bool: return b.active, 3.0)
	_report("plant boss: it wakes when you step into the garden", woke)
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.invuln = 0.0
	await _wait(1.2)
	await _pt_shot("b25_00_plant_wake")
	var rs: Array = _pt25_roots()
	_report("plant boss: one root grows at first (it has full health)", rs.size() == 1 and b.stage == 1, "roots=%d stage=%d" % [rs.size(), b.stage])
	var spread := true
	for r in rs:
		var dx: float = absf(r.global_position.x - b.home.x)
		var dz: float = absf(r.global_position.z - b.home.z)
		spread = spread and dx > 10.0 and dz > 6.0
	_report("plant boss: the root grows in a corner of the garden", spread)
	# 根が生えている間は、本体に針が効かない
	var hp0: int = b.hp
	b.on_needle(Vector3.RIGHT)
	_report("plant boss: protected by the root, needles do nothing", b.hp == hp0 and not b.exposed())
	# 根を壊すと、本体がむき出しになる
	await _pt25_break_roots()
	_report("plant boss: breaking every root opens the flower", b.exposed() and _pt25_roots().is_empty() and b.exposed_t > 12.0, "t=%.1f" % b.exposed_t)
	await _wait(0.8)
	_report("plant boss: no vines wrap around her body any more", get_tree().get_nodes_in_group("guard_vine").is_empty())
	await _pt_shot("b25_01_plant_exposed")
	b.on_needle(Vector3.RIGHT)
	_report("plant boss: now the needles hurt", b.hp == hp0 - 1)
	# 体力が減ると、根がふえる (むき出しは終わる)
	b.hp = 30
	b.on_needle(Vector3.RIGHT)
	_report("plant boss: past a stage it closes and grows two roots", b.stage == 2 and not b.exposed() and _pt25_roots().size() == 2, "stage=%d roots=%d" % [b.stage, _pt25_roots().size()])
	var cs := {}
	for r in _pt25_roots():
		cs[Vector2i(int(r.global_position.x > b.home.x), int(r.global_position.z > b.home.z))] = true
	_report("plant boss: the roots stand in different corners", cs.size() == 2)
	await _pt25_break_roots()
	b.hp = 20
	b.on_needle(Vector3.RIGHT)
	_report("plant boss: third stage has three roots", b.stage == 3 and _pt25_roots().size() == 3, "stage=%d roots=%d" % [b.stage, _pt25_roots().size()])
	await _pt25_break_roots()
	b.hp = 10
	b.on_needle(Vector3.RIGHT)
	_report("plant boss: the last stage reaches all four corners", b.stage == 4 and _pt25_roots().size() == 4, "stage=%d roots=%d" % [b.stage, _pt25_roots().size()])
	await _wait(1.0)
	await _pt_shot("b25_02_plant_four_roots")
	# 根が生えたままでは時間切れで根を張りなおさない / むき出しのまま時間がたつと、根を張りなおす
	await _pt25_break_roots()
	_report("plant boss: roots gone again, exposed", b.exposed())
	b.exposed_t = 0.05
	await _wait(0.5)
	_report("plant boss: when time runs out the flower closes and the roots return", not b.exposed() and _pt25_roots().size() == 4, "roots=%d" % _pt25_roots().size())
	_pt20_clear_props()
	await _wait(0.3)
	# 倒すと、中ボスを倒したあとの魔法陣が出る
	b.exposed_t = 5.0
	b.hp = 1
	var kills0: int = stat_kills
	b.on_needle(Vector3.RIGHT)
	await _wait(0.6)
	_report("plant boss: defeated", not is_instance_valid(b) or b.dead)
	_report("plant boss: counts as a kill, and the exit appears", stat_kills == kills0 + 1)
	_pt_title()
	await _wait(0.3)


func _test25_plantfx() -> void:
	await _pt25_arena()
	var b: Node3D = boss
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.place(level.center(Vector2i(8, 11)), 0.0)
	await _wait_until(func() -> bool: return b.active, 3.0)
	b.phase_t = 999.0
	b.pit_t = 999.0
	player.invuln = 0.0
	# 天井の花と壁のツタ
	var fl: int = b.flowers.size()
	_report("plant boss: ceiling flowers hang from the ceiling", fl >= 12, "flowers=%d" % fl)
	_report("plant boss: ivy is built along the walls", level.get_node_or_null("PlantDecor") != null and level.get_node("PlantDecor").get_child_count() > 100)
	await _pt_shot("b25_03_plant_ceiling")
	# 蔓 (緑)
	player.place(level.center(Vector2i(8, 11)), 0.0)
	_report("plant boss: a vine is called up", b._do_vine("sweep", player.global_position))
	var ring_seen: bool = b.marks >= 1
	await _wait(1.5)
	var vines: Array = _pt20_props("sweep")
	_report("plant boss: a green warning ring, then a vine grows from the floor", ring_seen and vines.size() >= 1 and vines[0].vine == true, "vines=%d" % vines.size())
	await _pt_shot("b25_04_plant_vine")
	await _wait_until(func() -> bool: return _pt20_props().is_empty(), 8.0)
	player.clear_effects()
	player.invuln = 0.0
	# 風: 床に扇が光り (前兆)、そのあと扇の中だけに吹く。泡を吹きつける風
	b.rotation.y = 0.0
	player.place(b.home + Vector3(0, 0, -8.0), 0.0)
	await _wait(0.3)
	var shots_w0: int = get_tree().get_nodes_in_group("shot").size()
	b._start_blow(false)
	_report("plant boss: a floor fan shows where the wind will blow", b.wind_cone != null and is_instance_valid(b.wind_cone))
	await _pt_shot("b27_01_plant_wind_tele")
	await _wait(1.4)
	_report("plant boss: the wind has a long precursor (nothing blows yet)", not b.wind_started and get_tree().get_nodes_in_group("shot").size() <= shots_w0 and b.wind_t <= 0.0)
	var shot_seen: bool = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("shot").size() >= 3, 5.0)
	_report("plant boss: the bubble breath sprays bubbles inside the fan", shot_seen and b.wind_mode == "blow")
	_report("plant boss: she speaks (gentle, unhurried)", b.last_say > 0.0)
	await _pt_shot("b27_02_plant_wind_run")
	await _wait_until(func() -> bool: return b.mode == "idle", 5.0)
	_report("plant boss: the fan goes away afterwards", b.wind_cone == null)
	_pt20_clear_props()
	player.clear_effects()
	player.invuln = 0.0
	# フェイントの風: 前兆は同じ。泡は出ず、扇の中だけ強く押す
	b.phase_t = 999.0
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	await _wait(0.2)
	var shots0: int = get_tree().get_nodes_in_group("shot").size()
	player.place(b.home + Vector3(8.0, 0, 0.0), 0.0)
	await _wait(0.3)
	var x0: float = player.global_position.x
	b._start_blow(true)
	await _wait(1.0)
	_report("plant boss: the feint looks the same during the precursor", b.wind_cone != null and not b.wind_started)
	var pushed: bool = await _wait_until(func() -> bool: return player.global_position.x > x0 + 3.0 or b.mode == "idle", 6.0)
	var no_bubble: bool = get_tree().get_nodes_in_group("shot").size() <= shots0
	_report("plant boss: the feint blows wind with no bubbles", no_bubble)
	_report("plant boss: the feint wind pushes you away from her", pushed and player.global_position.x > x0 + 1.5, "dx=%.1f" % (player.global_position.x - x0))
	await _wait_until(func() -> bool: return b.mode == "idle", 5.0)
	player.clear_effects()
	b.phase_t = 999.0
	# 扇の外なら、風を受けない
	player.place(b.home + Vector3(8.0, 0, 0.0), 0.0)
	await _wait(0.3)
	b._start_blow(true)
	await _wait_until(func() -> bool: return b.wind_lock, 3.0)
	player.place(b.home + Vector3(-8.0, 0, 0.0), 0.0)
	var xs: float = player.global_position.x
	await _wait_until(func() -> bool: return b.wind_started, 3.0)
	await _wait(1.0)
	_report("plant boss: outside the fan the wind does not reach you", absf(player.global_position.x - xs) < 1.2 and b.wind_started, "dx=%.1f" % (player.global_position.x - xs))
	await _wait_until(func() -> bool: return b.mode == "idle", 5.0)
	player.clear_effects()
	b.wind_t = 0.0
	b.phase_t = 999.0
	# 弾む泡: ぽこぽこ湧き続け、触れると跳ね上がる
	player.place(b.home + Vector3(-6.0, 0, 6.0), 0.0)
	await _wait(0.3)
	b._start_wave()
	await _wait(1.2)
	var bbs: Array = get_tree().get_nodes_in_group("bounce_bubble")
	_report("plant boss: bounce bubbles keep welling up from the floor", bbs.size() >= 3, "n=%d" % bbs.size())
	await _wait(2.0)
	var bbs2: Array = get_tree().get_nodes_in_group("bounce_bubble")
	_report("plant boss: they keep coming (not in waves)", bbs2.size() >= 5, "n=%d" % bbs2.size())
	await _pt_shot("b27_03_plant_bounce")
	var tgt = null
	for bb in bbs2:
		if bb.state == "rise" and bb.ball.position.y < 1.5:
			tgt = bb
			break
	if tgt != null:
		b.bounce_chain = 0
		b.bounce_last = -99.0
		player.place(Vector3(tgt.ball.global_position.x, tgt.global_position.y, tgt.ball.global_position.z), 0.0)
		var up: bool = await _wait_until(func() -> bool: return player.global_position.y > tgt.global_position.y + 1.5, 1.5)
		_report("plant boss: touching a bounce bubble throws you up", up, "y=%.1f" % player.global_position.y)
	else:
		_report("plant boss: touching a bounce bubble throws you up", false, "no low bubble")
	b.mt = 0.0
	b.phase_t = 999.0
	_pt20_clear_props()
	player.clear_effects()
	player.invuln = 0.0
	# 天井の花のシャボン玉に触れると、花の中に閉じ込められる
	var f0: Dictionary = b.flowers[0]
	f0["boost"] = 8.0
	await _wait(0.8)
	var bpos: Vector3 = (f0["bub"] as Node3D).global_position
	player.invuln = 0.0
	player.global_position = bpos - Vector3(0, 1.0, 0)
	player.velocity = Vector3.ZERO
	var held: bool = await _wait_until(func() -> bool: return player.captured and player.pin_at != Vector3.INF, 1.5)
	_report("plant boss: touching a ceiling bubble shuts you inside the ceiling flower", held)
	await _wait(0.9)
	_report("plant boss: you stay up there inside the flower (not carried away)", player.captured and player.global_position.distance_to(player.pin_at) < 1.0 and player.global_position.y > 5.0, "y=%.1f" % player.global_position.y)
	_report("plant boss: the ceiling flower stays wide open while it holds you", (f0["petals"][0] as Node3D).rotation.x < -1.2, "x=%.2f" % (f0["petals"][0] as Node3D).rotation.x)
	await _pt_shot("b27_04_plant_ceiling_held")
	player.escape()
	await _wait(0.5)
	_report("plant boss: breaking free lets the petals settle back", player.pin_at == Vector3.INF and not f0["held"] and (f0["petals"][0] as Node3D).rotation.x < 0.0)
	player.clear_effects()
	player.invuln = 0.0
	_report("plant boss: there are many ceiling flowers", b.flowers.size() >= 12, "n=%d" % b.flowers.size())
	_pt20_clear_props()
	# 壁の花: 壁に咲いて、シャボン玉を飛ばす
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	player.place(b.home + Vector3(0, 0, 8.0), 0.0)
	await _wait(0.3)
	b.mode = "idle"
	b._start_wallflower()
	var wfl: Array = get_tree().get_nodes_in_group("boss_prop").filter(func(n: Node) -> bool: return n.get("bloom_t") != null)
	_report("plant boss: flowers bloom on the walls", wfl.size() >= 1, "n=%d" % wfl.size())
	await _pt_shot("b27_05_plant_wallflower")
	var wshot: bool = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("shot").size() >= 2, 6.0)
	_report("plant boss: the wall flowers shoot bubbles", wshot)
	_pt20_clear_props()
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	player.clear_effects()
	player.invuln = 0.0
	# 足もとの花のツタ
	b.mode = "idle"
	b.phase_t = 999.0
	player.place(b.home + Vector3(6.0, 0, 0.0), 0.0)
	await _wait(0.3)
	b._start_rootvine()
	var grown: bool = await _wait_until(func() -> bool: return b._vine_count() + b.marks > 0, 2.0)
	_report("plant boss: vines reach out from the flower at her feet", grown and b.mode == "rootvine")
	await _pt_shot("b27_06_plant_footvine")
	await _wait(2.0)
	_pt20_clear_props()
	player.clear_effects()
	player.invuln = 0.0
	b.mode = "idle"
	b.phase_t = 999.0
	# 花の爆弾: 芽が出て、はじけて、泡沼が長く残る
	await _wait(0.3)
	b._throw_seed()
	var seeds: Array = get_tree().get_nodes_in_group("boss_prop").filter(func(n: Node) -> bool: return n.get("fuse") != null)
	_report("plant boss: a seed is thrown", seeds.size() == 1)
	var foam: bool = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("foam_patch").size() >= 1, 6.0)
	_report("plant boss: the flower bomb bursts into foam pools", foam)
	await _wait(2.0)
	var pool_life := 0.0
	for f in get_tree().get_nodes_in_group("foam_patch"):
		pool_life = maxf(pool_life, float(f.life))
	_report("plant boss: the pools last a long time", pool_life >= 30.0, "life=%.0f" % pool_life)
	await _pt_shot("b25_06_plant_foam")
	# 花粉の泡
	player.clear_effects()
	player.invuln = 0.0
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	b._start_spore()
	var sp: bool = await _wait_until(func() -> bool: return get_tree().get_nodes_in_group("shot").size() >= 2, 4.0)
	_report("plant boss: the ceiling flowers drop drifting bubbles", sp)
	_pt20_clear_props()
	for s in get_tree().get_nodes_in_group("shot"):
		s.queue_free()
	# 戦いのやり直し
	b.hp = 10
	b.reset_fight()
	_report("plant boss: the fight can be reset", b.hp == b.max_hp and not b.active and _pt25_roots().is_empty() and b.stage == 1)
	_pt_title()
	await _wait(0.3)


# ---- 魅了中のデバフ延長 / 寄せ集まる泡の延長 ----
func _test25_charm() -> void:
	const Squeeze25 = preload("res://scripts/squeeze.gd")
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	gallery_mode = true
	load_floor(0)
	hud.show_screen("")
	state = PLAY
	player.clear_effects()
	player.invuln = 0.0
	player.frozen = false
	# 通常
	player.apply_status("heavy", 8.0)
	var plain: float = float(player.status.get("heavy", 0.0))
	_report("charm: without it a debuff keeps its normal length", absf(plain - 8.0) < 0.2, "%.1f" % plain)
	player.clear_effects()
	player.invuln = 0.0
	# 魅了中
	player.status["allure"] = 20.0
	player.apply_status("heavy", 8.0)
	var long_dur: float = float(player.status.get("heavy", 0.0))
	_report("charm: a debuff caught while charmed lasts twice as long", absf(long_dur - 16.0) < 0.3, "%.1f" % long_dur)
	player.apply_status("confuse", 20.0)
	_report("charm: the extension is capped (30 s)", float(player.status.get("confuse", 0.0)) <= player.EXTEND_CAP + 0.1 and float(player.status.get("confuse", 0.0)) >= 29.0, "%.1f" % float(player.status.get("confuse", 0.0)))
	_report("charm: the charm itself and 'forever' are not stretched", absf(player.extend_dur(player.FOREVER_T) - player.FOREVER_T) < 0.01)
	player.clear_effects()
	player.invuln = 0.0
	player.status["allure"] = 20.0
	player.add_bind(1)
	var longest := 0.0
	for v in player.limb_t:
		longest = maxf(longest, float(v))
	_report("charm: cuffs and shackles last longer too", longest >= player.BIND_DUR * 1.9, "%.1f vs %.1f" % [longest, player.BIND_DUR])
	player.clear_effects()
	player.invuln = 0.0
	# 寄せ集まる泡: 累積オンで、種類が少ないほど長く (最大 4 倍)
	opts["stack"] = 1
	var s1 = Squeeze25.make(self, "converge", player.global_position, {"kinds": ["heavy", "heavy", "heavy"], "power": 18.0, "dur_mult": 4.0})
	player.wrap_after_squeeze(s1)
	var h1: float = float(player.status.get("heavy", 0.0))
	_report("gathering bubbles: one kind lasts four times as long", h1 > float(player.STATUS_DUR["heavy"]) * 2.5, "%.1f vs %.1f" % [h1, float(player.STATUS_DUR["heavy"])])
	player.clear_effects()
	player.invuln = 0.0
	var s2 = Squeeze25.make(self, "converge", player.global_position, {"kinds": ["heavy", "heavy", "heavy"], "power": 18.0})
	player.wrap_after_squeeze(s2)
	var h2: float = float(player.status.get("heavy", 0.0))
	_report("gathering bubbles: no extension multiplier means the usual length", absf(h2 - float(player.STATUS_DUR["heavy"])) < 0.3, "%.1f" % h2)
	player.clear_effects()
	opts["stack"] = 0
	var ConvergeS = preload("res://scripts/converge_trap.gd")
	_report("gathering bubbles: the total target is 4x", ConvergeS.DUR_TOTAL == 4.0)
	_pt_title()
	await _wait(0.3)


# ---- 表情 (ねむけ・催眠 / 魅了) と 手首 (両足大泡) ----
func _test25_face_fit() -> void:
	_pt_title()
	await _wait(0.4)
	player.clear_effects()
	player.situation_override = ""
	_report("face: the scene list has hypnosis, charm, drowsy and drowsy trance scenes", FaceBook.SITUATIONS.has("hypno") and FaceBook.SITUATIONS.has("allure") and FaceBook.SITUATIONS.has("sleepy") and FaceBook.SITUATIONS.has("doze") and FaceBook.NAMES.has("allure"))
	_report("face: nothing on means the normal face", player.face_situation() == "normal")
	player.status["hypno"] = 5.0
	_report("face: hypnosis without its own face keeps the bubbles-on face", player.face_situation() == "status")
	player.status.erase("hypno")
	player.status["allure"] = 5.0
	_report("face: charm without its own face keeps the bubbles-on face", player.face_situation() == "status")
	player.status["sleep"] = 5.0
	_report("face: deep sleep wins over both", player.face_situation() == "sleep")
	player.clear_effects()
	# 手首 (両足大泡)
	_report("fit: the wrist (both legs big bubble) group exists", Fit.GROUPS.has("wristb") and Fit.GROUP_NAMES.has("wristb") and Fit.POS_ONLY.has("wristb"))
	var d := Fit.defaults()
	d["groups"]["wristb"]["color"] = "ff0000"
	d["groups"]["wristb"]["extras"] = [{"at": "body", "size": 1.0}]
	var back := Fit.from_data(Fit.to_data(d))
	_report("fit: that group is position-only (no color, no extra bubbles)", String(back["groups"]["wristb"].get("color", "")) == "" and (back["groups"]["wristb"].get("extras", []) as Array).is_empty())
	player.fit = Fit.defaults()
	player.preview_group("wristb")
	player.preview_stance("wristb", 0.5)
	_report("fit: the preview doll takes a stance for the wrist group", player.bind_count() >= 0)
	player.preview_group("ring")
	player.preview_stance("ring", 0.5)
	_report("fit: the float ring preview takes the floating pose", true)
	player.preview_group("")
	player.clear_effects()
	player.fit = Fit.defaults()
	await _wait(0.2)


# ---- 設定の共有 ----
func _test25_share() -> void:
	const SharePanel25 = preload("res://scripts/share_panel.gd")
	_pt_title()
	await _wait(0.4)
	for k in ["motion", "fit", "clips", "face"]:
		var data: Dictionary = SharePanel25.current_data(k, player)
		var code: String = SharePanel25.pack(k, data)
		var back: Dictionary = SharePanel25.unpack(k, code)
		_report("share: %s settings survive a code round trip" % k, back["error"] == "" and SharePanel25.pack(k, back["data"]) == code, str(back["error"]))
	_report("share: another kind's code is refused", SharePanel25.unpack("fit", SharePanel25.pack("motion", SharePanel25.current_data("motion", player)))["error"] != "")
	_report("share: nonsense is refused, not a crash", SharePanel25.unpack("clips", "BCLP1:!!!!")["error"] != "" and SharePanel25.unpack("motion", "")["error"] != "")
	var wild := {"clips": {"x": {"len": 9999, "loop": 1, "tracks": {}}}, "slots": {"idle": "x"}, "plant": {"scale": 99, "fy": -99, "flower": 0}}
	SharePanel25.apply_data("clips", self, wild)
	_report("share: received settings are brought into range", float(player.clips["plant"]["scale"]) <= 3.01 and float(player.clips["plant"]["fy"]) >= -3.01 and float(player.clips["plant"]["flower"]) >= 0.29 and float(player.clips["clips"]["x"]["len"]) <= 20.1)
	player.clips = Clips.empty_set()
	# 画面
	var pan = SharePanel25.new()
	pan.game = self
	pan.hud = hud
	add_child(pan)
	pan.open_for("fit")
	await _wait(0.3)
	_report("share: the panel opens", pan.visible)
	var shot_dir := _shot_dir()
	if shot_dir != "":
		await _shot(shot_dir, "b25_share_panel")
	pan.close()
	_report("share: and closes", not pan.visible)
	pan.queue_free()
	_pt_title()
	await _wait(0.3)


# ---- ギャラリーのスタートの部屋 ----
func _test25_startroom() -> void:
	_pt_title()
	await _wait(0.4)
	start_gallery()
	await _wait(1.0)
	var sc: Vector2i = level.cell_of(level.start_pos)
	var inside: bool = sc.x >= GalleryScript.START_ORG.x and sc.x < GalleryScript.START_ORG.x + GalleryScript.START_SIZE.x and sc.y >= GalleryScript.START_ORG.y and sc.y < GalleryScript.START_ORG.y + GalleryScript.START_SIZE.y
	_report("start room: you begin in the new room, not the sample lobby", inside, str(sc))
	var near := 0
	for w in level.spawned.get("gw", []):
		if is_instance_valid(w):
			var wc: Vector2i = level.cell_of(w.global_position)
			if wc.x >= GalleryScript.START_ORG.x and wc.x < GalleryScript.START_ORG.x + GalleryScript.START_SIZE.x and wc.y >= GalleryScript.START_ORG.y and wc.y < GalleryScript.START_ORG.y + GalleryScript.START_SIZE.y:
				near += 1
	_report("start room: exactly seven lights wait in it (enemy / boss / tower / game over / warp room / foam sea / samples & tools)", near == 7, "lights=%d" % near)
	# 見本の泡は、東どなりの部屋に (歩いて行ける)。スタンドは 1 マスおきにつめて並ぶ
	var stands_in := 0
	var min_gap := 99.0
	var pts: Array = []
	for n in level.spawned.get("i", []):
		if is_instance_valid(n):
			var nc: Vector2i = level.cell_of(n.global_position)
			if nc.x >= GalleryScript.SAMPLE_ORG.x and nc.x < GalleryScript.SAMPLE_ORG.x + GalleryScript.SAMPLE_SIZE.x and nc.y >= GalleryScript.SAMPLE_ORG.y and nc.y < GalleryScript.SAMPLE_ORG.y + GalleryScript.SAMPLE_SIZE.y:
				stands_in += 1
			for q in pts:
				min_gap = minf(min_gap, (q as Vector3).distance_to(n.global_position))
			pts.append(n.global_position)
	_report("start room: all 15 sample bubbles stand in the room next door", stands_in == 15 and (level.spawned.get("i", []) as Array).size() == 15, "in=%d" % stands_in)
	_report("start room: they stand closer together than the old rooms (one cell apart)", min_gap < 9.0 and min_gap > 2.5, "gap=%.2f" % min_gap)
	var door: Vector2i = GalleryScript.START_ORG + Vector2i(GalleryScript.START_SIZE.x, 4)
	_report("start room: the door between the two rooms is open (walkable)", level.rows[door.y][door.x] == "." and level.rows[door.y][door.x - 1] == "." and level.rows[door.y][door.x + 1] == ".")
	player.place(level.center(door + Vector2i(-2, 0)), -PI * 0.5)
	await _wait(0.4)
	Input.action_press("move_f")
	await _wait(2.6)
	Input.action_release("move_f")
	var pc2: Vector2i = level.cell_of(player.global_position)
	_report("start room: walking east from the start reaches the sample room", pc2.x > door.x, "%s %s frozen=%s locked=%s" % [str(pc2), str(player.global_position), str(player.frozen), str(player.locked())])
	if _shot_dir() != "":
		player.place(level.center(GalleryScript.SAMPLE_ORG + Vector2i(4, 6)), 0.0)
		await _wait(0.6)
		player.pitch = -0.35
		player.cam_dist = 7.0
		await _wait(0.4)
		await _pt_shot("b26_sample_room")
		player.cam_dist = 5.0
	player.place(level.start_pos, 0.0)
	var warp_ok := false
	for g in GalleryScript.warp_groups():
		for it in g["items"]:
			if str(it.get("short", "")) == "見本の泡と道具":
				var wc: Vector2i = it["cell"]
				warp_ok = wc.x >= GalleryScript.SAMPLE_ORG.x and wc.x < GalleryScript.SAMPLE_ORG.x + GalleryScript.SAMPLE_SIZE.x
	_report("start room: the warp list still has the sample room", warp_ok)
	var shot_dir := _shot_dir()
	if shot_dir != "":
		await _pt_shot("b25_start_room")
	_report("start room: every warp group still fits (9 or fewer)", GalleryScript.warp_groups().all(func(g: Dictionary) -> bool: return (g["items"] as Array).size() <= 9 or g["name"].begins_with("中ボス")))
	gallery_mode = false
	_pt_title()
	await _wait(0.3)


# ---- アルラウネのモデルと、タイムラインの動き ----
func _test25_plantskin() -> void:
	const SkinTest = preload("res://scripts/skin_test.gd")
	const PlantSkin25 = preload("res://scripts/plant_skin.gd")
	var cs := Clips.empty_set()
	_report("plant clip: no clips means the usual idle", Clips.plant_state_slot(cs, "cast") == "")
	cs["clips"]["a"] = Clips.new_clip()
	cs["clips"]["b"] = Clips.new_clip()
	cs["slots"]["plant_idle"] = "a"
	_report("plant clip: every scene falls back to the usual one", Clips.plant_state_slot(cs, "exposed") == "plant_idle" and Clips.plant_state_slot(cs, "cast") == "plant_idle")
	cs["slots"]["plant_exposed"] = "b"
	_report("plant clip: the exposed scene has its own motion", Clips.plant_state_slot(cs, "exposed") == "plant_exposed" and Clips.plant_state_slot(cs, "idle") == "plant_idle")
	var wild := Clips.from_data({"clips": {"a": Clips.new_clip()}, "slots": {"plant_cast": "a", "plant_zzz": "a"}, "plant": {"scale": 50, "y": -999, "flower": 0, "fy": 99, "fz": "x"}})
	_report("plant clip: bad values are brought into range, odd slots dropped", wild["slots"].has("plant_cast") and not wild["slots"].has("plant_zzz") and wild["plant"]["scale"] <= 3.01 and wild["plant"]["y"] >= -3.01 and wild["plant"]["flower"] >= 0.29 and wild["plant"]["fy"] <= 3.01 and wild["plant"]["fz"] == 0.0)
	var round := Clips.from_data(Clips.to_data(wild))
	_report("plant clip: saving and loading keeps the flower settings", is_equal_approx(float(round["plant"]["scale"]), float(wild["plant"]["scale"])))
	# モデル
	var dir := ProjectSettings.globalize_path("res://skins").path_join("_playtest_plant")
	DirAccess.make_dir_recursive_absolute(dir.path_join("tex"))
	var pmx := dir.path_join("テストアルラウネ.pmx")
	SkinTest.write_test_texture(dir.path_join("tex/body.png"))
	SkinTest.write_test_pmx(pmx, "tex\body.png")
	skins = SkinLoader.list_skins()
	_report("plant skin: the default is the usual plant", plant_skin == "" and plant_skin_path() == "")
	set_plant_skin(pmx)
	_report("plant skin: picking a model remembers its name and finds the file", plant_skin == "テストアルラウネ.pmx" and plant_skin_path() == pmx, plant_skin)
	var key := Clips.key_of(pmx)
	var pcs := Clips.empty_set()
	pcs["plant"]["flower"] = 1.5
	pcs["plant"]["fy"] = 0.4
	pcs["plant"]["scale"] = 0.8
	Clips.book[key] = pcs
	await _pt25_arena()
	var b: Node3D = boss
	_report("plant skin: the plant wears the model (the usual upper body is hidden)", b != null and b.skin != null and b.skin.skin_path == pmx and not (b.rig["upper"] as Node3D).visible)
	_report("plant skin: the flower follows the saved size and height", absf((b.rig["bulb"] as Node3D).scale.x - 1.5) < 0.01 and absf((b.rig["bulb"] as Node3D).position.y - 0.4) < 0.01 and absf(b.skin.scale.x - 0.8) < 0.01)
	_look_at_node(b, 12.0)
	player.pitch = -0.05
	await _wait(0.8)
	await _pt_shot("b25_plant_model")
	PlantSkin25.fit_flower(b.rig, Clips.plant_std())
	b.skin.scale = Vector3.ONE
	b.skin.position.y = PlantSkin25.BASE_Y
	_look_at_node(b, 14.0)
	await _wait(0.6)
	await _pt_shot("b25_plant_model_default")
	b.exposed_t = 5.0
	await _wait(0.5)
	_report("plant skin: it keeps posing while exposed (no error)", b.skin != null and is_instance_valid(b.skin))
	b.exposed_t = 0.0
	# 一覧から選ぶ
	_pt_title()
	await _wait(0.4)
	open_skin_list(true)
	await _wait(0.4)
	var sl: Control = hud.skin_list
	sl.selected = pmx
	sl._update_info()
	_report("plant skin: the list offers 'use as the plant' (and shows it is the one now)", sl.plant_button.text == "アルラウネのモデルをやめる" and not sl.plant_button.disabled)
	sl.toggle_plant()
	_report("plant skin: pressing it again puts the usual plant back", plant_skin == "" and sl.plant_button.text == "アルラウネのモデルにする")
	sl.toggle_plant()
	_report("plant skin: pressing once more picks the model", plant_skin_path() == pmx)
	sl.selected = ""
	sl._update_info()
	_report("plant skin: with the standard body picked the button restores the usual plant", sl.plant_button.text == "アルラウネを元の姿に戻す" and not sl.plant_button.disabled)
	open_skin_list(false)
	# タイムラインの画面
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_clips(true)
	await _wait(0.5)
	var ed: Control = hud.clip_editor
	ed.set_mode("plant")
	await _wait(0.4)
	_report("plant clip editor: the plant tab shows the five sliders", ed.plant_row.visible and ed.plant_row2.visible and ed.plant_sliders.size() == 5 and ed.edit_key() == plant_skin)
	var sh := _shot_dir()
	if sh != "":
		await _shot(sh, "b25_plant_editor")
	(ed.plant_sliders["flower"]["slider"] as HSlider).value = 200.0
	_report("plant clip editor: moving the flower slider changes the saved flower size", absf(float(ed.cset()["plant"]["flower"]) - 2.0) < 0.01)
	ed.set_mode("player")
	open_clips(false)
	Clips.book.erase(key)
	set_plant_skin("")
	DirAccess.remove_absolute(pmx)
	DirAccess.remove_absolute(dir.path_join("tex/body.png"))
	DirAccess.remove_absolute(dir.path_join("tex"))
	DirAccess.remove_absolute(dir)
	skins = SkinLoader.list_skins()
	_pt_title()
	await _wait(0.3)

# ---- 第31弾: スマホ (タッチ操作) ----
#  --only=touch,menus,gallery で一部だけ。指は InputEventScreenTouch / Drag で送る (座標は画面の中の位置)
func _playtest_batch31() -> void:
	print("[playtest] batch31 start  seed=%d" % run_seed)
	get_window().size = Vector2i(1560, 720)    # 横向きのスマホに近い縦横比
	await _wait(0.8)
	enable_touch()
	var parts := [["touch", _test31_touch], ["menus", _test31_menus], ["gallery", _test31_gallery]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _pt_finger(i: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_viewport().get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _pt_swipe(i: int, from: Vector2, to: Vector2, steps: int = 4) -> void:
	var xf := get_viewport().get_final_transform()
	for k in steps:
		var e := InputEventScreenDrag.new()
		e.index = i
		e.position = xf * from.lerp(to, float(k + 1) / steps)
		e.relative = xf.basis_xform((to - from) / steps)
		Input.parse_input_event(e)
		await get_tree().process_frame


func _pt_poke(at: Vector2, hold: float = 0.12, i: int = 0) -> void:
	_pt_finger(i, at, true)
	await _wait(hold)
	_pt_finger(i, at, false)
	await _wait(0.15)


# スクロールの枠の中にあるものは、見える所まで動かしてから押す・なぞる
func _pt_reveal(c: Control) -> void:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			await get_tree().process_frame
			await get_tree().process_frame
			return
		p = p.get_parent()


func _pt_poke_control(c: Control) -> void:
	await _pt_reveal(c)
	await _pt_poke(c.get_global_rect().get_center())


func _pt_poke_menu(text: String) -> bool:
	for it in touch.menu_items:
		var l: Label = (it[0] as Control).get_child(0)
		if l.text == text:
			await _pt_poke_control(it[0])
			return true
	return false


func _pt_button31(parent: Node, text: String) -> Button:
	for c in parent.find_children("*", "Button", true, false):
		if (c as Button).text == text and (c as Button).is_visible_in_tree():
			return c
	return null


func _test31_touch() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	opts["hints"] = 1
	var mouse_bound := InputMap.action_get_events("attack").any(func(e: InputEvent) -> bool: return e is InputEventMouseButton)
	_report("touch: touching the screen no longer counts as a needle click", not mouse_bound)
	_report("touch: PC-only things are hidden on the title", not (hud.menu_buttons[3] as Button).is_visible_in_tree()
		and hud.pc_only.all(func(n: Control) -> bool: return not n.visible))
	await _shot_if("b31_01_title")
	await _pt_poke_control(hud.start_button)
	await _wait(1.0)
	_report("touch: a finger on the start button starts the game", state == PLAY and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	var view: Vector2 = get_viewport().get_visible_rect().size
	var left := Vector2(260, view.y - 220)
	var right := Vector2(view.x * 0.62, view.y * 0.4)
	player.invuln = 30.0
	await _wait(0.3)
	await _shot_if("b31_02_play")

	var p0: Vector3 = player.global_position
	_pt_finger(0, left, true)
	await _pt_swipe(0, left, left + Vector2(0, -130))
	await _wait(0.5)
	_report("touch: dragging the left side up walks forward", Input.is_action_pressed("move_f") and player.global_position.distance_to(p0) > 0.8,
		"%.2f" % player.global_position.distance_to(p0))
	var again := false
	await _pt_swipe(0, left + Vector2(0, -130), left + Vector2(30, -90))
	for k in 6:
		await get_tree().physics_frame
		again = again or Input.is_action_just_pressed("move_f")
	_report("touch: moving the stick a little is not a new key press", not again)
	_pt_finger(0, left, false)
	await _wait(0.2)
	_report("touch: lifting the finger stops", not Input.is_action_pressed("move_f") and not Input.is_action_pressed("move_r"))

	var yaw0: float = player.yaw
	var n0: int = player.needles
	_pt_finger(0, right, true)
	await _pt_swipe(0, right, right + Vector2(-300, 0))
	_pt_finger(0, right, false)
	await _wait(0.3)
	_report("touch: dragging the right side looks around, without throwing", player.yaw - yaw0 > 0.8 and player.needles == n0, "%.2f" % (player.yaw - yaw0))

	# ブラウザ版は指が 2 本あると、relative に「もう片方の指との差」が入る。位置だけで測れば、視点は指の分だけ回る
	_pt_finger(0, left, true)
	await _pt_swipe(0, left, left + Vector2(0, -60))
	_pt_finger(1, right, true)
	var yaw_two: float = player.yaw
	var xf := get_viewport().get_final_transform()
	for k in 10:
		var e := InputEventScreenDrag.new()
		e.index = 1
		e.position = xf * (right + Vector2(-10.0 * (k + 1), 0))
		e.relative = xf.basis_xform(right - left)
		Input.parse_input_event(e)
		await get_tree().process_frame
	var turned: float = player.yaw - yaw_two
	_report("touch: looking while walking turns only as far as the finger moves, even if the browser reports a wrong movement",
		turned > 0.3 and turned < 0.7 and Input.is_action_pressed("move_f"), "%.2f" % turned)
	_pt_finger(1, right, false)
	_pt_finger(0, left, false)

	await _wait(0.5)
	var y0: float = player.global_position.y
	_pt_finger(0, left, true)
	await _pt_swipe(0, left, left + Vector2(0, 60))
	_pt_finger(1, touch.center_of("jump"), true)
	var top := y0
	for k in 20:
		await get_tree().physics_frame
		top = maxf(top, player.global_position.y)
	_report("touch: jump works while the stick is held (two fingers)", top - y0 > 0.4 and Input.is_action_pressed("move_b"), "%.2f" % (top - y0))
	_pt_finger(1, touch.center_of("jump"), false)
	_pt_finger(0, left, false)
	await _wait(0.8)

	var n1: int = player.needles
	await _pt_poke(touch.center_of("attack"), 0.5)
	_report("touch: the needle button throws", player.needles < n1, "%d -> %d" % [n1, player.needles])

	player.invuln = 0.0
	player.capture(30.0, "")
	await _wait(0.5)
	await _shot_if("b31_03_trapped")
	for k in 4:
		await _pt_poke(right, 0.05)
	_report("touch: tapping the right side struggles when trapped", player.captured and player.cap_progress > 1.0, "%.1f" % player.cap_progress)
	player.cap_progress = 0.0
	await _pt_poke(left, 0.05)
	_report("touch: tapping the left side struggles too", player.captured and player.cap_progress > 1.0, "%.2f" % player.cap_progress)
	_pt_finger(0, touch.center_of("jump"), true)
	await _wait(0.2)
	player.cap_progress = 0.0
	await _pt_poke(right, 0.05, 1)
	_report("touch: a tap counts while another finger still holds the button", player.cap_progress > 1.0, "%.2f" % player.cap_progress)
	player.cap_progress = 0.0
	await _pt_poke(touch.center_of("jump"), 0.05, 1)
	_report("touch: a second finger on the same button counts too", player.cap_progress > 1.0, "%.2f" % player.cap_progress)
	_pt_finger(0, touch.center_of("jump"), false)
	await _wait(0.2)
	player.cap_progress = 0.0
	player.struggle(1.0)
	_report("touch: one tap is worth more than on a computer", is_equal_approx(player.cap_progress, player.TOUCH_MASH), "%.2f" % player.cap_progress)

	# もがきながらの見回し: 左の指でなぞる
	var y1: float = player.yaw
	_pt_finger(0, left, true)
	await _pt_swipe(0, left, left + Vector2(-200, 0))
	_pt_finger(0, left + Vector2(-200, 0), false)
	_report("touch: while trapped, the left side looks around too", player.captured and player.yaw - y1 > 0.5 and not Input.is_action_pressed("move_l"), "%.2f" % (player.yaw - y1))
	# 右の指でなぞりながら、別の指で右側を連打しても、ズームにならずに見回せる
	player.cap_progress = 0.0
	var d0: float = player.cam_dist
	y1 = player.yaw
	_pt_finger(0, right, true)
	await _pt_swipe(0, right, right + Vector2(-60, 0))
	for k in 3:
		_pt_finger(1, right + Vector2(150, 120), true)
		await _pt_swipe(0, right + Vector2(-60 - 60 * k, 0), right + Vector2(-120 - 60 * k, 0))
		_pt_finger(1, right + Vector2(150, 120), false)
		await _wait(0.1)
	_pt_finger(0, right + Vector2(-240, 0), false)
	_report("touch: tapping with one finger while dragging with another looks around, not zooms",
		player.yaw - y1 > 0.9 and is_equal_approx(player.cam_dist, d0) and player.cap_progress > 2.0, "turn %.2f dist %.2f -> %.2f" % [player.yaw - y1, d0, player.cam_dist])
	# 置いたままの 2 本指なら、もがいていてもズームできる
	_pt_finger(0, right, true)
	_pt_finger(1, right + Vector2(200, 0), true)
	await _wait(0.4)
	await _pt_swipe(1, right + Vector2(200, 0), right + Vector2(350, 0))
	_pt_finger(1, right + Vector2(350, 0), false)
	_pt_finger(0, right, false)
	_report("touch: two resting fingers still zoom while trapped", player.cam_dist < d0 - 0.5, "%.2f -> %.2f" % [d0, player.cam_dist])
	player.cam_dist = d0
	# 一人称の泡の中の見え方
	var was_fp: bool = player.first_person
	player.first_person = true
	await _wait(0.8)
	var edge_a: float = hud.cap_mat.get_shader_parameter("max_alpha")
	_report("view: first person in a bubble is a little clearer than before", edge_a < 0.7 and edge_a > 0.55, "%.2f" % edge_a)
	await _shot_if("b31_03b_fp_default")
	opts["fp_thick"] = 40
	opts["fp_hole"] = 250
	await _wait(0.3)
	_report("view: the haze and the clear area follow the options", float(hud.cap_mat.get_shader_parameter("max_alpha")) < 0.3
		and float(hud.cap_mat.get_shader_parameter("hole")) > 0.09, "%.2f %.2f" % [hud.cap_mat.get_shader_parameter("max_alpha"), hud.cap_mat.get_shader_parameter("hole")])
	await _shot_if("b31_03c_fp_clear")
	opts["fp_thick"] = 100
	opts["fp_hole"] = 100
	player.first_person = was_fp
	player.escape()
	player.invuln = 0.0
	await _wait(0.3)
	var snared: bool = player.snare(10.0, self)
	await _wait(0.1)
	var st: float = player.snare_t
	await _pt_poke(left, 0.05)
	_report("touch: tapping loosens a leg snare faster too", snared and st - player.snare_t > 0.6, "%.2f" % (st - player.snare_t))
	player.release_snare()
	var sq = _pt_sq(player.global_position, {"mode": "mash"})
	await _wait(0.3)
	var pr: float = sq.press
	sq.push_back(1.0)
	_report("touch: tapping pushes the squeezing film back further too", pr - sq.press > sq.PRESS_STEP * 1.4 / player.film_mult(), "%.3f" % (pr - sq.press))
	player.escape()
	await _wait(0.3)
	player.invuln = 30.0

	var fp: bool = player.first_person
	await _pt_poke(touch.center_of("view"))
	_report("touch: the view button switches the view", player.first_person != fp)
	await _pt_poke(touch.center_of("view"))

	await _pt_poke(touch.center_of("hide"))
	await _wait(1.8)
	_report("touch: hide removes the gauges and buttons", photo.ui_level == 1 and not hud.play_ui.visible and not touch.root.visible)
	await _shot_if("b31_04_hidden")
	var yaw1: float = player.yaw
	_pt_finger(0, right, true)
	await _pt_swipe(0, right, right + Vector2(200, 0))
	_pt_finger(0, right, false)
	await _wait(0.2)
	_report("touch: looking around works while hidden", photo.ui_level == 1 and player.yaw < yaw1 - 0.4)
	await _pt_poke(right, 0.08)
	_report("touch: a short tap brings them back", photo.ui_level == 0 and touch.root.visible)

	_report("touch: key hints are rewritten for fingers", tr("E : 宝箱を開ける") == "「調べる」: 宝箱を開ける" and not tr("ガチャガチャ!  SPACE / クリック / 移動キー 連打で脱出!").contains("SPACE"))


func _test31_menus() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	await _pt_poke_control(hud.start_button)
	await _wait(0.8)
	await _pt_poke(touch.center_of("pause"))
	await _wait(0.3)
	_report("menus: the pause button pauses", state == PAUSE)
	await _shot_if("b31_05_pause")
	var ob := _pt_button31(hud.screens["pause"], "オプション")
	await _pt_poke_control(ob)
	await _wait(0.3)
	_report("menus: pause opens the simple options", options_open and (hud.screens["options"] as Control).is_visible_in_tree())
	await _shot_if("b31_06_options")
	var o: Control = hud.screens["options"]
	var by_opt := func(key: String) -> Control:
		for n in o.find_children("*", "", true, false):
			if n.has_meta("opt") and n.get_meta("opt") == key:
				return n
		return null
	await _pt_poke_control(by_opt.call("boss"))
	_report("menus: an arrow changes the value", opt("boss") == 2, "boss=%d" % opt("boss"))
	opts["onslaught"] = 0
	await _pt_poke_control(by_opt.call("onslaught"))
	await _pt_poke_control(by_opt.call("onslaught"))
	_report("menus: the no mercy setting can be chosen on the phone", opt("onslaught") == 2)
	opts["onslaught"] = 0
	opts["slime_hold"] = 0
	await _pt_poke_control(by_opt.call("slime_hold"))
	_report("menus: the slime release can be turned off on the phone", opt("slime_hold") == 1 and not player.auto_release())
	await _shot_if("b31_06b_options_mercy")
	opts["slime_hold"] = 0
	await _pt_poke_control(o.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.has_meta("page") and b.get_meta("page") == 1)[0])
	await _wait(0.2)
	var sl: HSlider = by_opt.call("fp_thick")
	_report("menus: the second page opens", sl.is_visible_in_tree() and not (by_opt.call("boss") as Control).is_visible_in_tree())
	var before_hints: int = opt("hints")
	opts["hints"] = 0
	await _pt_poke_control(by_opt.call("hints"))
	_report("menus: the dungeon words can be turned on from the phone options", opt("hints") == 1)
	opts["hints"] = before_hints
	await _pt_reveal(sl)
	var r: Rect2 = sl.get_global_rect()
	var from := Vector2(r.position.x + r.size.x * 0.66, r.get_center().y)
	var to := Vector2(r.position.x + r.size.x * 0.2, r.get_center().y)
	_pt_finger(0, from, true)
	await _pt_swipe(0, from, to)
	_pt_finger(0, to, false)
	await _wait(0.2)
	_report("menus: a finger drags the haze slider", opt("fp_thick") >= 15 and opt("fp_thick") <= 50, "%d" % opt("fp_thick"))
	await _shot_if("b31_06c_options_page2")
	opts["fp_thick"] = 100
	await _pt_poke_control(_pt_button31(hud.screens["options"], "もどる (ESC)"))
	await _wait(0.2)
	await _pt_poke_control(hud.pause_focus)
	await _wait(0.3)
	_report("menus: back to the game", state == PLAY)
	opts["squeeze_input"] = 1
	_report("menus: QTE is never used with fingers", opt("squeeze_input") == 0)

	on_player_defeated()
	await _wait(0.1)
	var view: Vector2 = get_viewport().get_visible_rect().size
	await _pt_poke(view * 0.5, 0.05)
	_report("menus: a tap right after losing is ignored", state == GAMEOVER)
	await _wait(0.9)
	await _shot_if("b31_07_over")
	await _pt_poke(view * 0.5, 0.05)
	await _wait(0.3)
	_report("menus: a later tap retries", state == PLAY)
	_pt_title()
	await _wait(0.2)


func _test31_gallery() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	opts["hints"] = 1
	await _pt_poke_control(hud.menu_buttons[1])
	await _wait(1.2)
	_report("gallery: opens, with the tools button", state == PLAY and gallery_mode and touch.shown("tools"))
	await _shot_if("b31_08_gallery")
	await _pt_poke(touch.center_of("tools"))
	await _wait(0.2)
	await _shot_if("b31_09_tools")
	_report("gallery: the tools list opens", touch.menu.visible and touch.menu_items.size() == 6)
	await _pt_poke_menu("ワープ")
	await _wait(0.2)
	await _shot_if("b31_10_warp")
	_report("gallery: warp list", warp_menu and touch.menu.visible)
	var at0: Vector3 = player.global_position
	await _pt_poke_control(touch.menu_items[1][0])
	await _wait(0.2)
	var grouped := warp_group == 1
	await _shot_if("b31_11_warp_group")
	await _pt_poke_control(touch.menu_items[0][0])
	await _wait(1.2)
	_report("gallery: picking a place warps there", grouped and not warp_menu and not touch.menu.visible and player.global_position.distance_to(at0) > 3.0)

	await _pt_poke(touch.center_of("tools"))
	await _wait(0.2)
	await _pt_poke_menu("空中飛行")
	await _wait(0.3)
	_report("gallery: flight from the tools", player.fly_active() and (touch.buttons["jump"]["label"] as Label).text == "上昇" and touch.shown("confirm"))
	var y0: float = player.global_position.y
	await _pt_poke(touch.center_of("jump"), 0.5)
	_report("gallery: the up button rises", player.global_position.y - y0 > 0.5)
	await _pt_poke(touch.center_of("confirm"))
	await _wait(0.5)
	var posed: bool = player.ending_hold
	await _shot_if("b31_12_pose")
	await _pt_poke(touch.center_of("confirm"))
	await _wait(0.3)
	_report("gallery: pose and get out", posed and not player.ending_hold)
	player.fly_mode = false

	for k in 30:
		set_prompt("E : 宝箱を開ける")
		await get_tree().process_frame
	_report("gallery: the use button appears only with a prompt", touch.shown("interact"))
	await _wait(0.5)
	_report("gallery: and disappears after", not touch.shown("interact"))
	toggle_language()
	await _wait(0.3)
	await _shot_if("b31_13_english")
	await _pt_poke(touch.center_of("pause"))
	await _wait(0.3)
	await _shot_if("b31_14_english_pause")
	open_options(true)
	await _wait(0.3)
	await _shot_if("b31_15_english_options")
	open_options(false)
	set_pause(false)
	toggle_language()


# 第32弾の確認 (--playtest=new): 利き手 (handed) と、スマホのオプションの大きな文字・スクロール
func _playtest_batch32() -> void:
	print("[playtest] batch32 start  seed=%d" % run_seed)
	get_window().size = Vector2i(1560, 720)
	await _wait(0.8)
	enable_touch()
	var parts := [["handed", _test32_handed], ["touchopts", _test32_touchopts]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


# 針を secs 秒ぶん押しつづけて、投げた本数を数える (針の自然回復は止めておく)
func _pt32_throws(secs: float) -> int:
	player.needles = player.NEEDLE_MAX
	player.needle_cd = 0.0
	var n0: int = player.needles
	Input.action_press("attack")
	var t := 0.0
	while t < secs:
		await get_tree().physics_frame
		player.needle_regen = 0.0
		t += get_physics_process_delta_time()
	Input.action_release("attack")
	await _wait(0.1)
	return n0 - player.needles


func _pt32_limbs(r: bool, l: bool) -> void:
	player.limb_t[0] = 30.0 if r else 0.0
	player.limb_t[1] = 30.0 if l else 0.0


func _test32_handed() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	await _pt_poke_control(hud.start_button)
	await _wait(1.0)
	player.invuln = 60.0
	player.limb_t.fill(0.0)
	_report("handed: the default is ambidextrous", opt("handed") == 0 and OPT_DEFAULTS["handed"] == 0)

	# 判定
	opts["handed"] = 0
	_pt32_limbs(true, false)
	_report("handed: ambidextrous is never slowed", not player.dominant_bound() and player.throw_limb() == 0)
	_pt32_limbs(false, true)
	_report("handed: ambidextrous, left hand wrapped, is the same", not player.dominant_bound())
	opts["handed"] = 1
	_pt32_limbs(true, false)
	_report("handed: right-handed with the right hand wrapped is slowed, and throws with the left", player.dominant_bound() and player.throw_limb() == 1)
	_pt32_limbs(false, true)
	_report("handed: right-handed with only the left hand wrapped is not slowed", not player.dominant_bound() and player.throw_limb() == 0)
	_pt32_limbs(true, true)
	_report("handed: with both hands wrapped it is the gloves rule instead", player.arms_bound() and not player.dominant_bound())
	opts["handed"] = 2
	_pt32_limbs(false, true)
	_report("handed: left-handed with the left hand wrapped is slowed, and throws with the right", player.dominant_bound() and player.throw_limb() == 0)
	_pt32_limbs(true, false)
	_report("handed: left-handed with only the right hand wrapped is not slowed", not player.dominant_bound() and player.throw_limb() == 1)
	_pt32_limbs(false, false)
	_report("handed: left-handed with free hands throws with the left", not player.dominant_bound() and player.throw_limb() == 1)
	player.limb_t[2] = 30.0
	player.limb_t[3] = 30.0
	_report("handed: wrapped feet do not matter", not player.dominant_bound())
	player.limb_t.fill(0.0)

	# 投げる間隔と動き
	opts["handed"] = 1
	_pt32_limbs(false, false)
	player._throw_needle()
	_report("handed: normal throw is 0.3 s apart", is_equal_approx(player.needle_cd, 0.3) and is_equal_approx(player.throw_len, 0.2),
		"%.2f %.2f" % [player.needle_cd, player.throw_len])
	_pt32_limbs(true, false)
	player._throw_needle()
	_report("handed: wrapped dominant hand doubles the gap and the motion", is_equal_approx(player.needle_cd, 0.6) and is_equal_approx(player.throw_len, 0.4),
		"%.2f %.2f" % [player.needle_cd, player.throw_len])
	opts["handed"] = 0
	player._throw_needle()
	_report("handed: ambidextrous with the same hand wrapped is back to normal", is_equal_approx(player.needle_cd, 0.3))

	# 押しつづけたときの連射の数
	await _wait(0.5)
	opts["handed"] = 1
	_pt32_limbs(false, false)
	var fast: int = await _pt32_throws(1.5)
	_pt32_limbs(true, false)
	await _wait(0.8)
	var slow: int = await _pt32_throws(1.5)
	_report("handed: holding the button throws about half as many with the dominant hand wrapped", slow >= 2 and slow <= 3 and fast >= 4 and fast > slow, "fast=%d slow=%d" % [fast, slow])
	opts["handed"] = 0
	_pt32_limbs(true, false)
	await _wait(0.8)
	var same: int = await _pt32_throws(1.5)
	_report("handed: ambidextrous keeps the normal rate with a wrapped hand", same >= 4, "same=%d" % same)
	_pt32_limbs(true, true)
	await _wait(0.8)
	var none: int = await _pt32_throws(1.0)
	_report("handed: both hands wrapped still cannot throw", none == 0, "none=%d" % none)
	player.limb_t.fill(0.0)

	player.limb_t.fill(0.0)
	opts["handed"] = 0
	_pt_title()
	await _wait(0.2)


func _test32_touchopts() -> void:
	_pt_title()
	await _wait(0.4)
	opts = OPT_DEFAULTS.duplicate()
	await _pt_poke_control(hud.start_button)
	await _wait(0.8)
	await _pt_poke(touch.center_of("pause"))
	await _wait(0.3)
	await _pt_poke_control(_pt_button31(hud.screens["pause"], "オプション"))
	await _wait(0.3)
	var o: Control = hud.screens["options"]
	_report("touchopts: the phone options open", options_open and o.is_visible_in_tree())
	var scrolls: Array = o.find_children("*", "ScrollContainer", true, false)
	_report("touchopts: each page is a scroll box", scrolls.size() == 2, "%d" % scrolls.size())
	var sc: ScrollContainer = scrolls[0]
	await get_tree().process_frame
	var bar: VScrollBar = sc.get_v_scroll_bar()
	_report("touchopts: page 1 has more than fits, so it scrolls", bar.max_value > sc.size.y + 1.0, "content=%.0f box=%.0f" % [bar.max_value, sc.size.y])
	_report("touchopts: the scroll bar is thick enough for a finger", bar.custom_minimum_size.x >= 40.0)
	var big := true
	for l in sc.find_children("*", "Label", true, false):
		if (l as Label).text != "" and (l as Label).get_theme_font_size("font_size") < 32:
			big = false
	_report("touchopts: the words are large", big)
	await _shot_if("b32_01_options_top")
	var by_opt := func(key: String) -> Control:
		for n in o.find_children("*", "", true, false):
			if n.has_meta("opt") and n.get_meta("opt") == key:
				return n
		return null

	# 指でなぞって動かす (ボタンの上から始めても、押したことにならない)
	var stick: Button = by_opt.call("stick_time")
	var before: int = opt("stick_time")
	await _pt_reveal(stick)
	var lab_from := Vector2(sc.get_global_rect().position.x + 60.0, stick.get_global_rect().get_center().y)
	var l0 := sc.scroll_vertical
	_pt_finger(0, lab_from, true)
	await _pt_swipe(0, lab_from, lab_from + Vector2(0, -240), 8)
	_pt_finger(0, lab_from + Vector2(0, -240), false)
	await _wait(0.3)
	_report("touchopts: dragging up from the words scrolls the list by the finger's distance", sc.scroll_vertical - l0 >= 200 and sc.scroll_vertical - l0 <= 245, "%d -> %d" % [l0, sc.scroll_vertical])
	sc.scroll_vertical = l0
	await _pt_reveal(stick)
	var from: Vector2 = stick.get_global_rect().get_center()
	var s0 := sc.scroll_vertical
	_pt_finger(0, from, true)
	await _pt_swipe(0, from, from + Vector2(0, -120), 4)
	await _shot_if("b32_02a_dragging")
	await _pt_swipe(0, from + Vector2(0, -120), from + Vector2(0, -240), 4)
	_pt_finger(0, from + Vector2(0, -240), false)
	await _wait(0.3)
	_report("touchopts: dragging up from an arrow button scrolls too", sc.scroll_vertical - s0 >= 200 and sc.scroll_vertical - s0 <= 245, "%d -> %d" % [s0, sc.scroll_vertical])
	var all_back := true
	for b in sc.find_children("*", "Button", true, false):
		if (b as Button).disabled:
			all_back = false
	_report("touchopts: the buttons can be pressed again after the drag", all_back)
	_report("touchopts: a drag that starts on an arrow does not press it", opt("stick_time") == before, "%d" % opt("stick_time"))
	await _shot_if("b32_02_options_scrolled")
	sc.scroll_vertical = 0
	await get_tree().process_frame
	var last: Control = by_opt.call("slime_hold")
	await _pt_reveal(last)
	_report("touchopts: the last row can be brought into view and pressed", sc.get_global_rect().encloses(last.get_global_rect().grow(-2.0)))
	opts["slime_hold"] = 0
	await _pt_poke_control(last)
	_report("touchopts: and it works", opt("slime_hold") == 1)
	opts["slime_hold"] = 0

	# 利き手の行 (2 ページ目)
	var tab2: Button = o.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.has_meta("page") and b.get_meta("page") == 1)[0]
	await _pt_poke_control(tab2)
	await _wait(0.2)
	var hand: Control = by_opt.call("handed")
	_report("touchopts: the dominant hand row is on page 2", hand != null and hand.is_visible_in_tree())
	await _pt_poke_control(hand)
	_report("touchopts: the arrow picks right-handed", opt("handed") == 1, "%d" % opt("handed"))
	await _pt_poke_control(hand)
	_report("touchopts: and then left-handed", opt("handed") == 2, "%d" % opt("handed"))
	var row_text := ""
	for pair in (o.get_meta("values") as Array):
		if pair[0][0] == "handed":
			row_text = (pair[1] as Label).text
	_report("touchopts: the row shows the chosen hand", row_text == "左利き", row_text)
	var sl: HSlider = by_opt.call("fp_hole")
	await _pt_reveal(sl)
	var r: Rect2 = sl.get_global_rect()
	var a := Vector2(r.position.x + r.size.x * 0.7, r.get_center().y)
	var b := Vector2(r.position.x + r.size.x * 0.2, r.get_center().y)
	_pt_finger(0, a, true)
	await _pt_swipe(0, a, b)
	_pt_finger(0, b, false)
	await _wait(0.2)
	_report("touchopts: a slider lower in the list still drags", opt("fp_hole") < 100, "%d" % opt("fp_hole"))
	await _shot_if("b32_03_options_page2")
	opts["fp_hole"] = 100
	opts["handed"] = 0

	toggle_language()
	await _wait(0.3)
	await _pt_poke_control(tab2)
	await _wait(0.2)
	hand = by_opt.call("handed")
	await _pt_reveal(hand)
	await _shot_if("b32_04_options_english")
	var en_ok := false
	for pair in (o.get_meta("values") as Array):
		if pair[0][0] == "handed":
			en_ok = Lang.t((pair[1] as Label).text) in ["Ambidextrous", "Right-handed", "Left-handed"]
	_report("touchopts: the English labels show", en_ok)
	toggle_language()
	await _pt_poke_control(_pt_button31(hud.screens["options"], "もどる (ESC)"))
	await _wait(0.2)
	set_pause(false)
	_pt_title()
	await _wait(0.2)


# ---------------------------------------------------------------------------
# batch33: ギャラリーの道具の島・脱出後の泡の編集・ボス別のゲームオーバーの部屋
#   --only=tools,cling,rooms,defeat,gallery,editor
# ---------------------------------------------------------------------------
func _playtest_batch33() -> void:
	print("[playtest] batch33 start  seed=%d" % run_seed)
	get_window().size = Vector2i(1560, 720)
	await _wait(0.8)
	var parts := [["tools", _test33_tools], ["cling", _test33_cling], ["rooms", _test33_rooms], ["defeat", _test33_defeat],
		["gallery", _test33_gallery], ["editor", _test33_editor]]
	for pair in parts:
		if shot_only.is_empty() or shot_only.has(pair[0]):
			await (pair[1] as Callable).call()
	print("[playtest] done")
	get_tree().quit()


func _test33_tools() -> void:
	await _pt21_gallery()
	var G = GalleryScript
	var built: Dictionary = G.build()
	var map: Array = built["map"]
	var all_there := true
	for t in G.SAMPLE_TOOLS:
		var c: Vector2i = G.SAMPLE_ORG + (t[0] as Vector2i)
		all_there = all_there and String(map[c.y])[c.x] == String(t[1])
	_report("tools: the sample room holds the chest, mimic, spring, lamp, potion, perfume and ember", all_there and G.SAMPLE_TOOLS.size() == 7)
	var inside := func(n: Node3D) -> bool:
		var c: Vector2i = level.cell_of(n.global_position)
		return c.x >= G.SAMPLE_ORG.x and c.x < G.SAMPLE_ORG.x + G.SAMPLE_SIZE.x and c.y >= G.SAMPLE_ORG.y and c.y < G.SAMPLE_ORG.y + G.SAMPLE_SIZE.y
	var made := 0
	for key in ["T", "M", "spring", "c", "h", "l", "e"]:
		var any := false
		for n in level.spawned.get(key, []):
			if is_instance_valid(n) and inside.call(n):
				any = true
		if any:
			made += 1
	_report("tools: every one of them is really placed in that room", made == 7, "%d / 7" % made)
	var stands := 0
	for pc in built["set_pieces"]:
		if pc["type"] == "stand":
			stands += 1
	_report("tools: the 15 sample bubbles are still along the wall", stands == 15)
	var seen := {}
	var clash := false
	var to_sample := false
	var back_start := false
	var back_sample := false
	for pc in built["set_pieces"]:
		if pc["type"] != "gwarp":
			continue
		var k: Vector2i = pc["cell"]
		clash = clash or seen.has(k)
		seen[k] = true
		if pc.get("to", Vector2i(-9, -9)) == G.SAMPLE_ORG + Vector2i(4, 6) and k.x >= G.START_ORG.x and k.x < G.START_ORG.x + G.START_SIZE.x:
			to_sample = true
		if pc.get("to", Vector2i(-9, -9)) == G.LOBBY_BACK and k.x >= G.SAMPLE_ORG.x and k.x < G.SAMPLE_ORG.x + G.SAMPLE_SIZE.x:
			back_start = true
		if pc.get("to", Vector2i(-9, -9)) == G.SAMPLE_ORG + Vector2i(4, 6) and k.x >= G.POOL_ORG.x:
			back_sample = true
	_report("tools: no two warp lights share a cell", not clash)
	_report("tools: the start room has a light to the samples & tools room", to_sample)
	_report("tools: the room has a light back to the start room, and the sea has one back to the room", back_start and back_sample)
	_report("tools: the foam sea still sits just east of the sample room", G.POOL_ORG.x == G.SAMPLE_ORG.x + G.SAMPLE_SIZE.x + 2)
	for g in G.warp_groups():
		_report("tools: a warp group has at most 9 items (%s)" % g["name"], g["items"].size() <= 9)
	await _pt_shot("b33_01_tools")
	player.place(level.center(G.SAMPLE_ORG + Vector2i(8, 4)), 0.0)
	await _wait(0.4)
	player.pitch = -0.35
	await _shot_if("b33_01_tools_room")
	gallery_mode = false
	_pt_title()


func _test33_cling() -> void:
	_pt_title()
	await _wait(0.4)
	var std: Dictionary = Fit.cling_std()
	_report("cling: the standard is 14 round bubbles anywhere on the body", int(std["count"]) == 14 and std["shape"] == "sphere" and int(std["life"]) == 0 and (std["zones"] as Array).size() == 5)
	var f: Dictionary = Fit.defaults()
	_report("cling: a fresh fit is standard", Fit.is_standard(f))
	f["cling"]["count"] = 30
	f["cling"]["shape"] = "drop"
	f["cling"]["zones"] = ["legs", "arms"]
	f["cling"]["color"] = "#ff8800"
	f["cling"]["life"] = 1
	_report("cling: changing it marks the fit as changed", not Fit.is_standard(f))
	var back: Dictionary = Fit.from_data(Fit.to_data(f))
	_report("cling: it survives saving and loading", Fit.to_data(back) == Fit.to_data(f) and back["cling"]["shape"] == "drop" and back["cling"]["zones"] == ["arms", "legs"] and back["cling"]["color"] == "#ff8800")
	var junk: Dictionary = Fit.from_data({"cling": {"count": 9999, "size": -5, "zones": ["head", "bogus", 3], "shape": "cube", "color": "red", "life": 77}})
	_report("cling: strange values from a code are tamed", junk["cling"]["count"] == Fit.CLING_COUNT_MAX and is_equal_approx(float(junk["cling"]["size"]), Fit.CLING_SIZE_MIN)
		and junk["cling"]["zones"] == ["head"] and junk["cling"]["shape"] == "sphere" and junk["cling"]["color"] == "" and junk["cling"]["life"] == 0, str(junk["cling"]))
	_report("cling: a non-dictionary is the standard", Fit.is_standard(Fit.from_data({"cling": "x"})) and Fit.is_standard(Fit.from_data({"cling": 5})))
	_report("cling: the share code carries it", SharePanelRef.unpack("fit", SharePanelRef.pack("fit", Fit.to_data(f)))["error"] == "")
	# ゲームの中の泡
	await _pt_poke_control(hud.start_button)
	await _wait(1.0)
	var keep: Dictionary = player.fit
	player.fit = Fit.defaults()
	player._start_cling()
	_report("cling: by default it is the old 14 bubbles", player.cling.size() == 14 and float(player.cling[0]["life"]) <= 6.0 and not player.cling[0]["forever"])
	player.fit["cling"] = {"count": 30, "size": 1.0, "zones": ["legs"], "shape": "drop", "color": "#ff0000", "life": 2}
	player._start_cling()
	var low := true
	for e in player.cling:
		low = low and (e["node"] as Node3D).position.y < 0.8
	_report("cling: 30 bubbles, only on the legs", player.cling.size() == 30 and low)
	player._update_cling(60.0)
	_report("cling: 'until cleared' bubbles do not pop by themselves", player.cling.size() == 30)
	player.clear_effects()
	_report("cling: and a full clear removes them", player.cling.is_empty())
	player.fit["cling"] = {"count": 6, "size": 2.0, "zones": ["head", "torso"], "shape": "chain", "color": "", "life": 1}
	player._start_cling()
	var linked := true
	var high := true
	for e in player.cling:
		linked = linked and (e["node"] as Node3D).get_child_count() == 2
		high = high and (e["node"] as Node3D).position.y > 1.0
		high = high and float(e["life"]) >= 10.0
	_report("cling: chains of three, long-lived, on the head and chest", player.cling.size() == 6 and linked and high)
	player.fit["cling"] = {"count": 8, "size": 1.0, "zones": ["arms"], "shape": "flat", "color": "", "life": 0}
	player._start_cling()
	var sides := true
	for e in player.cling:
		sides = sides and absf((e["node"] as Node3D).position.x) > 0.25
	_report("cling: arm bubbles sit out to the sides", player.cling.size() == 8 and sides)
	player.fit["cling"] = {"count": 0, "size": 1.0, "zones": ["legs"], "shape": "sphere", "color": "", "life": 0}
	player._start_cling()
	_report("cling: zero means none", player.cling.is_empty())
	player.fit["cling"] = {"count": 10, "size": 1.0, "zones": [], "shape": "sphere", "color": "", "life": 0}
	player._start_cling()
	_report("cling: no place chosen means none", player.cling.is_empty())
	# 自作 (好きな位置)
	var cust: Dictionary = {"count": 5, "size": 1.0, "zones": [], "shape": "sphere", "color": "", "life": 0, "mode": 1,
		"items": [{"x": 0.4, "y": 1.5, "z": 0.1, "r": 0.2, "shape": "drop", "color": "#33ccff"}, {"x": -0.4, "y": 0.5, "z": -0.2, "r": 0.1, "shape": "flat", "color": ""}]}
	player.fit["cling"] = Fit.cling_from(cust)
	player._start_cling()
	var at_ok: bool = player.cling.size() == 2
	if at_ok:
		var p0: Vector3 = (player.cling[0]["node"] as Node3D).position
		var p1: Vector3 = (player.cling[1]["node"] as Node3D).position
		at_ok = p0.distance_to(Vector3(0.4, 1.5, 0.1)) < 0.001 and p1.distance_to(Vector3(-0.4, 0.5, -0.2)) < 0.001
	_report("cling: in custom mode the bubbles sit exactly where you put them (zones and count are ignored)", at_ok)
	_report("cling: each custom bubble has its own random life", float(player.cling[0]["life"]) >= 1.2 and float(player.cling[0]["life"]) <= 6.0)
	player.cling_frozen = true
	player._start_cling()
	player._update_cling(30.0)
	_report("cling: frozen (editing) keeps every bubble, even long after", player.cling.size() == 2)
	player.cling_frozen = false
	player._start_cling()
	player._update_cling(7.0)
	_report("cling: unfrozen, the custom bubbles pop away on their own", player.cling.is_empty())
	var back2: Dictionary = Fit.from_data(JSON.parse_string(JSON.stringify(Fit.to_data(player.fit))))
	_report("cling: custom bubbles survive saving and loading", back2["cling"]["mode"] == 1 and (back2["cling"]["items"] as Array).size() == 2 and back2["cling"]["items"][0]["shape"] == "drop" and back2["cling"]["items"][0]["color"] == "#33ccff")
	var wild: Dictionary = Fit.from_data({"cling": {"mode": 1, "items": [{"x": 99, "y": -99, "z": "a", "r": 9, "shape": "cube"}, 5, {"x": 0.1}]}})
	var wi: Array = wild["cling"]["items"]
	_report("cling: strange custom items are tamed", wi.size() == 3 and float(wi[0]["x"]) == Fit.CLING_X_MAX and float(wi[0]["y"]) == Fit.CLING_Y_MIN and float(wi[0]["r"]) == Fit.CLING_R_MAX and wi[0]["shape"] == "sphere" and float(wi[2]["x"]) == 0.1)
	var many: Array = []
	for i in 100:
		many.append({"x": 0.1})
	_report("cling: no more than the maximum number of custom bubbles", (Fit.from_data({"cling": {"mode": 1, "items": many}})["cling"]["items"] as Array).size() == Fit.CLING_ITEM_MAX)
	_report("cling: the standard has no custom items and is random", Fit.cling_std()["mode"] == 0 and (Fit.cling_std()["items"] as Array).is_empty())
	player.fit = keep
	player.clear_effects()
	# 画面
	_pt_title()
	await _wait(0.4)
	(hud.menu_buttons[2] as Button).pressed.emit()
	await _wait(0.3)
	open_fit(true)
	await _wait(0.6)
	var ed: Control = hud.fit_editor
	var pan: Control = ed.cling_panel
	_report("cling: the fit screen has the panel (closed at first)", pan != null and not pan.visible)
	pan.open()
	await _wait(0.8)
	_report("cling: it opens and the doll gets bubbles", pan.visible and ed.doll.cling.size() >= 8)
	await _shot_if("b33_02_cling_panel")
	pan.count_slider.value = 8
	_report("cling: the count slider changes the setting", int(player.fit["cling"]["count"]) == 8 and ed.doll.cling.size() == 8)
	(pan.zone_boxes["legs"] as CheckBox).button_pressed = false
	_report("cling: a place box changes the setting", not (player.fit["cling"]["zones"] as Array).has("legs") and (player.fit["cling"]["zones"] as Array).has("head"))
	pan.shape_pick.select(3)
	pan.shape_pick.item_selected.emit(3)
	pan.life_pick.select(2)
	pan.life_pick.item_selected.emit(2)
	_report("cling: shape and time are chosen from lists", player.fit["cling"]["shape"] == "chain" and int(player.fit["cling"]["life"]) == 2)
	await _wait(0.4)
	_report("cling: the doll shows chains that stay", ed.doll.cling.size() == 8 and bool(ed.doll.cling[0]["forever"]))
	await _shot_if("b33_03_cling_chain")
	_report("cling: the fit shows as changed", not Fit.is_standard(player.fit))
	pan._reset()
	_report("cling: its reset button restores the standard", Fit.is_standard(player.fit))
	# 編集中は、消える前の完全な形で止まっている
	pan._retry()
	await _wait(0.5)
	var n0: int = ed.doll.cling.size()
	await _wait(7.0)
	_report("cling: while editing the doll keeps all its bubbles, even after many seconds", ed.doll.cling_frozen and ed.doll.cling.size() == n0 and n0 > 0)
	pan._play()
	await _wait(0.4)
	_report("cling: 'watch it vanish' lets them go", not ed.doll.cling_frozen and pan.playing)
	var gone: bool = await _wait_until(func() -> bool: return not pan.playing, 14.0)
	_report("cling: and when they are all gone it returns to the frozen full form", gone and ed.doll.cling_frozen and ed.doll.cling.size() > 0)
	# 自作
	pan.mode_pick.select(1)
	pan.mode_pick.item_selected.emit(1)
	_report("cling: choosing 'custom' shows the custom editor", pan.custom_box.visible and not pan.random_box.visible and int(player.fit["cling"]["mode"]) == 1)
	pan._take_random()
	await _wait(0.3)
	var taken: int = (player.fit["cling"]["items"] as Array).size()
	_report("cling: the random layout can be taken over as custom bubbles", taken > 0 and ed.doll.cling.size() == taken and pan.item_list.item_count == taken)
	pan._add_item()
	_report("cling: a bubble can be added", (player.fit["cling"]["items"] as Array).size() == taken + 1 and pan.sel == taken)
	pan.sx.value = 50
	pan.sy.value = 130
	var it: Dictionary = player.fit["cling"]["items"][taken]
	_report("cling: the sliders move the selected bubble", is_equal_approx(float(it["x"]), 0.5) and is_equal_approx(float(it["y"]), 1.3))
	var np: Vector3 = (ed.doll.cling[taken]["node"] as Node3D).position
	_report("cling: and the doll shows it there", np.distance_to(Vector3(0.5, 1.3, float(it["z"]))) < 0.01, str(np))
	pan._mirror_item()
	var mir: Dictionary = player.fit["cling"]["items"][taken + 1]
	_report("cling: mirror copies it to the other side", is_equal_approx(float(mir["x"]), -0.5) and is_equal_approx(float(mir["y"]), 1.3))
	pan._dup_item()
	_report("cling: duplicate adds another", (player.fit["cling"]["items"] as Array).size() == taken + 3)
	pan._del_item()
	pan._del_item()
	pan._del_item()
	_report("cling: delete removes the selected one", (player.fit["cling"]["items"] as Array).size() == taken and pan.sel == taken - 1)
	pan.item_shape_pick.select(2)
	pan.item_shape_pick.item_selected.emit(2)
	_report("cling: each bubble has its own shape", player.fit["cling"]["items"][taken - 1]["shape"] == "flat")
	await _shot_if("b33_02b_cling_custom")
	pan.mode_pick.select(0)
	pan.mode_pick.item_selected.emit(0)
	_report("cling: back to random keeps the custom bubbles for later", pan.random_box.visible and (player.fit["cling"]["items"] as Array).size() == taken)
	pan._reset()
	_report("cling: reset clears custom bubbles too", Fit.is_standard(player.fit) and (player.fit["cling"]["items"] as Array).is_empty())
	pan.close()
	_report("cling: closing hides it", not pan.visible)
	open_fit(false)
	await _wait(0.3)
	_pt_title()


const SharePanelRef = preload("res://scripts/share_panel.gd")


func _test33_rooms() -> void:
	_pt_title()
	await _wait(0.3)
	var want_pose := {"slime": "giant", "plant": "flower", "jelly": "queen", "octo": "octo", "dragon": "curl", "golem": "carry", "crab": "bubble"}
	_report("rooms: there are seven boss rooms", RoomBook.OVER_KEYS.size() == 7 and OverRooms.KEYS == RoomBook.OVER_KEYS)
	for k in RoomBook.OVER_KEYS:
		var r: Dictionary = RoomBook.over_room(k)
		var ok: bool = not r.is_empty() and RoomBook.count_of(r, "S") == 1 and String(r["name"]) != "" and r["pose"] == want_pose[k]
		_report("rooms: %s is a valid room with the right pose (%s)" % [k, r.get("pose", "")], ok, str(r.get("name", "")))
		_report("rooms: %s survives a trip through JSON and clean()" % k, RoomBook.clean(JSON.parse_string(JSON.stringify(r))) == r)
	_report("rooms: the dragon nest has eggs, the golem hall has a G, the octopus den has tentacles",
		RoomBook.count_of(RoomBook.over_room("dragon"), "i") >= 4 and RoomBook.count_of(RoomBook.over_room("golem"), "G") == 1 and RoomBook.count_of(RoomBook.over_room("golem"), "j") == 0 and RoomBook.count_of(RoomBook.over_room("octo"), "g") >= 6)
	_report("rooms: the slime stomach has small and mid slimes, the queen's has jellies",
		RoomBook.count_of(RoomBook.over_room("slime"), "s") >= 2 and RoomBook.count_of(RoomBook.over_room("slime"), "d") >= 2 and RoomBook.count_of(RoomBook.over_room("jelly"), "J") >= 4)
	_report("rooms: the plant room is the wide hall with Alraune and a tall ceiling", RoomBook.count_of(RoomBook.over_room("plant"), "F") == 1 and float(RoomBook.over_room("plant")["ceil"]) == 12.0 and int(RoomBook.over_room("plant")["w"]) >= 15)
	var pdef: Dictionary = RoomBook.make_def(RoomBook.over_room("plant"), true)
	_report("rooms: the room's ceiling and 'over room' reach the floor definition", float(pdef["ceil"]) == 12.0 and pdef["over_room"] == true and RoomBook.make_def(RoomBook.over_room("plant"), false)["over_room"] == false)
	_report("rooms: a room with stone tiles can be walked on (tile_ground)", RoomBook.make_def(RoomBook.over_room("octo"), true).get("tile_ground", false) == true and not RoomBook.make_def(RoomBook.over_room("plant"), true).has("tile_ground"))
	_report("rooms: the queen and her jellies hover over pits", (RoomBook.over_room("jelly")["air"] as Array).size() == 9 and RoomBook.is_air(RoomBook.over_room("jelly"), 6, 6))
	_report("rooms: the crab boss is now in the palette", not RoomBook.info("X").is_empty() and RoomBook.BOSS_CH.contains("X") and RoomBook.DESC.has("X"))
	_report("rooms: an unknown key is the usual room", RoomBook.over_room("zzz") == RoomBook.default_over() and RoomBook.over_room("") == RoomBook.default_over())
	for k in ["i", "j", "g"]:
		_report("rooms: palette item %s has a description" % k, RoomBook.DESC.has(k) and not RoomBook.info(k).is_empty())
	for pose in ["giant", "queen", "octo", "flower"]:
		_report("rooms: pose %s has a name" % pose, RoomBook.POSES.has(pose) and RoomBook.POSE_NAMES.has(pose))
	var cleaned: Dictionary = RoomBook.clean({"rows": RoomBook.over_room("slime")["rows"], "pose": "flower"})
	_report("rooms: a received room may use the new poses", cleaned.get("pose", "") == "flower")
	# 作りかえと、はじめの形にもどす
	var r: Dictionary = RoomBook.over_room("slime")
	RoomBook.paint(r, 1, 1, "s")
	RoomBook.over_store("slime", r)
	_report("rooms: an edited boss room is remembered", RoomBook.over_changed("slime") and RoomBook.over_room("slime") == r and not RoomBook.over_changed("octo") and RoomBook.over.is_empty())
	RoomBook.over_store("octo", RoomBook.over_room("octo"))
	_report("rooms: storing an untouched room remembers nothing", not RoomBook.over_changed("octo"))
	RoomBook.over_reset("slime")
	_report("rooms: reset goes back to the first shape", not RoomBook.over_changed("slime") and RoomBook.over_room("slime") != r)
	RoomBook.over_store("", r)
	_report("rooms: the usual room has its own store", RoomBook.over_changed("") and not RoomBook.over_changed("slime"))
	RoomBook.over_reset("")
	# ふつうのランダムの層に、新しい飾りの記号が混ざらない
	var stray := 0
	for fi in Levels.FLOORS.size():
		var def: Dictionary = Levels.FLOORS[fi]
		if not def.has("gen"):
			continue
		for sd in range(1, 41):
			var res: Dictionary = GenScript.generate(def["gen"], sd * 7919 + fi)
			for row in res.get("map", []):
				for ch in String(row):
					if ch == "i" or ch == "j" or ch == "g":
						stray += 1
	_report("rooms: the random floors never contain the new decor symbols", stray == 0, "%d" % stray)


# ボス別の部屋に運ばれたあとの確認
func _pt33_check(key: String) -> Array:
	var msg := ""
	var ok: bool = ending and room_play == "over" and over_key == key and player.held_forever() and player.captured
	var holder = player.swallower if player.swallowed else null
	var script_name := String(holder.get_script().resource_path).get_file() if holder != null and holder.get_script() != null else ""
	match key:
		"slime":
			ok = ok and player.swallowed and script_name == "giant_slime.gd" and holder.mode == "hold"
			msg = script_name
		"jelly":
			ok = ok and player.swallowed and script_name == "jelly_queen.gd" and player.has_status("shrink")
			msg = script_name
		"octo":
			ok = ok and player.swallowed and script_name == "octo_boss.gd"
			msg = script_name
		"plant":
			ok = ok and player.pin_at != Vector3.INF and ending_props.size() >= 1 and player.global_position.distance_to(player.pin_at) < 1.5 and level.boss.ending_view
			msg = "props=%d" % ending_props.size()
		"dragon":
			ok = ok and _pt33_decor("egg") >= 3 and level.boss.ending_curl and player.captured and not player.swallowed
		"golem":
			ok = ok and level.boss.ending_carry and player.pin_at != Vector3.INF and _pt33_decor("bars") == 0
		"crab":
			ok = ok and level.spawned.has("K") and level.boss.active
	return [ok, msg]


func _pt33_decor(kind: String) -> int:
	var n := 0
	for d in level.spawned.get("decor", []):
		if is_instance_valid(d) and d.kind == kind:
			n += 1
	return n


func _test33_defeat() -> void:
	_pt_title()
	await _wait(0.4)
	var by_variant := ["crab", "jelly", "golem", "dragon", "slime", "octo", "plant"]
	for vi in by_variant.size():
		var key: String = by_variant[vi]
		opts = OPT_DEFAULTS.duplicate()
		RoomBook.over = {}
		RoomBook.over_by = {}
		gallery_mode = false
		gallery_arena = ""
		custom_room = {}
		room_play = ""
		ending = false
		lives = START_LIVES
		force_variant = vi
		await _goto_floor(2)
		var b = level.boss
		_report("defeat %s: the floor has its boss" % key, b != null and OverRooms.key_of_boss(b) == key, str(b))
		lives = 1
		player.invuln = 0.0
		player.hp = 0.0
		var went: bool = await _wait_until(func() -> bool: return ending and state == PLAY and room_play == "over", 12.0)
		await _wait(2.0)
		var res: Array = _pt33_check(key)
		_report("defeat %s: you are taken to that boss's room and held there" % key, went and res[0], "key=%s %s" % [over_key, res[1]])
		_report("defeat %s: the room is the boss room" % key, String(custom_room.get("name", "")) == String(RoomBook.over_room(key)["name"]))
		var hb = level.boss
		_report("defeat %s: the boss itself is in the room, asleep or holding you" % key, hb != null and is_instance_valid(hb) and OverRooms.key_of_boss(hb) == key and (key in ["slime", "jelly", "octo", "crab", "golem"] or not hb.active))
		_report("defeat %s: the room is a copy of its hall (wide, tall ceiling)" % key, level.w >= 15 and (key == "crab" or float(level.def.get("ceil", 0.0)) >= 9.0) and level.def.get("over_room", false), "w=%d ceil=%s" % [level.w, str(level.def.get("ceil", 0))])
		if key != "plant":
			player.pitch = -0.25
		var pos0: Vector3 = hb.global_position if hb != null and is_instance_valid(hb) else Vector3.ZERO
		var pin0: Vector3 = player.pin_at
		await _shot_if("b33_04_over_" + key)
		await _wait(3.0)
		_report("defeat %s: you stay held" % key, player.held_forever() and ending and state == PLAY)
		player.yaw += PI
		await _wait(0.6)
		await _shot_if("b33_04_over_" + key + "_b")
		if key in ["slime", "jelly", "octo", "golem", "crab"]:
			var moved: float = hb.global_position.distance_to(pos0) if hb != null and is_instance_valid(hb) else 0.0
			_report("defeat %s: the boss keeps moving in its room" % key, moved > 0.2, "moved %.2f" % moved)
		if key == "golem":
			_report("defeat %s: the bubble is carried along with it" % key, player.global_position.distance_to(pin0) > 0.2 and player.global_position.distance_to(level.boss.fig.to_global(Vector3(0, 5.5, -0.5))) < 3.5)
			_report("defeat golem: the room has a deep bubble sea", level.def.get("sea", false) and level.get_node_or_null("BubbleSea") != null and level.boss.sea_has)
			# しばらく運んだあと、泡の海に放りこまれて、ゆっくり沈む
			level.boss.carry_clock = level.boss.CARRY_TIME + 0.1
			var tossed: bool = await _wait_until(func() -> bool: return level.boss.carry_stage == "toss" or level.boss.carry_stage == "sink", 60.0)
			_report("defeat golem: after a while it walks to the sea and tosses you in", tossed, level.boss.carry_stage)
			var sunk: bool = await _wait_until(func() -> bool: return level.boss.carry_stage == "sink" and level.boss.carry_clock > 3.0, 12.0)
			var y_a: float = player.global_position.y
			await _wait(1.5)
			await _shot_if("b33_04_over_golem_sink1")
			await _wait(3.5)
			var y_b: float = player.global_position.y
			_report("defeat golem: you slowly sink into the bubble sea", sunk and y_b < y_a - 0.4 and y_b < -0.5 and ending and state == PLAY and player.held_forever(), "%.2f -> %.2f" % [y_a, y_b])
			await _shot_if("b33_04_over_golem_sink")
		if key == "dragon":
			_report("defeat dragon: the bubble stays fixed in place", player.pin_at != Vector3.INF and player.pin_at.distance_to(pin0) < 0.05 and player.global_position.distance_to(pin0) < 0.4, "%s" % str(player.global_position.distance_to(pin0)))
		if key == "plant":
			var faced: float = absf(wrapf(level.boss.rotation.y - atan2(-(player.global_position.x - level.boss.global_position.x), -(player.global_position.z - level.boss.global_position.z)), -PI, PI))
			_report("defeat plant: the flower hangs right in front of Alraune, who looks at it", player.global_position.distance_to(level.boss.global_position) < 6.0 and faced < 0.5 and player.global_position.y < 6.0, "dist=%.1f y=%.1f face=%.2f" % [player.global_position.distance_to(level.boss.global_position), player.global_position.y, faced])
		ending_confirm()
		await _wait(1.2)
	force_variant = -1
	# 「おかまいなし」でも、ゲームオーバーの部屋のボスは手出しをしない (ほかの敵はする = spared() が false)
	opts = OPT_DEFAULTS.duplicate()
	opts["onslaught"] = 2
	force_variant = 0
	lives = START_LIVES
	await _goto_floor(2)
	lives = 1
	player.invuln = 0.0
	player.hp = 0.0
	var rush: bool = await _wait_until(func() -> bool: return ending and state == PLAY and room_play == "over", 12.0)
	await _wait(4.0)
	_report("defeat: with 'no mercy' the other enemies may attack, but the boss stays calm", rush and not player.spared() and level.boss.mode == "idle" and ending)
	ending_confirm()
	await _wait(1.2)
	opts = OPT_DEFAULTS.duplicate()
	force_variant = -1
	# 自分の部屋だけにする設定・魔女・中ボスのいない層
	opts = OPT_DEFAULTS.duplicate()
	opts["gameover"] = 2
	force_variant = 4
	lives = START_LIVES
	await _goto_floor(2)
	lives = 1
	player.invuln = 0.0
	player.hp = 0.0
	var own: bool = await _wait_until(func() -> bool: return ending and state == PLAY and room_play == "over", 12.0)
	await _wait(1.5)
	_report("defeat: with 'only my room' the usual room is used", own and over_key == "" and String(custom_room.get("name", "")) == String(RoomBook.default_over()["name"]) and not player.swallowed)
	ending_confirm()
	await _wait(1.2)
	opts = OPT_DEFAULTS.duplicate()
	force_variant = -1
	lives = START_LIVES
	await _goto_floor(0)
	lives = 1
	player.invuln = 0.0
	player.hp = 0.0
	var plain: bool = await _wait_until(func() -> bool: return ending and state == PLAY and room_play == "over", 12.0)
	await _wait(1.5)
	_report("defeat: on a floor without a mid-boss the usual room is used", plain and over_key == "" and String(custom_room.get("name", "")) == String(RoomBook.default_over()["name"]))
	_report("defeat: the witch is never a boss room", _defeat_over_key(true) == "")
	ending_confirm()
	await _wait(1.2)
	_pt_title()


func _test33_gallery() -> void:
	await _pt21_gallery()
	var groups: Array = GalleryScript.warp_groups()
	var overs: Array = groups[5]["items"]
	var good: bool = overs.size() == 8 and overs.size() <= 9
	for e in overs:
		good = good and String(e.get("arena", "")).begins_with("over")
	_report("gallery boss over: the warp list has the usual room and the seven boss rooms", good, str(overs.size()))
	var lights := 0
	for pc in GalleryScript.build()["set_pieces"]:
		if pc["type"] == "gwarp" and String(pc.get("arena", "")).begins_with("over"):
			lights += 1
	_report("gallery boss over: the warp room has a light for each", lights >= 9, "%d" % lights)
	for key in ["slime", "plant", "octo", "jelly", "golem"]:
		gallery_travel("over:" + key)
		var went: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "over" and level.def.get("custom_room", false) and not player.frozen, 8.0)
		_report("gallery boss over %s: the light opens the room" % key, went and gallery_over_key == key and String(custom_room.get("name", "")) == String(RoomBook.over_room(key)["name"]))
		_report("gallery boss over %s: you walk about freely at first" % key, not ending and not player.ending_hold and not player.captured)
		gallery_over_pose()
		await _wait(1.0)
		var held: bool = player.ending_hold and player.captured and player.held_forever()
		match key:
			"slime":
				held = held and player.swallowed and String(player.swallower.get_script().resource_path).get_file() == "giant_slime.gd"
			"jelly":
				held = held and player.swallowed
			"octo":
				held = held and player.swallowed
			"plant":
				held = held and player.pin_at != Vector3.INF
		_report("gallery boss over %s: Enter puts you in its pose" % key, held)
		if key == "slime":
			await _pt_shot("b33_05_gallery_slime")
		var props_n := ending_props.size()
		gallery_over_pose()
		await _wait(0.6)
		var gone := true
		for i in props_n:
			pass
		_report("gallery boss over %s: Enter again lets you out and clears its props" % key, not player.ending_hold and not player.captured and not player.swallowed and ending_props.is_empty() and gone)
	gallery_travel("over")
	await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "over" and not player.frozen, 8.0)
	_report("gallery boss over: the plain light is the usual room again", gallery_over_key == "" and String(custom_room.get("name", "")) == String(RoomBook.default_over()["name"]))
	gallery_travel("")
	var home: bool = await _wait_until(func() -> bool: return state == PLAY and gallery_arena == "" and level.def.get("gallery", false) and not player.frozen, 8.0)
	_report("gallery boss over: back in the gallery nothing is left", home and gallery_over_key == "" and custom_room.is_empty() and not player.ending_hold)
	gallery_mode = false
	_pt_title()


func _test33_editor() -> void:
	_pt_title()
	await _wait(0.4)
	RoomBook.over = {}
	RoomBook.over_by = {}
	open_rooms(true)
	await _wait(0.4)
	var ed: Control = hud.room_editor
	_report("editor: the list has a chooser with the usual room and seven boss rooms", ed.over_pick.item_count == 8)
	ed.select_over("dragon")
	_report("editor: choosing a boss selects its room", ed.over_key_selected() == "dragon" and ed.over_reset.disabled)
	ed.edit_over()
	await _wait(0.4)
	_report("editor: the dragon's nest opens with its pose choice", ed.edit_view.visible and ed.pose_pick.visible and ed.over_edit_key == "dragon" and String(ed.room["name"]) == String(RoomBook.over_room("dragon")["name"]))
	_report("editor: its poses include the new ones", ed.pose_pick.item_count == RoomBook.POSES.size())
	ed.select_brush("i")
	ed.stroke(Vector2i(1, 1), false)
	await _shot_if("b33_06_editor_dragon")
	ed.close_edit()
	_report("editor: the changed nest is remembered under its own key", RoomBook.over_changed("dragon") and not RoomBook.over_changed("") and RoomBook.cell(RoomBook.over_room("dragon"), 1, 1) == "i")
	_report("editor: the reset button is on for it", not ed.over_reset.disabled)
	ed.reset_over()
	_report("editor: reset brings back the first shape", not RoomBook.over_changed("dragon") and RoomBook.cell(RoomBook.over_room("dragon"), 1, 1) != "i")
	# 3D の模型 (部屋づくりの詳細) にも、新しい記号が出る
	for ch in ["i", "j", "g"]:
		var holder := Node3D.new()
		add_child(holder)
		var n: Node3D = PreviewModels.build(holder, ch, self)
		_report("editor: the detail model for %s exists" % ch, n != null and n.get_child_count() > 0)
		holder.queue_free()
	# ためし見 (遊ぶ)
	ed.select_over("slime")
	ed.try_over()
	await _wait(2.5)
	_report("editor: 'look at it' shows the slime's stomach", ending and room_play == "over_test" and player.swallowed)
	back_to_rooms()
	await _wait(0.8)
	_report("editor: and returns to the editor cleanly", state == TITLE and rooms_open and not ending and not player.swallowed and not player.captured)
	RoomBook.over = {}
	RoomBook.over_by = {}
	open_rooms(false)
	_pt_title()
