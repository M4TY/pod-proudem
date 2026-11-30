# 3D pohled na dům (izometrická kamera)

## Proč

Hráč chce z hry reálnější pocit. Půdorys je výkres. Dům má působit jako dům: zmáčkneš vypínač a místnost se
doopravdy rozsvítí, zásuvky a vypínače visí na stěnách ve skutečné výšce, kabely vedou po stěnách.

## Cíle

- Přepínač „Půdorys / 3D“. Ve 3D je dům z aktuálního půdorysu: podlaha, stěny s výškou, otvory dveří.
- Prvky ve skutečné výšce podle `Catalog` (`height`): zásuvka 0,3 m, vypínač 1,2 m, krabice 2,3 m,
  rozvodnice 1,5 m, světlo na stropě (2,6 m).
- Světla jsou skutečné zdroje světla (`OmniLight3D`). Svítí, jen když `device_state(id)["lit"]`. Vypnutá
  místnost je znatelně tmavší (slabé okolní světlo, žádné denní světlo zvenku).
- Kabely jsou vidět: trasa `Cable.path` ve výšce `CABLE_ROUTE_HEIGHT` po stěně a svislé svody k prvkům.
  Barva podle `cable_state` stejně jako v půdorysu (mrtvý / pod napětím / teplý / přetížený).
- Ovládání ve 3D: klik na vypínač = přepnout (`toggle_switch`), klik na zásuvku se spotřebičem = zapnout /
  vypnout spotřebič (stejně jako nástroj Ruka v půdorysu). Klik na rozvodnici nebo krabici otevře její detail
  (`open_detail`), stejně jako v půdorysu.
- Kamera: izometrický pohled (ortografická kamera, náklon ~35°, natočení 45°). Otáčení kolem domu po 90°
  (klávesy Q / E a tlačítka), zoom kolečkem, posun tažením pravým tlačítkem / dvěma prsty.
- Zakrývání (rozhodl hráč): stěny bližší ke kameře zůstávají v plné výšce, ale jsou skoro průhledné, aby
  bylo vidět dovnitř. Prvky a kabely na nich zůstávají neprůhledné ve skutečné výšce, nic nevisí ve vzduchu.
  Které stěny jsou „přední“, se přepočítá po každém otočení kamery.
- Dvojitý vypínač (řaz. 5, dvě kolébky): klik na levou půlku přepne kolébku 0, na pravou kolébku 1
  (`toggle_switch(id, index)`). Ostatní vypínače mají jednu kolébku na celé ploše.
- Simulace běží dál stejně (čas, zrychlení, události, rána). Spodní lišta s časem a událostmi zůstává vidět.

## Mimo rozsah (teď)

- Stavění ve 3D (umisťování prvků, tahání kabelů, kreslení pokojů). Stavění zůstává v půdorysu.
- Procházka z pohledu první osoby (možné pokračování později).
- Textury, nábytek, okna, strop jako geometrie (strop se nekreslí, jinak by zakryl pohled).
- Měřicí přístroje ve 3D (zkoušečka, multimetr, klešťák) — zůstávají v půdorysu a detailu.

## Anti-cíle

- 3D nesmí zpomalit nebo rozbít simulaci a stavění v půdorysu. Je to jen další pohled na stejný model.
- Žádná druhá kopie stavu: 3D čte `EditorController` (model + simulace) a volá jeho metody, nic si nepamatuje.
- Nesmí to být nečitelné: hráč musí vždy vidět, kde je vypínač a jestli světlo svítí. Raději jednoduché tvary
  s jasnými barvami než „realistické“ šedé kostky.

## Přístupy

- **A) Kreslená izometrie ve 2D** — překreslit půdorys šikmo. Nejblíž dnešnímu kódu, ale světlo by bylo jen
  nakreslené a zakrývání, pořadí kreslení a stíny by se musely počítat ručně. Pocit omezený.
- **B) Skutečné 3D v Godotu s izometrickou kamerou** — *zvoleno*. Engine řeší světlo, stíny, zakrývání a výběr
  kliknutím (raycast). Práce podobná jako u A, výsledný pocit výrazně lepší.
- **C) B + stavění ve 3D** — několikanásobně víc práce, hůř se ovládá. Zamítnuto.

## Rozhodnutí

- Hráč zvolil B. Stavění zůstává ve 2D, 3D je pohled + ovládání vypínačů a spotřebičů.
- (Návrh Clauda) Přepínač je tlačítko v horní liště a klávesa Tab. Ve 3D se skryje panel nástrojů a inspektor;
  spodní lišta zůstává. Zpět do půdorysu stejným tlačítkem nebo Esc.
- (Návrh Clauda) Scéna se přestaví z modelu, když se změní `inst.revision` nebo půdorys; stav (světla, barvy
  kabelů, polohy kolébek vypínačů) se obnovuje každý snímek z `EditorController`.
- (Návrh Clauda) Prvek na stěně mezi dvěma místnostmi se kreslí na obou stranách stěny (tenká krabička skrz
  stěnu), protože model neříká, do které místnosti „kouká“.
- (Návrh Clauda) Výška stěn 2,7 m, tloušťka 0,15 m (odpovídá kreslení v půdorysu).
- (Návrh Clauda) Najetí myší na prvek ukáže jeho jméno (stejné jako v půdorysu); vybraný prvek se zvýrazní.
- (Návrh Clauda) Rána elektrickým proudem a vybavení jističe se projeví stejně jako v půdorysu (záblesk, zvuk,
  hláška) — jde přes společný `EditorController`.

## Nechává se na staviteli

- Konkrétní tvary a barvy prvků (vypínač, zásuvka, světlo, krabice, rozvodnice), pokud jsou čitelné.
- Jak přesně počítat „přední“ stěny (např. podle normály stěny vůči směru kamery).
- Nastavení světla (dosah, intenzita, stíny) tak, aby byla rozsvícená místnost jasně odlišná od tmavé.
- Kde v kódu bude 3D scéna (návrh: `scenes/house3d/`), jak ji testovat headless (stavba geometrie z modelu je
  čistá funkce, testovatelná bez okna) a screenshot přes stávající `--shot`.
