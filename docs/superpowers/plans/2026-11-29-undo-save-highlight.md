# Zpět, ukládání a zvýraznění okruhů — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hráč může vracet úpravy (Zpět/Znovu), ukládat a načítat stavbu (i automaticky) a vidí, co napájí který jistič.

**Architecture:** Jedna serializace modelu (`InstallationIO`) slouží souborům i historii Zpět. Historie je ve `EditorController` a zaznamenává snímky podle `inst.revision`, takže zachytí úpravy z půdorysu i z detailu bez zásahu do jednotlivých akcí. Nahrazení modelu jde vždy přes `Installation.assign_from()`, takže reference z UI zůstávají platné. Zvýraznění okruhu je topologický dosah z výstupu jističe v grafu z `Diagnostics`.

**Tech Stack:** Godot 4.7.2, GDScript se statickými typy, vlastní headless runner `bash tests/run.sh`.

**Spec:** `docs/superpowers/specs/2026-11-28-elektro-game-design.md` (akceptační test bod 7 „Uložit a načíst stavbu“; rozdělení plánů bod 5 „Ukládání, čas a UI“).

## Global Constraints

- Godot 4.7.2 (`/Applications/Godot.app/Contents/MacOS/Godot`), GDScript se statickými typy všude (`var x: int`, návratové typy).
- `src/` neobsahuje uzly (Node) ani UI; `scenes/` jen kreslí a předává vstup řadiči.
- Všechny texty pro hráče česky přes `tr()` (ve statických funkcích `TranslationServer.translate`).
- UI velké: výchozí písmo 22 (`UI_FONT_SIZE`), tlačítka min. 48 px vysoká.
- Testy: `bash tests/run.sh` musí skončit `N tests, 0 failed`. Nové testy patří do `tests/model/` nebo `tests/editor/` (runner je najde rekurzivně).
- Jména svorek a konců beze změny: body `"<dev>/<term>"`, `"panel/<din>/<term>"`, `"panel/bar.N|bar.PE|supply.L|supply.PEN"`, konce `"<wire>/a|b"`.
- Screenshoty: `-- --shot <název>` v `scenes/editor/editor.gd`; režim screenshotu nesmí číst ani zapisovat automatické uložení.
- Commity končí řádkem `Co-Authored-By: <tvůj model> <noreply@anthropic.com>`.

## Review Focus

1. Poškozený, ručně upravený nebo cizí soubor (špatný JSON, jiná verze, vodič na neexistující bod) → česká chybová hláška, aktuální stavba zůstane netknutá, žádný pád. Test v Task 1 a Task 2.
2. Zpět odstraní prvek, jehož detail je otevřený → detail se zavře, výběr se vyčistí, žádný pád. Test v Task 3.
3. Zpět po „Nová stavba“ nebo po načtení souboru vrátí předchozí stavbu. Test v Task 3 a Task 4.
4. Id vydaná po Zpět nesmí kolidovat s id zrušeného prvku (jinak nový prvek zdědí stav vypínače). Test v Task 3.
5. Poškozené automatické uložení při startu → start s prázdnou výchozí stavbou a hláškou, žádný pád; screenshot režim automatické uložení ignoruje. Test v Task 4.

---

### Task 1: Serializace modelu (InstallationIO + assign_from)

**Files:**
- Create: `src/model/installation_io.gd`
- Modify: `src/model/installation.gd` (přidat `assign_from`)
- Test: `tests/model/test_installation_io.gd`

**Interfaces:**
- Produces:
  - `class_name InstallationIO`, `const FORMAT_VERSION: int = 1`
  - `static func to_dict(inst: Installation) -> Dictionary` — jen JSON typy (String, float, int, bool, Array, Dictionary). Vector2 jako `[x, y]`, Color jako `color.to_html()`.
  - `static func from_dict(d: Dictionary) -> Dictionary` — vrací `{"ok": bool, "inst": Installation, "error": String}`; při chybě `inst == null` a `error` je česká věta.
  - `Installation.assign_from(other: Installation) -> void` — převezme devices, cables, wires, connections a plan z `other` (hluboká kopie není nutná, `other` se dál nepoužívá); `_counters` = pro každý klíč maximum z vlastního a `other`; `revision` = `max(revision, other.revision) + 1`.

