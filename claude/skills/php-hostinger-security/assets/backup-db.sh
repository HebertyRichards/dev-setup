#!/usr/bin/env bash
# Backup do banco do .env em ~/backups (fora da pasta pública), compactado. Guarda os 10 mais novos.
# Uso no servidor:  bash tools/backup-db.sh   (ou, de fora, na pasta do site:  ssh ... "cd site && bash -s" < tools/backup-db.sh)
# A senha vai num arquivo temporário só do dono (apagado no fim), nunca na linha de comando nem na tela.
# Hospedagem compartilhada ignora MYSQL_PWD e bloqueia exec/passthru no PHP; por isso o arquivo temporário.
set -euo pipefail
[ -f .env ] || cd "$(dirname "$0")/.."
PREFIX=site   # TODO: nome curto do projeto (vira o começo do nome do arquivo)

mkdir -p ~/backups
chmod 700 ~/backups
umask 077
cnf=$(mktemp ~/backups/.cliente.XXXXXX)
trap 'rm -f "$cnf"' EXIT

db=$(php -r '
$c = parse_ini_file($argv[1], false, INI_SCANNER_RAW);
if ($c === false || ($c["DB_NAME"] ?? "") === "") { fwrite(STDERR, "Sem .env ou sem DB_NAME\n"); exit(1); }
$q = fn($v) => "\"" . addcslashes((string) $v, "\\\"") . "\"";
file_put_contents($argv[2], "[client]\nuser=" . $q($c["DB_USER"] ?? "") . "\npassword=" . $q($c["DB_PASS"] ?? "")
    . "\nhost=" . $q($c["DB_HOST"] ?? "localhost") . "\nport=" . (int) ($c["DB_PORT"] ?? 3306) . "\n");
echo $c["DB_NAME"];
' .env "$cnf")

out=~/backups/$PREFIX-$(date +%Y%m%d-%H%M%S).sql.gz
if ! mysqldump --defaults-extra-file="$cnf" --single-transaction --no-tablespaces "$db" | gzip > "$out"; then
    rm -f "$out"
    echo "Backup FALHOU: nada foi alterado no banco." >&2
    exit 1
fi
ls -1t ~/backups/"$PREFIX"-*.sql.gz | tail -n +11 | xargs -r rm --
echo "Backup salvo: $out ($(du -h "$out" | cut -f1))"
