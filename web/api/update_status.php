<?php
/**
 * REST API: Update Pothole Status / Assign Repair Crew
 * Updates both Local SQLite Authority Database and Supabase Cloud Backend
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    exit;
}

require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../includes/supabase_helper.php';

try {
    $db = Database::getConnection();

    $action = trim($_POST['action'] ?? '');
    $report_id = trim($_POST['report_id'] ?? '');
    $status = trim($_POST['status'] ?? '');
    $assigned_crew = trim($_POST['assigned_crew'] ?? '');
    $assigned_crew_id = trim($_POST['assigned_crew_id'] ?? '');
    $scheduled_date = !empty($_POST['scheduled_repair_date']) ? $_POST['scheduled_repair_date'] : null;
    $notes = trim($_POST['repair_notes'] ?? '');
    $engineer_notes = trim($_POST['engineer_notes'] ?? '');
    $priority_level = trim($_POST['priority_level'] ?? ($existing['priority_level'] ?? 'Normal'));
    $materials_used = trim($_POST['materials_used'] ?? '');
    $repair_cost_bdt = isset($_POST['repair_cost_bdt']) && $_POST['repair_cost_bdt'] !== '' ? floatval($_POST['repair_cost_bdt']) : null;
    $rework_remarks = trim($_POST['rework_remarks'] ?? '');

    if (empty($report_id)) {
        http_response_code(400);
        echo json_encode(['success' => false, 'error' => 'Report ID is required']);
        exit;
    }

    // Check existing in SQLite
    $chk = $db->prepare("SELECT * FROM pothole_reports WHERE id = :id");
    $chk->execute([':id' => $report_id]);
    $existing = $chk->fetch();

    if (!$existing) {
        http_response_code(404);
        echo json_encode(['success' => false, 'error' => "Report {$report_id} not found."]);
        exit;
    }

    require_once __DIR__ . '/../includes/auth.php';

    // Permission Enforcement:
    // Road Authority can change any defect status and assign any crew.
    // Construction Crew can ONLY change defects assigned to their own ID or Name!
    $authUser = Auth::user();
    if ($authUser && ($authUser['role'] ?? '') === 'admin') {
        http_response_code(403);
        echo json_encode([
            'success' => false,
            'error' => 'Central Admin has read-only access to hazard reports and cannot modify status.'
        ]);
        exit;
    }
    if ($authUser && $authUser['role'] === 'crew') {
        $existingCrewId = $existing['assigned_crew_id'] ?? '';
        $existingCrewName = strtolower($existing['assigned_crew'] ?? '');
        $currentUserId = $authUser['id'] ?? '';
        $currentUserName = strtolower($authUser['name'] ?? '');

        $isAssignedToCurrentCrew = ($existingCrewId && $existingCrewId === $currentUserId) ||
                                   ($currentUserName && strpos($existingCrewName, $currentUserName) !== false);

        if (!$isAssignedToCurrentCrew) {
            http_response_code(403);
            echo json_encode([
                'success' => false,
                'error' => "Permission Denied: Without authority permission, a crew member can only view other crews' road defects and cannot modify their status."
            ]);
            exit;
        }
    }

    $new_status = !empty($status) ? $status : ($existing['status'] ?? 'detected');
    $new_crew = !empty($assigned_crew) ? $assigned_crew : ($existing['assigned_crew'] ?? null);
    $new_crew_id = !empty($assigned_crew_id) ? $assigned_crew_id : ($existing['assigned_crew_id'] ?? null);
    $new_notes = !empty($notes) ? $notes : ($existing['repair_notes'] ?? null);
    $new_sched = !empty($scheduled_date) ? $scheduled_date : ($existing['scheduled_repair_date'] ?? null);

    // Handle timestamps
    $assigned_at = $existing['assigned_at'] ?? null;
    if ($new_status === 'assigned' || !empty($new_crew)) {
        if (empty($assigned_at)) {
            $assigned_at = date('Y-m-d H:i:s');
        }
    }

    $repair_completed_at = $existing['repair_completed_at'] ?? null;
    if ($new_status === 'resolved' && empty($repair_completed_at)) {
        $repair_completed_at = date('Y-m-d H:i:s');
    }

    // Handle verification metadata for Authority sign-off
    $verified_by_id = $existing['verified_by_id'] ?? null;
    $verified_by_name = $existing['verified_by_name'] ?? null;
    $verified_at = $existing['verified_at'] ?? null;
    $verified_notes = !empty($_POST['verified_notes']) ? trim($_POST['verified_notes']) : ($existing['verified_notes'] ?? null);

    if (in_array($new_status, ['verified', 'verified_repaired'], true)) {
        if ($authUser && in_array($authUser['role'] ?? '', ['authority', 'admin'], true)) {
            $verified_by_id = $authUser['id'] ?? 'auth_admin';
            $verified_by_name = $authUser['name'] ?? 'Road Authority Engineer';
            $verified_at = date('Y-m-d H:i:s');
        } elseif (!empty($_POST['verified_by_id'])) {
            $verified_by_id = trim($_POST['verified_by_id']);
            $verified_by_name = !empty($_POST['verified_by_name']) ? trim($_POST['verified_by_name']) : ($existing['verified_by_name'] ?? 'Road Authority Engineer');
            $verified_at = date('Y-m-d H:i:s');
        } elseif (empty($existing['verified_by_id'])) {
            $verified_by_id = 'auth_admin';
            $verified_by_name = 'Road Authority Engineer';
            $verified_at = date('Y-m-d H:i:s');
        }
    }

    // Handle repair proof image upload if provided (ONLY Field Crew can upload repair proof photos)
    $repair_image_url = $existing['repair_image_url'] ?? null;
    if (!empty($_FILES['repair_image']) && $_FILES['repair_image']['error'] === UPLOAD_ERR_OK) {
        if ($authUser && in_array($authUser['role'] ?? '', ['authority', 'admin'], true)) {
            http_response_code(403);
            echo json_encode([
                'success' => false,
                'error' => 'Only assigned field crew members can upload repair proof photos.'
            ]);
            exit;
        }
        $ext = strtolower(pathinfo($_FILES['repair_image']['name'], PATHINFO_EXTENSION) ?: 'jpg');
        $filename = 'repair_' . strtolower($report_id) . '_' . time() . '.' . $ext;
        $localPath = UPLOAD_DIR . $filename;
        if (move_uploaded_file($_FILES['repair_image']['tmp_name'], $localPath)) {
            $repair_image_url = UPLOAD_URL . $filename;
            $mime = $_FILES['repair_image']['type'] ?: 'image/jpeg';
            $cloudUrl = SupabaseHelper::uploadToBucket($localPath, 'repairs/' . $filename, $mime);
            if ($cloudUrl) {
                $repair_image_url = $cloudUrl;
            }
        }
    }

    // Handle specialized actions (false_detection, save_notes, dispatch, submit_proof, certify_repair, request_rework)
    $is_false_detection = intval($existing['is_false_detection'] ?? 0);
    $verification_count = intval($existing['verification_count'] ?? 0);
    $resolve_votes_count = intval($existing['resolve_votes_count'] ?? 0);
    $priority_score = floatval($existing['priority_score'] ?? 0);

    if ($action === 'upvote_confirmation') {
        $verification_count += 1;
        $priority_score = min(100, $priority_score + 4);
    } elseif ($action === 'upvote_repair') {
        $resolve_votes_count += 1;
        $priority_score = min(100, $priority_score + 2);
    } elseif ($action === 'false_detection') {
        $is_false_detection = 1;
        $new_status = 'rejected';
    } elseif ($action === 'certify_repair') {
        $new_status = 'verified_repaired';
        if ($authUser && in_array($authUser['role'] ?? '', ['authority', 'admin'], true)) {
            $verified_by_id = $authUser['id'] ?? 'auth_admin';
            $verified_by_name = $authUser['name'] ?? 'Road Authority Engineer';
        } elseif (!empty($_POST['verified_by_id'])) {
            $verified_by_id = trim($_POST['verified_by_id']);
            $verified_by_name = !empty($_POST['verified_by_name']) ? trim($_POST['verified_by_name']) : 'Road Authority Engineer';
        } else {
            $verified_by_id = $existing['verified_by_id'] ?? 'auth_admin';
            $verified_by_name = $existing['verified_by_name'] ?? 'Road Authority Engineer';
        }
        $verified_at = date('Y-m-d H:i:s');
    } elseif ($action === 'request_rework') {
        $new_status = 'rework_required';
        if ($authUser && in_array($authUser['role'] ?? '', ['authority', 'admin'], true)) {
            $verified_by_id = $authUser['id'] ?? 'auth_admin';
            $verified_by_name = $authUser['name'] ?? 'Road Authority Engineer';
        } elseif (!empty($_POST['verified_by_id'])) {
            $verified_by_id = trim($_POST['verified_by_id']);
            $verified_by_name = !empty($_POST['verified_by_name']) ? trim($_POST['verified_by_name']) : 'Road Authority Engineer';
        } else {
            $verified_by_id = $existing['verified_by_id'] ?? 'auth_admin';
            $verified_by_name = $existing['verified_by_name'] ?? 'Road Authority Engineer';
        }
        $verified_at = date('Y-m-d H:i:s');
    } elseif ($action === 'submit_proof') {
        $new_status = 'repair_submitted';
        if (empty($repair_completed_at)) {
            $repair_completed_at = date('Y-m-d H:i:s');
        }
    }

    $new_engineer_notes = !empty($engineer_notes) ? $engineer_notes : ($existing['engineer_notes'] ?? null);
    $new_materials = !empty($materials_used) ? $materials_used : ($existing['materials_used'] ?? null);
    $new_cost = $repair_cost_bdt !== null ? $repair_cost_bdt : floatval($existing['repair_cost_bdt'] ?? 0);
    $new_rework_remarks = !empty($rework_remarks) ? $rework_remarks : ($existing['rework_remarks'] ?? null);

    // MANDATORY REPAIR PHOTO ENFORCEMENT:
    // Without uploading repair photo, status CANNOT be changed to resolved, repair_submitted, verified, or verified_repaired
    if (in_array($new_status, ['resolved', 'repair_submitted', 'verified', 'verified_repaired'], true) && empty($repair_image_url)) {
        http_response_code(400);
        echo json_encode([
            'success' => false,
            'error' => "Cannot mark as {$new_status}: A Repair Proof Photo must be uploaded by the crew first."
        ]);
        exit;
    }

    // 1. Update SQLite Local Record
    $stmt = $db->prepare("
        UPDATE pothole_reports 
        SET status = :status,
            assigned_crew = :assigned_crew,
            assigned_crew_id = :assigned_crew_id,
            assigned_at = :assigned_at,
            scheduled_repair_date = :scheduled_date,
            repair_notes = :notes,
            repair_image_url = :repair_image_url,
            repair_completed_at = :repair_completed_at,
            verified_by_id = :verified_by_id,
            verified_by_name = :verified_by_name,
            verified_at = :verified_at,
            verified_notes = :verified_notes,
            is_false_detection = :is_false_detection,
            engineer_notes = :engineer_notes,
            priority_level = :priority_level,
            materials_used = :materials_used,
            repair_cost_bdt = :repair_cost_bdt,
            rework_remarks = :rework_remarks,
            verification_count = :verification_count,
            resolve_votes_count = :resolve_votes_count,
            priority_score = :priority_score,
            updated_at = CURRENT_TIMESTAMP
        WHERE id = :id
    ");
    $stmt->execute([
        ':status' => $new_status,
        ':assigned_crew' => $new_crew,
        ':assigned_crew_id' => $new_crew_id,
        ':assigned_at' => $assigned_at,
        ':scheduled_date' => $new_sched,
        ':notes' => $new_notes,
        ':repair_image_url' => $repair_image_url,
        ':repair_completed_at' => $repair_completed_at,
        ':verified_by_id' => $verified_by_id,
        ':verified_by_name' => $verified_by_name,
        ':verified_at' => $verified_at,
        ':verified_notes' => $verified_notes,
        ':is_false_detection' => $is_false_detection,
        ':engineer_notes' => $new_engineer_notes,
        ':priority_level' => $priority_level,
        ':materials_used' => $new_materials,
        ':repair_cost_bdt' => $new_cost,
        ':rework_remarks' => $new_rework_remarks,
        ':verification_count' => $verification_count,
        ':resolve_votes_count' => $resolve_votes_count,
        ':priority_score' => $priority_score,
        ':id' => $report_id
    ]);

    // 1b. Insert into relational workflow tables (SQLite + Supabase)
    if ($action === 'dispatch' || ($new_status === 'assigned' && !empty($new_crew_id))) {
        $dispId = 'DSP-' . strtoupper(uniqid());
        $db->prepare("INSERT INTO repair_dispatches (id, report_id, assigned_crew_id, scheduled_date, status, priority_level, engineer_instructions) VALUES (?, ?, ?, ?, 'assigned', ?, ?)")
           ->execute([$dispId, $report_id, $new_crew_id, $new_sched, $priority_level, $new_notes]);
        SupabaseHelper::insert('repair_dispatches', [
            'report_id' => $report_id,
            'assigned_crew_id' => $new_crew_id ?: null,
            'scheduled_date' => $new_sched,
            'status' => 'assigned',
            'priority_level' => $priority_level,
            'engineer_instructions' => $new_notes
        ]);
    }

    if ($action === 'submit_proof' || $new_status === 'repair_submitted') {
        $proofId = 'PRF-' . strtoupper(uniqid());
        $crewId = $authUser['id'] ?? $new_crew_id ?? 'crew_field';
        $db->prepare("INSERT INTO repair_proofs (id, report_id, crew_id, before_image_url, after_image_url, materials_used, repair_cost_bdt, crew_notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
           ->execute([$proofId, $report_id, $crewId, $existing['image_url'] ?? '', $repair_image_url, $new_materials, $new_cost, $new_notes]);
        SupabaseHelper::insert('repair_proofs', [
            'report_id' => $report_id,
            'crew_id' => $crewId,
            'before_image_url' => $existing['image_url'] ?? '',
            'after_image_url' => $repair_image_url,
            'materials_used' => $new_materials ? ['summary' => $new_materials] : null,
            'repair_cost_bdt' => $new_cost,
            'crew_notes' => $new_notes
        ]);
    }

    if ($action === 'certify_repair' || $action === 'request_rework') {
        $verId = 'VER-' . strtoupper(uniqid());
        $verStatus = $action === 'certify_repair' ? 'certified_repaired' : 'rework_required';
        $remarks = $action === 'certify_repair' ? $verified_notes : $new_rework_remarks;
        $engId = $verified_by_id ?: 'auth_admin';
        $db->prepare("INSERT INTO engineer_verifications (id, report_id, engineer_id, status, engineer_remarks) VALUES (?, ?, ?, ?, ?)")
           ->execute([$verId, $report_id, $engId, $verStatus, $remarks]);
        SupabaseHelper::insert('engineer_verifications', [
            'report_id' => $report_id,
            'engineer_id' => $engId,
            'status' => $verStatus,
            'engineer_remarks' => $remarks
        ]);
    }

    // 2. Sync Status Update to Supabase Cloud Database
    $supabase_sync_success = false;
    $supabase_url = SUPABASE_URL . '/rest/v1/damage_reports?id=eq.' . urlencode($report_id);
    
    // Map status if needed (prompt.md statuses: 'detected', 'investigating', 'in_progress', 'resolved', 'verified')
    $supabase_status = $new_status;
    if ($new_status === 'reported') $supabase_status = 'detected';
    if ($new_status === 'assigned') $supabase_status = 'in_progress';
    if ($new_status === 'under_repair') $supabase_status = 'in_progress';

    $payload = json_encode(['status' => $supabase_status]);

    $ch = curl_init($supabase_url);
    curl_setopt($ch, CURLOPT_CUSTOMREQUEST, 'PATCH');
    curl_setopt($ch, CURLOPT_POSTFIELDS, $payload);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 5);
    curl_setopt($ch, CURLOPT_HTTPHEADER, [
        'apikey: ' . SUPABASE_ANON_KEY,
        'Authorization: Bearer ' . SUPABASE_ANON_KEY,
        'Content-Type: application/json',
        'Prefer: return=minimal'
    ]);
    curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);
    $res = curl_exec($ch);
    $http_code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($http_code >= 200 && $http_code < 300) {
        $supabase_sync_success = true;
    }

    echo json_encode([
        'success' => true,
        'report_id' => $report_id,
        'status' => $new_status,
        'assigned_crew' => $new_crew,
        'assigned_crew_id' => $new_crew_id,
        'scheduled_repair_date' => $new_sched,
        'repair_notes' => $new_notes,
        'repair_image_url' => $repair_image_url,
        'supabase_synced' => $supabase_sync_success
    ]);

} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode([
        'success' => false,
        'error' => $e->getMessage()
    ]);
}