Obsah slovníku: `{"version": 1, "plan": "kitchen_hallway", "devices": [...], "cables": [...], "wires": [...], "connections": {end: point}, "counters": {...}}`. Zařízení: `id, type_id, position, wagos, din, appliance`. Kabel: `id, type_id, from_device, to_device, path, wire_ids`. Vodič: `id, section, color, length, cable_id`. JSON vrací čísla jako float — `from_dict` převádí počitadla na int.

`from_dict` ověřuje a odmítá s hláškou: chybějící klíč, `version` ≠ 1 („Soubor je z jiné verze hry.“), neznámý `plan`, neznámý typ prvku/kabelu/DIN/WAGO v `Catalog`, kabel odkazující na neexistující prvek nebo vodič, spojení z neexistujícího konce nebo do bodu, který `points_of()` daného prvku nezná, chybějící rozvodnice `panel`.

- [ ] **Step 1: Napiš failing testy** v `tests/model/test_installation_io.gd`:
  - `test_round_trip_acceptance_build`: `AcceptanceBuilder.new(ctl).build_all()` na `EditorController.new(Installation.new_default())`; `JSON.parse_string(JSON.stringify(InstallationIO.to_dict(inst)))` → `from_dict` → `ok == true`; znovu `to_dict` se rovná původnímu (porovnej `JSON.stringify` obou); `total_price()` shodná; `CircuitBuilder.build()` obou má stejnou množinu id prvků.
  - `test_round_trip_keeps_counters`: po načtení `add_device("socket", …)` nevydá id, které už v modelu je.
  - `test_rejects_wrong_version`, `test_rejects_unknown_device_type`, `test_rejects_connection_to_unknown_point`, `test_rejects_missing_panel`, `test_rejects_cable_to_missing_device`: každý `ok == false`, `inst == null`, `error` neprázdný.
  - `test_assign_from_keeps_reference_and_bumps_revision`: `a.assign_from(b)` → `a` má zařízení `b`, `a.revision > ` obě původní revize, počitadla jsou maximum.
- [ ] **Step 2:** `bash tests/run.sh` → nové testy FAIL (třída neexistuje).
- [ ] **Step 3:** Implementuj `InstallationIO` a `assign_from`.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`.
- [ ] **Step 5:** Commit `feat(model): installation serialization and assign_from`.

---

### Task 2: Soubor stavby (SaveFile) se stavem přepínačů

**Files:**
- Create: `src/editor/save_file.gd`
- Modify: `src/editor/editor_controller.gd` (přidat `save_to`, `load_from`, `new_installation`)
- Test: `tests/editor/test_save_file.gd`

**Interfaces:**
- Consumes: `InstallationIO.to_dict/from_dict`, `Installation.assign_from` (Task 1).
- Produces:
  - `class_name SaveFile`, `const FORMAT: String = "elektro-game-save"`, `const EXTENSION: String = "elektro"`
  - `static func switching_state(circuit: Circuit) -> Dictionary` — id prvku → stav: SwitchElement `{"state": [bool…]}`, Breaker a Rcd `{"closed": bool}`, Load `{"on": bool}`. Oteplení a poškození se neukládají.
  - `static func apply_switching(circuit: Circuit, state: Dictionary) -> void` — neznámá id a špatné tvary tiše přeskočí.
  - `static func write(path: String, inst: Installation, circuit: Circuit) -> String` — `""` = OK, jinak česká chyba. Obsah `{"format": FORMAT, "installation": InstallationIO.to_dict(inst), "switching": switching_state(circuit)}` jako odsazený JSON.
  - `static func read(path: String) -> Dictionary` — `{"ok", "inst", "switching", "error"}`; chyby: soubor neexistuje, není JSON, `format` nesedí, chyba z `from_dict`.
  - `EditorController.save_to(path: String) -> bool` — při chybě nastaví `message`, při úspěchu `message = tr("Uloženo.")`.
  - `EditorController.load_from(path: String) -> bool` — při chybě `message` = chyba a model se nezmění. Při úspěchu `inst.assign_from(loaded)`, pak **nový** `Simulator` z `CircuitBuilder.build(inst)` (oteplení ani poškození se nepřenáší ze staré stavby), `apply_switching`, vyčistí `events`, `selected`, `detail_device`, kleště a rozpracovaný kabel; `message = tr("Načteno.")`.
  - `EditorController.new_installation() -> void` — totéž s `Installation.new_default()` bez stavu přepínačů; `message = tr("Nová stavba.")`.
  - `EditorController.model_epoch: int` — zvýší se při každém nahrazení modelu (`load_from`, `new_installation`, později undo/redo). DetailView podle něj zahodí sondy a rozpracovaný výběr konce.

- [ ] **Step 1: Failing testy** (soubory zapisuj do `user://test_save_*.elektro` a na konci smaž):
  - `test_save_and_load_restores_lights_and_breakers` (akceptační bod 7): `build_all()` (hlavní vypínač už zapíná), přepni vypínač chodby a vypni jeden jistič; `save_to`; nový `EditorController.new(Installation.new_default())`, `load_from` → `true`; po `tick(0.0)` mají všechna světla stejné `device_state(...)["lit"]` a všechny DIN stejné `closed` jako před uložením.
  - `test_load_resets_heat`: zahřej jistič (`Breaker.heat` > 0 v původním řadiči), ulož, načti do stejného řadiče → `heat == 0`.
  - `test_load_broken_file_keeps_model`: soubor s textem `"{nesmysl"` → `load_from == false`, `message` neprázdná, `inst.revision` a počet zařízení beze změny.
  - `test_load_foreign_format`: platný JSON `{"format": "jiny"}` → `false`.
  - `test_load_missing_file`: neexistující cesta → `false`.
  - `test_new_installation_clears_and_bumps_epoch`: po `new_installation()` je jen rozvodnice, `detail_device == ""`, `model_epoch` vzrostl.
  - `test_apply_switching_ignores_unknown_ids`: stav s neznámým id a se `state` špatné délky → bez pádu, ostatní stavy aplikované.
