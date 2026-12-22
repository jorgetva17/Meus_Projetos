<#
  Diagnostico-Sim.ps1  -  SOMENTE LEITURA (nao altera nada no PC)
  Coleta periféricos, drivers, softwares e instalações de MSFS 2020, MSFS 2024 e X-Plane 11.
  Uso: botão direito > "Executar com PowerShell"  (ou: powershell -ExecutionPolicy Bypass -File .\Diagnostico-Sim.ps1)
  Saída: Diagnostico_Sim_<data>.txt na Área de Trabalho. Envie esse arquivo de volta.
  Nenhum dado é enviado pela rede por este script.
#>

$ErrorActionPreference = 'SilentlyContinue'
$desktop = [Environment]::GetFolderPath('Desktop')
$arq = Join-Path $desktop ("Diagnostico_Sim_{0}.txt" -f (Get-Date -Format 'yyyyMMdd_HHmm'))
$script:buf = New-Object System.Collections.Generic.List[string]

function Add-Line($t) { $script:buf.Add([string]$t) }
function Secao($t)    { Add-Line ''; Add-Line ('=' * 70); Add-Line "== $t"; Add-Line ('=' * 70) }
function Tabela($obj) { if ($obj) { ($obj | Format-Table -AutoSize -Wrap | Out-String -Width 220).TrimEnd() -split "`r?`n" | ForEach-Object { Add-Line $_ } } else { Add-Line '(nenhum resultado)' } }

Write-Host 'Coletando dados (1-3 min)...' -ForegroundColor Cyan

# ---------------------------------------------------------------- 1. SISTEMA
Secao '1. SISTEMA'
$os = Get-CimInstance Win32_OperatingSystem
Add-Line "Windows: $($os.Caption) build $($os.BuildNumber) | Instalado: $($os.InstallDate)"
Add-Line "Ultimo boot: $($os.LastBootUpTime)"
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
Add-Line "CPU: $($cpu.Name) | Nucleos: $($cpu.NumberOfCores) | Threads: $($cpu.NumberOfLogicalProcessors)"
Add-Line ("RAM: {0:N1} GB" -f ($os.TotalVisibleMemorySize / 1MB))
Add-Line 'GPU(s):'
Tabela (Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, DriverDate, @{n='VRAM_GB';e={[math]::Round($_.AdapterRAM/1GB,1)}}, Status)
Add-Line 'Discos:'
Tabela (Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Select-Object DeviceID, VolumeName, @{n='Total_GB';e={[math]::Round($_.Size/1GB)}}, @{n='Livre_GB';e={[math]::Round($_.FreeSpace/1GB)}})
Add-Line 'Tipo de disco (SSD/HDD):'
Tabela (Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, @{n='GB';e={[math]::Round($_.Size/1GB)}})
Add-Line ('Plano de energia: ' + ((powercfg /getactivescheme) -join ' '))
$hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers').HwSchMode
Add-Line "HAGS (HwSchMode; 2=ligado, 1=desligado): $hags"
$gm = (Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar').AutoGameModeEnabled
Add-Line "Modo de Jogo (AutoGameModeEnabled): $gm"
$pend = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
Add-Line "Reinicio pendente do Windows: $pend"

# ---------------------------------------------------------------- 2. PERIFÉRICOS
Secao '2. DISPOSITIVOS USB / HID PRESENTES'
$vendors = @{
 '044F'='Thrustmaster'; '046D'='Logitech'; '06A3'='Saitek/Logitech'; '294B'='Honeycomb'; '231D'='VKB'; '3344'='Virpil';
 '4098'='WinWing'; '346E'='Moza'; '068E'='CH Products'; '045E'='Microsoft'; '0FD9'='Elgato'; '16D0'='MCS/Simucube'; '03EB'='Atmel/Arduino-like';
 '2341'='Arduino'; '1B4F'='SparkFun/Leonardo'; '0738'='Mad Catz/Saitek'; '1DD2'='Leo Bodnar'; '0EB7'='Fanatec'; '04D8'='Microchip (DIY)';
 '1209'='Generic/Open'; '0483'='STMicro (DIY)'; '1038'='SteelSeries'; '0BB4'='HTC'; '2833'='Oculus/Meta'; '28DE'='Valve'; '04B8'='Epson'; '1532'='Razer'
}
$pnp = Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^(USB|HID)\\' }
$lista = $pnp | ForEach-Object {
  $vid = if ($_.InstanceId -match 'VID_([0-9A-F]{4})') { $Matches[1] } else { '' }
  $pid = if ($_.InstanceId -match 'PID_([0-9A-F]{4})') { $Matches[1] } else { '' }
  [pscustomobject]@{ Nome=$_.FriendlyName; Classe=$_.Class; Status=$_.Status; Erro=$_.ConfigManagerErrorCode; VID=$vid; PID=$pid; Fabricante=$vendors[$vid] }
} | Where-Object { $_.VID } | Sort-Object Fabricante, Nome -Unique
Tabela $lista

Secao '2.1 DISPOSITIVOS COM PROBLEMA (qualquer classe)'
Tabela (Get-PnpDevice | Where-Object { $_.Status -in 'Error','Degraded','Unknown' -and $_.Present } | Select-Object Class, FriendlyName, Status, InstanceId)
Add-Line ''
Add-Line 'Dispositivos "fantasma" (não presentes) de controle de jogo / USB - possível sujeira de drivers:'
$gh = Get-PnpDevice -Class HIDClass, USB | Where-Object { -not $_.Present -and $_.InstanceId -match 'VID_' }
Add-Line ("Total de entradas fantasma: " + @($gh).Count)

Secao '2.2 CONTROLES DE JOGO RECONHECIDOS PELO WINDOWS (joy.cpl)'
Tabela (Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match 'game controller|joystick|HOTAS|throttle|rudder|yoke|pedal' } | Select-Object Name, Status, PNPClass)
$oem = 'HKCU:\System\CurrentControlSet\Control\MediaProperties\PrivateProperties\Joystick\OEM'
Add-Line 'Nomes OEM registrados (calibração):'
Tabela (Get-ChildItem $oem | ForEach-Object { [pscustomobject]@{ Chave=$_.PSChildName; Nome=(Get-ItemProperty $_.PSPath).OEMName } })

