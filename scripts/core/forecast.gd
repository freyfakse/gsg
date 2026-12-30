class_name Forecast
extends RefCounted
## Judges a battle before it is fought, by trying it out a number of times in
## the background with the AI on both sides. Call stop() when done with it.

const TRIALS := 10
## A siege with several cohorts takes seconds, so it gets fewer.
const SIEGE_TRIALS := 6
## Trials it takes before a verdict means anything.
const SHOWN_FROM := 3
## Share of trials won from which the odds are called so.
const VERDICTS := [[0.9, "Excellent"], [0.7, "Good"], [0.45, "Even"], [0.2, "Poor"], [0.0, "Desperate"]]

var trials: Array[AutoBattle] = []


## `make` takes the number of a trial and gives an AutoBattle ready to play.
static func create(make: Callable, count := TRIALS) -> Forecast:
	var f := Forecast.new()
	for i in count:
		f.trials.append(make.call(i))
	for t in f.trials:
		t.start()
	return f


func stop() -> void:
	for t in trials:
		t._cancelled = true
	for t in trials:
		t.wait()


func done() -> int:
	return trials.filter(func(t): return t.finished).size()


func wins() -> int:
	return trials.filter(func(t): return t.finished and t.is_won()).size()


func is_done() -> bool:
	return done() == trials.size()


func chance() -> float:
	return float(wins()) / maxi(1, done())


func text() -> String:
	if done() < SHOWN_FROM:
		return "Weighing the odds…"
	for v in VERDICTS:
		if chance() >= v[0]:
			return "%s: %d of %d trial battles won%s" % [v[1], wins(), done(), "" if is_done() else "…"]
	return ""
