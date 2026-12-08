<?php
/**
 * Common Header for Road Authority Portal - SorokSurokkha
 * Professional Civic & Municipal Light Design
 */
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/auth.php';
$authUser = Auth::user();
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title><?= htmlspecialchars(APP_NAME) ?> - <?= (($authUser['role'] ?? '') === 'admin') ? 'Admin Dashboard' : 'Road Authority Portal' ?></title>
    <link rel="icon" type="image/png" href="assets/images/logo.png">
    
    <!-- Tailwind CSS CDN -->
    <script src="https://cdn.tailwindcss.com"></script>
    <script>
        tailwind.config = {
            theme: {
                extend: {
                    colors: {
                        primary: {
                            50: '#f0f9ff',
                            100: '#e0f2fe',
                            500: '#0284c7',
                            600: '#0369a1',
                            700: '#075985',
                            900: '#0c4a6e',
                        }
                    }
                }
            }
        }
    </script>
    
    <!-- Google Fonts: Plus Jakarta Sans, Tiro Bangla, Hind Siliguri & JetBrains Mono -->
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Tiro+Bangla:ital@0;1&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
    
    <!-- Leaflet GIS Map CSS -->
    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" integrity="sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=" crossorigin=""/>
    
    <!-- Lucide Icons -->
    <script src="https://unpkg.com/lucide@latest"></script>

    <!-- Supabase Cloud Client SDK -->
    <script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2"></script>

    <!-- Custom CSS -->
    <link rel="stylesheet" href="assets/css/style.css?v=<?= time() ?>">

    <!-- Bilingual i18n Translation Engine -->
    <script src="assets/js/i18n.js?v=<?= time() ?>"></script>
