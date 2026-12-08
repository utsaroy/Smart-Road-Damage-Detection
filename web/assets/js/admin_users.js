/**
 * Central Admin: Pending Account Requests & Valid Registered Users Management
 * Bilingual (English / বাংলা) support via i18n.js
 */

let adminPendingData = { authority: [], crew: [] };
let adminValidData = { authority: [], crew: [] };
let adminUserLookup = {};

function adminEsc(str) {
    if (str === null || str === undefined) return '';
    return String(str)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
}

function adminTranslateGeo(val) {
    if (!val) return '--';
    if (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn' && typeof translateGeoName === 'function') {
        return translateGeoName(val);
    }
    return val;
}

function adminTr(key, fallback) {
    if (typeof t === 'function') {
        const res = t(key);
        if (res && res !== key) return res;
    }
    return fallback;
}

function adminRoleBadgeHtml(role) {
    if (role === 'authority') {
        return `<span class="inline-flex items-center gap-1 px-3 py-1 rounded-full text-xs sm:text-sm font-bold bg-sky-50 text-sky-700 border border-sky-200">${adminEsc(adminTr('role_badge_authority', 'AUTHORITY'))}</span>`;
    }
    return `<span class="inline-flex items-center gap-1 px-3 py-1 rounded-full text-xs sm:text-sm font-bold bg-amber-50 text-amber-700 border border-amber-200">${adminEsc(adminTr('role_badge_crew', 'CREW'))}</span>`;
}

function updateAdminPendingBadge(total) {
    const badge = document.getElementById('admin-pending-badge');
    if (!badge) return;
    if (total > 0) {
        badge.textContent = String(total);
        badge.classList.remove('hidden');
    } else {
        badge.classList.add('hidden');
    }
}

async function loadAdminPendingRequests() {
    try {
        const res = await fetch('api/admin_users.php?action=list_pending', { cache: 'no-store' });
        const data = await res.json();
        if (!data.success) return;

        adminPendingData.authority = data.authority || [];
        adminPendingData.crew = data.crew || [];

        [...adminPendingData.authority, ...adminPendingData.crew].forEach(u => {
            adminUserLookup[u.id] = u;
        });

        updateAdminPendingBadge(data.counts ? data.counts.total : (adminPendingData.authority.length + adminPendingData.crew.length));
        renderAdminPendingTables();
    } catch (err) {
        console.error('Failed to load pending requests:', err);
    }
}

function renderAdminPendingTables() {
    const authBody = document.getElementById('pending-authority-tbody');
    const crewBody = document.getElementById('pending-crew-tbody');
    const authCount = document.getElementById('pending-auth-count');
    const crewCount = document.getElementById('pending-crew-count');

    if (authCount) authCount.textContent = String(adminPendingData.authority.length);
    if (crewCount) crewCount.textContent = String(adminPendingData.crew.length);

    const viewDetailsLabel = adminTr('admin_btn_view_details', 'View Details');

    const renderRows = (list, emptyKey, emptyFallback) => {
        if (!list.length) {
            return `<tr><td colspan="5" class="py-7 text-center text-slate-400 text-xs">${adminEsc(adminTr(emptyKey, emptyFallback))}</td></tr>`;
        }
        return list.map(u => `
            <tr class="hover:bg-slate-50/80 transition">
                <td class="py-4 px-4 font-mono font-bold text-slate-900 text-sm sm:text-base">#${adminEsc(u.request_id || '----')}</td>
                <td class="py-4 px-4 font-semibold text-slate-900 text-sm sm:text-base">${adminEsc(u.name)}</td>
                <td class="py-4 px-4">${adminRoleBadgeHtml(u.role)}</td>
                <td class="py-4 px-4 text-slate-700 text-sm sm:text-base">${adminEsc(adminTranslateGeo(u.district))}</td>
                <td class="py-4 px-4 text-right">
                    <button type="button" onclick="openAdminUserDetails('${adminEsc(u.id)}', 'pending-requests')"
                            class="px-4 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 text-white text-xs sm:text-sm font-bold inline-flex items-center gap-1.5 transition cursor-pointer shadow-2xs">
                        <i data-lucide="eye" class="w-4 h-4"></i>
                        <span>${adminEsc(viewDetailsLabel)}</span>
                    </button>
                </td>
            </tr>
        `).join('');
    };

    if (authBody) {
        authBody.innerHTML = renderRows(adminPendingData.authority, 'admin_empty_pending_authority', 'No pending Authority requests.');
    }
    if (crewBody) {
        crewBody.innerHTML = renderRows(adminPendingData.crew, 'admin_empty_pending_crew', 'No pending Crew requests.');
    }
    if (typeof lucide !== 'undefined') lucide.createIcons();
}