- [ ] **Step 2:** `bash tests/run.sh` → nové testy FAIL.
- [ ] **Step 3:** Implementuj `SaveFile` a tři metody řadiče.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`.
- [ ] **Step 5:** Commit `feat(editor): save and load installation files`.

---

### Task 3: Zpět / Znovu v řadiči

**Files:**
- Modify: `src/editor/editor_controller.gd`
- Test: `tests/editor/test_undo.gd`

**Interfaces:**
- Consumes: `InstallationIO`, `assign_from`, `model_epoch` (Task 1–2).
- Produces:
  - `const UNDO_LIMIT: int = 100`
  - `func checkpoint() -> void` — když `inst.revision` ≠ revize posledního snímku, uloží předchozí snímek (`InstallationIO.to_dict`) na zásobník Zpět, vyprázdní zásobník Znovu a vezme nový snímek. Volá se na začátku `tick()`, `undo()`, `redo()`, `save_to()`. Úpravy mezi dvěma checkpointy tvoří jeden krok.
  - `func undo() -> bool`, `func redo() -> bool` — `false`, když není kam. Model se obnoví přes `inst.assign_from(InstallationIO.from_dict(snapshot)["inst"])`; simulátor se **nepřestavuje od nuly** (stav přepínačů a oteplení se přenese běžným `_sync`/`replace_circuit`). Zvýší `model_epoch`. Pokud `selected`, `detail_device`, `cable_from` nebo `clamp_target` po obnově neexistuje, vyčistí je. `message = tr("Vráceno.")` / `tr("Znovu provedeno.")`.
  - `func can_undo() -> bool`, `func can_redo() -> bool`.
  - Zpět nikdy nedá ránu (je to vrácení času, ne práce rukou).
  - `load_from` a `new_installation` jdou přes `assign_from`, takže je checkpoint zachytí a dají se vrátit.

Počitadla id zůstávají monotónní díky `assign_from` (maximum), takže prvek přidaný po Zpět dostane nové id.

- [ ] **Step 1: Failing testy:**
  - `test_undo_redo_place_device`: polož zásuvku, `undo()` → zásuvka zmizí, `redo()` → je zpět se stejným id.
  - `test_undo_wire_connection_from_detail`: `DetailController` zapojí žílu; `undo()` → `inst.connections` bez toho konce.
  - `test_new_edit_clears_redo`: polož, undo, polož jinou → `can_redo() == false`.
  - `test_undo_closes_detail_of_removed_device`: polož krabici, `open_detail(id)`, `undo()` → `detail_device == ""`, `selected == ""`.
  - `test_undo_new_installation_and_load`: `build_all()`, `new_installation()`, `undo()` → zařízení z `build_all` jsou zpět; totéž po `load_from` jiné stavby.
  - `test_ids_not_reused_after_undo`: polož vypínač (id X), přepni ho, `undo()`, polož vypínač znovu → id ≠ X.
  - `test_undo_limit`: 105 úprav s `checkpoint()` mezi nimi → nejvýš 100× `undo() == true`.
  - `test_undo_on_empty_history`: čerstvý řadič → `undo() == false`, žádná změna.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`.
