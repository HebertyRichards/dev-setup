<!-- dev-setup:inicio | gerado pelo dev-setup e substituido a cada execucao; escreva as suas regras fora deste bloco -->
# Regras do dev-setup (valem em qualquer projeto)

Ambiente: sites e sistemas em PHP 8.4 ou Node 24, com MariaDB/MySQL, publicados na Hostinger. Quem pede pode não saber programar: explique em português simples, mostre o resultado antes de dizer que terminou e peça confirmação antes de qualquer coisa difícil de desfazer. Scripts Python das skills: `python` no Windows, `python3` no Linux.

## Quando usar skills e verificadores
- As regras deste arquivo valem sempre: são texto e não custam passos extras.
- Skill e verificador (scanner, checker, `/simplify`) só no caso específico indicado em cada seção. Pergunta, explicação ou ajuste pequeno de texto, cor ou CSS não abrem skill nem rodam verificador.
- Fora desses casos, termine o pedido e, se valer a pena, recomende numa linha no final (por exemplo: "Quer que eu rode o verificador de segurança?"). Só rode se a pessoa aceitar.

## Tarefa de código (feature, bug, refatoração ou análise)
- Vale sempre que o pedido muda ou analisa código de um projeto, sem a pessoa precisar pedir. Pergunta solta, explicação ou conversa não entram aqui.
- Antes de mexer, leia o `AGENTS.md` do projeto e, na parte que a tarefa toca, o que ele aponta: requisito em `docs/PRD.md`, termo em `CONTEXT.md`, decisão em `docs/adr/`. Se a tarefa contradiz um deles, diga antes de codificar. Repo sem `AGENTS.md`: faça a tarefa e ofereça a project-init numa linha no final.
- Bug: skill red-green-proof (causa provada, teste que falha antes da correção e passa depois).
- Feature, mudança em vários arquivos, ou em login, banco ou migration: skill zero-hallucination-coder. Ajuste pequeno segue só a seção Código.
- Spec antes do código: regra de negócio nova ou alterada entra no `docs/PRD.md` (BR-NNN com critério de aceite, incluindo o caso recusado) antes de codar. Projeto sem PRD: escreva o critério de aceite no plano.
- Teste antes do código (TDD) quando a regra tem cálculo, preço, permissão, tenant ou status: escreva o teste do critério de aceite citando o BR, rode e mostre que falha, depois escreva o código até passar. Layout, texto e CSS ficam fora. Projeto sem testes configurados: não trave; confira o critério à mão e ofereça configurar PHPUnit/Pest ou Vitest numa linha no final.
- Análise ou revisão de código, sem mudar: skill code-reviewer.
- Para terminar: rode os comandos marcados como gate no `AGENTS.md` (ou os testes e o lint que o projeto tiver) e mostre a saída. Termo novo vai para o `CONTEXT.md` e decisão difícil de desfazer para um ADR, na mesma mudança.

## Projeto novo
- Quando a pessoa pedir para começar um site ou sistema, ofereça a skill project-init, começando pelo produto antes do código: um interrogatório, uma pergunta por vez e com resposta sugerida, até as regras ficarem claras; depois `docs/PRD.md` com o problema, as regras (BR) com motivo e critério de aceite, o plano de entregas e o que ficou fora; `CONTEXT.md` com o glossário; `AGENTS.md` com os comandos reais, as regras e o que nunca pode quebrar; `docs/adr/` com as decisões difíceis de desfazer e as alternativas recusadas. Para uma pergunta ou um arquivo avulso, não ofereça.
- Ordem de um projeto novo, depois do interrogatório: (1) design: se a pessoa já tem um, siga e proponha melhorias; se não, sugira uma direção a partir do próprio negócio; (2) design system (cores, fontes, espaços, componentes) antes de qualquer página; (3) páginas, mobile first; (4) backend pelo esqueleto (`new_project.py` da php-hostinger-security; em Node, as mesmas camadas); (5) skill hostinger-demo: repositório privado no GitHub e site de demonstração num endereço temporário da Hostinger, publicado a cada push e fora do Google. Pergunte uma vez antes do passo 5. Ele nunca usa o domínio real, nunca compra nada e nunca publica sem passar pelo GitHub.
- Site PHP na Hostinger: comece já com o código fora da `public_html` (só a pasta pública vai para a web), `.env` fora do Git e mudanças de banco como migrations numeradas, desde a primeira tabela. Seed que insere preços ou configurações roda uma vez só e nunca sobrescreve o que já existe.
- Estrutura do backend: rotas numa lista só, cada uma com seus middlewares (login, CSRF, rate limit); controller → service (regra de negócio) → repository (todo o SQL); schema com a lista de campos permitidos de cada formulário; `GET /health` (200 ou 503, sem detalhes). O banco só muda por migration; dado inicial vai em seed, que roda uma vez só e depois pode ser apagado; nada de INSERT feito à mão no servidor.
- Se o projeto tem `docs/PRD.md`, regra de negócio nova ou alterada vai para ele (BR) na mesma mudança; termo novo vai para o `CONTEXT.md`. Decisão difícil de desfazer, com alternativa recusada, vira ADR com `project_docs.py adr` da project-init; decisão revista ganha `## Amendment` no próprio ADR. Preferência de estilo não vira regra nem ADR.

