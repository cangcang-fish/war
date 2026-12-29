extends "hand_strip.gd"

# Only the overworld combines the three card families. The battle hand
# still sees just the playable troop stock.
const Spell=preload("spell_card.gd")
const WIDTH=122

func populate(app,p,start):
	var extra={}
	for code in app.w.Trade.PRICES:
		if p.promotions.get(code,0)<=0: continue
		var face=app.ui.button("",0,0,WIDTH,WIDTH*1.4,app.hex_trade.bind("army",code),Color("102338"),app.HUD.PALE,16,self)
		face.tooltip_text=app.w.Trade.title(code)+"  ·  点击查看可晋升军团"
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
		face.pressed.connect(app.hex_trade.bind("magic"))
		extra["spell%d"%i]=face
	nodes=extra.duplicate()
	build(app.ui,app.w.db,p.hand,4,WIDTH+16,start)
	var ordered={}
	for id in p.hand:
		if not nodes.has(id): continue
		ordered[id]=nodes[id]
		nodes[id].pressed.connect(app.hex_trade.bind("army",id))
		nodes[id].mouse_default_cursor_shape=CURSOR_POINTING_HAND
		if ordered.size()==2: ordered.merge(extra)
	ordered.merge(extra)
	nodes=ordered
	scroll_to(offset)
