<?php
declare(strict_types=1);

namespace App\Http\Controllers;

use App\Core\Database;
use App\Core\Request;
use App\Core\Response;

/**
 * GET /health: 200 when the site and the database answer, 503 otherwise. Used by the deploy
 * smoke test and by uptime monitors. Shows no versions, hosts or error text; details go to the log.
 */
final class HealthController
{
    public function show(Request $request): Response
    {
        $checks = ['database' => 'ok'];
        try {
            Database::pdo()->query('SELECT 1')->fetchColumn();
        } catch (\Throwable $e) {
            error_log('health: database: ' . $e->getMessage());
            $checks['database'] = 'fail';
        }
        $ok = !in_array('fail', $checks, true);
        return Response::json(['status' => $ok ? 'ok' : 'fail', 'checks' => $checks], $ok ? 200 : 503)
            ->withHeader('Cache-Control', 'no-store');
    }
}
