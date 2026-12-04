extends RefCounted
# 敵と泡の出現率 (オプションの「出現率」)。
#  かんたん設定 : 「よく出る敵」「よく出る泡」をいくつでも選んで (main.favs)、どれくらい多くするかを決める (main.opts の …_rate)。
#                 選んだものは、増やす分を同じ割合で分け合う。
#  高度な設定   : 敵の種類ごとの出やすさと、泡を使うものごとの泡の割合を数で決める (main.rates)。
#                 数がぜんぶ 0 の項目は「標準のまま」(かんたん設定があればそれに従う)。
#
#  main.rates は { "enemy": {敵の記号: 数}, "slime": {泡の種類: 数}, … } の形 (settings.cfg の [rates] に保存)。
#  泡の種類は「その割合どおりに並べた長さ 100 くらいの一覧」にして返すので、使う側は
#  kinds[randi() % kinds.size()] や、順番に使う書き方のままでよい。

const KINDS := ["capture", "bind", "heavy", "confuse", "float", "blind", "shrink", "hiccup",
	"dark", "allure", "sticky", "hypno", "return", "bounce", "rainbow", "sleepy"]
const KIND_NAMES := {"capture": "閉じ込め", "bind": "手錠・足かせ", "heavy": "鈍足", "confuse": "混乱", "float": "浮遊",
	"blind": "泡視界", "shrink": "縮小", "hiccup": "しゃっくり", "dark": "暗闇", "allure": "泡魅了", "sticky": "粘着",
	"hypno": "催眠", "return": "帰還", "bounce": "弾力", "rainbow": "虹色", "sleepy": "眠気"}
# ※ v1.6 までの「よく出る敵」はこの並びの番号で保存していた (読みこむときに引き継ぐ) ので、新しい敵はいちばん後ろに足す
const ENEMIES := ["s", "m", "K", "J", "Z", "r", "L", "d", "w"]
const ENEMY_NAMES := {"s": "泡スライム", "m": "シャボン魔導士", "K": "泡吹き蟹", "J": "泡クラゲ", "Z": "泡コウモリ",
	"r": "泡の竜巻", "L": "シャボンの妖精", "d": "中泡スライム", "w": "泡羊"}
# 出禁にできる泡 (透明の「閉じ込め」は、代わりに出す泡としていつも残す)
const BANNABLE := ["bind", "heavy", "confuse", "float", "blind", "shrink", "hiccup",
	"dark", "allure", "sticky", "hypno", "return", "bounce", "rainbow", "sleepy"]
# 出禁の泡の代わりには選ばない泡 (体を運んだり弾いたりするので、急に出てくると困る)
const SPECIAL := ["capture", "return", "bounce", "rainbow"]
# 泡を使うもの (高度な設定の項目)。"enemy" は敵の出やすさの項目
const TARGETS := ["slime", "mage", "crab", "jelly", "bat", "tornado", "fairy", "sheep", "cannon", "trap", "boss"]
const TARGET_NAMES := {"enemy": "敵の出やすさ", "slime": "泡スライム", "mage": "シャボン魔導士", "crab": "泡吹き蟹",
	"jelly": "泡クラゲ", "bat": "泡コウモリ", "tornado": "泡の竜巻", "fairy": "シャボンの妖精", "sheep": "泡羊", "cannon": "泡大砲・泡砲台",
	"trap": "そのほかの罠", "boss": "中ボス・ラスボス"}
# かんたん設定の「多くする度合い」: 少し多め / 多め / そればかり
const SHARES := [0.4, 0.7, 1.0]
const MAX_WEIGHT := 100
const BAG := 100


static func total(w: Dictionary) -> float:
	var s := 0.0
	for k in w:
		s += maxf(float(w[k]), 0.0)
	return s


# 保存されていた値を、使える形にそろえる (知らない名前・おかしな数は捨てる)
static func sanitize(src: Dictionary) -> Dictionary:
	var out := {}
	for key in ["enemy"] + TARGETS:
		var d = src.get(key, {})
		if not (d is Dictionary):
			continue
		var allow: Array = ENEMIES if key == "enemy" else KINDS
		var clean := {}
		for k in d:
			if allow.has(k) and int(d[k]) > 0:
				clean[k] = mini(int(d[k]), MAX_WEIGHT)
		if not clean.is_empty():
			out[key] = clean
	return out


# 一覧 (同じものが何回も入っていてよい) を {名前: 割合} にする
static func _share_of(base: Array) -> Dictionary:
	var out := {}
	for k in base:
		out[k] = float(out.get(k, 0.0)) + 1.0 / base.size()
	return out


# 一覧から出禁の泡を抜いたもの
static func without(list: Array, bans: Dictionary) -> Array:
	return list.filter(func(k: Variant) -> bool: return not bans.has(k))


# 出禁の泡の代わりに選ぶ候補。layer (その層の泡の一覧) にあるものを先に使う
static func substitutes(layer: Array, bans: Dictionary) -> Array:
	var out := without(layer, bans).filter(func(k: String) -> bool: return not (k in SPECIAL))
	if out.is_empty():
		out = without(KINDS, bans).filter(func(k: String) -> bool: return not (k in SPECIAL))
	return out if not out.is_empty() else ["capture"]


# {名前: 重み} から、その割合どおりの長さ BAG くらいの一覧を作る (重みがあるものは必ず1つは入る)
static func make_bag(weights: Dictionary) -> Array:
	var sum := total(weights)
	var out: Array = []
	if sum <= 0.0:
		return out
	for k in weights:
		var w := float(weights[k])
		if w <= 0.0:
			continue
		for i in maxi(1, roundi(w / sum * BAG)):
			out.append(k)
	out.shuffle()
	return out


# target が使う泡の一覧。base は層ごとの標準の一覧。
#  custom = 高度な設定のその項目 ({} なら指定なし)、favs = かんたん設定の「よく出る泡」([] なら指定なし)
static func kinds(base: Array, custom: Dictionary, favs: Array, share: float) -> Array:
	if total(custom) > 0.0:
		return make_bag(custom)
	if favs.is_empty():
		return base
	var w := {}
	if share < 1.0 and not base.is_empty():
		var b := _share_of(base)
		for k in b:
			w[k] = float(b[k]) * (1.0 - share)
	for f in favs:
		w[f] = float(w.get(f, 0.0)) + share / favs.size()
	return make_bag(w)


# ランダム生成の「敵の場所」の表 ({記号: 重み, ".": 空き}) に、出やすさの設定を反映する。
#  空きになる割合は変えずに、敵の中の内訳だけを入れかえる
static func enemy_table(base: Dictionary, custom: Dictionary, favs: Array, share: float) -> Dictionary:
	var use_custom := total(custom) > 0.0
	if not use_custom and favs.is_empty():
		return base
	var foe_sum := 0.0
	for k in base:
		if k != ".":
			foe_sum += float(base[k])
	foe_sum = maxf(foe_sum, 1.0)
	var w := {}
	if use_custom:
		var sum := total(custom)
		for k in custom:
			if float(custom[k]) > 0.0:
				w[k] = float(custom[k]) / sum
	else:
		for k in base:
			if k != ".":
				w[k] = float(base[k]) / foe_sum * (1.0 - share)
		for f in favs:
			w[f] = float(w.get(f, 0.0)) + share / favs.size()
	var out := {}
	if base.has("."):
		out["."] = base["."]
	for k in w:
		if float(w[k]) > 0.0:
			out[k] = float(w[k]) * foe_sum
	return out
