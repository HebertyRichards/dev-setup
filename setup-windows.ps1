<#
  Ambiente de desenvolvimento no Windows (espelho da Hostinger):
    - PHP sem CVE-2026-109618/109619 (minimos: 8.2.35, 8.3.36, 8.4.27, 8.5.12) + Composer
    - Node.js 22, 24 e 26 via nvm-windows (padrao 24, a maior versao que a Hostinger lista para apps Node)
    - pnpm standalone no lugar do npm (vale para todas as versoes do Node)
    - MariaDB (compativel com o MySQL da Hostinger), so escutando em 127.0.0.1
    - Python (para os scripts das skills) e Claude Code
    - Skills e regras do Claude em ~\.claude: valem em qualquer projeto em que voce rodar "claude"

  Rode pelo setup-windows.bat (ele pede admin). Direto num PowerShell como admin:
    .\setup-windows.ps1
    .\setup-windows.ps1 -PhpBranch 8.5 -NodeDefault 26

  Sem perguntas (automacao): -RemoveMsiNode remove o Node do MSI sem confirmar, e a
  senha do root do MariaDB vem da variavel de ambiente MARIADB_ROOT_PASSWORD.
#>
param(
    [ValidateSet('8.2', '8.3', '8.4', '8.5')]
    [string]$PhpBranch = '8.4',
    [int[]]$NodeMajors = @(22, 24, 26),
    [int]$NodeDefault = 24,
    [string]$PhpRoot = 'C:\php',
    [string]$ClaudeHome = (Join-Path $env:USERPROFILE '.claude'),
    [switch]$RemoveMsiNode
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Primeira versao corrigida de cada ramo (advisory do PHP de 21/10/2026)
$PhpMinFixed = @{ '8.2' = '8.2.35'; '8.3' = '8.3.36'; '8.4' = '8.4.27'; '8.5' = '8.5.12' }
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

function Install-WingetPackage([string]$Id, [string]$Custom) {
    winget list --id $Id -e --accept-source-agreements | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Host "$Id ja instalado"; return }
    $wingetArgs = @('install', '--id', $Id, '-e', '--silent', '--disable-interactivity',
        '--accept-package-agreements', '--accept-source-agreements')
    if ($Custom) { $wingetArgs += @('--custom', $Custom) }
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

function Install-Php {
    Step "PHP $PhpBranch"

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

    $phpDir = Join-Path $PhpRoot $PhpBranch
    $phpExe = Join-Path $phpDir 'php.exe'
    $installed = if (Test-Path $phpExe) { & $phpExe -r 'echo PHP_VERSION;' } else { '' }
    if ($installed -eq $version) {
        Write-Host "PHP $version ja instalado em $phpDir"
    } else {
        $zipFile = Join-Path $Temp $zip.path
        Write-Host "Baixando $($zip.path)..."
        $Web.DownloadFile("https://downloads.php.net/~windows/releases/$($zip.path)", $zipFile)
        Assert-Sha256 $zipFile $zip.sha256
        Expand-Archive $zipFile -DestinationPath $phpDir -Force   # preserva php.ini (ele nao vem no zip)
    }

    $ini = Join-Path $phpDir 'php.ini'
    if (-not (Test-Path $ini)) {
        $text = [IO.File]::ReadAllText((Join-Path $phpDir 'php.ini-development'))
        $text = $text -replace '(?m)^;\s*extension_dir\s*=\s*"ext"', ('extension_dir = "' + (Join-Path $phpDir 'ext') + '"')
        foreach ($ext in 'curl', 'fileinfo', 'gd', 'intl', 'mbstring', 'mysqli', 'openssl', 'pdo_mysql', 'sodium', 'zip') {
            $text = $text -replace "(?m)^;extension=$ext(?=\r?$)", "extension=$ext"
        }
        [IO.File]::WriteAllText($ini, $text)
    }
    # Mitigacao que o PHP recomendou em 23/10/2026 para a CVE-2026-115560 (ainda sem release)
    $text = [IO.File]::ReadAllText($ini)
    if ($text -notmatch '(?m)^session\.upload_progress\.enabled\s*=\s*0') {
        [IO.File]::AppendAllText($ini, "`r`n; dev-setup: mitigacao recomendada pelo PHP (CVE-2026-115560)`r`nsession.upload_progress.enabled = 0`r`n")
    }

    # Composer (phar + .bat na pasta do PHP, que ja vai estar no PATH)
    $phar = Join-Path $phpDir 'composer.phar'
    $Web.DownloadFile('https://getcomposer.org/download/latest-stable/composer.phar', $phar)
    $sha = $Web.DownloadString('https://getcomposer.org/download/latest-stable/composer.phar.sha256')
    Assert-Sha256 $phar ($sha -split '\s+')[0]
    [IO.File]::WriteAllText((Join-Path $phpDir 'composer.bat'), "@`"%~dp0php.exe`" `"%~dp0composer.phar`" %*`r`n")

    # Na frente do PATH para ganhar de PHPs antigos (XAMPP etc.); tira outros ramos de $PhpRoot
    Set-PathEntry $phpDir -Prepend -RemoveUnder $PhpRoot

    $final = & $phpExe -r 'echo PHP_VERSION;'
    if ([version]$final -lt [version]$PhpMinFixed[$PhpBranch]) { throw "PHP $final instalado continua vulneravel" }
    $modules = & $phpExe -m
    foreach ($m in 'mysqli', 'pdo_mysql', 'mbstring', 'intl') {
        if ($modules -notcontains $m) { Warn "extensao $m nao carregou; confira $ini" }
    }
    Write-Host "PHP $final OK (corrigido) em $phpDir"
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

function Install-Node {
    Step "Node.js $($NodeMajors -join ', ') (padrao $NodeDefault) via nvm-windows"

    # nvm-windows nao convive com o Node instalado pelo MSI oficial
    $msiNode = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq 'Node.js' -and $_.WindowsInstaller -eq 1 })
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

    # Resolve a ultima versao de cada major (o index ja vem do mais novo para o mais velho)
    $index = Invoke-RestMethod 'https://nodejs.org/dist/index.json'
    $versions = @{}
    foreach ($major in $NodeMajors) {
        $latest = $index | Where-Object { $_.version -like "v$major.*" } | Select-Object -First 1
        if (-not $latest) { throw "Node $major nao encontrado em nodejs.org" }
        $versions[$major] = $latest.version.TrimStart('v')
        & $nvm install $versions[$major]
        if (-not (Test-Path (Join-Path $env:NVM_HOME "v$($versions[$major])\node.exe"))) {
            throw "nvm install $($versions[$major]) falhou"
        }
    }
    & $nvm use $versions[$NodeDefault]
    $nodeExe = Join-Path $env:NVM_SYMLINK 'node.exe'
    if (-not (Test-Path $nodeExe)) { throw "nvm use falhou: $nodeExe nao existe" }
    Write-Host "Node padrao: $(& $nodeExe -v)"
}

# pnpm standalone no lugar do npm: nao depende da versao ativa do nvm (o Node 26 nem traz
# mais Corepack) e os globais dele ficam em PNPM_HOME, valendo para todas as versoes do Node
function Install-Pnpm {
    Step 'pnpm (no lugar do npm)'
    Install-WingetPackage 'pnpm.pnpm'
    # Mesmo PNPM_HOME que o 'pnpm setup' usa; no pnpm 11+ os globais ficam em PNPM_HOME\bin
    $pnpmHome = Join-Path $env:LOCALAPPDATA 'pnpm'
    $pnpmBin = Join-Path $pnpmHome 'bin'
    New-Item -ItemType Directory -Force $pnpmBin | Out-Null
    [Environment]::SetEnvironmentVariable('PNPM_HOME', $pnpmHome, 'User')
    Set-PathEntry $pnpmBin -User -Prepend
    Update-SessionEnv
    $pnpm = Get-Command pnpm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $pnpm) { throw 'pnpm nao ficou no PATH depois do winget' }
    Write-Host "pnpm $(& $pnpm.Source --version) em $($pnpm.Source)"

    # Globais que existiam no Node do MSI (o proprio pnpm ja esta coberto pelo standalone)
    $pkgs = @($script:MsiGlobals | Where-Object { $_ -and $_ -notmatch '^pnpm@' })
    if ($pkgs) {
        & $pnpm.Source add -g @pkgs
        if ($LASTEXITCODE -ne 0) { Warn "Falha ao reinstalar os globais: pnpm add -g $($pkgs -join ' ')" }
    }
}

