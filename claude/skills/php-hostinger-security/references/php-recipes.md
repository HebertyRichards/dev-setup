# PHP recipes (PHP 8.2+)

Copy these patterns. All of them pass `php_security_scanner.py`, except the block marked "Bad", which is there to show what not to do.

## Contents
- Bootstrap: config, errors, database, escaping
- Session
- CSRF
- Sign-up and login
- Login throttling (no Redis)
- Logout
- Authorization (owner check)
- Upload
- Queries without N+1
- External API: timeout, retry, fallback, circuit breaker
- Security headers

## Bootstrap: config, errors, database, escaping

`.env` lives one folder above `public_html` (see the Hostinger reference), never inside it.

```php
<?php
// public_html/bootstrap.php — required by every page
declare(strict_types=1);

ini_set('display_errors', '0');
ini_set('log_errors', '1');

$config = parse_ini_file(__DIR__ . '/../.env', false, INI_SCANNER_RAW);
if ($config === false) {
    http_response_code(500);
    exit('Configuration missing.');
}

function db(): PDO
{
    static $pdo = null;
    global $config;
    if ($pdo === null) {
        $dsn = sprintf('mysql:host=%s;dbname=%s;charset=utf8mb4', $config['DB_HOST'], $config['DB_NAME']);
        $pdo = new PDO($dsn, $config['DB_USER'], $config['DB_PASS'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    }
    return $pdo;
}

function e(?string $value): string
{
    return htmlspecialchars($value ?? '', ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}
```

`.env` (above public_html):

```ini
DB_HOST=localhost
DB_NAME=u123456789_app
DB_USER=u123456789_app
DB_PASS=change-me
```

## Session

Call before any output, in `bootstrap.php`:

```php
$local = in_array($_SERVER['SERVER_NAME'] ?? '', ['localhost', '127.0.0.1'], true);
session_set_cookie_params([
    'lifetime' => 0,
    'path' => '/',
    'secure' => !$local,
    'httponly' => true,
    'samesite' => 'Lax',
]);
session_start();
```

## CSRF

```php
function csrf_token(): string
{
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

function csrf_check(): void
{
    if (!hash_equals($_SESSION['csrf'] ?? '', (string) ($_POST['csrf'] ?? ''))) {
        http_response_code(419);
        exit('Session expired. Reload the page and try again.');
    }
}
```

In every POST form:

```php
<form method="post">
    <input type="hidden" name="csrf" value="<?= e(csrf_token()) ?>">
    ...
</form>
```

And at the top of the handler: `if ($_SERVER['REQUEST_METHOD'] === 'POST') { csrf_check(); ... }`.

## Sign-up and login

```php
// sign-up
$hash = password_hash($password, PASSWORD_DEFAULT);
db()->prepare('INSERT INTO users (email, password_hash) VALUES (?, ?)')->execute([$email, $hash]);

// login
$st = db()->prepare('SELECT id, password_hash FROM users WHERE email = ?');
$st->execute([$email]);
$user = $st->fetch();
if ($user && password_verify($password, $user['password_hash'])) {
    session_regenerate_id(true);
    $_SESSION['user_id'] = (int) $user['id'];
    if (password_needs_rehash($user['password_hash'], PASSWORD_DEFAULT)) {
        db()->prepare('UPDATE users SET password_hash = ? WHERE id = ?')
            ->execute([password_hash($password, PASSWORD_DEFAULT), $user['id']]);
    }
} else {
    $error = 'Wrong e-mail or password.'; // same message for both cases
}
```

## Login throttling (no Redis)

Shared hosting has no Redis, so attempts live in MySQL.

```sql
CREATE TABLE login_attempts (
    attempt_key VARCHAR(190) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_key_time (attempt_key, created_at)
);
```

```php
function too_many_attempts(string $key, int $max = 5, int $windowMinutes = 15): bool
{
    db()->prepare('DELETE FROM login_attempts WHERE created_at < NOW() - INTERVAL ? MINUTE')
        ->execute([$windowMinutes]);
    $st = db()->prepare('SELECT COUNT(*) FROM login_attempts WHERE attempt_key = ?');
    $st->execute([$key]);
    return (int) $st->fetchColumn() >= $max;
}

function record_attempt(string $key): void
{
    db()->prepare('INSERT INTO login_attempts (attempt_key) VALUES (?)')->execute([$key]);
}

$key = 'login:' . ($_SERVER['REMOTE_ADDR'] ?? '') . ':' . strtolower($email);
if (too_many_attempts($key)) {
    $error = 'Too many attempts. Wait 15 minutes.';
} elseif (!$loginOk) {
    record_attempt($key);
}
```

