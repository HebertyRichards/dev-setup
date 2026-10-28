#!/usr/bin/env bash
# Ambiente de desenvolvimento (espelho da Hostinger):
#   - PHP sem CVE-2026-109618/109619 (minimos: 8.2.35, 8.3.36, 8.4.27, 8.5.12) + Composer
#   - Node.js 22, 24 e 26 via nvm (padrao 24, a maior versao que a Hostinger lista para apps Node)
#   - pnpm standalone no lugar do npm (vale para todas as versoes do Node)
#   - MariaDB (compativel com o MySQL da Hostinger), so escutando em 127.0.0.1
#   - Python (para os scripts das skills) e Claude Code
#   - Skills e regras do Claude em ~/.claude: valem em qualquer projeto em que voce rodar "claude"
#
# Distros: Ubuntu 22.04/24.04, Debian 11/12/13 (apt) e Fedora, RHEL/AlmaLinux/Rocky 8-10 (dnf).
#
# Uso:
#   bash setup-linux.sh                 # usuario normal: pede sudo/doas so quando precisa
#   sudo bash setup-linux.sh            # tambem funciona: o nvm vai para quem chamou o sudo
#   PHP_BRANCH=8.5 bash setup-linux.sh  # outro ramo do PHP (8.2, 8.3, 8.4 ou 8.5)
#   NODE_DEFAULT=26 bash setup-linux.sh # outra versao padrao do Node
#   CLAUDE_HOME=/outra/pasta bash setup-linux.sh  # onde vao as skills (padrao: ~/.claude)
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

# Dono do nvm/Node: quem chamou o sudo/doas, ou o usuario atual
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

