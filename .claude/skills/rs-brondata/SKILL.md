---
name: rs-brondata
description: Waar de brondata van RSopen vandaan komt en hoe je een bron ververst als er een nieuwe levering is; nu uitgewerkt voor de windturbines (Windstats en de jaarlijkse set van het RIVM). Gebruik bij een nieuwe turbinelevering, bij de vraag waar een turbinebestand vandaan komt of hoe oud het is, en wanneer je een bron toevoegt die periodiek nieuw uitkomt.
---

# Brondata verversen

De herkomst van een bron staat in de code, in de property `Source` van het item dat hem inleest. Hier staat hoe je een bron vernieuwt die periodiek uitkomt. Een nieuwe bron van die soort krijgt hieronder een eigen kop.

Voor elke bron geldt:

- Een nieuwe levering krijgt een nieuwe bestandsnaam met de datum erin en vervangt nooit een bestand onder dezelfde naam. De fingerprints van de ontkoppelde bestanden bevatten de naam of de peildatum en niet de inhoud, dus een vervanging merkt het model niet.
- Oude leveringen blijven staan. De bron haalt oude jaargangen soms weg, en zonder het bestand is een eerdere run niet te herhalen.
- Het bestand staat in de map achter `%RSo_DataDir%` (`cfg/main/ConfigSettings.dms`). Wie een andere kopie van de brondata gebruikt, heeft het nieuwe bestand daar ook nodig; zonder dat bestand stopt de run met `cannot open dataset`.
- Een sessie zet alleen iets in de brondata als de gebruiker om dat bestand vraagt.

## Windturbines

Het model leest de bestaande turbines in `cfg/main/SourceData/Energie/Wind.dms`, container `Veldsituatie_2025`. Daar komen twee bronnen samen.

| | Windstats | RIVM |
|---|---|---|
| Waarvoor | de basis: plek, bouwjaar, vermogen en maten | turbines die Windstats nog niet heeft |
| Bestand in `Energie/Wind` | `2025/WindStats_Export_2025_03_24_RD_NEW.gpkg` | `rivm_windturbines_vermogen_actueel_20260915.json` |
| Bouwjaar | ja | nee, benaderd uit de datum van opname |
| Verschijnt | wanneer iemand met een account exporteert | elk jaar een stand van 1 januari, plus een lopende laag |
| Toegang | betaald account bij windstats.nl | publiek domein |

In dezelfde map staan de jaarversies van het RIVM van 1 januari 2024 en 1 januari 2026, als `rivm_windturbines_vermogen_<jjjjmmdd>.json`. Het model leest ze niet. Ze zijn bewaard om standen te kunnen vergelijken, want het RIVM haalt oude jaarversies soms weg.

Een RIVM-turbine telt als nieuw als er op zijn plek geen turbine van Windstats staat. Stond er een die is afgebroken of gesaneerd, dan moet de nieuwe duidelijk groter zijn, want het RIVM houdt afgebroken turbines soms nog jaren in de set. Kleine turbines, zoals erfmolens, neemt het model niet uit de set van het RIVM over. De grenzen staan in `ModelParameters/Wind` onder de namen die met `RIVM_` beginnen.

Het model haalt geen turbines weg omdat ze bij het RIVM ontbreken. Een turbine verdwijnt alleen als Windstats een einddatum geeft of als hij in `Sanering` of `Saneringsprojecten` staat.

### Een nieuwe set van het RIVM ophalen

Doe dit een keer per jaar, na januari, of als er grote parken bij zijn gekomen.

1. Download de lopende laag als GeoJSON. Plak de link in een browser en sla de pagina op, of gebruik curl:

   ```
   https://data.rivm.nl/geo/alo/wfs?service=WFS&version=2.0.0&request=GetFeature&typeNames=alo:rivm_windturbines_vermogen_actueel&outputFormat=application/json
   ```

   De beschrijving staat op https://data.overheid.nl/dataset/54341-windturbines---vermogen. Heet de laag anders, zoek hem dan op in https://data.rivm.nl/geo/alo/wfs?service=WFS&request=GetCapabilities.
2. Kijk in het bestand naar de jongste waarde van het veld `datum`. Dat is de peildatum en die komt in de naam: `rivm_windturbines_vermogen_actueel_<jjjjmmdd>.json`. Zet het bestand onder die naam in `Energie/Wind`, zonder het te bewerken. Is de jongste datum dezelfde als die van het bestand dat er al staat, dan is er niets nieuws.
3. Zet `RIVM_Peildatum` in `cfg/main/ModelParameters/Wind.dms` op die datum, en pas in `Wind.dms` de downloaddatum in `Source` van `RIVM` en de datum in de kop van het bestand aan.
4. Vraag `/SourceData/Energie/Wind/Veldsituatie_2025/Punten/Provincie_rel` op. Twee controles kunnen de run stoppen:
   - `IsGroot`: er is geen turbine in Nederland gevonden. Het RIVM schrijft het land dan anders; de set van 1 januari 2024 had `NL` in plaats van `Nederland`.
   - `IsNieuw`: er zijn te veel nieuwe turbines. De plekken van de twee bronnen passen dan niet op elkaar, of Windstats is zo oud geworden dat er een nieuwe export nodig is.
5. Loop de nieuwe turbines na (`RIVM/IsNieuw`). Horen ze bij een park dat oude turbines vervangt, zet dan de oude op hun WindStatsId in `Saneringsprojecten`. Gebruik voor de plek de geometrie en niet de velden `x` en `y`, want die kunnen afwijken.
6. Kijk welke turbines van Windstats het RIVM niet meer heeft. Zoek uit of ze echt weg zijn, bijvoorbeeld op de luchtfoto, en zet ze zo nodig in `Saneringsprojecten`.
7. De peildatum zit in de fingerprint van de basisjaarstand, dus met de windsector aan maakt het model die stand vanzelf opnieuw. Zonder de windsector leest het model de turbines rechtstreeks uit de bron.

### Een nieuwe export van Windstats

1. Exporteer met een account op https://windstats.nl/gegevens alle turbines, ook de verwijderde, met afmetingen, start- en einddatum en de kolommen RDx en RDy. Een export zonder account mist de afmetingen en de verwijderde turbines.
2. Zet het bestand in een map met het jaar onder `Energie/Wind`, met de exportdatum in de naam. Pas in `Veldsituatie_2025` de bestandsnaam, de laagnaam in `SqlString` en `Source` aan, bij `Windstats` en bij `Afgebroken`, en verhoog `Startjaar_Versie`.
3. Neem de plek altijd uit RDx en RDy. De geometrie van een omgezet bestand kan verschoven zijn, zoals in de export van maart 2025, waar WGS84 en Amersfoort waarschijnlijk zonder datumcorrectie in elkaar zijn omgezet.
4. Haal uit `Saneringsprojecten` de turbines die in de nieuwe export een einddatum hebben. Staat er nog zo een in de lijst, dan stopt de controle op `IsGesaneerd` de run.
5. Turbines die eerst alleen in de set van het RIVM stonden en nu in Windstats staan, vallen vanzelf uit `Nieuw`.
