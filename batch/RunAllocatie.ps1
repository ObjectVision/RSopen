<#
================================================================================================
 RunAllocatie.ps1: de modelrun van RSopen, van de basisdata tot en met het laatste zichtjaar
================================================================================================

 WAT DIT SCRIPT DOET
   1. Schrijft de ontkoppelde basisdata weg (WriteBasedata), elke generatiestap in een eigen
      GeoDmsRun-proces: Run1, Run2 en Run3 voor de allocatie, de claims in Run3, dan de indicatoren.
   2. Schrijft per variant de variantdata weg (opbrengsten per ontwikkelpakket, opbrengstderving).
   3. Alloceert per variant elk zichtjaar in een eigen GeoDmsRun-proces, dat de stand van het
      vorige zichtjaar uit de tifs leest. Daardoor blijft het geheugen per proces beperkt en is
      een afgebroken reeks te hervatten bij het zichtjaar waar hij bleef steken.
   De indicatoren zijn een aparte stap: batch\RunIndicatoren.ps1.

 HOE START JE HET (vanuit een PowerShell-venster in de map batch)
   Volledige reeks, alles opnieuw, twee varianten:
       .\RunAllocatie.ps1 -Varianten BAU,NbSGenuanceerd
   Basisdata en variantdata staan er al, alleen alloceren:
       .\RunAllocatie.ps1 -Varianten BAU -SkipBasedata -SkipVariantData
   Hervatten na een fout, bij een stap uit status.tsv (de naam staat in de kolom stap):
       .\RunAllocatie.ps1 -Varianten BAU -SkipBasedata -SkipVariantData -StartBij allocatie-BAU-Y2070
   Landbouwronde over bestaande standen (BAU2 na BAU, met de stedelijke stand overgenomen):
       .\RunAllocatie.ps1 -Varianten BAU2 -SkipBasedata -AlleenLandbouw
   Het script stopt bij de eerste stap die misgaat en zegt welke. Elke stap heeft een eigen log
   in de logmap en een regel in status.tsv.

 INSTELLINGEN, IN DRIE SOORTEN

   A. Parameters van dit script. Geef ze mee op de commandoregel; wat je niet meegeeft krijgt
      de standaardwaarde uit het blok param() hieronder.
      -Exe            GeoDmsRun.exe van de geinstalleerde GeoDMS. Niet de build uit Visual Studio:
                      die wordt opnieuw gecompileerd terwijl een reeks loopt.
      -Cfg            De configuratie, cfg\main.dms van de werkkopie waarmee je rekent. Standaard die
                      van de werkkopie waarin dit script staat. Het script heette tot 11 november 2026
                      Run2120.ps1; op een tak die main sindsdien niet binnenhaalde heet het nog zo.
      -LocalData      Waar de uitvoer staat. Dat kan alleen de map zijn die GeoDMS zelf afleidt: de
                      registersleutel LocalDataDir plus de mapnaam boven cfg, op OVSRV08 dus
                      C:\LocalData\<naam van de werkkopie>. Leeg laten geeft die map. Het script verlegt hem
                      niet: GeoDMS leest de omgevingsvariabele LocalDataProjDir niet, en het script zet hem
                      dus ook niet. Een andere map laat het script voor de eerste GeoDmsRun stoppen, met
                      beide paden in de melding (ObjectVision/RSopen#911). Een eigen LocalData krijg je met
                      een werkkopie die zo heet.
      -Scenario       Het WLO-scenario, standaard WLO_hoog. Casusnamen worden <scenario>_<variant>.
      -Varianten      Welke varianten, als lijst: -Varianten BAU,BAU2,NbSGenuanceerd. De namen
                      staan in cfg\main\VariantParameters\VariantK.dms, kolom name.
      -Zichtjaren     Leeg laten: het script leest ze uit de configuratie (Model_FirstZichtjaar tot
                      Model_FinalYear). Alleen vullen om een deel te draaien, bijvoorbeeld Y2040,Y2050.
      -SkipBasedata   Basisdata niet opnieuw wegschrijven. Het script controleert dan wel of de
                      bestanden er staan en zegt welke stap ze maakt als er iets ontbreekt.
      -SkipVariantData  Idem voor de variantdata.
      -StartBij       Naam van de stap waar de reeks verdergaat; alles ervoor wordt overgeslagen.
                      basedata-allocatie, de naam in een status.tsv van voordat Run1, Run2 en Run3
                      elk een eigen stap kregen, begint bij basedata-run1; basedata-claims, de losse
                      claimstap van voor 6 oktober 2026, begint bij basedata-run3, dat de claims nu
                      schrijft; basedata-groen, -water en -bruin beginnen bij basedata-bgt-oppervlak.
                      Een naam die geen stap van de reeks is, laat het script aan het eind
                      stoppen met een fout.
      -HerbouwBasedata  Bevestigt dat je de basisdata opnieuw maakt terwijl er al standen staan.
                      Zonder deze schakelaar weigert het script dat, omdat vroege en late zichtjaren
                      dan met verschillende invoer zouden rekenen.
      -ZonderIndicatorBasedata  Slaat Run4 over: de BGT-oppervlakken groen, water en bruin en
                      WriteBasedata/Generate_Run4_IndicatorenData. Run4 volgt de indicatordomeinen van de
                      projectlijn (ModelParameters/Indicatoren/Domein); de kaarten hebben een fingerprint, dus
                      zonder deze schakelaar maakt een basedatastap alleen wat ontbreekt of verouderd is.
                      RunIndicatoren.ps1 toetst of ze er zijn.
      -AlleenLandbouw Bevestigt dat alleen de landbouw alloceert. Hoort samen met de schakelaar
                      OntkoppelStedelijkeKlasses op TRUE (zie B); het script toetst dat.
      -DiagnoseNaZichtjaar  Na welke zichtjaren het diagnoseharnas meedraait (ongeveer acht
                      minuten per zichtjaar per variant), plus een keer per variant de
                      basisjaarcontroles. Leeg is nooit.
      -WaakhondMinuten  Na hoeveel minuten zonder teken van leven het script een GeoDmsRun als
                      vastgelopen stopt, standaard 15; 0 zet de waakhond uit. Zie ALS HET MISGAAT.
      -HerhalingenNaVastlopen  Hoe vaak het script een stap die de waakhond stopte opnieuw start voordat
                      de reeks stopt, standaard 1; 0 stopt de reeks meteen. Een stap die de
                      geheugenrem stopte, start het niet opnieuw.
      -RijSoort       landelijk of regionaal, voor de gedeelde rij van zware runs op de machine (zie
                      Waakhond.ps1): een landelijke stap start niet naast een andere landelijke run, en
                      naast een landelijke loopt hooguit een regionale. Standaard regionaal als
                      ModelParameters/StudyArea een ander gebied dan Nederland is, anders landelijk.
      -RijPiekGB      Het eigen geheugen dat een stap op zijn hoogst gebruikt, in GB. Elke stap wacht tot
                      die piek naast de lopende runs onder het budget van de rij past. Standaard 350 voor
                      landelijk en 50 voor regionaal, met marge boven de zwaarste allocaties die in november
                      2026 op OVSRV08 gemeten zijn. Te laag laat runs naast elkaar starten die samen niet
                      passen en laat de geheugenrem een stap stoppen die meer dan 25 procent boven
                      deze piek komt (zie ALS HET MISGAAT); te hoog laat ze onnodig wachten.
      -RijMap         Alleen voor een toets: een andere map dan de gedeelde rij van de machine.

   B. Schakelaars in de configuratie die dit script NIET zet maar waar de run wel van afhangt.
      Loop ze na voordat je start; ze staan in cfg\main\ModelParameters.dms tenzij anders vermeld.
      OntkoppelStedelijkeKlasses   FALSE voor een volle reeks. TRUE laat alleen de landbouw
                                   alloceren en neemt wonen en werken uit bestaande standtifs.
      ExotenActief                 (ModelParameters\Landbouw.dms) Of de exotische gewassen meedoen.
      SectorAllocRegio             De tabel met sectoren die alloceren. Een sector aan- of
                                   uitzetten verandert het SS-nummer in alle bestandsnamen, en
                                   daarmee zijn bestaande standen onbruikbaar.
      Model_FirstZichtjaar, Model_FinalYear   De reeks zichtjaren.
      Natuur/Beheertype_Basisjaar_Bron  (ModelParameters\Natuur.dms) Met Heuristiek leest het basisjaar
                                   geen NBP- of MNP-kaart; de basedatastap maakt ze dan niet en de
                                   invoertoets eist ze niet, tenzij NatuurOpleggen of een
                                   landschapslevering de MNP-kaart toch leest.
      ConfigSettings.dms           Machine-eigen paden (bronnen, LocalData). Staat niet in git;
                                   elke machine heeft zijn eigen exemplaar.

   C. Omgevingsvariabelen die dit script zelf zet, zodat de run niet afhangt van wat er in een
      venster toevallig staat: StandAllocatieOntkoppeld=TRUE en VariantDataOntkoppeld=TRUE.
      LocalDataProjDir wordt juist gewist, zie -LocalData.

 ALS HET MISGAAT
   Kijk in status.tsv (kolom exit) en in het log van de stap; regels met [E] zijn de fouten.
   Exit 2 is een fout in de configuratie (parse), exit 1 een rekenfout of een ontbrekend bestand.
   Een stap kan met exit 0 eindigen en toch een [E]-regel hebben; het script telt die ook.
   Ontbreekt er basisdata, dan zegt het script welke WriteBasedata-stap die maakt.
   Draai nooit twee GeoDmsRun-processen tegelijk op dezelfde LocalData: ze botsen op bestanden
   die ze allebei openen, en het log zegt dan "being used by another process" of blijft stil.
   Een GeoDmsRun kan ook vastlopen zonder ooit te eindigen. Daarom kijkt een waakhond elke minuut
   of het proces nog leeft: groeit het log, of leest of schrijft het proces bytes of maakt het een
   paginafout. Blijft dat -WaakhondMinuten lang uit, dan stopt het script het proces op zijn PID,
   zet het een [E]-regel met de reden onder het log van de stap en start het de stap opnieuw, met
   een eigen log, -HerhalingenNaVastlopen keer. Loopt hij dan nog vast, dan stopt de reeks zoals bij
   elke andere fout. Een meting (diagnose) mag ook vastlopen; de reeks loopt dan door. Hervat met
   -StartBij bij de vastgelopen stap.
   Staat een stap op 'wacht', dan past hij niet in de gedeelde rij (zie -RijPiekGB); de regel zegt
   waarom en wie er voor gaan. De wachttijd telt niet mee in de seconden van status.tsv.
   Een geheugenrem meet elke vijf seconden het eigen geheugen van de GeoDmsRun en de commit van de
   machine. Komt het eigen geheugen meer dan 25 procent boven -RijPiekGB, of komt de machine boven
   540 GB commit terwijl deze stap van de runs in de rij het verst boven zijn claim zit, dan stopt
   hij het proces op zijn PID en zet hij een [E]-regel met de reden onder het log van de stap (de
   regels en de drempels staan in Waakhond.ps1). Zo'n stap start het script niet opnieuw: de reeks
   stopt, behalve na een meting. Geef de stap een hogere -RijPiekGB als hij echt zoveel nodig heeft,
   en hervat met -StartBij.
   Naast het log van elke stap staat een tabel met dezelfde naam en de extensie .geheugen.tsv, met het
   geheugen van de run en van de machine; groeit de kolom wissel_gb, dan is er geswapt (Waakhond.ps1).
================================================================================================
#>
[CmdletBinding()]
param(
    [string]   $Exe        = 'C:\Program Files\ObjectVision\GeoDms21.0.0.m\GeoDmsRun.exe',
    [string]   $Cfg        = (Join-Path (Split-Path $PSScriptRoot -Parent) 'cfg\main.dms'),
    [string]   $LocalData  = '',
    [string]   $LogDir     = (Join-Path $PSScriptRoot 'log\runallocatie'),
    [string]   $Scenario   = 'WLO_hoog',
    [string[]] $Varianten  = @('BAU','BAU2'),
    [string[]] $Zichtjaren = @(),
    [string[]] $DiagnoseNaZichtjaar = @(),
    [switch]   $SkipBasedata,
    [switch]   $SkipVariantData,
    [string]   $StartBij   = '',
    [switch]   $HerbouwBasedata,
    [switch]   $AlleenLandbouw,
    [switch]   $ZonderIndicatorBasedata,
    [int]      $WaakhondMinuten = 15,
    [int]      $HerhalingenNaVastlopen = 1,
    # ModelParameters/StudyArea uit de tekst, zoals de functies hieronder de configuratie lezen. Is hij niet te
    # lezen, dan landelijk: liever onnodig wachten dan naast een andere landelijke run starten.
    [ValidateSet('landelijk','regionaal')]
    [string]   $RijSoort   = $(if ((Get-Content (Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms') -Raw -ErrorAction SilentlyContinue) -match "(?m)^\s*parameter<String>\s+StudyArea\s*:=\s*'(?!Nederland')") { 'regionaal' } else { 'landelijk' }),
    [double]   $RijPiekGB  = $(if ($RijSoort -eq 'landelijk') { 350 } else { 50 }),
    [string]   $RijMap     = ''
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Exe)) { throw "GeoDmsRun niet gevonden: $Exe" }
if (-not (Test-Path $Cfg)) { throw "Configuratie niet gevonden: $Cfg" }
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }

# Batchinstellingen. Deze overrulen de defaults in ModelParameters.dms.
$env:StandAllocatieOntkoppeld = 'TRUE'
$env:VariantDataOntkoppeld    = 'TRUE'
# Nadrukkelijk niet zetten, zie -LocalData in de toelichting bovenaan.
Remove-Item Env:\LocalDataProjDir -ErrorAction SilentlyContinue

$status = Join-Path $LogDir 'status.tsv'
if (-not (Test-Path $status)) {
    "tijd`tstap`titem`texit`tseconden" | Set-Content $status -Encoding UTF8
}

# Run1, Run2 en Run3 van de basedata waren samen een stap, basedata-allocatie, en een oudere status.tsv
# noemt die naam nog. Hervatten bij die stap is beginnen bij de eerste van de drie. Zo had ook de claimstap
# tot 6 oktober 2026 een eigen naam, basedata-claims; die claims schrijft nu Run3.
if ($StartBij -eq 'basedata-allocatie') { $StartBij = 'basedata-run1' }
if ($StartBij -eq 'basedata-claims')    { $StartBij = 'basedata-run3' }
# basedata-groen, -water en -bruin, op 1 december 2026 drie stappen, zijn nu samen basedata-bgt-oppervlak (#884).
if ($StartBij -in 'basedata-groen', 'basedata-water', 'basedata-bruin') { $StartBij = 'basedata-bgt-oppervlak' }
$script:Overgeslagen = ($StartBij -ne '')

function Write-Regel([string]$Tekst) {
    $t = (Get-Date -Format 'HH:mm:ss')
    Write-Host "[$t] $Tekst"
}

# Invoke-GeoDmsRun: GeoDmsRun met een plek in de gedeelde rij en een waakhond op voortgang, zie Waakhond.ps1.
. (Join-Path $PSScriptRoot 'Waakhond.ps1')
if (-not $LocalData) { $LocalData = Get-GeoDmsLocalData $Cfg }

function Invoke-Stap {
    # NietFataal is voor stappen die meten en niets produceren waar een latere stap op leunt.
    # Een omvallende meting hoort een reeks van zeventien uur niet te stoppen: de allocatie van het
    # volgende zichtjaar hangt van de stand af en niet van de diagnose-uitdraai. De stap wordt wel
    # als mislukt in status.tsv gezet en op het scherm gemeld, zodat er achteraf geen stilte staat
    # waar een meting hoorde te staan.
    param([string]$Stap, [string[]]$Item, [switch]$NietFataal)

    if ($script:Overgeslagen) {
        if ($Stap -eq $StartBij) { $script:Overgeslagen = $false }
        else { Write-Regel "overslaan : $Stap"; return }
    }

    $safe  = ($Stap -replace '[\\/:*?"<>|]', '_')
    # Een stap die de waakhond als vastgelopen stopt, start het script nog HerhalingenNaVastlopen keer opnieuw, elk met een eigen
    # log, voordat de reeks stopt: op 11 november 2026 liep een allocatie die twee uur vastzat bij herhaling in negen minuten door.
    # Een stap die de geheugenrem stopt, start het niet opnieuw.
    for ($poging = 0; $true; $poging++) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $log   = Join-Path $LogDir "$stamp`_$safe.log"

        Write-Regel "start     : $Stap"
        $sw = [Diagnostics.Stopwatch]::StartNew()
        # Meerdere items in een aanroep werkt GeoDmsRun na elkaar af in een proces, maar alleen voor items
        # die elkaars bestanden niet lezen: GeoDMS bindt een te lezen bestand wanneer het de configuratie
        # laadt, dus wat een item schrijft is voor een volgend item in hetzelfde proces niet te lezen.
        $run  = Invoke-GeoDmsRun -Exe $Exe -Argumenten (@("/L$log", '/S1', '/S2', '/S3', $Cfg) + $Item) -Log $log -WaakhondMinuten $WaakhondMinuten `
                    -RijPiekGB $RijPiekGB -RijSoort $RijSoort -RijWat "RunAllocatie $Stap" -RijMap $RijMap
        $code = $run.Code
        $sw.Stop()
        $sec = [math]::Round($sw.Elapsed.TotalSeconds - $run.Wacht, 1)

        "{0}`t{1}`t{2}`t{3}`t{4}" -f (Get-Date -Format 's'), $Stap, ($Item -join ' '), $code, $sec |
            Add-Content $status -Encoding UTF8

        # Een stap die de waakhond of de geheugenrem stopte, heeft zijn reden als [E]-regel onder zijn log (Waakhond.ps1). Alleen een
        # vastgelopen stap start opnieuw: een stap die de rem stopte, groeit bij herhaling weer tot dezelfde grens.
        if ($run.Gestopt -ne 'vastgelopen' -or $poging -ge $HerhalingenNaVastlopen) { break }
        Write-Regel "VASTGELOPEN: $Stap, het script start de stap opnieuw ($($poging + 1) van $HerhalingenNaVastlopen); log van de vastgelopen poging: $log"
    }

    # Exit 0 is niet genoeg. Een ontbrekend bronbestand komt als GDAL-fout in het log terwijl de exitcode
    # 0 blijft; gemeten op 2026-08-27 met een claim-CSV die niet bestond. Daarom ook het log toetsen.
    $fouten = @(Select-String -LiteralPath $log -Pattern '\[E\]' -ErrorAction SilentlyContinue)

    if ($code -ne 0 -or $fouten.Count -gt 0) {
        $reden = if ($run.Reden) { $run.Reden } elseif ($code -ne 0) { "exit $code" } else { "exit 0 maar $($fouten.Count) foutregels in het log" }
        Write-Regel "MISLUKT   : $Stap ($reden, $sec s)"
        Write-Regel "log       : $log"
        $fouten | Select-Object -First 20 | ForEach-Object { Write-Host "   $($_.Line)" }
        if ($NietFataal) {
            Write-Regel "doorgaan  : $Stap was een meting, dus de reeks loopt door. Dit zichtjaar mist zijn uitdraai."
            return
        }
        throw "Stap '$Stap' mislukt: $reden"
    }

    Write-Regel "klaar     : $Stap ($([math]::Round($sec/60,1)) min)"
}

function Get-Zichtjaren {
    # Haalt de zichtjaren uit de configuratie in plaats van ze hier te herhalen. Zie de memory-notitie
    # over RunZichtjaren.cmd, dat jaartallen bij naam noemde en daardoor stil een zichtjaar oversloeg.
    # Let op: vast logpad, geen tijdstempel. GeoDmsRun leegt een bestaand logbestand niet, dus dit
    # bestand groeit bij elke aanroep. Onschadelijk zolang deze functie de stdout leest en de
    # exitcode toetst; wie hier ooit een grep op [E] aan toevoegt vindt ook de fouten van vorige
    # runs. Zet er dan eerst een tijdstempel in, zoals Invoke-Stap hierboven doet.
    $log = Join-Path $LogDir 'zichtjaren.log'
    $uit = & $Exe "/L$log" $Cfg '@statistics' '/Classifications/Time/Zichtjaar/YearRange_rel' 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Kon de zichtjaren niet uit de configuratie lezen, zie $log" }

    $blok  = (($uit -join "`n") -split 'clipboard:')[-1]
    $jaren = @()
    foreach ($regel in ($blok -split "`n")) {
        if ($regel -match '^\s*([\d.,]+)\s') {
            $j = $matches[1] -replace '[^\d]', ''
            if ($j.Length -eq 4) { $jaren += "Y$j" }
        }
    }
    $jaren = $jaren | Select-Object -Unique
    if ($jaren.Count -eq 0) { throw "Geen zichtjaren gevonden in de configuratie" }
    return $jaren
}

function Test-Dictionaries {
    # Zie de memory mmd-dictionary-relatief-pad: een verse mmd kan een relatief pad in de
    # IntegrityCheck krijgen, waardoor hij bij het teruglezen onvindbaar is.
    $stuk = Get-ChildItem $LocalData -Recurse -Filter '0Dictionary.dms' -ErrorAction SilentlyContinue |
        Where-Object { (Get-Content $_.FullName -Raw) -match '\.\./' }
    if ($stuk) {
        Write-Regel "LET OP: 0Dictionary met relatief pad gevonden, run gestopt:"
        $stuk | ForEach-Object { Write-Host "   $($_.FullName)" }
        throw 'Relatieve paden in 0Dictionary.dms, eerst patchen'
    }
    Write-Regel "controle  : alle 0Dictionary.dms staan absoluut"
}

function Get-VariantKolom([string]$CfgPad, [string]$Kolom) {
    # Leest een kolom uit VariantK.dms als tabel variant -> waarde. Bewust een parse van de
    # configuratie en geen GeoDmsRun: dit moet klaar zijn voordat de eerste stap begint, en het
    # kost zo milliseconden in plaats van een minuut.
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

function Get-BagDatum {
    # ModelParameters/BAG_file_date uit de tekst: de BAG-levering waaronder AfleidingPandtype/Write_WP5 de WP5-typering schrijft
    # (BaseData\Vastgoed\BAG_<datum>_History\WP5). Een map van een andere levering telt niet, want die leest het model niet.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    $m  = [regex]::Match((Get-Content $mp -Raw), "BAG_file_date\s*:=\s*'([^']*)'")
    if (-not $m.Success) { throw "BAG_file_date niet gevonden in $mp" }
    return $m.Groups[1].Value
}

function Get-Productieprofiel {
    # ModelParameters/Productieprofiel uit de tekst, zoals Get-VariantKolom VariantK leest. Bepaalt onder
    # meer waar de woonclaims vandaan komen: de woningbouwkaart in RuimteVoorWoningbouw, TIGRIS elders.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    $m  = [regex]::Match((Get-Content $mp -Raw), "Productieprofiel\s*:=\s*'([^']*)'")
    if (-not $m.Success) { throw "Productieprofiel niet gevonden in $mp" }
    return $m.Groups[1].Value
}

function Get-PendelregioDefinitie {
    # SourceData/RegioIndelingen/Pendelregio_Gemeente/Definitie, met dezelfde formule uit dezelfde csv's: het
    # aantal gemeenten en per indeling de som over de gemeenten van het kwadraat van het nummer uit de
    # gemeentecode maal de rij van de regio in de codelijst. Hij staat in de naam van de claimmap van de
    # pendelregio's en stadregio's (AllocRegio_ClaimMap, #585).
    $map = Join-Path (Split-Path (Split-Path $Cfg -Parent) -Parent) 'data\Pendelregio'
    $gem = @(Import-Csv (Join-Path $map 'Pendelregio_gemeente.csv'))
    $pr  = [uint32[]]@(Import-Csv (Join-Path $map 'Pendelregio.csv') | ForEach-Object { $_.Pendelregio_code })
    $sr  = [uint32[]]@(Import-Csv (Join-Path $map 'Stadregio.csv')   | ForEach-Object { $_.Stadregio_code })
    [uint64]$somP = 0
    [uint64]$somS = 0
    foreach ($g in $gem) {
        $nr = [uint64][uint32]$g.GM_code.Substring(2, 4)
        $p  = [array]::IndexOf($pr, [uint32]$g.Pendelregio_code)
        $s  = [array]::IndexOf($sr, [uint32]$g.Stadregio_code)
        if ($p -lt 0 -or $s -lt 0) { throw "Gemeente $($g.GM_code) heeft een regiocode die niet in de codelijst in $map staat" }
        $somP += $nr * $nr * [uint64]$p
        $somS += $nr * $nr * [uint64]$s
    }
    return "$($gem.Count)-$somP-$somS"
}

function Test-SectorActief([string]$Sector) {
    # Staat de sector als actieve regel in ModelParameters/SectorAllocRegio? Uit de tekst, zoals de leentoets
    # hieronder dat voor Landbouw doet; een uitgecommentarieerde regel telt niet.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    $regels = (Get-Content $mp) | Where-Object { $_ -match "^\s*[,']" -and $_ -match "'$Sector'" -and $_ -notmatch '^\s*//' }
    return [bool]$regels
}

function Get-BeheertypeBron {
    # ModelParameters/Natuur/Beheertype_Basisjaar_Bron uit de tekst. Met Heuristiek leest het basisjaar
    # geen beheertypenkaart, en maakt WriteBasedata/Generate_Run2 NBP en MNP niet (Impl/MakeNBP, MakeMNP).
    $np = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters\Natuur.dms'
    $m  = [regex]::Match((Get-Content $np -Raw), "Beheertype_Basisjaar_Bron\s*:=\s*'([^']*)'")
    if (-not $m.Success) { throw "Beheertype_Basisjaar_Bron niet gevonden in $np" }
    return $m.Groups[1].Value
}

function Test-Invoer {
    # De toets uit ObjectVision/RSopen#816: zeg VOORAF welke ontkoppelde bestanden ontbreken en welke stap
    # ze maakt, in plaats van na een uur rekenen om te vallen op 'Unknown identifier' of 'cannot open
    # dataset'. Op 2026-09-10 kostte dat twee valse starts: de proxies van WriteBasedata/Generate_Run3
    # ontbraken (103 s), en daarna de opbrengstderving (2357 s). De lijst is een ondergrens: een
    # representatief bestand per stap, geen volledige inventaris.
    param([string]$Fase)   # 'allocatie' of 'variantdata'

    $eisen = @()
    $eisen += ,@("BaseData\Vastgoed\BAG_$(Get-BagDatum)_History\WP5\*.mmd", 'WP5-pandtypering',            '/WriteBasedata/Generate_Run1')
    $eisen += ,@('BaseData\Grondgebruik\BBG\BBG*_25m_Modus_*.tif',      'BBG-vergridding',             '/WriteBasedata/Generate_Run2')
    $eisen += ,@('BaseData\Vastgoed\Verwervingskosten_Woningen_*.tif',  'verwervingskosten',           '/WriteBasedata/Generate_Run3')
    if (Test-SectorActief 'Landbouw') {
        # De geschiktheid van aardappelen leest de bouwplanaandelen (#790); het zijbestand zegt dat de telling af is.
        $eisen += ,@('BaseData\Landbouw\BRP_AreaalPerBodemtak_*.mmd.params.txt', 'bouwplanaandelen aardappelen en restklasse', '/WriteBasedata/Generate_Run2')
    }
    # NBP en MNP alleen wanneer iets ze leest, dezelfde voorwaarden als Impl/MakeNBP en Impl/MakeMNP in
    # WriteBasedata.dms; die kijken naar alle varianten, deze toets naar de varianten van deze run.
    $bron  = Get-BeheertypeBron
    $lands = Get-VariantKolom $Cfg 'Landschap_Levering'
    $metLandschap = @($Varianten | Where-Object { $lands[$_] -and $lands[$_] -ne 'geen' }).Count -gt 0
    if ($bron -ne 'Heuristiek') {
        $eisen += ,@('BaseData\Grondgebruik\NBP\*.tif',                 'beheertypenkaart basisjaar',  '/WriteBasedata/Generate_Run2')
    }
    if ($bron -ne 'Heuristiek' -or $env:NatuurOpleggen -eq 'TRUE' -or $metLandschap) {
        $eisen += ,@('BaseData\Grondgebruik\MNP\*.tif',                 'MNP-planpotentieel',          '/WriteBasedata/Generate_Run2')
    }
    # De claims staan in LocalData en komen uit Run3. De TIGRIS-claims worden getoetst in de map van de
    # stadregio's en pendelregio's van de huidige indeling (AllocRegio_ClaimMap, #585): claims van een
    # eerdere indeling staan in een andere map en tellen niet. Ook in de fase basedata, zodat een run met
    # -SkipBasedata al voor de variantdata stopt.
    $claimMappen = @('Stadregio', 'Pendelregio') | ForEach-Object { "$($_)_$(Get-PendelregioDefinitie)" }
    if (Test-SectorActief 'Wonen') {
        if ((Get-Productieprofiel) -eq 'RuimteVoorWoningbouw') {
            $eisen += ,@('BaseData\Beleid\Claims\NWK_*\*\*\Wonen.csv',         'woonclaims woningbouwkaart',  '/WriteBasedata/Generate_Run3')
        } else {
            foreach ($c in $claimMappen) {
                $eisen += ,@("BaseData\Beleid\Claims\TXL_*\*\*\*\$c\Wonen.csv",  "woonclaims TIGRIS, $c",       '/WriteBasedata/Generate_Run3')
            }
        }
    }
    if (Test-SectorActief 'Werken') {
        foreach ($c in $claimMappen) {
            $eisen += ,@("BaseData\Beleid\Claims\TXL_*\*\*\*\$c\Werken.csv",     "werkenclaims TIGRIS, $c",     '/WriteBasedata/Generate_Run3')
        }
    }
    if ($Fase -eq 'allocatie') {
        $eisen += ,@('BaseData\StandBasisjaar\Wonen\*.tif',             'stand basisjaar',             '/WriteBasedata/Generate_Run3')
        $eisen += ,@('BaseData\Vastgoed\WP2xVSSH_Proxy\*',              'woningsubsector-proxies',     '/WriteBasedata/Generate_Run3')
        $eisen += ,@('BaseData\Vastgoed\Sloopkosten_Woningen_*.tif',    'sloopkosten',                 '/WriteBasedata/Generate_Run3')
        $eisen += ,@('BaseData\Suitabilities\Werken_raw_*.tif',         'werken-geschiktheid',         '/WriteBasedata/Generate_Run3')
        if (Test-SectorActief 'Waterberging') {
            $eisen += ,@('BaseData\Suitabilities\Waterberging\Depth_Norm_*.tif', 'waterbergingsnormen', '/WriteBasedata/Generate_Run3')
        }
        $hydro  = Get-VariantKolom $Cfg 'Hydrologie_Levering'
        $opbr   = Get-VariantKolom $Cfg 'OpbrengstenSet_Wonen'
        foreach ($v in $Varianten) {
            if (-not $opbr.ContainsKey($v)) { throw "Variant $v staat niet in VariantK.dms (kolom name); bekende varianten: $($opbr.Keys -join ', ')" }
            if (Test-SectorActief 'Landbouw') {
                # Alleen de landbouwgeschiktheid leest de opbrengstderving (WriteVariantData, Impl/LeestOpbrengstderving).
                $eisen += ,@("BaseData\Landbouw\WWL_Opbrengstderving\$($hydro[$v])_*.tif", "opbrengstderving van levering $($hydro[$v]) (variant $v)", "/WriteVariantData/per_Variant/$v/Generate_Run2")
            }
            $eisen += ,@("VariantData\Vastgoed\Opbrengsten_perOP\$($opbr[$v])\*_????????.tif", "opbrengsten per pakket, set $($opbr[$v]) (variant $v)", "/WriteVariantData/per_Variant/$v/Generate_Run2")
            $eisen += ,@("BaseData\Grondgebruik\EvidentBenutKaart\Klasse_*.tif",         "evident-benut-kaart",                            "/WriteVariantData/per_Variant/$v/Generate_Run1")
        }
    }

    $mis = @()
    foreach ($e in $eisen) {
        $pad = Join-Path $LocalData $e[0]
        if (-not (Get-ChildItem $pad -ErrorAction SilentlyContinue | Select-Object -First 1)) { $mis += ,$e }
    }
    if ($mis.Count -gt 0) {
        Write-Regel "GESTOPT: ontkoppelde invoer ontbreekt in $LocalData. Maak hem eerst met GeoDmsRun op het genoemde item:"
        foreach ($m in $mis) { Write-Host ("   {0,-55} {1,-45} {2}" -f $m[0], $m[1], $m[2]) }
        throw "Invoer voor fase $Fase ontbreekt"
    }
    Write-Regel "controle  : ontkoppelde invoer voor fase $Fase aanwezig ($($eisen.Count) toetsen)"
}

function Test-StedelijkeKlassen {
    # ModelParameters/OntkoppelStedelijkeKlasses is een debugschakelaar zonder omgevingsvariabele: hij
    # staat in de configuratie en dit script zet hem niet. Op TRUE slaat elke niet-landbouwregel in
    # SectorAllocRegio zijn allocatie over en geeft hij zijn ingangsstand door, en leest de landbouw
    # de stand van datzelfde zichtjaar van schijf. Dat is de bedoelde route voor een landbouwronde
    # bovenop bestaande standtifs, maar in een volle reeks levert het stedelijke standen op die niet
    # zijn gealloceerd. Niets in het log zegt dat: de NoAlloc-tak is gratis en geeft geen foutregel.
    # Vandaar deze toets, die de schakelaar en de bedoeling van de aanroeper naast elkaar legt.
    $mp = Join-Path (Split-Path $Cfg -Parent) 'main\ModelParameters.dms'
    if (-not (Test-Path $mp)) { throw "ModelParameters.dms niet gevonden naast $Cfg" }
    $m = [regex]::Match((Get-Content $mp -Raw), 'OntkoppelStedelijkeKlasses\s*:=\s*(TRUE|FALSE)')
    if (-not $m.Success) { throw "OntkoppelStedelijkeKlasses niet gevonden in $mp" }
    $ontkoppeld = ($m.Groups[1].Value -eq 'TRUE')

    if ($ontkoppeld -and -not $AlleenLandbouw) {
        Write-Regel "GESTOPT: OntkoppelStedelijkeKlasses staat op TRUE, dus alleen Landbouw alloceert."
        Write-Regel "Zet hem op FALSE in $mp voor een volle reeks, of geef -AlleenLandbouw mee als dat de bedoeling is."
        throw 'OntkoppelStedelijkeKlasses staat op TRUE zonder -AlleenLandbouw'
    }
    if (-not $ontkoppeld -and $AlleenLandbouw) {
        Write-Regel "GESTOPT: -AlleenLandbouw gegeven, maar OntkoppelStedelijkeKlasses staat op FALSE."
        Write-Regel "Zo alloceert de reeks alsnog alle sectoren. Zet de schakelaar op TRUE in $mp."
        throw '-AlleenLandbouw zonder OntkoppelStedelijkeKlasses op TRUE'
    }
    $wat = if ($ontkoppeld) { 'alleen Landbouw, stedelijke stand uit de bestaande tifs' } else { 'alle sectoren uit SectorAllocRegio' }
    Write-Regel "controle  : OntkoppelStedelijkeKlasses is $($m.Groups[1].Value), dus $wat"
}

function Show-Schakelaars {
    # De schakelaars uit blok B van de toelichting, zoals ze nu in de configuratie staan. Geen toets,
    # alleen tonen: wie de run start ziet dan meteen waarmee hij rekent, en het staat in het scherm-
    # log van de aanroep.
    $mpDir = Join-Path (Split-Path $Cfg -Parent) 'main'
    $bron = @{
        'Model_FirstZichtjaar' = 'ModelParameters.dms'
        'Model_FinalYear'      = 'ModelParameters.dms'
        'ExotenActief'         = 'ModelParameters\Landbouw.dms'
    }
    foreach ($naam in @('Model_FirstZichtjaar','Model_FinalYear','ExotenActief')) {
        $tekst = Get-Content (Join-Path $mpDir $bron[$naam]) -Raw
        $m = [regex]::Match($tekst, "$naam\s*:=\s*=?\s*([^,;\r\n]+)")
        $w = if ($m.Success) { $m.Groups[1].Value.Trim() } else { '(niet gevonden)' }
        Write-Regel ("schakelaar: {0,-22} {1}   ({2})" -f $naam, $w, $bron[$naam])
    }
}

Write-Regel "build     : $(Split-Path (Split-Path $Exe -Parent) -Leaf)"
Write-Regel "config    : $Cfg"
Write-Regel "localdata : $LocalData"
Write-Regel "varianten : $($Varianten -join ', ')"
Write-Regel "rij       : $RijSoort, verwachte piek $RijPiekGB GB per stap, budget $RijBudgetGB GB, $(Format-RijRem), $(if ($RijMap) { $RijMap } else { $RijStandaardMap })"

Test-LocalData $Cfg $LocalData
Show-Schakelaars
Test-StedelijkeKlassen

if ($Zichtjaren.Count -eq 0) { $Zichtjaren = Get-Zichtjaren }
Write-Regel "zichtjaren: $($Zichtjaren -join ', ') (uit de configuratie)"
Write-Regel "stand ontkoppeld: TRUE, dus een proces per zichtjaar"

$totaal = [Diagnostics.Stopwatch]::StartNew()

function Test-ReeksNogNietBegonnen {
    # Verse basedata of variantdata halverwege een reeks zichtjaren laat de vroege en de late
    # zichtjaren met verschillende invoer rekenen. Het ontkoppelde
    # Verwervingskosten_Woningen_AdminDomain heeft geen fingerprint, dus daar waarschuwt niets voor.
    # Ververs die bestanden dus tussen twee complete reeksen door, nooit ertussenin.
    param([string]$Waarom)

    if ($script:Overgeslagen) { return }   # we zitten nog in de -StartBij-aanloop, deze stap draait toch niet

    $standen = @()
    foreach ($v in $Varianten) {
        $d = Join-Path $LocalData "Allocatie\${Scenario}_$v"
        if (Test-Path $d) {
            Get-ChildItem $d -Directory -Filter 'Stand*' -ErrorAction SilentlyContinue |
                ForEach-Object { $standen += "${Scenario}_$v/$($_.Name)" }
        }
    }

    if ($standen.Count -gt 0 -and -not $HerbouwBasedata) {
        Write-Regel "GESTOPT: $Waarom terwijl er al standen van deze reeks staan:"
        $standen | ForEach-Object { Write-Host "   $_" }
        Write-Regel "Hervat met -StartBij <stap>, of geef -HerbouwBasedata mee als je de reeks bewust opnieuw begint."
        throw "$Waarom geweigerd: er staan al standen van deze reeks"
    }
}

if (-not $SkipBasedata) {
    Test-ReeksNogNietBegonnen 'basedata opnieuw wegschrijven'
    # Eerst alles wat de allocatie leest: Run1 (pandtypering), Run2 (BBG, verwerving, BRT, IBIS,
    # groenfracties, en NBP en MNP wanneer iets ze leest) en Run3 (stand basisjaar, proxies, sloopkosten,
    # werken-geschiktheid, normen, kernels en de claims), in deze volgorde en elk in een eigen proces, zodat elke stap
    # de configuratie opnieuw laadt. GeoDMS bindt een te lezen bestand bij het laden, en Run2 en Run3
    # lezen de WP5-mmd van Run1, Run3 ook de tifs van Run2. In een proces met alle drie viel de stap op
    # een lege LocalData om op 'Unknown identifier AfleidingPandType/Results/WP5_rel', en met de mmd al
    # aanwezig in Run3 op een lege BBG-kaart, terwijl Run2 de tif had geschreven. Samen ongeveer tien
    # minuten op een lege LocalData. Run3 stond tot 11 september 2026 niet in dit script; de allocatie
    # viel dan na een uur om op 'Unknown identifier meergezins_VrijeSector_Proxy'.
    Invoke-Stap 'basedata-run1'        '/WriteBasedata/Generate_Run1'
    Invoke-Stap 'basedata-run2'        '/WriteBasedata/Generate_Run2'
    Invoke-Stap 'basedata-run3'        '/WriteBasedata/Generate_Run3'
    # Run4 (BGT-oppervlakken en -capaciteiten) is alleen voor de indicatoren, en alleen in een projectlijn
    # die de landgebruikskaart of het domein Water levert (ModelParameters/Indicatoren/Domein); in Standaard
    # en RuimteVoorWoningbouw is hij leeg. RunIndicatoren.ps1 weigert een export met die domeinen zonder deze
    # bestanden. Groen, water en bruin komen eerst, in een eigen stap met de drie kaarten na elkaar (#884).
    # Elke kaart heeft een fingerprint, dus een kaart die al klopt, wordt alleen gelezen, in deze stap en in Run4.
    if ($ZonderIndicatorBasedata) { Write-Regel "overslaan : basedata-bgt-oppervlak en basedata-indicatoren (-ZonderIndicatorBasedata)" }
    else {
        Invoke-Stap 'basedata-bgt-oppervlak' '/WriteBasedata/Generate_Run4_GroenOpp', '/WriteBasedata/Generate_Run4_WaterOpp', '/WriteBasedata/Generate_Run4_BruinOpp'
        Invoke-Stap 'basedata-indicatoren'   '/WriteBasedata/Generate_Run4_IndicatorenData'
    }
    Test-Dictionaries
} else {
    Test-Invoer 'basedata'
}

if (-not $SkipVariantData) {
    Test-ReeksNogNietBegonnen 'variantdata opnieuw wegschrijven'
    foreach ($v in $Varianten) {
        Invoke-Stap "variantdata-$v-run1" "/WriteVariantData/per_Variant/$v/Generate_Run1"
        Invoke-Stap "variantdata-$v-run2" "/WriteVariantData/per_Variant/$v/Generate_Run2"
    }
}

# Alles wat de allocatie leest hoort er nu te staan, hoe de fases hierboven ook zijn gelopen.
Test-Invoer 'allocatie'

foreach ($v in $Varianten) {
    # De basisjaarcontroles een keer per variant, voor de zichtjaren: ze veranderen niet met het
    # zichtjaar en horen bij dezelfde beoordeling als de diagnose per zichtjaar.
    if ($DiagnoseNaZichtjaar.Count -gt 0) {
        $env:DiagCasus = "${Scenario}_$v"
        Invoke-Stap "diagnose-$v-basisjaar" '/Diagnose/GenerateBasisjaar' -NietFataal
    }
    foreach ($y in $Zichtjaren) {
        Invoke-Stap "allocatie-$v-$y" "/Allocatie/${Scenario}_$v/Zichtjaren/$y/Impl/Generate"

        # Het diagnoseharnas achter de gekozen zichtjaren aan, zodat de uitkomst achteraf te
        # beoordelen is zonder opnieuw te rekenen. Wat er tijdens de run niet is weggeschreven
        # kun je naderhand niet meer nakijken; zie ObjectVision/RSopen#724.
        #
        # Kost ongeveer acht minuten per zichtjaar per variant. Draai hem daarom niet overal:
        # het eerste zichtjaar vangt een systematische fout na een uur in plaats van na zeven,
        # en het laatste is het zichtjaar dat wordt opgeleverd. Beoordelen doe je met
        # ToetsOplevering.ps1, die deze uitdraaien leest.
        if ($DiagnoseNaZichtjaar -contains $y) {
            $env:DiagCasus = "${Scenario}_$v"
            $env:DiagJaar  = "'$y'"
            Invoke-Stap "diagnose-$v-$y" '/Diagnose/GenerateAll' -NietFataal
        }
    }
}

# Een -StartBij die geen enkele stap tegenkwam heeft alles overgeslagen; zonder deze regel eindigt dat
# als een geslaagde reeks.
if ($script:Overgeslagen) { throw "-StartBij $StartBij is geen stap van deze reeks; er is niets gedraaid" }

$totaal.Stop()
Write-Regel "ALLES KLAAR in $([math]::Round($totaal.Elapsed.TotalHours,2)) uur"
Write-Regel "volgende  : batch\RunIndicatoren.ps1 -Varianten $($Varianten -join ',') -IndicatorRegio Landschappen"
