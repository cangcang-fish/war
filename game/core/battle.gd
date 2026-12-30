extends RefCounted

# Cache the template fields used in each targeting/steering iteration.
# Integer route codes are internal only. Saved data always uses template strings.
enum Route { NONE,H1,H2,H3,H4,H5,H6,H7,H8,O1,O2,O3,O4,O5,O6,O7,O8,E1,E2,E3,E4,E5,E6,E7,E8,U1,U2,U3,U4,U5,U6,U7,U8,N01,N02,N03,N04,N05,N06,N07,N08,N09,N10,N11,H9,HA,O9,OA,E9,EA,U9,UA }
const Pool = preload("pool.gd")
const Ranks = preload("soft_ranks.gd")
const Spells = preload("spells.gd")
const Waves=preload("skill_waves.gd")
const Arena=preload("arena_layout.gd")
var arena_width:int:
	get: return Arena.WIDTH if db.combat_v2 else 8
var waves:Waves
var magic=Spells.new()
var site=preload("battle_site.gd").new()
# Board.setup enables ranks for both sides. Raw simulations keep the baseline.
var soft_ranks=false
# Internal cut points: 0 legacy, 1 files, 2 approaches, 3 replacements.
var rank_stage=3
var rank_plan:Ranks
var on_contact=Callable()
enum Style { FREE, LINE, PIKE, WING, REAR }

class Formation:
	var line:Ranks.Line
	var shape=Style.FREE
	var total=Vector2.ZERO
	var count=0
	var stamp=-1
	var wing=0

class Soldier:
	var formation:Formation
	var station:Ranks.Station
	var offset=Vector2.ZERO
	var file_y=0.
	var gap=0.
	var id:int
	var team:int
	var u:Dictionary
	var route:int
	var seek:int
	var rank_radius:float
	var weights=PackedFloat64Array()
	var reach:float
	var interval:float
	var power:float
	var max_hp:float
	var melee:bool
	var airborne:bool = false
	var high:bool = false
	var descending:bool = false
	var altitude:float = 0.0
	var mobility:float
	var pos:Vector2
	var facing:Vector2
	var hp:int
	var target:int = -1
	var cooldown:float = -1.0
	var pending:int = 0
	var last_hit = -100
	var attack = -100
	var death = -100
	var moving:bool = false
	var hits:int = 0
	# One impact per valid primary. A secondary hit never advances this.
	var main_hits:int:
		get: return hits
		set(value): hits=value
	var streak = 0
	var previous = -1
	var aim:int=0
	var last_hit_aim:int=-1
	var group:Dictionary
	var anchor:Vector2 = Vector2.ZERO
	var bypass:int = 0
	var pursuit_tick=-1
	var pursuit_gap=0.
	var lane:int = 0
	var nearby:int = 0
	var rage:int = 0
	var flock:int = -1
	var flank:int = 0
	var wolf:int = 0 # live wolves still biting this soldier
	var bitten:int = -1 # victim marked by this wolf, if any
	var slowed_until:int = 0
	var pollen_until:int = 0
	var frost_until:int = 0
	var stun_until:int = 0
	var root_until:int = 0
	var shred_until:int = 0
	var silence_until:int = 0
	var cracked_until:int = 0
	var casting=false
	var cast_phase=0.
	var cast_hit=-100
	var resist_until=0
	func clear_spells():
		cast_phase=0.
		cast_hit=-100
		resist_until=0
		casting=false
		cracked_until=0
		frost_until=0
		stun_until=0
		root_until=0
		shred_until=0
		silence_until=0

	func clear():
		clear_spells()
		airborne=false
		high=false
		descending=false
		altitude=0.
		pollen_until=0
		formation=null
		station=null
		offset=Vector2.ZERO
		file_y=0.
		gap=0.
		u = {}
		group = {}
		target = -1
		cooldown = -1.0
		pending = 0
		last_hit = -100
		attack = -100
		death = -100
		moving = false
		hits = 0
		streak = 0
		previous = -1
		aim = 0
		last_hit_aim = -1
		bypass = 0
		pursuit_tick=-1
		pursuit_gap=0.
		lane = 0
		nearby = 0
		wolf = 0
		bitten = -1
		slowed_until = 0
		rage = 0
		flock = -1
		flank = 0

# One clock per army. Ground includes kings for melee targeting, but only
# actual non-king ground soldiers contribute to cover.
class Flight:
	var ground:Array[Soldier]=[]
	var flyers:Array[Soldier]=[]
	var cover:int=0
	var protected_air:bool=false
	var deadline:int=-1
	var rise_start:int=-1
	var from_height:float=0.
	var height:float=0.

	func enter(s:Soldier):
		if s.airborne:
			if flyers.is_empty() and cover>0: height=1.
			flyers.append(s)
		else:
			ground.append(s)
			if s.u.tier>0 and s.group.get("kind")!="king": cover+=1

	func lost(s:Soldier):
		if not s.airborne:
			ground.erase(s)
			if s.u.tier>0 and s.group.get("kind")!="king": cover-=1
			return
		flyers.erase(s)
		if flyers.is_empty():
			protected_air=false
			deadline=-1
			rise_start=-1
			height=0.

	# Only protected_air controls melee eligibility. Height is presentation
	# sampled at the simulation tick, including paused and accelerated play.
	func advance(tick:int,tps:int):
		if cover>0:
			if tick==0:
				height=1.
			elif not protected_air or deadline>=0:
				rise_start=tick
				from_height=height
			protected_air=true
			deadline=-1
			if rise_start>=0:
				var phase=clampf((tick-rise_start)/(.35*tps),0.,1.)
				height=lerpf(from_height,1.,smoothstep(0.,1.,phase))
				if phase>=1.: rise_start=-1
		elif protected_air:
			if deadline<0:
				deadline=tick+3*tps
				rise_start=-1
				from_height=height
			var seconds=(deadline-tick)/float(tps)
			if seconds<=0.:
				protected_air=false
				deadline=-1
				height=0.
			else:
				var fraction=.4+.3*(seconds-1.) if seconds>1. else .4*seconds*(2.-seconds)
				height=from_height*fraction
		for s:Soldier in flyers:
			s.high=protected_air
			s.descending=deadline>=0
			s.altitude=height

