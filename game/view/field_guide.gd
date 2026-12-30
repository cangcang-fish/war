extends Control
# A modal overlay. Examples own only their UI and never write to a campaign,
# the active hand, the battle clock, or the simulation random streams.
signal closed
const HUD=preload("hud.gd")
const GOLD=HUD.GOLD
const PAPER=HUD.PALE
const ICE=HUD.ICE
const LIGHT=HUD.MUTED
const PINK=HUD.PINK
const SEA=Color("102938")
const EDGE=Color("425968")
const TEAL=Color("185b5a")
const CHAPTERS=["首次出征","布阵与增援","战损与晋升","地块与胜利"]
const TITLE=["拿下第一座邻城","把援军送到需要的地方","带着老兵打下一仗","守住通往龙巢的路"]
const HOTKEYS=["K  找我王     J  找敌王     A  找空港     Home  全图     滚轮缩放     拖动平移",
	"拖动军团    青箭头移动    金双箭头换位    Esc 取消    空格暂停    F 特效    滚轮缩放    Home 总览",
	"战果页点「继续」      菜单 → 上场战报  查看军团去向",
	"收支  查看开销      图鉴  对照原案      菜单 → 返回选王"]
const TEXT=[
	[
		["先招兵，再出发","国王驻己城后，点「招募」选牌购买。按 A 找空港，升至四级可买当地两种空军，每张 360 金。各城共享手牌。"],
		["行军与攻城","金冠是我王，红冠是敌王，青冠是盟王。每回合 4 点。行军 1 点，可借道中立城或盟城，不交战。攻城 2 点，获胜才占城。"],
		["战斗奖励","首次攻占带奖励标记的中立城，可随机获得一张参战守军卡。每座城只发一次，借道不会获得奖励。"]
	],[
		["前排扛住，后排输出","近战靠 D 列。有地面兵掩护时空军高飞，近战打不到。失去掩护 3 秒后降至低空，补地面兵可回升。国王不算掩护。"],
		["空位优先补同排","最左的六格可放备战军团。有空位就入场，同排优先，再找最近一排。即使士兵走远，格位仍属于原团。"],
		["兵力与魔法","顶栏蓝红色条表示剩余兵力。紫色魔法牌拖向敌军地面兵，亮圈标出命中者。暂停可连放，右键取消。"]
	],[
		["伤势带到下一战","战后只留下存活的士兵。点己城的「守军」页为幸存军团补给。全灭或被替换的军团无法买回原有经验。"],
		["补给只补缺口","费用为损失战力对应金价的八成，向上取整。可逐团补给，也能用「全补」恢复当前城的部队。"],
		["同一条路线逐阶晋升","交战并存活的可晋升军团每战最多得 1 经验。各阶分别需要 2、3、4、5 经验，晋升时恢复满编。"]
	],[
		["栖息地与商店","栖息地随城开放，国王驻城按卡价购买。国王到紫星道路任一端可买魔法，不耗行动力。可带四张，允许同名。"],
		["中型与大型有龙巢","龙巢随首座被攻下的核心城转移。国王驻城可购。古龙 540 金，全图每 3 轮恢复一只，每方最多同时拥有一只。"],
		["成为最后的王国","剩两方自动解盟。丢掉末城仍有兵力可反攻，反攻失败或放弃才出局。其他王国全部出局即胜，无需占中立城。"]
	]
]
const ACTION=["假设攻城获胜","演示同排补位","演示一次补给","演示占领龙巢"]
const BACK=["回到首回合","回到补位前","回到补给前","回到占领前"]
var hud
var chapter=0
var stepped=false
var previous=""

var duel=false
var modern=false
var hex_ap=0

func open(ui,origin,small=false):
	duel=small
	hud=ui
	previous=origin
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events=false
	hud.place(self,0,0,1440,900)
	show_page(1 if origin=="battle" else 0)

func text_line(value,x,y,w,h,size=18,tint=PAPER,align=0):
	return hud.label(value,x,y,w,h,size,tint,align,self)

func box(x,y,w,h,color,border=Color.TRANSPARENT,radius=5):
	return hud.rect(x,y,w,h,color,border,radius,self)

func action(title,x,y,w,h,cb,color=SEA,tint=ICE):
	return hud.button(title,x,y,w,h,cb,color,tint,18,self)

func close():
	if get_parent()==null: return
	get_parent().remove_child(self)
	closed.emit()
	queue_free()

func handle(key):
	match key:
		KEY_F1,KEY_ESCAPE: close()
		KEY_LEFT: show_page(posmod(chapter-1,4))
		KEY_RIGHT: show_page((chapter+1)%4)
		KEY_ENTER,KEY_KP_ENTER: flip()

func flip():
	stepped=not stepped
	build()

func show_page(index):
	chapter=index
	stepped=false
	build()

