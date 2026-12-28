extends SceneTree
func _initialize():
	var w=preload("../core/campaign.gd").new()
	assert(w.configure("original"))
	w.start(-1)
	var turns=0
	var battles=0
	var f=FileAccess.open("res://.logs/war.csv",FileAccess.WRITE)
	var trace=FileAccess.open("res://.logs/sieges.csv",FileAccess.WRITE)
	trace.store_csv_line(["round","attacker","defender","city","won","survivors"])
	f.store_csv_line(["round","human","orc","undead","elf","battles"])
	while w.ended<0 and w.cycle<=100:
		if w.parties[w.turn].out:
			w.next()
			continue
		var invite=w.invitation()
		if invite>=0: w.pact(invite)
		var points_before=w.parties[w.turn].ap
		if w.ai_action():
			battles+=1
			var attack=w.attack
			if not w.resolve_ai():
				print("battle timeout ",w.cycle," ",w.turn," ",w.b.counts)
				quit(1)
				return
			trace.store_csv_line([str(w.cycle),str(w.turn),str(attack.defender),str(attack.city),str(w.b.winner==0),str(w.b.counts[0]+w.b.counts[1])])
			trace.flush()
		if w.can_continue() and w.parties[w.turn].ap<points_before: continue
		turns+=1
		var cycle=w.cycle
		w.next()
		if cycle!=w.cycle or w.ended>=0:
			var row=[str(cycle)]
			for i in 4: row.append(str(w.lands(i).size()))
			row.append(str(battles))
			f.store_csv_line(row)
			f.flush()
			print(row)
	print("war result ",w.ended," turns ",turns," battles ",battles)
	f.close()
	quit()


