# Origem e licenças das skills

As pastas em `skills/` vêm de três repositórios ou foram escritas para este kit. Para atualizar as copiadas, copie de novo as mesmas pastas, troque o commit abaixo e reaplique as alterações listadas.

## alirezarezvani/claude-skills (MIT)
Commit `5434623a`. Licença em [`licenses/claude-skills-MIT.txt`](licenses/claude-skills-MIT.txt) (© 2025 Alireza Rezvani).

| Skill | Pasta de origem | Créditos |
|---|---|---|
| karpathy-coder | `engineering/karpathy-coder/skills/karpathy-coder` | princípios de Andrej Karpathy |
| strict-api | `engineering/strict-api` | |
| minimalist | `engineering/minimalist` | |
| grill-me | `engineering/grill-me/skills/grill-me` | derivada de Matt Pocock, mattpocock/skills (MIT) |
| grill-with-docs | `engineering/grill-with-docs/skills/grill-with-docs` | derivada de Matt Pocock, mattpocock/skills (MIT) |
| zero-hallucination-coder | `engineering/zero-hallucination-coder/skills/zero-hallucination-coder` | contribuição de mehanshbarthwal-lab |
| ship-gate | `engineering/skills/ship-gate` | |
| code-reviewer | `engineering-team/skills/code-reviewer` | |
| senior-backend | `engineering-team/skills/senior-backend` | |
| security-pen-testing | `engineering-team/skills/security-pen-testing` | |
| dependency-auditor | `engineering/skills/dependency-auditor` | |
| skill-security-auditor | `engineering/skills/skill-security-auditor` | |
| sql-database-assistant | `engineering/skills/sql-database-assistant` | |
| performance-profiler | `engineering/skills/performance-profiler` | |
| database-designer | `engineering/skills/database-designer` | |
| a11y-audit | `engineering-team/a11y-audit/skills/a11y-audit` | |
| ui-design-system | `product-team/skills/ui-design-system` | |
| human-gate | `engineering/human-gate/skills/human-gate` | conceito de petergyang/human-review (MIT) |
| red-green-proof | `engineering-team/skills/red-green-proof` | |
| code-tour | `engineering/code-tour/skills/code-tour` | |
| write-a-skill | `engineering/write-a-skill/skills/write-a-skill` | derivada de Matt Pocock, mattpocock/skills (MIT) |
| full-page-screenshot | `engineering/skills/full-page-screenshot` | |
| session-handoff | `productivity/handoff/skills/session-handoff` | inspirada em Matt Pocock |
| fable-goal | `productivity/fable-goal/skills/fable-goal` | de duncan-buildroom/freeskills ("Free to use and modify") |
| changelog-generator | `engineering/skills/changelog-generator` | |

### Alterações feitas nas cópias

- **Sem arquivos de teste:** removidos `expected_outputs/` (a11y-audit, code-reviewer, database-designer, dependency-auditor, karpathy-coder), os exemplos de entrada usados só em teste (`a11y-audit/assets/sample-component.tsx`, `code-reviewer/assets/sample_*`, `dependency-auditor/assets/sample_*`, `test-inventory.json`, `test-project/`) e as linhas das docs que citavam esses arquivos. Os `assets/sample_*` do database-designer ficaram, porque o fluxo da skill manda copiá-los como formato de entrada.
- **grill-with-docs:** a seção "Companion" do `SKILL.md` citava um agente e um comando que só existem no plugin original; foi trocada por uma nota sobre a project-init.
- **dependency-auditor:** o `dep_scanner.py` ganhou leitura de `pnpm-lock.yaml`, `composer.json` e `composer.lock`. Ele também passou a ignorar `node_modules/`, `vendor/` e `.git/` e a recomendar o comando de auditoria ao vivo de cada lockfile (`pnpm audit --prod`, `composer audit`...). Corrigido um bug do original: cada CVE era contada duas vezes quando o nome do pacote já estava em minúsculas. O `SKILL.md` ganhou a tabela de auditorias ao vivo, a checagem de supply chain antes de adicionar pacote e uma descrição honesta da lista de CVEs embutida.
- **security-pen-testing:** o `SKILL.md` ganhou cross-tenant, parameter tampering, account takeover, open redirect, open proxy, cache poisoning/deception, clickjacking/CSP e fail open, e passou a usar `pnpm audit`/`composer audit`. O `references/attack_patterns.md` ganhou as seções com os roteiros desses testes.
- **changelog-generator:** a descrição ganhou "Not for writing a single commit message (unslop-commit does that)", para não abrir a skill a cada commit. O `references/hotfix-procedures.md` troca `npm test`/`npm audit` por `pnpm test`/`pnpm audit --prod`. O `assets/sample_git_log.txt` ficou, porque o `SKILL.md` o usa como exemplo do formato de entrada do `version_bumper.py`.
- **senior-backend:** o `references/backend_security_practices.md` ganhou a seção 10 (regras do dev-setup em Node: dono e tenant, mass assignment, reset de senha, fail closed, redirect, SSRF, headers/CORS/cache, pnpm) e itens no checklist final; a tabela de referências do `SKILL.md` aponta para ela.

