# Jističe, chráničojistič, elektroměr a revizní přístroj — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rozvodnice nabídne celou řadu jističů B/C a chráničojističe, dům má elektroměr se spotřebou a cenou a hráč umí změřit smyčku, izolaci a otestovat chránič jako revizní technik.

**Architecture:** Katalog DIN přístrojů dostane `kind` (main_switch / rcd / breaker / rcbo), `curve` a `modules`; všechna místa, která dnes porovnávají konkrétní typy (`"breaker_b10"`), přejdou na `kind`. Jistič C je stejný `Breaker` s jiným násobkem magnetické spouště. Chráničojistič se v simulaci skládá z existujících prvků `Rcd` (id `<din>`) a `Breaker` (id `<din>.b`) v sérii na L. Elektroměr integruje příkon zdroje v řadiči. Revizní měření jsou čisté funkce v novém `src/editor/revision.gd` nad kopií obvodu, stejně jako dnešní ohmmetr.

**Tech Stack:** Godot 4.7.2, GDScript se statickými typy, vlastní headless runner `bash tests/run.sh`.

**Spec:** `docs/superpowers/specs/2026-11-28-elektro-game-design.md`, sekce „Rozhodnutí 2026-11-29: díly a mapy“, Plán 5.

## Global Constraints

- Godot 4.7.2 (`/Applications/Godot.app/Contents/MacOS/Godot`), GDScript se statickými typy všude.
- `src/` neobsahuje uzly ani UI; `scenes/` jen kreslí a předává vstup řadiči.
- Texty pro hráče česky přes `tr()` (ve statických funkcích `TranslationServer.translate`).
- UI velké: písmo 22, tlačítka min. 48 px; levý panel nesmí potřebovat posouvání (Kleště a Smazat musí zůstat vidět).
- Ladicí konstanty jen v `src/sim/sim_constants.gd` (`SimConstants`).
- Testy `bash tests/run.sh` → `N tests, 0 failed`; nové testy v `tests/sim/`, `tests/model/`, `tests/editor/`.
- Jména svorek beze změny: `"panel/<din>/<term>"`, jistič `in`/`out`, chránič a chráničojistič `L_in L_out N_in N_out`.
- Uložené soubory z plánu 4 (`.elektro`, verze 1) se musí dál načíst beze změny (typy `breaker_b10`, `breaker_b16`, `rcd`, `main_switch` zůstávají).
- Commity končí řádkem `Co-Authored-By: <tvůj model> <noreply@anthropic.com>`.

## Review Focus

1. Chráničojistič s vadnou pračkou vypne jen svůj okruh; ostatní okruhy i hlavní chránič zůstanou zapnuté. Test v Task 2.
2. Jistič C16 při proudu 100 A (6,25·In) okamžitě nevypne, B16 ano. Test v Task 1.
3. Revizní měření na místě bez napětí, bez PE nebo mimo chránič dá srozumitelnou českou odpověď, nikdy pád ani nesmyslné číslo. Testy v Task 4.
4. Elektroměr nepočítá, když je simulace pozastavená, a po načtení souboru pokračuje od uložené hodnoty. Test v Task 3.
5. Diagnostika („Proč to nefunguje?“) a zvýraznění okruhu fungují i pro okruh za chráničojističem a pro nové jističe. Testy v Task 2.

---

### Task 1: Řada jističů B/C a kabely 3×4, 3×6

**Files:**
- Modify: `src/model/catalog.gd`, `src/sim/elements/breaker.gd`, `src/sim/sim_constants.gd`, `src/model/circuit_builder.gd`, `src/editor/diagnostics.gd`, `src/editor/editor_controller.gd`, `src/editor/detail_controller.gd`, `scenes/editor/detail_view.gd`, `scenes/editor/toolbar.gd`
- Test: `tests/sim/test_breaker.gd`, `tests/model/test_catalog_din.gd` (nový), `tests/editor/test_breaker_range.gd` (nový)

