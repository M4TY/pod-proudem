# Jádro simulace — plán implementace

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Headless GDScript simulace jednofázové domácí instalace: výpočet obvodu, vypínače, jističe B, chránič, kabely, zásah proudem a běh času.

**Architecture:** Obvod je seznam prvků, které odkazují na svorky (stringy). Spojení svorek (WAGO, lišty) slučuje svorky přes union-find do elektrických uzlů. Každý prvek vrací své aktuální větve (odpory) a zdroje napětí; `MnaSolver` z nich sestaví soustavu uzlových napětí a vyřeší ji Gaussovou eliminací. `Simulator` řídí čas, tepelné modely, vybavování ochran a vrací události. Žádné Node ani scény; vše jsou `RefCounted` třídy, aby šly testovat bez editoru a aby na nich nezávisel pohled.

**Tech Stack:** Godot 4.7.2, GDScript, vlastní minimální test runner (bez pluginů).

**Spec:** `docs/superpowers/specs/2026-11-28-elektro-game-design.md`

## Global Constraints

- Godot binárka: `/Applications/Godot.app/Contents/MacOS/Godot` (4.7.2.stable).
- Všechen kód simulace v `src/sim/`, testy v `tests/sim/`. Žádné závislosti na `Node`, `SceneTree` ani UI.
- Statické typy v GDScriptu všude (`var x: float`, návratové typy u funkcí).
- Jednotky SI: volty, ampéry, ohmy, sekundy, metry; průřez v mm², výkon ve W.
- Jmenovité napětí 230 V, jedna fáze. API zdrojů nesmí předpokládat, že zdroj je jen jeden (3 fáze později).
- Všechny ladicí konstanty jen v `src/sim/sim_constants.gd`.
- Identifikátory a kód anglicky, komentáře česky smí být. Texty pro hráče sem nepatří (budou v plánu 5); události nesou jen kódy.

### Konstanty (`SimConstants`)

| Název | Hodnota | Význam |
|---|---|---|
| `NOMINAL_VOLTAGE` | 230.0 | V |
| `SOURCE_R_L` | 0.2 | Ω, impedance sítě ve fázi |
| `SOURCE_R_PEN` | 0.2 | Ω, impedance sítě v PEN |
| `COPPER_RHO` | 0.0178 | Ω·mm²/m |
| `CONTACT_R` | 0.001 | Ω, sepnutý kontakt / svorka přístroje |
| `MIN_R` | 0.0001 | Ω, spodní mez každé větve |
| `GMIN` | 1e-9 | S, svod každého uzlu k zemi (proti singulární matici) |
| `IZ_TABLE` | {1.5: 19.5, 2.5: 27.0, 4.0: 36.0, 6.0: 46.0} | A, dovolený proud Cu/PVC, způsob C |
| `BREAKER_MAGNETIC_MULT` | 5.0 | jistič B vybaví okamžitě při I ≥ 5·In |
| `BREAKER_THERMAL_K0` | 1.13 | pod 1,13·In jistič nikdy tepelně nevybaví |
| `BREAKER_THERMAL_H` | 300.0 | tepelná kapacita jističe |
| `CABLE_THERMAL_H` | 600.0 | tepelná kapacita kabelu |
| `BODY_R` | 1000.0 | Ω, tělo člověka svorka→zem |
| `SHOCK_MIN_CURRENT` | 0.005 | A, od této hodnoty je to rána |
| `SHOCK_SEVERE_CURRENT` | 0.030 | A, od této hodnoty je rána nebezpečná |
| `MAX_SUBSTEP` | 1.0 | s, nejdelší krok integrace |
| `EARTH` | "EARTH" | referenční svorka (zem, 0 V) |

Tepelný model (jistič i kabel), kde `k = I / I_ref` (`I_ref` = In u jističe, Iz u kabelu) a `k0` = 1,13 u jističe, 1,0 u kabelu:

```
heat = max(0, heat + (k*k - k0*k0) * dt)
vybavení/poškození když heat >= H
```

Z toho plyne doba vybavení jističe `t = H / (k² − k0²)`: 1,45·In → 363 s, 2·In → 110 s, 2,55·In → 57 s.

## Review Focus

