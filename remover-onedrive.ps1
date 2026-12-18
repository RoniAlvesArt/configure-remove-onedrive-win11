<#
  remover-onedrive.ps1
  Remove o OneDrive do Windows 10/11, mantem as pastas de usuario fora do OneDrive
  e bloqueia a sincronizacao por politica. Idempotente: pode rodar varias vezes.
  Nunca apaga arquivos seus: conflitos vao para C:\Users\<usuario>\_revisar.
  Nunca toca em discos que nao sejam o do perfil (ex.: disco de dados).
  Log: remover-onedrive.log ao lado deste script.
#>
param([switch]$Admin)   # uso interno: segunda passada, ja elevada

$ErrorActionPreference = 'Continue'
$Here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$Log     = Join-Path $Here 'remover-onedrive.log'
$Profile = $env:USERPROFILE
$Review  = Join-Path $Profile '_revisar'
$PolKey  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive'
$Clsid   = 'HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
$Usf     = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'

function Say($m){ $l = "{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $m; Write-Host $l; Add-Content -Path $Log -Value $l }
function IsAdmin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators') }

# Pastas de usuario: nome no registro -> pasta padrao
$Folders = [ordered]@{
  'Desktop'='Desktop'; 'Personal'='Documents'; 'My Pictures'='Pictures'
  'My Music'='Music'; 'My Video'='Videos'
  '{374DE290-123F-4565-9164-39C4925E467B}'='Downloads'
}

Say "=== Inicio (admin=$(IsAdmin) segunda-passada=$Admin) ==="

if(-not $Admin){
  # ---------- DIAGNOSTICO ----------
  Say "--- Diagnostico"
  foreach($n in $Folders.Keys){ Say ("  {0} -> {1}" -f $n, (Get-ItemProperty $Usf -Name $n -EA SilentlyContinue).$n) }
  $exe = "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe"
  Say "  OneDrive.exe existe: $(Test-Path $exe) | rodando: $([bool](Get-Process OneDrive* -EA SilentlyContinue))"
  Say "  Pasta OneDrive existe: $(Test-Path "$Profile\OneDrive")"
  Say "  Politica DisableFileSyncNGSC: $((Get-ItemProperty $PolKey -EA SilentlyContinue).DisableFileSyncNGSC)"

  # ---------- 1. ENCERRAR ----------
  Say "--- 1. Encerrar OneDrive"
  if(Test-Path $exe){ & $exe /shutdown; Start-Sleep 3 }
  Get-Process OneDrive* -EA SilentlyContinue | Stop-Process -Force
  Say "  rodando agora: $([bool](Get-Process OneDrive* -EA SilentlyContinue))"

  # ---------- 2. PASTAS DE USUARIO ----------
  Say "--- 2. Pastas de usuario fora do OneDrive"
  foreach($n in $Folders.Keys){
    $cur = (Get-ItemProperty $Usf -Name $n -EA SilentlyContinue).$n
    $dst = Join-Path $Profile $Folders[$n]
    if($cur -and $cur -match '\\OneDrive(\\|$)'){
      $src = [Environment]::ExpandEnvironmentVariables($cur)
      Say "  $n estava em $src -> movendo para $dst"
      New-Item $dst -ItemType Directory -Force | Out-Null
      Set-ItemProperty $Usf -Name $n -Value $dst -Type ExpandString
      if(Test-Path $src){
        Get-ChildItem $src -Force | Where-Object Name -ne 'desktop.ini' | ForEach-Object {
          $t = Join-Path $dst $_.Name
          if(Test-Path $t){   # nunca sobrescreve: vai para _revisar
            New-Item $Review -ItemType Directory -Force | Out-Null
            $r = Join-Path $Review ($Folders[$n] + '_' + $_.Name)
            Move-Item $_.FullName $r; Say "    conflito, movido para $r"
          } else { Move-Item $_.FullName $t; Say "    movido: $($_.Name)" }
        }
      }
    } else { Say "  $n ok ($cur)" }
  }

  # ---------- 3. DESINSTALAR ----------
  Say "--- 3. Desinstalar"
  $setup = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\OneDrive" -Recurse -Filter OneDriveSetup.exe -EA SilentlyContinue | Select -First 1 -Expand FullName
  if(-not $setup){ foreach($c in "$env:SystemRoot\SysWOW64\OneDriveSetup.exe","$env:SystemRoot\System32\OneDriveSetup.exe"){ if(Test-Path $c){ $setup=$c; break } } }
  if(Test-Path $exe){ Start-Process $setup -ArgumentList '/uninstall' -Wait; Start-Sleep 3 }
  Say "  OneDrive.exe existe agora: $(Test-Path $exe)"

  # ---------- 4. INICIALIZACAO (usuario atual) ----------
  Say "--- 4. Tirar da inicializacao"
  Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name OneDrive -EA SilentlyContinue
  Say "  Run\OneDrive presente: $([bool](Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name OneDrive -EA SilentlyContinue))"

  # ---------- 5. PAINEL DO EXPLORADOR ----------
  Say "--- 5. Esconder do painel do Explorador"
  New-Item $Clsid -Force | Out-Null
  New-ItemProperty $Clsid -Name 'System.IsPinnedToNameSpaceTree' -Value 0 -PropertyType DWord -Force | Out-Null
  Say "  IsPinnedToNameSpaceTree = $((Get-ItemProperty $Clsid).'System.IsPinnedToNameSpaceTree')"

  # ---------- 6. PASTA OneDrive VAZIA ----------
  Say "--- 6. Pasta OneDrive"
  $od = "$Profile\OneDrive"
  if(Test-Path $od){
    $left = Get-ChildItem $od -Force -Recurse | Where-Object Name -ne 'desktop.ini'
    if(-not $left){
      if(Test-Path "$od\desktop.ini"){ attrib -r -s -h "$od\desktop.ini"; Remove-Item "$od\desktop.ini" -Force }
      attrib -r $od; Remove-Item $od -Force; Say "  pasta vazia removida"
    } else {
      New-Item $Review -ItemType Directory -Force | Out-Null
      $r = Join-Path $Review ('OneDrive_' + (Get-Date -f yyyyMMddHHmmss)); Move-Item $od $r
      Say "  pasta NAO estava vazia: movida inteira para $r (revise!)"
    }
  } else { Say "  nao existe (ok)" }
}

# ---------- 7/8. PASSOS QUE EXIGEM ADMINISTRADOR ----------
$needPol = -not ((Get-ItemProperty $PolKey -EA SilentlyContinue).DisableFileSyncNGSC -eq 1)
$defHasRun = $false
if(Test-Path 'C:\Users\Default\NTUSER.DAT'){
  # leitura do hive Default so e possivel elevado; na 1a passada assumimos "talvez"
  $defHasRun = if(IsAdmin){ $true } else { $null }
}
if(IsAdmin){
  Say "--- 7. Politica de grupo (bloqueia sincronizacao)"
  New-Item $PolKey -Force | Out-Null
  New-ItemProperty $PolKey -Name DisableFileSyncNGSC -Value 1 -PropertyType DWord -Force | Out-Null
  New-ItemProperty $PolKey -Name DisableFileSync     -Value 1 -PropertyType DWord -Force | Out-Null
  Say "  DisableFileSyncNGSC=$((Get-ItemProperty $PolKey).DisableFileSyncNGSC) DisableFileSync=$((Get-ItemProperty $PolKey).DisableFileSync)"

  Say "--- 8. Perfil Default (novos usuarios)"
  reg load HKU\DefTmp C:\Users\Default\NTUSER.DAT *> $null
  $rk = 'Registry::HKEY_USERS\DefTmp\Software\Microsoft\Windows\CurrentVersion\Run'
  if(Get-ItemProperty $rk -Name OneDriveSetup -EA SilentlyContinue){ Remove-ItemProperty $rk -Name OneDriveSetup; Say "  removido Run\OneDriveSetup do Default" } else { Say "  Default ja limpo" }
  [gc]::Collect(); Start-Sleep 1
  reg unload HKU\DefTmp *> $null
  Say "  hive Default descarregado: $(-not (Test-Path 'Registry::HKEY_USERS\DefTmp'))"
  Say "=== Fim (elevado) ==="
} else {
  Say "--- 7/8. Precisam de administrador: pedindo permissao (janela do Windows)"
  Start-Process powershell -Verb RunAs -Wait -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$($MyInvocation.MyCommand.Path)`"",'-Admin'
  Say "  politica ativa: $((Get-ItemProperty $PolKey -EA SilentlyContinue).DisableFileSyncNGSC -eq 1)"
  Say "=== Fim. Reinicie o Windows. ==="
}
