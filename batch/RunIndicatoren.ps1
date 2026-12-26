<#
================================================================================================
 RunIndicatoren.ps1: de indicatorenexport van RSopen, per variant en zichtjaar
================================================================================================

 WAT DIT SCRIPT DOET
   Leest de stand die de allocatie (RunAllocatie.ps1) per zichtjaar heeft weggeschreven en rekent daar
   de indicatoren op uit: de kaarten, de tabellen en de gpkg's die de levering vormen. Het rekent
   dus niet opnieuw wat de allocatie deed. Per zichtjaar een aanroep van GeoDmsRun, gestuurd door
   de omgevingsvariabele ExportZichtjaar; per zichtjaar een log en een regel in status.tsv.
   Voordat er iets gerekend wordt toetst het script of alle invoer er staat (stand van elk
   zichtjaar, basisdata, variantdata) en zegt het welke stap ontbrekende invoer maakt.

 HOE START JE HET (vanuit een PowerShell-venster in de map batch)
   De levering: alle varianten, zichtjaar 2120, de vier landschapstabellen en landsdekkend. Standaard
   ontkoppeld (#824): de zichtjaren voor het exportzichtjaar elk in een eigen proces, daarna de export
   van het exportzichtjaar in twee processen, eerst alle kaarten en dan de tabellen, die die kaarten
   teruglezen in plaats van de indicatoren opnieuw te rekenen:
       .\RunIndicatoren.ps1 -Varianten BAU,BAU2,NbSGenuanceerder -IndicatorRegio Landschappen
   Alleen de vier landschapstabellen, op de kaarten van een eerdere export van hetzelfde zichtjaar:
       .\RunIndicatoren.ps1 -Varianten BAU,BAU2,NbSGenuanceerder -IndicatorRegio Landschappen -AlleenLandschapstabellen
   Alleen het exportzichtjaar opnieuw (bijvoorbeeld een tabel na een reparatie), met de ketens van
   een eerdere run:
       .\RunIndicatoren.ps1 -Varianten BAU -IndicatorRegio Landschappen -AlleenExportZichtjaar
   Een variant op de landelijke indeling:
       .\RunIndicatoren.ps1 -Varianten BAU
   Meerdere zichtjaren:
       .\RunIndicatoren.ps1 -Varianten BAU -Zichtjaren Y2040,Y2120
   Gekoppeld, zoals voor #824: alle zichtjaren en de tabellen levend, in een proces per variant:
       .\RunIndicatoren.ps1 -Varianten BAU -Ontkoppeld:$false -TabellenUitExport:$false
   Alleen de items die een inhoudelijke vraag beantwoorden, zonder de rest van de export:
       .\RunIndicatoren.ps1 -Varianten BAU -Items Export/generates/NieuweNatuur,Export/generates/ClaimRealisatie
   Daarna de oplevering samenstellen met batch\MaakOplevering.ps1.

 INSTELLINGEN

   A. Parameters van dit script (commandoregel; standaardwaarden in het blok param() hieronder).
      -Exe, -Cfg, -LocalData, -LogDir   Zoals bij RunAllocatie.ps1: de geinstalleerde GeoDMS, cfg\main.dms
                            van de werkkopie, de LocalData en de logmap. -LocalData kan alleen de map zijn
                            die GeoDMS zelf afleidt, en leeg laten geeft die map; een andere laat het
                            script voor de eerste GeoDmsRun stoppen (ObjectVision/RSopen#911).
      -Scenario             Standaard WLO_hoog; casusnamen zijn <scenario>_<variant>.
      -Varianten            Lijst, bijvoorbeeld BAU,BAU2,NbSGenuanceerd. De namen staan in
                            cfg\main\VariantParameters\VariantK.dms, kolom name.
      -Zichtjaren           Standaard het laatste zichtjaar van de configuratie (Y2120 in NL2120, Y2045 in
                            RuimteVoorWoningbouw). Meerdere kan: Y2040,Y2120. Het basisjaar kan niet
                            (ExportZichtjaar=Basisjaar valt om; de basisjaarkaarten komen vanzelf mee).
      -IndicatorRegio       Op welke indeling de tabel Indicatoren_<regio>.csv aggregeert: NL,
                            Provincie, COROP, Gemeente, NVM, een van de vier Landschap_<naam>, of
                            Landschappen: de vier aangeleverde, overlappende landschapsgebieden van
                            #760 na elkaar, een run per gebied, elk Indicatoren_Landschap_<naam>.csv.
                            De landsdekkende tabel NationaleIndicatoren komt met de eerste run mee.
                            De partitie van #705 (Landschap) is sinds 13 september 2026 geen optie meer.
      -AlleenLandschapstabellen  Alleen de regionale tabel per run, zonder grids, landelijke tabel en
                            claimrealisatie; voor een levering die die al heeft. Bij Landschappen
                            draagt anders de eerste run de volledige export en de drie volgende alleen
                            hun tabel, want al het andere hangt niet van de indeling af.
      -Gebundeld            Alle varianten van een zichtjaar in een GeoDmsRun-proces, na elkaar; scheelt
                            het inlezen van wat de casussen delen. Gebruik dit, en draai NOOIT meerdere
                            processen naast elkaar op dezelfde LocalData: ze botsen op bestanden die
                            ze allebei openen.
      -Ontkoppeld           De ketens tussen de zichtjaren lopen via tifs (#824); standaard aan, uit met
                            -Ontkoppeld:$false. Uit trekt de export van 2120 alle zichtjaren vanaf 2040 in
                            een proces mee, want de cumulatieve indicatoren (contante waarden, koolstof,
                            methaan, sterfte, SOMERS) lezen het vorige zichtjaar; elke tabel is dan een run
                            van drie kwartier. Aan draait het script eerst per variant de zichtjaren
                            voor het exportzichtjaar, elk in een eigen proces: het item Zichtjaren/<jaar>/
                            Tijdreeks schrijft de ketentifs (Indicatoren/<casus>/Ketens) en de kaarten
                            van de tijdreeks. De export van het exportzichtjaar leest dan de ketens van
                            zijn voorganger en rekent alleen zichzelf. Voor elk zichtjaar toetst het
                            script of de ketentifs van de voorganger er staan, en erna of het zijn eigen
                            ketentifs heeft geschreven. Geen fingerprint: een bestaande tif wordt gelezen.
      -AlleenExportZichtjaar  Met -Ontkoppeld: de reeks overslaan en alleen het exportzichtjaar draaien,
                            op de ketentifs van een eerdere run. Het script eist dat die er staan en
                            waarschuwt als ze ouder zijn dan de stand van dat zichtjaar, want dan is de
                            allocatie opnieuw gedaan en hoort de reeks ook opnieuw. -AlleenLandschapstabellen
                            slaat de reeks ook over.
      -TabellenUitExport    De tabellen lezen de kaarten terug die de export van hetzelfde zichtjaar heeft
                            geschreven (#824), via ModelParameters/TabellenUitExport; standaard aan, uit
                            met -TabellenUitExport:$false. Aan gaat de export in twee processen: eerst
                            generates/Generate_Kaarten met de schakelaar uit, daarna generates/Themas/
                            Tabellen met de schakelaar aan. Elke volgende regio draait alleen
                            generates/Indicatoren_PerIndeling met de schakelaar aan, en met
                            -AlleenLandschapstabellen doen alle regio's dat. Een tabelstap eist dat de kaarten
                            van dat zichtjaar er staan: een ontbrekende tif geeft een [E]-regel in het log en
                            de stap valt om. Een export van voor #831 mist de kaarten die toen nog niet
                            werden geschreven; een tabel op zo'n oudere export vraagt -TabellenUitExport:$false.
                            De bereikbaarheid van groen rekent per regio opnieuw, op teruggelezen invoer;
                            alleen de landelijke tabel leest de groenkaarten zelf terug.
      -Items                Alleen deze items rekenen in plaats van de hele export: een run is er voor een
                            inhoudelijke vraag, dus reken alleen wat die vraag beantwoordt. De paden zijn
                            relatief aan /Indicatoren/<casus>/Zichtjaren/, bijvoorbeeld
                            Export/Tabellen/PerNederland/Tabel, Export/generates/NieuweNatuur of
                            Export/generates/ClaimRealisatie. Het script slaat dan de legenda's, de reeks en
                            de vaste stappen over en draait per variant en zichtjaar een GeoDmsRun op alle
                            items samen (met -Gebundeld per zichtjaar een voor alle varianten). Daarin staan
                            IndicatorenOntkoppeld en TabellenUitExport op FALSE, zodat er geen ketentifs en
                            geen geschreven kaarten nodig zijn; een cumulatieve indicator rekent de voorgaande
                            zichtjaren dan wel in hetzelfde proces mee. Bij Landschappen komt er een run per
                            gebied. Gaat niet samen met -AlleenExportZichtjaar, -AlleenLandschapstabellen of
                            een expliciet gegeven -Ontkoppeld of -TabellenUitExport.
      -GeenToets           Slaat de toets op de invoer over. Alleen voor wie precies weet wat er staat.
      -WaakhondMinuten      Na hoeveel minuten zonder teken van leven het script een GeoDmsRun als vastgelopen
                            stopt, standaard 15; 0 zet de waakhond uit. Zie Waakhond.ps1.
      -HerhalingenNaVastlopen  Hoe vaak het script een stap die de waakhond stopte opnieuw start voordat
                            het stopt, standaard 1; 0 stopt meteen. Een stap die de geheugenrem stopte,
                            start het niet opnieuw.
      -RijSoort, -RijPiekGB, -RijMap  De gedeelde rij van zware runs op de machine, zoals bij RunAllocatie.ps1:
                            elke stap wacht tot zijn verwachte piek naast de lopende runs past, en de wachttijd
                            telt niet mee in status.tsv. RijSoort is standaard regionaal als ModelParameters/
                            StudyArea een ander gebied dan Nederland is, anders landelijk. RijPiekGB is standaard
                            200 voor landelijk en 100 voor regionaal, met marge boven de zwaarste exports die in
                            november 2026 op OVSRV08 gemeten zijn. Een stap die meer dan 25 procent boven
                            RijPiekGB komt, stopt de geheugenrem (zie ALS HET MISGAAT).

      Welke bestanden de export schrijft hangt af van ModelParameters/Productieprofiel. NL2120 en Standaard
      schrijven de bestanden van de indicatordomeinen die het profiel levert (ModelParameters/Indicatoren/
      Domein): NL2120 alle domeinen, Standaard alleen wonen en werken. RuimteVoorWoningbouw, in zijn eigen
      tak, schrijft de woningbouwset (Export/generates/Set); daar staan -Ontkoppeld en -TabellenUitExport
      standaard uit, want de woningbouwtabel leest kolommen waarvan de kaart niet in de set zit. Wie ze toch
      wil, geeft ze expliciet mee. De toets op de invoer eist de BGT-oppervlakken alleen bij de
      landgebruikskaart, de bergingscapaciteiten alleen bij het domein Water, de opbrengstderving alleen bij
      Landbouw, en de ketentifs alleen van de domeinen die het profiel levert.

   B. Omgevingsvariabelen die dit script zelf zet: StandAllocatieOntkoppeld=TRUE (stand uit de tifs),
      VariantDataOntkoppeld=TRUE, IndicatorenOntkoppeld (TRUE met -Ontkoppeld, anders FALSE),
      TabellenUitExport (per stap: TRUE alleen voor de tabelstappen van -TabellenUitExport),
      IndicatorRegio en ExportZichtjaar. LocalDataProjDir wordt gewist; GeoDMS leest hem niet en leidt
      het pad af uit LocalDataDir plus de mapnaam boven cfg.

   C. Wat dit script NIET regelt en je vooraf moet nalopen:
      - De stand moet er staan voor ELK zichtjaar tot en met het exportzichtjaar, want cumulatieve
        indicatoren (contante waarden, koolstof, sterfte) rekenen alle voorgaande zichtjaren mee,
        in een proces (-Ontkoppeld:$false) of zichtjaar voor zichtjaar (standaard).
      - De basisdata van WriteBasedata/Generate_Run3 en Generate_Run4_IndicatorenData en de
        variantdata van WriteVariantData. RunAllocatie.ps1 maakt ze allemaal; de toets hieronder meldt
        wat ontbreekt en welk item het maakt.
      - De legenda's (Export/Legendas/Write) schrijft dit script zelf, ze zijn casusonafhankelijk.
      - De schakelaars in cfg\main\ModelParameters.dms, zie blok B van RunAllocatie.ps1.

 ALS HET MISGAAT
   status.tsv (kolom exit) en het log van de stap; regels met [E] zijn de fouten. Exit 2 is een
   configuratiefout, exit 1 een rekenfout of ontbrekend bestand; exit 0 met [E]-regels telt ook als
   mislukt. Een tabel (csv) wordt kolom voor kolom geschreven, dus een csv kan na een fout minder
   kolommen hebben dan de configuratie; vergelijk de kopregel met die van een gave tabel.
   Een vastgelopen GeoDmsRun stopt de waakhond na -WaakhondMinuten; de reden staat als [E]-regel onder
   het log van de stap. Het script start de stap dan opnieuw, met een eigen log, -HerhalingenNaVastlopen
   keer; loopt hij dan nog vast, dan telt de stap als mislukt.
   Staat een stap op 'wacht', dan past hij niet in de gedeelde rij; de regel zegt waarom en wie er voor gaan.
   Een geheugenrem meet elke vijf seconden het eigen geheugen van de GeoDmsRun en de commit van de machine. Komt
   het eigen geheugen meer dan 25 procent boven -RijPiekGB, of komt de machine boven 540 GB commit terwijl deze
   stap van de runs in de rij het verst boven zijn claim zit, dan stopt hij het proces op zijn PID en zet hij een
   [E]-regel met de reden onder het log (de regels en de drempels staan in Waakhond.ps1). Zo'n stap start het
   script niet opnieuw; hij telt als mislukt. Geef hem een hogere -RijPiekGB als hij echt zoveel nodig heeft.
   Naast het log van elke stap staat een tabel met dezelfde naam en de extensie .geheugen.tsv, met het geheugen van
   de run en van de machine; groeit de kolom wissel_gb, dan is er geswapt (Waakhond.ps1).
================================================================================================
#>
[CmdletBinding()]
param(
    [string]   $Exe        = 'C:\Program Files\ObjectVision\GeoDms21.0.0.m\GeoDmsRun.exe',
    [string]   $Cfg        = (Join-Path (Split-Path $PSScriptRoot -Parent) 'cfg\main.dms'),
    [string]   $LocalData  = '',
    [string]   $LogDir     = (Join-Path $PSScriptRoot 'log\indicatoren'),
    [string]   $Scenario   = 'WLO_hoog',
    [string[]] $Varianten  = @('BAU','BAU2'),
    [string[]] $Zichtjaren = @(),
    [string[]] $Items      = @(),
    [ValidateSet('NL','Provincie','COROP','Gemeente','NVM','Landschappen',
                 'Landschap_Kust','Landschap_Rivieren','Landschap_Veen','Landschap_Zand')]
    [string]   $IndicatorRegio = 'NL',
    [switch]   $Gebundeld,
    [switch]   $AlleenLandschapstabellen,
    [switch]   $Ontkoppeld = $true,
    [switch]   $AlleenExportZichtjaar,
    [switch]   $TabellenUitExport = $true,
    [switch]   $GeenToets,
    [int]      $WaakhondMinuten = 15,
    [int]      $HerhalingenNaVastlopen = 1,
    # ModelParameters/StudyArea uit de tekst, zoals de functies hieronder de configuratie lezen. Is hij niet te
    # lezen, dan landelijk: liever onnodig wachten dan naast een andere landelijke run starten.
    [ValidateSet('landelijk','regionaal')]
    [string]   $RijSoort   = $(if ((Get-Content (Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms') -Raw -ErrorAction SilentlyContinue) -match "(?m)^\s*parameter<String>\s+StudyArea\s*:=\s*'(?!Nederland')") { 'regionaal' } else { 'landelijk' }),
    [double]   $RijPiekGB  = $(if ($RijSoort -eq 'landelijk') { 200 } else { 100 }),
    [string]   $RijMap     = ''
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Exe)) { throw "GeoDmsRun niet gevonden: $Exe" }
if (-not (Test-Path $Cfg)) { throw "Configuratie niet gevonden: $Cfg" }
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }

$env:StandAllocatieOntkoppeld = 'TRUE'
$env:VariantDataOntkoppeld    = 'TRUE'
$env:IndicatorRegio           = $IndicatorRegio
$env:IndicatorenOntkoppeld    = if ($Ontkoppeld) { 'TRUE' } else { 'FALSE' }
$env:TabellenUitExport        = 'FALSE'
Remove-Item Env:\LocalDataProjDir -ErrorAction SilentlyContinue

$status = Join-Path $LogDir 'status.tsv'
if (-not (Test-Path $status)) { "tijd`tstap`texit`tseconden" | Set-Content $status -Encoding UTF8 }

function Write-Regel([string]$T) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $T" }
# Invoke-GeoDmsRun: GeoDmsRun met een plek in de gedeelde rij en een waakhond op voortgang, zie Waakhond.ps1.
. (Join-Path $PSScriptRoot 'Waakhond.ps1')
if (-not $LocalData) { $LocalData = Get-GeoDmsLocalData $Cfg }

function Get-BagDatum {
    # ModelParameters/BAG_file_date uit de tekst: de BAG-levering waaronder AfleidingPandtype/Write_WP5 de WP5-typering schrijft
    # (BaseData\Vastgoed\BAG_<datum>_History\WP5). Een map van een andere levering telt niet, want die leest het model niet.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    $m  = [regex]::Match((Get-Content $mp -Raw), "BAG_file_date\s*:=\s*'([^']*)'")
    if (-not $m.Success) { throw "BAG_file_date niet gevonden in $mp" }
    return $m.Groups[1].Value
}

function Get-Productieprofiel {
    # ModelParameters/Productieprofiel uit de tekst, zoals Get-VariantKolom VariantK leest. Bepaalt welke
    # indicatordomeinen de export schrijft, en in RuimteVoorWoningbouw de woningbouwset.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    $m  = [regex]::Match((Get-Content $mp -Raw), "Productieprofiel\s*:=\s*'([^']*)'")
    if (-not $m.Success) { throw "Productieprofiel niet gevonden in $mp" }
    return $m.Groups[1].Value
}

function Get-Domeinen([string]$Profiel) {
    # Welke indicatordomeinen het profiel levert: de kolom van het profiel in de tabel Domein van
    # ModelParameters/Indicatoren.dms, als tabel domein -> waar of onwaar.
    $dms = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters\Indicatoren.dms'
    $tekst = Get-Content $dms -Raw
    $namen = [regex]::Match($tekst, "attribute<String>\s+name\s*:\s*\[(.*?)\]", 'Singleline')
    $kolom = [regex]::Match($tekst, "attribute<Bool>\s+$Profiel\s*:\s*\[(.*?)\]", 'Singleline')
    if (-not $namen.Success -or -not $kolom.Success) { throw "Kolom $Profiel niet gevonden in de tabel Domein van $dms" }
    $n = @([regex]::Matches($namen.Groups[1].Value, "'([^']*)'") | ForEach-Object { $_.Groups[1].Value })
    $w = @([regex]::Matches($kolom.Groups[1].Value, '(TRUE|FALSE)') | ForEach-Object { $_.Groups[1].Value -eq 'TRUE' })
    if ($n.Count -ne $w.Count) { throw "Tabel Domein in ${dms}: $($n.Count) namen tegen $($w.Count) waarden in de kolom $Profiel" }
    $t = @{}
    for ($i = 0; $i -lt $n.Count; $i++) { $t[$n[$i]] = $w[$i] }
    return $t
}

$Profiel  = Get-Productieprofiel
$Domeinen = Get-Domeinen $Profiel
$Set = if ($Profiel -eq 'RuimteVoorWoningbouw') { 'RuimteVoorWoningbouw' } else { 'Domeinen' }
if ($Set -eq 'RuimteVoorWoningbouw') {
    if (-not $PSBoundParameters.ContainsKey('Ontkoppeld'))        { $Ontkoppeld = $false }
    if (-not $PSBoundParameters.ContainsKey('TabellenUitExport')) { $TabellenUitExport = $false }
}
# Met -Items rekent het script alleen de gevraagde items, gekoppeld en met de tabellen levend: zo zijn er
# geen ketentifs of geschreven kaarten van een eerdere export nodig. De schakelaars die de reeks of de
# vaste stappen sturen, hebben dan geen betekenis en worden geweigerd als ze expliciet zijn gegeven.
if ($Items.Count -gt 0) {
    foreach ($p in @('AlleenExportZichtjaar', 'AlleenLandschapstabellen', 'Ontkoppeld', 'TabellenUitExport')) {
        if ($PSBoundParameters.ContainsKey($p)) { throw "-$p gaat niet samen met -Items: met -Items rekent het script alleen de gevraagde items, gekoppeld en met de tabellen levend" }
    }
    $Ontkoppeld        = $false
    $TabellenUitExport = $false
    $Items = @($Items | ForEach-Object { $_.Trim().TrimStart('/') } | Where-Object { $_ })
    if ($Items.Count -eq 0) { throw "-Items bevat geen itempaden" }
    $absoluut = @($Items | Where-Object { $_ -match '^Indicatoren/' })
    if ($absoluut.Count -gt 0) { throw "Geef de items relatief aan /Indicatoren/<casus>/Zichtjaren/, dus zonder Indicatoren/<casus>/Zichtjaren ervoor: $($absoluut -join ', ')" }
}
$env:IndicatorenOntkoppeld = if ($Ontkoppeld) { 'TRUE' } else { 'FALSE' }

function Get-VariantKolom([string]$CfgPad, [string]$Kolom) {
    # Een kolom uit VariantK.dms als tabel variant -> waarde, geparsed uit de tekst omdat dat
    # milliseconden kost en een GeoDmsRun een minuut.
    $vk = Join-Path (Split-Path $CfgPad -Parent) 'main\VariantParameters\VariantK.dms'
    if (-not (Test-Path $vk)) { throw "VariantK.dms niet gevonden naast $CfgPad" }
    $tekst = Get-Content $vk -Raw
    $kolommen = @{}
    foreach ($naam in @('name', $Kolom)) {
        $m = [regex]::Match($tekst, "attribute<[^>]+>\s+$naam\s*:\s*\[(.*?)\]", 'Singleline')
        if (-not $m.Success) { throw "kolom $naam niet gevonden in VariantK.dms" }
        $kolommen[$naam] = @([regex]::Matches($m.Groups[1].Value, "'([^']*)'") | ForEach-Object { $_.Groups[1].Value })
    }
    $t = @{}
    for ($i = 0; $i -lt $kolommen['name'].Count; $i++) { $t[$kolommen['name'][$i]] = $kolommen[$Kolom][$i] }
    return $t
}

function Get-Zichtjaren {
    # Alle zichtjaren uit de configuratie, nodig om te toetsen of elke stand tot aan het
    # exportzichtjaar er staat. Zelfde aanroep als in RunAllocatie.ps1.
    $log = Join-Path $LogDir 'zichtjaren.log'
    $uit = & $Exe "/L$log" $Cfg '@statistics' '/Classifications/Time/Zichtjaar/YearRange_rel' 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Kon de zichtjaren niet uit de configuratie lezen, zie $log" }
    $blok  = (($uit -join "`n") -split 'clipboard:')[-1]
    $jaren = @()
    foreach ($regel in ($blok -split "`n")) {
        if ($regel -match '^\s*([\d.,]+)\s') { $j = $matches[1] -replace '[^\d]', ''; if ($j.Length -eq 4) { $jaren += "Y$j" } }
    }
    $jaren = $jaren | Select-Object -Unique
    if ($jaren.Count -eq 0) { throw "Geen zichtjaren gevonden in de configuratie" }
    return $jaren
}

function Test-Invoer {
    # De toets uit ObjectVision/RSopen#816: zeg vooraf wat er ontbreekt en welk item het maakt, in
    # plaats van na drie kwartier rekenen om te vallen. Een representatief bestand per stap, geen
    # volledige inventaris; wat de configuratie zelf met een fingerprint bewaakt (verwervings- en
    # sloopkosten, BRP, NBP, MNP) maakt zij bij een verouderd bestand zelf opnieuw.
    $hydro = Get-VariantKolom $Cfg 'Hydrologie_Levering'
    $opbr  = Get-VariantKolom $Cfg 'OpbrengstenSet_Wonen'

    $eisen = @()
    $eisen += ,@("BaseData\Vastgoed\BAG_$(Get-BagDatum)_History\WP5\*.mmd",   'WP5-pandtypering',           '/WriteBasedata/Generate_Run1')
    $eisen += ,@('BaseData\Grondgebruik\BBG\BBG*_25m_Modus_*.tif',         'BBG-vergridding',            '/WriteBasedata/Generate_Run2')
    $eisen += ,@('BaseData\Grondgebruik\LGN\*.tif',                        'LGN-groenfracties',          '/WriteBasedata/Generate_Run2')
    $eisen += ,@('BaseData\StandBasisjaar\Wonen\*.tif',                    'stand basisjaar',            '/WriteBasedata/Generate_Run3')
    $eisen += ,@('BaseData\Vastgoed\WP2xVSSH_Proxy\*',                     'woningsubsector-proxies',    '/WriteBasedata/Generate_Run3')
    $eisen += ,@('BaseData\Vastgoed\Sloopkosten_Woningen_*.tif',           'sloopkosten',                '/WriteBasedata/Generate_Run3')
    # Run4 maakt de BGT-oppervlakken alleen voor de landgebruikskaart en de bergingscapaciteiten alleen voor
    # het domein Water (WriteBasedata/Impl/MakeGroenBruinBlauwVerhard en MakeWaterbergingCapaciteit).
    if ($Domeinen['Landgebruikskaart']) {
        $eisen += ,@('BaseData\Grondgebruik\BGT\GroenOpp_*.tif',           'BGT groen',                  '/WriteBasedata/Generate_Run4_GroenOpp')
        $eisen += ,@('BaseData\Grondgebruik\BGT\WaterOpp_*.tif',           'BGT water',                  '/WriteBasedata/Generate_Run4_WaterOpp')
        $eisen += ,@('BaseData\Grondgebruik\BGT\BruinOpp_*.tif',           'BGT bruin',                  '/WriteBasedata/Generate_Run4_BruinOpp')
    }
    if ($Domeinen['Water']) {
        $eisen += ,@('BaseData\Grondgebruik\BGT\*Capaciteit_*.tif',        'BGT bergingscapaciteiten',   '/WriteBasedata/Generate_Run4_IndicatorenData')
    }
    foreach ($v in $Varianten) {
        if (-not $opbr.ContainsKey($v)) { throw "Variant $v staat niet in VariantK.dms (kolom name); bekende varianten: $($opbr.Keys -join ', ')" }
        $standVan = $v
        foreach ($y in $Zichtjaren) {
            $tot = $alleJaren.IndexOf($y)
            if ($tot -lt 0) { throw "Zichtjaar $y staat niet in de configuratie ($($alleJaren -join ', '))" }
            foreach ($j in $alleJaren[0..$tot]) {
                $eisen += ,@("Allocatie\${Scenario}_$standVan\Stand$j\OP_rel_*.tif", "stand $j van ${Scenario}_$standVan (variant $v)", "batch\RunAllocatie.ps1, stap allocatie-$standVan-$j")
            }
        }
        if ($Domeinen['Landbouw']) {
            # Alleen de landbouwindicatoren lezen de opbrengstderving.
            $eisen += ,@("BaseData\Landbouw\WWL_Opbrengstderving\$($hydro[$v])_*.tif", "opbrengstderving van levering $($hydro[$v]) (variant $v)", "/WriteVariantData/per_Variant/$v/Generate_Run2")
        }
        $eisen += ,@("VariantData\Vastgoed\Opbrengsten_perOP\$($opbr[$v])\*_????????.tif", "opbrengsten per pakket, set $($opbr[$v]) (variant $v)", "/WriteVariantData/per_Variant/$v/Generate_Run2")
        $eisen += ,@("BaseData\Grondgebruik\EvidentBenutKaart\Klasse_*.tif",         "evident-benut-kaart",                            "/WriteVariantData/per_Variant/$v/Generate_Run1")
    }

    $mis = @()
    foreach ($e in $eisen) {
        $pad = Join-Path $LocalData $e[0]
        if (-not (Get-ChildItem $pad -ErrorAction SilentlyContinue | Select-Object -First 1)) { $mis += ,$e }
    }
    if ($mis.Count -gt 0) {
        Write-Regel "GESTOPT: invoer ontbreekt in $LocalData. Maak hem eerst met het genoemde item of script:"
        foreach ($m in $mis) { Write-Host ("   {0,-60} {1,-50} {2}" -f $m[0], $m[1], $m[2]) }
        throw "Invoer voor de indicatoren ontbreekt ($($mis.Count) van $($eisen.Count) toetsen)"
    }
    Write-Regel "controle  : invoer aanwezig ($($eisen.Count) toetsen)"
}

function Get-KetenNamen {
    # De namen van de ketentifs van de domeinen die het profiel levert, gelezen uit de schrijfkant in
    # Ketens.dms zodat dit script niet achterloopt als daar een keten bijkomt: elke StorageName daar is
    # Pad+'<naam>'+Staart, en Ketens/Write/Lijst zet ze per domein. Een tif die in geen domeinlijst staat
    # zou Ketens/Write/Alles nooit schrijven; dat is een fout in Ketens.dms en geen ontbrekend bestand.
    $dms = Join-Path (Split-Path $Cfg -Parent) 'main\Templates\Indicatoren\Ketens.dms'
    if (-not (Test-Path $dms)) { throw "Ketens.dms niet gevonden naast $Cfg" }
    $tekst = Get-Content $dms -Raw
    $alle = @([regex]::Matches($tekst, "StorageName\s*=\s*`"=Pad\+'([^']+)'\+Staart`"") | ForEach-Object { $_.Groups[1].Value })
    if ($alle.Count -eq 0) { throw "Geen ketentifs gevonden in $dms" }
    # Gezocht op de declaratieregel en met vrije witruimte: de kop van Ketens.dms noemt de container
    # Schrijf ook, en een uitlijning van de configuratie verzet de spaties voor Alles_lijst.
    $b = [regex]::Match($tekst, '(?m)^\s*container\s+Write\b')
    $e = if ($b.Success) { [regex]::Match($tekst.Substring($b.Index), 'parameter<String>\s+Alles_lijst\b') }
    if (-not $b.Success -or -not $e.Success) { throw "Ketens/Write/Lijst niet gevonden in $dms" }
    $lijst = $tekst.Substring($b.Index, $e.Index)
    $perDomein = @{}
    foreach ($m in [regex]::Matches($lijst, "parameter<String>\s+(\w+)\s*:=(.*?);\s*\r?\n", 'Singleline')) {
        $perDomein[$m.Groups[1].Value] = @([regex]::Matches($m.Groups[2].Value, "'([^']*)'") | ForEach-Object { $_.Groups[1].Value.Trim(';') })
    }
    $ingedeeld = @($perDomein.Values | ForEach-Object { $_ })
    $los = @($alle | Where-Object { $ingedeeld -notcontains $_ })
    if ($los.Count -gt 0) { throw "Ketentifs zonder domein in Ketens/Write/Lijst: $($los -join ', ')" }
    $namen = @($perDomein.Keys | Where-Object { $Domeinen[$_] } | ForEach-Object { $perDomein[$_] })
    return $namen
}

function Assert-Ketens([string]$casus, [string]$jaar, [string]$standVan) {
    # Staan de ketentifs van dit zichtjaar er, en zijn ze jonger dan de stand van dat zichtjaar? Het
    # eerste is een eis, het tweede een waarschuwing: een oudere keten betekent dat de allocatie na
    # de vorige reeks opnieuw is gedaan.
    $map = Join-Path $LocalData "Indicatoren\$casus\Ketens"
    $mis = @(); $oud = @()
    $stand = Get-ChildItem (Join-Path $LocalData "Allocatie\$standVan\Stand$jaar\OP_rel_*.tif") -ErrorAction SilentlyContinue | Select-Object -First 1
    $namen = Get-KetenNamen
    foreach ($n in $namen) {
        $tif = Get-ChildItem (Join-Path $map "${n}_${jaar}_*.tif") -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $tif) { $mis += $n; continue }
        if ($stand -and $tif.LastWriteTime -lt $stand.LastWriteTime) { $oud += $n }
    }
    if ($mis.Count -gt 0) {
        throw "Ketentifs van $casus $jaar ontbreken in $map ($($mis.Count) van $($namen.Count)): $($mis -join ', '). Maak ze met een run zonder -AlleenExportZichtjaar, of los met /Indicatoren/$casus/Zichtjaren/$jaar/Tijdreeks en IndicatorenOntkoppeld=TRUE."
    }
    if ($oud.Count -gt 0) {
        Write-Regel "LET OP    : $($oud.Count) ketentifs van $casus $jaar zijn ouder dan de stand van $jaar ($($stand.LastWriteTime.ToString('s'))); is de allocatie opnieuw gedaan, draai dan de reeks opnieuw"
    }
}

Test-LocalData $Cfg $LocalData
$totaal = [Diagnostics.Stopwatch]::StartNew()
# @() houdt een lijst met een zichtjaar een lijst; anders wordt hij een tekst en pakken IndexOf en [0..0] de eerste letter
$alleJaren = @(Get-Zichtjaren)
if ($Zichtjaren.Count -eq 0) { $Zichtjaren = @($alleJaren[-1]) }
Write-Regel "config    : $Cfg"
Write-Regel "profiel   : $Profiel (ModelParameters/Productieprofiel)$(if ($Set -eq 'RuimteVoorWoningbouw') { ', woningbouwset' } else { ', domeinen ' + ((@($Domeinen.Keys | Where-Object { $Domeinen[$_] }) | Sort-Object) -join ', ') })"
Write-Regel "localdata : $LocalData"
Write-Regel "varianten : $($Varianten -join ', ')"
Write-Regel "rij       : $RijSoort, verwachte piek $RijPiekGB GB per stap, budget $RijBudgetGB GB, $(Format-RijRem), $(if ($RijMap) { $RijMap } else { $RijStandaardMap })"
Write-Regel "zichtjaren: $($Zichtjaren -join ', ')"
Write-Regel "regio     : $IndicatorRegio$(if ($IndicatorRegio -eq 'Landschappen') { ', de vier landschapsgebieden van #760 na elkaar' })"
Write-Regel "ketens    : $(if ($Ontkoppeld) { 'ontkoppeld, via tifs per zichtjaar (#824)' } else { 'in een proces, elke export rekent alle voorgaande zichtjaren mee' })"
Write-Regel "tabellen  : $(if ($TabellenUitExport) { 'uit de geschreven kaarten, in een eigen proces na de kaarten (#824)' } else { 'levend, in hetzelfde proces als de kaarten' })"
if ($Items.Count -gt 0) { Write-Regel "items     : $($Items -join ', ') (onder Zichtjaren/; geen legenda's, reeks of vaste stappen)" }

foreach ($y in $Zichtjaren) { if ($alleJaren.IndexOf($y) -lt 0) { throw "Zichtjaar $y staat niet in de configuratie ($($alleJaren -join ', '))" } }
if (-not $GeenToets) { Test-Invoer }

function Invoke-Export([string]$stap, [string[]]$items) {
    # Een stap die de waakhond als vastgelopen stopt, start het script nog HerhalingenNaVastlopen keer opnieuw, elk met een
    # eigen log, zoals RunAllocatie.ps1 dat doet; een stap die de geheugenrem stopt niet.
    for ($poging = 0; $true; $poging++) {
        $log = Join-Path $LogDir ("{0}_{1}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'), $stap)

        Write-Regel "start     : $stap"
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $run  = Invoke-GeoDmsRun -Exe $Exe -Argumenten (@("/L$log", '/S1', '/S2', '/S3', $Cfg) + $items) -Log $log -WaakhondMinuten $WaakhondMinuten `
                    -RijPiekGB $RijPiekGB -RijSoort $RijSoort -RijWat "RunIndicatoren $stap" -RijMap $RijMap
        $code = $run.Code
        $sw.Stop()
        $sec = [math]::Round($sw.Elapsed.TotalSeconds - $run.Wacht, 1)

        "{0}`t{1}`t{2}`t{3}" -f (Get-Date -Format 's'), $stap, $code, $sec |
            Add-Content $status -Encoding UTF8

        # Een stap die de waakhond of de geheugenrem stopte, heeft zijn reden als [E]-regel onder zijn log (Waakhond.ps1). Alleen een
        # vastgelopen stap start opnieuw, zoals in RunAllocatie.ps1.
        if ($run.Gestopt -ne 'vastgelopen' -or $poging -ge $HerhalingenNaVastlopen) { break }
        Write-Regel "VASTGELOPEN: $stap, het script start de stap opnieuw ($($poging + 1) van $HerhalingenNaVastlopen); log van de vastgelopen poging: $log"
    }

    # Gebundeld geeft GeoDmsRun een exitcode voor alle casussen samen. De rekentijd per casus
    # staat wel in het log: elk opdrachtregelitem krijgt zijn eigen Updating-paar. Die komt
    # als eigen regel in status.tsv, zodat de tijd per variant vergelijkbaar blijft met de
    # losse aanroepen.
    if ($items.Count -gt 1) {
        Select-String -Path $log -Pattern '\} Updating::\[\[/Indicatoren/([^/]+)/.*\]\] \(([\d.,]+) secs\)' -ErrorAction SilentlyContinue |
            ForEach-Object {
                $casus = $_.Matches[0].Groups[1].Value
                $csec  = [double]($_.Matches[0].Groups[2].Value -replace ',', '.')
                "{0}`t{1}`t{2}`t{3}" -f (Get-Date -Format 's'), "$stap ($casus)", $code, [math]::Round($csec, 1) |
                    Add-Content $status -Encoding UTF8
                Write-Regel "  casus   : $casus ($([math]::Round($csec/60,1)) min)"
            }
    }

    $fouten =@(Select-String -LiteralPath $log -Pattern '\[E\]' -ErrorAction SilentlyContinue)
    if ($code -ne 0 -or $fouten.Count -gt 0) {
        $reden = if ($run.Reden) { $run.Reden } elseif ($code -ne 0) { "exit $code" } else { "exit 0 maar $($fouten.Count) foutregels in het log" }
        Write-Regel "MISLUKT   : $stap ($reden, $sec s)"
        Write-Regel "log       : $log"
        $fouten | Select-Object -First 15 | ForEach-Object { Write-Host "   $($_.Line)" }
        throw "Stap '$stap' mislukt: $reden"
    }
    Write-Regel "klaar     : $stap ($([math]::Round($sec/60,1)) min)"
}

# De legenda's zijn casusonafhankelijk en kosten een seconde; zonder deze bestanden mist de
# oplevering de klassenamen bij elke klassekaart (MaakOplevering.ps1 meldt dat als waarschuwing).
# Met -Items niet: dan rekent het script alleen de gevraagde items.
if ($Items.Count -eq 0) {
    $eerste = "/Indicatoren/${Scenario}_$($Varianten[0])/Zichtjaren/Export/Legendas/Write"
    Invoke-Export "legendas" @($eerste)
}

# De regio's om te draaien: Landschappen is de vier aangeleverde gebieden van #760 na elkaar, een
# proces per gebied, want IndicatorRegio geldt per proces voor alle indicatoren tegelijk. De eerste
# regio draagt de volledige export; elke volgende alleen de regionale tabel, want de grids, de
# landelijke tabel en de claimrealisatie hangen niet van de indeling af. Met -AlleenLandschapstabellen
# ook de eerste alleen de tabel.
# De @( ) eromheen is nodig: een if-statement geeft zijn uitkomst als reeks terug, en een lijst van
# een element komt daar als kale string uit, zodat $regios[0] de eerste LETTER van de regionaam is.
$regios = @(if ($IndicatorRegio -eq 'Landschappen') { @('Landschap_Kust','Landschap_Rivieren','Landschap_Veen','Landschap_Zand') } else { $IndicatorRegio })

# Ontkoppeld (#824): eerst de reeks zichtjaren voor het laatste exportzichtjaar, elk in een eigen
# proces, in volgorde. Zichtjaren/<jaar>/Tijdreeks schrijft de ketentifs van dat jaar en de kaarten
# van de tijdreeks; het volgende zichtjaar leest die ketentifs via Ketens/Read. Het eerste zichtjaar
# heeft geen voorganger en leest het basisjaar, net als zonder de schakelaar. Een ontbrekende
# ketentif geeft GeoDmsRun exit 0 met een gdal-waarschuwing, vandaar de toets voor en na elk jaar.
if ($Ontkoppeld) {
    $laatste = ($Zichtjaren | ForEach-Object { $alleJaren.IndexOf($_) } | Measure-Object -Maximum).Maximum
    $reeks   = @(if ($laatste -gt 0) { $alleJaren[0..($laatste - 1)] } else { @() })
    if ($reeks.Count -eq 0) {
        Write-Regel "reeks     : geen, $($alleJaren[$laatste]) is het eerste zichtjaar"
    } elseif ($AlleenExportZichtjaar -or $AlleenLandschapstabellen) {
        Write-Regel "reeks     : overgeslagen; de ketentifs van $($reeks[-1]) moeten er staan"
    } elseif ($Gebundeld) {
        Write-Regel "reeks     : $($reeks -join ', '), per zichtjaar een proces voor $($Varianten.Count) varianten"
        for ($i = 0; $i -lt $reeks.Count; $i++) {
            $j = $reeks[$i]
            if ($i -gt 0) { foreach ($v in $Varianten) { Assert-Ketens "${Scenario}_$v" $reeks[$i - 1] "${Scenario}_$v" } }
            $env:ExportZichtjaar = $j
            Invoke-Export "reeks-gebundeld-$j" @($Varianten | ForEach-Object { "/Indicatoren/${Scenario}_$_/Zichtjaren/$j/Tijdreeks" })
            foreach ($v in $Varianten) { Assert-Ketens "${Scenario}_$v" $j "${Scenario}_$v" }
        }
    } else {
        Write-Regel "reeks     : $($reeks -join ', '), per variant en zichtjaar een proces"
        foreach ($v in $Varianten) {
            for ($i = 0; $i -lt $reeks.Count; $i++) {
                $j = $reeks[$i]
                if ($i -gt 0) { Assert-Ketens "${Scenario}_$v" $reeks[$i - 1] "${Scenario}_$v" }
                $env:ExportZichtjaar = $j
                Invoke-Export "reeks-$v-$j" @("/Indicatoren/${Scenario}_$v/Zichtjaren/$j/Tijdreeks")
                Assert-Ketens "${Scenario}_$v" $j "${Scenario}_$v"
            }
        }
    }
}

# De export zelf. Ontkoppeld leest het exportzichtjaar de ketentifs van zijn voorganger, dus die
# worden eerst getoetst; zonder de schakelaar rekent de export de hele reeks in het proces mee.
function Assert-Voorganger([string]$v, [string]$y) {
    if (-not $Ontkoppeld) { return }
    $i = $alleJaren.IndexOf($y)
    if ($i -gt 0) { Assert-Ketens "${Scenario}_$v" $alleJaren[$i - 1] "${Scenario}_$v" }
}
for ($r = 0; $r -lt $regios.Count; $r++) {
    $regio = $regios[$r]
    $env:IndicatorRegio = $regio
    # Met -Items alleen die items, per variant en zichtjaar een proces (gebundeld per zichtjaar een voor alle
    # varianten), in plaats van de stappen hieronder.
    if ($Items.Count -gt 0) {
        $env:TabellenUitExport = 'FALSE'
        $voorRegio = if ($regios.Count -gt 1) { "$regio-" } else { '' }
        foreach ($y in $Zichtjaren) {
            $env:ExportZichtjaar = $y
            if ($Gebundeld) {
                $paden = @(foreach ($v in $Varianten) { foreach ($it in $Items) { "/Indicatoren/${Scenario}_$v/Zichtjaren/$it" } })
                Invoke-Export "items-${voorRegio}gebundeld-$y" $paden
            } else {
                foreach ($v in $Varianten) {
                    Invoke-Export "items-$voorRegio$v-$y" @($Items | ForEach-Object { "/Indicatoren/${Scenario}_$v/Zichtjaren/$_" })
                }
            }
        }
        continue
    }
    $alleenTabel = $AlleenLandschapstabellen -or ($r -gt 0)
    # De stappen voor deze regio. Zonder -TabellenUitExport is dat een aanroep: de volledige export, of
    # alleen de regionale tabel. Met de schakelaar gaat de volledige export in twee processen (#824): eerst
    # alle kaarten met TabellenUitExport uit, dan de tabellen met de schakelaar aan. Een lezer kent zijn
    # schrijver niet, dus in een proces zou een tabel een tif kunnen openen voordat hij geschreven is.
    $stappen = @()
    if (-not $TabellenUitExport) {
        $wat  = if ($alleenTabel) { 'Zichtjaren/Export/generates/Indicatoren_PerIndeling' } else { 'Zichtjaren/Export/Generate_Indicatoren' }
        $naam = if ($alleenTabel) { "tabel-$regio" } else { "indicatoren-$regio" }
        $stappen += [pscustomobject]@{ Wat = $wat; UitExport = 'FALSE'; Naam = $naam }
    } elseif ($alleenTabel) {
        $stappen += [pscustomobject]@{ Wat = 'Zichtjaren/Export/generates/Indicatoren_PerIndeling'; UitExport = 'TRUE'; Naam = "tabel-$regio" }
    } else {
        $stappen += [pscustomobject]@{ Wat = 'Zichtjaren/Export/generates/Generate_Kaarten'; UitExport = 'FALSE'; Naam = "kaarten-$regio" }
        $stappen += [pscustomobject]@{ Wat = 'Zichtjaren/Export/generates/Themas/Tabellen';  UitExport = 'TRUE';  Naam = "tabellen-$regio" }
    }
    foreach ($stap in $stappen) {
        $env:TabellenUitExport = $stap.UitExport
        if ($Gebundeld) {
            Write-Regel "modus     : gebundeld, per zichtjaar een proces voor $($Varianten.Count) varianten ($($stap.Naam))"
            foreach ($y in $Zichtjaren) {
                foreach ($v in $Varianten) { Assert-Voorganger $v $y }
                $env:ExportZichtjaar = $y
                $items = @($Varianten | ForEach-Object { "/Indicatoren/${Scenario}_$_/$($stap.Wat)" })
                Invoke-Export "$($stap.Naam)-gebundeld-$y" $items
            }
        } else {
            foreach ($v in $Varianten) {
                foreach ($y in $Zichtjaren) {
                    Assert-Voorganger $v $y
                    $env:ExportZichtjaar = $y
                    Invoke-Export "$($stap.Naam)-$v-$y" @("/Indicatoren/${Scenario}_$v/$($stap.Wat)")
                }
            }
        }
    }
    $env:TabellenUitExport = 'FALSE'
}

$totaal.Stop()
Write-Regel "ALLE INDICATOREN KLAAR in $([math]::Round($totaal.Elapsed.TotalHours,2)) uur"
Write-Regel "volgende  : batch\MaakOplevering.ps1 -Doel <opleveringsmap> -Issue <nummer>"