1. **Vypnutý vypínač nechá kus obvodu plavat.** Uzly bez spojení se zemí musí dostat konečné napětí (0 V nebo napětí fáze přes zátěž), nikdy NaN. Test: `test_floating_island_is_finite` (Task 3).
2. **Kabel nulové délky nebo zkrat bez odporu.** Větev s R = 0 se ořízne na `MIN_R`; žádné INF. Test: `test_zero_resistance_branch_is_clamped` (Task 3).
3. **Zkrat přímo na zdroji bez jističe.** Proud je konečný (omezený impedancí sítě ≈ 575 A), žádné NaN. Test: `test_dead_short_without_protection_is_finite` (Task 4).
4. **Velký krok při zrychlení 100×.** Jistič musí vypadnout ve správném simulovaném čase ± `MAX_SUBSTEP`, i když jeden `step()` trvá 10 s. Test: `test_large_step_trips_at_correct_time` (Task 8).
5. **Zapnutí jističe, když porucha trvá.** Jistič/chránič vypadne znovu hned v dalším kroku. Test: `test_reclose_onto_fault_trips_again` (Task 8).

---

### Task 1: Kostra projektu a test runner

**Files:**
- Create: `tests/test_case.gd`, `tests/run_tests.gd`, `tests/run.sh`, `tests/sim/test_smoke.gd`
- Modify: `.gitignore` (beze změny obsahu, jen ověřit `.godot/`)

**Interfaces:**
- Produces: `class_name TestCase extends RefCounted` s metodami `assert_true(cond: bool, msg: String = "")`, `assert_eq(actual, expected, msg: String = "")`, `assert_near(actual: float, expected: float, tol: float, msg: String = "")`, vlastností `failures: Array[String]`. Každý test je soubor `tests/sim/test_*.gd` s `extends TestCase` a metodami `test_*()`.
- Produces: příkaz `bash tests/run.sh` — exit 0 když vše projde, 1 jinak.

- [ ] **Step 1:** `git init` v `/Users/maty/elektro-game`, první commit stávajících souborů (`chore: initial godot project`).
- [ ] **Step 2: Napiš `tests/sim/test_smoke.gd`**

```gdscript
extends TestCase
func test_runner_works() -> void:
    assert_eq(1 + 1, 2)
    assert_near(0.1 + 0.2, 0.3, 1e-9)
```

- [ ] **Step 3: Implementuj `TestCase` a `tests/run_tests.gd`** (`extends SceneTree`, v `_init()` projde `res://tests/sim/` přes `DirAccess`, pro každý `test_*.gd` vytvoří instanci, zavolá každou metodu začínající `test_` (z `get_method_list()`), po každé metodě vypíše `PASS`/`FAIL soubor::metoda` + zprávy z `failures` a vyprázdní je; na konci vypíše součet a `quit(0 nebo 1)`).
- [ ] **Step 4: `tests/run.sh`**

```bash
#!/bin/bash
set -e
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://tests/run_tests.gd
```

`--import` obnoví cache `class_name` tříd; bez něj runner nové třídy nenajde.

- [ ] **Step 5:** `bash tests/run.sh` → `PASS tests/sim/test_smoke.gd::test_runner_works`, exit 0. Dočasně změň `2` na `3`, ověř `FAIL` a exit 1, vrať zpět.
- [ ] **Step 6:** Commit `test: add headless test runner`.

---

### Task 2: Lineární řešič

**Files:**
- Create: `src/sim/linear_solver.gd`, `src/sim/sim_constants.gd`
- Test: `tests/sim/test_linear_solver.gd`

**Interfaces:**
- Produces: `class_name LinearSolver` se `static func solve(a: Array[PackedFloat64Array], b: PackedFloat64Array) -> PackedFloat64Array` — vrací x pro A·x = b; prázdné pole, když je matice singulární (pivot < 1e-15).
- Produces: `class_name SimConstants` se všemi konstantami z tabulky výše jako `const`.

- [ ] **Step 1: Testy**