# Per-team spatial index for the 0.6-unit density query. Unlike the steering
# grid this must reflect movements earlier in the SAME step. It is built on
# demand for large formations, then maintained until separation starts.
class CrowdGrid:
	const WIDTH=22
	const HEIGHT=14
	const PITCH=.64
	const AROUND=[-WIDTH-1,-WIDTH,-WIDTH+1,-1,0,1,WIDTH-1,WIDTH,WIDTH+1]
	var cells:Array[Array]=[]
	var nearby:Array[Array]=[]
	var touched:Array[int]=[]
	func _init():
		for i in WIDTH*HEIGHT:
			var bucket:Array[Soldier]=[]
			cells.append(bucket)
		for i in WIDTH*HEIGHT:
			var group=[]
			for offset in AROUND:
				if i+offset>=0 and i+offset<cells.size(): group.append(cells[i+offset])
			nearby.append(group)
	func cell(p:Vector2)->int:
		# Leave a one-cell border for edge positions and newly spawned troops.
		return (clampi(floori(p.y/PITCH),-1,HEIGHT-4)+2)*WIDTH+clampi(floori(p.x/PITCH),-1,WIDTH-4)+2
	func clear():
		for i in touched: cells[i].clear()
		touched.clear()
	func insert(s:Soldier,index:int):
		if cells[index].is_empty(): touched.append(index)
		cells[index].append(s)
	func build(team:Array):
		clear()
		for s:Soldier in team: insert(s,cell(s.pos))
	func moved(s:Soldier,origin:Vector2):
		var a=cell(origin)
		var b=cell(s.pos)
		if a==b: return
		cells[a].erase(s)
		insert(s,b)
	func count(t:Soldier)->int:
		var point=t.pos
		var result=0
		for bucket:Array[Soldier] in nearby[cell(point)]:
			for ally:Soldier in bucket:
				if ally!=t and ally.pos.distance_squared_to(point)<=0.360001: result+=1
		return result

class Shot:
	var a:int
	var b:int
	var aim:int=0
	var start:Vector2
	var dist:float
	var fired:int
	var due:int
	func clear():
		a = -1
		b = -1
		aim = 0

const CELL = 0.32
const STRIDE = 40
const OFFSETS = [-STRIDE-1,-STRIDE,-STRIDE+1,-1,0,1,STRIDE-1,STRIDE,STRIDE+1]
var grid:Array[Array] = []
var vicinity:Array[Array] = []
var occupied: Array[int] = []
var crowd_grids:Array[CrowdGrid]=[null,null]
var crowd_active=[false,false]
var during_actions=false
var casualties = false
var teams = [_team(),_team()]
var flight:Array[Flight]=[Flight.new(),Flight.new()]
var settling=false
var aura = ["",""]
var tuning = {}
var db = preload("catalog.gd").new()
var pool = Pool.new(Soldier,100)
var missiles = Pool.new(Shot,32)
var soldiers:Array[Soldier] = []
var alive:Array[Soldier] = []
var shots:Array[Shot] = []
var counts = [0,0]
var winner:int = -1
var tick:int = 0
var dt:float = 1.0/db.rules.ticks
var tps:int = int(db.rules.ticks)
var period:int = maxi(1,roundi(db.rules.retarget/dt))

# Give the innermost grid and targeting loops typed Soldier references.
static func _team()->Array[Soldier]:
	return []

func _init():
	for i in STRIDE*26: grid.append(_team())
	# Buckets keep their identity on clear. Cache the nine references in the
	# same order as OFFSETS so near-ties resolve exactly as before.
	for i in grid.size():
		var around=[]
		for off in OFFSETS:
			if i+off>=0 and i+off<grid.size(): around.append(grid[i+off])
		vicinity.append(around)

func reset():
	site=preload("battle_site.gd").new()
	waves=null
	magic.bind_battle(0,[],[],false,false)
	soft_ranks=false
	rank_plan=null
	on_contact=Callable()
	for index in crowd_grids:
		if index: index.clear()
	crowd_active.fill(false)
	during_actions=false
	teams = [_team(),_team()]
	flight=[Flight.new(),Flight.new()]
	settling=false
	aura = ["",""]
	for k in occupied: grid[k].clear()
	occupied.clear()
	casualties = false
	for s in soldiers: pool.release(s)
	for p in shots: missiles.release(p)
	soldiers.clear()
	alive.clear()
	shots.clear()
	counts = [0,0]
	winner = -1
	tick = 0

func demo(repeat=1):
	reset()
	var enemy_edge=Arena.ENEMY if db.combat_v2 else 5
	for team in 2:
		var ids = db.rules.left if team==0 else db.rules.right
		if repeat==5 and team==1:
			for i in 18:
				spawn(1,("O31" if i%2 else "O51") if i<16 else "U31",Vector2(enemy_edge+.5+floori(i/6.0),i%6+0.5))
			continue
		for j in repeat:
			for i in ids.size():
				var k = j*ids.size()+i
				var x = 3-floori(k/6.0) if team==0 else enemy_edge+floori(k/6.0)
				spawn(team,ids[i],Vector2(x+0.5,k%6+0.5+(1 if repeat==1 else 0)))

func available(point:Vector2,airborne:bool=false):
	if point.x<0.08 or point.x>arena_width-.08 or point.y<0.08 or point.y>5.92: return false
	var key=cell(point)
	var limit:float=db.rules.diameter*db.rules.diameter
	for off in OFFSETS:
		for other:Soldier in grid[key+off]:
			if other.airborne==airborne and other.pos.distance_squared_to(point)<limit: return false
	return true

func find_space(point:Vector2,center:Vector2,airborne:bool=false):
	if available(point,airborne): return point
	if available(center,airborne): return center
	for ring in range(1,51):
		var n=ring*7
		for j in n:
			var candidate=center+Vector2.RIGHT.rotated(TAU*j/n)*ring*0.16
			if available(candidate,airborne): return candidate
	return point

static func rank_style(u:Dictionary)->int:
	match u.route:
		"H1","H7","O6","E8","U1","N01","N09": return Style.LINE
		"H3","E5","U7","N05": return Style.PIKE
		"H2","E2": return Style.WING
	return Style.REAR if u.range>=2. else Style.FREE

func _coordinated(u:Dictionary,n:int,shape:int)->bool:
	return soft_ranks and rank_stage>=1 and n>1 and u.tier>0 and u.range<2. and shape in [Style.LINE,Style.PIKE]

