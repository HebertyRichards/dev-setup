<?php
use App\Core\App;
use App\Core\Env;

$siteName = Env::get('APP_NAME', 'Site');
$pageTitle = ($title ?? '') !== '' ? $title . ' · ' . $siteName : $siteName;
?>
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<?php if (App::isDemo()): ?>
<meta name="robots" content="noindex, nofollow">
<?php endif; ?>
<title><?= e($pageTitle) ?></title>
<link rel="stylesheet" href="/assets/css/app.css">
</head>
<body>
<?php if (App::isDemo()): ?>
<p class="demo-banner" role="note">Demonstração: este ainda não é o site oficial.</p>
<?php endif; ?>
<main class="container">
<?= $content ?><?php // scan-ok: HTML rendered by the view, already escaped with e() ?>
</main>
</body>
</html>
