extends Control


@onready var health_bar: HealthBar = $ColorRect/MC/HealthBar
@onready var score_label: Label = $ColorRect/MC/ScoreLabel
@onready var sound: AudioStreamPlayer2D = $Sound


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	
		# FORCE player health bar to start at 100
	if health_bar:
		health_bar.max_value = 100
		health_bar.value = 100
		health_bar.start_health = 100
		health_bar.max_health = 100
		health_bar.set_color()
		print("Player HUD - Forced HealthBar to 100/100")
		
	SignalManager.on_player_hit.connect(on_player_hit)
	SignalManager.on_player_health_bonus.connect(on_player_health_bonus)
	SignalManager.on_score_updated.connect(on_score_updated)


func on_player_hit(v: int) -> void:
	health_bar.take_damage(v)


func on_player_health_bonus(v: int) -> void:
	health_bar.incr_value(v)
	SoundManager.play_power_up_sound(PowerUp.PowerUpType.HEALTH, sound)


func on_score_updated(v: int) -> void:
	score_label.text = "%06d" % v


func _on_health_bar_died() -> void:
	SignalManager.on_player_died.emit()
