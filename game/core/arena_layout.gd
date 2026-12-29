extends RefCounted

# Keep the eight addressable deployment slots per row in saves. Open ground
# only exists in world space and never owns a troop, hand card or group ID.
const FILES=4
const GAP=3
const WIDTH=2*FILES+GAP
const ROWS=6
const CAPACITY=FILES*ROWS
const ENEMY=FILES+GAP

static func column(slot:int,wide:bool)->int:
	if slot>=48: return -1
	var col=slot%8
	return col+GAP if wide and col>=FILES else col

static func origin(slot:int,wide:bool)->Vector2:
	return Vector2(column(slot,wide),slot-48 if slot>=48 else slot>>3)

static func pick(x:int,z:int,wide:bool)->int:
	if z<0 or z>=ROWS: return -1
	if wide:
		if x<0 or x>=WIDTH or (x>=FILES and x<ENEMY): return -1
		return z*8+(x-GAP if x>=ENEMY else x)
	if x < -1 or x>=8: return -1
	return 48+z if x<0 else z*8+x