Secao '2.3 DRIVERS DOS PERIFÉRICOS (assinados)'
$drv = Get-CimInstance Win32_PnPSignedDriver | Where-Object {
  $_.DeviceID -match 'VID_(044F|046D|06A3|294B|231D|3344|4098|346E|068E|0FD9|1DD2|0EB7|0738|2341|1B4F)' -or
  $_.DeviceName -match 'Thrustmaster|Logitech|Saitek|Honeycomb|VKB|Virpil|WinWing|Moza|Elgato|vJoy|HidHide|Oculus|SteamVR|TrackIR|NaturalPoint'
} | Select-Object DeviceName, Manufacturer, DriverVersion, @{n='Data';e={$_.DriverDate}}, IsSigned
Tabela $drv

Secao '2.4 ENERGIA USB (causa comum de desconexão de periféricos)'
Add-Line 'USB selective suspend (plano ativo):'
(powercfg /query SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226) | ForEach-Object { Add-Line $_ }
Add-Line ''
Add-Line 'Hubs/controladores USB com "permitir desligar para economizar energia" (MSPower_DeviceEnable):'
$pw = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable | Where-Object { $_.Enable -eq $true -and $_.InstanceName -match '^USB' }
Add-Line ("Dispositivos USB com economia ligada: " + @($pw).Count)
$pw | Select-Object -First 25 | ForEach-Object { Add-Line ("  " + $_.InstanceName) }