**Interfaces:**
- Produces:
  - `SimConstants.BREAKER_MAGNETIC_MULT_C: float = 10.0` (B zůstává `BREAKER_MAGNETIC_MULT = 5.0`).
  - `Breaker.new(id: String, rated_a: float, magnetic_mult: float = SimConstants.BREAKER_MAGNETIC_MULT)`; `check_magnetic()` používá `magnetic_mult`.
  - Každá položka `_DIN` má navíc `"kind"` (`"main_switch" | "rcd" | "breaker" | "rcbo"`), `"modules"` (int, jistič 1, ostatní 2) a jističe `"curve"` (`"B" | "C"`).
  - Nové typy: `breaker_b6, breaker_b13, breaker_b20, breaker_b25, breaker_b32, breaker_c10, breaker_c16, breaker_c20` (název „Jistič B6“…, prefix `"b6_"`, `"c16_"`…, cena B 120 Kč, C 150 Kč). Stávající `breaker_b10`, `breaker_b16` dostanou `kind`/`curve`/`modules`.
  - `static func Catalog.din_types(kind: String) -> Array[String]` — typy daného druhu v pevném pořadí (B6…B32, pak C10…C20).
  - `static func Catalog.din_short(type_id: String) -> String` — krátký štítek na modul: „B16“, „C10“, „FI“ pro chránič, „HV“ pro hlavní vypínač (chráničojistič doplní Task 2).
  - Kabely `cyky_3x4` („CYKY-J 3x4“, 4.0 mm², 65 Kč/m) a `cyky_3x6` („CYKY-J 3x6“, 6.0 mm², 95 Kč/m).
  - Všechna místa s `match dn["type"]` na `"breaker_b10", "breaker_b16"` (circuit_builder build i display_name, diagnostics `_graph`, detail_controller `_din_label`, editor_controller `toggle_din`) rozhodují podle `Catalog.din(type)["kind"]`. `display_name` jističe = katalogový název (+ „(2)“ při více stejných).

UI:
- Detail rozvodnice, nabídka přístrojů: řádek „Jistič B:“ s malými tlačítky B6 B10 B13 B16 B20 B25 B32 a řádek „Jistič C:“ s C10 C16 C20 (tlačítka vedle sebe, výška 48 px), místo jednoho tlačítka na typ.
- Levý panel: kabely 3×4 a 3×6 přidej tak, aby Kleště a Smazat zůstaly bez posouvání vidět (např. kabely po dvou v řadě) — ověř screenshotem `-- --shot editor_demo`.

- [ ] **Step 1: Failing testy**
  - `tests/sim/test_breaker.gd::test_c_curve_holds_at_six_times`: `Breaker.new("b", 16.0, SimConstants.BREAKER_MAGNETIC_MULT_C)`, `current = 100.0` → `check_magnetic() == false`; `current = 160.0` → `true`.
  - `test_b_curve_trips_at_six_times`: výchozí Breaker 16 A, `current = 100.0` → `true`.
  - `tests/model/test_catalog_din.gd`: `din_types("breaker")` má 10 prvků v pořadí z Interfaces; každý typ z `_DIN` má `kind` a `modules`; `din("breaker_c16")["curve"] == "C"`, `["rating"] == 16.0`; `cable("cyky_3x4")["section"] == 4.0`.
  - `tests/editor/test_breaker_range.gd::test_c16_breaker_in_circuit`: `insert_typical_panel()`, přidej `breaker_c16` napojený propojkou z výstupu chrániče, zásuvka se zkratem L–N na kabelu 2,5 → po `tick` vypne magneticky jen když proud ≥ 160 A (ověř `Breaker.magnetic_mult == 10.0` v sestaveném obvodu a že `CircuitBuilder.display_name` vrací „Jistič C16“).
  - `test_existing_save_types_still_build`: model s `breaker_b10`, `breaker_b16`, `rcd`, `main_switch` se sestaví a `toggle_din` je přepíná jako dřív.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; screenshoty `-- --shot editor_demo` a `-- --shot detail_panel` prohlédni (nabídka jističů čitelná, levý panel bez posouvání).