# Relative to the deployment cell corner. With ground ranks off the preview
# keeps its original layout. With them on the preview and spawn agree.
func rank_offset(code:String,index:int,count:int,team:int)->Vector2:
	var u:Dictionary=db.units[code]
	if u.has("stature"):
		return Vector2(.5,.5)+Ranks.offset(index,count,team,db.rules.diameter,0.,u)
	if u.get("airborne",false):
		# Give wings room even with the optional ground formations off.
		return Vector2(.5,.5)+Ranks.offset(index,count,team,.36,0.)
	if not soft_ranks or rank_stage<1: return Vector2.INF
	return Vector2(.5,.5)+Ranks.offset(index,count,team,db.rules.diameter,Ranks.gap(u.route))

func spawn(team,code,center,group={}):
	var reinforcement = not alive.is_empty() and (tick>0 or group.get("late",false))
	if reinforcement: rebuild()
	var u = group.get("battle_unit",db.units[code])
	var n = group.hp.size() if group.has("hp") else int(u.count)
	if n<=0: return
	var first=soldiers.size()
	if db.combat_v2 and not waves: waves=Waves.new()
	var width = ceili(sqrt(n))
	var rows = ceili(float(n)/width)
	var formation=null
	if soft_ranks:
		formation=Formation.new()
		formation.shape=rank_style(u)
		if _coordinated(u,n,formation.shape) and group.get("kind")!="king" and not group.get("removed",false):
			formation.line=Ranks.Line.new(first,n,int(u.count),team,center,rank_stage,Ranks.columns(n) if waves else width)
		if not rank_plan and (formation.line or (rank_stage>=2 and u.range<2. and not u.get("airborne",false))):
			rank_plan=Ranks.new()
	for i in n:
		var s = pool.acquire()
		s.id = soldiers.size()
		s.team = team
		s.u = u
		s.route=Route.get(u.route,Route.NONE)
		s.reach=u.range
		s.max_hp=u.hp
		s.melee=u.range<2.0
		s.airborne=u.get("airborne",false)
		s.interval=u.interval
		s.power=u.atk
		prepare_seeking(s)
		s.mobility=u.speed
		if not waves and s.route==Route.E3: s.mobility*=1.25
		s.group = group
		s.hp = group.hp[i] if group.has("hp") else u.hp
		if s.airborne:
			s.pos=center+rank_offset(code,i,n,team)-Vector2(.5,.5)
		elif waves or (formation and rank_stage>=1):
			var ideal=Ranks.offset(i,n,team,db.rules.diameter,Ranks.gap(u.route),u)
			if formation and formation.line:
				formation.line.offsets.append(ideal)
				s.station=Ranks.Station.new(i)
			elif formation and s.melee and rank_stage>=2:
				s.station=Ranks.Station.new(-1)
			s.pos=center+ideal
		else:
			var cols = mini(width,n-floori(float(i)/width)*width)
			s.pos = center + Vector2(i%width-(cols-1)*0.5,floori(float(i)/width)-(rows-1)*0.5)*minf(0.19,0.86/width)
		if reinforcement:
			s.pos=find_space(s.pos,center,s.airborne)
			put_in_grid(s)
		s.anchor = s.pos
		if formation:
			s.formation=formation
			s.offset=s.pos-center
			s.file_y=s.pos.y
			if not s.airborne: s.gap=Ranks.gap(u.route)
			if waves and n==10: s.gap=.017
			elif waves and Ranks.columns(n)==4: s.gap=minf(s.gap,.032)
			elif waves and Ranks.columns(n)==3: s.gap=minf(s.gap,.052)
		s.facing = Vector2.RIGHT if team==0 else Vector2.LEFT
		soldiers.append(s)
		alive.append(s)
		teams[team].append(s)
		flight[team].enter(s)
		if group.get("kind")!="king": counts[team]+=1
	if waves: waves.register(self,first)
	if not settling: update_flight(team)

func update_flight(team:int):
	var f=flight[team]
	if f.flyers.is_empty(): return
	var was_high=f.protected_air
	f.advance(tick,tps)
	if was_high==f.protected_air: return
	# Drop locks immediately on takeoff. On landing all opposing melee
	# soldiers must reconsider, including H6 with a persistent target.
	for s:Soldier in teams[1-team]:
		if not s.melee: continue
		if f.protected_air and (s.target<0 or not soldiers[s.target].airborne): continue
		if s.bitten>=0: release_bite(s)
		if s.station and s.station.task==Ranks.Task.APPROACH:
			rank_plan.release(s,tick,&"altitude")
		s.target=-1
		s.moving=false

static func can_strike(a:Soldier,b:Soldier)->bool:
	return a.team!=b.team and b.hp>0 and (not a.melee or not b.high)

func put_in_grid(s:Soldier):
	var k=cell(s.pos)
	if grid[k].is_empty(): occupied.append(k)
	grid[k].append(s)

func cell(p:Vector2)->int:
	return (int(p.y/CELL)+2)*STRIDE+int(p.x/CELL)+2

func rebuild():
	for k in occupied: grid[k].clear()
	occupied.clear()
	for s:Soldier in alive: put_in_grid(s)

func separate():
	var diameter:float = db.rules.diameter
	var corner=Vector2(arena_width-.08,5.92)
	var cutoff:float = diameter*diameter
	for s:Soldier in alive:
		var at:Vector2=s.pos
		var id:int=s.id
		for bucket:Array[Soldier] in vicinity[cell(at)]:
			for t:Soldier in bucket:
				if id>=t.id or s.airborne!=t.airborne: continue
				var diff:Vector2 = at-t.pos
				var d:float = diff.length_squared()
				var spacing=diameter
				if soft_ranks and s.team==t.team: spacing+=s.gap+t.gap
				if d>=(spacing*spacing if soft_ranks else cutoff): continue
				d = sqrt(d)
				var push:Vector2 = diff*(0.51*(spacing-d)/d) if d>0.000001 else Vector2(0.08,0)
				# Committed leaders keep the announced origin or charge lane.
				if s.casting:
					if not t.casting: t.pos-=push*2.
				elif t.casting: at+=push*2.
				else:
					at+=push
					t.pos-=push
		s.pos = at.clamp(Vector2(0.08,0.08),corner)