## pbakaus/impeccable (Apache-2.0)
Commit `02523aec`. Licença em [`licenses/impeccable-Apache-2.0.txt`](licenses/impeccable-Apache-2.0.txt) e avisos de terceiros em [`licenses/impeccable-NOTICE.md`](licenses/impeccable-NOTICE.md) (as referências de iOS e Android derivam de ehmo/platform-design-skills, MIT). © Paul Bakaus.

| Skill | Pasta de origem |
|---|---|
| impeccable | `.claude/skills/impeccable` |

Copiada sem alterações. Substitui a `frontend-design` (anthropics/skills), que saiu do kit por cobrir o mesmo assunto. Os scripts dela baixam o "engine" do detector para `~/.impeccable` só quando um comando precisa dele, e só aceitam o binário listado em `scripts/engine-checksums.txt` (SHA256). Os alertas CRITICAL do skill-security-auditor nela são falsos positivos: `RegExp.exec()` do JavaScript confundido com execução de código.

## MohamedAbdallah-14/unslop (MIT)
Commit `3ea65dbe`. Licença em [`licenses/unslop-MIT.txt`](licenses/unslop-MIT.txt).

| Skill | Pasta de origem |
|---|---|
| unslop, unslop-review, unslop-commit, unslop-reasoning, unslop-help, unslop-file | `plugins/unslop/skills/<nome>` |

### Alterações feitas nas cópias
- **Só as skills:** ficaram de fora os manifestos do plugin, os hooks (`SessionStart`/`UserPromptSubmit`), o pacote Python completo, os benchmarks e os testes do repositório.
- Os scripts da `unslop-file` rodam só com a biblioteca padrão no modo `--deterministic`. O modo de reescrita usa `ANTHROPIC_API_KEY` (SDK oficial) ou o próprio `claude --print`, e os detectores opcionais (`torch`, `transformers`) só são importados se instalados à parte; nada é instalado sozinho. Os alertas do skill-security-auditor (leitura da chave e mensagens "pip install") foram conferidos e são esse uso.

## Escritas para este kit

Sem código de terceiros. Os scripts usam só a biblioteca padrão do Python (a secrets-guard usa também o comando `git`). A hostinger-demo usa o servidor MCP oficial da Hostinger (`@hostinger/mcp`, licença do próprio pacote), instalado à parte com o comando que a skill mostra.

| Skill | O que faz |
|---|---|
| php-hostinger-security | receitas de PHP seguro para hospedagem compartilhada + scanner (SQL injection, XSS, CSRF, segredos, N+1) + esqueleto de projeto PHP (`new_project.py`: rotas, middlewares, services, repositories, schemas, `/health`, migrations e seeds de uso único, circuit breaker) |
| mobile-first-design | regras mobile first e contra a "cara de IA" + verificador de HTML/CSS |
| client-site-demos | demonstração do site do cliente a partir de um briefing + verificador da demo |
| project-init | cria e confere `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md` e `docs/adr/` em qualquer linguagem; `project_docs.py adr` cria o próximo ADR numerado |
| secrets-guard | confere com o git se credenciais estão fora do repositório, sem abrir o `.env` |
| hostinger-demo | liga o projeto novo à Hostinger: repositório privado no GitHub, site de demonstração num endereço temporário pelo MCP oficial (só hospedagem), deploy a cada push, cron de migrations + verificador do link no ar |
