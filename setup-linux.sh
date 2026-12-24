#!/usr/bin/env bash
# Ambiente de desenvolvimento espelhando a Hostinger (o que ele instala: README, secao 2).
# Distros: Ubuntu 22.04/24.04, Debian 11/12/13 (apt) e Fedora, RHEL/AlmaLinux/Rocky 8-10 (dnf).
#
# Uso:
#   bash setup-linux.sh                 # usuario normal: pede sudo/doas so quando precisa
#   sudo bash setup-linux.sh            # tambem funciona: o nvm vai para quem chamou o sudo
#   PHP_BRANCH=8.5 bash setup-linux.sh  # outro ramo do PHP (8.2, 8.3, 8.4 ou 8.5)
#   NODE_DEFAULT=26 bash setup-linux.sh # outra versao padrao do Node
#   CLAUDE_HOME=/outra/pasta bash setup-linux.sh  # onde vao as skills (padrao: ~/.claude)
#   SKIP_POSTGRES=1 SKIP_REDIS=1 bash setup-linux.sh  # nao instala o PostgreSQL / o Redis
#   SKIP_T3CODE=1 bash setup-linux.sh   # nao instala o T3 Code
#   WITH_DOCKER=1 bash setup-linux.sh   # instala tambem o Docker (so se voce pedir)
#   SKIP_LOGINS=1 bash setup-linux.sh   # nao pergunta pelos logins (automacao)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHP_BRANCH="${PHP_BRANCH:-8.4}"
NODE_MAJORS="${NODE_MAJORS:-22 24 26}"
NODE_DEFAULT="${NODE_DEFAULT:-24}"
NVM_VERSION="v0.40.8"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mAVISO: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mERRO: %s\033[0m\n' "$*" >&2; exit 1; }

# Primeiro patch corrigido de cada ramo (advisory do PHP de 21/10/2026)
php_min_patch() {
  case "$1" in
    8.2) echo 35 ;; 8.3) echo 36 ;; 8.4) echo 27 ;; 8.5) echo 12 ;;
  esac
}

# --- privilegios: root direto, sudo ou doas -----------------------------------
if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
elif command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
elif command -v doas >/dev/null 2>&1; then
  SUDO="doas"
else
  die "rode como root ou instale sudo/doas"
fi

TARGET_USER="${SUDO_USER:-${DOAS_USER:-$(id -un)}}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_SHELL="$(getent passwd "$TARGET_USER" | cut -d: -f7)"

# Roda um script bash como TARGET_USER (o nvm e por usuario, nunca do root por engano)
as_user() {
  local script="$1"; shift
  if [ "$(id -un)" = "$TARGET_USER" ]; then
    bash -c "$script" bash "$@"
  else
    runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" SHELL="$TARGET_SHELL" bash -c "$script" bash "$@"
  fi
}

apt_get() { $SUDO env DEBIAN_FRONTEND=noninteractive apt-get "$@"; }

# Servico no ar: reinicia so se a config mudou ($2=1); se ja esta rodando e nada mudou, nao mexe
ensure_service() {
  if [ -d /run/systemd/system ]; then
    if [ "${2:-0}" = 1 ]; then
      $SUDO systemctl enable "$1"
      $SUDO systemctl restart "$1"
    elif ! systemctl is-active --quiet "$1"; then
      $SUDO systemctl enable --now "$1"
    fi
  elif command -v service >/dev/null 2>&1; then
    if [ "${2:-0}" = 1 ] || ! $SUDO service "$1" status >/dev/null 2>&1; then
      $SUDO service "$1" restart || warn "nao consegui iniciar o servico $1"
    fi
  else
    warn "sem systemd: inicie o $1 manualmente"
  fi
}

# Pacote ja instalado? (apt: dpkg; dnf: rpm, aceitando quem "provides" o nome)
pkg_installed() {
  if [ "$PM" = apt ]; then dpkg -s "$1" >/dev/null 2>&1; else rpm -q --whatprovides "$1" >/dev/null 2>&1; fi
}

install_missing() {
  local p missing=()
  for p in "$@"; do pkg_installed "$p" || missing+=("$p"); done
  if [ "${#missing[@]}" -eq 0 ]; then echo "ja instalados ($*): nada a fazer"; return 0; fi
  if [ "$PM" = apt ]; then
    apt_get update
    apt_get install -y "${missing[@]}"
  else
    $SUDO dnf install -y "${missing[@]}"
  fi
}

# --- distro -------------------------------------------------------------------
[ -r /etc/os-release ] || die "nao achei /etc/os-release"
. /etc/os-release
DISTRO_ID="${ID:-}"
DISTRO_LIKE=" ${ID_LIKE:-} "
if command -v apt-get >/dev/null 2>&1; then
  PM=apt
elif command -v dnf >/dev/null 2>&1; then
  PM=dnf
else
  die "distro nao suportada (precisa de apt ou dnf): ${PRETTY_NAME:-desconhecida}"
fi

[ -n "$(php_min_patch "$PHP_BRANCH")" ] || die "PHP_BRANCH invalido: $PHP_BRANCH (use 8.2, 8.3, 8.4 ou 8.5)"
case " $NODE_MAJORS " in *" $NODE_DEFAULT "*) ;; *) die "NODE_DEFAULT ($NODE_DEFAULT) precisa estar em NODE_MAJORS ($NODE_MAJORS)" ;; esac

