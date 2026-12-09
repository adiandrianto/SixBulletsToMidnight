extends Label

func display(state: ObjectiveProgress) -> void:
	tooltip_text = state.objective.description
	state.changed.connect(refresh.bind(state))
	refresh(state)

func refresh(state: ObjectiveProgress) -> void:
	var detail := "%d / %d" % [state.progress, state.objective.target]
	if state.status != ObjectiveProgress.Status.ACTIVE:
		detail = ObjectiveProgress.Status.keys()[state.status].capitalize()
	elif state.objective.target == 0:
		detail = "On track"
	text = state.objective.title + "\n" + detail
