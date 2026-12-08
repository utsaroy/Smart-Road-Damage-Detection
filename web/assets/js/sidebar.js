/**
 * Hierarchical Grouped Sidebar Navigation & View Switcher
 * Shared by Road Authority Portal (index.php) and Construction Crew Dashboard (crew_dashboard.php)
 */

function toggleSidebarSubmenu(submenuId, triggerBtn) {
    const submenu = document.getElementById(submenuId);
    if (!submenu) return;

    const isHidden = submenu.classList.toggle('hidden');
    if (triggerBtn) {
        triggerBtn.setAttribute('aria-expanded', isHidden ? 'false' : 'true');
        const chevron = triggerBtn.querySelector('.sidebar-chevron');
        if (chevron) {
            chevron.classList.toggle('rotate-180', isHidden);
        }
    }
}

/* =========================================================
 * Authority Portal Sidebar Controls
 * ========================================================= */
function toggleAuthoritySidebarCollapse() {
    const sidebar = document.getElementById('authority-sidebar');
    if (!sidebar) return;
    sidebar.classList.toggle('is-collapsed');
    setTimeout(() => {
        if (typeof hazardMap !== 'undefined' && hazardMap) {
            hazardMap.invalidateSize();
        }
    }, 220);
}

function toggleAuthorityMobileSidebar(open) {
    const sidebar = document.getElementById('authority-sidebar');
    const backdrop = document.getElementById('authority-sidebar-backdrop');
    if (!sidebar || !backdrop) return;

    if (open) {
        sidebar.classList.remove('-translate-x-full');
        backdrop.classList.remove('hidden');
    } else {
        sidebar.classList.add('-translate-x-full');
        backdrop.classList.add('hidden');
    }
}

function switchAuthorityView(view, subParam) {
    if (view === 'map') {
        view = 'overview';
    }
    if (view === 'verified' && window.CURRENT_AUTHORITY_USER && window.CURRENT_AUTHORITY_USER.role === 'admin') {
        view = 'overview';
    }
    try {
        localStorage.setItem('sorok_auth_active_view', JSON.stringify({ view, subParam: subParam || null }));
    } catch (e) {}
    const views = document.querySelectorAll('[data-auth-view]');
    views.forEach((el) => {
        el.classList.toggle('hidden', el.getAttribute('data-auth-view') !== view);
    });

    // Highlight active sidebar item
    const navKey = subParam && (view === 'records' || view === 'analytics') ? `${view}-${subParam}` : view;
    document.querySelectorAll('[data-auth-nav]').forEach((btn) => {
        btn.classList.toggle('is-active', btn.getAttribute('data-auth-nav') === navKey);
    });

    // Update top bar title (bilingual via i18n)
    const titleEl = document.getElementById('authority-view-title');
    if (titleEl) {
        const titleKeys = {
            overview: 'sidebar_overview_title',
            profile: 'nav_profile',
            records: 'sidebar_hazard_records',
            verified: 'sidebar_verified_repairs',
            analytics: 'sidebar_geo_analytics',
            'density-analysis': 'sidebar_density_analysis',
            'pending-requests': 'sidebar_pending_requests',
            'valid-users': 'sidebar_valid_users'
        };
        const key = titleKeys[view] || 'sidebar_overview_title';
        titleEl.setAttribute('data-i18n', key);
        titleEl.textContent = typeof t === 'function' ? t(key) : 'Dashboard Overview';
    }

    // Apply status filter if navigating via Hazard Records submenu
    if (view === 'records' && subParam) {
        const statusSelect = document.getElementById('filter-status');
        if (typeof currentFilter !== 'undefined') {
            currentFilter.status = subParam;
        }
        if (statusSelect) {
            statusSelect.value = subParam;
        }
        if (typeof applyFilters === 'function') {
            applyFilters();
        }
    }

    // Resize Leaflet map when switching to Overview (where Live GIS Map lives)
    if (view === 'overview') {
        setTimeout(() => {
            if (typeof hazardMap !== 'undefined' && hazardMap) {
                hazardMap.invalidateSize();
            }
        }, 60);
    }

    // Scroll to leaderboard when selected from Geo Analytics submenu
    if (view === 'analytics' && subParam === 'leaderboard') {
        setTimeout(() => {
            const leaderboard = document.getElementById('upazilla-density-body');
            if (leaderboard) {
                leaderboard.scrollIntoView({ behavior: 'smooth', block: 'center' });
            }
        }, 50);
    }

    // Render Density Analysis graphical segment when selected
    if (view === 'density-analysis') {
        if (typeof populateAuthDensityAnalysisFilters === 'function') populateAuthDensityAnalysisFilters();
        if (typeof renderAuthDensityAnalysis === 'function') renderAuthDensityAnalysis();
    }

    // Load Admin Pending Requests or Valid Users when selected
    if (view === 'pending-requests' && typeof loadAdminPendingRequests === 'function') {
        loadAdminPendingRequests();
    }
    if (view === 'valid-users' && typeof loadAdminValidUsers === 'function') {
        loadAdminValidUsers();
    }

    toggleAuthorityMobileSidebar(false);
    window.scrollTo({ top: 0, behavior: 'smooth' });
}

