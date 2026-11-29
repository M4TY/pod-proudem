class_name SimConstants
extends RefCounted
## All simulation tuning constants live here.

const NOMINAL_VOLTAGE: float = 230.0  # V, nominal mains voltage
const SOURCE_R_L: float = 0.2  # ohm, source internal resistance on the line (L) conductor
const SOURCE_R_PEN: float = 0.2  # ohm, source internal resistance on the PEN conductor
const COPPER_RHO: float = 0.0178  # ohm*mm^2/m, resistivity of copper
const CONTACT_R: float = 0.001  # ohm, resistance of one closed contact/terminal
const MIN_R: float = 0.0001  # ohm, lower bound for any resistance (avoids division by zero)
const GMIN: float = 1e-9  # S, tiny conductance to ground keeping the matrix non-singular
const IZ_TABLE: Dictionary = {1.5: 19.5, 2.5: 27.0, 4.0: 36.0, 6.0: 46.0}  # cross-section mm^2 -> max continuous current A
const BREAKER_MAGNETIC_MULT: float = 5.0  # x In, instantaneous (magnetic) trip threshold multiple, curve B
const BREAKER_MAGNETIC_MULT_C: float = 10.0  # x In, magnetic trip threshold multiple, curve C
const BREAKER_MAGNETIC_BY_CURVE: Dictionary = {"B": BREAKER_MAGNETIC_MULT, "C": BREAKER_MAGNETIC_MULT_C}  # curve letter -> multiple
const BREAKER_THERMAL_K0: float = 1.13  # x In, current multiple below which thermal element never trips
const BREAKER_THERMAL_H: float = 300.0  # thermal accumulator scale of the breaker (dimensionless heat units)
const CABLE_THERMAL_H: float = 600.0  # thermal accumulator scale of the cable (dimensionless heat units)
const BODY_R: float = 1000.0  # ohm, human body resistance
const SHOCK_MIN_CURRENT: float = 0.005  # A, body current at which a shock is perceptible
const SHOCK_SEVERE_CURRENT: float = 0.030  # A, body current considered dangerous
const MAX_SUBSTEP: float = 1.0  # s, maximum simulation sub-step duration
const EARTH: String = "EARTH"  # node name of the earth/ground reference
const LIVE_VOLTAGE: float = 50.0  # V, cable core voltage vs earth at or above which a cable counts as live
const WARM_HEAT_RATIO: float = 0.3  # cable heat_ratio at or above which it is shown as warm
const WARM_CURRENT_RATIO: float = 0.8  # x Iz, cable current above which it is shown as warm
const LIGHT_LIT_CURRENT: float = 0.05  # A, light current above which it shines (also: appliance counts as running)
const DEVICE_HIT_RADIUS: float = 0.25  # m, plan-view hit radius of a device
const CABLE_HIT_RADIUS: float = 0.15  # m, plan-view hit distance from a cable polyline
const DEVICE_MIN_SPACING: float = 0.15  # m, a new device closer than this to an existing one is refused
const EVENT_LOG_SIZE: int = 50  # number of recent sim events kept by the editor
const LOCAL_EARTH: String = "LOCAL_EARTH"  # node name of the house floor / house earth potential
const EARTH_ELECTRODE_R: float = 5.0  # ohm, house earth electrode (PE bar to LOCAL_EARTH)
const GROUND_R: float = 10.0  # ohm, LOCAL_EARTH to transformer earth
const TESTER_THRESHOLD: float = 50.0  # V, voltage tester lights up
const OHM_TEST_VOLTAGE: float = 1.0  # V, auxiliary source of the ohmmeter
const OHM_OPEN: float = 1.0e6  # ohm, above this resistance reads as open
const CLAMP_NET_CURRENT: float = 0.05  # A, whole-cable clamp: net current below this means the current returns in the same cable
const DEAD_VOLTAGE: float = 1.0  # V, below this a point is dead for the ohmmeter
const BREAKER_OVERLOAD_HEAT_RATIO: float = 0.5  # breaker heat_ratio above which diagnostics report it overloaded
const DIAG_FULL_VOLTAGE: float = 200.0  # V, L-N voltage at or above which diagnostics call a load fully supplied
const DIAG_SERIES_MIN_VOLTAGE: float = 20.0  # V, L-N voltage above which (and below DIAG_FULL_VOLTAGE) a load may be in series
const ENERGY_PRICE: float = 6.0  # Kč per kWh on the electricity meter
