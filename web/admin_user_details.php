<?php
/**
 * Central Admin: Dedicated Application & User Details Page
 * Displays full sign-up details, embedded Licence PDF viewer, and Accept / Decline actions.
 */
require_once __DIR__ . '/config/database.php';
require_once __DIR__ . '/includes/auth.php';
require_once __DIR__ . '/includes/geo_helper.php';

$currentUser = Auth::requireLogin('authority');
if (!Auth::isAdmin()) {
    header('Location: index.php');
    exit;
}

$targetId = trim($_GET['id'] ?? '');
$fromView = trim($_GET['from'] ?? 'pending-requests');
if (!in_array($fromView, ['pending-requests', 'valid-users'], true)) {
    $fromView = 'pending-requests';
}

if (empty($targetId)) {
    header('Location: index.php');
    exit;
}

$db = Database::getConnection();
$stmt = $db->prepare("
    SELECT id, request_id, name, email, role, division, district, upazilla, phone, team_name,
           avatar_url, amieb_number, license_pdf_url, status, created_at, reviewed_at, reviewed_by
    FROM users
    WHERE id = :id
    LIMIT 1
");
$stmt->execute([':id' => $targetId]);
$targetUser = $stmt->fetch();

if (!$targetUser) {
    header('Location: index.php');
    exit;
}

require_once __DIR__ . '/includes/header.php';

$isPending = strtolower(trim($targetUser['status'] ?? '')) === 'pending';
$isDeclined = in_array(strtolower(trim($targetUser['status'] ?? '')), ['declined', 'rejected'], true);
$targetRole = $targetUser['role'] ?? 'crew';
?>

<script>
    window.CURRENT_AUTHORITY_USER = {
        id: <?= json_encode($currentUser['id'] ?? 'USR-ADMIN-001') ?>,
        name: <?= json_encode($currentUser['name'] ?? 'Central Admin') ?>,
        role: <?= json_encode($currentUser['role'] ?? 'admin') ?>
    };
</script>

<main class="flex-1 max-w-5xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-6 space-y-6">

    <!-- Top Navigation & Breadcrumb -->
    <div class="flex items-center justify-between gap-3 flex-wrap">
        <button type="button" onclick="goBackToAdminList()"
                class="px-4 py-2 rounded-xl bg-white hover:bg-slate-100 text-slate-700 border border-slate-200 text-xs sm:text-sm font-bold inline-flex items-center gap-2 shadow-2xs transition cursor-pointer">
            <i data-lucide="arrow-left" class="w-4 h-4"></i>
            <span data-i18n="<?= $fromView === 'valid-users' ? 'sidebar_valid_users' : 'sidebar_pending_requests' ?>">
                <?= $fromView === 'valid-users' ? 'Valid Users' : 'Pending Requests' ?>
            </span>
        </button>

        <div class="flex items-center gap-2">
            <?php if (!empty($targetUser['request_id'])): ?>
                <span class="px-3 py-1 rounded-lg text-xs font-mono font-bold bg-slate-100 text-slate-700 border border-slate-200">
                    #<?= htmlspecialchars($targetUser['request_id']) ?>
                </span>
            <?php endif; ?>
            <?php if ($isPending): ?>
                <span class="px-3 py-1 rounded-lg text-xs font-bold uppercase bg-amber-50 text-amber-700 border border-amber-200" data-i18n="admin_status_pending">PENDING</span>
            <?php elseif ($isDeclined): ?>
                <span class="px-3 py-1 rounded-lg text-xs font-bold uppercase bg-rose-50 text-rose-700 border border-rose-200">DECLINED</span>
            <?php else: ?>
                <span class="px-3 py-1 rounded-lg text-xs font-bold uppercase bg-emerald-50 text-emerald-700 border border-emerald-200" data-i18n="admin_status_active">ACTIVE</span>
            <?php endif; ?>
        </div>
    </div>

    <!-- Main Details Card -->
    <section class="bg-white border border-slate-200/90 rounded-2xl p-5 sm:p-7 shadow-xs space-y-6">
        <!-- Card Header -->
        <div class="flex items-center gap-3.5 border-b border-slate-100 pb-4">
            <div class="w-12 h-12 rounded-2xl <?= $targetRole === 'authority' ? 'bg-sky-50 text-sky-600 border-sky-200' : 'bg-amber-50 text-amber-600 border-amber-200' ?> border flex items-center justify-center shrink-0">
                <i data-lucide="<?= $targetRole === 'authority' ? 'shield-check' : 'hard-hat' ?>" class="w-6 h-6"></i>
            </div>
            <div>
                <h2 class="text-2xl sm:text-3xl font-extrabold text-slate-900" data-i18n="admin_modal_title">Application &amp; Account Details</h2>
                <p class="text-sm sm:text-base text-slate-500 mt-0.5" data-i18n="admin_modal_subtitle">Review submitted credentials, jurisdiction, AMIEB number, and Licence PDF</p>
            </div>
        </div>

        <!-- Application Details Grid -->
        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-5 bg-slate-50 rounded-2xl p-5 sm:p-6 border border-slate-200/90 text-base">
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="admin_th_name">Name</span>
                <strong class="text-base sm:text-lg text-slate-900 block mt-1"><?= htmlspecialchars($targetUser['name'] ?? '--') ?></strong>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="admin_th_role">Role</span>
                <span class="inline-flex items-center mt-1.5 px-3 py-1 rounded-full text-xs sm:text-sm font-bold border <?= $targetRole === 'authority' ? 'bg-sky-50 text-sky-700 border-sky-200' : 'bg-amber-50 text-amber-700 border-amber-200' ?>"
                      data-i18n="<?= $targetRole === 'authority' ? 'role_badge_authority' : 'role_badge_crew' ?>">
                    <?= strtoupper(htmlspecialchars($targetRole)) ?>
                </span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="admin_th_amieb">AMIEB No.</span>
                <strong class="text-base sm:text-lg font-mono text-sky-700 block mt-1"><?= htmlspecialchars($targetUser['amieb_number'] ?: '--') ?></strong>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_email">Email Address</span>
                <span class="text-slate-900 font-semibold block mt-1 break-all"><?= htmlspecialchars($targetUser['email'] ?? '--') ?></span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_phone">Phone Number</span>
                <span class="text-slate-900 font-semibold block mt-1"><?= htmlspecialchars($targetUser['phone'] ?: '--') ?></span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_team">Team Name</span>
                <span class="text-slate-900 font-semibold block mt-1"><?= htmlspecialchars($targetUser['team_name'] ?: '--') ?></span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_division">Division</span>
                <span class="text-slate-900 font-semibold block mt-1" data-geo-val="<?= htmlspecialchars($targetUser['division'] ?? '') ?>"><?= htmlspecialchars($targetUser['division'] ?: '--') ?></span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_district">District</span>
                <span class="text-slate-900 font-semibold block mt-1" data-geo-val="<?= htmlspecialchars($targetUser['district'] ?? '') ?>"><?= htmlspecialchars($targetUser['district'] ?: '--') ?></span>
            </div>
            <div>
                <span class="text-xs sm:text-sm font-bold uppercase tracking-wider text-slate-500 block" data-i18n="profile_upazilla">Upazilla</span>
                <span class="text-slate-900 font-semibold block mt-1" data-geo-val="<?= htmlspecialchars($targetUser['upazilla'] ?? '') ?>"><?= htmlspecialchars($targetUser['upazilla'] ?: '--') ?></span>
            </div>
            <div class="sm:col-span-2 lg:col-span-3 pt-3.5 border-t border-slate-200 flex items-center justify-between flex-wrap gap-2 text-xs sm:text-sm text-slate-500">
                <span>
                    <span data-i18n="admin_lbl_applied_at">Submitted:</span>
                    <strong class="text-slate-700"><?= htmlspecialchars($targetUser['created_at'] ?? '--') ?></strong>
                </span>
                <span class="font-mono">
                    ID: <strong class="text-slate-700"><?= htmlspecialchars($targetUser['id'] ?? '--') ?></strong>
                </span>
            </div>
        </div>

        <!-- Licence PDF Document Section -->
        <div class="space-y-3">
            <div class="flex items-center justify-between flex-wrap gap-2">
                <h3 class="text-sm sm:text-base font-bold uppercase tracking-wider text-slate-700 flex items-center gap-2">
                    <i data-lucide="file-text" class="w-4 h-4 text-rose-600"></i>
                    <span data-i18n="admin_lbl_license_pdf">Uploaded Licence PDF</span>
                </h3>
                <?php if (!empty($targetUser['license_pdf_url'])): ?>
                    <a href="<?= htmlspecialchars($targetUser['license_pdf_url']) ?>" target="_blank" rel="noopener"
                       class="px-3.5 py-1.5 rounded-xl bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 text-xs font-bold inline-flex items-center gap-1.5 transition">
                        <i data-lucide="external-link" class="w-3.5 h-3.5"></i>
                        <span data-i18n="admin_btn_open_pdf">Open PDF in New Tab</span>
                    </a>
                <?php endif; ?>
            </div>

            <div class="rounded-2xl border border-slate-200 bg-slate-100 overflow-hidden">
                <?php if (!empty($targetUser['license_pdf_url'])): ?>
                    <iframe src="<?= htmlspecialchars($targetUser['license_pdf_url']) ?>" class="w-full h-[540px] bg-white" title="Licence PDF Preview"></iframe>
                <?php else: ?>
                    <div class="py-12 text-center text-sm text-slate-400" data-i18n="admin_no_pdf">No Licence PDF uploaded for this account.</div>
                <?php endif; ?>
            </div>
        </div>

        <!-- Bottom Action Bar -->
        <div class="flex items-center justify-between pt-4 border-t border-slate-100 flex-wrap gap-3">
            <button type="button" onclick="goBackToAdminList()"
                    class="px-4 py-2.5 rounded-xl text-xs sm:text-sm font-bold bg-slate-100 hover:bg-slate-200 text-slate-700 transition cursor-pointer inline-flex items-center gap-1.5">
                <i data-lucide="arrow-left" class="w-4 h-4"></i>
                <span data-i18n="modal_btn_cancel">Back</span>
            </button>

            <?php if ($isPending): ?>
            <div class="flex items-center gap-3">
                <button type="button" id="aud-btn-decline" onclick="submitPageDecision('decline')"
                        class="px-6 py-2.5 rounded-xl text-xs sm:text-sm font-bold bg-rose-600 hover:bg-rose-700 text-white shadow-sm transition flex items-center gap-2 cursor-pointer">
                    <i data-lucide="x-circle" class="w-4 h-4"></i>
                    <span data-i18n="admin_btn_decline">Decline</span>
                </button>
                <button type="button" id="aud-btn-accept" onclick="submitPageDecision('accept')"
                        class="px-6 py-2.5 rounded-xl text-xs sm:text-sm font-bold bg-emerald-600 hover:bg-emerald-700 text-white shadow-sm transition flex items-center gap-2 cursor-pointer">
                    <i data-lucide="check-circle-2" class="w-4 h-4"></i>
                    <span data-i18n="admin_btn_accept">Accept</span>
                </button>
            </div>
            <?php endif; ?>
        </div>
    </section>

</main>

<script>
    const TARGET_USER_ID = <?= json_encode($targetUser['id']) ?>;
    const RETURN_ADMIN_VIEW = <?= json_encode($fromView) ?>;

    function goBackToAdminList() {
        try {
            localStorage.setItem('sorok_auth_active_view', JSON.stringify({ view: RETURN_ADMIN_VIEW, subParam: null }));
        } catch (e) {}
        window.location.href = 'index.php';
    }

    function translatePageGeoFields() {
        document.querySelectorAll('[data-geo-val]').forEach(el => {
            const raw = el.getAttribute('data-geo-val');
            if (!raw) return;
            if (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn' && typeof translateGeoName === 'function') {
                el.textContent = translateGeoName(raw);
            } else {
                el.textContent = raw;
            }
        });
    }

    async function submitPageDecision(decision) {
        const btnAccept = document.getElementById('aud-btn-accept');
        const btnDecline = document.getElementById('aud-btn-decline');
        if (btnAccept) btnAccept.disabled = true;
        if (btnDecline) btnDecline.disabled = true;

        try {
            const fd = new FormData();
            fd.append('action', 'decision');
            fd.append('user_id', TARGET_USER_ID);
            fd.append('decision', decision);

            const res = await fetch('api/admin_users.php', { method: 'POST', body: fd });
            const data = await res.json();

            if (data.success) {
                goBackToAdminList();
            } else {
                alert(data.error || 'Action failed.');
                if (btnAccept) btnAccept.disabled = false;
                if (btnDecline) btnDecline.disabled = false;
            }
        } catch (err) {
            alert('Network error while processing decision.');
            if (btnAccept) btnAccept.disabled = false;
            if (btnDecline) btnDecline.disabled = false;
        }
    }

    // Override sidebar switchAuthorityView on this subpage so clicking sidebar items returns to index.php in that view
    function switchAuthorityView(view, subParam) {
        try {
            localStorage.setItem('sorok_auth_active_view', JSON.stringify({ view, subParam: subParam || null }));
        } catch (e) {}
        window.location.href = 'index.php';
    }

    function handleAuthorityLogout() {
        fetch('api/auth.php?action=logout').finally(() => {
            window.location.href = 'login.php?view=signin';
        });
    }

    window.onLanguageChanged = function () {
        translatePageGeoFields();
    };

    document.addEventListener('DOMContentLoaded', () => {
        if (typeof applyTranslationsToDOM === 'function') applyTranslationsToDOM();
        translatePageGeoFields();
        if (typeof lucide !== 'undefined') lucide.createIcons();
    });
</script>

<?php require_once __DIR__ . '/includes/footer.php'; ?>