```gdscript
func test_solves_2x2() -> void:
    # 2x + y = 5, x + 3y = 10  ->  x = 1, y = 3
    var x := LinearSolver.solve([PackedFloat64Array([2, 1]), PackedFloat64Array([1, 3])], PackedFloat64Array([5, 10]))
    assert_near(x[0], 1.0, 1e-9); assert_near(x[1], 3.0, 1e-9)

func test_needs_pivoting() -> void:
    # nula na diagonále: 0x + y = 2, x + y = 3 -> x = 1, y = 2
    var x := LinearSolver.solve([PackedFloat64Array([0, 1]), PackedFloat64Array([1, 1])], PackedFloat64Array([2, 3]))
    assert_near(x[0], 1.0, 1e-9); assert_near(x[1], 2.0, 1e-9)

func test_singular_returns_empty() -> void:
    var x := LinearSolver.solve([PackedFloat64Array([1, 2]), PackedFloat64Array([2, 4])], PackedFloat64Array([1, 2]))
    assert_eq(x.size(), 0)
```

- [ ] **Step 2:** `bash tests/run.sh` → FAIL (třída neexistuje).
- [ ] **Step 3:** Implementuj Gaussovu eliminaci s částečnou pivotací (kopie vstupu, vstup neměnit). Přidej `SimConstants`.
- [ ] **Step 4:** `bash tests/run.sh` → PASS.
- [ ] **Step 5:** Commit `feat(sim): add linear solver and constants`.

---

### Task 3: Obvod, uzly a MNA řešič

**Files:**
- Create: `src/sim/circuit.gd`, `src/sim/element.gd`, `src/sim/branch.gd`, `src/sim/voltage_source.gd`, `src/sim/mna_solver.gd`, `src/sim/solution.gd`, `src/sim/elements/resistor.gd`
- Test: `tests/sim/test_mna.gd`

**Interfaces:**
- Produces: `class_name Branch extends RefCounted` — `var a: String`, `var b: String`, `var resistance: float`, `var key: String`; `static func make(a: String, b: String, r: float, key: String) -> Branch`.
- Produces: `class_name VoltageSource extends RefCounted` — `var pos: String`, `var neg: String`, `var volts: float`, `var key: String`; `static func make(...) -> VoltageSource`.
- Produces: `class_name Element extends RefCounted` — `var id: String`; `func branches() -> Array[Branch]` (vrací jen aktuálně sepnuté větve, klíče ve tvaru `"<id>:<název>"`); `func sources() -> Array[VoltageSource]` (výchozí prázdné); `func on_solved(sol: Solution) -> void` (výchozí nic; prvky si tu uloží své proudy).
- Produces: `class_name Resistor extends Element` — `func _init(id: String, a: String, b: String, ohms: float)`, `var ohms: float`; větev s klíčem `"<id>:r"`.
- Produces: `class_name Circuit extends RefCounted` — `func add(e: Element) -> Element`, `func get_element(id: String) -> Element`, `func connect_terminals(a: String, b: String) -> void` (spojení bez odporu, union-find), `func disconnect_all(terminal: String) -> void`, `func node_of(terminal: String) -> String` (kořen union-find), `var elements: Array[Element]`. Svorka `SimConstants.EARTH` je vždy reference.
- Produces: `class_name Solution extends RefCounted` — `func voltage(terminal: String) -> float` (vůči EARTH; neznámá svorka → 0), `func voltage_between(a: String, b: String) -> float`, `func current(key: String) -> float` (proud větve od `a` k `b`, resp. proud zdroje od `pos` skrz vnější obvod do `neg`; neznámý klíč → 0), `var ok: bool`.
- Produces: `class_name MnaSolver` — `static func solve(c: Circuit) -> Solution`. Každá větev s `resistance < MIN_R` se počítá jako `MIN_R`. Každý uzel kromě země dostane `GMIN` k zemi. Po vyřešení zavolá `on_solved(sol)` na všech prvcích.

- [ ] **Step 1: Testy** (pomocný zdroj v testu: malá třída `extends Element` vracející jeden `VoltageSource`; definuj ji jako vnitřní třídu v testu)

