extends RefCounted

# The army valuation is independent of visibility and world position.
# Only real formations enter this ledger, never the board's battle copies.
const Legion=preload("../legion.gd")
const Recovery=preload("hex_recovery.gd")

static func _marginal(n:int,tiers:Array)->int:
	var total=0
	for i in tiers.size():
		var first=int(tiers[i].from_city)
		var end=n+1 if i==tiers.size()-1 else mini(n+1,int(tiers[i+1].from_city))
		total+=maxi(0,end-first)*int(tiers[i].gold)
	return total

static func due(rules,count:int)->int:
	return int(rules.base_with_land)+_marginal(count,rules.marginal_city_tax) if count>0 else 0

static func quote(w,side:int)->Dictionary:
	var p=w.parties[side]
	var rules=w.hex_rules.income
	var owned=w.lands(side)
	var n=0 if p.out else owned.size()
	var groups=Recovery.roster(w,side)
	var army=0.
	for g in groups: army+=Legion.strength(g,w.db)
	var missing=Recovery.outstanding(w,side,groups)
	var carry=mini(p.recovery.credit,missing)
	var cards=0
	for code in p.hand: cards+=int(p.hand[code])*int(w.db.units[code].price)
	var promotions=0
	for id in p.promotions:
		promotions+=int(p.promotions[id])*int(rules.promotion_face_value[id])
	var fielded=floori(army+.00000001)
	var used=int(p.gold)+fielded+cards+promotions
	var receipt=assess(rules,{cities=n,used=used,penalty=int(p.raid_tax),missing=missing,carry=carry})
	receipt.merge({cash=int(p.gold),troops=fielded,cards=cards,promotions=promotions})
	return receipt

# Keep the levy inputs, not a second copy of the army. A save may be
# validated after a conquest or purchase has already changed the budget.
static func assess(rules,snapshot:Dictionary)->Dictionary:
	var n=int(snapshot.cities)
	var used=int(snapshot.used)
	var missing=int(snapshot.missing)
	var carry=int(snapshot.carry)
	var cap=int(rules.budget_at_one_city)+_marginal(n,rules.marginal_budget) if n>0 else 0
	var base=int(rules.base_with_land) if n>0 else 0
	var gross=due(rules,n)
	var raid=mini(int(snapshot.penalty),gross-base)
	var before_cap=gross-raid
	var net=mini(before_cap,maxi(0,cap-used))
	return {levy=snapshot,used=used,cap=cap,
		missing=missing,carry=carry,grant=mini(before_cap-net,missing-carry),
		gross=gross,raid=raid,net=net,base=mini(base,net),lands=net-mini(base,net)}

static func valid_levy(w,p)->bool:
	# Migrated saves retain the amount they already received.
	if not p.has("levy"):
		return p.tax_base in [0,150] and p.recovery.granted==0
	var levy=p.levy
	if not levy is Dictionary or not w.integer_between(levy.get("cities"),0,w.cities.size()): return false
	for key in ["used","missing","penalty","carry"]:
		if not w.integer_between(levy.get(key),0): return false
	if int(levy.penalty)%80 or levy.carry>levy.missing: return false
	var q=assess(w.hex_rules.income,levy)
	return p.tax_base==q.base and p.tax_lands==q.lands and p.recovery.received==q.grant

static func status_text(p,q)->String:
	if q.cap==0: return "无城期间不发税金，也不新增补兵抵扣。"
	if q.used>=q.cap:
		if q.missing==0: return "军费已满，暂无战损。占领新城可提高额度。"
		return "军费已满，本轮新增 %d 金补兵抵扣，距补满还差 %d 金。"%[p.recovery.received,maxi(0,q.missing-q.carry-p.gold)]
	return "有城时基础 80 金，前两城各 60 金，第 3～6 城各 40 金，其后各 20 金。"

static func discounted(w,k:int,code:String)->bool:
	var p=w.parties[w.turn]
	var rule=w.hex_rules.income.emergency_recruit
	if p.gold>=rule.full_price or p.get("relief_purchase",-1)==w.cycle: return false
	if not p.army.is_empty() or w.cards(p)>0 or not w.can_recruit(k): return false
	for item in p.recovery.fallen:
		if Recovery.affordable(w,item): return false
	var u=w.db.units[code]
	if u.tier!=1 or u.price!=rule.full_price or u.get("airborne",false): return false
	if code[0]!=w.cfg.codes[w.cities[k].local] or code not in w.shop_codes(k): return false
	var q=quote(w,w.turn)
	return q.cap>0 and q.cap-q.used<rule.full_price-p.gold
