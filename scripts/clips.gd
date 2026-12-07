extends RefCounted
# タイムラインの動き (「自由な動き」): 時間に沿って関節の向きを決める「クリップ」を作り、場面に当てはめる。
#  オプションの「タイムラインの動き…」の画面 (clip_editor.gd) で作る。モデルごとに user://clips.json に保存する。
#
#  1 つの組 (set) は { "clips": {名前: クリップ}, "slots": {場面: クリップの名前}, "witch": {"scale", "y", "aura"}, "plant": {"scale", "y", "flower", "fy", "fz"} }
#  クリップは { "len": 長さ (秒), "loop": くり返すか, "tracks": {トラック名: [[時間, x, y, z], ...]} }
#    トラックは関節 (motion.gd の JOINTS) と、"body" (体全体の傾き)、"lift" (体の高さ。x だけ使う。メートル)。
#    時間で並んだキーの間は、なめらかにつなぐ。キーのないトラックは動かさない (0)。
#  場面 (slot) に割り当てたクリップは、その場面のふだんの動き (motion.gd の表や player.gd の決まった動き) のかわりに使う。
#    歩き・横歩き は足どりに合わせて進む (1 歩の 1 周期がクリップの長さ)。そのほかは時間どおり。投げるは、投げる動きの間にクリップを 1 回通す。
#  魔女の場面 (witch_*) は、魔女のモデル (witch_skin.gd) の動き。割り当てがない場面は、前の段階の場面 → ふだん → モデルの待機にもどる (witch_state_slot)。
#  "witch" は、魔女のモデルにしたときの大きさ (scale)・高さ (y)・まわりの泡の大きさ (aura) の倍率。
#  アルラウネの場面 (plant_*) は、アルラウネのモデル (plant_skin.gd) の動き。"plant" は、モデルの大きさ (scale)・高さ (y) と、
#  下半身の花の大きさ (flower)・高さ (fy)・前後 (fz) の調整 (花はモデルではなく、コードで作った花)。
#
#  人から受け取った値でも壊れないように、読み込むときは範囲に収める。

const Motion = preload("res://scripts/motion.gd")

const PATH := "user://clips.json"
const STANDARD_KEY := "__standard__"

const TRACKS := ["arm_r", "arm_l", "elbow_r", "elbow_l", "leg_r", "leg_l", "knee_r", "knee_l", "spine", "head", "body", "lift"]
const TRACK_NAMES := {"arm_r": "右腕", "arm_l": "左腕", "elbow_r": "右ひじ", "elbow_l": "左ひじ", "leg_r": "右足", "leg_l": "左足",
	"knee_r": "右ひざ", "knee_l": "左ひざ", "spine": "背骨", "head": "頭", "body": "体の傾き", "lift": "体の高さ"}
const MIRROR := {"arm_r": "arm_l", "arm_l": "arm_r", "elbow_r": "elbow_l", "elbow_l": "elbow_r",
	"leg_r": "leg_l", "leg_l": "leg_r", "knee_r": "knee_l", "knee_l": "knee_r"}

# 場面 (画面に並べる順)
const PLAYER_SLOTS := ["idle", "walk", "side", "struggle", "squeeze", "sleep", "float", "air", "throw"]
const WITCH_SLOTS := ["witch_idle", "witch_cast", "witch_rage", "witch_final", "witch_stun"]
const PLANT_SLOTS := ["plant_idle", "plant_cast", "plant_exposed"]
const SLOT_NAMES := {
	"idle": "待機 (立ち止まっている)", "walk": "歩き", "side": "横歩き (泡壁の細道)", "struggle": "もがき (泡の中)", "squeeze": "挟まれ",
	"sleep": "昏睡 (眠っている)", "float": "浮遊", "air": "空中 (ジャンプ・落下)", "throw": "針を投げる",
	"witch_idle": "魔女: ふだん", "witch_cast": "魔女: 技を使っているとき", "witch_rage": "魔女: 後半 (第2段階)",
	"witch_final": "魔女: 最後 (第3段階)", "witch_stun": "魔女: 気絶 (バリアが解けたとき)",
	"plant_idle": "アルラウネ: ふだん", "plant_cast": "アルラウネ: 技を使っているとき", "plant_exposed": "アルラウネ: むき出し (根を壊されたとき)",
}
const GAIT_SLOTS := ["walk", "side"]
const LEN_MIN := 0.2
const LEN_MAX := 20.0
const CLIPS_MAX := 24
const KEYS_MAX := 40            # 1 つのトラックのキーの数
const NAME_MAX := 24
const LIFT_LIM := 1.0
const WITCH_SCALE_MIN := 0.3
const WITCH_SCALE_MAX := 3.0
const WITCH_Y_LIM := 3.0
const PLANT_Y_LIM := 3.0