# --- PHP ----------------------------------------------------------------------
# Repos de terceiros porque o PHP das distros fica num patch antigo (com correcao
# retroportada), e ai nao da para provar pela versao que esta corrigido.
install_php_apt() {
  apt_get update
  if [ "$DISTRO_ID" = ubuntu ] || [[ "$DISTRO_LIKE" == *" ubuntu "* ]]; then
    local codename="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
    curl -fsIo /dev/null "https://ppa.launchpadcontent.net/ondrej/php/ubuntu/dists/${codename}/Release" ||
      die "o PPA ondrej/php nao tem pacotes para '${codename}' (so Ubuntu 22.04/24.04 LTS)"
    apt_get install -y software-properties-common
    $SUDO add-apt-repository -y ppa:ondrej/php
  elif [ "$DISTRO_ID" = debian ] || [[ "$DISTRO_LIKE" == *" debian "* ]]; then
    local tmp; tmp="$(mktemp -d)"
    curl -fsSLo "$tmp/keyring.deb" https://packages.sury.org/debsuryorg-archive-keyring.deb
    $SUDO dpkg -i "$tmp/keyring.deb"
    rm -rf "$tmp"
    curl -fsIo /dev/null "https://packages.sury.org/php/dists/${VERSION_CODENAME}/Release" ||
      die "o repo packages.sury.org nao tem pacotes para '${VERSION_CODENAME}'"
    echo "deb [signed-by=/usr/share/keyrings/debsuryorg-archive-keyring.gpg] https://packages.sury.org/php/ ${VERSION_CODENAME} main" |
      $SUDO tee /etc/apt/sources.list.d/php.list >/dev/null
  else
    die "distro apt nao suportada: ${PRETTY_NAME:-?}"
  fi
  apt_get update
  local ext pkgs=()
  for ext in cli mysql curl mbstring xml zip gd intl bcmath; do pkgs+=("php${PHP_BRANCH}-${ext}"); done
  apt_get install -y "${pkgs[@]}"
  $SUDO update-alternatives --set php "/usr/bin/php${PHP_BRANCH}"
}

install_php_dnf() {
  if [ "$DISTRO_ID" = fedora ]; then
    # Fedora publica o PHP upstream direto; o ramo e o da versao do Fedora
    warn "Fedora: usando o PHP do proprio Fedora (PHP_BRANCH e ignorado aqui)"
  else
    local el; el="$(rpm -E %rhel)"
    [[ "$el" =~ ^[0-9]+$ ]] || die "distro dnf nao suportada: ${PRETTY_NAME:-?}"
    $SUDO dnf install -y "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${el}.noarch.rpm" \
                         "https://rpms.remirepo.net/enterprise/remi-release-${el}.rpm"
    # CRB/PowerTools tem dependencias do EPEL; no RHEL pago pode precisar de subscription-manager
    $SUDO dnf config-manager --set-enabled crb 2>/dev/null ||
      $SUDO dnf config-manager --set-enabled powertools 2>/dev/null || true
    $SUDO dnf module reset -y php
    $SUDO dnf module enable -y "php:remi-${PHP_BRANCH}"
  fi
  $SUDO dnf install -y php-cli php-common php-mysqlnd php-pdo php-mbstring php-xml php-gd php-intl php-bcmath php-pecl-zip
}

# Algumas distros poem sufixo na versao: 8.4.27-1ubuntu...
php_version() { "${1:-php}" -r 'echo PHP_VERSION;' 2>/dev/null || true; }

php_ok() {
  [[ "$1" =~ ^([0-9]+\.[0-9]+)\.([0-9]+) ]] || return 1
  [ "${BASH_REMATCH[1]}" = "$PHP_BRANCH" ] && [ "${BASH_REMATCH[2]}" -ge "$(php_min_patch "$PHP_BRANCH")" ]
}

ensure_php() {
  local v
  v="$(php_version)"
  if php_ok "$v"; then
    echo "PHP $v ja instalado em $(command -v php): nada a fazer"
    return 0
  fi
  if [ "$PM" = apt ] && php_ok "$(php_version "/usr/bin/php${PHP_BRANCH}")"; then
    echo "PHP ${PHP_BRANCH} ja instalado; so apontando o comando php para ele"
    $SUDO update-alternatives --set php "/usr/bin/php${PHP_BRANCH}"
    return 0
  fi
  "install_php_${PM}"
  PHP_INSTALLED_NOW=1
}

check_php() {
  local v branch patch min
  v="$(php -r 'echo PHP_VERSION;')"
  [[ "$v" =~ ^([0-9]+\.[0-9]+)\.([0-9]+) ]] || die "nao entendi a versao do PHP: $v"
  branch="${BASH_REMATCH[1]}"; patch="${BASH_REMATCH[2]}"
  min="$(php_min_patch "$branch")"
  if [ -n "$min" ]; then
    [ "$patch" -ge "$min" ] || die "PHP $v continua vulneravel (CVE-2026-109618/109619): precisa de ${branch}.${min} ou mais nova"
  elif printf '%s\n' "$branch" 8.5 | sort -V -C; then
    die "PHP $v e de um ramo sem correcao oficial: use 8.2 ou mais novo"
  fi
  echo "PHP $v OK (corrigido)"
}

