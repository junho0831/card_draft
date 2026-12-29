extends RefCounted
## A device-local attempt marker survives the game's profile reset.

signal flow_started(task)

static func claim_attempt(path: String, fresh_win: bool) -> bool:
	if not fresh_win or FileAccess.file_exists(path):
		return false
	var marker := FileAccess.open(path, FileAccess.WRITE)
	if marker == null:
		return false
	marker.store_8(1)
	marker.close()
	return true

func request_after_win(tree: SceneTree, marker_path: String, at_win_screen: Callable) -> void:
	if not OS.has_feature("android") or FileAccess.file_exists(marker_path):
		return
	var runtime = Engine.get_singleton("AndroidRuntime")
	var java = Engine.get_singleton("JavaClassWrapper")
	if runtime == null or java == null:
		return
	var activity = runtime.getActivity()
	var factory = java.wrap("com.google.android.play.core.review.ReviewManagerFactory")
	if activity == null or factory == null:
		return
	var manager = factory.create(activity)
	if java.get_exception() != null or manager == null or not claim_attempt(marker_path, true):
		return
	var request = manager.requestReviewFlow()
	if java.get_exception() != null or request == null:
		return
	# Play can be unavailable offline. Keep the request within the victory moment.
	var deadline := Time.get_ticks_msec() + 2000
	while not request.isComplete() and Time.get_ticks_msec() < deadline and at_win_screen.call():
		await tree.create_timer(0.1).timeout
	if not at_win_screen.call() or not request.isComplete() or not request.isSuccessful():
		return
	var info = request.getResult()
	if java.get_exception() != null or info == null:
		return
	var launch := func():
		var task = null
		if activity.hasWindowFocus() and not activity.isFinishing():
			task = manager.launchReviewFlow(activity, info)
			if java.get_exception() != null:
				task = null
		flow_started.emit.call_deferred(task)
	activity.runOnUiThread(runtime.createRunnableFromGodotCallable(launch))
	if java.get_exception() != null:
		return
	var flow = await flow_started
	while flow != null and not flow.isComplete():
		await tree.create_timer(0.1).timeout
