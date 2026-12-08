<?php
/**
 * SorokSurokkha - Road Hazard & Pothole Management Portal
 * Professional Civic & Municipal Light Design - Bilingual (English / বাংলা)
 */
require_once __DIR__ . '/config/database.php';
require_once __DIR__ . '/includes/auth.php';
require_once __DIR__ . '/includes/geo_helper.php';

// Auth check: Must be logged in, otherwise redirect to login.php
$currentUser = Auth::requireLogin('authority');

require_once __DIR__ . '/includes/header.php';
?>

<script>
    window.CURRENT_AUTHORITY_USER = {
        id: <?= json_encode($currentUser['id'] ?? 'auth_admin') ?>,
        name: <?= json_encode($currentUser['name'] ?? 'Road Authority Engineer') ?>,
        role: <?= json_encode($currentUser['role'] ?? 'authority') ?>,
        upazilla: <?= json_encode($currentUser['upazilla'] ?? '') ?>,
        district: <?= json_encode($currentUser['district'] ?? '') ?>
    };
    window.DEFAULT_BD_GEO_HIERARCHY = <?= json_encode(BangladeshGeo::getHierarchy(), JSON_UNESCAPED_UNICODE) ?>;
</script>

<main class="flex-1 max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-3">

    <!-- Overview View: KPI Metric Summary Tiles + Quick Shortcuts -->
    <div data-auth-view="overview" class="space-y-6">
    <!-- KPI Metric Summary Tiles -->
    <section class="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-6 gap-3.5">
        <!-- Total Detected -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 text-slate-500 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider leading-snug" data-i18n="kpi_total_hazards">Total Hazards</span>
                <i data-lucide="layers" class="w-6 h-6 text-sky-600 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-total" class="text-4xl font-black text-slate-900 tracking-tight">0</span>
                <span class="text-sm font-medium text-slate-400" data-i18n="kpi_detected">detected</span>
            </div>
        </div>

        <!-- High & Critical Severity -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider text-rose-600 leading-snug" data-i18n="kpi_critical_high">Critical / High</span>
                <i data-lucide="alert-triangle" class="w-6 h-6 text-rose-500 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-high" class="text-4xl font-black text-rose-600 tracking-tight">0</span>
                <span class="text-sm font-medium text-rose-400" data-i18n="kpi_priority">priority</span>
            </div>
        </div>

        <!-- Pending Review -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider text-amber-600 leading-snug" data-i18n="kpi_pending_review">Pending Review</span>
                <i data-lucide="clock" class="w-6 h-6 text-amber-500 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-pending" class="text-4xl font-black text-amber-600 tracking-tight">0</span>
                <span class="text-sm font-medium text-slate-400" data-i18n="kpi_unassigned">unassigned</span>
            </div>
        </div>

        <!-- Under Maintenance / In Progress -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider text-sky-600 leading-snug" data-i18n="kpi_in_progress">In Progress</span>
                <i data-lucide="wrench" class="w-6 h-6 text-sky-500 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-progress" class="text-4xl font-black text-sky-600 tracking-tight">0</span>
                <span class="text-sm font-medium text-slate-400" data-i18n="kpi_crews_active">crews active</span>
            </div>
        </div>

        <!-- Resolved -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider text-emerald-600 leading-snug" data-i18n="kpi_resolved">Resolved</span>
                <i data-lucide="check-circle-2" class="w-6 h-6 text-emerald-500 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-resolved" class="text-4xl font-black text-emerald-600 tracking-tight">0</span>
                <span class="text-sm font-medium text-slate-400" data-i18n="kpi_repaired">repaired</span>
            </div>
        </div>

        <!-- Contributing Citizens -->
        <div class="bg-white border border-slate-200/90 rounded-xl p-4 sm:p-5 flex flex-col justify-between shadow-2xs hover:shadow-xs transition">
            <div class="flex items-center justify-between gap-2 mb-3">
                <span class="text-sm font-bold uppercase tracking-wider text-purple-600 leading-snug" data-i18n="kpi_app_users">App Users</span>
                <i data-lucide="users" class="w-6 h-6 text-purple-500 shrink-0"></i>
            </div>
            <div class="flex items-baseline gap-2">
                <span id="stat-users" class="text-4xl font-black text-purple-600 tracking-tight">0</span>
                <span class="text-sm font-medium text-slate-400" data-i18n="kpi_citizens">citizens</span>
            </div>
        </div>
    </section>

    <!-- Interactive GIS Road Hazard Map (Embedded in Dashboard Overview) -->
    <section class="bg-white border border-slate-200/90 rounded-xl p-5 shadow-xs space-y-4">
        
        <!-- Header & Integrated Toolbar -->
        <div class="flex flex-col lg:flex-row lg:items-center justify-between gap-3">
            <div>
                <h2 class="text-base font-bold text-slate-900 flex items-center gap-2">
                    <i data-lucide="map" class="w-4 h-4 text-sky-600"></i>
                    <span data-i18n="map_title">Live GIS Road Hazard Map</span>
                </h2>
                <p class="text-xs text-slate-500" data-i18n="map_subtitle">Real-time GPS coordinates transmitted from mobile surveys and citizen reports</p>
            </div>

            <!-- Integrated Controls: Search + Refresh -->
            <div class="flex flex-wrap items-center gap-2">
                <div class="relative flex-1 sm:w-80">
                    <i data-lucide="search" class="w-3.5 h-3.5 text-slate-400 absolute left-3 top-2.5"></i>
                    <input type="text" id="osm-street-search" placeholder="Search street or city (e.g. Teligati Road, Mirpur Road)..." data-i18n-placeholder="map_search_placeholder" 
                           class="w-full bg-slate-50 border border-slate-200 rounded-lg pl-8 pr-20 py-1.5 text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:bg-white focus:border-sky-500 transition">
                    <button type="button" onclick="searchOsmStreet()" class="absolute right-1 top-1 px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 text-[11px] font-semibold text-white transition cursor-pointer" data-i18n="map_find_btn">
                        Find
                    </button>
                </div>

                <button onclick="loadHazardsData()" class="px-3 py-1.5 rounded-lg bg-slate-100 hover:bg-slate-200 text-xs font-semibold text-slate-700 transition flex items-center gap-1.5 border border-slate-200 shadow-2xs cursor-pointer">
                    <i data-lucide="refresh-cw" class="w-3.5 h-3.5"></i>
                    <span data-i18n="map_refresh_btn">Refresh</span>
                </button>
            </div>
        </div>

        <!-- Search Status Box -->
        <div id="osm-search-status" class="text-xs text-sky-700 bg-sky-50 px-3 py-1.5 rounded-lg border border-sky-200 hidden"></div>

        <!-- Live Authority GPS Status Chip -->
        <div id="authority-location-chip" class="hidden items-center gap-2 px-3.5 py-2 rounded-lg bg-sky-50 border border-sky-200 text-xs text-sky-900 font-medium">
            <!-- Dynamic Authority GPS & Proximity Info -->
        </div>

        <!-- The Map Canvas -->
        <div id="hazard-map" class="border border-slate-200 rounded-lg shadow-inner"></div>

        <!-- Professional Map Legend -->
        <div class="flex flex-wrap items-center justify-between gap-3 pt-2 text-xs text-slate-600 border-t border-slate-100">
            <div class="flex flex-wrap items-center gap-4">
                <span class="font-bold text-slate-700" data-i18n="map_legend_title">Map Legend:</span>
                <span class="flex items-center gap-1.5"><span class="w-3 h-3 rounded-full bg-sky-500"></span> <span data-i18n="legend_authority">Authority Position</span></span>
                <span class="flex items-center gap-1.5"><span class="w-3 h-3 rounded-full bg-rose-500"></span> <span data-i18n="legend_critical">High / Critical Defect</span></span>
                <span class="flex items-center gap-1.5"><span class="w-3 h-3 rounded-full bg-orange-500"></span> <span data-i18n="legend_medium">Medium Defect</span></span>
                <span class="flex items-center gap-1.5"><span class="w-3 h-3 rounded-full bg-amber-400"></span> <span data-i18n="legend_low">Low Defect</span></span>
                <span class="flex items-center gap-1.5"><span class="w-3 h-3 rounded-full bg-emerald-500"></span> <span data-i18n="legend_resolved">Repaired / Resolved</span></span>
            </div>
            <div class="text-[11px] text-slate-400" data-i18n="map_attribution">
                Tiles &copy; OpenStreetMap contributors
            </div>
        </div>
    </section>
    </div>

    <!-- Authority Profile & Account Settings Section -->
    <section data-auth-view="profile" class="hidden bg-white border border-slate-200/90 rounded-2xl p-4 sm:p-5 shadow-xs space-y-3.5">
        <div class="flex items-center justify-between border-b border-slate-100 pb-3">
            <div class="flex items-center gap-3.5">
                <div id="authority-profile-header-avatar" class="w-12 h-12 rounded-2xl bg-sky-100 text-sky-700 flex items-center justify-center font-black text-lg border border-sky-200 overflow-hidden shrink-0">
                    <?php if (!empty($currentUser['avatar_url'])): ?>
                        <img src="<?= htmlspecialchars($currentUser['avatar_url']) ?>" alt="Profile Picture" class="w-full h-full object-cover">
                    <?php else: ?>
                        <?= strtoupper(substr($currentUser['name'] ?? 'A', 0, 1)) ?>
                    <?php endif; ?>
                </div>
                <div>
                    <h2 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="profile_title">My Account Profile</h2>
                    <p class="text-xs sm:text-sm text-slate-500" data-i18n="profile_subtitle">View and update your registered authority information</p>
                </div>
            </div>
            <?php
                $profRole = $currentUser['role'] ?? 'authority';
                $profRoleKey = ($profRole === 'admin') ? 'role_badge_admin' : (($profRole === 'crew') ? 'role_badge_crew' : 'role_badge_authority');
                $profRoleLabel = ($profRole === 'admin') ? 'Admin Dashboard' : $profRole;
            ?>
            <span class="px-3.5 py-1.5 rounded-full text-xs sm:text-sm font-bold uppercase tracking-wider bg-sky-50 text-sky-700 border border-sky-200"
                  data-i18n="<?= $profRoleKey ?>">
                <?= htmlspecialchars($profRoleLabel) ?>
            </span>
        </div>

        <form id="authority-profile-form" onsubmit="submitAuthorityProfileUpdate(event)" autocomplete="off" class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
            <div class="md:col-span-2 lg:col-span-3 flex flex-wrap items-center justify-between gap-3 p-2.5 px-4 rounded-xl bg-slate-50 border border-slate-200/90">
                <div class="flex items-center gap-3.5">
                    <div id="authority-avatar-preview" class="w-14 h-14 rounded-xl bg-sky-100 text-sky-700 flex items-center justify-center font-black text-lg border border-sky-200 overflow-hidden shrink-0">
                        <?php if (!empty($currentUser['avatar_url'])): ?>
                            <img src="<?= htmlspecialchars($currentUser['avatar_url']) ?>" alt="Profile Picture" class="w-full h-full object-cover">
                        <?php else: ?>
                            <?= strtoupper(substr($currentUser['name'] ?? 'A', 0, 1)) ?>
                        <?php endif; ?>
                    </div>
                    <div>
                        <div class="text-sm font-bold text-slate-800" data-i18n="profile_avatar_title">Profile Picture</div>
                        <div class="text-xs text-slate-500 mt-0.5" data-i18n="profile_avatar_hint">JPG, PNG, WebP or GIF (max 3MB)</div>
                    </div>
                </div>
                <div class="flex items-center gap-2.5">
                    <input type="hidden" id="authority-remove-avatar" name="remove_avatar" value="0">
                    <input type="file" id="authority-avatar-input" name="avatar" accept="image/jpeg,image/png,image/webp,image/gif" class="hidden"
                           onchange="previewProfileAvatar(this, 'authority-avatar-preview', 'authority-remove-avatar')">
                    <label for="authority-avatar-input" class="px-4 py-2 rounded-xl bg-white hover:bg-sky-50 text-sky-700 border border-sky-200 text-xs sm:text-sm font-bold transition cursor-pointer inline-flex items-center gap-1.5 shadow-2xs">
                        <i data-lucide="camera" class="w-4 h-4"></i>
                        <span data-i18n="<?= !empty($currentUser['avatar_url']) ? 'profile_avatar_change' : 'profile_avatar_upload' ?>"><?= !empty($currentUser['avatar_url']) ? 'Change Photo' : 'Upload Photo' ?></span>
                    </label>
                    <button type="button" onclick="clearProfileAvatarPreview('authority-avatar-input', 'authority-avatar-preview', 'authority-remove-avatar', '<?= htmlspecialchars(strtoupper(substr($currentUser['name'] ?? 'A', 0, 1))) ?>')"
                            class="px-3.5 py-2 rounded-xl bg-white hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 text-xs sm:text-sm font-bold transition cursor-pointer" data-i18n="profile_avatar_remove">
                        Remove
                    </button>
                </div>
            </div>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_name">Full Name</label>
                <input type="text" name="name" required value="<?= htmlspecialchars($currentUser['name'] ?? '') ?>"
                       placeholder="Enter your full name" data-i18n-placeholder="profile_name_ph"
                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
            </div>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_email">Email Address</label>
                <input type="email" readonly value="<?= htmlspecialchars($currentUser['email'] ?? '') ?>"
                       class="w-full bg-slate-100 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-500 cursor-not-allowed">
            </div>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_phone">Phone Number</label>
                <input type="text" name="phone" value="<?= htmlspecialchars($currentUser['phone'] ?? '') ?>"
                       placeholder="+880 17XX-XXXXXX" data-i18n-placeholder="profile_phone_ph"
                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
            </div>
            <?php if (($currentUser['role'] ?? '') !== 'admin'): ?>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_division">Division</label>
                <input type="text" name="division" value="<?= htmlspecialchars($currentUser['division'] ?? '') ?>"
                       placeholder="e.g. Dhaka" data-i18n-placeholder="profile_division_ph"
                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
            </div>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_district">District</label>
                <input type="text" name="district" value="<?= htmlspecialchars($currentUser['district'] ?? '') ?>"
                       placeholder="e.g. Dhaka" data-i18n-placeholder="profile_district_ph"
                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
            </div>
            <div>
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_upazilla">Upazilla</label>
                <input type="text" name="upazilla" value="<?= htmlspecialchars($currentUser['upazilla'] ?? '') ?>"
                       placeholder="e.g. Gulshan" data-i18n-placeholder="profile_upazilla_ph"
                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
            </div>
            <?php endif; ?>
            <div class="md:col-span-2 lg:col-span-3">
                <label class="block text-xs sm:text-sm font-bold text-slate-700 mb-1" data-i18n="profile_new_password">New Password (Optional, min 6 chars)</label>
                <div class="relative">
                    <input type="text" id="authority-new-password" name="new_password" placeholder="Leave blank to keep current password" data-i18n-placeholder="profile_new_password_placeholder"
                           autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" data-lpignore="true" data-1p-ignore="true" data-bwignore="true" data-form-type="other"
                           class="pwd-masked w-full bg-slate-50 border border-slate-200 rounded-xl pl-3.5 pr-11 py-2 text-sm sm:text-base text-slate-900 focus:outline-none focus:bg-white focus:border-sky-500">
                    <button type="button" onclick="toggleMaskedPasswordField('authority-new-password', this)"
                            class="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 focus:outline-none p-1 rounded cursor-pointer transition"
                            aria-label="Show password">
                        <i data-lucide="eye" class="w-4 h-4"></i>
                    </button>
                </div>
            </div>
            <div class="md:col-span-2 lg:col-span-3 flex justify-end pt-2.5 border-t border-slate-100">
                <button type="submit" class="px-6 py-2 rounded-xl bg-sky-600 hover:bg-sky-700 text-white text-sm sm:text-base font-bold shadow-sm transition cursor-pointer flex items-center gap-2">
                    <i data-lucide="save" class="w-4 h-4"></i>
                    <span data-i18n="profile_btn_save">Save Profile Changes</span>
                </button>
            </div>
        </form>
    </section>

    <!-- Upazilla-wise Pothole Density Ratio & Geographic Analytics Section -->
    <section data-auth-view="analytics" class="hidden bg-white border border-slate-200/90 rounded-xl p-5 shadow-xs space-y-5">
        
        <!-- Header & Breadcrumb / Scope Indicator -->
        <div class="flex flex-col lg:flex-row lg:items-center justify-between gap-3 border-b border-slate-100 pb-4">
            <div>
                <h2 class="text-base font-bold text-slate-900 flex items-center gap-2">
                    <i data-lucide="pie-chart" class="w-4.5 h-4.5 text-sky-600"></i>
                    <span data-i18n="geo_section_title">Upazilla Pothole Density Ratio & Hotspot Analytics</span>
                </h2>
                <p class="text-xs text-slate-500" data-i18n="geo_section_sub">Live density percentages calculated based on pothole locations in database to guide authority repair prioritization</p>
            </div>

            <!-- Total Scope Info Pill -->
            <div class="flex items-center gap-3">
                <div class="bg-slate-50 border border-slate-200 rounded-lg px-3 py-1.5 flex items-center gap-2">
                    <i data-lucide="map-pin" class="w-4 h-4 text-rose-500"></i>
                    <div>
                        <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="geo_monitored_upazillas">Monitored Upazillas</div>
                        <div id="stat-geo-upazillas-count" class="text-sm font-black text-slate-900">0</div>
                    </div>
                </div>
                <div class="bg-slate-50 border border-slate-200 rounded-lg px-3 py-1.5 flex items-center gap-2">
                    <i data-lucide="alert-octagon" class="w-4 h-4 text-amber-500"></i>
                    <div>
                        <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="geo_total_hazards">Total Hazards Analyzed</div>
                        <div id="stat-geo-hazards-count" class="text-sm font-black text-slate-900">0</div>
                    </div>
                </div>
            </div>
        </div>

        <!-- Multi-tier Cascading Filter Bar: Division -> District -> Upazilla + Search -->
        <div class="bg-slate-50/80 border border-slate-200/90 rounded-xl p-3.5 space-y-3">
            <div class="text-xs font-bold text-slate-700 flex items-center gap-1.5">
                <i data-lucide="filter" class="w-3.5 h-3.5 text-sky-600"></i>
                <span data-i18n="geo_filter_title">Division &rarr; District &rarr; Upazilla</span>
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-2.5">
                <!-- 1. Division Selector -->
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_division">1. Select Division</label>
                    <select id="geo-division-select" onchange="onDivisionChange()" 
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_divisions">All Divisions</option>
                    </select>
                </div>

                <!-- 2. District Selector -->
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_district">2. Select District</label>
                    <select id="geo-district-select" onchange="onDistrictChange()" 
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_districts">All Districts</option>
                    </select>
                </div>

                <!-- 3. Upazilla Selector -->
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_upazilla">3. Select Upazilla</label>
                    <select id="geo-upazilla-select" onchange="onUpazillaChange()" 
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_upazillas">All Upazillas</option>
                    </select>
                </div>

                <!-- 4. Quick Upazilla Search -->
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_search_label">Quick Upazilla Search</label>
                    <div class="relative">
                        <i data-lucide="search" class="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-2"></i>
                        <input type="text" id="geo-upazilla-search" oninput="onUpazillaSearchInput()" placeholder="Type upazilla name..." data-i18n-placeholder="geo_search_placeholder" 
                               class="w-full bg-white border border-slate-200 rounded-lg pl-8 pr-2 py-1.5 text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:border-sky-500 transition">
                    </div>
                </div>

                <!-- 5. Reset Action Button -->
                <div class="flex items-end">
                    <button type="button" onclick="resetGeoFilters()" 
                            class="w-full bg-slate-200 hover:bg-slate-300 text-slate-700 rounded-lg px-3 py-1.5 text-xs font-semibold transition flex items-center justify-center gap-1.5 shadow-2xs cursor-pointer">
                        <i data-lucide="rotate-ccw" class="w-3.5 h-3.5"></i>
                        <span data-i18n="geo_reset_filters">Reset Filters</span>
                    </button>
                </div>
            </div>
        </div>

        <!-- Particular Upazilla Highlight Card (Shown when an upazilla is filtered/selected) -->
        <div id="particular-upazilla-card" class="hidden bg-gradient-to-r from-sky-50 via-slate-50 to-indigo-50 border border-sky-200 rounded-xl p-4.5 space-y-3">
            <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-2 border-b border-sky-100 pb-2.5">
                <div class="flex items-center gap-2">
                    <span id="particular-badge-grade" class="px-2.5 py-0.5 rounded-full text-[10px] font-bold uppercase tracking-wider bg-rose-100 text-rose-700 border border-rose-200">
                        CRITICAL HOTSPOT
                    </span>
                    <h3 id="particular-name" class="text-base font-extrabold text-slate-900">Khan Jahan Ali Upazilla</h3>
                    <span id="particular-region" class="text-xs text-slate-500">Khulna District, Khulna Division</span>
                </div>
                <div class="flex items-center gap-2">
                    <button type="button" onclick="focusParticularOnMap()" class="px-3 py-1 bg-sky-600 hover:bg-sky-700 text-white rounded-lg text-xs font-bold transition flex items-center gap-1 shadow-xs cursor-pointer">
                        <i data-lucide="navigation" class="w-3 h-3"></i>
                        <span data-i18n="card_focus_map">Focus on Map</span>
                    </button>
                    <button type="button" onclick="filterTableToParticular()" class="px-3 py-1 bg-white hover:bg-slate-100 text-slate-700 rounded-lg text-xs font-semibold border border-slate-200 transition flex items-center gap-1 shadow-2xs cursor-pointer">
                        <i data-lucide="table" class="w-3 h-3"></i>
                        <span data-i18n="card_view_records">View Records</span>
                    </button>
                </div>
            </div>

            <!-- Particular Stats Grid -->
            <div class="grid grid-cols-2 sm:grid-cols-4 gap-3 text-xs">
                <div class="bg-white/80 rounded-lg p-2.5 border border-sky-100">
                    <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="card_density_ratio">Pothole Density Ratio</div>
                    <div id="particular-density-ratio" class="text-xl font-black text-rose-600">62.5%</div>
                    <div class="text-[10px] text-slate-500" data-i18n="card_density_ratio_sub">of total recorded defects</div>
                </div>
                <div class="bg-white/80 rounded-lg p-2.5 border border-sky-100">
                    <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="card_total_in_upazilla">Total Hazards in Upazilla</div>
                    <div id="particular-total" class="text-xl font-black text-slate-900">10</div>
                    <div id="particular-severity-sub" class="text-[10px] text-rose-500 font-medium">4 Critical &bull; 5 High</div>
                </div>
                <div class="bg-white/80 rounded-lg p-2.5 border border-sky-100">
                    <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="card_repair_status">Repair Status</div>
                    <div id="particular-status" class="text-xl font-black text-amber-600">0 Pending</div>
                    <div id="particular-crew-sub" class="text-[10px] text-slate-500" data-i18n="card_inspection_queue">Inspection queue</div>
                </div>
                <div class="bg-white/80 rounded-lg p-2.5 border border-sky-100">
                    <div class="text-[10px] uppercase font-bold text-slate-400" data-i18n="card_authority_action">Authority Action</div>
                    <div id="particular-urgency" class="text-xs font-bold text-slate-800 mt-1">Routine Monitoring</div>
                    <div id="particular-action-sub" class="text-[10px] text-slate-500" data-i18n="card_action_guideline">Action guideline</div>
                </div>
            </div>

            <!-- Affected Roads in this Upazilla -->
            <div class="text-xs text-slate-600 bg-white/70 p-2.5 rounded-lg border border-sky-100 flex items-start gap-2">
                <i data-lucide="route" class="w-4 h-4 text-sky-600 shrink-0 mt-0.5"></i>
                <div>
                    <span class="font-bold text-slate-700" data-i18n="card_major_routes">Major Affected Routes in this Upazilla: </span>
                    <span id="particular-roads" class="text-slate-600">Teligati Road, Khulna-Jashore Highway, Fulbarigate Junction</span>
                </div>
            </div>
        </div>

        <!-- Upazilla Density Ranking Leaderboard (Descending Order) -->
        <div class="space-y-2">
            <div class="flex items-center justify-between text-xs font-bold text-slate-700">
                <span class="flex items-center gap-1.5">
                    <i data-lucide="trending-down" class="w-3.5 h-3.5 text-rose-600"></i>
                    <span id="geo-table-heading" data-i18n="table_density_heading">Upazilla Pothole Density Ratio (Ranked in Descending Order)</span>
                </span>
                <span class="text-[11px] text-slate-400 font-normal" data-i18n="table_density_sub">Click any row to inspect or focus GIS map</span>
            </div>

            <!-- Clean Table / List of Ranked Upazillas -->
            <div class="overflow-x-auto rounded-lg border border-slate-200">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="bg-slate-50 text-slate-600 text-[11px] font-bold uppercase tracking-wider border-b border-slate-200">
                            <th class="py-2.5 px-3.5 w-12 text-center" data-i18n="th_rank">Rank</th>
                            <th class="py-2.5 px-3.5" data-i18n="th_upazilla">Upazilla</th>
                            <th class="py-2.5 px-3.5" data-i18n="th_district_div">District & Division</th>
                            <th class="py-2.5 px-3.5 text-center" data-i18n="th_potholes_count">Potholes Count</th>
                            <th class="py-2.5 px-3.5 w-64" data-i18n="th_density_ratio">Density Ratio (% of All Hazards)</th>
                            <th class="py-2.5 px-3.5 text-center" data-i18n="th_severity_profile">Severity Profile</th>
                            <th class="py-2.5 px-3.5" data-i18n="th_repair_urgency">Repair Urgency</th>
                            <th class="py-2.5 px-3.5 text-right" data-i18n="th_actions">Actions</th>
                        </tr>
                    </thead>
                    <tbody id="upazilla-density-body" class="divide-y divide-slate-100 text-xs">
                        <tr>
                            <td colspan="8" class="text-center py-6 text-slate-400" data-i18n="table_loading_analytics">
                                Loading upazilla-wise density analytics...
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>

    </section>

    <!-- Density Analysis Graphical Segment -->
    <section data-auth-view="density-analysis" class="hidden bg-white border border-slate-200/90 rounded-xl p-3.5 sm:p-4 shadow-xs space-y-3">
        <div class="flex flex-col md:flex-row md:items-center justify-between gap-2.5 border-b border-slate-100 pb-2.5">
            <div class="flex items-center gap-2.5">
                <div class="w-8 h-8 rounded-xl bg-rose-50 text-rose-600 flex items-center justify-center border border-rose-200">
                    <i data-lucide="line-chart" class="w-4 h-4"></i>
                </div>
                <div>
                    <h2 class="text-sm sm:text-base font-bold text-slate-900" data-i18n="sidebar_density_analysis">Density Analysis</h2>
                    <p class="text-xs text-slate-500" id="auth-da-sub">Daily pothole records vs repaired potholes across upazillas.</p>
                </div>
            </div>
        </div>

        <div class="bg-slate-50/80 border border-slate-200/90 rounded-xl p-2.5">
            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-2.5">
                <div>
                    <label class="block text-xs font-semibold text-slate-600 mb-1" data-i18n="geo_select_division">1. Select Division</label>
                    <select id="auth-da-div" onchange="onAuthDaDivChange()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 cursor-pointer">
                        <option value="all" data-i18n="geo_all_divisions">All Divisions</option>
                    </select>
                </div>
                <div>
                    <label class="block text-xs font-semibold text-slate-600 mb-1" data-i18n="geo_select_district">2. Select District</label>
                    <select id="auth-da-dist" onchange="onAuthDaDistChange()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 cursor-pointer">
                        <option value="all" data-i18n="geo_all_districts">All Districts</option>
                    </select>
                </div>
                <div>
                    <label class="block text-xs font-semibold text-slate-600 mb-1" data-i18n="geo_select_upazilla">3. Select Upazilla</label>
                    <select id="auth-da-upz" onchange="renderAuthDensityAnalysis()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-1.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500 cursor-pointer">
                        <option value="all" data-i18n="geo_all_upazillas">All Upazillas</option>
                    </select>
                </div>
                <div class="flex items-end">
                    <button type="button" onclick="resetAuthDaFilters()"
                            class="w-full bg-slate-200/70 hover:bg-slate-200 text-slate-700 font-bold py-1.5 px-3 rounded-lg text-xs transition flex items-center justify-center gap-1.5 cursor-pointer">
                        <i data-lucide="rotate-ccw" class="w-3.5 h-3.5"></i>
                        <span data-i18n="geo_reset_filters">Reset Filters</span>
                    </button>
                </div>
            </div>
        </div>

        <div id="auth-upazilla-density-wave"></div>
    </section>

    <!-- Authority Database Management Section -->
    <section data-auth-view="records" class="hidden bg-white border border-slate-200/90 rounded-xl p-5 shadow-xs space-y-4">
        
        <!-- Section Header & Filter Controls -->
        <div class="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-slate-100">
            <div>
                <h2 class="text-lg font-bold text-slate-900 flex items-center gap-2">
                    <i data-lucide="database" class="w-5 h-5 text-sky-600"></i>
                    <span data-i18n="records_title">Road Hazard & Pothole Records</span>
                </h2>
                <span id="filter-count" class="text-sm text-slate-500 font-medium" data-i18n="records_loading">Loading records...</span>
            </div>

            <!-- Filters Bar -->
            <div class="flex flex-wrap items-center gap-2">
                <!-- Search Input -->
                <div class="relative">
                    <i data-lucide="search" class="w-4 h-4 text-slate-400 absolute left-3 top-2.5"></i>
                    <input type="text" id="search-input" placeholder="Search by ID, User, Road..." data-i18n-placeholder="search_records_placeholder" 
                           class="bg-slate-50 border border-slate-200 rounded-lg pl-9 pr-3 py-2 text-sm text-slate-800 placeholder-slate-400 focus:outline-none focus:bg-white focus:border-sky-500 w-52 sm:w-60 transition">
                </div>

                <!-- Citizen / User Filter -->
                <select id="filter-user" class="bg-slate-50 border border-slate-200 rounded-lg px-3 py-2 text-sm text-slate-700 focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                    <option value="all" data-i18n="filter_all_users">All Users</option>
                </select>

                <!-- Severity Filter -->
                <select id="filter-severity" class="bg-slate-50 border border-slate-200 rounded-lg px-3 py-2 text-sm text-slate-700 focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                    <option value="all" data-i18n="filter_all_severities">All Severities</option>
                    <option value="CRITICAL" data-i18n="filter_critical">Critical</option>
                    <option value="HIGH" data-i18n="filter_high">High</option>
                    <option value="MEDIUM" data-i18n="filter_medium">Medium</option>
                    <option value="LOW" data-i18n="filter_low">Low</option>
                </select>

                <!-- Multi-Criteria Sort -->
                <select id="sort-by" onchange="applyFilters()" class="bg-slate-50 border border-slate-200 rounded-lg px-3 py-2 text-sm text-slate-700 font-semibold focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                    <option value="priority" data-i18n="sort_priority">Sort: Priority Score</option>
                    <option value="confirmations" data-i18n="sort_confirmations">Sort: Confirmations</option>
                    <option value="pending" data-i18n="sort_pending">Sort: Pending Repair</option>
                    <option value="severity" data-i18n="sort_severity">Sort: Severity</option>
                    <option value="newest" data-i18n="sort_newest">Sort: Newest</option>
                </select>

                <!-- Reset All Filters -->
                <button type="button" onclick="resetAllFilters()" class="px-3 py-2 bg-slate-50 hover:bg-slate-100 text-slate-600 rounded-lg text-sm font-semibold transition flex items-center gap-1.5 border border-slate-200 cursor-pointer">
                    <i data-lucide="rotate-ccw" class="w-4 h-4"></i>
                    <span data-i18n="btn_reset">Reset</span>
                </button>

                <!-- Export CSV Button -->
                <button onclick="exportToCSV()" class="px-3.5 py-2 bg-slate-100 hover:bg-slate-200 text-slate-700 rounded-lg text-sm font-semibold transition flex items-center gap-1.5 border border-slate-200 shadow-2xs cursor-pointer">
                    <i data-lucide="download" class="w-4 h-4"></i>
                    <span data-i18n="btn_export_csv">Export CSV</span>
                </button>
            </div>
        </div>

        <!-- Hierarchical Geographic Filter (Division -> District -> Upazilla + Quick Search) -->
        <div class="bg-slate-50/80 border border-slate-200/90 rounded-xl p-3.5 space-y-3">
            <div class="text-xs font-bold text-slate-700 flex items-center gap-1.5">
                <i data-lucide="filter" class="w-3.5 h-3.5 text-sky-600"></i>
                <span data-i18n="geo_filter_title">Division &rarr; District &rarr; Upazilla</span>
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-2.5">
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_division">1. Select Division</label>
                    <select id="rec-geo-division" onchange="onRecDivisionChange()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_divisions">All Divisions</option>
                    </select>
                </div>
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_district">2. Select District</label>
                    <select id="rec-geo-district" onchange="onRecDistrictChange()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_districts">All Districts</option>
                    </select>
                </div>
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_select_upazilla">3. Select Upazilla</label>
                    <select id="rec-geo-upazilla" onchange="applyFilters()"
                            class="w-full bg-white border border-slate-200 rounded-lg px-2.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500 transition cursor-pointer">
                        <option value="all" data-i18n="geo_all_upazillas">All Upazillas</option>
                    </select>
                </div>
                <div>
                    <label class="block text-sm font-semibold text-slate-600 mb-1.5" data-i18n="geo_search_label">Quick Upazilla Search</label>
                    <div class="relative">
                        <i data-lucide="search" class="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-2.5"></i>
                        <input type="text" id="rec-geo-search" oninput="applyFilters()" placeholder="Type upazilla name..." data-i18n-placeholder="geo_search_placeholder"
                               class="w-full bg-white border border-slate-200 rounded-lg pl-8 pr-2 py-2 text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:border-sky-500 transition">
                    </div>
                </div>
                <div class="flex items-end">
                    <button type="button" onclick="resetRecGeoFilters()"
                            class="w-full bg-slate-200/70 hover:bg-slate-200 text-slate-700 font-bold py-2 px-3 rounded-lg text-xs transition flex items-center justify-center gap-1.5 cursor-pointer">
                        <i data-lucide="rotate-ccw" class="w-3.5 h-3.5"></i>
                        <span data-i18n="geo_reset_filters">Reset Filters</span>
                    </button>
                </div>
            </div>
        </div>

        <!-- Clean Data Table -->
        <div class="overflow-x-auto rounded-lg border border-slate-200">
            <table class="w-full text-left border-collapse">
                <thead>
                    <tr class="bg-slate-50 text-slate-600 text-xs font-bold uppercase tracking-wider border-b border-slate-200">
                        <th class="py-3.5 px-4" data-i18n="th_photo">Photo</th>
                        <th class="py-3.5 px-4" data-i18n="th_id_date">Record ID & Date</th>
                        <th class="py-3.5 px-4" data-i18n="th_location_short">Location</th>
                        <th class="py-3.5 px-4" data-i18n="th_status">Lifecycle Status</th>
                        <th class="py-3.5 px-4 text-right">Details</th>
                    </tr>
                </thead>
                <tbody id="reports-table-body" class="divide-y divide-slate-100 text-sm">
                    <tr>
                        <td colspan="5" class="text-center py-10 text-slate-400" data-i18n="table_loading_records">
                            Loading hazard records from all app users...
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>
    </section>

    <!-- VERIFIED REPAIRED POTHOLES SEGMENT (ENGINEERING SIGN-OFF ARCHIVE) -->
    <section id="verified-repaired-section" data-auth-view="verified" class="hidden bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-6 shadow-sm space-y-5">
        <!-- Section Header -->
        <div class="flex flex-col md:flex-row md:items-center justify-between gap-4 pb-4 border-b border-slate-100">
            <div class="flex items-center gap-3">
                <div class="w-10 h-10 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center border border-emerald-200 shadow-2xs">
                    <i data-lucide="badge-check" class="w-5 h-5"></i>
                </div>
                <div>
                    <h3 class="text-base sm:text-lg font-bold text-slate-900" id="heading-verified-potholes">
                        Verified Repaired Potholes
                    </h3>
                    <p class="text-xs text-slate-500" id="sub-verified-potholes">
                        Official log of field-repaired hazards inspected and certified with before-and-after proof.
                    </p>
                </div>
            </div>

            <!-- Two Options Toggle: Verified By Me vs Verified By Others (Whole Bangladesh) -->
            <div class="inline-flex bg-slate-100 p-1 rounded-xl border border-slate-200 select-none shadow-2xs">
                <button type="button" id="btn-verified-me" onclick="setVerifiedTab('me')"
                        class="px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer bg-white text-emerald-800 shadow-xs">
                    <i data-lucide="user-check" class="w-4 h-4 text-emerald-600"></i>
                    <span id="txt-verified-by-me">Verified by Me</span>
                    <span id="badge-count-verified-me" class="ml-1 px-1.5 py-0.5 rounded-full text-[10px] font-bold bg-emerald-100 text-emerald-800">0</span>
                </button>
                <button type="button" id="btn-verified-others" onclick="setVerifiedTab('others')"
                        class="px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer text-slate-600 hover:text-slate-900">
                    <i data-lucide="globe" class="w-4 h-4 text-slate-500"></i>
                    <span id="txt-verified-by-others">Verified by Others (Whole Bangladesh)</span>
                    <span id="badge-count-verified-others" class="ml-1 px-1.5 py-0.5 rounded-full text-[10px] font-bold bg-slate-200 text-slate-700">0</span>
                </button>
            </div>
        </div>

        <!-- Filter & Search Controls: Upazillawise search option -->
        <div class="flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 pt-1">
            <div class="flex items-center gap-2 flex-wrap">
                <div class="relative min-w-[200px]">
                    <select id="verified-upazilla-filter" onchange="renderVerifiedPotholesTable()"
                            class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs font-semibold text-slate-800 focus:outline-none focus:border-emerald-500 transition cursor-pointer">
                        <option value="all">All Upazillas (সমগ্র উপজেলা)</option>
                    </select>
                </div>
                <span class="text-xs text-slate-500 font-medium" id="verified-records-summary">Showing 0 verified records</span>
            </div>

            <!-- Search inside verified segment -->
            <div class="relative min-w-[260px]">
                <i data-lucide="search" class="w-4 h-4 text-slate-400 absolute left-3 top-2.5"></i>
                <input type="text" id="verified-search-input" oninput="renderVerifiedPotholesTable()"
                       placeholder="Search by ID, Road, Verifier, Crew..."
                       class="w-full pl-9 pr-3 py-1.5 text-xs bg-slate-50 border border-slate-200 rounded-xl focus:outline-none focus:border-emerald-500 transition">
            </div>
        </div>

        <!-- Verified Repaired Table -->
        <div class="overflow-x-auto">
            <table class="w-full text-left border-collapse text-xs">
                <thead class="bg-slate-50/80 text-[11px] font-bold uppercase text-slate-500 border-b border-slate-200">
                    <tr>
                        <th class="py-3 px-4" id="th-v-repaired-photo">Repaired Photo</th>
                        <th class="py-3 px-4" id="th-v-original-photo">Before Repair</th>
                        <th class="py-3 px-4" id="th-v-id-road">Defect ID & Road</th>
                        <th class="py-3 px-4" id="th-v-location">Upazilla & District</th>
                        <th class="py-3 px-4" id="th-v-repaired-by">Repaired by Crew</th>
                        <th class="py-3 px-4" id="th-v-verified-by">Verified by Authority</th>
                        <th class="py-3 px-4 text-right" id="th-v-actions">Map Action</th>
                    </tr>
                </thead>
                <tbody id="verified-table-body" class="divide-y divide-slate-100">
                    <tr>
                        <td colspan="7" class="text-center py-8 text-slate-400">
                            No verified repaired potholes in this view.
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>
    </section>

    <?php if (($currentUser['role'] ?? '') === 'admin'): ?>
    <!-- ================= ADMIN SEGMENT 1: PENDING REQUESTS ================= -->
    <section data-auth-view="pending-requests" class="hidden space-y-6">
        <div class="bg-white border border-slate-200/90 rounded-2xl p-5 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div class="flex items-center gap-3">
                <div class="w-10 h-10 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center border border-amber-200 shrink-0">
                    <i data-lucide="user-check" class="w-5 h-5"></i>
                </div>
                <div>
                    <h2 class="text-xl sm:text-2xl font-extrabold text-slate-900" data-i18n="admin_pending_title">Pending Account Requests</h2>
                    <p class="text-xs sm:text-sm text-slate-500 mt-0.5" data-i18n="admin_pending_subtitle">Verify AMIEB credentials and Licence PDF before approving Authority or Crew access</p>
                </div>
            </div>
            <button type="button" onclick="loadAdminPendingRequests()" class="px-3.5 py-2 rounded-xl bg-slate-100 hover:bg-slate-200 text-xs font-bold text-slate-700 border border-slate-200 flex items-center gap-1.5 cursor-pointer self-start sm:self-auto">
                <i data-lucide="refresh-cw" class="w-3.5 h-3.5"></i>
                <span data-i18n="map_refresh_btn">Refresh</span>
            </button>
        </div>

        <!-- Segmented Toggle: Authority vs Crew -->
        <div class="flex items-center justify-between flex-wrap gap-3">
            <div class="inline-flex items-center bg-slate-100 p-1 rounded-xl border border-slate-200 select-none shadow-2xs" role="tablist">
                <button type="button" id="pending-tab-authority" onclick="switchAdminPendingTab('authority')"
                        class="px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-sky-700 shadow-xs cursor-pointer flex items-center gap-2">
                    <i data-lucide="shield-check" class="w-4 h-4"></i>
                    <span data-i18n="admin_tab_authority">Authority</span>
                    <span id="pending-auth-count" class="px-2 py-0.5 rounded-full text-[11px] font-extrabold bg-sky-50 text-sky-700 border border-sky-200">0</span>
                </button>
                <button type="button" id="pending-tab-crew" onclick="switchAdminPendingTab('crew')"
                        class="px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm text-slate-600 hover:text-slate-900 cursor-pointer flex items-center gap-2">
                    <i data-lucide="hard-hat" class="w-4 h-4"></i>
                    <span data-i18n="admin_tab_crew">Crew</span>
                    <span id="pending-crew-count" class="px-2 py-0.5 rounded-full text-[11px] font-extrabold bg-amber-50 text-amber-700 border border-amber-200">0</span>
                </button>
            </div>
        </div>

        <!-- Authority Pending Requests -->
        <div id="pending-authority-panel" class="bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-6 shadow-xs space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3.5">
                <div class="flex items-center gap-3">
                    <span class="w-9 h-9 rounded-lg bg-sky-50 text-sky-600 border border-sky-200 flex items-center justify-center">
                        <i data-lucide="shield-check" class="w-5 h-5"></i>
                    </span>
                    <h3 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="admin_pending_authority_heading">Authority Requests</h3>
                </div>
            </div>
            <div class="overflow-x-auto">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="border-b border-slate-200 text-sm sm:text-base font-extrabold text-slate-700 bg-slate-50/70">
                            <th class="py-3.5 px-4" data-i18n="admin_th_request_id">Request ID</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_name">Name</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_role">Role</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_district">District</th>
                            <th class="py-3.5 px-4 text-right" data-i18n="th_actions">Actions</th>
                        </tr>
                    </thead>
                    <tbody id="pending-authority-tbody" class="divide-y divide-slate-100 text-sm sm:text-base text-slate-700">
                        <tr><td colspan="5" class="py-6 text-center text-slate-400 text-sm">Loading...</td></tr>
                    </tbody>
                </table>
            </div>
        </div>

        <!-- Crew Pending Requests -->
        <div id="pending-crew-panel" class="hidden bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-6 shadow-xs space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3.5">
                <div class="flex items-center gap-3">
                    <span class="w-9 h-9 rounded-lg bg-amber-50 text-amber-600 border border-amber-200 flex items-center justify-center">
                        <i data-lucide="hard-hat" class="w-5 h-5"></i>
                    </span>
                    <h3 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="admin_pending_crew_heading">Crew Requests</h3>
                </div>
            </div>
            <div class="overflow-x-auto">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="border-b border-slate-200 text-sm sm:text-base font-extrabold text-slate-700 bg-slate-50/70">
                            <th class="py-3.5 px-4" data-i18n="admin_th_request_id">Request ID</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_name">Name</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_role">Role</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_district">District</th>
                            <th class="py-3.5 px-4 text-right" data-i18n="th_actions">Actions</th>
                        </tr>
                    </thead>
                    <tbody id="pending-crew-tbody" class="divide-y divide-slate-100 text-sm sm:text-base text-slate-700">
                        <tr><td colspan="5" class="py-6 text-center text-slate-400 text-sm">Loading...</td></tr>
                    </tbody>
                </table>
            </div>
        </div>
    </section>

    <!-- ================= ADMIN SEGMENT 2: VALID REGISTERED USERS ================= -->
    <section data-auth-view="valid-users" class="hidden space-y-6">
        <div class="bg-white border border-slate-200/90 rounded-2xl p-5 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div class="flex items-center gap-3">
                <div class="w-10 h-10 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center border border-emerald-200 shrink-0">
                    <i data-lucide="users" class="w-5 h-5"></i>
                </div>
                <div>
                    <h2 class="text-xl sm:text-2xl font-extrabold text-slate-900" data-i18n="admin_valid_title">Registered Valid Users</h2>
                    <p class="text-xs sm:text-sm text-slate-500 mt-0.5" data-i18n="admin_valid_subtitle">All approved and active Road Authority and Construction Crew accounts</p>
                </div>
            </div>
            <div class="flex items-center gap-2">
                <input type="text" id="valid-users-search" oninput="renderAdminValidUsers()" placeholder="Search name, email, district..."
                       data-i18n-placeholder="admin_valid_search_ph"
                       class="bg-slate-50 border border-slate-200 rounded-xl px-3 py-1.5 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500">
                <button type="button" onclick="loadAdminValidUsers()" class="px-3.5 py-2 rounded-xl bg-slate-100 hover:bg-slate-200 text-xs font-bold text-slate-700 border border-slate-200 flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="refresh-cw" class="w-3.5 h-3.5"></i>
                    <span data-i18n="map_refresh_btn">Refresh</span>
                </button>
            </div>
        </div>

        <!-- Segmented Toggle: Registered Authorities vs Registered Crews -->
        <div class="flex items-center justify-between flex-wrap gap-3">
            <div class="inline-flex items-center bg-slate-100 p-1 rounded-xl border border-slate-200 select-none shadow-2xs" role="tablist">
                <button type="button" id="valid-tab-authority" onclick="switchAdminValidTab('authority')"
                        class="px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-sky-700 shadow-xs cursor-pointer flex items-center gap-2">
                    <i data-lucide="shield-check" class="w-4 h-4"></i>
                    <span data-i18n="admin_tab_authority">Authority</span>
                    <span id="valid-auth-count" class="px-2 py-0.5 rounded-full text-[11px] font-extrabold bg-sky-50 text-sky-700 border border-sky-200">0</span>
                </button>
                <button type="button" id="valid-tab-crew" onclick="switchAdminValidTab('crew')"
                        class="px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm text-slate-600 hover:text-slate-900 cursor-pointer flex items-center gap-2">
                    <i data-lucide="hard-hat" class="w-4 h-4"></i>
                    <span data-i18n="admin_tab_crew">Crew</span>
                    <span id="valid-crew-count" class="px-2 py-0.5 rounded-full text-[11px] font-extrabold bg-amber-50 text-amber-700 border border-amber-200">0</span>
                </button>
            </div>
        </div>

        <!-- Valid Authority Users -->
        <div id="valid-authority-panel" class="bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-6 shadow-xs space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3.5">
                <div class="flex items-center gap-3">
                    <span class="w-9 h-9 rounded-lg bg-sky-50 text-sky-600 border border-sky-200 flex items-center justify-center">
                        <i data-lucide="shield-check" class="w-5 h-5"></i>
                    </span>
                    <h3 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="admin_valid_authority_heading">Registered Authorities</h3>
                </div>
            </div>
            <div class="overflow-x-auto">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="border-b border-slate-200 text-sm sm:text-base font-extrabold text-slate-700 bg-slate-50/70">
                            <th class="py-3.5 px-4" data-i18n="admin_th_name">Name</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_role">Role</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_district">District</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_amieb">AMIEB No.</th>
                            <th class="py-3.5 px-4" data-i18n="profile_email">Email Address</th>
                            <th class="py-3.5 px-4 text-right" data-i18n="th_actions">Actions</th>
                        </tr>
                    </thead>
                    <tbody id="valid-authority-tbody" class="divide-y divide-slate-100 text-sm sm:text-base text-slate-700">
                        <tr><td colspan="6" class="py-6 text-center text-slate-400 text-sm">Loading...</td></tr>
                    </tbody>
                </table>
            </div>
        </div>

        <!-- Valid Crew Users -->
        <div id="valid-crew-panel" class="hidden bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-6 shadow-xs space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3.5">
                <div class="flex items-center gap-3">
                    <span class="w-9 h-9 rounded-lg bg-amber-50 text-amber-600 border border-amber-200 flex items-center justify-center">
                        <i data-lucide="hard-hat" class="w-5 h-5"></i>
                    </span>
                    <h3 class="text-lg sm:text-xl font-bold text-slate-900" data-i18n="admin_valid_crew_heading">Registered Crews</h3>
                </div>
            </div>
            <div class="overflow-x-auto">
                <table class="w-full text-left border-collapse">
                    <thead>
                        <tr class="border-b border-slate-200 text-sm sm:text-base font-extrabold text-slate-700 bg-slate-50/70">
                            <th class="py-3.5 px-4" data-i18n="admin_th_name">Name</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_role">Role</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_district">District</th>
                            <th class="py-3.5 px-4" data-i18n="admin_th_amieb">AMIEB No.</th>
                            <th class="py-3.5 px-4" data-i18n="profile_email">Email Address</th>
                            <th class="py-3.5 px-4 text-right" data-i18n="th_actions">Actions</th>
                        </tr>
                    </thead>
                    <tbody id="valid-crew-tbody" class="divide-y divide-slate-100 text-sm sm:text-base text-slate-700">
                        <tr><td colspan="6" class="py-6 text-center text-slate-400 text-sm">Loading...</td></tr>
                    </tbody>
                </table>
            </div>
        </div>
    </section>
    <?php endif; ?>