# Mitigacao que o PHP recomendou em 23/10/2026 para a CVE-2026-115560 (ainda sem release)
# Num PHP que ja existia (de antes do setup) nao mexe: so avisa. Grava o arquivo se o PHP foi
# instalado agora ou se o arquivo do dev-setup ja existe (execucao anterior).
php_hardening() {
  local scan base d dirs want="; dev-setup: mitigacao recomendada pelo PHP (CVE-2026-115560)
session.upload_progress.enabled = 0"
  scan="$(php -r 'echo PHP_CONFIG_FILE_SCAN_DIR;')"
  [ -n "$scan" ] || { warn "PHP sem pasta conf.d; adicione 'session.upload_progress.enabled = 0' ao php.ini"; return 0; }
  base="${scan%/cli/conf.d}"
  if [ "$base" != "$scan" ]; then dirs=("$base"/*/conf.d); else dirs=("$scan"); fi  # Debian: cli, fpm, apache2...
  if [ -z "${PHP_INSTALLED_NOW:-}" ] && [ ! -f "$scan/99-dev-setup.ini" ]; then
    [ "$(php -r "echo ini_get('session.upload_progress.enabled');")" = 1 ] &&
      warn "adicione 'session.upload_progress.enabled = 0' ao php.ini (mitigacao da CVE-2026-115560)"
    return 0
  fi
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    [ "$(cat "$d/99-dev-setup.ini" 2>/dev/null)" = "$want" ] && continue   # ja esta certo
    printf '%s\n' "$want" | $SUDO tee "$d/99-dev-setup.ini" >/dev/null
  done
}

php_check_modules() {
  local m mods
  mods="$(php -m)"
  for m in mysqli pdo_mysql mbstring intl; do
    grep -qix "$m" <<<"$mods" || warn "extensao $m nao esta ativa no PHP"
  done
}

# Extensao do PostgreSQL. Fora do install_php_* para valer tambem num PHP que ja estava instalado.
php_pgsql() {
  if grep -qix pdo_pgsql <<<"$(php -m)"; then return 0; fi
  if [ "$PM" = apt ] && pkg_installed "php${PHP_BRANCH}-cli"; then install_missing "php${PHP_BRANCH}-pgsql" || true
  elif [ "$PM" = dnf ] && pkg_installed php-cli; then install_missing php-pgsql || true; fi
  grep -qix pdo_pgsql <<<"$(php -m)" || warn "extensao pdo_pgsql nao esta ativa no PHP (so faz falta em projeto com PostgreSQL)"
}

install_composer() {
  if command -v composer >/dev/null 2>&1; then
    echo "Composer ja instalado em $(command -v composer): nada a fazer"
    return 0
  fi
  local tmp expected; tmp="$(mktemp -d)"
  curl -fsSLo "$tmp/composer.phar" https://getcomposer.org/download/latest-stable/composer.phar
  expected="$(curl -fsSL https://getcomposer.org/download/latest-stable/composer.phar.sha256)"
  echo "${expected%% *}  $tmp/composer.phar" | sha256sum -c --quiet - || die "SHA256 do Composer nao confere"
  $SUDO install -m 0755 "$tmp/composer.phar" /usr/local/bin/composer
  rm -rf "$tmp"
  composer --version
}

# --- MariaDB ------------------------------------------------------------------
# Versao minima de um banco que NAO veio pelo gerenciador de pacotes (instalacao manual, XAMPP
# para Linux...): linhas com suporte em out/2026. Banco da distro e mantido pela distro.
db_supported() {  # $1 = saida do "mysqld --version"
  [[ "$1" =~ Ver[[:space:]]+([0-9]+)\.([0-9]+)\. ]] || return 1
  local major="${BASH_REMATCH[1]}" minor="${BASH_REMATCH[2]}"
  if [[ "$1" == *MariaDB* ]]; then
    [ "$major" -gt 10 ] || { [ "$major" -eq 10 ] && [ "$minor" -ge 11 ]; }
  else
    [ "$major" -gt 8 ] || { [ "$major" -eq 8 ] && [ "$minor" -ge 4 ]; }
  fi
}

db_listen_check() {  # $1 = porta, $2 = o que por na config para ficar so local
  local port="${1:-3306}" setting="${2:-bind-address = 127.0.0.1}"
  command -v ss >/dev/null 2>&1 || return 0
  if ss -ltnH "sport = :$port" 2>/dev/null | awk '{print $4}' | grep -qE "^(0\.0\.0\.0|\*|\[::\]):$port\$"; then
    warn "o banco da porta $port aceita conexoes de outros computadores; para so local, use $setting"
  fi
}

install_mariadb() {
  local cnf_dir pkg exe pid ver changed=0
  local want="[mysqld]
# dev-setup: so conexoes locais (mude se precisar de acesso remoto)
bind-address = 127.0.0.1"
  if [ "$PM" = apt ]; then cnf_dir=/etc/mysql/mariadb.conf.d; else cnf_dir=/etc/my.cnf.d; fi

  # 1) Banco da distro ja instalado, mas nao por este setup: nao mexe
  if [ ! -f "$cnf_dir/99-dev-setup.cnf" ]; then
    for pkg in mariadb-server mysql-server community-mysql-server mysql-community-server MariaDB-server; do
      pkg_installed "$pkg" || continue
      echo "Banco ja instalado pela distro (pacote $pkg): nada a fazer"
      db_listen_check
      return 0
    done
    # 2) Banco instalado por fora (manual, XAMPP para Linux): so serve se tiver suporte
    pid="$($SUDO ss -ltnpH 'sport = :3306' 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 || true)"
    exe=""
    [ -z "$pid" ] || exe="$($SUDO readlink -f "/proc/$pid/exe" 2>/dev/null || true)"
    if [ -n "$exe" ]; then
      ver="$("$exe" --version 2>/dev/null || true)"
      db_supported "$ver" || die "banco antigo ou desconhecido em $exe ($ver); o minimo e MariaDB 10.11 ou MySQL 8.4. Atualize ou desligue e rode de novo."
      echo "Banco ja instalado ($exe): nada a fazer"
      db_listen_check
      return 0
    fi
  fi

  # 3) MariaDB deste setup (instala se faltar; config e servico so mudam se precisar)
  if [ "$PM" = apt ]; then install_missing mariadb-server mariadb-client; else install_missing mariadb-server; fi
  $SUDO mkdir -p "$cnf_dir"
  if [ "$($SUDO cat "$cnf_dir/99-dev-setup.cnf" 2>/dev/null)" != "$want" ]; then
    printf '%s\n' "$want" | $SUDO tee "$cnf_dir/99-dev-setup.cnf" >/dev/null
    changed=1
  fi
  ensure_service mariadb "$changed"
  [ "$changed" = 1 ] || echo "MariaDB ja configurado: nada a fazer"
}

# --- PostgreSQL e Redis -------------------------------------------------------
# A Hostinger compartilhada nao tem estes dois: se um falhar, so avisa e o setup continua. Vem da
# distro, que mantem as correcoes, e ja nascem escutando so em localhost.
port_in_use() { command -v ss >/dev/null 2>&1 && [ -n "$(ss -ltnH "sport = :$1" 2>/dev/null)" ]; }

# RHEL/Alma/Rocky 8 e 9: a versao padrao da distro e antiga; escolhe outra (modulo) antes de instalar
enable_el_module() {  # $1 = modulo:versao
  $SUDO dnf module enable -y "$1" || warn "nao consegui ativar o modulo $1; vai a versao padrao da distro"
}

install_postgres() {
  local pkg=postgresql el
  if [ "${SKIP_POSTGRES:-0}" = 1 ]; then echo "pulado (SKIP_POSTGRES=1)"; return 0; fi
  [ "$PM" = apt ] || pkg=postgresql-server
  if ! pkg_installed "$pkg"; then
    # Instalado por fora (repositorio do PostgreSQL, Docker, manual): nao mexe
    if port_in_use 5432 || compgen -G '/usr/lib/postgresql/*/bin/postgres' >/dev/null ||
       compgen -G '/usr/pgsql-*/bin/postgres' >/dev/null; then
      echo "Ja ha um PostgreSQL (ou outro programa na porta 5432): nada a fazer"
      db_listen_check 5432 "listen_addresses = 'localhost'"
      return 0
    fi
    if [ "$PM" = dnf ]; then
      el="$(rpm -E %rhel)"
      case "$el" in 8 | 9) enable_el_module postgresql:16 ;; esac
    fi
  fi
  install_missing "$pkg" || return 1
  # No dnf os dados sao criados a parte. scram no lugar do ident: usuario e senha por 127.0.0.1, como nos apps
  if [ "$PM" = dnf ] && ! $SUDO test -s /var/lib/pgsql/data/PG_VERSION; then
    $SUDO env PGSETUP_INITDB_OPTIONS="--auth-host=scram-sha-256" postgresql-setup --initdb || return 1
  fi
  ensure_service postgresql || return 1
  db_listen_check 5432 "listen_addresses = 'localhost'"
}

