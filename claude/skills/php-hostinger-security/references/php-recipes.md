# PHP recipes (PHP 8.2+)

Copy these patterns. All of them pass `php_security_scanner.py`, except the block marked "Bad", which is there to show what not to do.

## Contents
- Bootstrap: config, errors, database, escaping
- Session
- CSRF
- Sign-up and login
- Login throttling (no Redis)
- Logout
- Password reset and session invalidation (account takeover)
- Authorization (owner check: IDOR/BOLA)
- Tenant isolation (cross-tenant access)
- Allowed fields and server-side prices (mass assignment, parameter tampering)
- Fail closed
- Upload
- Queries without N+1
- External API: timeout, retry, fallback, circuit breaker
- Safe redirect (open redirect)
- Fetching a URL given by a user (SSRF, open proxy)
- Security headers, cache and CORS (CSP, clickjacking, cache poisoning)
- Composer dependencies (supply chain)

## Bootstrap: config, errors, database, escaping

`.env` lives one folder above `public_html` (see the Hostinger reference), never inside it. New projects: use `assets/starter` (`scripts/new_project.py`), whose `Env.php` replaces the `parse_ini_file` below. `parse_ini_file` cuts a value at `;` (`DB_PASS=abc;def` becomes `abc`), so in this recipe wrap such values in double quotes.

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
APP_URL=https://example.com
DB_HOST=localhost
DB_NAME=u123456789_app
DB_USER=u123456789_app
DB_PASS=change-me
FETCH_ALLOWED_HOSTS=api.example.com
```

`APP_URL` is the site's own address: use it for every absolute link and redirect, never `$_SERVER['HTTP_HOST']`.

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

## Password reset and session invalidation (account takeover)

The token is random, stored only as a hash, used once and short-lived. The e-mail link uses `APP_URL` from `.env`: a link built from `$_SERVER['HTTP_HOST']` lets an attacker send "Host: evil.com" and receive the victim's token.

```sql
CREATE TABLE password_resets (
    token_hash CHAR(64) NOT NULL PRIMARY KEY,
    user_id INT NOT NULL,
    expires_at DATETIME NOT NULL,
    INDEX idx_user (user_id)
);
ALTER TABLE users ADD session_version INT NOT NULL DEFAULT 0;
```

Request form (rate-limit it like the login, and give the same answer whether the e-mail exists or not):

```php
$st = db()->prepare('SELECT id FROM users WHERE email = ?');
$st->execute([$email]);
$userId = $st->fetchColumn();
if ($userId) {
    $token = bin2hex(random_bytes(32));
    db()->prepare('DELETE FROM password_resets WHERE user_id = ?')->execute([$userId]);
    db()->prepare('INSERT INTO password_resets (token_hash, user_id, expires_at) VALUES (?, ?, NOW() + INTERVAL 30 MINUTE)')
        ->execute([hash('sha256', $token), $userId]);
    $link = $config['APP_URL'] . '/reset.php?token=' . $token;
    // send $link by e-mail
}
$message = 'If this e-mail is registered, a link will arrive in a few minutes.';
```

New password form:

```php
csrf_check();
$st = db()->prepare('SELECT user_id FROM password_resets WHERE token_hash = ? AND expires_at > NOW()');
$st->execute([hash('sha256', (string) ($_POST['token'] ?? ''))]);
$userId = $st->fetchColumn();
if (!$userId) {
    exit('This link expired. Ask for a new one.');
}
db()->prepare('DELETE FROM password_resets WHERE user_id = ?')->execute([$userId]); // single use
db()->prepare('UPDATE users SET password_hash = ?, session_version = session_version + 1 WHERE id = ?')
    ->execute([password_hash($newPassword, PASSWORD_DEFAULT), $userId]);
