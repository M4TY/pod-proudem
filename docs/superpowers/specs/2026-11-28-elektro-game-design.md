# ElektroGame — návrh

Datum: 2026-11-28. Výsledek grilling sezení s uživatelem (hobby elektrikář samouk, neprogramuje).

## Cíl

Simulátor domácí elektroinstalace podle české praxe. Má bavit a učit: proudové chrániče, jističe, průřezy vodičů, rozvody, vypínače, zásuvky, světla.

## Rozhodnutí

| Oblast | Rozhodnutí |
|---|---|
| Režimy | Sandbox jako jádro. Zakázky a hledání závad později jako scénáře nad stejnou simulací. |
| Pohled | 2D shora, styl technického výkresu. Izometrie později jen jako vizuální vrstva; logika nesmí záviset na pohledu. |
| Zapojování | Kabely se vedou v půdorysu po mřížce. Dvojklik na krabici/rozvodnici otevře detail se zapojením jednotlivých žil L, N, PE na svorky. |
| Simulace | Inženýrská: proudy, úbytky napětí, zatížení vodičů, vypínací charakteristika jističů B, reziduální proud chrániče. Bez přechodových dějů. |
| Normy | Česká praxe: TN-C-S, 230 V, barvy vodičů (hnědá/černá/šedá = fáze, modrá = N, zelenožlutá = PE), ČSN 33 2000. |
| Chyby | Fyzická chyba = efekt + vybavení ochrany + vysvětlení. Chyba proti normě = varování s vysvětlením, nic neblokuje. |
| Čas | Reálný čas se zrychlením 1×, 10×, 100×. Ukazatel oteplení jističe a kabelu. |
| Práce pod napětím | Dotyk živé části dá ránu. Hráč musí vypnout jistič a ověřit beznapěťový stav zkoušečkou. |
| Fáze | Jen jednofázově 230 V. Simulace připravená na 3 fáze. |
| Přístroje | Zkoušečka a multimetr (napětí, odpor, proud kleštěmi). Revizní měření později. |
| Materiál | Ceny se počítají a zobrazují, rozpočet neomezuje. |
| Styl | Čistý výkres. |
| Jazyk | Čeština, texty připravené na překlad. |
| Příručka | Encyklopedie: karta ke každému prvku (funkce, zapojení, typické hodnoty, schéma). |
| Platforma | Mac. Windows export později. |
| Ovládání | Myš + klávesové zkratky. Kolečko = zoom, dvojklik = detail. |
| Vývoj | Kód píše Claude, uživatel testuje. |

## Obsah prototypu

- Místnosti: kuchyň + chodba (pevně dané).
- Rozvodnice: hlavní vypínač, chránič 2P 40 A / 30 mA typ A, jističe B10 a B16, lišta N, lišta PE.
- Kabely: CYKY 3×1,5, 3×2,5, 4×1,5. Krabice KU68 a odbočné, svorky WAGO.
- Vypínače: řazení 1, 5, 6, 7.
- Koncové prvky: zásuvka 230 V, stropní světlo.
- Spotřebiče: rychlovarná konvice 2200 W, přímotop 2000 W, pračka 2200 W, lampička 40 W, vadná pračka (průraz na kostru).

## Akceptační test prototypu

1. Položit kabely v kuchyni a chodbě, zapojit krabice a rozvodnici.
2. Rozsvítit chodbu ze dvou míst (řazení 6), pak ze tří (přidat řazení 7).
3. Přetížit B16 konvicí, přímotopem a pračkou (přibližně 26,5 A) a sledovat, jak jistič za několik minut vypadne. Samotná konvice s přímotopem (17,7 A) B16 udrží.
4. Zapojit vadnou pračku a vidět vybavení chrániče.
5. Udělat zkrat, dostat ránu při práci pod napětím; ke každé chybě vysvětlení.
6. Změřit napětí multimetrem, ověřit beznapěťový stav zkoušečkou.
7. Uložit a načíst stavbu.

## Rozdělení na plány

1. Jádro simulace (headless, testované) — první plán.
2. Editor: půdorys, kabely, detail krabice a rozvodnice (sloučeno, rozhodnuto 2026-11-28).
3. Přístroje, práce pod napětím, efekty.
4. Kontrola normy, vysvětlení, encyklopedie.
5. Ukládání, čas a UI.

## Rozhodnutí pro editor (2026-11-28)

- Prvky se volně umisťují na zeď s krokem 10 cm; světlo kamkoli na strop.
- Kabel = volná lomená čára přichycená na mřížku; délka = trasa + svislé úseky ke krabicím. Instalační zóny jen varují (plán 4).
- Rozvodnice začíná jako prázdná DIN lišta; přístroje se vybírají z nabídky. Tlačítko „vložit typickou sestavu“.
- Rozložení: nástroje vlevo, půdorys uprostřed, vybraný prvek vpravo, čas a poslední události dole. Detail krabice/rozvodnice přes celou plochu. Stav kabelu barvou: šedá bez napětí, zelená OK, oranžová hřeje, červená přetížení.

## Poznámky po plánu 1

- **Tři fáze:** současný řešič počítá reálná čísla (stejnosměrný ekvivalent). Fáze posunuté o 120° vyžadují komplexní (fázorový) výpočet a sdílený PEN pro všechny fáze. Bude to samostatný plán, ne jen přidání zdrojů.
- **Dotyk a uzemnění:** člověk je teď vztažen k zemi transformátoru, proto dotyk PE pod velkou zátěží hlásí slabou ránu. Plán 3 (přístroje) zavede místní uzemnění domu.
- **Rozhraní pro editor:** prvky musí umět vypsat své svorky a parametry, odmítat duplicitní id a simulátor má poznat změnu bez ručního `mark_dirty()`. První úkol plánu 2.