install_redis() {
  local pkg=redis-server svc=redis-server el
  if [ "${SKIP_REDIS:-0}" = 1 ]; then echo "pulado (SKIP_REDIS=1)"; return 0; fi
  if [ "$PM" = dnf ]; then
    # Fedora e RHEL 10 trocaram o Redis pelo Valkey, que e compativel
    el="$(rpm -E %rhel)"
    case "$el" in 8 | 9) pkg=redis; svc=redis ;; *) pkg=valkey; svc=valkey ;; esac
  fi
  if ! pkg_installed "$pkg"; then
    if port_in_use 6379; then
      echo "Ja ha um servidor na porta 6379: nada a fazer"
      db_listen_check 6379 "bind 127.0.0.1"
      return 0
    fi
    case "${el:-}" in 8) enable_el_module redis:6 ;; 9) enable_el_module redis:7 ;; esac
  fi
  install_missing "$pkg" || return 1
  ensure_service "$svc" || return 1
  db_listen_check 6379 "bind 127.0.0.1"
}

# --- Node via nvm (por usuario) -----------------------------------------------
# Sem 'set -e' aqui dentro: o nvm.sh retorna codigos != 0 internamente.
NODE_SCRIPT='
nvm_version="$1"; default="$2"; shift 2
cd "$HOME" || exit 1
export NVM_DIR="$HOME/.nvm"
if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_version}/install.sh" | bash || exit 1
fi
. "$NVM_DIR/nvm.sh"
for major in "$@"; do
  if [ "$(nvm version "$major")" = "N/A" ]; then
    nvm install "$major" || exit 1
  else
    echo "Node $major ja instalado ($(nvm version "$major")): mantido"
  fi
done
[ "$(nvm version default)" = "$(nvm version "$default")" ] || nvm alias default "$default" >/dev/null || exit 1
nvm use default >/dev/null || exit 1
echo "Node padrao: $(node -v)"
nvm ls --no-colors --no-alias

