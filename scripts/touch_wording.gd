extends RefCounted
# スマホ (タッチ操作) のときの文: キーやマウスの案内を、ボタンと指の案内に差し替える。
#  使う側は PC 向けの文のまま書き、ここに「元の文 → [日本語, 英語]」を足す (wording.gd と同じしくみ)。
#  抜けやすいので、キーの名前が入った文を足したら、ここも見る。lang_check.gd は元の文が残っているかを調べる。

const TEXT := {
	# ---- メニュー ----
	"L : English": ["English", "日本語"],
	"ゲームに戻る (ESC)": ["ゲームに戻る", "Resume"],
	"この層をやり直す (R)": ["この層をやり直す", "Restart floor"],
	"はじめから挑戦する (R)": ["はじめから挑戦する", "Start over"],
	"タイトルへ戻る (T)": ["タイトルへ戻る", "Back to title"],
	"もどる (ESC)": ["もどる", "Back"],
	"クリック または Enter : 灯火からやり直す": ["タップ : 灯火からやり直す", "Tap : retry from the lantern"],
	"クリック または Enter : 迷宮の入口からやり直す": ["タップ : 迷宮の入口からやり直す", "Tap : start again from the entrance"],
	"クリック または Enter : 部屋のはじめからやり直す": ["タップ : 部屋のはじめからやり直す", "Tap : restart the room"],
	"Enter : タイトルへ戻る": ["タップ : タイトルへ戻る", "Tap : back to title"],
	"コンティニュー (魔女の間の灯火から)    Enter": ["コンティニュー (魔女の間の灯火から)", "Continue (from the lantern in the witch's hall)"],
	"最後の部屋へ行く (ゲームオーバーの部屋)    G": ["最後の部屋へ行く (ゲームオーバーの部屋)", "Go to the last room (Game Over room)"],
	"Enter : はじめから挑戦する      ESC : メニュー      マウス : 見回す      連打 : もがく      H : 文字を隠す": ["なぞる : 見回す      タップ : もがく", "Drag : look around      Tap : struggle"],
	# ---- 遊びの表示 ----
	"泡除けの護符 × %d  [Q]": ["泡除けの護符 × %d", "Anti-bubble charm × %d"],
	"香水 × %d  [R]      泡除けの護符 × %d  [Q]": ["香水 × %d      泡除けの護符 × %d", "Perfume × %d      Charm × %d"],
	"香水 × ∞  [R]      泡除けの護符 × ∞  [Q]": ["香水 × ∞      泡除けの護符 × ∞", "Perfume × ∞      Charm × ∞"],
	"ガチャガチャ!  SPACE / クリック / 移動キー 連打で脱出!": ["ガチャガチャ!  画面を連打して脱出!", "Rattle rattle!  Tap repeatedly to break out!"],
	"一人称視点に切り替えた (V で戻す)": ["一人称視点に切り替えた", "Switched to first-person view"],
	"三人称視点に切り替えた (V で一人称)": ["三人称視点に切り替えた", "Switched to third-person view"],
	"画面の表示: 文字とゲージを隠した (H で次へ)": ["表示を隠した (画面を軽くタップすると戻る)", "Hidden (tap the screen briefly to bring it back)"],
	"E : 宝箱を開ける": ["「調べる」: 宝箱を開ける", "\"Use\" : open the chest"],
	"E : 清めの泉の水で、体の泡を洗い流す (1回だけ)": ["「調べる」: 清めの泉の水で、体の泡を洗い流す (1回だけ)", "\"Use\" : wash the bubbles off in the cleansing spring (once)"],
	"E : もう1体呼ぶ": ["「調べる」: もう1体呼ぶ", "\"Use\" : call one more"],
	"E : もう一度おかたづけ": ["「調べる」: もう一度おかたづけ", "\"Use\" : tidy up again"],
	"「泡除けの護符」を手に入れた! (Q: 閉じ込められたとき即脱出)": ["「泡除けの護符」を手に入れた! (閉じ込められたとき「護符」で即脱出)", "Got an Anti-bubble Charm! (press \"Charm\" to get out at once when trapped)"],
	"「泡ほどきの香水」を手に入れた! (R: 体についた泡が、ランダムに 1 つ〜全部ほどける)": ["「泡ほどきの香水」を手に入れた! (「香水」で、体についた泡がランダムに 1 つ〜全部ほどける)", "Got a Bubble-loosening Perfume! (\"Perfume\" undoes one to all of the bubbles on you, at random)"],
	# ---- ギャラリー ----
	"ここはギャラリー。泡や罠に自由にさわって体験できる (力尽きても気力が満タンに戻る)。C で体についた泡をぜんぶ解除。ESC → T でタイトルへ。": ["ここはギャラリー。泡や罠に自由にさわって体験できる (力尽きても気力が満タンに戻る)。「道具」で泡の解除やワープ。", "This is the Gallery. Touch any bubble or trap freely (your spirit refills if it runs out). \"Tools\" clears bubbles and warps."],
	"体についた泡をぜんぶはじいた! (C : 泡を全解除)": ["体についた泡をぜんぶはじいた!", "Popped every bubble on you!"],
	"体に泡はついていない。(C : 泡を全解除)": ["体に泡はついていない。", "There are no bubbles on you."],
	"分身は %d 体まで。Z で近くの分身を片づけられる": ["分身は %d 体まで。「道具」で近くの分身を片づけられる", "Up to %d doubles. Remove a nearby one from \"Tools\""],
	"いまの姿の分身を置いた (%d / %d)。少し歩くと見える。Z で近くの分身を片づける": ["いまの姿の分身を置いた (%d / %d)。少し歩くと見える", "Left a double of yourself (%d / %d). Walk a little to see it"],
	"近くに分身はいない。(X : いまの姿の分身を置く)": ["近くに分身はいない。", "There is no double nearby."],
	"跳ねるシャボン玉\n乗るとぼよんと跳ねる。跳ねる瞬間に SPACE でもっと高く": ["跳ねるシャボン玉\n乗るとぼよんと跳ねる。跳ねる瞬間に「ジャンプ」でもっと高く", "Bouncy bubble\nStep on it to bounce. Press \"Jump\" as you bounce to go higher"],
	"スタートの部屋\n光に触れると、その場所へ移動する\n(どこからでも T → 1〜9 でも行ける)": ["スタートの部屋\n光に触れると、その場所へ移動する\n(どこからでも「道具」→「ワープ」でも行ける)", "Starting room\nTouch a light to go there\n(\"Tools\" → \"Warp\" also works from anywhere)"],
	"敵の部屋\nはじめは誰もいない。南の壁ぎわのボタンを踏むと、上に書かれた敵が出てくる。\n乗ったまま E でもう1体… 押せば押すほど出てくる": ["敵の部屋\nはじめは誰もいない。南の壁ぎわのボタンを踏むと、上に書かれた敵が出てくる。\n乗ったまま「調べる」でもう1体… 押せば押すほど出てくる", "Enemy room\nEmpty at first. Step on a button by the south wall and the enemy written above it appears.\nStay on it and press \"Use\" for one more… the more you press, the more come"],
	"ワープ部屋\n行きたい場所の光に触れると、そこへ移動する (T キーの一覧と同じ行き先)\nどこからでも T → 1〜9 でも行ける": ["ワープ部屋\n行きたい場所の光に触れると、そこへ移動する\nどこからでも「道具」→「ワープ」でも行ける", "Warp room\nTouch the light of the place you want to go\n\"Tools\" → \"Warp\" also works from anywhere"],
	"撮影コーナー\nH 画面の表示 / P 時間を止める / F フリーカメラ / G カメラ固定 / F2 撮影して保存\nF1 で撮影の操作の一覧。ギャラリーでは数字キー 1〜9 で好きな泡をつけられる (0 で全部はずす)": ["撮影コーナー\n「表示を隠す」で文字とボタンを消して、端末のスクリーンショットで撮ろう", "Photo corner\n\"Hide\" removes the text and buttons; then take your device's screenshot"],
	"泡だまりの海\nF3 で空中飛行。ぜんぶ泡だまりの上に、ゲームオーバーの姿で浮かべる": ["泡だまりの海\n「道具」で空中飛行。ぜんぶ泡だまりの上に、ゲームオーバーの姿で浮かべる", "Sea of foam\nFly from \"Tools\". You can float in the Game Over pose over the foam"],
	"泡だまりの海\nここから先はぜんぶ泡だまり。F3 で空中飛行 (SPACE 上昇 / SHIFT 下降)\nEnter でその場でゲームオーバーの姿になれる。オプションで「落ちても戻さない」も選べる": ["泡だまりの海\nここから先はぜんぶ泡だまり。「道具」で空中飛行 (「上昇」「下降」)\n「姿になる」で、その場でゲームオーバーの姿になれる", "Sea of foam\nNothing but foam from here on. Fly from \"Tools\" (\"Up\" and \"Down\")\n\"Pose\" puts you in the Game Over pose on the spot"],
	"空中飛行 オン: SPACE で上昇 / SHIFT で下降。穴の上でも落ちない。Enter でその場でゲームオーバーの姿に (F3 でやめる)": ["空中飛行 オン: 「上昇」「下降」で飛ぶ。穴の上でも落ちない。「姿になる」でその場でゲームオーバーの姿に", "Flight on: fly with \"Up\" and \"Down\". You don't fall into pits. \"Pose\" puts you in the Game Over pose"],
	"ゲームオーバーの部屋 (見学)。Enter : 部屋で決めた包まれ方になる / 抜ける\nX : 分身を置く  Z : 分身を片づける  C : 泡を全解除  K : キャラクター切り替え  1〜9 : 好きな泡  Tab : この部屋を部屋づくりで編集\n泡の中の分身を何体も並べれば、全滅の場面も作れる。T → 1 でギャラリーへ戻る": ["ゲームオーバーの部屋 (見学)。「姿になる」で、部屋で決めた包まれ方になる / 抜ける\n「道具」で分身を置く・片づける・泡の解除。ワープでギャラリーへ戻れる", "Game Over room (viewing). \"Pose\" wraps you the way the room says / lets you out\n\"Tools\" leaves or removes doubles and clears bubbles. Warp to return to the Gallery"],
	"泡から抜けた。(Enter でまたゲームオーバーの姿になる)": ["泡から抜けた。(「姿になる」でまたゲームオーバーの姿になる)", "You slipped out. (\"Pose\" puts you back)"],
	"ゲームオーバーの姿になった。X で分身を置いて、Enter で抜けて、別の場所やキャラクターで繰り返せる": ["ゲームオーバーの姿になった。「道具」で分身を置いて、「姿になる」で抜けて、別の場所で繰り返せる", "You're in the Game Over pose. Leave a double from \"Tools\", press \"Pose\" to get out, and do it again elsewhere"],
}