func density(t:Soldier,ground_only:bool=false):
	if ground_only and flight[t.team].protected_air:
		# Never let an untouchable flyer change dragon aim or hyena isolation.
		var count=0
		for ally:Soldier in flight[t.team].ground:
			if ally!=t and ally.pos.distance_squared_to(t.pos)<=.360001: count+=1
		return count
	if t.flock==tick: return t.nearby
	t.nearby=0
	t.flock=tick
	var team=t.team
	if during_actions and teams[team].size()>=72:
		if not crowd_active[team]:
			if crowd_grids[team]==null: crowd_grids[team]=CrowdGrid.new()
			crowd_grids[team].build(teams[team])
			crowd_active[team]=true
		t.nearby=crowd_grids[team].count(t)
	else:
		var point=t.pos
		for ally:Soldier in teams[team]:
			if ally!=t and ally.pos.distance_squared_to(point)<=0.360001: t.nearby+=1
	return t.nearby

func adjacent(t:Soldier,radius:float,route="",exclude=-1):
	for ally:Soldier in teams[t.team]:
		if ally!=t and ally.id!=exclude and (route=="" or ally.u.route==route) and ally.pos.distance_squared_to(t.pos)<=radius*radius+0.000001: return true
	return false

# Preference modes are constant for a route. Precompute weights that depend
# only on the opposing template, leaving position and health decisions live.
enum Seek { NEAREST, FLANK, ROW, ROW_MELEE, WEIGHT, WOUNDED, HEALTHY, MARKED, DENSE, ISOLATED, FAR }
func prepare_seeking(s:Soldier):
	s.seek=Seek.NEAREST
	s.rank_radius=1.0 if s.melee else s.reach*s.reach
	match s.route:
		Route.H2,Route.E2,Route.E4,Route.N04: s.seek=Seek.FLANK
		Route.H1,Route.N01: s.seek=Seek.ROW
		Route.H7,Route.E8,Route.N05,Route.N09: s.seek=Seek.ROW_MELEE
		Route.U1,Route.U6:
			s.seek=Seek.WEIGHT
			s.rank_radius=INF
		Route.H3,Route.H4,Route.H5,Route.O4,Route.O6,Route.O7,Route.E5,Route.E6,Route.U4,Route.U7:
			s.seek=Seek.WEIGHT
		Route.U5,Route.E3:
			s.seek=Seek.WOUNDED
			s.rank_radius=2.25 if s.route==Route.U5 else 1.0
		Route.O8,Route.N02: s.seek=Seek.HEALTHY
		Route.N03,Route.N07,Route.N10: s.seek=Seek.WEIGHT
		Route.N06: s.seek=Seek.WOUNDED
		Route.O5: s.seek=Seek.MARKED
		Route.H8,Route.O1,Route.U2,Route.N08,Route.N11:
			s.seek=Seek.DENSE
			s.rank_radius=s.reach*s.reach
		Route.U8: s.seek=Seek.ISOLATED
		Route.E1: s.seek=Seek.FAR
	var weights=s.weights
	weights.resize(Route.size())
	weights[Route.H3]=1000.0 if s.route==Route.H2 or s.route==Route.E2 else 0.0
	weights[Route.H4]=(1+s.u.armor)*1000.0
	weights[Route.H5]=(100-s.u.armor)*1000.0
	weights[Route.O4]=(32-s.u.count)*1000.0
	weights[Route.O6]=s.power*1000.0
	weights[Route.O7]=s.u.speed*1000.0
	weights[Route.E5]=(5-s.interval)*1000.0
	weights[Route.E6]=1000.0 if s.route==Route.O1 or s.route==Route.U2 or s.route==Route.U8 else 0.0
	weights[Route.U1]=1000.0 if s.melee else 0.0
	weights[Route.U4]=weights[Route.H4]
	weights[Route.U6]=s.reach*1000.0
	weights[Route.U7]=s.u.count*1000.0
	weights[Route.N03]=weights[Route.O7]
	weights[Route.N07]=weights[Route.H4]
	weights[Route.N10]=weights[Route.O4] if s.u.tier>0 else 0.0

func release_bite(s:Soldier):
	if s.bitten<0: return
	var previous:Soldier=soldiers[s.bitten]
	previous.wolf-=1
	s.bitten=-1

func choose_air(s:Soldier,foes:Array[Soldier])->int:
	var best=-1
	var priority=-INF
	var nearest=INF
	var limit=(s.reach+.00001)*(s.reach+.00001)
	for t:Soldier in foes:
		if not can_strike(s,t): continue
		var d=s.pos.distance_squared_to(t.pos)
		# Out-of-range enemies tie at -1. Any in-range enemy wins over
		# them, even if it is not the preferred type.
		var rank=-1.
		if d<=limit:
			match s.route:
				Route.H9,Route.O9,Route.E9: rank=1. if t.airborne else 0.
				Route.HA: rank=t.u.armor
				Route.EA: rank=t.u.speed
				Route.U9: rank=(3. if t.airborne else 1.)-t.hp/t.max_hp
				Route.UA: rank=0. if t.melee else 1.
				_: rank=0.
		if rank>priority or (rank==priority and (d<nearest or (d==nearest and t.id<best))):
			priority=rank
			nearest=d
			best=t.id
	return best

