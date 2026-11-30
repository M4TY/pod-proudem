# Kapitola 2, etapa 1 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Chapters in the job list and a playable Chapter 2 with three jobs on a new garage plan, using an outdoor socket, a boiler, CYKY 3×10 and a surge protection device.

**Architecture:** Chapters are data in `JobCatalog`; `JobProgress.unlocked` gains the chapter rule; `job_list.gd` gets a chapter switcher. New wall devices become catalog entries plus a small "family" helper (`Catalog.is_socket`) used wherever code special-cases `"socket"`. The SPD is a DIN device with terminals `L_in`, `N_in` (top row) and `PE` (bottom row) so the existing in/out layout holds. New requirement kinds live in `JobChecker`.

**Tech Stack:** Godot 4.7, GDScript, custom TestCase (`bash tests/run.sh`).

**Spec:** `docs/superpowers/specs/2026-11-30-chapter2-design.md`

## Global Constraints

- Chapter 1 job ids and order stay exactly `hall_light, kitchen_sockets, fix_tripping, staircase, fix_pe, flat`; progress.cfg keys stay job ids.
- Single phase only. Czech UI strings through `tr()` / `TranslationServer.translate`.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Full suite green after every task: `bash tests/run.sh` → `N tests, 0 failed`, no `SCRIPT ERROR`.

## Review Focus

1. A save file from before this change (no new types) still loads; a job in progress (`ctl.job_id`) of Chapter 1 still resumes.
2. Clicking the SPD lever area or its inspector DIN button must not crash (`toggle_din` casts to Breaker).
3. Every place that treats `"socket"` specially also treats `"socket_outdoor"` (job checks, appliance, hand, diagnostics, inspector, plan badges).
4. Each Chapter 2 job: its start installation fails the check, a correct build passes; the cheaper wrong cable (3×2,5) fails the voltage-drop job.
5. "Další zakázka" after the last Chapter 1 job goes to Chapter 2 only when Chapter 2 is unlocked.

---

### Task 1: Chapters

**Files:** Modify `src/jobs/job_catalog.gd`, `src/jobs/job_progress.gd`, `scenes/editor/job_list.gd`, `scenes/editor/editor.gd` (next job). Test: `tests/jobs/test_chapters.gd`.

**Interfaces — Produces:**
- `JobCatalog.CHAPTERS: Array[Dictionary]` `{"id": "ch1"|"ch2", "title": String, "jobs": Array[String]}`; `JobCatalog.chapters() -> Array[Dictionary]` (translated titles); `JobCatalog.chapter_of(id) -> int` (index, -1 unknown); `ids()` = all jobs in chapter order.
- `JobProgress.chapter_unlocked(index: int) -> bool`; `unlocked(id)` uses it.
- `job_list.gd`: `open(progress, has_free_build, chapter := -1)`, `var chapter: int`, `show_chapter(index)`.

- [ ] Test: `test_chapter1_unchanged` (first 6 ids equal the list above), `test_chapter2_locked_until_all_ch1_starred` (5 of 6 starred → first ch2 job locked; all 6 → unlocked), `test_within_chapter_previous_star`, `test_job_list_shows_chapter_cards` (open with chapter 1 → 6 cards; show_chapter(1) → ch2 count). Run → FAIL.
- [ ] Implement. Chapter 2 jobs listed by id even before Task 5 adds them (catalog `job()` returns {} → job list skips unknown ids).
- [ ] Run → PASS, full suite green, commit `feat: chapters in the job list; Chapter 2 opens after every Chapter 1 job has a star`.

### Task 2: Outdoor socket and boiler

**Files:** `src/model/catalog.gd`, `installation.gd`, `circuit_builder.gd`, `src/editor/editor_controller.gd`, `diagnostics.gd`, `src/jobs/job_checker.gd`, `scenes/editor/plan_view.gd`, `toolbar.gd`, `inspector.gd`, `detail_view.gd`, `scenes/house3d/device_meshes.gd`, `src/house3d/house_geometry.gd`. Test: `tests/model/test_new_wall_devices.gd`.