```

At login, also select `session_version` and keep it: `$_SESSION['session_version'] = (int) $user['session_version'];`. Then `bootstrap.php` logs out every session older than the last password change:

```php
if (isset($_SESSION['user_id'])) {
    $st = db()->prepare('SELECT session_version FROM users WHERE id = ?');
    $st->execute([$_SESSION['user_id']]);
    if ((int) $st->fetchColumn() !== ($_SESSION['session_version'] ?? -1)) {
        $_SESSION = [];
        session_destroy();
        header('Location: /login.php');
        exit;
    }
}
```

Changing the e-mail or password while logged in asks for the current password (`password_verify`), bumps `session_version` and stores the new value in the current session, so only the other devices are logged out.

## Authorization (owner check: IDOR/BOLA)

Every read or write of user-owned data filters by the logged-in user. An id from the URL is never enough. Answer 404, not 403, so nobody learns which ids exist.

```php
$st = db()->prepare('SELECT id, total FROM orders WHERE id = ? AND user_id = ?');
$st->execute([(int) ($_GET['id'] ?? 0), $_SESSION['user_id']]);
$order = $st->fetch();
if (!$order) {
    http_response_code(404);
    exit('Not found.');
}
```

Admin pages check the role from the database or session first (`if (($_SESSION['role'] ?? '') !== 'admin') { http_response_code(404); exit; }`), then may skip the owner filter; mark that query with `// scan-ok: admin only`.

## Tenant isolation (cross-tenant access)

When one system serves several companies, every row has a `tenant_id`. It comes from the logged-in user's row at login, never from the URL, a form or a header.

```php
// login: $_SESSION['tenant_id'] = (int) $user['tenant_id'];

function tenant_id(): int
{
    if (empty($_SESSION['tenant_id'])) {
        http_response_code(403);
        exit('Not allowed.');
    }
    return (int) $_SESSION['tenant_id'];
}

$st = db()->prepare('SELECT id, name FROM customers WHERE id = ? AND tenant_id = ?');
$st->execute([(int) ($_GET['id'] ?? 0), tenant_id()]);

db()->prepare('INSERT INTO customers (tenant_id, name) VALUES (?, ?)')->execute([tenant_id(), $name]);
```

- Reports, exports, searches, counts and JOINs filter by `tenant_id` too (filter each joined table, or join through a tenant-filtered parent).
- Unique keys include the tenant: `UNIQUE (tenant_id, email)`.
- Uploaded files go to `uploads/<tenant_id>/` and are served by a script that checks the tenant.
- Test before calling it done: log in as a user of tenant A, open a URL with an id that belongs to tenant B. The answer must be 404.

## Allowed fields and server-side prices (mass assignment, parameter tampering)

Whatever the browser sends can be changed by the user, including hidden fields. Save only the fields the form may change, and recompute anything that has value.

```php
// Bad (do not copy): ->execute($_POST) or a loop over $_POST saves any field sent, such as role=admin or price=0

$allowed = ['name' => '', 'phone' => ''];
$data = array_intersect_key($_POST, $allowed) + $allowed;
db()->prepare('UPDATE users SET name = ?, phone = ? WHERE id = ?')
    ->execute([trim((string) $data['name']), trim((string) $data['phone']), $_SESSION['user_id']]);
```

The order form sends only the product id and quantity; the price comes from the database:

```php
$st = db()->prepare('SELECT price_cents FROM products WHERE id = ? AND active = 1'); // scan-ok: products are public
$st->execute([(int) ($_POST['product_id'] ?? 0)]);
$price = $st->fetchColumn();
if ($price === false) {
    http_response_code(404);
    exit('Product not found.');
}
$qty = max(1, min(99, (int) ($_POST['qty'] ?? 1)));
$total = (int) $price * $qty; // never $_POST['price'] or $_POST['total']
```

The same goes for discounts and coupons (validated on the server), `role`, `status`, `user_id`, `tenant_id`, `is_admin` and stock.

## Fail closed

If a security check fails with an error or a timeout, the answer is "no". A fallback is fine for shipping prices, never for access.

```php
function can_edit_invoice(int $invoiceId): bool
{
    try {
        $st = db()->prepare('SELECT 1 FROM invoices WHERE id = ? AND user_id = ?');
        $st->execute([$invoiceId, $_SESSION['user_id'] ?? 0]);
        return (bool) $st->fetchColumn();
    } catch (Throwable $e) {
        error_log('permission check failed: ' . $e->getMessage());
        return false; // an error never grants access
    }
}
```

Payment webhooks: check the signature first; if it fails, or the gateway API cannot be reached, answer 400 and keep the order unpaid.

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

## Safe redirect (open redirect)

A `?next=` parameter must never send the visitor to another site (phishing with your domain in the link).