</main>

<!-- Detailed Inspection Modal (Clean Administrative Modal) -->
<div id="inspection-modal" class="fixed inset-0 z-50 hidden bg-slate-900/40 backdrop-blur-xs items-center justify-center p-4 overflow-y-auto">
    <div class="bg-white border border-slate-200 rounded-2xl max-w-4xl w-full max-h-[92vh] overflow-y-auto shadow-xl p-6 text-slate-800 space-y-5">
        
        <!-- Modal Top Bar -->
        <div class="flex items-start justify-between border-b border-slate-100 pb-3">
            <div>
                <div class="flex items-center gap-2 mb-1">
                    <span id="modal-report-id" class="text-xs font-mono font-bold text-sky-700">RPT-1792217799588</span>
                    <span class="text-slate-300">&bull;</span>
                    <span id="modal-status-badge" class="text-[10px] uppercase font-bold tracking-wider px-2 py-0.5 rounded bg-slate-100 text-slate-700 border border-slate-200">
                        DETECTED
                    </span>
                </div>
                <h3 id="modal-title" class="text-lg font-bold text-slate-900" data-i18n="modal_details_title">Pothole Defect Details</h3>
            </div>
            <div class="flex items-center gap-3">
                <span id="modal-severity-badge" class="px-2.5 py-0.5 rounded text-xs font-bold uppercase tracking-wider bg-rose-50 text-rose-700 border border-rose-200">
                    HIGH
                </span>
                <button onclick="closeInspectionModal()" class="w-8 h-8 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-500 hover:text-slate-800 flex items-center justify-center transition text-lg font-semibold cursor-pointer">
                    &times;
                </button>
            </div>
        </div>

        <!-- Body Grid: Left = Photographic Evidence & AI Metrics, Right = Authority Action -->
        <div class="grid grid-cols-1 lg:grid-cols-12 gap-5">
            
            <!-- Left Side -->
            <div class="lg:col-span-7 space-y-4">
                
                <!-- Main Detection Image Box with AI Bounding Box Overlay -->
                <div class="relative rounded-xl bg-slate-950 overflow-hidden border border-slate-200 shadow-2xs">
                    <div class="absolute top-2.5 left-2.5 z-20 flex items-center gap-1.5 bg-slate-900/80 backdrop-blur px-2.5 py-1 rounded-md text-[11px] text-white font-medium">
                        <span class="w-2 h-2 rounded-full bg-rose-500 animate-pulse"></span>
                        <span id="modal-photo-caption" data-i18n="modal_photo_caption">Field Mobile Photo & AI Detections</span>
                    </div>
                    <div class="relative w-full h-80 flex items-center justify-center">
                        <img id="modal-image" src="" alt="Detection Preview" class="w-full h-full object-contain">
                        <div id="modal-boxes-overlay" class="absolute inset-0 pointer-events-none"></div>
                    </div>
                </div>

                <!-- Citizen Contributor Info -->
                <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 flex items-center justify-between text-xs">
                    <div class="flex items-center gap-3">
                        <div id="modal-user-avatar" class="w-9 h-9 rounded-full bg-sky-600 flex items-center justify-center text-xs font-black text-white shrink-0 shadow-xs">
                            U
                        </div>
                        <div>
                            <div class="text-[10px] text-slate-500 uppercase font-semibold" data-i18n="modal_submitted_by">Submitted by Citizen Scanner</div>
                            <div id="modal-user-name" class="font-bold text-slate-900 text-sm">Munem Shahriar</div>
                            <div id="modal-user-device" class="text-[11px] text-slate-500 flex items-center gap-1 mt-0.5">
                                <i data-lucide="smartphone" class="w-3 h-3"></i>
                                <span>Samsung Galaxy S23 Ultra</span>
                            </div>
                        </div>
                    </div>
                    <div class="text-right">
                        <span id="modal-user-id" class="px-2 py-0.5 rounded bg-white border border-slate-200 font-mono text-[10px] text-sky-800 font-semibold">user_munem_01</span>
                        <div id="modal-user-phone" class="text-[11px] text-slate-500 mt-1"></div>
                    </div>
                </div>

                <!-- AI Detection Metrics -->
                <div>
                    <h4 class="text-xs font-bold text-slate-600 uppercase tracking-wider mb-2" data-i18n="modal_ai_assessment">AI Defect Assessment</h4>
                    <div class="grid grid-cols-3 gap-2">
                        <div class="bg-slate-50 p-3 rounded-lg border border-slate-200 text-center">
                            <i data-lucide="check-circle" class="w-4 h-4 text-sky-600 mx-auto mb-1"></i>
                            <div id="modal-conf" class="text-base font-extrabold text-slate-900">66.0%</div>
                            <div class="text-[10px] text-slate-500 font-medium" data-i18n="modal_confidence">Confidence</div>
                        </div>
                        <div class="bg-slate-50 p-3 rounded-lg border border-slate-200 text-center">
                            <i data-lucide="gauge" class="w-4 h-4 text-rose-600 mx-auto mb-1"></i>
                            <div id="modal-sev-text" class="text-base font-extrabold text-rose-600">High</div>
                            <div class="text-[10px] text-slate-500 font-medium" data-i18n="modal_severity">Severity</div>
                        </div>
                        <div class="bg-slate-50 p-3 rounded-lg border border-slate-200 text-center">
                            <i data-lucide="grid" class="w-4 h-4 text-purple-600 mx-auto mb-1"></i>
                            <div id="modal-defects" class="text-base font-extrabold text-slate-900">2 detected</div>
                            <div class="text-[10px] text-slate-500 font-medium" data-i18n="modal_total_defects">Total Defects</div>
                        </div>
                    </div>

                    <!-- Physical Dimensions -->
                    <div class="grid grid-cols-4 gap-2 mt-2">
                        <div class="bg-slate-50 p-2 rounded-lg border border-slate-200 text-center">
                            <div class="text-[9px] text-slate-500 uppercase font-bold" data-i18n="modal_dim_type">Type</div>
                            <div id="modal-damage-type" class="text-xs font-bold text-slate-800 truncate mt-0.5">Pothole</div>
                        </div>
                        <div class="bg-slate-50 p-2 rounded-lg border border-slate-200 text-center">
                            <div class="text-[9px] text-slate-500 uppercase font-bold" data-i18n="modal_dim_depth">Est. Depth</div>
                            <div id="modal-depth" class="text-xs font-bold text-amber-700 mt-0.5">-- cm</div>
                        </div>
                        <div class="bg-slate-50 p-2 rounded-lg border border-slate-200 text-center">
                            <div class="text-[9px] text-slate-500 uppercase font-bold" data-i18n="modal_dim_crack_width">Crack Width</div>
                            <div id="modal-crack-width" class="text-xs font-bold text-sky-700 mt-0.5">-- mm</div>
                        </div>
                        <div class="bg-slate-50 p-2 rounded-lg border border-slate-200 text-center">
                            <div class="text-[9px] text-slate-500 uppercase font-bold" data-i18n="modal_dim_area">Damage Area</div>
                            <div id="modal-area" class="text-xs font-bold text-emerald-700 mt-0.5">-- m²</div>
                        </div>
                    </div>
                </div>

                <!-- Breakdown -->
                <div>
                    <div class="flex items-center justify-between mb-2">
                        <h4 class="text-xs font-bold text-slate-600 uppercase tracking-wider" data-i18n="modal_defect_breakdown">Defect Breakdown</h4>
                        <span id="modal-hazard-count" class="text-[10px] font-bold px-2 py-0.5 rounded bg-slate-100 text-slate-700 border border-slate-200">2 Items</span>
                    </div>
                    <div id="modal-breakdown-list" class="space-y-1.5">
                        <!-- Populated via JS -->
                    </div>
                </div>

                <!-- Location & GPS -->
                <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 space-y-1.5">
                    <h4 class="text-xs font-bold text-slate-600 uppercase tracking-wider" data-i18n="modal_geo_coords">Geographic Coordinates</h4>
                    <div class="flex items-center justify-between">
                        <div class="flex items-center gap-2 text-xs font-semibold text-slate-800">
                            <i data-lucide="map-pin" class="w-4 h-4 text-sky-600"></i>
                            <span id="modal-gps">GPS Coordinates</span>
                        </div>
                        <a id="modal-gmaps-link" href="#" target="_blank" class="text-xs text-sky-600 hover:text-sky-700 font-semibold flex items-center gap-1">
                            <span data-i18n="modal_open_gmaps">Open in Google Maps</span>
                            <i data-lucide="external-link" class="w-3 h-3"></i>
                        </a>
                    </div>
                    <p id="modal-road-name" class="text-xs text-slate-600">Road name</p>
                    <p id="modal-latlng-text" class="text-[11px] font-mono text-slate-400"></p>
                </div>

                <!-- Model Notes -->
                <div class="bg-slate-50 p-3 rounded-lg border border-slate-200">
                    <span class="text-[10px] uppercase font-bold text-slate-500 block mb-1" data-i18n="modal_model_notes">Model Inference Notes</span>
                    <p id="modal-inference" class="text-xs text-slate-600 font-mono"></p>
                </div>

            </div>

            <!-- Right: Authority Management & Workflow Panel -->
            <div class="lg:col-span-5 bg-slate-50 p-5 rounded-xl border border-slate-200 space-y-4">
                <div class="border-b border-slate-200 pb-3">
                    <h4 class="text-sm font-bold text-slate-900 flex items-center gap-2">
                        <i data-lucide="clipboard-check" class="w-4 h-4 text-sky-600"></i>
                        <span data-i18n="modal_authority_workflow">Authority Action & Repair Workflow</span>
                    </h4>
                    <p class="text-xs text-slate-500" data-i18n="modal_workflow_sub">Update maintenance status, assign repair crews and log field notes</p>
                </div>

                <form id="authority-action-form" onsubmit="handleAuthorityFormSubmit(event)" class="space-y-3.5">
                    <input type="hidden" id="form-report-id" name="report_id" value="">

                    <?php $isCentralAdminRole = (($currentUser['role'] ?? '') === 'admin'); ?>
                    <?php if ($isCentralAdminRole): ?>
                    <div class="p-2.5 rounded-lg bg-indigo-50 border border-indigo-200 text-xs font-semibold text-indigo-800 flex items-center gap-2">
                        <i data-lucide="eye" class="w-4 h-4 shrink-0"></i>
                        <span data-i18n="admin_readonly_notice">View-Only Mode: Central Admin can inspect running status, but cannot modify hazard statuses.</span>
                    </div>
                    <?php endif; ?>

                    <!-- Status Selector -->
                    <div>
                        <label class="block text-xs font-semibold text-slate-700 mb-1" data-i18n="modal_form_status">Lifecycle Status</label>
                        <select id="form-status" name="status" <?= $isCentralAdminRole ? 'disabled' : '' ?> class="w-full bg-white border border-slate-200 rounded-lg px-3 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500 <?= $isCentralAdminRole ? 'bg-slate-100 cursor-not-allowed opacity-80' : 'cursor-pointer' ?>">
                            <option value="reported" data-i18n="modal_opt_reported">⏳ Pending Inspection</option>
                            <option value="verified" data-i18n="modal_opt_verified">🔍 Field Verified</option>
                            <option value="assigned" data-i18n="modal_opt_assigned">👷 Crew Assigned</option>
                            <option value="under_repair" data-i18n="modal_opt_under_repair">🛠️ Under Repair</option>
                            <option value="resolved" data-i18n="modal_opt_resolved">✅ Repaired & Resolved</option>
                        </select>
                    </div>

                    <!-- Assign Contractor / Crew -->
                    <div>
                        <label class="block text-xs font-semibold text-slate-700 mb-1" data-i18n="modal_form_crew">Assigned Repair Crew / Team</label>
                        <input type="text" id="form-crew" name="assigned_crew" placeholder="e.g. Zone 2 Rapid Maintenance Team" data-i18n-placeholder="modal_form_crew_ph"
                                class="w-full bg-white border border-slate-200 rounded-lg px-3 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500">
                    </div>

                    <!-- Scheduled Date & Priority -->
                    <div class="grid grid-cols-2 gap-2.5">
                        <div>
                            <label class="block text-xs font-semibold text-slate-700 mb-1" data-i18n="modal_form_date">Scheduled Repair Date</label>
                            <input type="date" id="form-scheduled-date" name="scheduled_repair_date"
                                    class="w-full bg-white border border-slate-200 rounded-lg px-3 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500">
                        </div>
                        <div>
                            <label class="block text-xs font-semibold text-slate-700 mb-1">Dispatch Priority</label>
                            <select id="form-priority-level" name="priority_level" class="w-full bg-white border border-slate-200 rounded-lg px-3 py-2 text-xs text-slate-800 focus:outline-none focus:border-sky-500 cursor-pointer">
                                <option value="Urgent">🔴 Urgent</option>
                                <option value="Normal" selected>🟡 Normal</option>
                                <option value="Low">🔵 Low</option>
                            </select>
                        </div>
                    </div>

                    <!-- Inspection & Maintenance Notes -->
                    <div>
                        <label class="block text-xs font-semibold text-slate-700 mb-1" data-i18n="modal_form_notes">Authority Notes & Log</label>
                        <textarea id="form-notes" name="repair_notes" rows="3" placeholder="Enter inspection details, contractor estimates, or repair confirmation..." data-i18n-placeholder="modal_form_notes_ph"
                                  class="w-full bg-white border border-slate-200 rounded-lg p-2.5 text-xs text-slate-800 focus:outline-none focus:border-sky-500"></textarea>
                    </div>

                    <!-- Optional Completion Proof Photo -->
                    <div>
                        <label class="block text-xs font-semibold text-slate-700 mb-1" data-i18n="modal_form_proof">Upload Repair Proof Photo (Optional)</label>
                        <input type="file" name="repair_image" accept="image/*"
                               class="w-full text-xs text-slate-500 file:mr-3 file:py-1.5 file:px-3 file:rounded-md file:border-0 file:text-xs file:font-semibold file:bg-slate-200 file:text-slate-700 hover:file:bg-slate-300 cursor-pointer">
                    </div>

                    <?php if (!$isCentralAdminRole): ?>
                    <!-- Engineer Quick Controls -->
                    <div class="flex flex-wrap items-center gap-2 pt-1">
                        <button type="button" onclick="saveEngineerNotesOnly()" class="px-3 py-1.5 rounded-lg text-xs font-semibold bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 transition cursor-pointer">
                            Save Inspection Notes
                        </button>
                        <button type="button" onclick="markFalseDetection()" class="px-3 py-1.5 rounded-lg text-xs font-semibold bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition cursor-pointer">
                            Mark False Detection
                        </button>
                    </div>

                    <div class="pt-2 flex items-center justify-end gap-2 border-t border-slate-200">
                        <button type="button" onclick="closeInspectionModal()" class="px-3.5 py-1.5 rounded-lg text-xs font-semibold bg-white hover:bg-slate-100 text-slate-700 border border-slate-200 transition cursor-pointer" data-i18n="modal_btn_cancel">
                            Cancel
                        </button>
                        <button type="submit" class="px-4 py-1.5 rounded-lg text-xs font-bold bg-slate-900 hover:bg-slate-800 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer">
                            <i data-lucide="save" class="w-3.5 h-3.5"></i>
                            <span data-i18n="modal_btn_save">Save Action</span>
                        </button>
                    </div>
                    <?php else: ?>
                    <div class="pt-2 flex items-center justify-end gap-2 border-t border-slate-200">
                        <button type="button" onclick="closeInspectionModal()" class="px-4 py-1.5 rounded-lg text-xs font-semibold bg-white hover:bg-slate-100 text-slate-700 border border-slate-200 transition cursor-pointer" data-i18n="modal_btn_cancel">
                            Close
                        </button>
                    </div>
                    <?php endif; ?>
                </form>

            </div>

        </div>

    </div>
