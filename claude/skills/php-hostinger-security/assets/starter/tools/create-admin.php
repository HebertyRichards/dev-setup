<?php
declare(strict_types=1);

/*
 * Cria o primeiro usuário do painel: php tools/create-admin.php
 * Pergunta o e-mail e a senha aqui no terminal. A senha nunca vai para o Git, para um seed nem para o chat.
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require dirname(__DIR__) . '/app/bootstrap.php';

use App\Repositories\UserRepository;
use App\Schemas\PasswordPolicy;

function ask(string $label, bool $hidden = false): string
{
    echo $label;
    $silent = $hidden && DIRECTORY_SEPARATOR === '/' && stream_isatty(STDIN);
    if ($silent) {
        shell_exec('stty -echo');
    }
    $value = trim((string) fgets(STDIN));
    if ($silent) {
        shell_exec('stty echo');
        echo PHP_EOL;
    }
    return $value;
}

$users = new UserRepository();
$email = strtolower(ask('E-mail do admin: '));
if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    fwrite(STDERR, "E-mail inválido.\n");
    exit(1);
}
if ($users->emailExists($email)) {
    fwrite(STDERR, "Esse e-mail já tem conta.\n");
    exit(1);
}
$password = ask('Senha: ', true);
$missing = PasswordPolicy::errors($password);
if ($missing) {
    fwrite(STDERR, 'A senha precisa ' . implode(', ', $missing) . ".\n");
    exit(1);
}
if (ask('Repita a senha: ', true) !== $password) {
    fwrite(STDERR, "As senhas não conferem.\n");
    exit(1);
}
$users->create($email, password_hash($password, PASSWORD_DEFAULT));
echo "Admin criado: $email\n";
