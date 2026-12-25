extends RefCounted

var factory
var free_list = []
var created = 0

func _init(type, capacity=0):
	factory = type
	for i in capacity:
		free_list.append(factory.new())
	created = capacity

func acquire():
	if free_list.is_empty():
		created += 1
		return factory.new()
	return free_list.pop_back()

func release(item):
	item.clear()
	free_list.append(item)
