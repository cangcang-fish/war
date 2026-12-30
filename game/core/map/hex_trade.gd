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

# The card is a destination tier. Only the actual living formation
# determines the next template. It is never read from the purchase.
const PRICES={"T2":60,"T3":80,"T4":120,"T5":180}

static func title(card:String)->String:
	return "零一二三四五"[int(card[1])]+"阶晋升"

static func card_for(w,code:String)->String:
	if code in PRICES: return code
	if not w.db.units.has(code) or previous(w,code)=="": return ""
	return "T%d"%w.db.units[code].tier

static func promotion_stock(level:int)->Array:
	var stock=[]
	for tier in range(2,level+1): stock.append("T%d"%tier)
	return stock

static func price(w,code:String)->int:
	if code in PRICES: return PRICES[code]
	return int(w.db.units[code].price)

# Older v4 files counted purchases by target unit. Convert a parsed
# candidate only, keeping the existing save untouched until the next save.
static func consolidate(w)->bool:
	for p in w.parties:
		if not p is Dictionary or not p.get("ledger") is Dictionary: return false
		if not p.get("promotions") is Dictionary or not p.ledger.get("promotions") is Dictionary: return false
		for source in [p.ledger,p]:
			var merged={}
			for key in source.promotions:
				var count=source.promotions[key]
				if not key is String or not w.integer_between(count,0): return false
				var card=card_for(w,key)
				if card not in PRICES: return false
				merged[card]=merged.get(card,0)+count
				if not w.integer_between(merged[card],0): return false
			source.promotions=merged
	if not w.cities is Array: return false
	for c in w.cities:
		if not c is Dictionary or not c.get("sold") is Dictionary: return false
		for key in c.sold.keys():
			if not key is String: return false
			if key=="T5" or card_for(w,key)!="T5": continue
			if c.sold[key]!=w.cycle: return false
			c.sold.erase(key)
			c.sold.T5=w.cycle
	return true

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
				if code not in PRICES or not w.integer_between(counts[code],0): return false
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
	if not stationed(w,k) or code not in promotion_stock(w.cities[k].level): return false
	var p=w.parties[w.turn]
	var c=w.cities[k]
	var cost=price(w,code)
	if cost<=0 or p.gold<cost: return false
	if code=="T5":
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
	w.Recovery.deployed(p,code)
	w.Recovery.trim(w,w.turn)
	return true

static func groups(w)->Array:
	var p=w.parties[w.turn]
	var troops=p.army.duplicate()
	if stationed(w,p.king): troops.append_array(w.cities[p.king].extra)
	return troops

static func eligible(w,g,code:String)->bool:
	if g.kind not in ["army","extra"] or not w.db.units.has(g.code) or Legion.health(g)<=0: return false
	var u=w.db.units[g.code]
	if code not in PRICES or u.tier<=0 or u.get("airborne",false) or g.code.begins_with("N"): return false
	if not w.db.units.has(u.next) or u.tier+1!=int(code[1]): return false
	return w.db.units[u.next].tier==u.tier+1

static func promoted_hp(w,g)->Array:
	var target=w.db.units[w.db.units[g.code].next]
	if not w.duel: return Legion.full(target)
	var total=Legion.promotion_health(w.db.units[g.code],target,Legion.health(g))
	var result=[]
	while total>0:
		result.append(mini(total,int(target.hp)))
		total-=int(target.hp)
	return result

# The deployed copies flow into Legion.resolve. The existing order snapshot
# restores the inventory and original groups together on cancellation.
static func deploy_promotion(w,card:String,slot:int,gid:int)->bool:
	var board=w.b
	if board.running or board.winner>=0 or not w.attack.get("involved",false): return false
	if not board.legal(slot) or board.owner(slot)!=gid: return false
	var g=board.slots.get(slot)
	var stock=w.parties[w.player].promotions
	if not g or g.team!=0 or stock.get(card,0)<1 or not eligible(w,g,card): return false
	_upgrade(w,g)
	g.live=g.hp.size()
	stock[card]-=1
	return true

static func _upgrade(w,g):
	g.hp=promoted_hp(w,g)
	g.code=w.db.units[g.code].next
	g.xp=0

static func promote(w,code:String,gid:int)->bool:
	if not active(w) or code not in PRICES: return false
	var p=w.parties[w.turn]
	if p.promotions.get(code,0)<1: return false
	# Re-resolve the actual formation by serial, so stale targets, a departed
	# detachment, and a drag replay cannot spend a card on another group.
	for g in groups(w):
		if g.id!=gid: continue
		if not eligible(w,g,code): return false
		_upgrade(w,g)
		w.Recovery.trim(w,w.turn)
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
	for g in groups(w):
		if Legion.cost(g,w.db)>0: w.Recovery.supply(w,[g.id])
	for item in p.recovery.fallen.duplicate(): w.Recovery.rebuild(w,item.id)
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
		# Use a held card first. A single unaffordable selection need not
		# prevent a cheaper local unit from filling a real dispatch slot.
		var pick=""
		for j in basics.size():
			var option=basics[(light+i+j)%basics.size()]
			if p.hand.get(option,0)>0:
				pick=option
				break
			if pick=="" and w.recruit_cost(k,option)<=p.gold: pick=option
		if pick=="": break
		if p.hand.get(pick,0)<1 and not w.buy(k,pick): break
		if not enlist(w,k,pick): break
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
		var card="T%d"%(u.tier+1)
		if not eligible(w,g,card): continue
		if p.promotions.get(card,0)<1:
			if p.gold<reserve+price(w,card) or not buy_promotion(w,k,card): continue
		promote(w,card,g.id)
	var starts=[]
	for code in stock:
		if previous(w,code)=="": starts.append(code)
	for i in maxi(0,target-p.army.size()):
		var choices=starts.filter(func(id):return w.db.units[id].price<=p.gold-reserve)
		if choices.is_empty(): break
		var code=choices[(w.cycle+side+i)%choices.size()]
		if not w.buy(k,code) or not enlist(w,k,code): break
