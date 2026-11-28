class_name EventText
extends RefCounted
## Plain-text (no BBCode) Czech explanation of a simulation event for the player.
## The UI colours the text by level().

enum Level { INFO, TRIP, DANGER }


## inst may be null (test bench) -> raw element ids are used.
## siblings = all events from the same step (lets SHOCK mention an RCD that saved the player).
static func describe(e: SimEvent, inst: Installation, siblings: Array[SimEvent] = []) -> String:
	match e.type:
		SimEvent.Type.BREAKER_MAGNETIC_TRIP:
			return _tr("%s vypadl okamžitě při %.0f A. Magnetická spoušť jističe B reaguje na proud nad 5× jmenovitý — typicky zkrat.") \
				% [_name(e.element_id, inst, "Jistič"), e.value]
		SimEvent.Type.BREAKER_THERMAL_TRIP:
			return _tr("%s vypadl přetížením v čase %s při %s A. Tepelná spoušť hlídá dlouhodobý proud nad 1,13× jmenovitý; čím větší přetížení, tím dřív vypadne.") \
				% [_name(e.element_id, inst, "Jistič"), format_time(e.time), _num1(e.value)]
		SimEvent.Type.RCD_TRIP:
			return _tr("%s vybavil: unikající proud %.0f mA (limit 30 mA). Část proudu se nevrací nulákem, ale teče jinudy — přes PE nebo přes člověka.") \
				% [_name(e.element_id, inst, "Chránič"), e.value * 1000.0]
		SimEvent.Type.SHOCK:
			var where: String = _name(e.element_id, inst, "")
			var text: String
			if e.severe:
				text = _tr("RÁNA! Dotyk – %s: tělem prošlo %.0f mA. Nad 30 mA hrozí zástava srdce. Před prací vypni jistič a ověř beznapětí zkoušečkou.") \
					% [where, e.value * 1000.0]
			else:
				text = _tr("Kopla tě elektřina (%s): %.0f mA tělem. Nepříjemné, ale pod hranicí 30 mA.") % [where, e.value * 1000.0]
			for s: SimEvent in siblings:
				if s.type == SimEvent.Type.RCD_TRIP:
					return text + " " + _tr("Chránič tě zachránil — vypnul do 30 ms.")
			return text
		SimEvent.Type.CABLE_OVERLOAD:
			return _tr("%s je přetížený: %s A nad jeho dovolený proud. Hřeje se.") % [_name(e.element_id, inst, "Kabel"), _num1(e.value)]
		SimEvent.Type.CABLE_DAMAGED:
			return _tr("%s se přehřál a poškodil izolaci. V reálu hrozí požár — jistič měl být menší nebo kabel silnější.") \
				% _name(e.element_id, inst, "Kabel")
	return _tr("Událost %s") % str(e.type)


## How alarming the event is (the UI picks the colour).
static func level(e: SimEvent) -> Level:
	match e.type:
		SimEvent.Type.BREAKER_MAGNETIC_TRIP, SimEvent.Type.BREAKER_THERMAL_TRIP, SimEvent.Type.RCD_TRIP:
			return Level.TRIP
		SimEvent.Type.CABLE_DAMAGED:
			return Level.DANGER
		SimEvent.Type.SHOCK:
			return Level.DANGER if e.severe else Level.INFO
	return Level.INFO


## Simulated time as m:ss.
static func format_time(t: float) -> String:
	var s: int = int(t)
	return "%d:%02d" % [s / 60, s % 60]


## Human name of a sim element; without an installation the raw id, prefixed by `kind` if given.
static func _name(id: String, inst: Installation, kind: String) -> String:
	if inst == null:
		return id if kind.is_empty() else "%s %s" % [_tr(kind), id]
	var n: String = CircuitBuilder.display_name(inst, id)
	if n == id and id.contains("/"):
		var dev: String = id.get_slice("/", 0)
		var dev_name: String = _tr("Rozvodnice") if dev == Installation.PANEL_ID else CircuitBuilder.display_name(inst, dev)
		return "%s (%s)" % [dev_name, id.substr(dev.length() + 1)]
	return n


## One decimal with a Czech decimal comma.
static func _num1(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)
