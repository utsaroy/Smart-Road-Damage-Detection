/**
 * Construction Crew Web Dashboard Application Logic - SorokSurokkha
 * Powered by Supabase Cloud Database + Realtime Sync Engine + Local Authority Cache
 * Features:
 * - Direct Supabase Cloud Database Connection & Fallback
 * - Real-time Postgres changes synchronization (INSERT / UPDATE)
 * - Scope Toggle: Upazilla-Specific vs All Bangladesh Nationwide View
 * - Status Lifecycle Management (Verified -> Under Repair -> Repaired / Resolved)
 * - Clickable Live Map Navigation directly from Table Rows
 * - Peer Crew Collaboration in Same Upazilla
 */

const SUPABASE_CONFIG = {
    url: 'https://dytilqslhxmlhrwselam.supabase.co',
    key: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR5dGlscXNsaHhtbGhyd3NlbGFtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTI5NDE5MDIsImV4cCI6MjEwODUxNzkwMn0.NHMeba85rqFXLO7UAnLqAT_j9J50Y-mwqRVpiVV59Uk'
};

let supabaseClient = null;
let allCrewReports = [];
let peerCrewsData = [];
let currentScope = 'upazilla'; // 'upazilla' (default) | 'national'
let currentAssignmentFilter = 'all'; // 'all' (default to show all hazards) | 'me'

document.addEventListener('DOMContentLoaded', () => {
    // Hydrate from local cache immediately for 0ms initial render while live sync runs in background
    try {
        const cached = JSON.parse(localStorage.getItem('sorok_crew_reports_cache') || 'null');
        if (Array.isArray(cached) && cached.length > 0) {
            allCrewReports = cached;
            window.allCrewReports = cached;
            window._crewDataLoaded = true;
        }
    } catch (e) {}

    applyCrewLanguage(currentAppLang);
    try { initCrewMap(); } catch (e) { console.warn('initCrewMap warning:', e); }
    try { initCrewSupabase(); } catch (e) { console.warn('initCrewSupabase warning:', e); }
    loadCrewData();
    loadPeerCrews();
});

// Initialize Supabase Client & Realtime Subscription
function initCrewSupabase() {
    if (window.supabase) {
        try {
            if (!supabaseClient) {
                supabaseClient = window.supabase.createClient(SUPABASE_CONFIG.url, SUPABASE_CONFIG.key);
            }
            supabaseClient
                .channel('public:crew_damage_reports')
                .on('postgres_changes', { event: '*', schema: 'public', table: 'damage_reports' }, (payload) => {
                    console.log('Realtime database event from mobile/authority sync:', payload);
                    if (payload.eventType === 'INSERT') {
                        showCrewToast(currentAppLang === 'bn' 
                            ? `📡 নতুন সড়ক ঝুঁকি আপলোড হয়েছে (${payload.new.damage_type || 'Pothole'})` 
                            : `📡 Live Mobile Upload: New ${payload.new.damage_type || 'pothole'} detected`);
                    } else if (payload.eventType === 'UPDATE') {
                        showCrewToast(currentAppLang === 'bn'
                            ? `📝 ত্রুটি #${payload.new.id} স্ট্যাটাস পরিবর্তন: ${payload.new.status}`
                            : `📝 Defect #${payload.new.id} updated to ${payload.new.status}`);
                    }
                    loadCrewData();
                })
                .subscribe((status) => {
                    console.log('Crew Supabase Realtime Channel Status:', status);
                });
        } catch (e) {
            console.warn('Supabase initialization warning:', e);
        }
    }
}

// Direct Fallback to Supabase Cloud Database REST / Client SDK
async function fetchSupabaseDirectly() {
    if (!window.supabase) return [];
    try {
        if (!supabaseClient) {
            supabaseClient = window.supabase.createClient(SUPABASE_CONFIG.url, SUPABASE_CONFIG.key);
        }
        const { data, error } = await supabaseClient
            .from('damage_reports')
            .select('*')
            .order('created_at', { ascending: false });

        if (error) {
            console.warn('Direct Supabase query error:', error);
            return [];
        }

        return (data || []).map(sr => {
            const lat = parseFloat(sr.latitude) || 22.8985;
            const lng = parseFloat(sr.longitude) || 89.5003;
            
            // Resolve upazilla if null
            let upz = sr.upazilla;
            let dist = sr.district;
            let div = sr.division;
            if (!upz) {
                if (lat > 23.5) {
                    upz = 'Gulshan'; dist = 'Dhaka'; div = 'Dhaka';
                } else {
                    upz = 'Khan Jahan Ali'; dist = 'Khulna'; div = 'Khulna';
                }
            }

            return {
                id: sr.id,
                title: sr.damage_type || 'Pothole Defect',
                severity: (sr.severity || 'HIGH').toUpperCase(),
                status: sr.status || 'detected',
                latitude: lat,
                longitude: lng,
                road_name: sr.address || `GPS (${lat.toFixed(5)}, ${lng.toFixed(5)})`,
                upazilla: upz,
                district: dist,
                division: div,
                confidence: parseFloat(sr.confidence_score) || 0.65,
                defects_count: Array.isArray(sr.detections) ? sr.detections.length : 1,
                image_url: sr.image_url || '',
                user_id: sr.user_id || 'mobile_user',
                user_name: sr.reported_by || 'Citizen User',
                device_model: 'Android YOLOv8 Mobile',
                reported_at: sr.created_at || new Date().toISOString(),
                assigned_crew: sr.assigned_crew || null,
                assigned_crew_id: sr.assigned_crew_id || null,
                repair_notes: sr.repair_notes || null
            };
        });
    } catch (err) {
        console.warn('Direct Supabase fetch exception:', err);
        return [];
    }
}

// Load Hazards Data (API first, then direct Supabase fallback)
async function loadCrewData() {
    try {
        let loaded = false;

        // 1. Fetch from local SQLite fast endpoint first (< 10ms), then sync Supabase in background
        try {
            const resp = await fetch('api/get_hazards.php?fast=1');
            if (resp.ok) {
                const data = await resp.json();
                if (data.success && Array.isArray(data.data) && data.data.length > 0) {
                    allCrewReports = data.data;
                    loaded = true;
                }
            }
        } catch (apiErr) {
            console.warn('Local fast API fetch error, checking Supabase directly:', apiErr);
        }

        // Background cloud sync after fast render
        if (loaded && !window._crewBgSyncScheduled) {
            window._crewBgSyncScheduled = true;
            setTimeout(async () => {
                try {
                    const syncResp = await fetch('api/get_hazards.php');
                    if (syncResp.ok) {
                        const syncData = await syncResp.json();
                        if (syncData.success && Array.isArray(syncData.data) && syncData.data.length > 0) {
                            allCrewReports = syncData.data;
                            window.allCrewReports = allCrewReports;
                            try { localStorage.setItem('sorok_crew_reports_cache', JSON.stringify(allCrewReports)); } catch (e) {}
                            applyCrewFilters();
                        }
                    }
                } catch (e) {}
            }, 400);
        }

        // 2. Direct Supabase Cloud Database Query Fallback
        if (!loaded || allCrewReports.length === 0) {
            const supaReports = await fetchSupabaseDirectly();
            if (supaReports.length > 0) {
                allCrewReports = supaReports;
                loaded = true;
            }
        }

        // Handle deep-link to Crew GIS Map (?view=map&focus=ID)
        const urlParams = new URLSearchParams(window.location.search);
        const targetView = urlParams.get('view');
        const focusId = urlParams.get('focus');
        const isDeepLinkMap = (targetView === 'map' && !window._crewDeepLinkHandled);
        if (isDeepLinkMap) {
            window._crewDeepLinkHandled = true;
        }

        window._crewDataLoaded = true;
        window.allCrewReports = allCrewReports;
        try {
            localStorage.setItem('sorok_crew_reports_cache', JSON.stringify(allCrewReports));
        } catch (e) {}
        populateCrewUpazillaFilter(allCrewReports);
        applyCrewFilters();

        if (isDeepLinkMap) {
            if (typeof switchCrewView === 'function') {
                switchCrewView('overview');
            }
            if (focusId && typeof flyToCrewReport === 'function') {
                setTimeout(() => flyToCrewReport(focusId), 200);
            }
            if (window.history && window.history.replaceState) {
                window.history.replaceState({}, document.title, window.location.pathname);
            }
        }
    } catch (e) {
        console.error('Failed to load crew hazards:', e);
    }
}

// Scope Switcher: My Upazilla vs All Bangladesh
function setCrewScope(scope) {
    currentScope = scope;
    const btnUpz = document.getElementById('btn-scope-upazilla');
    const btnNat = document.getElementById('btn-scope-national');

    if (scope === 'upazilla') {
        if (btnUpz) btnUpz.className = "px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer bg-amber-500 text-white shadow-xs";
        if (btnNat) btnNat.className = "px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer text-slate-600 hover:text-slate-900";
    } else {
        if (btnNat) btnNat.className = "px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer bg-sky-600 text-white shadow-xs";
        if (btnUpz) btnUpz.className = "px-3.5 py-2 rounded-lg text-xs sm:text-sm font-bold flex items-center gap-1.5 transition cursor-pointer text-slate-600 hover:text-slate-900";
    }

    applyCrewFilters();
}

