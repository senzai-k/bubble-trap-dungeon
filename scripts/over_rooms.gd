extends RefCounted
# 中ボスに敗れたときに行く、ボス別のゲームオーバーの部屋のはじめの形。
#  灯がすべて消えたとき、その層の中ボスが生きていれば、そのボスにちなんだ部屋へ運ばれる (オプション「ゲームオーバー」が「専用の部屋へ」のとき。
#  main.gd の _defeat_over_key)。部屋の中身は部屋づくりの部屋と同じ形で、部屋づくりの「ボス別のゲームオーバーの部屋」から自由に作りかえられる。
#  部屋は、その中ボスの戦いの広間の複製。ボスは眠ったまま、主人公は pose のとおりに包まれる (くわしくは default_for)。
#  RoomBook.clean() を通すので、ここでは名前・地図・見た目・ようすだけ書けばよい。

const KEYS := ["slime", "plant", "jelly", "octo", "dragon", "golem", "crab"]

# 画面に出す名前 (部屋の名前とは別)
const NAMES := {
	"slime": "巨大泡スライム", "plant": "アルラウネ", "jelly": "泡クラゲの女王", "octo": "シャボンオクトパス",
	"dragon": "泡ドラゴン", "golem": "泡ゴーレム", "crab": "シャボンガニ",
}

# ギャラリーの行き先 (T の一覧・ワープ部屋の光) に出す文: 一覧の案内 / 光の名前
const TITLES := {
	"slime": "ゲームオーバーの部屋 (巨大泡スライム)\n巨大泡スライムの沼の広間。スライムに取りこまれたまま、スライムが広間を歩きまわる。まわりに小スライムと中スライム",
	"plant": "ゲームオーバーの部屋 (アルラウネ)\nアルラウネの花園の広間。天井からツタが伸びて、シャボン玉の花がアルラウネの目の前へ。高い所から広間を見わたせる",
	"jelly": "ゲームオーバーの部屋 (泡クラゲの女王)\n女王クラゲの浮島。小さくなって女王のかさの中へ。まわりにクラゲ",
	"octo": "ゲームオーバーの部屋 (シャボンオクトパス)\nタコの浮島。タコの頭の中へ入ったまま、タコが歩きまわる。まわりにゆれる触手",
	"dragon": "ゲームオーバーの部屋 (泡ドラゴン)\n泡ドラゴンの巣の洞穴。シャボン玉はその場に浮かんだまま、竜がそのまわりに丸まって、卵を守るように眠っている",
	"golem": "ゲームオーバーの部屋 (泡ゴーレム)\n泡ゴーレムの機関室。ゴーレムがシャボン玉を頭の上にかかげて運び、広間の泡の海へ放りこむ。泡の海にゆっくり沈んでいく",
	"crab": "ゲームオーバーの部屋 (シャボンガニ)\nシャボンガニの浮き島。大きなシャボン玉の中で、親ガニと子ガニがまわりを動きまわる",
}
const SHORTS := {
	"slime": "スライムの胃袋", "plant": "花の天井", "jelly": "女王クラゲの揺りかご", "octo": "タコの巣穴",
	"dragon": "竜の巣", "golem": "ゴーレムの機関室", "crab": "泡の岸辺",
}

# 中ボスのスクリプトの名前 → ボス別の部屋の種類 (level.boss の持ち主で決める)
const BY_SCRIPT := {
	"giant_slime.gd": "slime", "plant_boss.gd": "plant", "jelly_queen.gd": "jelly", "octo_boss.gd": "octo",
	"dragon.gd": "dragon", "golem.gd": "golem", "midboss.gd": "crab",
}

# ボスの間の光の行き先 (gallery.gd の BOSS_LIGHTS) → ボス別の部屋の種類
const BY_ARENA := {"mid0": "crab", "mid1": "jelly", "mid2": "golem", "mid3": "dragon", "mid4": "slime", "mid5": "octo", "mid6": "plant"}


