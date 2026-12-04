extends RefCounted
# キャラクターの動き (待機・歩き・横歩き・もがき・挟まれ) の数値の表。オプションの「モーションの設定」で変えられる。
#  浮遊・ジャンプ・足の泡玉・昏睡・針を投げる動きは、ここではなく player.gd で決まっている。
#
#  1 つの動きの「組」(set) は { "idle": {関節: 項目}, "walk": {…}, "side": {…}, "struggle": {…}, "squeeze": {…}, "body": Vector3 }。
#  side は泡壁の細道 (狭い通路) の横歩き。歩きと同じく、歩幅に合わせて動く。
#  角度はラジアン (1.0 ≒ 57度)。モデルの向きで  x: 前(+)/後(-) に振る   y: ひねる   z: 横に開く (右手足は +、左手足は - で外側)
#    base  : いつもの姿勢
#    wave  : 揺れの幅 (sin 波)。もがきでは、連打している間の じたばた
#    freq  : 揺れの速さ (待機は 1 秒あたりのラジアン、歩きは歩幅に対する倍率、もがきは じたばた の速さ)
#    phase : 揺れのずれ (左右で半分ずらすと交互に動く)
#    half  : 片側だけに曲げる (揺れが base から wave の向きにだけ動く。ひじ・ひざが逆に折れないように)
#    push  : (もがき) 連打した瞬間に加わる量
#    idle / idle_freq : (もがき) 連打していなくても、ゆっくり揺れる幅と速さ
#  body は、もがいている間に体全体が回る量 (x / z の揺れ幅、y は 1 秒あたりの回転)。
#
#  変えた組は、モデルごとに user://motions.json に保存する (標準のままのモデルは保存しない)。

const PATH := "user://motions.json"
const STANDARD_KEY := "__standard__"   # 標準の体の保存名

const KINDS := ["idle", "walk", "side", "struggle", "squeeze"]
const KIND_NAMES := {"idle": "待機", "walk": "歩き", "side": "横歩き", "struggle": "もがき", "squeeze": "挟まれ"}
const GAIT_KINDS := ["walk", "side"]          # 歩幅に合わせて動くもの (freq は歩幅に対する倍率)
const SIDE_STRIDE := 3.4                      # 横歩きの歩幅 (進んだ距離に対する位相の進み。歩きは 1.9)
const PUSH_KINDS := ["struggle", "squeeze"]   # 連打で動きが変わるもの
const JOINTS := ["arm_r", "arm_l", "elbow_r", "elbow_l", "leg_r", "leg_l", "knee_r", "knee_l", "spine", "head"]
const JOINT_NAMES := {"arm_r": "右腕", "arm_l": "左腕", "elbow_r": "右ひじ", "elbow_l": "左ひじ", "leg_r": "右足",
	"leg_l": "左足", "knee_r": "右ひざ", "knee_l": "左ひざ", "spine": "背骨", "head": "頭"}
const MIRROR := {"arm_r": "arm_l", "arm_l": "arm_r", "elbow_r": "elbow_l", "elbow_l": "elbow_r",
	"leg_r": "leg_l", "leg_l": "leg_r", "knee_r": "knee_l", "knee_l": "knee_r"}
const VEC_FIELDS := ["base", "wave", "push", "idle"]
const NUM_FIELDS := ["freq", "phase", "idle_freq"]
const PRESETS := ["standard", "calm", "big", "limp"]
const PRESET_NAMES := {"standard": "標準", "calm": "おとなしい", "big": "大きく動く", "limp": "ぐったり"}

const BODY_STD := Vector3(0.3, 0.5, 0.25)
const ANGLE_MAX := PI           # 角度の上限
const FREQ_MAX := 30.0