**Interfaces — Produces:** `Catalog.is_socket(type_id) -> bool` (socket, socket_outdoor); device ids `socket_outdoor` (Venkovní zásuvka IP44, 160 Kč, height 0.4) and `boiler` (Bojler 80 l, 2000 W, 4500 Kč, height 1.6); `Catalog.BOILER_POWER = 2000.0`. Job checker `_devices(inst, "socket", room)` includes outdoor sockets.

- [ ] Test: outdoor socket takes an appliance and the kettle runs (current ~9.5 A); boiler draws ~8.7 A once wired L/N/PE behind a breaker; `device_state(boiler)` has voltage and current; display names "Venkovní zásuvka 1", "Bojler 1"; `PlanView.short_label` non-empty for both; `DeviceMeshes.make("boiler")` is not a switch (no "rocker0"); job checker counts an outdoor socket in `_live_sockets`. Run → FAIL.
- [ ] Implement every touchpoint (socket family via `Catalog.is_socket`; boiler like light where a load is needed). Toolbar: add both after "Zásuvka" — accept that hotkeys of later entries shift (ledger ruling).
- [ ] PASS, suite green, screenshot `editor_acceptance` unchanged by eye, commit.

### Task 3: CYKY 3×10 and surge protection device

**Files:** `catalog.gd`, `sim_constants.gd` (IZ 10.0: 63.0), `toolbar.gd` (cable row), `circuit_builder.gd`, `editor_controller.gd` (`toggle_din`, `device_state` guard), `scenes/editor/detail_view.gd` (menu button, `_short`, `_full_label`), `scenes/editor/panel_drawing.gd` (spd module look). Test: `tests/editor/test_spd.gd`.

**Interfaces — Produces:** DIN type `spd` `{"name": "Svodič přepětí T1+T2", "terminals": ["L_in", "N_in", "PE"], "price": 1900.0, "prefix": "spd", "kind": "spd", "modules": 2}`; cable `cyky_3x10` (160 Kč/m).

- [ ] Test: add_din("spd") works; `toggle_din(spd)` does not crash and changes nothing; terminal labels L, N, PE; a 3×10 cable builds and its Iz is 63; SPD draws no current with everything on. Run → FAIL.
- [ ] Implement; screenshot a panel with an SPD (new shot `panel_spd`) and look at it.
- [ ] PASS, suite green, commit.

### Task 4: Garage plan and welder

**Files:** `src/model/floor_plan.gd` (`PLAN_GARAGE = "garage"`, rooms Chodba 0,0,3×4; Garáž 22,0,6×5; Dílna 22,5,6×3; doors), `installation.gd` (`PANEL_POSITIONS`), `editor_controller.gd:637` plan list, `scenes/editor/editor.gd` map picker, `catalog.gd` appliance `welder` „Svářečka“ 3500 W. Test: `tests/model/test_garage_plan.gd`.

- [ ] Test: plan creates 3 rooms, panel on a house wall, walls exist; welder appliance exists. FAIL → implement → PASS, shot `garage_plan` checked by eye, commit.

### Task 5: Chapter 2 requirements and jobs

**Files:** `src/jobs/job_checker.gd`, `src/jobs/job_catalog.gd`, `src/editor/acceptance_builder.gd` (helpers to build garage circuits). Test: `tests/jobs/test_chapter2_jobs.gd`.

**Interfaces — Produces:** requirement kinds `outdoor_sockets{min}`, `loads_run{room, appliances, seconds, max_drop}`, `boiler_own_breaker{rating}`, `spd_ok{}`; jobs `garage_outdoor`, `workshop`, `boiler_spd` in ch2 with `JobCatalog.start()` faulty starts.

- [ ] Tests per job: start fails with the intended item (switch in N / missing PE / outdoor socket outside RCD); a reference build (helper in the test via AcceptanceBuilder) passes; `workshop` with 3×2,5 from panel to dílna fails `loads_run` on the drop, with 3×4 passes. `requirement_text` non-empty for each new kind.
- [ ] Implement; tune plan distance / limits so the tests hold.
- [ ] PASS, suite green, screenshots `job_list` (chapter 2) checked, commit.

### Task 6: Docs

- [ ] README (CZ/EN): chapters and new items in the feature list. Commit, push.