// Assignment Filter: All Hazards vs Assigned to Me
function setAssignmentFilter(filter) {
    currentAssignmentFilter = filter;
    const btnAll = document.getElementById('btn-filter-assigned-all');
    const btnMe = document.getElementById('btn-filter-assigned-me');

    if (filter === 'all') {
        if (btnAll) btnAll.className = "px-3 py-1.5 rounded-lg transition cursor-pointer bg-white text-slate-900 shadow-2xs font-bold";
        if (btnMe) btnMe.className = "px-3 py-1.5 rounded-lg transition cursor-pointer text-slate-500 hover:text-slate-800 font-bold";
    } else {
        if (btnMe) btnMe.className = "px-3 py-1.5 rounded-lg transition cursor-pointer bg-white text-slate-900 shadow-2xs font-bold";
        if (btnAll) btnAll.className = "px-3 py-1.5 rounded-lg transition cursor-pointer text-slate-500 hover:text-slate-800 font-bold";
    }

    applyCrewFilters();
}

// Filter and Render
function applyCrewFilters() {
    let list = [...allCrewReports];

    const targetUpz = (CREW_CONFIG.upazilla || '').trim().toLowerCase();
    
    // Flexible Upazilla Matching
    const upazillaOnly = allCrewReports.filter(r => {
        const rUpz = (r.upazilla || '').trim().toLowerCase();
        const rRoad = (r.road_name || '').toLowerCase();
        return rUpz === targetUpz || (targetUpz && rRoad.includes(targetUpz));
    });

    const upazillaCount = upazillaOnly.length;
    const nationalCount = allCrewReports.length;

    // Update Scope Count Badges on UI
    const upzBadge = document.getElementById('badge-scope-upazilla-count');
    const natBadge = document.getElementById('badge-scope-national-count');
    if (upzBadge) upzBadge.textContent = formatNumber(upazillaCount);
    if (natBadge) natBadge.textContent = formatNumber(nationalCount);

    // Dynamic Scope Notice Banner
    const noticeEl = document.getElementById('crew-scope-notice');

    // 1. Scope Filter: Upazilla vs All Bangladesh (if user explicitly selects a geo filter, search across all reports)
    const cDiv = document.getElementById('crew-geo-division')?.value || 'all';
    const cDist = document.getElementById('crew-geo-district')?.value || 'all';
    const cUpz = document.getElementById('crew-geo-upazilla')?.value || 'all';
    const cGeoSearch = (document.getElementById('crew-geo-search')?.value || '').trim().toLowerCase();
    const hasExplicitGeoFilter = (cDiv !== 'all' || cDist !== 'all' || cUpz !== 'all' || cGeoSearch !== '');

    if (currentScope === 'upazilla' && !hasExplicitGeoFilter) {
        if (upazillaCount > 0) {
            list = upazillaOnly;
            if (noticeEl) noticeEl.classList.add('hidden');
        } else {
            // Friendly fallback: If current upazilla has 0 records, show all nationwide records so table is NEVER blank!
            list = allCrewReports;
            if (noticeEl) {
                noticeEl.classList.remove('hidden');
                noticeEl.innerHTML = `
                    <i data-lucide="info" class="w-4 h-4 text-amber-600 shrink-0"></i>
                    <span>
                        ${currentAppLang === 'bn' 
                            ? `<strong>${CREW_CONFIG.upazilla}</strong> উপজেলায় বর্তমানে কোন ত্রুটি রেকর্ড নেই। সমগ্র বাংলাদেশের মোট <strong>${formatNumber(nationalCount)}</strong> টি রেকর্ড প্রদর্শিত হচ্ছে।` 
                            : `0 defects recorded specifically in <strong>${CREW_CONFIG.upazilla}</strong>. Showing all <strong>${nationalCount}</strong> nationwide road defect records.`}
                    </span>
                `;
            }
        }
    } else {
        list = allCrewReports;
        if (noticeEl) noticeEl.classList.add('hidden');
    }

    // Dynamic Filter Counts for buttons
    const myCount = list.filter(r => isReportAssignedToCurrentCrew(r)).length;
    const allCount = list.length;

    const btnAllText = document.getElementById('txt-filter-all');
    const btnMeText = document.getElementById('txt-filter-me');

    if (btnAllText) {
        btnAllText.textContent = currentAppLang === 'bn' 
            ? `🔍 সকল সড়ক ত্রুটি (${formatNumber(allCount)})` 
            : `🔍 All Road Defects (${allCount})`;
    }
    if (btnMeText) {
        btnMeText.textContent = currentAppLang === 'bn' 
            ? `📋 আমাকে অর্পিত (${formatNumber(myCount)})` 
            : `📋 Assigned to Me (${myCount})`;
    }

    // 2. Assignment Filter: Assigned to me vs All
    if (currentAssignmentFilter === 'me') {
        list = list.filter(r => isReportAssignedToCurrentCrew(r));
    }

    // 2b. Work Order Tab Filter
    if (window.crewWorkOrderTab && window.crewWorkOrderTab !== 'all') {
        list = list.filter(r => {
            const st = (r.status || '').toLowerCase();
            if (window.crewWorkOrderTab === 'assigned') return st === 'assigned' || st === 'rework_required';
            if (window.crewWorkOrderTab === 'under_repair') return st === 'under_repair' || st === 'in_progress';
            if (window.crewWorkOrderTab === 'completed') return ['resolved', 'verified', 'repair_submitted', 'verified_repaired'].includes(st);
            return true;
        });
    }

    // 2c. Hierarchical Geographic Filter (Division -> District -> Upazilla + Quick Search)
    if (cDiv !== 'all') list = list.filter(r => (r.division || '').trim().toLowerCase() === cDiv.toLowerCase());
    if (cDist !== 'all') list = list.filter(r => (r.district || '').trim().toLowerCase() === cDist.toLowerCase());
    if (cUpz !== 'all') list = list.filter(r => (r.upazilla || '').trim().toLowerCase() === cUpz.toLowerCase());
    if (cGeoSearch) list = list.filter(r => (r.upazilla || '').toLowerCase().includes(cGeoSearch) || (r.district || '').toLowerCase().includes(cGeoSearch));

    // Rework Alert Banner check
    const reworkBanner = document.getElementById('crew-rework-banner');
    const reworkMsg = document.getElementById('crew-rework-msg');
    const reworkItem = allCrewReports.find(r => (r.status || '').toLowerCase() === 'rework_required' && isReportAssignedToCurrentCrew(r));
    if (reworkBanner) {
        if (reworkItem) {
            reworkBanner.classList.remove('hidden');
            if (reworkMsg) {
                reworkMsg.textContent = `${reworkItem.id}: ${reworkItem.rework_remarks || reworkItem.verified_notes || 'Please review engineer feedback and re-submit repair proof.'}`;
            }
            window._firstReworkReportId = reworkItem.id;
        } else {
            reworkBanner.classList.add('hidden');
        }
    }

    // 3. Search query
    const q = (document.getElementById('crew-search-input')?.value || '').trim().toLowerCase();
    if (q) {
        list = list.filter(r => 
            (r.id || '').toLowerCase().includes(q) ||
            (r.road_name || '').toLowerCase().includes(q) ||
            (r.assigned_crew || '').toLowerCase().includes(q) ||
            (r.upazilla || '').toLowerCase().includes(q) ||
            (r.severity || '').toLowerCase().includes(q)
        );
    }

    updateCrewKPIs(allCrewReports);
    renderCrewTable(list);
    updateCrewMapMarkers(list);

    if (typeof renderCrewAnalyticsSegment === 'function') {
        renderCrewAnalyticsSegment();
    }

    lucide.createIcons();
}

// Helper: Check if report is assigned to this crew
function isReportAssignedToCurrentCrew(r) {
    if (r.assigned_crew_id && r.assigned_crew_id === CREW_CONFIG.userId) return true;
    if (r.assigned_crew && r.assigned_crew.toLowerCase().includes((CREW_CONFIG.userName || '').toLowerCase())) return true;
    return false;
}

// Update KPI Cards
function updateCrewKPIs(all) {
    const targetUpz = (CREW_CONFIG.upazilla || '').trim().toLowerCase();
    let relevantReports = all.filter(r => (r.upazilla || '').trim().toLowerCase() === targetUpz);
    if (relevantReports.length === 0) relevantReports = all;

    // My Assigned: status assigned or under_repair
    const myAssigned = all.filter(r => isReportAssignedToCurrentCrew(r) && r.status !== 'resolved').length;
    // Under Repair in Active Scope
    const underRepair = relevantReports.filter(r => r.status === 'under_repair' || r.status === 'in_progress').length;
    // Resolved in Active Scope
    const resolved = relevantReports.filter(r => r.status === 'resolved' || r.status === 'verified').length;
    // Critical in Active Scope
    const critical = relevantReports.filter(r => (r.severity === 'CRITICAL' || r.severity === 'HIGH') && r.status !== 'resolved').length;

    const elAssigned = document.getElementById('kpi-my-assigned');
    const elRepair = document.getElementById('kpi-under-repair');
    const elComp = document.getElementById('kpi-completed');
    const elCrit = document.getElementById('kpi-critical');

    if (elAssigned) elAssigned.textContent = formatNumber(myAssigned);
    if (elRepair) elRepair.textContent = formatNumber(underRepair);
    if (elComp) elComp.textContent = formatNumber(resolved);
    if (elCrit) elCrit.textContent = formatNumber(critical);
}

