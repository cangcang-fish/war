extends RefCounted

static func full(u):
	var hp = []
	hp.resize(int(u.count))
	hp.fill(int(u.hp))
	return hp

static func health(g):
	var result = 0
	for n in g.hp: result+=int(n)
	return result

static func strength(g,db):
	var u = db.units[g.code]
	return u.price*health(g)/(u.hp*u.count)

static func cost(g,db):
	var u = db.units[g.code]
	return ceili((u.price-strength(g,db))*0.8-0.0000001)

static func supply(army,party,db):
	var price = 0
	for g in army:
		if g.kind=="fixed" or g.kind=="king" or g.hp.is_empty(): return false
		price+=cost(g,db)
	if party.gold<price: return false
	party.gold-=price
	if party.has("ledger"): party.ledger.supply+=price
	for g in army: g.hp=full(db.units[g.code])
	return true

static func advance(g,db,duel=false):
	var u = db.units[g.code]
	if not g.fought or g.kind=="fixed" or u.next=="": return
	g.xp+=1
	if g.xp>=u.tier+1:
		g.code=u.next
		g.xp=0
		var promoted=db.units[g.code]
		if duel:
			# Round once for the whole company. Distribute the remainder in slot order.
			var fraction=clampf(float(health(g))/(u.hp*u.count),0.5,1.0)
			var count=int(promoted.count)
			var total=ceili(promoted.hp*count*fraction-0.0000001)
			g.hp=[]
			for i in count: g.hp.append(int(total/count)+int(i<total%count))
		else: g.hp=full(promoted)

static func resolve(board,duel=false):
	var result = [[],[]]
	for g in board.groups:
		if g.kind=="king" or g.removed or g.live<=0: continue
		if g.entered: g.hp=[]
		result[g.team].append(g)
	for s in board.alive:
		if not s.group.removed and s.group.kind!="king": s.group.hp.append(s.hp)
	for army in result:
		for g in army: advance(g,board.db,duel)
	return result
