extends Screen
## A collected creature with its ambient idle loop.

const LevelCompleteScreen := preload("res://scripts/screens/level_complete.gd")

var creature_id := ""
var stage: CreatureStage


func build() -> void:
	creature_id = str(params.get("creature_id", ""))
	var cr := Game.campaign.creature(creature_id)
	content.add_child(Ui.top_bar("", "", Game.back))
	stage = CreatureStage.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(stage)
	stage.show_creature(creature_id, Game.reduce_motion())
	stage.start_idle()
	var title := Ui.label(cr.name_key, "TitleLabel")
	title.name = "CreatureName"
	content.add_child(title)
	var w := Game.campaign.world(str(cr.get("world", "")))
	content.add_child(Ui.label(tr("WORLD_N_NAME") % [int(w.get("number", 0)), tr(str(w.get("name_key", "")))], "CaptionLabel"))
	content.add_child(Ui.label(cr.name_key + "_LORE"))
	content.add_child(Ui.spacer(Palette.SPACE * 2))
	# Right after a fresh awakening, Continue leads on to the next puzzle: the
	# natural transition and one of the two interstitial slots (D-63). The
	# top-bar arrow and the Android Back key never show an ad.
	var fresh := bool(params.get("from_awakening", false))
	if fresh:
		content.add_child(Ui.button("CONTINUE", _on_continue, true, "ContinueButton"))
	content.add_child(Ui.button("OPEN_BESTIARY", func(): Game.go("bestiary"), not fresh, "OpenBestiary"))
	var replay := Ui.link("REPLAY_AWAKENING", func(): Game.go("awakening", {"creature_id": creature_id, "replay": true}), "ReplayAwakening")
	replay.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(replay)


## The next puzzle in campaign order if it is open, else back to the list.
func _on_continue() -> void:
	Game.ads.maybe_show_interstitial(InterstitialPolicy.CONTEXT_AFTER_DRAGON)
	var lvl := _level_of_creature()
	var nxt: String = LevelCompleteScreen.next_level_after(lvl) if lvl != "" else ""
	if nxt != "":
		Game.go("puzzle", {"level_id": nxt}, true)
	else:
		Game.leave()


func _level_of_creature() -> String:
	var levels: Array = Game.campaign.creature(creature_id).get("levels", [])
	return str(levels.back()) if not levels.is_empty() else ""


func on_leave() -> void:
	if stage != null:
		stage.clear()
