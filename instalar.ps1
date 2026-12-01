# ==================================================================
#  KIT LABORATÓRIO - INSTALAÇÃO ONLINE (sem pendrive, sem login)
#
#  Em cada computador:
#    1. No navegador, abra o link do kit (baixa um ZIP).
#    2. Botão direito no ZIP > "Extrair tudo".
#    3. Dois cliques em INSTALAR.bat.
#  Os programas são baixados da internet na hora (winget).
# ==================================================================
$KitScript = $PSCommandPath   # caminho deste arquivo no disco
& {
$Usuario = 'khennedysantos'
$Repo    = 'kit-laboratorio'

$Raw       = "https://raw.githubusercontent.com/$Usuario/$Repo/main"
$Releases  = "https://github.com/$Usuario/$Repo/releases/latest/download"
$KitDir    = if ($KitScript) { Split-Path -Parent $KitScript } else { $null }

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference    = 'SilentlyContinue'   # deixa o download do PowerShell bem mais rápido
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# ------------------------------------------------------------------
#  Precisa rodar a partir do arquivo extraído (INSTALAR.bat).
#  O jeito antigo (Win+R com "irm ... | iex") é bloqueado pelo
#  Microsoft Defender, porque é o mesmo formato usado por vírus.
# ------------------------------------------------------------------
if (-not $KitScript) {
    Write-Host 'Este jeito de rodar o kit foi desativado.' -ForegroundColor Yellow
    Write-Host 'Baixe o ZIP do kit, extraia e dê dois cliques em INSTALAR.bat.' -ForegroundColor Yellow
    return
}

# Se não estiver como administrador, reabre pedindo permissão (UAC)
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$KitScript`""
    return
}

$LogDir  = 'C:\KIT_LOGS'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$LogFile = Join-Path $LogDir ("{0}_{1:yyyy-MM-dd_HH-mm}.log" -f $env:COMPUTERNAME, (Get-Date))
$Tmp     = Join-Path $env:TEMP 'kit_laboratorio'
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

function Log($msg, $color = 'Gray') {
    $line = "[{0:HH:mm:ss}] {1}" -f (Get-Date), $msg
    Write-Host $line -ForegroundColor $color
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

$INNO = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'

# ------------------------------------------------------------------
#  PROGRAMAS (IDs conferidos no repositório oficial do winget)
#  Override = substitui os parâmetros padrão do instalador
# ------------------------------------------------------------------
$Pacotes = [ordered]@{
    'BASE' = @(
        @{ Nome='Visual C++ Redistributable';              Id='Microsoft.VCRedist.2015+.x64' }
        @{ Nome='Microsoft 365 Apps (Word, Excel, PowerPoint)'; Id='Microsoft.OfficeDeploymentTool'; Esp='office' }
        @{ Nome='Adobe Acrobat Reader (64-bit)';           Id='Adobe.Acrobat.Reader.64-bit' }
        @{ Nome='7-Zip';                                   Id='7zip.7zip' }
    )
    'ACESSIBILIDADE' = @(
        @{ Nome='NVDA (leitor de tela)';                   Id='NVAccess.NVDA' }
        @{ Nome='Dosvox (NCE/UFRJ)';                       Id='NCEUFRJ.DosVox' }
        @{ Nome='JAWS 2026 (leitor de tela)';              Id='FreedomScientific.JAWS.2026' }
    )
    'TI' = @(
        @{ Nome='Java JDK 21 (Temurin)';                   Id='EclipseAdoptium.Temurin.21.JDK' }
        @{ Nome='Visual Studio Code';                      Id='Microsoft.VisualStudioCode' }
        @{ Nome='Apache NetBeans';                         Id='Apache.NetBeans'; Minutos=15 }
        @{ Nome='Eclipse IDE for Java';                    Id='EclipseFoundation.Eclipse.Java' }
        @{ Nome='IntelliJ IDEA';                           Id='JetBrains.IntelliJIDEA' }
        @{ Nome='MySQL Workbench';                         Id='Oracle.MySQLWorkbench' }
        @{ Nome='SQL Server Management Studio 22';         Id='Microsoft.SQLServerManagementStudio.22' }
        @{ Nome='PostgreSQL 17 (senha: postgres)';         Id='PostgreSQL.PostgreSQL.17'; Override='--mode unattended --unattendedmodeui none --superpassword postgres' }
        @{ Nome='pgAdmin 4';                               Id='PostgreSQL.pgAdmin' }
        @{ Nome='Git';                                     Id='Git.Git' }
        @{ Nome='StarUML';                                 Id='MKLabs.StarUML' }
        @{ Nome='Power BI Desktop';                        Id='Microsoft.PowerBI' }
        @{ Nome='Oracle VirtualBox';                       Id='Oracle.VirtualBox' }
    )
    'ENGENHARIA_DESIGN' = @(
        @{ Nome='Autodesk Access (AutoCAD/Revit)';         Id='Autodesk.AutodeskAccess'; Minutos=10 }
        @{ Nome='Adobe Creative Cloud';                    Id='Adobe.CreativeCloud';     Minutos=10 }
    )
}

# ------------------------------------------------------------------
function Status-DoCodigo($code) {
    if ("$code" -eq 'TIMEOUT')   { return 'TEMPO ESGOTADO' }
    if ($code -in 0, 3010, 1641) { return 'OK' }
    if ($code -in 1638, -1978335189, -1978335135) { return 'JA' }
    return "ERRO ($code)"
}

# Roda um programa com tempo limite. Se travar, encerra ele (e os
# processos filhos) e devolve 'TIMEOUT' para o script seguir em frente.
function Rodar($arquivo, $argumentos, $minutos = 30, $saida = $null) {
    $sp = @{ FilePath = $arquivo; PassThru = $true }
    if ($argumentos) { $sp.ArgumentList = $argumentos }
    if ($saida)      { $sp.RedirectStandardOutput = $saida; $sp.NoNewWindow = $true }
    $r = Start-Process @sp
    $null = $r.Handle                       # garante que o código de saída fique disponível
    $inicio = Get-Date
    $mostrou = $false
    while (-not $r.WaitForExit(60 * 1000)) {   # confere a cada 1 minuto
        $passou = [int]((Get-Date) - $inicio).TotalMinutes
        Write-Host ("`r   ... ainda instalando: {0} min (limite {1} min)   " -f $passou, $minutos) -NoNewline -ForegroundColor DarkGray
        $mostrou = $true
        if ($passou -ge $minutos) {
            Write-Host ''
            taskkill /T /F /PID $r.Id 2>&1 | Out-Null
            return 'TIMEOUT'
        }
    }
    if ($mostrou) { Write-Host '' }
    return $r.ExitCode
}

