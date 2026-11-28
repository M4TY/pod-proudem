# Diagnostika a přístroje — plán implementace

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hráč umí najít chybu sám: zkoušečkou, multimetrem, ohmmetrem a klešťovým ampérmetrem měří přímo v detailu a v půdorysu; tlačítko „Proč to nefunguje?“ ukáže, kde se cesta proudu přerušila; práce na živé svorce dá ránu (vypnout, zajistit, ověřit).

**Architecture:** (1) Simulace dostane místní uzemnění domu: tělo se vztahuje k uzlu `LOCAL_EARTH`, který je spojen se zemí transformátoru a přes zemnič s lištou PE. (2) `src/editor/instruments.gd` — čistá logika měření nad `Simulator`/`Installation` (napětí mezi dvěma body, test fáze, proud kleštěmi po žilách i přes celý kabel, odpor mezi body v beznapěťovém stavu přes pomocný obvod). (3) `src/editor/diagnostics.gd` — vysvětlení, proč prvek nefunguje, z grafu spojení modelu a napětí ze simulace. (4) Detail při zapojování živého bodu zavolá `sim.touch()`. (5) UI: nástroje přístrojů v detailu a kleště v půdorysu, velký displej měřáku, záblesk při ráně, tlačítko diagnostiky v inspektoru, hodnoty při najetí myší.

**Tech Stack:** Godot 4.7.2, GDScript, `bash tests/run.sh`.

**Spec:** `docs/superpowers/specs/2026-11-28-elektro-game-design.md` (Práce pod napětím, Přístroje, akceptační bod 6, Poznámky po plánu 1 — dotyk a uzemnění).

## Global Constraints

- Všechny globální konstanty plánu Editor platí dál (UI 22/28 px, tlačítka 48 px, `tr()` české texty, `src/` bez `Node`, `--shot <název>` konvence, statické typy).
- Nové simulační konstanty v `SimConstants`: `LOCAL_EARTH = "LOCAL_EARTH"`, `EARTH_ELECTRODE_R = 5.0` (Ω, zemnič domu PE↔LOCAL_EARTH), `GROUND_R = 10.0` (Ω, LOCAL_EARTH↔EARTH), `TESTER_THRESHOLD = 50.0` (V, zkoušečka svítí), `OHM_TEST_VOLTAGE = 1.0` (V, pomocný zdroj ohmmetru), `OHM_OPEN = 1.0e6` (Ω, nad touto hodnotou „∞ / rozpojeno“), `DEAD_VOLTAGE = 1.0` (V, pod touto hodnotou je bod beznapěťový pro ohmmetr).
- Měřené napětí se zaokrouhluje na 1 V, proud na 0,01 A (pod 1 A na mA), odpor na 0,01 Ω (nad 1 kΩ v kΩ). Desetinná čárka.
- Zkoušečka (jednopólová) měří proti `LOCAL_EARTH`; multimetr mezi dvěma hroty.

## Review Focus

1. **Dotyk PE pod zátěží.** Přetížený okruh (26 A), dotyk lišty PE nebo PE zásuvky → žádná rána (proud tělem < 5 mA). Test `test_touch_pe_under_load_is_safe` (Task 1).
2. **Ohmmetr na živém obvodu.** Měření odporu, když je některý hrot pod napětím → nevrací číslo, ale hlášku „Obvod je pod napětím — vypni jistič“. Test `test_ohmmeter_refuses_live` (Task 2).
3. **Zapojování bez napětí.** S vypnutým jističem okruhu se zapojuje bez rány, i když vedlejší okruh je živý. Test `test_wiring_dead_circuit_no_shock` (Task 3).
4. **Diagnostika na fungujícím prvku.** Svítící světlo → „Funguje.“, žádná falešná chyba. Test `test_diagnose_working_light` (Task 4).
5. **Kleště na zdravém kabelu.** Celý kabel L+N se zátěží → ~0 A; po jednotlivých žilách plný proud. Test `test_clamp_whole_cable_cancels` (Task 2).

---

### Task 1: Místní uzemnění domu

**Files:**
- Modify: `src/sim/sim_constants.gd`, `src/sim/simulator.gd`, `src/model/circuit_builder.gd`
- Test: `tests/sim/test_local_earth.gd`, `tests/model/test_circuit_builder.gd`

**Interfaces:**
- Produces: `Simulator.touch(terminal)` připojí tělo `BODY_R` mezi `terminal` a `SimConstants.LOCAL_EARTH`. Pokud obvod neobsahuje žádný prvek se svorkou `LOCAL_EARTH`, simulátor sám přidá dočasně i `Resistor("__ground", LOCAL_EARTH, EARTH, GROUND_R)` (aby jádro fungovalo i bez builderu, testy plánu 1 musí projít beze změny).
- Produces: `CircuitBuilder.build` přidá `Resistor("house.ground", LOCAL_EARTH, EARTH, GROUND_R)` vždy a `Resistor("panel.electrode", "panel/bar.PE", LOCAL_EARTH, EARTH_ELECTRODE_R)` když rozvodnice existuje.