/* =========================================================
 * Construction Crew Sidebar Controls
 * ========================================================= */
function toggleCrewSidebarCollapse() {
    const sidebar = document.getElementById('crew-sidebar');
    if (!sidebar) return;
    sidebar.classList.toggle('is-collapsed');
    setTimeout(() => {
        if (typeof crewHazardMap !== 'undefined' && crewHazardMap) {
            crewHazardMap.invalidateSize();
        }
    }, 220);
}

function toggleCrewMobileSidebar(open) {
    const sidebar = document.getElementById('crew-sidebar');
    const backdrop = document.getElementById('crew-sidebar-backdrop');
    if (!sidebar || !backdrop) return;

    if (open) {
        sidebar.classList.remove('-translate-x-full');
        backdrop.classList.remove('hidden');
    } else {
        sidebar.classList.add('-translate-x-full');
        backdrop.classList.add('hidden');
    }
}

function switchCrewView(view, subParam) {
    if (view === 'map') {
        view = 'overview';
    }
    try {
        localStorage.setItem('sorok_crew_active_view', JSON.stringify({ view, subParam: subParam || null }));
    } catch (e) {}
    const views = document.querySelectorAll('[data-crew-view]');
    views.forEach((el) => {
        el.classList.toggle('hidden', el.getAttribute('data-crew-view') !== view);
    });

    // Highlight active sidebar item
    const navKey = subParam && view === 'tasks' ? `${view}-${subParam}` : view;
    document.querySelectorAll('[data-crew-nav]').forEach((btn) => {
        btn.classList.toggle('is-active', btn.getAttribute('data-crew-nav') === navKey);
    });

    // Update top bar title
    const titleEl = document.getElementById('crew-view-title');
    if (titleEl) {
        const titleKeys = {
            overview: 'nav_crew_portal',
            profile: 'nav_profile',
            map: 'nav_crew_portal',
            tasks: 'sidebar_repair_tasks',
            crews: 'sidebar_peer_crews',
            analytics: 'sidebar_upazilla_density'
        };
        const key = titleKeys[view] || 'nav_crew_portal';
        titleEl.setAttribute('data-i18n', key);
        titleEl.textContent = typeof t === 'function' ? t(key) : 'Crew Dashboard';
    }

    if (view === 'analytics' && typeof renderCrewAnalyticsSegment === 'function') {
        renderCrewAnalyticsSegment();
    }

    // Apply assignment filter when navigating via Repair Tasks submenu
    if (view === 'tasks' && (subParam === 'all' || subParam === 'me')) {
        if (typeof setAssignmentFilter === 'function') {
            setAssignmentFilter(subParam);
        }
    }

    // Resize Leaflet map when switching to Overview (where Live GIS Map lives)
    if (view === 'overview') {
        setTimeout(() => {
            if (typeof crewHazardMap !== 'undefined' && crewHazardMap) {
                crewHazardMap.invalidateSize();
            }
        }, 60);
    }

    toggleCrewMobileSidebar(false);
    window.scrollTo({ top: 0, behavior: 'smooth' });
}

// Restore last active sidebar view on page refresh (unless an explicit ?view= deep-link is present)
document.addEventListener('DOMContentLoaded', () => {
    const params = new URLSearchParams(window.location.search);
    if (params.get('view') || params.get('focus')) return;

    if (document.querySelector('[data-auth-view]')) {
        try {
            const saved = JSON.parse(localStorage.getItem('sorok_auth_active_view') || 'null');
            if (saved && saved.view && document.querySelector(`[data-auth-view="${saved.view}"]`)) {
                switchAuthorityView(saved.view, saved.subParam || undefined);
            }
        } catch (e) {}
    }

    if (document.querySelector('[data-crew-view]')) {
        try {
            const saved = JSON.parse(localStorage.getItem('sorok_crew_active_view') || 'null');
            if (saved && saved.view && document.querySelector(`[data-crew-view="${saved.view}"]`)) {
                switchCrewView(saved.view, saved.subParam || undefined);
            }
        } catch (e) {}
    }
});
