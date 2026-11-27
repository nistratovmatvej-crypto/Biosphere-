extends Node
## Central simulation clock. Visual animation remains independent from ecological ticks.

signal hour_advanced(day: int, hour: int)
signal clock_changed(day: int, hour: int, season: String)

const HOURS_PER_DAY := 24
const DAYS_PER_SEASON := 30
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]

var day: int = 1
var hour: int = 8
var paused: bool = true
var speed_multiplier: float = 1.0

var _elapsed := 0.0
var _seconds_per_game_hour := 3.0


func _process(delta: float) -> void:
	if paused:
		return

	_elapsed += delta * speed_multiplier
	while _elapsed >= _seconds_per_game_hour:
		_elapsed -= _seconds_per_game_hour
		_advance_hour()


func set_speed(multiplier: float) -> void:
	speed_multiplier = clampf(multiplier, 0.25, 16.0)
	clock_changed.emit(day, hour, get_season())


func set_paused(value: bool) -> void:
	paused = value
	clock_changed.emit(day, hour, get_season())


func toggle_pause() -> void:
	set_paused(not paused)


func _advance_hour() -> void:
	hour += 1
	if hour >= HOURS_PER_DAY:
		hour = 0
		day += 1
	hour_advanced.emit(day, hour)
	clock_changed.emit(day, hour, get_season())


func get_season() -> String:
	var season_index := int((day - 1) / DAYS_PER_SEASON) % SEASONS.size()
	return SEASONS[season_index]


func get_formatted_time() -> String:
	return "%02d:%02d" % [hour, 0]


func get_formatted_date() -> String:
	return "Day %d · %s" % [day, get_season()]
