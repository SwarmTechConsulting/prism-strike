class_name TelemetryLogger
extends Logger
## Catches engine and script errors for Telemetry. Godot may call this from any
## thread, so it only queues; Telemetry drains the queue on the main thread.
## It must never print or push errors itself, or it would call itself again.

const MAX_QUEUED := 50

var _mutex := Mutex.new()
var _queue: Array = []


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var frames := []
	for bt in script_backtraces:
		for i in bt.get_frame_count():
			frames.append({"function": bt.get_frame_function(i), "file": bt.get_frame_file(i), "line": bt.get_frame_line(i)})
	var type := "ScriptError" if error_type == ERROR_TYPE_SCRIPT else ("ShaderError" if error_type == ERROR_TYPE_SHADER else "EngineError")
	_mutex.lock()
	if _queue.size() < MAX_QUEUED:
		_queue.append({"function": function, "file": file, "line": line, "code": code, "rationale": rationale, "type": type, "frames": frames})
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


func drain() -> Array:
	_mutex.lock()
	var out := _queue
	_queue = []
	_mutex.unlock()
	return out
