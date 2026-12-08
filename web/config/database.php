<?php
/**
 * Authority Database Connection & Schema
 * Stores ONLY real/valid data submitted by Android app users
 */

require_once __DIR__ . '/config.php';

class Database {
    private static ?PDO $pdo = null;

    public static function getConnection(): PDO {
        if (self::$pdo !== null) {
            return self::$pdo;
        }

        try {
            self::$pdo = new PDO("sqlite:" . DB_FILE, null, null, [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC
            ]);

            self::initDatabase(self::$pdo);
            return self::$pdo;
        } catch (Throwable $e) {
            throw new Exception("Database Connection Error: " . $e->getMessage());
        }
    }

    private static function initDatabase(PDO $pdo): void {
        $sql = "
        CREATE TABLE IF NOT EXISTS pothole_reports (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            severity TEXT NOT NULL DEFAULT 'HIGH',
            status TEXT NOT NULL DEFAULT 'reported',
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            road_name TEXT,
            district TEXT,
            landmark TEXT,
            confidence REAL DEFAULT 0.0,
            defects_count INTEGER DEFAULT 1,
            hazards_breakdown TEXT,
            image_url TEXT,
            repair_image_url TEXT,
            model_name TEXT DEFAULT 'best.tflite',
            inference_time_ms INTEGER DEFAULT 0,
            detection_source TEXT DEFAULT 'android_ai_scanner',
            user_id TEXT DEFAULT 'app_user',
            user_name TEXT DEFAULT 'App User',
            user_phone TEXT,
            device_model TEXT DEFAULT 'Android Device',
            assigned_crew TEXT,
            scheduled_repair_date TEXT,
            repair_cost REAL DEFAULT 0.0,
            repair_notes TEXT,
            reported_at DATETIME DEFAULT CURRENT_TIMESTAMP,
            updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        ";
        $pdo->exec($sql);

        // Safe column additions for sorok_surokkha Android Flutter app schema alignment
        $cols = [
            "damage_type TEXT DEFAULT 'Pothole'",
            "address TEXT",
            "damage_area_sqm REAL DEFAULT 0.0",
            "crack_width_mm REAL DEFAULT 0.0",
            "estimated_depth_cm REAL DEFAULT 0.0",
            "bbox_left REAL",
            "bbox_top REAL",
            "bbox_right REAL",
            "bbox_bottom REAL",
            "image_width INTEGER",
            "image_height INTEGER",
            "detections_json TEXT",
            "division TEXT",
            "upazilla TEXT",
            "user_name TEXT DEFAULT 'App User'",
            "device_model TEXT DEFAULT 'Android Device'",
            "assigned_crew_id TEXT",
            "assigned_at DATETIME",
            "repair_completed_at DATETIME",
            "verified_by_id TEXT",
            "verified_by_name TEXT",
            "verified_at DATETIME",
            "verified_notes TEXT",
            "priority_score REAL DEFAULT 0.0",
            "depth_map_url TEXT",
            "verification_count INTEGER DEFAULT 0",
            "resolve_votes_count INTEGER DEFAULT 0",
            "is_false_detection INTEGER DEFAULT 0",
            "engineer_notes TEXT",
            "priority_level TEXT DEFAULT 'Normal'",
            "materials_used TEXT",
            "repair_cost_bdt REAL DEFAULT 0.0",
            "rework_remarks TEXT"
        ];
        foreach ($cols as $col) {
            try { $pdo->exec("ALTER TABLE pothole_reports ADD COLUMN {$col}"); } catch (Throwable $e) {}
        }

        // Repair Dispatches table (aligned with Supabase repair_dispatches)
        $pdo->exec("
        CREATE TABLE IF NOT EXISTS repair_dispatches (
            id TEXT PRIMARY KEY,
            report_id TEXT NOT NULL,
            assigned_crew_id TEXT,
            scheduled_date TEXT,
            status TEXT DEFAULT 'assigned',
            priority_level TEXT DEFAULT 'Normal',
            engineer_instructions TEXT,
            assigned_at DATETIME DEFAULT CURRENT_TIMESTAMP,
            started_at DATETIME,
            completed_at DATETIME
        );");

        // Repair Proofs table (aligned with Supabase repair_proofs)
        $pdo->exec("
        CREATE TABLE IF NOT EXISTS repair_proofs (
            id TEXT PRIMARY KEY,
            dispatch_id TEXT,
            report_id TEXT NOT NULL,
            crew_id TEXT,
            before_image_url TEXT,
            after_image_url TEXT,
            materials_used TEXT,
            repair_cost_bdt REAL DEFAULT 0.0,
            crew_notes TEXT,
            submitted_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );");

        // Engineer Verifications table (aligned with Supabase engineer_verifications)
        $pdo->exec("
        CREATE TABLE IF NOT EXISTS engineer_verifications (
            id TEXT PRIMARY KEY,
            report_id TEXT NOT NULL,
            proof_id TEXT,
            engineer_id TEXT,
            status TEXT NOT NULL,
            engineer_remarks TEXT,
            verified_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );");

        // Users & Crews authentication table
        $sqlUsers = "
        CREATE TABLE IF NOT EXISTS users (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            email TEXT UNIQUE NOT NULL,
            password_hash TEXT NOT NULL,
            role TEXT NOT NULL DEFAULT 'crew',
            division TEXT,
            district TEXT,
            upazilla TEXT,
            phone TEXT,
            team_name TEXT,
            avatar_url TEXT,
            request_id TEXT,
            amieb_number TEXT,
            license_pdf_url TEXT,
            reviewed_at DATETIME,
            reviewed_by TEXT,
            status TEXT NOT NULL DEFAULT 'active',
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );";
        $pdo->exec($sqlUsers);
        $userCols = [
            "avatar_url TEXT",
            "request_id TEXT",
            "amieb_number TEXT",
            "license_pdf_url TEXT",
            "reviewed_at DATETIME",
            "reviewed_by TEXT"
        ];
        foreach ($userCols as $uCol) {
            try { $pdo->exec("ALTER TABLE users ADD COLUMN {$uCol}"); } catch (Throwable $e) {}
        }

        // Ensure default Central Admin exists if no admin user is present
        $adminCount = (int)$pdo->query("SELECT COUNT(*) FROM users WHERE role = 'admin'")->fetchColumn();
        if ($adminCount === 0) {
            $adminStmt = $pdo->prepare("
                INSERT OR IGNORE INTO users (id, name, email, password_hash, role, division, district, upazilla, phone, team_name, status)
                VALUES (:id, :name, :email, :password_hash, 'admin', 'Dhaka', 'Dhaka', 'National HQ', '+880 1700-000001', 'Central Admin Directorate', 'active')
            ");
            $adminStmt->execute([
                ':id' => 'USR-ADMIN-001',
                ':name' => 'Central Admin',
                ':email' => 'admin@amarpath.gov.bd',
                ':password_hash' => password_hash('admin123', PASSWORD_DEFAULT)
            ]);
        }
    }
}