- [ ] **Step 1: Testy**

```gdscript
func test_touch_pe_under_load_is_safe() -> void:
    # model: typická rozvodnice, zásuvka na B16 se 3 spotřebiči (≈26 A), vše zapojeno
    # sim.touch("socket1/PE") == null ; sim.touch("panel/bar.PE") == null

func test_touch_live_still_severe() -> void:
    # sim.touch("socket1/L") -> SHOCK, severe, value 0.15–0.25 A, chránič vybaví

func test_core_touch_without_builder_still_works() -> void:
    # obvod jen ze sim prvků (jako v plánu 1): touch fáze -> SHOCK ≈ 0.23 A

func test_builder_adds_ground_and_electrode() -> void
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS (všech 164 + nové).
- [ ] **Step 5:** Commit `feat(sim): local house earth for touch`.

---

### Task 2: Přístroje — logika měření

**Files:**
- Create: `src/editor/instruments.gd`
- Test: `tests/editor/test_instruments.gd`

**Interfaces:**
- Consumes: `EditorController` (`inst`, `sim`), `CircuitBuilder`, `MnaSolver`, `Circuit`, `VoltageSource`.
- Produces: `class_name Instruments` se statickými funkcemi (vrací `Dictionary` s `ok: bool`, `value: float`, `text: String` — hotový český text pro displej, `note: String` — vysvětlivka):
  - `static func tester(ctl: EditorController, point: String) -> Dictionary` — `value` = |U(point) − U(LOCAL_EARTH)|; `text` „Fáze!“ při ≥ `TESTER_THRESHOLD`, jinak „Bez fáze“; `note` např. „Zkoušečka svítí — na bodu je napětí proti zemi.“
  - `static func voltmeter(ctl, a: String, b: String) -> Dictionary` — |U(a) − U(b)|, `text` „229 V“.
  - `static func ohmmeter(ctl, a: String, b: String) -> Dictionary` — když |U| některého hrotu proti `LOCAL_EARTH` > `DEAD_VOLTAGE` → `ok=false`, `text` „Pod napětím!“, `note` „Ohmmetrem měř jen bez napětí — vypni jistič.“. Jinak postav kopii obvodu `CircuitBuilder.build(ctl.inst)` bez prvků typu `GridSource`, přidej `VoltageSource(a, b, OHM_TEST_VOLTAGE)` a uzel `b` spoj se zemí přes 0 (stačí, že `b` je reference: přidej zdroj mezi `a` a `EARTH` a `connect_terminals(b, EARTH)`), vyřeš `MnaSolver`, R = U / I; I ≈ 0 nebo R > `OHM_OPEN` → `text` „∞ (rozpojeno)“. Stav vypínačů/jističů z aktuální simulace se do kopie přenese (`replace_circuit`-like kopírování stavu — použij `Simulator.new(copy).replace_circuit` nebo vlastní přenos `closed/state` podle id).
  - `static func clamp_core(ctl, wire_id: String) -> Dictionary` — proud jedné žíly.
  - `static func clamp_cable(ctl, cable_id: String) -> Dictionary` — `value` = |součet proudů žil se znaménkem ve směru a→b| (rozdílový proud), `note` „L a N se vyruší — kleště na celý kabel ukazují jen únik.“; plus `cores: Array[Dictionary]` (`{name, current}`) pro rozpis.
- Produces: `static func point_label(ctl, point_or_end: String) -> String` — lidský popis bodu pro displej („Zásuvka 1 · L“, „Rozvodnice · Lišta PE“).

- [ ] **Step 1: Testy** (instalace přes `AcceptanceBuilder` nebo pomocníky z testů editoru)

```gdscript
func test_tester_phase_and_neutral() -> void   # socket L -> Fáze!, N -> Bez fáze, PE -> Bez fáze
func test_voltmeter_l_n() -> void               # 215–231 V
func test_voltmeter_n_pe_small() -> void        # pod zátěží < 10 V
func test_ohmmeter_refuses_live() -> void
func test_ohmmeter_loop_through_lamp() -> void
    # B10 vypnut, vypínač sepnut: odpor mezi L a N svorkou světla ≈ R žárovky (230²/60 ≈ 881 Ω) ± 5 %