static var book: Dictionary = {}    # 保存名 -> 組 (標準から変えたモデルだけ)


static func witch_std() -> Dictionary:
	return {"scale": 1.0, "y": 0.0, "aura": 1.0}


static func plant_std() -> Dictionary:
	return {"scale": 1.0, "y": 0.0, "flower": 1.0, "fy": 0.0, "fz": 0.0}


static func empty_set() -> Dictionary:
	return {"clips": {}, "slots": {}, "witch": witch_std(), "plant": plant_std()}


static func new_clip() -> Dictionary:
	return {"len": 2.0, "loop": true, "tracks": {}}


static func key_of(skin_path: String) -> String:
	return STANDARD_KEY if skin_path == "" else skin_path.get_file()


static func set_for(key: String) -> Dictionary:
	return (book[key] as Dictionary).duplicate(true) if book.has(key) else empty_set()


static func is_standard(cset: Dictionary) -> bool:
	return to_data(cset) == to_data(empty_set())


# 変えた組を覚える (標準に戻っていたら消す)。write = ファイルにも書く
static func remember(key: String, cset: Dictionary, write: bool) -> void:
	if is_standard(cset):
		book.erase(key)
	else:
		book[key] = cset.duplicate(true)
	if write:
		save_book()


# ---- 計算 ----

# そのトラックの、時間 t での値 (Vector3)。loop のときは、最後のキーから最初のキーへもつなぐ
static func track_value(track: Array, t: float, clip_len: float, loop: bool) -> Vector3:
	var n := track.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return _v(track[0])
	t = fposmod(t, clip_len) if loop else clampf(t, 0.0, clip_len)
	var a: Array = track[0]
	var b: Array = track[n - 1]
	if t <= float(a[0]):
		if not loop:
			return _v(a)
		# 最後のキーから、最初のキーまで (1 周ぶん先へ)
		return _mix(b, a, float(b[0]) - clip_len, float(a[0]), t)
	if t >= float(b[0]):
		if not loop:
			return _v(b)
		return _mix(b, a, float(b[0]), float(a[0]) + clip_len, t)
	for i in n - 1:
		var k0: Array = track[i]
		var k1: Array = track[i + 1]
		if t >= float(k0[0]) and t <= float(k1[0]):
			return _mix(k0, k1, float(k0[0]), float(k1[0]), t)
	return _v(b)


static func _v(k: Array) -> Vector3:
	return Vector3(float(k[1]), float(k[2]), float(k[3]))


static func _mix(k0: Array, k1: Array, t0: float, t1: float, t: float) -> Vector3:
	if t1 - t0 < 0.0001:
		return _v(k1)
	var u := clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)      # 両端でゆるやかに
	return _v(k0).lerp(_v(k1), u)


# クリップの、時間 t での姿勢 {"joints": {関節: Vector3 (すべての関節)}, "body": Vector3, "lift": float}
static func sample(clip: Dictionary, t: float) -> Dictionary:
	var tracks: Dictionary = clip["tracks"]
	var len := float(clip["len"])
	var loop: bool = clip["loop"]
	var joints := {}
	for j in Motion.JOINTS:
		joints[j] = track_value(tracks.get(j, []), t, len, loop)
	return {"joints": joints, "body": track_value(tracks.get("body", []), t, len, loop),
		"lift": track_value(tracks.get("lift", []), t, len, loop).x}