start_service() {
  if [ -d /run/systemd/system ]; then
    $SUDO systemctl enable "$1"
    $SUDO systemctl restart "$1"
  elif command -v service >/dev/null 2>&1; then
    $SUDO service "$1" restart || warn "nao consegui iniciar o servico $1"
  else
    warn "sem systemd: inicie o $1 manualmente"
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
  apt_get install -y ca-certificates curl gnupg unzip git python3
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
  $SUDO dnf install -y curl unzip git ca-certificates python3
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

check_php() {
  local v branch patch min
  v="$(php -r 'echo PHP_VERSION;')"
  branch="${v%.*}"
  patch="${v##*.}"; patch="${patch%%[!0-9]*}"
  min="$(php_min_patch "$branch")"
  if [ -n "$min" ]; then
    [ "$patch" -ge "$min" ] || die "PHP $v continua vulneravel (CVE-2026-109618/109619): precisa de ${branch}.${min} ou mais nova"
  elif printf '%s\n' "$branch" 8.5 | sort -V -C; then
    die "PHP $v e de um ramo sem correcao oficial: use 8.2 ou mais novo"
  fi
  echo "PHP $v OK (corrigido)"
}

# Mitigacao que o PHP recomendou em 23/10/2026 para a CVE-2026-115560 (ainda sem release)
php_hardening() {
  local scan base d dirs
  scan="$(php -r 'echo PHP_CONFIG_FILE_SCAN_DIR;')"
  [ -n "$scan" ] || { warn "PHP sem pasta conf.d; adicione 'session.upload_progress.enabled = 0' ao php.ini"; return 0; }
  base="${scan%/cli/conf.d}"
  if [ "$base" != "$scan" ]; then dirs=("$base"/*/conf.d); else dirs=("$scan"); fi  # Debian: cli, fpm, apache2...
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    printf '%s\n' "; dev-setup: mitigacao recomendada pelo PHP (CVE-2026-115560)" "session.upload_progress.enabled = 0" |
      $SUDO tee "$d/99-dev-setup.ini" >/dev/null
  done
}

install_composer() {
  local tmp expected; tmp="$(mktemp -d)"
  curl -fsSLo "$tmp/composer.phar" https://getcomposer.org/download/latest-stable/composer.phar
  expected="$(curl -fsSL https://getcomposer.org/download/latest-stable/composer.phar.sha256)"
  echo "${expected%% *}  $tmp/composer.phar" | sha256sum -c --quiet - || die "SHA256 do Composer nao confere"
  $SUDO install -m 0755 "$tmp/composer.phar" /usr/local/bin/composer
  rm -rf "$tmp"
  composer --version
}

# --- MariaDB ------------------------------------------------------------------
install_mariadb() {
  local cnf_dir
  if [ "$PM" = apt ]; then
    apt_get install -y mariadb-server mariadb-client
    cnf_dir=/etc/mysql/mariadb.conf.d
  else
    $SUDO dnf install -y mariadb-server
    cnf_dir=/etc/my.cnf.d
  fi
  $SUDO mkdir -p "$cnf_dir"
  printf '%s\n' "[mysqld]" "# dev-setup: so conexoes locais (mude se precisar de acesso remoto)" "bind-address = 127.0.0.1" |
    $SUDO tee "$cnf_dir/99-dev-setup.cnf" >/dev/null
  start_service mariadb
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
for major in "$@"; do nvm install "$major" || exit 1; done
nvm alias default "$default" >/dev/null || exit 1
nvm use default >/dev/null || exit 1
echo "Node padrao: $(node -v)"
nvm ls --no-colors --no-alias

# pnpm standalone no lugar do npm: nao depende da versao ativa do nvm (o Node 26 nem traz
# Corepack) e os globais dele ficam em PNPM_HOME, valendo para todas as versoes do Node.
# O instalador oficial confere a assinatura e roda "pnpm setup" (PNPM_HOME no .bashrc/.zshrc).
find_pnpm() {  # pnpm 11+ fica em PNPM_HOME/bin; versoes antigas, direto em PNPM_HOME
  for d in "${PNPM_HOME:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/pnpm" "$HOME/.pnpm"; do
    [ -n "$d" ] || continue
    for b in "$d/bin" "$d"; do
      if [ -x "$b/pnpm" ]; then export PATH="$b:$PATH"; return 0; fi
    done
  done
  return 1
}
if ! find_pnpm; then
  curl -fsSL https://get.pnpm.io/install.sh | sh - || exit 1
  find_pnpm || { echo "pnpm instalado, mas nao achei o executavel" >&2; exit 1; }
fi
echo "pnpm $(pnpm --version) em $(command -v pnpm)"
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

if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  # Instalador oficial: confere o SHA256 do binario e instala em ~/.local/bin
  curl -fsSL https://claude.ai/install.sh | bash || exit 1
fi
claude_bin="$(command -v claude || echo "$HOME/.local/bin/claude")"
echo "Claude Code $("$claude_bin" --version) em $claude_bin"

skills="$claude_home/skills"
mkdir -p "$skills"
# Tira as skills que este setup instalou antes e que sairam do kit
for old in "$skills"/*/; do
  old="${old%/}"   # sem a barra, o rm apaga so o link (se for link), nunca o destino dele
  [ -f "$old/$marker" ] && [ ! -d "$kit/skills/$(basename "$old")" ] || continue
  rm -rf "$old"
  echo "Removida (saiu do kit): $(basename "$old")"
done

count=0
for src in "$kit"/skills/*/; do
  src="${src%/}"; name="$(basename "$src")"; dest="$skills/$name"
  if [ -e "$dest" ]; then
    if [ ! -f "$dest/$marker" ]; then
      echo "AVISO: ja existe uma skill sua chamada '$name'; mantive a sua" >&2
      continue
    fi
    rm -rf "$dest"
  fi
  cp -R "$src" "$dest"
  echo "Instalada pelo dev-setup e substituida a cada execucao. Para editar, copie com outro nome." > "$dest/$marker"
  count=$((count + 1))
done
echo "$count skills instaladas em $skills"

# Bloco entre os marcadores: troca no lugar se ja existir; senao, vai para o fim do arquivo
md="$claude_home/CLAUDE.md"; block="$kit/CLAUDE.md"
if [ -f "$md" ] && grep -q '<!-- dev-setup:inicio' "$md"; then
  tmp="$(mktemp)"
  awk -v block="$block" '
    /<!-- dev-setup:inicio/ { while ((getline line < block) > 0) print line; skip = 1; next }
    skip { if (/<!-- dev-setup:fim -->/) skip = 0; next }
    { print }
  ' "$md" > "$tmp"
  cat "$tmp" > "$md"   # cat em vez de mv: se o CLAUDE.md for link simbolico, continua sendo
  rm -f "$tmp"
elif [ -s "$md" ]; then
  [ -z "$(tail -c1 "$md")" ] || printf '\n' >> "$md"
  printf '\n' >> "$md"
  cat "$block" >> "$md"
else
  cat "$block" > "$md"
fi
echo "Regras do dev-setup gravadas em $md"
EOF
)

install_claude() {
  [ -d "$SCRIPT_DIR/claude/skills" ] || die "nao achei $SCRIPT_DIR/claude/skills (baixe a pasta dev-setup inteira)"
  as_user "$CLAUDE_SCRIPT" "$SCRIPT_DIR/claude" "${CLAUDE_HOME:-$TARGET_HOME/.claude}" ||
    die "falha ao instalar Claude Code/skills"
}

# --- main ---------------------------------------------------------------------
log "Distro: ${PRETTY_NAME:-?} | gerenciador: $PM | Node vai para o usuario: $TARGET_USER"

log "PHP ${PHP_BRANCH}"
"install_php_${PM}"
check_php
php_hardening

log "Composer"
install_composer

log "MariaDB"
install_mariadb

log "Node.js ${NODE_MAJORS} (padrao ${NODE_DEFAULT}) via nvm ${NVM_VERSION} + pnpm"
install_node

log "Claude Code + skills (para o usuario $TARGET_USER)"
python3 --version
install_claude

log "Pronto"
cat <<EOF
  PHP:      $(php -r 'echo PHP_VERSION;')   (servidor local: php -S localhost:8000)
  MariaDB:  sudo mariadb   (root entra pelo usuario do sistema, sem senha)
  Node:     abra um terminal novo (ou: source ~/.bashrc) e use: nvm use 22|24|26
  pnpm:     pnpm install | pnpm add <pacote> | pnpm add -g <pacote>   (no lugar do npm)
            Hostinger usa pnpm quando o projeto tem pnpm-lock.yaml; fixe a versao no
            package.json com "packageManager": "pnpm@<versao>" (veja: pnpm --version)

  Banco e usuario no estilo da Hostinger (hPanel cria os dois):
    sudo mariadb -e "CREATE DATABASE app; CREATE USER 'app'@'localhost' IDENTIFIED BY 'troque-isto'; GRANT ALL ON app.* TO 'app'@'localhost';"

  Claude:   abra um terminal novo na pasta de qualquer projeto e digite: claude
            as skills (~/.claude/skills) e as regras (~/.claude/CLAUDE.md) ja vem carregadas
EOF