```php
function safe_redirect(string $to, string $fallback = '/'): never
{
    // allowed: "/orders.php?id=3"; refused: "https://evil.com", "//evil.com", "/\evil.com"
    if (!preg_match('#^/(?![/\\\\])#', $to)) {
        $to = $fallback;
    }
    header('Location: ' . $to);
    exit;
}

safe_redirect((string) ($_GET['next'] ?? '/'));
```

To send visitors to another domain (payment page), compare against a fixed list: `in_array(parse_url($url, PHP_URL_HOST), ['pay.example.com'], true)`.

## Fetching a URL given by a user (SSRF, open proxy)

A feature that downloads a URL typed by the user (import by link, image preview, webhook test) can reach the server's own network or turn the site into a free proxy. Allow only HTTPS hosts from a list in `.env`, check that they resolve to a public IP, pin that IP and do not follow redirects.

```php
function safe_fetch(string $url): ?string
{
    global $config;
    $allowed = array_map('trim', explode(',', $config['FETCH_ALLOWED_HOSTS'] ?? ''));
    $parts = parse_url($url);
    $host = strtolower($parts['host'] ?? '');
    if (($parts['scheme'] ?? '') !== 'https' || !in_array($host, $allowed, true)) {
        return null; // not https, or host not on the list
    }
    $ips = gethostbynamel($host) ?: [];
    if (!$ips) {
        return null;
    }
    foreach ($ips as $ip) {
        if (!filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE)) {
            return null; // resolves to an internal address
        }
    }
    $port = (int) ($parts['port'] ?? 443);
    $ch = curl_init($url); // scan-ok: scheme, host and IP checked above
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_FOLLOWLOCATION => false,              // a redirect could point inside the network
        CURLOPT_RESOLVE => ["$host:$port:{$ips[0]}"], // connect to the IP that was checked (DNS rebinding)
        CURLOPT_CONNECTTIMEOUT => 3,
        CURLOPT_TIMEOUT => 8,
        CURLOPT_MAXFILESIZE => 5 * 1024 * 1024,
    ]);
    $body = curl_exec($ch);
    $status = curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
    return ($body !== false && $status >= 200 && $status < 300) ? $body : null;
}
```

The allow-list is the main defense; the IP check covers mistakes in it. Never write a page like `proxy.php?url=...` that fetches any address.

## Security headers, cache and CORS (CSP, clickjacking, cache poisoning)

Prefer the `.htaccess` in `assets/htaccess.txt`. From PHP, when needed:

```php
header("Content-Security-Policy: default-src 'self'; img-src 'self' data: https:; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src https://fonts.gstatic.com; frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'");
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: strict-origin-when-cross-origin');
header('X-Frame-Options: DENY');
header_remove('X-Powered-By');
```

`frame-ancestors 'none'` and `X-Frame-Options: DENY` stop other sites from loading yours in an invisible frame (clickjacking). If the CSP blocks something the site needs (analytics, a map, a payment widget), the browser console names the domain: add only that domain to the matching directive.

Pages with data of the logged-in user must never be stored by LiteSpeed Cache or Cloudflare:

```php
// bootstrap.php, after session_start()
if (isset($_SESSION['user_id'])) {
    header('Cache-Control: private, no-store');
}
```

Cache poisoning happens when a cached page was built from a request header. Build absolute links and redirects from `APP_URL`, never from `$_SERVER['HTTP_HOST']` or `HTTP_X_FORWARDED_HOST`, and do not let Cloudflare "Cache Everything" cover pages that change per visitor.

CORS, only when a page on another domain of yours calls this API with cookies:

```php
$allowedOrigins = ['https://app.example.com'];
$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if (in_array($origin, $allowedOrigins, true)) {
    header('Access-Control-Allow-Origin: ' . $origin);
    header('Access-Control-Allow-Credentials: true');
    header('Vary: Origin');
}
```

Never `Access-Control-Allow-Origin: *` on an API that uses the session, and never echo `HTTP_ORIGIN` without the list.

## Composer dependencies (supply chain)

- Commit `composer.lock`; on the server run `composer install --no-dev --optimize-autoloader` so the exact tested versions are installed.
- Run `composer audit` before publishing and after adding a package. Check the package name letter by letter (typosquatting), its maintainer and its downloads on packagist.org.
- `vendor/` stays above `public_html`, or is blocked by the `.htaccess` asset.
- Never require a package from a personal URL or a `dev-master` branch in production.
