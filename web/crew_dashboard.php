<?php
/**
 * Construction Crew Web Dashboard - SorokSurokkha
 * Specialized portal for field engineers and road repair crews
 * Upazilla-specific task tracking, status updates, live GIS map, and crew collaboration
 */

require_once __DIR__ . '/includes/auth.php';
require_once __DIR__ . '/includes/geo_helper.php';

// Auth check: Must be logged in
if (!Auth::check()) {
    header("Location: login.php");
    exit;
}

$currentUser = Auth::user();
$crewName = $currentUser['name'] ?? 'Field Engineer';
$crewRole = $currentUser['role'] ?? 'crew';
$crewUpazilla = $currentUser['upazilla'] ?? 'Khan Jahan Ali';
$crewDistrict = $currentUser['district'] ?? 'Khulna';
$crewDivision = $currentUser['division'] ?? 'Khulna';
$crewTeam = $currentUser['team_name'] ?? 'Highway Repair Unit';
$crewId = $currentUser['id'] ?? 'USR-CREW-001';
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>SorokSurokkha - Construction Crew Dashboard (<?= htmlspecialchars($crewUpazilla) ?>)</title>
    <link rel="icon" type="image/png" href="assets/images/logo.png">

    <!-- Tailwind CSS -->
    <script src="https://cdn.tailwindcss.com"></script>
    <script>
        tailwind.config = {
            theme: {
                extend: {
                    colors: {
                        crew: {
                            50: '#fffbeb',
                            100: '#fef3c7',
                            500: '#f59e0b',
                            600: '#d97706',
                            700: '#b45309',
                            800: '#92400e',
                            900: '#78350f',
                        }
                    }
                }
            }
        }
    </script>

    <!-- Google Fonts -->
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Tiro+Bangla:ital@0;1&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">

    <!-- Leaflet GIS Map CSS -->
    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" integrity="sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=" crossorigin=""/>

    <!-- Lucide Icons -->
    <script src="https://unpkg.com/lucide@latest"></script>

    <!-- Supabase Real-time Cloud Client SDK -->
    <script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2"></script>

    <!-- App Styles -->
    <link rel="stylesheet" href="assets/css/style.css?v=<?= time() ?>">

    <!-- Bilingual Translation Engine -->
    <script src="assets/js/i18n.js?v=<?= time() ?>"></script>
