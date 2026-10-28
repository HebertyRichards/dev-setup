# dev-setup

Ambiente de desenvolvimento local que espelha a hospedagem da Hostinger, com um script para Windows e outro para Linux.

| Componente | Versão | Por quê |
|---|---|---|
| PHP + Composer | 8.4 (padrão), com mínimo corrigido | Sem as falhas CVE-2026-109618/109619 ([aviso do NCSC](https://www.ncsc.gov.uk/news/critical-security-issue-affecting-php)) |
| Node.js | 22, 24 e 26 via nvm (padrão **24**) | A Hostinger lista no máximo a 24 para apps Node |
| pnpm | standalone (última, hoje 12.x) | Substitui o npm e vale para todas as versões do Node |
| MariaDB | da distro / winget | Compatível com o MySQL da Hostinger |

Versões mínimas aceitas do PHP (o script para com erro abaixo disso): **8.2.35, 8.3.36, 8.4.27, 8.5.12**.

## Arquivos

| Arquivo | Para quê |
|---|---|
| `setup-windows.bat` | Ponto de entrada no Windows: pede admin (UAC) e chama o `.ps1` |
| `setup-windows.ps1` | Faz a instalação no Windows |
| `setup-linux.sh` | Faz a instalação no Linux |
| `.gitattributes` | Mantém o `.sh` com quebra de linha LF (com CRLF ele não roda no Linux) |

---

## Windows

### Requisitos
- Windows 10/11 com **winget** (vem no "App Installer" da Microsoft Store)
- Conta de administrador
- Porta **3306** livre (pare XAMPP/MySQL antes)

### Instalar
Dê um duplo clique em `setup-windows.bat` e aceite o UAC. Ou rode num terminal:

```bat
setup-windows.bat
setup-windows.bat -PhpBranch 8.5 -NodeDefault 26
```

Durante a instalação, o script pode fazer duas perguntas:
1. Se encontrar o **Node instalado pelo MSI oficial**, pergunta se pode removê-lo (o nvm-windows não funciona junto com ele).
2. A **senha do root do MariaDB** (só na primeira instalação).

No final, **abra um terminal novo** para o PATH atualizado valer.

### Parâmetros

| Parâmetro | Padrão | Efeito |
|---|---|---|
| `-PhpBranch` | `8.4` | Ramo do PHP: `8.2`, `8.3`, `8.4` ou `8.5` |
| `-NodeDefault` | `24` | Versão do Node ativa depois da instalação |
| `-NodeMajors` | `22,24,26` | Versões instaladas (só chamando o `.ps1` direto no PowerShell) |
| `-PhpRoot` | `C:\php` | Pasta base do PHP |
| `-RemoveMsiNode` | desligado | Remove o Node do MSI sem perguntar |

Para rodar sem nenhuma pergunta (automação), use um PowerShell como admin:

```powershell
$env:MARIADB_ROOT_PASSWORD = 'sua-senha'
.\setup-windows.ps1 -RemoveMsiNode
```

### O que acontece, passo a passo
1. **PHP**: baixa a última build NTS x64 do ramo em `downloads.php.net`, confere o SHA256 e extrai em `C:\php\8.4`. Instala o Visual C++ 2015-2022 se estiver faltando.
2. **php.ini**: é gerado a partir do `php.ini-development`, com estas extensões ativas: curl, fileinfo, gd, intl, mbstring, mysqli, openssl, pdo_mysql, sodium e zip.
3. **Composer**: `composer.phar` (SHA256 conferido) e `composer.bat` ficam na mesma pasta do PHP.
4. **PATH do PHP**: `C:\php\8.4` entra **no começo** do PATH da máquina, para ganhar de PHPs antigos (XAMPP etc.). O script avisa se achar outro `php.exe`.
5. **Node**: se houver Node do MSI, o script anota os pacotes globais do npm e o remove. Depois instala o **nvm-windows** pelo winget e a última versão de cada linha (22, 24 e 26), conforme o `nodejs.org`.
6. **pnpm**: instala o standalone pelo winget, define `PNPM_HOME=%LOCALAPPDATA%\pnpm` e põe `%LOCALAPPDATA%\pnpm\bin` no PATH do usuário. Os globais que existiam no npm são reinstalados com `pnpm add -g`.
7. **MariaDB**: instala pelo winget como serviço `MariaDB` na porta 3306, com cache InnoDB de 256 MB (leve). A senha temporária de instalação é trocada pela sua, que vai pela entrada padrão e não aparece em log. O banco fica limitado a `bind-address=127.0.0.1`.

### Onde as coisas ficam

| O quê | Onde |
|---|---|
| PHP, php.ini, Composer | `C:\php\8.4\` |
| Versões do Node | `%LOCALAPPDATA%\nvm\v<versão>\` |
| Node ativo (link do nvm) | `C:\nvm4w\nodejs\` |
| Globais do pnpm | `%LOCALAPPDATA%\pnpm\bin\` |
| MariaDB | `C:\Program Files\MariaDB 13.0\` (config em `data\my.ini`) |

### Uso no dia a dia
```bat
nvm list                 :: versões instaladas
nvm use 22               :: troca a versão (o nvm-windows pode pedir UAC)
pnpm install             :: no lugar de npm install
pnpm add express         :: no lugar de npm install express
pnpm add -g <pacote>     :: global, vale para todas as versões do Node
php -S localhost:8000    :: servidor PHP local
mariadb -u root -p
```

### Desinstalar
```bat
:: terminal COMO ADMIN
winget uninstall CoreyButler.NVMforWindows
winget uninstall MariaDB.Server
rmdir /s /q C:\php

:: terminal SEM admin (o winget instalou o pnpm no escopo do usuário e recusa remover como admin)
winget uninstall pnpm.pnpm
```
Depois tire do PATH as entradas `C:\php\8.4`, `...\MariaDB 13.0\bin` e `%LOCALAPPDATA%\pnpm\bin`, e apague a variável `PNPM_HOME`.

---

## Linux

### Distros suportadas

| Família | Versões | De onde vem o PHP |
|---|---|---|
| Ubuntu | 22.04, 24.04 | PPA `ondrej/php` (o 26.04 ainda não é suportado pelo PPA; o script avisa e para) |
| Debian | 11, 12, 13 | `packages.sury.org` |
| AlmaLinux / Rocky / RHEL | 8, 9, 10 | EPEL + Remi (`dnf module enable php:remi-8.4`) |
| Fedora | atual | PHP do próprio Fedora (o `PHP_BRANCH` é ignorado) |

Por que não usar o PHP da distro: as distros aplicam a correção sem mudar o número da versão. Assim, o script não teria como provar que a versão instalada está corrigida.

### Instalar
```bash
bash setup-linux.sh                    # usuário normal: pede sudo/doas só quando precisa
sudo bash setup-linux.sh               # também funciona; o Node vai para quem chamou o sudo
PHP_BRANCH=8.5 bash setup-linux.sh     # outro ramo do PHP
NODE_DEFAULT=26 bash setup-linux.sh    # outra versão padrão do Node
NODE_MAJORS="22 24" bash setup-linux.sh
```

Se você estiver logado como root (comum em VPS), o nvm e o pnpm ficam no `/root`. No final, rode `source ~/.bashrc` ou abra um terminal novo.

### O que acontece, passo a passo
1. **PHP**: adiciona o repositório certo para a distro e instala cli, mysql, curl, mbstring, xml, zip, gd, intl e bcmath. Fixa `php` no ramo escolhido (`update-alternatives`) e confere a versão mínima corrigida.
2. **Mitigação extra**: cria o `99-dev-setup.ini` com `session.upload_progress.enabled = 0` em todas as pastas `conf.d` do PHP.
3. **Composer**: instala em `/usr/local/bin/composer`, com SHA256 conferido.
4. **MariaDB**: instala o `mariadb-server`, cria o `99-dev-setup.cnf` com `bind-address = 127.0.0.1` e ativa o serviço. Sem systemd (WSL antigo, container), ele avisa para iniciar à mão.
5. **Node**: instala o nvm v0.40.8 **no seu usuário** e as versões 22, 24 e 26, com `nvm alias default 24`.
6. **pnpm**: usa o instalador oficial `get.pnpm.io`, que confere a assinatura e roda `pnpm setup`. Esse comando grava o `PNPM_HOME` no `.bashrc`/`.zshrc`.

### Uso no dia a dia
```bash
nvm use 22               # troca a versão do Node
pnpm install             # no lugar de npm install
sudo mariadb             # root entra pelo usuário do sistema (sem senha)
php -S localhost:8000
```

### Desinstalar (Debian/Ubuntu, ramo 8.4)
```bash
sudo apt remove 'php8.4-*' mariadb-server
sudo rm /usr/local/bin/composer
rm -rf ~/.nvm "$PNPM_HOME"          # PNPM_HOME costuma ser ~/.local/share/pnpm
# depois tire as linhas do nvm e do pnpm do ~/.bashrc (ou ~/.zshrc)
```

---

## Ligando com a Hostinger

| Local | Hostinger |
|---|---|
| MariaDB local | MySQL do hPanel (a hospedagem web/cloud só oferece MySQL; MongoDB e Redis só no VPS) |
| `pnpm-lock.yaml` no projeto | A Hostinger detecta pnpm pelo lockfile ([docs](https://www.hostinger.com/support/how-to-deploy-monorepos-with-npm-yarn-or-pnpm-on-hostinger/)) |
| `"packageManager": "pnpm@<versão>"` | Fixa a versão do pnpm usada no deploy |
| `"engines": { "node": "24.x" }` | A Hostinger escolhe a versão do Node por aqui (aceita 18, 20, 22 e 24) |
| PHP 8.4 local | Escolha o mesmo ramo no hPanel e confira com `phpinfo()` que o patch é corrigido |

Crie banco e usuário igual ao hPanel, para o código usar as mesmas credenciais nos dois lugares:

```bash
# Windows: mariadb -u root -p -e "..."   |   Linux: sudo mariadb -e "..."
CREATE DATABASE app;
CREATE USER 'app'@'localhost' IDENTIFIED BY 'troque-isto';
GRANT ALL ON app.* TO 'app'@'localhost';
```

Deixe host, banco, usuário e senha em variáveis de ambiente. O código continua o mesmo; só os valores mudam entre local e produção.

---

## Segurança
- Os downloads são conferidos: SHA256 no PHP e no Composer, hash do winget nos pacotes do Windows e assinatura no instalador do pnpm.
- O PHP abaixo da versão corrigida é recusado, tanto antes de instalar quanto depois.
- `session.upload_progress.enabled = 0` é a mitigação que o PHP recomendou em 23/10/2026 para a CVE-2026-115560, que ainda não tem versão corrigida.
- O MariaDB só aceita conexões de `127.0.0.1`. Para acesso remoto, troque o `bind-address`.

## Status dos testes
- **Windows 10 22H2 (PowerShell 5.1), em 27/10/2026**: instalação completa, segunda execução sem duplicar nada, troca entre Node 22, 24 e 26, pnpm e seus globais nas três versões, e PHP (PDO) e Node (mysql2) gravando no MariaDB. Também a reversão completa.
- **Linux**: só passou na checagem de sintaxe (`bash -n`). Teste numa VM ou VPS antes de usar em algo importante.