# 標準の動き (書いていない項目は 0 / 速さ 1.0)
const IDLE_STD := {
	"arm_r": {"base": Vector3(0, 0, 0.08), "wave": Vector3(0, 0, 0.04), "freq": 2.0},
	"arm_l": {"base": Vector3(0, 0, -0.08), "wave": Vector3(0, 0, -0.04), "freq": 2.0},
}
const WALK_STD := {
	"arm_r": {"wave": Vector3(0.64, 0, 0), "phase": PI},
	"arm_l": {"wave": Vector3(0.64, 0, 0)},
	"leg_r": {"wave": Vector3(0.8, 0, 0)},
	"leg_l": {"wave": Vector3(0.8, 0, 0), "phase": PI},
}
# 泡壁の細道の横歩き: 両手を前の膜について、足を片方ずつ横へ送る (足とひざは、半周ずれて片側だけに動く)
const SIDE_STD := {
	"arm_r":   {"base": Vector3(0.75, 0, 0.7), "wave": Vector3(0, 0, 0.1)},
	"arm_l":   {"base": Vector3(0.75, 0, -0.7), "wave": Vector3(0, 0, 0.1)},
	"leg_r":   {"base": Vector3(0, 0, 0.08), "wave": Vector3(0, 0, 0.3), "half": true},
	"leg_l":   {"base": Vector3(0, 0, -0.08), "wave": Vector3(0, 0, -0.3), "phase": PI, "half": true},
	"elbow_r": {"base": Vector3(1.0, 0, 0)},
	"elbow_l": {"base": Vector3(1.0, 0, 0)},
	"knee_r":  {"wave": Vector3(-0.36, 0, 0), "half": true},
	"knee_l":  {"wave": Vector3(-0.36, 0, 0), "phase": PI, "half": true},
	"spine":   {"wave": Vector3(0, 0, 0.08)},
}
const STRUGGLE_STD := {
	"arm_r":   {"base": Vector3(-0.5, 0.0, 1.7), "push": Vector3(-0.6, 0, 0), "wave": Vector3(0, 0, 0.35), "freq": 16.0},
	"arm_l":   {"base": Vector3(-0.5, 0.0, -1.7), "push": Vector3(-0.6, 0, 0), "wave": Vector3(0, 0, -0.35), "freq": 16.0},
	"leg_r":   {"base": Vector3(0.5, 0.0, 0.15), "wave": Vector3(0.6, 0, 0), "freq": 13.0, "idle": Vector3(0.12, 0, 0), "idle_freq": 1.3},
	"leg_l":   {"base": Vector3(-0.3, 0.0, -0.15), "wave": Vector3(-0.6, 0, 0), "freq": 13.0, "idle": Vector3(-0.12, 0, 0), "idle_freq": 1.3},
	"elbow_r": {"base": Vector3(0.9, 0, 0), "wave": Vector3(0.4, 0, 0), "freq": 16.0, "phase": 1.2},
	"elbow_l": {"base": Vector3(0.9, 0, 0), "wave": Vector3(0.4, 0, 0), "freq": 16.0, "phase": 1.2},
	"knee_r":  {"base": Vector3(-0.8, 0, 0), "wave": Vector3(-0.5, 0, 0), "freq": 13.0, "phase": 0.8},
	"knee_l":  {"base": Vector3(-0.4, 0, 0), "wave": Vector3(-0.5, 0, 0), "freq": 13.0, "phase": 2.4},
	"spine":   {"base": Vector3(-0.15, 0, 0), "push": Vector3(-0.15, 0, 0), "freq": 12.0, "idle": Vector3(0, 0.12, 0.05), "idle_freq": 0.9},
	"head":    {"base": Vector3(0.1, 0, 0), "wave": Vector3(0, 0.25, 0), "freq": 9.0, "idle": Vector3(0.08, 0, 0), "idle_freq": 1.1},
}

# 膜に挟まれている間: 両腕で膜を押しのけ、足を踏んばる。連打すると腕が伸びて、膜をぐっと押し返す
const SQUEEZE_STD := {
	"arm_r":   {"base": Vector3(0.35, 0, 1.15), "push": Vector3(0, 0, 0.35), "wave": Vector3(0.25, 0, 0.1), "freq": 9.0, "idle": Vector3(0.08, 0, 0.06), "idle_freq": 1.4},
	"arm_l":   {"base": Vector3(0.35, 0, -1.15), "push": Vector3(0, 0, -0.35), "wave": Vector3(-0.25, 0, -0.1), "freq": 9.0, "idle": Vector3(-0.08, 0, -0.06), "idle_freq": 1.4},
	"leg_r":   {"base": Vector3(0.12, 0, 0.14), "wave": Vector3(0.22, 0, 0), "freq": 8.0},
	"leg_l":   {"base": Vector3(-0.08, 0, -0.14), "wave": Vector3(-0.22, 0, 0), "freq": 8.0},
	"elbow_r": {"base": Vector3(1.15, 0, 0), "push": Vector3(-0.6, 0, 0), "wave": Vector3(0.3, 0, 0), "freq": 9.0, "phase": 1.0},
	"elbow_l": {"base": Vector3(1.15, 0, 0), "push": Vector3(-0.6, 0, 0), "wave": Vector3(0.3, 0, 0), "freq": 9.0, "phase": 1.0},
	"knee_r":  {"base": Vector3(-0.35, 0, 0), "wave": Vector3(-0.25, 0, 0), "freq": 8.0, "phase": 0.8},
	"knee_l":  {"base": Vector3(-0.2, 0, 0), "wave": Vector3(-0.25, 0, 0), "freq": 8.0, "phase": 2.4},
	"spine":   {"idle": Vector3(0, 0.14, 0.07), "idle_freq": 1.2, "wave": Vector3(0, 0.12, 0), "freq": 7.0},
	"head":    {"base": Vector3(0.05, 0, 0), "wave": Vector3(0, 0.2, 0), "freq": 6.0, "idle": Vector3(0.08, 0.15, 0), "idle_freq": 0.9},
}