# ---------------------------------------------------------------- 3. SOFTWARES
Secao '3. SOFTWARES RELACIONADOS (instalados)'
$regs = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
$apps = Get-ItemProperty $regs | Where-Object { $_.DisplayName } | Select-Object DisplayName, DisplayVersion, Publisher, InstallDate | Sort-Object DisplayName -Unique
$kw = 'Thrustmaster|TARGET|Logitech|Saitek|G HUB|Honeycomb|VKB|Virpil|WinWing|SimApp|Moza|Fanatec|FSUIPC|SPAD|Axis and Ohs|MobiFlight|Stream ?Deck|Elgato|TrackIR|NaturalPoint|opentrack|Oculus|Meta|SteamVR|Steam$|OpenXR|VirtualDesktop|vJoy|Joystick Gremlin|HidHide|X-Plane|Flight Simulator|Microsoft Flight|Navigraph|Little Navmap|LittleNavmap|FlyByWire|PMDG|Fenix|iniBuilds|Pilot2ATC|Volanta|SimBrief|vPilot|xPilot|AIRAC|Arduino|AutoHotkey|VoiceAttack|DirectX|NVIDIA|AMD|Radeon|Visual C\+\+ 20'
Tabela ($apps | Where-Object { $_.DisplayName -match $kw })
Add-Line ''
Add-Line ("Total de programas instalados: " + @($apps).Count + "  (lista completa abaixo)")
Tabela ($apps | Select-Object DisplayName, DisplayVersion)

# ---------------------------------------------------------------- 4. MSFS
function Analisar-MSFS($rotulo, $candidatos) {
  Secao $rotulo
  $cfg = $candidatos | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $cfg) { Add-Line 'UserCfg.opt NAO encontrado - simulador provavelmente nao instalado/nunca aberto.'; return }
  Add-Line "UserCfg.opt: $cfg"
  Add-Line ("Ultima modificacao: " + (Get-Item $cfg).LastWriteTime)
  $linha = Select-String -Path $cfg -Pattern '^\s*InstalledPackagesPath' | Select-Object -First 1
  $pkg = if ($linha) { ($linha.Line -replace '^\s*InstalledPackagesPath\s*','').Trim().Trim('"') } else { $null }
  Add-Line "InstalledPackagesPath: $pkg"
  if (-not $pkg -or -not (Test-Path $pkg)) { Add-Line 'ATENCAO: pasta de pacotes inexistente/inacessivel.'; return }
  $d = Get-PSDrive -Name $pkg.Substring(0,1) -ErrorAction SilentlyContinue
  if ($d) { Add-Line ("Espaco livre no drive {0}: {1:N0} GB" -f $d.Name, ($d.Free/1GB)) }
  $com = Join-Path $pkg 'Community'
  if (Test-Path $com) {
    $itens = Get-ChildItem $com -Force
    Add-Line "Community: $($itens.Count) itens"
    $res = $itens | ForEach-Object {
      $mf = Join-Path $_.FullName 'manifest.json'
      $j = $null; if (Test-Path $mf) { $j = Get-Content $mf -Raw | ConvertFrom-Json }
      [pscustomobject]@{ Pasta=$_.Name; Tipo=$(if($_.PSIsContainer){'Pasta'}else{'ARQUIVO SOLTO'}); Manifest=[bool]$j; Titulo=$j.title; Versao=$j.package_version; Criador=$j.creator; MinGame=$j.minimum_game_version; Atualizado=$_.LastWriteTime.ToString('yyyy-MM-dd') }
    }
    Tabela ($res | Sort-Object Pasta)
    Add-Line ''
    Add-Line 'Alertas Community:'
    $res | Where-Object { -not $_.Manifest -and $_.Tipo -eq 'Pasta' } | ForEach-Object { Add-Line "  - SEM manifest.json (pacote quebrado ou subpasta aninhada): $($_.Pasta)" }
    $res | Where-Object { $_.Tipo -eq 'ARQUIVO SOLTO' } | ForEach-Object { Add-Line "  - Arquivo solto: $($_.Pasta)" }
    $res | Where-Object { $_.Titulo } | Group-Object Titulo | Where-Object Count -gt 1 | ForEach-Object { Add-Line "  - TITULO DUPLICADO: $($_.Name) ($($_.Count)x)" }
    $res | Where-Object { $_.Pasta -match '\.zip|\.rar|\.7z|copy|copia|backup|old|_bak' } | ForEach-Object { Add-Line "  - Nome suspeito (copia/backup): $($_.Pasta)" }
  } else { Add-Line 'Pasta Community nao encontrada.' }
  $of = Join-Path $pkg 'Official'
  if (Test-Path $of) { Add-Line ("Official: " + @(Get-ChildItem $of -Directory).Count + " subpastas") }
}

