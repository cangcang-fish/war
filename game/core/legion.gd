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
	return float(u.price)*health(g)/(u.hp*u.count)

static func supply_fee(u,hp:int)->int:
	var maximum=int(u.hp*u.count)
	return ceili((maximum-hp)*u.price*0.8/maximum-0.0000001)

static func cost(g,db):
	return supply_fee(db.units[g.code],health(g))

static func promotion_health(u,promoted,before:int)->int:
	var old_max=int(u.hp*u.count)
	var new_max=int(promoted.hp*promoted.count)
	var numerator=clampi(2*before,old_max,2*old_max)
	return int((new_max*numerator+2*old_max-1)/(2*old_max))

static func supply(army,party,db):
	var price = 0
	for g in army:
		if g.kind in ["fixed","king","relief"] or g.hp.is_empty(): return false
		price+=cost(g,db)
	if party.gold<price: return false
	party.gold-=price
	if party.has("ledger"): party.ledger.supply+=price
	for g in army: g.hp=full(db.units[g.code])
	return true

static func advance(g,db,duel=false):
	var u = db.units[g.code]
	if not g.fought or g.kind in ["fixed","relief"] or u.next=="": return
	g.xp+=1
	if g.xp>=u.tier+1:
		g.code=u.next
		g.xp=0
		var promoted=db.units[g.code]
		if duel:
			var total=promotion_health(u,promoted,health(g))
			g.hp=[]
			while total>0:
				var hp=mini(total,int(promoted.hp))
				g.hp.append(hp)
				total-=hp
		else: g.hp=full(promoted)

static func resolve(board,duel=false,auto_promote=true):
	var result = [[],[]]
	for g in board.groups:
		if g.kind in ["king","relief"] or g.removed or g.live<=0: continue
		if g.entered: g.hp=[]
		result[g.team].append(g)
	for s in board.alive:
		if not s.group.removed and s.group.kind not in ["king","relief"]: s.group.hp.append(s.hp)
	if auto_promote:
		for army in result:
			for g in army: advance(g,board.db,duel)
	return result