# pnpm standalone: nao depende do Node ativo no nvm (o 26 nem traz Corepack) e os globais
# ficam em PNPM_HOME. O instalador oficial confere a assinatura e roda "pnpm setup".
find_pnpm() {  # pnpm 11+ fica em PNPM_HOME/bin; versoes antigas, direto em PNPM_HOME
  for d in "${PNPM_HOME:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/pnpm" "$HOME/.pnpm"; do
    [ -n "$d" ] || continue
    for b in "$d/bin" "$d"; do
      if [ -x "$b/pnpm" ]; then export PATH="$b:$PATH"; return 0; fi
    done
  done
  # pnpm instalado por outro meio tambem serve, desde que fora do nvm (o do npm de uma
  # versao do Node some ao trocar de versao)
  p="$(command -v pnpm || true)"
  case "$p" in ""|"$NVM_DIR"/*) return 1 ;; esac
}
if find_pnpm; then
  echo "pnpm $(pnpm --version) ja instalado em $(command -v pnpm): nada a fazer"
else
  curl -fsSL https://get.pnpm.io/install.sh | sh - || exit 1
  find_pnpm || { echo "pnpm instalado, mas nao achei o executavel" >&2; exit 1; }
  echo "pnpm $(pnpm --version) em $(command -v pnpm)"
fi
'

install_node() {
  # shellcheck disable=SC2086  # NODE_MAJORS vira uma lista de argumentos de proposito
  as_user "$NODE_SCRIPT" "$NVM_VERSION" "$NODE_DEFAULT" $NODE_MAJORS || die "falha ao instalar Node/pnpm"
}

# --- Claude Code + skills (por usuario) ---------------------------------------
# Copia as skills do kit para ~/.claude/skills (valem em qualquer projeto) e grava o bloco
# de regras no ~/.claude/CLAUDE.md. Nunca mexe em skill do usuario nem fora do bloco.
CLAUDE_SCRIPT=$(cat <<'EOF'
set -eu
kit="$1"; claude_home="$2"; marker=.dev-setup
cd "$HOME" || exit 1

# Nao reinstala: o Claude Code se atualiza sozinho
if command -v claude >/dev/null 2>&1 || [ -x "$HOME/.local/bin/claude" ]; then
  claude_bin="$(command -v claude || echo "$HOME/.local/bin/claude")"
  echo "Claude Code $("$claude_bin" --version) ja instalado em $claude_bin: nada a fazer"
else
  # Instalador oficial: confere o SHA256 do binario e instala em ~/.local/bin
  curl -fsSL https://claude.ai/install.sh | bash || exit 1
  echo "Claude Code $("$HOME/.local/bin/claude" --version) instalado em $HOME/.local/bin/claude"
fi

skills="$claude_home/skills"
mkdir -p "$skills"
# Tira as skills que este setup instalou antes e que sairam do kit
for old in "$skills"/*/; do
  old="${old%/}"   # sem a barra, o rm apaga so o link (se for link), nunca o destino dele
  [ -f "$old/$marker" ] && [ ! -d "$kit/skills/$(basename "$old")" ] || continue
  rm -rf "$old"
  echo "Removida (saiu do kit): $(basename "$old")"
done

count=0; same=0
for src in "$kit"/skills/*/; do
  src="${src%/}"; name="$(basename "$src")"; dest="$skills/$name"
  if [ -e "$dest" ]; then
    if [ ! -f "$dest/$marker" ]; then
      echo "AVISO: ja existe uma skill sua chamada '$name'; mantive a sua" >&2
      continue
    fi
    # Compara ignorando o marcador e o __pycache__ (criado quando o Claude roda os scripts)
    if command -v diff >/dev/null 2>&1 &&
       diff -rq --exclude="$marker" --exclude=__pycache__ --exclude="*.pyc" "$src" "$dest" >/dev/null 2>&1; then
      same=$((same + 1)); continue
    fi
    rm -rf "$dest"
  fi
  cp -R "$src" "$dest"
  find "$dest" -type d -name __pycache__ -prune -exec rm -rf {} +   # cache do Python nao vai junto
  echo "Instalada pelo dev-setup e substituida quando o kit mudar. Para editar, copie com outro nome." > "$dest/$marker"
  count=$((count + 1))
done
echo "Skills em $skills: $count instaladas ou atualizadas, $same ja estavam em dia"

# Bloco entre os marcadores: troca no lugar se ja existir; senao, vai para o fim do arquivo.
# Monta o resultado num temporario e so grava se mudou.
md="$claude_home/CLAUDE.md"; block="$kit/CLAUDE.md"; tmp="$(mktemp)"
if [ -f "$md" ] && grep -q '<!-- dev-setup:inicio' "$md"; then
  awk -v block="$block" '
    /<!-- dev-setup:inicio/ { while ((getline line < block) > 0) print line; skip = 1; next }
    skip { if (/<!-- dev-setup:fim -->/) skip = 0; next }
    { print }
  ' "$md" > "$tmp"
elif [ -s "$md" ]; then
  { cat "$md"; [ -z "$(tail -c1 "$md")" ] || printf '\n'; printf '\n'; cat "$block"; } > "$tmp"
else
  cat "$block" > "$tmp"
fi
if [ -f "$md" ] && cmp -s "$tmp" "$md"; then
  echo "Regras do dev-setup ja em dia em $md: nada a fazer"
else
  cat "$tmp" > "$md"   # cat em vez de mv: se o CLAUDE.md for link simbolico, continua sendo
  echo "Regras do dev-setup gravadas em $md"
fi
rm -f "$tmp"
EOF
)

python_check() {
  local v
  v="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if printf '%s\n' 3.10 "$v" | sort -V -C; then
    echo "Python $v ja instalado: nada a fazer"
  else
    warn "Python $v e antigo: algumas ferramentas das skills pedem 3.10 ou mais novo"
  fi
}

install_claude() {
  [ -d "$SCRIPT_DIR/claude/skills" ] || die "nao achei $SCRIPT_DIR/claude/skills (baixe a pasta dev-setup inteira)"
  as_user "$CLAUDE_SCRIPT" "$SCRIPT_DIR/claude" "${CLAUDE_HOME:-$TARGET_HOME/.claude}" ||
    die "falha ao instalar Claude Code/skills"
}

# --- GitHub CLI, MCP da Hostinger e logins -------------------------------------
# MCP oficial (@hostinger/mcp) registrado so com a parte de hospedagem: sem compras, dominios nem DNS.
# Versao fixa (conferida: mantenedor devs_hostinger, sem script de instalacao); sobe quando o kit sobe.
HOSTINGER_MCP_VERSION="6.11.0"

install_gh() {
  if command -v gh >/dev/null 2>&1; then echo "GitHub CLI ja instalado: nada a fazer"; return 0; fi
  install_missing gh || warn "o $PM nao instalou o GitHub CLI; veja https://github.com/cli/cli#installation"
}

# Ambiente do usuario num shell sem .bashrc: Node padrao do nvm, globais do pnpm e o claude
USER_ENV='
export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then . "$NVM_DIR/nvm.sh" >/dev/null; nvm use default >/dev/null; fi
export PNPM_HOME="${PNPM_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/pnpm}"
export PATH="$PNPM_HOME/bin:$PNPM_HOME:$HOME/.local/bin:$PATH"
cd "$HOME" || exit 1
'

HOSTINGER_SCRIPT="$USER_ENV"'
version="$1"
command -v pnpm >/dev/null 2>&1 || { echo "pnpm ausente" >&2; exit 1; }
command -v claude >/dev/null 2>&1 || { echo "Claude Code ausente" >&2; exit 1; }
# pnpm 12 guarda cada global numa pasta com hash: a versao vem do "pnpm list" (formatos novo e antigo)
installed="$(pnpm list -g --depth 0 2>/dev/null | grep -oE "@hostinger/mcp[@ ][0-9]+\.[0-9]+\.[0-9]+" | grep -oE "[0-9]+\.[0-9]+\.[0-9]+$" || true)"
if [ "$installed" = "$version" ]; then
  echo "@hostinger/mcp $installed ja instalado: nada a fazer"
else
  [ -z "$installed" ] || echo "Atualizando @hostinger/mcp $installed -> $version"
  pnpm add -g "@hostinger/mcp@$version" || exit 1
fi
if claude mcp get hostinger-hosting >/dev/null 2>&1; then
  echo "MCP hostinger-hosting ja registrado no Claude Code"
else
  bin="$(command -v hostinger-hosting-mcp)" || { echo "hostinger-hosting-mcp nao ficou no PATH" >&2; exit 1; }
  claude mcp add --scope user hostinger-hosting "$bin" || exit 1
  echo "MCP hostinger-hosting registrado para todos os projetos (confira com: claude mcp list)"
fi
'

install_hostinger_mcp() {
  as_user "$HOSTINGER_SCRIPT" "$HOSTINGER_MCP_VERSION" ||
    warn "MCP da Hostinger nao instalado; tente depois: pnpm add -g @hostinger/mcp@$HOSTINGER_MCP_VERSION"
}

# Cada login so pergunta se ainda falta. Tudo pelo navegador: nenhuma senha passa pelo setup.
LOGIN_SCRIPT="$USER_ENV"'
ask() { printf "%s [S/n] " "$1"; read -r a; case "$a" in "" | [sSyY]*) return 0 ;; *) return 1 ;; esac; }
if command -v claude >/dev/null 2>&1; then
  if claude auth status --json 2>/dev/null | grep -q "\"loggedIn\": *true"; then echo "Claude: conta conectada"
  elif ask "Entrar na sua conta do Claude agora (abre o navegador)?"; then claude auth login || true; fi
fi
if command -v gh >/dev/null 2>&1; then
  if gh auth status >/dev/null 2>&1; then echo "GitHub: conta conectada"
  elif ask "Entrar no GitHub agora (mostra um codigo e abre o navegador)?"; then
    echo "  Na tela de autorizacao, clique em Grant ao lado da organizacao dos projetos."
    gh auth login --web --git-protocol https --hostname github.com && gh auth setup-git || true
  fi
fi
if command -v hostinger-api-mcp >/dev/null 2>&1; then
  # conectado = arquivo com refresh_token (depois do --logout sobra so o client_id)
  if grep -q refresh_token "$HOME/.config/hostinger-mcp/credentials.json" 2>/dev/null; then echo "Hostinger: conta conectada"
  elif ask "Entrar na Hostinger agora (abre o navegador)?"; then hostinger-api-mcp --login || true; fi
  echo "  Uma vez so, no hPanel (Sites, Gerenciar, Avancado, Git): conecte a organizacao do GitHub dos projetos e marque All repositories."
fi
'

connect_accounts() {
  if [ "${SKIP_LOGINS:-0}" = 1 ]; then echo "pulado (SKIP_LOGINS=1)"; return 0; fi
  if [ ! -t 0 ]; then echo "sem terminal interativo: pulado (rode o setup num terminal para entrar nas contas)"; return 0; fi
  as_user "$LOGIN_SCRIPT" || warn "algum login nao terminou; rode o setup de novo para tentar"
}

# --- T3 Code (janela para o Claude Code) ---------------------------------------
# App oficial (github.com/pingdotgg/t3code, MIT); usa o login, as skills e o CLAUDE.md do Claude Code.
# Ubuntu/Debian: pacote .deb. Fedora/RHEL: AppImage em ~/.local/bin/t3code, do usuario, para o
# app conseguir se atualizar sozinho. O SHA-512 vem do latest-linux*.yml da mesma versao (o
# arquivo que o atualizador do app usa). Peca opcional: qualquer falha so avisa.
T3_RELEASES="https://github.com/pingdotgg/t3code/releases"

sha512_b64() {
  python3 -I -c 'import base64, hashlib, sys
h = hashlib.sha512()
with open(sys.argv[1], "rb") as f:
    for b in iter(lambda: f.read(1 << 20), b""):
        h.update(b)
print(base64.b64encode(h.digest()).decode())' "$1"
}

# Telemetria do T3 Code desligada. O app le a variavel pelo shell do usuario ("-ilc"), por isso
# vai no ~/.bashrc/.zshrc; so grava se ainda nao existe, para respeitar quem mudou para true.
t3code_telemetry_off() {
  local rc
  case "$TARGET_SHELL" in
    */zsh) rc="$TARGET_HOME/.zshrc" ;;
    */bash | "") rc="$TARGET_HOME/.bashrc" ;;
    *) warn "shell $TARGET_SHELL: para desligar as estatisticas do T3 Code, defina T3CODE_TELEMETRY_ENABLED=false no perfil dele"; return 0 ;;
  esac
  if as_user 'grep -qs "T3CODE_TELEMETRY_ENABLED" "$1"' "$rc"; then
    echo "T3CODE_TELEMETRY_ENABLED ja definida em $rc: mantida como esta"
  else
    as_user 'printf "\n# dev-setup: estatisticas de uso do T3 Code desligadas (troque para true para ligar)\nexport T3CODE_TELEMETRY_ENABLED=false\n" >> "$1"' "$rc"
    echo "estatisticas de uso do T3 Code desligadas (T3CODE_TELEMETRY_ENABLED=false em $rc)"
  fi
}