$roam  = $env:APPDATA; $loc = $env:LOCALAPPDATA
Analisar-MSFS '4. MSFS 2020' @(
  "$loc\Packages\Microsoft.FlightSimulator_8wekyb3d8bbwe\LocalCache\UserCfg.opt",
  "$roam\Microsoft Flight Simulator\UserCfg.opt")
Analisar-MSFS '5. MSFS 2024' @(
  "$loc\Packages\Microsoft.Limitless_8wekyb3d8bbwe\LocalCache\UserCfg.opt",
  "$roam\Microsoft Flight Simulator 2024\UserCfg.opt")

Secao '5.1 PERFIS DE CONTROLE MSFS (arquivos de input encontrados)'
foreach ($base in "$loc\Packages\Microsoft.FlightSimulator_8wekyb3d8bbwe\LocalState","$loc\Packages\Microsoft.Limitless_8wekyb3d8bbwe\LocalState","$roam\Microsoft Flight Simulator","$roam\Microsoft Flight Simulator 2024") {
  if (Test-Path $base) {
    Add-Line $base
    Tabela (Get-ChildItem $base -Recurse -Include 'inputprofile*','*InputProfile*','*.ini' -File | Select-Object -First 40 FullName, Length, LastWriteTime)
  }
}

# ---------------------------------------------------------------- 6. X-PLANE 11
Secao '6. X-PLANE 11'
$xpRoots = @()
$inst = "$loc\x-plane_install_11.txt"
if (Test-Path $inst) { $xpRoots += Get-Content $inst | Where-Object { $_ -and (Test-Path $_) } }
foreach ($c in 'C:\X-Plane 11','D:\X-Plane 11','E:\X-Plane 11','C:\Games\X-Plane 11','D:\Games\X-Plane 11',"${env:ProgramFiles(x86)}\Steam\steamapps\common\X-Plane 11",'D:\SteamLibrary\steamapps\common\X-Plane 11','E:\SteamLibrary\steamapps\common\X-Plane 11') { if (Test-Path $c) { $xpRoots += $c } }
$xpRoots = $xpRoots | Select-Object -Unique
if (-not $xpRoots) { Add-Line 'X-Plane 11 NAO encontrado nos locais padrao nem em x-plane_install_11.txt.' }
foreach ($xp in $xpRoots) {
  Add-Line "Instalacao: $xp"
  $exe = Join-Path $xp 'X-Plane.exe'
  if (Test-Path $exe) { Add-Line ("  X-Plane.exe versao: " + (Get-Item $exe).VersionInfo.FileVersion) } else { Add-Line '  ATENCAO: X-Plane.exe ausente.' }
  $v = Get-Content (Join-Path $xp 'Resources\default data\version.txt') -ErrorAction SilentlyContinue
  if ($v) { Add-Line "  version.txt: $($v -join ' | ')" }
  $d = Get-PSDrive -Name $xp.Substring(0,1) -ErrorAction SilentlyContinue
  if ($d) { Add-Line ("  Espaco livre no drive {0}: {1:N0} GB" -f $d.Name, ($d.Free/1GB)) }
  Add-Line '  Plugins globais (Resources\plugins):'
  Tabela (Get-ChildItem (Join-Path $xp 'Resources\plugins') -Directory | ForEach-Object { [pscustomobject]@{ Plugin=$_.Name; Win64=(Test-Path "$($_.FullName)\64\win.xpl") -or (Test-Path "$($_.FullName)\win_x64\*.xpl") -or [bool](Get-ChildItem $_.FullName -Filter *.xpl -Recurse | Select-Object -First 1) } })
  Add-Line '  Scenery_packs.ini - pacotes com caminho inexistente:'
  $sp = Join-Path $xp 'Custom Scenery\scenery_packs.ini'
  if (Test-Path $sp) {
    $lin = Get-Content $sp | Where-Object { $_ -match '^SCENERY_PACK ' }
    Add-Line "    Total de pacotes: $($lin.Count)"
    $lin | ForEach-Object { $p = $_ -replace '^SCENERY_PACK\s+',''; $full = if ($p -match '^[A-Za-z]:') { $p } else { Join-Path $xp $p }; if (-not (Test-Path $full)) { Add-Line "    FALTANDO: $p" } }
  } else { Add-Line '    scenery_packs.ini nao existe (X-Plane recria ao abrir).' }
  Add-Line '  Perfis de controle (Output\preferences):'
  Tabela (Get-ChildItem (Join-Path $xp 'Output\preferences') -Filter '*.prf' | Select-Object Name, Length, LastWriteTime)
  Add-Line '  Aeronaves (Aircraft) - pastas de 1o nivel:'
  Tabela (Get-ChildItem (Join-Path $xp 'Aircraft') -Directory | Select-Object Name, LastWriteTime)
  $log = Join-Path $xp 'Log.txt'
  if (Test-Path $log) {
    Add-Line "  Log.txt (modificado em $((Get-Item $log).LastWriteTime)) - linhas de interesse:"
    Select-String -Path $log -Pattern 'joystick|joy |HID|device|plugin|error|failed|cannot|missing|driver|OpenGL|Vulkan|renderer' |
      Where-Object { $_.Line -notmatch 'Loaded: ' } | Select-Object -First 80 | ForEach-Object { Add-Line ("    " + $_.Line.Trim()) }
  }
}