func choose(s:Soldier):
	if s.airborne:
		s.target=choose_air(s,teams[1-s.team])
		return
	var route:int=s.route if s.bypass<=tick else Route.NONE
	var origin:Vector2=s.pos
	if s.target>=0 and can_strike(s,soldiers[s.target]):
		if route==Route.H6 or (route==Route.U3 and origin.distance_squared_to(soldiers[s.target].pos)<=s.reach*s.reach): return
	var best:float=INF
	var choice:int=-1
	var enemy=flight[1-s.team]
	var foes:Array[Soldier]=enemy.ground if s.melee and enemy.protected_air else teams[1-s.team]
	var limit:float=s.rank_radius
	match s.seek if s.bypass<=tick else Seek.NEAREST:
		Seek.FLANK:
			var above:int=0
			for t:Soldier in foes:
				if t.pos.y<origin.y: above+=1
				var score:float=origin.distance_squared_to(t.pos)
				if not t.melee: score-=1000.0
				if score<best:
					best=score
					choice=t.id
			if not s.flank: s.flank=-1 if above*2<foes.size() else 1
		Seek.ROW,Seek.ROW_MELEE:
			var melee_only:bool=s.seek==Seek.ROW_MELEE
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				if (not melee_only or t.melee) and absf(origin.y-t.pos.y)<=0.5: score-=1000.0
				if score<best:
					best=score
					choice=t.id
		Seek.WEIGHT:
			# Priority is lexicographic. A slight stat advantage must not be
			# cancelled by the distance to a lower priority target.
			var top:float=-INF
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				var rank:float=t.weights[route] if score<=limit else 0.0
				if rank>top or (rank==top and score<best):
					top=rank
					best=score
					choice=t.id
		Seek.WOUNDED,Seek.HEALTHY:
			var finish:bool=s.seek==Seek.WOUNDED
			var top:float=-INF
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				var rank:float=0.0
				if score<=limit: rank=2.0-t.hp/t.max_hp if finish else 1.0+t.hp/t.max_hp
				if rank>top or (rank==top and score<best):
					top=rank
					best=score
					choice=t.id
		Seek.MARKED:
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				if t.wolf>0 and (s.bitten!=t.id or t.wolf>1): score-=1000.0
				if score<best:
					best=score
					choice=t.id
		Seek.DENSE,Seek.ISOLATED:
			var packed:bool=s.seek==Seek.DENSE
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				if score<=limit:
					var nearby:int=density(t,s.melee)
					if packed: score-=(1+nearby)*1000.0
					elif nearby==0: score-=1000.0
				if score<best:
					best=score
					choice=t.id
		Seek.FAR:
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				if score<=limit: score-=(1.0+score)*1000.0
				if score<best:
					best=score
					choice=t.id
		_:
			for t:Soldier in foes:
				var score:float=origin.distance_squared_to(t.pos)
				if score<best:
					best=score
					choice=t.id
	# Intercept at the front of a formation. Do not divert free skirmishers,
	# overwrite an in-range lock, or bypass the existing stuck recovery.
	if s.formation and s.melee and tick>=s.bypass and choice>=0 and s.formation.shape!=Style.FREE:
		var toward:Vector2=soldiers[choice].pos-origin
		if toward.length_squared()>s.reach*s.reach:
			var direction=toward.normalized()
			var nearest=minf(.32,toward.length())
			for bucket in vicinity[cell(origin)]:
				for t:Soldier in bucket:
					if not can_strike(s,t): continue
					var offset=t.pos-origin
					if offset.dot(direction)<=0 or absf(offset.cross(direction))>.15: continue
					var guard=t.formation and t.formation.shape in [Style.LINE,Style.PIKE]
					if not guard and s.formation.shape==Style.WING: continue
					if offset.length_squared()<nearest*nearest:
						nearest=offset.length()
						choice=t.id
	# A soldier stuck behind the front can take an exposed local opponent.
	# Leave route locks above and all target-change bookkeeping intact.
	if s.station and choice>=0 and (tick-s.station.blocked_tick<=period or s.station.relief_target>=0):
		var preferred=choice
		choice=rank_plan.open_enemy(self,s,preferred)
		s.station.relief_target=choice if choice!=preferred else -1
	# Count target changes even if the intervening shot never lands.
	# A projectile already in flight retains its original sequence.
	if choice!=s.target and (s.route==Route.U3 or s.route==Route.N02 or s.route==Route.N10):
		s.aim+=1
	if s.bitten>=0 and choice!=s.bitten: release_bite(s)
	s.target=choice

func effective_speed(s:Soldier,dist:float)->float:
	if tick<s.stun_until or tick<s.root_until: return 0.
	var speed:float = s.mobility if dist>1 else s.u.speed
	if tick<s.frost_until: speed*=0.60
	elif tick<s.slowed_until: speed*=0.70
	elif tick<s.pollen_until: speed*=0.80
	if not waves and aura[s.team]=="EK" and s.u.tier>0: speed*=1.06
	return speed

func _wait_for_space(s:Soldier):
	s.station.held=true
	s.station.blocked_tick=tick
	s.moving=false
	s.lane=0

