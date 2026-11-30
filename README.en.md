<p align="center">
  <img src="icon.svg" width="128" height="128" alt="Pod proudem icon">
</p>

<h1 align="center">Pod proudem</h1>

<p align="center">
  A home wiring simulator built on <b>Czech electrical practice</b>.<br>
  Run the cables, wire the junction boxes and the consumer unit, test it, then switch the power on.
</p>

<p align="center">
  <a href="https://github.com/M4TY/pod-proudem/actions/workflows/ci.yml"><img src="https://github.com/M4TY/pod-proudem/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/M4TY/pod-proudem" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white" alt="Godot 4.7">
  <img src="https://img.shields.io/badge/platform-macOS-blue" alt="Platform macOS">
</p>

<p align="center">
  <a href="README.md">🇨🇿 Česky</a>
</p>

<p align="center">
  <img src="docs/img/house3d.png" alt="3D view of a kitchen and a hallway: a lit lamp, cables inside the walls and the consumer unit">
</p>

> [!NOTE]
> **Work in progress.** The game runs from source in Godot for now (see below).
> *Pod proudem* means "live" (literally "under current"). The interface is **Czech only** so far.
> The simulation covers a single phase in a TN-C-S network. Three-phase is prepared but not playable yet.

## What you do

- 🏠 **Plan the wiring** on a floor plan: sockets (also outdoor IP44), switches (Czech types 1, 5, 6, 7), push-buttons, lights, a boiler, junction boxes and CYKY cables from 3×1.5 to 3×10 mm².
- 🔌 **Connect every single conductor.** Join wires with WAGO connectors inside junction boxes. Fill the DIN rail in the consumer unit with a main switch, an RCD, B/C breakers, RCBOs, a surge protection device, a staircase timer, an impulse relay, a contactor and an HDO (ripple-control) receiver. There can be more than one panel: the main one and sub-panels.
- ⚡ **Switch the power on.** A real engineering simulation: currents, voltage drop, breaker trip curves, RCD residual current, cable heating.
- 🧪 **Test it like an inspector:** voltage tester, two-pole tester, multimeter, ohmmeter, clamp meter and an installation tester (loop impedance, insulation resistance, RCD test).
- 💥 **Mistakes have consequences.** A short trips the breaker, a leak trips the RCD, an overloaded cable heats up. Working on a live circuit gives you a shock. "Why doesn't it work?" explains the cause.
- 🧊 **Walk around the house in 3D.** An isometric view with see-through front walls, glowing lamps and cables hidden inside the walls. Switches and appliances work right in the 3D view.
- 📋 **Take jobs, chapter by chapter.** Chapter 1 has six jobs in a kitchen and a flat. Chapter 2 sends you to a garage with a workshop: an outdoor socket, a long feed across the yard with voltage drop, a boiler, a surge protection device and push-button lights on a staircase timer and an impulse relay, and a boiler on the night tariff through a contactor and an HDO receiver, and finally a garden cabin with its own sub-panel, each together with a fault someone else left behind. Jobs are rated with stars and check both function and safety.
- ☠️ **Hardcore mode** (in the main menu): nothing on screen shows what is live, no cable colours, no bolts on terminals, no voltages in the inspector. Only the instruments tell you. Any shock kills: a job starts again, a free build goes one step back.
- 💾 **Save your builds** as `.elektro` files. Autosave, undo/redo (⌘Z) and an energy meter that counts kWh and Czech crowns.

## Screenshots

| Floor plan | Consumer unit |
| --- | --- |
| <img src="docs/img/editor_acceptance.png" alt="Floor plan with live cables"> | <img src="docs/img/detail_panel.png" alt="Consumer unit with an RCD, breakers and N and PE bars"> |
| **Inspection** | **3D** |
| <img src="docs/img/detail_revision.png" alt="Loop impedance measurement on a socket"> | <img src="docs/img/house3d.png" alt="Isometric 3D view of the house"> |

## Running it

There are no installers yet. Run it from source:

1. Download [**Godot 4.7**](https://godotengine.org/download) (the standard build, not .NET).
2. Clone the repository:
   ```sh
   git clone https://github.com/M4TY/pod-proudem.git
   ```
3. In Godot, click **Import**, pick `project.godot`, then press **F5** (Run).

It is developed and tested on macOS. Windows and Linux should work but nobody has tried them yet.

## Controls

| Where | Key / mouse | What it does |
| --- | --- | --- |
| Everywhere | `⌘Z` / `⌘⇧Z` | Undo / Redo |
| Everywhere | `⌘S` / `⌘O` / `⌘N` | Save / Open / New build |
| Everywhere | `Space` | Tap = pause the simulation, hold + drag = move the floor plan |
| Everywhere | `Tab` | Switch floor plan ↔ 3D |
| Floor plan | left button | Hand: flip a switch or an appliance. Double-click opens the detail. |
| Detail | `W` `T` `D` `V` `O` `R` | Wire, tester, two-pole tester, multimeter, ohmmeter, inspection |
| Detail | `Esc` | Back to the floor plan |
| 3D | left click | Flip a switch or an appliance, open a junction box or the consumer unit |
| 3D | right button + drag | Turn the house |
| 3D | left drag / wheel | Move / zoom |
| 3D | `Q` / `E` | Turn by 90° |
| 3D | `K` | X-ray: show every cable through the walls |

## How it works

```
   Installation (model)          ── floor plan, devices, cables, conductors, DIN devices
          │
          ▼  CircuitBuilder
   Circuit (nodes + elements)    ── every terminal is a node, every wire a resistance
          │
          ▼  Simulator           ── circuit solve, breakers, RCDs, heating
   state (voltages, currents, …)
          │
   ┌──────┴────────────────┬──────────────────┐
   ▼                       ▼                  ▼
 floor plan (2D)     junction box /       3D view
 editor              consumer unit        (HouseView)
```

- `src/model` holds the installation as plain data, saved as `.elektro` (JSON).
- `src/sim` is the simulation, with no UI dependency. A breaker has a real trip curve; an RCD compares the L and N currents.
- `src/editor` holds the controllers and instruments. `scenes/` is the Godot UI.
- `src/house3d` builds the 3D geometry from the model. Building stays in 2D; 3D is for viewing and using.

## Development

Tests run headless in Godot (over 510 of them):

```sh
bash tests/run.sh
# a different Godot path:
GODOT=/path/to/godot bash tests/run.sh
```

Screenshot of a given scene:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . -- --shot house3d
```

Design notes and plans for each part live in [`docs/superpowers`](docs/superpowers).

## License

[MIT](LICENSE)