</div>

<!-- Load Application JS -->

<!-- ================= ASSIGN CONSTRUCTION CREW MODAL ================= -->
<div id="assign-crew-modal" class="fixed inset-0 z-50 hidden bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
    <div class="bg-white w-full max-w-lg rounded-2xl shadow-2xl border border-slate-200 overflow-hidden my-8">
        
        <div class="p-4 sm:p-5 bg-gradient-to-r from-amber-500 to-amber-600 text-white flex items-center justify-between">
            <div class="flex items-center gap-2">
                <i data-lucide="hard-hat" class="w-5 h-5"></i>
                <div>
                    <h3 class="font-bold text-base sm:text-lg" id="assign-modal-title">Assign Construction Crew</h3>
                    <p class="text-xs text-amber-100" id="assign-modal-sub">Select an active repair crew in this Upazilla</p>
                </div>
            </div>
            <button type="button" onclick="closeAssignCrewModal()" class="text-white/80 hover:text-white p-1 rounded-lg hover:bg-white/10 transition cursor-pointer">
                <i data-lucide="x" class="w-5 h-5"></i>
            </button>
        </div>

        <form id="form-assign-crew" onsubmit="submitAssignCrew(event)" class="p-5 space-y-4">
            <input type="hidden" id="assign-report-id">
            <input type="hidden" id="assign-upazilla">
            <input type="hidden" id="assign-district">

            <!-- Defect Summary Card -->
            <div class="p-3 bg-slate-50 rounded-xl border border-slate-200 flex items-center gap-3">
                <img id="assign-defect-img" src="" alt="Defect" class="w-14 h-14 rounded-lg object-cover border border-slate-300 shrink-0" onerror="this.src='uploads/potholes/rpt-1792217799588.jpg'">
                <div class="min-w-0 flex-1">
                    <div class="flex items-center gap-2">
                        <span class="font-bold text-slate-900 text-xs" id="assign-defect-id">RPT-XXXX</span>
                        <span class="px-2 py-0.5 rounded text-[10px] font-bold" id="assign-defect-sev">HIGH</span>
                    </div>
                    <div class="text-xs text-slate-700 font-semibold truncate mt-0.5" id="assign-defect-loc">Khan Jahan Ali, Khulna</div>
                    <div class="text-[11px] text-slate-500 truncate" id="assign-defect-road">Road Name</div>
                </div>
            </div>

            <!-- Crew Selection List -->
            <div>
                <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1.5 flex items-center justify-between">
                    <span>Available Crews in <strong id="assign-target-upazilla" class="text-amber-700"></strong></span>
                    <span class="text-[11px] text-slate-400 font-normal">Choose one crew to dispatch</span>
                </label>
                
                <div id="assign-crews-list" class="space-y-2 max-h-52 overflow-y-auto pr-1">
                    <!-- Populated dynamically via api/get_crews.php?upazilla=... -->
                </div>
            </div>

            <!-- Scheduled Repair Date -->
            <div>
                <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1">Scheduled Repair Date</label>
                <input type="date" id="assign-scheduled-date" class="w-full bg-slate-50 border border-slate-300 rounded-xl px-3 py-2 text-xs font-semibold text-slate-900 focus:outline-none focus:border-amber-500">
            </div>

            <!-- Directives / Notes -->
            <div>
                <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1">Directives / Repair Instructions</label>
                <textarea id="assign-notes" rows="2" placeholder="e.g. Priority repair before weekend traffic. Use cold mix compaction."
                          class="w-full bg-slate-50 border border-slate-300 rounded-xl p-2.5 text-xs text-slate-900 focus:outline-none focus:border-amber-500"></textarea>
            </div>

            <!-- Buttons -->
            <div class="flex items-center justify-end gap-2 pt-2 border-t border-slate-100">
                <button type="button" onclick="closeAssignCrewModal()" class="px-4 py-2 text-xs font-bold text-slate-600 hover:text-slate-800 transition cursor-pointer">
                    Cancel
                </button>
                <button type="submit" id="btn-confirm-assign"
                        class="px-5 py-2.5 bg-amber-600 hover:bg-amber-700 text-white text-xs font-bold rounded-xl shadow-md transition flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="user-check" class="w-4 h-4"></i>
                    <span>Confirm Crew Assignment</span>
                </button>
            </div>
        </form>
    </div>