// Render Table
function renderCrewTable(reports) {
    const tbody = document.getElementById('crew-table-body');
    if (!tbody) return;

    if (reports.length === 0) {
        tbody.innerHTML = `
            <tr>
                <td colspan="5" class="py-12 text-center text-slate-500">
                    <div class="flex flex-col items-center justify-center gap-2">
                        <i data-lucide="inbox" class="w-8 h-8 text-slate-400"></i>
                        <span class="font-bold text-sm">${currentAppLang === 'bn' ? 'কোন কাজের রেকর্ড পাওয়া যায়নি' : 'No road defect records found in this view.'}</span>
                        <span class="text-xs text-slate-400">${currentAppLang === 'bn' ? 'উপরে "All Bangladesh" নির্বাচন করে সব রেকর্ড দেখুন' : 'Switch scope to "All Bangladesh" above to view nationwide defects.'}</span>
                    </div>
                </td>
            </tr>
        `;
        lucide.createIcons();
        return;
    }

    tbody.innerHTML = reports.map(r => {
        const lat = parseFloat(r.latitude).toFixed(5);
        const lng = parseFloat(r.longitude).toFixed(5);
        const upazillaText = typeof translateGeoName === 'function' ? translateGeoName(r.upazilla || 'Khan Jahan Ali') : (r.upazilla || 'Khan Jahan Ali');
        const districtText = typeof translateGeoName === 'function' ? translateGeoName(r.district || 'Khulna') : (r.district || 'Khulna');
        const isMine = isReportAssignedToCurrentCrew(r);

        // Severity Badge
        let sevClass = 'bg-amber-100 text-amber-800 border border-amber-200';
        if (r.severity === 'CRITICAL') sevClass = 'bg-rose-100 text-rose-800 border border-rose-300 font-extrabold';
        else if (r.severity === 'HIGH') sevClass = 'bg-rose-50 text-rose-700 border border-rose-200';
        else if (r.severity === 'LOW') sevClass = 'bg-sky-50 text-sky-700 border border-sky-200';

        const conf = Math.round((r.confidence || 0) * 100);

        // Current Lifecycle Status
        const st = (r.status || 'detected').toLowerCase();

        return `
            <tr class="hover:bg-slate-50/80 transition-colors ${isMine ? 'bg-amber-50/20' : ''}">
                <!-- Photo -->
                <td class="py-3 px-4">
                    <div class="relative w-14 h-14 rounded-xl overflow-hidden bg-slate-100 border border-slate-200">
                        <img src="${r.image_url || 'uploads/potholes/rpt-1792217799588.jpg'}" alt="${r.id}"
                             class="w-full h-full object-cover cursor-pointer hover:scale-105 transition"
                             onclick="openCrewRepairModal('${r.id}')"
                             onerror="this.src='uploads/potholes/rpt-1792217799588.jpg'">
                        <span class="absolute bottom-0 right-0 bg-slate-900/80 text-[9px] px-1 font-mono text-white rounded-tl">
                            ${r.defects_count || 1}x
                        </span>
                    </div>
                </td>

                <!-- ID & Date -->
                <td class="py-3.5 px-4">
                    <div class="font-bold text-slate-900 text-sm hover:text-amber-600 cursor-pointer" onclick="openCrewDetailsPage('${r.id}')">
                        ${r.id}
                    </div>
                    <div class="text-xs text-slate-500 mt-0.5">
                        ${formatDate(r.reported_at)}
                    </div>
                </td>

                <!-- Location (Upazilla Name Only) -->
                <td class="py-3.5 px-4">
                    <button type="button" onclick="if (typeof switchCrewView === 'function') switchCrewView('overview'); setTimeout(() => flyToCrewReport('${r.id}'), 120);"
                            class="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 transition cursor-pointer whitespace-nowrap">
                        <i data-lucide="map-pin" class="w-3.5 h-3.5 text-sky-600"></i>
                        <span>${upazillaText}</span>
                    </button>
                </td>

                <!-- Lifecycle Status (Editable ONLY if assigned to Current Crew and not yet certified; otherwise Read-Only) -->
                <td class="py-3.5 px-4">
                    ${(isMine && !['verified', 'verified_repaired'].includes(st)) ? `
                        <div class="flex items-center gap-1.5">
                            <select onchange="updateCrewDefectStatus('${r.id}', this.value, this)"
                                    title="${currentAppLang === 'bn' ? 'কাজের অগ্রগতি অনুসারে স্ট্যাটাস পরিবর্তন করুন' : 'Change status as field repair progresses'}"
                                    class="text-xs font-bold px-2.5 py-1.5 rounded-xl border transition cursor-pointer shadow-2xs ${
                                        st === 'resolved' || st === 'repair_submitted' ? 'bg-emerald-50 text-emerald-800 border-emerald-300' :
                                        st === 'under_repair' || st === 'in_progress' ? 'bg-sky-50 text-sky-800 border-sky-300' :
                                        st === 'rework_required' ? 'bg-rose-50 text-rose-800 border-rose-300' :
                                        st === 'assigned' ? 'bg-amber-50 text-amber-800 border-amber-300' :
                                        'bg-slate-50 text-slate-700 border-slate-300'
                                    }">
                                <option value="assigned" ${st === 'assigned' ? 'selected' : ''}>👷 ${currentAppLang === 'bn' ? 'অর্পণকৃত' : 'Assigned'}</option>
                                <option value="under_repair" ${st === 'under_repair' || st === 'in_progress' ? 'selected' : ''}>🔧 ${currentAppLang === 'bn' ? "মেরামত চলছে" : 'Under Repair'}</option>
                                <option value="repair_submitted" ${st === 'repair_submitted' ? 'selected' : ''}>📸 ${currentAppLang === 'bn' ? 'মেরামত জমা' : 'Repair Submitted'}</option>
                                <option value="resolved" ${st === 'resolved' ? 'selected' : ''}>✅ ${currentAppLang === 'bn' ? "মেরামত সম্পন্ন" : 'Repaired / Resolved'}</option>
                                ${st === 'rework_required' ? `<option value="rework_required" selected>⚠️ ${currentAppLang === 'bn' ? 'পুনরায় কাজ প্রয়োজন' : 'Rework Required'}</option>` : ''}
                            </select>
                        </div>
                    ` : `
                        <!-- Read-Only Badge for Certified Repairs, Other Crews & Unassigned Tasks -->
                        <div class="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs font-bold select-none shadow-2xs ${
                            st === 'resolved' || st === 'repair_submitted' || st === 'verified_repaired' ? 'bg-emerald-50 text-emerald-700 border-emerald-200' :
                            st === 'under_repair' || st === 'in_progress' ? 'bg-sky-50 text-sky-700 border-sky-200' :
                            st === 'rework_required' ? 'bg-rose-50 text-rose-700 border-rose-200' :
                            st === 'assigned' ? 'bg-amber-50 text-amber-800 border-amber-200' :
                            st === 'verified' ? 'bg-indigo-50 text-indigo-700 border-indigo-200' :
                            'bg-slate-50 text-slate-600 border-slate-200'
                        }" title="${r.assigned_crew ? (currentAppLang === 'bn' ? `অর্পিত দল: ${r.assigned_crew.split('(')[0].trim()}` : `Assigned to ${r.assigned_crew.split('(')[0].trim()}`) : (currentAppLang === 'bn' ? 'কর্তৃপক্ষের অনুমোদন প্রয়োজন' : 'Unassigned (Authority Action Required)')}">
                            <span>${
                                st === 'verified_repaired' ? '🛡️' :
                                st === 'repair_submitted' ? '📸' :
                                st === 'resolved' ? '✅' :
                                st === 'under_repair' || st === 'in_progress' ? '🔧' :
                                st === 'rework_required' ? '⚠️' :
                                st === 'assigned' ? '👷' :
                                st === 'verified' ? '🔍' : '⏳'
                            }</span>
                            <span>${
                                st === 'verified_repaired' ? (currentAppLang === 'bn' ? 'অনুমোদিত মেরামত' : 'Verified Repaired') :
                                st === 'repair_submitted' ? (currentAppLang === 'bn' ? 'মেরামত জমা' : 'Repair Submitted') :
                                st === 'resolved' ? (currentAppLang === 'bn' ? "মেরামত সম্পন্ন" : 'Resolved') :
                                st === 'under_repair' || st === 'in_progress' ? (currentAppLang === 'bn' ? "মেরামত চলছে" : 'Under Repair') :
                                st === 'rework_required' ? (currentAppLang === 'bn' ? 'পুনরায় কাজ প্রয়োজন' : 'Rework Required') :
                                st === 'assigned' ? (currentAppLang === 'bn' ? 'অর্পণকৃত' : 'Assigned') :
                                st === 'verified' ? (currentAppLang === 'bn' ? 'যাচাইকৃত' : 'Verified') :
                                (currentAppLang === 'bn' ? 'অপেক্ষমান' : 'Pending Review')
                            }</span>
                            <i data-lucide="lock" class="w-3 h-3 text-slate-400 ml-0.5"></i>
                        </div>
                    `}
                </td>

                <!-- Details (GIS Map Pin + Details Page) -->
                <td class="py-3 px-4 text-right">
                    <div class="flex items-center justify-end gap-2">
                        <button type="button" onclick="if (typeof switchCrewView === 'function') switchCrewView('map'); setTimeout(() => flyToCrewReport('${r.id}'), 120);" 
                                title="${currentAppLang === 'bn' ? 'ম্যাপে সরাসরি অবস্থান দেখুন' : 'Locate on GIS Map'}"
                                class="w-9 h-9 rounded-xl bg-emerald-50 hover:bg-emerald-100 text-emerald-700 border border-emerald-200 flex items-center justify-center transition cursor-pointer">
                            <i data-lucide="map" class="w-4 h-4"></i>
                        </button>
                        <button type="button" onclick="openCrewDetailsPage('${r.id}')"
                                class="px-3.5 py-2 bg-slate-50 hover:bg-slate-100 text-slate-800 rounded-full text-xs font-bold transition inline-flex items-center gap-1.5 border border-slate-200 shadow-2xs cursor-pointer">
                            <i data-lucide="eye" class="w-4 h-4 text-slate-500"></i>
                            <span>${currentAppLang === 'bn' ? 'বিস্তারিত' : 'Details'}</span>
                        </button>
                    </div>
                </td>
            </tr>
        `;
    }).join('');

    lucide.createIcons();
}

