<#
  Ambiente de desenvolvimento no Windows espelhando a Hostinger (o que ele instala: README, secao 2).
  Cada etapa confere antes: peca ja na versao certa (mesmo de outro meio, como XAMPP) fica como esta.

  Rode pelo setup-windows.bat (ele pede admin). Direto num PowerShell como admin:
    .\setup-windows.ps1
    .\setup-windows.ps1 -PhpBranch 8.5 -NodeDefault 26

  Sem perguntas (automacao): -RemoveMsiNode remove o Node do MSI sem confirmar, a senha do root
  do MariaDB vem de MARIADB_ROOT_PASSWORD, a do PostgreSQL vem de POSTGRES_PASSWORD, e
  -SkipPostgres, -SkipRedis, -SkipT3Code e -SkipLogins pulam essas etapas.
  O Docker Desktop so entra se voce pedir: -WithDocker.
#>
param(
    [ValidateSet('8.2', '8.3', '8.4', '8.5')]
    [string]$PhpBranch = '8.4',
    [int[]]$NodeMajors = @(22, 24, 26),
    [int]$NodeDefault = 24,
    [string]$PhpRoot = 'C:\php',
    [string]$ClaudeHome = (Join-Path $env:USERPROFILE '.claude'),
    [switch]$RemoveMsiNode,
    [switch]$SkipPostgres,
    [switch]$SkipRedis,
    [switch]$SkipT3Code,
    [switch]$SkipLogins,
    [switch]$WithDocker
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Primeira versao corrigida de cada ramo (advisory do PHP de 21/10/2026)
$PhpMinFixed = @{ '8.2' = '8.2.35'; '8.3' = '8.3.36'; '8.4' = '8.4.27'; '8.5' = '8.5.12' }
# Banco ja instalado so serve a partir das linhas com suporte em out/2026 (LTS)
$DbMin = @{ MariaDB = [version]'10.11'; MySQL = [version]'8.4' }
# PostgreSQL: ramo que o setup instala (suporte ate nov/2030) e o mais antigo que ainda tem suporte
$PgMajor = 18
$PgMin = 15
# O Redis nao tem versao oficial para Windows; o Memurai Developer e compativel (4.1.12 = Redis 7.2).
# Vem do site do fabricante porque o do winget (4.1.2) nao tem a correcao da CVE-2025-49844.
# O hash foi tirado do MSI baixado de la, com a assinatura digital da Janea Systems conferida.
$MemuraiVersion = [version]'4.1.12'
$MemuraiSha256 = '80adf35efd2a487410be940ab854a2a248ebaabb5e39c8ee821b3997feb236f5'
$PythonMin = [version]'3.10'
# WSL minimo do Docker Desktop
$WslMin = [version]'2.1.5'
# MCP oficial da Hostinger: versao fixa (conferida: mantenedor devs_hostinger, sem script de instalacao).
# Sobe quando o kit sobe; o update-windows.bat aplica.
$HostingerMcpVersion = '6.11.0'
$EnvKey = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
$Temp = Join-Path $env:TEMP 'dev-setup'
$Web = New-Object Net.WebClient
$KitDir = Join-Path $PSScriptRoot 'claude'   # skills e regras que vao para o ~\.claude
$KitMarker = '.dev-setup'                     # arquivo que marca as skills instaladas por este setup

function Step([string]$Msg) { Write-Host "`n==> $Msg" -ForegroundColor Cyan }
function Warn([string]$Msg) { Write-Host "AVISO: $Msg" -ForegroundColor Yellow }

function Assert-Sha256([string]$File, [string]$Expected) {
    if ((Get-FileHash $File -Algorithm SHA256).Hash -ne $Expected.Trim()) {
        Remove-Item $File -Force
        throw "SHA256 nao confere: $File"
    }
}

# --source winget: se a origem msstore falhar (ex.: erro de certificado 0x8a15005e), o winget
# para e pede para escolher a origem, mesmo o pacote existindo so no repositorio winget.
function Install-WingetPackage([string]$Id, [string]$Custom, [string[]]$Extra) {
    winget list --id $Id -e --source winget --accept-source-agreements | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Host "$Id ja instalado"; return }
    $wingetArgs = @('install', '--id', $Id, '-e', '--source', 'winget', '--silent', '--disable-interactivity',
        '--accept-package-agreements', '--accept-source-agreements')
    if ($Custom) { $wingetArgs += @('--custom', $Custom) }
    if ($Extra) { $wingetArgs += $Extra }
    winget @wingetArgs
    if ($LASTEXITCODE -ne 0) { throw "winget falhou ao instalar $Id (codigo $LASTEXITCODE)" }
}

