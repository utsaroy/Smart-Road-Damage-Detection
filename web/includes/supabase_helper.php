<?php
/**
 * Supabase REST & Storage Helper
 * Bridges PHP APIs with Supabase PostgreSQL tables/views and 'road-hazards' bucket.
 */

require_once __DIR__ . '/../config/config.php';

class SupabaseHelper {
    public static function request(string $method, string $path, ?array $body = null, array $extraHeaders = []): array {
        $url = SUPABASE_URL . '/rest/v1/' . ltrim($path, '/');
        $ch = curl_init($url);
        $headers = array_merge([
            'apikey: ' . SUPABASE_ANON_KEY,
            'Authorization: Bearer ' . SUPABASE_ANON_KEY,
            'Content-Type: application/json',
            'Prefer: return=representation'
        ], $extraHeaders);

        curl_setopt($ch, CURLOPT_CUSTOMREQUEST, strtoupper($method));
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
        curl_setopt($ch, CURLOPT_TIMEOUT, 6);
        curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);

        if ($body !== null) {
            curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($body));
        }

        $resp = curl_exec($ch);
        $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        curl_close($ch);

        if ($err || $code < 200 || $code >= 300) {
            return ['ok' => false, 'code' => $code, 'error' => $err ?: $resp, 'data' => null];
        }
        return ['ok' => true, 'code' => $code, 'error' => null, 'data' => json_decode($resp, true)];
    }

    public static function get(string $path): array {
        return self::request('GET', $path);
    }

    public static function insert(string $table, array $row): array {
        return self::request('POST', $table, $row);
    }

    public static function patch(string $tableWithFilter, array $fields): array {
        return self::request('PATCH', $tableWithFilter, $fields);
    }

    public static function uploadToBucket(string $localFilePath, string $objectPath, string $mimeType = 'image/jpeg'): ?string {
        if (!file_exists($localFilePath)) return null;
        $url = SUPABASE_URL . '/storage/v1/object/' . SUPABASE_BUCKET . '/' . ltrim($objectPath, '/');
        $data = file_get_contents($localFilePath);

        $ch = curl_init($url);
        curl_setopt($ch, CURLOPT_CUSTOMREQUEST, 'POST');
        curl_setopt($ch, CURLOPT_POSTFIELDS, $data);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_TIMEOUT, 10);
        curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);
        curl_setopt($ch, CURLOPT_HTTPHEADER, [
            'apikey: ' . SUPABASE_ANON_KEY,
            'Authorization: Bearer ' . SUPABASE_ANON_KEY,
            'Content-Type: ' . $mimeType,
            'x-upsert: true'
        ]);

        $resp = curl_exec($ch);
        $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($code >= 200 && $code < 300) {
            return SUPABASE_URL . '/storage/v1/object/public/' . SUPABASE_BUCKET . '/' . ltrim($objectPath, '/');
        }
        return null;
    }
}
