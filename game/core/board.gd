extends "battle.gd"

var serial = 0
var groups = []
var slots = {}
var queues = [[],[]]
var hand = {}
var running = false
var paused = false
const SPEEDS=[0.75,1.25,1.5,2.0]
const DEFAULT_SPEED=1.25
var speed = DEFAULT_SPEED
var dragging = false
var flashes = []
var defensive = false
var relief=null


static func speed_label(value):
	return str(value).trim_suffix(".0")+"×"

func make_group(code,kind="army"):
	serial+=1
	var u = db.units[code]
	var hp = []
	hp.resize(int(u.count))
	hp.fill(int(u.hp))
	return {id=serial,code=code,hp=hp,xp=0,kind=kind,slot=-1}

func legal(slot,team=0):
	if slot<0: return false
	if team==1: return slot<48 and slot%8>=(4 if db.combat_v2 else 5)
	return (slot<48 and slot%8<4) or (not db.combat_v2 and slot>=48 and slot<54)

func order(team):
	var result = []
	for x in ([3,2,1,0] if team==0 else ([4,5,6,7] if db.combat_v2 else [5,6,7])):
		for y in [2,3,1,4,0,5]: result.append(y*8+x)
	if team==0 and not db.combat_v2:
		for y in 6: result.append(48+y)
	return result

func setup(left,right,cards):
	reset()
	relief=null
	# All playable boards start with the same ranks, including instant settlements.
	soft_ranks=true
	groups.clear()
	slots.clear()
	queues = [[],[]]
	hand = cards
	aura = ["",""]
	flashes.clear()
	running = false
	paused = false
	dragging = false
	for team in 2:
		var army = left if team==0 else right
		var places = order(team)
		# Keep the order of admission and the overflow queue. A newly
		# refreshed garrison must not occupy an army's saved formation.
		var assigned={}
		var claimed={}
		var count=mini(army.size(),places.size())
		for i in count:
			var g=army[i]
			if g.kind!="king": continue
			var k=int(g.slot)
			if not legal(k,team) or k>=48: k=places[0]
			assigned[i]=k
			claimed[k]=true
		for i in count:
			if assigned.has(i): continue
			var k=int(army[i].slot)
			if legal(k,team) and not claimed.has(k):
				assigned[i]=k
				claimed[k]=true
		var cursor=0
		for i in army.size():
			var g=army[i]
			serial = maxi(serial,int(g.id))
			if not db.combat_v2 and g.kind=="king": aura[team]=g.code
			var slot=int(assigned.get(i,-1))
			if slot<0 and i<count:
				while claimed.has(places[cursor]): cursor+=1
				slot=places[cursor]
				cursor+=1
			register(g,team,slot)

func register(g,team,slot):
	g.merge({team=team,slot=slot,removed=false,fought=false,late=false,live=g.hp.size(),entered=false},true)
	groups.append(g)
	if slot<0: queues[team].append(g)
	else: slots[slot]=g

func swap(a,b):
	if running or not slots.has(a) or not legal(a) or not legal(b): return false
	var first = slots[a]
	var second = slots.get(b)
	if (first.kind=="king" and b>=48) or (second and second.kind=="king" and a>=48): return false
	slots.erase(a)
	if second:
		second.slot = a
		slots[a] = second
	first.slot = b
	slots[b] = first
	return true

func owner(k):
	return slots[k].id if slots.has(k) else -1

func drop(code,k,expected):
	if not db.units.has(code) or db.units[code].tier==0: return false
	if winner>=0 or not legal(k) or hand.get(code,0)<1 or owner(k)!=expected: return false
	if slots.has(k):
		if not running or k>=48 or slots[k].kind=="king": return false
		slots[k].removed = true
		slots[k].slot = -1
	hand[code]-=1
	var g = make_group(code,"extra" if defensive else "army")
	register(g,0,k)
	if running:
		g.late=true
		if k<48: deploy(g)
		else: reinforce()
	return true

func deploy(g,center=Vector2.INF):
	if g.entered: return
	g.entered = true
	if center==Vector2.INF: center=Arena.origin(int(g.slot),db.combat_v2)+Vector2(.5,.5)
	spawn(g.team,g.code,center,g)
	if (tick>0 or g.late) and g.kind!="relief": flashes.append([center,tick])

func vacancies():
	var empty = []
	for y in 6:
		for x in [3,2,1,0]:
			if not slots.has(y*8+x): empty.append(y*8+x)
	return empty

# Build the same two-pass assignment for hover previews and actual deployment.
func reserve_plan(extra=-1):
	if db.combat_v2: return {}
	var waiting=[]
	for r in range(48,54):
		if slots.has(r) or r==extra: waiting.append(r)
	var empty=vacancies()
	var plan={}
	for exact in [true,false]:
		for k in empty:
			if plan.values().has(k): continue
			var best=-1
			var gap=7
			for r in waiting:
				var d=absi(r-48-(k>>3))
				if d<gap and (not exact or d==0):
					gap=d
					best=r
			if best>=0:
				plan[best]=k
				waiting.erase(best)
	return plan

func reinforce():
	if db.combat_v2: return
	while true:
		while not queues[0].is_empty():
			var spot = -1
			for k in range(48,54):
				if not slots.has(k):
					spot = k
					break
			if spot<0: break
			var next = queues[0].pop_front()
			next.slot = spot
			slots[spot] = next
		var plan=reserve_plan()
		for r in plan:
			var g=slots[r]
			slots.erase(r)
			g.slot=plan[r]
			slots[g.slot]=g
			deploy(g)
		if plan.is_empty() or queues[0].is_empty(): break
	if not queues[1].is_empty():
		for k in order(1):
			if not slots.has(k):
				var g = queues[1].pop_front()
				g.slot = k
				slots[k] = g
				deploy(g)
				if queues[1].is_empty(): break

func begin():
	if running: return false
	var can = false
	for g in groups:
		if g.team==0 and g.kind!="king": can=true
	if not can: return false
	running = true
	for g in groups:
		if g.slot>=0 and g.slot<48: deploy(g)
	reinforce()
	evaluate()
	if magic.automatic and winner<0:
		magic.lock_slots()
	return true

func step():
	super.step()
	if running and relief and winner<0: relief.advance(self)

func rate():
	if paused or not running or winner>=0: return 0.0
	return 0.5 if dragging else speed

func evaluate():
	while not flashes.is_empty() and (tick-flashes[0][1])*dt>0.2: flashes.pop_front()
	if not casualties:
		super.evaluate()
		return
	var changed = false
	for g in groups:
		if g.live==0 and g.kind!="king" and g.slot>=0 and owner(g.slot)==g.id:
			slots.erase(g.slot)
			g.slot = -1
			changed = true
	if changed: reinforce()
	super.evaluate()
