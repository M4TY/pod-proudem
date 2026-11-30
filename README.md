<p align="center">
  <img src="icon.svg" width="128" height="128" alt="Ikona Pod proudem">
</p>

<h1 align="center">Pod proudem</h1>

<p align="center">
  Simulátor domácí elektroinstalace podle <b>české praxe</b>.<br>
  Natáhni kabely, zapoj krabice a rozvodnici, změř to a pusť do toho proud.
</p>

<p align="center">
  <a href="https://github.com/M4TY/pod-proudem/actions/workflows/ci.yml"><img src="https://github.com/M4TY/pod-proudem/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/M4TY/pod-proudem" alt="Licence MIT"></a>
  <img src="https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white" alt="Godot 4.7">
  <img src="https://img.shields.io/badge/platforma-macOS-blue" alt="Platforma macOS">
</p>

<p align="center">
  <a href="README.en.md">🇬🇧 English</a>
</p>

<p align="center">
  <img src="docs/img/house3d.png" alt="3D pohled na kuchyň a chodbu: rozsvícené světlo, kabely ve zdech a rozvodnice">
</p>

> [!NOTE]
> **Rozpracováno.** Hra je ve vývoji a zatím se spouští ze zdrojáků v Godotu (návod níž).
> Simulace počítá s jednou fází v síti TN-C-S. Trojfáze je připravená, ale zatím ne hratelná.

## Co ve hře děláš

- 🏠 **Navrhneš rozvod v půdorysu.** Zásuvky (i venkovní IP44), vypínače (ř. 1, 5, 6, 7), tlačítka, světla, bojler, krabice a kabely CYKY 3×1,5 až 3×10.
- 🔌 **Zapojíš každou žílu.** V detailu krabice spojuješ vodiče WAGO svorkami, v rozvodnici skládáš na DIN lištu hlavní vypínač, chránič, jističe B/C, chráničojističe, svodič přepětí, schodišťový automat, impulzní relé, stykač a přijímač HDO. Rozvodnic může být víc: hlavní a podružné.
- ⚡ **Pustíš do toho proud.** Skutečná inženýrská simulace: proudy, úbytky napětí, charakteristiky jističů, reziduální proud chrániče, oteplení kabelů.
- 🧪 **Změříš to jako revizák.** Zkoušečka, dvoupólová zkoušečka, multimetr, ohmmetr, klešťový ampérmetr a revizní přístroj (impedance smyčky, izolační odpor, test chrániče).
- 💥 **Chyby mají následky.** Zkrat vybaví jistič, únik vybaví chránič, přetížený kabel se hřeje. Práce pod napětím skončí ránou. Tlačítko „Proč to nefunguje?“ vysvětlí proč.
- 🧊 **Prohlédneš si dům ve 3D.** Izometrický pohled s průhlednými předními stěnami, svítícími světly a kabely schovanými ve zdech. Vypínače a spotřebiče jdou ovládat přímo ve 3D.
- 📋 **Plníš zakázky po kapitolách.** Kapitola 1 má šest zakázek v kuchyni a bytě. Kapitola 2 tě pošle do garáže s dílnou: venkovní zásuvka, dlouhý přívod přes dvůr s úbytkem napětí, bojler, svodič přepětí, světla na tlačítka přes schodišťový automat a impulzní relé, bojler na nízký tarif přes stykač a HDO a nakonec chata s vlastní podružnou rozvodnicí, vždy spolu s opravou závady po někom jiném. Hodnotí se hvězdami, kontroluje se funkce i bezpečnost.
- ☠️ **Hardcore mód** (zapíná se v hlavním menu): nic na obrazovce neukazuje, co je pod napětím, ani barvy kabelů, ani blesky na svorkách, ani napětí v inspektoru. Zjistíš to jen přístroji. Každá rána proudem zabije: zakázka začne znovu, ve volné stavbě se vrátíš o krok zpět.
- 💾 **Ukládáš rozpracované stavby** do souborů `.elektro`. Automatické ukládání, Zpět/Znovu (⌘Z) a elektroměr, který počítá kWh i korunu.