- [ ] **Step 5:** Commit `feat: breaker range B/C and 4, 6 mm² cables`.

---

### Task 2: Chráničojistič

**Files:**
- Modify: `src/model/catalog.gd`, `src/model/circuit_builder.gd`, `src/editor/editor_controller.gd`, `src/editor/diagnostics.gd`, `src/editor/detail_controller.gd`, `src/editor/event_text.gd` (jen pokud jména událostí potřebují), `scenes/editor/detail_view.gd`, `scenes/editor/inspector.gd`
- Test: `tests/editor/test_rcbo.gd`

**Interfaces:**
- Consumes: `kind`, `din_types`, `din_short`, `Breaker(…, magnetic_mult)` z Task 1.
- Produces:
  - Typy `rcbo_b10`, `rcbo_b16`, `rcbo_b20`: `kind "rcbo"`, `curve "B"`, `rating`, `residual 0.03`, `modules 2`, terminály `["L_in", "L_out", "N_in", "N_out"]`, prefix `"rb10_"`…, cena 1100 Kč, název „Chráničojistič B16/30 mA“, `din_short` „FI/B16“.
  - Sestavení: `Rcd` s id `<din>` (svorky `<din>.L_in` … jako u chrániče, ale `<din>.L_out` se nepřipojí ven) a `Breaker` s id `<din>.b`: `panel/<din>/L_in → <din>.L_in`, `<din>.L_out → <din>.b.in`, `<din>.b.out → panel/<din>/L_out`, N přímo přes `Rcd`.
  - `EditorController.toggle_din(rcbo)`: když je zapnutý (Rcd i Breaker sepnuté) → vypne oba; jinak zapne oba. `device_state(rcbo)` → `{"closed": rcd.closed and b.closed, "current": b.current, "heat": b.heat_ratio(), "residual": rcd.residual}`.
  - `CircuitBuilder.display_name` vrací pro `<din>` i `<din>.b` název chráničojističe (s „(2)“ při více stejných).
  - Diagnostika: v `_graph` hrana L `L_in–L_out` (otevřená, když Rcd nebo Breaker rozepnut, `el = <din>`, `kind` jističe) a hrana N. `circuit_of` vrací `<din>` chráničojističe. `breaker_reach(ctl, rcbo)` začíná v `"panel/<din>/L_out"`; `breakers_of` zahrnuje chráničojističe. Věty „vypnutý jistič“ / „vybavený chránič“ musí pro chráničojistič dávat smysl (např. „Chráničojistič B16 je vypnutý.“).
  - Inspektor rozvodnice: chráničojistič má řádek se stavem a tlačítko „Ukázat okruh“ jako jistič.
  - Detail: modul široký dva moduly se štítkem „FI/B16“ a pákou; nabídka má řádek „Chráničojistič:“ s B10 B16 B20.

- [ ] **Step 1: Failing testy** (stavba: `insert_typical_panel()` + chráničojistič `rcbo_b16` napájený propojkami L z `hv` výstupu L a N z `hv` výstupu N — tj. vedle hlavního chrániče, ne za ním; kuchyňská zásuvka na něm kabelem 3×2,5; hallway na B10 přes `AcceptanceBuilder.build_hallway()`):
  - `test_faulty_washer_trips_only_rcbo`: vadná pračka v zásuvce za chráničojističem → po `tick` je `device_state(rcbo)["closed"] == false`, hlavní chránič `closed == true`, světlo chodby po zapnutí vypínače svítí.
  - `test_rcbo_overload_trips_thermally`: konvice + přímotop + pračka (~26 A) za `rcbo_b16` → do 30 min simulace (`tick` s velkým dt po krocích) vypne; samotná konvice + přímotop ne.
  - `test_rcbo_toggle_and_reclose`: `toggle_din` vypne, znovu zapne, zásuvka má napětí.
  - `test_diagnostics_names_rcbo`: po vybavení `Diagnostics.explain(ctl, zásuvka)` obsahuje „Chráničojistič“; `Diagnostics.circuit_of(ctl, zásuvka) == rcbo id`; `breaker_reach(ctl, rcbo)["devices"]` obsahuje zásuvku a ne světlo chodby.
  - `test_rcbo_save_load_roundtrip`: `SaveFile` uložení a načtení zachová typ a stav vypnuto.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; screenshot `-- --shot detail_panel` (přidej do něj chráničojistič) — modul čitelný.