</head>
<body class="bg-slate-50 text-slate-800 min-h-screen flex font-sans antialiased">

    <!-- Mobile Sidebar Backdrop -->
    <div id="authority-sidebar-backdrop" onclick="toggleAuthorityMobileSidebar(false)"
         class="fixed inset-0 z-[1090] bg-slate-900/40 backdrop-blur-2xs hidden lg:hidden"></div>

    <!-- Hierarchical Grouped Left Sidebar -->
    <aside id="authority-sidebar"
           class="app-sidebar fixed lg:sticky top-0 left-0 z-[1100] h-screen w-64 shrink-0 flex flex-col justify-between -translate-x-full lg:translate-x-0 select-none">

        <div class="flex flex-col flex-1 overflow-y-auto px-3 py-4">
            <!-- Active View Title + Collapse Toggle -->
            <div class="sidebar-header flex items-center justify-between px-2 mb-5">
                <div class="sidebar-header-brand flex items-center gap-2.5 min-w-0">
                    <div class="sidebar-brand-text flex flex-col min-w-0">
                        <h1 id="authority-view-title" class="text-sm font-extrabold text-slate-900 tracking-tight truncate" data-i18n="sidebar_overview_title">Dashboard Overview</h1>
                    </div>
                </div>
                <button type="button" onclick="toggleAuthoritySidebarCollapse()" title="Toggle Sidebar"
                        class="hidden lg:inline-flex items-center justify-center w-8 h-8 rounded-lg text-slate-500 hover:text-slate-900 hover:bg-white transition cursor-pointer shrink-0">
                    <i data-lucide="panel-left" class="w-4 h-4"></i>
                </button>
                <button type="button" onclick="toggleAuthorityMobileSidebar(false)" title="Close Menu"
                        class="lg:hidden inline-flex items-center justify-center w-8 h-8 rounded-lg text-slate-500 hover:text-slate-900 hover:bg-white transition cursor-pointer shrink-0">
                    <i data-lucide="x" class="w-4 h-4"></i>
                </button>
            </div>

            <!-- Group 1: Overview -->
            <nav class="space-y-1" aria-label="Primary Navigation">
                <button type="button" data-auth-nav="overview" onclick="switchAuthorityView('overview')"
                        class="sidebar-nav-btn is-active">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="home" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="nav_dashboard">Dashboard</span>
                    </span>
                </button>

                <button type="button" data-auth-nav="profile" onclick="switchAuthorityView('profile')"
                        class="sidebar-nav-btn">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="user-circle" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="nav_profile">Profile</span>
                    </span>
                </button>
            </nav>

            <div class="border-t border-slate-200/90 my-3.5"></div>

            <!-- Group 2: Operations & Analytics (Collapsible Submenus) -->
            <nav class="space-y-1" aria-label="Operations Navigation">
                <!-- Collapsible: Hazard Records -->
                <div>
                    <button type="button" onclick="toggleSidebarSubmenu('auth-sub-records', this)"
                            class="sidebar-nav-btn" aria-expanded="true">
                        <span class="flex items-center gap-3 min-w-0">
                            <i data-lucide="database" class="w-4 h-4 shrink-0"></i>
                            <span class="sidebar-label truncate" data-i18n="sidebar_hazard_records">Hazard Records</span>
                        </span>
                        <i data-lucide="chevron-up" class="sidebar-chevron w-4 h-4 text-slate-400 transition-transform duration-150 shrink-0"></i>
                    </button>
                    <div id="auth-sub-records" class="sidebar-submenu">
                        <button type="button" data-auth-nav="records-all" onclick="switchAuthorityView('records', 'all')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_all_reports">All Reports</span>
                        </button>
                        <button type="button" data-auth-nav="records-reported" onclick="switchAuthorityView('records', 'reported')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_pending_review">Pending Review</span>
                        </button>
                        <button type="button" data-auth-nav="records-under_repair" onclick="switchAuthorityView('records', 'under_repair')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_under_repair">Under Repair</span>
                        </button>
                        <button type="button" data-auth-nav="records-resolved" onclick="switchAuthorityView('records', 'resolved')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_resolved">Resolved</span>
                        </button>
                        <?php if (($authUser['role'] ?? '') !== 'admin'): ?>
                        <button type="button" data-auth-nav="verified" onclick="switchAuthorityView('verified')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_verified_repairs">Verified Repairs</span>
                        </button>
                        <?php endif; ?>
                    </div>
                </div>

                <!-- Collapsible: Geo Analytics -->
                <div>
                    <button type="button" onclick="toggleSidebarSubmenu('auth-sub-analytics', this)"
                            class="sidebar-nav-btn" aria-expanded="true">
                        <span class="flex items-center gap-3 min-w-0">
                            <i data-lucide="bar-chart-3" class="w-4 h-4 shrink-0"></i>
                            <span class="sidebar-label truncate" data-i18n="sidebar_geo_analytics">Geo Analytics</span>
                        </span>
                        <i data-lucide="chevron-up" class="sidebar-chevron w-4 h-4 text-slate-400 transition-transform duration-150 shrink-0"></i>
                    </button>
                    <div id="auth-sub-analytics" class="sidebar-submenu">
                        <button type="button" data-auth-nav="analytics-filter" onclick="switchAuthorityView('analytics', 'filter')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_upazilla_density">Upazilla Density</span>
                        </button>
                        <button type="button" data-auth-nav="density-analysis" onclick="switchAuthorityView('density-analysis')"
                                class="sidebar-sub-btn">
                            <span class="truncate" data-i18n="sidebar_density_analysis">Density Analysis</span>
                        </button>
                    </div>
                </div>

                <?php if (($authUser['role'] ?? '') === 'admin'): ?>
                <!-- Group 3: Central Admin User & Request Management -->
                <div class="border-t border-slate-200/90 my-3.5"></div>
                <div class="px-2 pb-1 text-[10px] font-extrabold uppercase tracking-wider text-slate-400" data-i18n="sidebar_admin_control">Admin Control</div>
                <button type="button" data-auth-nav="pending-requests" onclick="switchAuthorityView('pending-requests')"
                        class="sidebar-nav-btn">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="user-check" class="w-4 h-4 shrink-0 text-amber-600"></i>
                        <span class="sidebar-label truncate" data-i18n="sidebar_pending_requests">Pending Requests</span>
                    </span>
                    <span id="admin-pending-badge" class="hidden ml-auto px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-100 text-amber-800 border border-amber-200">0</span>
                </button>
                <button type="button" data-auth-nav="valid-users" onclick="switchAuthorityView('valid-users')"
                        class="sidebar-nav-btn">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="users" class="w-4 h-4 shrink-0 text-emerald-600"></i>
                        <span class="sidebar-label truncate" data-i18n="sidebar_valid_users">Valid Users</span>
                    </span>
                </button>
                <?php endif; ?>
            </nav>
        </div>

        <!-- Sidebar Footer: User Profile -->
        <div class="border-t border-slate-200/90 p-3">
            <?php if ($authUser): ?>
                <div class="flex items-center gap-2.5 px-2 py-1.5 rounded-xl bg-white/80 border border-slate-200/80">
                    <div class="w-8 h-8 rounded-lg bg-sky-100 text-sky-700 flex items-center justify-center font-bold text-xs shrink-0 overflow-hidden">
                        <?php if (!empty($authUser['avatar_url'])): ?>
                            <img src="<?= htmlspecialchars($authUser['avatar_url']) ?>" alt="Avatar" class="w-full h-full object-cover">
                        <?php else: ?>
                            <?= strtoupper(substr($authUser['name'] ?? 'A', 0, 1)) ?>
                        <?php endif; ?>
                    </div>
                    <div class="sidebar-user-meta flex flex-col min-w-0">
                        <span class="text-xs font-bold text-slate-800 truncate"><?= htmlspecialchars($authUser['name']) ?></span>
                        <?php
                            $uRole = $authUser['role'] ?? 'authority';
                            $uRoleKey = ($uRole === 'admin') ? 'role_badge_admin' : (($uRole === 'crew') ? 'role_badge_crew' : 'role_badge_authority');
                            $uRoleLabel = ($uRole === 'admin') ? 'Admin Dashboard' : $uRole;
                        ?>
                        <span class="text-[10px] text-slate-400 font-semibold uppercase tracking-wider truncate"
                              data-i18n="<?= $uRoleKey ?>"><?= htmlspecialchars($uRoleLabel) ?></span>
                    </div>
                </div>
            <?php else: ?>
                <a href="login.php" class="sidebar-nav-btn bg-sky-600 text-white hover:bg-sky-500 hover:text-white">
                    <span class="flex items-center gap-3 min-w-0">
                        <i data-lucide="log-in" class="w-4 h-4 shrink-0"></i>
                        <span class="sidebar-label truncate" data-i18n="nav_login">Sign In</span>
                    </span>
                </a>
            <?php endif; ?>
        </div>
    </aside>

    <!-- Right Content Shell -->
    <div class="flex-1 flex flex-col min-w-0 min-h-screen">
        <!-- Compact Top Utility Header -->
        <header class="sticky top-0 z-[1040] bg-white/95 backdrop-blur-md border-b border-slate-200/90">
            <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 min-h-[84px] py-3 flex items-center justify-between gap-3">
                <div class="flex items-center gap-3.5 min-w-0">
                    <button type="button" onclick="toggleAuthorityMobileSidebar(true)"
                            class="lg:hidden inline-flex items-center justify-center w-10 h-10 rounded-xl border border-slate-200 bg-slate-50 text-slate-700 hover:bg-slate-100 cursor-pointer shrink-0">
                        <i data-lucide="menu" class="w-5 h-5"></i>
                    </button>
                    <img src="assets/images/logo.png" alt="Sorok Surokkha Logo" class="w-12 h-12 sm:w-14 sm:h-14 rounded-xl object-contain bg-white p-1 border border-slate-200 shadow-2xs shrink-0">
                    <div class="flex flex-col min-w-0">
                        <div class="flex items-center gap-2.5 min-w-0 flex-wrap">
                            <span class="text-xl sm:text-2xl font-black text-slate-900 leading-normal pr-1.5" data-i18n="app_title">Sorok Surokkha</span>
                            <?php if (($authUser['role'] ?? '') === 'admin'): ?>
                                <span class="text-xs font-bold uppercase tracking-wider px-2.5 py-1 rounded-lg bg-indigo-50 text-indigo-700 border border-indigo-200 shrink-0" data-i18n="admin_badge">Admin Dashboard</span>
                            <?php else: ?>
                                <span class="text-xs font-bold uppercase tracking-wider px-2.5 py-1 rounded-lg bg-sky-50 text-sky-700 border border-sky-200 shrink-0" data-i18n="authority_badge">Road Authority</span>
                            <?php endif; ?>
                        </div>
                        <span class="text-xs sm:text-sm text-slate-500 font-medium hidden sm:block truncate mt-0.5" data-i18n="app_subtitle">Hazard Monitoring & Pothole Repair Management</span>
                    </div>
                </div>

                <!-- Right Utility Bar: Language Switcher (Left) + Logout (Right) -->
                <div class="flex items-center gap-3 shrink-0">
                    <div class="flex items-center bg-slate-100 p-1 rounded-xl border border-slate-200 select-none shadow-2xs" role="group" aria-label="Language Selector">
                        <button type="button" id="lang-btn-bn" onclick="setAppLanguage('bn')"
                                class="px-2.5 sm:px-3 py-1.5 rounded-lg transition-all duration-150 flex items-center gap-1 font-bold text-xs text-slate-600 hover:text-slate-900 cursor-pointer">
                            <span>বাংলা</span>
                        </button>
                        <button type="button" id="lang-btn-en" onclick="setAppLanguage('en')"
                                class="px-2.5 sm:px-3 py-1.5 rounded-lg transition-all duration-150 flex items-center gap-1 font-bold text-xs text-slate-600 hover:text-slate-900 cursor-pointer">
                            <span>English</span>
                        </button>
                    </div>

                    <?php if ($authUser): ?>
                        <button type="button" onclick="handleAuthorityLogout()" title="Sign Out"
                                class="px-3 sm:px-3.5 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-1.5 bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition cursor-pointer">
                            <i data-lucide="log-out" class="w-4 h-4"></i>
                            <span class="hidden sm:inline" data-i18n="nav_logout">Logout</span>
                        </button>
                    <?php else: ?>
                        <a href="login.php" class="px-3.5 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-1.5 bg-sky-600 hover:bg-sky-500 text-white transition shadow-sm">
                            <i data-lucide="log-in" class="w-4 h-4"></i>
                            <span data-i18n="nav_login">Sign In</span>
                        </a>
                    <?php endif; ?>
                </div>
            </div>
        </header>