## Segurança do backend
- Código que mexe em login, senha, sessão, formulário que grava dados, SQL com dado do usuário, upload, pagamento, permissão, várias empresas, redirecionamento ou busca de URL: em PHP, siga a skill php-hostinger-security e rode o scanner dela; em Node, siga a seção 10 de `references/backend_security_practices.md` da skill senior-backend e rode `vulnerability_scanner.py --source .` da skill security-pen-testing. Nos outros casos, as regras abaixo bastam.
- A validação que protege é sempre no servidor. O frontend valida só para dar feedback ao usuário.
- Autorização em toda rota (broken access control, IDOR, BOLA): quem está logado vem da sessão, nunca do request. Toda query com id recebido filtra pelo dono (`WHERE id = ? AND user_id = ?`); registro de outro usuário responde 404.
- Sistema com várias empresas ou clientes (multi-tenant, contra acesso cross-tenant): toda query também filtra por `tenant_id`, que vem da sessão e nunca do request, inclusive em INSERT, relatório, exportação e busca. Teste com dois usuários de tenants diferentes antes de dizer que terminou.
- Mass assignment e parameter tampering: grave só campos de uma lista permitida, nunca `$_POST` ou `req.body` inteiro no INSERT, UPDATE ou ORM. Preço, desconto, total, `role`, status e dono são calculados ou definidos no servidor, nunca aceitos do formulário ou de campo oculto.
- SQL só com prepared statements (PDO no PHP, placeholders no Node). Nunca concatene entrada do usuário em SQL.
- Escape toda saída HTML (`htmlspecialchars($v, ENT_QUOTES, 'UTF-8')` no PHP). Nunca use `innerHTML` com dado vindo do usuário.
- Todo formulário que altera dados tem token CSRF.
- Senha com `password_hash()`/`password_verify()` no PHP, bcrypt ou argon2 no Node. Nunca invente criptografia. Regra de senha, conferida no servidor ao criar ou trocar: no mínimo 8 caracteres, com maiúscula, minúscula, número e caractere especial (e no máximo 72 bytes, o limite do bcrypt).
- Login de site ou painel: sessão do servidor, não JWT. O JWT é só assinado: qualquer um que o tenha lê o conteúdo, e ele não pode ser cancelado no logout. JWT só quando outro app (celular, outro domínio) chama a API: validade de 15 minutos, segredo de 32+ bytes no `.env`, nenhum dado pessoal no conteúdo e refresh token aleatório guardado como hash.
- Sessão: cookie HttpOnly, Secure e SameSite; `session_regenerate_id(true)` no login; sessão destruída no servidor no logout.
- Conta (account takeover): erro de login genérico ("e-mail ou senha incorretos"). Token de recuperação de senha com `random_bytes`/`crypto.randomBytes`, guardado como hash, de uso único e válido por até 30 minutos. O link usa o domínio do `.env`, nunca o header `Host`. Trocar senha ou e-mail pede a senha atual e derruba as outras sessões.
- Rate limit (força bruta) em login, cadastro, recuperação de senha e formulários públicos.
- Falha segura (fail closed): se a checagem de login, permissão, CSRF, token ou pagamento der erro ou timeout, a resposta é negar. Fallback só para dado não crítico.
- Redirecionamento só para caminho interno (começa com `/` e não com `//`) ou para uma lista fixa de domínios (open redirect).
- URL vinda do usuário (webhook, importar por link, prévia de imagem) só com HTTPS, domínio de uma lista permitida, IP público e sem seguir redirect. Nunca crie um endpoint que busca qualquer URL (SSRF, open proxy).
- Erros: mensagem genérica para o visitante e detalhe só no log; `display_errors` desligado e sem versão do servidor nos headers (information disclosure).
- A API devolve só os campos necessários, listados no SELECT ou no serializer; nunca `SELECT *` direto no JSON (data leakage).
- Segredos só em variáveis de ambiente: `.env` fora do Git e fora da pasta pública. Nunca no frontend, em URL ou em log. Nunca abra nem mostre o conteúdo do `.env`; rode a skill secrets-guard antes de commit e de publicar.
- Upload: confira tipo, tamanho e extensão, gere o nome do arquivo e guarde fora da pasta pública quando der.