- [ ] **Step 5:** Commit `feat: RCBO (chráničojistič) with per-circuit residual protection`.

---

### Task 3: Elektroměr

**Files:**
- Modify: `src/sim/sim_constants.gd`, `src/editor/editor_controller.gd`, `src/editor/save_file.gd`, `scenes/editor/bottom_bar.gd`, `scenes/editor/inspector.gd`, `scenes/editor/detail_view.gd`
- Test: `tests/editor/test_meter.gd`

**Interfaces:**
- Produces:
  - `SimConstants.ENERGY_PRICE: float = 6.0` (Kč/kWh).
  - `EditorController.meter_kwh: float` (celková spotřeba), `func meter_power() -> float` (okamžitý příkon ve W = napětí zdroje × proud L zdroje `GridSource.current_l`, ≥ 0), `func meter_cost() -> float` (= `meter_kwh * ENERGY_PRICE`).
  - V `tick(real_dt)`: `meter_kwh += meter_power() * sim_dt / 3_600_000.0`, kde `sim_dt` je stejný krok, jaký dostal simulátor (0 při pauze). Pokud `sim.step` dělí krok na podkroky, stačí příkon po vyřešení kroku (akceptováno jako přiblížení).
  - Soubor stavby: nový nepovinný klíč `"meter_kwh"` (float). `load_from` ho obnoví (chybí → 0), `new_installation` ho vynuluje. Zpět/Znovu se ho nedotýká. Automatické uložení ho ukládá.
  - Dolní lišta pod časem: „Elektroměr: 2 345 W · 1,234 kWh · 7,40 Kč“ (formát čísel české čárky; jedna řádka, písmo 22).
  - Inspektor rozvodnice a detail rozvodnice nahoře: stejný údaj s nadpisem „Elektroměr“.

- [ ] **Step 1: Failing testy:**
  - `test_meter_counts_kettle`: `build_all()`, konvice v zásuvce zapnutá, `tick(1.0)` při rychlosti 100 → `meter_kwh` ≈ 2200 W·100 s / 3,6e6 ≈ 0,061 kWh (tolerance 10 %, napětí pod zátěží je nižší); `meter_power()` mezi 1900 a 2300.
  - `test_meter_paused`: `paused = true`, `tick(10.0)` → `meter_kwh` beze změny.
  - `test_meter_no_load`: bez spotřebičů a se zhasnutým světlem `meter_power() < 1.0`.
  - `test_meter_saved_and_loaded`: ulož s `meter_kwh = 1.5`, načti do nového řadiče → 1,5; `new_installation()` → 0.
  - `test_meter_cost`: `meter_kwh = 2.0` → `meter_cost() == 12.0`.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; screenshot `-- --shot editor_demo` ukazuje elektroměr v dolní liště.
- [ ] **Step 5:** Commit `feat: electricity meter with cost`.

---

### Task 4: Revizní měření (logika)

**Files:**
- Create: `src/editor/revision.gd`
- Modify: `src/sim/sim_constants.gd`
- Test: `tests/editor/test_revision.gd`

