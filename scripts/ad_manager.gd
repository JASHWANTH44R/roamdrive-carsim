extends Node
## Autoload: AdManager (Stage 6 placeholder hook)
##
## Safe no-SDK placeholder for rewarded ads. In development / offline builds it
## grants the reward after a short simulated delay (or toggle `simulate_ads` off).
## To integrate AdMob later:
##   1. Install the Godot AdMob Android plugin in res://addons/admob/.
##   2. Replace `_show_real_rewarded_ad()` below with your plugin's call and
##      invoke `_complete_reward(amount)` inside the plugin's on_user_earned_reward
##      callback.

signal ad_started
signal ad_reward_earned(amount: int)
signal ad_failed(reason: String)

@export var ads_enabled := true
@export var simulate_ads := true
@export var cooldown_seconds := 15.0

var _last_ad_time := -999.0
var _busy := false


func can_show_rewarded_ad() -> bool:
	if not ads_enabled or _busy:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	return (now - _last_ad_time) >= cooldown_seconds


func get_cooldown_remaining() -> int:
	var now := Time.get_ticks_msec() / 1000.0
	return maxi(0, int(ceil(cooldown_seconds - (now - _last_ad_time))))


func request_rewarded_coins(amount: int = 250) -> void:
	if not ads_enabled:
		ad_failed.emit("Ads disabled")
		return
	if _busy:
		return
	if not can_show_rewarded_ad():
		ad_failed.emit("Wait %ds" % get_cooldown_remaining())
		return

	_busy = true
	ad_started.emit()

	if simulate_ads:
		await get_tree().create_timer(0.6).timeout
		_complete_reward(amount)
	else:
		_show_real_rewarded_ad(amount)


func _show_real_rewarded_ad(_amount: int) -> void:
	# Hook for real AdMob/Unity Ads SDK callback.
	_busy = false
	ad_failed.emit("No ad SDK configured")


func _complete_reward(amount: int) -> void:
	_last_ad_time = Time.get_ticks_msec() / 1000.0
	_busy = false
	SaveManager.add_coins(amount)
	ad_reward_earned.emit(amount)
