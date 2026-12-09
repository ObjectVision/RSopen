---
name: geodms-valkuilen
description: Stille fouten in GeoDMS-configuratie die geen foutmelding geven maar wel een verkeerd antwoord; naamafscherming en de kale name, poly2grid-volgorde bij geneste polygonen, PropValue op StorageName, ExplicitSuppliers op een container, null-semantiek en Classify, een negatie na een lege opzoeking, BANDS telt vanaf 1, externe grids op hun eigen gridunit, teller en noemer op hetzelfde masker, een te korte handmatige lijst, een StorageName op een item met subitems, een tif zonder interne georeferentie in een map van meer dan 1000 bestanden, en een geschiktheid die een spikkelkaart oplevert. Lees dit voordat je DMS-code in RSopen schrijft of wijzigt.
---

# Stille fouten in GeoDMS-configuratie

Alles hieronder is in RSopen daadwerkelijk misgegaan en gaf geen foutmelding. Een exitcode 0 bewijst bij geen van deze gevallen iets. Loop de lijst langs voordat je DMS-code schrijft, en neem bij twijfel een assertie op; zie de skill rs-draaien.

## Naamafscherming

GeoDMS zoekt een ongekwalificeerde naam omhoog vanaf de plek waar het sjabloon STAAT, niet vanaf de plek waar het wordt geinstantieerd. Een subcontainer in `Templates` met een naam die ook elders in de boom bestaat, schermt die daarmee af voor elke ongekwalificeerde verwijzing vanuit een sjabloon.

De oplossing is niet de container hernoemen maar de verwijzing kwalificeren: schrijf vanuit een sjabloon `/BaseData/` en niet `BaseData/`. Alle verwijzingen naar BaseData en SourceData binnen `cfg/main/Templates` staan sinds augustus 2026 met leidende slash.

Uitzondering: verwijzingen die in samengestelde strings zitten zijn niet met een slash te kwalificeren. Daarom staan `PotentieleStates`, `Suitabilities` en `Beschikbaarheden` in het meervoud naast hun enkelvoudige tegenhanger.