// Interactive Status Update directly from Table Selector
async function updateCrewDefectStatus(reportId, newStatus, selectEl = null) {
    // MANDATORY REPAIR PHOTO ENFORCEMENT:
    // Without uploading repair photo, crew cannot change status to Repaired (resolved)
    const report = allCrewReports.find(r => r.id === reportId);
    if (newStatus === 'resolved' && (!report || !report.repair_image_url)) {
        const errorMsg = currentAppLang === 'bn' 
            ? '⚠️ মেরামতের ছবি আপলোড করা আবশ্যক!\n\nমেরামত সম্পন্ন (Repaired) করার পূর্বে অনুগ্রহ করে \'মেরামতের ছবি আপলোড\' কলাম থেকে কাজের সমাপ্তির ছবি আপলোড করুন।'
            : '⚠️ Repair Photo Required!\n\nPlease upload a Repaired Photo in the \'Upload Repaired Photo Image\' column before changing status to Repaired / Resolved.';
        alert(errorMsg);
        if (selectEl) {
            selectEl.value = (report && report.status) ? report.status : 'under_repair';
        }
        return;
    }

    try {
        const formData = new FormData();
        formData.append('report_id', reportId);
        formData.append('status', newStatus);
        formData.append('assigned_crew', `${CREW_CONFIG.userName} (${CREW_CONFIG.teamName || 'Road Repair Unit'})`);
        formData.append('assigned_crew_id', CREW_CONFIG.userId);

        const resp = await fetch('api/update_status.php', {
            method: 'POST',
            body: formData
        });
        const res = await resp.json();

        if (res.success) {
            // Also sync to Supabase Client directly for instant realtime broadcast
            if (supabaseClient) {
                let supaStatus = newStatus;
                if (newStatus === 'under_repair' || newStatus === 'assigned') supaStatus = 'in_progress';
                supabaseClient
                    .from('damage_reports')
                    .update({ status: supaStatus })
                    .eq('id', reportId)
                    .then(() => console.log('Direct Supabase cloud status updated'));
            }

            showCrewToast(currentAppLang === 'bn' 
                ? `সফলভাবে স্ট্যাটাস আপডেট হয়েছে: ${newStatus}` 
                : `Status updated successfully to ${newStatus}`);
            loadCrewData();
        } else {
            alert('Failed to update status: ' + (res.error || 'Unknown error'));
            if (selectEl && report && report.status) {
                selectEl.value = report.status;
            }
        }
    } catch (e) {
        console.error('Error updating status:', e);
        if (selectEl && report && report.status) {
            selectEl.value = report.status;
        }
    }
}

// Upload Repaired Photo Image directly from table column
// RULE: To upload the repaired photo, status must be Under Repair, and uploading changes status from Under Repair to Repaired (resolved)
async function uploadCrewRepairPhoto(reportId, inputEl) {
    if (!inputEl.files || !inputEl.files[0]) return;
    const file = inputEl.files[0];

    const report = allCrewReports.find(r => r.id === reportId);
    const currentStatus = (report && report.status) ? report.status.toLowerCase() : 'under_repair';

    if (currentStatus === 'assigned') {
        alert(currentAppLang === 'bn'
            ? '⚠️ মেরামতের ছবি আপলোড করতে প্রথমে স্ট্যাটাস "মেরামত চলছে" (Under Repair) হতে হবে。'
            : '⚠️ To upload the repaired photo, status must first be changed from Assigned to Under Repair.');
        inputEl.value = '';
        return;
    }

    const parent = inputEl.parentElement;
    const originalHtml = parent ? parent.innerHTML : '';
    if (parent) {
        parent.innerHTML = `<span class="inline-flex items-center gap-1.5 text-xs font-bold text-emerald-700"><i data-lucide="loader" class="w-3.5 h-3.5 animate-spin"></i> ${currentAppLang === 'bn' ? 'ছবি আপলোড ও মেরামত সম্পন্ন হচ্ছে...' : 'Uploading & Marking Repaired...'}</span>`;
        if (window.lucide) lucide.createIcons();
    }

    try {
        const formData = new FormData();
        formData.append('report_id', reportId);
        formData.append('repair_image', file);
        // CRITICAL: Uploading the repaired photo directly changes status from Under Repair to Repaired (resolved)!
        formData.append('status', 'resolved');
        formData.append('assigned_crew', `${CREW_CONFIG.userName} (${CREW_CONFIG.teamName || 'Road Repair Unit'})`);
        formData.append('assigned_crew_id', CREW_CONFIG.userId);

        const resp = await fetch('api/update_status.php', {
            method: 'POST',
            body: formData
        });
        const res = await resp.json();

        if (res.success) {
            // Also sync to Supabase Client directly for instant realtime broadcast
            if (supabaseClient) {
                supabaseClient
                    .from('damage_reports')
                    .update({ status: 'resolved' })
                    .eq('id', reportId)
                    .then(() => console.log('Direct Supabase cloud status updated to resolved'));
            }

            showCrewToast(currentAppLang === 'bn' 
                ? '✅ মেরামতের সমাপ্তির ছবি আপলোড হয়েছে এবং স্ট্যাটাস "মেরামত সম্পন্ন" (Repaired) করা হয়েছে!' 
                : '✅ Repair photo uploaded successfully! Status changed from Under Repair to Repaired.');
            await loadCrewData();
        } else {
            alert('Upload failed: ' + (res.error || 'Unknown error'));
            if (parent) parent.innerHTML = originalHtml;
            if (window.lucide) lucide.createIcons();
        }
    } catch (e) {
        console.error('Error uploading repair photo:', e);
        alert('Network error while uploading photo.');
        if (parent) parent.innerHTML = originalHtml;
        if (window.lucide) lucide.createIcons();
    }
}

// Open Repair Action Modal
function openCrewRepairModal(reportId, isReadOnly = false) {
    const report = allCrewReports.find(r => r.id === reportId);
    if (!report) return;

    const isMine = isReportAssignedToCurrentCrew(report);
    const readOnly = isReadOnly || !isMine;

    const repIdEl = document.getElementById('modal-report-id');
    if (repIdEl) repIdEl.value = report.id;

    const titleEl = document.getElementById('modal-defect-title') || document.getElementById('modal-repair-title');
    if (titleEl) titleEl.textContent = `${report.id} - ${report.road_name || 'Highway Segment'}`;

    const imgEl = document.getElementById('modal-defect-photo') || document.getElementById('modal-defect-img');
    if (imgEl) imgEl.src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';

    const idEl = document.getElementById('modal-defect-id');
    if (idEl) idEl.textContent = report.id;

    const sevEl = document.getElementById('modal-defect-severity') || document.getElementById('modal-defect-sev');
    if (sevEl) sevEl.textContent = report.severity || 'HIGH';

    const roadEl = document.getElementById('modal-defect-road');
    if (roadEl) roadEl.textContent = report.road_name || 'Survey Coordinates';

    const coordsEl = document.getElementById('modal-defect-coords');
    if (coordsEl && report.latitude && report.longitude) {
        coordsEl.textContent = `${parseFloat(report.latitude).toFixed(5)}, ${parseFloat(report.longitude).toFixed(5)}`;
    }
    
    const statusSelect = document.getElementById('modal-status-select') || document.getElementById('modal-new-status');
    if (statusSelect) {
        statusSelect.value = report.status || 'detected';
        statusSelect.disabled = readOnly;
    }

    const notesInput = document.getElementById('modal-notes') || document.getElementById('modal-repair-notes');
    if (notesInput) {
        notesInput.value = report.repair_notes || '';
        notesInput.readOnly = readOnly;
    }

    const fileInput = document.getElementById('modal-repair-file');
    const submitBtn = document.getElementById('modal-btn-submit');
    const photoGroup = fileInput ? fileInput.closest('div') : null;

    if (readOnly) {
        if (photoGroup) photoGroup.classList.add('hidden');
        if (submitBtn) submitBtn.classList.add('hidden');
    } else {
        if (photoGroup) photoGroup.classList.remove('hidden');
        if (submitBtn) submitBtn.classList.remove('hidden');
    }

    const gmapsNav = document.getElementById('modal-gmaps-nav');
    if (gmapsNav && report.latitude && report.longitude) {
        gmapsNav.href = `https://www.google.com/maps/dir/?api=1&destination=${report.latitude},${report.longitude}`;
    }

    const matEl = document.getElementById('modal-materials-used');
    if (matEl) matEl.value = report.materials_used || '';
    const costEl = document.getElementById('modal-repair-cost');
    if (costEl) costEl.value = report.repair_cost_bdt || '';

    const modal = document.getElementById('crew-repair-modal');
    if (modal) {
        modal.classList.remove('hidden');
        modal.classList.add('flex');
        lucide.createIcons();
    }
}

function closeCrewRepairModal() {
    const gmapsNav = document.getElementById('modal-gmaps-nav');
    if (gmapsNav && report.latitude && report.longitude) {
        gmapsNav.href = `https://www.google.com/maps/dir/?api=1&destination=${report.latitude},${report.longitude}`;
    }

    const matEl = document.getElementById('modal-materials-used');
    if (matEl) matEl.value = report.materials_used || '';
    const costEl = document.getElementById('modal-repair-cost');
    if (costEl) costEl.value = report.repair_cost_bdt || '';

    const modal = document.getElementById('crew-repair-modal');
    if (modal) {
        modal.classList.remove('flex');
        modal.classList.add('hidden');
    }
}