</head>
<body class="bg-slate-50 text-slate-800 min-h-screen flex font-sans antialiased">

    <!-- Mobile Sidebar Backdrop -->
    <div id="crew-sidebar-backdrop" onclick="toggleCrewMobileSidebar(false)"
         class="fixed inset-0 z-[1090] bg-slate-900/40 backdrop-blur-2xs hidden lg:hidden"></div>

    <!-- Hierarchical Grouped Left Sidebar -->
    <aside id="crew-sidebar"
           class="app-sidebar fixed lg:sticky top-0 left-0 z-[1100] h-screen w-64 shrink-0 flex flex-col justify-between -translate-x-full lg:translate-x-0 select-none">

        <div class="flex flex-col flex-1 overflow-y-auto px-3 py-4">
            <!-- Active View Title + Collapse Toggle -->
            <div class="sidebar-header flex items-center justify-between px-2 mb-5">
                <div class="sidebar-header-brand flex items-center gap-2.5 min-w-0">
                    <div class="sidebar-brand-text flex flex-col min-w-0">
                        <h1 id="crew-view-title" class="text-sm font-extrabold text-slate-900 tracking-tight truncate" data-i18n="nav_crew_portal">Crew Dashboard</h1>
                    </div>
                </div>
                <button type="button" onclick="toggleCrewSidebarCollapse()" title="Toggle Sidebar"
                        class="hidden lg:inline-flex items-center justify-center w-8 h-8 rounded-lg text-slate-500 hover:text-slate-900 hover:bg-white transition cursor-pointer shrink-0">
                    <i data-lucide="panel-left" class="w-4 h-4"></i>
                </button>
                <button type="button" onclick="toggleCrewMobileSidebar(false)" title="Close Menu"
                        class="lg:hidden inline-flex items-center justify-center w-8 h-8 rounded-lg text-slate-500 hover:text-slate-900 hover:bg-white transition cursor-pointer shrink-0">
                    <i data-lucide="x" class="w-4 h-4"></i>
                </button>
            </div>

            <!-- Group 1: Overview -->
            <nav class="space-y-1" aria-label="Crew Primary Navigation">
                <button type="button" data-crew-nav="overview" onclick="switchCrewView('overview')"
                        class="sidebar-nav-btn is-active">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="home" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="nav_dashboard">Dashboard</span>
                    </span>
                </button>

                <button type="button" data-crew-nav="profile" onclick="switchCrewView('profile')"
                        class="sidebar-nav-btn">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="user-circle" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="nav_profile">Profile</span>
                    </span>
                </button>
            </nav>

            <div class="border-t border-slate-200/90 my-3.5"></div>

            <!-- Group 2: Field Work (Collapsible Submenus) -->
            <nav class="space-y-1" aria-label="Field Operations Navigation">
                <!-- Collapsible: Repair Tasks -->
                <div>
                    <button type="button" onclick="toggleSidebarSubmenu('crew-sub-tasks', this)"
                            class="sidebar-nav-btn" aria-expanded="true">
                        <span class="flex items-center gap-3 min-w-0">
                            <i data-lucide="clipboard-list" class="w-4 h-4 shrink-0"></i>
                            <span class="sidebar-label truncate" data-i18n="sidebar_repair_tasks">Repair Tasks</span>
                        </span>
                        <i data-lucide="chevron-up" class="sidebar-chevron w-4 h-4 text-slate-400 transition-transform duration-150 shrink-0"></i>
                    </button>
                    <div id="crew-sub-tasks" class="sidebar-submenu">
                        <button type="button" data-crew-nav="tasks-all" onclick="switchCrewView('tasks', 'all')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_all_upazilla_tasks">All Upazilla Tasks</span>
                        </button>
                        <button type="button" data-crew-nav="tasks-me" onclick="switchCrewView('tasks', 'me')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_assigned_to_me">Assigned to Me</span>
                        </button>
                    </div>
                </div>

                <!-- Collapsible: Field Teams -->
                <div>
                    <button type="button" onclick="toggleSidebarSubmenu('crew-sub-teams', this)"
                            class="sidebar-nav-btn" aria-expanded="true">
                        <span class="flex items-center gap-3 min-w-0">
                            <i data-lucide="users" class="w-4 h-4 shrink-0"></i>
                            <span class="sidebar-label truncate" data-i18n="sidebar_field_teams">Field Teams</span>
                        </span>
                        <i data-lucide="chevron-up" class="sidebar-chevron w-4 h-4 text-slate-400 transition-transform duration-150 shrink-0"></i>
                    </button>
                    <div id="crew-sub-teams" class="sidebar-submenu">
                        <button type="button" data-crew-nav="crews" onclick="switchCrewView('crews')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_peer_crews">Peer Crews</span>
                        </button>
                    </div>
                </div>

                <!-- Geo Analytics: Upazilla Density -->
                <button type="button" data-crew-nav="analytics" onclick="switchCrewView('analytics')"
                        class="sidebar-nav-btn">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="line-chart" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="sidebar_upazilla_density">Upazilla Density</span>
                    </span>
                </button>
            </nav>
        </div>

        <!-- Sidebar Footer: Crew Profile -->
        <div class="border-t border-slate-200/90 p-3">
            <div class="flex items-center gap-2.5 px-2 py-1.5 rounded-xl bg-white/80 border border-slate-200/80">
                <div class="w-8 h-8 rounded-lg bg-amber-100 text-amber-700 flex items-center justify-center font-bold text-xs shrink-0 overflow-hidden">
                    <?php if (!empty($currentUser['avatar_url'])): ?>
                        <img src="<?= htmlspecialchars($currentUser['avatar_url']) ?>" alt="Avatar" class="w-full h-full object-cover">
                    <?php else: ?>
                        <?= strtoupper(substr($crewName, 0, 1)) ?>
                    <?php endif; ?>
                </div>
                <div class="sidebar-user-meta flex flex-col min-w-0">
                    <span class="text-xs font-bold text-slate-800 truncate"><?= htmlspecialchars($crewName) ?></span>
                    <span id="crew-sidebar-upazilla" class="text-[10px] text-slate-400 font-semibold truncate"><?= htmlspecialchars($crewUpazilla) ?></span>
                </div>
            </div>
        </div>
    </aside>

    <!-- Right Content Shell -->
    <div class="flex-1 flex flex-col min-w-0 min-h-screen">
        <!-- Compact Top Utility Header -->
        <header class="sticky top-0 z-[1040] bg-white/95 backdrop-blur-md border-b border-slate-200/90">
            <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 min-h-[84px] py-3 flex items-center justify-between gap-3">
                <div class="flex items-center gap-3.5 min-w-0">
                    <button type="button" onclick="toggleCrewMobileSidebar(true)"
                            class="lg:hidden inline-flex items-center justify-center w-10 h-10 rounded-xl border border-slate-200 bg-slate-50 text-slate-700 hover:bg-slate-100 cursor-pointer shrink-0">
                        <i data-lucide="menu" class="w-5 h-5"></i>
                    </button>
                    <img src="assets/images/logo.png" alt="Sorok Surokkha Logo" class="w-12 h-12 sm:w-14 sm:h-14 rounded-xl object-contain bg-white p-1 border border-slate-200 shadow-2xs shrink-0">
                    <div class="flex flex-col min-w-0">
                        <div class="flex items-center gap-2.5 min-w-0 flex-wrap">
                            <span class="text-xl sm:text-2xl font-black text-slate-900 leading-normal pr-1.5" data-i18n="app_title">Sorok Surokkha</span>
                            <span class="text-xs font-bold uppercase tracking-wider px-2.5 py-1 rounded-lg bg-amber-50 text-amber-700 border border-amber-200 shrink-0" id="badge-crew-title">Construction Crew</span>
                        </div>
                        <span class="text-xs sm:text-sm text-slate-500 font-medium hidden sm:block mt-0.5"><?= htmlspecialchars($crewTeam) ?> &bull; <?= htmlspecialchars($crewUpazilla) ?></span>
                    </div>
                </div>

                <!-- Right Utility Bar: Language Switcher (Left) + Logout (Right) -->
                <div class="flex items-center gap-3 shrink-0">
                    <div class="flex items-center bg-slate-100 p-1 rounded-xl border border-slate-200 select-none shadow-2xs" role="group">
                        <button type="button" id="lang-btn-bn" onclick="setAppLanguage('bn')"
                                class="px-2.5 sm:px-3 py-1.5 rounded-lg transition-all duration-150 flex items-center gap-1 font-bold text-xs text-slate-600 hover:text-slate-900 cursor-pointer">
                            <span>বাংলা</span>
                        </button>
                        <button type="button" id="lang-btn-en" onclick="setAppLanguage('en')"
                                class="px-2.5 sm:px-3 py-1.5 rounded-lg transition-all duration-150 flex items-center gap-1 font-bold text-xs text-slate-600 hover:text-slate-900 cursor-pointer">
                            <span>English</span>
                        </button>
                    </div>

                    <button type="button" onclick="handleLogout()" title="Sign Out"
                            class="px-3 sm:px-3.5 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-1.5 bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition cursor-pointer">
                        <i data-lucide="log-out" class="w-4 h-4"></i>
                        <span class="hidden sm:inline" id="nav-logout-text" data-i18n="nav_logout">Logout</span>
                    </button>
                </div>
            </div>
        </header>

        <!-- Main Content Area -->
        <main class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3 flex-1 w-full space-y-5">

            <!-- Overview View: Scope + KPI Summary + Quick Navigation -->
            <div data-crew-view="overview" class="space-y-6">

        <!-- SCOPE SELECTOR & CREW BAR -->
        <div class="bg-white rounded-2xl p-4 sm:p-5 border border-slate-200/90 shadow-sm flex flex-col md:flex-row md:items-center justify-between gap-4">
            
            <!-- Left: Scope Segment Selector (My Upazilla vs All Bangladesh) -->
            <div class="flex items-center gap-2 flex-wrap">
                <span class="text-xs font-bold uppercase tracking-wider text-slate-400 mr-1" id="lbl-scope">Record Scope:</span>
                
                <div class="inline-flex bg-slate-100 p-1 rounded-xl border border-slate-200 shadow-2xs">
                    <button type="button" id="btn-scope-upazilla" onclick="setCrewScope('upazilla')"
                            class="px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer bg-amber-500 text-white shadow-xs">
                        <i data-lucide="map-pin" class="w-4 h-4"></i>
                        <span><span id="txt-my-upazilla-lbl">My Upazilla:</span> <strong id="scope-upazilla-name"><?= htmlspecialchars($crewUpazilla) ?></strong></span>
                        <span id="badge-scope-upazilla-count" class="ml-1 px-1.5 py-0.5 rounded-full text-[10px] font-bold bg-white/25 text-white">0</span>
                    </button>
                    <button type="button" id="btn-scope-national" onclick="setCrewScope('national')"
                            class="px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer text-slate-600 hover:text-slate-900">
                        <i data-lucide="globe" class="w-4 h-4"></i>
                        <span id="txt-all-bd-lbl">All Bangladesh</span>
                        <span id="badge-scope-national-count" class="ml-1 px-1.5 py-0.5 rounded-full text-[10px] font-bold bg-slate-200 text-slate-700">0</span>
                    </button>
                </div>
            </div>

            <!-- Right: Assigned Filter & Search -->
            <div class="flex items-center gap-3 flex-wrap">
                <div class="inline-flex bg-slate-100 p-1 rounded-xl border border-slate-200 text-xs font-bold">
                    <button type="button" id="btn-filter-assigned-all" onclick="setAssignmentFilter('all')"
                            class="px-3 py-1.5 rounded-lg transition cursor-pointer bg-white text-slate-900 shadow-2xs">
                        <span id="txt-filter-all">🔍 All Upazilla Hazards</span>
                    </button>
                    <button type="button" id="btn-filter-assigned-me" onclick="setAssignmentFilter('me')"
                            class="px-3 py-1.5 rounded-lg transition cursor-pointer text-slate-500 hover:text-slate-800">
                        <span id="txt-filter-me">📋 Assigned to Me</span>
                    </button>
                </div>


            </div>
        </div>

        <!-- Dynamic Scope Notice Banner -->
        <div id="crew-scope-notice" class="hidden px-4 py-3 rounded-2xl bg-amber-50/90 border border-amber-200 text-xs text-amber-900 font-medium flex items-center gap-2.5 shadow-2xs">
            <!-- Dynamically populated if 0 records in current upazilla -->
        </div>

        <!-- KPI SUMMARY CARDS -->
        <div class="grid grid-cols-2 lg:grid-cols-4 gap-4">
            <!-- 1. My Assigned Tasks -->
            <div class="bg-white rounded-2xl p-5 sm:p-6 border border-slate-200 shadow-sm flex items-center justify-between gap-3">
                <div>
                    <span class="text-sm font-bold uppercase tracking-wider text-slate-500 block" id="kpi-title-assigned">My Assigned Tasks</span>
                    <div class="text-3xl sm:text-4xl font-black text-slate-900 mt-1.5" id="kpi-my-assigned">0</div>
                    <span class="text-xs sm:text-sm text-amber-600 font-semibold block mt-0.5" id="kpi-sub-assigned">Active Work Orders</span>
                </div>
                <div class="w-14 h-14 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center shrink-0 border border-amber-200">
                    <i data-lucide="hard-hat" class="w-7 h-7"></i>
                </div>
            </div>

            <!-- 2. Under Repair -->
            <div class="bg-white rounded-2xl p-5 sm:p-6 border border-slate-200 shadow-sm flex items-center justify-between gap-3">
                <div>
                    <span class="text-sm font-bold uppercase tracking-wider text-slate-500 block" id="kpi-title-in-repair">Under Repair</span>
                    <div class="text-3xl sm:text-4xl font-black text-sky-600 mt-1.5" id="kpi-under-repair">0</div>
                    <span class="text-xs sm:text-sm text-sky-600 font-semibold block mt-0.5" id="kpi-sub-repair">Work In Progress</span>
                </div>
                <div class="w-14 h-14 rounded-xl bg-sky-50 text-sky-600 flex items-center justify-center shrink-0 border border-sky-200">
                    <i data-lucide="wrench" class="w-7 h-7"></i>
                </div>
            </div>

            <!-- 3. Completed / Resolved -->
            <div class="bg-white rounded-2xl p-5 sm:p-6 border border-slate-200 shadow-sm flex items-center justify-between gap-3">
                <div>
                    <span class="text-sm font-bold uppercase tracking-wider text-slate-500 block" id="kpi-title-completed">Repaired & Resolved</span>
                    <div class="text-3xl sm:text-4xl font-black text-emerald-600 mt-1.5" id="kpi-completed">0</div>
                    <span class="text-xs sm:text-sm text-emerald-600 font-semibold block mt-0.5" id="kpi-sub-completed">Traffic Restored</span>
                </div>
                <div class="w-14 h-14 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center shrink-0 border border-emerald-200">
                    <i data-lucide="check-circle" class="w-7 h-7"></i>
                </div>
            </div>

            <!-- 4. Critical Hazards -->
            <div class="bg-white rounded-2xl p-5 sm:p-6 border border-slate-200 shadow-sm flex items-center justify-between gap-3">
                <div>
                    <span class="text-sm font-bold uppercase tracking-wider text-slate-500 block" id="kpi-title-critical">Critical Severity</span>
                    <div class="text-3xl sm:text-4xl font-black text-rose-600 mt-1.5" id="kpi-critical">0</div>
                    <span class="text-xs sm:text-sm text-rose-600 font-semibold block mt-0.5" id="kpi-sub-critical">Urgent Safety Hazard</span>
                </div>
                <div class="w-14 h-14 rounded-xl bg-rose-50 text-rose-600 flex items-center justify-center shrink-0 border border-rose-200">
                    <i data-lucide="alert-triangle" class="w-7 h-7"></i>
                </div>
            </div>
        </div>

        <!-- LIVE GIS ROAD HAZARD MAP FOR CREW (Embedded in Dashboard Overview) -->
        <section id="crew-gis-section" class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden relative z-10 isolate scroll-mt-28 sm:scroll-mt-32">
            <div class="p-4 sm:p-5 border-b border-slate-100 flex items-center justify-between flex-wrap gap-3">
                <div class="flex items-center gap-2.5">
                    <div class="w-9 h-9 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center border border-amber-200">
                        <i data-lucide="map" class="w-5 h-5"></i>
                    </div>
                    <div>
                        <h2 class="text-base sm:text-lg font-bold text-slate-900" id="map-heading-crew">
                            Live GIS Road Hazard Map &bull; <span class="text-amber-600 font-bold"><?= htmlspecialchars($crewUpazilla) ?> Focus</span>
                        </h2>
                        <p class="text-xs text-slate-500" id="map-sub-crew">Field location pins colored by severity. Pulsing radar on high-risk pavement defects.</p>
                    </div>
                </div>

                <!-- Map Action Controls: Only My Location button -->
                <div class="flex items-center gap-2">
                    <button type="button" onclick="locateCrewPosition()" 
                            class="px-3.5 py-2 rounded-xl bg-sky-50 hover:bg-sky-100 text-sky-700 text-xs font-bold flex items-center gap-1.5 transition cursor-pointer border border-sky-200 shadow-2xs">
                        <i data-lucide="navigation" class="w-3.5 h-3.5 text-sky-600"></i>
                        <span id="crew-locate-text">My Location</span>
                    </button>
                </div>
            </div>

            <!-- Live Crew Location Status Chip -->
            <div id="crew-location-chip" class="hidden items-center gap-2 px-3.5 py-2 mx-4 sm:mx-5 my-2.5 rounded-xl bg-sky-50 border border-sky-200 text-xs text-sky-900 font-medium">
                <!-- Dynamically populated with live GPS position and nearest hazard -->
            </div>

            <!-- Map Container -->
            <div class="px-4 sm:px-5 pb-4 sm:pb-5">
                <div class="relative w-full h-[540px] rounded-xl overflow-hidden border border-slate-200">
                    <div id="crew-hazard-map" class="w-full h-full"></div>
                </div>
            </div>
        </section>
        </div><!-- End Overview View -->

        <!-- ROAD REPAIR TASKS & POTHOLE RECORDS TABLE -->
        <section data-crew-view="tasks" class="hidden bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
            <!-- Rework Alert Banner (Shown when Engineer rejects a repair) -->
            <div id="crew-rework-banner" class="hidden bg-rose-50 border-b border-rose-200 px-4 sm:px-5 py-3 flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                <div class="flex items-start gap-2.5 text-xs text-rose-900">
                    <i data-lucide="alert-octagon" class="w-4 h-4 text-rose-600 shrink-0 mt-0.5"></i>
                    <div>
                        <strong class="font-bold">Rework Required:</strong>
                        <span id="crew-rework-msg">An authority engineer requested rework on your submitted repair.</span>
                    </div>
                </div>
                <button type="button" id="crew-rework-btn" onclick="openFirstReworkModal()"
                        class="px-3 py-1.5 rounded-lg bg-rose-600 hover:bg-rose-700 text-white text-xs font-bold shrink-0 cursor-pointer transition">
                    Re-submit Rework
                </button>
            </div>

            <div class="p-4 sm:p-5 border-b border-slate-100 flex flex-col lg:flex-row lg:items-center justify-between gap-3">
                <div class="flex items-center gap-2.5">
                    <div class="w-9 h-9 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center border border-amber-200">
                        <i data-lucide="clipboard-list" class="w-5 h-5"></i>
                    </div>
                    <div>
                        <h3 class="text-base sm:text-lg font-bold text-slate-900" id="table-heading-crew">
                            Road Repair Assignments & Pothole Records
                        </h3>
                    </div>
                </div>

                <!-- Work Order Tabs + Search -->
                <div class="flex flex-wrap items-center gap-2">
                    <div class="inline-flex bg-slate-100 p-1 rounded-xl border border-slate-200 text-xs font-bold">
                        <button type="button" data-wo-tab="all" onclick="setCrewWorkOrderTab('all')" class="px-2.5 py-1 rounded-lg bg-white text-slate-900 shadow-2xs cursor-pointer">All</button>
                        <button type="button" data-wo-tab="assigned" onclick="setCrewWorkOrderTab('assigned')" class="px-2.5 py-1 rounded-lg text-slate-600 hover:text-slate-900 cursor-pointer">Assigned</button>
                        <button type="button" data-wo-tab="under_repair" onclick="setCrewWorkOrderTab('under_repair')" class="px-2.5 py-1 rounded-lg text-slate-600 hover:text-slate-900 cursor-pointer">Under Repair</button>
                        <button type="button" data-wo-tab="completed" onclick="setCrewWorkOrderTab('completed')" class="px-2.5 py-1 rounded-lg text-slate-600 hover:text-slate-900 cursor-pointer">Completed</button>
                    </div>

                    <div class="relative min-w-[220px]">
                        <i data-lucide="search" class="w-4 h-4 text-slate-400 absolute left-3 top-2.5"></i>
                        <input type="text" id="crew-search-input" oninput="applyCrewFilters()"
                               placeholder="Search by ID, Road, Crew..."
                               class="w-full pl-9 pr-3 py-2 text-sm bg-slate-50 border border-slate-200 rounded-xl focus:outline-none focus:border-amber-500 transition">
                    </div>
                </div>
            </div>

            <!-- Hierarchical Geographic Filter (Division -> District -> Upazilla + Quick Search) -->
            <div class="bg-slate-50/80 border-b border-slate-200/90 p-3.5 sm:px-5 space-y-3">
                <div class="text-xs font-bold text-slate-700 flex items-center gap-1.5">
                    <i data-lucide="filter" class="w-3.5 h-3.5 text-amber-600"></i>
                    <span data-i18n="geo_filter_title">Division &rarr; District &rarr; Upazilla</span>
                </div>

                <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-2.5">
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_division">1. Select Division</label>
                        <select id="crew-geo-division" onchange="onCrewGeoDivisionChange()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 transition cursor-pointer">
                            <option value="all" data-i18n="geo_all_divisions">All Divisions</option>
                        </select>
                    </div>
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_district">2. Select District</label>
                        <select id="crew-geo-district" onchange="onCrewGeoDistrictChange()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 transition cursor-pointer">
                            <option value="all" data-i18n="geo_all_districts">All Districts</option>
                        </select>
                    </div>
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_upazilla">3. Select Upazilla</label>
                        <select id="crew-geo-upazilla" onchange="applyCrewFilters()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 transition cursor-pointer">
                            <option value="all" data-i18n="geo_all_upazillas">All Upazillas</option>
                        </select>
                    </div>
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_search_label">Quick Upazilla Search</label>
                        <div class="relative">
                            <i data-lucide="search" class="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-2.5"></i>
                            <input type="text" id="crew-geo-search" oninput="applyCrewFilters()" placeholder="Type upazilla name..." data-i18n-placeholder="geo_search_placeholder"
                                   class="w-full bg-white border border-slate-200 rounded-lg pl-8 pr-2 py-2 text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:border-amber-500 transition">
                        </div>
                    </div>
                    <div class="flex items-end">
                        <button type="button" onclick="resetCrewGeoFilters()"
                                class="w-full bg-slate-200/70 hover:bg-slate-200 text-slate-700 font-bold py-2 px-3 rounded-lg text-xs transition flex items-center justify-center gap-1.5 cursor-pointer">
                            <i data-lucide="rotate-ccw" class="w-3.5 h-3.5"></i>
                            <span data-i18n="geo_reset_filters">Reset Filters</span>
                        </button>
                    </div>
                </div>
            </div>

            <!-- Table -->
            <div class="overflow-x-auto">
                <table class="w-full text-left text-sm">
                    <thead class="bg-slate-50/80 text-xs font-bold uppercase text-slate-500 border-b border-slate-200">
                        <tr>
                            <th class="py-3.5 px-4" id="th-photo">Photo</th>
                            <th class="py-3.5 px-4" id="th-id-date">Record ID & Date</th>
                            <th class="py-3.5 px-4" data-i18n="th_location_short">Location</th>
                            <th class="py-3.5 px-4" id="th-status">Lifecycle Status</th>
                            <th class="py-3.5 px-4 text-right" id="th-actions">Details</th>
                        </tr>
                    </thead>
                    <tbody id="crew-table-body" class="divide-y divide-slate-100">
                        <tr>
                            <td colspan="8" class="py-12 text-center text-slate-400">
                                <i data-lucide="loader" class="w-6 h-6 animate-spin inline mb-2"></i>
                                <div>Loading road repair records...</div>
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </section>

        <!-- "OTHER CREWS IN MY UPAZILLA" SECTION -->
        <section data-crew-view="crews" class="hidden bg-white rounded-2xl border border-slate-200 shadow-sm p-4 sm:p-5 space-y-4">
            <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-slate-100 pb-3">
                <div class="flex items-center gap-2.5">
                    <div class="w-9 h-9 rounded-xl bg-indigo-50 text-indigo-600 flex items-center justify-center border border-indigo-200">
                        <i data-lucide="users" class="w-5 h-5"></i>
                    </div>
                    <div>
                        <h4 class="text-base font-bold text-slate-900" id="other-crews-heading">
                            Other Construction Crews in <span class="text-indigo-600 font-extrabold"><?= htmlspecialchars($crewUpazilla) ?></span>
                        </h4>
                        <p class="text-xs text-slate-500" id="other-crews-sub">
                            Peer road maintenance units assigned to other pothole repairs in this jurisdiction.
                        </p>
                    </div>
                </div>

                <!-- Search other crews -->
                <div class="relative min-w-[200px]">
                    <i data-lucide="search" class="w-3.5 h-3.5 text-slate-400 absolute left-3 top-2.5"></i>
                    <input type="text" id="peer-crew-search" oninput="filterPeerCrews()"
                           placeholder="Search other crews..."
                           class="w-full pl-8 pr-3 py-1.5 text-xs bg-slate-50 border border-slate-200 rounded-xl focus:outline-none focus:border-indigo-500 transition">
                </div>
            </div>

            <!-- Peer Crews Cards Container -->
            <div id="peer-crews-list" class="grid grid-cols-1 md:grid-cols-2 gap-4">
                <!-- Injected via JavaScript -->
            </div>
        </section>

        <!-- CREW GEO ANALYTICS & UPAZILLA DENSITY GRAPH SECTION -->
        <section data-crew-view="analytics" class="hidden bg-white rounded-2xl border border-slate-200 shadow-sm p-4 space-y-3.5">
            <div class="flex flex-col md:flex-row md:items-center justify-between gap-3 border-b border-slate-100 pb-3">
                <div class="flex items-center gap-2.5">
                    <div class="w-9 h-9 rounded-xl bg-rose-50 text-rose-600 flex items-center justify-center border border-rose-200">
                        <i data-lucide="line-chart" class="w-5 h-5"></i>
                    </div>
                    <div>
                        <h4 class="text-base sm:text-lg font-bold text-slate-900" id="crew-analytics-heading">
                            Upazilla Pothole Density Analytics
                        </h4>
                        <p class="text-xs text-slate-500" id="crew-analytics-sub">
                            Daily pothole records vs repaired potholes for your assigned upazilla or nationwide.
                        </p>
                    </div>
                </div>

                <!-- Scope Toggle: My Upazilla (Default) vs Whole Bangladesh -->
                <div class="inline-flex bg-slate-100 p-1 rounded-xl border border-slate-200 text-xs font-bold shrink-0">
                    <button type="button" id="btn-analytics-scope-upazilla" onclick="setCrewAnalyticsScope('upazilla')"
                            class="px-3.5 py-2 rounded-lg bg-amber-500 text-white shadow-xs transition cursor-pointer">
                        <span id="txt-analytics-my-upz">My Upazilla: <?= htmlspecialchars($crewUpazilla) ?></span>
                    </button>
                    <button type="button" id="btn-analytics-scope-national" onclick="setCrewAnalyticsScope('national')"
                            class="px-3.5 py-2 rounded-lg text-slate-600 hover:text-slate-900 transition cursor-pointer">
                        <span id="txt-analytics-all-bd">All Bangladesh</span>
                    </button>
                </div>
            </div>

            <!-- Nationwide Geo Drill-down (Visible when All Bangladesh is selected) -->
            <div id="crew-analytics-geo-bar" class="hidden bg-slate-50/80 border border-slate-200/90 rounded-xl p-3.5 space-y-2.5">
                <div class="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_division">1. Select Division</label>
                        <select id="crew-analytics-div" onchange="onCrewAnalyticsDivChange()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 cursor-pointer">
                            <option value="all" data-i18n="geo_all_divisions">All Divisions</option>
                        </select>
                    </div>
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_district">2. Select District</label>
                        <select id="crew-analytics-dist" onchange="onCrewAnalyticsDistChange()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 cursor-pointer">
                            <option value="all" data-i18n="geo_all_districts">All Districts</option>
                        </select>
                    </div>
                    <div>
                        <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_upazilla">3. Select Upazilla</label>
                        <select id="crew-analytics-upz" onchange="renderCrewAnalyticsSegment()"
                                class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-amber-500 cursor-pointer">
                            <option value="all" data-i18n="geo_all_upazillas">All Upazillas</option>
                        </select>
                    </div>
                </div>
            </div>

            <!-- Graph Container -->
            <div id="crew-analytics-density-chart"></div>
        </section>

        <!-- CREW PROFILE & ACCOUNT SETTINGS SECTION -->
        <section data-crew-view="profile" class="hidden bg-white border border-slate-200/90 rounded-2xl p-4 sm:p-5 shadow-sm space-y-3.5">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                <div class="flex items-center gap-3.5">
                    <div class="w-12 h-12 rounded-2xl bg-amber-100 text-amber-700 flex items-center justify-center font-black text-lg border border-amber-200 overflow-hidden shrink-0">
                        <?php if (!empty($currentUser['avatar_url'])): ?>
                            <img src="<?= htmlspecialchars($currentUser['avatar_url']) ?>" alt="Profile Picture" class="w-full h-full object-cover">
                        <?php else: ?>
                            <?= strtoupper(substr($crewName, 0, 1)) ?>
                        <?php endif; ?>
                    </div>
                    <div>
                        <h2 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="profile_title">My Account Profile</h2>
                        <p class="text-xs sm:text-sm text-slate-500" data-i18n="profile_subtitle">View and update your registered field crew information</p>
                    </div>
                </div>
                <span class="px-3.5 py-1.5 rounded-full text-xs sm:text-sm font-bold uppercase tracking-wider bg-amber-50 text-amber-800 border border-amber-200"
                      data-i18n="<?= $crewRole === 'authority' ? 'role_badge_authority' : 'role_badge_crew' ?>">
                    <?= htmlspecialchars($crewRole) ?>
                </span>
            </div>

            <form id="crew-profile-form" onsubmit="submitCrewProfileUpdate(event)" autocomplete="off" class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
                <div class="md:col-span-2 lg:col-span-3 flex flex-wrap items-center justify-between gap-3 p-2.5 px-4 rounded-xl bg-slate-50 border border-slate-200/90">
                    <div class="flex items-center gap-3.5">
                        <div id="crew-avatar-preview" class="w-14 h-14 rounded-xl bg-amber-100 text-amber-700 flex items-center justify-center font-black text-lg border border-amber-200 overflow-hidden shrink-0">
                            <?php if (!empty($currentUser['avatar_url'])): ?>
                                <img src="<?= htmlspecialchars($currentUser['avatar_url']) ?>" alt="Profile Picture" class="w-full h-full object-cover">
                            <?php else: ?>
                                <?= strtoupper(substr($crewName, 0, 1)) ?>
                            <?php endif; ?>
                        </div>
                        <div>
                            <div class="text-sm font-bold text-slate-800" data-i18n="profile_avatar_title">Profile Picture</div>
                            <div class="text-xs text-slate-500 mt-0.5" data-i18n="profile_avatar_hint">JPG, PNG, WebP or GIF (max 3MB)</div>
                        </div>
                    </div>
                    <div class="flex items-center gap-2.5">
                        <input type="hidden" id="crew-remove-avatar" name="remove_avatar" value="0">
                        <input type="file" id="crew-avatar-input" name="avatar" accept="image/jpeg,image/png,image/webp,image/gif" class="hidden"
                               onchange="previewProfileAvatar(this, 'crew-avatar-preview', 'crew-remove-avatar')">
                        <label for="crew-avatar-input" class="px-4 py-2 rounded-xl bg-white hover:bg-amber-50 text-amber-700 border border-amber-200 text-xs sm:text-sm font-bold transition cursor-pointer inline-flex items-center gap-1.5 shadow-2xs">
                            <i data-lucide="camera" class="w-4 h-4"></i>
                            <span data-i18n="<?= !empty($currentUser['avatar_url']) ? 'profile_avatar_change' : 'profile_avatar_upload' ?>"><?= !empty($currentUser['avatar_url']) ? 'Change Photo' : 'Upload Photo' ?></span>
                        </label>
                        <button type="button" onclick="clearProfileAvatarPreview('crew-avatar-input', 'crew-avatar-preview', 'crew-remove-avatar', '<?= htmlspecialchars(strtoupper(substr($crewName, 0, 1))) ?>')"
                                class="px-3.5 py-2 rounded-xl bg-white hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 text-xs sm:text-sm font-bold transition cursor-pointer" data-i18n="profile_avatar_remove">
                            Remove
                        </button>
                    </div>
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_name">Full Name</label>
                    <input type="text" name="name" required value="<?= htmlspecialchars($crewName) ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_email">Email Address</label>
                    <input type="email" readonly value="<?= htmlspecialchars($currentUser['email'] ?? '') ?>"
                           class="w-full bg-slate-100 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-500 cursor-not-allowed">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_team">Team Name</label>
                    <input type="text" name="team_name" value="<?= htmlspecialchars($crewTeam) ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_phone">Phone Number</label>
                    <input type="text" name="phone" value="<?= htmlspecialchars($currentUser['phone'] ?? '') ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_division">Division</label>
                    <input type="text" name="division" value="<?= htmlspecialchars($crewDivision) ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_district">District</label>
                    <input type="text" name="district" value="<?= htmlspecialchars($crewDistrict) ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div>
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_upazilla">Upazilla</label>
                    <input type="text" name="upazilla" value="<?= htmlspecialchars($crewUpazilla) ?>"
                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                </div>
                <div class="md:col-span-1 lg:col-span-2">
                    <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_new_password">New Password (Optional, min 6 chars)</label>
                    <div class="relative">
                        <input type="text" id="crew-new-password" name="new_password" placeholder="Leave blank to keep current password" data-i18n-placeholder="profile_new_password_placeholder"
                               autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" data-lpignore="true" data-1p-ignore="true" data-bwignore="true" data-form-type="other"
                               class="pwd-masked w-full bg-slate-50 border border-slate-200 rounded-xl pl-3.5 pr-11 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                        <button type="button" onclick="toggleMaskedPasswordField('crew-new-password', this)"
                                class="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 focus:outline-none p-1 rounded cursor-pointer transition"
                                aria-label="Show password">
                            <i data-lucide="eye" class="w-4 h-4"></i>
                        </button>
                    </div>
                </div>
                <div class="md:col-span-2 lg:col-span-3 flex justify-end pt-2.5 border-t border-slate-100">
                    <button type="submit" class="px-6 py-2 rounded-xl bg-amber-600 hover:bg-amber-700 text-white text-sm sm:text-base font-bold shadow-sm transition cursor-pointer flex items-center gap-2">
                        <i data-lucide="save" class="w-4 h-4"></i>
                        <span data-i18n="profile_btn_save">Save Profile Changes</span>
                    </button>
                </div>
            </form>
        </section>

    </main>
    </div><!-- End Right Content Shell -->

    <!-- ================= CREW REPAIR PROGRESS MODAL ================= -->
    <div id="crew-repair-modal" class="fixed inset-0 z-50 hidden bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
        <div class="bg-white w-full max-w-lg rounded-2xl shadow-2xl border border-slate-200 overflow-hidden transform transition-all my-8">
            
            <div class="p-4 sm:p-5 bg-gradient-to-r from-amber-500 to-amber-600 text-white flex items-center justify-between">
                <div class="flex items-center gap-2">
                    <i data-lucide="wrench" class="w-5 h-5"></i>
                    <h3 class="font-bold text-base sm:text-lg" id="modal-repair-title">Update Road Repair Progress</h3>
                </div>
                <button type="button" onclick="closeCrewRepairModal()" class="text-white/80 hover:text-white p-1 rounded-lg hover:bg-white/10 transition cursor-pointer">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>

            <form id="form-crew-repair" onsubmit="submitCrewRepair(event)" class="p-5 space-y-4">
                <input type="hidden" id="modal-report-id">

                <!-- Target Defect Preview -->
                <div class="p-3 bg-slate-50 rounded-xl border border-slate-200 flex items-center gap-3">
                    <img id="modal-defect-img" src="" alt="Defect" class="w-16 h-16 rounded-lg object-cover border border-slate-300 shrink-0">
                    <div class="min-w-0 flex-1">
                        <div class="flex items-center gap-2">
                            <span class="font-bold text-slate-900 text-sm" id="modal-defect-id">RPT-XXXX</span>
                            <span class="px-2 py-0.5 rounded text-[10px] font-bold" id="modal-defect-sev">HIGH</span>
                        </div>
                        <div class="text-xs text-slate-600 truncate mt-0.5" id="modal-defect-road">Road Name</div>
                        <div class="text-[11px] text-sky-700 font-mono mt-0.5" id="modal-defect-coords">0.0, 0.0</div>
                    </div>
                </div>

                <!-- Status Selector: verified -> under_repair -> resolved -->
                <div>
                    <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1.5" id="modal-lbl-status">
                        Current Lifecycle Status
                    </label>
                    <select id="modal-new-status" class="w-full bg-slate-50 border border-slate-300 rounded-xl px-3.5 py-2.5 text-sm font-semibold text-slate-900 focus:outline-none focus:border-amber-500 focus:bg-white">
                        <option value="verified">🔍 Verified</option>
                        <option value="under_repair">🔧 Start Work / Under Repair</option>
                        <option value="repair_submitted">📸 Submit Repair Proof</option>
                        <option value="resolved">✅ Repaired / Resolved</option>
                    </select>
                </div>

                <!-- Turn-by-turn Navigation & Quick Start Work -->
                <div class="flex flex-wrap items-center gap-2">
                    <a id="modal-gmaps-nav" href="#" target="_blank"
                       class="px-3 py-1.5 rounded-xl bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 text-xs font-bold inline-flex items-center gap-1.5 transition">
                        <i data-lucide="navigation" class="w-3.5 h-3.5"></i>
                        <span>Turn-by-Turn Navigation</span>
                    </a>
                    <button type="button" onclick="quickStartCrewWork()"
                            class="px-3 py-1.5 rounded-xl bg-amber-50 hover:bg-amber-100 text-amber-800 border border-amber-200 text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition">
                        <i data-lucide="play" class="w-3.5 h-3.5"></i>
                        <span>Start Work / Under Repair</span>
                    </button>
                </div>

                <!-- Materials Used & Repair Cost (BDT) -->
                <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                        <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1">Materials Used</label>
                        <input type="text" id="modal-materials-used" placeholder="e.g. Cold-mix asphalt 50kg, bitumen 10L"
                               class="w-full bg-slate-50 border border-slate-300 rounded-xl px-3 py-2 text-xs text-slate-900 focus:outline-none focus:border-amber-500 focus:bg-white">
                    </div>
                    <div>
                        <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1">Repair Cost (BDT ৳)</label>
                        <input type="number" min="0" step="1" id="modal-repair-cost" placeholder="e.g. 4500"
                               class="w-full bg-slate-50 border border-slate-300 rounded-xl px-3 py-2 text-xs text-slate-900 focus:outline-none focus:border-amber-500 focus:bg-white">
                    </div>
                </div>

                <!-- Repair Notes & Materials -->
                <div>
                    <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1.5" id="modal-lbl-notes">
                        Field Repair Notes & Materials Used
                    </label>
                    <textarea id="modal-repair-notes" rows="3"
                              placeholder="e.g. Cleared water and debris. Applied 40mm bitumen hot-mix asphalt with compaction roller. Traffic restored."
                              class="w-full bg-slate-50 border border-slate-300 rounded-xl p-3 text-xs sm:text-sm text-slate-900 focus:outline-none focus:border-amber-500 focus:bg-white"></textarea>
                </div>

                <!-- Proof of Repair Photo Upload -->
                <div>
                    <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1.5" id="modal-lbl-photo">
                        Upload Repair Proof Photo
                    </label>
                    <input type="file" id="modal-repair-file" accept="image/*"
                           class="w-full text-xs text-slate-500 file:mr-3 file:py-2 file:px-3.5 file:rounded-xl file:border-0 file:text-xs file:font-bold file:bg-amber-50 file:text-amber-700 hover:file:bg-amber-100 cursor-pointer">
                </div>

                <!-- Submit Button -->
                <div class="flex items-center justify-end gap-2 pt-2 border-t border-slate-100">
                    <button type="button" onclick="closeCrewRepairModal()" class="px-4 py-2 text-xs font-bold text-slate-600 hover:text-slate-800 transition cursor-pointer" id="modal-btn-cancel">
                        Cancel
                    </button>
                    <button type="submit" id="modal-btn-submit"
                            class="px-5 py-2.5 bg-amber-600 hover:bg-amber-700 text-white text-xs font-bold rounded-xl shadow-md transition flex items-center gap-1.5 cursor-pointer">
                        <i data-lucide="check" class="w-4 h-4"></i>
                        <span id="modal-btn-save-text">Save Status Update</span>
                    </button>
                </div>
            </form>
        </div>
    </div>

    <!-- Pass Current User Session Config to JS -->
    <script>
        const CREW_CONFIG = {
            userId: <?= json_encode($crewId) ?>,
            userName: <?= json_encode($crewName) ?>,
            userRole: <?= json_encode($crewRole) ?>,
            upazilla: <?= json_encode($crewUpazilla) ?>,
            district: <?= json_encode($crewDistrict) ?>,
            division: <?= json_encode($crewDivision) ?>,
            teamName: <?= json_encode($crewTeam) ?>
        };
        window.DEFAULT_BD_GEO_HIERARCHY = <?= json_encode(BangladeshGeo::getHierarchy(), JSON_UNESCAPED_UNICODE) ?>;
    </script>

    <!-- Leaflet JS -->
    <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js" integrity="sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo=" crossorigin=""></script>

    <!-- Crew Application Scripts -->
    <script src="assets/js/sidebar.js?v=<?= time() ?>"></script>
    <script src="assets/js/crew_map.js?v=<?= time() ?>"></script>
    <script src="assets/js/density_chart.js?v=<?= time() ?>"></script>
    <script src="assets/js/crew_app.js?v=<?= time() ?>"></script>
</body>
</html>
