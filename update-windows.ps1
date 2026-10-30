<#
  Atualiza o dev-setup: baixa a versao nova do repositorio (git pull) e roda o setup de novo.
  O setup confere cada peca e so muda o que o kit novo pede (skills e regras do Claude,
  versoes minimas, pecas novas). O que ja esta em dia fica como esta.

  Rode pelo update-windows.bat (duplo clique). As opcoes do setup passam adiante:
    update-windows.bat -PhpBranch 8.5 -SkipT3Code
  Roda como usuario normal: o git pull nao precisa de admin; so o setup pede (janela do UAC).
#>
$ErrorActionPreference = 'Stop'
$RepoDir = $PSScriptRoot
$SetupArgs = $args

function Step([string]$Msg) { Write-Host "`n==> $Msg" -ForegroundColor Cyan }

# O git escreve progresso no stderr, e no PowerShell 5.1 isso viraria erro com 'Stop'
function Invoke-Git {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $out = @(& git.exe -C $RepoDir @args 2>&1 | ForEach-Object { "$_" }) }
    finally { $ErrorActionPreference = $old }
    [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Out = $out }
}

function Update-Repo {
    Step 'Baixando a versao nova do dev-setup (git pull)'
    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
        throw 'Git nao encontrado. Instale com: winget install --id Git.Git -e (depois abra um terminal novo)'
    }
    # Exige que este script esteja no repositorio: um ZIP extraido dentro de outro repo nao puxa o repo errado
    if (-not (Invoke-Git ls-files --error-unmatch update-windows.ps1).Ok) {
        throw ('Esta pasta nao veio de um "git clone" (foi baixada em ZIP?). Baixe o ZIP de novo e ' +
            'rode o setup-windows.bat, ou clone com Git para atualizar com este comando (README, secao 4).')
    }
    $before = (Invoke-Git rev-parse HEAD).Out[0]
    $pull = Invoke-Git pull --ff-only
    $pull.Out | ForEach-Object { Write-Host "  $_" }
    if (-not $pull.Ok) {
        throw ('O git pull nao conseguiu atualizar, e nada foi mudado na maquina. Causas comuns: ' +
            'um arquivo desta pasta foi editado e tambem mudou no repositorio (git status mostra qual), ' +
            'falta de internet ou falta de acesso ao repositorio.')
    }
    $after = (Invoke-Git rev-parse HEAD).Out[0]
    if ($before -eq $after) {
        Write-Host 'Ja estava na versao mais nova. O setup roda mesmo assim, para conferir a maquina.'
    } else {
        Write-Host 'O que mudou:'
        (Invoke-Git log --oneline --no-decorate "$before..$after").Out | ForEach-Object { Write-Host "  $_" }
    }
}

# Abre o setup NOVO numa janela de administrador e espera ela fechar
function Invoke-Setup {
    Step 'Aplicando na maquina (o setup abre numa janela de administrador)'
    $params = @{ FilePath = (Join-Path $RepoDir 'setup-windows.bat'); Verb = 'RunAs'; Wait = $true; PassThru = $true }
    if ($SetupArgs.Count) { $params.ArgumentList = $SetupArgs }
    $p = Start-Process @params
    if ($p.ExitCode -ne 0) { throw "O setup terminou com erro (codigo $($p.ExitCode)). Veja a mensagem na janela dele." }
}

try {
    Update-Repo
    Invoke-Setup
    Step 'Atualizacao concluida'
} catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
