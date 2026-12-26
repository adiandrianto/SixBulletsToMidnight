class_name TutorialLesson
extends RefCounted
## One tutorial prompt in a Campaign fight. Lessons run in order: a lesson
## shows once `show_when` is true, then stays up until Continue is pressed
## (`needs_continue`) or until `done_when` is true.

## Saved to the profile once seen, so a retried chapter skips it.
var id: StringName
var text: String
## Returns the Control the arrow points at, or null.
var focus: Callable
var show_when: Callable
## Optional: true drops the lesson without showing it (for example the fight
## moved past its moment).
var skip_when: Callable
## Optional for lessons without Continue; without it they close when the next
## lesson shows or the fight ends.
var done_when: Callable
## Waits for Continue and locks the fight's controls meanwhile. Only used
## during preparation, so it never pauses an animation.
var needs_continue := false
## Situational lessons may pass a pending lesson whose condition is unavailable.
var independent := false
## Optional: runs when the lesson shows (sets up a staged spin, for example).
var on_show: Callable


static func make(lesson_id: StringName, message: String, when: Callable, wait := false) -> TutorialLesson:
	var lesson := TutorialLesson.new()
	lesson.id = lesson_id
	lesson.text = message
	lesson.show_when = when
	lesson.needs_continue = wait
	return lesson


func pointing(target: Callable) -> TutorialLesson:
	focus = target
	return self


func until(condition: Callable) -> TutorialLesson:
	done_when = condition
	return self


func unless(condition: Callable) -> TutorialLesson:
	skip_when = condition
	return self


func then(action: Callable) -> TutorialLesson:
	on_show = action
	return self


func when_available() -> TutorialLesson:
	independent = true
	return self