Behind Cloudflare, `REMOTE_ADDR` is a Cloudflare address. Use `HTTP_CF_CONNECTING_IP` only if the site is reachable exclusively through Cloudflare; the per e-mail part of the key still works either way.

## Logout

```php
csrf_check();             // logout is a POST form, not a link
$_SESSION = [];
session_destroy();
setcookie(session_name(), '', ['expires' => time() - 3600, 'path' => '/']);
header('Location: /login.php');
exit;
```

## Authorization (owner check)

Every read or write of user-owned data filters by the logged-in user. An id from the URL is never enough.

```php
$st = db()->prepare('SELECT id, total FROM orders WHERE id = ? AND user_id = ?');
$st->execute([(int) ($_GET['id'] ?? 0), $_SESSION['user_id']]);
$order = $st->fetch();
if (!$order) {
    http_response_code(404);
    exit('Not found.');
}
```

## Upload

```php
$file = $_FILES['photo'] ?? null;
$types = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];
if (!$file || $file['error'] !== UPLOAD_ERR_OK || $file['size'] > 2 * 1024 * 1024) {
    exit('Send an image up to 2 MB.');
}
$mime = (new finfo(FILEINFO_MIME_TYPE))->file($file['tmp_name']);
if (!isset($types[$mime])) {
    exit('Only JPG, PNG or WEBP.');
}
$name = bin2hex(random_bytes(16)) . '.' . $types[$mime];
move_uploaded_file($file['tmp_name'], __DIR__ . '/../uploads/' . $name);
```

Serve private files through a PHP script that checks the owner; public images can go to `public_html/uploads/` with the generated name.

## Queries without N+1

Bad: one query per order.

```php
foreach ($orders as $order) {
    $st = db()->prepare('SELECT name FROM customers WHERE id = ?'); // N+1
}
```

Good: one JOIN.

```php
$orders = db()->query(
    'SELECT o.id, o.total, c.name AS customer
       FROM orders o JOIN customers c ON c.id = o.customer_id
      ORDER BY o.id DESC LIMIT 50'
)->fetchAll();
```

Or one `IN (...)` when the ids come from elsewhere:

```php
$ids = array_values(array_unique(array_column($orders, 'customer_id')));
$names = [];
if ($ids) {
    $marks = implode(',', array_fill(0, count($ids), '?'));
    $st = db()->prepare("SELECT id, name FROM customers WHERE id IN ($marks)"); // scan-ok: only builds ? marks
    $st->execute($ids);
    $names = $st->fetchAll(PDO::FETCH_KEY_PAIR);
}
```

Decide JOIN versus subquery with `EXPLAIN` on real data (phpMyAdmin runs it), not by habit.

## External API: timeout, retry, fallback, circuit breaker

```php
function http_get_json(string $url, int $attempts = 3): ?array
{
    for ($i = 1; $i <= $attempts; $i++) {
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 3,
            CURLOPT_TIMEOUT => 8,
        ]);
        $body = curl_exec($ch);
        $status = curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        if ($body !== false && $status >= 200 && $status < 300) {
            return json_decode($body, true);
        }
        if ($status >= 400 && $status < 500 && $status !== 429) {
            break; // client error: retrying will not help
        }
        if ($i < $attempts) {
            usleep(2 ** $i * 200_000); // 0.4 s, then 0.8 s
        }
    }
    return null; // caller shows the fallback
}

$shipping = http_get_json('https://api.example.com/shipping?cep=' . urlencode($cep))
    ?? ['price' => null, 'message' => 'Shipping will be confirmed on WhatsApp.'];
```

Add a circuit breaker only for an API that goes down often. PHP keeps nothing between requests, so the state lives in a file outside public_html:

```php
function circuit_open(string $service): bool
{
    $file = __DIR__ . "/../storage/circuit-$service.json";
    $s = is_file($file) ? json_decode((string) file_get_contents($file), true) : null;
    return $s !== null && $s['failures'] >= 5 && time() - $s['last'] < 60;
}

function circuit_record(string $service, bool $ok): void
{
    $file = __DIR__ . "/../storage/circuit-$service.json";
    $s = is_file($file) ? json_decode((string) file_get_contents($file), true) : ['failures' => 0];
    $s = $ok ? ['failures' => 0, 'last' => 0] : ['failures' => $s['failures'] + 1, 'last' => time()];
    file_put_contents($file, json_encode($s), LOCK_EX);
}
```

While the circuit is open, skip the call and return the fallback straight away.

## Security headers

Prefer the `.htaccess` in `assets/htaccess.txt`. From PHP, when needed:

```php
header("Content-Security-Policy: default-src 'self'; img-src 'self' data: https:; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src https://fonts.gstatic.com");
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: strict-origin-when-cross-origin');
header('X-Frame-Options: DENY');
```