install_t3code() {
  if [ "${SKIP_T3CODE:-0}" = 1 ]; then echo "pulado (SKIP_T3CODE=1)"; return 0; fi
  install_t3code_app
  if command -v t3code >/dev/null 2>&1 || [ -x "$TARGET_HOME/.local/bin/t3code" ]; then
    t3code_telemetry_off
  fi
}

install_t3code_app() {
  local arch suffix yml manifest ver file sha tmp
  case "$(uname -m)" in
    x86_64) arch=x64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) warn "o T3 Code nao tem versao para $(uname -m): pulado"; return 0 ;;
  esac
  if [ "$PM" = apt ]; then
    if pkg_installed t3code; then echo "T3 Code ja instalado: nada a fazer (ele se atualiza sozinho)"; return 0; fi
    if [ "$arch" = x64 ]; then suffix="-amd64.deb"; else suffix="-arm64.deb"; fi
  else
    if [ -x "$TARGET_HOME/.local/bin/t3code" ]; then echo "T3 Code ja instalado: nada a fazer (ele se atualiza sozinho)"; return 0; fi
    if [ "$arch" = x64 ]; then suffix="-x86_64.AppImage"; else suffix="-arm64.AppImage"; fi
    install_missing fuse-libs || { warn "faltou a fuse-libs (o AppImage precisa dela): T3 Code pulado"; return 0; }
  fi
  if [ "$arch" = x64 ]; then yml="latest-linux.yml"; else yml="latest-linux-arm64.yml"; fi
  manifest="$(curl -fsSL "$T3_RELEASES/latest/download/$yml")" || { warn "nao consegui baixar o $yml do T3 Code: pulado"; return 0; }
  ver="$(printf '%s\n' "$manifest" | awk '$1 == "version:" {print $2; exit}')"
  file="$(printf '%s\n' "$manifest" | awk -v s="$suffix" '$1 == "-" && $2 == "url:" && substr($3, length($3) - length(s) + 1) == s {print $3; exit}')"
  sha="$(printf '%s\n' "$manifest" | awk -v f="$file" '$2 == "url:" {cur = $3} $1 == "sha512:" && cur == f {print $2; exit}')"
  if [ -z "$ver" ] || [ -z "$file" ] || [ -z "$sha" ]; then warn "nao entendi o $yml do T3 Code: pulado"; return 0; fi

  tmp="$(mktemp -d)"; chmod 755 "$tmp"   # o apt e o usuario alvo precisam ler o arquivo
  if ! curl -fsSL -o "$tmp/$file" "$T3_RELEASES/download/v$ver/$file"; then
    rm -rf "$tmp"; warn "falha ao baixar $file: T3 Code pulado"; return 0
  fi
  if [ "$(sha512_b64 "$tmp/$file")" != "$sha" ]; then
    rm -rf "$tmp"; warn "SHA-512 do $file NAO confere (arquivo corrompido ou adulterado): T3 Code nao instalado"; return 0
  fi
  chmod 644 "$tmp/$file"
  if [ "$PM" = apt ]; then
    apt_get update && apt_get install -y "$tmp/$file" || warn "o apt nao instalou o T3 Code $ver"
  else
    as_user 'set -e
      install -D -m 755 "$1" "$HOME/.local/bin/t3code"
      mkdir -p "$HOME/.local/share/applications"
      printf "%s\n" "[Desktop Entry]" "Type=Application" "Name=T3 Code" \
        "Comment=Conversas com o Claude Code" "Exec=$HOME/.local/bin/t3code %U" \
        "Terminal=false" "Categories=Development;" > "$HOME/.local/share/applications/t3code.desktop"' \
      "$tmp/$file" || warn "nao consegui copiar o T3 Code para ~/.local/bin"
  fi
  rm -rf "$tmp"
  if command -v t3code >/dev/null 2>&1 || [ -x "$TARGET_HOME/.local/bin/t3code" ]; then
    echo "T3 Code $ver instalado"
  fi
}