- [ ] **Step 5:** Commit `feat(editor): undo and redo of installation edits`.

---

### Task 4: UI — Stavba (Nová / Otevřít / Uložit), Zpět/Znovu a automatické uložení

**Files:**
- Modify: `scenes/editor/editor.gd`, `scenes/editor/toolbar.gd`, `scenes/editor/detail_view.gd`, `src/editor/editor_controller.gd`
- Test: `tests/editor/test_autosave.gd`

**Interfaces:**
- Consumes: `save_to`, `load_from`, `new_installation`, `undo`, `redo`, `can_undo`, `can_redo`, `model_epoch`.
- Produces:
  - `const AUTOSAVE_PATH: String = "user://autosave.elektro"`, `const AUTOSAVE_DELAY: float = 2.0` (s) v `EditorController`.
  - `func autosave_tick(real_dt: float, path: String) -> bool` — vrací `true`, když právě uložil: model se od posledního automatického uložení změnil a od poslední změny uplynulo aspoň `AUTOSAVE_DELAY` reálných sekund. Zápis přes `SaveFile.write`; chyba jen do `message`.
  - `func restore_autosave(path: String) -> void` — když soubor existuje, `load_from(path)`; po úspěchu `message = tr("Pokračuješ v uložené stavbě.")`, po chybě nová výchozí stavba a `message = tr("Automatické uložení je poškozené, začínáš znovu.")`. Obnovení se nezapíše do historie Zpět (historie začíná po něm).

UI:
- Nahoře v levém panelu sekce **Stavba**: tlačítka „Nová“, „Otevřít…“, „Uložit…“ a řada „↶ Zpět“ „↷ Znovu“ (vypnutá, když `can_undo()`/`can_redo()` je false). Ikony nejsou nutné, výška 48 px.
- Otevřít/Uložit: `FileDialog` s `use_native_dialog = true`, `access = ACCESS_FILESYSTEM`, filtr `"*.elektro ; Stavba ElektroGame"`, výchozí složka `OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)`. „Nová“ se neptá (dá se vrátit Zpět).
- Zkratky (`is_command_or_control_pressed()`): ⌘Z Zpět, ⌘⇧Z Znovu, ⌘S Uložit…, ⌘O Otevřít…, ⌘N Nová. Zpět/Znovu fungují i v otevřeném detailu.
- `editor.gd`: při startu (mimo `--shot`) `restore_autosave(AUTOSAVE_PATH)`; v `_process` volá `autosave_tick` (mimo `--shot`); při `NOTIFICATION_WM_CLOSE_REQUEST` uloží okamžitě.
- `detail_view.gd`: když se `ctl.model_epoch` změní, zavolá `dc.clear_probes()` a zahodí rozpracovaný výběr konce vodiče.
- Hláška `ctl.message` (Uloženo, Načteno, chyby) se zobrazuje tam, kde se dnes zobrazují ostatní hlášky.

- [ ] **Step 1: Failing testy** v `tests/editor/test_autosave.gd` (cesty `user://test_autosave_*.elektro`, na konci smazat):
  - `test_autosave_waits_for_delay`: změna modelu, `autosave_tick(1.0, p) == false`, další `autosave_tick(1.5, p) == true`, soubor existuje; další tick bez změny `false`.
  - `test_restore_autosave_roundtrip`: ulož stavbu, nový řadič, `restore_autosave(p)` → zařízení obnovena, `can_undo() == false`.
  - `test_restore_corrupt_autosave`: soubor `"xx"` → jen rozvodnice, `message` obsahuje „poškozené“.
  - `test_restore_missing_autosave`: neexistující cesta → výchozí stavba, `message == ""`.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj řadič a UI.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; screenshot `Godot --path . -- --shot editor_demo` ukazuje sekci Stavba bez překryvů (prohlédni PNG).