func steer(s:Soldier,b:Soldier,dist:float):
	var dir:Vector2 = s.facing
	var speed=effective_speed(s,dist)
	var limit=dist-s.reach
	var guided=waves and s.station and s.station.task==Ranks.Task.NONE and rank_plan.has_opening(self,s,b)
	# Choose one movement intent before local avoidance. Facing continues
	# to describe the actual target, independent of the walking direction.
	if guided:
		dir=s.pos.direction_to(s.station.opening_point)
		limit=minf(limit,s.pos.distance_to(s.station.opening_point))
	elif s.station and tick>=s.bypass:
		var line=s.formation.line
		var job=s.station
		if job.task!=Ranks.Task.NONE:
			var delta=job.point-s.pos
			if delta.length_squared()>.0000000001:
				dir=job.approach_dir if job.task==Ranks.Task.APPROACH else delta.normalized()
				limit=minf(limit,delta.length())
			else:
				rank_plan.release(s,tick,&"passed")
		elif line and line.live>1 and not s.group.get("removed",false) and job.released!=tick and job.retargeted!=tick and dir.x*line.forward>0.:
			var k=smoothstep(.08,.90,limit)*line.cohesion
			var ideal=line.center+line.offsets[job.seat]
			var y=lerpf(ideal.y,line.spawn_y+line.offsets[job.seat].y,.46)
			var correction=clampf((y-s.pos.y)*3.4,-.54,.54)
			var intent=Vector2(dir.x,dir.y*(1.-.66*k)+correction*k).normalized()
			if intent.dot(dir)>.5:
				dir=intent
				var ahead=(s.pos.x-ideal.x)*line.forward
				speed*=1.-clampf(1.7*ahead,0.,.33)*k
	var flow:float = 0.0
	var planned=s.station and s.station.task!=Ranks.Task.NONE
	var close_in=s.station and rank_stage>=2 and (limit<=Ranks.APPROACH_RANGE or guided or (waves and tick<s.bypass))
	for bucket:Array[Soldier] in vicinity[cell(s.pos)]:
		if planned or guided: break
		for t:Soldier in bucket:
			if s==t or b==t or s.airborne!=t.airborne: continue
			var delta:Vector2 = t.pos-s.pos
			# No free contact point. Leave space behind the fighting rank
			# instead of shoving it into the enemy or orbiting the same foe.
			if s.station and rank_stage>=2 and s.team==t.team:
				if close_in or (t.station and t.station.held):
					var margin:float=db.rules.diameter+s.gap+t.gap+.055
					if delta.length_squared()<margin*margin and delta.dot(dir)>.03 and absf(dir.cross(delta))<margin*.77:
						if not waves:
							_wait_for_space(s)
							return
						# Keep the front's marching pace. Only divert once a
						# stopped file actually blocks the next legal step.
						if not t.moving: close_in=true
						continue
				elif t.moving and dir.dot(t.facing)>.75:
					continue
			if delta.length_squared()>0.067 or delta.dot(dir)<0.03: continue
			var side:float = dir.cross(delta)
			if absf(side)<0.155:
				if s.lane==0: s.lane = -1 if side>0 else 1
				flow = s.lane*0.93
				break
		if flow!=0.0: break
	if flow==0: s.lane = 0
	# Peel off the flank as the ranks draw level. The old constant bias
	# could keep a wing running towards the rail even after passing its foe.
	var turn=1.
	if waves:
		var forward=(b.pos.x-s.pos.x)*(1. if s.team==0 else -1.)
		turn=0. if guided or planned else smoothstep(.38,2.2,forward)*smoothstep(.18,1.12,limit)
	if s.flank and s.bypass<=tick and dist>1 and b.u.range>=2:
		var side = s.flank
		if waves:
			turn*=smoothstep(.15,.68,s.pos.y if side<0 else 6.-s.pos.y)
		elif s.pos.y<0.32 or s.pos.y>5.68: side=0
		if side: dir=(dir+Vector2(0,side*.65*turn)).normalized()
	var origin=s.pos
	if s.formation and not s.formation.line and not planned and not guided and s.bypass<=tick:
		var f=s.formation
		if f.shape==Style.WING and dist>1.1 and s.hits==0:
			if f.wing==0:
				var above=0
				var side=flight[1-s.team]
				var foes=side.ground if side.protected_air else teams[1-s.team]
				for foe in foes:
					if foe.pos.y<s.pos.y: above+=1
				f.wing=-1 if above*2<foes.size() else 1
			var edge=.38 if f.wing<0 else 5.62
			dir=(s.facing+Vector2(0,clampf(edge-s.pos.y,-.85,.85)*turn)).normalized()
		elif f.shape in [Style.LINE,Style.PIKE,Style.REAR] and f.count>1:
			# Hold the original files while approaching. Once engaged, release
			# the spring so gaps can be filled and isolated foes can be pursued.
			var strength=smoothstep(.08,.90,dist-s.reach)
			var center=f.total/f.count
			var desired=lerpf(center.y+s.offset.y,s.file_y,.46)
			var correction=clampf((desired-s.pos.y)*3.4,-.54,.54)
			var intent=Vector2(dir.x,dir.y*(1.-.66*strength)+correction*strength).normalized()
			if intent.dot(s.facing)>.5: dir=intent
			var ahead=(s.pos.x-center.x-s.offset.x)*(1 if s.team==0 else -1)
			speed*=1.-clampf(ahead*1.7,0,.33)*strength
			flow*=1.-strength*(.67 if f.shape==Style.PIKE else .5)
	var stride=minf(limit,speed*dt)
	var next=s.pos+dir.rotated(flow)*stride
	if waves and not planned and not guided:
		# Slide along a wall rather than walking into the clamp each frame.
		if next.y<.08 or next.y>5.92 or next.x<.08 or next.x>arena_width-.08 or (next-s.pos).dot(s.facing)<stride*.14:
			next=s.pos+s.facing*stride
	if (planned or close_in) and not rank_plan.step_clear(self,s,next,not planned):
		if waves and s.station:
			# A detour may need a full lateral step even when only a
			# few millimetres remain along the attack axis.
			next=rank_plan.sidestep(self,s,speed*dt)
			s.moving=next!=origin
			if not s.moving: _wait_for_space(s)
		else:
			_wait_for_space(s)
			return
	s.pos=next
	if during_actions and crowd_active[s.team]: crowd_grids[s.team].moved(s,origin)

func effective_armor(s:Soldier)->float:
	var loss=18. if tick<s.shred_until else (8. if tick<s.cracked_until else 0.)
	return maxf(0.,s.u.armor-loss)

func damage(a:Soldier,b:Soldier,mult=1.0,dist=0.0,primary=true):
	if a.melee and b.high: return 0
	mult*=a.u.damage
	if not tuning.is_empty(): mult*=tuning.get(a.u.id[0],1.0)
	if waves: return maxi(1,roundi(a.power*100.*mult/(100.+effective_armor(b))))
	var armor = b.u.armor
	if aura[b.team]=="HK" and b.u.tier>0: armor+=4
	if tick<b.shred_until: armor=maxf(0.,armor-18.)
	if a.u.tier>0 and ((aura[a.team]=="OK" and a.u.range<2) or (aura[a.team]=="UK" and a.u.range>=2)): mult*=1.06
	if primary and a.airborne:
		match a.route:
			Route.H9:
				if b.airborne: mult*=1.25
			Route.HA:
				if b.u.armor>=20: mult*=1.35
			Route.O9:
				if a.main_hits>0 and a.main_hits%3==0: mult*=1.5
			Route.E9:
				if a.main_hits<=4: mult*=1.25
			Route.U9:
				if b.hp<=b.max_hp*.4: mult*=1.35
			Route.UA:
				if not b.melee: mult*=1.2
	match a.u.route:
		"H2":
			if a.hits==1: mult*=2.2
		"H3":
			if b.u.route in ["H2","E2"]: mult*=1.6
		"H4": armor*=0.5
		"H5":
			if b.u.armor<=12: mult*=1.25
		"H6":
			if a.hits%3==0: mult*=1.6
		"O3":
			if a.hp<=a.u.hp*0.4: mult*=1.35
		"O4":
			if b.u.count<=6 and b.u.tier>0: mult*=1.35
		"O5":
			for t in teams[a.team]:
				if t!=a and t.u.route=="O5" and t.pos.distance_squared_to(b.pos)<=0.160001:
					mult*=1.25
					break
		"O7":
			if b.u.speed>=0.8: mult*=1.35
		"O8":
			if b.hp>=b.u.hp*0.75: mult*=1.45
		"E1":
			if dist>=3: mult*=1.25
		"E2":
			if b.u.range>=2: mult*=1.35
		"E4":
			if b.hp<=b.u.hp*0.3: mult*=1.55
		"E6":
			if b.u.route in ["O1","U2","U8"]: mult*=1.5
		"E7":
			if dist<=1: mult*=1.25
		"U3":
			if a.streak>=3: mult*=1.2
		"U4":
			if b.u.armor>=25: mult*=1.4
		"U5":
			if b.hp<b.u.hp*0.5: mult*=1.3
		"U7":
			if b.u.count>=10: mult*=1.25
		"U8":
			if density(b)==0: mult*=1.3
		"N02":
			if a.streak==1: mult*=1.35
		"N03":
			if a.hits<=3: mult*=1.15
		"N04":
			if density(b,true)<=1: mult*=1.3
		"N06":
			if b.hp<=b.max_hp*0.4: mult*=1.35
		"N07":
			if a.hits%2==0: armor=0
		"N10":
			mult*=1.0+0.08*clampi(a.streak-1,0,4)
		"OK":
			if a.rage>0: mult*=1.6
		"UK":
			if a.hits%3==0 and b.hp<=b.u.hp*0.4: mult*=1.8
	match b.u.route:
		"H1":
			if a.u.range>=2: mult*=0.7
		"H7":
			if adjacent(b,0.5): mult*=0.85
		"O6":
			if a.u.interval>=1.8: mult*=0.7
		"E5":
			if a.u.interval<=1.3: mult*=0.7
		"E8":
			if b.hp<=b.u.hp*0.35: mult*=0.75
		"U1":
			if a.u.range<2: mult*=0.85
		"U6":
			if dist>=2: mult*=0.6
		"N01":
			if b.hp>=b.max_hp*0.7: mult*=0.75
		"N05":
			if a.u.speed>=0.8: mult*=0.7
		"N07":
			if b.moving and not a.melee: mult*=0.75
		"N09":
			return maxi(1,roundi(maxf(1.0,a.u.atk-5)*100.0/(100+armor)*mult))
	return maxi(1,roundi(a.u.atk*100.0/(100+armor)*mult))