func test_ohmmeter_open_switch_infinite() -> void
func test_ohmmeter_continuity_of_core() -> void  # oba konce jedné žíly: ≈ ρ·l/S
func test_clamp_core_current() -> void
func test_clamp_whole_cable_cancels() -> void
func test_clamp_whole_cable_shows_leak() -> void  # vadná pračka bez chrániče (chránič přemostěn nebo RCD vypnout nelze -> použij instalaci bez RCD: B16 přímo z HV) -> ≈ 0,115 A
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(editor): measurement instruments logic`.

---

### Task 3: Práce pod napětím

**Files:**
- Modify: `src/editor/detail_controller.gd`, `src/editor/editor_controller.gd`
- Test: `tests/editor/test_live_work.gd`

**Interfaces:**
- Produces: `DetailController.click_point` / `click_end` (zapojení i odpojení): před změnou modelu zkontroluj, zda je dotčený bod nebo konec vodiče živý (`live()` proti `LOCAL_EARTH`, práh `TESTER_THRESHOLD`). Když ano: `var e := ctl.sim.touch(bod)`; pokud `e != null`, přidej událost do `ctl.events` (i sourozenecké události ochran z dalšího `step(0)`), nastav `ctl.last_shock = e` a `ctl.message` = `EventText.describe(...)`. Zapojení se i tak provede (rána neblokuje práci; učí následkem).
- Produces: `EditorController.last_shock: SimEvent` (null = žádná), `func clear_shock()` — UI z ní pozná, že má bliknout.

- [ ] **Step 1: Testy**

```gdscript
func test_wiring_live_point_shocks() -> void          # zapojení žíly na živou svorku B16.out -> last_shock != null, severe
func test_wiring_live_with_rcd_saved_message() -> void # message obsahuje „zachránil“
func test_wiring_dead_circuit_no_shock() -> void       # B16 vypnut (B10 živý) -> last_shock == null
func test_disconnect_live_end_shocks() -> void
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(editor): shock when working on live parts`.

---

### Task 4: Diagnostika „Proč to nefunguje?“

**Files:**
- Create: `src/editor/diagnostics.gd`
- Test: `tests/editor/test_diagnostics.gd`

**Interfaces:**
- Consumes: `EditorController`, `Installation`, `CircuitBuilder.display_name`, `Instruments.point_label`.
- Produces: `class_name Diagnostics` — `static func explain(ctl: EditorController, device_id: String) -> Array[String]` (věty česky, první věta je verdikt). Pro světlo a zásuvku se spotřebičem:
  1. Prvek odebírá proud → `["Funguje."]` (u zásuvky bez spotřebiče: „Zásuvka má 229 V — připoj spotřebič.“ nebo chyba níže).
  2. Spotřebič vypnutý → „Spotřebič je vypnutý — klikni Rukou na zásuvku.“
  3. Na svorce L není fáze → hledej příčinu podél fáze: postav graf (uzly = body a konce vodičů; hrany = vodič a→b, spojení konec↔bod, sepnuté kontakty vypínačů a DIN přístrojů podle stavu simulace, rozepnuté kontakty jako zvláštní hrany „otevřeno“). BFS z `panel/supply.L` přes sepnuté hrany: když se k L svorce dá dojít jen přes rozepnuté hrany, nahlas první takový prvek („Jistič B10 je vypnutý.“, „Vypínač 2 je rozepnutý — přepni ho.“, „Hlavní vypínač je vypnutý.“, „Chránič vybavil — zapni ho.“). Když nevede žádná cesta ani přes rozepnuté hrany: vypiš nezapojené konce vodičů v komponentě, do které patří L svorka prvku (max. 3): „Fáze nedojde: nezapojená žíla L kabelu k Krabice 1 (v Zásuvka 2).“; když žádné nejsou, „Svorka L není propojená s rozvodnicí.“
  4. Fáze je, ale mezi L a N není napětí → stejné hledání pro N od `panel/bar.N` („Nulový vodič nedojde: …“). Když N svorka vede na PE: „Nulák je spojený s PE — chránič vybaví.“
  5. Na konec vždy, pokud jistič okruhu (první DIN na cestě) má `heat_ratio` > 0,5: „Jistič B16 je přetížený (teplo X %) — ubere spotřebiče.“
- Produces: `static func circuit_of(ctl, device_id) -> String` — id DIN jističe, přes který vede fáze k prvku, nebo "" (použije UI pro zvýraznění později).

- [ ] **Step 1: Testy** (každý scénář staví instalaci přes `AcceptanceBuilder` a pak ji rozbije přes controllery)

```gdscript
func test_diagnose_working_light() -> void         # ["Funguje."]
func test_diagnose_breaker_off() -> void           # obsahuje „Jistič B10 je vypnutý“
func test_diagnose_switch_open() -> void           # „Vypínač … je rozepnutý“
func test_diagnose_unwired_core_in_box() -> void   # odpoj L žílu ve krabici -> věta jmenuje kabel a krabici
func test_diagnose_missing_neutral() -> void       # odpoj N u světla -> „Nulový vodič nedojde“
func test_diagnose_appliance_off() -> void
func test_circuit_of() -> void                     # světlo -> b10_1, zásuvka -> b16_1
```

- [ ] **Step 2:** FAIL. **Step 3:** Implementuj. **Step 4:** PASS.
- [ ] **Step 5:** Commit `feat(editor): diagnostics explain why a device does not work`.

---

### Task 5: UI přístrojů, rány a diagnostiky

**Files:**
- Modify: `scenes/editor/detail_view.gd`, `scenes/editor/plan_view.gd`, `scenes/editor/inspector.gd`, `scenes/editor/toolbar.gd`, `scenes/editor/editor.gd`, `src/editor/editor_controller.gd` (nástroj `CLAMP`), `src/editor/detail_controller.gd` (režim přístroje)
- Create: `scenes/editor/meter_display.gd`
- Test: `tests/editor/test_instrument_modes.gd`

**Interfaces:**
- Produces: `DetailController.mode: int` (enum `DetailMode { WIRE, TESTER, VOLTMETER, OHMMETER }`), `func probe(point_or_end: String) -> void` — v TESTER změří hned; ve VOLTMETER/OHMMETER první klik = červený hrot, druhý = černý hrot → výsledek; třetí klik začne znovu. `var probe_a: String`, `var probe_b: String`, `var reading: Dictionary` (výsledek z `Instruments`). Kliky na body a konce v režimu přístroje nikdy nemění zapojení.
- Produces: `EditorController.Tool.CLAMP` — klik na kabel v půdorysu nastaví `reading = Instruments.clamp_cable(...)` (rozpis žil v `reading.cores`).
- UI:
  - Detail: nahoře lišta režimů „Zapojovat · Zkoušečka · Multimetr · Ohmmetr“ (klávesy W/T/V/O). V režimu přístroje kurzor/hroty: červený a černý kroužek na vybraných bodech.
  - `meter_display.gd`: velký „displej měřáku“ (tmavě zelený LCD vzhled, číslo 48 px, pod ním `note`), v detailu vpravo dole, v půdorysu u kleští. Zkoušečka: ikona doutnavky — svítí oranžově při fázi.
  - Toolbar v půdorysu: nástroj „Kleště“.
  - Rána: při `ctl.last_shock` celou obrazovku na 0,3 s přebarvi červeně (poloprůhledně), pak `clear_shock()`; text rány v hlášce.
  - Inspektor: u světla a zásuvky tlačítko „Proč to nefunguje?“ → seznam vět z `Diagnostics.explain` (první tučně).
  - Hodnoty při najetí: v půdorysu nad kabelem tooltip „max. proud X A · napětí Y V“; v detailu nad bodem „U proti zemi: X V“.
- Screenshoty: `--shot detail_multimeter` (multimetr na L a N zásuvky, displej 229 V), `--shot plan_clamp` (kleště na kabelu kuchyně se dvěma spotřebiči, rozpis žil), `--shot diagnose` (inspektor světla s vypnutým B10 a vysvětlením). Přečti PNG, popiš.

- [ ] **Step 1: Testy logiky režimů** (`probe` v TESTER/VOLTMETER/OHMMETER, reset třetím klikem, žádná změna `inst.revision` při měření, CLAMP reading).
- [ ] **Step 2:** FAIL → implementuj logiku → PASS.
- [ ] **Step 3:** Implementuj UI. **Step 4:** Screenshoty, přečti, oprav nejasnosti. Bez WARNING/ERROR.
- [ ] **Step 5:** `bash tests/run.sh` PASS. Commit `feat(editor): instrument UI, shock flash and diagnostics panel`.

---

### Task 6: Akceptace „vypnout, zajistit, ověřit“

**Files:**
- Create: `tests/editor/test_acceptance_safety.gd`

- [ ] **Step 1: Test** přes controllery (`AcceptanceBuilder`, `DetailController`, `Instruments`, `Diagnostics`):
  1. Hotová instalace, otevři detail zásuvky, zkus přepojit L žílu → rána, chránič vybaví, hláška „zachránil“.
  2. Zapni chránič, vypni B16, zkoušečka na L zásuvky → „Bez fáze“, multimetr L–N → 0 V.
  3. Přepoj žílu → žádná rána.
  4. Ohmmetr L–N zásuvky se zapnutou konvicí (B16 stále vypnut) → ≈ R konvice (24 Ω) ± 5 %.
  5. Zapni B16, multimetr L–N ≈ 229 V, kleště na celý kabel ≈ 0 A, na žílu L ≈ 9,4 A.
  6. Odpoj N u světla → `Diagnostics.explain` jmenuje chybějící nulák a místo.
- [ ] **Step 2:** PASS. **Step 3:** Commit `test(editor): safety and measurement acceptance`.