async function loadAdminValidUsers() {
    try {
        const res = await fetch('api/admin_users.php?action=list_valid', { cache: 'no-store' });
        const data = await res.json();
        if (!data.success) return;

        adminValidData.authority = data.authority || [];
        adminValidData.crew = data.crew || [];

        [...adminValidData.authority, ...adminValidData.crew].forEach(u => {
            adminUserLookup[u.id] = u;
        });

        renderAdminValidUsers();
    } catch (err) {
        console.error('Failed to load valid users:', err);
    }
}

function renderAdminValidUsers() {
    const authBody = document.getElementById('valid-authority-tbody');
    const crewBody = document.getElementById('valid-crew-tbody');
    const authCount = document.getElementById('valid-auth-count');
    const crewCount = document.getElementById('valid-crew-count');
    const query = (document.getElementById('valid-users-search')?.value || '').trim().toLowerCase();

    const matchesQuery = (u) => {
        if (!query) return true;
        return [u.name, u.email, u.district, u.upazilla, u.amieb_number, u.team_name]
            .some(v => v && String(v).toLowerCase().includes(query));
    };

    const authList = adminValidData.authority.filter(matchesQuery);
    const crewList = adminValidData.crew.filter(matchesQuery);

    if (authCount) authCount.textContent = String(authList.length);
    if (crewCount) crewCount.textContent = String(crewList.length);

    const viewDetailsLabel = adminTr('admin_btn_view_details', 'View Details');

    const renderRows = (list, emptyKey, emptyFallback) => {
        if (!list.length) {
            return `<tr><td colspan="6" class="py-7 text-center text-slate-400 text-xs">${adminEsc(adminTr(emptyKey, emptyFallback))}</td></tr>`;
        }
        return list.map(u => `
            <tr class="hover:bg-slate-50/80 transition">
                <td class="py-4 px-4 font-semibold text-slate-900 text-sm sm:text-base">${adminEsc(u.name)}</td>
                <td class="py-4 px-4">${adminRoleBadgeHtml(u.role)}</td>
                <td class="py-4 px-4 text-slate-700 text-sm sm:text-base">${adminEsc(adminTranslateGeo(u.district))}</td>
                <td class="py-4 px-4 font-mono text-sm sm:text-base text-sky-700 font-semibold">${adminEsc(u.amieb_number || '--')}</td>
                <td class="py-4 px-4 text-slate-700 text-sm sm:text-base">${adminEsc(u.email)}</td>
                <td class="py-4 px-4 text-right">
                    <button type="button" onclick="openAdminUserDetails('${adminEsc(u.id)}', 'valid-users')"
                            class="px-4 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 text-white text-xs sm:text-sm font-bold inline-flex items-center gap-1.5 transition cursor-pointer shadow-2xs">
                        <i data-lucide="eye" class="w-4 h-4"></i>
                        <span>${adminEsc(viewDetailsLabel)}</span>
                    </button>
                </td>
            </tr>
        `).join('');
    };

    if (authBody) {
        authBody.innerHTML = renderRows(authList, 'admin_empty_valid_authority', 'No registered Authority accounts found.');
    }
    if (crewBody) {
        crewBody.innerHTML = renderRows(crewList, 'admin_empty_valid_crew', 'No registered Crew accounts found.');
    }
    if (typeof lucide !== 'undefined') lucide.createIcons();
}

function openAdminUserDetails(userId, fromView = 'pending-requests') {
    window.location.href = `admin_user_details.php?id=${encodeURIComponent(userId)}&from=${encodeURIComponent(fromView)}`;
}

function closeAdminUserDetailsModal() {
    const modal = document.getElementById('admin-user-details-modal');
    if (!modal) return;
    modal.classList.add('hidden');
    modal.classList.remove('flex');
    const pdfFrame = document.getElementById('aud-pdf-frame');
    if (pdfFrame) pdfFrame.src = '';
}