function Install-MariaDB {
    Step 'MariaDB'
    $svc = Get-CimInstance Win32_Service -Filter "Name='MariaDB'"
    if (-not $svc) {
        $busy = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($busy) { throw "Porta 3306 ja em uso por $((Get-Process -Id $busy.OwningProcess).Name) (XAMPP/MySQL?). Pare esse servico e rode de novo." }

        $password = $env:MARIADB_ROOT_PASSWORD
        if (-not $password) {
            $secure = Read-Host 'Escolha a senha do root do MariaDB' -AsSecureString
            $password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
        }
        if (-not $password) { throw 'Senha vazia' }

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
    if ($myIni -and (Test-Path $myIni)) {
        $text = [IO.File]::ReadAllText($myIni)
        if ($text -notmatch '(?m)^\s*bind-address') {
            [IO.File]::WriteAllText($myIni, ($text -replace '(?m)^\[mysqld\](?=\r?$)', "[mysqld]`r`nbind-address=127.0.0.1"))
        }
    }
    Restart-Service MariaDB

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

# O python.exe em WindowsApps e so o atalho que abre a Microsoft Store
function Get-RealPython {
    Get-Command python.exe -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -notlike '*\Microsoft\WindowsApps\*' } | Select-Object -First 1
}

function Install-Python {
    Step 'Python (scripts das skills)'
    if (-not (Get-RealPython)) {
        Install-WingetPackage 'Python.Python.3.14' 'PrependPath=1'
        Update-SessionEnv
    }
    $python = Get-RealPython
    if (-not $python) { throw 'Python instalado, mas o python.exe nao ficou no PATH' }
    Write-Host "$(& $python.Source --version) em $($python.Source)"
}

function Install-ClaudeCode {
    Step 'Claude Code'
    $claude = Get-Command claude.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $claude) {
        # Instalador oficial: confere o SHA256 do binario e instala em %USERPROFILE%\.local\bin
        $installer = Join-Path $Temp 'claude-install.ps1'
        $Web.DownloadFile('https://claude.ai/install.ps1', $installer)
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer
        if ($LASTEXITCODE -ne 0) { throw "Instalador do Claude Code falhou (codigo $LASTEXITCODE)" }
        $exe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
        if (-not (Test-Path $exe)) { throw "Claude Code nao apareceu em $exe" }
        Set-PathEntry (Split-Path $exe) -User
        Update-SessionEnv
        $claude = Get-Command $exe
    }
    Write-Host "Claude Code $(& $claude.Source --version) em $($claude.Source)"
    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
        Warn 'Git nao encontrado. O Claude Code funciona melhor com ele: winget install --id Git.Git -e'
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

    $count = 0
    foreach ($skill in $kit) {
        $dest = Join-Path $skillsDir $skill.Name
        if (Test-Path $dest) {
            if (-not (Test-Path (Join-Path $dest $KitMarker))) {
                Warn "Ja existe uma skill sua chamada '$($skill.Name)'; mantive a sua"
                continue
            }
            Remove-Item $dest -Recurse -Force
        }
        Copy-Item $skill.FullName $dest -Recurse
        [IO.File]::WriteAllText((Join-Path $dest $KitMarker), "Instalada pelo dev-setup e substituida a cada execucao. Para editar, copie com outro nome.`r`n")
        $count++
    }
    Write-Host "$count skills instaladas em $skillsDir"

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
    [IO.File]::WriteAllText($md, $text + "`r`n", (New-Object Text.UTF8Encoding $false))
    Write-Host "Regras do dev-setup gravadas em $md"
}

try {
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) { throw 'Rode como administrador (use o setup-windows.bat)' }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { throw 'winget nao encontrado: instale o "App Installer" pela Microsoft Store' }
    if ($NodeMajors -notcontains $NodeDefault) { throw "NodeDefault ($NodeDefault) precisa estar em NodeMajors" }
    New-Item -ItemType Directory -Force $Temp | Out-Null

    Install-Php
    Install-Node
    Install-Pnpm
    Install-MariaDB
    Install-Python
    Install-ClaudeCode
    Install-ClaudeKit

    Send-EnvironmentChange
    Update-SessionEnv
    $ourPhp = Join-Path (Join-Path $PhpRoot $PhpBranch) 'php.exe'
    $others = @(Get-Command php.exe -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -ne $ourPhp })
    foreach ($o in $others) { Warn "Outro php.exe no PATH: $($o.Source) (pode ser vulneravel; remova se nao usar)" }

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
    Write-Host '  Claude:  abra o terminal na pasta de qualquer projeto e digite claude'
    Write-Host "           as skills ($ClaudeHome\skills) e as regras ($ClaudeHome\CLAUDE.md) ja vem carregadas"
} catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