</div>

<script src="assets/js/map.js?v=<?= time() ?>"></script>
<script src="assets/js/density_chart.js?v=<?= time() ?>"></script>
<script src="assets/js/app.js?v=<?= time() ?>"></script>
<?php if (($currentUser['role'] ?? '') === 'admin'): ?>
<script src="assets/js/admin_users.js?v=<?= time() ?>"></script>
<?php endif; ?>

<?php require_once __DIR__ . '/includes/footer.php'; ?>

<!-- Modal: View Repaired Photo & Sign-off Verification -->
<div id="repaired-photo-modal" class="fixed inset-0 z-50 hidden bg-slate-900/50 backdrop-blur-xs items-center justify-center p-4 overflow-y-auto">
    <div class="bg-white border border-slate-200 rounded-2xl max-w-3xl w-full max-h-[92vh] overflow-y-auto shadow-2xl p-6 text-slate-800 space-y-5">
        <!-- Top bar -->
        <div class="flex items-start justify-between border-b border-slate-100 pb-3">
            <div class="flex items-center gap-3">
                <div class="w-10 h-10 rounded-xl bg-emerald-50 text-emerald-700 flex items-center justify-center border border-emerald-200">
                    <i data-lucide="check-circle-2" class="w-6 h-6"></i>
                </div>
                <div>
                    <h3 class="text-lg font-bold text-slate-900" id="rpm-title">
                        Repair Completion Proof & Engineering Verification
                    </h3>
                    <p class="text-xs text-slate-500" id="rpm-sub">
                        Inspect the contractor crew's uploaded field photo before issuing final certification.
                    </p>
                </div>
            </div>
            <button onclick="closeRepairedPhotoModal()" class="w-8 h-8 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-500 hover:text-slate-800 flex items-center justify-center transition text-lg font-semibold cursor-pointer">
                &times;
            </button>
        </div>

        <input type="hidden" id="rpm-report-id" value="">

        <!-- Side-by-side Before & After Photos -->
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <!-- Left: Before Repair (Damaged) -->
            <div class="space-y-1.5">
                <div class="flex items-center justify-between text-xs font-bold text-rose-700">
                    <span class="flex items-center gap-1"><i data-lucide="alert-triangle" class="w-3.5 h-3.5"></i> <span id="rpm-lbl-before">1. Initial Damaged Pothole</span></span>
                    <span id="rpm-before-date" class="text-[10px] text-slate-400 font-normal">--</span>
                </div>
                <div class="relative h-60 rounded-xl overflow-hidden bg-slate-900 border border-slate-200 shadow-inner group">
                    <img id="rpm-img-before" src="" alt="Before Repair" class="w-full h-full object-cover">
                    <span class="absolute bottom-2 left-2 bg-slate-950/80 text-white text-[10px] px-2 py-0.5 rounded font-mono">
                        Before Repair
                    </span>
                </div>
            </div>

            <!-- Right: After Repair (Repaired Proof Photo) -->
            <div class="space-y-1.5">
                <div class="flex items-center justify-between text-xs font-bold text-emerald-700">
                    <span class="flex items-center gap-1"><i data-lucide="check-check" class="w-3.5 h-3.5"></i> <span id="rpm-lbl-after">2. Uploaded Repaired Photo</span></span>
                    <span id="rpm-after-date" class="text-[10px] text-emerald-600 font-semibold">Repaired</span>
                </div>
                <div class="relative h-60 rounded-xl overflow-hidden bg-slate-900 border-2 border-emerald-500 shadow-inner group">
                    <img id="rpm-img-after" src="" alt="Repaired Photo Proof" class="w-full h-full object-cover">
                    <span class="absolute bottom-2 left-2 bg-emerald-700 text-white text-[10px] px-2 py-0.5 rounded font-bold">
                        Repaired Proof
                    </span>
                </div>
            </div>
        </div>

        <!-- Defect & Crew Details Card -->
        <div class="bg-slate-50 rounded-xl p-4 border border-slate-200 grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs">
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" id="rpm-lbl-defect">Defect ID & Road</span>
                <strong id="rpm-id-road" class="text-slate-900 block truncate">RPT-XXXX</strong>
                <span id="rpm-coords" class="text-[11px] font-mono text-sky-700 block mt-0.5">0.0, 0.0</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" id="rpm-lbl-crew">Repaired By Crew</span>
                <strong id="rpm-crew" class="text-amber-800 block truncate">Crew Name</strong>
                <span id="rpm-repair-date" class="text-[11px] text-slate-500 block mt-0.5">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" id="rpm-lbl-location">Location</span>
                <strong id="rpm-location" class="text-slate-900 block truncate">Upazilla, District</strong>
                <span id="rpm-severity" class="inline-block mt-0.5 text-[10px] font-extrabold px-1.5 py-0.5 rounded bg-rose-50 text-rose-700">HIGH</span>
            </div>
            <div class="sm:col-span-3 pt-2 border-t border-slate-200 grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div>
                    <span class="text-[10px] font-bold uppercase text-slate-400 block">Materials Used</span>
                    <span id="rpm-materials" class="text-slate-700 font-medium">--</span>
                </div>
                <div>
                    <span class="text-[10px] font-bold uppercase text-slate-400 block">Repair Cost (BDT)</span>
                    <span id="rpm-cost" class="text-emerald-700 font-bold">৳ 0</span>
                </div>
                <div>
                    <span class="text-[10px] font-bold uppercase text-slate-400 block">Crew Notes</span>
                    <span id="rpm-crew-notes" class="text-slate-600">--</span>
                </div>
            </div>
        </div>

        <!-- Optional Authority Verification Notes -->
        <div>
            <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1" id="rpm-lbl-notes">
                Engineering Sign-off / Rework Remarks
            </label>
            <input type="text" id="rpm-verify-notes"
                   placeholder="Enter certification notes or rework feedback if rejecting..."
                   class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2 text-xs text-slate-800 focus:outline-none focus:border-emerald-500">
        </div>

        <!-- Action Footer -->
        <div class="flex items-center justify-between pt-3 border-t border-slate-100 flex-wrap gap-2">
            <button type="button" onclick="flyToReportFromModal()" class="px-3.5 py-2 rounded-xl text-xs font-bold text-sky-700 bg-sky-50 hover:bg-sky-100 border border-sky-200 flex items-center gap-1.5 cursor-pointer transition">
                <i data-lucide="map" class="w-3.5 h-3.5"></i>
                <span id="rpm-btn-map">View on GIS Map</span>
            </button>
            <div class="flex items-center gap-2 flex-wrap">
                <button type="button" onclick="closeRepairedPhotoModal()" class="px-4 py-2 rounded-xl text-xs font-bold text-slate-600 hover:text-slate-800 transition cursor-pointer" id="rpm-btn-cancel">
                    Cancel
                </button>
                <?php if (($currentUser['role'] ?? '') !== 'admin'): ?>
                <button type="button" onclick="requestReworkFromModal()"
                        class="px-4 py-2 rounded-xl text-xs font-bold bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="rotate-ccw" class="w-4 h-4"></i>
                    <span>Reject &amp; Request Rework</span>
                </button>
                <button type="button" onclick="confirmFinalVerification()" id="rpm-btn-verify"
                        class="px-5 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-700 text-white transition shadow-md flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="shield-check" class="w-4 h-4"></i>
                    <span id="rpm-btn-verify-text">Approve & Mark as Verified</span>
                </button>
                <?php endif; ?>
            </div>
        </div>
    </div>