// Submit Repair Modal Form
async function submitCrewRepair(e) {
    e.preventDefault();
    const reportId = document.getElementById('modal-report-id').value;
    const statusSelect = document.getElementById('modal-status-select') || document.getElementById('modal-new-status');
    const notesInput = document.getElementById('modal-notes') || document.getElementById('modal-repair-notes');
    const newStatus = statusSelect ? statusSelect.value : 'under_repair';
    const notes = notesInput ? notesInput.value : '';
    const fileInput = document.getElementById('modal-repair-file');

    // MANDATORY REPAIR PHOTO ENFORCEMENT:
    const repObj = allCrewReports.find(r => r.id === reportId);
    const hasExistingRepairImage = repObj && repObj.repair_image_url;
    const hasNewRepairImage = fileInput && fileInput.files && fileInput.files[0];
    if (newStatus === 'resolved' && !hasExistingRepairImage && !hasNewRepairImage) {
        alert(currentAppLang === 'bn' 
            ? '⚠️ মেরামতের ছবি আপলোড করা আবশ্যক! মেরামত সম্পন্ন (Repaired) করার পূর্বে অনুগ্রহ করে মেরামতের সমাপ্তির ছবি আপলোড করুন।' 
            : '⚠️ Repair Photo Required! Please upload a Repaired Photo before changing status to Repaired / Resolved.');
        return;
    }

    const formData = new FormData();
    formData.append('report_id', reportId);
    formData.append('status', newStatus);
    if (newStatus === 'repair_submitted') {
        formData.append('action', 'submit_proof');
    }
    formData.append('repair_notes', notes);
    formData.append('materials_used', document.getElementById('modal-materials-used')?.value?.trim() || '');
    formData.append('repair_cost_bdt', document.getElementById('modal-repair-cost')?.value?.trim() || '');
    formData.append('assigned_crew', `${CREW_CONFIG.userName} (${CREW_CONFIG.teamName || 'Road Repair Unit'})`);
    formData.append('assigned_crew_id', CREW_CONFIG.userId);

    if (fileInput && fileInput.files[0]) {
        formData.append('repair_image', fileInput.files[0]);
    }

    if (newStatus === 'repair_submitted' && !hasExistingRepairImage && !hasNewRepairImage) {
        alert('Please upload a post-repair proof photo before submitting.');
        return;
    }

    try {
        const resp = await fetch('api/update_status.php', {
            method: 'POST',
            body: formData
        });
        const res = await resp.json();

        if (res.success) {
            closeCrewRepairModal();
            showCrewToast(currentAppLang === 'bn' ? 'মেরামতের তথ্য সংরক্ষিত হয়েছে' : 'Repair progress saved successfully');
            loadCrewData();
        } else {
            alert('Error: ' + (res.error || 'Could not save repair progress'));
        }
    } catch (err) {
        console.error('Submit error:', err);
    }
}

// Load Other Crews in My Upazilla & Nationwide Collaboration
async function loadPeerCrews() {
    try {
        const upz = CREW_CONFIG.upazilla || '';
        const resp = await fetch(`api/get_crews.php?upazilla=${encodeURIComponent(upz)}`);
        const res = await resp.json();
        if (res.success) {
            let list = res.data || res.crews || [];
            
            // If specific upazilla has 0 crews, load all registered highway crews so section is NEVER empty!
            if (list.length === 0) {
                const fallbackResp = await fetch('api/get_crews.php');
                const fallbackRes = await fallbackResp.json();
                if (fallbackRes.success) {
                    list = fallbackRes.data || fallbackRes.crews || [];
                }
            }

            peerCrewsData = list;
            renderPeerCrews(peerCrewsData);
        }
    } catch (e) {
        console.warn('Peer crews load error:', e);
    }
}

// Live Search Filter for Other Construction Crews
function filterPeerCrews() {
    const q = (document.getElementById('peer-crew-search')?.value || '').trim().toLowerCase();
    if (!q) {
        renderPeerCrews(peerCrewsData);
        return;
    }
    const filtered = peerCrewsData.filter(c => 
        (c.name || '').toLowerCase().includes(q) ||
        (c.team_name || '').toLowerCase().includes(q) ||
        (c.upazilla || '').toLowerCase().includes(q) ||
        (c.phone || '').toLowerCase().includes(q) ||
        (c.id || '').toLowerCase().includes(q)
    );
    renderPeerCrews(filtered);
}

function renderPeerCrews(crews) {
    const container = document.getElementById('peer-crews-list');
    if (!container) return;

    if (crews.length === 0) {
        container.innerHTML = `
            <div class="col-span-full py-6 text-center text-slate-400 text-xs">
                ${currentAppLang === 'bn' ? 'এই উপজেলায় অন্য কোন কর্মী নিবন্ধিত নেই।' : 'No other active crew units currently registered in this Upazilla.'}
            </div>
        `;
        return;
    }

    container.innerHTML = crews.map(c => {
        const isCurrent = c.id === CREW_CONFIG.userId;
        return `
            <div class="p-4 sm:p-5 rounded-xl border ${isCurrent ? 'bg-amber-50/40 border-amber-300' : 'bg-slate-50 border-slate-200'} flex flex-col justify-between">
                <div>
                    <div class="flex items-center justify-between gap-2">
                        <span class="text-base font-bold text-slate-900">${c.name}</span>
                        ${isCurrent ? `
                            <span class="text-xs font-extrabold uppercase px-2 py-0.5 rounded bg-amber-500 text-white">
                                ${currentAppLang === 'bn' ? 'আপনি' : 'You'}
                            </span>
                        ` : ''}
                    </div>
                    <div class="text-sm text-slate-600 mt-1">
                        ${c.team_name || 'Highway Maintenance Crew'} &bull; ${c.upazilla}
                    </div>

                    ${c.phone ? `
                        <div class="text-sm text-slate-700 mt-2.5 flex items-center gap-2">
                            <i data-lucide="phone" class="w-4 h-4 text-slate-400"></i>
                            <a href="tel:${c.phone}" class="hover:text-amber-700 font-mono">${c.phone}</a>
                        </div>
                    ` : ''}
                </div>

                <div class="mt-3.5 pt-2.5 border-t border-slate-200/60 flex items-center justify-between text-xs sm:text-sm">
                    <span class="text-slate-400 font-mono text-xs">${c.id}</span>
                    ${c.active_report_ids ? `
                        <span class="text-sky-700 font-semibold truncate max-w-[180px]" title="Assigned: ${c.active_report_ids}">
                            🔧 ${c.active_report_ids.split(',').length} ${currentAppLang === 'bn' ? 'টি মেরামত' : 'Defects'}
                        </span>
                    ` : `
                        <span class="text-slate-400 italic">${currentAppLang === 'bn' ? 'খালি' : 'Available'}</span>
                    `}
                </div>
            </div>
        `;
    }).join('');

    lucide.createIcons();
}

// Toast Notifications
function showCrewToast(msg) {
    document.querySelectorAll('.crew-toast-item').forEach(el => el.remove());
    const toast = document.createElement('div');
    toast.className = 'crew-toast-item fixed bottom-5 left-1/2 -translate-x-1/2 z-[1200] max-w-[90vw] bg-slate-900 text-white px-4 py-3 rounded-2xl shadow-2xl border border-amber-500/30 text-xs font-bold flex items-center justify-center gap-2 text-center';
    const mainEl = document.querySelector('main');
    if (mainEl) {
        const rect = mainEl.getBoundingClientRect();
        if (rect.width > 0) {
            toast.style.left = `${rect.left + rect.width / 2}px`;
        }
    }
    toast.innerHTML = `
        <span class="w-2 h-2 rounded-full bg-amber-400 shrink-0"></span>
        <span>${msg}</span>
    `;
    document.body.appendChild(toast);
    setTimeout(() => {
        toast.style.opacity = '0';
        toast.style.transition = 'opacity 0.5s';
        setTimeout(() => toast.remove(), 500);
    }, 4000);
}

// Helpers
function formatNumber(num) {
    if (typeof formatNum === 'function') return formatNum(num);
    return num;
}

function formatDate(isoStr) {
    if (!isoStr) return 'Recent';
    try {
        const d = new Date(isoStr);
        return d.toLocaleDateString(currentAppLang === 'bn' ? 'bn-BD' : 'en-US', {
            month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit'
        });
    } catch (e) {
        return isoStr;
    }
}

// Logout
function handleLogout() {
    showLogoutConfirmModal(async () => {
        try {
            await fetch('api/auth.php?action=logout');
        } finally {
            window.location.href = 'login.php?view=signin';
        }
    });
}

// Global Callback for Language Switch (Called by setAppLanguage in i18n.js)
window.onLanguageChanged = function(lang) {
    applyCrewLanguage(lang);
};

