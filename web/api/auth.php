<?php
/**
 * REST API: Authentication (Login, Register, Logout, Profile)
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    exit;
}

require_once __DIR__ . '/../includes/auth.php';

$action = $_GET['action'] ?? $_POST['action'] ?? 'login';

try {
    $db = Database::getConnection();

    if ($action === 'login') {
        $email = trim($_POST['email'] ?? '');
        $password = trim($_POST['password'] ?? '');

        if (empty($email) || empty($password)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Email/Username and Password are required.']);
            exit;
        }

        $stmt = $db->prepare("
            SELECT * FROM users
            WHERE (
                LOWER(email) = LOWER(:ident)
                OR LOWER(id) = LOWER(:ident)
                OR LOWER(name) = LOWER(:ident)
                OR (instr(email, '@') > 1 AND LOWER(substr(email, 1, instr(email, '@') - 1)) = LOWER(:ident))
              )
            ORDER BY CASE
                WHEN LOWER(email) = LOWER(:ident) THEN 0
                WHEN LOWER(id) = LOWER(:ident) THEN 1
                ELSE 2
            END
            LIMIT 10
        ");
        $stmt->execute([':ident' => $email]);
        $candidates = $stmt->fetchAll();

        $user = null;
        foreach ($candidates as $candidate) {
            if (password_verify($password, $candidate['password_hash'])) {
                $user = $candidate;
                break;
            }
        }

        if (!$user) {
            http_response_code(401);
            echo json_encode(['success' => false, 'error' => 'Invalid email/username or password.']);
            exit;
        }

        $userStatus = strtolower(trim($user['status'] ?? 'active'));
        if ($userStatus === 'pending') {
            http_response_code(403);
            echo json_encode([
                'success' => false,
                'status_code' => 'pending',
                'request_id' => $user['request_id'] ?? '',
                'error' => 'Your account request (ID: #' . ($user['request_id'] ?? '----') . ') is pending Central Admin approval.'
            ]);
            exit;
        }
        if ($userStatus === 'declined' || $userStatus === 'rejected') {
            http_response_code(403);
            echo json_encode([
                'success' => false,
                'status_code' => 'declined',
                'error' => 'Your account request was declined by the Central Admin.'
            ]);
            exit;
        }
        if ($userStatus !== 'active') {
            http_response_code(403);
            echo json_encode([
                'success' => false,
                'error' => 'This account is not active.'
            ]);
            exit;
        }

        Auth::login($user);

        $redirect = ($user['role'] === 'crew') ? 'crew_dashboard.php' : 'index.php';

        echo json_encode([
            'success' => true,
            'message' => 'Login successful',
            'user' => [
                'id' => $user['id'],
                'name' => $user['name'],
                'email' => $user['email'],
                'role' => $user['role'],
                'division' => $user['division'],
                'district' => $user['district'],
                'upazilla' => $user['upazilla'],
                'team_name' => $user['team_name']
            ],
            'redirect' => $redirect
        ]);
        exit;
    }

    if ($action === 'register') {
        $name = trim($_POST['name'] ?? '');
        $email = trim($_POST['email'] ?? '');
        $password = trim($_POST['password'] ?? '');
        $role = trim($_POST['role'] ?? 'crew');
        $phone = trim($_POST['phone'] ?? '');
        $division = trim($_POST['division'] ?? '');
        $district = trim($_POST['district'] ?? '');
        $upazilla = trim($_POST['upazilla'] ?? '');
        $team_name = trim($_POST['team_name'] ?? '');
        $amieb_number = strtoupper(trim($_POST['amieb_number'] ?? ''));

        if (empty($name) || empty($email) || empty($password)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Name, email and password are required.']);
            exit;
        }

        if (!in_array($role, ['authority', 'crew'])) {
            $role = 'crew';
        }

        if ($role === 'crew' && (empty($upazilla) || empty($district))) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Construction crews must select their assigned Upazilla and District.']);
            exit;
        }

        if (!preg_match('/^[A-Z]\/\d{5}$/', $amieb_number)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Valid AMIEB Number in format A/12345 is required.']);
            exit;
        }

        if (!isset($_FILES['license_pdf']) || $_FILES['license_pdf']['error'] !== UPLOAD_ERR_OK) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Please upload a valid Licence PDF file.']);
            exit;
        }

        if ($_FILES['license_pdf']['size'] > 10 * 1024 * 1024) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Licence PDF must be 10MB or smaller.']);
            exit;
        }

        $tmpPdf = $_FILES['license_pdf']['tmp_name'];
        $origName = $_FILES['license_pdf']['name'] ?? '';
        $ext = strtolower(pathinfo($origName, PATHINFO_EXTENSION));
        $headBytes = @file_get_contents($tmpPdf, false, null, 0, 5);
        if ($ext !== 'pdf' || $headBytes !== '%PDF-') {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Uploaded file must be a valid PDF document (.pdf).']);
            exit;
        }

        // Check if email already taken
        $check = $db->prepare("SELECT id FROM users WHERE LOWER(email) = LOWER(:email)");
        $check->execute([':email' => $email]);
        if ($check->fetch()) {
            http_response_code(409);
            echo json_encode(['success' => false, 'error' => 'An account with this email address already exists.']);
            exit;
        }

        $licenseDir = __DIR__ . '/../uploads/licenses';
        if (!is_dir($licenseDir)) {
            mkdir($licenseDir, 0775, true);
        }
        $pdfFileName = 'license_' . date('Ymd_His') . '_' . bin2hex(random_bytes(4)) . '.pdf';
        if (!move_uploaded_file($tmpPdf, $licenseDir . '/' . $pdfFileName)) {
            http_response_code(500);
            echo json_encode(['success' => false, 'error' => 'Could not save uploaded Licence PDF.']);
            exit;
        }
        $license_pdf_url = 'uploads/licenses/' . $pdfFileName;

        // Generate unique 4-digit Request ID
        $request_id = '';
        for ($attempt = 0; $attempt < 30; $attempt++) {
            $candidateReqId = (string)random_int(1000, 9999);
            $chkReq = $db->prepare("SELECT id FROM users WHERE request_id = :rid LIMIT 1");
            $chkReq->execute([':rid' => $candidateReqId]);
            if (!$chkReq->fetch()) {
                $request_id = $candidateReqId;
                break;
            }
        }
        if ($request_id === '') {
            $request_id = (string)random_int(1000, 9999);
        }

        $id = ($role === 'authority') ? 'USR-AUTH-' . strtoupper(substr(uniqid(), -6)) : 'USR-CREW-' . strtoupper(substr(uniqid(), -6));
        $hash = password_hash($password, PASSWORD_DEFAULT);

        if (empty($team_name)) {
            $team_name = ($role === 'crew') ? "{$upazilla} Road Repair Unit" : "Roads & Highways Department";
        }

        $stmt = $db->prepare("
            INSERT INTO users (id, name, email, password_hash, role, division, district, upazilla, phone, team_name, request_id, amieb_number, license_pdf_url, status)
            VALUES (:id, :name, :email, :password_hash, :role, :division, :district, :upazilla, :phone, :team_name, :request_id, :amieb_number, :license_pdf_url, 'pending')
        ");
        $stmt->execute([
            ':id' => $id,
            ':name' => $name,
            ':email' => $email,
            ':password_hash' => $hash,
            ':role' => $role,
            ':division' => $division,
            ':district' => $district,
            ':upazilla' => $upazilla,
            ':phone' => $phone,
            ':team_name' => $team_name,
            ':request_id' => $request_id,
            ':amieb_number' => $amieb_number,
            ':license_pdf_url' => $license_pdf_url
        ]);

        $newUser = [
            'id' => $id,
            'request_id' => $request_id,
            'name' => $name,
            'email' => $email,
            'role' => $role,
            'division' => $division,
            'district' => $district,
            'upazilla' => $upazilla,
            'phone' => $phone,
            'team_name' => $team_name,
            'amieb_number' => $amieb_number,
            'license_pdf_url' => $license_pdf_url,
            'status' => 'pending'
        ];

        // Sync user signup info directly to Supabase Cloud Database & Auth
        try {
            $supaPayload = [
                'email' => $email,
                'password' => $password,
                'data' => [
                    'full_name' => $name,
                    'role' => $role,
                    'phone' => $phone,
                    'team_name' => $team_name,
                    'division' => $division,
                    'district' => $district,
                    'upazilla' => $upazilla
                ]
            ];

            $ch = curl_init(SUPABASE_URL . '/auth/v1/signup');
            curl_setopt($ch, CURLOPT_POST, true);
            curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($supaPayload));
            curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
            curl_setopt($ch, CURLOPT_TIMEOUT, 4);
            curl_setopt($ch, CURLOPT_HTTPHEADER, [
                'apikey: ' . SUPABASE_ANON_KEY,
                'Authorization: Bearer ' . SUPABASE_ANON_KEY,
                'Content-Type: application/json'
            ]);
            curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);
            $supaRes = curl_exec($ch);
            $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
            curl_close($ch);

            if ($httpCode >= 200 && $httpCode < 300 && !empty($supaRes)) {
                $supaData = json_decode($supaRes, true);
                $supaUid = $supaData['user']['id'] ?? null;
                if ($supaUid) {
                    // Update role in profiles table in Supabase
                    $ch2 = curl_init(SUPABASE_URL . '/rest/v1/profiles?id=eq.' . urlencode($supaUid));
                    curl_setopt($ch2, CURLOPT_CUSTOMREQUEST, 'PATCH');
                    curl_setopt($ch2, CURLOPT_POSTFIELDS, json_encode(['role' => $role, 'full_name' => $name]));
                    curl_setopt($ch2, CURLOPT_RETURNTRANSFER, true);
                    curl_setopt($ch2, CURLOPT_TIMEOUT, 3);
                    curl_setopt($ch2, CURLOPT_HTTPHEADER, [
                        'apikey: ' . SUPABASE_ANON_KEY,
                        'Authorization: Bearer ' . SUPABASE_ANON_KEY,
                        'Content-Type: application/json'
                    ]);
                    curl_setopt($ch2, CURLOPT_SSL_VERIFYPEER, false);
                    curl_exec($ch2);
                    curl_close($ch2);
                }
            }
        } catch (Throwable $st) {
            // Log warning but allow registration to complete smoothly
            error_log('Supabase signup sync notice: ' . $st->getMessage());
        }

        echo json_encode([
            'success' => true,
            'pending' => true,
            'request_id' => $request_id,
            'message' => 'Application submitted successfully! Request ID #' . $request_id . ' is pending Central Admin approval.',
            'user' => $newUser
        ]);
        exit;
    }

    if ($action === 'logout') {
        Auth::logout();
        echo json_encode(['success' => true, 'redirect' => 'login.php']);
        exit;
    }

    if ($action === 'me') {
        if (Auth::check()) {
            echo json_encode(['success' => true, 'logged_in' => true, 'user' => Auth::user()]);
        } else {
            echo json_encode(['success' => true, 'logged_in' => false]);
        }
        exit;
    }

    if ($action === 'update_profile') {
        if (!Auth::check()) {
            http_response_code(401);
            echo json_encode(['success' => false, 'error' => 'Authentication required.']);
            exit;
        }
        $sessionUser = Auth::user();
        $uid = $sessionUser['id'];

        $name = trim($_POST['name'] ?? '');
        $phone = trim($_POST['phone'] ?? '');
        $division = trim($_POST['division'] ?? '');
        $district = trim($_POST['district'] ?? '');
        $upazilla = trim($_POST['upazilla'] ?? '');
        $teamName = trim($_POST['team_name'] ?? ($sessionUser['team_name'] ?? ''));
        $newPassword = $_POST['new_password'] ?? '';
        $removeAvatar = ($_POST['remove_avatar'] ?? '0') === '1';

        if (empty($name)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'error' => 'Full name is required.']);
            exit;
        }

        // Handle optional profile picture upload
        $avatarUrl = $sessionUser['avatar_url'] ?? '';
        if (isset($_FILES['avatar']) && $_FILES['avatar']['error'] !== UPLOAD_ERR_NO_FILE) {
            if ($_FILES['avatar']['error'] !== UPLOAD_ERR_OK) {
                http_response_code(400);
                echo json_encode(['success' => false, 'error' => 'Failed to upload profile picture.']);
                exit;
            }
            if ($_FILES['avatar']['size'] > 3 * 1024 * 1024) {
                http_response_code(400);
                echo json_encode(['success' => false, 'error' => 'Profile picture must be 3MB or smaller.']);
                exit;
            }
            $tmpPath = $_FILES['avatar']['tmp_name'];
            $imgInfo = @getimagesize($tmpPath);
            $mime = $imgInfo['mime'] ?? '';
            $mimeMap = [
                'image/jpeg' => 'jpg',
                'image/png' => 'png',
                'image/webp' => 'webp',
                'image/gif' => 'gif',
            ];
            if (!isset($mimeMap[$mime])) {
                http_response_code(400);
                echo json_encode(['success' => false, 'error' => 'Invalid image format. Please use JPG, PNG, WebP, or GIF.']);
                exit;
            }
            $avatarDir = __DIR__ . '/../uploads/avatars';
            if (!is_dir($avatarDir)) {
                mkdir($avatarDir, 0775, true);
            }
            $safeUid = preg_replace('/[^a-zA-Z0-9_-]/', '_', $uid);
            $fileName = 'avatar_' . $safeUid . '_' . time() . '.' . $mimeMap[$mime];
            if (!move_uploaded_file($tmpPath, $avatarDir . '/' . $fileName)) {
                http_response_code(500);
                echo json_encode(['success' => false, 'error' => 'Could not save uploaded profile picture.']);
                exit;
            }
            $avatarUrl = 'uploads/avatars/' . $fileName;
        } elseif ($removeAvatar) {
            $avatarUrl = '';
        }

        if (!empty($newPassword)) {
            if (strlen($newPassword) < 6) {
                http_response_code(400);
                echo json_encode(['success' => false, 'error' => 'New password must be at least 6 characters.']);
                exit;
            }
            $hash = password_hash($newPassword, PASSWORD_BCRYPT);
            $stmt = $db->prepare("UPDATE users SET name = :name, phone = :phone, division = :division, district = :district, upazilla = :upazilla, team_name = :team_name, avatar_url = :avatar_url, password_hash = :hash WHERE id = :id");
            $stmt->execute([
                ':name' => $name, ':phone' => $phone, ':division' => $division,
                ':district' => $district, ':upazilla' => $upazilla, ':team_name' => $teamName,
                ':avatar_url' => $avatarUrl, ':hash' => $hash, ':id' => $uid
            ]);
        } else {
            $stmt = $db->prepare("UPDATE users SET name = :name, phone = :phone, division = :division, district = :district, upazilla = :upazilla, team_name = :team_name, avatar_url = :avatar_url WHERE id = :id");
            $stmt->execute([
                ':name' => $name, ':phone' => $phone, ':division' => $division,
                ':district' => $district, ':upazilla' => $upazilla, ':team_name' => $teamName,
                ':avatar_url' => $avatarUrl, ':id' => $uid
            ]);
        }

        $sel = $db->prepare("SELECT * FROM users WHERE id = :id LIMIT 1");
        $sel->execute([':id' => $uid]);
        $updated = $sel->fetch();
        if ($updated) {
            Auth::login($updated);
        }

        echo json_encode([
            'success' => true,
            'message' => 'Profile updated successfully.',
            'user' => Auth::user()
        ]);
        exit;
    }

    http_response_code(400);
    echo json_encode(['success' => false, 'error' => 'Unknown action.']);

} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode(['success' => false, 'error' => $e->getMessage()]);
}
