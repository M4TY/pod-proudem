# Kapitola 2 — design

## Proč

Hráč dohrál šest zakázek a chce víc. Kapitola 2 má dát **víc práce na zakázku**, **nové objekty**
(budovy) a **nové elektro věci** do rozvaděče, na stěnu a do kabelů. Každá zakázka kombinuje
**stavbu novinky s opravou závady**. Dnešních šest zakázek zůstává beze změny jako Kapitola 1.

## Cíle / ne-cíle

- Cíl: kapitoly v seznamu zakázek, Kapitola 2 se odemkne, když má každá zakázka Kapitoly 1 aspoň
  jednu hvězdu. Uvnitř kapitoly platí dnešní pravidlo (další zakázka po hvězdě z předchozí).
- Cíl: osm novinek (vybral uživatel): schodišťový automat, impulzní relé, stykač + HDO, svodič
  přepětí, venkovní zásuvka IP44, bojler s pevným přívodem, CYKY 3×10 + úbytek napětí, podružná
  rozvodnice. Nové budovy: garáž s dílnou, chata.
- Ne-cíl: trojfáze. Vše zůstává jednofázové.
- Anti-cíl: postup z Kapitoly 1 se nesmí ztratit ani posunout (klíče v progress.cfg zůstávají ID
  zakázek).

## Přístupy

1. **Čtyři etapy, každá hratelná (vybráno).** Kapitola 2 roste po etapách, nejdražší přestavba
   (podružná rozvodnice) je poslední, až víme, co zakázky potřebují.
2. Vše jedním plánem — hratelné až na konci, chyby v návrhu se ukážou pozdě. Zamítnuto.

| Etapa | Obsah | Zakázky |
| --- | --- | --- |
| 1 | Kapitoly, půdorys Garáž + dílna, venkovní zásuvka, bojler, CYKY 3×10, svodič přepětí, kontrola úbytku napětí | 3 |
| 2 | Tlačítko, schodišťový automat, impulzní relé | +2 |
| 3 | Stykač, HDO podle herních hodin, bojler v nízkém tarifu | +1 |
| 4 | Podružná rozvodnice, půdorys Chata | +1–2 |

Etapy 2–4 dostanou vlastní upřesnění, až na ně dojde; tento dokument je závazný pro etapu 1.

## Etapa 1 — podrobně

### Kapitoly
- `JobCatalog.CHAPTERS`: `[{id, title, jobs[]}]`; `ids()` vrací všechny zakázky v pořadí kapitol
  (Kapitola 1 = dnešních šest ve stejném pořadí). `chapter_of(id)`.
- `JobProgress.unlocked(id)`: první zakázka Kapitoly 1 vždy; první zakázka další kapitoly, když má
  každá zakázka předchozí kapitoly ≥ 1 hvězdu; jinak hvězda z předchozí zakázky téže kapitoly.
- Seznam zakázek: přepínač kapitol nahoře (tlačítka „Kapitola 1 · Začátky“, „Kapitola 2 · Garáž
  a chata“). Zamčená kapitola ukáže zámek a větu, co ji odemkne. Otevře se kapitola rozehrané /
  poslední odemčené zakázky.

### Půdorys „Garáž s dílnou“ (`garage`)
Malá chodba domu s rozvodnicí, přes dvůr (~20 m) garáž a za ní dílna. Kabel do garáže vede přes
dvůr. Nabízí se i u „Nová stavba“.

### Novinky
- **Venkovní zásuvka IP44** (`socket_outdoor`): chová se jako zásuvka (spotřebiče, ruka, PE,
  chránič). V kontrolách zakázek patří do rodiny zásuvek. Vlastní symbol (zásuvka s víčkem) a 3D tvar.
- **Bojler** (`boiler`): pevně připojená zátěž 2 kW na L/N/PE, pořád zapnutá. Inspektor ukáže
  napětí a proud, diagnostika ho bere jako zátěž.
- **CYKY-J 3×10**: Iz 63 A, cena 160 Kč/m.
- **Svodič přepětí** (`spd`, DIN, 2 moduly): svorky L a N nahoře, PE dole; nepropouští proud;
  nemá páku (okénko indikace). Správně: L a N živé i při vypnutých chráničích a jističích (tedy
  hned za hlavním vypínačem), PE na liště PE.

### Nové požadavky zakázek
- `outdoor_sockets` (místnost/venku, min): počet venkovních zásuvek pod napětím.
- `loads_run` (místnost, spotřebiče, sekundy, max úbytek %): spotřebiče v zásuvkách místnosti
  běží zadanou dobu bez vybavení a úbytek napětí od svorek přívodu po zásuvku je ≤ limitu.
- `boiler_own_breaker` (jmenovitý proud): bojler topí a má vlastní jistič dané hodnoty.
- `spd_ok`: svodič zapojený podle pravidla výš.
- `rcd_sockets` platí i pro venkovní zásuvky.

### Zakázky Kapitoly 2 (etapa 1)
1. **Venkovní zásuvka u garáže** — světlo v garáži s vypínačem a venkovní zásuvka za chráničem.
   Závada: stávající světlo v garáži má vypínač v N.
2. **Dílna** — dvě zásuvky v dílně, svářečka a přímotop běží zároveň 5 minut, úbytek ≤ 4 %.
   Závada: zásuvka v garáži nemá PE.
3. **Bojler a svodič** — bojler na vlastním jističi B16 a svodič přepětí. Závada: venkovní
   zásuvka vede mimo chránič.

## Necháno na stavitele
Přesné rozměry půdorysu, ceny, odměny a limity laděné tak, aby zakázky šly splnit a slabší kabel
neprošel (ověřeno testem). Nový spotřebič „Svářečka“ (3,5 kW).