// Bilingual Translation Engine for Construction Crew Dashboard
function applyCrewLanguage(lang) {
    currentAppLang = lang || (localStorage.getItem('sorok_lang') || 'en');

    // 1. Update Language Switcher Buttons appearance
    const btnBn = document.getElementById('lang-btn-bn');
    const btnEn = document.getElementById('lang-btn-en');
    if (currentAppLang === 'bn') {
        if (btnBn) btnBn.className = "px-3.5 py-2 rounded-lg bg-white text-amber-800 shadow-xs font-bold text-xs sm:text-sm";
        if (btnEn) btnEn.className = "px-3.5 py-2 rounded-lg text-slate-500 hover:text-slate-800 font-bold text-xs sm:text-sm cursor-pointer";
    } else {
        if (btnEn) btnEn.className = "px-3.5 py-2 rounded-lg bg-white text-sky-800 shadow-xs font-bold text-xs sm:text-sm";
        if (btnBn) btnBn.className = "px-3.5 py-2 rounded-lg text-slate-500 hover:text-slate-800 font-bold text-xs sm:text-sm cursor-pointer";
    }

    const isBn = (currentAppLang === 'bn');
    const upzName = typeof translateGeoName === 'function' ? translateGeoName(CREW_CONFIG.upazilla) : CREW_CONFIG.upazilla;
    const distName = typeof translateGeoName === 'function' ? translateGeoName(CREW_CONFIG.district) : CREW_CONFIG.district;

    // Immediately update Analytics view headings & chart so it never lags behind language switches
    try {
        if (typeof renderCrewAnalyticsSegment === 'function') {
            renderCrewAnalyticsSegment();
        }
    } catch (e) { console.warn('Analytics immediate language refresh error:', e); }

    // 2. Top Header Elements
    const elCrewTitle = document.getElementById('badge-crew-title');
    const elUpzHeader = document.getElementById('header-crew-upazilla');
    const elAuthNav = document.getElementById('nav-authority-link');
    const elLogout = document.getElementById('nav-logout-text');

    if (elCrewTitle) elCrewTitle.textContent = isBn ? 'নির্মাণ কর্মী দল' : 'Construction Crew';
    if (elUpzHeader) elUpzHeader.textContent = `${upzName}, ${distName}`;
    const elSidebarUpz = document.getElementById('crew-sidebar-upazilla');
    if (elSidebarUpz) elSidebarUpz.textContent = upzName;
    if (elAuthNav) elAuthNav.textContent = isBn ? 'কর্তৃপক্ষ ভিউ' : 'Authority View';
    if (elLogout) elLogout.textContent = isBn ? 'লগআউট' : 'Logout';

    // 3. Scope & Filter Bar Elements
    const elScopeLbl = document.getElementById('lbl-scope');
    const elMyUpzLbl = document.getElementById('txt-my-upazilla-lbl');
    const elScopeUpzName = document.getElementById('scope-upazilla-name');
    const elAllBdLbl = document.getElementById('txt-all-bd-lbl');
    const elJumpMap = document.getElementById('txt-jump-map');

    if (elScopeLbl) elScopeLbl.textContent = isBn ? 'রেকর্ড পরিসীমা:' : 'Record Scope:';
    if (elMyUpzLbl) elMyUpzLbl.textContent = isBn ? 'আমার উপজেলা:' : 'My Upazilla:';
    if (elScopeUpzName) elScopeUpzName.textContent = upzName;
    if (elAllBdLbl) elAllBdLbl.textContent = isBn ? 'সমগ্র বাংলাদেশ' : 'All Bangladesh';
    if (elJumpMap) elJumpMap.textContent = isBn ? 'লাইভ জিআইএস ম্যাপ' : 'GIS Live Map';

    // 4. KPI Cards
    const kpiAssignedTitle = document.getElementById('kpi-title-assigned');
    const kpiAssignedSub = document.getElementById('kpi-sub-assigned');
    const kpiRepairTitle = document.getElementById('kpi-title-in-repair');
    const kpiRepairSub = document.getElementById('kpi-sub-repair');
    const kpiCompTitle = document.getElementById('kpi-title-completed');
    const kpiCompSub = document.getElementById('kpi-sub-completed');
    const kpiCritTitle = document.getElementById('kpi-title-critical');
    const kpiCritSub = document.getElementById('kpi-sub-critical');

    if (kpiAssignedTitle) kpiAssignedTitle.textContent = isBn ? 'আমার অর্পিত কাজ' : 'My Assigned Tasks';
    if (kpiAssignedSub) kpiAssignedSub.textContent = isBn ? 'সক্রিয় কার্যআদেশ' : 'Active Work Orders';
    if (kpiRepairTitle) kpiRepairTitle.textContent = isBn ? "মেরামত চলছে" : 'Under Repair';
    if (kpiRepairSub) kpiRepairSub.textContent = isBn ? 'চলমান মেরামত কাজ' : 'Work In Progress';
    if (kpiCompTitle) kpiCompTitle.textContent = isBn ? "মেরামত সম্পন্ন" : 'Repaired & Resolved';
    if (kpiCompSub) kpiCompSub.textContent = isBn ? 'যানবাহন চলাচল স্বাভাবিক' : 'Traffic Restored';
    if (kpiCritTitle) kpiCritTitle.textContent = isBn ? 'সংকটাপন্ন ঝুঁকি' : 'Critical Severity';
    if (kpiCritSub) kpiCritSub.textContent = isBn ? 'জরুরি নিরাপত্তা সতর্কতা' : 'Urgent Safety Hazard';

    // 5. GIS Map Header & Controls
    const mapHeading = document.getElementById('map-heading-crew');
    const mapSub = document.getElementById('map-sub-crew');
    const crewTrackText = document.getElementById('crew-track-text');
    const crewLocateText = document.getElementById('crew-locate-text');
    const btnRecenter = document.getElementById('btn-recenter-crew');

    if (mapHeading) {
        mapHeading.innerHTML = isBn 
            ? `লাইভ জিআইএস সড়ক ঝুঁকি ম্যাপ &bull; <span class="text-amber-600 font-bold">${upzName} ফোকাস</span>`
            : `Live GIS Road Hazard Map &bull; <span class="text-amber-600 font-bold">${upzName} Focus</span>`;
    }
    if (mapSub) {
        mapSub.textContent = isBn 
            ? 'তীব্রতা অনুযায়ী রঙিন পিন। উচ্চ ঝুঁকির ত্রুটিতে পালসিং রাডার সতর্কতা।' 
            : 'Field location pins colored by severity. Pulsing radar on high-risk pavement defects.';
    }
    if (crewTrackText) {
        const isTracking = (typeof isTrackingCrewLocation !== 'undefined' && isTrackingCrewLocation);
        crewTrackText.textContent = isTracking 
            ? (isBn ? 'লাইভ জিপিএস: সক্রিয়' : 'Live GPS: Active') 
            : (isBn ? 'লাইভ জিপিএস: বন্ধ' : 'Live GPS: OFF');
    }
    if (crewLocateText) crewLocateText.textContent = isBn ? 'আমার অবস্থান' : 'My Location';
    if (btnRecenter) btnRecenter.textContent = isBn ? 'উপজেলা কেন্দ্র' : 'Center Upazilla';

    // 6. Table Headers & Search
    const tableHeading = document.getElementById('table-heading-crew');
    const searchInput = document.getElementById('crew-search-input');
    const thPhoto = document.getElementById('th-photo');
    const thIdDate = document.getElementById('th-id-date');
    const thLocation = document.getElementById('th-location');
    const thSeverity = document.getElementById('th-severity');
    const thAssignedCrew = document.getElementById('th-assigned-crew');
    const thRepairPhoto = document.getElementById('th-repair-photo');
    const thStatus = document.getElementById('th-status');
    const thActions = document.getElementById('th-actions');

    if (thRepairPhoto) thRepairPhoto.textContent = isBn ? "মেরামতের ছবি আপলোড" : 'Upload Repaired Photo Image';

    if (tableHeading) tableHeading.textContent = isBn ? 'সড়ক মেরামত কার্যভার ও গর্তের রেকর্ড' : 'Road Repair Assignments & Pothole Records';
    const woTabLabels = isBn
        ? { all: 'সকল', assigned: 'দায়িত্বপ্রাপ্ত', under_repair: 'মেরামত চলছে', completed: 'সম্পন্ন' }
        : { all: 'All', assigned: 'Assigned', under_repair: 'Under Repair', completed: 'Completed' };
    document.querySelectorAll('[data-wo-tab]').forEach((btn) => {
        const key = btn.getAttribute('data-wo-tab');
        if (woTabLabels[key]) btn.textContent = woTabLabels[key];
    });
    if (searchInput) searchInput.placeholder = isBn ? 'আইডি, সড়ক, মেরামত দল দিয়ে খুঁজুন...' : 'Search by ID, Road, Crew...';
    if (thPhoto) thPhoto.textContent = isBn ? 'ছবি' : 'Photo';
    if (thIdDate) thIdDate.textContent = isBn ? 'ত্রুটির আইডি ও তারিখ' : 'Defect ID & Date';
    if (thLocation) thLocation.textContent = isBn ? 'অবস্থান ও স্থানাঙ্ক' : 'Location & Coordinates';
    if (thSeverity) thSeverity.textContent = isBn ? 'তীব্রতা ও নির্ভুলতা' : 'Severity & Conf';
    if (thAssignedCrew) thAssignedCrew.textContent = isBn ? 'দায়িত্বপ্রাপ্ত মেরামত দল' : 'Assigned Crew';
    if (thStatus) thStatus.textContent = isBn ? 'লাইফসাইকেল স্ট্যাটাস' : 'Lifecycle Status';
    if (thActions) thActions.textContent = isBn ? 'পদক্ষেপ' : 'Actions';

    // 7. Peer Crews Section
    const peerHeading = document.getElementById('other-crews-heading');
    const peerSub = document.getElementById('other-crews-sub');
    const peerSearch = document.getElementById('peer-crew-search');

    if (peerHeading) {
        peerHeading.innerHTML = isBn 
            ? `<span class="text-indigo-600 font-extrabold">${upzName}</span> উপজেলার অন্যান্য নির্মাণ দল`
            : `Other Construction Crews in <span class="text-indigo-600 font-extrabold">${upzName}</span>`;
    }
    if (peerSub) {
        peerSub.textContent = isBn 
            ? 'এই অঞ্চলে অন্যান্য সড়ক মেরামতে নিয়োজিত সহকর্মী ফিল্ড ইউনিটসমূহ।' 
            : 'Peer road maintenance units assigned to other pothole repairs in this jurisdiction.';
    }
    if (peerSearch) peerSearch.placeholder = isBn ? 'অন্যান্য মেরামত দল খুঁজুন...' : 'Search other crews...';

    // 8. Modal Elements
    const modalTitle = document.getElementById('modal-title-text');
    const modalSub = document.getElementById('modal-sub-text');
    const modalLblStatus = document.getElementById('modal-lbl-status');
    const modalLblNotes = document.getElementById('modal-lbl-notes');
    const modalLblPhoto = document.getElementById('modal-lbl-photo');
    const modalBtnCancel = document.getElementById('modal-btn-cancel');
    const modalBtnSave = document.getElementById('modal-btn-save-text');

    if (modalTitle) modalTitle.textContent = isBn ? 'সড়ক ত্রুটি মেরামতের অগ্রগতি লগ' : 'Road Defect Repair Progress Log';
    if (modalSub) modalSub.textContent = isBn ? 'কাজের অগ্রগতি স্ট্যাটাস আপডেট করুন ও ছবি দিন।' : 'Update lifecycle repair status & submit field completion proof.';
    if (modalLblStatus) modalLblStatus.textContent = isBn ? 'বর্তমান কাজের অগ্রগতি স্ট্যাটাস' : 'Current Lifecycle Status';
    if (modalLblNotes) modalLblNotes.textContent = isBn ? 'মাঠ পর্যায়ের কাজের অগ্রগতি নোট' : 'Field Work Progress Notes';
    if (modalLblPhoto) modalLblPhoto.textContent = isBn ? 'মেরামত সমাপ্তির ছবি আপলোড করুন' : 'Upload Repair Proof Photo';
    if (modalBtnCancel) modalBtnCancel.textContent = isBn ? 'বাতিল' : 'Cancel';
    if (modalBtnSave) modalBtnSave.textContent = isBn ? 'স্ট্যাটাস আপডেট সংরক্ষণ করুন' : 'Save Status Update';
    const statusSelect = document.getElementById('modal-status-select') || document.getElementById('modal-new-status');
    if (statusSelect && statusSelect.options.length >= 3) {
        statusSelect.options[0].text = isBn ? '🔍 যাচাইকৃত (কাজের অপেক্ষায়)' : '🔍 Verified';
        statusSelect.options[1].text = isBn ? '🔧 মেরামত কাজ চলমান' : '🔧 Under Repair';
        statusSelect.options[2].text = isBn ? '✅ মেরামত সম্পন্ন' : '✅ Repaired / Resolved';
    }

    // 9. Re-render dynamic components (isolated so one section never blocks another)
    try {
        if (typeof renderCrewAnalyticsSegment === 'function') {
            renderCrewAnalyticsSegment();
        }
    } catch (e) { console.warn('Analytics language refresh error:', e); }

    try {
        if (typeof populateCrewUpazillaFilter === 'function') {
            populateCrewUpazillaFilter(allCrewReports || []);
        }
    } catch (e) { console.warn('Upazilla filter refresh error:', e); }

    try {
        if (typeof populateCrewAnalyticsFilters === 'function') {
            populateCrewAnalyticsFilters();
        }
    } catch (e) { console.warn('Analytics filters refresh error:', e); }

    try {
        applyCrewFilters();
    } catch (e) { console.warn('Crew filters refresh error:', e); }

    try {
        if (peerCrewsData && peerCrewsData.length > 0) {
            renderPeerCrews(peerCrewsData);
        }
    } catch (e) { console.warn('Peer crews refresh error:', e); }

    try {
        if (typeof updateCrewNearestHazardDisplay === 'function') {
            updateCrewNearestHazardDisplay();
        }
    } catch (e) { console.warn('Nearest hazard refresh error:', e); }
}


