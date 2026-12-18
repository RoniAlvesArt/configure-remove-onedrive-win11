# Remover o OneDrive do Windows 11

Atalho: rode `remover-onedrive.bat` (abre como administrador) e reinicie. O script faz tudo abaixo e grava `remover-onedrive.log`. Os passos manuais servem para entender ou conferir.

## 1. Pastas de usuário fora do OneDrive
- **O que faz:** garante que Desktop, Documentos, Imagens, Músicas, Vídeos e Downloads fiquem em `C:\Users\<usuário>\<pasta>`.
- **Como:** Explorador > botão direito na pasta > Propriedades > Local > Restaurar padrão > Mover. Ou, no registro, `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders`.
- **Conferir:** no PowerShell, `Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'`. Nenhum valor pode conter `\OneDrive`.
- Se houver arquivos na pasta antiga, mova sem sobrescrever. O que conflitar, guarde numa pasta de revisão.

## 2. Encerrar o OneDrive
- **Como:** `& "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe" /shutdown`
- **Conferir:** `Get-Process OneDrive*` não deve retornar nada.

## 3. Desinstalar
- **Como:** Configurações > Aplicativos > Aplicativos instalados > Microsoft OneDrive > Desinstalar. Ou execute `OneDriveSetup.exe /uninstall`, que fica dentro de `%LOCALAPPDATA%\Microsoft\OneDrive\<versão>\`. Para instalação em todo o computador, o arquivo está em `C:\Windows\System32` ou `SysWOW64`.
- **Conferir:** `Test-Path "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe"` deve dar `False`.

## 4. Tirar da inicialização
- **Como:** `Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name OneDrive`
- **Conferir:** o valor `OneDrive` não aparece mais em `Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'`.

## 5. Tirar do painel do Explorador
- **O que faz:** esconde o item "OneDrive" da barra lateral.
- **Como:** criar `HKCU\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}` com o valor DWORD `System.IsPinnedToNameSpaceTree = 0`.
- **Conferir:** reabra o Explorador (ou reinicie). O item não aparece na lateral.

## 6. Apagar a pasta `%USERPROFILE%\OneDrive` (só se vazia)
- **Como:** só o `desktop.ini` pode restar. Tire os atributos dele (`attrib -r -s -h`), apague-o e remova a pasta. Se houver qualquer outro arquivo, mova para uma pasta de revisão. Não apague.
- **Conferir:** `Test-Path "$env:USERPROFILE\OneDrive"` dá `False`.

## 7. Bloquear sincronização e reinstalação (precisa de administrador)
- **O que faz:** a política impede o OneDrive de sincronizar ou entrar em conta, mesmo que ele seja reinstalado.
- **Como (Pro/Enterprise):** `gpedit.msc` > Configuração do Computador > Modelos Administrativos > Componentes do Windows > OneDrive > "Impedir o uso do OneDrive para armazenamento de arquivos" > Habilitado.
- **Como (registro, em PowerShell como administrador):**
  ```
  $k='HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive'
  New-Item $k -Force
  New-ItemProperty $k -Name DisableFileSyncNGSC -Value 1 -PropertyType DWord -Force
  New-ItemProperty $k -Name DisableFileSync     -Value 1 -PropertyType DWord -Force
  ```
- **Conferir:** `Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive'` mostra os dois valores iguais a `1`.

## 8. Perfil Default (contas novas)
- **O que faz:** evita que cada novo usuário receba a instalação do OneDrive no primeiro logon.
- **Como (como administrador):**
  ```
  reg load HKU\DefTmp C:\Users\Default\NTUSER.DAT
  Remove-ItemProperty 'Registry::HKEY_USERS\DefTmp\Software\Microsoft\Windows\CurrentVersion\Run' -Name OneDriveSetup
  [gc]::Collect(); reg unload HKU\DefTmp
  ```
- **Conferir:** depois de `reg load`, `Get-ItemProperty` nessa chave `Run` não lista `OneDriveSetup`. Lembre de dar `reg unload`.

## Reverter (voltar a usar o OneDrive)
1. Como administrador, apague a política:
   `Remove-Item 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' -Recurse`
   (ou, no `gpedit.msc`, ponha a política em "Não configurada").
2. Reinstale: execute `C:\Windows\System32\OneDriveSetup.exe` (ou baixe do site da Microsoft).
3. Para voltar a exibir no Explorador, ponha `System.IsPinnedToNameSpaceTree = 1` na chave do passo 5.
4. Reinicie.

## Depois de tudo
Reinicie o Windows. Confira que o OneDrive não está no Gerenciador de Tarefas, na aba Inicializar, nem no painel do Explorador.
