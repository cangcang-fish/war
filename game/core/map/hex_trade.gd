extends RefCounted

# v3 only. Origin cards and campaign rewards stay in hand, even if the
# corresponding shop entry would normally be a promotion.
const Spells=preload("../spells.gd")
const Legion=preload("../legion.gd")

static func setup(w):
	for p in w.parties:
		p.promotions={}
		p.ledger.promotions={}
		if not p.has("spell_slots"): p.spell_slots=["","","",""]
		if not p.has("spells"): p.spells=[]
	refresh(w)

static func offers(w,k:int)->Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=hash("city-magic-v1|%d|%d|%d"%[w.campaign_seed,w.cycle,k])
	var pool=Spells.CARDS.keys()
	pool.sort()
	var pair=[]
	for i in 2:
		pair.append({code=pool.pop_at(rng.randi_range(0,pool.size()-1)),sold=false})
	return pair

static func refresh(w):
	if w.hex.get("spell_cycle",-1)==w.cycle: return
	for c in w.cities: c.magic_stock=offers(w,c.id)
	w.hex.spell_cycle=w.cycle

static func previous(w,code:String)->String:
	if code!="":
		for u in w.db.units.values():
			if u.next==code: return u.id
	return ""

static func price(w,code:String)->int:
	var old=previous(w,code)
	return int(w.db.units[code].price)-(int(w.db.units[old].price) if old!="" else 0)

static func valid(w)->bool:
	if w.hex.get("spell_cycle",-1)!=w.cycle: return false
	for c in w.cities:
		var pair=c.get("magic_stock")
		if not pair is Array or pair.size()!=2: return false
		var expected=offers(w,c.id)
		for i in 2:
			if not pair[i] is Dictionary or pair[i].get("code")!=expected[i].code or not pair[i].get("sold") is bool: return false
	for p in w.parties:
		if not p.get("ledger") is Dictionary or not p.ledger.get("promotions") is Dictionary or not p.get("promotions") is Dictionary: return false
		for counts in [p.promotions,p.ledger.promotions]:
			for code in counts:
				if not code is String or previous(w,code)=="" or not w.integer_between(counts[code],0): return false
		for code in p.promotions:
			if p.promotions[code]>p.ledger.promotions.get(code,0): return false
		if not w.valid_spells(p.get("spells")): return false
		if not p.get("spell_slots") is Array or p.spell_slots.size()!=4: return false
		for code in p.spell_slots:
			if code!="" and not Spells.CARDS.has(code): return false
	return true

static func active(w)->bool:
	if w.map_snapshot.get("map_version")!=3 or w.turn<0 or w.turn>=w.parties.size(): return false
	if w.save_blocked or not w.hex.pending.is_empty(): return false
	if w.turn==w.player and w.hex.get("phase")!="player": return false
	var p=w.parties[w.turn]
	return not p.out and p.counter<0 and w.ended<0 and w.attack.is_empty() and w.pending_city<0 and w.blocked_order<0

static func stationed(w,k:int)->bool:
	return active(w) and k>=0 and k<w.cities.size() and w.parties[w.turn].king==k and w.can_recruit(k)

static func buy_promotion(w,k:int,code:String)->bool:
	if not stationed(w,k) or previous(w,code)=="" or code not in w.shop_codes(k): return false
	var p=w.parties[w.turn]
	var c=w.cities[k]
	var cost=price(w,code)
	if cost<=0 or p.gold<cost: return false
	if w.db.units[code].tier==5:
		if c.sold.has(code): return false
		c.sold[code]=w.cycle
	p.gold-=cost
	p.ledger.recruit+=cost
	p.ledger.promotions[code]=p.ledger.promotions.get(code,0)+1
	p.promotions[code]=p.promotions.get(code,0)+1
	return true

static func buy_magic(w,k:int,index:int,code:String,cycle:int)->bool:
	if not stationed(w,k) or cycle!=w.cycle or index not in [0,1] or not Spells.CARDS.has(code): return false
	var p=w.parties[w.turn]
	var offer=w.cities[k].magic_stock[index]
	var cost=Spells.CARDS[code].price
	if offer.sold or offer.code!=code or p.gold<cost or p.spells.size()>=Spells.CAPACITY: return false
	offer.sold=true
	p.gold-=cost
	p.ledger.magic+=cost
	p.spells.append(code)
	return true

