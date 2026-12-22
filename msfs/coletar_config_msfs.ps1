# Coleta configs do MSFS 2020/2024 (Steam) + lista de controles USB.
# Uso: clique direito > "Executar com PowerShell". Gera MSFS_diagnostico.zip na Area de Trabalho.
$ErrorActionPreference = 'SilentlyContinue'
$out = Join-Path $env:TEMP 'MSFS_diag'
Remove-Item $out -Recurse -Force
New-Item $out -ItemType Directory | Out-Null

$roots = @{
  'MSFS2020' = "$env:APPDATA\Microsoft Flight Simulator"
  'MSFS2024' = "$env:APPDATA\Microsoft Flight Simulator 2024"
}
foreach ($k in $roots.Keys) {
  $r = $roots[$k]
  if (-not (Test-Path $r)) { "NAO ENCONTRADO: $r" | Out-File "$out\$k-nao-encontrado.txt"; continue }
  Get-ChildItem $r -Recurse -File | Where-Object {
    $_.Length -lt 5MB -and (
      $_.Name -in 'UserCfg.opt','Config.xml','GraphicsSettings.xml' -or
      ($_.Extension -eq '.xml' -and $_.FullName -match 'Input|Controls|Profile') -or
      $_.FullName -match 'InputProfiles'
    )
  } | ForEach-Object {
    $rel = $_.FullName.Substring($r.Length).TrimStart('\') -replace '[\\:]','__'
    Copy-Item $_.FullName "$out\$k`__$rel"
  }
  Get-ChildItem $r -Recurse | Select-Object FullName,Length,LastWriteTime | Export-Csv "$out\$k-lista-arquivos.csv" -NoTypeInformation
}

# Controles USB detectados
Get-PnpDevice -Class HIDClass,USB -PresentOnly | Select-Object Status,FriendlyName,InstanceId |
  Export-Csv "$out\dispositivos_usb_hid.csv" -NoTypeInformation
Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceName -match 'Thrustmaster|TCA|CH |Flight|Quadrant|Joystick' } |
  Select-Object DeviceName,DriverVersion,DriverDate | Export-Csv "$out\drivers_controles.csv" -NoTypeInformation

# Steam: confirma instalacao
Get-ChildItem "${env:ProgramFiles(x86)}\Steam\steamapps\common" -Directory |
  Where-Object Name -match 'Flight' | Select-Object Name,FullName | Export-Csv "$out\steam_instalacao.csv" -NoTypeInformation

$zip = "$([Environment]::GetFolderPath('Desktop'))\MSFS_diagnostico.zip"
Remove-Item $zip -Force
Compress-Archive "$out\*" $zip
Write-Host "Pronto: $zip  (envie este arquivo na conversa)"
Read-Host 'Enter para fechar'
