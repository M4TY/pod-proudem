# Kapitola 2, etapa 3 — stykač, HDO, bojler na nízký tarif

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans.

**Goal:** A contactor and an HDO (ripple-control) receiver on the DIN rail, and a Chapter 2 job where the boiler heats only in the low tariff.

**Architecture:** Both are `Relay` kinds. CONTACTOR: coil A1_in–A2, contact L_in–out closed while the coil is energised. HDO: powered from L_in–N_in, contact L_in–out closed while powered and the tariff signal is low (`Relay.low_tariff`). The signal is switched by hand on the HDO module's lever (ruling: no game clock — the player must be able to test both states at will; cost: less realism). Catalog kind stays `relay` with `relay: "contactor" | "hdo"`, so diagnostics, layout and drawing reuse stage 2.

**Spec:** `docs/superpowers/specs/2026-11-30-chapter2-design.md` (etapa 3).

## Tasks
1. Sim + game: `Relay.Kind.CONTACTOR/HDO`, catalog `contactor` (Stykač 25 A, 900 Kč) and `hdo` (Přijímač HDO, 1500 Kč), circuit builder, `toggle_din` (contactor: nothing; HDO: flips the signal), `device_state` (`low_tariff`), module print NT/VT, panel menu buttons. Test `tests/editor/test_contactor_hdo.gd`: boiler behind a contactor driven by the HDO heats only with the signal low; the contactor lever does nothing.
2. Job `boiler_nt` „Bojler na nízký tarif“ (ch2, after `workshop_impulse`): requirement `boiler_low_tariff` (heats with NT, not with VT). Fault in the start: boiler hard-wired on B16 without PE. Test: start fails on PE, reference passes, a boiler wired straight to the breaker fails the tariff requirement.
3. README, screenshot, commit.
