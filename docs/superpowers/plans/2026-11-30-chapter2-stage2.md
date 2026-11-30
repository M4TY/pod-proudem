# Kapitola 2, etapa 2 — tlačítka, schodišťový automat, impulzní relé

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** A wall push-button and two DIN relays (staircase timer, impulse relay) that the simulation drives, plus two Chapter 2 jobs that use them.

**Architecture:** A press is an instant pulse: `use_device(button)` closes the button's contact, the simulator settles (relays read their coil voltage in `on_solved` and change state), then the contact opens and the simulator settles again — independent of game speed or pause. Relays are `Element`s with a contact branch and a high-resistance coil. `Element.advance(dt)` (new, no-op by default) lets the staircase timer count down in `Simulator._integrate`. `Simulator._settle` re-solves while any element's version changed during `on_solved`.

**Spec:** `docs/superpowers/specs/2026-11-30-chapter2-design.md` (etapa 2 row). Builder calls for this stage:
- Button `button` (Tlačítko, wall, terminals `L`, `1`, 110 Kč), normally open, drawn as a switch square with a dot.
- Staircase timer `stair_timer` (Schodišťový automat, DIN, 1 module, 650 Kč): terminals `L_in`, `N_in` (top), `3` (trigger from buttons), `out` (to lights) (bottom). Coil 3–N_in; a pulse starts `STAIR_TIME = 120 s` of light; the module lever is a manual "trvale zapnuto" switch? — no: no lever, status window shows remaining time.
- Impulse relay `impulse_relay` (Impulzní relé, DIN, 1 module, 550 Kč): terminals `A1`, `1` (top), `A2`, `2` (bottom). Coil A1–A2, contact 1–2 toggles on every rising edge.
- Coil: 10 kΩ resistor; coil "energised" when |V| ≥ 150 V.

## Tasks

### Task 1: Simulator hooks + relay elements
Files: `src/sim/element.gd` (`advance(dt)`), `src/sim/simulator.gd` (`_integrate` calls `advance`; `_settle` loops while version sum changed), `src/sim/elements/relay.gd` (`class_name Relay`, kinds IMPULSE / TIMER), `Simulator.copy_state` carries relay state and remaining time. Test `tests/sim/test_relay.gd`: impulse toggles once per pulse (pulse = close, settle, open, settle); timer lights for 120 s then opens; copy_state keeps a running timer.

### Task 2: Button and DIN relays in the game
Files: catalog (button device; DIN `stair_timer`, `impulse_relay`), circuit_builder, editor_controller (`use_device` presses a button = pulse; `toggle_din` ignores relays; `device_state` for relays: on, remaining), plan_view marker + label (`T`), toolbar (row with Tlačítko), inspector, 3D mesh (switch plate with a round button), detail_view menu buttons + `_short` labels, panel_drawing (relay module: no lever, status window "ZAP 1:45" / "VYP"). Test `tests/editor/test_buttons.gd`: two buttons in parallel on a stair timer light the lamp, it goes dark after 120 s of sim time; three buttons on an impulse relay toggle a lamp on/off.

### Task 3: Jobs
Requirement `light_buttons {room, buttons, relay: "stair_timer"|"impulse_relay"}`: the room's light is controlled only via the relay; pressing each button in the room (≥ buttons) changes the light as the relay should (timer: on, then off after STAIR_TIME + 5 s; impulse: each press toggles). Jobs in ch2 after `boiler_spd`:
- `garage_timer` „Světlo v garáži na automat“: two buttons (both garage doors) and a stair timer. Fault: the garage light circuit is on B20 with 3×1,5 (cable check).
- `workshop_impulse` „Světlo v dílně ze tří míst“: three buttons on an impulse relay. Fault: the dílna light has no PE.
Tests: start fails on the fault, a reference build passes.

### Task 4: README + screenshots, commit.