func build():
	for node in get_children():
		remove_child(node)
		node.queue_free()
	box(0,0,1440,900,Color("030b15d9"),Color.TRANSPARENT,0)
	box(107,62,1226,776,Color("0e1e2e"),Color("9f865a"),12)
	text_line("行军手册",158,94,236,52,33,GOLD)
	text_line("按左右键翻页，回车演示。示例不会改变本局。",389,98,676,49,17,LIGHT)
	action("返回    Esc",1113,96,166,48,close,TEAL,GOLD).name="CloseGuide"
	for i in 4:
		var current=chapter==i
		var tab=action("%02d      %s"%[i+1,CHAPTERS[i]],157+284*i,171,270,53,show_page.bind(i),TEAL if current else SEA,GOLD if current else PAPER)
		tab.name="Page%d"%i
		if current: box(171+284*i,221,242,3,GOLD)
	var title="小型沙盒的主城与收入" if duel and chapter==3 else TITLE[chapter]
	if modern and chapter==1: title="排好阵型，装好自动魔法"
	text_line(title,158,246,1088,54,29,PAPER)
	box(157,320,504,383,Color("122d40"),EDGE,9)
	for i in 3:
		var y=310+i*134
		var entry=TEXT[chapter][i]
		if modern and chapter==1:
			if i==0: entry=["布阵与兵种标识","我方 A～D 列，敌方 H～K 列，中间三列只供交战。弓箭表示物理远程，法师帽表示魔法兵种。地面兵掩护下的高空部队免受近战攻击。"]
			elif i==1: entry=["军团主动技","全团共用一条蓄能。至少一人保持有效普攻时开始计时。满能后自动选敌。观察领招士兵的起手和武器，释放时按实际站位判断命中。"]
			elif i==2: entry=["战前装配魔法","最高城级达到二至五级，依次解锁开战、首次受伤、10 秒、每 8 秒。战前点左边装配，魔法跨战保留，覆盖后旧牌消失。"]
		if duel:
			match [chapter,i]:
				[0,1]: entry=["小图行军与攻城","每轮 4 点。行军 1 点，借道距己城三段以上或补给不通的中立城需 2 点。攻敌城 3 点，攻中立城和末城反攻 2 点。"]
				[2,2]: entry=["晋升保留生命比例","交战存活每战最多得 1 经验。各阶需 2、3、4、5 经验。晋升按原生命比例换算，低于一半补到一半。全灭不复活。"]
				[3,1]: entry=["主城防守与税收","原主守出生城多一团二阶固定兵。每轮有城领 150 金，前两城各加 80 金，第 3～6 城各加 60 金，之后各加 40 金。"]
		if hex_ap>0:
			match [chapter,i]:
				[0,1]: entry=["行军与攻城","每轮 %d 点，每格 1 点。遇到山脉请绕行。进入敌城或中立城即攻城，只扣路费。"%hex_ap]
				[0,2]: entry=["守城增援","王国城池每轮首次守城时，按城级从后方增援一至三波。守军全灭即败，援军战后离场。首次攻下中立城可获守军卡。"]
				[2,0]: entry=["先抵扣，再付金币","伤兵补满按损失兵力的八成计费。驻城可逐团补给或全补，野外扎营每轮一次，花 1 点。先用补兵抵扣，再付余款。"]
				[2,1]: entry=["攻城失利","攻城失败后，国王留在城外进攻前的位置。全灭的军团无法补给，可用手里的兵牌布阵，或回己城招募新兵。"]
				[2,2]: entry=["晋升与补兵","布阵时拖动晋升牌，沿原路线升一阶。升阶恢复的兵力会从待补费用扣除。抵扣不能用来买牌、晋升或升级城池。"]
				[3,0]: entry=["税收与军费","有城时基础 80 金，前两城各 60，第 3～6 城各 40，其后各 20。首城军费额度 1500，持城越多额度越高。"]
				[3,1]:
					if duel: entry=["主城与补兵抵扣","原主守出生城多一团二阶固定兵。国库、实兵和库存兵牌、晋升牌占用军费。超额税金可抵战损，无伤不积攒。"]
					else: entry=["军费与龙巢","军费含国库、实兵、兵牌和晋升牌。超额税金只抵战损。龙巢随首座攻下的核心城转移，每方限一只古龙。"]
		text_line("0%d"%(i+1),705,y,44,38,20,GOLD)
		text_line(entry[0],751,y,525,38,21,GOLD)
		var desc=text_line(entry[1],752,y+40,520,88,18,PAPER)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		desc.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		desc.name="Description%d"%i
	match chapter:
		0: march()
		1: reserve()
		2: heal()
		3:
			if duel: taxes()
			else: lair()
	var caption=BACK[chapter] if stepped else ACTION[chapter]
	if modern and chapter==1: caption="回到战前" if stepped else "演示自动施法"
	if duel and chapter==3: caption="回到两城" if stepped else "再占一城"
	action(caption,243,624,332,54,flip,TEAL,GOLD).name="TryStep"
	box(157,729,1122,1,EDGE)
	text_line(HOTKEYS[chapter],158,746,898,55,17,LIGHT)
	var last=chapter==3
	action("返回游戏" if last else "下一页    →",1082,751,197,47,close if last else show_page.bind(chapter+1),SEA,PAPER).name="ContinueGuide"