static var book: Dictionary = {}    # 保存名 -> 組 (標準から変えたモデルだけ)


static func _entry(src: Dictionary, kind: String) -> Dictionary:
	return {
		"base": src.get("base", Vector3.ZERO), "wave": src.get("wave", Vector3.ZERO),
		"push": src.get("push", Vector3.ZERO), "idle": src.get("idle", Vector3.ZERO),
		"freq": float(src.get("freq", 12.0 if kind in PUSH_KINDS else 1.0)), "phase": float(src.get("phase", 0.0)),
		"idle_freq": float(src.get("idle_freq", 1.0)), "half": bool(src.get("half", false)),
	}


# 標準の、1 つの動き (idle / walk / struggle) の表
static func std_kind(kind: String) -> Dictionary:
	var table: Dictionary = {"idle": IDLE_STD, "walk": WALK_STD, "side": SIDE_STD, "struggle": STRUGGLE_STD, "squeeze": SQUEEZE_STD}[kind]
	var out := {}
	for j in JOINTS:
		out[j] = _entry(table.get(j, {}), kind)
	return out


static func defaults() -> Dictionary:
	return {"idle": std_kind("idle"), "walk": std_kind("walk"), "side": std_kind("side"), "struggle": std_kind("struggle"), "squeeze": std_kind("squeeze"), "body": BODY_STD}


# その瞬間の関節の角度 {関節: Vector3}
#  t: 時間 (待機は秒、歩き・横歩きは歩幅の位相、もがきは閉じ込められてからの秒)
#  amp: 揺れの大きさ (歩き・横歩きは速さ 0〜1.2、もがきは連打の勢い 0〜1、待機は 1)
static func pose(motion: Dictionary, kind: String, t: float, amp: float) -> Dictionary:
	var out := {}
	var table: Dictionary = motion[kind]
	for j in JOINTS:
		out[j] = angle(table[j], kind, t, amp)
	return out


static func angle(e: Dictionary, kind: String, t: float, amp: float) -> Vector3:
	var ph: float = e["phase"]
	var w := sin(t * float(e["freq"]) + ph)
	if e["half"]:
		w = 0.5 + 0.5 * w
	var r: Vector3 = (e["base"] as Vector3) + (e["wave"] as Vector3) * w * amp
	if kind in PUSH_KINDS:
		r += (e["push"] as Vector3) * amp
		r += (e["idle"] as Vector3) * sin(t * float(e["idle_freq"]) + ph)
	return r


# 左右を一緒に変える: 片方の項目の axis を value にしたとき、反対側に入れる値。
#  いまの左右が逆向き (交互の動きなど) なら逆向きのまま、そうでなければ左右対称 (前後は同じ、ひねり・開きは反対)
static func mirror_value(this_old: float, other_old: float, value: float, axis: int) -> float:
	var sign_rel := 1.0 if axis == 0 else -1.0
	if absf(this_old) > 0.001 and absf(other_old) > 0.001:
		sign_rel = 1.0 if this_old * other_old > 0.0 else -1.0
	return value * sign_rel


