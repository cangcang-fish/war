extends RefCounted
# Read-only quotes. The last siege leg replaces (never adds to) transit.
const Art=preload("regalia.gd")
const Cards=preload("card_marks.gd")
const Gold=Color("ffdf91")
const Milk=Color("fff4d9")
const Blue=Color("80dcff")
const Red=Color("ff9c79")
const Dim=Color("adbfce")
var paths={}
var quotes={}
var target={}
var roads={}
var additional_curves={}
var clock=0.

func bind(w):
	quotes.clear()
	target={}
	paths={}
	if w.turn!=w.player or w.ended>=0: return
	var p=w.parties[w.player]
	var prices=w.roads.supply_prices(w.turn,w.cities) if w.duel else []
	if p.counter<0: paths=w.routes()
	for c in w.cities:
		var k=c.id
		var direct=w.action_at(k)
		var q={id=k,path=[],step=0,total=0,walk=0,fees=[],reason="",battle=false,launch=[]}
		quotes[k]=q
		var neutral=c.owner<0
		if p.counter>=0:
			if k!=p.counter:
				q.reason=direct.reason
				continue
			q.battle=true
			q.step=direct.cost
			q.reason=direct.reason if not direct.legal else ""
			q.path=[k] if k!=p.king else []
		elif k==p.king:
			if not neutral:
				q.reason="国王驻地"
				continue
			q.battle=true
			q.step=direct.cost
		elif paths.has(k) and not neutral:
			q.path=paths[k]
		else:
			q.battle=true
			q.step=w.attack_price(c.owner,false,w.duel)
			var best=INF
			var from_id=-1
			for a in w.neighbors(k):
				if not paths.has(a) or k in paths[a]: continue
				var cost=w.route_cost(paths[a],prices)
				if cost>best: continue
				if cost==best and (paths[a].size()>q.launch.size() or (paths[a].size()==q.launch.size() and q.launch<paths[a])): continue
				best=cost
				from_id=a
				q.launch=paths[a]
			if from_id<0:
				q.reason="道路被阻断，无法抵达"
				q.step=0
				continue
			q.path=q.launch+[k]
			if neutral: q.walk=w.route_cost(paths[k],prices)
		for i in q.path.size():
			var attack=q.battle and i==q.path.size()-1
			var fee=q.step if attack else w.route_cost([q.path[i]],prices)
			q.fees.append(fee)
			q.total+=fee
		if q.battle and q.path.is_empty(): q.total=q.step
		if q.reason=="":
			if q.total>p.ap: q.reason="还差 %d 点"%(q.total-p.ap)
			elif q.battle and p.army.is_empty() and w.cards(p)==0: q.reason="缺少随军或手牌"
		if q.battle and q.step>0:
			var defenders=w.defense(c)
			q.us=roundi(w.power(p.army))
			q.them=roundi(w.power(defenders))
			q.count=defenders.size()
			q.traits=_traits(w,defenders)

func _traits(w,troops)->Array:
	var flags={}
	for g in troops:
		var u=w.db.units[g.code]
		var mask=Cards.for_unit(u)
		if mask&Cards.FLYING: flags["空军"]=true
		if mask&Cards.MAGIC: flags["魔法"]=true
		if u.range>=2: flags["远程"]=true
		if u.id in ["O63","N09"] or "重甲" in u.role or "盾卫" in u.role: flags["重甲"]=true
		if u.id in ["N09","N10","N11"]: flags["巨兽"]=true
	var result=[]
	for s in ["空军","魔法","远程","重甲","巨兽"]:
		if flags.has(s) and result.size()<3: result.append(s)
	return result

func select(n):
	target=quotes.get(n.hot,{}) if n.planning else {}
	n.route_preview=target.get("path",[])

func project(n):
	roads.clear()
	additional_curves.clear()
	if not n.planning: return
	var origin=n.w.parties[n.w.player].king
	for q in quotes.values():
		if q.reason!="" and (q.walk==0 or q.walk>n.w.parties[n.w.player].ap): continue
		var a=origin
		var spent=0
		for i in q.path.size():
			var k=q.path[i]
			spent+=q.fees[i]
			if spent<=n.w.parties[n.w.player].ap or (k==q.id and q.walk>0 and q.walk<=n.w.parties[n.w.player].ap):
				var key=Vector2i(a,k)
				if not roads.has(key): roads[key]=_curve(n,a,k)
			a=k

func _curve(n,a,k):
	var pts=n.road_line(a,k)
	if pts.size()<2: return null
	var c=Curve2D.new()
	c.bake_interval=3.
	for pt in pts: c.add_point(pt)
	var length=c.get_baked_length()
	var lo=minf(length*.37,n.radii[a]*.87)
	var hi=length-minf(length*.37,n.radii[k]*.87)
	var r=Curve2D.new()
	r.bake_interval=2.
	var steps=maxi(1,ceili((hi-lo)/4.))
	for i in steps+1: r.add_point(c.sample_baked(lerpf(lo,hi,float(i)/steps)))
	return r

