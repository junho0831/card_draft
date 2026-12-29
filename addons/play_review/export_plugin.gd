@tool
extends EditorPlugin

var play_review_export := PlayReviewExport.new()

func _enter_tree() -> void:
	add_export_plugin(play_review_export)

func _exit_tree() -> void:
	remove_export_plugin(play_review_export)

class PlayReviewExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "PlayReview"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.google.android.play:review:2.0.2"])
