---
name: rs-draaien
description: Het RSopen-model draaien en een wijziging in cfg/ toetsen met GeoDmsRun, van een goedkope check per item tot een volledige allocatierun. Gebruik dit voordat je een configwijziging als werkend meldt, bij vragen over rekentijden, en wanneer een run gericht ingekort moet worden.
---

# RSopen draaien en toetsen

Vier trappen, van goedkoop naar duur. Klim niet hoger dan de vraag vereist. Een wijziging melden als werkend zonder minstens trap 1 is niet toegestaan.

## Wat een stap kost, en wanneer een allocatie echt nodig is

Een zware run is alles wat alloceert of basedata of variantdata genereert; een enkel item opvragen of een indicator narekenen op een bestaande stand valt daarbuiten. Verantwoord een zware run vooraf: wat wil je meten, kan dat op een bestaande stand, en zo nee waarom niet. Bijna elke vraag over beschikbaarheid, zeef, claims of brondata is in seconden tot minuten te beantwoorden. Een allocatie is alleen nodig voor de vraag wat er op een plek terechtkomt, dus voor verdringing en realisatie.

Gemeten op 2026-09-01 op GeoDms20.17.0.m:

| Soort stap | Kosten |
|---|---|
| geos-buffer met poly2grid over AdminDomain (3.912 polygonen) | 3 s per item, piek 0,6 GB |
| parse-check op een goedkoop item, zoals `/ModelParameters/StudyArea` | 3 s |
| zeefmeting over negen zichtjaren, inclusief variantdata voor twee varianten | 3,4 min |
| schade-uitdraai op een ontkoppelde stand | 300 s |
| `/Diagnose/GenerateAll` | 400 tot 960 s |
| allocatie van een zichtjaar | 45 tot 70 min |

Op GeoDms20.28.0.m kostte de allocatie van een zichtjaar in november 2026 voor heel Nederland 62,6 tot 79,4 minuten (negen zichtjaren in drie runs) en voor Noord- of Zuid-Holland 7,6 tot 16,1 minuten (veertig zichtjaren).

De prijs van een vergridding zit in het aantal geometrieen en niet in de omvang van het domein: poly2grid raakt alleen de cellen onder de polygonen. Een polygoonbewerking inschatten als een zware rasterbewerking zit er twee ordes naast.

De uitzondering is `dms_buffer_multi_polygon` met een afstand van honderden meters op polygonen met duizenden hoekpunten. Op de 3.536 IBIS-terreinen met een woonbuffer, met buffers tot 1000 m en tot 25.000 hoekpunten per terrein, kost hij 4.200 tot 6.200 s, waar `geos_buffer_multi_polygon` 2 tot 5 s nodig heeft. Rond de 125 bevolkingskernen van 1000 m legt hij meer dan 40 GB vast, waar geos in 64 s klaar is (GeoDms20.28.0.m, 2026-11-10). Daarom staan die twee buffers op geos. Met een kleine afstand of op eenvoudige polygonen is dms even snel als geos of sneller, ook op twee miljoen panden.

Gaat er toch een zware run aan, kijk dan eerst wie er kan meeliften. De meeste vragen zijn indicator- of zeefvragen op een stand die de run toch al maakt, en die kosten niets extra zolang ze in dezelfde aanroep worden meegevraagd (zie Meerdere items in een aanroep). De passagier moet zijn item vooraf aanleveren, want achteraf aanhaken kan niet. Wat een volgende reeks moet meenemen hoef je niet bij te houden: dat is `git log <laatste opleveringstag>..HEAD`.

## Trap 1: laadt het (seconden)

```powershell
& "C:\Program Files\ObjectVision\GeoDms21.0.0.m\GeoDmsRun.exe" "/L$env:TEMP\rs.log" "<werkkopie>\cfg\main.dms" "/pad/naar/item"
```

Of via het meegeleverde script, dat de projectversie kiest, de tijd meet en de foutregels filtert:

```powershell
.\.claude\skills\rs-draaien\scripts\run-item.ps1 -Item "/Indicatoren/WLO_hoog_BAU/Zichtjaren/Y2040/Stand/Aantal_Woningen_Totaal"
```

Draai dit uit PowerShell, niet uit de Bash-tool. Die zet `/L` en `/pad/naar/item` om naar Windows-paden en dan faalt de aanroep.

Exitcodes: 0 is goed, 1 is een rekenfout of een gefaalde IntegrityCheck, 2 is een parse- of laadfout. Foutregels staan in het log met `[E]`.

Exit 0 is niet genoeg om een stap goed te keuren. Twee gemeten gevallen lopen met exit 0 af terwijl de fout alleen in het log staat en de gevraagde waarde leeg terugkomt: een ontbrekend bronbestand (`[E] GDAL Error: cannot open dataset ... No such file or directory`, 2026-08-27, een claim-CSV) en een ontkoppeld bestand dat niet op het domein past (`[E] FileTileArray Error: stored array ... holds N bytes, but the domain it is read into requires exactly M bytes`, 2026-09-01). Dat tweede bestand leest op zichzelf gewoon: het attribuut rechtstreeks opvragen gaf exit 0 zonder foutregel. De fout ontstaat pas in het domein dat de configuratie afleidt, dus de melding zegt dat de twee kanten het over de omvang oneens zijn en niet dat het bestand stuk is. Toets in een batch dus altijd het log op `[E]` naast de exitcode, anders draait een lange run door op invoer die er niet is.

De grens van deze trap: exit 0 op een groot attribuut zonder IntegrityCheck bewijst alleen parse, naamresolutie en domeincheck, dus UpdateMetaInfo. Een keten over negen miljoen cellen die in 0,002 s klaar is, is niet gematerialiseerd. Kijk altijd naar de rekentijd voordat je conclusies trekt. TIFFOpen-fouten op ontkoppelde bestanden vuren wel al bij UpdateMetaInfo, want die lezen de header.

Een leverancierslijst is tekst en geen graaf. Een naam in `generates/Alles_lijst` van `Templates/Indicatoren_T/Export.dms` die niet als parameter in `generates` bestaat, of een `ExplicitSuppliers`-pad dat niet oplost, valt bij het laden niet op en merk je pas als de export draait, aan het eind van een run. Grep daarom na elke merge waarin `Export.dms` meekomt elke naam uit `Alles_lijst` tegen de parameters in `generates`. Tot #779 stond die lijst als een regel van duizenden tekens en verloor een mergeconflict er stil zes leveranciers uit; sindsdien staat hij regel voor regel, maar de controle blijft nodig.

### Een opgevraagd item rekent zijn hele keten door

Een parameter of een klein attribuut opvragen is geen goedkope toets als de keten erachter zwaar is. GeoDmsRun rekent een opgevraagd item echt uit, ook als het zelf geen storage heeft, en schrijft onderweg elk item met een `StorageName` dat in die keten zit. Alleen een elementgewijze keten op een groot domein kan in milliseconden klaar zijn zonder te rekenen, zie hierboven; een aggregatie daarover dwingt het rekenen af.

Gemeten op 2026-09-16 met GeoDms20.17.0.m, op de code van #824 in een kopie met een eigen LocalData en met `IndicatorenOntkoppeld` op FALSE. `Dichtheid/Wonen/Per_NL`, een parameter, kostte 2,6 s en schreef onderweg `Dichtheid_NieuwWonen_Y2120_WonHa_Nederland.tif`. `Verharding/Werken/Per_Regio`, een attribuut op de regio-indeling zonder StorageName, schreef de verhardingskaart en de allocatiekaart van werken. En `Verharding/Bron_Result`, dat met de schakelaar van #824 uit `Verharding/Result` van Y2120 doorgeeft, kostte 523 s: het las de stand van alle negen zichtjaren vanaf 2040 en schreef onderweg 33 verhardingskaarten van die zichtjaren.

Op een gedeelde LocalData is zo'n toets dus een schrijvende run; zie Toetsen terwijl een ander draait.