# ---------------------------------------------------------------- 7. EVENTOS
Secao '7. ERROS RECENTES (7 dias): USB, drivers, GPU, simuladores'
$ini = (Get-Date).AddDays(-7)
$ev = Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2,3; StartTime=$ini} -MaxEvents 400 |
  Where-Object { $_.ProviderName -match 'Kernel-PnP|USB|usbhub|HidUsb|nvlddmkm|amdkmdag|Display|Kernel-Power|disk|Ntfs|volmgr|WHEA' } |
  Select-Object -First 40 TimeCreated, ProviderName, Id, @{n='Msg';e={($_.Message -split "`n")[0]}}
Tabela $ev
Add-Line ''
Add-Line 'Falhas de aplicativo (simuladores e utilitarios):'
$ap = Get-WinEvent -FilterHashtable @{LogName='Application'; Id=1000,1002; StartTime=$ini} -MaxEvents 300 |
  Where-Object { $_.Message -match 'FlightSimulator|X-Plane|FSUIPC|SPAD|Thrustmaster|Logitech|Honeycomb|WinWing|VKB|Virpil|MobiFlight|StreamDeck|TrackIR|opentrack' } |
  Select-Object -First 25 TimeCreated, @{n='Msg';e={($_.Message -split "`n")[0..1] -join ' '}}
Tabela $ap

# ---------------------------------------------------------------- FIM
Secao 'FIM'
Add-Line "Gerado em: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | Computador: $env:COMPUTERNAME"
$script:buf | Out-File -FilePath $arq -Encoding UTF8
Write-Host "`nPronto! Relatorio salvo em:`n$arq" -ForegroundColor Green
Write-Host 'Envie esse arquivo de volta para analise.' -ForegroundColor Green
Read-Host 'Pressione Enter para fechar'
