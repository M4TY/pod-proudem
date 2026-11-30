class_name Relay
extends Element
## DIN relays driven by push-buttons. The coil (high resistance) is energised while its voltage is
## at least COIL_ON_VOLTAGE.
## IMPULSE (impulzní relé): terminals A1, A2 (coil), 1, 2 (contact); every rising edge of the coil
## toggles the contact.
## TIMER (schodišťový automat): terminals L_in, out (contact), 3 (trigger), N_in (coil reference); a
## pulse closes the contact for STAIR_TIME seconds, a new pulse (or a held button) restarts the time.

enum Kind { IMPULSE, TIMER }

const STAIR_TIME: float = 120.0  # s
const COIL_R: float = 10000.0  # ohm
const COIL_ON_VOLTAGE: float = 150.0  # V

var kind: Kind
var on: bool = false
var remaining: float = 0.0  # s, TIMER only
var coil_was: bool = false


func _init(id_: String, kind_: Kind) -> void:
	id = id_
	kind = kind_


func coil_in() -> String:
	return id + (".A1" if kind == Kind.IMPULSE else ".3")


func coil_ref() -> String:
	return id + (".A2" if kind == Kind.IMPULSE else ".N_in")


func contact_in() -> String:
	return id + (".1" if kind == Kind.IMPULSE else ".L_in")


func contact_out() -> String:
	return id + (".2" if kind == Kind.IMPULSE else ".out")


func terminals() -> Array[String]:
	return [coil_in(), coil_ref(), contact_in(), contact_out()]


func branches() -> Array[Branch]:
	var out: Array[Branch] = [Branch.make(coil_in(), coil_ref(), COIL_R, id + ":coil")]
	if on:
		out.append(Branch.make(contact_in(), contact_out(), SimConstants.CONTACT_R, id + ":c"))
	return out


func on_solved(sol: Solution) -> void:
	var v: float = absf(sol.voltage_between(coil_in(), coil_ref()))
	var energised: bool = not is_nan(v) and v >= COIL_ON_VOLTAGE
	var was_on: bool = on
	if energised and not coil_was and kind == Kind.IMPULSE:
		on = not on
	if energised and kind == Kind.TIMER:
		on = true
		remaining = STAIR_TIME
	coil_was = energised
	if on != was_on:
		version += 1


func advance(dt: float) -> void:
	if kind != Kind.TIMER or not on:
		return
	remaining -= dt
	if remaining <= 0.0:
		remaining = 0.0
		on = false
		version += 1


## Manual switch-over from the front of the module (used by tests and the inspector).
func toggle() -> void:
	on = not on
	remaining = STAIR_TIME if on else 0.0
	version += 1
