extends GutTest
## Unit tests for the buffered gameplay event bus.

const Events = preload("res://scripts/core/gameplay_events.gd")


func test_emit() -> void:
	var bus: GameplayEvents = Events.new()
	var first: Dictionary = bus.emit("hit", {"damage": 2})
	assert_eq(first["type"], "hit")
	assert_eq(first["payload"], {"damage": 2})
	assert_eq(first["seq"], 0)
	var second: Dictionary = bus.emit("miss")
	assert_eq(second["type"], "miss")
	assert_eq(second["payload"], {})
	assert_eq(second["seq"], 1)
	assert_eq(bus.count(), 2)
	var third: Dictionary = bus.emit("hit", {})
	assert_eq(third["seq"], 2)
	assert_eq(bus.count(), 3)


func test_drain() -> void:
	var bus: GameplayEvents = Events.new()
	assert_eq(bus.drain(), [])
	bus.emit("first", {"n": 1})
	bus.emit("second")
	var drained: Array[Dictionary] = bus.drain()
	assert_eq(drained.size(), 2)
	assert_eq(drained[0]["type"], "first")
	assert_eq(drained[0]["seq"], 0)
	assert_eq(drained[1]["type"], "second")
	assert_eq(drained[1]["seq"], 1)
	assert_eq(bus.count(), 0)
	assert_true(bus.peek().is_empty())
	assert_eq(bus.emit("third")["seq"], 2)
	assert_eq(bus.drain()[0]["type"], "third")
	assert_eq(bus.drain(), [])


func test_peek() -> void:
	var bus: GameplayEvents = Events.new()
	assert_eq(bus.peek(), {})
	bus.emit("first", {"v": 1})
	assert_eq(bus.peek()["type"], "first")
	assert_eq(bus.peek()["seq"], 0)
	assert_eq(bus.count(), 1)
	bus.emit("second")
	assert_eq(bus.peek()["type"], "first")
	assert_eq(bus.count(), 2)
	bus.drain()
	assert_eq(bus.peek(), {})


func test_clear() -> void:
	var bus: GameplayEvents = Events.new()
	bus.emit("a")
	bus.emit("b")
	bus.clear()
	assert_eq(bus.count(), 0)
	assert_true(bus.peek().is_empty())
	assert_eq(bus.drain(), [])
	var next: Dictionary = bus.emit("c")
	assert_eq(next["seq"], 2)
	assert_eq(bus.count(), 1)
	bus.clear()
	bus.clear()
	assert_eq(bus.emit("d")["seq"], 3)


func test_count() -> void:
	var bus: GameplayEvents = Events.new()
	assert_eq(bus.count(), 0)
	for i in range(4):
		bus.emit("e%d" % i)
		assert_eq(bus.count(), i + 1)
	bus.drain()
	assert_eq(bus.count(), 0)
	bus.emit("x")
	bus.clear()
	assert_eq(bus.count(), 0)


func test_types() -> void:
	var bus: GameplayEvents = Events.new()
	var empty: Array[String] = []
	assert_eq(bus.types(), empty)
	bus.emit("alpha")
	bus.emit("beta", {"n": 1})
	bus.emit("alpha")
	var expected: Array[String] = ["alpha", "beta", "alpha"]
	assert_eq(bus.types(), expected)
	bus.drain()
	assert_eq(bus.types(), empty)
	bus.emit("gamma")
	var one: Array[String] = ["gamma"]
	assert_eq(bus.types(), one)