async function submitAdminDecision(decision) {
    const userId = document.getElementById('aud-user-id')?.value;
    if (!userId) return;

    const btnAccept = document.getElementById('aud-btn-accept');
    const btnDecline = document.getElementById('aud-btn-decline');
    if (btnAccept) btnAccept.disabled = true;
    if (btnDecline) btnDecline.disabled = true;

    try {
        const fd = new FormData();
        fd.append('action', 'decision');
        fd.append('user_id', userId);
        fd.append('decision', decision);

        const res = await fetch('api/admin_users.php', { method: 'POST', body: fd });
        const data = await res.json();

        if (data.success) {
            closeAdminUserDetailsModal();
            const msg = decision === 'accept'
                ? adminTr('admin_toast_accepted', 'Account request approved and activated!')
                : adminTr('admin_toast_declined', 'Account request declined.');
            if (typeof showToast === 'function') {
                showToast(msg, decision === 'accept' ? 'success' : 'info');
            }
            await Promise.all([loadAdminPendingRequests(), loadAdminValidUsers()]);
        } else {
            if (typeof showToast === 'function') {
                showToast(data.error || 'Action failed.', 'error');
            }
        }
    } catch (err) {
        console.error('Admin decision error:', err);
    } finally {
        if (btnAccept) btnAccept.disabled = false;
        if (btnDecline) btnDecline.disabled = false;
    }
}

function switchAdminPendingTab(role) {
    const isAuth = role !== 'crew';
    try { localStorage.setItem('sorok_admin_pending_tab', isAuth ? 'authority' : 'crew'); } catch (e) {}

    const authBtn = document.getElementById('pending-tab-authority');
    const crewBtn = document.getElementById('pending-tab-crew');
    const authPanel = document.getElementById('pending-authority-panel');
    const crewPanel = document.getElementById('pending-crew-panel');

    const activeAuthCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-sky-700 shadow-xs cursor-pointer flex items-center gap-2';
    const activeCrewCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-amber-700 shadow-xs cursor-pointer flex items-center gap-2';
    const inactiveCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm text-slate-600 hover:text-slate-900 cursor-pointer flex items-center gap-2';

    if (authBtn) authBtn.className = isAuth ? activeAuthCls : inactiveCls;
    if (crewBtn) crewBtn.className = isAuth ? inactiveCls : activeCrewCls;
    if (authPanel) authPanel.classList.toggle('hidden', !isAuth);
    if (crewPanel) crewPanel.classList.toggle('hidden', isAuth);
}

function switchAdminValidTab(role) {
    const isAuth = role !== 'crew';
    try { localStorage.setItem('sorok_admin_valid_tab', isAuth ? 'authority' : 'crew'); } catch (e) {}

    const authBtn = document.getElementById('valid-tab-authority');
    const crewBtn = document.getElementById('valid-tab-crew');
    const authPanel = document.getElementById('valid-authority-panel');
    const crewPanel = document.getElementById('valid-crew-panel');

    const activeAuthCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-sky-700 shadow-xs cursor-pointer flex items-center gap-2';
    const activeCrewCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm bg-white text-amber-700 shadow-xs cursor-pointer flex items-center gap-2';
    const inactiveCls = 'px-4 py-2 rounded-lg transition-all duration-150 font-bold text-xs sm:text-sm text-slate-600 hover:text-slate-900 cursor-pointer flex items-center gap-2';

    if (authBtn) authBtn.className = isAuth ? activeAuthCls : inactiveCls;
    if (crewBtn) crewBtn.className = isAuth ? inactiveCls : activeCrewCls;
    if (authPanel) authPanel.classList.toggle('hidden', !isAuth);
    if (crewPanel) crewPanel.classList.toggle('hidden', isAuth);
}

window.refreshAdminUsersLanguage = function () {
    renderAdminPendingTables();
    renderAdminValidUsers();
};

document.addEventListener('DOMContentLoaded', () => {
    if (window.CURRENT_AUTHORITY_USER && window.CURRENT_AUTHORITY_USER.role === 'admin') {
        try {
            const savedPendingTab = localStorage.getItem('sorok_admin_pending_tab');
            if (savedPendingTab === 'crew' || savedPendingTab === 'authority') {
                switchAdminPendingTab(savedPendingTab);
            }
            const savedValidTab = localStorage.getItem('sorok_admin_valid_tab');
            if (savedValidTab === 'crew' || savedValidTab === 'authority') {
                switchAdminValidTab(savedValidTab);
            }
        } catch (e) {}
        loadAdminPendingRequests();
        loadAdminValidUsers();
    }
});