In GeoDms20.30.0.m geldt het omgekeerde voor een item zonder opslag en zonder expliciete leveranciers: GeoDmsRun lost het op maar rekent het niet uit. Gemeten op 1 december 2026 (#884): een som over een landelijk raster en het resultaat van een band van een BGT-oppervlak kwamen opgevraagd terug in 0 s, zonder enige rekentijd of geheugen, en dezelfde som als `parameter<String>` met `StorageType = "str"` rekende wel, en schreef het bestand. Een `'Ready'`-trigger met `ExplicitSuppliers`, zoals de Generate-items van WriteBasedata, werkt nog wel. Wil je in 20.30 een tussenstap meten, hang er dan een klein tekstbestand aan en vraag dat op.

### Een meting naast een allocatie leest alleen geschreven kaarten

Een meting op een gedraaide stand leest alleen wat de allocatie heeft weggeschreven: `ReadStand` of `ReadStand_Compacted` van het zichtjaar, of een losse tif met `StorageReadOnly`. Een item dat de schrijfkant leest, zoals `WriteStand`, `WriteStand_Compacted` of de iteraties onder `Iters/LastIter`, rekent de allocatie van dat zichtjaar opnieuw, ook als de stand er al staat. GeoDMS maakt een te schrijven tif aan het begin van het rekenen opnieuw aan, dus breekt die herberekening af of wordt hij gestopt, dan blijft er een lege kaart achter.

Zo ging het op 2026-11-26 op dgwb-stad bij #925, in twee proefkopieën voor Zuid-Holland op GeoDms20.28.0.m. Een meting vroeg `StedelijkGroenClaim/NaAllocatie/IsNieuwGroen`, dat de schrijfkant van de stand leest. Het proces begon aan de allocatie van 2040 en werd gestopt, en daarna was de subsectorkaart van 2040 leeg. Dezelfde meting op `ReadStand` en de geschreven prijskaart kostte 115 s en 9 GB en liet de stand ongemoeid.

Bewaar voor een meting op een stand die je nog nodig hebt een kopie van de map van de stand; voor Zuid-Holland was dat 23 MB per zichtjaar. Kijk na afloop of er in die map een bestand veranderd is.

### Een naamcontrole zonder te rekenen: @sourcedescr

GeoDmsRun lost voor een opgevraagd item eerst alle namen in de keten op en begint pas daarna te rekenen; een naam die niet oplost geeft een `[E]`-regel (`Unknown identifier`, of `the specified item ... was not found`). Wil je alleen die naamcontrole, vraag het item dan niet op maar laat het beschrijven met `@sourcedescr` (sinds GeoDMS 20.17.0): GeoDmsRun lost de keten dan op, rekent niets uit en schrijft niets. Gemeten op 2026-10-28 op een kopie van main: de allocatieketen van het laatste zichtjaar in 205 s bij 1,5 GB, de variantdata in 7 s bij 0,2 GB, met vrijwel dezelfde foutregels als een opgevraagde run tot aan het rekenen.

Drie dingen om te weten. GeoDmsRun eindigt ook met exit 0 als een naam niet bestaat, dus het oordeel komt uit de `[E]`-regels in het log. De opslag die `@sourcedescr` per item noemt, is wat de keten direct leest en schrijft: achter een bestand dat de keten zelf wegschrijft kijkt hij niet verder, dus de lijst is geen volledige bronnenlijst. En `@sourcedescr` rekent wel uit wat een meta-expressie nodig heeft om haar tak of haar StorageName te kiezen; hangt een schakelaar of een bestandsnaam aan berekende data, dan rekent de naamcontrole die data ook. Zo kostte de controle op de allocatie van NbSGenuanceerd tot november 2026 34 GB, door een controlesom over de veenkaart in een fingerprint (skill rs-fingerprints); met de invoer in de fingerprint is dat 1,2 GB.

`scripts/naamcontrole.ps1` doet dit, met een rem op geheugen en tijd:

```powershell
.\.claude\skills\rs-draaien\scripts\naamcontrole.ps1 -Config "<kopie>\cfg\main.dms" -Items "/pad/naar/item", "/pad/naar/ander/item" -Bestanden
```

Stop een opgevraagd item niet op de regel `{ Updating::` in het `/L`-log. GeoDmsRun schrijft dat log gebufferd: in een proef van zeven seconden zag een lezer met gedeelde toegang de hele run nul bytes, en op 2026-10-28 kwam de Updating-regel van de variantdata pas na anderhalve minuut op schijf, toen het proces de WP5-pandtypering van heel Nederland al rekende en 90 GB had vastgelegd. Zo werkten dit script (toen nog `resolutie.ps1`) en laag 3 van `batch/Preflight.py` tot die dag. Daar komt bij dat GeoDMS het bestand van een schrijvend item aan het begin van het rekenen al opnieuw aanmaakt: op 2026-09-17 stond van een tif van 6.374.831 bytes na het stoppen nog 83.874.

Het script neemt de omgevingsvariabelen van de aanroeper over, dus zet de schakelaars zelf, want een meta-expressie kiest zijn tak daarop. En het toetst namen en domeinen, geen data.

### Bij een meta-expressie moet je elke tak instantieren

Een meta-expressie, `:= =` gevolgd door een keuze tussen expressiestrings, kiest zijn tak bij het instantieren. Er komt maar een tak in de boom te hangen en de andere wordt niet eens geparseerd. Toets je een willekeurige instantiatie, dan zegt exit 0 alleen iets over de tak die daar gekozen werd.

Op 2026-09-04 blokkeerde dat de productierun drie pogingen lang: `IsRestrictief_OokBinnenPlancapaciteit` in de zichtjaar-zeef verwees naar een item dat door #759 was verwijderd, maar alleen in de tak voor werken met de kantoorverdikking aan. Drie subsectoren namen de `const(FALSE)`-tak en gaven exit 0 met nul foutregels; alleen Zak_dienstverlening viel om.

Zoek voor je toetst dus eerst op welke schakelaars en namen de expressie vertakt, en draai een instantiatie per tak:

```powershell
foreach ($sub in 'Zak_dienstverlening','Industrie_energie','Bouw_installatie','Logistiek_vervoer','Detailhandel_consumentendiensten') {
  $Item = '/VariantData/BAU/Zeef/Y2040/SectorxSubsectoren/Werken/'+$sub+'/IsBeschikbaar'
  ...
}
```

Dezelfde redenering geldt voor de sectorpoorten in de templates, zoals `Sector_name == lowercase('Werken')`, en voor schakelaars uit `ModelParameters` en `VariantK`. Een tak die in de geteste variant uitstaat is ongetoetste code. En exit 0 op zo'n resolve-check bewijst nog steeds alleen UpdateMetaInfo: zes seconden per subsector is te snel om gerekend te hebben, de bevestiging komt uit een `@statistics` op het onderliggende item.

Een meta-expressie kan bovendien niet genest worden in een gewone expressie; de `=`-keuze staat altijd op het niveau van het item zelf.

### Meerdere items in een aanroep

`GeoDmsRun` neemt elk argument dat niet met `@` of `/` begint als itempad en werkt ze na elkaar af in hetzelfde proces. Elk item krijgt een eigen paar regels `{ Updating::[[item]]` en `} Updating::[[item]] (n secs)` in het log, dus de rekentijd per item blijft leesbaar. Faalt een item, dan loopt de lus door met het volgende, en het proces eindigt met exit 1 en een `[E]`-regel voor het gefaalde item (gemeten 2026-09-04 met een opzettelijk ontbrekend derde item: 2,4 s, exit 1, twee Updating-paren, een foutregel).

Dit is de manier om werk te delen dat verschillende casussen gemeen hebben, zoals de indicatorenexport van meerdere varianten voor hetzelfde zichtjaar: alles onder `SourceData`, `BaseData` en `Classifications` wordt dan een keer ingelezen. `batch/RunIndicatoren.ps1` doet dat achter `-Gebundeld`. Twee kanttekeningen: er is een exitcode voor alle items samen, dus de status per item moet uit het log komen, en een tussenuitkomst die twee items delen, houdt de engine in het geheugen tot het laatste item haar heeft gebruikt (skill geodms-valkuilen, Een gedeelde tussenuitkomst blijft staan tot de laatste afnemer).

Kies dit boven een verzamelitem met `ExplicitSuppliers` in de configuratie wanneer de items naar gedeelde paden schrijven of wanneer niet alle casussen uit de lijst mee moeten: het verzamelitem trekt alles gelijktijdig en over de hele lijst, de commandoregel precies wat je opgeeft en na elkaar.

Niet voor een item dat leest wat een eerder item in dezelfde aanroep schrijft. De namen van alle items worden opgelost voordat het eerste gaat rekenen, en GeoDMS bindt een te lezen bestand bij het laden: de lezer van een mmd die nog niet bestaat heeft geen subitems, en een tif die pas in het proces ontstaat leest als leeg. Gemeten op 2026-10-01 met de basedata van `RunAllocatie.ps1` op een lege LocalData: `Generate_Run1`, `Generate_Run2` en `Generate_Run3` in een aanroep vielen om op `Unknown identifier 'AfleidingPandType/Results/WP5_rel'`, de lezer van de WP5-mmd die Run1 nog moest schrijven, en met die mmd al aanwezig in Run3 op de IntegrityCheck van de BBG-kaart die Run2 net had geschreven. Los opgevraagd lost `Generate_Run1` op een lege LocalData wel op; Run2 en Run3 falen alleen zolang de mmd ontbreekt. Een generatiestap en zijn lezers horen dus in aparte aanroepen, zodat elke stap de configuratie opnieuw laadt.

### De export per bestand of per domein

`RunIndicatoren.ps1` vraagt `Zichtjaren/Export/Generate_Indicatoren` en dat is de set van het productieprofiel: met `NL2120` alle domeinen, ruim tachtig bestanden per casus en zeventig minuten per variant, met `Standaard` alleen grondgebruik, wonen, werken en de tabellen. Welke domeinen een profiel levert staat in `ModelParameters/Indicatoren/Domein`; de export, de indicatortabellen (een kolom van een domein dat niet geleverd wordt blijft leeg), de ketens tussen de zichtjaren, de basedata van Run4 en de opbrengstderving in de variantdata volgen die tabel. Wil je minder, dan hoef je daar niet omheen te bouwen: `Zichtjaren/Export/generates` heeft een parameter per uitvoerbestand en `generates/Themas` een parameter per domein (Grondgebruik, Landgebruikskaart, Wonen, Werken, Water, Natuur, Landbouw, Koolstof, Sloop, Tabellen).

```powershell
$g = '/Indicatoren/WLO_hoog_BAU/Zichtjaren/Export/generates/'
$items = @(($g+'NieuweNatuur'), ($g+'BT_Exogeen'), ($g+'Themas/Koolstof'))
& $Exe "/L$log" '/S1' '/S2' '/S3' $Cfg @items
```

Zet daar dezelfde omgevingsvariabelen omheen als het batchscript: `ExportZichtjaar`, `IndicatorRegio`, `StandAllocatieOntkoppeld`, `VariantDataOntkoppeld`, en haal `LocalDataProjDir` weg. Gemeten op 2026-09-09: vier natuuritems en het thema Koolstof voor twee varianten samen 16,6 minuten, tegen zeventig minuten per variant voor de volle export.

### De export ontkoppeld per zichtjaar

De cumulatieve indicatoren (contante waarden per periode, koolstof, methaan, sterfte, SOMERS, en de landgebruikskaart) lezen het vorige zichtjaar via `PrevIndicatoren`. Zonder meer rekent een export van 2120 dus alle zichtjaren vanaf 2040 in een proces mee, 44 tot 70 minuten per variant, en een tabel die je opnieuw wilt kost dat nog een keer. Sinds #824 gaat het per zichtjaar, en sinds 21 september 2026 standaard (`-Ontkoppeld:$false` geeft de oude route): `RunIndicatoren.ps1` draait eerst `Zichtjaren/<jaar>/Tijdreeks` voor elk zichtjaar voor het exportzichtjaar, elk in een eigen proces (8,5 minuten per zichtjaar, piek 133 GB), en dat item schrijft de 38 grootheden die het volgende zichtjaar nodig heeft als tif in `Indicatoren/<casus>/Ketens/`. Met `ModelParameters/IndicatorenOntkoppeld` op TRUE (omgevingsvariabele) leest `PrevIndicatoren` die tifs via `Ketens/Read`, en de export van het exportzichtjaar rekent dan alleen zichzelf: 17,7 in plaats van 43,8 minuten, piek 129 in plaats van 232 GB. Bewezen bit voor bit op WLO_hoog_BAU, zie #824.

Los aanroepen kan ook, zonder `ExportZichtjaar`:

```powershell
$env:IndicatorenOntkoppeld = 'TRUE'
& $Exe "/L$log" '/S1' '/S2' '/S3' $Cfg '/Indicatoren/WLO_hoog_BAU/Zichtjaren/Y2050/Tijdreeks'
```

Drie dingen om te weten. Een ontbrekende ketentif geeft exit 0 met een gdal-waarschuwing `[W]` en geen `[E]`, dus toets op het bestaan van de bestanden, zoals het script doet met `Assert-Ketens`. Er is met opzet geen fingerprint: een bestaande tif wordt gelezen, en na een nieuwe allocatie hoort de reeks opnieuw. En een keten die het vorige zichtjaar bij naam aanspreekt in plaats van via `PrevIndicatoren` blijft onzichtbaar voor de ontkoppeling; de landgebruikskaart deed dat tot #824, en `grep PrevIndicatoren` over `cfg/main/Templates` is de lijst die `Ketens.dms` moet dekken.

### De tabellen uit de geschreven export

De tweede helft van #824 (#831): de export van het exportzichtjaar gaat in twee processen, eerst `Export/generates/Generate_Kaarten` met `ModelParameters/TabellenUitExport` op FALSE, daarna `Themas/Tabellen` en per volgende indeling `Indicatoren_PerIndeling` met de schakelaar op TRUE. Elk indicatorsjabloon heeft daarvoor drie containers: `Read` (StorageReadOnly-lezers op dezelfde bestandsnamen als de schrijvers), `Calc` (de levende items) en `Bron`, dat op de schakelaar naar een van beide wijst; de aggregaties `Per_Regio` en `Per_NL` lezen `Bron`. Een tabel kost zo minuten in plaats van drie kwartier, en een gerepareerde kolom geen volledige export. `RunIndicatoren.ps1` doet dit standaard en zet de omgevingsvariabele per stap; `-TabellenUitExport:$false` geeft de levende route. Bewezen op `Landschap_Veen`, alle veertien tabellen gelijk tot op het teken, zie #824.

Twee grenzen. De schakelaar mag nooit aan staan in het proces dat de kaarten schrijft: een lezer kent zijn schrijver niet, dus in een proces kan een tabel een tif openen voordat hij geschreven is. En een tabelstap eist dat elke teruggelezen kaart op schijf staat; een export van voor #831 mist de ruim dertig kaarten die sindsdien worden geschreven, dus een tabel op zo'n oudere export vraagt `-TabellenUitExport:$false`. De bereikbaarheid van groen is de uitzondering in de manier van rekenen: per regio leest ze alleen haar invoer terug en rekent de potentialen opnieuw, omdat een regio woningen en groen op haar eigen grens afsnijdt; alleen de landelijke tabel leest de groenkaarten zelf terug. De twee GeoDMS-valkuilen die het bewijs vond, een StorageName op een item met subitems en een tif zonder interne georeferentie in een map van meer dan 1000 bestanden, staan in de skill geodms-valkuilen.

### Zet haakjes om elk element van de itemlijst

In PowerShell bindt de komma sterker dan de plus. `@($g+'a', $g+'b')` wordt daardoor niet een lijst van twee paden maar een enkele string, want de komma maakt eerst `@('a', $g)` en de plus plakt dat aan `$g` vast. GeoDmsRun krijgt dan alle paden als een argument, zoekt een item met spaties in de naam, en eindigt met exit 2 op een melding die naar de configuratie wijst in plaats van naar de aanroep. Schrijf dus `@(($g+'a'), ($g+'b'))`.

## Welke GeoDMS

Draai op de geinstalleerde build onder `C:\Program Files\ObjectVision`, op dit moment `GeoDms21.0.0.m`. Niet op 20.20.0.m: daar haalde een allocatie van heel Nederland de commit-limiet van de machine (Y2030 van WLO_hoog_BAU, 586 GB toegezegd en gestopt, tegen 279 GB op 20.23.1 en 284 GB op 20.17, gemeten op 2026-10-13), en een iteratie kan er stoppen op "no read lock can be set" (ObjectVision/GeoDMS#1295). Op 20.28.0.m liep op 11 november 2026 een allocatie van Noord-Holland (Y2040, BAU) vast in Provincie_Werken Iter_13: acht threads draaiden ruim twee uur op volle kracht zonder I/O en zonder paginafout, tot het proces gestopt werd. Dezelfde allocatie liep daarna in negen minuten door, dus het gebeurt niet elke keer. Niet op een build uit Visual Studio: die wordt opnieuw gecompileerd zonder dat de configuratie verandert, dus een run kan halverwege op een andere engine draaien dan waarmee hij begon, en een verschil in uitkomst valt dan niet meer toe te wijzen aan de configuratie.

De versie staat op zes plekken: `geodmsversion` in `batch/RunAll.cmd`, waar `batch/Preflight.py` hem leest, de default van `-Version` in `run-item.ps1` en `naamcontrole.ps1`, en `-Exe` in `RunAllocatie.ps1`, `RunIndicatoren.ps1` en `ToetsOplevering.ps1`. Controleer ze alle zes voordat je een lange run start. De versie staat niet in de fingerprint van de ontkoppelde bestanden: na een wissel blijft een bestand van de vorige versie stil in gebruik, ook waar de nieuwe versie een andere kaart zou maken. Vergelijk na een wissel met `batch/VergelijkUitvoer.py`, of zet `AlwaysRemakeDecoupledFiles` tijdelijk aan.

## Geheugen: de registerknoppen staan per machine

Een allocatie werkt structureel door de pagefile: een zichtjaar van de BAU-reeks van augustus 2026 piekte op een CommitCharge van 217 GB op een machine met 128 GB. Twee allocaties tegelijk op een machine is daarom geen optie; keten ze achter elkaar. Een diagnosestap van een paar minuten kan er wel naast.

GeoDMS leest zijn geheugenbudget uit `HKCU\Software\ObjectVision\<machinenaam>\GeoDMS`, dus per machine apart. Loop op een nieuwe machine eerst deze drie waarden na:

- `ResourceAwareScheduling` op 0. Op 2 (enforce) parkeert de scheduler threads tot twaalf keer toe zonder dat de piek daalt; de broncode zet hem standaard op 0 met als commentaar dat enforce zichzelf niet terugverdient.
- `MemoryFlushThreshold` op 80, de broncode-default. Het budget is dit percentage van `MemoryMaxRAM_GB`.
- `MemoryMaxRAM_GB`: ontbreekt de waarde, dan geldt de broncode-default van 64 en rekent GeoDMS op een machine met 128 GB met de helft. Lees bij een zware run het budgetgetal uit het log terug in plaats van het af te leiden.

Met enforce plus een budget van 64 GB liep de allocatie in augustus 2026 reproduceerbaar vast bij de overgang van wonen naar werken: 90 GB gecommit bij een working set van 20 GB en constant 11 procent processorgebruik, dus swappen. Dezelfde variant viel op een tweede machine zonder afgestelde knoppen om op memory allocation errors terwijl hij op de afgestelde machine doorliep.

De knoppen zijn ook per run te zetten, als vlag voor de configuratienaam: `/SQ` en `/CQ` zetten resource scheduling op enforce of uit, `/Sq` op shadow, `/SB<MB>` begrenst het admissiebudget voor deze run en `/CF` schakelt de free-store drainage uit die begint zodra het gebruik boven `MemoryFlushThreshold` komt. De MT_FLAGS uit `RunAll.cmd`, `/S1 /S2 /S3`, zijn de multithreading-vlaggen.

Draai zware runs headless via GeoDmsRun. Een open tabelvenster in de GUI laat de GUI-thread via een timer meedoen aan de update en houdt data resident. Een hangend proces sluit niet af en geeft dus ook geen exitcode; hoe je het herkent staat onder Bewaak de voortgang, niet het einde.

## Wis het log voor elke stap

`GeoDmsRun` schrijft met `/L<pad>` naar een bestaand logbestand zonder het eerst leeg te maken. Een script dat na afloop op `[E]` grept vindt dan ook de fouten van de vorige run met datzelfde logpad, en meldt een geslaagde stap als mislukt. Erger: het maakt een echte fout onzichtbaar tussen de oude. Wis het log dus aan het begin van elke stap:

```powershell
if (Test-Path $l) { Remove-Item -LiteralPath $l -Force }
& $Exe "/L$l" '/S1' '/S2' '/S3' $Cfg $Item 2>&1 | Out-Null
```

## Bekende waarschuwingen die geen fout zijn

Een log toets je op `[E]`, maar niet elke `[W]` vraagt om actie. Deze is bekend en mag blijven staan.

De aangeleverde gpkg van de Basiskaart Natuurlijk Systeem Nederland heeft 132 van de 6.157 polygonen met een ring die zichzelf in een punt raakt, het gewone artefact van een 25 meter raster dat naar polygonen is omgezet. `dms_union_polygon` op `SourceData/Landschap/BasiskaartNatuurlijkSysteemNederlandK/geometry` leest die zonder melding. Een `geos_`-operator op deze polygonen geeft een regel `GEOS fix failed. fail-reason="Ring Self-intersection"` (of `"Hole lies outside shell"`) per polygoon die hij niet kan repareren: `geos_union_polygon` 127 regels op GeoDms20.28.0.m. De raakpunten hebben geen oppervlak; de unie van dms en die van geos verschillen 0,02 m2. Hetzelfde geldt voor vijf polygonen van de bedrijventerreinen onder `SourceData/Energie/Wind`.

Laat de bron staan en schoon hem niet op: een reparatie verandert de oppervlakte niet meetbaar en zou een nieuwe vintage van een bronbestand vragen. Verschijnen er toch `GEOS fix failed`-regels, dan staat er ergens weer een `geos_`-operator op deze bronnen, en dat is iets nieuws.

## Trap 2: klopt het (seconden tot minuten)

Een assertie is een `IntegrityCheck` op het onderliggende item, met de exitcode als testuitslag:

```
attribute<float32> Som (Domein) := add(...), IntegrityCheck = "all(abs(this - 1f) < 0.001f)";
```

`IntegrityCheck = "this"` op een parameter die zelf de check is geeft "Invalid Recursion in UpdateMetaInfo". Zet de check dus op de data, niet op de conclusie. Om dezelfde reden mogen IntegrityChecks van parameters niet naar elkaar verwijzen: een volgorde-toets tussen `Model_StartYear`, `Model_FirstZichtjaar` en `Model_FinalYear` staat op een van de drie en niet op alle drie.

IntegrityChecks van suppliers vuren ook als je een afhankelijk item opvraagt, dus een check dieper in de keten werkt als kanarie.

Werkelijke waarden zien gaat via een tekstbestand:

```
parameter<String> Waarde := string(sum(...))
, StorageName = "='%LocalDataProjDir%/Diagnose/mijn_check.txt'"
, StorageType = "str";
```

Een waarde eenmalig aflezen kan ook zonder tekstbestand, met de actie `@statistics` als los argument voor het itempad:

```powershell
& $Exe "/L$log" $Cfg '@statistics' '/Classifications/Time/Zichtjaar/YearRange_rel'
```

Let op de vorm. `@statistics` is een eigen argument. Plak je het achter het itempad, dan zoekt GeoDMS een item dat zo heet en krijg je "not found" met exit 1, wat leest als een configuratiefout terwijl het een aanroepfout is. `RunAllocatie.ps1` haalt op deze manier de zichtjaren uit de configuratie in plaats van ze in het script te herhalen.

Vraag je een item op met een `StorageName`, dan schrijft GeoDmsRun dat bestand ook echt weg. Een item zonder storage kiezen voorkomt dat niet: elk opgevraagd item wordt uitgerekend, met elke schrijvende leverancier in zijn keten. Zie in trap 1 Een opgevraagd item rekent zijn hele keten door, en hieronder Toetsen terwijl een ander draait. Wie niets wil schrijven, toetst in een kopie met een eigen LocalData.

Semantiek van een operator of een randgeval bewijs je het snelst in een losse minimale .dms in de scratchpad, met eigen unitdeclaraties. Neem daar altijd een bewust falende kanarie in op, zodat je weet dat exit 1 ook echt werkt.

### Een gefaalde IntegrityCheck verbergt wat erachter ligt

GeoDmsRun stopt bij de eerste gefaalde IntegrityCheck in de keten van het opgevraagde item. Een run die op zichtjaar N omvalt zegt daarom niets over N+1 tot en met het eind, ook al oogt de melding uitputtend. Op 2026-09-03 viel een harnas om op de legendatoets van Y2090, waarna in een Descr en in een openbaar issue is opgeschreven dat alleen Y2090 het zijbestand miste; het ontbrak bij vier zichtjaren, de andere drie waren nooit bereikt.

Een uitspraak over een reeks vraagt een meting over de hele reeks. Toets de reeks buiten GeoDMS wanneer dat kan, met een `ls` over de standmappen of een lus die elk element apart aanroept. Stel bij elk meetontwerp de vraag welke gevallen deze meting per constructie niet kan zien, en weeg daarnaar hoe luid een waarschuwing moet staan: een val die luid omvalt mag in een Descr, een val die stille onzin oplevert hoort bovenaan het bestand. Dit is de tegenhanger van de val in trap 1: de ene run stopt te vroeg, de andere stopt niet, en in beide gevallen dekt de uitslag minder dan hij lijkt te dekken.

### De zeef kost geen allocatie

Wil je weten wat een zeeftoets per zichtjaar wegzeeft, dan hoef je niet te alloceren. `Templates/VariantData_T.dms` bouwt `container Zeef` als een `for_each` over de zichtjaren, gevoed uit `StateBasisjaar`, de dichtheid, de plancapaciteit en de restricties. De zeef van Y2120 leest de allocatie van Y2110 dus niet, en alle zichtjaren zijn in een aanroep op te vragen. Gemeten op 2026-09-01: alle negen zichtjaren van BAU, twee subsectoren, tien tellingen per zichtjaar, samen 2,5 minuten. Vraag ze in een aanroep op, want zonder CalcCache kost een tweede aanroep de hele basisdata opnieuw.

Bouw zo'n uitdraai als een `Diagnose<nummer>.dms` met een `AsList` over `/Classifications/Time/Zichtjaar/name`, zodat de reeks meebeweegt met `Model_FirstZichtjaar` en `Model_FinalYear`.

Neem een zelftoets op zodra je een samengestelde toets met de hand nabouwt, bijvoorbeeld een OR waar je een term uit wilt laten. Zet de nabouw plus de weggelaten term naast het echte item en schrijf het verschil als kolom weg; staat die kolom niet overal op nul, dan meet je iets anders dan je denkt. Dat houdt de nabouw ook eerlijk wanneer een andere sessie halverwege een term in diezelfde OR vervangt.

## Trap 3: de ketentriggers (minuten)

`CommitChecks` in `cfg/main.dms` dwingt hele deelketens af via ExplicitSuppliers: `MakeBaseData1`, `MakeBaseData2`, `MakeVariantData1`, `MakeVariantData2`, `MakeAllocatieFirstZichtjaar`, plus de drie claimrealisatie-checks. Bedoeld om voor een commit te zien of het model nog loopt, niet voor productie.

`Diagnose.dms` levert de inhoudelijke controlewaarden. Aansturing via de omgevingsvariabelen `DiagCasus` en `DiagJaar`. Zie de skill rs-toetsen voor wat je met die waarden doet.

Die twee werken niet hetzelfde. `DiagCasus` voedt een gewone parameter, dus `WLO_hoog_BAU` volstaat. `DiagJaar` voedt een meta-expressie, dus de waarde moet zelf aanhalingstekens dragen: `'Y2040'` en niet `Y2040`. Zonder die aanhalingstekens wordt het zichtjaar als itemnaam gelezen en krijg je `Unknown identifier 'Y2040'`, een melding die naar het diagnose-item wijst en niet naar de omgevingsvariabele.

Een meetharnas dat een vraag uit een issue beantwoordt is tijdelijk: bouw het in een thematische container van `cfg/main/Diagnose.dms` (`Waterberging`, `Natuur`, `Groen`, `Werken` en zo verder) of als los bestand in `cfg/main/Diagnose/`, en haal het weg zodra de getallen in het issue staan. Wat blijft krijgt een thematische naam en een norm in de kolommen `norm_onder` en `norm_boven` van `Checks` of `ChecksBasisjaar`, en draait mee in `GenerateAll` of `GenerateBasisjaar`, of zegt in zijn Descr dat het op aanvraag is.

Let bij een nieuw harnas op de naamketen. Een kale naam zoekt vanuit de container omhoog en komt dan langs de items van het hoofdharnas voordat hij de wortel bereikt, dus namen als `Casus`, `Jaar`, `Variant` en `Pad_Z` binden aan het hoofdharnas zodra je ze niet zelf definieert. Verwijs naar modelcode daarom met een absoluut pad.

## Trap 4: allocatie draaien

Voor het testen van het allocatiemechanisme hoeft de hele sectorlijst niet mee. Beperk `ModelParameters/SectorAllocRegioTabel` in `cfg/main/ModelParameters.dms` tot de regels die je nodig hebt: commentarieer de rest in `Elements/Text` uit en zet `unit<UInt8> SectorAllocRegioTabel := range(uint8, 0b, <aantal>b)` op het overgebleven aantal; `ModelParameters/SectorAllocRegio` neemt dat aantal over. Let op de komma's: de eerste actieve regel heeft geen voorloopkomma, de rest wel. Terugzetten niet vergeten, en kondig zo'n tijdelijke inkorting aan bij de buursessies, want hij is niet committeerbaar.

De uitkomst voor de overgebleven sector is identiek aan die in de volledige run, mits die sector niet van verdringing door de weggelaten sectoren afhangt.

Gemeten rekentijden op zichtjaar 2030, WLO_hoog_NbSGenuanceerd, van voordat de sector Landbouw aanstond en van voor #658 (sinds die commit is 2040 het eerste zichtjaar en bestaat 2030 niet meer; de verhoudingen gelden nog, de absolute tijden zijn een ondergrens):

| Wat | Tijd |
|---|---|
| volledige lijst, zeven regels, sinds de cumulatieve vormtoets van #643 | 72 min |
| alleen Waterberging op Waterbergingsregio | 6,3 min |
| alleen Wonen op NVM | 8 min |
| alleen Werken op NVM, 30 iteraties | 18 min |
| Wonen op NVM plus Waterberging | 12,6 min |
| Diagnose-set met 30 indicatorwaarden, los van de allocatie | 7,3 min |

Een volledig zichtjaar koud herbouwd kost ongeveer 64 minuten: basisdata circa 100 s, variantdata circa 230 s, allocatie circa 3.850 s, indicatoren circa 1.030 s, diagnose circa 460 s.

Twee valkuilen bij het inkorten. `Classifications/Modellering/StandVar_Prep` hangt af van `SectorAllocRegio/Uq_Sectors/HasWerkenSector`, dus zonder werken verdwijnen de banen-standvariabelen en breekt alles wat daarop leunt. En de bestandsnaam van de standtifs bevat `SS-<aantal xSubsectors>`. Dat getal telt de subsectoren van de actieve sectoren: `Classifications/Actor/Sector` wordt opgebouwd uit `SectorAllocRegio/Uq_Sectors/Sectorname`, en `xSubsector` is de union over die sectoren. Commentarieer je een AllocRegio-regel uit terwijl de sector zelf via een andere regel actief blijft, bijvoorbeeld Wonen op COROP terwijl Wonen op NVM blijft staan, dan verandert `Uq_Sectors` niet en blijft de naam gelijk, zodat bestaande tifs vindbaar blijven. Zet je een hele sector aan of uit, dan schuift het getal en zijn de bestaande tifs onbereikbaar, ook voor de indicatorenkant met `StandAllocatieOntkoppeld` op TRUE. Met Landbouw aan, de stand sinds #780, is de naam `SS-26`; zonder Landbouw `SS-11`, want die sector brengt vijftien subsectoren mee. Een sector aan- of uitzetten is dus geen instelling die je vlak voor een levering nog even meeneemt: het is een volledige herberekening van alle varianten en alle zichtjaren.

Voor indicatorcontroles is de allocatie vaak helemaal niet nodig: met `StandAllocatieOntkoppeld` op TRUE leest de indicatorenkant de stand uit de tifs. De batchscripts zetten die omgevingsvariabele; de default in `ModelParameters.dms` is FALSE en geldt alleen voor de GUI en losse aanroepen, dus zet hem zelf bij een losse aanroep. Vergeet je hem, dan rekent een aanroep die de beginstand van een zichtjaar nodig heeft de allocatie van het zichtjaar ervoor opnieuw en schrijft hij diens stand opnieuw weg, met exit 0 en zonder foutregel. Zo schreef op 21 november 2026 een telharnas op de claim van stedelijk groen in Zuid-Holland de stand van 2040 opnieuw, na de allocatie van 2050 die erop rustte: 465 s in plaats van een paar seconden lezen. Daar paste de nieuwe stand nog bij 2050, want de configuratie was niet veranderd; met een configuratie die sinds de run veranderd was, had 2050 op een andere stand gerust dan er daarna op schijf stond.

### Een lijst van een element komt als kale string uit een if

Een tweede PowerShell-valkuil in dezelfde familie. `$regios = if ($x) { @('a','b','c') } else { @($y) }` geeft in de else-tak geen lijst maar de string `$y`, want een if-statement geeft zijn uitkomst als reeks terug en een reeks van een element wordt daarbij het element zelf. `$regios.Count` is dan nog steeds 1, maar `$regios[0]` is de eerste LETTER. Zo draaide `RunIndicatoren.ps1` van 13 tot 14 september 2026 met `-IndicatorRegio NL` op de indeling `N` en viel de export om op een onbekende indeling, terwijl `Landschappen` (vier elementen) gewoon werkte. Zet `@( )` om het hele if-statement: `$regios = @(if ($x) { ... } else { $y })`.

### Vraag een exportkolom niet via de tabel op

Een item onder `/Indicatoren/<casus>/Zichtjaren/Export/PerNederland/Tabel/...` opvragen trekt de hele tabel en daarmee elke indicator die erin staat: na tien minuten nog niet klaar. De losse `Per_NL`- en `Per_Regio`-items eronder kosten 15 seconden als hun keten licht is, en bewijzen hetzelfde. Leest de keten meer zichtjaren, zoals `Verharding/Result` van Y2120 (523 s, zie trap 1), dan kost ook zo'n los item minuten en schrijft het onderweg kaarten.

Let ook op het pad: de exportcontainer hangt onder `Zichtjaren`, dus `/Indicatoren/<casus>/Zichtjaren/Export/...` en niet `/Indicatoren/<casus>/Export/...`.

## Het lenen van een allocatiestand bestaat niet meer

Tot #870 (oktober 2026) kon een variant via de kolom `StandVanVariant` in `VariantK.dms` de standtifs van een andere variant lezen en haar eigen allocatie overslaan; `Test-LeenAanname` in `RunAllocatie.ps1` bewaakte de aanname eronder. Sinds Landbouw alloceert (#780) leende geen enkele variant meer, en met #870 zijn de kolom, de toets en de afgeleide namen (`StandCasus_name`, `Variant_LeentStand`) verwijderd: elke variant alloceert zelf en de indicatorenkant leest de stand onder `Casus_name`. Kom je in een oudere commit of een log een lenende variant tegen, dan is dit de verklaring.

## Een productiereeks draaien

### RunAllocatie.ps1, niet RunAll.cmd

Gebruik voor een reeks over alle zichtjaren `batch/RunAllocatie.ps1`. Het heette tot 11 november 2026 `Run2120.ps1`; op een tak die main sindsdien niet binnenhaalde heet het nog zo. Het script zet `StandAllocatieOntkoppeld` en `VariantDataOntkoppeld` als omgevingsvariabele, verwijdert `LocalDataProjDir` zodat GeoDMS die uit `LocalDataDir` plus de naam van de map boven `cfg` afleidt, haalt de zichtjaren met `@statistics` uit de configuratie, draait basedata, dan variantdata per variant, dan per variant en zichtjaar een eigen GeoDmsRun-proces, en stopt bij de eerste stap met exit 1 of met een `[E]`-regel in het log, of die vastloopt (zie Bewaak de voortgang, niet het einde). Elke stap krijgt een eigen log met tijdstempel en een regel in `batch/log/runallocatie/status.tsv`; met `-StartBij <stapnaam>` pak je de draad op waar hij bleef, en `-DiagnoseNaZichtjaar` laat het harnas meedraaien zodat de run zijn eigen bewijs achterlaat.

Waarom een proces per zichtjaar: niet de rekentijd maar het geheugen en de herstartbaarheid. Alle zichtjaren in een proces is een veelvoud van de vier waarbij het in augustus 2026 omviel, en bij een val halverwege is nu alleen dat zichtjaar kwijt. `RunAll.cmd` draait met `StandAllocatieOntkoppeld` op FALSE alle zichtjaren in een proces en kan dit niet; hij zet bovendien `LocalDataProjDir` hard, en dat pad moet dan met de naam van de werkkopie meebewegen.

Zichtjaar 2030 doet niet mee: `Model_FirstZichtjaar` staat op 2040 en `Classifications/Time` leidt de reeks daaruit af. De TIGRIS-claim voor 2030 ligt in veel regio's onder de stand van het basisjaar, en omdat het model niet kan slopen om een claim te halen komt daar alleen overrealisatie uit.

Reken op ongeveer 66 minuten per zichtjaar op een rustige machine en tot het dubbele met sessies ernaast; de curve zegt niets over de vordering van de reeks. Vanaf de claimhorizon van 2060 staat de wonen- en werkenclaim stil, dus die blokken alloceren alleen nog wat de opleggingen slopen, maar doorlopen wel alle iteraties. Dat is de eerste plek om te kijken als een reeks korter moet.

Leg voordat je start vast welke build, welke ontkoppelschakelaars en welk LocalData-pad de reeks gebruikt. Geen van die drie staat in de configuratie; zonder die notitie is achteraf niet te zien onder welke instellingen de cijfers zijn ontstaan.

### Start de reeks buiten de sessie

Een batch die je vanuit een Claude-sessie start met `Start-Process` of als achtergrondopdracht hoort bij de procesboom van die sessie. Wordt de sessie herstart, bijvoorbeeld omdat de gebruikslimiet is bereikt of de app opnieuw verbindt, dan ruimt het harnas die boom op en gaan het batchscript en de GeoDmsRun eronder mee; het staplog breekt dan midden in een regel af en `status.tsv` krijgt geen regel voor de stap. Op 2026-09-11 kostte dat een zichtjaar van veertig minuten.

Start een reeks daarom via WMI, zodat het proces onder `WmiPrvSE.exe` hangt en niet onder de sessie:

```powershell
$pw = "$PSHOME\pwsh.exe"
$r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
  CommandLine      = "`"$pw`" -NoProfile -ExecutionPolicy Bypass -File `"<pad>\hervat.ps1`""
  CurrentDirectory = '<werkkopie>'
}
```

Gebruik pwsh 7 en niet `powershell.exe`. `RunAllocatie.ps1` zet `$ErrorActionPreference = 'Stop'` en roept GeoDmsRun voor de zichtjaren aan met `2>&1`; onder Windows PowerShell 5.1 wordt dan de eerste regel die GeoDmsRun naar stderr schrijft, zoals een gdal-fout, een afbrekende fout. Het script stopt, schiet GeoDmsRun af en schrijft geen MISLUKT en geen regel in `status.tsv`, zodat het eruitziet als een harde kill van buitenaf (2026-09-23). Geef het volle pad mee: WMI zoekt op zijn eigen PATH, en zonder pad geeft `Create` ReturnValue 9. Neem het pad uit `$PSHOME`: `(Get-Command pwsh.exe).Source` kan naar de koppeling onder `WindowsApps` wijzen, en daarmee geeft `Create` ReturnValue 8 (2026-12-26).

Zet de aanroep van `RunAllocatie.ps1` met een `*>`-omleiding naar een consolelog in dat startscript, want `Win32_Process.Create` heeft geen uitvoerkanaal, en zet er een try/catch omheen die de melding naar hetzelfde log schrijft. Controleer daarna dat de `ParentProcessId` van het nieuwe proces bij `WmiPrvSE.exe` hoort. Hetzelfde geldt voor alles wat langer moet leven dan de sessie: een generatiestap van een uur, een reeks diagnoses.

### Bewaak de voortgang, niet het einde

Een GeoDmsRun kan vastlopen zonder ooit te eindigen. Op 11 november 2026 hing een allocatie van Noord-Holland ruim twee uur in Provincie_Werken Iter_13 (zie Welke GeoDMS), terwijl de sessie wachtte op de melding dat de keten klaar was. Die melding komt bij een hangend proces nooit. Processortijd helpt niet om het te zien: het vastgelopen proces draaide met acht threads op volle kracht. Wat wel onderscheidt is dat het niets las, niets schreef en geen paginafout maakte, en dat zijn log niet groeide.

Daarom starten `RunAllocatie.ps1` en `RunIndicatoren.ps1` GeoDmsRun via `Invoke-GeoDmsRun` uit `batch/Waakhond.ps1`. Die kijkt elke minuut naar de echte lengte van het staplog en naar de gelezen en geschreven bytes en de paginafouten van het proces (`Win32_Process`). Verandert geen van die vier `-WaakhondMinuten` lang (standaard 15), dan stopt hij het proces op zijn PID en zet hij een `[E]`-regel met de reden onder het staplog: de laatste voortgangsregel uit het log, met het item en de iteratie, en het aantal bezette threads. Beide scripts starten zo'n stap dan nog `-HerhalingenNaVastlopen` keer opnieuw (standaard een keer), met een eigen log, want het vastlopen van 11 november kwam bij herhaling niet terug; loopt hij weer vast, dan telt de stap als mislukt en stopt het script. Hervat `RunAllocatie.ps1` met `-StartBij`. Een diagnosestap in `RunAllocatie.ps1` mag vastlopen zonder dat de reeks stopt. Een eigen keten die GeoDmsRun zelf aanroept, leest `batch/Waakhond.ps1` in (`. .\Waakhond.ps1`) en gebruikt dezelfde functie, met een verwachte piek en een soort voor de gedeelde rij (zie De gedeelde rij voor zware runs).

Kijk daarnaast zelf op anderhalf keer de verwachte duur in het log, in plaats van alleen op het eindsignaal te wachten. Een allocatie van een zichtjaar voor Noord-Holland duurt ongeveer tien minuten, een landelijke 35 tot 70 minuten (de reeksen van september en oktober 2026).

Lees de lengte van een staplog niet uit de mapvermelding. Windows werkt die van een bestand dat open staat om te schrijven pas bij als de schrijver het sluit of doorspoelt, dus `Get-ChildItem` toont minutenlang een verouderde omvang. Lees de echte lengte door het bestand met gedeelde toegang te openen (`[IO.File]::Open(pad, 'Open', 'Read', 'ReadWrite')`), en tel de `[E]`-regels in het log als tweede signaal.

### Tag de codestand

Een productierun beslaat uren en loopt vaak op meerdere machines tegelijk, terwijl de branch ondertussen doorloopt. Zet daarom bij de start een annotated tag op de commit die draait, met de conventie `oplevering_<project>_<datum>`:

```bash
git tag -a oplevering_NL2120_20260829 <commit> -m "..."
git push origin oplevering_NL2120_20260829
```

Zet in de boodschap wat later niet meer te reconstrueren is: welke varianten op welke machines, de zichtjaren, de engine, en de afwijkingen van de standaardopzet. De getagde commit hoeft niet de laatste te zijn die `cfg/` raakte; een commit die alleen `.claude/` of `batch/` wijzigt verandert de berekening niet, maar schrijf dat expliciet in de tag. Wat je niet in de tag zet is wat je niet hebt gecontroleerd: draaien er meerdere machines, dan is `git rev-parse HEAD` op elke machine het bewijs, en zonder dat bewijs hoort er een voorbehoud in de boodschap.

### Ververs de werkkopie niet zolang een reeks loopt

Elke GeoDmsRun-stap laadt de configuratie bij het starten. Een `git pull` in de werkkopie halverwege een reeks laat opeenvolgende stappen daarom op verschillende code draaien, en niets meldt dat. Op 2026-08-27 kwam er tijdens de productierun van #658 een pull binnen, vermoedelijk vanuit Visual Studio: de variantdata van de ene variant was voor de pull geschreven en die van de andere erna.

Moet het toch, bepaal dan eerst per gewijzigd item of het boven of onder de ontkoppellijn ligt. Boven betekent dat een ontkoppeld bestand ervan afhangt: dat bestand opnieuw maken en de allocatie over. Onder betekent dat elke allocatiestap het live rekent en de eerstvolgende stap het vanzelf meeneemt. Dat is per commit anders en aan de bestandsnaam niet te zien. Leg bij een oplevering vast op welke commit elke stap draaide; de tag is het startpunt en `status.tsv` geeft de tijdstippen.

### Een aparte productiekopie bijwerken

Een aparte productiekopie loopt achter zodra de hoofdlijn doorgaat en kan ongecommit werk dragen dat de hoofdlijn al heeft ingehaald. Neem daar nooit een bestand ongezien over; toets per bestand met een drieweg-merge tegen de basis waarop de kopie staat:

```bash
git show "<basis>:<pad>"        | tr -d '\r' > base
git show "origin/NL2120:<pad>"  | tr -d '\r' > ours
tr -d '\r' < "<productiekopie>/<pad>" > theirs
cp ours merged && git merge-file merged base theirs
```

Normaliseer de regeleinden, anders conflicteert het hele bestand op CRLF tegen LF. Wat als toevoeging overblijft is het echte verschil; is dat leeg, dan is de productiekant ingehaald. Een oplevertag die alleen daar staat haal je op met `git fetch <productiekopie> refs/tags/<naam>:refs/tags/<naam>`.

## Meerdere sessies op een machine

In een werkkopie draaien regelmatig meerdere sessies tegelijk, zonder aparte worktrees, en soms met een productiekopie ernaast. Alles in dit kopje volgt uit twee feiten: elke GeoDmsRun-stap parseert de hele configuratie opnieuw, en alle processen op dezelfde `%LocalDataProjDir%` delen de ontkoppelde bestanden.

### Voor je schrijft

Draai `git status` en kijk naar de mtime van de bestanden die je gaat wijzigen, vlak voordat je schrijft. Commit alleen je eigen bestanden met een expliciete `git add`; het recept voor eigen hunks staat in de skill rs-issues.

In een worktree resolvet `%LocalDataProjDir%` naar `%LocalDataDir%/<naam van de map boven cfg>`, waar de ontkoppelde data van het hoofdproject niet staat. End-to-end-tests op dataniveau kunnen daar dus niet. Leg geen junction naar de LocalData van het hoofdproject zonder dat expliciet af te stemmen: dat geeft schrijfrisico in de echte ontkoppelde data.

### Schrijven in cfg terwijl anderen draaien

Een half opgeslagen bestand van een andere sessie is ongeveer een minuut lang dodelijk voor elke stap die in dat venster start. Met veel sessies in een werkkopie is dat een tarief en geen incident.

Schrijverskant: draai de parse-check voordat je de editor verlaat, als onderdeel van het opslaan. `GeoDmsRun.exe "/L<log>" <cfg>\main.dms /ModelParameters/StudyArea` kost drie seconden en vuurt op elk parseerbaar defect in de hele boom; exit 2 is een parse- of laadfout, toets ook op `[E]`. Kondig een bewerking in `Templates/` bij de buursessies aan als hij langer duurt dan een minuut.

Lezerskant: valt jouw run om op een bestand dat je niet herkent, parseer dan eerst opnieuw voordat je gaat uitzoeken. Een controle gaf exit 2 met vijftien foutregels en 57 seconden later exit 0. Meld een parse-fout pas als hij de tweede keer nog staat.

Afstemmen: `ListAgents` toont de buursessies en `SendMessage` bereikt ze rechtstreeks. Doe dat uit jezelf zodra je een buursessie in dezelfde werkkopie ziet, niet pas als er iets omvalt. Meld wat er brak en waarom, vraag hoe lang de ander nog in `cfg/` zit, spreek af dat de ander eerst commit en daarna alleen leest, en zeg wat er in jouw venster naast kan: een diagnosestap van een paar minuten naast een allocatie wel, een tweede allocatie niet. Een sessie die vanuit een eigen scratchpadkopie draait parseert de gedeelde boom niet en bezet het schrijfslot dus niet.

Welke ongecommitte wijziging nog in gebruik is lees je af aan de commandline van de draaiende processen, niet aan de mtime:

```powershell
Get-CimInstance Win32_Process -Filter "Name='GeoDmsRun.exe'" |
  Select-Object ProcessId, CreationDate, CommandLine
```

Die geeft per run het configpad, het item en het logpad, en dat logpad wijst meestal naar de scratchpadmap van de sessie die hem startte. Groepeer daarnaast op mtime: bestanden uit dezelfde minuut zijn een sessie.

### Twee processen op dezelfde LocalData

Draai geen `CommitChecks/MakeBaseData*` of iets anders dat ontkoppelde bestanden genereert zolang een ander GeoDMS-proces op dezelfde `%LocalDataProjDir%` actief is, ook niet met een openstaande GeoDmsGuiQt. De toets is of er uberhaupt een ander proces op die LocalData draait, niet of dat proces het bestand in kwestie schrijft: een lezer is net zo hard geraakt als een schrijver. Draait er iets, herstel dan niet zelf maar meld het en wacht.

De botsing heeft twee gezichten. Schrijvende kant: de generator verwijdert het doelbestand en schrijft het opnieuw; houdt een ander proces het open, dan faalt de delete met `Permission denied`, faalt GDAL op `cannot open dataset` en blijft een stub achter. Volgende runs vallen dan om op de IntegrityCheck van een heel ander item. Lezende kant: een run die het bestand inleest terwijl het net wordt weggeschreven valt om met `gdal Error: Using code not yet in table`. Dat lijkt een fout in een klassificatie, terwijl config en bestand achteraf heel zijn. Gemeten op 2026-08-27: een BBG-tif van 8,2 MB werd teruggeschreven naar 970 KB nullen en een allocatierun van 87 minuten viel erop om. Herstellen is het schrijvende item los opvragen, meestal een halve minuut.

Een generatiestap die door een timeout van de aanroepende sessie wordt afgekapt laat een half geschreven bestand achter dat er goed uitziet: het bestaat, is niet leeg en de header leest. Een controle op lege tifs met een drempel van een paar honderd bytes laat het door. Toets na een afgebroken generatie de omvang tegen een vergelijkbaar bestand (25m tegen 25m) en forceer een echte lees met een aggregatie; het item opvragen raakt alleen de header. Geef generatiestappen en lussen met GeoDmsRun-aanroepen op een gedeelde LocalData een ruime timeout of draai ze in de achtergrond, want wordt zo'n aanroep afgekapt, dan ruimt de harness de procesboom op.

Een proefrun op de gedeelde LocalData schrijft ook buiten de map van de allocatie. `/Diagnose/GenerateAll` zet 38 kaarten van het zichtjaar in `Indicatoren/<casus>/`, met hun zijbestanden 114 bestanden, en overschrijft daarmee zonder waarschuwing de kaarten van de productierun. Zet bij een proef onder een label dus ook `Indicatoren/<casus>` opzij, niet alleen `Allocatie/<casus>` en `Diagnose`, of kopieer die kaarten vooraf weg en zet ze daarna terug. Met `IndicatorenOntkoppeld` leest een later zichtjaar uit die map de ketens van zijn voorganger; opzij zetten gaat dan alleen bij het eerste zichtjaar. Welke bestanden een stap schrijft staat in de regels `storage write` van het log. Gemeten op 2026-11-04 bij #872.

### Nooit op procesnaam opruimen

Een productierun kan uren beslaan en draait vaak naast andere sessies. Ruim GeoDmsRun daarom nooit op naam op:

```powershell
Get-Process -Name GeoDmsRun | Stop-Process -Force   # FOUT
```

Dat raakt elk GeoDmsRun-proces op de machine, ongeacht welke werkkopie eronder draait, en kostte een productierun al eens een zichtjaar en een herstart. Gebruik het PID, of filter op het volledige configuratiepad van je eigen kopie:

```powershell
Get-CimInstance Win32_Process -Filter "Name='GeoDmsRun.exe'" |
  Where-Object { $_.CommandLine -match [regex]::Escape('<werkkopie>\cfg\main.dms') } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

Match op het volledige pad tot `cfg` en niet op de mapnaam: een scratchpadkopie heet ook `RSopen_NL2120` en een productiekopie draagt die naam als voorvoegsel, dus een match op de mapnaam raakt ze allemaal en gaf al eens vals alarm over twee scratchpadprocessen met elk een eigen uitvoermap. Of een proces werkelijk in een gedeelde LocalData schrijft zie je aan `AllocatieFileName` in die configuratie of aan de mtimes in de doelmap, niet aan het configuratiepad.

### De processenlijst zegt niet of de baan vrij is

Een reeks diagnosestappen draait elk item als een eigen GeoDmsRun-proces. Tussen twee items zit een gat van een paar seconden waarin er niets draait. Wie op dat moment kijkt ziet een lege lijst en concludeert dat de machine vrij is. Kijk dus naar de mtime van het logbestand van de ander, of vraag het gewoon.

### De gedeelde rij voor zware runs

Elke stap van `RunAllocatie.ps1` en `RunIndicatoren.ps1`, en elke diagnose van trap C in `ToetsOplevering.ps1`, vraagt eerst een plek in de rij `C:\LocalData\Coordinatie\rij`, via `Invoke-GeoDmsRun` in `batch/Waakhond.ps1`, en start GeoDmsRun pas als hij past. Dat gebeurt op elke machine; op een machine zonder die map maakt de eerste stap hem aan. Het budget van 480 GB (`$RijBudgetGB` bovenin Waakhond.ps1) is afgestemd op OVSRV08; op een machine met minder geheugen beschermen daar alleen de regels over landelijke en regionale runs, niet het budget. Passen betekent dat de verwachte pieken van de lopende claims, het werkelijke eigen geheugen van GeoDMS-processen zonder claim (ook een GUI) en de eigen piek samen onder 480 GB blijven, dat er geen tweede landelijke run loopt, en dat er naast een landelijke hooguit een regionale loopt. Wie eerder vroeg, gaat voor zodra hij past. Een wachtende stap zegt in het schermlog van de keten waarom hij wacht en wie er voor gaan; de wachttijd telt niet mee in `status.tsv`. De piek en de soort komen uit `-RijPiekGB` en `-RijSoort`, standaard naar `ModelParameters/StudyArea`: voor de allocatie 350 GB landelijk en 50 GB regionaal, voor de indicatoren 200 en 100 GB, met marge boven de zwaarste runs die in november 2026 op OVSRV08 gemeten zijn; een onleesbare ModelParameters telt als landelijk. Rekent een stap zwaarder dan dat, geef dan een hogere `-RijPiekGB` mee, want een te lage piek laat runs starten die samen niet passen en laat de geheugenrem de stap stoppen. `. .\batch\Waakhond.ps1; Get-RijStand | Format-Table` toont wat er in de rij staat. De rij regelt geen voorrang tussen sessies; dat blijft bij de coördinatie (`C:\LocalData\Coordinatie\rij.md`).

Een run die al loopt, bewaakt de geheugenrem in `Invoke-GeoDmsRun`. Hij meet elke 5 seconden het eigen geheugen van de GeoDmsRun en de commit van de machine. Komt het eigen geheugen boven 1,25 keer de claim (`$RijRemFactor`), dan stopt hij de run op zijn PID. Komt de commit van de machine boven 87,7 procent van de commitlimiet die Windows meldt (`$RijMaxCommitAandeel`: 540 GB op de 616 GB van OVSRV08, 711 GB op de 811 GB van OVSRV09), dan stopt hij alleen de run die van de lopende runs in de rij het verst boven zijn claim zit, in GB; een run binnen zijn claim stopt dus nooit zolang een andere erboven zit. `RunAllocatie.ps1` en `RunIndicatoren.ps1` zetten die grens bij hun start in het schermlog. Een pagefile die Windows zelf beheert, groeit pas als de commit de limiet nadert, en de rem stopt een run eerder; geef een machine voor landelijke runs dus een pagefile met een vaste grootte. Een GeoDMS-proces zonder claim kan hij niet stoppen. De reden komt als `[E]`-regel onder het log, en `RunAllocatie.ps1` en `RunIndicatoren.ps1` starten zo'n stap niet opnieuw. De aanleiding was een losse meting op 16 november 2026 met een claim van 180 GB, die tot 587,5 GB groeide en de machine op 615,6 van 616 GB commit bracht.

Of een run swapt, staat in het geheugenlog: `Invoke-GeoDmsRun` schrijft naast het log van elke stap een tabel `<stap>.geheugen.tsv`, met elke 15 seconden het geheugen van de run, het vrije fysieke geheugen en de commit van de machine, het gebruik van het wisselbestand en de pagina's die Windows inlas en wegschreef. Na de stap staan de uitersten in een regel op het scherm. Groeit het wisselbestand, dan is er geswapt; de kolommen over de machine tellen ook de runs mee die ernaast liepen.

Reken bij een planning op de wachttijd. De landelijke run van #879 (BAU, WLO hoog, 2040 tot en met 2060) rekende op 2026-11-16 ongeveer 3,7 uur over zijn acht stappen en wachtte ongeveer 7,1 uur in de rij achter landelijke allocaties van andere sessies. De rekentijden bovenaan deze skill en in `status.tsv` zeggen dus niet wanneer de uitkomst er is. Noem bij een toezegging de doorlooptijd, en kijk vooraf met `Get-RijStand` wat er voor je in de rij staat. Kijk je op anderhalf keer de verwachte duur in het log (zie Bewaak de voortgang), tel dan vanaf het moment dat de stap uit de rij komt en niet vanaf de start van de keten.

Een losse meting uit de shell doet mee door ook `Invoke-GeoDmsRun` te gebruiken, met een eigen schatting van de piek:

```powershell
. C:\ProjDir\<werkkopie>\batch\Waakhond.ps1
$r = Invoke-GeoDmsRun -Exe $Exe -Argumenten @("/L$log", '/S1', '/S2', '/S3', $Cfg, '/Diagnose/GenerateAll') -Log $log `
        -WaakhondMinuten 15 -RijPiekGB 90 -RijSoort landelijk -RijWat 'zeef wonen landelijk, RS-main'
```

De claim hoort bij het script dat wacht en daarna bij zijn GeoDmsRun. Duurt de meting meer dan een paar minuten, zet deze regels dan in een startscript dat je via WMI start (zie Start de reeks buiten de sessie). Een GeoDmsRun die je rechtstreeks start, telt de rij wel mee met zijn werkelijke geheugen, maar hij wacht niet, heeft geen geheugenrem en de rij ziet alleen wat hij al gebruikt: de meting die op 12 november 2026 tot 210 GB groeide, begon klein.

### Toetsen terwijl een ander draait: een losse kopie van cfg

Schrijven in `cfg/` botst met elke lopende reeks GeoDmsRun-stappen. Wachten op een schrijfvenster hoeft niet: de configuratie is 4,5 MB en vrijwel alle databronnen hangen aan `%sourceDataDir%`, dus een kopie doet het net zo goed.

```bash
cp -r cfg Data git.txt /pad/naar/scratchpad/RSopen_NL2120/
```

`Data` en `git.txt` moeten mee omdat vier bronnen aan `%ProjDir%/Data` hangen: de SOMERS-datasheet, de CBS-kerncijfers per wijk en buurt, en twee classificatietabellen. Zonder die map parseert de kopie schoon met exit 0 en valt hij pas om zodra een keten de csv opent, met 49 foutregels op `cannot open dataset`.

Maak je de kopie met `git archive`, bijvoorbeeld om hem op een commit vast te zetten, dan ontbreekt `cfg/main/ConfigSettings.dms`. Dat bestand met de paden van de machine staat in `.gitignore`. De regeleindes komen wel goed, want `.gitattributes` zet ze ook in het archief op CRLF. Op 2026-11-16 gaf de naamcontrole op zo'n bevroren kopie daardoor exit 2 met `Cannot open configuration file` op ConfigSettings.dms. Kopieer ConfigSettings.dms dan uit de werkkopie mee.

Houd het pad van de kopie kort. De langste paden onder `cfg` tellen zelf 90 tekens, en zodra een include boven de 260 van Windows komt, stopt GeoDmsRun met exit 2 en `Cannot open configuration file` op dat bestand. Met de scratchpad van een sessie in een worktree ervoor was dat op 2026-09-22 al zo, 261 tekens bij `SourceData/Energie/analysekaarten`; een map direct onder `%TEMP%\claude` past wel.

De naam van de map boven `cfg` bepaalt waar `%LocalDataProjDir%` heen wijst: `%LocalDataDir%/<naam van de map boven cfg>`. Heet de kopie anders dan het project, dan vindt de configuratie de ontkoppelde bestanden niet; dat valt niet op bij het parsen maar pas als een keten er een leest. Heet hij hetzelfde, dan leest en schrijft de kopie in dezelfde LocalData als de werkkopie. `RunAllocatie.ps1` verwijdert de omgevingsvariabele `LocalDataProjDir` juist om deze afleiding te laten werken; vertrouw op de mapnaam en niet op de variabele om de uitvoer te verleggen.

Op een gedeelde LocalData is een item zonder `StorageName` opvragen niet genoeg om niets te schrijven. Een item zonder storage kan een supplier hebben die er wel een draagt, willekeurig ver de keten in, en GeoDmsRun schrijft elk storage-item dat hij moet uitrekenen. Twee voorbeelden: `BaseData/Grondgebruik/IBIS/Result/MilieuzoneWonen` schrijft via de Make-tak een tif zodra een wijziging de fingerprint verandert (vraag een niveau dieper, `Calc_MilieuzoneWonen`, dan blijft het lezen), en elke afnemer van de landgebruikskaart leest sinds #803 `LandgebruikskaartNL2120/Write_Result_SA` rechtstreeks, dus die kaart wordt weggeschreven zodra hij wordt uitgerekend, in elk zichtjaar. Een diagnose op een koolstofindicator voor Y2120 liep zo op 2026-09-02 via `PrevIndicatoren` negen zichtjaren terug en schreef tien landgebruikskaarten in een opleveringsmap opnieuw; ze bleken byte-identiek, dus alleen verschoven mtimes. Er is geen veilig zichtjaar: het zichtjaar bepaalt hoeveel kaarten er meekomen, niet of er wordt geschreven. De parameter `ModelParameters/LandUseMapOntkoppeld` staat nog in de configuratie maar stuurt sinds #803 niets meer.

Ook een kopie met een eigen LocalData schrijft zo in zijn basisdata. Met `BAG_WP5_rel_Ontkoppeld` op FALSE, zoals op main, leest de pandtypering `WP5_rel` uit `AfleidingPandType/Write_WP5`, en die container draagt een StorageName naar `BaseData/Vastgoed/BAG_<datum>_History/WP5/`. Op 2026-11-14 schreven twee tijdelijke meetharnassen in de bevroren kopieen van een proef voor Noord- en Zuid-Holland bij elke run de pandtypering in de BAG-bestanden van hun LocalData opnieuw weg, terwijl ze niets aan de allocatie herrekenden. De bestanden bleken byte voor byte gelijk aan die in een andere LocalData met dezelfde BAG, dus de proef bleef bruikbaar. Vergelijk na een harnasrun in de kopie van een proef de BAG-bestanden met een hash tegen een andere LocalData met dezelfde BAG, voordat je verder op de proef bouwt.

Veiligheid komt van de bestemming van `%LocalDataProjDir%` en van niets anders. Is de uitvoer heilig, zoals een opgeleverde run, geef de map boven `cfg` dan een eigen naam en neem de kosten van het opnieuw maken van de ontkoppelde bestanden voor lief. Kan dat echt niet, behandel de run dan als schrijvend: grep vooraf de keten op `StorageName` en volg elke `:= =` meta-keuze naar de tak die werkelijk wordt gekozen, som de mtimes in de doelmap voor en na op, volg het log tijdens de run op `storage write` zodat je afbreekt in plaats van achteraf ontdekt, en toets gewijzigde bestanden met een hash tegen een schone kopie voordat je iets over schade zegt. Een integriteitscheck op een levering hoort om dezelfde reden op hashes te toetsen en niet op mtimes.

Wil je een uitdraai zien, zet de `StorageName` van dat ene item dan om naar de scratchpad, zodat er niets in de gedeelde `LocalData/Diagnose` belandt terwijl een ander daar schrijft. De kopie is ook de plek om schakelaars om te zetten die in de werkkopie van iemand anders zijn, zoals `IndicatorRegio_ref` op een andere indeling, zonder aan de gedeelde `ModelParameters/Advanced.dms` te komen.

## Een nieuwe restrictie- of stimuliset inlezen

De restrictie- en stimulikaarten die RSopen leest als `SourceData/Restricties/<sector>/<hardheid>` en `SourceData/Stimuli/...` worden niet in RSopen gemaakt. Ze komen uit het aparte GeoDMS-project pbl-nl/model-RS-RuimtelijkeRestricties, eigendom van PBL en los van ObjectVision/RSopen. Hoe dat project is opgebouwd en waar je een laag of hardheid aanpast staat op de wikipagina Restrictie-generatie.

Een nieuwe set in RSopen brengen gaat in vier stappen.

1. Draai het restrictieproject. Het verwacht zijn brondata op `%sourceDataDir%/Ruimtelijke_Restricties`; `sourceDataDir` staat in `HKCU\Software\ObjectVision\<machinenaam>\GeoDMS` en geldt voor alle GeoDMS-projecten tegelijk. Staat de boom een niveau dieper, dan stopt de run meteen op het CBS-gebiedsindelingenbestand en faalt daarmee de hele optelling, dus toets dat pad met `Test-Path` voordat je draait. Het schrijft naar `%LocalDataProjDir%/Output/<tijdstempel>/Restricties_<sector>_<hardheid>.tif`, en de stimuli op dezelfde manier.
2. Kopieer die map met de hand naar `%RSo_DataDir%/Beleid/Restricties/<tijdstempel>/` (stimuli naar `Beleid/Stimuli/`). De share is alleen-lezen voor Claude: dit doet de gebruiker zelf, of Claude op expliciet verzoek van de gebruiker, en altijd in een nieuwe tijdstempelmap, nooit over een bestaande heen.
3. Zet `ModelParameters/Restricties_filedate` of `Stimuli_filedate` op de nieuwe tijdstempel en schrijf in de Descr wat er in de set anders is dan in de vorige, met het issuenummer.
4. Laad met trap 1 het item `SourceData/Restricties` en toets het log op `[E]`: `SourceData.dms` bouwt per combinatie uit `Actor/Sector_x_ResHardheidK` een bestandsnaam op, en een ontbrekend bestand kan met exit 0 aflopen.

Let op wat er daarna verouderd is. De standtifs, de indicatoruitvoer en de basisjaarzeef zijn met de oude set gemaakt en hebben bewust geen fingerprint op de set, dus niets waarschuwt. Een andere set vraagt een volledige herberekening voordat een uitkomst iets zegt.