```gdscript
func test_voltage_divider() -> void:
    # 10 V zdroj A->EARTH, 1k A->B, 1k B->EARTH
    var sol := MnaSolver.solve(c)
    assert_near(sol.voltage("B"), 5.0, 1e-6)
    assert_near(sol.current("r1:r"), 0.005, 1e-9)
    assert_near(sol.current("src:v"), 0.005, 1e-9)

func test_connected_terminals_share_voltage() -> void:
    # rezistor končí ve "X", X spojené s "Y" přes connect_terminals, Y -> 1k -> EARTH
    assert_near(sol.voltage("X"), sol.voltage("Y"), 1e-12)

func test_floating_island_is_finite() -> void:
    # rezistor mezi P a Q, které nejsou spojené s ničím dalším
    assert_true(is_finite(sol.voltage("P")))
    assert_near(sol.voltage("P"), 0.0, 1e-6)

func test_dead_end_takes_source_voltage() -> void:
    # 230 V zdroj L->EARTH, 100 Ω z L do "lamp", "lamp" nikam dál
    assert_near(sol.voltage("lamp"), 230.0, 1e-3)

func test_zero_resistance_branch_is_clamped() -> void:
    # 10 V zdroj přímo zkratovaný rezistorem 0 Ω
    assert_true(is_finite(sol.current("short:r")))
    assert_near(sol.current("short:r"), 10.0 / SimConstants.MIN_R, 1.0)
```

- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj třídy. MNA: indexuj kořeny union-find (bez země) jako 0..n-1, za ně jeden řádek na každý zdroj; razítka standardní (G pro větve, ±1 pro zdroje). Proud zdroje v `Solution` ukládej se znaménkem tak, aby kladná hodnota znamenala dodávaný proud.
- [ ] **Step 4:** `bash tests/run.sh` → PASS.
- [ ] **Step 5:** Commit `feat(sim): add circuit graph and MNA solver`.

---

### Task 4: Síť, zátěž a vodič

**Files:**
- Create: `src/sim/elements/grid_source.gd`, `src/sim/elements/load.gd`, `src/sim/elements/conductor.gd`
- Test: `tests/sim/test_basic_elements.gd`

**Interfaces:**
- Consumes: `Element`, `Branch`, `VoltageSource`, `Circuit`, `MnaSolver`, `Solution` (Task 3).
- Produces: `class_name GridSource extends Element` — `func _init(id: String)`; svorky `"<id>.L"` a `"<id>.PEN"`. Uvnitř: zdroj `NOMINAL_VOLTAGE` z vnitřního uzlu `"<id>.Lint"` do `EARTH`, větev `SOURCE_R_L` z `Lint` do `L` (klíč `"<id>:l"`), větev `SOURCE_R_PEN` z `EARTH` do `PEN` (klíč `"<id>:pen"`). `var current_l: float` po vyřešení.
- Produces: `class_name Load extends Element` — `func _init(id: String, a: String, b: String, power_w: float)`; `var on: bool = true`; odpor `NOMINAL_VOLTAGE² / power_w`; klíč `"<id>:r"`; `var current: float`, `func actual_power() -> float` (= I²·R).
- Produces: `class_name Conductor extends Element` — `func _init(id: String, a: String, b: String, section_mm2: float, length_m: float)`; `func resistance() -> float` (= `COPPER_RHO * length / section`); `func iz() -> float` (z `IZ_TABLE`); `var current: float` (absolutní hodnota); klíč `"<id>:r"`. Žíla kabelu = jeden `Conductor`; kabel 3×1,5 = tři vodiče.

- [ ] **Step 1: Testy**

```gdscript
func test_kettle_on_grid() -> void:
    # GridSource "g", Load 2200 W mezi g.L a g.PEN
    assert_near(load.current, 230.0 / (24.045 + 0.4), 0.01)   # R zátěže = 230²/2200 = 24.045 Ω
    assert_near(sol.voltage_between("g.L", "g.PEN"), 230.0 * 24.045 / 24.445, 0.05)

func test_conductor_resistance() -> void:
    var w := Conductor.new("w", "a", "b", 1.5, 20.0)
    assert_near(w.resistance(), 0.0178 * 20.0 / 1.5, 1e-9)    # 0.2373 Ω
    assert_eq(w.iz(), 19.5)

func test_voltage_drop_over_cable() -> void:
    # g.L -> vodič L 25 m 1.5 mm² -> 2000 W zátěž -> vodič N 25 m 1.5 mm² -> g.PEN
    # očekávaný úbytek na obou žilách = I * 2 * 0.2967
    assert_near(sol.voltage_between("g.L", "load.a") + sol.voltage_between("load.b", "g.PEN"), load.current * 2.0 * 0.0178 * 25.0 / 1.5, 1e-3)

func test_load_off_has_no_current() -> void:
    load.on = false
    assert_near(load.current, 0.0, 1e-6)

func test_dead_short_without_protection_is_finite() -> void:
    # g.L spojeno přímo s g.PEN
    assert_near(grid.current_l, 230.0 / 0.4, 1.0)
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(sim): add grid source, load and conductor`.

