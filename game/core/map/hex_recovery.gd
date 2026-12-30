extends RefCounted

const Legion=preload("../legion.gd")

static func empty()->Dictionary:
	return {fallen=[],covered={},credit=0,granted=0,spent=0,lapsed=0,received=0}

# Only the authoritative rosters own assets. A deployment is a copy, including
# when a detachment fights in its home city.
static func roster(w,side:int)->Array:
	var groups=w.parties[side].army.duplicate()
	for k in w.lands(side): groups.append_array(w.cities[k].extra)
	for column in w.hex.armies:
		if column.owner==side: groups.append_array(column.troops)
	var seen={}
	var result=[]
	for g in groups:
		if g.kind not in ["army","extra"] or seen.has(g.id): continue
		seen[g.id]=true
		result.append(g)
	return result

static func outstanding(w,side:int,groups:Array,admitted:Dictionary={})->int:
	var p=w.parties[side]
	if p.out: return 0
	var fee=0
	for g in groups: fee+=Legion.cost(admitted.get(g.id,g),w.db)
	for item in p.recovery.fallen: fee+=int(w.db.units[item.code].price)
	return fee

static func trim(w,side:int,admitted:Dictionary={}):
	var r=w.parties[side].recovery
	if r.credit==0: return
	var cap=outstanding(w,side,roster(w,side),admitted)
	r.lapsed+=maxi(0,r.credit-cap)
	r.credit=mini(r.credit,cap)

static func grant(p,receipt):
	var r=p.recovery
	r.lapsed+=r.credit-receipt.carry
	r.received=receipt.grant
	r.granted+=receipt.grant
	r.credit=receipt.carry+receipt.grant

static func _cover(p,code:String,fallback:bool)->bool:
	var lost=p.recovery.fallen
	var index=-1
	for i in lost.size():
		if lost[i].code==code:
			index=i
			break
	if index<0 and fallback and not lost.is_empty(): index=0
	if index<0: return false
	lost.remove_at(index)
	return true

# A purchased/reward card can replace one missing formation. Record that
# decision until the card leaves the hand so enlistment cannot replace two.
static func acquired(w,side:int,code:String,emergency:bool=false):
	var p=w.parties[side]
	if not _cover(p,code,emergency): return
	var covered=p.recovery.covered
	covered[code]=covered.get(code,0)+1
	trim(w,side)

static func deployed(p,code:String):
	var covered=p.recovery.covered
	if covered.get(code,0)>0:
		covered[code]-=1
		if covered[code]==0: covered.erase(code)
	else: _cover(p,code,false)

# Apply pre-battle promotions and card placements at commitment, before
# any new damage. A cancelled order never consumes a replacement.
static func commit(w):
	var admitted={}
	for g in w.b.groups:
		if g.kind in ["army","extra"] and not g.removed: admitted[g.id]=g
	for side in w.parties.size():
		var p=w.parties[side]
		var old=w.before_order.parties[side].hand
		for code in old:
			for i in int(old[code]-p.hand.get(code,0)): deployed(p,code)
		trim(w,side,admitted)

static func record(w):
	var guard=w.column(w.hex.pending.guard)
	var owners={}
	if guard:
		for g in guard.troops: owners[g.id]=guard.owner
	for g in w.b.groups:
		if not g.entered or g.removed or g.live!=0 or g.kind not in ["army","extra"]: continue
		var attacking=g.team==int(w.attack.reverse)
		var side=owners.get(g.id,w.attack.attacker if attacking else w.attack.defender)
		if side<0: continue
		var lost=w.parties[side].recovery.fallen
		if lost.any(func(item):return item.id==g.id): continue
		lost.append({side=side,battle=w.attack.id,id=g.id,code=g.code})

static func _pay(p,fee:int)->bool:
	var r=p.recovery
	var amount=mini(r.credit,fee)
	var cash=fee-amount
	if fee<=0 or cash>p.gold: return false
	r.spent+=amount
	r.credit-=amount
	p.gold-=cash
	p.ledger.supply+=cash
	return true

# Re-resolve every id against the allowed location before changing balances.
static func supply(w,ids:Array,camp:bool=false)->bool:
	var p=w.parties[w.turn]
	if not w.Trade.active(w) or ids.is_empty(): return false
	if not camp and not w.Trade.stationed(w,p.king): return false
	if camp and (p.king>=0 or p.camped or p.ap<1 or w.turn!=w.player): return false
	var eligible=p.army if camp else w.Trade.groups(w)
	var groups=[]
	var total=0
	for g in eligible:
		if g.id not in ids or g.kind not in ["army","extra"]: continue
		var fee=Legion.cost(g,w.db)
		if camp and fee<=0: return false
		total+=fee
		groups.append(g)
	if groups.size()!=ids.size() or not _pay(p,total): return false
	for g in groups: g.hp=Legion.full(w.db.units[g.code])
	if camp:
		p.camped=true
		p.ap-=1
	trim(w,w.turn)
	return true

static func affordable(w,item)->bool:
	var p=w.parties[w.turn]
	if item.code==w.DRAGON and w.dragon_owned(w.turn): return false
	return w.db.units[item.code].price<=p.gold+p.recovery.credit

static func rebuild(w,id:int)->bool:
	var p=w.parties[w.turn]
	if not w.Trade.stationed(w,p.king): return false
	var lost=p.recovery.fallen
	for i in lost.size():
		var item=lost[i]
		if item.id!=id: continue
		if not affordable(w,item): return false
		# Same unbounded travelling roster as Trade.enlist. The 24-place
		# limit belongs to the deployed board, not to this roster.
		if not _pay(p,int(w.db.units[item.code].price)): return false
		p.army.append(w.b.make_group(item.code))
		lost.remove_at(i)
		trim(w,w.turn)
		return true
	return false

static func valid(w,side:int,seen:Dictionary)->bool:
	var p=w.parties[side]
	var r=p.get("recovery")
	if not r is Dictionary or not r.get("fallen") is Array or not r.get("covered") is Dictionary: return false
	for key in ["credit","granted","spent","lapsed","received"]:
		if not w.integer_between(r.get(key),0): return false
	if r.credit+r.spent+r.lapsed!=r.granted or r.received>r.granted: return false
	var maximum=w.income_for(w.cities.size())
	if r.granted>w.cycle*maximum or r.received>maximum: return false
	for code in r.covered:
		if not w.integer_between(r.covered[code],1,p.hand.get(code,0)): return false
	for item in r.fallen:
		if not item is Dictionary or not w.integer_between(item.get("id"),1,w.b.serial) or seen.has(item.id): return false
		if item.get("side")!=side or not w.integer_between(item.get("battle"),1,w.next_battle_id-1): return false
		if not item.get("code") is String or not w.db.units.has(item.code) or w.db.units[item.code].tier<=0: return false
		seen[item.id]=true
	if p.out and (not r.fallen.is_empty() or r.credit>0): return false
	return r.credit<=outstanding(w,side,roster(w,side))
