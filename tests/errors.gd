extends Logger
## Godot ends with exit code 0 even if a script broke on the way. With this listener a test run notices.

var seen: int = 0 ## Other threads may write here as well. A lost count does not matter, one is enough.


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
	if type != ERROR_TYPE_WARNING:
		seen += 1