function Achar-Winget {
    # O winget fica em %LOCALAPPDATA%\Microsoft\WindowsApps; garante que essa pasta está no PATH
    $alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
    if ($env:Path -notlike "*$alias*") { $env:Path += ";$alias" }
    for ($i = 0; $i -lt 10; $i++) {
        if (Get-Command winget -ErrorAction SilentlyContinue) { return $true }
        Start-Sleep -Seconds 3
    }
    return $false
}

function Garantir-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) { return $true }

    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 17763) {
        Log "Este Windows é antigo demais para o winget (build $build; o mínimo é Windows 10 versão 1809)." Red
        Log 'Rode o Windows Update até o fim, reinicie e rode o kit de novo.' Red
        return $false
    }

    # 1) O App Installer pode já existir no Windows, só não ativado para este usuário
    Log 'winget não encontrado. Tentando ativar o App Installer do Windows...' Yellow
    try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop } catch {}
    if (Achar-Winget) { Log 'winget ativado.' Green; return $true }

    # 2) Instala a partir do site oficial da Microsoft (GitHub), junto com as dependências
    Log 'Baixando o winget do site oficial da Microsoft (~300 MB, alguns minutos)...' Yellow
    $base    = 'https://github.com/microsoft/winget-cli/releases/latest/download'
    $bundle  = Join-Path $Tmp 'AppInstaller.msixbundle'
    $depsZip = Join-Path $Tmp 'winget_deps.zip'
    $depsDir = Join-Path $Tmp 'winget_deps'
    try {
        Invoke-WebRequest "$base/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle" -OutFile $bundle -UseBasicParsing
        Invoke-WebRequest "$base/DesktopAppInstaller_Dependencies.zip" -OutFile $depsZip -UseBasicParsing
        Expand-Archive -Path $depsZip -DestinationPath $depsDir -Force
        $arch = if ([Environment]::Is64BitOperatingSystem) { 'x64' } else { 'x86' }
        foreach ($d in (Get-ChildItem (Join-Path $depsDir $arch) -Filter *.appx | Sort-Object Name)) {
            # Erro aqui costuma ser "já existe versão mais nova", o que não é problema
            try   { Add-AppxPackage -Path $d.FullName -ErrorAction Stop; Log "   dependência instalada: $($d.Name)" DarkGray }
            catch { Log "   dependência $($d.Name): $($_.Exception.Message)" DarkGray }
        }
        Add-AppxPackage -Path $bundle -ErrorAction Stop
    } catch { Log "Falha ao instalar o winget: $($_.Exception.Message)" Red }
    if (Achar-Winget) { Log 'winget instalado.' Green; return $true }

    Log 'Não foi possível instalar o winget neste computador.' Red
    Log 'Rode o Windows Update até o fim, reinicie e rode o kit de novo.' Red
    return $false
}

