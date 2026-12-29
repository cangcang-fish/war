extends "hand_strip.gd"

# Read-only campaign inventory. Cards are played during formation.
const Spell=preload("spell_card.gd")
const WIDTH=122

func populate(app,p,start):
	var extra={}
	for code in app.w.Trade.PRICES:
		if p.promotions.get(code,0)<=0: continue
		var face=app.ui.button("",0,0,WIDTH,WIDTH*1.4,Callable(),Color("102338"),app.HUD.PALE,16,self)
		face.tooltip_text=app.w.Trade.title(code)+"  ·  布阵时拖至己方军团"
		var texture=TextureRect.new()
		texture.texture=load("res://view/promotions/%s.png"%code)
		texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		texture.mouse_filter=MOUSE_FILTER_IGNORE
		app.ui.place(texture,0,0,WIDTH,WIDTH*1.4,face)
		var tag=app.ui.rect(WIDTH-36,5,33,23,app.INK,app.GOLD,3,face)
		app.ui.label("×%d"%p.promotions[code],0,0,33,23,14,app.HUD.PALE,1,tag)
		extra["up"+code]=face
	for i in p.spells.size():
		var face=Spell.new()
		face.configure(app.ui,p.spells[i])
		app.ui.place(face,0,0,WIDTH,WIDTH*1.4,self)
		face.tooltip_text=Spell.Spells.CARDS[p.spells[i]].name+"  ·  布阵时拖至左侧触发格"
		extra["spell%d"%i]=face
	for face in extra.values(): face.mouse_default_cursor_shape=CURSOR_ARROW
	nodes=extra.duplicate()
	build(app.ui,app.w.db,p.hand,4,WIDTH+16,start)
	var ordered={}
	for id in p.hand:
		if not nodes.has(id): continue
		ordered[id]=nodes[id]
		nodes[id].tooltip_text+="\n布阵时拖至己方空格"
		if ordered.size()==2: ordered.merge(extra)
	ordered.merge(extra)
	nodes=ordered
	scroll_to(offset)