# --- Docker (opcional: so com WITH_DOCKER=1) -----------------------------------
# Docker Engine + Compose do repositorio oficial. Os bancos continuam instalados no sistema.
# Nunca remove pacote que ja existia: se houver conflito, avisa e o setup continua.
DOCKER_URL="https://download.docker.com/linux"
DOCKER_PKGS=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)

# O podman-docker cria um comando "docker" que na verdade chama o Podman
docker_is_podman() { grep -qi podman <<<"$(docker --version 2>&1)"; }

# Baixa a chave de assinatura e so aceita se a digital for a publicada em docs.docker.com
docker_key() {  # $1 = url, $2 = arquivo, $3 = digital
  local got
  curl -fsSLo "$2" "$1" || return 1
  got="$(gpg --show-keys --with-colons "$2" 2>/dev/null | awk -F: '$1 == "pub" {p = 1} $1 == "fpr" && p {print $10; p = 0}')"
  [ "$got" = "$3" ] || { warn "a chave de $1 nao e a oficial do Docker: nada foi instalado"; return 1; }
}

docker_repo_apt() {  # $1 = pasta temporaria
  local distro codename arch
  # Repositorio ja configurado (outra execucao ou a mao): um segundo, com outra chave, quebra o apt
  if grep -rqsE '^[^#]*download\.docker\.com' /etc/apt/sources.list /etc/apt/sources.list.d; then return 0; fi
  if [ "$DISTRO_ID" = ubuntu ] || [[ "$DISTRO_LIKE" == *" ubuntu "* ]]; then
    distro=ubuntu; codename="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
  else
    distro=debian; codename="${VERSION_CODENAME:-}"
  fi
  arch="$(dpkg --print-architecture)"
  curl -fsIo /dev/null "$DOCKER_URL/$distro/dists/$codename/Release" ||
    { warn "o repositorio do Docker nao respondeu para $distro '$codename'"; return 1; }
  docker_key "$DOCKER_URL/$distro/gpg" "$1/docker.asc" 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 || return 1
  $SUDO install -D -m 0644 "$1/docker.asc" /etc/apt/keyrings/docker.asc || return 1
  printf '%s\n' "Types: deb" "URIs: $DOCKER_URL/$distro" "Suites: $codename" "Components: stable" \
    "Architectures: $arch" "Signed-By: /etc/apt/keyrings/docker.asc" |
    $SUDO tee /etc/apt/sources.list.d/docker.sources >/dev/null
}

docker_repo_dnf() {  # $1 = pasta temporaria
  local distro ver
  if grep -rqsE '^[^#]*download\.docker\.com' /etc/yum.repos.d; then return 0; fi
  # AlmaLinux e Rocky usam o do CentOS (mesma base do RHEL)
  case "$DISTRO_ID" in
    fedora) distro=fedora; ver="${VERSION_ID:-}" ;;
    rhel) distro=rhel; ver="$(rpm -E %rhel)" ;;
    *) distro=centos; ver="$(rpm -E %rhel)" ;;
  esac
  curl -fsIo /dev/null "$DOCKER_URL/$distro/$ver/$(uname -m)/stable/repodata/repomd.xml" ||
    { warn "o repositorio do Docker nao respondeu para $distro $ver ($(uname -m))"; return 1; }
  docker_key "$DOCKER_URL/$distro/gpg" "$1/docker.asc" 060A61C51B558A7F742B77AAC52FEB6B621E9F35 || return 1
  $SUDO rpm --import "$1/docker.asc" || return 1
  curl -fsSLo "$1/docker-ce.repo" "$DOCKER_URL/$distro/docker-ce.repo" || return 1
  $SUDO install -m 0644 "$1/docker-ce.repo" /etc/yum.repos.d/docker-ce.repo
}

install_docker_pkgs() {
  local tmp p ok=0
  if [ "$PM" = apt ]; then
    install_missing gnupg || return 1
  else
    install_missing gnupg2 || return 1
    # O dnf trocaria estes dois pelo containerd.io sem perguntar; no apt, quem impede e o --no-remove
    for p in runc containerd; do
      if rpm -q "$p" >/dev/null 2>&1; then
        warn "o pacote $p (usado pelo Podman) conflita com o Docker. Se nao precisar dele: sudo dnf remove $p"
        return 1
      fi
    done
  fi
  tmp="$(mktemp -d)" || return 1
  "docker_repo_${PM}" "$tmp" || ok=1
  rm -rf "$tmp"
  [ "$ok" = 0 ] || return 1
  if [ "$PM" = apt ]; then
    apt_get update || return 1
    apt_get install -y --no-remove "${DOCKER_PKGS[@]}" ||
      { warn "se o apt falou em remover pacotes (containerd, runc), eles conflitam com o Docker; remova-os e rode de novo"; return 1; }
  else
    $SUDO dnf install -y "${DOCKER_PKGS[@]}" || return 1
  fi
}

# Usar sem sudo exige o grupo docker, que na pratica da poder de root: so entra se a pessoa aceitar
docker_group() {
  local a=""
  [ "$TARGET_USER" != root ] || return 0
  case " $(id -nG "$TARGET_USER") " in *" docker "*) return 0 ;; esac
  if [ -t 0 ] && [ "${SKIP_LOGINS:-0}" != 1 ]; then
    echo "Usar o docker sem sudo e mais pratico, mas da ao usuario $TARGET_USER (e a todo programa dele) poder de administrador."
    printf 'Liberar o docker sem sudo para %s? [s/N] ' "$TARGET_USER"
    read -r a || true
  fi
  case "$a" in
    [sSyY]*) $SUDO usermod -aG docker "$TARGET_USER" || return 1
             echo "Liberado: saia da sessao e entre de novo para valer" ;;
    *) echo "O docker fica com sudo. Para liberar depois: sudo usermod -aG docker $TARGET_USER" ;;
  esac
}