// Work Order Tabs & Quick Actions
window.crewWorkOrderTab = 'all';

function setCrewWorkOrderTab(tab) {
    window.crewWorkOrderTab = tab;
    document.querySelectorAll('[data-wo-tab]').forEach((btn) => {
        const active = btn.getAttribute('data-wo-tab') === tab;
        btn.className = active
            ? 'px-2.5 py-1 rounded-lg bg-white text-slate-900 shadow-2xs cursor-pointer'
            : 'px-2.5 py-1 rounded-lg text-slate-600 hover:text-slate-900 cursor-pointer';
    });
    applyCrewFilters();
}

function quickStartCrewWork() {
    const sel = document.getElementById('modal-new-status');
    if (sel) sel.value = 'under_repair';
    const form = document.getElementById('crew-repair-modal')?.querySelector('form');
    if (form) form.requestSubmit();
}

function openFirstReworkModal() {
    if (window._firstReworkReportId) {
        openCrewRepairModal(window._firstReworkReportId, false);
    }
}

function openCrewDetailsPage(reportId) {
    if (!reportId) return;
    window.location.href = `crew_details.php?id=${encodeURIComponent(reportId)}`;
}

async function submitCrewProfileUpdate(e) {
    e.preventDefault();
    const fd = new FormData(e.target);
    fd.append('action', 'update_profile');
    try {
        const resp = await fetch('api/auth.php', { method: 'POST', body: fd });
        const res = await resp.json();
        if (res.success) {
            const pwdInput = e.target.querySelector('input[name="new_password"]');
            if (pwdInput) pwdInput.value = '';
            showCrewToast(currentAppLang === 'bn' ? '✓ প্রোফাইল সফলভাবে হালনাগাদ হয়েছে' : '✓ Profile updated successfully');
            setTimeout(() => window.location.reload(), 800);
        } else {
            alert(res.error || (currentAppLang === 'bn' ? 'প্রোফাইল হালনাগাদ করা যায়নি' : 'Could not update profile'));
        }
    } catch (err) {
        console.error('Crew profile update error:', err);
    }
}

window.crewGeoHierarchy = window.DEFAULT_BD_GEO_HIERARCHY || {};

async function populateCrewUpazillaFilter(reports) {
    if (window.DEFAULT_BD_GEO_HIERARCHY && Object.keys(window.DEFAULT_BD_GEO_HIERARCHY).length > 0) {
        window.crewGeoHierarchy = window.DEFAULT_BD_GEO_HIERARCHY;
    } else if (Object.keys(window.crewGeoHierarchy || {}).length <= 1) {
        try {
            const resp = await fetch('api/upazilla_analytics.php');
            const json = await resp.json();
            if (json.success && json.hierarchy) {
                window.crewGeoHierarchy = json.hierarchy;
            }
        } catch (e) {
            console.warn('Crew geo hierarchy fallback:', e);
        }
    }

    if (Object.keys(window.crewGeoHierarchy || {}).length === 0) {
        (reports || []).forEach(r => {
            const d = (r.division || '').trim();
            const dist = (r.district || '').trim();
            const upz = (r.upazilla || '').trim();
            if (d) {
                window.crewGeoHierarchy[d] = window.crewGeoHierarchy[d] || {};
                if (dist) {
                    window.crewGeoHierarchy[d][dist] = window.crewGeoHierarchy[d][dist] || [];
                    if (upz && !window.crewGeoHierarchy[d][dist].includes(upz)) window.crewGeoHierarchy[d][dist].push(upz);
                }
            }
        });
    }

    const divSel = document.getElementById('crew-geo-division');
    if (!divSel) return;
    const prevDiv = divSel.value || 'all';
    const allDivLbl = typeof t === 'function' ? t('geo_all_divisions') : 'All Divisions';
    divSel.innerHTML = `<option value="all">${allDivLbl}</option>`;
    Object.keys(window.crewGeoHierarchy || {}).sort().forEach(d => {
        if (Object.keys(window.crewGeoHierarchy[d] || {}).length === 0) return;
        const opt = document.createElement('option');
        opt.value = d;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(d) : d;
        if (d === prevDiv) opt.selected = true;
        divSel.appendChild(opt);
    });
    onCrewGeoDivisionChange(false);
}

function onCrewGeoDivisionChange(shouldFilter = true) {
    const divVal = document.getElementById('crew-geo-division')?.value || 'all';
    const distSel = document.getElementById('crew-geo-district');
    if (!distSel) return;
    const prevDist = distSel.value || 'all';
    const allDistLbl = typeof t === 'function' ? t('geo_all_districts') : 'All Districts';
    distSel.innerHTML = `<option value="all">${allDistLbl}</option>`;

    const districts = new Set();
    if (divVal === 'all') {
        Object.values(window.crewGeoHierarchy || {}).forEach(dMap => Object.keys(dMap || {}).forEach(dist => districts.add(dist)));
    } else if (window.crewGeoHierarchy[divVal]) {
        Object.keys(window.crewGeoHierarchy[divVal]).forEach(dist => districts.add(dist));
    }
    Array.from(districts).sort().forEach(dist => {
        const opt = document.createElement('option');
        opt.value = dist;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(dist) : dist;
        if (dist === prevDist) opt.selected = true;
        distSel.appendChild(opt);
    });
    onCrewGeoDistrictChange(shouldFilter);
}