---

### Task 5: Vypínače řazení 1, 5, 6, 7

**Files:**
- Create: `src/sim/elements/switch_element.gd`
- Test: `tests/sim/test_switches.gd`

**Interfaces:**
- Consumes: `Element`, `Branch` (Task 3); `GridSource`, `Load` (Task 4).
- Produces: `class_name SwitchElement extends Element` — `enum Kind { SINGLE_1, SERIES_5, STAIR_6, CROSS_7 }`; `func _init(id: String, kind: Kind)`; `var state: Array[bool]` (1 položka pro 1, 6, 7; 2 pro 5); `func toggle(index: int = 0) -> void`; `func terminal(name: String) -> String` (= `"<id>." + name`). Svorky a sepnuté kontakty (odpor `CONTACT_R`):
  - `SINGLE_1`: `L`, `1`; `state[0]` → L–1.
  - `SERIES_5`: `L`, `1`, `2`; `state[0]` → L–1, `state[1]` → L–2.
  - `STAIR_6`: `C`, `1`, `2`; false → C–1, true → C–2.
  - `CROSS_7`: `A1`, `A2`, `B1`, `B2`; false → A1–B1 a A2–B2, true → A1–B2 a A2–B1.

- [ ] **Step 1: Testy** (pomocná funkce v testu `lamp_on(c, lamp) -> bool` = vyřeš a vrať `lamp.current > 0.1`)

```gdscript
func test_single_switch() -> void:   # off -> tma, toggle -> svítí
func test_series_switch_two_lamps() -> void:   # 4 kombinace state, každá lampa reaguje jen na svou klapku
func test_stair_two_places() -> void:
    # g.L -> S1.C ; S1.1–S2.1 a S1.2–S2.2 (spojky) ; S2.C -> lampa -> g.PEN
    # tabulka: (F,F) svítí, (T,F) nesvítí, (F,T) nesvítí, (T,T) svítí
func test_stair_cross_three_places() -> void:
    # S1(6) -> X(7) -> S2(6): S1.1–X.A1, S1.2–X.A2, X.B1–S2.1, X.B2–S2.2
    # projdi všech 8 kombinací; z každé kombinace přepnutí libovolného z 3 vypínačů změní stav lampy
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(sim): add light switches 1/5/6/7`.

---

### Task 6: Jistič B

**Files:**
- Create: `src/sim/elements/breaker.gd`, `src/sim/thermal.gd`
- Test: `tests/sim/test_breaker.gd`

**Interfaces:**
- Consumes: `Element`, `Branch`, `Solution` (Task 3); `SimConstants`.
- Produces: `class_name Thermal` se `static func advance(heat: float, k: float, k0: float, dt: float) -> float` a `static func time_to_limit(heat: float, k: float, k0: float, limit: float) -> float` (INF když `k <= k0`).
- Produces: `class_name Breaker extends Element` — `func _init(id: String, rated_a: float)`; svorky `"<id>.in"`, `"<id>.out"`; `var closed: bool = true`; `var heat: float = 0.0`; `var current: float` (absolutní); `func heat_ratio() -> float` (= heat / `BREAKER_THERMAL_H`, pro ukazatel); `func check_magnetic() -> bool` (true když `current >= BREAKER_MAGNETIC_MULT * rated_a`); `func advance_heat(dt: float) -> void`; `func is_thermally_tripped() -> bool` (heat ≥ H); `func trip() -> void` (closed = false); `func reclose() -> void` (closed = true; teplo zůstává). Klíč větve `"<id>:c"`.

- [ ] **Step 1: Testy**

```gdscript
func test_trip_times_b16() -> void:
    var h := SimConstants.BREAKER_THERMAL_H
    assert_eq(Thermal.time_to_limit(0.0, 1.13, 1.13, h), INF)
    assert_near(Thermal.time_to_limit(0.0, 1.45, 1.13, h), 363.4, 0.5)
    assert_near(Thermal.time_to_limit(0.0, 2.0, 1.13, h), 110.2, 0.5)
    assert_near(Thermal.time_to_limit(0.0, 2.55, 1.13, h), 57.4, 0.5)

func test_heat_cools_down_and_never_negative() -> void:
    assert_eq(Thermal.advance(10.0, 0.0, 1.13, 100.0), 0.0)

func test_magnetic_threshold() -> void:
    b.current = 79.9  # B16
    assert_true(not b.check_magnetic())
    b.current = 80.0
    assert_true(b.check_magnetic())

func test_open_breaker_has_no_branch() -> void:
    b.trip()
    assert_eq(b.branches().size(), 0)
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(sim): add type B circuit breaker`.