func hit(a,b,dist,mult,primary=false):
	if not can_strike(a,b): return
	b.pending+=damage(a,b,mult,dist,primary)
	if not waves and primary and a.route==Route.EA: b.pollen_until=tick+roundi(1.5*tps)
	if on_contact.is_valid():
		on_contact.call(tick,a.id,a.hits,a.u.route,a.pos,a.facing,b.id,b.pos,primary)
	if not a.group.is_empty(): a.group.fought=true
	if not b.group.is_empty(): b.group.fought=true

func impact(a,b,dist,aim:int=-1):
	if not can_strike(a,b): return
	if magic.automatic and magic.contact_tick<0: magic.contact_tick=tick
	a.hits+=1
	if aim<0: aim=a.aim
	a.streak = a.streak+1 if a.previous==b.id and a.last_hit_aim==aim else 1
	a.last_hit_aim=aim
	a.previous = b.id
	hit(a,b,dist,1,true)
	if waves: return
	if a.rage>0:
		a.rage-=1
		if a.rage==0: a.rage=-1
	if a.route==Route.O5 and a.bitten!=b.id:
		release_bite(a)
		a.bitten=b.id
		b.wolf+=1
	if a.route==Route.N03 and a.hits<=3: b.slowed_until=tick+roundi(1.2*tps)
	if a.route==Route.OA:
		var nearest:Soldier
		var best_distance=INF
		for t:Soldier in teams[b.team]:
			if t==b or t.airborne!=b.airborne or not can_strike(a,t): continue
			var gap=t.pos.distance_squared_to(b.pos)
			if gap>.550001*.550001: continue
			if gap<best_distance or (gap==best_distance and t.id<nearest.id):
				nearest=t
				best_distance=gap
		if nearest: hit(a,nearest,a.pos.distance_to(nearest.pos),.35)
	if a.route==Route.N11 and a.hits%3==0:
		# The primary target was already hit. Only enemies in the forward sector burn.
		var victims=[]
		for t:Soldier in teams[b.team]:
			if t==b or not can_strike(a,t): continue
			var delta:Vector2=t.pos-a.pos
			if delta.length_squared()<=2.400001*2.400001 and a.facing.dot(delta.normalized())>=cos(deg_to_rad(35.0))-0.000001:
				victims.append(t)
		victims.sort_custom(func(x,y): return a.pos.distance_squared_to(x.pos)<a.pos.distance_squared_to(y.pos))
		for i in mini(5,victims.size()):
			hit(a,victims[i],a.pos.distance_to(victims[i].pos),0.45)
	var splash=db.rules.splash.get(a.u.route)
	if not splash or a.hits%int(splash[0])!=0: return
	var targets=[]
	var queen=a.u.route=="EK"
	var center=a.pos if queen else b.pos
	# Positions are single-precision. A nominal gap of 0.4 can read 0.400000095.
	var radius:float=splash[1]+0.000001
	for t:Soldier in teams[b.team]:
		if t!=b and can_strike(a,t) and t.pos.distance_squared_to(center)<=radius*radius: targets.append(t)
	if queen: targets.sort_custom(func(x,y): return x.hp/x.u.hp<y.hp/y.u.hp)
	else: targets.sort_custom(func(x,y): return x.pos.distance_squared_to(center)<y.pos.distance_squared_to(center))
	for i in mini(int(splash[2]),targets.size()):
		var t=targets[i]
		hit(a,t,a.pos.distance_to(t.pos),splash[3])