function onCrewGeoDistrictChange(shouldFilter = true) {
    const divVal = document.getElementById('crew-geo-division')?.value || 'all';
    const distVal = document.getElementById('crew-geo-district')?.value || 'all';
    const upzSel = document.getElementById('crew-geo-upazilla');
    if (!upzSel) return;
    const prevUpz = upzSel.value || 'all';
    const allUpzLbl = typeof t === 'function' ? t('geo_all_upazillas') : 'All Upazillas';
    upzSel.innerHTML = `<option value="all">${allUpzLbl}</option>`;

    const upazillas = new Set();
    const divKeys = divVal === 'all' ? Object.keys(window.crewGeoHierarchy || {}) : [divVal];
    divKeys.forEach(d => {
        const dMap = window.crewGeoHierarchy[d] || {};
        const distKeys = distVal === 'all' ? Object.keys(dMap) : [distVal];
        distKeys.forEach(dist => {
            (dMap[dist] || []).forEach(u => upazillas.add(u));
        });
    });
    Array.from(upazillas).sort().forEach(u => {
        const opt = document.createElement('option');
        opt.value = u;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(u) : u;
        if (u === prevUpz) opt.selected = true;
        upzSel.appendChild(opt);
    });
    if (shouldFilter) applyCrewFilters();
}

function resetCrewGeoFilters() {
    const d = document.getElementById('crew-geo-division');
    const dist = document.getElementById('crew-geo-district');
    const u = document.getElementById('crew-geo-upazilla');
    const s = document.getElementById('crew-geo-search');
    if (d) d.value = 'all';
    if (dist) dist.value = 'all';
    if (u) u.value = 'all';
    if (s) s.value = '';
    onCrewGeoDivisionChange(true);
}

/* ==========================================================================
   CREW GRAPHICAL ANALYTICS SEGMENT (My Upazilla Default + Whole Bangladesh)
   ========================================================================== */
let crewAnalyticsScope = 'upazilla'; // 'upazilla' | 'national'

function setCrewAnalyticsScope(scope) {
    crewAnalyticsScope = scope === 'national' ? 'national' : 'upazilla';
    const btnUpz = document.getElementById('btn-analytics-scope-upazilla');
    const btnNat = document.getElementById('btn-analytics-scope-national');
    const geoBar = document.getElementById('crew-analytics-geo-bar');

    if (crewAnalyticsScope === 'upazilla') {
        if (btnUpz) btnUpz.className = 'px-3.5 py-2 rounded-lg bg-amber-500 text-white shadow-xs transition cursor-pointer';
        if (btnNat) btnNat.className = 'px-3.5 py-2 rounded-lg text-slate-600 hover:text-slate-900 transition cursor-pointer';
        if (geoBar) geoBar.classList.add('hidden');
    } else {
        if (btnNat) btnNat.className = 'px-3.5 py-2 rounded-lg bg-amber-500 text-white shadow-xs transition cursor-pointer';
        if (btnUpz) btnUpz.className = 'px-3.5 py-2 rounded-lg text-slate-600 hover:text-slate-900 transition cursor-pointer';
        if (geoBar) geoBar.classList.remove('hidden');
        populateCrewAnalyticsFilters();
    }
    renderCrewAnalyticsSegment();
}

function populateCrewAnalyticsFilters() {
    const hierarchy = window.crewGeoHierarchy || window.DEFAULT_BD_GEO_HIERARCHY || {};
    const divSel = document.getElementById('crew-analytics-div');
    if (!divSel) return;
    const prevDiv = divSel.value || 'all';
    const allDivLbl = typeof t === 'function' ? t('geo_all_divisions') : 'All Divisions';
    divSel.innerHTML = `<option value="all">${allDivLbl}</option>`;
    Object.keys(hierarchy).sort().forEach((d) => {
        if (Object.keys(hierarchy[d] || {}).length === 0) return;
        const opt = document.createElement('option');
        opt.value = d;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(d) : d;
        if (d === prevDiv) opt.selected = true;
        divSel.appendChild(opt);
    });
    onCrewAnalyticsDivChange(false);
}

function onCrewAnalyticsDivChange(shouldRender = true) {
    const hierarchy = window.crewGeoHierarchy || window.DEFAULT_BD_GEO_HIERARCHY || {};
    const divVal = document.getElementById('crew-analytics-div')?.value || 'all';
    const distSel = document.getElementById('crew-analytics-dist');
    if (!distSel) return;
    const prevDist = distSel.value || 'all';
    const allDistLbl = typeof t === 'function' ? t('geo_all_districts') : 'All Districts';
    distSel.innerHTML = `<option value="all">${allDistLbl}</option>`;

    const districts = new Set();
    if (divVal === 'all') {
        Object.values(hierarchy).forEach((dMap) => Object.keys(dMap || {}).forEach((dist) => districts.add(dist)));
    } else if (hierarchy[divVal]) {
        Object.keys(hierarchy[divVal]).forEach((dist) => districts.add(dist));
    }
    Array.from(districts).sort().forEach((dist) => {
        const opt = document.createElement('option');
        opt.value = dist;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(dist) : dist;
        if (dist === prevDist) opt.selected = true;
        distSel.appendChild(opt);
    });
    onCrewAnalyticsDistChange(shouldRender);
}

function onCrewAnalyticsDistChange(shouldRender = true) {
    const hierarchy = window.crewGeoHierarchy || window.DEFAULT_BD_GEO_HIERARCHY || {};
    const divVal = document.getElementById('crew-analytics-div')?.value || 'all';
    const distVal = document.getElementById('crew-analytics-dist')?.value || 'all';
    const upzSel = document.getElementById('crew-analytics-upz');
    if (!upzSel) return;
    const prevUpz = upzSel.value || 'all';
    const allUpzLbl = typeof t === 'function' ? t('geo_all_upazillas') : 'All Upazillas';
    upzSel.innerHTML = `<option value="all">${allUpzLbl}</option>`;

    const upazillas = new Set();
    const divKeys = divVal === 'all' ? Object.keys(hierarchy) : [divVal];
    divKeys.forEach((d) => {
        const dMap = hierarchy[d] || {};
        const distKeys = distVal === 'all' ? Object.keys(dMap) : [distVal];
        distKeys.forEach((dist) => (dMap[dist] || []).forEach((u) => upazillas.add(u)));
    });
    Array.from(upazillas).sort().forEach((u) => {
        const opt = document.createElement('option');
        opt.value = u;
        opt.textContent = typeof translateGeoName === 'function' ? translateGeoName(u) : u;
        if (u === prevUpz) opt.selected = true;
        upzSel.appendChild(opt);
    });
    if (shouldRender) renderCrewAnalyticsSegment();
}

function renderCrewAnalyticsSegment() {
    const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn')
        || localStorage.getItem('sorok_lang') === 'bn'
        || document.documentElement.lang === 'bn';
    const upzName = typeof translateGeoName === 'function' ? translateGeoName(CREW_CONFIG.upazilla) : CREW_CONFIG.upazilla;

    const hEl = document.getElementById('crew-analytics-heading');
    const subEl = document.getElementById('crew-analytics-sub');
    const myUpzEl = document.getElementById('txt-analytics-my-upz');
    const allBdEl = document.getElementById('txt-analytics-all-bd');

    if (hEl) hEl.textContent = isBn ? 'উপজেলা গর্তের ঘনত্ব বিশ্লেষণ' : 'Upazilla Pothole Density Analytics';
    if (subEl) subEl.textContent = isBn ? 'আপনার নির্ধারিত উপজেলা বা সমগ্র বাংলাদেশের দৈনিক গর্ত ও মেরামতের গ্রাফ।' : 'Daily pothole records vs repaired potholes for your assigned upazilla or nationwide.';
    if (myUpzEl) myUpzEl.textContent = isBn ? `আমার উপজেলা: ${upzName}` : `My Upazilla: ${CREW_CONFIG.upazilla}`;
    if (allBdEl) allBdEl.textContent = isBn ? 'সমগ্র বাংলাদেশ' : 'All Bangladesh';

    if (typeof renderUpazillaDensityWaveChart !== 'function') return;

    if (!window._crewDataLoaded && (!allCrewReports || allCrewReports.length === 0)) {
        const chartEl = document.getElementById('crew-analytics-density-chart');
        if (chartEl) {
            chartEl.innerHTML = `<div class="bg-white rounded-2xl border border-slate-200/90 p-8 text-center text-xs text-slate-400">${isBn ? 'গ্রাফের তথ্য লোড হচ্ছে...' : 'Loading daily analytics...'}</div>`;
        }
        return;
    }

    const reports = Array.isArray(allCrewReports) ? allCrewReports : [];
    let filtered = reports;
    let label = CREW_CONFIG.upazilla;

    if (crewAnalyticsScope === 'upazilla') {
        const targetUpz = (CREW_CONFIG.upazilla || '').trim().toLowerCase();
        filtered = reports.filter((r) => {
            const rUpz = (r.upazilla || '').trim().toLowerCase();
            const rRoad = (r.road_name || '').toLowerCase();
            return rUpz === targetUpz || (targetUpz && rRoad.includes(targetUpz));
        });
    } else {
        const divVal = document.getElementById('crew-analytics-div')?.value || 'all';
        const distVal = document.getElementById('crew-analytics-dist')?.value || 'all';
        const upzVal = document.getElementById('crew-analytics-upz')?.value || 'all';
        filtered = reports.filter((r) => {
            if (divVal !== 'all' && (r.division || '').trim().toLowerCase() !== divVal.toLowerCase()) return false;
            if (distVal !== 'all' && (r.district || '').trim().toLowerCase() !== distVal.toLowerCase()) return false;
            if (upzVal !== 'all' && (r.upazilla || '').trim().toLowerCase() !== upzVal.toLowerCase()) return false;
            return true;
        });
        label = upzVal !== 'all' ? upzVal : 'all';
    }

    renderUpazillaDensityWaveChart('crew-analytics-density-chart', filtered, label, reports.length);
}
