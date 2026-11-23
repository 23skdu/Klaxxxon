class_name GameplayEvents
extends RefCounted
## Buffered gameplay events with monotonically increasing sequence numbers.
##
## Producers emit typed payloads; consumers drain or peek at the buffer without
## depending on the scene tree, which keeps event flow headless and testable.

var _events: Array[Dictionary] = []
var _next_seq: int = 0


func emit(event_type: String, payload: Dictionary = {}) -> Dictionary:
	## Append an event and return the stored dictionary, including its seq.
	var event: Dictionary = {"type": event_type, "payload": payload, "seq": _next_seq}
	_events.append(event)
	_next_seq += 1
	return event


func drain() -> Array[Dictionary]:
	## Copy every buffered event out, then leave the buffer empty.
	var result: Array[Dictionary] = []
	for event in _events:
		result.append(event)
	_events.clear()
	return result


func peek() -> Dictionary:
	## Inspect the oldest buffered event without removing it.
	if _events.is_empty():
		return {}
	return _events[0]


func clear() -> void:
	## Discard buffered events; the seq counter keeps advancing.
	_events.clear()


func count() -> int:
	return _events.size()


func types() -> Array[String]:
	## Buffered event types in insertion order.
	var result: Array[String] = []
	for event in _events:
		result.append(event["type"] as String)
	return result
