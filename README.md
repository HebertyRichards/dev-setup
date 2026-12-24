# dev-setup

> **Em resumo:** este projeto prepara o seu computador para rodar sites e sistemas do jeito que eles rodam na Hostinger, e deixa o Claude Code pronto com skills de segurança, banco de dados e design, mais o T3 Code, uma janela para conversar com ele. Você roda **um arquivo**, ele instala tudo sozinho e, no final, mostra o que foi feito. Não precisa ser programador para usar.

---

## Índice
1. [O que é isso? (panorama)](#1-o-que-é-isso-panorama)
2. [As peças, explicadas sem jargão](#2-as-peças-explicadas-sem-jargão)
3. [Antes de começar](#3-antes-de-começar)
4. [Passo 1: baixar o projeto (clonar)](#4-passo-1-baixar-o-projeto-clonar)
5. [Passo 2: rodar no Windows](#5-passo-2-rodar-no-windows)
6. [Passo 2: rodar no Linux](#6-passo-2-rodar-no-linux)
7. [Passo 3: conferir se deu certo](#7-passo-3-conferir-se-deu-certo)
8. [Usando no dia a dia](#8-usando-no-dia-a-dia)
9. [Claude Code com skills prontas](#9-claude-code-com-skills-prontas)
10. [T3 Code: o Claude numa janela, com projetos e conversas](#10-t3-code-o-claude-numa-janela-com-projetos-e-conversas)
11. [Ligando com a Hostinger](#11-ligando-com-a-hostinger)
12. [Deu problema? Peça ajuda ao Claude](#12-deu-problema-peça-ajuda-ao-claude)
13. [Desinstalar](#13-desinstalar)
14. [Segurança](#14-segurança)
15. [Dicionário rápido](#15-dicionário-rápido)

---

## 1. O que é isso? (panorama)

Pense na Hostinger como o **restaurante** onde o seu site fica aberto ao público. Este projeto monta uma **cozinha de treino** no seu computador, com os mesmos fogões e utensílios do restaurante. Assim você testa tudo em casa antes de servir para os clientes.

Na prática, ele instala estas coisas e já deixa tudo configurado e conversando entre si:

- **PHP**, a linguagem de sites como WordPress e Laravel;
- **Node.js**, para sistemas e sites em JavaScript;
- **pnpm**, que baixa as "peças" que os projetos usam;
- **MariaDB**, o banco de dados onde o site guarda as informações;
- **PostgreSQL** e **Redis**, para projetos que usam esses dois (na Hostinger, só no VPS);
- **Claude Code**, o assistente que programa com você no terminal, já com **38 skills** e regras de segurança e design (veja a [seção 9](#9-claude-code-com-skills-prontas));
- **Python**, que roda as ferramentas dessas skills;
- **T3 Code**, uma janela para conversar com o Claude Code sem depender do terminal, com os projetos e as conversas numa lista ao lado (veja a [seção 10](#10-t3-code-o-claude-numa-janela-com-projetos-e-conversas)).

Se você pedir, o setup instala também o **Docker**: `setup-windows.bat -WithDocker` no Windows ([seção 5](#5-passo-2-rodar-no-windows)) ou `WITH_DOCKER=1` no Linux ([seção 6](#6-passo-2-rodar-no-linux)).

Existem duas versões do instalador, uma para cada sistema:
- **Windows**: o arquivo `setup-windows.bat` (é só dar dois cliques);
- **Linux**: o arquivo `setup-linux.sh` (roda com um comando no terminal).

Para atualizar depois, há um comando que baixa a versão nova e já aplica no computador: `update-windows.bat` ou `update-linux.sh` ([seção 8](#atualizar-o-dev-setup-um-comando)).

---

## 2. As peças, explicadas sem jargão

| Peça | O que é, no popular | Versão |
|---|---|---|
| **PHP** | A "língua" que roda muitos sites no servidor (WordPress, Laravel, lojas). | 8.4, em uma versão **sem as falhas de segurança** de outubro/2026 |
| **Composer** | O "entregador de peças" do PHP: baixa as bibliotecas que um projeto PHP precisa. | a mais nova |
| **Node.js** | Outro "motor", que roda JavaScript fora do navegador (APIs, sites em Next/Nuxt). | 22, 24 e 26 (a **24** fica ligada por padrão) |
| **nvm** | Uma "caixa de marchas" do Node: deixa várias versões instaladas e você escolhe qual usar. | — |
| **pnpm** | O "entregador de peças" do Node. Usamos ele **no lugar do npm** porque é mais rápido e gasta menos disco. | a mais nova (hoje 12.x) |
| **MariaDB** | O banco de dados: um "arquivo gigante e organizado" onde o site guarda usuários, pedidos etc. É compatível com o MySQL da Hostinger. | a da distro / do winget |
| **PostgreSQL** | Outro banco de dados, concorrente do MySQL/MariaDB. Só faz falta se o projeto for publicado com ele. | 18 no Windows / o da distro no Linux |
| **Redis** | Uma "memória rápida" para cache, filas e sessões. O Redis não tem versão oficial para Windows, então lá o setup instala o **Memurai Developer**, compatível com ele. | Memurai 4.1.12 (= Redis 7.2) no Windows / o da distro no Linux (no Fedora e no Alma/Rocky 10, o Valkey, compatível) |
| **Claude Code** | O assistente de programação que roda no terminal: você pede em português e ele escreve, revisa e explica o código. | a mais nova |
| **Skills do Claude** | "Manuais de especialista" que o Claude consulta sozinho quando o assunto aparece: segurança, banco de dados, design etc. | 38 skills (lista na seção 9) |
| **Python** | Roda as pequenas ferramentas que vêm junto com as skills. | 3.14 no Windows / o da distro no Linux |
| **T3 Code** | Uma "janela de conversa" para o Claude Code, parecida com um app de mensagens: cada projeto tem as suas conversas, e você troca de uma para outra com um clique. Por baixo continua sendo o Claude Code, com as mesmas skills e regras. | a mais nova (hoje 0.1.x, versão inicial) |
| **GitHub CLI (`gh`)** | Deixa o Claude criar o repositório **privado** do projeto no GitHub e enviar o código, sem você abrir o site do GitHub. | a mais nova |
| **Docker** (opcional) | Roda programas em "caixas" isoladas, os contêineres. Só faz falta em projeto que traz um `compose.yaml` ou um `Dockerfile`. No Windows é o Docker Desktop, que usa o WSL2 (um Linux que o próprio Windows roda por dentro). | a mais nova |
| **MCP da Hostinger** | A "ponte" oficial entre o Claude e a sua conta da Hostinger. O setup liga **só a parte de hospedagem**: o Claude cria sites de demonstração e publica a partir do GitHub, mas não consegue comprar nada, mexer em domínio nem em DNS. | 6.11.0 (fixa; sobe com o kit) |

Por que a 24 é o padrão: ela é a versão mais nova que a Hostinger aceita hoje para apps Node. A 26 fica instalada para você testar o futuro.

<details>
<summary>Detalhes técnicos: versões mínimas do PHP</summary>

O script **recusa** instalar um PHP abaixo destas versões, que corrigem as falhas CVE-2026-109618/109619 ([aviso do NCSC](https://www.ncsc.gov.uk/news/critical-security-issue-affecting-php)): **8.2.35, 8.3.36, 8.4.27 e 8.5.12**.
</details>

---

## 3. Antes de começar

**Em resumo:** você precisa de internet, de uma senha de administrador do computador e de uns 15 minutos.

**Windows**
- Windows 10 ou 11.
- Ser administrador do computador (o Windows vai pedir permissão na tela).
- O **winget**, que já vem no Windows atualizado. Para conferir, abra o "Prompt de Comando" e digite `winget --version`. Se aparecer um número, está ok; se não, instale o "Instalador de Aplicativo" pela Microsoft Store.
- Se você usa **XAMPP** ou outro MySQL antigo, desligue-o antes: ele ocupa a mesma "porta" (3306) e o setup para avisando a versão.
- Uns **10 GB livres** no disco: o setup ocupa cerca de 4 GB, e sobra espaço para os downloads e os projetos.
- Só para o Docker (opcional): Windows 10 **22H2** ou Windows 11 **23H2** ou mais novo, 8 GB de memória, mais 10 GB livres e a **virtualização ligada na BIOS**. Para conferir: Gerenciador de Tarefas, aba Desempenho, CPU, linha "Virtualização".

**Linux**
- Ubuntu 22.04/24.04, Debian 11/12/13, AlmaLinux/Rocky 8 a 10 ou Fedora.
- A senha do seu usuário (para o `sudo`).

### Já tem alguma peça instalada?
O setup **confere antes de instalar**. Se a peça já existe numa versão aceita, mesmo instalada por outro caminho, ele mostra "nada a fazer" e não mexe nela. Rodar de novo é seguro: só o que falta ou está desatualizado muda.

| Peça | Aceita a que já existe quando | Se não aceitar |
|---|---|---|
| PHP | é do ramo escolhido (8.4 por padrão) e da versão corrigida ou acima: 8.2.35, 8.3.36, 8.4.27 ou 8.5.12 | instala o próprio |
| Composer | o comando `composer` existe | instala |
| Banco de dados | MariaDB 10.11+ ou MySQL 8.4+ | para com erro dizendo a versão encontrada (não instala um segundo banco na mesma porta) |
| PostgreSQL | já existe um instalado ou a porta 5432 está em uso | instala; se der erro, só avisa e o resto continua |
| Redis | já existe um servidor na porta 6379 | instala; se der erro, só avisa e o resto continua |
| Node | o nvm já tem as versões pedidas | instala só as que faltam (o Node antigo do instalador MSI continua sendo oferecido para remoção) |
| pnpm | já existe o pnpm standalone | instala |
| Python | 3.10 ou mais novo | Windows: instala o 3.14; Linux: avisa |
| Claude Code | o comando `claude` existe | instala |
| Skills e regras | são iguais às do kit | copia só as que mudaram; o `CLAUDE.md` só é gravado se o bloco mudou |
| Docker (só se você pedir) | o comando `docker` ou o Docker Desktop já existe | instala; se der erro ou conflito, só avisa e o resto continua |
| T3 Code | já está instalado (ele se atualiza sozinho) | instala; se der erro, só avisa e o resto do setup continua |

---

## 4. Passo 1: baixar o projeto (clonar)

**Em resumo:** "clonar" é baixar uma cópia do projeto que está no GitHub para o seu computador. Há dois jeitos: com o Git (recomendado, porque fica fácil atualizar depois) ou baixando um ZIP.

> **Já tem a pasta `dev-setup` no computador?** Então esta parte já está feita: pule direto para o Passo 2, no [Windows](#5-passo-2-rodar-no-windows) ou no [Linux](#6-passo-2-rodar-no-linux). Para atualizar uma pasta que já tem, use o [comando de atualizar](#atualizar-o-dev-setup-um-comando).

### Jeito A: com Git (recomendado)

1. **Instale o Git**, se ainda não tiver. Para saber, digite `git --version` no terminal: se aparecer um número, você já tem e pode ir para o item 2.
   - Windows: abra o "Prompt de Comando" e rode `winget install --id Git.Git -e`. Depois feche e abra o terminal de novo.
   - Linux: `sudo apt install git` (Ubuntu/Debian) ou `sudo dnf install git` (Fedora/Alma/Rocky).
2. **Escolha uma pasta** onde o projeto vai ficar (por exemplo, `Documentos`) e abra um terminal nela.
   - Dica no Windows: abra a pasta no Explorador de Arquivos, clique na barra de endereço, digite `cmd` e aperte Enter. O terminal já abre ali dentro.
3. **Clone:**
   ```bash
   git clone <URL-DO-REPOSITORIO>
   cd <nome-da-pasta-do-repositorio>/dev-setup
   ```
   Troque `<URL-DO-REPOSITORIO>` pelo endereço que aparece no botão verde **Code** do GitHub.

Para pegar atualizações no futuro, use o [comando de atualizar](#atualizar-o-dev-setup-um-comando): ele faz o `git pull` e já aplica a novidade no computador.

### Jeito B: baixar o ZIP (sem Git)

1. No GitHub, clique no botão verde **Code** e depois em **Download ZIP**.
2. Clique com o botão direito no ZIP e escolha **Extrair tudo**.
3. Entre na pasta `dev-setup`.

---

## 5. Passo 2: rodar no Windows

**Em resumo:** dois cliques no `setup-windows.bat`, clicar **Sim** na janela de permissão e esperar. Leva de 2 a 10 minutos, dependendo da internet.

1. Dê **dois cliques** em `setup-windows.bat`.
2. O Windows pergunta *"Deseja permitir que este aplicativo faça alterações?"*. Clique em **Sim**. Isso é necessário porque ele instala programas.
   - Se aparecer *"O Windows protegeu o computador"*, é só porque o arquivo veio da internet. Clique em **Mais informações** e depois em **Executar assim mesmo**.
3. Uma janela preta mostra o progresso. Ela pode fazer **três perguntas**:
   - *"Remover agora? [s/N]"*: aparece se você já tinha o Node instalado do jeito antigo. Digite `s` e Enter. Os pacotes que você tinha instalado são refeitos com pnpm.
   - *"Escolha a senha do root do MariaDB"*: invente uma senha para o banco de dados e **anote**. Por segurança, o que você digita não aparece na tela.
   - *"Escolha a senha do usuario postgres (PostgreSQL)"*: a mesma coisa, para o outro banco.
4. No final aparece **"==> Pronto"** com um resumo. Aperte qualquer tecla para fechar.
5. **Abra um terminal novo** antes de usar. O terminal que já estava aberto não "enxerga" o que foi instalado.

**Quer o Docker também?** Abra o Prompt de Comando na pasta `dev-setup` e rode `setup-windows.bat -WithDocker`.
1. Na primeira vez, ele costuma pedir para **reiniciar o computador**. Reinicie e rode o mesmo comando de novo: o que já foi instalado não se repete.
2. No fim, abra o **Docker Desktop** no menu Iniciar e aceite a licença. Ele é grátis para uso pessoal, estudo e empresas com menos de 250 funcionários e menos de US$ 10 milhões por ano; fora disso, é pago.
3. Se faltar alguma coisa (Windows antigo, virtualização desligada), aparece um AVISO dizendo o que fazer, e o resto do setup continua.

Se aparecer **ERRO** em vermelho, veja a [seção 12](#12-deu-problema-peça-ajuda-ao-claude).

<details>
<summary>Detalhes técnicos: o que o script faz no Windows</summary>

1. **PHP**: baixa a última build NTS x64 do ramo em `downloads.php.net`, confere o SHA256 e extrai em `C:\php\8.4`. Instala o Visual C++ 2015-2022 se estiver faltando.
2. **php.ini**: é gerado a partir do `php.ini-development`, com estas extensões ativas: curl, fileinfo, gd, intl, mbstring, mysqli, openssl, pdo_mysql, sodium e zip. As do PostgreSQL (pgsql e pdo_pgsql) são ligadas também num `php.ini` antigo do setup.
3. **Composer**: `composer.phar` (SHA256 conferido) e `composer.bat` ficam na mesma pasta do PHP.
4. **PATH do PHP**: `C:\php\8.4` entra no começo do PATH da máquina, para ganhar de PHPs antigos (XAMPP etc.). O script avisa se achar outro `php.exe`.
5. **Node**: se houver Node do MSI, o script anota os pacotes globais do npm e o remove. Depois instala o nvm-windows pelo winget e a última versão de cada linha (22, 24 e 26), conforme o `nodejs.org`.
6. **pnpm**: se não houver um pnpm standalone, instala pelo instalador oficial (`get.pnpm.io/install.ps1`), que confere o checksum do programa. Não usa o winget porque o pacote `pnpm.pnpm` é só do usuário e o winget recusa instalá-lo de um terminal de administrador. Define `PNPM_HOME=%LOCALAPPDATA%\pnpm` e põe `%LOCALAPPDATA%\pnpm\bin` no PATH do usuário. Os globais que existiam no npm são reinstalados com `pnpm add -g`.
7. **MariaDB**: instala pelo winget como serviço `MariaDB` na porta 3306, com cache de 256 MB (leve). A senha temporária de instalação é trocada pela sua, que vai pela entrada padrão e não aparece em log. O banco fica limitado a `bind-address=127.0.0.1`.
8. **PostgreSQL**: instala o `PostgreSQL.PostgreSQL.18` pelo winget, sem o pgAdmin e o StackBuilder, como serviço `postgresql-x64-18` na porta 5432. A senha temporária é trocada pela sua, como no MariaDB, e o banco fica com `listen_addresses = 'localhost'`.
9. **Redis**: baixa o Memurai Developer 4.1.12 do site do fabricante, confere o SHA256 fixado no script e instala como serviço `Memurai` na porta 6379, sem abrir o firewall. O do winget (4.1.2) não é usado porque não tem a correção da [CVE-2025-49844](https://redis.io/blog/security-advisory-cve-2025-49844/). Instalar significa aceitar a licença dele: **só para desenvolvimento e teste, nunca em produção**. Ele também desliga sozinho depois de 10 dias seguidos ligado; reinicie o computador ou rode `Restart-Service Memurai` como administrador.
10. **Python**: se não houver um `python.exe` de verdade (o de `WindowsApps` é só o atalho da Store), instala o `Python.Python.3.14` pelo winget, com o Python no PATH.
11. **Claude Code**: se o comando `claude` não existir, baixa o instalador oficial (`claude.ai/install.ps1`), que confere o SHA256 do programa e instala em `%USERPROFILE%\.local\bin`. Avisa se faltar o Git.
12. **Skills e regras**: copia `claude\skills\*` para `%USERPROFILE%\.claude\skills\` e grava o bloco de `claude\CLAUDE.md` no `%USERPROFILE%\.claude\CLAUDE.md`. Detalhes na [seção 9](#9-claude-code-com-skills-prontas).
13. **T3 Code**: instala o `T3Tools.T3Code` pelo winget, que confere o SHA256 do instalador, e desliga as estatísticas de uso (variável de usuário `T3CODE_TELEMETRY_ENABLED=false`, só se ainda não existir). Se falhar, aparece um AVISO e o resto continua instalado. Depois, o próprio app se atualiza.
14. **Docker Desktop** (só com `-WithDocker`): confere a versão do Windows, a virtualização, a memória, o disco e o serviço Servidor. Instala o WSL (`Microsoft.WSL`, no mínimo 2.1.5) pelo winget e liga o recurso `VirtualMachinePlatform`, sem reiniciar sozinho. Se ninguém usava o WSL antes, cria o `%USERPROFILE%\.wslconfig` com limite de 4 GB de memória. Depois instala o `Docker.DockerDesktop` pelo winget com o WSL2, sem os contêineres Windows e sem aceitar a licença por você.

**Onde as coisas ficam**

| O quê | Onde |
|---|---|
| PHP, php.ini, Composer | `C:\php\8.4\` |
| Versões do Node | `%LOCALAPPDATA%\nvm\v<versão>\` |
| Node ativo (link do nvm) | `C:\nvm4w\nodejs\` |
| Globais do pnpm | `%LOCALAPPDATA%\pnpm\bin\` |
| MariaDB | `C:\Program Files\MariaDB 13.0\` (config em `data\my.ini`) |
| PostgreSQL | `C:\Program Files\PostgreSQL\18\` (dados e config em `data\`) |
| Redis (Memurai) | `C:\Program Files\Memurai\` (config em `memurai.conf`) |
| Claude Code | `%USERPROFILE%\.local\bin\claude.exe` |
| Skills e regras do Claude | `%USERPROFILE%\.claude\skills\` e `%USERPROFILE%\.claude\CLAUDE.md` |
| Docker Desktop (se você pediu) | `C:\Program Files\Docker\Docker\` (limite de memória em `%USERPROFILE%\.wslconfig`) |
| Dados do T3 Code (projetos criados nele, conversas sem projeto) | `%USERPROFILE%\.t3\` |

**Opções** (rodando pelo terminal: `setup-windows.bat -PhpBranch 8.5`)

| Opção | Padrão | Efeito |
|---|---|---|
| `-PhpBranch` | `8.4` | Ramo do PHP: `8.2`, `8.3`, `8.4` ou `8.5` |
| `-NodeDefault` | `24` | Versão do Node ativa depois da instalação |
| `-NodeMajors` | `22,24,26` | Versões instaladas (só chamando o `.ps1` direto no PowerShell) |
| `-PhpRoot` | `C:\php` | Pasta base do PHP |
| `-ClaudeHome` | `%USERPROFILE%\.claude` | Onde ficam as skills e o `CLAUDE.md`. Use se a conta de administrador for outra pessoa e as skills precisarem ir para o seu usuário |
| `-RemoveMsiNode` | desligado | Remove o Node antigo sem perguntar |
| `-SkipPostgres` | desligado | Não instala o PostgreSQL |
| `-SkipRedis` | desligado | Não instala o Redis (Memurai) |
| `-SkipT3Code` | desligado | Não instala o T3 Code |
| `-SkipLogins` | desligado | Não pergunta pelos logins do Claude, do GitHub e da Hostinger |
| `-WithDocker` | desligado | Instala também o Docker Desktop (com o WSL2) |

Para rodar sem nenhuma pergunta (automação), use um PowerShell como admin:
```powershell
$env:MARIADB_ROOT_PASSWORD = 'sua-senha'
$env:POSTGRES_PASSWORD = 'outra-senha'
.\setup-windows.ps1 -RemoveMsiNode
```
</details>

---

## 6. Passo 2: rodar no Linux

**Em resumo:** abrir o terminal na pasta, rodar um comando, digitar a sua senha quando pedir e esperar.

1. Abra o terminal na pasta `dev-setup`.
2. Rode:
   ```bash
   bash setup-linux.sh
   ```
3. Quando pedir **senha** (`[sudo] password`), digite a senha do seu usuário. É normal **não aparecer nada** enquanto você digita; digite e aperte Enter.
4. No final aparece **"==> Pronto"** com um resumo.
5. Rode `source ~/.bashrc` ou abra um terminal novo.

Também funciona com `sudo bash setup-linux.sh`: o Node fica instalado para o seu usuário, não para o root. Se você entrar como root (comum em VPS), o Node fica no `/root`.

<details>
<summary>Detalhes técnicos: o que o script faz no Linux</summary>

**De onde vem o PHP em cada distro**

| Família | Versões | Origem |
|---|---|---|
| Ubuntu | 22.04, 24.04 | PPA `ondrej/php` (o 26.04 ainda não é suportado pelo PPA; o script avisa e para) |
| Debian | 11, 12, 13 | `packages.sury.org` |
| AlmaLinux / Rocky / RHEL | 8, 9, 10 | EPEL + Remi (`dnf module enable php:remi-8.4`) |
| Fedora | atual | PHP do próprio Fedora (o `PHP_BRANCH` é ignorado) |

Por que não usar o PHP da distro: as distros aplicam a correção sem mudar o número da versão. Assim, o script não teria como provar que a versão instalada está corrigida.

**Passos**
1. **PHP**: instala cli, mysql, curl, mbstring, xml, zip, gd, intl e bcmath (e pgsql, junto com o PostgreSQL). Fixa `php` no ramo escolhido (`update-alternatives`) e confere a versão mínima corrigida.
2. **Mitigação extra**: cria o `99-dev-setup.ini` com `session.upload_progress.enabled = 0` em todas as pastas `conf.d` do PHP.
3. **Composer**: instala em `/usr/local/bin/composer`, com SHA256 conferido.
4. **MariaDB**: instala o `mariadb-server`, cria o `99-dev-setup.cnf` com `bind-address = 127.0.0.1` e ativa o serviço. Sem systemd (WSL antigo, container), ele avisa para iniciar à mão.
5. **PostgreSQL**: instala o da distro (no Alma/Rocky/RHEL 8 e 9, o módulo `postgresql:16`, porque o padrão é antigo). No `dnf`, também cria a pasta de dados, com senha (`scram-sha-256`) nas conexões por `127.0.0.1`. Já vem só local.
6. **Redis**: `redis-server` no Ubuntu/Debian e `redis` no Alma/Rocky/RHEL 8 e 9 (módulos `redis:6` e `redis:7`). O Fedora e o Alma/Rocky/RHEL 10 trocaram o Redis pelo **Valkey**, compatível: o comando lá é `valkey-cli`. Já vem só local.
7. **Node**: instala o nvm v0.40.8 no seu usuário e as versões 22, 24 e 26, com `nvm alias default 24`.
8. **pnpm**: usa o instalador oficial `get.pnpm.io`, que confere a assinatura e roda `pnpm setup`. Esse comando grava o `PNPM_HOME` no `.bashrc`/`.zshrc`.
9. **Python**: o pacote `python3` entra junto com as ferramentas básicas (curl, git etc.).
10. **Claude Code e skills**: rodam no seu usuário, não no root. Se o `claude` não existir, usa o instalador oficial (`claude.ai/install.sh`), que confere o SHA256 e instala em `~/.local/bin`. Depois copia as skills para `~/.claude/skills/` e grava o bloco de regras no `~/.claude/CLAUDE.md` ([seção 9](#9-claude-code-com-skills-prontas)).
11. **T3 Code**: lê a versão mais nova no `latest-linux.yml` da página oficial de releases, baixa o app e confere o SHA-512 dele antes de instalar. No Ubuntu/Debian, instala o pacote `.deb` (comando `t3code`). No Fedora/Alma/Rocky, instala o AppImage em `~/.local/bin/t3code`, com atalho no menu e a `fuse-libs`, de que ele precisa. Depois desliga as estatísticas de uso com `export T3CODE_TELEMETRY_ENABLED=false` no `~/.bashrc` (ou `~/.zshrc`), só se a variável ainda não estiver lá. Se algo falhar, só avisa.
12. **Docker** (só com `WITH_DOCKER=1`): adiciona o repositório oficial `download.docker.com` depois de conferir a digital da chave de assinatura, instala o Docker Engine com o Compose, ativa o serviço e testa com o `hello-world`. No Alma/Rocky usa o repositório do CentOS, porque o Docker não lista essas duas distros. Não remove nada que já existia: se houver conflito com o Podman, avisa e pula. No fim, pergunta se você quer usar o `docker` sem `sudo`.

**Opções** (variáveis antes do comando)
```bash
PHP_BRANCH=8.5 bash setup-linux.sh       # outro ramo do PHP
NODE_DEFAULT=26 bash setup-linux.sh      # outra versão padrão do Node
NODE_MAJORS="22 24" bash setup-linux.sh  # instalar só algumas versões
CLAUDE_HOME=/outra/pasta bash setup-linux.sh  # onde vão as skills (padrão: ~/.claude)
SKIP_POSTGRES=1 bash setup-linux.sh      # não instala o PostgreSQL
SKIP_REDIS=1 bash setup-linux.sh         # não instala o Redis
SKIP_T3CODE=1 bash setup-linux.sh        # não instala o T3 Code
WITH_DOCKER=1 bash setup-linux.sh        # instala também o Docker
SKIP_LOGINS=1 bash setup-linux.sh        # não pergunta pelos logins (Claude, GitHub, Hostinger)
```
</details>

---

## 7. Passo 3: conferir se deu certo

**Em resumo:** abra um terminal **novo** e peça a versão de cada peça. Se todas responderem com um número, está tudo instalado.

```bash
php -v               # deve mostrar PHP 8.4.27 ou mais novo
composer --version
node -v              # deve mostrar v24...
pnpm -v
nvm list             # lista as versões do Node instaladas
python --version     # no Linux: python3 --version
claude --version
```

Para o banco de dados:
- Windows: `mariadb -u root -p` (pede a senha que você escolheu);
- Linux: `sudo mariadb`.

Se abrir um prompt `MariaDB [(none)]>`, está funcionando. Digite `exit` para sair.

Para o PostgreSQL (digite `\q` para sair):
- Windows: `psql -U postgres` (pede a senha que você escolheu);
- Linux: `sudo -u postgres psql`.

Para o Redis, a resposta certa é `PONG`:
- Windows: `memurai-cli ping`;
- Linux: `redis-cli ping` (ou `valkey-cli ping` no Fedora e no Alma/Rocky 10).

No PHP, a conexão com o Redis é pela biblioteca Predis (`composer require predis/predis`), que funciona igual no Windows e no Linux.

Para o Docker (se você pediu): `docker run --rm hello-world` deve mostrar "Hello from Docker!". No Windows, o Docker Desktop precisa estar aberto; no Linux, ponha `sudo` na frente se você não liberou o uso sem ele. Os bancos do setup já usam as portas 3306, 5432 e 6379; num contêiner, escolha outra, como `"127.0.0.1:5433:5432"`.

Para o T3 Code: procure **T3 Code** no menu Iniciar (Windows) ou no menu de aplicativos (Linux). Se a janela abrir, está instalado. Como usar está na [seção 10](#10-t3-code-o-claude-numa-janela-com-projetos-e-conversas).

---

## 8. Usando no dia a dia

**Em resumo:** no lugar de `npm`, use `pnpm`; para trocar a versão do Node, use `nvm use`.

```bash
pnpm install             # baixa as peças de um projeto Node (no lugar de "npm install")
pnpm add express         # adiciona uma peça ao projeto
pnpm add -g <pacote>     # instala uma ferramenta para todas as versões do Node
pnpm dev                 # roda o script "dev" do projeto (no lugar de "npm run dev")

nvm use 22               # troca para o Node 22 (no Windows pode pedir permissão)
nvm use 24               # volta para o padrão

composer install         # baixa as peças de um projeto PHP
php -S localhost:8000    # sobe um site PHP local em http://localhost:8000
```

### Atualizar o dev-setup (um comando)
Quando sair uma versão nova deste projeto (skills, regras, versões mínimas ou uma peça nova), um comando baixa a novidade e já aplica no computador:
- **Windows:** dois cliques em `update-windows.bat`. Ele mostra o que mudou e abre o setup numa janela de administrador (clique **Sim**). No fim, aperte uma tecla em cada janela para fechar.
- **Linux:** na pasta `dev-setup`, rode `bash update-linux.sh`.

O que ele faz:
1. **Baixa a versão nova** com `git pull` e lista o que mudou. Se já estava em dia, avisa e segue.
2. **Roda o setup de novo.** O setup confere cada peça e só mexe no que a versão nova pede: troca as skills que mudaram, regrava o bloco de regras, instala a peça nova. O que já está certo fica como está.

Bom saber:
- Precisa da pasta clonada com Git. Se você baixou em ZIP, baixe o ZIP da versão nova e rode o setup de novo (ou passe a usar o Git: [seção 4](#4-passo-1-baixar-o-projeto-clonar)).
- Se você editou um arquivo da pasta `dev-setup` e o mesmo arquivo mudou na versão nova, ele para **antes** de mexer no computador e avisa. Para personalizar sem esse problema, faça cópias fora da pasta (veja [Atualizar, personalizar e manter o que é seu](#atualizar-personalizar-e-manter-o-que-é-seu)).
- Usou opções no setup? Repita no comando de atualizar: `update-windows.bat -PhpBranch 8.5` ou `PHP_BRANCH=8.5 bash update-linux.sh`.
- Programa que já está numa versão aceita não é trocado por um mais novo. O Claude Code e o T3 Code se atualizam sozinhos.

<details>
<summary>Detalhes técnicos: como o comando de atualizar se protege</summary>

- O `git pull` usa `--ff-only`: só avança para a versão nova, sem misturar nem apagar nada seu. Se não der, o setup nem roda.
- Ele confere se a pasta é mesmo um clone deste projeto. Um ZIP extraído dentro de outro repositório Git não puxa o repositório errado.
- No Windows, o `git pull` roda como usuário normal e só o setup pede admin. No Linux, mesmo com `sudo`, o `git` roda como o seu usuário, e a pasta continua sendo sua.
- O `git pull` pode trocar o próprio arquivo de update enquanto ele roda. Por isso o `.bat` deixa tudo numa linha só e o `.sh` roda de dentro de uma função: os dois terminam sem ler o arquivo trocado. O setup que roda em seguida já é o da versão nova.
</details>

---

## 9. Claude Code com skills prontas

**Em resumo:** depois do setup, em **qualquer** pasta de projeto em que você abrir o terminal e digitar `claude`, ele já sabe as regras de segurança, banco de dados e design, e tem 38 skills à mão. Você não precisa chamar nenhuma: o Claude consulta a skill certa quando o assunto aparece. Se quiser forçar, peça pelo nome, por exemplo *"use a skill ship-gate antes de publicar"*.

As skills ficam na sua pasta de usuário (`~/.claude`), e não dentro de cada projeto. Por isso valem para todos os projetos, inclusive os que você ainda vai criar.

### Skills entram só quando o caso pede
Instalar não quer dizer que todas rodam o tempo todo. Uma skill não é um programa rodando em segundo plano: é um manual que o Claude abre **na mesma conversa** quando o pedido é daquele assunto.
- **Sempre:** as regras do `CLAUDE.md`. São texto e não fazem o Claude dar passos a mais.
- **Só no caso específico:** a skill e o verificador do assunto. Exemplos: pedir um login ou um formulário que grava no banco abre a skill de segurança e roda o scanner; criar uma página nova roda o verificador de celular; dizer "vou publicar" roda a revisão completa.
- **Recomendado, não executado:** fora desses casos, o Claude termina o pedido e, se valer a pena, sugere numa linha ("Quer que eu rode o verificador de segurança?"). Só roda se você aceitar.

Uma pergunta ou um ajuste pequeno de texto, cor ou CSS não abre skill nenhuma.

**Quanto pesa:** a lista das 38 skills ocupa cerca de 4 mil tokens e as regras cerca de 2 mil. Juntas, são uns 18% do que o Claude já carrega ao abrir. Uma skill aberta acrescenta em média 2 mil tokens, e um arquivo de linguagem do code-reviewer, uns 1,3 mil (só o da linguagem do projeto, e só numa revisão). O que encarece de verdade é o número de passos, porque cada passo relê a conversa inteira. O `/simplify` e os verificadores somam muitos passos, e por isso só rodam no caso certo.

### As regras que valem sempre
O setup grava um bloco de regras no `~/.claude/CLAUDE.md`, que o Claude lê no começo de toda conversa. O texto completo está em [`claude/CLAUDE.md`](claude/CLAUDE.md). Resumindo:
- skill e verificador só no caso específico; no resto, o Claude recomenda e espera você aceitar;
- ao começar um site ou sistema, o Claude oferece criar `docs/PRD.md` (o problema, as regras com critério de aceite, o plano e o que ficou de fora), `CONTEXT.md` (glossário), `AGENTS.md` (comandos, regras e o que nunca pode quebrar) e `docs/adr/` (decisões difíceis de desfazer, com as alternativas recusadas);
- a validação que protege é feita no servidor; o navegador só mostra e consome dados, sem nada sensível;
- SQL só com prepared statements, saída HTML escapada, CSRF nos formulários, senha com hash, cookies seguros e rate limit no login;
- cada usuário só vê o que é dele, e cada empresa (tenant) só vê os dados dela; o dono e a empresa vêm do login, nunca do link;
- o formulário não decide preço, desconto, papel (`role`) nem status: o servidor calcula, e só grava os campos permitidos;
- recuperação de senha com link de uso único que expira em 30 minutos; trocar a senha desconecta os outros aparelhos;
- se uma checagem de segurança der erro, a resposta é "não" (falha segura);
- nada de redirecionar para qualquer site, nem de buscar qualquer URL que o usuário mandar (open redirect, SSRF);
- cabeçalhos de proteção (CSP, anti-clickjacking), CORS com lista fechada e páginas de usuário logado fora do cache;
- bibliotecas com lockfile no Git e `pnpm audit`/`composer audit` antes de publicar;
- senhas e chaves só em variáveis de ambiente, fora do Git; o Claude nunca abre nem mostra o `.env`;
- mobile first: o site é pensado primeiro para o celular;
- nada de query dentro de loop (N+1); a escolha entre subquery e JOIN se faz pelo `EXPLAIN`;
- toda chamada a API externa tem tempo limite, novas tentativas e plano B;
- mudanças pequenas, sem inventar funções, e código encurtado só quando fica mais claro;
- mensagem de commit no padrão `tipo(área): resumo` (`feat`, `fix`, `docs`, `chore`...), e decisão difícil de desfazer registrada como ADR;
- antes de publicar: revisão de segurança e a sua aprovação.

### As 38 skills
| Para quê | Skills |
|---|---|
| Começar um projeto | `project-init` (começa com um interrogatório, uma pergunta por vez e com resposta sugerida: problema, quem usa, regras, dinheiro, dados pessoais, login, primeira entrega, PHP ou Node e plano da Hostinger; depois cria e confere `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` opcional, `docs/PRD.md`, `CONTEXT.md` e `docs/adr/` em qualquer linguagem, acha link quebrado e id de regra ou ADR citado que não existe, e cria cada ADR novo já numerado e no índice com o comando `adr`), `grill-with-docs` (confronta um plano com as regras de negócio e as decisões registradas), `hostinger-demo` (cria um site num endereço temporário da sua conta Hostinger pelo MCP oficial, publica o repositório do GitHub a cada push e confere o link no ar: HTTPS, fora do Google, `.env` e `.git` fechados) |
| O Claude trabalhar com cuidado | `karpathy-coder` (muda só o que foi pedido), `strict-api` (não inventa funções), `minimalist` (reaproveita antes de criar), `zero-hallucination-coder` (roteiro para funcionalidades grandes) |
| Entender o pedido | `grill-me` (pergunta até ficar claro), `fable-goal` (transforma uma explicação solta num pedido claro) |
| Segurança | `php-hostinger-security` (PHP seguro na hospedagem compartilhada, com verificador que aponta IDOR, mass assignment, SSRF, open redirect, token previsível, CORS, falta de CSP e de no-store), `secrets-guard` (senhas e chaves fora do Git e do navegador, sem abrir o `.env`), `ship-gate` (checklist antes de publicar), `code-reviewer` (revisão, com regras para PHP), `senior-backend` (APIs, login e proteção; a seção 10 tem as mesmas regras do kit em Node), `security-pen-testing` (auditoria OWASP, com roteiros de teste para cross-tenant, account takeover, cache poisoning e clickjacking), `dependency-auditor` (bibliotecas com falhas, lendo `pnpm-lock.yaml` e `composer.lock`), `skill-security-auditor` (confere skills novas antes de instalar) |
| Banco de dados e velocidade | `sql-database-assistant` (acha queries lentas ou perigosas), `database-designer` (tabelas e índices), `performance-profiler` (mede antes de mexer) |
| Visual | `impeccable` (desenha, critica e lapida interfaces sem cara de IA; `/impeccable audit` aponta os padrões genéricos), `mobile-first-design` (confere responsividade e "cara de template"), `ui-design-system` (cores, fontes e espaçamentos), `a11y-audit` (acessibilidade e contraste) |
| Texto sem cara de IA | `unslop` (reescreve tirando os vícios de texto de IA), `unslop-review` (só aponta, sem mudar), `unslop-file` (revisa um arquivo inteiro, com verificador), `unslop-commit` (mensagens de commit), `unslop-reasoning` (explicações e relatórios), `unslop-help` (resumo dos comandos). As checagens automáticas foram feitas para inglês |
| Vender para clientes | `client-site-demos` (demonstração do site do cliente a partir de um briefing, marcada como demo e fora do Google) |
| Histórico e versões | `changelog-generator` (confere se os commits seguem o padrão `feat:`/`fix:`/`docs:`/`chore:`, monta o `CHANGELOG.md` e sugere o número da próxima versão) |
| Revisão e entrega | `human-gate` (página para você aprovar), `red-green-proof` (prova que o bug foi corrigido), `code-tour` (explica o código), `full-page-screenshot` (print da página inteira), `session-handoff` (resumo para continuar em outra conversa), `write-a-skill` (cria skills e templates seus) |

Seis delas foram escritas para este kit (`php-hostinger-security`, `mobile-first-design`, `client-site-demos`, `project-init`, `secrets-guard`, `hostinger-demo`); as outras são cópias de repositórios públicos, sem os arquivos de teste. De onde vem cada uma e as licenças: [`claude/THIRD_PARTY.md`](claude/THIRD_PARTY.md).

### Atualizar, personalizar e manter o que é seu
- **Atualizar:** rode o [comando de atualizar](#atualizar-o-dev-setup-um-comando) (`update-windows.bat` ou `bash update-linux.sh`). Só as skills instaladas por ele e que mudaram são trocadas; arquivos que saíram do kit somem também da sua cópia.
- **Skills suas não são tocadas:** cada skill do setup tem um arquivo `.dev-setup` dentro. Se já existir uma skill sua com o mesmo nome, o setup mantém a sua e avisa.
- **Quer mudar uma skill do kit?** Copie a pasta com outro nome e mude a cópia. A original é substituída a cada execução.
- **Regras suas:** escreva no `~/.claude/CLAUDE.md` **fora** do bloco entre `<!-- dev-setup:inicio -->` e `<!-- dev-setup:fim -->`. Só esse bloco é reescrito.

---

## 10. T3 Code: o Claude numa janela, com projetos e conversas

**Em resumo:** o T3 Code é o Claude Code com cara de aplicativo de mensagens. Na lateral ficam as conversas, separadas por projeto; no meio, a conversa aberta. Você pede em português do mesmo jeito. Ele usa o mesmo login, as mesmas 38 skills e as mesmas regras, porque quem trabalha por baixo é o próprio Claude Code. É gratuito e de código aberto (licença MIT): você paga só o seu plano do Claude, e o uso conta no mesmo limite do terminal.

> **Versão inicial.** Os criadores avisam que o projeto está "bem no começo" e que pode ter bugs. Se algo travar, o `claude` no terminal ([seção 9](#9-claude-code-com-skills-prontas)) continua funcionando, com os mesmos projetos.

### Antes de abrir pela primeira vez
1. **Faça login no Claude Code.** Abra um terminal e rode:
   ```bash
   claude auth login
   ```
   O navegador abre para você entrar na sua conta do Claude (plano Pro ou superior). Se você já usa o `claude` no terminal, isso já está feito.
2. **Abra o T3 Code** pelo menu Iniciar (Windows) ou pelo menu de aplicativos (Linux). No Linux, também dá para digitar `t3code` no terminal.

### Primeira abertura: três telas rápidas
1. **Computadores:** o seu já vem marcado. É só continuar.
2. **Agentes:** ele confere se o Claude Code está instalado e com login. Se aparecer um botão de login, clique: abre um terminal com o comando pronto.
3. **Importar projetos:** ele lista as pastas em que você já usou o Claude Code, com as conversas dos últimos 30 dias. Marque as que quiser continuar no T3 Code, ou pule e adicione depois.

### Deixe ele pedir licença antes de agir (recomendado)
De fábrica, toda conversa nova começa em **Full access**: o Claude roda comandos e muda arquivos sem perguntar. Para quem está começando, é mais seguro ele pedir antes. Vá em **Settings → Threads → New threads → Permissions** e escolha **Auto-accept edits** ou **Supervised**.

| Modo | O que acontece |
|---|---|
| **Supervised** | Pede a sua aprovação antes de rodar comandos e antes de mudar arquivos. |
| **Auto-accept edits** | Muda arquivos sozinho, mas pode pedir aprovação para os comandos. |
| **Auto** | Uma revisão automática aprova o que é rotina e pergunta o resto. |
| **Full access** | Faz tudo sem perguntar. |

Para trocar o modo de uma conversa só, use o menu ao lado do modelo, embaixo da caixa de mensagem (atalho `Ctrl+Shift+A`). Quando o Claude pede aprovação, o pedido aparece na conversa. Aprove, ou recuse escrevendo o motivo, e ele ajusta o plano.

### Projeto e conversa, o básico
- **Projeto** é uma pasta do seu computador: o site, o sistema.
- **Conversa** (no app aparece como *thread*) é um pedido ou assunto dentro de um projeto. Abra uma conversa nova para cada tarefa separada, assim o Claude não mistura os assuntos.
- O app está em inglês, mas quase tudo passa pela **paleta de comandos**: aperte `Ctrl+K` e digite o que procura, como na busca do celular. Ela acha comandos, projetos e conversas.

### Como fazer cada coisa

| Quero... | Como |
|---|---|
| **Abrir um projeto que já está no computador** | `Ctrl+K` → **Add project** → **Local folder**. Digite ou navegue até a pasta (por exemplo `C:\Users\voce\Documents\meu-site` ou `~/projetos/meu-site`) e confirme. O projeto entra na lateral e abre uma conversa nova nele. |
| **Criar um projeto do zero** | `Ctrl+K` → **New project** → digite o nome (por exemplo "Barbearia Centro"). Ele cria a pasta `barbearia-centro` dentro de `~/.t3/projects`, já com Git, e abre uma conversa nela. Peça, por exemplo: *"comece um site de uma página para esta barbearia, mobile first"*. Prefere outra pasta, como Documentos? Crie a pasta vazia no Explorador de Arquivos e use **Local folder**. |
| **Baixar (clonar) um projeto do GitHub** | `Ctrl+K` → **Add project** → escolha o GitHub ou cole o endereço do repositório → escolha onde salvar. Dá para escrever o primeiro pedido enquanto ele baixa. |
| **Nova conversa no projeto em que estou** | `Ctrl+Shift+N`: abre direto no projeto atual. |
| **Nova conversa em outro projeto** | `Ctrl+N`: se você tiver mais de um projeto, ele pergunta qual. Ou `Ctrl+K` → **New thread in...** → escolha o projeto. Também dá para trocar o projeto de uma conversa nova pelo menu no topo dela, antes de mandar a primeira mensagem. |
| **Voltar para uma conversa de outro projeto** | Clique nela na lateral. Com muitas conversas, aperte `Ctrl+K` e digite parte do nome da conversa ou do projeto. `Ctrl+1` a `Ctrl+9` abrem as nove primeiras da lista. |
| **Ver as conversas agrupadas por projeto** | Ligue **Settings → Labs → Boring sidebar (group by project)**. Cada projeto vira uma "pasta" na lateral, e o botão de lápis ao lado do nome abre uma conversa nova naquele projeto. |
| **Conversa rápida, sem projeto** | `Ctrl+Alt+N`. Os arquivos que ele criar ficam numa pasta própria dentro de `~/.t3/scratch`. Se virar algo sério, use **Turn into project** no menu da conversa. |
| **Tirar da lista o que terminou** | Menu da conversa → **Settle thread**. Ela sai da lista ativa sem ser apagada; **Un-settle thread** traz de volta. |

### Skills e regras no T3 Code
- As regras do `CLAUDE.md` valem igual, porque o T3 Code usa a mesma pasta `~/.claude` do terminal.
- As skills entram sozinhas quando o assunto aparece. Para chamar uma pelo nome, digite `$` na caixa de mensagem e escolha (por exemplo `$ship-gate`). A barra `/` mostra os comandos, como o `/compact`.
- Rodou o setup de novo com o T3 Code aberto? Aperte `Ctrl+K` → **Restart agent session** para ele carregar as skills novas. A conversa continua de onde estava.

<details>
<summary>Detalhes técnicos: abrir pelo terminal, uso de dados e espaço em disco</summary>

- **Pelo terminal:** em **Settings → About**, clique em **Install** ao lado de **t3 command**. Num terminal novo, dentro da pasta de um projeto, `t3 app` abre uma conversa nova para aquela pasta e adiciona o projeto se precisar (`t3 app ../outro-projeto` faz o mesmo para outra pasta). O app precisa estar aberto.
- **Uso de dados (desligado pelo setup):** de fábrica, o T3 Code envia estatísticas de uso para os criadores: modelo, duração, tokens e um identificador da conta embaralhado (hash), sem as mensagens, as respostas ou os seus arquivos. O setup desliga isso com a variável `T3CODE_TELEMETRY_ENABLED=false`. No Windows ela fica nas variáveis de ambiente do usuário; no Linux, no `~/.bashrc` (ou `~/.zshrc`). Para ligar de novo, troque o valor para `true` e abra o app de novo. O setup não mexe numa variável que já existe, então a sua escolha fica valendo.
- **Espaço:** o pacote do Linux ocupa uns 500 MB instalado; no Windows, o instalador tem uns 290 MB.
- **Atualizações:** o app se atualiza sozinho. No Linux com `.deb`, ele pede a sua senha a cada atualização.
- **Celular:** há apps para iOS e Android que comandam o T3 Code do computador. O setup não configura isso.
- Documentação oficial, em inglês: [t3.codes](https://t3.codes) e a pasta [`docs`](https://github.com/pingdotgg/t3code/tree/main/docs) do repositório.
</details>

---

## 11. Ligando com a Hostinger

### Projeto novo já ligado à Hostinger (demonstração)

**Em resumo:** você pede *"quero fazer um site institucional para a Clínica Sorriso"* e o Claude cuida do resto, perguntando antes de cada passo importante.

1. **Perguntas**, uma por vez, cada uma com uma resposta sugerida: o problema, quem usa, as regras, dados pessoais, login, o que entra primeiro, o design (se você já tem um, ele segue e sugere melhorias; se não tem, propõe uma direção), PHP ou Node e o plano da Hostinger. Cada decisão já vai para os documentos do projeto.
2. **Design system** (cores, fontes, espaços) antes de qualquer página; depois as páginas, pensadas primeiro para o celular.
3. **Backend pronto e testado:** rotas com login, CSRF e limite de tentativas, `/health`, migrations, senha forte (8+ caracteres com maiúscula, minúscula, número e símbolo) e o `.env` fora da parte pública.
4. **Repositório privado no GitHub e site de demonstração na Hostinger**, num endereço temporário (`algo.hostingersite.com`), fora do Google e com uma faixa "Demonstração". Cada push atualiza a demo. O seu domínio real não é tocado.

Para isso funcionar, o setup instala o GitHub CLI e o MCP da Hostinger e, no fim, pergunta se você quer entrar nas contas (abre o navegador; nenhuma senha passa pelo setup). Falta uma coisa que só dá para fazer no site: no hPanel (**Sites → Gerenciar → Avançado → Git**), conecte uma vez a **organização** do GitHub onde ficam os projetos e marque **All repositories**. O Claude cria cada repositório nessa organização, e a Hostinger só enxerga os repositórios da conta conectada. Com **All repositories**, todo projeto novo publica sem precisar liberar o repositório à mão. Ao entrar no GitHub pelo setup, clique em **Grant** ao lado da organização.

O que ainda é com você, no hPanel e guiado pelo Claude: num site PHP com banco, criar o banco e o arquivo `.env` (a senha nunca passa pelo chat). O Claude também agenda um cron que aplica as migrations sozinho a cada 5 minutos.

**Em resumo:** o que você testa aqui é o que vai para o ar lá. Para isso dar certo, três detalhes do projeto precisam "conversar" com a Hostinger: o banco, a versão do Node e o pnpm.

| No seu computador | Na Hostinger |
|---|---|
| MariaDB local | MySQL do hPanel. A hospedagem comum só oferece MySQL; PostgreSQL, MongoDB e Redis só existem no VPS. Se o site vai para a hospedagem comum, desenvolva com o MariaDB. |
| Arquivo `pnpm-lock.yaml` no projeto | A Hostinger percebe que você usa pnpm por esse arquivo ([docs](https://www.hostinger.com/support/how-to-deploy-monorepos-with-npm-yarn-or-pnpm-on-hostinger/)). |
| `"packageManager": "pnpm@12.15.0"` no `package.json` | Garante que a Hostinger use a mesma versão do pnpm. O setup mostra a linha certa no final. |
| `"engines": { "node": "24.x" }` no `package.json` | A Hostinger escolhe a versão do Node por aqui (aceita 18, 20, 22 e 24). |
| PHP 8.4 local | Escolha o mesmo ramo no hPanel e confira com `phpinfo()` que a versão está corrigida. |

**Banco igual ao da Hostinger.** No hPanel você cria um banco e um usuário. Faça o mesmo localmente, com os mesmos nomes:

```sql
-- Windows: mariadb -u root -p     |     Linux: sudo mariadb
CREATE DATABASE app;
CREATE USER 'app'@'localhost' IDENTIFIED BY 'troque-isto';
GRANT ALL ON app.* TO 'app'@'localhost';
```

Deixe host, banco, usuário e senha em **variáveis de ambiente** (um arquivo `.env`, por exemplo). O código continua o mesmo; só os valores mudam entre local e Hostinger.

### Publicar com Git: cada push na `main` atualiza o site (PHP)

**Em resumo:** o padrão é importar o repositório na tela **Git** do hPanel, com o deploy automático ligado. Se isso não funcionar, o plano B é o GitHub Actions enviar o código por SSH. Peça ao Claude: *"publique este projeto na Hostinger pelo Git"*. Ele segue o guia `references/deploy.md` da skill `php-hostinger-security`.

**Padrão: Git do hPanel**

| Cuidado | Por quê |
|---|---|
| Projeto com pastas fora da `public_html` (`app/`, `database/`...) precisa de um `.htaccess` na raiz do repositório (modelo `htaccess-repo-root.txt` da skill) | O hPanel copia o repositório inteiro **para dentro** da `public_html`. Sem esse arquivo, o site dá **erro 403** e as pastas internas ficam expostas. |
| O `.env` fica acima da `public_html` (`~/domains/<domínio>/.env`), nunca no repositório | Senhas fora da internet e fora do Git. |
| O hPanel só copia arquivos | Depois de um deploy com mudança no banco, rode a migration por SSH, com backup antes. |
| Mudança no banco é sempre uma migration nova, e o seed nunca sobrescreve preços | Senão, um deploy pode voltar valores que a dona do site já tinha mudado. |

**Plano B: GitHub Actions por SSH.** Use quando a organização do GitHub bloqueia "Deploy keys", quando o 403 não sai ou quando você quer backup e migrations automáticos a cada deploy. Custa uns 10 minutos a mais na primeira vez: SSH ligado e a chave num secret do GitHub. Para copiar a chave sem mostrar na tela: `Get-Content $HOME\.ssh\github_actions_deploy -Raw | Set-Clipboard`. Só apague a cópia do PC depois do primeiro deploy verde. Para acompanhar, abra a aba **Actions**. Verde significa no ar. Vermelho significa que nada mudou no site depois do passo que falhou; mande o print para o Claude.

---

## 12. Deu problema? Peça ajuda ao Claude

**Em resumo:** copie a mensagem de erro e mande para o Claude junto com o contexto. Ele lê, explica em português e diz o que fazer. Você pode usar o **chat** (mais simples) ou o **Claude Code**, que roda no terminal e consegue olhar os arquivos sozinho.

### Onde está o erro?
- **Windows**: a janela preta fica aberta no final. Procure a linha em vermelho que começa com **ERRO:**. Para copiar, selecione o texto com o mouse e aperte **Enter** (ou clique com o botão direito).
- **Linux**: procure a linha **ERRO:** no terminal e copie com `Ctrl+Shift+C`.

### Erro 9009: "'powershell' não é reconhecido como um comando interno ou externo"
Aparece no Windows quando a pasta do PowerShell sumiu do PATH, a lista de pastas onde o Windows procura programas. Costuma ser obra de outro instalador ou de uma edição manual do PATH. As versões novas do setup e do update já contornam isso. Se a sua cópia é antiga, o `update-windows.bat` também dá esse erro, então atualize uma vez por este caminho:

1. Abra o menu Iniciar, digite **PowerShell** e clique em **Windows PowerShell**. Aberto pelo menu, ele funciona mesmo com o PATH quebrado.
2. Cole o bloco abaixo e aperte **Enter**. Ele acha a pasta `dev-setup` clonada com Git (mesmo que você não lembre onde ela está), baixa a versão nova e roda o setup de novo. Na janela de administrador, clique **Sim**.

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
$lista = @(Get-ChildItem $HOME -Directory -ErrorAction SilentlyContinue | Where-Object Name -ne 'AppData' | Get-ChildItem -Recurse -Depth 4 -Filter update-windows.ps1 -ErrorAction SilentlyContinue) + @(Get-ChildItem 'C:\', "$env:SystemRoot\System32" -Recurse -Depth 1 -Filter update-windows.ps1 -ErrorAction SilentlyContinue)
$repo = $lista | Where-Object { Test-Path (Join-Path $_.DirectoryName '.git') } | Select-Object -First 1
if ($repo) { Write-Host "Achei o dev-setup em: $($repo.DirectoryName)" -ForegroundColor Green; & $repo.FullName } else { Write-Host 'Nao achei o dev-setup clonado com git. Mande um print desta janela.' -ForegroundColor Red }
```

- **Apareceu "Achei o dev-setup em: C:\Windows\System32\..." e depois um erro:** o clone foi feito num terminal de administrador, e só um administrador grava nessa pasta. Abra o PowerShell **como administrador** (botão direito → **Executar como administrador**) e cole de novo.
- **Apareceu "Nao achei o dev-setup":** a pasta pode estar em outro disco ou ter sido baixada em ZIP. Baixe o projeto de novo ([seção 4](#4-passo-1-baixar-o-projeto-clonar)).

Depois disso, o `update-windows.bat` volta a funcionar com dois cliques. Para consertar o PATH de vez, já que outros programas também chamam o PowerShell pelo nome: `Win+R` → `sysdm.cpl` → **Avançado** → **Variáveis de Ambiente** → em **Variáveis do sistema**, selecione `Path` → **Editar** → **Novo** → `%SystemRoot%\System32\WindowsPowerShell\v1.0\` → **OK** nas três janelas.

### Opção A: chat do Claude (mais simples)
1. Abra [claude.ai](https://claude.ai) (site ou app).
2. Cole uma mensagem neste formato:

```text
Estou usando o dev-setup (instala PHP, Node, pnpm, MariaDB, PostgreSQL e Redis para espelhar a Hostinger).
Sistema: Windows 11  (ou: Ubuntu 24.04)
O que fiz: dei dois cliques no setup-windows.bat  (ou: rodei bash setup-linux.sh)
O que apareceu:
<cole aqui o erro completo, desde umas 10 linhas antes do ERRO>
O que eu esperava: que terminasse com "Pronto".
Sou iniciante: me explique o que significa e o passo a passo para resolver.
```

Para dar mais contexto, anexe este `README.md` e o script que você rodou.

### Opção B: Claude Code (no terminal, dentro da pasta)
O Claude Code roda dentro da pasta do projeto: ele lê o README e os scripts, roda comandos de diagnóstico e explica o que encontrou. Antes de mudar algo, ele pede a sua permissão. Ele precisa de um plano pago do Claude (Pro ou superior).

1. O setup já instala o Claude Code. Se ele parou antes disso, instale à mão ([guia oficial](https://code.claude.com/docs/en/setup)):
   - Windows (PowerShell): `irm https://claude.ai/install.ps1 | iex`
   - Linux: `curl -fsSL https://claude.ai/install.sh | bash`
2. Abra um terminal **na pasta `dev-setup`** e digite `claude`. Na primeira vez, ele abre o navegador para você fazer login.
3. Peça em português mesmo, por exemplo:
   - *"Leia o README.md e me explique o que este projeto instala."*
   - *"Rodei o setup-windows.bat e deu este erro: (cole). O que aconteceu e como resolvo?"*
   - *"Confira se PHP, Node, pnpm e MariaDB estão instalados e funcionando."*
   - *"Me ajude a criar um banco e um usuário igual ao que eu criei no hPanel."*
   - *"Como deixo o meu projeto pronto para subir na Hostinger com pnpm e Node 24?"*

Prefere janela em vez de terminal? No T3 Code, abra a pasta `dev-setup` como projeto (`Ctrl+K` → **Add project** → **Local folder**) e peça do mesmo jeito ([seção 10](#10-t3-code-o-claude-numa-janela-com-projetos-e-conversas)).

### Cuidados
- **Nunca cole senhas** no chat. Troque por `***`, principalmente a senha do MariaDB e a do `.env`.
- Se o Claude sugerir um comando que você não entende, pergunte *"o que esse comando faz?"* antes de rodar.

---

## 13. Desinstalar

**Em resumo:** dá para remover tudo. Os comandos abaixo desfazem o que o setup instalou.

**Windows**
```bat
:: terminal COMO ADMINISTRADOR
winget uninstall CoreyButler.NVMforWindows
winget uninstall MariaDB.Server
winget uninstall PostgreSQL.PostgreSQL.18
winget uninstall "Memurai Developer"
rmdir /s /q C:\php
:: Docker (se você instalou): apaga também os contêineres e os dados deles
winget uninstall Docker.DockerDesktop

:: terminal NORMAL, sem admin (o pnpm e o T3 Code ficam só no seu usuário)
rmdir /s /q "%LOCALAPPDATA%\pnpm"
winget uninstall T3Tools.T3Code
```
Depois, em "Editar as variáveis de ambiente do sistema", tire do PATH as entradas `C:\php\8.4`, `...\MariaDB 13.0\bin`, `...\PostgreSQL\18\bin` e `%LOCALAPPDATA%\pnpm\bin`, e apague a variável `PNPM_HOME`. Os dados do PostgreSQL continuam em `C:\Program Files\PostgreSQL\18\data`: apague essa pasta só se não precisar mais deles.

**Linux** (Debian/Ubuntu, ramo 8.4)
```bash
sudo apt remove 'php8.4-*' mariadb-server postgresql 'postgresql-*' redis-server
sudo rm /usr/local/bin/composer
rm -rf ~/.nvm "$PNPM_HOME"          # PNPM_HOME costuma ser ~/.local/share/pnpm
# depois tire as linhas do nvm e do pnpm do ~/.bashrc (ou ~/.zshrc)

sudo apt remove t3code                # T3 Code no Ubuntu/Debian
rm ~/.local/bin/t3code ~/.local/share/applications/t3code.desktop   # T3 Code no Fedora/Alma/Rocky

# Docker (se você instalou): Ubuntu/Debian; no Fedora/Alma/Rocky troque apt por dnf
sudo apt remove docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```
As imagens e os dados dos contêineres continuam em `/var/lib/docker`: apague essa pasta só se não precisar mais deles.

Os dados do T3 Code (projetos criados nele e conversas sem projeto) ficam em `~/.t3` (Windows: `%USERPROFILE%\.t3`). Apague essa pasta só se não quiser guardar nada dela. Depois, apague a variável `T3CODE_TELEMETRY_ENABLED`: no Windows, nas variáveis de ambiente do usuário; no Linux, as duas linhas marcadas com "dev-setup" no `~/.bashrc` (ou `~/.zshrc`).

**Claude Code, skills e Python** (Windows e Linux)
- Skills: apague em `~/.claude/skills/` só as pastas que têm o arquivo `.dev-setup` dentro.
- Regras: apague do `~/.claude/CLAUDE.md` o trecho entre `<!-- dev-setup:inicio` e `<!-- dev-setup:fim -->`.
- Claude Code: apague `~/.local/bin/claude` (no Windows, `%USERPROFILE%\.local\bin\claude.exe`). Apague `~/.claude` inteiro só se não quiser guardar nada do Claude.
- Python no Windows: `winget uninstall Python.Python.3.14` (só se foi o setup que instalou).

---

## 14. Segurança

**Em resumo:** o setup só baixa de fontes oficiais, confere que nada veio corrompido ou adulterado e deixa o banco fechado para a internet.

- Os downloads são conferidos: SHA256 no PHP, no Composer e no Memurai, hash do winget nos pacotes do Windows e assinatura no instalador do pnpm.
- O PHP abaixo da versão corrigida é recusado, tanto antes de instalar quanto depois.
- `session.upload_progress.enabled = 0` é a mitigação que o PHP recomendou em 23/10/2026 para a CVE-2026-115560, que ainda não tem versão corrigida.
- O MariaDB, o PostgreSQL e o Redis só aceitam conexões do próprio computador (`127.0.0.1`). O Redis fica sem senha, por isso não o abra para a rede.
- No Linux, o Docker abre portas por fora do firewall `ufw`. Nos projetos, publique a porta com `127.0.0.1:` na frente para ela ficar só no seu computador. No Linux, usar o `docker` sem `sudo` dá poder de administrador a todo programa do seu usuário; por isso o setup pergunta antes, e o padrão é não.
- O instalador oficial do Claude Code confere o SHA256 do programa antes de instalar.
- O T3 Code vem da página oficial de releases do projeto: no Windows, o winget confere o SHA256; no Linux, o setup confere o SHA-512 publicado na mesma versão e recusa o arquivo se não bater. As estatísticas de uso que o app manda para os criadores ficam desligadas.
- As skills são arquivos fixos (cópias de repositórios públicos e cinco escritas para o kit), sem nada baixado na hora. O que está na pasta `claude/` é exatamente o que vai para o seu computador.
- O `.gitignore` deste repositório deixa fora do Git o cache do Python, o `.env` (mantendo o `.env.example`), chaves e certificados (`*.pem`, `*.key`, `id_rsa*`), arquivos de credencial de nuvem e dumps de banco.

---

## 15. Dicionário rápido

| Termo | O que significa |
|---|---|
| **Terminal / Prompt de Comando** | A janela preta onde você digita comandos. |
| **Repositório (repo)** | A "pasta do projeto" guardada no GitHub, com o histórico de mudanças. |
| **Clonar** | Baixar uma cópia do repositório para o seu computador. |
| **Admin / UAC / sudo** | Permissão de administrador. No Windows aparece uma janela pedindo "Sim"; no Linux, a sua senha. |
| **PATH** | A lista de pastas onde o computador procura os programas. Por isso é preciso abrir um terminal novo depois de instalar. |
| **Versão LTS** | Versão com suporte longo, a mais segura para usar no dia a dia. |
| **Porta (3306)** | A "porta de entrada" do banco de dados (3306 no MariaDB, 5432 no PostgreSQL, 6379 no Redis). Só um programa pode usar cada porta por vez. |
| **Contêiner** | Uma "caixa" isolada onde o Docker roda um programa com tudo de que ele precisa, sem instalar no sistema. |
| **Lockfile (`pnpm-lock.yaml`)** | A "nota fiscal" com as versões exatas das peças do projeto, para todo mundo instalar igual. |
| **`.env`** | O arquivo com senhas e endereços que mudam entre o seu computador e a Hostinger. Nunca envie esse arquivo para o GitHub. |
| **hPanel** | O painel de controle da Hostinger. |
| **Skill** | Um "manual de especialista" que o Claude consulta quando o assunto aparece. É uma pasta com instruções e, às vezes, pequenas ferramentas. |
| **`CLAUDE.md`** | O arquivo de regras que o Claude lê no começo de toda conversa. |
| **Thread** | O nome que o T3 Code dá para cada conversa. |
| **Paleta de comandos (`Ctrl+K`)** | A busca do T3 Code: você digita o que quer fazer (abrir projeto, nova conversa) e escolhe na lista. |