# その場面に割り当てたクリップ (なければ空)
static func slot_clip(cset: Dictionary, slot: String) -> Dictionary:
	var nm := String((cset["slots"] as Dictionary).get(slot, ""))
	if nm == "" or not (cset["clips"] as Dictionary).has(nm):
		return {}
	return cset["clips"][nm]


# 歩き・横歩きは、足どりの位相 (ラジアン) を 1 周期のクリップの時間にする
static func slot_time(clip: Dictionary, slot: String, t: float) -> float:
	if slot in GAIT_SLOTS:
		return fposmod(t / TAU, 1.0) * float(clip["len"])
	return t


# 魔女が いまの状態 (idle / cast / rage / final / stun) で使う場面と、そのクリップ。
#  技 (cast) の割り当てがなければ、いまの段階の場面を使う。段階の割り当てもなければ ふだん → なければ空 (ふだんのモデルの待機)
static func witch_state_slot(cset: Dictionary, state: String, stage: int) -> String:
	var order: Array = []
	if state == "cast":
		order.append("witch_cast")
	if state == "stun":
		order.append("witch_stun")
	if stage >= 3 or state == "final":
		order.append("witch_final")
	if stage >= 2 or state == "rage" or state == "final":
		order.append("witch_rage")
	order.append("witch_idle")
	for s in order:
		if not slot_clip(cset, s).is_empty():
			return s
	return ""


# アルラウネがいまの状態 (idle / cast / exposed) で使う場面。割り当てがなければ ふだん → なければ空 (ふだんのモデルの待機)
static func plant_state_slot(cset: Dictionary, state: String) -> String:
	var order: Array = []
	if state == "exposed":
		order.append("plant_exposed")
	if state == "cast":
		order.append("plant_cast")
	order.append("plant_idle")
	for s in order:
		if not slot_clip(cset, s).is_empty():
			return s
	return ""


# ---- 保存と読み込み ----

static func _num(v, lo: float, hi: float, fallback: float) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return fallback
	return clampf(float(v), lo, hi)


static func clean_name(v) -> String:
	var nm := str(v).strip_edges()
	for bad in ["\n", "\r", "\t"]:
		nm = nm.replace(bad, " ")
	return nm.substr(0, NAME_MAX)


static func _clip_from(d) -> Dictionary:
	var out := new_clip()
	if not (d is Dictionary):
		return out
	out["len"] = _num(d.get("len"), LEN_MIN, LEN_MAX, 2.0)
	var lp = d.get("loop")
	out["loop"] = not (lp is bool and not lp)
	var tr = d.get("tracks")
	if tr is Dictionary:
		for k in TRACKS:
			var list = tr.get(k)
			if not (list is Array):
				continue
			var keys: Array = []
			for e in list:
				if not (e is Array) or (e as Array).size() != 4 or keys.size() >= KEYS_MAX:
					continue
				var lim := LIFT_LIM if k == "lift" else Motion.ANGLE_MAX
				keys.append([_num(e[0], 0.0, out["len"], 0.0), _num(e[1], -lim, lim, 0.0), _num(e[2], -lim, lim, 0.0), _num(e[3], -lim, lim, 0.0)])
			keys.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
			if not keys.is_empty():
				out["tracks"][k] = keys
	return out


