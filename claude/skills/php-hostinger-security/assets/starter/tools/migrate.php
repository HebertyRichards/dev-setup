<?php
declare(strict_types=1);

/*
 * Aplica o banco: php tools/migrate.php   (ver o que falta: php tools/migrate.php --status)
 *
 * 1. database/migrations/*.sql, em ordem de nome, cada um uma vez só.
 * 2. database/seeds/*.sql (dados iniciais), cada um UMA vez só, depois das migrations.
 *
 * O que rodou fica na tabela schema_migrations e nunca roda de novo. Um seed que já rodou em
 * produção pode ser apagado do repositório: o nome continua registrado e nada quebra.
 * Seed usa INSERT IGNORE ou INSERT ... WHERE NOT EXISTS, para nunca sobrescrever dado real.
 * Um comando SQL por bloco terminado em ";" no fim da linha.
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require dirname(__DIR__) . '/app/bootstrap.php';

use App\Core\Database;

$pdo = Database::pdo();
$pdo->exec('CREATE TABLE IF NOT EXISTS schema_migrations (
    name VARCHAR(190) NOT NULL PRIMARY KEY,
    applied_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');

// Um deploy por vez: dois migrate ao mesmo tempo (cron + deploy) nunca aplicam o mesmo arquivo.
if ((int) $pdo->query("SELECT GET_LOCK('schema_migrations', 0)")->fetchColumn() !== 1) {
    echo "Outra migration está rodando agora; nada feito.\n";
    exit(0);
}

$statusOnly = in_array('--status', $argv, true);
$applied = array_flip($pdo->query('SELECT name FROM schema_migrations')->fetchAll(PDO::FETCH_COLUMN));
$count = 0;

foreach (['migrations' => '', 'seeds' => 'seed:'] as $folder => $prefix) {
    $files = glob(BASE_PATH . "/database/$folder/*.sql") ?: [];
    sort($files, SORT_STRING);
    foreach ($files as $file) {
        $name = $prefix . basename($file);
        if (isset($applied[$name])) {
            continue;
        }
        $count++;
        if ($statusOnly) {
            echo "pendente  $name\n";
            continue;
        }
        echo "rodando   $name\n";
        $sql = (string) file_get_contents($file);
        foreach (preg_split('/;\s*(?:\R|$)/', $sql) ?: [] as $statement) {
            $statement = trim(preg_replace('/^\s*--.*$/m', '', $statement) ?? '');
            if ($statement !== '') {
                $pdo->exec($statement); // scan-ok: each migration file runs once, in order (not N+1)
            }
        }
        $pdo->prepare('INSERT INTO schema_migrations (name) VALUES (?)')->execute([$name]); // scan-ok: one row per file applied
    }
}

echo $count === 0 ? "Banco em dia.\n" : ($statusOnly ? "$count pendente(s).\n" : "$count aplicada(s).\n");