func city(x,y,title,ours,king):
	var tint=ICE if ours else GOLD
	var base=TEAL if ours else Color("59452d")
	box(x-61,y-42,122,84,base,tint,7)
	if king:
		box(x-34,y-64,68,29,GOLD)
		text_line("国王",x-34,y-64,68,29,15,HUD.INK,1)
	text_line(title,x-60,y-25,120,56,19,PAPER,1)

func march():
	var route="行军示例    /    两格平原，再进城" if hex_ap>0 else "新战役    /    攻中立城示例"
	text_line(route,184,341,433,36,17,LIGHT)
	box(304,463,214,4,ICE if stepped else GOLD)
	city(276,465,"主城",true,not stepped)
	city(540,465,"邻城",stepped,stepped)
	var cost="已占领" if stepped else "2 点"
	if hex_ap>0: cost="余 %d 点"%(hex_ap-3) if stepped else "消耗 3 点"
	text_line(cost,343,414,131,40,18,ICE if stepped else GOLD,1)
	text_line("2 城    下回合收入 310 金" if stepped else "1 城    本轮收入 230 金",176,547,465,42,21,PAPER,1)

func reserve():
	if modern:
		for i in 4:
			var y=344+i*55
			var fired=stepped and i<3
			box(184,y,447,46,TEAL if fired else SEA,GOLD if fired else EDGE)
			text_line(["二级城","三级城","四级城","五级城"][i],198,y,90,46,17,GOLD)
			text_line(["开战","首次受伤","第 10 秒","每 8 秒"][i],315,y,116,46,17,ICE,1)
			text_line(("本战已用" if fired else "距下次 6 秒") if stepped else ["冰雹","荆棘","陨石","落雷"][i],449,y,158,46,17,PAPER,1)
		text_line("第 10 秒，落雷将在第 16 秒再次触发" if stepped else "示例    /    已拥有五级城",181,574,458,31,17,PAPER,1)
		return
	for x in 9:
		var px=184+x*50
		var tone=ICE if x<5 else (LIGHT if x==5 else PINK)
		text_line("备" if x==0 else char(64+x),px,337,46,34,17,tone,1)
		for y in 6:
			var py=373+y*32
			var fill=Color("193f5a") if x<5 else (Color("20313b") if x==5 else Color("502f38"))
			if x==0: fill=TEAL
			var target=x==4 and y==2
			var incoming=(x==0 and y==2 and not stepped) or (target and stepped)
			if incoming: fill=GOLD
			box(px,py,46,28,fill,GOLD if target else Color.TRANSPARENT,3)
			var mark="援" if incoming else ("空" if target else ("王" if x==2 and y==3 else ""))
			if not mark.is_empty(): text_line(mark,px,py,46,28,16,HUD.INK if incoming else GOLD,1)
	text_line("备 3 进入 D3，原备战格腾空" if stepped else "D3 失守，备 3 等待补位",181,574,458,31,17,PAPER,1)

func heal():
	text_line("例    /    招募价 100 金的军团",184,341,433,36,17,LIGHT)
	text_line("满编" if stepped else "总生命剩余一半",180,400,458,46,24,ICE if stepped else GOLD,1)
	for j in 10:
		box(206+j*41,473,36,39,ICE if j<5 or stepped else Color("2d4557"))
	var result="用抵扣 30，实付 10 金" if hex_ap>0 else "恢复满编，保留经验"
	text_line(result if stepped else "100 × 50% × 80% = 40 金",185,548,448,46,20,PAPER,1)

func taxes():
	text_line("小图  /  无袭扰且额度充足" if hex_ap>0 else "小型沙盒    /    下轮收入",184,341,433,36,17,LIGHT)
	var count=3 if stepped else 2
	for i in count:
		city(409+(2*i-count+1)*75,457,"主城" if i==0 else "城池",true,i==0)
	var amount="150 ＋ 160 ＋ 60 ＝ 370 金" if stepped else "150 ＋ 160 ＝ 310 金"
	if hex_ap>0: amount="80 ＋ 120 ＋ 40 ＝ 240 金" if stepped else "80 ＋ 120 ＝ 200 金"
	text_line(amount,176,547,465,42,21,PAPER,1)

func lair():
	text_line("大型战役    /    四座核心城",184,341,433,36,17,LIGHT)
	box(252,414,314,142,SEA,EDGE)
	for i in 4:
		var px=252+(i%2)*314
		var py=414+(i>>1)*142
		box(px-56,py-22,112,44,TEAL if i==0 else Color("293d51"),GOLD if i==0 else EDGE)
		text_line(["已攻下" if stepped else "西北","东北","西南","东南"][i],px-55,py-22,110,44,17,GOLD if i==0 else LIGHT,1)
	box(336,448,146,74,TEAL if stepped else Color("553626"),GOLD)
	text_line("已控制龙巢" if stepped else "中立龙巢",338,448,142,74,20,GOLD,1)
	text_line("守城易主，龙巢随之转移" if stepped else "率先攻下核心城，即可控制龙巢",184,580,450,32,17,PAPER,1)