install_docker() {
  if [ "${WITH_DOCKER:-0}" != 1 ]; then echo "nao pedido: pulado (para instalar: WITH_DOCKER=1 bash setup-linux.sh)"; return 0; fi
  if command -v docker >/dev/null 2>&1; then
    if docker_is_podman; then
      warn "o comando docker desta maquina e o Podman (pacote podman-docker): mantido, Docker nao instalado"
      return 0
    fi
    echo "Docker ja instalado em $(command -v docker): nada a fazer"
    pkg_installed docker-ce || return 0   # veio por outro caminho: nao mexe em servico nem em grupo
    ensure_service docker || return 1
  else
    install_docker_pkgs || return 1
    ensure_service docker || return 1
    $SUDO docker compose version || return 1
    if $SUDO docker run --rm hello-world >/dev/null; then
      echo "Teste do Docker (hello-world): OK"
      $SUDO docker image rm hello-world >/dev/null || true
    else
      warn "o Docker foi instalado, mas o teste falhou; tente: sudo docker run --rm hello-world"
    fi
  fi
  docker_group
}

# --- main ---------------------------------------------------------------------
disk_free_mb() { df -Pm / "$TARGET_HOME" | awk 'NR > 1 && !seen[$1]++ {s += $4} END {print s}'; }
FREE_BEFORE="$(disk_free_mb)"

log "Distro: ${PRETTY_NAME:-?} | gerenciador: $PM | Node vai para o usuario: $TARGET_USER"

log "Ferramentas basicas (curl, git, unzip, python3...)"
if [ "$PM" = apt ]; then
  install_missing ca-certificates curl gnupg unzip git python3
else
  install_missing curl unzip git ca-certificates python3
fi

log "PHP ${PHP_BRANCH}"
ensure_php
check_php
php_hardening
php_check_modules

log "Composer"
install_composer

log "Banco de dados (MariaDB)"
install_mariadb

log "PostgreSQL"
install_postgres || warn "o PostgreSQL nao ficou pronto; veja as mensagens acima"
[ "${SKIP_POSTGRES:-0}" = 1 ] || php_pgsql

log "Redis (ou Valkey, compativel)"
install_redis || warn "o Redis nao ficou pronto; veja as mensagens acima"

log "Node.js ${NODE_MAJORS} (padrao ${NODE_DEFAULT}) via nvm ${NVM_VERSION} + pnpm"
install_node

log "Claude Code + skills (para o usuario $TARGET_USER)"
python_check
install_claude

log "GitHub CLI e MCP da Hostinger (so hospedagem)"
install_gh
install_hostinger_mcp

log "T3 Code (janela para conversar com o Claude Code)"
install_t3code

log "Docker (opcional)"
install_docker || warn "o Docker nao ficou pronto; veja as mensagens acima"

log "Contas: Claude, GitHub e Hostinger"
connect_accounts

PG_HELP="sudo -u postgres psql   (entra pelo usuario do sistema, sem senha; localhost:5432)"
[ "${SKIP_POSTGRES:-0}" != 1 ] || PG_HELP="pulado"
if [ "${SKIP_REDIS:-0}" = 1 ]; then REDIS_HELP="pulado"
elif command -v redis-cli >/dev/null 2>&1; then REDIS_HELP="redis-cli ping   (localhost:6379)"
else REDIS_HELP="valkey-cli ping   (localhost:6379)"; fi

log "Pronto"
cat <<EOF
  PHP:      $(php -r 'echo PHP_VERSION;')   (servidor local: php -S localhost:8000)
  MariaDB:  sudo mariadb   (root entra pelo usuario do sistema, sem senha)
  Postgres: $PG_HELP
  Redis:    $REDIS_HELP
  Node:     abra um terminal novo (ou: source ~/.bashrc) e use: nvm use 22|24|26
  pnpm:     pnpm install | pnpm add <pacote> | pnpm add -g <pacote>   (no lugar do npm)
            Hostinger usa pnpm quando o projeto tem pnpm-lock.yaml; fixe a versao no
            package.json com "packageManager": "pnpm@<versao>" (veja: pnpm --version)

  Banco e usuario no estilo da Hostinger (hPanel cria os dois):
    sudo mariadb -e "CREATE DATABASE app; CREATE USER 'app'@'localhost' IDENTIFIED BY 'troque-isto'; GRANT ALL ON app.* TO 'app'@'localhost';"

  Claude:   abra um terminal novo na pasta de qualquer projeto e digite: claude
            as skills (~/.claude/skills) e as regras (~/.claude/CLAUDE.md) ja vem carregadas
  Projeto:  peca ao Claude "quero fazer um site para ..."; ele pergunta, cria o projeto,
            o repositorio privado no GitHub e o site de demonstracao na Hostinger
EOF
if command -v t3code >/dev/null 2>&1 || [ -x "$TARGET_HOME/.local/bin/t3code" ]; then
  cat <<EOF
  T3 Code:  procure "T3 Code" no menu de aplicativos (ou rode: t3code). Antes, faca login
            no Claude num terminal: claude auth login
EOF
fi
if [ "${WITH_DOCKER:-0}" = 1 ] && command -v docker >/dev/null 2>&1; then
  cat <<EOF
  Docker:   docker compose up -d   (na pasta de um projeto com compose.yaml; com sudo se nao liberou o grupo)
            as portas 3306, 5432 e 6379 ja sao dos bancos do sistema: use outra, so local,
            no compose.yaml. Ex.: "127.0.0.1:5433:5432"
EOF
fi
FREE_AFTER="$(disk_free_mb)"
awk -v a="$FREE_BEFORE" -v b="$FREE_AFTER" 'BEGIN {u = a - b; if (u < 0) u = 0
  printf "  Disco:    o setup ocupou cerca de %.1f GB agora; restam %.1f GB livres\n", u / 1024, b / 1024}'