Dezelfde zoekweg loopt ook langs de `using` van de containers boven het sjabloon. Een sjabloon in `Templates/Indicatoren` dat een item van de plek van aanroep met een kale naam wil lezen, kan zo bij een gelijknamig item uitkomen dat via een `using` van `Templates` zichtbaar is. In november 2026 (#439) wees een kale `Impl/` uit `BereikbaarheidGroen_T` naar `/SourceData/RegioIndelingen/impl`. Laat de aanroep zijn eigen container meegeven en spreek die aan met een prefix, zoals `ThisYear/` in `Woondiensten_T` en `BereikbaarheidGroen_T`. `@sourcedescr` laat zien waar een naam werkelijk heen wijst.

### Een gegenereerde container schermt de naam van zijn ouder af

Binnen een container die `for_each_nedv` aanmaakt zoekt een ongekwalificeerde naam eerst in die container zelf. Staat daar een item met dezelfde naam als het ouderitem dat je bedoelt, dan wijst de verwijzing naar zichzelf en meldt GeoDMS Invalid Recursion, met een vervolgfout op een willekeurig ander item in de buurt (in september 2026 een `Unknown identifier org_rel` twee containers verderop). Voorbeeld: `container Delta := for_each_nedv(klassen, 'Totaal * sleutel', ...) { Totaal := add(...); }` waarbij `Totaal` in de generator het totaal van de ouder moest zijn. Geef het ouderitem een andere naam (`NaBAG`) of kwalificeer volledig.

### Een kolom met de naam van wat hij leest, leest zichzelf

Dezelfde afscherming treedt ook op zonder `for_each`. Onder een unit zoekt een kale naam eerst onder die unit zelf, en GeoDMS maakt in namen geen onderscheid tussen hoofd- en kleine letters. Een kolom `attribute<float32> lot (Selectie) := Lot[org_rel]` onder een `select_with_org_rel` leest dus zichzelf en niet het attribuut `Lot` van het domein waaruit geselecteerd is. Bij een uitdraai van de herschatting van werken (#708) gaf dat op 13 november 2026 op `lot` en `insample` de melding `Calulation rule would create a circular dependency` (zo spelt GeoDMS het) en ErrorLevel 1, terwijl de parquet wel werd geschreven, alleen zonder die twee kolommen. Geef de kolom een andere naam dan het bronitem, of verwijs naar het bronitem met zijn volledige pad.

### De schrijfwijze van een naam komt van de eerste definitie die GeoDMS leest

GeoDMS maakt in namen geen onderscheid tussen hoofd- en kleine letters en bewaart elke naam een keer. De schrijfwijze die het eerst geparsed wordt, geldt daarna voor elk item met die naam, waar het ook staat. Verhuist een item naar een bestand dat later geladen wordt, dan kan zijn naam in de GUI en in het log van schrijfwijze veranderen, zonder dat er in dat item iets veranderd is. Bij #440 heette de container `BBG/Dominant` na de verhuizing van SourceData naar BaseData ineens `dominant`, omdat het attribuut `dominant (pand)` in `SourceData/Vastgoed/BAG.dms` nu eerder gelezen werd. Bestanden en uitkomsten bleven gelijk; een kolomkop of bestandsnaam die uit de itemnaam wordt opgebouwd, zou wel mee kunnen veranderen. Geef gelijknamige items dezelfde schrijfwijze, en vergelijk na een verhuizing de itempaden in de logs van voor en na op hoofdletters.

### `Diagnose.dms` heeft geen `using`

De container `Diagnose` kent geen `using` voor Geography of SourceData. Een domein of item daaruit moet er volledig gekwalificeerd staan: `(/Geography/CompactedAdminDomain)` en `const(0f, /Geography/CompactedAdminDomain)`, anders `Cannot find Domain unit`. Sjablonen binnen Diagnose erven dat gebrek.

## De kale `name` in een subcontainer

Een `parameter<String> name` op templateniveau werkt niet meer binnen een subcontainer die zelf een `name` erft. Voorbeeld: binnen `unit<uint64> CompactedAdminDomain := Geography/CompactedAdminDomain` levert een kale `name` de string `CompactedAdminDomain` op, want die unit heeft zelf een `name`.

Op templateniveau valt dat niet op zolang de eigen-naam-eigenschap toevallig gelijk is aan wat je bedoelt. Gebruik binnen zo'n subcontainer nooit een kale `name`; er staat in `IterSubsector_T` een `parameter<String> Subsector_name` naast `name` voor dit doel.

Dit ging in augustus 2026 op zes plekken mis. Twee harde fouten waarbij de allocatie na 98 s omviel, en een stille: `IsSubsectorZelfVervuilendWerk` stond altijd op FALSE, zodat de omgekeerde milieuzonering nooit heeft gewerkt en nijverheid en logistiek wel door hun eigen buffer werden geweerd.

In dezelfde commits zocht `SubsectorKeuzePrioriteit` in `IterSubsector_T` AllocDomain-attributen op met `CompactedAllocDomain_rel` (uint64 tegen ipoint) in plaats van `AllocDomain_rel`, gerepareerd in e4d120e4. Een `_rel` moet naar het domein van het opgezochte attribuut wijzen, niet naar de compacte variant ervan.

## poly2grid bij geneste polygonen

`poly2grid` kent per cel een polygoon toe en laat bij overlap de polygoon winnen die als laatste aan de beurt is. Bij een bron met geneste polygonen bepaalt de leesvolgorde dus de uitkomst, zonder waarschuwing.

Meet bij elke vectorbron die op het raster komt eerst of `sum(opp per polygoon)` groter is dan `union_all().area`. Zo ja, dan is er overlap en moet de volgorde expliciet vastliggen. In een `gdal.vect`-SqlString kan dat met `order by ST_Area(geom) desc`, zodat de kleinste polygoon als laatste komt en wint.

Een wijziging in een SqlString kan de volgorde stil veranderen: een window function partitioneert op geom en sorteert daarmee de output. Zo verdween bij #613 stilzwijgend 1.500 van de 12.233 ha, met exitcode 0. Neem bij zo'n wijziging altijd een areaal-assertie op.

`poly2allgrids(polygonen, grid)` is het alternatief: dat geeft een kruistabel met `polygon_rel` en `grid_rel`, waarmee de tie-break expliciet in de config staat. Alleen de moeite waard bij veel echte gedeeltelijke overlap; bij overwegend nesting is `order by ST_Area(geom) desc` goedkoper en even sluitend.

### Een vlag opzoeken na poly2grid mist de cellen waar een ander record won

Dezelfde tie-break bijt nog een keer zodra je een vlag pas NA de vergridding opzoekt. `poly2grid` kent per cel precies een record toe; `IsPR10_6[per_domain]` telt dan alleen de cellen waar toevallig een record met die vlag heeft gewonnen, en een cel die ook door een record zonder de vlag wordt overlapt valt stil uit de selectie. Een negatie na de vergridding, `NOT(IsWind[per_domain])`, heeft hetzelfde probleem. In het restrictieproject lekte zo 64,5 van 11.576 ha risicocontour weg, zonder melding en met een plausibel ogend areaal.

Selecteer daarom eerst de records op de vlag en vergrid daarna de selectie, en zet een negatie ook voor de vergridding. Leg naast elke vergridde laag een restpost, het areaal van de geselecteerde bron dat niet in het raster terugkomt. Die hoort nul te zijn, en een restpost die niet nul is wijst precies op deze volgordefout.

## dms_ en geos_ lezen een ongeldige polygoon anders

Op geldige polygonen geven de `dms_`- en de `geos_`-operatoren hetzelfde, op ongeveer 1e-8 m2 per element. Op ongeldige invoer lopen ze uiteen, zonder melding. `dms_` leest elk element met de even-oneven-regel, dus twee delen van een element die elkaar overlappen worden een gat, waar `geos_` ze samenvoegt; een unie over elementen heen telt wel elke bedekking mee. Een strik (een ring die zichzelf kruist) verliest in `geos_buffer_multi_polygon` de helft. En `geos_union_polygon` kan een ring met de verkeerde draairichting teruggeven: in `Read_NVM_2011_COROP2022Begrenzing_shp/ZonderBuitengebied/NVM_2011_2` kwam Bergen op Zoom en omgeving onder geos uit op -463,6 km2 en onder dms op +463,6 km2. Een selectie op `area > 0` laat zo'n regio stil vallen.

Luid in plaats van stil, maar ook alleen bij `dms_`: een unie of split-unie neemt zijn raster uit het opgegeven bereik van de values unit en weigert een operand daarbuiten (`lies outside the fixed frame of this fold`); overlay en difference zijn daarop niet nagekeken. `geos_` kijkt niet naar dat bereik. Daarom heeft `rdc_meter` altijd het bereik van Nederland, ook met een provincie als `StudyArea`: de bronnen worden landelijk ingelezen, en met de omhullende van de provincie als bereik vielen de unies van landelijke invoer om, zoals de CBS-grenzen, de BGT-klaverbladen en de Stichtse Rotonde. Het studiegebied bepaalt alleen de omvang van de rasters, via `Geography/x_min` tot en met `y_max`; een berekening die het studiegebied in rechthoeken of tegels deelt, neemt die vier en niet `LowerBound(rdc_meter)`. Ontloop het bereik niet met een cast naar `rdc_meter_base`: GeoDMS wil het juist valideren (ObjectVision/GeoDMS#1353, gesloten als not planned), en een vast bereik laat de dms-folds voor opeenvolgende bewerkingen hetzelfde raster gebruiken. Een buffer kadert elk element op zijn eigen omvang en heeft hier geen last van.

Ook bij geldige invoer verschilt de buffer: GEOS vereenvoudigt de invoer eerst met 1 procent van de afstand, dms houdt elk hoekpunt. Bij 350 m rond twee miljoen panden scheelt het xor-oppervlak 0,1 procent, en de buffer van 250 m rond de grote kernen (`BaseData/Omgeving/BebouwdGebied/GroteKern`) geeft na poly2grid 814 van de 145,6 miljoen cellen van Nederland anders. In de pandtypering wisselt landelijk een paar panden onder dms van twee-onder-een-kap naar vrijstaand, waarschijnlijk omdat hun buffers van 20 cm elkaar daar net niet meer raken. Na een wissel van operatorfamilie is een ontkoppeld bestand dus niet meer hetzelfde, terwijl zijn fingerprint niet verandert; maak de betrokken basedata opnieuw met `AlwaysRemakeDecoupledFiles`.

## ExplicitSuppliers op een container

`ExplicitSuppliers` op een CONTAINER lift niet mee wanneer je een los kind opvraagt. Bij `for_each`-containers kun je een schrijfactie dus niet aan de container hangen en erop rekenen dat hij meekomt.

En let op de plaats in de regel. Heeft het item een expressie, dan komen de eigenschappen NA die expressie, achter een komma. `attribute<X> Y (D) : ExplicitSuppliers = "Z" := expr` geeft "item terminator ';' expected after item definition"; `attribute<X> Y (D) := expr, ExplicitSuppliers = "Z";` is goed. Verwar dit niet met een item zonder expressie, zoals een attribuut dat zijn waarde uit een storage haalt: `attribute<X> Y (D) : StorageName = "...", StorageReadOnly = "True";` is de normale vorm en daar staat de dubbele punt wel meteen achter het domein.

## Een unit als ExplicitSupplier werkt de hele boom eronder bij, aliassen inbegrepen

De andere kant van dezelfde eigenschap. Wijs je een UNIT of container aan als expliciete leverancier, dan bezoekt GeoDMS niet alleen dat item maar de hele zichtbare subboom (`TreeItem::VisitSuppliers` roept `VisitConstVisibleSubTree` aan, rtc/dll/src/tic/TreeItem.cpp), en die loop volgt de refItem-keten: bij `unit X := Y` en `container A := B` gaat ook alles onder Y en B mee. Elk item daarin met een StorageName wordt geschreven, elke IntegrityCheck geevalueerd, ook diagnostische uitdraaien die niemand aanroept.

Zo kwam op 2026-09-11 (#823) de tabel `Tabellen/PerIndeling/Tabel` op de landschapsindeling bij `AfleidingPandType/Write_WP5` terecht: `Tabel := Regio`, `Regio := LandschapsRegio`, daaronder `container BronRiv := Rivieren_NbSGenuanceerd`, daaronder `Sloopgebied/Pand := BAG/PerJaar/Y2023/pand`, en daar staat de schrijver van de WP5-mmd die het proces al leest. Per run 34 minuten wachten op een schrijfhandle, of een hang. De losse kolom `Tabel/Regio_name` opvragen schreef dezelfde csv zonder dit alles, want de storage zit op de unit maar de subboomwandeling niet.

**Regel:** een expliciete leverancier is een data-item (een kolom van de tabel, de kaart zelf), nooit de unit of container, tenzij je bewust alles eronder wilt bijwerken. Aliascontainers naar zware bronnen (`container BronRiv := ...`) maken het bereik van zo'n wandeling onvoorspelbaar; wie een unit toch als leverancier gebruikt moet de boom eronder kennen tot achter elke alias.

## ExplicitSuppliers legt geen volgorde vast

Een expliciete leverancier wordt bijgewerkt, maar het item zelf wacht er niet op: GeoDMS rekent het item en zijn expliciete leverancier tegelijk. Een reeks stappen die na elkaar moet om het geheugen te begrenzen, zoals de banden van een groot raster, loopt zo toch tegelijk. Gemeten op 1 december 2026 (#884) met GeoDms20.30.0.m: de acht banden van de landelijke waterkaart op 2,5 meter begonnen in dezelfde seconde, met de expliciete leverancier eerst op het eindresultaat van de vorige band en daarna op het eerste zware item van de band; de geheugenrem stopte het proces bij 87 en 73 GB.

Een volgorde houdt wel als de stap het resultaat van de vorige als data leest. `OppervlakPerCel_Dicht_T` in `BaseData/Grondgebruik/BGT.dms` laat elke band `IsDefined(sum(<vorige band>/Resultaat))` opnemen in de selectie van zijn vlakken en in zijn koppeling naar AdminDomain; de landelijke groenkaart in 30 banden bleef zo rond 17 GB en kostte 76 s. Zet de controle op een afgeleide nul en niet op de voorwaarde zelf (zie hieronder over `IntegrityCheck = "This"`), en laat die nul in de rekengraaf meetellen, anders vuurt hij niet.

## Een gedeelde tussenuitkomst blijft staan tot de laatste afnemer

GeoDMS rekent een expressie die op meer plekken gelijk is een keer uit en deelt de uitkomst, ook tussen items die verder niets met elkaar te maken hebben. Die uitkomst blijft in het geheugen tot de laatste afnemer haar heeft gebruikt. Rekenen de afnemers tegelijk, dan kost dat niets extra. Rekent de een lang na de ander, dan staat alles wat de eerste met de tweede deelt al die tijd in het geheugen. Dat geldt ook voor twee items in een aanroep van GeoDmsRun: het tweede item houdt vanaf het begin vast wat het met het eerste deelt. Een wachtvoorwaarde, een PhaseContainer of de budgetvlag `/SB30000` helpen dan niet, want die regelen alleen de volgorde, en de latere afnemer heeft de uitkomst nog nodig.

Gemeten op 1 december 2026 met GeoDms20.30.0.m, in een los voorbeeld zonder data met ketens van dertig banden van 50 miljoen cellen, waarin elke band op de vorige wacht. Ketens A en B hebben dezelfde banden.

| Wat er rekent | Hoogste eigen geheugen |
|---|---|
| keten A alleen | 0,86 GB |
| A en B tegelijk in een item | 1,85 GB |
| A en B als twee items na elkaar in een aanroep | 12,3 GB |
| A en B in een item, waarin B op A wacht | 12,3 GB |
| A en daarna een keten met banden die een kolom smaller zijn | 0,89 GB |
| A en B als twee items na elkaar, met de reparatie hieronder | 0,88 GB |

Zo ging het bij #884 met de BGT-oppervlakken. `OppervlakPerCel_Dicht_T` in `BaseData/Grondgebruik/BGT.dms` rekent een landelijke kaart op 2,5 meter in dertig banden van 500 miljoen cellen, en groen, water en bruin hebben dezelfde banden. De rij en kolom van elke cel, `PointRow(id(Raster_2_5m))` en `PointCol(id(Raster_2_5m))`, waren daardoor in de drie kaarten dezelfde expressie, samen 3,7 GB per band, en groen, water en bruin na elkaar in een proces liepen boven de 112 GB. `id()` zelf houdt GeoDMS niet vast, alleen wat eruit wordt afgeleid.

De reparatie is de eerste bewerking op de gedeelde invoer per afnemer laten verschillen. Het sjabloon telt de nul waarmee een band op de vorige wacht bij de celcoördinaten op, `id(Raster_2_5m) + point_yx(Nul, Nul)`, en laat de eerste band op de vlakken van zijn eigen kaart wachten in plaats van op `TRUE`, want ook een constante nul is in elke kaart dezelfde expressie. Een nul in de deler, `PointRow(id(Raster_2_5m)) / (Factor + Nul)`, hielp niet: de rij zelf bleef gedeeld. Groen, water en bruin na elkaar in een proces kwamen landelijk zo uit op 17,7 GB, met dezelfde kaarten tot op het laatste cijfer, en `batch/RunAllocatie.ps1` maakt ze daarom samen in een stap. Het gedrag is gemeld in ObjectVision/GeoDMS#1419, met het voorbeeld zonder data erbij.

## Een StorageName die niemand opvraagt schrijft niets

GeoDmsRun schrijft alleen een storage-item dat wordt opgevraagd of in de keten van een opgevraagd item zit. Een item met een `StorageName` dat in geen enkele `Generate`-lijst voorkomt en nergens als leverancier dient, bestaat dus wel in de boom, maar het bestand ontstaat nooit. Er komt geen waarschuwing, want er is niets mis: niemand heeft erom gevraagd.

Dat is anders dan de valkuil hierboven. Daar staat het kind onder een container die wel wordt opgevraagd en lift de eigenschap niet mee; hier staat het kind helemaal niet in de lijst.

Gebeurd bij `#721`. `WriteStand/Legenda` schreef het zijbestand met de standlegenda en was correct gedefinieerd, maar `Impl/Generate` had `ExplicitSuppliers = "=asList('WriteStand/'+StandVar/path, ';')+Extra_str"`, en `Legenda` is geen StandVar en zat ook niet in `Extra_str`. Gevolg: over twintig standmappen nul zijbestanden, terwijl de leeskant een stand zonder kloppend zijbestand hard weigert. Het eerste zichtjaar schreef nog, het tweede brak, en de hele ontkoppelde indicatorenkant lag stil.

De controle is goedkoop en hoort bij elke nieuwe `StorageName`: grep of het itempad ergens in een `ExplicitSuppliers` of een `Generate` voorkomt. Staat het er niet, dan schrijft het nooit. En de kanarie achteraf is simpeler nog: kijk of het bestand na een run werkelijk op schijf staat.

## Een IntegrityCheck dwingt geen schrijfactie af

Wie het vorige geval wil repareren grijpt al snel naar een `IntegrityCheck`, want dat is bij een `for_each` de enige haak per item: de checkArray. En aan de leeskant is bekend dat een check een sibling met leesstorage wel degelijk afdwingt.

Voor een SCHRIJFstorage werkt dat niet. Gemeten in een losse dms op 2026-09-01, GeoDms20.17.0.m, met een schone uitvoermap:

| geval | wat er staat | exit | tif | zijbestand |
|---|---|---|---|---|
| A | `IntegrityCheck` op het tif-item noemt `strlen(Legenda) > 0` | 0 | ja | nee |
| C | zelfde check, drempel op `> 1000`, als kanarie | 1 | ja | nee |
| D | de legenda staat in de expressie van het tif-item | 0 | ja | ja |
| E | een afnemer een laag hoger leest het tif-item en de legenda | 0 | ja | ja |

Geval C bewijst dat de check in A wel wordt geevalueerd en de waarde van de sibling echt wordt uitgerekend; het bestand ontstaat alleen niet. Rechtstreeks om het item vragen levert het bestand meteen op, dus aan de storage mankeert niets.

De regel: een schrijfstorage vuurt op de datagraaf en niet op de checkgraaf. Wil je een bestand op schijf hebben, zorg dan dat het item als data in de keten zit of expliciet in een `ExplicitSuppliers` of een `Generate` staat. Een check erop is geen vervanging.

Zo ging het bij `#732`. De stand-tifs van de tussenliggende zichtjaren kwamen er wel, want die zijn supplier van het volgende zichtjaar, en het legenda-zijbestand niet, want dat hangt aan geen enkele StandVar. De reparatie zit daarom in `Extra_prev` in `Zichtjaar_T`: elk zichtjaar noemt het `Generate` van zijn voorganger in zijn eigen `ExplicitSuppliers`.

Twee eigenschappen van `ExplicitSuppliers` die daarbij bleken, en die nergens in de documentatie staan. Een supplierpad wordt omhoog gezocht vanaf de container van het item en niet relatief genavigeerd: `../../Y2040/Impl/Generate` geeft `ExplicitSupplier not found`, het ongekwalificeerde `Y2040/Impl/Generate` werkt. En de ketting draagt door: wijst Y2050 naar Y2040 en Y2040 naar Y2030, dan levert een aanroep van alleen Y2050 alle drie de bestanden op.

## Een IntegrityCheck op een tabel die alleen metadata voedt vuurt nooit

Hetzelfde onderscheid, maar dan aan de leeskant en met een venijniger uitkomst: de check staat er, hij is juist geformuleerd, en hij gaat nooit af.

Genereer je items met `for_each_nedv` uit een tabel, dan is die tabel supplier van de expressietekst en niet van de uitkomst. Zodra de tekst is opgebouwd zijn de leveranciers van het gegenereerde item de items die IN die tekst staan. De tabel valt uit de rekengraaf, en een `IntegrityCheck` daarop wordt alleen nog geevalueerd als je de tabel zelf opvraagt.

Gemeten op 2026-09-02 bij `#747`, GeoDms20.17.0.m, met een bewust kapotte tabelregel:

| wat je opvraagt | exit |
|---|---|
| het tabelitem met de check erop | 1 |
| een gegenereerd item, met `@statistics` | 0 |

De reparatie is de toets in de rekengraaf trekken. Zet hem op een parameter met een neutrale waarde en vermenigvuldig die mee in elke gegenereerde term:

```
parameter<Float32> Dekking := 1f
, IntegrityCheck = "sum_uint32(IsDefined(Doel/Jobs6_rel) && !IsDefined(Doel/Cat_rel)) == 0";

attribute<String> Term := '... * BedrijvenSamenstelling/Dekking';
```

Zet in de `Descr` waarom de factor er staat, anders haalt de volgende lezer hem weg als overbodig en is de toets weer dood. Toets zo'n constructie altijd met een kanarie: maak de tabel kapot en stel vast dat het gegenereerde item exit 1 geeft, niet alleen het tabelitem.

### Een toets naast de graaf is de regel en niet de uitzondering

Bij `#772` zijn alle 233 IntegrityChecks in de configuratie geteld op de vraag of ze een afnemer hebben. Tweeëntwintig hadden er geen enkele, en zeventien van de 233 staan in een container die letterlijk `Controle` of `Checks` heet, waarvan zes zonder afnemer. Dat is de soort: iemand zet de eigenschap netjes apart zodat de gewone code er niet vuiler van wordt, en juist die scheiding haalt hem uit de graaf. Vraag je dus bij elke nieuwe toets in zo'n container af wie het item leest, voordat je hem schrijft.

Er zijn twee haken, en welke je nodig hebt hangt af van waar de afnemer staat.

Staat er een gewoon item in de keten dat wel wordt opgevraagd, noem de toets dan in zijn `ExplicitSuppliers`. Dat is het goedkoopst en het laat de toets staan waar hij staat. Let op de richting: hang de haak aan een item BENEDEN de toets in de keten, anders krijg je een kringverwijzing.

Is er geen zo'n item, bijvoorbeeld omdat de afnemers via `for_each` uit strings worden opgebouwd, gebruik dan de `Dekking`-vorm hierboven: een `parameter := 1f` die de toetsen als `ExplicitSuppliers` noemt, meevermenigvuldigd in de gegenereerde expressie. Zet de toetsen dan niet op die parameter zelf maar laat ze aparte items, anders zegt de foutmelding niet welke eigenschap het begeeft.

Twee dingen die zo'n kanarie goedkoop maken, gemeten op 2026-09-04 met GeoDms20.17.0.m.

GeoDMS werkt een leverancier bij VOORDAT het gevraagde item zelf wordt uitgerekend. Een kapotte toets valt dus om zodra zijn eigen data klaar is, niet na de hele keten: de kanarie op `Vlak/Som` in de bodemdalingkosten gaf exit 1 na 1,5 s, ruim voor de kostenketen waar hij aan hangt. Je hoeft een kanarie dus niet te ontzien omdat het gevraagde item duur is.

Het log helpt niet als je de toets heel laat. Er staan alleen `Updating::`-regels voor het gevraagde item zelf en niet voor de items eronder, dus uit een geslaagde run is niet af te lezen welke toetsen zijn meegelopen. In de foutcontext staat de keten wel volledig, van `Updating::[[<gevraagd item>]]` naar `Update(<item met de toets>)`. Kapot maken is daarmee de enige manier om te zien of de haak pakt.

## Een IntegrityCheck die alleen het item zelf is geeft Invalid Recursion

Een booleaanse parameter die zijn eigen waarde als toets wil gebruiken, met `IntegrityCheck = "This"`, valt om met `Invalid Recursion in UpdateMetaInfo detected`. Hetzelfde voor `this`, `(This)` en de eigen naam. Zodra er een operator in de check staat, `This == TRUE` of `This && TRUE`, werkt het wel; `This == 'TIGRIS'` en `this == 1` staan daarom al zonder problemen door de configuratie.

Gemeten op 2026-09-22 met GeoDms20.17.0.m in een mini-configuratie van zes parameters; de expressievorm van het item (gewoon of meta-expressie) maakt niet uit. Gevonden in `SourceData/Plancapaciteit.dms` bij `AlleBestandenAanwezig`, dat met `IntegrityCheck = "This"` op elke aanroep omviel.

Schrijf `This == TRUE`, of zet de toets op een zusteritem dat het item bij naam noemt. Vergeet daarbij de haak in de rekengraaf niet (zie de twee secties hierboven): een check op een item zonder afnemer vuurt nooit.

## Een uitdraai die niet meedraait blijft stil staan

Hetzelfde mechanisme, maar dan verraderlijker, want hier is er wel een bestand: alleen een oud.

`/Diagnose/GenerateAll` heeft `ExplicitSuppliers = "=AsList('Resultaten/'+Checks/name+'/Waarde', ';')"` en dwingt dus alleen de regels uit de tabel `Checks` af. De losse parameters in datzelfde bestand vallen erbuiten. Ze schrijven naar dezelfde map, dragen sinds `#692` wel de casus en het zichtjaar in de naam maar geen tijdstempel, en blijven na een verse ronde gewoon staan zoals ze waren.

Op 31 augustus 2026 ging dat twee keer bijna mis. `grondbalans_bestemmingen` gaf 437,5 ha waterberging op vruchtbare landbouwgrond terwijl de verse uitdraai op nul stond, en `waterberging_perregio` toonde voor BAU een opgave van 28,7 miljoen m3 die `#664` net had afgeschaft. Beide bestanden waren uren oud en van een andere codestand. Wie ze naast de verse getallen legt vindt een tegenspraak die er niet is, of concludeert dat een wijziging niet werkt terwijl hij wel werkt.

Controleer daarom bij elke aflezing de mtime tegen het tijdstip van je eigen run, ook als de rest van de map er vers uitziet.

## Een StorageName op een item met subitems neemt die subitems mee

Zet je een `StorageName` op een item dat zelf subitems heeft, dan rekent GeoDMS die subitems tot dezelfde opslag. Een tif kan alleen een kaart bevatten, dus een subitem dat geen kaart is faalt, en wat erop leunt valt weg terwijl de uitvoer er compleet uitziet.

Gebeurd in de bewijsrun van #824 op 2026-09-16. In `Templates/Indicatoren/Grondgebruik.dms` kregen de zeven bool-kaarten onder `Verandering` een schrijver op het item zelf, terwijl hun aggregaties eronder stonden:

```
attribute<bool> Verstedelijking (AdminDomain) := ..., StorageName = "...", StorageType = "tif"
{
	attribute<ha> Per_Regio (Regio) := sum(float32(.) * AdminDomain/NrHaPerCell, Regio/Per_AdminDomain_Fijn);
	parameter<ha> Per_NL := sum(float32(.) * AdminDomain/NrHaPerCell);
}
```

De kaarten kwamen op schijf, per subitem stond er `[W] [[.../Verstedelijking/Per_Regio]] Domain should be 2-dimensional` in het log, en de indicatorentabel, geschreven met `gdalwrite.vect`, had 114 in plaats van 121 kolommen. Aan het bestand zelf is niet te zien dat er iets ontbreekt.

Nagebootst op 2026-09-17 in een losse dms met GeoDms20.17.0.m: een kaart van vier bij vier cellen met `Per_Regio` en `Per_NL` eronder, dezelfde kaart zonder StorageName ernaast, en een tabel met een kolom van elk. De csv kwam er met alleen de kolom van de kaart zonder StorageName. Het log gaf wel `[E] ErrorLevel up to 1 due to failure: Domain should be 2-dimensional` en GeoDmsRun eindigde met exit 1, zowel bij het rechtstreeks opvragen als via een `ExplicitSuppliers` zoals in `generates`. Een batch die op `[E]` en de exitcode toetst vangt het dus; wie alleen de uitvoer bekijkt niet, want de tabel is dan al geschreven.

Schrijf zo'n kaart daarom met een apart item zonder subitems. In de laag Bronnen van #824 staan de schrijvers van `Grondgebruik/Verandering` in een eigen container:

```
container Write
{
	attribute<UInt8> Verstedelijking (AdminDomain) := UInt8(Verandering/Verstedelijking), StorageName = "=replace(StorageStr, '@V@', 'Verstedelijking')", StorageType = "gdalwrite.grid";
}
```

Kijk bij elke nieuwe `StorageName` of het item een blok met subitems opent. Grep een log op `Domain should be 2-dimensional`, en tel bij een geschreven tabel de kolommen tegen de configuratie.

## Een kolom van een geschreven tabel die een andere kolom leest

Een tabel met `StorageType = "gdalwrite.vect"` schrijft al zijn attributen in een keer. Leest een van die attributen een ander attribuut van dezelfde tabel, zoals `verhouding := claim_woningen / claim_tigris`, dan kan het schrijven omvallen op `check failure: self->HasInterest()` en `Unable to complete calculating data when trying to store it`, met de naam van het gelezen attribuut in de foutregel. De csv staat dan vaak toch helemaal op schijf, dus een blik op het bestand zegt niet dat het goed ging. Gezien op 22 november 2026 op GeoDms20.28.0.m in `Diagnose/Claims/Verzorgend` (#911): een tussencontainer voor de gelezen kolommen hielp niet, kolommen die alleen buiten de tabel lezen wel. Reken een afgeleide kolom dus buiten de tabel uit en neem hem op met `union_data`, net als de andere kolommen.

Bij hetzelfde werk gaf de valkuil van een kolom met de naam van wat hij leest (zie Naamafscherming) twee keer Invalid Recursion: een kolom `regio` naast een unit `Regio`, en een kolom `verhouding` naast een container `Verhouding`.

## Een handmatige lijst die korter is dan het domein wordt stil aangevuld

Een unit met `nrofrows` en attributen als uitgeschreven lijst, zoals de tabel `Checks` in `Diagnose.dms`, moet met de hand in de pas blijven, en dat faalt op twee manieren waarvan er maar een luid is. Een lijst die LANGER is dan het domein valt om met exit 1 en `DoArrayAssignment: Index N out of range`. Een lijst die KORTER is geeft exit 0: GeoDMS vult de rest stil aan met nulls, de stap meldt succes en de uitdraai ziet er normaal uit.

Zet daarom op elke handmatige lijst `IntegrityCheck = "all(IsDefined(this))"`; dezelfde te korte lijst geeft dan exit 1 met `Only N values were provided, but domain has M values`. Zet de check inline op de data en niet op een aparte parameter, want een check op de parameter die zelf de check is geeft `Invalid Recursion in UpdateMetaInfo`. Alle handmatige lijsten in `Diagnose.dms` dragen die check. Meet zo'n kanarie twee kanten op, met en zonder de bewaking: een kanarie die alleen met de bewaking is gemeten bewijst niet dat de bewaking het verschil maakt, want de engine zelf kan ook omvallen. En tel zo'n lijst op het unitblok via accolade-telling en niet met een vast regelvenster, dat loopt door in de volgende unit.

De grotere les: een meetharnas dat niemand aanroept is even blind als een harnas dat niets meet. Een te lange lijst gaf twee dagen exit 1 op `/Diagnose/GenerateAll` zonder dat iemand het opvroeg. Hang de diagnose daarom achter een run aan, zoals `-DiagnoseNaZichtjaar` in `batch/RunAllocatie.ps1` doet, in plaats van hem los te draaien wanneer het uitkomt.

## Eenheidsliteralen werken niet overal

`0[Eur]`, `0[Woning]`, `0[meter2]` en `0[Eur_m2]` lossen alleen op waar de eenheidscontainer in scope is, via een `using` op het bestand of via de plek in de boom. In `Diagnose.dms` is dat niet zo: die container heeft geen `using` en hangt niet onder de eenheden. Een meetexpressie die daar een eenheidsliteraal gebruikt faalt met `Unknown identifier 'Eur'`, en dat blijkt pas als je het item opvraagt, niet bij het parsen.

Cast in meetcode daarom naar `float32` en reken met kale getallen:

```
sum(float64(float32(pad/naar/item)))          // in plaats van sum(pad/naar/item)
MakeDefined(float32(pad/naar/opp), 0f) > 0f   // in plaats van MakeDefined(pad/naar/opp, 0[meter2]) > 0[meter2]
```

Je verliest de eenheidscontrole, maar in een uitdraai die toch naar tekst gaat levert die niets op. Zet de eenheid in de kolomnaam, zoals `nietwoon_totaal_mld`.

## De foutregel wijst niet naar de oorzaak

Twee parsefouten waar de melding een regel verderop wijst dan waar het misging.

Een puntkomma na de Descr van een container die daarna nog een blok opent:

```
container X
: Descr = "..." ;     // FOUT: deze puntkomma sluit de container af
{ ... }
```

Dat geeft `item definition or block terminator '}' expected` met de accolade als foutregel, terwijl de puntkomma de oorzaak is. Bij een container met een `for_each` plus een eigen subcontainer komt dezelfde melding.

En een eigenschap voor de toekenning in plaats van erna geeft `item terminator ';' expected after item definition`, met de hele regel als foutregel. Zie de kop over ExplicitSuppliers hierboven.

Parseer daarom na elke handmatige ingreep in een dms-bestand, voordat je een lange reeks start:

```powershell
& $Exe "/L$log" '/S1' '/S2' '/S3' $Cfg '/ModelParameters/StudyArea'
```

Dat kost seconden. Een configuratie die halverwege een reeks stukgaat kost de hele reeks.

## PropValue geeft de expressietekst

`PropValue(item, 'StorageName')` geeft de expressietekst terug, niet de uitkomst. Dat werkt als je hem meteen weer als StorageName gebruikt, maar niet als invoer voor iets dat een echt pad verwacht, zoals `ExistingFile`. Zet het pad dan als eigen `parameter<String>` neer en verwijs daar vanuit beide kanten naar.

## `modus` negeert nulls en blaast daarmee een dunne kaart op

`modus(waarde, partitie_rel)` telt alleen de gevulde cellen. Een groep met een gevulde waarde en negenennegentig nulls krijgt die ene waarde, niet null. Gemeten op 2026-09-08, GeoDms20.17.0.m, met een groep van tien waarvan een gevuld: de modus geeft die waarde.

Dat is precies wat je wilt zolang je een TYPE kiest binnen iets dat er al is. Het gaat mis zodra dezelfde aanroep ook moet beslissen OF de grovere cel meedoet, en dat is wat elke vergroving van een dunbezette kaart doet. Elke doelcel die ook maar een gevulde broncel raakt wordt volledig gevuld, dus het areaal kan alleen maar groeien, en het groeit het hardst waar de bron het meest versnipperd is.

Bij `#795` werd de MNP-planpotentieelkaart zo van 2,5 naar 25 meter gebracht, honderd broncellen per modelcel. Areaal in de bron 1.400.397 ha, na de modus 1.612.584 ha, ruim vijftien procent erbij zonder foutmelding. Het zat in de staart: 2.116.499 cellen hadden 1 tot 9 van hun honderd broncellen gevuld en beslaan zo 132.281 ha voor 3.532 ha bronnatuur, een factor 37. Per type liep het uiteen van bijna niets op grote vlakken (zee en wad plus 0,4 procent) tot plus 160 procent op de kruiden- en faunarijke akker, want dat zijn akkerranden van een paar meter breed. Het kaartbeeld was een spikkelkaart, en dat was hoe het werd opgemerkt.

Splits de twee vragen dan uit elkaar:

```
attribute<UInt32> Dekking (Doel) := sum(uint32(IsDefined(Bron)), Bron_Doel_rel);
attribute<K>      Modus   (Doel) := modus(Bron, Bron_Doel_rel);
attribute<K>      Uit     (Doel) := Dekking >= MinimumDekking ? Modus : null_b[K];
```

`sum` geeft op een lege groep nul en geen null, dus de drempeltoets werkt zonder `MakeDefined`. Op de halve cel kwam het areaal in #795 op 0,1 procent van de bron uit. Weet wel wat je met een drempel opgeeft: smalle lijnvormige klassen verliezen structureel, want die halen nergens de halve cel. Beek en bron ging er 25 procent op achteruit. Wil je die ook op hun bronareaal houden, dan moet je per klasse tellen in plaats van drempelen: rangschik de doelcellen op hun dekkingsgraad voor die klasse en kap af op het bronareaal, zoals `Rivieren_NbSGenuanceerd` het doet.

Dezelfde valkuil zit in elke `modus` op een regiokaart: daar verbreedt hij de regiogrens naar buiten in plaats van het areaal. Zie #705.

## `max` en `min` geven op een lege groep geen null

Een groepsaggregatie over een partitie levert voor een groep zonder waarden geen null op maar het uiterste van het waardetype: `max` geeft de kleinste float32, `min` de grootste. Gemeten op 2026-09-02, GeoDms20.17.0.m: `min_jongste_waar_gem_bestaat` kwam uit op -3,4028235e+38. Een aggregatie over het hele domein naar een parameter doet hetzelfde: `min` over pakketten die allemaal null zijn gaf op 2026-11-09 (GeoDms20.23.1.m) 3,4028235e+38, en `MakeDefined` eromheen helpt dan niet, want de waarde is niet null. Zo zou `MaxWoningDichtheid_T/MinimumKernrand` voor meergezins, dat geen rijpakket heeft, een ondergrens van 3,4e+38 woningen per hectare hebben gekregen; de guard daar is `AantalRijOP > 0` (#847).

Dat is stil en het propageert. `zichtjaar - max(...)` wordt dan geen null maar 3,4e+38, en een toets als `leeftijd < drempel` geeft daar gewoon FALSE, dus in een wegzeeftoets valt het niet op. Wie later op datzelfde item rekent krijgt wel onzin. `sum` heeft dit niet: die geeft nul op een lege groep, wat zijn eigen valkuil is.

Bij een relatie of een ander geheel getal zonder teken is het kleinste uiterste 0, en dat is een geldig volgnummer. `max(Per_AdminDomain_rel, AdminDomain/AllocDomain_rel)` gaf in `GroeiplafondKern/Woonkern_rel` voor elk blok zonder woonkernvlak kern 0 in plaats van leeg: 0 nulls op 9,1 miljoen blokken (GeoDms20.28.0.m, 2026-12-02). `IsDefined` vangt dat niet, en alles wat zo'n blok via die relatie optelt, komt bij het eerste element terecht. Zet de aggregatie achter een telling van de gedefinieerde waarden: `sum(uint32(IsDefined(x)), rel) > 0 ? max(x, rel) : (0/0)[Eenheid]` (#929).

De reparatie is een expliciete guard op het aantal bijdragende rijen, en die moet dimensieloos zijn omdat de waarde zelf een metriek kan dragen:

```
attribute<Float32> N   (D) := sum(float32(IsDefined(bron/waarde))[rel], partitie_rel);
attribute<Float32> Uit (D) := N > 0f ? max(bron/waarde[rel], partitie_rel) : null_f;
```

Toegepast bij #735 in `Zeef_Basisjaar_T/Src/BouwjaarPand`. Zonder de guard zou de pandleeftijd op ruim vijftig miljoen cellen een oneindigheid zijn geworden, met exitcode 0 en een ongewijzigde zeefuitkomst.

Een tweede reden om zo'n omzetting met een zelftoets te doen. Een gewogen gemiddelde hoort nooit boven het maximum van dezelfde waarden te liggen, maar in float32 kan het net wel: bij bouwjaren rond 2000 kwam `sum(b*w)/sum(w)` tot 0,0004 boven `max(b)` uit. Op een strikte kleiner-dan aan precies de drempelgrens draait dat de uitkomst om, in dit geval voor 893 cellen. Meet zo'n verschil dus met een drempel eromheen, niet met een kale ongelijkheid, anders leest de afrondingsruis als een fout in je nieuwe definitie.

## Teller en noemer op een verschillend masker

Een fractie uit een schijfsom heeft vaak een teller uit de modelkaart en een noemer uit een statische dekking. Reikt de modelkaart verder dan die dekking, dan is de teller daar groter dan nul terwijl de noemer op zijn ondergrens tegen deling door nul staat, en de breuk schiet zonder melding boven 1 uit. LGN dekt niet de hele modelkaart: in de grensstrook gaf 67,5 m2 water buiten de dekking op een cel een waterfractie van 1080, en 43 procent van het 100m-grid en 46 procent van het 25m-grid heeft geen gedekte cel binnen de schijfstraal, dus daar slaat een fractie van een cel meteen door.

Maskeer de teller met hetzelfde masker als waaruit de noemer is opgebouwd, zodat beide over dezelfde cellen sommeren. In RSopen is dat `IsGedekt` uit `BaseData/Grondgebruik/LGN.dms`; `Templates/Suitabilities/Groenfracties_T.dms` is het voorbeeld (#702), en de NDVI-schijven en de BBG-buurtaandelen deden het al zo. De noemer laten meegroeien met wat het model buiten de dekking legt is het alternatief, maar dat zet basisjaar en zichtjaar op verschillende noemers. Elke nieuwe schijfvariabele met een statische noemer heeft dezelfde maskering nodig, en een `IntegrityCheck = "all(this <= 1.001f)"` op de fractie vangt het. Zoek de oorzaak van zo'n uitschieter niet bij de grootste ingreep: de verdenking lag eerst bij de kustingrepen, maar LGN dekt de zoute wateren gewoon en het zat in enkele hectaren in de grensstrook.

## Een numerieke cast op tekst kapt af zonder te klagen

`uint8('3.1')` geeft 3 en `uint8('2=licht')` geeft 2. De cast leest de voorloopcijfers en stopt bij het eerste teken dat er niet in past, zonder foutmelding en zonder null. Alleen tekst die met een niet-cijfer begint, zoals `X` of leeg, geeft null. `float64` op dezelfde tekst leest wel door: `float64('3.1')` is 3,1 en `float64('2=licht')` is 2.

Het venijn zit in de combinatie met een `rlookup` op een klassentabel. Wat afgekapt wordt vindt gewoon een rij en gaat stil op de verkeerde klasse verder; wat null wordt vindt niets, en een `MakeDefined(..., 0)` erachter maakt daar een geldig ogende nulwaarde van. Twee verschillende fouten, allebei zonder melding, en ze zijn in de uitkomst niet uit elkaar te houden.

Gemeten in #694 op het IBIS-veld `maximale_milieucategorie`, dat als TEXT in het geopackage staat. Van de 3.912 terreinen leverden er 557 een subcategorie of een toelichting: `3.1`, `4.2`, `2=licht`. Die kwamen als hoofdcategorie binnen en kregen de grootste VNG-richtafstand van die hoofdcategorie, dus 3.1 kreeg 100 meter waar 50 hoort en 5.1 kreeg 1.000 waar 500 hoort. Tegelijk kregen 448 terreinen met 6.301 hectare via de null-route helemaal geen zonering, waaronder veertien zeehaventerreinen. De twee fouten hieven elkaar in totaal oppervlak bijna op, 22.544 hectare eraf tegen 18.502 erbij, terwijl ze compleet andere terreinen troffen.

Wat je ermee doet. Cast tekst met `float64` en niet met een integercast, en maak er een exacte sleutel van wanneer er decimalen in kunnen zitten: `uint8(round(float64(tekst) * 10d))` geeft 30 voor `3`, 31 voor `3.1` en 32 voor `3.2`, en houdt null voor wat echt onleesbaar is. Zet daarna een `IntegrityCheck` op de rlookup zelf, want dat is de enige plek waar een onbekende schrijfwijze uit een volgende levering nog zichtbaar wordt:

```
attribute<Klasse> Klasse_rel := rlookup(sleutel, Tabel/sleutel), IntegrityCheck = "all(IsDefined(this))";
```

Toets een bronveld dat als tekst binnenkomt sowieso eerst op zijn schrijfwijzen voordat je er een cast op zet. Eenzelfde levering kan per provincie anders geschreven zijn: bij IBIS leveren Gelderland en Utrecht subcategorieen en de rest alleen hoofdgetallen, zodat de fout regionaal is en niet willekeurig verdeeld.

## Null-semantiek

`null < x` en `0f/0f < x` geven FALSE. Er is dus geen null-propagatie naar bool, ook niet door `&&` of `OR(...)` heen. Een null-conditie in een `switch` valt door naar de default.

Dat is handig zolang je het weet en een valkuil zodra je aanneemt dat een null zich door een vergelijking heen plant.

Bij rekenen geldt precies het omgekeerde, en dat is de duurdere helft. Een float-null is een NaN en propageert door elke bewerking, ook door een vermenigvuldiging met nul. `float32(FALSE) * null` is dus null en geen nul, en `null + 5` is null. Een vlag voor een factor zetten schakelt die factor niet uit:

```
float32(!IsNuGealloceerd) * StateVoor
+ float32(Allocatie == DezeSubsector) * Dichtheid * Resultaat   // Dichtheid null maakt de hele som null
```

Deze term is de kern van een keten die niets meer teruggeeft dan nulls, terwijl er in de configuratie geen enkele fout zichtbaar is. Wie dezelfde formule als ternaire operator schrijft, heeft het probleem niet: de niet-gekozen tak wordt niet meegenomen, dus daar komt de null nooit binnen. Datzelfde verschil maakt dat twee schrijfwijzen die er equivalent uitzien verschillende antwoorden geven.

Denk hierbij aan de plekken waar de configuratie zelf bewust een null neerzet, zoals `... ? ... : (0f/0f)` op cellen buiten een regiokaart. Zo'n null hoort bij "onbekend hier", maar hij lekt de allocatie in op cellen waar de betreffende term er helemaal niet toe doet. Wikkel de factor in `MakeDefined(..., 0)` of zet hem in een tak, en toets het met een telling van `!IsDefined(...)` over het domein voordat je conclusies trekt.

Beide helften bewijs je in seconden met een losse .dms in de scratchpad; zie de skill rs-draaien, trap 2.

### `max_elem` en `min_elem` slaan een null over

`max_elem(null, x)` geeft `x` en geen null, in beide volgordes; alleen als alle argumenten null zijn komt er null uit. `min_elem` doet hetzelfde. Gemeten op 2026-10-12 met GeoDms20.20.0.m op a = 1, null, 3, null en b = 0, 0, null, null: `max_elem(a, b)` en `max_elem(b, a)` geven allebei 1, 0, 3, null, terwijl `a + b` drie nullen geeft.

Daarmee breekt de rekenkundige helft van hierboven precies op de plek waar je een ondergrens zet. `max_elem(netto - (voor + in), 0d)` geeft 0 zodra `in` leeg is: het verschil wordt null en de ondergrens neemt het over, zodat onbekend stil "niets meer over" wordt. Zo telde `SourceData/Grondgebruik/IBIS.dms` elk terrein met een lege uitgifte in het peiljaar als helemaal uitgegeven en dus vol. In IBIS 2024 waren dat 406 terreinen, en 18 daarvan zaten met samen 112 ha nog uitgeefbaar ten onrechte dicht voor alle werksubsectoren. Dezelfde regel zonder `max_elem`, in pbl-nl/model-RS-PlanCapaciteit, deed het omgekeerde: daar bleef de null staan, gaf `> 0` FALSE en viel het terrein uit de harde plancapaciteit.

Beslis dus voor je een ondergrens zet wat een lege invoer betekent, en schrijf dat als `MakeDefined` op de invoer zelf: `max_elem(netto - (voor + MakeDefined(in, 0d)), 0d)`. Tel de nullen op de invoer en niet op de uitkomst, want de uitkomst heeft er geen meer: `NogUitgeefbaarHa` meldde nul nullen terwijl `uitgifte_in_2023` er 406 had.

### Classify laat een waarde onder de laagste klassegrens op null vallen

`Classify(x, ClassBreaks)` geeft null voor elke waarde onder de laagste klassegrens, en een klassegrens die zelf `null_f` is slaat hij over. Dat is de rekenkundige helft van hierboven in een andere gedaante: `combine_data` is rekenkundig, dus een null op een van de assen maakt de hele combinatie-index null en de `rjoin` erachter geeft niets terug. Op de kaart is dat een witte cel, en die leest als een lage waarde in plaats van als een ontbrekende. Zo verloor de SOMERS-emissiekaart bij #619 percelen, en verschillend per variant: alleen de variant die de gemeten drooglegging uit de peilvakken leest kwam onder de natste grens uit, de varianten met een constante niet, zodat elk vernattingseffect een verschil van twee sommen over een ander areaal was.

Begrens een gemeten invoer op `min(ClassBreaks)` voordat hij de `Classify` in gaat, met een `IsDefined`-guard zodat een echt ontbrekende waarde null blijft, en geef de laagste klasse een numerieke ondergrens in plaats van `null_f`; zo staat het sinds #619 in `SourceData/Landbouw/SOMERS.dms`. Vergelijk bij een variantvergelijking eerst het gedekte areaal per variant en pas daarna de totalen. Niet-oplopende ClassBreaks zijn geen bug: `Classify` bouwt dan zelf een gesorteerde index.

### Een vergelijking omdraaien klapt de betekenis van null om

Omdat `null < x` en `null > x` allebei FALSE geven, betekent een null in een wegzeeftoets iets anders dan in een voldoettoets. `diepte > Max` zeeft op null niets weg; `diepte <= Max` laat op null niets toe. De ene vorm leest een ontbrekende waarde als geen beperking, de andere als niets is toegestaan, en het herschrijven van de ene naar de andere ziet eruit als een logisch equivalente ombouw.

Zo ging het bij #723, dat de dieptetoets van de zeef omdraaide naar een voldoettoets per bouwwijze. Op de 20.864 ha binnen de gevaarzone waar de LIWO-kaarten geen waarde geven viel daarna elke bouwwijze af en sloot de zeef alle woningbouw uit, terwijl de kostenkant diezelfde cellen met een `MakeDefined` op nul meter bleef lezen. Exitcode 0, geen waarschuwing, en het stond ruim een week in een oplevering. Gerepareerd in #734 met een `MakeDefined` in het sjabloon zelf, zodat de afspraak op een plek staat.

Draai je een vergelijking om, stel dan expliciet vast wat er op een null hoort te gebeuren, en schrijf dat als `MakeDefined` of als een aparte `IsNull`-tak op. Twee dingen om te weten bij het beoordelen hoe ver zo'n fout reikt. Een toets die op een null voor elke variant faalt is onafhankelijk van de maskers en de drempels eromheen, dus latere wijzigingen daaraan veranderen de uitkomst niet en de fout reikt terug tot de commit die de vergelijking omdraaide. En de nullen zitten zelden waar je ze zoekt: hier kwamen ze niet uit de brondata maar uit een plausibiliteitsgrens die onzinwaarden op null zet.

### Op een Bool doet MakeDefined niets

Bool kent in GeoDMS geen nullwaarde. Een opzoeking met een lege index geeft FALSE, een vergelijking met een null-operand geeft FALSE, en `IsNull` op de uitkomst geeft nergens TRUE. `MakeDefined(..., FALSE)` om een booleaanse expressie is dus altijd een no-op.

Gemeten op 2026-09-10, GeoDms20.17.0.m, met vier rijen waarvan een met een lege relatie en een met een lege waarde: `rel -> vlag` geeft TRUE, FALSE, TRUE, FALSE, `IsNull` daarop overal FALSE, en `MakeDefined(x, FALSE)` is element voor element gelijk aan `x`. Hetzelfde voor `(rel -> waarde) == 1b`.

Dat heeft twee gevolgen die niet dezelfde zwaarte hebben.

Met FALSE als terugval is het alleen wollig, en erger dan wollig op een manier die telt: de vorm suggereert dat het null-geval is bekeken en afgehandeld, terwijl het antwoord uit de taal komt en niet uit die aanroep. Wie hem later leest denkt dat er een keuze staat waar er geen staat. Laat hem dus weg en schrijf de kale expressie.

Met TRUE als terugval is het een fout. De bedoeling is dan expliciet dat een lege index TRUE oplevert, en de uitkomst is FALSE, dus precies het omgekeerde van wat er staat. Zo stond het in de landbouwallocatie: `MakeDefined(IsLandbouw[SubSector_rel], TRUE)` zette de poort overal dicht, Y2040 alloceerde nul hectare, en de lege-kaarttoets op `WriteStand/SubSector_rel` gaf exit 1. Dat viel meteen om, maar dezelfde vorm op een indicator of een classificatiekolom valt niet om; die geeft stil het omgekeerde antwoord.

Wil je werkelijk een andere terugval dan FALSE, dan moet de toets op de index staan en niet op de uitkomst:

```
attribute<Bool> Poort := IsNull(SubSector_rel) || IsLandbouw[SubSector_rel];   // goed
attribute<Bool> Poort := MakeDefined(IsLandbouw[SubSector_rel], TRUE);         // fout, geeft FALSE
```

Zoek bij een wijziging aan zo'n kolom dus eerst op `MakeDefined([^;]*, *TRUE)` in het bestand dat je aanraakt.

### Een negatie na een lege opzoeking geeft TRUE

Omdat een opzoeking met een lege index FALSE geeft, geeft de negatie ervan TRUE. Wie een vlag per record pas negeert nadat hij naar het raster is gebracht, zet daarmee elke cel buiten het ruimtebeslag op TRUE, want daar is de verwijzing leeg. `!IsBinnendijks[Gebied_rel]` gaf zo 9,1 miljoen hectare buitendijks bij een levering van 59 gebieden, en `MakeDefined(!IsBeekdal[Per_AdminDomain], FALSE)` deed hetzelfde; de MakeDefined helpt niet, zie hierboven.

Negeer eerst per record en breng die vlag daarna naar het raster, of eis expliciet dat de index gevuld is:

```
attribute<Bool> IsBuitendijks (Gebied)      := !IsBinnendijks;
attribute<Bool> Buitendijks   (AdminDomain) := IsBuitendijks[Gebied_rel];                            // goed
attribute<Bool> Buitendijks   (AdminDomain) := IsDefined(Gebied_rel) && !IsBinnendijks[Gebied_rel];  // ook goed
attribute<Bool> Buitendijks   (AdminDomain) := !IsBinnendijks[Gebied_rel];                           // fout, TRUE buiten de levering
```

Een negatie hoort nooit meer hectare op te leveren dan de levering zelf beslaat; toets dat met een som van `NrHaPerCell` binnen het studiegebied. Zoek bij een wijziging aan zo'n vlag op een uitroepteken direct voor een opzoeking met rechte haken.

### De maximumwaarde van een unsigned type is de null zelf

GeoDMS gebruikt de bovenste waarde van een unsigned integertype als nullwaarde. `255b` is dus de null van `uint8`, en `MakeDefined(x, 255b)` op een `uint8` vervangt null door null: opnieuw een no-op. Gemeten op 2026-09-10, GeoDms20.17.0.m, op drie waarden 1, 7 en null: `MakeDefined(x, 255b)` laat de null staan en `MakeDefined(x, 254b)` maakt er 254 van.

Dat bijt zodra je 255 als sentinel kiest om twee kaarten te vergelijken, want daar komt de FALSE van hierboven bovenop:

```
attribute<bool> Anders (Domein) := MakeDefined(A, 255b) != MakeDefined(B, 255b);   // ziet niets
```

Elke cel waar de ene kant een klasse heeft en de andere leeg is, vergelijkt als gelijk: de sentinel vult niets, en `null != 1b` geeft FALSE. Zo'n vergelijking meldt nul verschillen op twee kaarten die wel verschillen, en dat is de gevaarlijkste uitslag die een toets kan geven. Op 2026-09-10 gaf hij op de BNSN-unie nul verschillen terwijl de telling per klasse er vier aanwees.

Vergelijk twee klassenkaarten daarom op de nullen apart, of kies een sentinel die geen null is:

```
attribute<bool> Anders (Domein) :=
	IsNull(A) != IsNull(B) || (IsDefined(A) && IsDefined(B) && A != B);
```

De zelftoets die dit ving is die uit rs-draaien, trap 2: zet naast een handmatig nagebouwde toets altijd een onafhankelijke telling van hetzelfde verschil, en vertrouw geen van de twee tot ze op elkaar uitkomen.

## `float32(x)` houdt de metriek vast, `x[float32]` strijkt hem weg

Een cast naar een AFGELEIDE eenheid van dezelfde basis rekent wel om: `a[mton]` op een waarde in `ton`, met `mton := 1000000 * ton`, deelt door een miljoen, en `convert(a, mton)` en `value(a, mton)` doen hetzelfde. Gemeten op 2026-09-21 met GeoDms20.17.0.m op 2.000.000 ton: alle drie geven 2. Zo staat `Methaan_Cumulatief` in `Export.dms` met `[mton]` op een som in ton, en zo kan een kolom in megaton CO2-equivalent (#828) beide kanten met `[mton]` op een noemer brengen zonder een deling met een kaal getal.

De twee schrijfwijzen hieronder zien er inwisselbaar uit en zijn dat niet. `float32(x)` verandert alleen het waardetype en laat de eenheid staan, `x[float32]` gooit de eenheid weg. Een verhouding die je met `float32()` bouwt draagt dus de eenheden van teller en noemer mee, ook als de declaratie iets anders zegt: de metriek volgt uit de expressie en niet uit het opgegeven waardetype.

Meestal merk je dat pas ver stroomafwaarts, waar de vermenigvuldiging met de doeleenheid botst: "Values mismatch between Base Units of first argument (Job per W) and Base Units of cast target (Job)". De melding wijst naar de plek van de botsing en niet naar de deling die de eenheid meebracht, en die twee kunnen in verschillende bestanden staan.

Gevaarlijker is het geval waarin de eenheden toevallig tegen elkaar wegvallen: dan is er geen melding en klopt het getal alsnog niet. Kies dus bewust. Wil je een dimensieloze verhouding, gebruik `[float32]` op teller en noemer. Wil je dat de eenheden meerekenen, cast dan niet en laat GeoDMS de eenheidsalgebra doen: `Woning_ha` maal `Job/Woning` maal `ha` levert vanzelf `Job`.

Aanleiding 2026-08-28: `Banen_InWoongebied / Woningen_InWoongebied` in `BaseData/VerzorgendBijWonen.dms` was met `float32()` gebouwd en droeg daardoor `Job/Woning` mee, terwijl de declaratie `Float32` zei. De botsing kwam pas boven in `max_elem` in de allocatie, vier minuten rekenen verderop.

De omgekeerde fout kost een allocatie. `nth_element_weighted` eist dat het gewicht dezelfde metriek draagt als het doel, en in de allocatie is dat doel de claim in `Job`, `Woning` of `meter3`. Wie het gewicht met `[float32]` dimensieloos maakt krijgt `Values mismatch between Values of fourth argument ( : float32) and Values of second argument ( Job: float32)`, gemeld op `Afkapgrens0` in `IterSubsector_T`, dus op de zaaglijn en niet op het item dat de metriek verloor. Gemeten op 2026-09-04 bij #770, waar de potentiele stand per cel een cast kreeg om hem met een dimensieloze vloer te kunnen combineren; de reparatie is de vloer in de eenheid van de stand zetten met `value(..., ValUnit)` en de stand zijn metriek laten houden.

Vraag bij zo'n cast dus altijd wie de uitkomst leest. Een item dat alleen in een verhouding eindigt mag dimensieloos zijn, een item dat als gewicht of als claim de allocatie in gaat niet.

## Een tie-break in hele euro's verdwijnt in float32

`Eur` is `BaseUnit('Euro', float32)`, en float32 houdt ongeveer zeven cijfers vast. Een additieve tie-break van enkele euro's op een saldo van een miljoen valt in de afronding weg: de cellen die je uit elkaar wilde trekken blijven exact gelijk en de argmax kiest ze in geheugenvolgorde, zonder melding. Gemeten over 400 cellen: een term van plus en min 5 euro houdt bij een mediaan van 1e4 nog 391 waarden onderscheiden, bij 1e6 nog 145 en bij 1e8 nog 3; een multiplicatieve factor rond 1 houdt er op elke ordegrootte 398.

Gebruik dus een factor en geen term, en houd de verwachtingswaarde op 1. Kaal vermenigvuldigen met `rnd_uniform(0, domein, range(float32, 0f, 1f))` halveert het niveau (gemiddelde 0,4995 over een miljoen trekkingen); `1f + 0.01f * (u - 0.5f)` spreidt een half procent rond het niveau en laat het staan. Zo staat het in `Templates/Suitabilities/Suitability_Wonen_perOP_T.dms` onder `TieBreakFactor`. Twee eigenschappen van `rnd_uniform` daarbij: dezelfde seed op hetzelfde domein geeft bij elke aanroep dezelfde trekking, dus een ruiscomponent per cel is niet per zichtjaar of per pakket onafhankelijk; en binnen een cel schaalt hij alle pakketten gelijk, zodat de argmax over pakketten heel blijft, maar een cel die laag trekt houdt dat de hele reeks zichtjaren.

## Rasters die niet op het modelraster liggen

GeoDMS leest een raster op georeferentie, niet positioneel. Ligt de bron niet op het raster waarop je hem leest, dan rondt hij een niet-gehele celoffset af naar de dichtstbijzijnde cel en resamplet hij een andere celgrootte stil naar de gevraagde. Het enige spoor is een GridStorageManager-waarschuwing of een `[W] Factor difference` in het log, met exit 0; de kaart ziet er geldig uit en zegt niet meer wat de bron zegt.

Het recept in RSopen is een `Bron`-container die het originele bestand op zijn eigen raster leest en een `Maak`-container die het als tif op het modelraster wegschrijft, waarna de gewone laagnamen de tif read-only lezen. Toegepast op ABCD, bodemdaling en risicozonering; bijvangst: 394 MB ASCII werd 3,6 MB tif en de inleestijd ging van 22,5 naar 0,5 s. Let op dat GeoDMS geen NODATA-tag schrijft: binnen GeoDMS is de nullwaarde null, maar QGIS en Python tonen hem als gewone waarde. Zet die tag zelf als het bestand buiten GeoDMS gebruikt wordt.

### Externe grids op hun eigen gridunit

De conventie in RSopen, vastgelegd bij #759 toen bleek dat de trede en de zeef op 100 meter beslisten terwijl de lagen van 25 meter ernaast lagen: lees een extern grid op zijn vaste gridunit (`/Geography/rdc_25m`, `rdc_100m`, `rdc_250m`, gedefinieerd in `Geography.dms`), nooit rechtstreeks op AllocDomain of AdminDomain, en koppel daarna met `AdminDomain/rdc_100m_rel` of een andere `_rel`. Een feit van 100 meter uitsmeren naar 25 meter mag als de bron echt 100 meter is; 25 meter aggregeren naar 100 meter, het verdichten, wordt niet meer gedaan. Wat AdminDomain is blijft AdminDomain, zonder casts als `AdminDomain/AdminDomain_rel`; de nesting `Per_AdminDomain := Per_AllocDomain[AdminDomain/AllocDomain_rel]` in `SourceData/RegioIndelingen.dms` is een bewuste uitzondering. Zet de resolutie in de naam van elk cachebestand via `AdminDomain_ref`, zodat een tif van 25 meter nooit onder de naam van een tif van 100 meter wordt teruggelezen.

### Een halve domeinmigratie leest het antwoord van de andere resolutie

Verhuist een keten van AllocDomain naar AdminDomain, dan zit het gevaar op de naad tussen verhuisd en achtergebleven. Een toets op de ene resolutie die een item van de andere leest waarschuwt niet: het antwoord past qua domein, alleen zegt het iets anders. Harde fouten komen er alleen als de bron is verwijderd, en dan op een plek die niets met de migratie te maken lijkt te hebben. Bij #770 viel elke werken-allocatie om op een `Unknown identifier` in de zichtjaar-zeef, die nog een verwijderd item van 100 meter las terwijl de kantoordominantie al op 25 meter stond.

Twee regels. Raakt een wijziging AllocDomain of AdminDomain, loop dan de afnemers na en niet alleen de bron: grep op de itemnaam in heel `cfg/main` en toets dat elke treffer op het nieuwe domein staat. En aggregeer een verhoudingsmaat nooit met `any` of `all` naar een grover domein: tel de tellers en de noemers op en pas de drempel opnieuw toe. Op 100 meter waren 54.486 hectare kantoordominant tegen 418.139 cellen van 25 meter, ruim een factor twee, en `any` had een derde getal gegeven.

## Een tif zonder interne georeferentie leest in een volle map als leeg

`StorageType = "tif"` schrijft een bool-kaart zonder georeferentie in het bestand zelf: de ligging staat alleen in de losse `.tfw` ernaast. Met `GDAL_GEOREF_SOURCES=INTERNAL` geeft zo'n tif geen geotransform. Leest GeoDMS hem terug met `gdal.grid`, dan moet GDAL die `.tfw` vinden, en in een map met meer dan 1000 items vindt het geen `.tfw` die in de mapvolgorde na plaats 1000 staat. De kaart ligt dan op pixelcoordinaten, en er komt niets uit, met alleen twee waarschuwingen:

```
[W] Factor difference encountered between item gdal.grid: [25,-25] and storage .../Verstedelijking_Y2120_Nederland.tif: [1,1]
[W] Extent of domain of item gdal.grid and storage .../Verstedelijking_Y2120_Nederland.tif don't overlap
```

Exit 0, geen `[E]`, en een som over de kaart wordt 0 of leeg. De factor [1,1] is het kenmerk: er is helemaal geen georeferentie gevonden. Een factor als [100,-100] of [250,-250] is iets anders, een grovere bron op het modelraster, zoals de HELP-bodemkaart, de DD30-kaart en de veendikte onder `SourceData/Landbouw`, die alle drie in het log van een export van 2120 staan; zie Rasters die niet op het modelraster liggen.

Gebeurd in de bewijsrun van #824 op 2026-09-16. De casusmap `Indicatoren/WLO_hoog_BAU` telde 1.163 bestanden. `Verstedelijking` (de `.tfw` op plaats 1104) en de twee verhardingsallocaties (plaats 1017 en 1047) kwamen leeg terug; de bool-kaarten met hun `.tfw` voor plaats 1000 lazen goed. Op NTFS volgt de mapvolgorde de naam, dus het raakt eerst de kaarten achteraan het alfabet, en pas zodra een map groeit.

Nagebootst op 2026-09-17 met GeoDms20.17.0.m in een losse dms, met bool-kaarten van vier bij vier cellen:

| map | schrijver | plaats `.tfw` | cellen gelezen |
|---|---|---|---|
| 2 items | tif | 1 | 16 van 16 |
| 1.106 items | tif | 1 | 16 van 16 |
| 1.106 items | tif | 1103 | 0, met de twee waarschuwingen |
| 1.106 items, `GDAL_READDIR_LIMIT_ON_OPEN=5000` | tif | 1103 | 16 van 16 |
| 1.106 items | `gdalwrite.grid` | 1105 | 16 van 16 |

`GDAL_READDIR_LIMIT_ON_OPEN` is de GDAL-optie die bepaalt hoeveel items GDAL van een map leest om bijbestanden te vinden, standaard 1000; GeoDMS 20.17 gebruikt GDAL 3.12.4. GDAL 3.9.1 uit QGIS 3.38 vond bij een tif zonder interne georeferentie de `.tfw` op plaats 1103 wel, dus een controle in QGIS of Python laat de fout niet zien.

Schrijf daarom elke kaart die later met `gdal.grid` wordt teruggelezen met `gdalwrite.grid`, dat de georeferentie in de tif zelf zet. Een bool gaat dan als UInt8 en komt terug met `== 1b`, zoals `Templates/Indicatoren/Ketens.dms` het doet:

```
attribute<UInt8> Sloop_NieuweNatuur_IsSloopCel (AdminDomain) := UInt8(SloopAlsGevolgVanNieuweNatuur/IsSloopCel), StorageName = "=Pad+'Sloop_NieuweNatuur_IsSloopCel'+Staart", StorageType = "gdalwrite.grid";

attribute<UInt8> IsSloopCel_u8 (AdminDomain) : StorageName = "=Ketens/Pad+'Sloop_NieuweNatuur_IsSloopCel'+Ketens/PrevStaart", StorageType = "gdal.grid", StorageReadOnly = "TRUE";
attribute<Bool>  IsSloopCel    (AdminDomain) := IsSloopCel_u8 == 1b;
```

Grep een leeslog op `Factor difference` met `[1,1]` en op `don't overlap`.

## De GDAL-optie BANDS telt vanaf 1

De optie `"BANDS=" + string(...)` bij `for_each_ndvs` op een `gdal.grid`-storage is eengebaseerd. Een configuratie die `string(id(banden))` meegeeft vraagt 0 tot en met N-1 en leest dus overal de band ernaast. Alleen band 0 valt om, met `Check Failed Error: m_RasterBand` als enige foutregel in het log en toch exitcode 0; alle andere geven een geldig ogend getal uit de verkeerde rij. Zo kreeg bij de WWL-relatiedatabase in `SourceData/Landbouw.dms` elke WarmHoog-aanvraag de Referentie-waarde van dezelfde combinatie. De reparatie is `bandnr := id(.) + 1` en `"BANDS=" + string(banden/bandnr)`.

Toets bij elke banden-container het bereik met vier probes op 0, 1, N en N+1 voordat je de kaarten genereert: 0 en N+1 horen om te vallen, 1 en N te lezen. Wordt index 0 gevraagd en index N nooit, dan ligt het venster een plaats naast het bestand. Het effect verschilt per combinatie, dus oude getallen zijn niet te schalen maar moeten opnieuw gemeten worden.

## Een geschiktheid per cel geeft een spikkelkaart

Zet je in een allocatie een trekking per cel als geschiktheid, dan kloppen de arealen en is de kaart onbruikbaar. De allocator maximaliseert de som van de geschiktheid, dus hij pakt de losse toppen van het ruisoppervlak, en die liggen als losse cellen van 25 bij 25 meter door elkaar. Exitcode 0, de opgave gehaald, en toch fout.

De ingreep is de geschiktheid over een schijf te middelen voordat de allocator hem ziet. Dan komen er aaneengesloten gebieden boven de zaaglijn uit in plaats van losse toppen. Toegepast bij waterberging (`Suitability_Zichtjaar_T/Totaal_Geclusterd`, straal 100 m) en bij de natuurallocatie van zand (`SourceData/Grondgebruik/Natuur/.../Zand`, straal 500 m).

Wil je ruis houden zonder spikkels, trek hem dan op een grover raster en middel hem daarna: het gemiddelde van honderd trekkingen ligt zo dicht op een half dat er geen relief overblijft, terwijl het gemiddelde van een handvol vanzelf tussen 0 en 1 blijft zonder normaliseren of afkappen.

Let bij `discrete_alloc_sp` op de taakverdeling tussen de termen. Een term die voor alle typen gelijk is bepaalt welke cellen meedoen, maar valt bij de keuze tussen typen tegen elkaar weg. Welk type een cel wordt hangt dus uitsluitend af van het verschil tussen de typen. Wil je dat de typen als vlekken naast elkaar liggen en niet door elkaar heen, dan moet juist die verschilterm ruimtelijk glad zijn.

### Een noemer per type is een schaalverschil tussen typen

`discrete_alloc_sp` maximaliseert de SOM van de geschiktheid onder de claims per regio per type. Een constante OPSLAG per type doet daar niets, want die levert alleen de claim maal die constante op. Een constante FACTOR per type doet wel iets: hij rekt of krimpt de spreiding van dat type, en het type met de grootste spreiding krijgt zijn voorkeur het eerst ingewilligd.

Dat gaat mis bij de gebruikelijke normalisatie. Wie de geschiktheid van elk type deelt door de som van de gewichten die DAT type draagt, zodat hij netjes tussen 0 en 1 ligt, geeft een type met meer termen daarmee een kleinere spreiding per term. Voeg je aan een type een term toe om het ergens naartoe te sturen, dan verlaag je tegelijk het gewicht van al zijn andere termen ten opzichte van de typen die de nieuwe term niet dragen, en het netto-effect kan de andere kant op wijzen dan bedoeld.

De regel: normaliseer met een noemer die voor alle typen gelijk is, namelijk de som van alle gewichten die ergens in de teller kunnen voorkomen. Dat de geschiktheid van een type dan nooit 1 haalt is geen bezwaar, want alleen de verhoudingen tellen en het restant-type staat op nul. Toegepast bij de veenbouwstenen in #660, `Templates/VariantData/Natuur/Veen_T/Noemer`; daarvoor deelden de bouwstenen door 1,5 of door 2,5 naar gelang zij de diepteterm droegen.

Meet het, want met het oog op een uitgezoomde kaart zie je het niet. Het getal dat het vangt is het aandeel buurcellen binnen 50 meter dat dezelfde bestemming krijgt, gemiddeld over de gealloceerde cellen, afgezet tegen wat een willekeurige trekking uit dezelfde zeef zou geven. Bij zand ging dat van 0,19 naar 0,80.

## Een pakketkenmerk per hectare op een cel van 25 meter

De kolommen van een ontwikkelpakket zijn per netto-buurthectare: woningen per hectare, woonoppervlak per hectare, een fractie van het terrein. Een cel van 25 meter is 0,0625 hectare. Wie zo'n kolom via `OP_rel` op de cel opzoekt en als celwaarde gebruikt, telt zestien keer te veel, en wie de laag- of WP2-splitsing van het pakket daarna nog eens toepast telt dubbel. Zo kwam bij #609 de overstromingsschade van een zichtjaar op 3,6 keer het basisjaar uit, met exitcode 0 en een plausibel ogende kaart.

Vermenigvuldig een pakketkenmerk altijd met `AdminDomain/NrHaPerCell` voordat het een celgrootheid wordt, en spiegel elke laag- of typesplitsing aan de formule van `Aantal_Woningen` in de stand, want die is de referentie voor hoe het pakket op de cel landt. De goedkoopste toets is `@statistics` per categorie op het basisjaar naast het eerste zichtjaar: een categorie die met een factor in de buurt van zestien verspringt is deze fout.

## Er is geen CalcCache meer

De CalcCache, de persistente schijfcache met automatische invalidatie, is verdwenen sinds de GeoDMS 8-serie. Presenteer hem nooit als bestaande voorziening; wiki-pagina's die er in de tegenwoordige tijd over schrijven zijn GeoDMS 7-documentatie.

De huidige praktijk is strategisch ontkoppelen: stabiele tussenresultaten expliciet wegschrijven naar in de configuratie gedeclareerde storages en in een latere run teruglezen. Er is geen automatische invalidatie; het verversen na een wijziging bovenstrooms is een bewuste stap. Zie de skill rs-fingerprints.

De praktische consequentie voor het toetsen: twee items uit dezelfde dure container kosten twee volledige berekeningen. Vraag ze in een aanroep op, met beide paden achter elkaar op de commandoregel, in plaats van in twee stappen na elkaar. Een allocatie van een uur wordt anders een allocatie van twee uur voor twee getallen uit dezelfde container.

## Een kern per ontwikkelpakket over het hele domein materialiseert alle pakketten

Een berekening die per ontwikkelpakket en per alternatief over AdminDomain rekent en daarna met `Stand/OP_rel` de waarde van het gealloceerde pakket selecteert, rekent en bewaart alle 53 pakketten op het volle domein voordat er een gekozen wordt. Dat geeft geen fout, alleen tijd en geheugen: de kostenindicator van #505 kostte zo meer dan tien minuten. Zet de kern in een sjabloon dat de grondgebruikfracties als attributen krijgt, zodat er per cel een keer wordt gerekend; die indicator ging daarmee naar 42 s en het saldo per pakket van 133 s naar 10 s.

## De stand beschrijft niet het bestaande gebruik

De sectorkant van de stand zegt wat er in DIT zichtjaar is gealloceerd, niet wat een cel is. Bestaande bebouwing die niet opnieuw wordt gealloceerd draagt geen sector, terwijl haar landgebruiks- en koolstofklasse wel bebouwd zeggen.

Wil je weten wat een cel is, lees dan de landgebruiks- of koolstofklasse. Wil je weten wat er dit jaar mee is gebeurd, lees dan de sector. Wie de tweede vraag stelt om de eerste te beantwoorden krijgt een antwoord dat er plausibel uitziet.

Het venijn is dat de fout twee kanten op valt en er allebei goed uitziet, zonder foutmelding:

```
IsDefined(Stand/Subsector_rel)                      // te ruim: elke gealloceerde cel, ook waterberging
Sector/IsStedelijk[Stand/Sector_rel]                // te krap: alleen wat dit jaar is gealloceerd
```

Beide zijn in #657 langsgekomen, in dezelfde indicator, binnen een week. De eerste zette in Y2030 15.542 waterbergingscellen op dichtbebouwd. De tweede liet een emissiefactor op ruim 28.000 ha bestaand stedelijk veen landen, waar juist was afgesproken dat stedelijk gebied op nul blijft. De reparatie is een vlag op de klasse, met een IntegrityCheck op de coderange zodat hij niet meeschuift als er een rij in de tabel bij komt, en een toets op klasse OF sector wanneer je zowel het bestaande als het nieuwe wilt vangen.

Zo vang je hem: bouw de meting twee keer langs verschillende wegen en leg de arealen naast elkaar. Hier voorspelde een losse telling uit BOFEK en het basisjaarlandgebruik 44.417 ha terwijl de indicator 72.741 ha gebruikte. Dat gat was het hele bewijs; zonder de tweede weg was er niets geweest om tegenaan te kijken.

## Een gesplitste bronklasse versmalt een regel stil

Splitst een nieuwe jaargang van een classificatie een klasse in meerdere, en houdt een van de delen de oude code of naam, dan compileert elke regel die op die klasse matcht nog, het item bestaat en er komt een plausibel getal uit; alleen slaat de regel nu op een deel. De CBS-bodemstatistiek van 2010 kende een landbouwklasse, 51; de indeling van 2020 splitst die in 51 Overig agrarisch terrein, 52 Akker en meerjarige teelt en 53 Agrarisch grasland, en met `BBG_Year` op 2022 is `CBSKlasse` gelijk aan `CBS2020Klasse`. Een regel die op 51 matcht dekt daarmee 292.005 van de 2.168.061 ha landbouwgrond, 13,5 procent. Zo zat het in de SSM-overstromingsschade (#744).

De snelste toets is een grep op de Aggr3-waarde in de twee klassentabellen: `Agrarisch` komt in `Classifications/Grondgebruik/CBSKlasse.dms` een keer voor en in `CBSKlasse2020.dms` drie keer. Kom je een regel tegen die op een enkele CBS-klasse matcht, leg dan die twee tabellen naast elkaar. Toets waar het kan op het aggregaat en niet op de klasse: `Aggr_ref`, `Aggr2_ref`, `Aggr3_ref`, `gg_10k_rel` en `gg_12k_rel` zijn voor de drie landbouwklassen identiek. Een kental dat onder CBS2010 aan klasse 51 hing was een gemiddelde over alle landbouwgrond en hoort dus op alle drie de nieuwe klassen, zonder nieuwe onderbouwing.

## Een uitgeschakelde sector breekt een naamexpansie

De sectorlijst in `ModelParameters/SectorAllocRegioTabel/Elements/Text` bepaalt welke sectoren meedoen. Staat een sector uitgecommentarieerd, dan bestaan zijn afgeleide namen niet: geen `LU_ModelType/V/Verblijfsrecreatie_Totaal`, geen `Subsector/v/Verblijfsrecreatie_Totaal`. Elke `=`-expansie die zo'n naam uit een sectornaam opbouwt valt dan om op Unknown identifier.

Het model vangt dat af met een schakelaar per sector, `Uq_Sectors/Has<Sector>Sector`, in de vorm

	attribute<Bool> IsLU_Verblijfsrecreatie (AdminDomain) :=
		=/ModelParameters/SectorAllocRegio/Uq_Sectors/HasVerblijfsrecreatieSector
			? 'gg_prev == LU_ModelType/V/Verblijfsrecreatie_Totaal'
			: 'const(FALSE, AdminDomain)';

Drie dingen om te weten. Het is een metadata-fout, geen rekenfout, dus hij komt niet boven bij een run die het item niet aanraakt; op 2026-08-29 stond hij in de basisjaar-landgebruikskaart terwijl die kaart al maanden goed werd geexporteerd. Een template kent de schakelaar niet, dus een aanroep die alleen de sectornaam als string doorgeeft ontsnapt aan de guard en moet de schakelaar zelf meekrijgen als parameter. En de guard hoort op elke tussenstap te staan, niet alleen op de uitkomst: `Verharding.dms` had hem wel op zijn resultaten maar niet op `Verhard0` en `Verhard`, en die worden via `Per_NL` en `Per_Regio` wel bereikt.

Zoek ze met een grep op de sectornaam in `=`-expansies, en toets met de sector uit, want met de sector aan is de guard onzichtbaar.

## Een schakelvoorwaarde uit berekende data maakt uitklappen in de GUI een run

Om de treeview uit te klappen moet GeoDMS weten welke items er zijn. Hangt het aantal items of de gekozen tak van een meta-expressie af van een berekend resultaat, dan moet dat resultaat eerst worden uitgerekend voordat de boom open kan, en wordt iets bekijken een volledige run. Aan de configuratie is dat niet te zien en GeoDmsRun heeft er geen last van; alleen de GUI hangt.

De scheidslijn ligt bij de herkomst van de voorwaarde, niet bij het schakelen zelf. Een voorwaarde uit de configuratie of uit classificatiedata (een parameter in ModelParameters, `Zichtjaar_value` uit `Time/Zichtjaar`, `WaterbergingClaimActief` uit VariantK) is gratis bij uitklappen. Een voorwaarde die een allocatieresultaat of een claimsom nodig heeft kost bij uitklappen een run, hoe elegant het criterium inhoudelijk ook is. Kies bij een schakelaar daarom de configuratieparameter boven de gemeten grootheid die hetzelfde zegt. Het uitgecommentarieerde dynamische stopcriterium in `Templates/Allocatie/Iter_T.dms`, dat het aantal iteraties van de restclaim liet afhangen, staat om deze reden uit naast het actieve `StaticStopCriterium`; dat is een afgewogen keuze en geen onaf werk.

## Een for_each die zijn namen uit een csv-tabel haalt, mist in 20.20 de andere kolommen

Leest de namenlijst van een `for_each` een gdal.vect-tabel, een kolom of alleen het aantal rijen, en heeft de expressielijst een andere kolom van dezelfde tabel nodig, dan faalt GeoDMS 20.20 met een interne fout op die tweede kolom (`Check Failed` in `OperMisc.cpp(287)`). De tabel is dan al zonder die kolom gelezen en de kolom wordt niet meer bijgelezen. 20.17 las elke kolom als eigen taak en deed het goed. Daarna volgt `Unknown identifier` op elke naam die de for_each had moeten maken, dus de foutregels wijzen naar de lezers en niet naar de tabel.

Gemeten op 2026-09-24 in `PrivData/Claims.dms`: de TIGRIS-MetaInfo levert de kolomnamen (Variable) en breedtes (Length) voor `Per_Zichtjaar_T`, en de claimgeneratie viel onder 20.20 voor elk zichtjaar om. Kolommen expliciet declareren, een alias-unit of een andere kolomnaam helpt niet; inline data wel, en ook het apart opvragen van beide kolommen in een run. De omweg in de configuratie: lees de tabel via een selectie waarvan de voorwaarde beide kolommen noemt (`select_with_org_rel(strlen(Bestand/Labour/variable) > 0 || Bestand/Labour/Length[uint32] > 0)`), zodat ze in dezelfde leesslag komen. Kies daar een OF en geen EN: een EN laat een rij zonder breedte stil wegvallen en verschuift dan de positie van elke volgende kolom. Gemeld als ObjectVision/GeoDMS#1284; haal de omweg weg zodra een release die fout niet meer heeft.

## Een mmd schrijft in 20.20 een regel over de eigen opslag als regel en niet als data

Sinds GeoDMS 20.20 (ObjectVision/GeoDMS#1264) schrijft een mmd-opslag een attribuut waarvan de rekenregel alleen namen onder dezelfde opslaghouder noemt niet meer als databestand. De regel komt letterlijk in `0Dictionary.dms` en de lezer rekent hem na het inlezen opnieuw uit. Het criterium is tekstueel: het kijkt naar de namen die de regel noemt en niet naar wat de lezer daar straks vindt.

Dat gaat goed zolang alles wat de regel noemt zelf in de opslag staat. In `BaseData/Verdeling_VSSH.dms` zijn `eengezins_Proxy` en `meergezins_Proxy` de som van twee broertjes; 20.20 schrijft ze als `= eengezins_VrijeSector_Proxy + eengezins_SocialeHuur_Proxy` in het woordenboek, en `Read_Wonen_WP2xVSSH`, dat zijn attributen uit het woordenboek haalt, rekent ze gewoon uit. Wie de uitvoer van 20.17 en 20.20 naast elkaar legt ziet daardoor per indeling een ander woordenboek en twee databestanden minder. Dat is geen fout.

Het gaat mis zodra de regel de `org_rel` van een `select_with_org_rel` of `select_with_attr_by_org_rel` noemt: die hangt onder de houder, maar de opslag bevat hem niet. 20.20 schrijft dan met exit 0 en zonder `[E]` een woordenboek zonder data, en de lezer valt om met `Unknown identifier 'org_rel'` of `reference 'org_rel' not found (as left operand of the arrow operator)`. Het bestand is onleesbaar zonder dat de schrijfstap het merkt. Gemeten op 2026-10-01 in een losse dms en gemeld als ObjectVision/GeoDMS#1288; 20.17 schreef in alle gevallen de data. Het raakt twee vormen:

- een eigen regel die `org_rel` noemt, zoals `pand_bag_nr := org_rel -> pand_bag_nr` in `WritePrivData/LogistiekAanvulling.dms`;
- een `select_with_attr_by_org_rel` als opslag, zonder enige eigen regel. 20.20 zet elke meegekopieerde kolom als `= collect_by_org_rel(org_rel, scope(.., Bron/kolom))` in het woordenboek en schrijft geen enkel databestand.

Een `DisableStorage` onder de houder helpt daar niet tegen: sinds ObjectVision/GeoDMS#1245 weigert 20.20 de hele opslag met exit 1 en `DisableStorage is not supported below the MMD storage`, ook op `org_rel` en op een meegekopieerde kolom.

Wat op 20.20 wel data schrijft en terugleest: een item buiten de opslag noemen (`Pand/pand_bag_nr[org_rel]` in plaats van `org_rel -> pand_bag_nr`, sinds 1 oktober 2026 in de logistieke aanvulling), of `KeepData = "True"` op het attribuut of op de houder. De schoonste vorm is een alias van de bron als houder, zonder selectie en dus zonder `org_rel`: `unit<UInt32> write_result := src` met regels die `src/...` noemen. Zo schrijft `SourceData/Vastgoed/BAG/MaakVolledigeBAG.dms` sinds #839, en zo doet BAG20_Xml2MMD in de BAG-tools het ook; de alias neemt de items van de bron niet mee in de opslag. Kijk bij elke nieuwe mmd-schrijver of een attribuut alleen namen onder zijn eigen houder noemt, lees de opslag na het schrijven in een nieuw proces terug, en haal de omweg weg zodra een release ObjectVision/GeoDMS#1288 heeft opgelost.

## Van meters naar een millimetergridset kapt af

De omzetting van een dpoint in RD-meters naar een ipoint-gridset, zoals `x[/Geography/rdc_mm]`, rondt niet af maar kapt af. Bij coordinaten met precies millimeters, zoals de BAG ze heeft, valt het product met duizend in de double soms net onder het gehele getal, en dan schuift het punt een millimeter. Gemeten op 2026-10-13 in GeoDMS 20.23: van tien miljoen exacte millimeterwaarden, als dichtstbijzijnde double van de decimale meterwaarde, kwamen er 100.876 in x en 97.416 in y een millimeter te laag uit.

Afronden kan via een gridset die een halve cel is verschoven: `gridset(/Geography/rdc_meter, point_yx(0.001, 0.001), point_yx(-0.0005, -0.0005), ipoint)`. Afkappen in die unit is afronden in millimeters, en de getallen zijn daarna de millimeters van rdc_mm; zet ze terug met `point_yx(PointRow(p), PointCol(p), /Geography/rdc_mm)`. Een cast via het kale `ipoint` (`x[ipoint][/Geography/rdc_mm]`) herinterpreteert niet maar rekent opnieuw om en geeft andere getallen. Een polygoon kent geen optelling met een punt (`add` heeft geen variant voor dpolygon en dpoint), dus ga via `sequence2points`, rond elk punt af en bouw hem weer op met `points2polygon(punten, sequence_rel, ordinal)`; `points2sequence` geeft een arc en geen polygoon. Zo doet `SourceData/Vastgoed/BAG/MaakVolledigeBAG.dms` het met de stores van BAG20_Xml2MMD, per fileset.

## Een mmd die 20.23 schrijft, leest 20.17 niet

GeoDMS 20.23 schrijft in `0Dictionary.dms` `cat_range` in plaats van `range`, en geeft een attribuut in een subcontainer van de opslag (`meta`, `gebruiksdoelen`) het domein `(.)`, waar 20.17 `(..)` schreef. 20.17 zoekt dat domein dan in de container zelf en valt om met `Cannot find Domain unit .`; 20.23 leest het goed terug. Gemeten op 2026-10-13 met een opslag in de vorm van BAG20_Xml2MMD. Wat met een nieuwere versie is geschreven, lees je dus met die versie of later; voor de BAG betekent dat BAG20_Xml2MMD (vanaf 20.20), MaakVolledigeBAG en de modelruns die de VolledigeTabel lezen op 20.23 of later.

## Overerving van een container is early binding

`container B := A { ... }` erft de items van A en laat je er items aan toevoegen of overschrijven. Een GEERFD item houdt echter de verwijzing naar het item uit A, ook als je dat item in B overschrijft.

Gemeten op 2026-09-01, GeoDms20.17.0.m:

```
container src            { Blad := TRUE;  Afgeleid := !Blad; }
container src_zonder := src { Blad := FALSE; }
```

`src_zonder/Blad` is FALSE, zoals bedoeld, maar `src_zonder/Afgeleid` blijft FALSE en wordt geen TRUE: het leest `Blad` van `src`. Alleen de items die je zelf noemt volgen de override, en er komt geen waarschuwing.

De consequentie is dat je elk item moet noemen dat je wilt verleggen, ook de afgeleide. Bij `Trede/src_ZonderPlancapaciteit` in #739 zijn dat alle 57 plancapaciteitsvlaggen en niet alleen de zeven die rechtstreeks uit SourceData lezen; de dertig Buiten-vlaggen zijn afgeleiden van de Binnen-vlaggen en zouden anders stil de oude waarde houden. Genereer zo'n lijst uit de bron in plaats van hem over te typen.

## In `combine` varieert het eerste argument het langzaamst

Bij `combine(A, B, ...)` is het EERSTE argument het zwaarste cijfer. Gemeten met drie bij twee:

```
rij 0: a0_b0   rij 2: a1_b0   rij 4: a2_b0
rij 1: a0_b1   rij 3: a1_b1   rij 5: a2_b1
```

Dat is bepalend zodra de rijvolgorde een voorrangsvolgorde is. `Trede_T` kiest met `ArgMin` de laagst genummerde klasse die waar is, dus de as die in de `combine` vooraan staat domineert de hele ladder. In `VariantParameters/Tredes/Wonen.dms` is dat `PlancapaciteitPlusStimuli`, en `IterSubsector_T` maakt de ordening bovendien strikt lexicografisch, zodat een hogere trede altijd voorgaat op elke lagere, ongeacht de geschiktheid.

Wie de volgorde van de argumenten omdraait verandert dus de betekenis van de hele ladder, zonder dat er aan de cardinaliteit of aan de namen iets te zien is.

### `union_data` over een grid stapelt in tegelvolgorde, `combine` telt in rijvolgorde

Een attribuut op een grid-eenheid staat intern in tegels. `union_data(lut, band1, band2, ...)` plakt die tegelvolgorde achter elkaar, terwijl `combine(combo, grid)` de gridpunten in rijvolgorde nummert en `PointRow(second_rel)` en `PointCol(second_rel)` die rijvolgorde teruggeven. Wie de gestapelde waarde via de rij en kolom van de combine adresseert, leest daardoor de waarde van een ander punt. Gemeten in #837 op de WWL-relatiegrid van 301 bij 301: de gestapelde waarde stond op 4.554 van de 90.601 posities op het punt dat de sleutel zei, en de natste hoek van 99 procent schade, die op rij 300 kolom 0 hoort, zat in de stapel op rij 225 kolom 225. Exit 0 en een plausibel ogende kaart, want de waarden zijn glad; alleen de nulls van de onmogelijke helft verraadden het, op een vijfde van de landbouw.

Het recept: maak een platte `unit<uint32>` in rijvolgorde (`k div kolommen`, `k mod kolommen`), leid per punt af waar zijn waarde in de opslagvolgorde staat met `rlookup(punt, union_data(., id(grid)))`, en lees de stapel via die permutatie (`SourceData/Landbouw.dms`, `wwl_k/perm`). Een puntopzoeking per band (`b<n>[punt]`) is korter maar laat GeoDmsRun omvallen zodra tientallen banden uit een netcdf vanuit meerdere threads tegelijk worden gelezen; de enkele `union_data` leest sequentieel.

### GDAL spiegelt van een netcdf alleen de rij-as

Een netcdf met twee oplopende coordinaatassen komt via `gdal.grid` binnen met de rij-as omgekeerd (rij 0 is de hoogste waarde van de eerste as) en de kolom-as ongewijzigd. Leid de betekenis van rij en kolom dus niet af uit een symmetrieaanname maar uit twee hoeken die verschillen. In #837 bleek `glg = 300 - kolom` gespiegeld; de natste hoek (GHG en GLG 0) ligt op rij 300 kolom 0 en de droogste op rij 0 kolom 300. Controleer een geladen grid met een klein harnas dat de vier hoeken en een punt buiten de diagonaal afdrukt, en vergelijk met een rechtstreekse lezing van het bestand (netCDF4 in Python).

## Een template kan op vier manieren aangeroepen worden

Zoek je uit of een template nog gebruikt wordt, dan zijn letterlijke treffers niet genoeg. Een template kan rechtstreeks worden aangeroepen, via de stringvorm in `for_each_ne`, via een uit stukken opgebouwde naam (`Dairy_T` en `Akkerbouw_T` komen uit `LandbouwKlasses/Templatetype`), en zonder haakjes als `container X : = Vergridding_T { ... }`. Die laatste twee hebben nul letterlijke treffers en draaien wel degelijk.

## Een slash aan het eind van een itempad is een deling

`a/Resultaat/ + b/Resultaat` parseert niet als een optelling van drie termen maar als `a/Resultaat / (+b/Resultaat)`. De slash aan het eind van het pad wordt de deeloperator en de plus wordt het unaire plusteken van de volgende term. Er komt geen waarschuwing, ook niet als de eenheden daardoor niet meer kloppen.

Bewezen in een losse dms op 2026-09-02, GeoDms20.17.0.m, met a=10, b=1, c=100:

| expressie | uitkomst |
|---|---|
| `A/Resultaat/ + B/Resultaat + C/Resultaat` | 110 |
| `A/Resultaat + B/Resultaat + C/Resultaat` | 111 |

Twee dingen gaan er tegelijk mis, en het tweede is het venijnigst. De term verdwijnt uit de som, en waar de noemer nul is deelt hij door nul. Dat levert een null op, die door de rest van de kale som propageert, waarna een `MakeDefined` hogerop er stil nul van maakt. Een cel verliest dan niet die ene term maar alles.

Zo ging het bij `#741`. In de piekbuiberging-indicator telde `Wonen/Totaal` zeven bergingsmaatregelen op, en `OpGrasUitgeefbaar/Resultaat` droeg sinds 7 januari 2026 een slash aan het eind. De wadi's en het doorlatend groen op gras zaten daardoor acht maanden lang niet in het aanbod van wonen: gemeten 121,1 in plaats van 140,2 mln m3 op zichtjaar 2120. En op de 11.257 cellen zonder openbaar gras viel de hele cel weg, inclusief daken en halfverharding. De werken-tak had dezelfde optelling zonder de slash en was in orde, wat het verschil pas zichtbaar maakte toen het aanbod per maatregel werd uitgesplitst.

Zo vang je hem: splits een samengestelde som uit naar zijn termen en leg de som van de delen naast het geheel. Wijken die af, dan telt de som iets anders dan je leest. Een grep op `Resultaat/ +` of algemener op een slash gevolgd door spatie-plus kost niets en vindt het patroon rechtstreeks.

### Dezelfde deling, maar dan in een property die tekst bouwt

Een property als `ExplicitSuppliers` of `StorageName` met een `=` ervoor is een expressie die een STRING oplevert. Het pad hoort dus binnen aanhalingstekens te staan en de parameters ertussenuit geplakt te worden:

```
, ExplicitSuppliers = "= 'VariantParameters/VariantK/X[VariantParameters/VariantK/V/'+Variant_name+']'"
```

Vergeet je het openingsaanhalingsteken direct na de `=`, dan staat er geen tekstopbouw meer maar rekenwerk, en `VariantK/V` gedeeld door de string `+Variant_name+` geeft:

```
div Error: Cannot find operator for these arguments:
arg1 of type TreeItem
arg2 of type DataItem<string>
```

Deze variant faalt luid en niet stil, dus hij is minder venijnig dan de som hierboven. Wat hem duur maakt is WAAR hij faalt: een `ExplicitSuppliers` hangt aan een schrijfstap, en die draai je zelden als je aan de leeskant werkt. Op 2026-09-09 stond hij in `WriteVariantData/per_Variant_T/Impl/Veenbouwstenen` en viel `Generate_Run2` daardoor voor elke variant om, na drie seconden en zonder een enkele opbrengstentif. De wijziging die hem veroorzaakte was getoetst met twaalf leesitems over vier varianten, allemaal exit 0.

Twee regels die dit afvangen. Bouw een variantvlag in zo'n property niet op uit `V/`+naam maar lees hem langs `[Variant_rel]`, in een gewone parameter naast de property; dan staat er geen pad meer in de tekstexpressie. En draai na een wijziging aan een variantvlag altijd `CommitChecks/MakeVariantData1` en `MakeVariantData2`: dat kost een paar minuten en raakt de schrijfkant, die geen enkel leesitem aanraakt.

## De pijl volgt een alias-unit tot de onderliggende unit

`a -> b` zoekt `b` op in de waarde-eenheid van `a`. Is die eenheid een alias, zoals `unit<UInt32> UrbanContourK := Classifications/Modellering/UrbanContourK { attribute<String> RefSrc := ... }`, dan is de waarde-eenheid die GeoDMS vasthoudt de onderliggende classificatie en niet de alias. Een subitem dat alleen op de alias staat, zoals die `RefSrc`, is via de pijl dus onvindbaar: `Unknown identifier 'RefSrc'`. `PropValue(attr, 'ValuesUnit')` laat het zien, die geeft het pad van de onderliggende unit terug. Indexeren via de alias zelf werkt wel: `Impl/UrbanContourK/RefSrc[waarden]`.

Gemeten op 2026-09-04, GeoDms20.17.0.m, bij #775. De assen van een `combine` worden generiek afgelezen met `SubItem_PropValues(unit, 'name')`, dat ook de aangemaakte `first_rel`, `second_rel` enzovoort noemt, en `unique(unit/first_rel)/values -> RefSrc`. Dat werkte voor elke as behalve de twee die een alias van een classificatie waren; die zijn eigen units geworden met de namen van de classificatie. Let bij `SubItem_PropValues` op twee dingen: een alias `X := Y` heeft zelf geen subitems, dus lees eerst `PropValue(X, 'Expr')` en volg de naam; en het pad in `ValuesUnit` is relatief met puntjes (`..../Impl/A`) die alleen aan het begin van een pad werken, niet middenin.

## Een ontbrekend ontkoppeld bestand meldt zich als een onbekend subitem, ver van de plek

Een `.mmd` die niet bestaat geeft geen leesfout maar `Unknown identifier` op het subitem dat eruit zou komen. Het item bestaat namelijk pas zodra de storage is gelezen, en zonder bestand blijft de container leeg. De melding wijst dus naar de lezer en niet naar het bestand, en de cascade daarna kan tientallen regels verderop liggen.

Gemeten op 2026-09-04 in een testkopie met een selectief geseede `%LocalDataProjDir%`. Drie keer achter elkaar viel de allocatie om met een melding die niets met de oorzaak te maken had:

| ontbrekend | melding | waar hij opdook |
|---|---|---|
| `Vastgoed/VolledigeTabel_<datum>/WP5/AlleStatussen_Toekomst_*.mmd` | `Unknown identifier 'WP5_rel'` | in de IntegrityCheck van de BAG-pandtypering |
| `BaseData/Vastgoed/WP2xVSSH_Proxy/<regio>/*.mmd` | `Unknown identifier 'eengezins_VrijeSector_Proxy'` | in de woningclaim per allocatieregio |
| beide | `Unknown identifier 'Districts'` in elke iteratie | in `Iter_Allocatie/VindAangeslotenCellen`, want `district_8` kreeg een invoer die niet gerekend kon worden |

Loop bij een `Unknown identifier` op een gegenereerd subitem dus eerst de ontkoppelde bestanden na voordat je de expressie gaat lezen. `Get-ChildItem` op de map van de storage kost seconden; het zoeken naar een naamfout in een template die het al maanden doet kost een middag.

### Een hernoemd bronbestand geeft dezelfde cascade

Hetzelfde patroon geldt voor een bronbestand dat in de gedeelde bronmap is hernoemd of verplaatst. Na een enkele regel `GDAL Error: cannot open dataset` volgen meldingen op namen die niets met de bron te maken hebben: `Unknown identifier 'org_rel'` in de veenketen, `'Alloc/landuse'`, en in de allocatie honderdveertig regels `Unknown identifier 'Districts'`. Zie je `Unknown identifier` op een naam die je niet hebt aangeraakt, grep het staplog dan eerst op `cannot open dataset` voordat je in de configuratie duikt. Een ontbrekend bronbestand van een variant legt bovendien elke variant plat, ook BAU: de takken in `VariantData_T` zijn data-expressies met een voorwaarde, en GeoDMS resolvet beide takken ook als de voorwaarde de ene niet kiest. Herkenbaar aan exit 1 binnen een seconde.

Drie stappen. Zoek het bestand met `Get-ChildItem -Recurse -Filter '*<deel van de naam>*'` in de map achter `%sourceDataDir%` voordat je concludeert dat het weg is; die map is schrijf-eenmaal en wordt aan de bronkant opgeruimd, dus het staat vaker ergens anders dan dat het echt ontbreekt. Draai dezelfde item-aanroep in een losse cfg-kopie met de verdachte schakelaar uit: geeft dat dezelfde fout, dan is de schakelaar het niet. En vergelijk met het staplog van de vorige geslaagde run: een `grep -c` op de bestandsnaam die daar 0 gaf en nu 3 zegt dat die keten de bron eerder niet las. Haal daarna eerst de laatste commits op voordat je zelf het pad repareert, tenzij er op deze machine een productierun loopt, want een andere machine liep er waarschijnlijk eerder tegenaan.

## regex_search geeft zonder treffer een ontbrekende waarde, geen lege tekst

`regex_search(tekst, patroon)` geeft het gevonden stuk terug, en zonder treffer een ontbrekende waarde, niet `''`. Een toets `regex_search(t, p) == ''` is daardoor nooit waar, en `<> ''` lijkt alleen te werken omdat een ontbrekende waarde in `any` of in een selectie als onwaar telt. Toets met `IsDefined(regex_search(t, p))` en `!IsDefined(regex_search(t, p))`. `regex_match` vraagt een treffer op de hele tekst, dus `'.*(a|b).*'`. `regex_replace` geeft de tekst ongewijzigd terug als het patroon niet past; toets dus eerst met `regex_match` voordat je een groep uitleest. Een backslash in een patroon wordt in een dms-expressie ontsnapt voordat de regex hem ziet (`\\b` geeft een waarschuwing over `\b`); schrijf tekenklassen als `[0-9]` en `[ ,:.]`.

Gemeten op 2026-10-08, GeoDms20.20.0.m, in pbl-nl/model-RS-PlanCapaciteit (`SourceData/Plancapaciteit/Vergunningen`): een titelfilter met `== ''` liet alle 1.690 zaken vallen, zonder melding.

## Een GML-schema telt nul objecten als de klasse anders heet dan het element

Een `GFS_TEMPLATE` voor GDAL moet zijn klasse noemen naar het GML-element van de objecten: `<Name>BuildingPart</Name>` bij `<ElementPath>BuildingPart</ElementPath>`. Onder een andere naam meldt `ogrinfo -so` een Feature Count van 0, terwijl `ogrinfo -al` de objecten wel toont; GeoDMS neemt die telling over en schrijft een lege store, met exit 0 en zonder `[W]`. Verder: niets voor het hoofdelement van de gfs, ook geen commentaar; en het pad naar de gfs niet met `expand(.)` in een `GDAL_Options` onder de storage zetten, want dat geeft een recursie zodra GDAL de laag leest. Zet het pad in een parameter buiten de unit.

Gemeten op 2026-10-08, GeoDms20.20.0.m, op de pandlaag van de BRK Kadastrale Kaart (`SourceData/Kadaster` in pbl-nl/model-RS-PlanCapaciteit): twaalf minuten lezen voor een store zonder panden.

## `dyna_point` telt door over aansluitende segmenten

`dyna_point(punt, volgend_punt, interval)` begint niet per segment opnieuw. Sluit een segment aan op het vorige, dan loopt de afstand door, en alleen na een sprong komt er een punt op het begin. Een kort segment kan daardoor geen enkel punt krijgen. Gemeten op 2026-11-04 met GeoDms20.23.1.m in een mini-configuratie met interval 25: de aansluitende segmenten 0-5, 5-29, 29-54, 54-80 en 80-90 gaven punten op 0, 25, 50 en 75 en geen op het laatste segment, het losse segment 1000-1060 gaf 1000, 1010, 1035 en 1060, en het losse segment 2000-2010 alleen 2000.

Reken dus nooit per segment op een aantal punten. Op het NWB, met een mediaan segment van 5 m, gaf een gewicht van segmentlengte gedeeld door `pcount(punt/sequence_rel)` stil te weinig weglengte: 20.768 km in de kaartsom tegen 26.080 km over de wegvakken, want een segment zonder punt verliest zijn lengte. Elk punt even zwaar laten wegen per wegvak klopt wel, omdat de punten gelijkmatig langs de weg liggen. Toets zo'n gewicht door de punten per cel op te tellen en die som naast de weglengte te leggen.

## Een fss-tabel van een oudere GeoDMS leest polygonen als ruis

Een `.fss`-store is geen uitwisselformaat over hoofdversies heen voor sequentie-attributen. `perceel.fss` van de BRK-levering 20231206 is geschreven door GeoDms 14.7; GeoDms 20.23.1.m leest daaruit `identificatie` (int64) goed, 8.271.596 rijen met de juiste eerste waarde, maar `geometry (poly)` op een dpoint-eenheid komt als ruis terug: coordinaten van 1e32, een totale oppervlakte van min 4e79 ha, en `poly2grid` levert een lege kaart. Het aantal punten per polygoon klopt wel, en er is geen foutmelding en exit 0. Dezelfde laag uit de GML-download, door GeoDms 20.20 naar een fss geschreven, leest in 20.23.1 goed. Lees bij een oude store dus de bron opnieuw of schrijf de store met de huidige versie, en toets een gelezen polygoonlaag altijd met een oppervlaktesom en een eerste geometrie voordat je erop vergridt. Herkenbaar: een scalair attribuut leest goed en een poly-attribuut geeft absurde waarden.

Gemeten op 2026-10-19, GeoDms20.23.1.m, in een toetskopie van RSopen (#861, `SourceData/Vastgoed/BRK`).
