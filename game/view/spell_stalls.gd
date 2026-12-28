extends RefCounted
const STALL=preload("spells/stall.png")
const COORDS={"S1": [[121, 239], [889, 313]], "S2": [[194, 430], [817, 347]], "S3": [[419, 104], [462, 540]], "M1": [[126, 183], [877, 192], [709, 447]], "M2": [[253, 532], [223, 117], [739, 217]], "M3": [[185, 227], [819, 227], [566, 490]], "L1": [[128, 253], [835, 232], [834, 428], [126, 446]], "L2": [[243, 109], [851, 272], [775, 501], [114, 407]], "L3": [[205, 187], [811, 190], [812, 461], [205, 465]]}
const KEY=-10
const VIOLET=Color("542782")
const GOLD=Color("ffe494")
var boxes={}
var anchors={}
var hot=-1
var mini=false

func layout(n,occupied):
	boxes.clear()
	anchors.clear()
	var s=n.scale_factor()
	mini=s<1.2
	for q in n.w.parties.size():
		if not n.w.shop_edge(q): continue
		var a=q*12+2
		var b=a+3
		var line=n.road_line(a,b)
		var anchor=n.bases[a].lerp(n.bases[b],.5) if line.is_empty() else line[line.size()/2]
		var p=anchor+Vector2(0,-24*s)
		if n.terrain.atlas and COORDS.has(n.terrain.layout_id):
			var xy=COORDS[n.terrain.layout_id][q]
			p=n.to_screen(Vector2(xy[0],xy[1]))
		var width=clampf(s*28.,42.,83.) if not mini else 25.
		var size=Vector2(width,width*(1.16 if not mini else 1.))
		if not Rect2(Vector2.ZERO,n.size).grow(width).has_point(p): continue
		var wanted=p-Vector2(0,0 if mini else width*.37)
		var best=INF
		var box=Rect2()
		for j in 33:
			var center=wanted
			if j>0: center+=Vector2.from_angle((j-1)*TAU/8)*ceilf(j/8.)*width*.45
			var rect=Rect2(center-size*.5,size)
			var cost=wanted.distance_to(center)
			for obstacle in occupied:
				if obstacle.intersects(rect): cost+=rect.intersection(obstacle).get_area()*2
			if rect.has_point(anchor): cost+=width
			if not Rect2(Vector2.ZERO,n.size).encloses(rect): cost+=width*2
			if cost<best:
				box=rect
				best=cost
			if cost==0: break
		boxes[q]=box
		anchors[q]=anchor
		occupied.append(box.grow(1))

func hit(at):
	for q in boxes:
		if boxes[q].has_point(at): return KEY-q
	return -1

func draw(n):
	for q in boxes:
		var box=boxes[q]
		var p=box.get_center()
		var lit=hot==q or n.w.shop_zone(n.w.parties[n.w.player].king)==q or q*12+2 in n.route_preview or q*12+5 in n.route_preview
		var edge=GOLD if lit else Color("c495ff")
		if not box.has_point(anchors[q]):
			var end=box.get_center()+((anchors[q]-p).normalized()*box.size.x*.42)
			n.draw_line(anchors[q],end,Color("261434"),3.5,true)
			n.draw_line(anchors[q],end,edge,1.4,true)
		if mini:
			n.draw_circle(p,13.,Color("160d27"),true,-1,true)
			n.draw_circle(p,11.5,edge,true,-1,true)
			n.draw_circle(p,10.,VIOLET,true,-1,true)
			n.motion.star(n,p,8.,GOLD)
		else:
			if lit: n.motion.glow(n,p,box.size.x*.86,Color("c797ff"))
			n.draw_texture_rect_region(STALL,box,Rect2(156,187,408,473))
		if hot==q:
			var text="魔法商店   %d/4   ·   "%n.w.parties[n.w.player].spells.size()
			text+=("可购买" if n.w.can_buy_spell(q) else "国王到路口后可购买")
			var pos=Vector2(clampf(p.x-139,4,n.size.x-282),box.position.y-42)
			if pos.y<0: pos.y=box.end.y+4
			n.Insignia.Art.plate(n,Rect2(pos,Vector2(278,36)),VIOLET,Color("201333"),GOLD)
			n.draw_string(n.font,pos+Vector2(0,24),text,HORIZONTAL_ALIGNMENT_CENTER,278,15,GOLD)
