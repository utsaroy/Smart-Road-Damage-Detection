<?php
/**
 * REST API: Get Hazard Reports (Powered by Supabase Cloud Database)
 * Retrieves real-time mobile captures uploaded by all users across Bangladesh
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');

require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../includes/geo_helper.php';

try {
    $db = Database::getConnection();

    $status_filter = strtolower(trim($_GET['status'] ?? 'all'));
    $severity_filter = strtoupper(trim($_GET['severity'] ?? 'ALL'));
    $division_filter = trim($_GET['division'] ?? 'all');
    $district_filter = trim($_GET['district'] ?? 'all');
    $upazilla_filter = trim($_GET['upazilla'] ?? 'all');
    $search = trim($_GET['search'] ?? '');

    $fast_mode = isset($_GET['fast']) && $_GET['fast'] === '1';
    $supabase_reports = [];
    $fetch_error = null;

    // 1. Fetch from Supabase REST API (skipped in fast mode for instant local SQLite response)
    if (!$fast_mode) {
        $ch = curl_init();
        $supabase_api_url = SUPABASE_URL . '/rest/v1/damage_reports?select=*&order=created_at.desc';
        
        curl_setopt($ch, CURLOPT_URL, $supabase_api_url);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_TIMEOUT, 6);
        curl_setopt($ch, CURLOPT_HTTPHEADER, [
            'apikey: ' . SUPABASE_ANON_KEY,
            'Authorization: Bearer ' . SUPABASE_ANON_KEY
        ]);
        curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);
        
        $response = curl_exec($ch);
        $curl_err = curl_error($ch);
        $http_code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if (!$curl_err && $http_code >= 200 && $http_code < 300 && !empty($response)) {
            $supabase_reports = json_decode($response, true) ?: [];
        } else {
            $fetch_error = $curl_err ?: ("HTTP " . $http_code);
        }
    }

    // 2. Sync Supabase records into local SQLite database for persistence & authority actions
    if (!empty($supabase_reports) && is_array($supabase_reports)) {
        $upsert_stmt = $db->prepare("
            INSERT INTO pothole_reports (
                id, title, severity, status, latitude, longitude, road_name,
                division, district, upazilla,
                confidence, defects_count, hazards_breakdown, image_url,
                user_id, user_name, device_model, reported_at,
                damage_type, address, damage_area_sqm, crack_width_mm, estimated_depth_cm,
                priority_score, verification_count, resolve_votes_count, is_false_detection, depth_map_url
            ) VALUES (
                :id, :title, :severity, :status, :latitude, :longitude, :road_name,
                :division, :district, :upazilla,
                :confidence, :defects_count, :hazards_breakdown, :image_url,
                :user_id, :user_name, :device_model, :reported_at,
                :damage_type, :address, :damage_area_sqm, :crack_width_mm, :estimated_depth_cm,
                :priority_score, :verification_count, :resolve_votes_count, :is_false_detection, :depth_map_url
            )
            ON CONFLICT(id) DO UPDATE SET
                title = excluded.title,
                severity = excluded.severity,
                latitude = excluded.latitude,
                longitude = excluded.longitude,
                road_name = excluded.road_name,
                division = excluded.division,
                district = excluded.district,
                upazilla = excluded.upazilla,
                confidence = excluded.confidence,
                defects_count = excluded.defects_count,
                hazards_breakdown = excluded.hazards_breakdown,
                image_url = excluded.image_url,
                user_id = excluded.user_id,
                user_name = excluded.user_name,
                reported_at = excluded.reported_at,
                damage_type = excluded.damage_type,
                address = excluded.address,
                damage_area_sqm = excluded.damage_area_sqm,
                crack_width_mm = excluded.crack_width_mm,
                estimated_depth_cm = excluded.estimated_depth_cm,
                priority_score = excluded.priority_score,
                verification_count = excluded.verification_count,
                resolve_votes_count = excluded.resolve_votes_count,
                is_false_detection = excluded.is_false_detection,
                depth_map_url = excluded.depth_map_url
        ");

        foreach ($supabase_reports as $sr) {
            $rep_id = $sr['id'] ?? ('RPT-' . time());
            $damage_type = $sr['damage_type'] ?? 'Pothole';
            $title = $damage_type ?: 'Pothole Defect';
            $sev = strtoupper($sr['severity'] ?? 'HIGH');
            $st = strtolower($sr['status'] ?? 'detected');
            $lat = floatval($sr['latitude'] ?? 22.8985);
            $lng = floatval($sr['longitude'] ?? 89.5003);
            $address = trim($sr['address'] ?? '');
            $road = !empty($sr['road_name']) ? $sr['road_name'] : (!empty($address) ? $address : 'OpenStreetMap Survey Route');
            $conf = floatval($sr['confidence_score'] ?? 0.65);

            $dmg_area = floatval($sr['damage_area_sq_m'] ?? $sr['damage_area_sqm'] ?? 0.0);
            $crack_width = floatval($sr['crack_width_mm'] ?? 0.0);
            $est_depth = floatval($sr['estimated_depth_cm'] ?? 0.0);
            
            $dets = $sr['detections'] ?? [];
            if (is_string($dets)) {
                $dets = json_decode($dets, true) ?: [];
            }
            $def_count = !empty($dets) ? count($dets) : 1;
            
            // Format breakdown
            $breakdown = [];
            foreach ($dets as $idx => $d) {
                $lbl = $d['label'] ?? 'Pothole';
                $box = $d['box'] ?? null;
                if (!$box && isset($d['top'], $d['left'], $d['width'], $d['height'])) {
                    $box = [$d['top'], $d['left'], $d['top'] + $d['height'], $d['left'] + $d['width']];
                }
                $coverage = isset($d['width'], $d['height']) ? round($d['width'] * $d['height'] * 100, 1) : 3.5;
                $c_score = isset($d['confidence']) ? round($d['confidence'] * 100) : round($conf * 100);
                $d_depth = isset($d['depthCm']) ? floatval($d['depthCm']) : (isset($d['depth_cm']) ? floatval($d['depth_cm']) : null);
                if ($d_depth !== null && $d_depth > 0 && $est_depth <= 0) {
                    $est_depth = max($est_depth, $d_depth);
                }

                $item = [
                    'id' => $idx + 1,
                    'type' => $lbl,
                    'surface_coverage' => $coverage,
                    'confidence' => $c_score,
                    'box' => $box
                ];
                if ($d_depth !== null && $d_depth > 0) {
                    $item['depthCm'] = $d_depth;
                }
                $breakdown[] = $item;
            }

            $img = $sr['image_url'] ?? '';
            $uid = $sr['user_id'] ?? 'citizen';
            $uname = $sr['reported_by'] ?? 'Citizen User';
            $dev = 'Android YOLOv8 Mobile';
            $created = $sr['created_at'] ?? date('Y-m-d H:i:s');

            $geoLoc = BangladeshGeo::resolveLocation($lat, $lng, $road);

            $upsert_stmt->execute([
                ':id' => $rep_id,
                ':title' => $title,
                ':severity' => $sev,
                ':status' => $st,
                ':latitude' => $lat,
                ':longitude' => $lng,
                ':road_name' => $road,
                ':division' => $geoLoc['division'],
                ':district' => $geoLoc['district'],
                ':upazilla' => $geoLoc['upazilla'],
                ':confidence' => $conf,
                ':defects_count' => $def_count,
                ':hazards_breakdown' => json_encode($breakdown),
                ':image_url' => $img,
                ':user_id' => $uid,
                ':user_name' => $uname,
                ':device_model' => $dev,
                ':reported_at' => $created,
                ':damage_type' => $damage_type,
                ':address' => $address,
                ':damage_area_sqm' => $dmg_area,
                ':crack_width_mm' => $crack_width,
                ':estimated_depth_cm' => $est_depth,
                ':priority_score' => floatval($sr['priority_score'] ?? 0.0),
                ':verification_count' => intval($sr['verification_count'] ?? 0),
                ':resolve_votes_count' => intval($sr['resolve_votes_count'] ?? 0),
                ':is_false_detection' => !empty($sr['is_false_detection']) ? 1 : 0,
                ':depth_map_url' => $sr['depth_map_url'] ?? null
            ]);
        }

        // Purge any dummy or removed records so dashboard shows ONLY real user uploads
        $valid_ids = array_filter(array_map(function($x) { return $x['id'] ?? null; }, $supabase_reports));
        if (!empty($valid_ids)) {
            $in_placeholders = implode(',', array_fill(0, count($valid_ids), '?'));
            $clean_stmt = $db->prepare("DELETE FROM pothole_reports WHERE id NOT IN ($in_placeholders)");
            $clean_stmt->execute(array_values($valid_ids));
        }
    } else {
        // Also ensure dummy test records are removed even if offline
        $db->exec("DELETE FROM pothole_reports WHERE id IN ('RPT-DHAKA-MIRPUR-001', 'RPT-APP-USER-002', 'RPT-APP-USER-003', 'RPT-APP-USER-004', 'RPT-1792217799588')");
    }

    // 3. Query merged database from SQLite (which now has all Supabase records + authority notes)
    $conditions = [];
    $params = [];

    if ($status_filter !== 'all' && !empty($status_filter)) {
        if ($status_filter === 'reported' || $status_filter === 'detected') {
            $conditions[] = "LOWER(status) IN ('reported', 'detected')";
        } elseif ($status_filter === 'assigned' || $status_filter === 'in_progress') {
            $conditions[] = "LOWER(status) IN ('assigned', 'in_progress', 'under_repair')";
        } elseif ($status_filter === 'resolved' || $status_filter === 'verified') {
            $conditions[] = "LOWER(status) IN ('resolved', 'verified')";
        } else {
            $conditions[] = "LOWER(status) = :status";
            $params[':status'] = $status_filter;
        }
    }

    if ($severity_filter !== 'ALL' && !empty($severity_filter)) {
        $conditions[] = "UPPER(severity) = :severity";
        $params[':severity'] = $severity_filter;
    }

    if ($division_filter !== 'all' && !empty($division_filter)) {
        $conditions[] = "LOWER(division) = :division";
        $params[':division'] = strtolower($division_filter);
    }

    if ($district_filter !== 'all' && !empty($district_filter)) {
        $conditions[] = "LOWER(district) = :district";
        $params[':district'] = strtolower($district_filter);
    }

    if ($upazilla_filter !== 'all' && !empty($upazilla_filter)) {
        $conditions[] = "LOWER(upazilla) = :upazilla";
        $params[':upazilla'] = strtolower($upazilla_filter);
    }

    if (!empty($search)) {
        $conditions[] = "(id LIKE :search OR title LIKE :search OR road_name LIKE :search OR user_name LIKE :search OR upazilla LIKE :search OR district LIKE :search)";
        $params[':search'] = '%' . $search . '%';
    }

    $where_sql = !empty($conditions) ? 'WHERE ' . implode(' AND ', $conditions) : '';
    $sql = "SELECT * FROM pothole_reports {$where_sql} ORDER BY reported_at DESC";

    $stmt = $db->prepare($sql);
    foreach ($params as $k => $v) {
        $stmt->bindValue($k, $v);
    }
    $stmt->execute();
    $reports = $stmt->fetchAll();

    // Format output
    $formatted = array_map(function($r) {
        if (!empty($r['hazards_breakdown']) && is_string($r['hazards_breakdown'])) {
            $r['hazards_breakdown'] = json_decode($r['hazards_breakdown'], true);
        }
        $r['latitude'] = floatval($r['latitude']);
        $r['longitude'] = floatval($r['longitude']);
        $r['confidence_pct'] = round(floatval($r['confidence']) * 100, 1);
        $r['damage_area_sqm'] = floatval($r['damage_area_sqm'] ?? 0);
        $r['damage_area_sq_m'] = $r['damage_area_sqm'];
        $r['crack_width_mm'] = floatval($r['crack_width_mm'] ?? 0);
        $r['estimated_depth_cm'] = floatval($r['estimated_depth_cm'] ?? 0);
        $r['priority_score'] = floatval($r['priority_score'] ?? 0);
        $r['verification_count'] = intval($r['verification_count'] ?? 0);
        $r['resolve_votes_count'] = intval($r['resolve_votes_count'] ?? 0);
        $r['is_false_detection'] = intval($r['is_false_detection'] ?? 0);
        $r['division'] = !empty($r['division']) ? $r['division'] : 'Khulna';
        $r['district'] = !empty($r['district']) ? $r['district'] : 'Khulna';
        $r['upazilla'] = !empty($r['upazilla']) ? $r['upazilla'] : 'Khan Jahan Ali';
        return $r;
    }, $reports);

    // Compute summary stats (try Supabase view_authority_kpis first, fallback to SQLite)
    $stats_stmt = $db->query("
        SELECT 
            COUNT(*) as total_count,
            COUNT(CASE WHEN UPPER(severity) IN ('HIGH', 'CRITICAL') THEN 1 END) as high_severity_count,
            COUNT(CASE WHEN LOWER(status) IN ('reported', 'detected', 'pending') THEN 1 END) as pending_count,
            COUNT(CASE WHEN LOWER(status) IN ('assigned', 'in_progress', 'under_repair', 'investigating', 'repair_submitted') THEN 1 END) as in_progress_count,
            COUNT(CASE WHEN LOWER(status) IN ('resolved', 'verified', 'verified_repaired') THEN 1 END) as resolved_count,
            COUNT(DISTINCT user_name) as total_users_count,
            AVG(confidence) as avg_confidence
        FROM pothole_reports
        WHERE COALESCE(is_false_detection, 0) = 0 AND LOWER(status) != 'rejected'
    ");
    $stats = $stats_stmt->fetch() ?: [];

    $kpiPayload = [
        'total' => intval($stats['total_count'] ?? count($formatted)),
        'high_severity' => intval($stats['high_severity_count'] ?? 0),
        'pending' => intval($stats['pending_count'] ?? 0),
        'in_progress' => intval($stats['in_progress_count'] ?? 0),
        'resolved' => intval($stats['resolved_count'] ?? 0),
        'total_users' => max(1, intval($stats['total_users_count'] ?? 1)),
        'avg_confidence' => round(floatval($stats['avg_confidence'] ?? 0) * 100, 1)
    ];

    // Optional enrichment from Supabase view_authority_kpis if available (skipped in fast mode)
    if (!$fast_mode) {
        require_once __DIR__ . '/../includes/supabase_helper.php';
        $viewRes = SupabaseHelper::get('view_authority_kpis?select=*&limit=1');
        if ($viewRes['ok'] && !empty($viewRes['data'][0])) {
            $vk = $viewRes['data'][0];
            if (isset($vk['total_hazards'])) $kpiPayload['total'] = intval($vk['total_hazards']);
            if (isset($vk['critical_high_count'])) $kpiPayload['high_severity'] = intval($vk['critical_high_count']);
            if (isset($vk['pending_count'])) $kpiPayload['pending'] = intval($vk['pending_count']);
            if (isset($vk['under_repair_count'])) $kpiPayload['in_progress'] = intval($vk['under_repair_count']);
            if (isset($vk['resolved_count'])) $kpiPayload['resolved'] = intval($vk['resolved_count']);
            if (isset($vk['total_active_users'])) $kpiPayload['total_users'] = intval($vk['total_active_users']);
            if (isset($vk['avg_ai_confidence'])) {
                $avgC = floatval($vk['avg_ai_confidence']);
                $kpiPayload['avg_confidence'] = $avgC <= 1 ? round($avgC * 100, 1) : round($avgC, 1);
            }
        }
    }

    echo json_encode([
        'success' => true,
        'source' => !empty($supabase_reports) ? 'supabase_cloud' : 'local_cache',
        'stats' => $kpiPayload,
        'count' => count($formatted),
        'data' => $formatted
    ]);

} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode([
        'success' => false,
        'error' => $e->getMessage()
    ]);
}