func _arc(n,k,col):
	var pts=PackedVector2Array()
	for j in 16:
		var a=PI*(.18+.64*j/15.)
		pts.append(n.bases[k]+Vector2(cos(a),sin(a)*n.SLOPE)*(n.radii[k]+2.))
	n.draw_polyline(pts,Color("23160b88"),3.5,true)
	n.draw_polyline(pts,col,1.5,true)

func draw(n):
	if not n.planning or n.moving and n.dragged: return
	var p=n.w.parties[n.w.player]
	for r in roads.values():
		if r and r.point_count>1: n.draw_polyline(r.get_baked_points(),Color("ffdb766a"),1.5,true)
	_arc(n,p.king,Gold)
	for q in quotes.values():
		if q.id==p.king: continue
		if q.reason=="" or (q.walk>0 and q.walk<=p.ap): _arc(n,q.id,Color("ffe9a59a"))
		if q.battle and q.reason=="":
			var at=n.bases[q.id]+Vector2(n.radii[q.id]*.89,-5)
			Art.emblem(n,"swords",at,.65,Color("352127"))
			Art.emblem(n,"swords",at,.52,Gold)
	var a=p.king
	var used=0
	for i in n.route_preview.size():
		var k=n.route_preview[i]
		used+=target.fees[i]
		var key=Vector2i(a,k)
		if not roads.has(key) and not additional_curves.has(key): additional_curves[key]=_curve(n,a,k)
		var curve=roads.get(key,additional_curves.get(key))
		if curve: _direction(n,curve,used>p.ap)
		a=k

func _direction(n,curve,over):
	var d=curve.get_baked_length()
	if d<3.: return
	if over:
		for j in range(0,int(d),10):
			n.draw_line(curve.sample_baked(j),curve.sample_baked(minf(j+5.,d)),Color("c6cbd0"),1.8,true)
		return
	var points=curve.get_baked_points()
	n.draw_polyline(points,Color("3120199c"),5.,true)
	n.draw_polyline(points,Color("ffd261aa"),3.3,true)
	n.draw_polyline(points,Milk,1.65,true)
	var dist=d*.61
	var arrow=curve.sample_baked(dist)
	var dir=curve.sample_baked(dist-1.).direction_to(curve.sample_baked(dist+1.))
	var axis=dir*minf(7.,d*.27)
	var tip=arrow+axis
	var wing=axis.orthogonal()*.64
	var v=PackedVector2Array([arrow-axis+wing,tip,arrow-axis-wing])
	n.draw_polyline(v,Color("6f481f"),4.,true)
	n.draw_polyline(v,Milk,2.3,true)
	var spark=curve.sample_baked(d*fposmod(clock/1.2,1.))
	n.draw_circle(spark,5.,Color("ffe87c66"))
	n.draw_circle(spark,2.4,Color.WHITE)

func _num(value):
	var s=str(value)
	for i in range(s.length()-3,0,-3): s=s.insert(i,",")
	return s

func _text(n,o,x,y,width,txt,px,color,align=0):
	var offset=(n.font.get_ascent(px)-n.font.get_descent(px))*.5
	n.draw_string(n.font,(o+Vector2(x,y+offset)).round(),txt,align,width,px,color)

func _box(n,k,extent):
	var p=n.bases[k]
	var r=n.radii[k]+24.
	var best=INF
	var box=Rect2()
	var options=[p+Vector2(r,-extent.y*.59),p-Vector2(r+extent.x,extent.y*.59),p+Vector2(-extent.x*.5,r+25.),n.spires[k]-Vector2(extent.x*.5,extent.y+24.)]
	# The approach may span an entire inlet. Avoid the projected bridge
	# itself, including curved spans whose two ends lie outside the card.
	var segments=[]
	var a=n.w.parties[n.w.player].king
	for b in n.route_preview:
		var key=Vector2i(a,b)
		var curve=roads.get(key,additional_curves.get(key))
		if curve: segments.append(curve.get_baked_points())
		a=b
	for x in [9.,n.size.x-extent.x-9.]:
		for y in [9.,n.size.y-extent.y-9.]: options.append(Vector2(x,y))
	for pos in options:
		var at=pos.clamp(Vector2(9,9),n.size-extent-Vector2(9,9))
		var candidate=Rect2(at.round(),extent)
		var penalty=pos.distance_to(at)+p.distance_to(candidate.get_center())*.18
		if candidate.grow(r-14.).has_point(p): penalty+=20000.
		if candidate.intersects(n.royal) or n.over_rival(candidate): penalty+=1000.
		for node in n.route_preview:
			if candidate.grow(n.radii[node]).has_point(n.bases[node]): penalty+=900.
			if n.tags.has(node) and candidate.intersects(n.tags[node]): penalty+=700.
		var clear=candidate.grow(12.)
		for line in segments:
			for i in range(0,line.size(),4):
				if clear.has_point(line[i]): penalty+=160.
		if penalty<best:
			best=penalty
			box=candidate
	return box

