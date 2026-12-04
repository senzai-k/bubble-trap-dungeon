extends RefCounted
# 言い回しの差し替え表。オプションの「ゲージの呼び方」を「酸素」にすると、左の文が右の文に変わる。
#  形は { もとの日本語の文: [酸素版の日本語, 酸素版の英語] }。差し替えは lang.gd が翻訳のしくみで行うので、
#  使う側のスクリプトは、いつもどおり「気力」の文のまま書けばよい。
#  「気力」の入った文を足したら、ここにも足す (抜けは lang_check.gd が OXYGEN として知らせる)。
#  ※ 酸素がなくなっても、苦しい・溺れるといった表現はしない (すうっと眠くなる、くらいの穏やかな言い方にする)。

# 「気力」が入っていても、差し替えない文 (切り替えの項目そのもの)
const KEEP := ["ゲージの呼び方", "気力 (標準)", "「酸素」を選ぶと、ゲージやメッセージが酸素の言い方になる\n(ゲームの難しさは変わらない)"]

const OXY := {
	# ---- 画面の表示 ----
	"気力": ["酸素", "Oxygen"],
	"【シャボン玉の色】 透明:閉じ込め  水色:手錠・足かせ  青:鈍足  ピンク:混乱  緑:浮遊  白:泡視界  紫:縮小  クリーム:粘着  藤色:催眠\nオレンジ:帰還 (時間内に割らないと灯火へ戻される)  黄:弾力 (弾き飛ばす)  赤:しゃっくり  黒:暗闇  桜色:泡魅了 (包まれると気力の減りが速い)  虹:何かが起こる\n金の縞のシャボン玉は針で割れない!": [
		"【シャボン玉の色】 透明:閉じ込め  水色:手錠・足かせ  青:鈍足  ピンク:混乱  緑:浮遊  白:泡視界  紫:縮小  クリーム:粘着  藤色:催眠\nオレンジ:帰還 (時間内に割らないと灯火へ戻される)  黄:弾力 (弾き飛ばす)  赤:しゃっくり  黒:暗闇  桜色:泡魅了 (包まれると酸素の減りが速い)  虹:何かが起こる\n金の縞のシャボン玉は針で割れない!",
		"[Bubble colors]  Clear: Trapped   Light blue: Cuffs & shackles   Blue: Slow   Pink: Confused   Green: Float\nWhite: Bubble Vision   Purple: Shrunk   Cream: Sticky   Lavender: Hypnosis   Red: Hiccups   Black: Darkness\nOrange: Return (pop it in time or you're carried back to the lantern)   Yellow: Bounce (knocks you flying)\nCherry pink: Allure (your oxygen runs down faster while trapped)   Rainbow: Something happens\nGold-striped bubbles can't be popped by needles!"],
	"閉じ込め中の気力の減り (%)": ["閉じ込め中の酸素の減り (%)", "Oxygen loss while trapped (%)"],
	"いまは、閉じ込められても気力が減らない": ["いまは、閉じ込められても酸素が減らない", "Now: no oxygen is lost while trapped"],
	"気力が尽き、胸の灯がひとつ消えた…  (残りの灯 %d)": [
		"酸素がなくなって、すうっと眠くなってしまった… 胸の灯がひとつ消えた。  (残りの灯 %d)",
		"Your oxygen ran out and you gently dozed off… one of the flames in your heart went out.  (Flames left: %d)"],
	"● 閉じ込め中!  気力が減っていく…": ["● 閉じ込め中!  酸素が減っていく…", "● Trapped!  Your oxygen is running down…"],
	"● スライムの中!  気力が減っていく…": ["● スライムの中!  酸素が減っていく…", "● Inside the slime!  Oxygen is running down…"],
	"● タコの頭の中!  気力が吸われていく…": ["● タコの頭の中!  酸素が減っていく…", "● Inside the octopus's head!  Oxygen is running down…"],
	"ぬるるんっ… シャボンオクトパスの頭の中に取り込まれた! 気力がどんどん吸われる! (連打で抜け出そう)": [
		"ぬるるんっ… シャボンオクトパスの頭の中に取り込まれた! 酸素がどんどん減っていく! (連打で抜け出そう)",
		"Slurp… swallowed into the Bubble Octopus's head! Your oxygen drops fast! (Mash to escape)"],

	# ---- 状態異常・敵 ----
	"甘い香りの泡… 頭がぼうっとする… シャボン玉に包まれると気力がどんどん減る!【泡魅了】": [
		"甘い香りの泡… 頭がぼうっとする… シャボン玉に包まれると酸素がどんどん減る!【泡魅了】",
		"A sweet-scented bubble… your head feels fuzzy… getting trapped in a bubble will use up your oxygen fast! [Bubble Allure]"],
	"(泡魅了で気力の減りが速い!)": ["(泡魅了で酸素の減りが速い!)", "(Allure: your oxygen runs down faster!)"],
	"甘い香りが満ちている… この層にいる間はずっと【泡魅了】(閉じ込められると気力の減りが速い)": [
		"甘い香りが満ちている… この層にいる間はずっと【泡魅了】(閉じ込められると酸素の減りが速い)",
		"A sweet scent fills the air… [Bubble Allure] for as long as you're on this floor (your oxygen runs down faster when trapped)"],
	"ずぶぶっ… 巨大泡スライムの中に取り込まれた! (中にいる間も気力は減る)": [
		"ずぶぶっ… 巨大泡スライムの中に取り込まれた! (中にいる間も酸素は減る)",
		"Gloop… the Giant Bubble Slime swallowed you! (Your oxygen still runs down inside)"],
	"ずぶっ… 中泡スライムの中に取り込まれた! (中にいる間も気力は減る)": [
		"ずぶっ… 中泡スライムの中に取り込まれた! (中にいる間も酸素は減る)",
		"Gloop… the Medium Bubble Slime swallowed you! (Your oxygen still runs down inside)"],
	"泡の魔女「いただきまーす♪」  魔女に気力を吸い取られた! (魔女の体力が少し回復)": [
		"泡の魔女「いただきまーす♪」  魔女に酸素を吸い取られた! (魔女の体力が少し回復)",
		"Bubble Witch: “Thanks for the meal♪”  The witch drew away your oxygen! (She recovered a little health)"],

	# ---- 薬・灯・ギャラリー ----
	"気力は満タンだ (薬はあとで取りに来られる)": ["酸素は満タンだ (泡びんはあとで取りに来られる)", "Your oxygen is full (you can come back for the bottle later)"],
	"気力の薬を飲んだ。気力が回復した!": ["酸素の泡びんを開けた。新しい空気を吸いこんで、酸素が回復した!", "You opened an Oxygen Bottle. A breath of fresh air restores your oxygen!"],
	"ミミックを見破って倒した! 気力の薬を落とした。": ["ミミックを見破って倒した! 酸素の泡びんを落とした。", "You saw through the mimic and beat it! It dropped an Oxygen Bottle."],
	"灯火のかけらが3つそろった! (灯はもういっぱい… 気力が回復した)": [
		"灯火のかけらが3つそろった! (灯はもういっぱい… 酸素が回復した)",
		"Three Flame Shards! (Your flames are already full… oxygen restored instead)"],
	"ギャラリーでは力尽きない… 気力が満タンに戻った。": ["ギャラリーでは力尽きない… 酸素が満タンに戻った。", "You can't be defeated in the Gallery… your oxygen is back to full."],
	"ここはギャラリー。泡や罠に自由にさわって体験できる (力尽きても気力が満タンに戻る)。C で体についた泡をぜんぶ解除。ESC → T でタイトルへ。": [
		"ここはギャラリー。泡や罠に自由にさわって体験できる (力尽きても酸素が満タンに戻る)。C で体についた泡をぜんぶ解除。ESC → T でタイトルへ。",
		"This is the Gallery. Touch and try out the bubbles and traps freely (if your oxygen runs out, it refills). C clears every bubble stuck to you. ESC → T returns to the title."],
	"桜色の泡\n泡魅了 (閉じ込められると気力の減りが速い)": ["桜色の泡\n泡魅了 (閉じ込められると酸素の減りが速い)", "Cherry pink bubble\nBubble Allure (oxygen runs down faster)"],
	"気力の薬": ["酸素の泡びん", "Oxygen Bottle"],
	"気力を回復する薬。": ["酸素を回復する泡びん。", "A bottle that restores your oxygen."],
	"部屋づくりの部屋では力尽きない… 気力が満タンに戻った。": [
		"部屋づくりの部屋では力尽きない… 酸素が満タンに戻った。",
		"You can't be defeated in your own rooms… your oxygen is back to full."],
	"● クラゲのかさの中!  気力が減っていく…": [
		"● クラゲのかさの中!  酸素が減っていく…",
		"● Inside the jellyfish!  Oxygen is running down…"],
	"すぽんっ… 小さくなった体ごと、%sのかさの中へ呑み込まれた! (中にいる間も気力は減る)": [
		"すぽんっ… 小さくなった体ごと、%sのかさの中へ呑み込まれた! (中にいる間も酸素は減る)",
		"Shlup… tiny as you are, you've been swallowed into the bell of the %s! (your oxygen still runs down in there)"],
	"泡の天井に追いつかれた… 気力が少し減って、泡に包まれたまま塔のてっぺんへ戻された。": [
		"泡の天井に追いつかれた… 酸素が少し減って、泡に包まれたまま塔のてっぺんへ戻された。",
		"The bubble ceiling caught you… you lost a little oxygen, and you're back at the top of the tower, still wrapped in a bubble."],
}