static func enlist(w,k:int,code:String)->bool:
	if not stationed(w,k) or not w.db.units.has(code) or w.db.units[code].tier<=0: return false
	var p=w.parties[w.turn]
	if p.hand.get(code,0)<1: return false
	p.hand[code]-=1
	p.army.append(w.b.make_group(code))
	return true

static func groups(w)->Array:
	var p=w.parties[w.turn]
	var troops=p.army.duplicate()
	if stationed(w,p.king): troops.append_array(w.cities[p.king].extra)
	return troops

static func eligible(w,g,code:String)->bool:
	if g.kind not in ["army","extra"] or not w.db.units.has(g.code) or Legion.health(g)<=0: return false
	var u=w.db.units[g.code]
	return code!="" and u.next==code and u.tier>0 and not u.get("airborne",false) and not g.code.begins_with("N")

static func promoted_hp(w,g,code:String)->Array:
	var target=w.db.units[code]
	if not w.duel: return Legion.full(target)
	var total=Legion.promotion_health(w.db.units[g.code],target,Legion.health(g))
	var result=[]
	while total>0:
		result.append(mini(total,int(target.hp)))
		total-=int(target.hp)
	return result

static func promote(w,code:String,gid:int)->bool:
	if not active(w) or not w.db.units.has(code): return false
	var p=w.parties[w.turn]
	if p.promotions.get(code,0)<1: return false
	# Re-resolve the actual formation by serial, so stale targets, a departed
	# detachment, and a drag replay cannot spend a card on another group.
	for g in groups(w):
		if g.id!=gid: continue
		if not eligible(w,g,code): return false
		g.hp=promoted_hp(w,g,code)
		g.code=code
		g.xp=0
		p.promotions[code]-=1
		return true
	return false

static func equip(p,available:int):
	for i in available:
		if p.spells.is_empty(): return
		if p.spell_slots[i]=="": p.spell_slots[i]=p.spells.pop_front()

static func ai(w,side:int):
	if w.turn!=side or side==w.player or not active(w): return
	var p=w.parties[side]
	var k=int(p.king)
	equip(p,w.open_slots(side))
	if not stationed(w,k): return
	var c=w.cities[k]
	var target=5+w.parties.size()
	var reserve=100
	# Retain a light field force for the first dispatch even when an early
	# upgrade or capture gives access to expensive advanced formations.
	var light=0
	for g in p.army:
		if w.db.units[g.code].tier==1: light+=1
	var basics=[]
	for code in w.shop_codes(k):
		if w.db.units[code].tier==1: basics.append(code)
	for i in maxi(0,3-light):
		if basics.is_empty(): break
		var code=basics[(light+i)%basics.size()]
		if p.hand.get(code,0)<1 and (p.gold<w.db.units[code].price or not w.buy(k,code)): break
		if not enlist(w,k,code): break
	if c.level<5 and p.gold>=reserve+w.cfg.upgrade[c.level]: w.upgrade(k)
	var stock=w.shop_codes(k)
	var available=w.open_slots(side)
	equip(p,available)
	for i in 2:
		if "" not in p.spell_slots.slice(0,available): break
		var code=c.magic_stock[i].code
		if p.gold>=reserve+Spells.CARDS[code].price and buy_magic(w,k,i,code,w.cycle):
			equip(p,available)
	for code in p.hand.keys():
		while p.army.size()<target and p.hand[code]>0:
			if not enlist(w,k,code): break
	var troops=p.army.duplicate()
	troops.sort_custom(func(a,b): return Legion.strength(a,w.db)>Legion.strength(b,w.db))
	light=0
	for g in troops:
		var u=w.db.units[g.code]
		if u.tier==1 and light<3:
			light+=1
			continue
		if not eligible(w,g,u.next): continue
		if p.promotions.get(u.next,0)<1:
			if u.next not in stock or p.gold<reserve+price(w,u.next) or not buy_promotion(w,k,u.next): continue
		promote(w,u.next,g.id)
	var starts=[]
	for code in stock:
		if previous(w,code)=="": starts.append(code)
	for i in maxi(0,target-p.army.size()):
		var choices=starts.filter(func(id):return w.db.units[id].price<=p.gold-reserve)
		if choices.is_empty(): break
		var code=choices[(w.cycle+side+i)%choices.size()]
		if not w.buy(k,code) or not enlist(w,k,code): break
