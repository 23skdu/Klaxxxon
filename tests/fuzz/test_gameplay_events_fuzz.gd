extends GutTest
## Deterministic fuzz coverage for GameplayEvents (test_gameplay_events_fuzz).

const Events = preload("res://scripts/core/gameplay_events.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")


func test_random_emit_drain_fuzz() -> void:
	var rng: SeededRng = Rng.new(2001)
	var bus: GameplayEvents = Events.new()
	var seen: Dictionary = {}
	var expected_seq: int = 0
	for i in range(250):
		var action: int = rng.next_int(0, 3)
		if action == 0:
			bus.clear()
			assert_eq(bus.count(), 0, "case %d clear" % i)
		elif action == 1:
			var drained: Array[Dictionary] = bus.drain()
			var seqs: Array[int] = []
			for event in drained:
				seqs.append(int(event["seq"]))
			var ordered: Array[int] = seqs.duplicate()
			ordered.sort()
			assert_eq(seqs, ordered, "case %d drain order" % i)
			for k in range(1, seqs.size()):
				assert_true(seqs[k] > seqs[k - 1], "case %d strictly increasing seq" % i)
			assert_eq(bus.count(), 0, "case %d drained buffer" % i)
		else:
			for k in range(rng.next_int(1, 4)):
				var event: Dictionary = bus.emit("e%d" % rng.next_int(0, 4), {"case": i})
				var seq: int = int(event["seq"])
				assert_eq(seq, expected_seq, "case %d seq" % i)
				assert_false(seen.has(seq), "case %d repeated seq %d" % [i, seq])
				seen[seq] = true
				expected_seq += 1


func test_random_mixed_operations_fuzz() -> void:
	var rng: SeededRng = Rng.new(2002)
	var bus: GameplayEvents = Events.new()
	var model: Array[Dictionary] = []
	var seen: Dictionary = {}
	var expected_seq: int = 0
	var empty_types: Array[String] = []
	for i in range(250):
		var action: int = rng.next_int(0, 5)
		match action:
			0, 1:
				var event_type: String = "e%d" % rng.next_int(0, 5)
				var payload: Dictionary = {"case": i, "flag": rng.next_int(0, 1) == 1}
				var emitted: Dictionary = bus.emit(event_type, payload)
				assert_eq(emitted["type"], event_type, "case %d type" % i)
				assert_eq(emitted["payload"], payload, "case %d payload" % i)
				assert_eq(int(emitted["seq"]), expected_seq, "case %d seq" % i)
				assert_false(seen.has(int(emitted["seq"])), "case %d repeated seq" % i)
				seen[int(emitted["seq"])] = true
				expected_seq += 1
				model.append(emitted)
			2:
				var expected_peek: Dictionary = {} if model.is_empty() else model[0]
				assert_eq(bus.peek(), expected_peek, "case %d peek" % i)
			3:
				var expected_types: Array[String] = []
				for item in model:
					expected_types.append(item["type"] as String)
				assert_eq(bus.types(), expected_types, "case %d types" % i)
			4:
				var drained: Array[Dictionary] = bus.drain()
				assert_eq(drained, model, "case %d drain" % i)
				assert_eq(bus.drain(), [], "case %d empty drain" % i)
				model.clear()
				assert_eq(bus.peek(), {}, "case %d empty peek" % i)
				assert_eq(bus.types(), empty_types, "case %d empty types" % i)
			5:
				bus.clear()
				model.clear()
				assert_eq(bus.count(), 0, "case %d cleared" % i)
				var after_clear: Dictionary = bus.emit("after_clear")
				assert_eq(int(after_clear["seq"]), expected_seq, "case %d seq after clear" % i)
				seen[int(after_clear["seq"])] = true
				expected_seq += 1
				model.append(after_clear)
		assert_eq(bus.count(), model.size(), "case %d count" % i)
