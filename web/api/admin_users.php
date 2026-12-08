<?php
/**
 * REST API: Central Admin User & Account Request Management
 * Endpoints:
 *   GET  ?action=list_pending  -> Pending authority & crew requests (separated)
 *   GET  ?action=list_valid    -> Active/registered authority & crew users (separated)
 *   POST action=decision       -> Accept or Decline a pending account request
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    exit;
}

require_once __DIR__ . '/../includes/auth.php';

if (!Auth::check() || !Auth::isAdmin()) {
    http_response_code(403);
    echo json_encode(['success' => false, 'error' => 'Central Admin privileges required.']);
    exit;
}

$action = $_GET['action'] ?? $_POST['action'] ?? 'list_pending';

try {
    $db = Database::getConnection();

    $selectCols = "id, request_id, name, email, role, division, district, upazilla, phone, team_name, avatar_url, amieb_number, license_pdf_url, status, created_at, reviewed_at, reviewed_by";

    if ($action === 'list_pending') {
        $stmt = $db->prepare("
            SELECT {$selectCols}
            FROM users
            WHERE status = 'pending' AND role IN ('authority', 'crew')
            ORDER BY datetime(created_at) DESC, rowid DESC
        ");
        $stmt->execute();
        $rows = $stmt->fetchAll();

        $authority = [];
        $crew = [];
        foreach ($rows as $row) {
            if (($row['role'] ?? '') === 'authority') {
                $authority[] = $row;
            } else {
                $crew[] = $row;
            }
        }

        echo json_encode([
            'success' => true,
            'authority' => $authority,
            'crew' => $crew,
            'counts' => [
                'authority' => count($authority),
                'crew' => count($crew),
                'total' => count($rows)
            ]
        ]);
        exit;
    }

    if ($action === 'list_valid') {
        $stmt = $db->prepare("
            SELECT {$selectCols}
            FROM users
            WHERE status = 'active' AND role IN ('authority', 'crew')
            ORDER BY datetime(created_at) DESC, rowid DESC
        ");
        $stmt->execute();
        $rows = $stmt->fetchAll();

        $authority = [];
        $crew = [];
        foreach ($rows as $row) {
            if (($row['role'] ?? '') === 'authority') {
                $authority[] = $row;
            } else {
                $crew[] = $row;
            }
        }

        echo json_encode([
            'success' => true,
            'authority' => $authority,
            'crew' => $crew,
            'counts' => [
                'authority' => count($authority),
                'crew' => count($crew),
                'total' => count($rows)
            ]
        ]);
        exit;
    }

    if ($action === 'decision') {
        $userId = trim($_POST['user_id'] ?? '');
        $decision = strtolower(trim($_POST['decision'] ?? ''));

        if (empty($userId) || !in_array($decision, ['accept', 'decline'], true)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Valid user_id and decision (accept or decline) are required.']);
            exit;
        }

        $chk = $db->prepare("SELECT id, name, role, status, request_id FROM users WHERE id = :id LIMIT 1");
        $chk->execute([':id' => $userId]);
        $target = $chk->fetch();

        if (!$target) {
            http_response_code(404);
            echo json_encode(['success' => false, 'error' => 'Account request not found.']);
            exit;
        }

        if (($target['status'] ?? '') !== 'pending') {
            http_response_code(409);
            echo json_encode(['success' => false, 'error' => 'This request has already been processed.']);
            exit;
        }

        $newStatus = ($decision === 'accept') ? 'active' : 'declined';
        $adminUser = Auth::user();

        $upd = $db->prepare("
            UPDATE users
            SET status = :status,
                reviewed_at = CURRENT_TIMESTAMP,
                reviewed_by = :reviewed_by
            WHERE id = :id
        ");
        $upd->execute([
            ':status' => $newStatus,
            ':reviewed_by' => $adminUser['id'] ?? 'USR-ADMIN-001',
            ':id' => $userId
        ]);

        echo json_encode([
            'success' => true,
            'decision' => $decision,
            'new_status' => $newStatus,
            'user_id' => $userId,
            'request_id' => $target['request_id'] ?? '',
            'name' => $target['name'] ?? ''
        ]);
        exit;
    }

    http_response_code(400);
    echo json_encode(['success' => false, 'error' => 'Unknown action.']);
} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode(['success' => false, 'error' => $e->getMessage()]);
}