</div>

<?php if (($currentUser['role'] ?? '') === 'admin'): ?>
<!-- Modal: Admin View Application / User Details -->
<div id="admin-user-details-modal" class="fixed inset-0 z-50 hidden bg-slate-900/50 backdrop-blur-xs items-center justify-center p-4 overflow-y-auto">
    <div class="bg-white border border-slate-200 rounded-2xl max-w-3xl w-full max-h-[92vh] overflow-y-auto shadow-2xl p-6 text-slate-800 space-y-5">
        <!-- Header -->
        <div class="flex items-start justify-between border-b border-slate-100 pb-3">
            <div class="flex items-center gap-3">
                <div id="aud-role-icon" class="w-10 h-10 rounded-xl bg-sky-50 text-sky-700 flex items-center justify-center border border-sky-200 shrink-0">
                    <i data-lucide="user-check" class="w-5 h-5"></i>
                </div>
                <div>
                    <div class="flex items-center gap-2 flex-wrap">
                        <h3 class="text-lg font-bold text-slate-900" data-i18n="admin_modal_title">Application &amp; Account Details</h3>
                        <span id="aud-request-badge" class="px-2 py-0.5 rounded-md text-xs font-mono font-bold bg-slate-100 text-slate-700 border border-slate-200">#----</span>
                        <span id="aud-status-badge" class="px-2 py-0.5 rounded-md text-[11px] font-bold uppercase bg-amber-50 text-amber-700 border border-amber-200">PENDING</span>
                    </div>
                    <p class="text-xs text-slate-500 mt-0.5" data-i18n="admin_modal_subtitle">Review submitted credentials, jurisdiction, AMIEB number, and Licence PDF</p>
                </div>
            </div>
            <button type="button" onclick="closeAdminUserDetailsModal()" class="w-8 h-8 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-500 hover:text-slate-800 flex items-center justify-center transition text-lg font-semibold cursor-pointer">&times;</button>
        </div>

        <input type="hidden" id="aud-user-id" value="">

        <!-- Application Details Grid -->
        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3 bg-slate-50 rounded-xl p-4 border border-slate-200 text-xs">
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="admin_th_name">Full Name</span>
                <strong id="aud-name" class="text-sm text-slate-900 block mt-0.5">--</strong>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="admin_th_role">Role</span>
                <strong id="aud-role" class="text-sm text-slate-900 block mt-0.5">--</strong>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="admin_th_amieb">AMIEB Number</span>
                <strong id="aud-amieb" class="text-sm font-mono text-sky-700 block mt-0.5">--</strong>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_email">Email Address</span>
                <span id="aud-email" class="text-slate-800 font-medium block mt-0.5 break-all">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_phone">Phone Number</span>
                <span id="aud-phone" class="text-slate-800 font-medium block mt-0.5">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_team">Team / Unit Name</span>
                <span id="aud-team" class="text-slate-800 font-medium block mt-0.5">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_division">Division</span>
                <span id="aud-division" class="text-slate-800 font-medium block mt-0.5">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_district">District</span>
                <span id="aud-district" class="text-slate-800 font-medium block mt-0.5">--</span>
            </div>
            <div>
                <span class="text-[10px] font-bold uppercase text-slate-400 block" data-i18n="profile_upazilla">Upazilla</span>
                <span id="aud-upazilla" class="text-slate-800 font-medium block mt-0.5">--</span>
            </div>
            <div class="sm:col-span-2 lg:col-span-3 pt-2 border-t border-slate-200 flex items-center justify-between flex-wrap gap-2">
                <span class="text-[11px] text-slate-500">
                    <span data-i18n="admin_lbl_applied_at">Submitted:</span>
                    <strong id="aud-created-at" class="text-slate-700">--</strong>
                </span>
                <span class="text-[11px] text-slate-500 font-mono">
                    ID: <strong id="aud-uid-display" class="text-slate-700">--</strong>
                </span>
            </div>
        </div>

        <!-- Licence PDF Document Section -->
        <div class="space-y-2">
            <div class="flex items-center justify-between">
                <h4 class="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                    <i data-lucide="file-text" class="w-4 h-4 text-rose-600"></i>
                    <span data-i18n="admin_lbl_license_pdf">Uploaded Licence PDF</span>
                </h4>
                <a id="aud-pdf-download" href="#" target="_blank" rel="noopener"
                   class="hidden px-3 py-1.5 rounded-lg bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 text-xs font-bold items-center gap-1.5 transition">
                    <i data-lucide="external-link" class="w-3.5 h-3.5"></i>
                    <span data-i18n="admin_btn_open_pdf">Open PDF in New Tab</span>
                </a>
            </div>
            <div id="aud-pdf-container" class="rounded-xl border border-slate-200 bg-slate-100 overflow-hidden">
                <iframe id="aud-pdf-frame" src="" class="w-full h-72 bg-white hidden" title="Licence PDF Preview"></iframe>
                <div id="aud-pdf-empty" class="py-10 text-center text-xs text-slate-400" data-i18n="admin_no_pdf">No Licence PDF uploaded for this account.</div>
            </div>
        </div>

        <!-- Bottom Action Buttons (Accept / Decline for pending requests) -->
        <div class="flex items-center justify-between pt-3 border-t border-slate-100 flex-wrap gap-2">
            <button type="button" onclick="closeAdminUserDetailsModal()"
                    class="px-4 py-2 rounded-xl text-xs font-bold bg-slate-100 hover:bg-slate-200 text-slate-700 transition cursor-pointer" data-i18n="modal_btn_cancel">
                Close
            </button>
            <div id="aud-decision-actions" class="flex items-center gap-2.5">
                <button type="button" id="aud-btn-decline" onclick="submitAdminDecision('decline')"
                        class="px-5 py-2 rounded-xl text-xs font-bold bg-rose-600 hover:bg-rose-700 text-white shadow-sm transition flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="x-circle" class="w-4 h-4"></i>
                    <span data-i18n="admin_btn_decline">Decline</span>
                </button>
                <button type="button" id="aud-btn-accept" onclick="submitAdminDecision('accept')"
                        class="px-5 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-700 text-white shadow-sm transition flex items-center gap-1.5 cursor-pointer">
                    <i data-lucide="check-circle-2" class="w-4 h-4"></i>
                    <span data-i18n="admin_btn_accept">Accept</span>
                </button>
            </div>
        </div>
    </div>
</div>
<?php endif; ?>