# 用意された動き方。いつも標準の表から作るので、何度押しても同じになる
static func preset(kind: String, name: String) -> Dictionary:
	var out := std_kind(kind)
	if name == "standard":
		return out
	var amp := 1.0
	var spd := 1.0
	match name:
		"calm":
			amp = 0.45
			spd = 0.7
		"big":
			amp = 1.45
			spd = 1.2
		"limp":
			amp = 0.3
			spd = 0.5
	for j in JOINTS:
		var e: Dictionary = out[j]
		e["wave"] = (e["wave"] as Vector3) * amp
		e["push"] = (e["push"] as Vector3) * amp
		e["idle"] = (e["idle"] as Vector3) * maxf(amp, 0.6)
		if not (kind in GAIT_KINDS):     # 歩き・横歩きの速さは足どりに合わせるので変えない
			e["freq"] = float(e["freq"]) * spd
			e["idle_freq"] = float(e["idle_freq"]) * spd
	if name == "big":
		# もともと小さい動きの関節にも、少し揺れを足す
		if kind == "idle":
			out["arm_r"]["wave"] = Vector3(0.05, 0, 0.14)
			out["arm_l"]["wave"] = Vector3(0.05, 0, -0.14)
			out["spine"]["wave"] = Vector3(0, 0.12, 0)
			out["spine"]["freq"] = 1.2
			out["head"]["wave"] = Vector3(0.06, 0.18, 0)
			out["head"]["freq"] = 0.9
		elif kind == "walk":
			out["spine"]["wave"] = Vector3(0, 0.14, 0)
			out["knee_r"]["wave"] = Vector3(-0.7, 0, 0)
			out["knee_r"]["phase"] = PI * 0.5
			out["knee_r"]["half"] = true
			out["knee_l"]["wave"] = Vector3(-0.7, 0, 0)
			out["knee_l"]["phase"] = PI * 1.5
			out["knee_l"]["half"] = true
	elif name == "limp":
		# 力が抜けて、背中を丸めてうつむく
		out["spine"]["base"] = (out["spine"]["base"] as Vector3) + Vector3(-0.22, 0, 0)
		out["head"]["base"] = (out["head"]["base"] as Vector3) + Vector3(-0.35, 0, 0)
		for j in ["arm_r", "arm_l"]:
			var b: Vector3 = out[j]["base"]
			out[j]["base"] = Vector3(0.15, b.y, b.z * (0.35 if kind in PUSH_KINDS else 1.0))
		if kind in PUSH_KINDS:
			for j in ["elbow_r", "elbow_l"]:
				out[j]["base"] = Vector3(0.35, 0, 0)
	return out


# ---- 保存と読み込み ----

static func key_of(skin_path: String) -> String:
	return STANDARD_KEY if skin_path == "" else skin_path.get_file()


# そのモデルの組の写し (保存がなければ標準)
static func set_for(key: String) -> Dictionary:
	return (book[key] as Dictionary).duplicate(true) if book.has(key) else defaults()


static func is_standard(motion: Dictionary) -> bool:
	return to_data(motion) == to_data(defaults())


# 変えた組を覚える (標準に戻っていたら消す)。write = ファイルにも書く
static func remember(key: String, motion: Dictionary, write: bool) -> void:
	if is_standard(motion):
		book.erase(key)
	else:
		book[key] = motion.duplicate(true)
	if write:
		save_book()


static func _num(v, lo: float, hi: float, fallback: float) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return fallback
	return clampf(float(v), lo, hi)


# ファイルに書く形 (Vector3 は [x, y, z])
static func to_data(motion: Dictionary) -> Dictionary:
	var out := {}
	for kind in KINDS:
		var kd := {}
		for j in JOINTS:
			var e: Dictionary = motion[kind][j]
			var d := {}
			for f in VEC_FIELDS:
				var v: Vector3 = e[f]
				d[f] = [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]
			for f in NUM_FIELDS:
				d[f] = snappedf(float(e[f]), 0.0001)
			d["half"] = bool(e["half"])
			kd[j] = d
		out[kind] = kd
	var b: Vector3 = motion["body"]
	out["body"] = [snappedf(b.x, 0.0001), snappedf(b.y, 0.0001), snappedf(b.z, 0.0001)]
	return out


# 読み込んだ形を組にする (ない項目・おかしな値は標準のまま)
static func from_data(data) -> Dictionary:
	var out := defaults()
	if not (data is Dictionary):
		return out
	for kind in KINDS:
		var kd = data.get(kind, {})
		if not (kd is Dictionary):
			continue
		for j in JOINTS:
			var d = kd.get(j, {})
			if not (d is Dictionary):
				continue
			var e: Dictionary = out[kind][j]
			for f in VEC_FIELDS:
				e[f] = _vec(d.get(f), e[f], ANGLE_MAX)
			e["freq"] = _num(d.get("freq"), 0.0, FREQ_MAX, e["freq"])
			e["phase"] = _num(d.get("phase"), -TAU, TAU, e["phase"])
			e["idle_freq"] = _num(d.get("idle_freq"), 0.0, FREQ_MAX, e["idle_freq"])
			if d.get("half") is bool:
				e["half"] = d["half"]
	out["body"] = _vec(data.get("body"), out["body"], TAU)
	return out


static func _vec(v, fallback: Vector3, lim: float) -> Vector3:
	if not (v is Array) or (v as Array).size() != 3:
		return fallback
	return Vector3(_num(v[0], -lim, lim, fallback.x), _num(v[1], -lim, lim, fallback.y), _num(v[2], -lim, lim, fallback.z))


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
