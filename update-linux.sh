#!/usr/bin/env bash
# Atualiza o dev-setup: baixa a versao nova do repositorio (git pull) e roda o setup de novo.
# O setup confere cada peca e so muda o que o kit novo pede (skills e regras do Claude,
# versoes minimas, pecas novas). O que ja esta em dia fica como esta.
#
# Uso (as mesmas variaveis do setup-linux.sh valem aqui):
#   bash update-linux.sh
#   PHP_BRANCH=8.5 SKIP_T3CODE=1 bash update-linux.sh
#
# Tudo fica dentro de main(): o bash le o script aos poucos, e o git pull pode trocar este arquivo.
set -euo pipefail

main() {
  local dir user before after
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  # Com sudo, o git roda como quem chamou: o repositorio continua sendo seu, nao do root
  user="${SUDO_USER:-${DOAS_USER:-$(id -un)}}"
  git_user() {
    if [ "$(id -un)" = "$user" ]; then
      git -C "$dir" "$@"
    else
      runuser -u "$user" -- env HOME="$(getent passwd "$user" | cut -d: -f6)" git -C "$dir" "$@"
    fi
  }
  die() { printf '\033[1;31mERRO: %s\033[0m\n' "$*" >&2; exit 1; }

  printf '\n\033[1;36m==> %s\033[0m\n' "Baixando a versao nova do dev-setup (git pull)"
  command -v git >/dev/null 2>&1 || die "git nao encontrado: sudo apt install git (ou sudo dnf install git)"
  # Exige que este script esteja no repositorio: um ZIP extraido dentro de outro repo nao puxa o repo errado
  git_user ls-files --error-unmatch update-linux.sh >/dev/null 2>&1 ||
    die "esta pasta nao veio de um \"git clone\" (foi baixada em ZIP?). Baixe o ZIP de novo e rode o setup-linux.sh, ou clone com Git (README, secao 4)."
  before="$(git_user rev-parse HEAD)"
  git_user pull --ff-only ||
    die "o git pull nao conseguiu atualizar, e nada foi mudado na maquina. Causas comuns: um arquivo desta pasta foi editado e tambem mudou no repositorio (git status mostra qual), falta de internet ou de acesso ao repositorio."
  after="$(git_user rev-parse HEAD)"
  if [ "$before" = "$after" ]; then
    echo "Ja estava na versao mais nova. O setup roda mesmo assim, para conferir a maquina."
  else
    echo "O que mudou:"
    git_user log --oneline --no-decorate "$before..$after" | sed 's/^/  /'
  fi

  printf '\n\033[1;36m==> %s\033[0m\n' "Aplicando na maquina (setup-linux.sh)"
  exec bash "$dir/setup-linux.sh"
}

main "$@"; exit