function Winget-Rodar($lista, $minutos) {
    $wg  = (Get-Command winget).Source
    $arg = ($lista | ForEach-Object { if ("$_" -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $out = Join-Path $Tmp 'winget_saida.txt'
    $code = Rodar $wg $arg $minutos $out
    if (Test-Path $out) { Get-Content $out | Add-Content $LogFile -Encoding UTF8 }
    return $code
}

function Winget-Install($id, $override, $minutos = 30) {
    $base = @('install', '--id', $id, '-e', '--silent', '--disable-interactivity',
              '--accept-package-agreements', '--accept-source-agreements')
    if ($override) { $base += @('--override', $override) }
    $code = Winget-Rodar ($base + @('--scope', 'machine')) $minutos
    if ("$code" -eq '-1978335216') {   # não há instalador "machine": tenta sem o scope
        $code = Winget-Rodar $base $minutos
    }
    if ("$code" -eq 'TIMEOUT') {
        # O instalador travou: confere se o programa ficou instalado mesmo assim
        & winget list --id $id -e --accept-source-agreements 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { Log '   (instalador travou no final, mas o programa foi instalado)' DarkYellow; return 0 }
    }
    return $code
}

# ------------------------------------------------------------------
#  Verifica se um programa já está instalado (para não reinstalar)
# ------------------------------------------------------------------
function Ja-Instalado($id) {
    $out  = Join-Path $Tmp 'winget_list.txt'
    $code = Rodar (Get-Command winget).Source "list --id $id -e --accept-source-agreements --disable-interactivity" 3 $out
    return ("$code" -eq '0')
}

function Office-Instalado {
    # Só considera o Microsoft 365 Apps institucional. Um Office de
    # fábrica/teste (Home, Personal...) não conta: o kit instala por cima.
    $c = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
    return [bool]($c -and $c.ProductReleaseIds -match 'O365ProPlusRetail')
}

function Programa-Instalado($nome) {
    # Procura pelo nome na lista "Aplicativos instalados" do Windows
    $chaves = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    return [bool](Get-ItemProperty $chaves -ErrorAction SilentlyContinue |
                  Where-Object { $_.DisplayName -like "*$nome*" })
}

function Instalar-Office {
    $code = Winget-Install 'Microsoft.OfficeDeploymentTool' $null
    $setup = Join-Path $env:ProgramW6432 'OfficeDeploymentTool\setup.exe'
    if (-not (Test-Path $setup)) { return "ERRO (ODT $code)" }
    $cfg = Join-Path $Tmp 'office.xml'
@"
<Configuration>
  <Add OfficeClientEdition="64" Channel="Current">
    <Product ID="O365ProPlusRetail">
      <Language ID="pt-br" />
      <ExcludeApp ID="Access" />
      <ExcludeApp ID="Groove" />
      <ExcludeApp ID="Lync" />
      <ExcludeApp ID="Outlook" />
      <ExcludeApp ID="Publisher" />
      <ExcludeApp ID="Teams" />
    </Product>
  </Add>
  <Property Name="SharedComputerLicensing" Value="1" />
  <Property Name="FORCEAPPSHUTDOWN" Value="TRUE" />
  <Updates Enabled="TRUE" />
  <Display Level="None" AcceptEULA="TRUE" />
</Configuration>
"@ | Set-Content -Path $cfg -Encoding UTF8
    Log '   Baixando e instalando o Office (10-30 min)...' White
    return (Status-DoCodigo (Rodar $setup "/configure `"$cfg`"" 90))
}

function Detectar-Tipo($f) {
    if ($f.Extension -eq '.msi') { return 'msi' }
    if ("$($f.VersionInfo.Comments) $($f.VersionInfo.FileDescription)" -match 'Inno Setup') { return 'inno' }
    try {
        $fs  = [IO.File]::OpenRead($f.FullName)
        $buf = New-Object byte[] ([Math]::Min(8MB, $fs.Length))
        [void]$fs.Read($buf, 0, $buf.Length); $fs.Close()
        $s = [Text.Encoding]::ASCII.GetString($buf)
        if ($s -match 'Inno Setup')                   { return 'inno' }
        if ($s -match 'Nullsoft')                     { return 'nullsoft' }
        if ($s -match '\.wixburn|WixBundle|WixStdBA') { return 'burn' }
        if ($s -match 'InstallShield')                { return 'installshield' }
    } catch {}
    return 'desconhecido'
}

function Instalar-Arquivo($f) {
    switch (Detectar-Tipo $f) {
        'msi'           { return Rodar 'msiexec.exe' "/i `"$($f.FullName)`" /qn /norestart ALLUSERS=1" }
        'inno'          { return Rodar $f.FullName "$INNO /ALLUSERS" }
        'nullsoft'      { return Rodar $f.FullName '/S' }
        'burn'          { return Rodar $f.FullName '/quiet /norestart' }
        'installshield' { return Rodar $f.FullName '/s /v"/qn /norestart"' }
        default {
            Log '   Instalador não reconhecido: abrindo a tela normal. Siga as telas.' Yellow
            return Rodar $f.FullName $null
        }
    }
}

function Aplicar-Wallpaper([bool]$Travar) {
    $destDir = 'C:\Windows\Web\Wallpaper\Anhanguera'
    $destino = Join-Path $destDir 'anhanguera.jpg'
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    $local = Join-Path $KitDir 'wallpaper\anhanguera.jpg'
    if (Test-Path $local) { Copy-Item $local $destino -Force }
    else {
        try { Invoke-WebRequest "$Raw/wallpaper/anhanguera.jpg" -OutFile $destino -UseBasicParsing }
        catch { Log "Não consegui baixar o wallpaper: $_" Red; return }
    }

    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name Wallpaper      -Value $destino
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '10'
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name TileWallpaper  -Value '0'
    Add-Type @'
using System.Runtime.InteropServices;
public class WP { [DllImport("user32.dll", CharSet=CharSet.Auto)]
  public static extern int SystemParametersInfo(int a, int b, string c, int d); }
'@ -ErrorAction SilentlyContinue
    [WP]::SystemParametersInfo(20, 0, $destino, 3) | Out-Null

    $hive = 'C:\Users\Default\NTUSER.DAT'
    if (Test-Path $hive) {
        reg load 'HKU\KitDefault' $hive | Out-Null
        reg add 'HKU\KitDefault\Control Panel\Desktop' /v Wallpaper      /t REG_SZ /d $destino /f | Out-Null
        reg add 'HKU\KitDefault\Control Panel\Desktop' /v WallpaperStyle /t REG_SZ /d 10 /f       | Out-Null
        [gc]::Collect(); Start-Sleep 1
        reg unload 'HKU\KitDefault' | Out-Null
    }
    if ($Travar) {
        $csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
        New-Item -Path $csp -Force | Out-Null
        Set-ItemProperty $csp -Name DesktopImagePath   -Value $destino
        Set-ItemProperty $csp -Name DesktopImageUrl    -Value $destino
        Set-ItemProperty $csp -Name DesktopImageStatus -Value 1 -Type DWord
        Log 'Wallpaper travado para todos os usuários.' Green
    }
    Log 'Wallpaper aplicado.' Green
}

# ------------------------------------------------------------------
#  MENU
# ------------------------------------------------------------------
Clear-Host
Write-Host '==============================================' -ForegroundColor DarkYellow
Write-Host '    KIT LABORATÓRIO - INSTALAÇÃO ONLINE       ' -ForegroundColor White
Write-Host '==============================================' -ForegroundColor DarkYellow
Write-Host ' 1 - Base e Provas (Office, Acrobat, 7-Zip)'
Write-Host ' 2 - Acessibilidade (NVDA, Dosvox, JAWS + MecDaisy)'
Write-Host ' 3 - Cursos de TI'
Write-Host ' 4 - Engenharia, Arquitetura e Design'
Write-Host ' 5 - TUDO'
Write-Host ' 6 - Apenas o wallpaper'
Write-Host ''
Write-Host ' Dá para combinar: ex. 1,2,3' -ForegroundColor DarkGray
$escolha = Read-Host ' Escolha'
$travar  = (Read-Host ' Travar o wallpaper para todos os usuários? (S/N)') -match '^[sS]'
$reinstalar = (Read-Host ' Reinstalar também o que JÁ estiver instalado? (S/N - normalmente N)') -match '^[sS]'

$grupos = @()
foreach ($e in ($escolha -split '[,; ]+' | Where-Object { $_ })) {
    switch ($e) {
        '1' { $grupos += 'BASE' }
        '2' { $grupos += 'ACESSIBILIDADE' }
        '3' { $grupos += 'TI' }
        '4' { $grupos += 'ENGENHARIA_DESIGN' }
        '5' { $grupos  = @('BASE','ACESSIBILIDADE','TI','ENGENHARIA_DESIGN') }
    }
}
if ($grupos.Count -gt 0 -and $grupos -notcontains 'BASE') { $grupos = @('BASE') + $grupos }
$grupos = @($grupos | Select-Object -Unique)

Log "Máquina: $env:COMPUTERNAME | Grupos: $($grupos -join ', ')" White
Aplicar-Wallpaper $travar

$resumo = @()
if ($grupos.Count -gt 0) {
    if (-not (Garantir-Winget)) { return }
    winget source update 2>&1 | Out-Null

    foreach ($g in $grupos) {
        Log "===== $g =====" Yellow
        foreach ($p in $Pacotes[$g]) {
            Log ">> $($p.Nome)" Cyan
            $jaTem = if ($p.Esp -eq 'office') { Office-Instalado } else { Ja-Instalado $p.Id }
            if ($jaTem -and -not $reinstalar) { $st = 'JA' ; Log '   Já instalado, pulando.' DarkGreen }
            elseif ($p.Esp -eq 'office') { $st = Instalar-Office }
            else {
                $min = if ($p.Minutos) { $p.Minutos } else { 30 }
                $st  = Status-DoCodigo (Winget-Install $p.Id $p.Override $min)
            }
            $cor = if ($st -in 'OK','JA') { 'Green' } else { 'Red' }
            Log "   -> $st" $cor
            $resumo += [pscustomobject]@{ Grupo = $g; Programa = $p.Nome; Status = $st }
        }
    }

    # --------------------------------------------------------------
    #  EXTRAS (MecDaisy...): arquivos publicados no Release
    #  do repositório e listados no manuais.txt
    # --------------------------------------------------------------
    if ($grupos -contains 'ACESSIBILIDADE') {
        $manLocal = Join-Path $KitDir 'manuais.txt'
        if (Test-Path $manLocal) { $lista = Get-Content $manLocal -Encoding UTF8 }
        else {
            try   { $lista = (Invoke-WebRequest "$Raw/manuais.txt" -UseBasicParsing).Content -split "`r?`n" }
            catch { $lista = @() }
        }
        $lista = $lista | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }
        if ($lista) { Log '===== EXTRAS =====' Yellow }
        foreach ($nome in $lista) {
            Log ">> $nome" Cyan
            $base = [IO.Path]::GetFileNameWithoutExtension($nome)
            if ((Programa-Instalado $base) -and -not $reinstalar) {
                Log '   Já instalado, pulando.' DarkGreen
                $resumo += [pscustomobject]@{ Grupo = 'EXTRAS'; Programa = $nome; Status = 'JA' }
                continue
            }
            $f = Join-Path $Tmp $nome
            try {
                Invoke-WebRequest "$Releases/$nome" -OutFile $f -UseBasicParsing
                $st = Status-DoCodigo (Instalar-Arquivo (Get-Item $f))
            } catch { $st = 'ERRO (download)' }
            $cor = if ($st -in 'OK','JA') { 'Green' } else { 'Red' }
            Log "   -> $st" $cor
            $resumo += [pscustomobject]@{ Grupo = 'EXTRAS'; Programa = $nome; Status = $st }
        }
    }
}

Write-Host ''
Log '================ RESUMO ================' Yellow
$resumo | Format-Table -AutoSize | Out-String | ForEach-Object { Write-Host $_; Add-Content $LogFile $_ }
$erros = @($resumo | Where-Object { $_.Status -notin 'OK','JA' }).Count
if ($erros) { Log "$erros item(ns) com problema. Log: $LogFile" Red }
else        { Log "Concluído. Log: $LogFile" Green }
if ($grupos -contains 'ENGENHARIA_DESIGN') {
    Log 'AutoCAD/Revit e Photoshop/Illustrator: entre no Autodesk Access / Creative Cloud com a licença da instituição.' Magenta
}
Log 'Recomendado reiniciar o computador.' White
Remove-Item $Tmp -Recurse -Force -ErrorAction SilentlyContinue
}
