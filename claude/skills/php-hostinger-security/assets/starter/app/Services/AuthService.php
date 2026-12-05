<?php
declare(strict_types=1);

namespace App\Services;

use App\Core\Session;
use App\Repositories\UserRepository;

/**
 * Login with a PHP session (cookie HttpOnly, Secure, SameSite; the id is regenerated on login).
 * The browser holds only a random session id; nothing in it can be decoded or reused after logout.
 */
final class AuthService
{
    public const GENERIC_ERROR = 'E-mail ou senha incorretos.';
    private const WINDOW = 900;          // 15 minutes
    private const MAX_PER_ACCOUNT = 5;   // brute force on one account
    private const MAX_PER_IP = 20;       // credential stuffing over many accounts
    // Hash of a random value: an unknown e-mail takes as long as a wrong password (no account probing).
    private const DUMMY_HASH = '$2y$12$Gi..wcjNaE1oOfOj.21yh.gh4nh8XGzxMq5KAuD7OTOY7Rjcv67Ma';

    public function __construct(
        private UserRepository $users = new UserRepository(),
        private RateLimiter $limiter = new RateLimiter(),
    ) {
    }

    /** @return string|null null when logged in, otherwise the message to show */
    public function login(string $email, string $password, string $ip): ?string
    {
        $email = strtolower(trim($email));
        $accountKey = "login:$ip:$email";
        $ipKey = "login-ip:$ip";
        if ($this->limiter->tooMany($accountKey, self::MAX_PER_ACCOUNT, self::WINDOW)
            || $this->limiter->tooMany($ipKey, self::MAX_PER_IP, self::WINDOW)) {
            return 'Muitas tentativas. Espere 15 minutos e tente de novo.';
        }

        $user = $this->users->findForLogin($email);
        $valid = password_verify($password, $user['password_hash'] ?? self::DUMMY_HASH) && $user !== null; // scan-ok: Session::regenerate() below
        if (!$valid) {
            $this->limiter->hit($accountKey);
            $this->limiter->hit($ipKey);
            return self::GENERIC_ERROR;
        }

        $this->limiter->clear($accountKey);
        if (password_needs_rehash($user['password_hash'], PASSWORD_DEFAULT)) {
            $this->users->updatePasswordHash((int) $user['id'], password_hash($password, PASSWORD_DEFAULT));
        }
        Session::regenerate();
        $_SESSION['user_id'] = (int) $user['id'];
        $_SESSION['session_version'] = (int) $user['session_version'];
        return null;
    }

    public function logout(): void
    {
        Session::destroy();
    }
}