**Interfaces:**
- Consumes: `Instruments` (kopie obvodu, `ohm_refusal`, `supplied_nodes`, formátování), `Diagnostics` (graf a cesta k přístroji), `kind`/`curve`/`rating` z katalogu, chráničojistič z Task 2.
- Produces (`class_name Revision`, všechny `static`, vrací `Dictionary` se shodnými klíči jako `Instruments._res` + `"pass": bool` a `"verdict": String`):
  - Konstanty: `LOOP_TEST_R: float = 10.0` (Ω, zátěž měřicího pulzu), `INSULATION_TEST_VOLTAGE: float = 500.0`, `INSULATION_MIN: float = 1.0e6` (Ω), `RCD_TEST_CURRENT: float = 0.03` (A), `RCD_TRIP_TIME: float = 0.025` (s, zobrazovaný čas vybavení), `TOUCH_VOLTAGE_LIMIT: float = 50.0` (V).
  - `static func loop_impedance(ctl: EditorController, l_point: String, pe_point: String) -> Dictionary` — na kopii obvodu se stejným stavem: `U0` = napětí L–PE bez zátěže, `U1` = s rezistorem `LOOP_TEST_R` mezi body; `Zs = LOOP_TEST_R * (U0 - U1) / U1`. Ochrana = první jistič nebo chráničojistič na cestě fáze z `panel/supply.L` k `l_point` (cesta z Diagnostics); `Ia = magnetic_mult * rating` (B 5×, C 10×); `pass = Zs * Ia <= NOMINAL_VOLTAGE`; `verdict` např. „Zs 1,23 Ω ≤ 2,88 Ω — Jistič B16 při zkratu vypne včas.“ nebo „Zs 4,1 Ω > 2,88 Ω — jistič by při poruše nevypnul včas.“ Když je na cestě chránič, přidá větu, že chránič chrání i při vyšší impedanci. Odmítnutí s textem: bod bez napětí („Bez napětí — smyčku změříš jen na zapnutém okruhu.“), U0 < `TESTER_THRESHOLD`, žádná ochrana na cestě.
  - `static func insulation(ctl: EditorController, point: String, pe_point: String) -> Dictionary` — odmítne pod napětím (stejně jako ohmmetr); jinak odpor mezi bodem a PE na kopii bez zdroje a zemních cest (jako `Instruments.ohmmeter`), zobrazený v MΩ (`"> 999 MΩ"` pro rozpojeno). `pass = R >= INSULATION_MIN`; `verdict` „Izolace v pořádku (min. 1 MΩ).“ / „Izolace je špatná — mezi fází a PE něco vede (vadný spotřebič?).“
  - `static func rcd_test(ctl: EditorController, l_point: String, pe_point: String) -> Dictionary` — chránič = první `Rcd` nebo chráničojistič na cestě fáze k `l_point`; bez chrániče `pass = false`, „Okruh není za chráničem.“. Na kopii obvodu vstříkne `RCD_TEST_CURRENT` z `l_point` do `pe_point` (proudový zdroj nebo rezistor `U0/RCD_TEST_CURRENT`) a ověří reziduální proud chrániče ≥ jeho `residual_a`; dotykové napětí `Uc` = napětí `pe_point` vůči `LOCAL_EARTH` při testu. Úspěch: `pass = true`, text „Vybavil za 25 ms“, `"touch_voltage"`, a **v živé simulaci vybaví chránič** (`trip()` na `Rcd` prvku, zaznamená událost přes `ctl.record_events` jako `RCD_TRIP`). PE nezapojené (žádný proud) → `pass = false`, „Nevybavil — testovací proud nemá kudy téct, chybí PE?“. `Uc > TOUCH_VOLTAGE_LIMIT` → `pass = false` s vysvětlením.
- Body se zadávají jako body modelu nebo konce vodičů, stejně jako u ostatních přístrojů (`point_label` pro texty).

