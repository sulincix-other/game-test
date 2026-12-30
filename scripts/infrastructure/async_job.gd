class_name AsyncJob
extends RefCounted
## Pure-compute background job with a main-thread polling API.
##
## A job runs one [Callable] on a worker [Thread] (native platforms) or on the
## calling thread as a deferred main-thread fallback (Web single-threaded /
## forced test mode). Worker callables must be pure: no SceneTree, Node3D,
## RenderingServer, PhysicsServer, Input or autoload access and no mutation of
## authoritative world state. The caller owns deterministic main-thread commit
## of the returned value.
##
## Lifecycle: start() -> poll() until true (or wait()) -> get_result().
## Threads are always joined by wait()/cancel() or on object destruction so no
## orphan worker outlives its owner. Threads are started without touching the
## scene tree, so main-thread frames continue rendering the loading overlay
## while the job runs.

signal completed(result: Variant)

enum State { IDLE, RUNNING, COMPLETED, CANCELLED }

static var _force_main_thread: bool = false

var _label: String = ""
var _callable: Callable = Callable()
var _thread: Thread = null
var _state: int = State.IDLE
var _result: Variant = null
var _used_thread: bool = false
var _fallback_pending: bool = false
var _started_usec: int = 0
var _finished_usec: int = 0


## True when this build can run worker threads for jobs. Single-threaded Web
## exports fall back to the deferred main-thread path.
static func threads_supported() -> bool:
	if _force_main_thread:
		return false
	return OS.has_feature("threads") and not OS.has_feature("web")


## Test hook: force the deferred main-thread fallback to exercise Web behavior.
static func set_force_main_thread_for_tests(enabled: bool) -> void:
	_force_main_thread = enabled


## Starts [param callable] as a background job. Returns false for an invalid
## callable or while this job is still running. On threaded platforms the
## callable begins immediately on a worker thread; fallback mode defers it to
## the first [method poll] so callers can await a frame first.
func start(callable: Callable = Callable(), label: String = "") -> bool:
	if _state == State.RUNNING or not callable.is_valid():
		return false
	_label = label
	_callable = callable
	_result = null
	_used_thread = false
	_fallback_pending = false
	_started_usec = Time.get_ticks_usec()
	_finished_usec = 0
	if threads_supported():
		var worker := Thread.new()
		var error: Error = worker.start(callable)
		if error == OK:
			_thread = worker
			_used_thread = true
			_state = State.RUNNING
			return true
		worker = null
	_fallback_pending = true
	_state = State.RUNNING
	return true


## Polls job completion without blocking. Returns true once the job is done
## (completed or cancelled); on the main-thread fallback this call executes the
## pending callable. Callers should await a frame before polling on the first
## iteration so the loading UI paints at least once in fallback mode.
func poll() -> bool:
	if _state == State.IDLE:
		return true
	if _state != State.RUNNING:
		return true
	if _used_thread:
		if _thread != null and _thread.is_alive():
			return false
		var raw: Variant = null
		if _thread != null:
			raw = _thread.wait_to_finish()
			_thread = null
		_complete(raw)
		return true
	if _fallback_pending:
		_fallback_pending = false
		var fallback_result: Variant = _callable.call()
		_complete(fallback_result)
		return true
	_complete(null)
	return true


## Blocks until the job finishes and returns its result. Safe to call on an
## already completed or cancelled job.
func wait() -> Variant:
	if _state == State.RUNNING:
		if _used_thread and _thread != null:
			_result = _thread.wait_to_finish()
			_thread = null
			_complete(_result)
		elif _fallback_pending:
			poll()
	return _result


## Joins any running worker thread and discards the result. Cancellation cannot
## interrupt already-executing pure code; it waits for the worker to finish.
func cancel() -> void:
	if _state != State.RUNNING:
		return
	if _used_thread and _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_fallback_pending = false
	_result = null
	_state = State.CANCELLED
	_finished_usec = Time.get_ticks_usec()


func is_running() -> bool:
	return _state == State.RUNNING


func is_done() -> bool:
	return _state == State.COMPLETED or _state == State.CANCELLED


func get_state() -> int:
	return _state


func get_result() -> Variant:
	return _result


func used_thread() -> bool:
	return _used_thread


func get_label() -> String:
	return _label


## Wall-clock elapsed time in milliseconds (live while running, final once done).
func get_elapsed_ms() -> float:
	if _started_usec <= 0:
		return 0.0
	var end_usec: int = _finished_usec if _finished_usec > 0 else Time.get_ticks_usec()
	return float(end_usec - _started_usec) / 1000.0


func _complete(value: Variant) -> void:
	_result = value
	_state = State.COMPLETED
	_finished_usec = Time.get_ticks_usec()
	completed.emit(value)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread != null:
		# Defensive teardown if an owner is freed while a pure job is running.
		_thread.wait_to_finish()
		_thread = null