static func from_data(data) -> Dictionary:
	var out := empty_set()
	if not (data is Dictionary):
		return out
	var cl = data.get("clips")
	if cl is Dictionary:
		for k in cl:
			var nm := clean_name(k)
			if nm != "" and (out["clips"] as Dictionary).size() < CLIPS_MAX and not (out["clips"] as Dictionary).has(nm):
				out["clips"][nm] = _clip_from(cl[k])
	var sl = data.get("slots")
	if sl is Dictionary:
		for k in sl:
			if (k in PLAYER_SLOTS or k in WITCH_SLOTS or k in PLANT_SLOTS) and (out["clips"] as Dictionary).has(clean_name(sl[k])):
				out["slots"][String(k)] = clean_name(sl[k])
	var w = data.get("witch")
	if w is Dictionary:
		out["witch"]["scale"] = _num(w.get("scale"), WITCH_SCALE_MIN, WITCH_SCALE_MAX, 1.0)
		out["witch"]["y"] = _num(w.get("y"), -WITCH_Y_LIM, WITCH_Y_LIM, 0.0)
		out["witch"]["aura"] = _num(w.get("aura"), WITCH_SCALE_MIN, WITCH_SCALE_MAX, 1.0)
	var pl = data.get("plant")
	if pl is Dictionary:
		out["plant"]["scale"] = _num(pl.get("scale"), WITCH_SCALE_MIN, WITCH_SCALE_MAX, 1.0)
		out["plant"]["y"] = _num(pl.get("y"), -PLANT_Y_LIM, PLANT_Y_LIM, 0.0)
		out["plant"]["flower"] = _num(pl.get("flower"), WITCH_SCALE_MIN, WITCH_SCALE_MAX, 1.0)
		out["plant"]["fy"] = _num(pl.get("fy"), -PLANT_Y_LIM, PLANT_Y_LIM, 0.0)
		out["plant"]["fz"] = _num(pl.get("fz"), -PLANT_Y_LIM, PLANT_Y_LIM, 0.0)
	return out


static func to_data(cset: Dictionary) -> Dictionary:
	var clips := {}
	for nm in cset["clips"]:
		var c: Dictionary = cset["clips"][nm]
		var tracks := {}
		for k in c["tracks"]:
			var keys: Array = []
			for e in c["tracks"][k]:
				keys.append([snappedf(float(e[0]), 0.001), snappedf(float(e[1]), 0.0001), snappedf(float(e[2]), 0.0001), snappedf(float(e[3]), 0.0001)])
			tracks[k] = keys
		clips[nm] = {"len": snappedf(float(c["len"]), 0.001), "loop": bool(c["loop"]), "tracks": tracks}
	var w: Dictionary = cset["witch"]
	var pl: Dictionary = cset["plant"]
	var pout := {}
	for k in ["scale", "y", "flower", "fy", "fz"]:
		pout[k] = snappedf(float(pl[k]), 0.0001)
	return {"clips": clips, "slots": (cset["slots"] as Dictionary).duplicate(), "witch": {"scale": snappedf(float(w["scale"]), 0.0001),
		"y": snappedf(float(w["y"]), 0.0001), "aura": snappedf(float(w["aura"]), 0.0001)}, "plant": pout}


static func load_book() -> void:
	book.clear()
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		for k in data:
			book[String(k)] = from_data(data[k])


static func save_book() -> void:
	var data := {}
	for k in book:
		data[k] = to_data(book[k])
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


# ---- 作り方の補助 (画面から使う) ----

# 動きの表 (motion.gd) の 1 つの動きを、クリップに焼き込む。count 個のキーを、長さ len に等間隔で打つ
#  歩き・横歩きは、1 周期 (位相 0〜2π) をそのまま。ほかは、時間 0〜len の動きをそのまま (くり返すと つなぎ目がずれることがある)
static func bake(motion: Dictionary, kind: String, len: float, count: int = 12) -> Dictionary:
	var clip := new_clip()
	clip["len"] = clampf(len, LEN_MIN, LEN_MAX)
	clip["loop"] = true
	var gait: bool = kind in Motion.GAIT_KINDS
	for j in Motion.JOINTS:
		var keys: Array = []
		for i in count:
			var u := float(i) / float(count)
			var t := u * TAU if gait else u * float(clip["len"])
			var a: Vector3 = Motion.angle(motion[kind][j], kind, t, 1.0)
			keys.append([snappedf(u * float(clip["len"]), 0.001), a.x, a.y, a.z])
		clip["tracks"][j] = keys
	return clip