func card(n):
	if target.is_empty(): return
	var q=target
	var p=n.w.parties[n.w.player]
	var c=n.w.cities[q.id]
	var stats=q.has("us")
	var h=96
	if stats: h+=132+(37 if q.traits.size() else 0)
	if q.total>0: h+=37
	if q.walk: h+=32
	var box=_box(n,q.id,Vector2(356,h))
	var o=box.position
	var anchor=n.bases[q.id]
	var end=anchor.clamp(o+Vector2(6,6),box.end-Vector2(6,6))
	n.draw_line(anchor.direction_to(end)*n.radii[q.id]+anchor,end,Gold,1.1,true)
	Art.plate(n,box.grow(3),Color("061023c0"),Color("050c18d0"),Color("34291c"),8,2.)
	Art.plate(n,box,Color("1b324c"),Color("0a1529"),Color("d9b46d"),6,1.6)
	var symbol=n.Landmark.allegiance(n.w,c.owner)
	n.draw_texture_rect(n.Insignia.ICONS[symbol],Rect2(o+Vector2(13,12),Vector2(32,32)),false)
	_text(n,o,52,28,155,c.name+"  "+str(int(c.level)),21,Milk)
	if stats: Art.ap_caption(n,"反攻" if p.counter>=0 else "攻城",q.step,"swords",o+Vector2(282,28),127,n.font,17,Gold,Blue)
	elif not q.path.is_empty(): Art.ap_caption(n,"行军",q.fees.back(),"flag",o+Vector2(282,28),127,n.font,17,Gold,Blue)
	else: _text(n,o,207,28,132,"中立" if c.owner<0 else n.w.cfg.races[c.owner],15,Dim,2)
	var y=55
	n.draw_line(o+Vector2(16,y),o+Vector2(340,y),Color("52657a"))
	if stats:
		var a=q.us
		var b=q.them
		_text(n,o,18,81,146,"我方随军  %d 团"%p.army.size(),16,Milk)
		_text(n,o,192,81,145,"敌方守军  %d 团"%q.count if c.owner>=0 else "中立守军  %d 团"%q.count,16,Milk,2)
		_text(n,o,18,110,119,_num(a),23,Blue)
		_text(n,o,218,110,119,_num(b),23,Red,2)
		var label="暂无军力" if a+b==0 else "无随军" if not a else "无守军" if not b else "强敌" if b>=2*a else "敌方占优" if b>a else "军力相当" if a==b else "我方占优"
		var ink=Red if b>a else Blue if a>b else Milk
		Art.plate(n,Rect2(o+Vector2(134,94),Vector2(88,31)),Color("293342"),Color("142035"),ink,4,1.)
		_text(n,o,134,109,88,label,15,ink,1)
		var blue=roundf(320.*a/maxi(1,a+b))
		n.draw_rect(Rect2(o+Vector2(17,135),Vector2(322,9)),Color("030d1f"))
		if a: n.draw_rect(Rect2(o+Vector2(18,136),Vector2(blue,7)),Blue)
		if b: n.draw_rect(Rect2(o+Vector2(18+blue,136),Vector2(320-blue,7)),Red)
		_text(n,o,10,166,336,"仅比较可见军力，双方可用手牌增援。对比不代表胜率。",12,Dim,1)
		y=187
		if q.traits.size():
			_text(n,o,18,y+13,87,"守军特征",15,Dim)
			for i in q.traits.size():
				var x=110+77*i
				Art.plate(n,Rect2(o+Vector2(x,y),Vector2(71,26)),Color("293e50"),Color("192b3c"),Color("827759"),3,1.)
				_text(n,o,x,y+13,71,q.traits[i],15,Gold,1)
			y+=37
	if q.total==0:
		_text(n,o,12,y+18,332,"国王驻地" if q.id==p.king and q.reason=="" else q.reason,16,Gold,1)
		return
	n.draw_line(o+Vector2(16,y),o+Vector2(340,y),Color("52657a"))
	var steps=[]
	for i in q.path.size():
		var kind=("反攻" if p.counter>=0 else "攻城") if stats and i==q.path.size()-1 else ("行军" if n.w.cities[q.path[i]].owner==n.w.player else "借道")
		steps.append(kind+" −"+str(q.fees[i]))
	if steps.is_empty(): steps.append("就地攻城 −"+str(q.step))
	if steps.size()>3: steps=["前 %d 段 −%d"%[steps.size()-1,q.total-q.fees.back()],steps.back()]
	_text(n,o,14,y+19,328,"   ›   ".join(steps),16,Milk,1)
	y+=37
	if q.walk:
		Art.ap_caption(n,"只借道合计",q.walk,"",o+Vector2(92,y+14),162,n.font,15,Blue,Blue)
		_text(n,o,160,y+14,177,"借驻不占城",14,Dim,2)
		y+=32
	n.draw_line(o+Vector2(16,y),o+Vector2(340,y),Color("52657a"))
	Art.ap_caption(n,"攻城合计" if stats else "合计",q.total,"",o+Vector2(87,y+20),148,n.font,17,Gold,Blue)
	_text(n,o,164,y+20,173,q.reason if q.reason!="" else "剩余  %d / 4"%(p.ap-q.total),17,Red if q.reason!="" else Milk,2)
