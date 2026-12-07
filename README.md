# Sorok Surokkha (`সড়ক সুরক্ষা`) — Smart Road Damage Detection & Repair Tracking

[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Mobile-Flutter%20(Dart%203.13%2B)-02569B?logo=flutter&logoColor=white)](mobile/pubspec.yaml)
[![On-Device AI](https://img.shields.io/badge/On--Device%20AI-TensorFlow%20Lite-FF6F00?logo=tensorflow&logoColor=white)](mobile/lib/core/tflite_detector.dart)
[![Backend](https://img.shields.io/badge/Cloud%20Sync-Supabase-3ECF8E?logo=supabase&logoColor=white)](mobile/supabase_full_schema.sql)

An end-to-end, offline-first road hazard detection, monocular depth severity estimation, GPS geo-tagging, and repair tracking platform built for **CSE 3200: System Development Project** at **Khulna University of Engineering & Technology (KUET)**.

Sorok Surokkha combines a **Flutter mobile application** (`mobile/`) running on-device two-stage TensorFlow Lite inference with a **PHP/Leaflet Civic Authority & Crew Web Dashboard** (`web/`, available on `main`) backed by **Supabase**.

---

## Key Features

### Mobile Application (`mobile/`)
- **Two-Stage On-Device AI Pipeline**
  - **Stage 1 — Defect Detection (`RTT_float32.tflite`)**: Runs quantized/float32 YOLO TFLite inference (`640×640` NCHW input) on live captures or gallery images, with support for dynamically loading custom `.tflite` models at runtime (`TFLiteDetector`).
  - **Stage 2 — Monocular Depth Estimation (`depth_anything_v2.tflite`)**: Runs **Depth Anything V2** (`518×518` ImageNet-normalized input) on detected potholes to estimate cavity depth (`cm`), road rim level, cavity floor level, relative drop percentage, severity tier (`Shallow`, `Moderate`, `Critical`), repair recommendation, and a colorized 2D disparity heatmap (`DepthAnythingEstimator`, `DepthAnalysisView`).
  - **Pre-Inference Image Quality Gate**: Evaluates image brightness, overexposure, and Laplacian-variance blur before running neural network inference (`DetectionService`).
- **Visual & Spatial Hazard Deduplication (`HazardMatcher`)**
  - Computes 64-bit perceptual difference hashes (`dHash`) on cropped defect bounding boxes and fuses visual similarity with GPS distance, bounding-box geometry, and depth similarity into a **Hybrid Similarity Index (HSI)** (`strongMatch >= 0.75`, `possibleMatch >= 0.48`).
- **Offline Bangladesh Geo-Tagging (`GeoTagger`)**
  - Resolves GPS coordinates offline into a 3-tier administrative hierarchy (`Division`, `District`, `Upazilla`), with optional online OpenStreetMap road-name enrichment.
- **Directional Hazard Radar & Proximity Alerts**
  - Interactive Leaflet/OpenStreetMap map (`flutter_map`) featuring a live compass-driven forward heading cone (`CompassService`, `HeadingConePainter`), configurable alert scan radius (`300 m` default), and Android audio, vibration, and system notification alerts (`AlertService`).
- **Offline-First Persistence & Cloud Synchronization (`DatabaseService`, `SyncService`)**
  - Persists captures, alerts, and user preferences locally in SQLite (`amar_path.db`) and synchronizes bi-directionally with Supabase via Realtime WebSocket updates, 40-second periodic heartbeats, and 150-meter movement triggers.
- **Bilingual UI (English & বাংলা)**
  - Instant switching between English (`Sorok Surokkha`) and Bangla (`সড়ক সুরক্ষা`) persisted in SQLite, including Western-to-Bengali numeral conversion (`০–৯`) (`LocaleService`).
- **Citizen & Authority Community Workflows**
  - User authentication (`AuthService`), hazard upvotes/confirmations, and resolution voting (`damage_reports`, `community_votes`).

### Web Authority & Crew Dashboard (`web/` on `main`)
- **Authority & Crew Dashboards** (`index.php`, `crew_dashboard.php`): Real-time KPI summaries, Upazilla pothole-vs-repaired density charts, interactive Leaflet GIS map colored by severity/status, and filterable CSV exports.
- **Inspection & Repair Verification** (`inspect.php`, `verify_repair.php`): Side-by-side hazard inspection modal, crew dispatch assignment, and repair proof verification across status transitions (`Pending` → `Verified` → `Assigned` → `Under Repair` → `Resolved`).
- **Android Ingestion API & Docker Support** (`api/report_hazard.php`, `web/Dockerfile`, `render.yaml`): PHP 8.2 + Apache container configuration ready for local hosting or Render deployment.

---

## System Architecture

```text
┌──────────────────────────────┐        Realtime / REST + Storage        ┌──────────────────────────────┐
│  Flutter Mobile App (mobile) │ ◄─────────────────────────────────────► │   Supabase Cloud Backend     │
│                              │                                         │                              │
│ • Camera / Gallery Capture   │                                         │ • PostgreSQL + PostGIS/RPC   │
│ • Stage 1: RTT_float32       │                                         │   - damage_reports           │
│ • Stage 2: Depth Anything V2 │                                         │   - profiles                 │
│ • dHash + HSI Matcher        │                                         │   - administrative_units     │
│ • Offline GeoTagger          │                                         │   - repair_dispatches        │
│ • SQLite Cache (amar_path.db)│                                         │   - repair_proofs            │
└──────────────────────────────┘                                         │   - engineer_verifications   │
                                                                         │   - community_votes          │
                                                                         │ • Storage: road-hazards      │
                                                                         └──────────────▲───────────────┘
                                                                                        │
                                                                                        ▼
                                                                         ┌──────────────────────────────┐
                                                                         │  PHP Web Portal (web on main)│
                                                                         │ • GIS Map & Triage Dashboard │
                                                                         │ • Crew Dispatch & Verification│
                                                                         │ • Upazilla Density Analytics │
                                                                         └──────────────────────────────┘
```

---

## Repository Structure

```text
Smart-Road-Damage-Detection/
├── LICENSE                         # Apache License 2.0
├── README.md                       # Project documentation
├── mobile/                         # Flutter mobile application (Sorok Surokkha)
│   ├── android/                    # Android project config (package: com.example.amar_path)
│   ├── ios/                        # iOS runner configuration
│   ├── assets/
│   │   ├── images/                 # App icon & sample image assets
│   │   └── models/
│   │       ├── RTT_float32.tflite          # Stage 1 road damage detector (~42.66 MiB)
│   │       └── depth_anything_v2.tflite    # Stage 2 monocular depth model (~94.34 MiB)
│   ├── lib/
│   │   ├── main.dart               # App initialization & navigation shell
│   │   ├── core/                   # AI inference, depth estimation, sync, geo-tagging, l10n, SQLite
│   │   ├── screens/                # Auth, home radar, camera capture, captures list, map, details, profile
│   │   └── widgets/                # Depth analysis UI, heading cone painter, localization & visual widgets
│   ├── test/                       # Unit & widget tests (database, matcher, locale, roadmap, widget)
│   ├── pubspec.yaml                # Flutter dependencies & bundled TFLite/image assets
│   └── supabase_full_schema.sql    # Full Supabase PostgreSQL schema, RLS policies & storage setup
└── web/                            # PHP 8.2 Authority & Crew Dashboard (merged on main)
```

---

## Getting Started

### Prerequisites
- **Mobile**:
  - [Flutter SDK](https://docs.flutter.dev/get-started/install) with Dart SDK `^3.13.4`
  - Android Studio / Android SDK (NDK & Gradle; `noCompress += "tflite"` is already configured in `mobile/android/app/build.gradle.kts`)
  - Physical Android device recommended for live camera, GPS, compass, and proximity vibration/notification testing
- **Backend / Cloud**:
  - A [Supabase](https://supabase.com/) project (URL + publishable anon key)
- **Web Dashboard** *(on `main`)*:
  - PHP 8.2+ (with SQLite/Apache) or Docker

### 1. Configure Supabase Backend
1. Open your Supabase project's **SQL Editor** and execute [`mobile/supabase_full_schema.sql`](mobile/supabase_full_schema.sql). This creates the core tables (`profiles`, `administrative_units`, `damage_reports`, `repair_dispatches`, `repair_proofs`, `engineer_verifications`, `community_votes`), spatial/priority RPC functions (`get_nearby_hazards`, `compute_hazard_priority_score`), Row-Level Security policies, and the public `road-hazards` storage bucket.
2. Update your project URL and publishable anon key in `mobile/lib/core/supabase_config.dart`.

### 2. Run the Mobile App
```bash
cd mobile
flutter pub get
flutter run
```

> **Android Permissions (`AndroidManifest.xml`)**: The app requests `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET`, `ACCESS_NETWORK_STATE`, `VIBRATE`, and `POST_NOTIFICATIONS`.

### 3. Run Static Analysis & Tests
```bash
cd mobile
flutter analyze
flutter test
```
The `mobile/test/` directory contains unit and widget tests covering database filtering and schema models (`database_model_test.dart`), HSI deduplication (`hazard_matcher_test.dart`), English/Bangla localization (`locale_service_test.dart`), telemetry/filtering features (`roadmap_features_test.dart`), and widget smoke checks (`widget_test.dart`).

### 4. Run the Web Dashboard *(after merging `web/` from `main`)*
Using PHP built-in server:
```bash
php -S 0.0.0.0:8000 -t web
```
Or using Docker:
```bash
docker build -t sorok-surokkha-web ./web
docker run -p 8000:80 sorok-surokkha-web
```
Then visit `http://localhost:8000`.

---

## Contributors

- **Utsa Roy** (Roll: `2207027`) — Dept. of CSE, KUET
- **Munem Shahriar Nijhum** (Roll: `2207111`) — Dept. of CSE, KUET
- **Supervisor**: **Kazi Saeed Alam**, Assistant Professor, Dept. of CSE, KUET

---

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