## Ukázky

| Půdorys | Rozvodnice |
| --- | --- |
| <img src="docs/img/editor_acceptance.png" alt="Půdorys kuchyně a chodby s kabely pod napětím"> | <img src="docs/img/detail_panel.png" alt="Detail rozvodnice s chráničem, jističi a lištami N a PE"> |
| **Revize** | **3D** |
| <img src="docs/img/detail_revision.png" alt="Měření impedance smyčky na zásuvce revizním přístrojem"> | <img src="docs/img/house3d.png" alt="Izometrický 3D pohled na dům"> |

## Spuštění

Hra zatím nemá hotové instalační balíčky. Spustíš ji ze zdrojáků:

1. Stáhni [**Godot 4.7**](https://godotengine.org/download) (standardní verze, ne .NET).
2. Naklonuj repozitář:
   ```sh
   git clone https://github.com/M4TY/pod-proudem.git
   ```
3. V Godotu dej **Import** a vyber `project.godot`. Pak **F5** (Spustit).

Vyvíjí se a testuje na macOS. Windows a Linux by měly fungovat, ale nikdo je zatím nezkoušel.

## Ovládání

| Kde | Klávesa / myš | Co to dělá |
| --- | --- | --- |
| Všude | `⌘Z` / `⌘⇧Z` | Zpět / Znovu |
| Všude | `⌘S` / `⌘O` / `⌘N` | Uložit / Otevřít / Nová stavba |
| Všude | `Mezerník` | Ťuknutí = pauza simulace, držení + tažení = posun půdorysu |
| Všude | `Tab` | Přepne půdorys ↔ 3D |
| Půdorys | levé tlačítko | Ruka: zapnout vypínač nebo spotřebič. Dvojklik otevře detail. |
| Detail | `W` `T` `D` `V` `O` `R` | Zapojovat, zkoušečka, dvoupólová, multimetr, ohmmetr, revize |
| Detail | `Esc` | Zpět do půdorysu |
| 3D | levý klik | Přepnout vypínač nebo spotřebič, otevřít krabici nebo rozvodnici |
| 3D | pravé tlačítko + tažení | Otáčet domem |
| 3D | levé tažení / kolečko | Posun / přiblížení |
| 3D | `Q` / `E` | Otočit o 90° |
| 3D | `K` | Rentgen: ukáže všechny kabely skrz zdi |

## Jak to funguje

```
   Installation (model)          ── půdorys, prvky, kabely, žíly, přístroje v rozvodnici
          │
          ▼  CircuitBuilder
   Circuit (uzly + prvky)        ── každá svorka je uzel, každý vodič odpor
          │
          ▼  Simulator           ── řešení obvodu, jističe, chrániče, oteplení
   stav (napětí, proudy, …)
          │
   ┌──────┴────────────────┬──────────────────┐
   ▼                       ▼                  ▼
 půdorys (2D)        detail krabice /     3D pohled
 editor              rozvodnice           (HouseView)
```

- `src/model` drží instalaci jako čistá data. Ukládá se do `.elektro` (JSON).
- `src/sim` je simulace bez závislosti na UI. Jistič má reálnou vypínací charakteristiku, chránič porovnává proud L a N.
- `src/editor` jsou ovladače a přístroje. `scenes/` je UI v Godotu.
- `src/house3d` počítá geometrii 3D pohledu z modelu. Stavění zůstává ve 2D, 3D je pohled a ovládání.

## Vývoj

Testy běží headless v Godotu (přes 510 testů):

```sh
bash tests/run.sh
# jiná cesta ke Godotu:
GODOT=/cesta/ke/godot bash tests/run.sh
```

Screenshot konkrétní scény:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . -- --shot house3d
```

Návrhy a plány jednotlivých částí jsou v [`docs/superpowers`](docs/superpowers).

## Licence

[MIT](LICENSE)