---

### Task 7: Proudový chránič

**Files:**
- Create: `src/sim/elements/rcd.gd`
- Test: `tests/sim/test_rcd.gd`

**Interfaces:**
- Consumes: `Element`, `Branch`, `Solution` (Task 3); `GridSource`, `Load`, `Resistor` (Tasks 3–4).
- Produces: `class_name Rcd extends Element` — `func _init(id: String, rated_a: float, residual_a: float)`; svorky `"<id>.L_in"`, `"<id>.L_out"`, `"<id>.N_in"`, `"<id>.N_out"`; `var closed: bool = true`; `var residual: float` = |I(L_in→L_out) + I(N_in→N_out)|; `func should_trip() -> bool` (closed a `residual >= residual_a`); `func trip()`, `func reclose()`; `func test_button() -> void` (vybaví, jako tlačítko TEST). Klíče `"<id>:l"`, `"<id>:n"`.

- [ ] **Step 1: Testy** (zapojení TN-C-S: `g.PEN` spojeno s lištou `"PE"` i s `rcd.N_in`; `g.L` → `rcd.L_in`; zátěž z `rcd.L_out` do `rcd.N_out`)

```gdscript
func test_healthy_load_has_no_residual() -> void:
    assert_near(rcd.residual, 0.0, 1e-6)
    assert_true(not rcd.should_trip())

func test_leak_to_pe_trips() -> void:
    # Resistor 2000 Ω z rcd.L_out do "PE" (vadná pračka, průraz na kostru)
    assert_near(rcd.residual, 0.115, 0.002)
    assert_true(rcd.should_trip())

func test_small_leak_does_not_trip() -> void:
    # Resistor 15000 Ω -> ~15 mA
    assert_true(not rcd.should_trip())

func test_test_button_trips() -> void:
    rcd.test_button()
    assert_true(not rcd.closed)
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(sim): add residual current device`.

---

### Task 8: Simulátor — čas, ochrany, rána proudem

**Files:**
- Create: `src/sim/simulator.gd`, `src/sim/sim_event.gd`
- Test: `tests/sim/test_simulator.gd`, `tests/sim/test_scenarios.gd`

**Interfaces:**
- Consumes: všechno z Tasks 3–7.
- Produces: `class_name SimEvent extends RefCounted` — `enum Type { BREAKER_MAGNETIC_TRIP, BREAKER_THERMAL_TRIP, RCD_TRIP, SHOCK, CABLE_OVERLOAD, CABLE_DAMAGED }`; `var type: Type`, `var element_id: String`, `var value: float` (proud v A), `var time: float` (simulovaný čas), `var severe: bool` (jen SHOCK).
- Produces: `class_name Simulator extends RefCounted` —
  - `func _init(circuit: Circuit)`; `var circuit: Circuit`; `var time: float`; `var solution: Solution`.
  - `func mark_dirty() -> void` — volá hra po každé změně topologie nebo stavu (vypínač, zapojení).
  - `func step(dt: float) -> Array[SimEvent]` — rozdělí `dt` na kroky ≤ `MAX_SUBSTEP`; v každém: pokud je obvod dirty, vyřeš; okamžité ochrany (magnetická spoušť, chránič) vybav a vyřeš znovu, dokud se nic nemění (max 10 opakování); pak integruj teplo jističů a vodičů. Jistič se tepelným vybavením přesně v čase: když `Thermal.time_to_limit` < zbytek kroku, zkrať krok na tento čas.
  - `func touch(terminal: String) -> SimEvent` — přidá dočasně `Resistor("__body", terminal, EARTH, BODY_R)`, vyřeší, změří proud tělem, nechá doběhnout okamžité ochrany, tělo odebere. Vrací SHOCK událost, nebo `null` pokud proud < `SHOCK_MIN_CURRENT`. Vybavení ochran během dotyku se projeví ve stavu prvků (`closed == false`); jejich události vrátí příští `step()`.
  - CABLE_OVERLOAD se hlásí jednou při přechodu `current > iz`, CABLE_DAMAGED jednou při heat ≥ `CABLE_THERMAL_H`. `Conductor` dostane `var heat: float` a `var damaged: bool`.