- [ ] **Step 5:** Commit `feat(editor): save/open/new, undo buttons, shortcuts and autosave`.

---

### Task 5: Zvýraznění okruhu jističe

**Files:**
- Modify: `src/editor/diagnostics.gd`, `src/editor/editor_controller.gd`, `scenes/editor/plan_view.gd`, `scenes/editor/inspector.gd`, `scenes/editor/editor.gd` (screenshot `circuit_highlight`)
- Test: `tests/editor/test_circuit_highlight.gd`

**Interfaces:**
- Produces:
  - `Diagnostics.breaker_reach(ctl: EditorController, din_id: String) -> Dictionary` → `{"devices": Array[String], "cables": Array[String]}`. Dosah = `_component()` z bodu `"panel/<din_id>/out"` v `_graph(ctl, false)` (bez DIN kontaktů, se všemi kontakty vypínačů bez ohledu na polohu), blokované `BAR_N` a `BAR_PE`. Prvek patří do okruhu, když v dosahu leží některý jeho bod nebo konec vodiče v něm (`_node_device`); rozvodnice se do `devices` nedává. Kabel patří do okruhu, když v dosahu leží konec některé jeho žíly. Pro neznámé id nebo ne-jistič prázdné pole.
  - `Diagnostics.breakers_of(ctl: EditorController, device_id: String) -> Array[String]` — jističe, jejichž dosah obsahuje prvek, v pořadí na DIN liště.
  - `EditorController.highlight_breaker: String = ""` a `func highlight() -> Dictionary` — výsledek `breaker_reach` pro `highlight_breaker`, kešovaný podle `inst.revision` a `highlight_breaker`; `{}` když nic. `highlight_breaker` se vyčistí při Esc, při kliknutí Rukou do prázdna, při nahrazení modelu, nebo když jistič zmizí.

UI:
- Inspektor rozvodnice: u každého jističe tlačítko „Ukázat okruh“ (aktivní stav zvýrazněný; druhé kliknutí zruší).
- Inspektor světla, zásuvky, vypínače a krabice: řádek „Okruh: <display_name jističe>“ (nebo „Okruh: nenapojeno na jistič“) a tlačítko „Ukázat okruh“ pro první jistič.
- Půdorys při aktivním zvýraznění: kabely a prvky mimo okruh kreslí s průhledností 0,25; kabely v okruhu silnější čarou; nahoře nad půdorysem štítek „Okruh: <jistič>“. Barvy stavu kabelu (šedá/zelená/oranžová/červená) zůstávají.
- Screenshot `--shot circuit_highlight`: `build_all()`, hlavní vypínač zapnutý, zvýrazněný jistič B16.

- [ ] **Step 1: Failing testy** (stavba `AcceptanceBuilder.build_all()`):
  - `test_b16_reaches_kitchen_sockets_not_hallway`: zásuvky kuchyně jsou v `devices` dosahu B16, světlo chodby ne; kabely zásuvek v `cables`.
  - `test_b10_reaches_hallway_through_open_switches`: s rozepnutými vypínači chodby obsahuje dosah B10 světlo chodby i všechny tři vypínače (dosah nezávisí na poloze).
  - `test_reach_does_not_cross_neutral_bar`: žádný prvek kuchyně v dosahu B10 (spojení přes lištu N se nepočítá).
  - `test_breakers_of_device`: `breakers_of(zásuvka kuchyně) == [id B16]`; nezapojená zásuvka → `[]`.
  - `test_unknown_breaker_empty`: `breaker_reach(ctl, "nic")` → prázdná pole.
  - `test_highlight_cleared_when_breaker_removed`: `highlight_breaker = b16`, `inst.remove_din(b16)` → `highlight() == {}` a `highlight_breaker == ""`.
- [ ] **Step 2:** `bash tests/run.sh` → FAIL.
- [ ] **Step 3:** Implementuj logiku a UI.
- [ ] **Step 4:** `bash tests/run.sh` → `0 failed`; `Godot --path . -- --shot circuit_highlight` → prohlédni PNG: okruh B16 výrazný, zbytek potlačený.
- [ ] **Step 5:** Commit `feat(editor): highlight what a breaker feeds`.