# Edita o PATH (maquina ou -User) sem expandir %VARIAVEIS% (SetEnvironmentVariable estragaria isso)
function Set-PathEntry([string]$Dir, [switch]$Prepend, [string]$RemoveUnder, [switch]$User) {
    $key = if ($User) { [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true) } else { [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($EnvKey, $true) }
    $raw = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $parts = @($raw -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $Dir.TrimEnd('\') })
    if ($RemoveUnder) {
        $prefix = $RemoveUnder.TrimEnd('\') + '\'
        $parts = @($parts | Where-Object { -not $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) })
    }
    if ($Prepend) { $parts = @($Dir) + $parts } else { $parts += $Dir }
    $key.SetValue('Path', ($parts -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
    $key.Close()
}

# PATH da maquina vazio ou sem o System32 (antivirus que mata o setup e "desfaz" o PATH):
# sem ele nada acha cmd, net, msiexec. Devolve so o que falta.
function Repair-SystemPath {
    $defaults = @('%SystemRoot%\system32', '%SystemRoot%', '%SystemRoot%\System32\Wbem',
        '%SystemRoot%\System32\WindowsPowerShell\v1.0\', '%SystemRoot%\System32\OpenSSH\')
    $extras = @()   # pecas que ja estao no disco e perderam a entrada no PATH
    if (Test-Path (Join-Path $env:ProgramFiles 'Git\cmd\git.exe')) { $extras += '%ProgramFiles%\Git\cmd' }
    foreach ($name in 'NVM_HOME', 'NVM_SYMLINK') {
        if ([Environment]::GetEnvironmentVariable($name, 'Machine')) { $extras += "%$name%" }
    }
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($EnvKey, $true)
    $raw = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $parts = @($raw -split ';' | Where-Object { $_ })
    $have = @($parts | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') })
    $isMissing = { param($d) $have -notcontains [Environment]::ExpandEnvironmentVariables($d).TrimEnd('\') }
    $missDefaults = @($defaults | Where-Object { & $isMissing $_ })
    $missExtras = @($extras | Where-Object { & $isMissing $_ })
    if (-not $missDefaults -and -not $missExtras) { $key.Close(); return }
    Step 'Consertando o PATH da maquina'
    if (-not $parts) { Warn 'o PATH da maquina estava VAZIO (um antivirus que bloqueou o setup pode ter desfeito ele)' }
    Write-Host "Devolvendo ao PATH: $(($missDefaults + $missExtras) -join '; ')"
    $key.SetValue('Path', (($missDefaults + $parts + $missExtras) -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
    $key.Close()
    Update-SessionEnv
}

# Avisa o Windows que o ambiente mudou (terminais novos ja pegam o PATH novo)
function Send-EnvironmentChange {
    if (-not ('DevSetup.Native' -as [type])) {
        Add-Type -Namespace DevSetup -Name Native -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);
'@
    }
    $result = [UIntPtr]::Zero
    [void][DevSetup.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 5000, [ref]$result)
}

# Recarrega PATH/NVM_*/PNPM_HOME nesta sessao (o winget muda o registro, nao o processo atual)
function Update-SessionEnv {
    foreach ($name in 'NVM_HOME', 'NVM_SYMLINK', 'PNPM_HOME') {
        $value = [Environment]::GetEnvironmentVariable($name, 'Machine')
        if (-not $value) { $value = [Environment]::GetEnvironmentVariable($name, 'User') }
        if ($value) { Set-Item "env:$name" $value }
    }
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Get-PhpVersion([string]$Exe) {
    if (-not $Exe -or -not (Test-Path $Exe)) { return '' }
    try { "$(& $Exe -r 'echo PHP_VERSION;' 2>$null)" } catch { '' }
}

function Test-PhpOk([string]$Version) {
    if ($Version -notmatch '^(\d+\.\d+)\.(\d+)') { return $false }
    ($Matches[1] -eq $PhpBranch) -and ([version]"$($Matches[1]).$($Matches[2])" -ge [version]$PhpMinFixed[$PhpBranch])
}

function Install-PhpBuild([string]$PhpDir) {
    # PHP 8.x para Windows precisa do Visual C++ 2015-2022 (14.3x+)
    $vc = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64' -ErrorAction SilentlyContinue
    if (-not $vc -or $vc.Installed -ne 1 -or $vc.Minor -lt 30) { Install-WingetPackage 'Microsoft.VCRedist.2015+.x64' }

    $releases = Invoke-RestMethod 'https://downloads.php.net/~windows/releases/releases.json'
    $rel = $releases.$PhpBranch
    $build = $rel.PSObject.Properties.Name | Where-Object { $_ -match '^nts-vs\d+-x64$' } | Select-Object -First 1
    if (-not $build) { throw "Nao achei build NTS x64 do PHP $PhpBranch" }
    $zip = $rel.$build.zip
    $version = $rel.version -replace '-\d+$', ''   # "8.4.27-1" -> "8.4.27" (o -1 e so rebuild do Windows)
    if ([version]$version -lt [version]$PhpMinFixed[$PhpBranch]) {
        throw "A ultima build do PHP $PhpBranch ($version) ainda e vulneravel; minimo $($PhpMinFixed[$PhpBranch])"
    }
    $zipFile = Join-Path $Temp $zip.path
    Write-Host "Baixando $($zip.path)..."
    $Web.DownloadFile("https://downloads.php.net/~windows/releases/$($zip.path)", $zipFile)
    Assert-Sha256 $zipFile $zip.sha256
    Expand-Archive $zipFile -DestinationPath $PhpDir -Force   # preserva php.ini (ele nao vem no zip)

    $ini = Join-Path $PhpDir 'php.ini'
    if (-not (Test-Path $ini)) {
        $text = [IO.File]::ReadAllText((Join-Path $PhpDir 'php.ini-development'))
        $text = $text -replace '(?m)^;\s*extension_dir\s*=\s*"ext"', ('extension_dir = "' + (Join-Path $PhpDir 'ext') + '"')
        foreach ($ext in 'curl', 'fileinfo', 'gd', 'intl', 'mbstring', 'mysqli', 'openssl', 'pdo_mysql', 'sodium', 'zip') {
            $text = $text -replace "(?m)^;extension=$ext(?=\r?$)", "extension=$ext"
        }
        [IO.File]::WriteAllText($ini, $text)
    }
}

function Install-Php {
    Step "PHP $PhpBranch"
    $phpDir = Join-Path $PhpRoot $PhpBranch
    $phpExe = Join-Path $phpDir 'php.exe'

    $active = Get-Command php.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($active -and (Test-PhpOk (Get-PhpVersion $active.Source))) {
        $script:PhpExe = $active.Source
        Write-Host "PHP $(Get-PhpVersion $active.Source) ja instalado em $($active.Source): nada a fazer"
    } else {
        if (Test-PhpOk (Get-PhpVersion $phpExe)) {
            Write-Host "PHP $(Get-PhpVersion $phpExe) ja instalado em $phpDir; so falta ir para a frente do PATH"
        } else {
            Install-PhpBuild $phpDir
        }
        # Na frente do PATH para ganhar de PHPs antigos (XAMPP etc.); tira outros ramos de $PhpRoot
        Set-PathEntry $phpDir -Prepend -RemoveUnder $PhpRoot
        $final = Get-PhpVersion $phpExe
        if (-not (Test-PhpOk $final)) { throw "PHP $final instalado continua vulneravel" }
        $script:PhpExe = $phpExe
        Write-Host "PHP $final OK (corrigido) em $phpDir"
    }
    Install-Composer
    Test-PhpConfig
}

# Composer (phar + .bat na pasta do PHP, que ja esta no PATH). Se ja existir, nao mexe.
function Install-Composer {
    $composer = Get-Command composer -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($composer) { Write-Host "Composer ja instalado em $($composer.Source): nada a fazer"; return }
    $dir = Split-Path $script:PhpExe
    $phar = Join-Path $dir 'composer.phar'
    $Web.DownloadFile('https://getcomposer.org/download/latest-stable/composer.phar', $phar)
    $sha = $Web.DownloadString('https://getcomposer.org/download/latest-stable/composer.phar.sha256')
    Assert-Sha256 $phar ($sha -split '\s+')[0]
    [IO.File]::WriteAllText((Join-Path $dir 'composer.bat'), "@`"%~dp0php.exe`" `"%~dp0composer.phar`" %*`r`n")
    Write-Host "Composer instalado em $dir"
}

# Confere extensoes e a mitigacao da CVE-2026-115560. So edita o php.ini do PHP deste setup;
# num PHP de fora (XAMPP etc.) apenas avisa o que falta.
function Test-PhpConfig {
    $modules = & $script:PhpExe -m
    foreach ($m in 'mysqli', 'pdo_mysql', 'mbstring', 'intl') {
        if ($modules -notcontains $m) { Warn "extensao $m nao esta ativa no PHP $($script:PhpExe)" }
    }
    if (-not $SkipPostgres) { Enable-PhpPgsql }
    # Mitigacao que o PHP recomendou em 23/10/2026 para a CVE-2026-115560 (ainda sem release)
    if ("$(& $script:PhpExe -r "echo ini_get('session.upload_progress.enabled');")" -ne '1') { return }
    $ini = "$(& $script:PhpExe -r 'echo php_ini_loaded_file();')"
    if ($ini -and $script:PhpExe.StartsWith($PhpRoot.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
        [IO.File]::AppendAllText($ini, "`r`n; dev-setup: mitigacao recomendada pelo PHP (CVE-2026-115560)`r`nsession.upload_progress.enabled = 0`r`n")
        Write-Host "Mitigacao da CVE-2026-115560 aplicada em $ini"
    } else {
        Warn "adicione 'session.upload_progress.enabled = 0' ao php.ini ($ini) para mitigar a CVE-2026-115560"
    }
}

# pgsql e pdo_pgsql ja vem na pasta do PHP, desligadas. Liga no php.ini deste setup, novo ou antigo.
function Enable-PhpPgsql {
    $modules = & $script:PhpExe -m
    $off = @('pgsql', 'pdo_pgsql' | Where-Object { $modules -notcontains $_ })
    if (-not $off) { return }
    $ini = "$(& $script:PhpExe -r 'echo php_ini_loaded_file();')"
    if ($ini -and $script:PhpExe.StartsWith($PhpRoot.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
        $text = [IO.File]::ReadAllText($ini)
        foreach ($ext in $off) { $text = $text -replace "(?m)^;extension=$ext(?=\r?$)", "extension=$ext" }
        [IO.File]::WriteAllText($ini, $text)
        $modules = & $script:PhpExe -m
        $off = @($off | Where-Object { $modules -notcontains $_ })
    }
    if ($off) { Warn "para usar PostgreSQL no PHP, ative no php.ini ($ini): extension=$($off -join ', extension=')" }
    else { Write-Host 'Extensoes pgsql e pdo_pgsql ativas no PHP' }
}

# Pacotes globais instalados com o Node do MSI (ficam em %APPDATA%\npm\node_modules)
function Get-MsiNpmGlobals {
    $root = Join-Path $env:APPDATA 'npm\node_modules'
    if (-not (Test-Path $root)) { return }
    $dirs = Get-ChildItem $root -Directory | ForEach-Object {
        if ($_.Name -like '@*') { Get-ChildItem $_.FullName -Directory } else { $_ }
    }
    foreach ($dir in $dirs) {
        $manifest = Join-Path $dir.FullName 'package.json'
        if (-not (Test-Path $manifest)) { continue }
        $pkg = Get-Content $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($pkg.name -notin 'npm', 'corepack') { "$($pkg.name)@$($pkg.version)" }
    }
}

function Get-MissingNodeMajors {
    foreach ($major in $NodeMajors) {
        $dirs = if ($env:NVM_HOME) { @(Get-ChildItem $env:NVM_HOME -Directory -Filter "v$major.*" -ErrorAction SilentlyContinue |
            Where-Object { Test-Path (Join-Path $_.FullName 'node.exe') }) } else { @() }
        if (-not $dirs) { $major }
    }
}

function Get-ActiveNodeMajor {
    if (-not $env:NVM_SYMLINK) { return 0 }
    $exe = Join-Path $env:NVM_SYMLINK 'node.exe'
    if (-not (Test-Path $exe)) { return 0 }
    if ("$(& $exe -v)" -match '^v(\d+)\.') { [int]$Matches[1] } else { 0 }
}

function Install-Node {
    Step "Node.js $($NodeMajors -join ', ') (padrao $NodeDefault) via nvm-windows"

    # nvm-windows nao convive com o Node instalado pelo MSI oficial
    $msiNode = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq 'Node.js' -and $_.WindowsInstaller -eq 1 })

    Update-SessionEnv
    $nvmReady = $env:NVM_HOME -and (Test-Path (Join-Path $env:NVM_HOME 'nvm.exe'))
    if ($nvmReady -and -not $msiNode -and -not @(Get-MissingNodeMajors) -and (Get-ActiveNodeMajor) -eq $NodeDefault) {
        Write-Host "Node $($NodeMajors -join ', ') ja instalados via nvm (padrao $NodeDefault): nada a fazer"
        return
    }

    # Ao desinstalar, o MSI tira %APPDATA%\npm do PATH: os globais somem mesmo ficando no disco
    foreach ($node in $msiNode) {
        $script:MsiGlobals = @(Get-MsiNpmGlobals)
        Warn "Node $($node.DisplayVersion) instalado pelo MSI oficial. O nvm-windows exige remover ele."
        if ($script:MsiGlobals) { Write-Host "Pacotes globais do npm que vou reinstalar com pnpm: $($script:MsiGlobals -join ', ')" }
        if (-not $RemoveMsiNode) {
            $answer = Read-Host 'Remover agora? [s/N]'
            if ($answer -notmatch '^[sSyY]') { Warn 'Node/nvm pulado.'; return }
        }
        $proc = Start-Process msiexec.exe -ArgumentList "/x $($node.PSChildName) /qn /norestart" -Wait -PassThru
        if ($proc.ExitCode -notin 0, 3010) { throw "Falha ao remover o Node MSI (codigo $($proc.ExitCode))" }
    }

    Install-WingetPackage 'CoreyButler.NVMforWindows'
    Update-SessionEnv
    if (-not $env:NVM_HOME) { throw 'NVM_HOME nao definido depois de instalar o nvm-windows' }
    $nvm = Join-Path $env:NVM_HOME 'nvm.exe'

    # Instala so as linhas que faltam, na ultima versao de cada (o index vem do mais novo para o mais velho)
    $missing = @(Get-MissingNodeMajors)
    if ($missing) {
        $index = Invoke-RestMethod 'https://nodejs.org/dist/index.json'
        foreach ($major in $missing) {
            $latest = $index | Where-Object { $_.version -like "v$major.*" } | Select-Object -First 1
            if (-not $latest) { throw "Node $major nao encontrado em nodejs.org" }
            $version = $latest.version.TrimStart('v')
            & $nvm install $version
            if (-not (Test-Path (Join-Path $env:NVM_HOME "v$version\node.exe"))) { throw "nvm install $version falhou" }
        }
    }
    $present = @($NodeMajors | Where-Object { $missing -notcontains $_ })
    if ($present) { Write-Host "Node $($present -join ', ') ja estava(m) instalado(s): mantido(s)" }

    if ((Get-ActiveNodeMajor) -ne $NodeDefault) {
        $default = Get-ChildItem $env:NVM_HOME -Directory -Filter "v$NodeDefault.*" |
            Sort-Object { [version]$_.Name.TrimStart('v') } -Descending | Select-Object -First 1
        & $nvm use $default.Name.TrimStart('v')
    }
    $nodeExe = Join-Path $env:NVM_SYMLINK 'node.exe'
    if (-not (Test-Path $nodeExe)) { throw "nvm use falhou: $nodeExe nao existe" }
    Write-Host "Node padrao: $(& $nodeExe -v)"
}

# pnpm standalone no lugar do npm: nao depende da versao ativa do nvm (o Node 26 nem traz
# mais Corepack) e os globais dele ficam em PNPM_HOME, valendo para todas as versoes do Node
# So vale o pnpm standalone: o que vem do npm ou do corepack depende de uma versao especifica do
# Node e some ao trocar de versao no nvm. Standalone = pnpm.exe no PATH, ou o atalho pnpm.cmd que o
# instalador oficial (get.pnpm.io) deixa em PNPM_HOME\bin, que chama o pnpm.exe guardado em
# PNPM_HOME\global (o pnpm.cmd do npm/corepack chama o node, nao um pnpm.exe).
function Get-PnpmStandalone {
    $exe = Get-Command pnpm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) { return $exe }
    $cmd = Join-Path $env:LOCALAPPDATA 'pnpm\bin\pnpm.cmd'
    if ((Test-Path $cmd) -and (Select-String -Path $cmd -Pattern 'pnpm\.exe' -Quiet)) { return Get-Command $cmd }
    $null
}

function Install-Pnpm {
    Step 'pnpm (no lugar do npm)'
    # Mesmo PNPM_HOME que o 'pnpm setup' usa; no pnpm 11+ os globais ficam em PNPM_HOME\bin
    $pnpmHome = Join-Path $env:LOCALAPPDATA 'pnpm'
    $pnpmBin = Join-Path $pnpmHome 'bin'
    $pnpmCmd = Join-Path $pnpmBin 'pnpm.cmd'
    $pnpm = Get-PnpmStandalone
    if ($pnpm) {
        Write-Host "pnpm $(& $pnpm.Source --version) ja instalado em $($pnpm.Source): nada a fazer"
    } else {
        # Instalador oficial no lugar do winget: o pacote pnpm.pnpm e so do usuario e o winget recusa
        # instala-lo de um terminal admin (0x8A15007D). O instalador confere o checksum do binario e,
        # mesmo elevado, grava no %LOCALAPPDATA% deste usuario.
        $installer = Join-Path $Temp 'pnpm-install.ps1'
        $Web.DownloadFile('https://get.pnpm.io/install.ps1', $installer)
        # Caminho completo: o PATH pode estar sem a pasta do PowerShell
        & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $installer
        if ($LASTEXITCODE -ne 0) { throw "Instalador do pnpm falhou (codigo $LASTEXITCODE)" }
        if (-not (Test-Path $pnpmCmd)) { throw "pnpm nao apareceu em $pnpmCmd" }
        New-Item -ItemType Directory -Force $pnpmBin | Out-Null
        [Environment]::SetEnvironmentVariable('PNPM_HOME', $pnpmHome, 'User')
        Set-PathEntry $pnpmBin -User -Prepend
        Update-SessionEnv
        $pnpm = Get-PnpmStandalone
        if (-not $pnpm) { throw "pnpm instalado, mas $pnpmCmd nao chama o pnpm.exe standalone" }
        Write-Host "pnpm $(& $pnpm.Source --version) em $($pnpm.Source)"
    }

    # Globais que existiam no Node do MSI (o proprio pnpm ja esta coberto pelo standalone)
    $pkgs = @($script:MsiGlobals | Where-Object { $_ -and $_ -notmatch '^pnpm@' })
    if ($pkgs) {
        & $pnpm.Source add -g @pkgs
        if ($LASTEXITCODE -ne 0) { Warn "Falha ao reinstalar os globais: pnpm add -g $($pkgs -join ' ')" }
    }
}

function Get-DbServerInfo([string]$Exe) {
    $out = "$(& $Exe --version 2>$null)"
    if ($out -notmatch 'Ver\s+(\d+\.\d+\.\d+)') { return $null }
    $version = [version]$Matches[1]   # le antes do proximo -match, que sobrescreve $Matches
    $kind = if ($out -match 'MariaDB') { 'MariaDB' } else { 'MySQL' }
    [pscustomobject]@{ Kind = $kind; Version = $version }
}

# Outro MySQL/MariaDB ja instalado: primeiro quem escuta na 3306 (XAMPP etc.), depois servicos
function Find-OtherDbServer {
    $listen = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listen) {
        $proc = Get-Process -Id $listen.OwningProcess
        return [pscustomobject]@{ Exe = $proc.Path; Where = "processo $($proc.Name) na porta 3306"; Running = $true }
    }
    $svc = Get-CimInstance Win32_Service | Where-Object { $_.Name -ne 'MariaDB' -and $_.PathName -match '(mysqld|mariadbd)(\.exe)?' } |
        Select-Object -First 1
    if ($svc) {
        $exe = [regex]::Match($svc.PathName, '^"?([^"]+?\.exe)').Groups[1].Value
        return [pscustomobject]@{ Exe = $exe; Where = "servico $($svc.Name)"; Running = ($svc.State -eq 'Running') }
    }
}

function Test-DbLocalOnly([int]$Port = 3306, [string]$Setting = 'bind-address=127.0.0.1') {
    $open = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalAddress -in '0.0.0.0', '::' }
    if ($open) { Warn "o banco da porta $Port aceita conexoes de outros computadores; para so local, use $Setting na config dele" }
}

# Senha de administrador do banco: da variavel de ambiente (automacao) ou digitada sem aparecer na tela
function Read-DbPassword([string]$EnvName, [string]$Prompt) {
    $password = [Environment]::GetEnvironmentVariable($EnvName)
    if (-not $password) {
        $secure = Read-Host $Prompt -AsSecureString
        $password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
    }
    if (-not $password) { throw 'Senha vazia' }
    $password
}

function Install-MariaDB {
    Step 'Banco de dados (MariaDB)'
    $svc = Get-CimInstance Win32_Service -Filter "Name='MariaDB'"
    if (-not $svc) {
        $other = Find-OtherDbServer
        if ($other) {
            $info = Get-DbServerInfo $other.Exe
            if (-not $info) { throw "Achei um banco ($($other.Where), $($other.Exe)), mas nao consegui ler a versao dele" }
            if ($info.Version -lt $DbMin[$info.Kind]) {
                throw "$($info.Kind) $($info.Version) ($($other.Where)) e antigo; o minimo e MariaDB 10.11 ou MySQL 8.4. Atualize ou desligue esse banco e rode de novo."
            }
            Write-Host "$($info.Kind) $($info.Version) ja instalado ($($other.Where)): nada a fazer"
            if (-not $other.Running) { Warn 'esse banco esta parado; inicie o servico antes de usar' }
            Test-DbLocalOnly
            return
        }

        $password = Read-DbPassword 'MARIADB_ROOT_PASSWORD' 'Escolha a senha do root do MariaDB'

        # Instalacao silenciosa so cria o servico com SERVICENAME. A senha de instalacao e
        # descartavel (fica no log do winget) e e trocada logo abaixo via stdin.
        $bootstrap = [guid]::NewGuid().ToString('N')
        Install-WingetPackage 'MariaDB.Server' "SERVICENAME=MariaDB PORT=3306 BUFFERPOOLSIZE=256 PASSWORD=$bootstrap"
        $svc = Get-CimInstance Win32_Service -Filter "Name='MariaDB'"
        if (-not $svc) { throw 'MariaDB instalado sem servico (instalacao antiga?). Desinstale e rode de novo.' }
    }

    # Ex.: "C:\Program Files\MariaDB 13.0\bin\mysqld.exe" "--defaults-file=C:\...\data\my.ini" "MariaDB"
    $binDir = Split-Path ([regex]::Match($svc.PathName, '^"?([^"]+?\.exe)').Groups[1].Value)
    $myIni = [regex]::Match($svc.PathName, '--defaults-file=([^"]+)').Groups[1].Value
    $changed = [bool]$bootstrap
    if ($myIni -and (Test-Path $myIni)) {
        $text = [IO.File]::ReadAllText($myIni)
        if ($text -notmatch '(?m)^\s*bind-address') {
            [IO.File]::WriteAllText($myIni, ($text -replace '(?m)^\[mysqld\](?=\r?$)', "[mysqld]`r`nbind-address=127.0.0.1"))
            $changed = $true
        }
    }
    # So reinicia se a config mudou; se ja estava certo e rodando, nao mexe
    if ($changed) { Restart-Service MariaDB }
    elseif ((Get-Service MariaDB).Status -ne 'Running') { Start-Service MariaDB }
    else { Write-Host 'MariaDB ja instalado e configurado: nada a fazer' }

    if ($bootstrap) {
        $client = Join-Path $binDir 'mariadb.exe'
        if (-not (Test-Path $client)) { $client = Join-Path $binDir 'mysql.exe' }
        $escaped = $password.Replace('\', '\\').Replace("'", "''")
        $sql = "ALTER USER 'root'@'localhost' IDENTIFIED BY '$escaped'; " +
               "ALTER USER IF EXISTS 'root'@'127.0.0.1' IDENTIFIED BY '$escaped'; " +
               "ALTER USER IF EXISTS 'root'@'::1' IDENTIFIED BY '$escaped';"
        $sql | & $client -u root "--password=$bootstrap"
        if ($LASTEXITCODE -ne 0) { throw 'Nao consegui definir a senha do root' }
    }

    Set-PathEntry $binDir
    Write-Host "MariaDB rodando (servico 'MariaDB', 127.0.0.1:3306)"
}

# Outro PostgreSQL ja instalado: primeiro quem escuta na 5432, depois servicos (pg_ctl.exe)
function Find-OtherPostgres {
    $listen = Get-NetTCPConnection -LocalPort 5432 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listen) {
        $proc = Get-Process -Id $listen.OwningProcess
        return [pscustomobject]@{ Exe = $proc.Path; Where = "processo $($proc.Name) na porta 5432"; Running = $true }
    }
    $svc = Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'pg_ctl\.exe' } | Select-Object -First 1
    if ($svc) {
        $pgCtl = [regex]::Match($svc.PathName, '^"?([^"]+?\.exe)').Groups[1].Value
        return [pscustomobject]@{ Exe = (Join-Path (Split-Path $pgCtl) 'postgres.exe'); Where = "servico $($svc.Name)"; Running = ($svc.State -eq 'Running') }
    }
}

# Troca a senha descartavel da instalacao pela escolhida e deixa o banco so local. Vai por stdin, com
# aspas, barra e acentos como \XXXX (U&'...'): o PowerShell 5.1 manda ASCII e trocaria acento por "?".
function Set-PostgresConfig([string]$Psql, [string]$Bootstrap, [string]$Password, [int]$Port = 5432) {
    $escaped = [regex]::Replace($Password, '[^ -~]|[\\'']', { param($m) '\{0:X4}' -f [int][char]$m.Value })
    $env:PGPASSWORD = $Bootstrap
    try {
        "ALTER USER postgres PASSWORD U&'$escaped';`nALTER SYSTEM SET listen_addresses = 'localhost';" |
            & $Psql -X -q -w -h 127.0.0.1 -p $Port -U postgres -d postgres -v ON_ERROR_STOP=1
        if ($LASTEXITCODE -ne 0) { throw 'nao consegui definir a senha do usuario postgres' }
    } finally { Remove-Item env:PGPASSWORD }
}

function Install-Postgres {
    Step "PostgreSQL $PgMajor"
    if ($SkipPostgres) { Write-Host 'Pulado (-SkipPostgres)'; return }
    $name = "postgresql-x64-$PgMajor"
    $dataDir = Join-Path $env:ProgramFiles "PostgreSQL\$PgMajor\data"
    $svc = Get-CimInstance Win32_Service -Filter "Name='$name'"
    if (-not $svc) {
        $other = Find-OtherPostgres
        if ($other) {
            if (-not $other.Exe -or (Split-Path $other.Exe -Leaf) -ne 'postgres.exe') {
                throw "a porta 5432 ja esta em uso ($($other.Where)). Se for um PostgreSQL do Docker, ele ja serve"
            }
            if ((Get-NativeOutput $other.Exe @('--version')) -notmatch '\(PostgreSQL\)\s+(\d+)') { throw "nao consegui ler a versao de $($other.Exe)" }
            $major = [int]$Matches[1]
            Write-Host "PostgreSQL $major ja instalado ($($other.Where)): nada a fazer"
            if ($major -lt $PgMin) { Warn "o PostgreSQL $major nao recebe mais correcoes; atualize para o $PgMin ou mais novo" }
            if (-not $other.Running) { Warn 'esse banco esta parado; inicie o servico antes de usar' }
            Test-DbLocalOnly 5432 "listen_addresses = 'localhost'"
            return
        }
        # Dados de uma instalacao anterior: o instalador reaproveita a pasta, com a senha antiga
        if (Test-Path (Join-Path $dataDir 'PG_VERSION')) {
            throw "ha dados de um PostgreSQL $PgMajor antigo em $dataDir. Guarde ou apague essa pasta e rode de novo"
        }

        $password = Read-DbPassword 'POSTGRES_PASSWORD' 'Escolha a senha do usuario postgres (PostgreSQL)'
        # Sem o pgAdmin (~800 MB). A senha de instalacao e descartavel, como no MariaDB.
        $bootstrap = [guid]::NewGuid().ToString('N')
        Install-WingetPackage "PostgreSQL.PostgreSQL.$PgMajor" ("--superpassword $bootstrap --servicename $name " +
            '--serverport 5432 --disable-components pgAdmin,stackbuilder')
        $svc = Get-CimInstance Win32_Service -Filter "Name='$name'"
        if (-not $svc) { throw "PostgreSQL instalado sem o servico $name. Desinstale e rode de novo" }
    }

    # Ex.: "C:\Program Files\PostgreSQL\18\bin\pg_ctl.exe" runservice -N "postgresql-x64-18" -D "..." -w
    $binDir = Split-Path ([regex]::Match($svc.PathName, '^"?([^"]+?\.exe)').Groups[1].Value)
    if ((Get-Service $name).Status -ne 'Running') { Start-Service $name }
    elseif (-not $bootstrap) { Write-Host 'PostgreSQL ja instalado e rodando: nada a fazer' }
    if ($bootstrap) {
        try { Set-PostgresConfig (Join-Path $binDir 'psql.exe') $bootstrap $password }
        catch { throw "$($_.Exception.Message). Desinstale o PostgreSQL $PgMajor, apague $dataDir e rode de novo" }
        Restart-Service $name
    }
    Set-PathEntry $binDir
    Test-DbLocalOnly 5432 "listen_addresses = 'localhost'"
    Write-Host "PostgreSQL rodando (servico '$name', localhost:5432)"
}

# Memurai Developer: gratis so para desenvolvimento e teste, e para sozinho depois de 10 dias ligado
function Install-Redis {
    Step "Redis (Memurai Developer $MemuraiVersion, compativel)"
    if ($SkipRedis) { Write-Host 'Pulado (-SkipRedis)'; return }
    $svc = Get-CimInstance Win32_Service -Filter "Name='Memurai'"
    if (-not $svc) {
        $listen = Get-NetTCPConnection -LocalPort 6379 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($listen) {
            Write-Host "Ja ha um servidor na porta 6379 (processo $((Get-Process -Id $listen.OwningProcess).Name)): nada a fazer"
            Test-DbLocalOnly 6379 'bind 127.0.0.1'
            return
        }
        $msi = Join-Path $Temp "Memurai-Developer-v$MemuraiVersion.msi"
        $Web.DownloadFile("https://dist.memurai.com/releases/Memurai-Developer/$MemuraiVersion/Memurai-Developer-v$MemuraiVersion.msi", $msi)
        Assert-Sha256 $msi $MemuraiSha256
        # So local: sem a regra de firewall que o instalador criaria
        $proc = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart ADD_FIREWALL_RULE=0" -Wait -PassThru
        if ($proc.ExitCode -notin 0, 3010) { throw "o instalador do Memurai falhou (codigo $($proc.ExitCode))" }
        $svc = Get-CimInstance Win32_Service -Filter "Name='Memurai'"
        if (-not $svc) { throw 'Memurai instalado sem o servico Memurai' }
        Update-SessionEnv
    } else {
        $exe = [regex]::Match($svc.PathName, '^"?([^"]+?\.exe)').Groups[1].Value
        $current = [version](Get-Item $exe).VersionInfo.FileVersion
        if ($current -lt $MemuraiVersion) {
            Warn "Memurai $current desatualizado (o kit usa o $MemuraiVersion, com correcoes de seguranca). Desinstale ele e rode de novo"
        }
    }
    if ((Get-Service Memurai).Status -ne 'Running') { Start-Service Memurai }
    Test-DbLocalOnly 6379 'bind 127.0.0.1'
    Write-Host "Redis rodando (servico 'Memurai', 127.0.0.1:6379)"
}

# O python.exe em WindowsApps e so o atalho que abre a Microsoft Store
function Get-RealPython {
    Get-Command python.exe -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -notlike '*\Microsoft\WindowsApps\*' } | Select-Object -First 1
}

function Get-PythonVersion($Python) {
    if (-not $Python) { return $null }
    $v = "$(& $Python.Source -c "import sys; print('%d.%d' % sys.version_info[:2])" 2>$null)"
    if ($v -match '^\d+\.\d+$') { [version]$v } else { $null }
}

function Install-Python {
    Step "Python $PythonMin ou mais novo (scripts das skills)"
    $python = Get-RealPython
    $version = Get-PythonVersion $python
    if ($version -and $version -ge $PythonMin) {
        Write-Host "Python $version ja instalado em $($python.Source): nada a fazer"
        return
    }
    if ($version) { Warn "Python $version em $($python.Source) e antigo para as skills; instalando o 3.14" }
    Install-WingetPackage 'Python.Python.3.14' 'PrependPath=1'
    Update-SessionEnv
    $python = Get-RealPython
    $version = Get-PythonVersion $python
    if (-not $version) { throw 'Python instalado, mas o python.exe nao ficou no PATH' }
    if ($version -lt $PythonMin) { Warn "o python do PATH continua sendo o $version ($($python.Source)); tire ele do PATH" }
    Write-Host "Python $version em $($python.Source)"
}

function Install-ClaudeCode {
    Step 'Claude Code'
    # Nao reinstala: o Claude Code se atualiza sozinho
    $claude = Get-Command claude.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($claude) {
        Write-Host "Claude Code $(& $claude.Source --version) ja instalado em $($claude.Source): nada a fazer"
    } else {
        # Instalador oficial: confere o SHA256 do binario e instala em %USERPROFILE%\.local\bin
        $installer = Join-Path $Temp 'claude-install.ps1'
        $Web.DownloadFile('https://claude.ai/install.ps1', $installer)
        # Caminho completo: o PATH pode estar sem a pasta do PowerShell
        & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $installer
        if ($LASTEXITCODE -ne 0) { throw "Instalador do Claude Code falhou (codigo $LASTEXITCODE)" }
        $exe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
        if (-not (Test-Path $exe)) { throw "Claude Code nao apareceu em $exe" }
        Set-PathEntry (Split-Path $exe) -User
        Update-SessionEnv
        Write-Host "Claude Code $(& $exe --version) instalado em $exe"
    }
    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
        Warn 'Git nao encontrado. O Claude Code funciona melhor com ele: winget install --id Git.Git -e'
    }
}

# Telemetria do T3 Code desligada; so grava se ainda nao existe, para respeitar quem mudou para true.
function Disable-T3CodeTelemetry {
    $name = 'T3CODE_TELEMETRY_ENABLED'
    $current = [Environment]::GetEnvironmentVariable($name, 'User')
    if ($null -ne $current) { Write-Host "$name ja definida ($current): mantida como esta"; return }
    [Environment]::SetEnvironmentVariable($name, 'false', 'User')
    Set-Item "env:$name" 'false'
    Write-Host "Estatisticas de uso do T3 Code desligadas ($name=false nas variaveis do usuario)"
}

# App de janela do T3 Code (github.com/pingdotgg/t3code, MIT). Usa o login, as skills e o
# CLAUDE.md do Claude Code. O winget confere o SHA256 do instalador; depois o app se atualiza sozinho.
function Install-T3Code {
    Step 'T3 Code (janela para conversar com o Claude Code)'
    if ($SkipT3Code) { Write-Host 'Pulado (-SkipT3Code)'; return }
    try {
        Install-WingetPackage 'T3Tools.T3Code'
        Disable-T3CodeTelemetry
    } catch {
        # Peca opcional e ainda em versao inicial: nao derruba o resto do setup
        Warn "T3 Code nao foi instalado: $($_.Exception.Message). Tente depois: winget install --id T3Tools.T3Code -e --source winget"
    }
}

# Roda um programa de linha de comando sem que o que ele escreve no stderr vire erro do PowerShell 5.1
# (com 'Stop'). Devolve o codigo de saida; -Quiet esconde a saida.
function Invoke-Native([string]$Exe, [string[]]$Arguments, [switch]$Quiet) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ($Quiet) { & $Exe @Arguments *> $null } else { & $Exe @Arguments | Out-Host }
    } finally { $ErrorActionPreference = $old }
    $LASTEXITCODE
}

# O mesmo, devolvendo o texto da saida (stderr descartado)
function Get-NativeOutput([string]$Exe, [string[]]$Arguments) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $Exe @Arguments 2>$null | Out-String } finally { $ErrorActionPreference = $old }
}

# --- Docker Desktop (opcional: so com -WithDocker). Os bancos continuam instalados no Windows. ---
# O Docker roda dentro do WSL2, um Linux que o proprio Windows executa numa maquina virtual.
function Get-DockerFacts {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $pc = Get-CimInstance Win32_ComputerSystem
    $win = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    [pscustomobject]@{
        Build        = [int]$win.CurrentBuildNumber
        Edition      = $win.EditionID
        IsClient     = $win.InstallationType -eq 'Client'
        Hypervisor   = [bool]$pc.HypervisorPresent
        VirtFirmware = [bool]$cpu.VirtualizationFirmwareEnabled
        Slat         = [bool]$cpu.SecondLevelAddressTranslationExtensions
        RamGB        = $pc.TotalPhysicalMemory / 1GB
        FreeGB       = (Get-PSDrive $env:SystemDrive.TrimEnd(':')).Free / 1GB
        ServerMode   = "$((Get-CimInstance Win32_Service -Filter "Name='LanmanServer'").StartMode)"
    }
}

# Motivo para nao instalar nesta maquina, ou '' se der. Minimos da pagina do Docker para Windows.
function Get-DockerBlocker($Pc) {
    if (-not $Pc.IsClient) { return 'o Docker Desktop nao funciona no Windows Server' }
    # O Windows 11 comeca no build 22000 (o nome no registro continua "Windows 10")
    if ($Pc.Build -lt 19045) { return "este Windows 10 (build $($Pc.Build)) e antigo para o Docker; atualize para o 22H2 no Windows Update" }
    if ($Pc.Build -ge 22000 -and $Pc.Build -lt 22631) { return "este Windows 11 (build $($Pc.Build)) e antigo para o Docker; atualize para o 23H2 ou mais novo no Windows Update" }
    # Com o hypervisor ja ligado (comum no Windows 11) o Windows informa os dois campos do processador como falsos
    if (-not $Pc.Hypervisor) {
        if (-not $Pc.VirtFirmware) {
            return 'a virtualizacao esta desligada na BIOS. Reinicie, entre na BIOS (Del, F2 ou F10 ao ligar), ative "Intel VT-x" ou "AMD SVM" e rode de novo com -WithDocker'
        }
        if (-not $Pc.Slat) { return 'este processador nao tem SLAT, que o WSL2 exige' }
    }
    if ($Pc.ServerMode -ne 'Auto') { return 'o Docker exige o servico Servidor do Windows. Num PowerShell admin: Set-Service LanmanServer -StartupType Automatic; Start-Service LanmanServer' }
    if ($Pc.FreeGB -lt 10) { return ('o Docker precisa de 10 GB livres e ha so {0:N1} GB em {1}' -f $Pc.FreeGB, $env:SystemDrive) }
    ''
}

# Versao do WSL pelo registro: no Windows 11 sem WSL, o proprio wsl.exe para e espera uma tecla
function Get-WslVersion {
    $msi = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss\MSI' -ErrorAction SilentlyContinue
    if ($msi -and $msi.Version) { [version]$msi.Version }
}

# Instala ou atualiza o WSL e liga o WSL2. Devolve $true se ja da para usar, $false se falta reiniciar.
function Enable-Wsl2($Pc) {
    $current = Get-WslVersion
    if ($current -and $current -ge $WslMin) {
        Write-Host "WSL $current ja instalado: nada a fazer"
    } else {
        $distros = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue
        # MSI no lugar do MSIX (que o winget escolheria): o MSIX so termina de instalar no primeiro uso.
        # Quem decide se deu certo e a versao, abaixo: o winget tambem da erro quando so falta reiniciar.
        try { Install-WingetPackage 'Microsoft.WSL' -Extra '--installer-type', 'wix' | Out-Host } catch { Write-Host $_.Exception.Message }
        $new = Get-WslVersion
        if ($current -and $new -lt $WslMin) {
            Invoke-Native "$env:SystemRoot\System32\wsl.exe" @('--update', '--web-download') | Out-Null
            $new = Get-WslVersion
        }
        if (-not $new -or $new -lt $WslMin) { throw "o WSL $WslMin ou mais novo nao foi instalado. Num terminal admin: wsl --update --web-download" }
        Write-Host "WSL $new instalado"
        # O WSL pode usar metade da memoria do PC. So limita se ninguem usava o WSL antes nem configurou isso.
        $config = Join-Path $env:USERPROFILE '.wslconfig'
        if (-not $current -and -not $distros -and -not (Test-Path $config)) {
            [IO.File]::WriteAllText($config, "# dev-setup: limite de memoria do WSL e do Docker (aumente se precisar)`r`n[wsl2]`r`nmemory=4GB`r`n")
            Write-Host "WSL limitado a 4 GB de memoria em $config"
        }
    }

    $state = "$((Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform).State)"
    if ($state -eq 'EnablePending') { return $false }
    if ($state -ne 'Enabled') {
        Write-Host 'Ligando o recurso VirtualMachinePlatform do Windows...'
        $result = Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -All -NoRestart -WarningAction SilentlyContinue
        if ($result.RestartNeeded -or -not $Pc.Hypervisor) { return $false }
    } elseif (-not $Pc.Hypervisor) {
        throw 'o WSL2 esta ligado, mas o Windows iniciou sem o hypervisor. Reinicie; se continuar, num terminal admin: bcdedit /set hypervisorlaunchtype auto  e reinicie de novo'
    }
    $true
}

function Install-Docker {
    Step 'Docker Desktop (opcional)'
    if (-not $WithDocker) { Write-Host 'Nao pedido: pulado (para instalar: setup-windows.bat -WithDocker)'; return }
    $found = @((Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe') | Where-Object { Test-Path $_ })
    $found += @(Get-Command docker.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
    if ($found) { Write-Host "Docker ja instalado em $($found[0]): nada a fazer"; return }

    $pc = Get-DockerFacts
    $blocker = Get-DockerBlocker $pc
    if ($blocker) { throw $blocker }
    if ($pc.Edition -like 'Core*') { Warn 'o Docker nao lista o Windows Home nos requisitos; pode funcionar, mas sem suporte deles' }
    if ($pc.RamGB -lt 7) { Warn ('o Docker pede 8 GB de memoria e este PC tem {0:N1} GB: pode ficar lento' -f $pc.RamGB) }

    if (-not (Enable-Wsl2 $pc)) {
        $script:DockerNext = 'REINICIE o computador e rode de novo: setup-windows.bat -WithDocker'
        Warn "falta reiniciar para o WSL2 funcionar. $($script:DockerNext)"
        return
    }
    # O pacote do winget passaria --accept-license. Trocando os argumentos, quem aceita a licenca e a
    # pessoa, na primeira abertura. E para a maquina toda, entao instala de um terminal admin.
    Install-WingetPackage 'Docker.DockerDesktop' -Extra '--override', 'install --quiet --backend=wsl-2 --no-windows-containers'
    $script:DockerNext = 'abra o "Docker Desktop" no menu Iniciar e aceite a licenca; depois teste: docker run --rm hello-world'
    Write-Host 'Docker Desktop instalado. Ele e gratis para uso pessoal, estudo e empresas pequenas (menos de 250'
    Write-Host 'funcionarios E menos de US$ 10 milhoes por ano); fora disso, e pago.'
}

# Git e GitHub CLI: o Claude cria o repositorio privado do projeto e envia o codigo (skill hostinger-demo)
function Install-GitTools {
    Step 'Git e GitHub CLI (repositorio dos projetos no GitHub)'
    if (Get-Command git.exe -ErrorAction SilentlyContinue) { Write-Host 'Git ja instalado' } else { Install-WingetPackage 'Git.Git' }
    if (Get-Command gh.exe -ErrorAction SilentlyContinue) { Write-Host 'GitHub CLI ja instalado' } else { Install-WingetPackage 'GitHub.cli' }
    Update-SessionEnv
}

# MCP oficial da Hostinger (@hostinger/mcp), registrado so com a parte de hospedagem: o Claude cria
# sites e publica a partir do GitHub, mas nao alcanca compras, dominios nem DNS. Registrado com o
# node.exe do nvm e o caminho do hosting.js (como o README da Hostinger recomenda), para nao depender
# de qual "node" vem primeiro no PATH. Peca opcional: se falhar, so avisa.
function Get-HostingerMcpInstall([string]$Pnpm) {
    try {
        $list = Get-NativeOutput $Pnpm @('list', '-g', '--json', '--depth', '0') | ConvertFrom-Json
        foreach ($entry in @($list)) {
            $dep = $entry.dependencies.'@hostinger/mcp'
            if ($dep) { return [pscustomobject]@{ Version = $dep.version; Path = ([string]$dep.path).Replace('\\?\', '') } }
        }
    } catch { }
    $null
}

function Install-HostingerMcp {
    Step "MCP da Hostinger (@hostinger/mcp $HostingerMcpVersion, so hospedagem)"
    $pnpm = Get-PnpmStandalone
    $claude = Get-Command claude.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $node = if ($env:NVM_SYMLINK) { Join-Path $env:NVM_SYMLINK 'node.exe' } else { '' }
    if (-not $pnpm -or -not $claude -or -not (Test-Path $node)) {
        Warn 'pnpm, Claude Code ou o Node do nvm ausente: MCP da Hostinger nao instalado'; return
    }
    $mcp = Get-HostingerMcpInstall $pnpm.Source
    if ($mcp -and $mcp.Version -eq $HostingerMcpVersion) {
        Write-Host "@hostinger/mcp $($mcp.Version) ja instalado: nada a fazer"
    } else {
        if ($mcp) { Write-Host "Atualizando @hostinger/mcp $($mcp.Version) -> $HostingerMcpVersion" }
        $code = Invoke-Native $pnpm.Source @('add', '-g', "@hostinger/mcp@$HostingerMcpVersion")
        $mcp = Get-HostingerMcpInstall $pnpm.Source
        if ($code -ne 0 -or -not $mcp) { Warn "@hostinger/mcp nao foi instalado (codigo $code). Tente depois: pnpm add -g @hostinger/mcp@$HostingerMcpVersion"; return }
    }
    $server = Join-Path $mcp.Path 'src\servers\hosting.js'
    if (-not (Test-Path $server)) { Warn "Nao achei $server"; return }
    # Ja registrado com este caminho? Nao mexe. Caminho velho (versao anterior)? Registra de novo.
    $current = Get-NativeOutput $claude.Source @('mcp', 'get', 'hostinger-hosting')
    if ($current -and $current.Contains($server)) { Write-Host 'MCP hostinger-hosting ja registrado no Claude Code'; return }
    if ($current -match 'hostinger-hosting') { Invoke-Native $claude.Source @('mcp', 'remove', '--scope', 'user', 'hostinger-hosting') -Quiet | Out-Null }
    $code = Invoke-Native $claude.Source @('mcp', 'add', '--scope', 'user', 'hostinger-hosting', $node, $server)
    if ($code -ne 0) { Warn "MCP da Hostinger nao foi registrado no Claude Code (codigo $code)"; return }
    Write-Host 'MCP hostinger-hosting registrado para todos os projetos (confira com: claude mcp list)'
}

function Confirm-Step([string]$Question) {
    $answer = Read-Host "$Question [S/n]"
    return ($answer -eq '' -or $answer -match '^[sSyY]')
}

# Logins que o Claude usa sozinho depois: Claude, GitHub e Hostinger. Cada um so pergunta se ainda
# falta. Tudo pelo navegador: nenhuma senha passa pelo setup nem fica em arquivo do projeto.
function Connect-Accounts {
    Step 'Contas: Claude, GitHub e Hostinger'
    if ($SkipLogins) { Write-Host 'Pulado (-SkipLogins)'; return }

    $claude = Get-Command claude.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($claude) {
        $loggedIn = try { (Get-NativeOutput $claude.Source @('auth', 'status', '--json') | ConvertFrom-Json).loggedIn } catch { $false }
        if ($loggedIn) { Write-Host 'Claude: conta conectada' }
        elseif (Confirm-Step 'Entrar na sua conta do Claude agora (abre o navegador)?') { Invoke-Native $claude.Source @('auth', 'login') | Out-Null }
    }

    $gh = Get-Command gh.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($gh) {
        if ((Invoke-Native $gh.Source @('auth', 'status') -Quiet) -eq 0) { Write-Host 'GitHub: conta conectada' }
        elseif (Confirm-Step 'Entrar no GitHub agora (mostra um codigo e abre o navegador)?') {
            Write-Host '  Na tela de autorizacao, clique em Grant ao lado da organizacao dos projetos.'
            if ((Invoke-Native $gh.Source @('auth', 'login', '--web', '--git-protocol', 'https', '--hostname', 'github.com')) -eq 0) {
                Invoke-Native $gh.Source @('auth', 'setup-git') -Quiet | Out-Null   # o git push usa o login do gh
            }
        }
    }

    # Login pelo node.exe do nvm e o all.js, como o registro do MCP: o atalho hostinger-api-mcp do pnpm
    # usa o node.exe da pasta do pnpm quando ele existe, e esse arquivo pode estar quebrado.
    $pnpm = Get-PnpmStandalone
    $mcp = if ($pnpm) { Get-HostingerMcpInstall $pnpm.Source } else { $null }
    $node = if ($env:NVM_SYMLINK) { Join-Path $env:NVM_SYMLINK 'node.exe' } else { '' }
    if ($mcp -and (Test-Path $node)) {
        # Conectado = arquivo com refresh_token (depois do --logout sobra so o client_id). Nada e impresso.
        $credentials = Join-Path $env:APPDATA 'hostinger-mcp\credentials.json'
        $hasToken = { try { [bool](Get-Content $credentials -Raw -ErrorAction Stop | ConvertFrom-Json).refresh_token } catch { $false } }
        if (& $hasToken) { Write-Host 'Hostinger: conta conectada' }
        elseif (Confirm-Step 'Entrar na Hostinger agora (abre o navegador)?') {
            $code = Invoke-Native $node @((Join-Path $mcp.Path 'src\servers\all.js'), '--login')
            if ($code -ne 0 -or -not (& $hasToken)) { Warn "Login na Hostinger nao concluido (codigo $code). Rode o update de novo para tentar." }
        }
        Write-Host '  Uma vez so, no hPanel (Sites, Gerenciar, Avancado, Git): conecte a organizacao do GitHub dos projetos e marque All repositories.'
    }
}

# Copia as skills do kit para $ClaudeHome\skills (valem em qualquer projeto) e grava o
# bloco de regras no CLAUDE.md global. Nunca mexe em skill do usuario nem fora do bloco.
function Install-ClaudeKit {
    Step "Skills e regras do Claude em $ClaudeHome"
    $skillsDir = Join-Path $ClaudeHome 'skills'
    New-Item -ItemType Directory -Force $skillsDir | Out-Null
    $kit = @(Get-ChildItem (Join-Path $KitDir 'skills') -Directory)

    # Tira as skills que este setup instalou antes e que sairam do kit
    foreach ($old in Get-ChildItem $skillsDir -Directory) {
        if ((Test-Path (Join-Path $old.FullName $KitMarker)) -and ($kit.Name -notcontains $old.Name)) {
            Remove-Item $old.FullName -Recurse -Force
            Write-Host "Removida (saiu do kit): $($old.Name)"
        }
    }

    $count = 0; $same = 0
    foreach ($skill in $kit) {
        $dest = Join-Path $skillsDir $skill.Name
        if (Test-Path $dest) {
            if (-not (Test-Path (Join-Path $dest $KitMarker))) {
                Warn "Ja existe uma skill sua chamada '$($skill.Name)'; mantive a sua"
                continue
            }
            if (Test-SameTree $skill.FullName $dest) { $same++; continue }   # ja esta na versao do kit
            Remove-Item $dest -Recurse -Force
        }
        Copy-Item $skill.FullName $dest -Recurse
        Get-ChildItem $dest -Recurse -Directory -Filter '__pycache__' | Remove-Item -Recurse -Force   # cache do Python nao vai junto
        [IO.File]::WriteAllText((Join-Path $dest $KitMarker), "Instalada pelo dev-setup e substituida quando o kit mudar. Para editar, copie com outro nome.`r`n")
        $count++
    }
    Write-Host "Skills em $skillsDir`: $count instaladas ou atualizadas, $same ja estavam em dia"

    # Bloco entre os marcadores: troca no lugar se ja existir; senao, vai para o fim do arquivo
    $md = Join-Path $ClaudeHome 'CLAUDE.md'
    $block = [IO.File]::ReadAllText((Join-Path $KitDir 'CLAUDE.md')).Trim()
    $text = if (Test-Path $md) { [IO.File]::ReadAllText($md).TrimEnd() } else { '' }
    $pattern = '(?s)<!-- dev-setup:inicio.*?<!-- dev-setup:fim -->'
    if ($text -match $pattern) {
        $text = [regex]::Replace($text, $pattern, { param($m) $block })
    } elseif ($text) {
        $text = $text + "`r`n`r`n" + $block
    } else {
        $text = $block
    }
    $text += "`r`n"
    if ((Test-Path $md) -and [IO.File]::ReadAllText($md) -ceq $text) {
        Write-Host "Regras do dev-setup ja em dia em $md`: nada a fazer"
        return
    }
    [IO.File]::WriteAllText($md, $text, (New-Object Text.UTF8Encoding $false))
    Write-Host "Regras do dev-setup gravadas em $md"
}

# $true se as duas pastas tem os mesmos arquivos com o mesmo conteudo. Ignora o marcador e o
# cache do Python (que aparece quando o Claude roda os scripts da skill)
function Test-SameTree([string]$A, [string]$B) {
    $list = {
        param([string]$Root)
        $base = (Resolve-Path $Root).Path.TrimEnd('\').Length
        Get-ChildItem $Root -Recurse -File |
            Where-Object { $_.Name -ne $KitMarker -and $_.FullName -notmatch '\\__pycache__\\' -and $_.Extension -ne '.pyc' } |
            ForEach-Object {
            $_.FullName.Substring($base).ToLowerInvariant() + '|' + (Get-FileHash $_.FullName -Algorithm SHA256).Hash
        } | Sort-Object
    }
    ((& $list $A) -join "`n") -ceq ((& $list $B) -join "`n")
}

# Log de tudo o que aparece na tela: se a janela fechar (ou um antivirus matar o setup),
# o que aconteceu ate ali continua no arquivo
New-Item -ItemType Directory -Force $Temp | Out-Null
$LogFile = Join-Path $Temp 'setup.log'
try { Start-Transcript -Path $LogFile -Force | Out-Null } catch { $LogFile = $null }

try {
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) { throw 'Rode como administrador (use o setup-windows.bat)' }
    $freeBefore = (Get-PSDrive $env:SystemDrive.TrimEnd(':')).Free
    Repair-SystemPath
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { throw 'winget nao encontrado: instale o "App Installer" pela Microsoft Store' }
    if ($NodeMajors -notcontains $NodeDefault) { throw "NodeDefault ($NodeDefault) precisa estar em NodeMajors" }

    Install-Php
    Install-Node
    Install-Pnpm
    Install-MariaDB
    # A Hostinger compartilhada nao tem estes dois: se um falhar, avisa e o setup continua
    foreach ($extra in 'Install-Postgres', 'Install-Redis') {
        try { & $extra } catch { Warn "$extra nao terminou: $($_.Exception.Message)." }
    }
    Install-Python
    Install-ClaudeCode
    Install-ClaudeKit
    Install-GitTools
    Install-HostingerMcp
    Install-T3Code
    try { Install-Docker } catch { Warn "Docker nao instalado: $($_.Exception.Message)" }
    Connect-Accounts

    Send-EnvironmentChange
    Update-SessionEnv
    $others = @(Get-Command php.exe -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -ne $script:PhpExe })
    foreach ($o in $others) { Warn "Outro php.exe no PATH: $($o.Source) (pode ser vulneravel; remova se nao usar)" }
    # Um node.exe quebrado no PATH (ex.: runtime do pnpm apagado). Mesmo atras do nvm ele atrapalha:
    # os atalhos de pacotes globais do pnpm usam o node.exe da pasta deles quando ele existe.
    foreach ($nodeCmd in @(Get-Command node.exe -All -ErrorAction SilentlyContinue)) {
        if ((Invoke-Native $nodeCmd.Source @('-v') -Quiet) -ne 0) {
            Warn "node.exe quebrado: $($nodeCmd.Source). Apague esse arquivo e abra um terminal novo."
        }
    }

    Step 'Pronto'
    Write-Host '  Abra um terminal NOVO para o PATH atualizado valer.'
    Write-Host '  PHP:     php -v   |  servidor local: php -S localhost:8000'
    Write-Host '  Node:    nvm list |  nvm use 22 / 24 / 26'
    Write-Host '  pnpm:    pnpm install | pnpm add <pacote> | pnpm add -g <pacote>   (no lugar do npm)'
    Write-Host '  Hostinger usa pnpm quando o projeto tem pnpm-lock.yaml; fixe a versao no package.json:'
    Write-Host "    `"packageManager`": `"pnpm@$(pnpm --version)`""
    Write-Host '  MariaDB: mariadb -u root -p'
    Write-Host '  Banco e usuario no estilo da Hostinger (hPanel cria os dois):'
    Write-Host "    mariadb -u root -p -e `"CREATE DATABASE app; CREATE USER 'app'@'localhost' IDENTIFIED BY 'troque-isto'; GRANT ALL ON app.* TO 'app'@'localhost';`""
    if (-not $SkipPostgres) { Write-Host '  Postgres: psql -U postgres        (localhost:5432)' }
    if (-not $SkipRedis) { Write-Host '  Redis:   memurai-cli ping         (localhost:6379; se parar: Restart-Service Memurai, como admin)' }
    Write-Host '  Claude:  abra o terminal na pasta de qualquer projeto e digite claude'
    Write-Host "           as skills ($ClaudeHome\skills) e as regras ($ClaudeHome\CLAUDE.md) ja vem carregadas"
    Write-Host '  Projeto novo: peca ao Claude "quero fazer um site para ..."; ele pergunta, cria o projeto,'
    Write-Host '           o repositorio privado no GitHub e o site de demonstracao na Hostinger'
    if (-not $SkipT3Code) {
        Write-Host '  T3 Code: procure "T3 Code" no menu Iniciar. Faca login no Claude antes: claude auth login'
    }
    if ($script:DockerNext) {
        Write-Host "  Docker:  $($script:DockerNext)"
        Write-Host '           as portas 3306, 5432 e 6379 ja sao dos bancos do Windows: no compose.yaml use outra, ex. "127.0.0.1:5433:5432"'
    }
    $freeAfter = (Get-PSDrive $env:SystemDrive.TrimEnd(':')).Free
    Write-Host ('  Disco:   o setup ocupou cerca de {0:N1} GB agora; restam {1:N1} GB livres em {2}' -f
        ([Math]::Max([double]0, $freeBefore - $freeAfter) / 1GB), ($freeAfter / 1GB), $env:SystemDrive)
    if ($LogFile) { Stop-Transcript | Out-Null }
} catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    if ($LogFile) { Write-Host "Log completo: $LogFile"; Stop-Transcript | Out-Null }
    exit 1
}