- [ ] **Step 1: Failing testy** (`AcceptanceBuilder.build_all()`, body zásuvky `k1/L`, `k1/PE`):
  - `test_loop_ok_on_kitchen_socket`: `pass == true`, `value` mezi 0,4 a 2,88 Ω, `verdict` obsahuje „B16“.
  - `test_loop_fails_on_long_thin_circuit`: zásuvka na `breaker_c20` přes dlouhý kabel 1,5 mm² (cesta s body ≥ 60 m) → `pass == false`.
  - `test_loop_refuses_dead`: vypnutý B16 → `ok == false`, text obsahuje „Bez napětí“.
  - `test_insulation_ok_and_faulty`: vypnutý B16, prázdné zásuvky → `pass == true`; vadná pračka zapojená → `pass == false`.
  - `test_insulation_refuses_live`: zapnutý okruh → `ok == false`.
  - `test_rcd_test_trips_real_rcd`: `pass == true`, po testu je chránič v `ctl.sim.circuit` rozepnutý a v `ctl.events` je `RCD_TRIP`.
  - `test_rcd_test_without_pe`: zásuvka bez zapojené PE žíly → `pass == false`, text obsahuje „PE“; chránič zůstal zapnutý.
  - `test_rcd_test_not_behind_rcd`: okruh napájený z hlavního vypínače mimo chránič → `pass == false`, „není za chráničem“.
  - `test_rcd_test_rcbo`: zásuvka za chráničojističem → `pass == true` a vybavil jen chráničojistič.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`.
- [ ] **Step 5:** Commit `feat(editor): revision measurements — loop impedance, insulation, RCD test`.

---

### Task 5: Revizní přístroj v detailu

**Files:**
- Modify: `src/editor/detail_controller.gd`, `scenes/editor/detail_view.gd`, `scenes/editor/meter_display.gd`, `scenes/editor/editor.gd`
- Test: `tests/editor/test_revision_mode.gd`

**Interfaces:**
- Consumes: `Revision.loop_impedance / insulation / rcd_test` (Task 4).
- Produces:
  - `DetailController.DetailMode.REVISION` (klávesa R v `DETAIL_MODE_KEYS`), `var revision_test: int` s `enum RevisionTest { LOOP, INSULATION, RCD }` a `func set_revision_test(t: int)`.
  - V režimu REVISION se sbírají dva hroty jako u voltmetru (první L nebo měřený bod, druhý PE); po druhém hrotu se spustí vybraný test. Výsledek v `reading` jako u ostatních přístrojů; LOOP a INSULATION se obnovují při změně `state_signature` (jako ohmmetr), RCD test se spouští jen kliknutím (vybaví chránič) a znovu se nespustí sám.
  - UI: nové tlačítko režimu „Revize (R)“ vedle ostatních; v panelu přístroje tři přepínací tlačítka „Smyčka L–PE“, „Izolace 500 V“, „Test chrániče“; displej ukazuje hodnotu velkým písmem a pod ní `verdict` zeleně (`pass`) nebo červeně.
  - Screenshot `--shot detail_revision`: `build_all()`, detail zásuvky k1, změřená smyčka L–PE.

- [ ] **Step 1: Failing testy** (`DetailController` nad `build_all()`):
  - `test_revision_loop_two_probes`: `set_mode(REVISION)`, `set_revision_test(LOOP)`, `probe("k1/L")`, `probe("k1/PE")` → `reading["pass"] == true`.
  - `test_revision_rcd_runs_once`: `RCD` test → chránič vybavil; další `refresh_reading()` test nespustí znovu (počet `RCD_TRIP` událostí zůstane 1).
  - `test_revision_switching_test_clears_probes`: změna testu vyčistí hroty a `reading`.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; `-- --shot detail_revision` prohlédni (hodnota a verdikt čitelné, tlačítka se vejdou).
- [ ] **Step 5:** Commit `feat(editor): revision instrument mode in the detail view`.