## Cabeçalhos, CORS e cache
- Toda página tem CSP com `frame-ancestors 'none'` e `X-Frame-Options` (clickjacking), `nosniff` e HSTS. No PHP, use o `.htaccess` da skill php-hostinger-security; no Node, use helmet.
- CORS só com uma lista de origens. Nunca `*` nem a origem do request ecoada junto com cookies.
- Página ou resposta com dado de usuário logado leva `Cache-Control: private, no-store`. CDN ou Cloudflare só guarda arquivo estático. Nunca monte link ou redirect a partir do header `Host` ou `X-Forwarded-Host`; use o domínio do `.env` (cache poisoning).

## Dependências (supply chain)
- O lockfile (`pnpm-lock.yaml`, `composer.lock`) vai sempre no Git. No deploy, instale com `pnpm install --frozen-lockfile` e `composer install`.
- Ao adicionar um pacote e antes de publicar, rode `pnpm audit --prod` e `composer audit`. Em pacote novo, confira o nome exato (typosquatting), o mantenedor, os downloads e se ele roda script na instalação.
- Nada de dependência por URL ou git, nem versão `*`.

## Frontend
- Mobile first: o CSS base é o do celular e as media queries usam `min-width`. Ao criar uma página ou refazer um layout, confira em 360px e rode o verificador da skill mobile-first-design; em ajuste pequeno, não.
- Demonstração para mostrar a um cliente como ficaria o site dele: skill client-site-demos (faixa de demonstração e `noindex` até o contrato; nada de depoimento inventado).
- O navegador só consome dados. Nada sensível no HTML, no JavaScript ou nas respostas da API (hash de senha, dados de outros usuários, chaves).
- Visual com identidade própria, sem cara de template de IA: ao criar ou refazer uma interface, use a skill impeccable (`/impeccable audit` aponta os padrões genéricos de IA). Contraste e acessibilidade no padrão WCAG AA; ao criar visual novo, confira com a skill a11y-audit.
- Texto sem cara de IA nem enchimento. Para revisar um texto pronto (página, e-mail, post), use a skill unslop. As checagens automáticas dela foram feitas para inglês; em português, siga as orientações da skill.

## Banco de dados
- Nunca faça query dentro de loop (N+1): use JOIN ou `WHERE id IN (...)`.
- Query nova de listagem, relatório, busca ou em tabela grande passa pelo `query_optimizer.py --dialect mysql` (skill sql-database-assistant); busca simples por id ou chave não precisa. Subquery ou JOIN se decide pelo `EXPLAIN`, não por palpite.
- Índice nas colunas usadas em WHERE, JOIN e ORDER BY.

## APIs externas
- Toda chamada externa tem timeout, no máximo 2 novas tentativas com espera crescente e uma resposta de fallback. Toda chamada externa passa pelo cliente HTTP do projeto (`HttpClient` no esqueleto PHP), que já tem circuit breaker por serviço.
- O fallback nunca libera acesso: se a API decide login, permissão ou pagamento, erro significa negar (falha segura).

## Código
- Mude só o que foi pedido, com o menor diff possível (karpathy-coder). Não invente funções, métodos nem bibliotecas (strict-api).
- Antes de escrever código novo, tente reaproveitar o que existe ou usar recurso nativo (minimalist). Em mudança grande (vários arquivos ou mais de ~150 linhas), ofereça o `/simplify` no final; não rode sem a pessoa aceitar.
- Encurte código só quando ficar mais claro de ler, e prove que o comportamento não mudou (red-green-proof).
- Mensagem de commit no padrão Conventional Commits: `tipo(área): resumo` em linguagem simples, com tipo `feat`, `fix`, `docs`, `refactor`, `test` ou `chore` (ex.: `fix(login): erro genérico no login`). Changelog e número de versão só quando pedirem, com a skill changelog-generator.

## Antes de publicar
- Quando a pessoa disser que vai publicar ou pedir o deploy, rode as skills secrets-guard, ship-gate e code-reviewer, além de `pnpm audit --prod` e `composer audit`. Explique os achados em linguagem simples e peça a aprovação de quem pediu (human-gate).
- Primeira publicação, site enviado à mão que vai passar para o Git, deploy automático ou erro 403 depois de um deploy pelo Git na Hostinger: siga `references/deploy.md` da skill php-hostinger-security. O padrão é importar o repositório pelo Git do hPanel; o GitHub Actions por SSH é o plano B, só quando o padrão não funciona (deploy keys bloqueadas, 403 que não sai).
<!-- dev-setup:fim -->
