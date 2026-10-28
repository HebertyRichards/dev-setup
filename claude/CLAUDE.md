<!-- dev-setup:inicio | gerado pelo dev-setup e substituido a cada execucao; escreva as suas regras fora deste bloco -->
# Regras do dev-setup (valem em qualquer projeto)

Ambiente: sites e sistemas em PHP 8.4 ou Node 24, com MariaDB/MySQL, publicados na Hostinger. Quem pede pode não saber programar: explique em português simples, mostre o resultado antes de dizer que terminou e peça confirmação antes de qualquer coisa difícil de desfazer. Scripts Python das skills: `python` no Windows, `python3` no Linux.

## Segurança do backend
- A validação que protege é sempre no servidor. O frontend valida só para dar feedback ao usuário.
- SQL só com prepared statements (PDO no PHP, placeholders no Node). Nunca concatene entrada do usuário em SQL.
- Escape toda saída HTML (`htmlspecialchars($v, ENT_QUOTES, 'UTF-8')` no PHP). Nunca use `innerHTML` com dado vindo do usuário.
- Todo formulário que altera dados tem token CSRF.
- Senha com `password_hash()`/`password_verify()` no PHP, bcrypt ou argon2 no Node. Nunca invente criptografia.
- Sessão: cookie HttpOnly, Secure e SameSite; `session_regenerate_id(true)` no login; sessão destruída no servidor no logout.
- Rate limit em login, cadastro, recuperação de senha e formulários públicos.
- Segredos só em variáveis de ambiente: `.env` fora do Git e fora da pasta pública. Nunca no frontend, em URL ou em log.
- Upload: confira tipo, tamanho e extensão, gere o nome do arquivo e guarde fora da pasta pública quando der.

## Frontend
- Mobile first: o CSS base é o do celular e as media queries usam `min-width`. Confira em 360px antes de olhar o desktop.
- O navegador só consome dados. Nada sensível no HTML, no JavaScript ou nas respostas da API (hash de senha, dados de outros usuários, chaves).
- Visual com identidade própria (skill frontend-design), sem cara de template de IA nem texto de enchimento. Contraste e acessibilidade no padrão WCAG AA (skill a11y-audit).

## Banco de dados
- Nunca faça query dentro de loop (N+1): use JOIN ou `WHERE id IN (...)`.
- Toda query nova passa pelo `query_optimizer.py --dialect mysql` (skill sql-database-assistant). Subquery ou JOIN se decide pelo `EXPLAIN`, não por palpite.
- Índice nas colunas usadas em WHERE, JOIN e ORDER BY.

## APIs externas
- Toda chamada externa tem timeout, no máximo 2 novas tentativas com espera crescente e uma resposta de fallback. Circuit breaker só para API que cai com frequência.

## Código
- Mude só o que foi pedido, com o menor diff possível (karpathy-coder). Não invente funções, métodos nem bibliotecas (strict-api).
- Antes de escrever código novo, tente reaproveitar o que existe ou usar recurso nativo (minimalist). Antes de terminar, rode `/simplify`.
- Encurte código só quando ficar mais claro de ler, e prove que o comportamento não mudou (red-green-proof).

## Antes de publicar
- Rode as skills ship-gate e code-reviewer, explique os achados em linguagem simples e peça a aprovação de quem pediu (human-gate).
<!-- dev-setup:fim -->
