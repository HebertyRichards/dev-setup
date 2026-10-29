# dev-setup

> **Em resumo:** este projeto prepara o seu computador para rodar sites e sistemas do jeito que eles rodam na Hostinger, e deixa o Claude Code pronto com skills de segurança, banco de dados e design. Você roda **um arquivo**, ele instala tudo sozinho e, no final, mostra o que foi feito. Não precisa ser programador para usar.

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
10. [Ligando com a Hostinger](#10-ligando-com-a-hostinger)
11. [Deu problema? Peça ajuda ao Claude](#11-deu-problema-peça-ajuda-ao-claude)
12. [Desinstalar](#12-desinstalar)
13. [Segurança](#13-segurança)
14. [Status dos testes](#14-status-dos-testes)
15. [Dicionário rápido](#15-dicionário-rápido)

---

## 1. O que é isso? (panorama)

Pense na Hostinger como o **restaurante** onde o seu site fica aberto ao público. Este projeto monta uma **cozinha de treino** no seu computador, com os mesmos fogões e utensílios do restaurante. Assim você testa tudo em casa antes de servir para os clientes.

Na prática, ele instala estas coisas e já deixa tudo configurado e conversando entre si:

- **PHP**, a linguagem de sites como WordPress e Laravel;
- **Node.js**, para sistemas e sites em JavaScript;
- **pnpm**, que baixa as "peças" que os projetos usam;
- **MariaDB**, o banco de dados onde o site guarda as informações;
- **Claude Code**, o assistente que programa com você no terminal, já com **30 skills** e regras de segurança e design (veja a [seção 9](#9-claude-code-com-skills-prontas));
- **Python**, que roda as ferramentas dessas skills.

Existem duas versões do instalador, uma para cada sistema:
- **Windows**: o arquivo `setup-windows.bat` (é só dar dois cliques);
- **Linux**: o arquivo `setup-linux.sh` (roda com um comando no terminal).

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
| **Claude Code** | O assistente de programação que roda no terminal: você pede em português e ele escreve, revisa e explica o código. | a mais nova |
| **Skills do Claude** | "Manuais de especialista" que o Claude consulta sozinho quando o assunto aparece: segurança, banco de dados, design etc. | 30 skills (lista na seção 9) |
| **Python** | Roda as pequenas ferramentas que vêm junto com as skills. | 3.14 no Windows / o da distro no Linux |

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
| Node | o nvm já tem as versões pedidas | instala só as que faltam (o Node antigo do instalador MSI continua sendo oferecido para remoção) |
| pnpm | já existe o pnpm standalone | instala |
| Python | 3.10 ou mais novo | Windows: instala o 3.14; Linux: avisa |
| Claude Code | o comando `claude` existe | instala |
| Skills e regras | são iguais às do kit | copia só as que mudaram; o `CLAUDE.md` só é gravado se o bloco mudou |

---

## 4. Passo 1: baixar o projeto (clonar)

**Em resumo:** "clonar" é baixar uma cópia do projeto que está no GitHub para o seu computador. Há dois jeitos: com o Git (recomendado, porque fica fácil atualizar depois) ou baixando um ZIP.

### Jeito A: com Git (recomendado)

1. **Instale o Git**, se ainda não tiver:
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

Para pegar atualizações no futuro, entre na pasta e rode `git pull`.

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
3. Uma janela preta mostra o progresso. Ela pode fazer **duas perguntas**:
   - *"Remover agora? [s/N]"*: aparece se você já tinha o Node instalado do jeito antigo. Digite `s` e Enter. Os pacotes que você tinha instalado são refeitos com pnpm.
   - *"Escolha a senha do root do MariaDB"*: invente uma senha para o banco de dados e **anote**. Por segurança, o que você digita não aparece na tela.
4. No final aparece **"==> Pronto"** com um resumo. Aperte qualquer tecla para fechar.
5. **Abra um terminal novo** antes de usar. O terminal que já estava aberto não "enxerga" o que foi instalado.

Se aparecer **ERRO** em vermelho, veja a [seção 11](#11-deu-problema-peça-ajuda-ao-claude).

<details>
<summary>Detalhes técnicos: o que o script faz no Windows</summary>

1. **PHP**: baixa a última build NTS x64 do ramo em `downloads.php.net`, confere o SHA256 e extrai em `C:\php\8.4`. Instala o Visual C++ 2015-2022 se estiver faltando.
2. **php.ini**: é gerado a partir do `php.ini-development`, com estas extensões ativas: curl, fileinfo, gd, intl, mbstring, mysqli, openssl, pdo_mysql, sodium e zip.
3. **Composer**: `composer.phar` (SHA256 conferido) e `composer.bat` ficam na mesma pasta do PHP.
4. **PATH do PHP**: `C:\php\8.4` entra no começo do PATH da máquina, para ganhar de PHPs antigos (XAMPP etc.). O script avisa se achar outro `php.exe`.
5. **Node**: se houver Node do MSI, o script anota os pacotes globais do npm e o remove. Depois instala o nvm-windows pelo winget e a última versão de cada linha (22, 24 e 26), conforme o `nodejs.org`.
6. **pnpm**: instala o standalone pelo winget, define `PNPM_HOME=%LOCALAPPDATA%\pnpm` e põe `%LOCALAPPDATA%\pnpm\bin` no PATH do usuário. Os globais que existiam no npm são reinstalados com `pnpm add -g`.
7. **MariaDB**: instala pelo winget como serviço `MariaDB` na porta 3306, com cache de 256 MB (leve). A senha temporária de instalação é trocada pela sua, que vai pela entrada padrão e não aparece em log. O banco fica limitado a `bind-address=127.0.0.1`.
8. **Python**: se não houver um `python.exe` de verdade (o de `WindowsApps` é só o atalho da Store), instala o `Python.Python.3.14` pelo winget, com o Python no PATH.
9. **Claude Code**: se o comando `claude` não existir, baixa o instalador oficial (`claude.ai/install.ps1`), que confere o SHA256 do programa e instala em `%USERPROFILE%\.local\bin`. Avisa se faltar o Git.
10. **Skills e regras**: copia `claude\skills\*` para `%USERPROFILE%\.claude\skills\` e grava o bloco de `claude\CLAUDE.md` no `%USERPROFILE%\.claude\CLAUDE.md`. Detalhes na [seção 9](#9-claude-code-com-skills-prontas).

**Onde as coisas ficam**

| O quê | Onde |
|---|---|
| PHP, php.ini, Composer | `C:\php\8.4\` |
| Versões do Node | `%LOCALAPPDATA%\nvm\v<versão>\` |
| Node ativo (link do nvm) | `C:\nvm4w\nodejs\` |
| Globais do pnpm | `%LOCALAPPDATA%\pnpm\bin\` |
| MariaDB | `C:\Program Files\MariaDB 13.0\` (config em `data\my.ini`) |
| Claude Code | `%USERPROFILE%\.local\bin\claude.exe` |
| Skills e regras do Claude | `%USERPROFILE%\.claude\skills\` e `%USERPROFILE%\.claude\CLAUDE.md` |

**Opções** (rodando pelo terminal: `setup-windows.bat -PhpBranch 8.5`)

| Opção | Padrão | Efeito |
|---|---|---|
| `-PhpBranch` | `8.4` | Ramo do PHP: `8.2`, `8.3`, `8.4` ou `8.5` |
| `-NodeDefault` | `24` | Versão do Node ativa depois da instalação |
| `-NodeMajors` | `22,24,26` | Versões instaladas (só chamando o `.ps1` direto no PowerShell) |
| `-PhpRoot` | `C:\php` | Pasta base do PHP |
| `-ClaudeHome` | `%USERPROFILE%\.claude` | Onde ficam as skills e o `CLAUDE.md`. Use se a conta de administrador for outra pessoa e as skills precisarem ir para o seu usuário |
| `-RemoveMsiNode` | desligado | Remove o Node antigo sem perguntar |

Para rodar sem nenhuma pergunta (automação), use um PowerShell como admin:
```powershell
$env:MARIADB_ROOT_PASSWORD = 'sua-senha'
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
1. **PHP**: instala cli, mysql, curl, mbstring, xml, zip, gd, intl e bcmath. Fixa `php` no ramo escolhido (`update-alternatives`) e confere a versão mínima corrigida.
2. **Mitigação extra**: cria o `99-dev-setup.ini` com `session.upload_progress.enabled = 0` em todas as pastas `conf.d` do PHP.
3. **Composer**: instala em `/usr/local/bin/composer`, com SHA256 conferido.
4. **MariaDB**: instala o `mariadb-server`, cria o `99-dev-setup.cnf` com `bind-address = 127.0.0.1` e ativa o serviço. Sem systemd (WSL antigo, container), ele avisa para iniciar à mão.
5. **Node**: instala o nvm v0.40.8 no seu usuário e as versões 22, 24 e 26, com `nvm alias default 24`.
6. **pnpm**: usa o instalador oficial `get.pnpm.io`, que confere a assinatura e roda `pnpm setup`. Esse comando grava o `PNPM_HOME` no `.bashrc`/`.zshrc`.
7. **Python**: o pacote `python3` entra junto com as ferramentas básicas (curl, git etc.).
8. **Claude Code e skills**: rodam no seu usuário, não no root. Se o `claude` não existir, usa o instalador oficial (`claude.ai/install.sh`), que confere o SHA256 e instala em `~/.local/bin`. Depois copia as skills para `~/.claude/skills/` e grava o bloco de regras no `~/.claude/CLAUDE.md` ([seção 9](#9-claude-code-com-skills-prontas)).

**Opções** (variáveis antes do comando)
```bash
PHP_BRANCH=8.5 bash setup-linux.sh       # outro ramo do PHP
NODE_DEFAULT=26 bash setup-linux.sh      # outra versão padrão do Node
NODE_MAJORS="22 24" bash setup-linux.sh  # instalar só algumas versões
CLAUDE_HOME=/outra/pasta bash setup-linux.sh  # onde vão as skills (padrão: ~/.claude)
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

---

## 9. Claude Code com skills prontas

**Em resumo:** depois do setup, em **qualquer** pasta de projeto em que você abrir o terminal e digitar `claude`, ele já sabe as regras de segurança, banco de dados e design, e tem 30 skills à mão. Você não precisa chamar nenhuma: o Claude consulta a skill certa quando o assunto aparece. Se quiser forçar, peça pelo nome, por exemplo *"use a skill ship-gate antes de publicar"*.

As skills ficam na sua pasta de usuário (`~/.claude`), e não dentro de cada projeto. Por isso valem para todos os projetos, inclusive os que você ainda vai criar.

### Skills entram só quando o caso pede
Instalar não quer dizer que todas rodam o tempo todo. Uma skill não é um programa rodando em segundo plano: é um manual que o Claude abre **na mesma conversa** quando o pedido é daquele assunto.
- **Sempre:** as regras do `CLAUDE.md`. São texto e não fazem o Claude dar passos a mais.
- **Só no caso específico:** a skill e o verificador do assunto. Exemplos: pedir um login ou um formulário que grava no banco abre a skill de segurança e roda o scanner; criar uma página nova roda o verificador de celular; dizer "vou publicar" roda a revisão completa.
- **Recomendado, não executado:** fora desses casos, o Claude termina o pedido e, se valer a pena, sugere numa linha ("Quer que eu rode o verificador de segurança?"). Só roda se você aceitar.

Uma pergunta ou um ajuste pequeno de texto, cor ou CSS não abre skill nenhuma.

**Quanto pesa:** a lista das 30 skills ocupa cerca de 3 mil tokens e as regras cerca de 2 mil. Juntas, são uns 15% do que o Claude já carrega ao abrir. Uma skill aberta acrescenta em média 2 mil tokens, e um arquivo de linguagem do code-reviewer, uns 1,3 mil (só o da linguagem do projeto, e só numa revisão). O que encarece de verdade é o número de passos. Num teste com as regras antigas, que mandavam rodar tudo sempre, uma recuperação de senha levou 45 passos. Mais de um terço deles foi do `/simplify` e dos verificadores, e cada passo relê a conversa inteira. Por isso esses passos agora só rodam no caso certo.

### As regras que valem sempre
O setup grava um bloco de regras no `~/.claude/CLAUDE.md`, que o Claude lê no começo de toda conversa. O texto completo está em [`claude/CLAUDE.md`](claude/CLAUDE.md). Resumindo:
- skill e verificador só no caso específico; no resto, o Claude recomenda e espera você aceitar;
- ao começar um site ou sistema, o Claude oferece criar `AGENTS.md` (comandos e regras), `CONTEXT.md` (regras de negócio) e `docs/adr/` (decisões difíceis de desfazer, com os trade-offs);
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
- antes de publicar: revisão de segurança e a sua aprovação.

### As 30 skills
| Para quê | Skills |
|---|---|
| Começar um projeto | `project-init` (cria e confere `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md` e `docs/adr/` em qualquer linguagem), `grill-with-docs` (confronta um plano com as regras de negócio e as decisões registradas) |
| O Claude trabalhar com cuidado | `karpathy-coder` (muda só o que foi pedido), `strict-api` (não inventa funções), `minimalist` (reaproveita antes de criar), `zero-hallucination-coder` (roteiro para funcionalidades grandes) |
| Entender o pedido | `grill-me` (pergunta até ficar claro), `fable-goal` (transforma uma explicação solta num pedido claro) |
| Segurança | `php-hostinger-security` (PHP seguro na hospedagem compartilhada, com verificador que aponta IDOR, mass assignment, SSRF, open redirect, token previsível, CORS, falta de CSP e de no-store), `secrets-guard` (senhas e chaves fora do Git e do navegador, sem abrir o `.env`), `ship-gate` (checklist antes de publicar), `code-reviewer` (revisão, com regras para PHP), `senior-backend` (APIs, login e proteção; a seção 10 tem as mesmas regras do kit em Node), `security-pen-testing` (auditoria OWASP, com roteiros de teste para cross-tenant, account takeover, cache poisoning e clickjacking), `dependency-auditor` (bibliotecas com falhas, lendo `pnpm-lock.yaml` e `composer.lock`), `skill-security-auditor` (confere skills novas antes de instalar) |
| Banco de dados e velocidade | `sql-database-assistant` (acha queries lentas ou perigosas), `database-designer` (tabelas e índices), `performance-profiler` (mede antes de mexer) |
| Visual | `frontend-design` (visual com identidade própria, sem cara de IA), `mobile-first-design` (confere responsividade e "cara de template"), `ui-design-system` (cores, fontes e espaçamentos), `a11y-audit` (acessibilidade e contraste) |
| Vender para clientes | `client-site-demos` (demonstração do site do cliente a partir de um briefing, marcada como demo e fora do Google) |
| Revisão e entrega | `human-gate` (página para você aprovar), `red-green-proof` (prova que o bug foi corrigido), `code-tour` (explica o código), `full-page-screenshot` (print da página inteira), `session-handoff` (resumo para continuar em outra conversa), `write-a-skill` (cria skills e templates seus) |

Cinco delas foram escritas para este kit (`php-hostinger-security`, `mobile-first-design`, `client-site-demos`, `project-init`, `secrets-guard`); as outras são cópias de repositórios públicos, sem os arquivos de teste. De onde vem cada uma e as licenças: [`claude/THIRD_PARTY.md`](claude/THIRD_PARTY.md).

### Atualizar, personalizar e manter o que é seu
- **Atualizar:** `git pull` na pasta do dev-setup e rode o setup de novo. Só as skills instaladas por ele e que mudaram são trocadas; arquivos que saíram do kit somem também da sua cópia.
- **Skills suas não são tocadas:** cada skill do setup tem um arquivo `.dev-setup` dentro. Se já existir uma skill sua com o mesmo nome, o setup mantém a sua e avisa.
- **Quer mudar uma skill do kit?** Copie a pasta com outro nome e mude a cópia. A original é substituída a cada execução.
- **Regras suas:** escreva no `~/.claude/CLAUDE.md` **fora** do bloco entre `<!-- dev-setup:inicio -->` e `<!-- dev-setup:fim -->`. Só esse bloco é reescrito.

## 10. Ligando com a Hostinger

**Em resumo:** o que você testa aqui é o que vai para o ar lá. Para isso dar certo, três detalhes do projeto precisam "conversar" com a Hostinger: o banco, a versão do Node e o pnpm.

| No seu computador | Na Hostinger |
|---|---|
| MariaDB local | MySQL do hPanel. A hospedagem comum só oferece MySQL; MongoDB e Redis só existem no VPS. |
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

---

## 11. Deu problema? Peça ajuda ao Claude

**Em resumo:** copie a mensagem de erro e mande para o Claude junto com o contexto. Ele lê, explica em português e diz o que fazer. Você pode usar o **chat** (mais simples) ou o **Claude Code**, que roda no terminal e consegue olhar os arquivos sozinho.

### Onde está o erro?
- **Windows**: a janela preta fica aberta no final. Procure a linha em vermelho que começa com **ERRO:**. Para copiar, selecione o texto com o mouse e aperte **Enter** (ou clique com o botão direito).
- **Linux**: procure a linha **ERRO:** no terminal e copie com `Ctrl+Shift+C`.

### Opção A: chat do Claude (mais simples)
1. Abra [claude.ai](https://claude.ai) (site ou app).
2. Cole uma mensagem neste formato:

```text
Estou usando o dev-setup (instala PHP, Node, pnpm e MariaDB para espelhar a Hostinger).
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

### Cuidados
- **Nunca cole senhas** no chat. Troque por `***`, principalmente a senha do MariaDB e a do `.env`.
- Se o Claude sugerir um comando que você não entende, pergunte *"o que esse comando faz?"* antes de rodar.

---

## 12. Desinstalar

**Em resumo:** dá para remover tudo. Os comandos abaixo desfazem o que o setup instalou.

**Windows**
```bat
:: terminal COMO ADMINISTRADOR
winget uninstall CoreyButler.NVMforWindows
winget uninstall MariaDB.Server
rmdir /s /q C:\php

:: terminal NORMAL, sem admin (o winget instalou o pnpm só para o seu usuário e recusa remover como admin)
winget uninstall pnpm.pnpm
```
Depois, em "Editar as variáveis de ambiente do sistema", tire do PATH as entradas `C:\php\8.4`, `...\MariaDB 13.0\bin` e `%LOCALAPPDATA%\pnpm\bin`, e apague a variável `PNPM_HOME`.

**Linux** (Debian/Ubuntu, ramo 8.4)
```bash
sudo apt remove 'php8.4-*' mariadb-server
sudo rm /usr/local/bin/composer
rm -rf ~/.nvm "$PNPM_HOME"          # PNPM_HOME costuma ser ~/.local/share/pnpm
# depois tire as linhas do nvm e do pnpm do ~/.bashrc (ou ~/.zshrc)
```

**Claude Code, skills e Python** (Windows e Linux)
- Skills: apague em `~/.claude/skills/` só as pastas que têm o arquivo `.dev-setup` dentro.
- Regras: apague do `~/.claude/CLAUDE.md` o trecho entre `<!-- dev-setup:inicio` e `<!-- dev-setup:fim -->`.
- Claude Code: apague `~/.local/bin/claude` (no Windows, `%USERPROFILE%\.local\bin\claude.exe`). Apague `~/.claude` inteiro só se não quiser guardar nada do Claude.
- Python no Windows: `winget uninstall Python.Python.3.14` (só se foi o setup que instalou).

---

## 13. Segurança

**Em resumo:** o setup só baixa de fontes oficiais, confere que nada veio corrompido ou adulterado e deixa o banco fechado para a internet.

- Os downloads são conferidos: SHA256 no PHP e no Composer, hash do winget nos pacotes do Windows e assinatura no instalador do pnpm.
- O PHP abaixo da versão corrigida é recusado, tanto antes de instalar quanto depois.
- `session.upload_progress.enabled = 0` é a mitigação que o PHP recomendou em 23/10/2026 para a CVE-2026-115560, que ainda não tem versão corrigida.
- O MariaDB só aceita conexões do próprio computador (`127.0.0.1`).
- O instalador oficial do Claude Code confere o SHA256 do programa antes de instalar.
- As skills são arquivos fixos (cópias de repositórios públicos e cinco escritas para o kit), sem nada baixado na hora. O que está na pasta `claude/` é exatamente o que vai para o seu computador.
- O `.gitignore` deste repositório deixa fora do Git o cache do Python, o `.env` (mantendo o `.env.example`), chaves e certificados (`*.pem`, `*.key`, `id_rsa*`), arquivos de credencial de nuvem e dumps de banco.

---

## 14. Status dos testes

- **Windows 10 22H2, em 27/10/2026**: testado de ponta a ponta. Passaram a instalação completa, uma segunda execução sem duplicar nada, a troca entre Node 22, 24 e 26 e o pnpm (com globais) nas três versões. PHP e Node também gravaram e leram do MariaDB. A desinstalação completa voltou o PC ao estado anterior.
- **Linux**: só passou na checagem de sintaxe. Teste numa máquina virtual ou VPS antes de usar em algo importante.
- **Skills e regras do Claude, em 27/10/2026**: a cópia das skills e o bloco do `CLAUDE.md` foram testados no Windows 10 (PowerShell 5.1) e no Git Bash, numa pasta temporária. Passaram estes cenários:
  - primeira instalação;
  - segunda execução sem mudar nada;
  - skill do usuário com o mesmo nome mantida;
  - skill que saiu do kit removida;
  - regras do usuário mantidas antes e depois do bloco;
  - `CLAUDE.md` inexistente.
- **Conferir antes de instalar, em 27/10/2026**: a lógica de versões foi rodada isoladamente no Windows e no Git Bash, com versões simuladas (PHP corrigido e não corrigido, MariaDB 10.4 recusado e 11.4 aceito, MySQL 8.0 recusado e 8.4 aceito, Node com versões faltando, pnpm do npm não aceito). A instalação real de PHP, MariaDB e nvm por cima de peças já existentes ainda não foi feita.
- **Instalação do Python e do Claude Code pelo setup**: ainda não testada, porque a máquina de teste já tinha os dois. O setup só reconheceu e pulou.
- **Skills escritas para o kit, em 28/10/2026**: os scripts das cinco foram rodados em pastas temporárias no Windows (Python 3.14), e as cinco passam no checklist da `write-a-skill`. Nenhum resultado desses testes fica no repositório.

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
| **Porta (3306)** | A "porta de entrada" do banco de dados. Só um programa pode usar cada porta por vez. |
| **Lockfile (`pnpm-lock.yaml`)** | A "nota fiscal" com as versões exatas das peças do projeto, para todo mundo instalar igual. |
| **`.env`** | O arquivo com senhas e endereços que mudam entre o seu computador e a Hostinger. Nunca envie esse arquivo para o GitHub. |
| **hPanel** | O painel de controle da Hostinger. |
| **Skill** | Um "manual de especialista" que o Claude consulta quando o assunto aparece. É uma pasta com instruções e, às vezes, pequenas ferramentas. |
| **`CLAUDE.md`** | O arquivo de regras que o Claude lê no começo de toda conversa. |