# それぞれの中ボスの戦いの場 (levels.gd の層 3 の variants) の、広間のところをそのまま写した部屋 (入口の通路・薬・灯火・大砲・送風機は除く)。
#  ボスはその場に眠ったまま (起きない)。主人公はスタート S のあたりで、ようす (pose) のとおりに包まれる:
#    slime / jelly / octo … その部屋にいるボス自身が取りこむ / flower … 天井の花 (スタートの真上) の中。下にアルラウネがいる / bubble … S の上で大きなシャボン玉の中
static func default_for(key: String) -> Dictionary:
	match key:
		"slime":
			return {"name": "巨大泡スライムの沼", "theme": 1, "pose": "giant", "ceil": 10.0, "rows": [
				"...............",
				"...............",
				"...#...H...#...",
				"...............",
				"..sI.~~S~~.Is..",
				".......I.......",
				"..~..d...d..~..",
				"..s#.......#s..",
				".....d.I.d.....",
				"...............",
			]}
		"plant":
			return {"name": "アルラウネの花園", "theme": 1, "pose": "flower", "ceil": 12.0, "rows": [
				"ppppppppppppppp",
				"pppp.......pppp",
				"ppp.........ppp",
				"pp...........pp",
				"pp...........pp",
				"pp...........pp",
				"pp.....F.....pp",
				"pp...........pp",
				"pp...........pp",
				"pp.....S.....pp",
				"ppp.........ppp",
				"pppp.......pppp",
				"pppppp...pppppp",
			]}
		"jelly":
			return {"name": "泡クラゲの女王の浮島", "theme": 2, "pose": "queen", "ceil": 9.0, "air": ["6,6", "4,4", "8,4", "4,8", "8,8", "3,0", "9,0", "3,12", "9,12"], "rows": [
				"pppJpppppJppp",
				"pyyypyyypyyyp",
				"pyyyoyyyoyyyp",
				"pyyypyyypyyyp",
				"ppopJpopJpopp",
				"pyyypyyypyyyp",
				"pyyyoyYyoyyyp",
				"pyyypySypyyyp",
				"ppopJpopJpopp",
				"pyyypyyypyyyp",
				"pyyyoyyyoyyyp",
				"pyyypyyypyyyp",
				"pppJppoppJppp",
			]}
		"octo":
			return {"name": "シャボンオクトパスの浮島", "theme": 2, "pose": "octo", "ceil": 12.0, "rows": [
				"ppppppppppppppp",
				"ppyyyyyyyyyyypp",
				"pyyyyyypyyyyyyp",
				"pyypyyyyyyypyyp",
				"pyyygyygyygyyyp",
				"pyyyypyyypyyyyp",
				"pypyygy}ygyypyp",
				"pyyyyyyyyyyyyyp",
				"pyyygyypyygyyyp",
				"pyyypyySyypyyyp",
				"pyyyyyyyyyyyyyp",
				"pyypyyypyyypyyp",
				"ppyyyyyyyyyyypp",
			]}
		"dragon":
			return {"name": "泡ドラゴンの巣", "theme": 3, "pose": "curl", "ceil": 10.0, "rows": [
				"ppp.........ppp",
				"pp...........pp",
				"p....^...^....p",
				"...#...i...#...",
				".....i...i.....",
				"...i...N...i...",
				"..^..i...i..^..",
				".....f...f.....",
				"...#...S...#...",
				"p.............p",
				"pp....^.^....pp",
				"ppp.........ppp",
			]}
		"golem":
			return {"name": "泡ゴーレムの機関室", "theme": 0, "pose": "carry", "ceil": 9.0, "sea": true, "rows": [
				"...............",
				"..#....G....#..",
				"...............",
				".....~~.~~.....",
				"..#.........#..",
				".....~.S.~.ppp.",
				"...........ppp.",
				"..#........ppp.",
				"...............",
				"...............",
			]}
		"crab":
			return {"name": "シャボンガニの泡の岸辺", "theme": 3, "pose": "bubble", "rows": [
				"ppppppppppppp",
				"ppzzzzzzzzzpp",
				"pzzzzzzzzzzzp",
				"pzzzzzzzzzzzp",
				"pzKzzzzzzzKzp",
				"pzzzzzXzzzzzp",
				"pzzKzzzzzKzzp",
				"pzzzz...zzzzp",
				"pzzzz.S.zzzzp",
				"pzzKz...zKzzp",
				"ppzzzzzzzzzpp",
			]}
	return {}


# 中ボスのノード (level.boss) から、ボス別の部屋の種類を決める。いなければ ""
static func key_of_boss(boss) -> String:
	if boss == null or not is_instance_valid(boss):
		return ""
	var sc = boss.get_script()
	if sc == null:
		return ""
	return String(BY_SCRIPT.get(String(sc.resource_path).get_file(), ""))