- Produces: `func touch` a `step` nikdy nevrací NaN v `value`.

- [ ] **Step 1: Testy simulátoru** (`test_simulator.gd`)

```gdscript
func test_overload_three_appliances_trips_b16() -> void:
    # g -> B16 -> 3 zátěže paralelně (2200 + 2000 + 2200 W) -> g.PEN ; proud ≈ 26.5 A
    sim.step(0.0)
    var k := breaker.current / 16.0
    var expected := SimConstants.BREAKER_THERMAL_H / (k * k - 1.13 * 1.13)   # ≈ 203 s
    var trip_time := -1.0
    while sim.time < 600.0 and trip_time < 0.0:
        for e in sim.step(1.0):
            if e.type == SimEvent.Type.BREAKER_THERMAL_TRIP: trip_time = e.time
    assert_near(trip_time, expected, 1.0)
    assert_near(breaker.current, 26.5, 0.3)

func test_two_appliances_hold() -> void:
    # konvice + přímotop = 4200 W ≈ 17.7 A na B16 -> k ≈ 1.106 < 1.13 -> sim.step(3600.0) nevrátí žádné vybavení

func test_short_circuit_magnetic_trip() -> void:
    # g -> B16 -> vodič 10 m 2.5 mm² -> zkrat na g.PEN ; první step vrátí BREAKER_MAGNETIC_TRIP, breaker.closed == false

func test_large_step_trips_at_correct_time() -> void:
    # stejné zapojení jako overload, jedno volání sim.step(600.0) -> událost BREAKER_THERMAL_TRIP má time = expected ± 1

func test_reclose_onto_fault_trips_again() -> void:
    # po magnetickém vybavení: breaker.reclose(); sim.mark_dirty(); sim.step(0.1) znovu vrátí BREAKER_MAGNETIC_TRIP

func test_cable_overload_reported_once() -> void:
    # 1.5 mm² vodič, zátěž 6400 W, bez jističe -> první step vrátí CABLE_OVERLOAD, další step už ne
```

- [ ] **Step 2: Testy scénářů** (`test_scenarios.gd`) — kompletní mini-instalace: `GridSource` → hlavní vypínač (`SwitchElement SINGLE_1`) → `Rcd` 40 A/30 mA → `Breaker` B16 → kabel 3×2,5 → zásuvka (svorky L, N, PE) ; PE z `g.PEN` přes lištu PE.

```gdscript
func test_faulty_washing_machine_trips_rcd() -> void:
    # pračka 2200 W v zásuvce + Resistor 0 Ω z L zásuvky na PE zásuvky (průraz) -> step: RCD_TRIP nebo BREAKER_MAGNETIC_TRIP, rcd.closed == false

func test_touch_live_without_rcd_is_severe() -> void:
    # instalace bez chrániče: touch(zásuvka.L) -> SHOCK, severe == true, value ≈ 0.23

func test_touch_live_with_rcd_trips_it() -> void:
    # touch(zásuvka.L) -> SHOCK (rána proběhne) a poté rcd.closed == false

func test_touch_after_breaker_off_is_safe() -> void:
    # breaker.trip(); mark_dirty(); touch(zásuvka.L) == null

func test_switch_in_neutral_still_live() -> void:
    # světlo, kde vypínač řazení 1 spíná N místo L: vypínač vypnut, lampa nesvítí, ale touch(svorka lampy) vrátí SHOCK
```

- [ ] **Step 3:** `bash tests/run.sh` → FAIL.
- [ ] **Step 4:** Implementuj `SimEvent` a `Simulator`; doplň `heat`/`damaged` do `Conductor`.
- [ ] **Step 5:** `bash tests/run.sh` → všechny testy PASS.
- [ ] **Step 6: Výkon.** Přidej `test_solve_60_nodes_fast`: 60 svorek v řetězci rezistorů, `MnaSolver.solve` pod 20 ms (`Time.get_ticks_usec()`). Spusť, PASS.
- [ ] **Step 7:** Commit `feat(sim): add simulator with protection, thermal model and shock`.
