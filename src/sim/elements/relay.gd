class_name Relay
extends Element
## DIN relays driven by push-buttons. The coil (high resistance) is energised while its voltage is
## at least COIL_ON_VOLTAGE.
## IMPULSE (impulzní relé): terminals A1, A2 (coil), 1, 2 (contact); every rising edge of the coil
## toggles the contact.
## TIMER (schodišťový automat): terminals L_in, out (contact), 3 (trigger), N_in (coil reference); a
## pulse closes the contact for STAIR_TIME seconds, a new pulse (or a held button) restarts the time.
## CONTACTOR (stykač): terminals A1, A2 (coil), 1, 2 (contact); the contact follows the coil.
## HDO (přijímač HDO): terminals L_in, out (contact), N_in; powered from L_in–N_in, the contact is
## closed while powered and the tariff signal is low (`low_tariff`).

enum Kind { IMPULSE, TIMER, CONTACTOR, HDO }

const STAIR_TIME: float = 120.0  # s
const COIL_R: float = 10000.0  # ohm
const COIL_ON_VOLTAGE: float = 150.0  # V

var kind: Kind
var on: bool = false
var remaining: float = 0.0  # s, TIMER only
var coil_was: bool = false
var low_tariff: bool = false  # HDO only: the ripple-control signal


func _init(id_: String, kind_: Kind) -> void:
	id = id_
	kind = kind_


func coil_in() -> String:
	match kind:
		Kind.TIMER:
			return id + ".3"
		Kind.HDO:
			return id + ".L_in"
	return id + ".A1"


func coil_ref() -> String:
	return id + (".N_in" if kind in [Kind.TIMER, Kind.HDO] else ".A2")


func contact_in() -> String:
	return id + (".L_in" if kind in [Kind.TIMER, Kind.HDO] else ".1")


func contact_out() -> String:
	return id + (".out" if kind in [Kind.TIMER, Kind.HDO] else ".2")


func terminals() -> Array[String]:
	var out: Array[String] = [coil_in(), coil_ref(), contact_out()]
	if contact_in() != coil_in():
		out.append(contact_in())
	return out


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
	if kind == Kind.CONTACTOR:
		on = energised
	elif kind == Kind.HDO:
		on = energised and low_tariff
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


## Manual switch-over from the front of the module: impulse relay and timer switch the contact, the
## HDO receiver switches its tariff signal, a contactor only follows its coil.
func toggle() -> void:
	if kind == Kind.CONTACTOR:
		return
	if kind == Kind.HDO:
		low_tariff = not low_tariff
		version += 1
		return
	on = not on
	remaining = STAIR_TIME if on else 0.0
	version += 1