func act(s:Soldier):
	if tick<5 and alive.size()>200 and s.id%5>=tick: return
	if s.station: s.station.held=false
	if s.casting: return
	if s.cooldown>0: s.cooldown-=dt
	if s.target<0 or not can_strike(s,soldiers[s.target]) or (tick+s.id)%period==0:
		var before=s.target
		choose(s)
		if s.station and before!=s.target:
			s.station.retargeted=tick
			if s.station.task==Ranks.Task.APPROACH: rank_plan.release(s,tick,&"retarget")
	if waves and s.station and s.melee and not s.airborne:
		var contact=rank_plan.contact(self,s)
		if contact>=0:
			s.station.opening=-1
			s.station.side_until=-1
			s.station.blocked_tick=-100
		elif tick-s.station.blocked_tick<=period and s.station.task==Ranks.Task.NONE and tick>=s.root_until and tick>=s.stun_until:
			contact=rank_plan.find_opening(self,s)
		if contact>=0 and s.target!=contact:
			if s.route==Route.U3 or s.route==Route.N02 or s.route==Route.N10: s.aim+=1
			s.target=contact
			s.station.retargeted=tick
			rank_plan.release(s,tick,&"contact")
	if s.target<0:
		s.moving=false
		return
	var b:Soldier = soldiers[s.target]
	var delta:Vector2 = b.pos-s.pos
	var dist:float = delta.length()
	if dist>0: s.facing = delta/dist
	s.moving = dist>s.reach+0.00001
	if s.melee and not s.moving and magic.automatic and magic.contact_tick<0:
		magic.contact_tick=tick
	if s.station and s.station.task!=Ranks.Task.NONE:
		if not s.moving: rank_plan.release(s,tick,&"engaged")
		elif s.station.task==Ranks.Task.APPROACH and s.station.target_pos.distance_to(b.pos)>.120001:
			rank_plan.release(s,tick,&"target_moved")
	if s.moving:
		if tick<s.stun_until or tick<s.root_until:
			s.moving=false
		else: steer(s,b,dist)
	elif s.cooldown==-1.0:
		s.cooldown = s.interval
	elif s.cooldown<=0.00001:
		# Reload still runs under control. On release at most one shot is due.
		if tick<s.stun_until or (not s.melee and tick<s.silence_until): return
		s.cooldown = s.interval
		s.attack = tick
		if s.melee:
			impact(s,b,dist)
		else:
			var p = missiles.acquire()
			p.a = s.id
			p.b = b.id
			p.aim = s.aim
			p.start = s.pos
			p.fired = tick
			p.dist = dist
			p.due = tick+maxi(1,ceili(dist/db.rules.projectile_speed/dt))
			shots.append(p)

# Measure distance left to an attack, not metres covered along the edge.
# Re-picking another far target must not restart the one-second window.
func _recover_pursuit(s:Soldier):
	if s.casting or s.target<0 or tick<s.stun_until or tick<s.root_until or not can_strike(s,soldiers[s.target]):
		s.pursuit_tick=-1
		return
	var gap=s.pos.distance_to(soldiers[s.target].pos)-s.reach
	if gap<=Ranks.EPS:
		s.pursuit_tick=-1
		return
	if s.pursuit_tick<0 or gap<s.pursuit_gap-.062:
		s.pursuit_tick=tick
		s.pursuit_gap=gap
	elif tick-s.pursuit_tick>=tps:
		s.pursuit_tick=-1
		s.bypass=tick+tps
		s.lane=0
		if s.station:
			rank_plan.release(s,tick,&"bypass")
			s.station.opening=-1
			s.station.side_until=-1
			s.station.blocked_tick=tick
			s.station.scan_after=tick
		s.target=-1

func step():
	if winner>=0: return
	casualties=false
	if magic.ai[0] or magic.ai[1]: magic.think(self)
	tick+=1
	if magic.automatic: magic.trigger(self)
	if site.spell!="": site.prepare_spell(self)
	if waves: waves.prepare(self)
	during_actions=true
	crowd_active.fill(false)
	for i in range(shots.size()-1,-1,-1):
		var p = shots[i]
		if p.due<=tick:
			impact(soldiers[p.a],soldiers[p.b],p.dist,p.aim)
			shots.remove_at(i)
			missiles.release(p)
	rebuild()
	if soft_ranks:
		for s:Soldier in alive:
			var f=s.formation
			if not f: continue
			if f.stamp!=tick:
				f.stamp=tick
				f.count=0
				f.total=Vector2.ZERO
			f.total+=s.pos
			f.count+=1
		if rank_plan: rank_plan.plan(self)
	for s:Soldier in alive:
		if waves: _recover_pursuit(s)
		elif not s.casting and (tick+s.id)%tps==0:
			var waiting=s.station and s.station.held and s.station.task==Ranks.Task.NONE
			if (s.moving or waiting) and s.pos.distance_squared_to(s.anchor)<0.01:
				# A waiting reserve may need a different enemy, but must still
				# be eligible for a newly vacant position on the next tick.
				s.bypass = tick+(1 if waiting else tps)
				if s.station: rank_plan.release(s,tick,&"bypass")
				if s.bitten>=0: release_bite(s)
				s.target = -1
			s.anchor = s.pos
		act(s)
	during_actions=false
	separate()
	# A melee reach, a landed shot or a connecting army skill qualifies.
	# Aiming, launching a projectile and independent wall support do not.
	if magic.automatic:
		if magic.contact_tick<0 and waves and not waves.pending.is_empty(): magic.contact_tick=tick
		if magic.contact_tick==tick: magic.first_contact(self)
	site.advance(self)
	if waves: waves.resolve(self)
	_settle()

func _settle():
	if not magic.pending.is_empty(): magic.resolve(self)
	for i in range(alive.size()-1,-1,-1):
		var s:Soldier = alive[i]
		if s.pending==0: continue
		var before=s.hp
		s.hp = maxi(0,s.hp-s.pending)
		if magic.automatic and s.hp<before and s.u.tier>0 and s.group.get("kind")!="king" and magic.wounded[s.team]<0:
			magic.wounded[s.team]=tick+1
		if not waves and s.u.route=="OK" and s.rage==0 and s.hp>0 and s.hp<=s.u.hp/2: s.rage=3
		s.pending = 0
		s.last_hit = tick
		if s.hp==0:
			if s.bitten>=0: release_bite(s)
			casualties=true
			s.death = tick
			if s.station: rank_plan.dead.append(s.id)
			if not s.group.is_empty(): s.group.live-=1
			if s.group.get("kind")!="king": counts[s.team]-=1
			teams[s.team].erase(s)
			flight[s.team].lost(s)
			alive.remove_at(i)
	if rank_plan and casualties: rank_plan.after_losses(self)
	# Board.evaluate may deploy several reserves. Settle both sides' cover
	# once the last replacement is on the field, before checking victory.
	settling=true
	evaluate()
	settling=false
	if waves: waves.retire(self)
	if winner>=0 and magic.automatic:
		magic.wounded=[-1,-1]
		for s in soldiers: s.clear_spells()

func evaluate():
	for team in 2: update_flight(team)
	if counts[0]==0 or counts[1]==0:
		winner = 2 if counts[0]==counts[1] else int(counts[0]==0)
		if not magic.events.is_empty():
			for s in soldiers: s.clear_spells()


