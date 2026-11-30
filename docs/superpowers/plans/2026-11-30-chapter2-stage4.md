# Kapitola 2, etapa 4 — podružná rozvodnice a chata

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans.

**Goal:** A second panel (sub-panel) fed by a cable from the main panel, with its own DIN rail and N / PE bars, a new map "Chata", and a Chapter 2 job built around it.

**Architecture:** Any device whose catalog entry has `"din_rail": true` (panel, subpanel) owns `din`. DIN ids stay unique per installation, so `Installation.din_owner(din_id) -> String` finds the device and `Installation.all_din() -> Array[Dictionary]` (`{"owner", "dn"}`) replaces the loops over `devices[PANEL_ID].din`. Points are `<owner>/<din>/<terminal>` and `<owner>/bar.N|bar.PE`. Only the main panel has the grid, meter and supply fuse. The sub-panel has no supply terminals: the incoming L lands on a DIN input (normally its main switch), N on its N bar, PE on its PE bar.

**Spec:** `docs/superpowers/specs/2026-11-30-chapter2-design.md` (etapa 4).

## Global constraints
- The main panel keeps id `panel` and all its point names; old saves load unchanged.
- `add_din(type, owner := PANEL_ID)` and the other DIN methods take an optional owner; callers that pass nothing behave as before.

## Tasks
1. **Model + sim.** Catalog `subpanel` (Podružná rozvodnice, wall, 900 Kč, terminals `bar.N`, `bar.PE`, `din_rail`). `Installation`: owner parameter on `add_din/remove_din/move_din/...`, `din_owner`, `all_din`, `points_of` for a subpanel. `CircuitBuilder`: DIN devices for every owner; grid/meter/fuse only for `panel`; `display_name` per owner. `InstallationIO` saves `din` of any owner. Tests: a sub-panel with main switch + B16 fed by 3×6 from the main B32 lights a socket; save/load round trip; old save loads.
2. **Controller, diagnostics, checker.** Replace `devices[PANEL_ID].din` loops with `all_din()` in editor_controller (`toggle_din`, `device_state`), diagnostics (`_graph`, `breakers_of`, `breaker_reach`, `panel_faults`), revision, instruments, job_checker (`_is_breaker` loops, `_own_breaker`, `_rcd_problem`, `_cable_problem`, `_spd_ok`, relays). Tests: a breaker in the sub-panel is found by `breakers_of`; the RCD in the sub-panel protects its sockets for `_rcd_problem`; loop impedance through both panels.
3. **UI.** Detail view for a sub-panel (same rail drawing, no meter / supply / main fuse, bars named), inspector DIN list, toolbar entry, plan marker (smaller panel symbol, label `RP`), 3D mesh (smaller panel). Screenshots checked.
4. **Map + job.** Map `cabin` (Chata): house hallway with the main panel, a 30 m garden, chata with Pokoj and Kuchyňka. Job `cabin` „Chata s vlastním rozvaděčem“ (ch2, last): sub-panel in the chata fed from the main panel; lights and sockets in both rooms fed from the sub-panel; `loads_run` in Kuchyňka (kettle + heater, drop ≤ 3 %). Requirement `fed_from_subpanel {rooms}`: every light / socket in the rooms is fed from a breaker inside a sub-panel. Fault in the start: the sub-panel is already hung and fed, but the feed's PE core is loose at the sub-panel. Tests: start fails on PE, reference passes, sockets fed straight from the main panel fail `fed_from_subpanel`.
5. README, final review, merge question.
