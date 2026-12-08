<?php
/**
 * Sorok Surokkha - Dedicated Repair Completion & Engineering Verification Page
 * Balanced layout with Before/After comparison and top-right close (×) button.
 */
require_once __DIR__ . '/config/database.php';
require_once __DIR__ . '/includes/auth.php';

$currentUser = Auth::requireLogin('authority');
$reportId = trim($_GET['id'] ?? '');
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Verify Repair <?= htmlspecialchars($reportId) ?> - Sorok Surokkha</title>
    <link rel="icon" type="image/png" href="assets/images/logo.png">

    <script src="assets/js/i18n.js?v=<?= time() ?>"></script>
    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Tiro+Bangla:ital@0;1&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
    <script src="https://unpkg.com/lucide@latest"></script>
    <link rel="stylesheet" href="assets/css/style.css?v=<?= time() ?>">
</head>
<body class="bg-slate-50 text-slate-800 min-h-screen flex flex-col font-sans antialiased">

    <!-- Top Navigation Bar with Cross (×) Exit Button -->
    <header class="sticky top-0 z-40 bg-white/95 backdrop-blur-md border-b border-slate-200 shadow-2xs">
        <div class="max-w-[1440px] mx-auto px-4 sm:px-6 py-2 flex items-center justify-between gap-4">
            <div class="flex items-center gap-3 min-w-0">
                <div class="w-9 h-9 rounded-xl bg-emerald-50 text-emerald-700 flex items-center justify-center border border-emerald-200 shrink-0">
                    <i data-lucide="check-circle-2" class="w-5 h-5"></i>
                </div>
                <div class="min-w-0">
                    <div class="flex items-center gap-2 flex-wrap">
                        <h1 id="vr-title" class="text-base sm:text-lg font-black text-slate-900 leading-snug">Repair Completion Proof &amp; Verification</h1>
                        <span class="text-xs font-mono font-semibold px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 border border-slate-200"><?= htmlspecialchars($reportId) ?></span>
                        <span id="vr-status-badge" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200">--</span>
                    </div>
                    <p id="vr-subtitle" class="text-[11px] text-slate-500 leading-snug">Inspect the contractor crew's uploaded field photo before issuing final certification.</p>
                </div>
            </div>

            <!-- Cross (×) Sign to Leave Page -->
            <a id="vr-close-btn" href="index.php" title="Close Verification & Return to Dashboard"
               class="w-9 h-9 rounded-xl bg-slate-100 hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 flex items-center justify-center transition shrink-0 cursor-pointer">
                <i data-lucide="x" class="w-4 h-4"></i>
            </a>
        </div>
    </header>

    <main class="max-w-[1440px] w-full mx-auto px-4 sm:px-6 py-3 flex-1 flex flex-col">
        <div id="vr-loading" class="bg-white border border-slate-200 rounded-2xl p-10 text-center text-slate-500 text-base">
            Loading repair verification details...
        </div>

        <div id="vr-content" class="hidden flex-1 flex flex-col justify-between gap-3">
            <!-- Side-by-Side Before & After Photos -->
            <div class="grid grid-cols-1 md:grid-cols-2 gap-3.5">
                <div class="bg-white rounded-2xl border border-slate-200 p-3 shadow-2xs space-y-1.5">
                    <div class="flex items-center justify-between text-xs sm:text-sm font-bold text-rose-700">
                        <span class="flex items-center gap-1.5"><i data-lucide="alert-triangle" class="w-4 h-4"></i> <span id="vr-lbl-before-title">1. Initial Damaged Pothole</span></span>
                        <span id="vr-before-date" class="text-xs text-slate-400 font-normal">--</span>
                    </div>
                    <div class="relative h-52 sm:h-56 lg:h-[31vh] min-h-[190px] max-h-[290px] rounded-xl overflow-hidden bg-slate-950 border border-slate-200">
                        <img id="vr-img-before" src="" alt="Before Repair" class="w-full h-full object-contain">
                        <span id="vr-lbl-before-tag" class="absolute bottom-2.5 left-2.5 bg-slate-950/85 text-white text-xs px-2.5 py-0.5 rounded-md font-mono">Before Repair</span>
                    </div>
                </div>

                <div class="bg-white rounded-2xl border border-slate-200 p-3 shadow-2xs space-y-1.5">
                    <div class="flex items-center justify-between text-xs sm:text-sm font-bold text-emerald-700">
                        <span class="flex items-center gap-1.5"><i data-lucide="check-check" class="w-4 h-4"></i> <span id="vr-lbl-after-title">2. Uploaded Repaired Photo</span></span>
                        <span id="vr-after-date" class="text-xs text-emerald-600 font-semibold">--</span>
                    </div>
                    <div class="relative h-52 sm:h-56 lg:h-[31vh] min-h-[190px] max-h-[290px] rounded-xl overflow-hidden bg-slate-950 border-2 border-emerald-500">
                        <img id="vr-img-after" src="" alt="Repaired Proof" class="w-full h-full object-contain">
                        <span id="vr-lbl-after-tag" class="absolute bottom-2.5 left-2.5 bg-emerald-700 text-white text-xs px-2.5 py-0.5 rounded-md font-bold">Repaired Proof</span>
                    </div>
                </div>
            </div>

            <!-- Balanced 2-Column Details + Engineering Sign-Off -->
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-3.5 items-stretch flex-1">
                <!-- Left: Defect & Crew Metadata -->
                <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-4 shadow-2xs flex flex-col justify-between space-y-3">
                    <div class="flex items-center justify-between border-b border-slate-100 pb-2">
                        <h2 id="vr-summary-heading" class="text-sm sm:text-base font-bold text-slate-900">Defect &amp; Repair Summary</h2>
                        <a id="vr-gmaps-link" href="index.php?view=map" class="text-xs sm:text-sm font-bold text-sky-600 hover:text-sky-700 inline-flex items-center gap-1">
                            <i data-lucide="map" class="w-4 h-4"></i>
                            <span id="vr-btn-map">View on GIS Map</span>
                        </a>
                    </div>

                    <div class="grid grid-cols-2 sm:grid-cols-3 gap-x-4 gap-y-2.5 text-sm flex-1 content-center">
                        <div>
                            <span id="vr-lbl-id-road" class="text-[11px] font-bold uppercase text-slate-400 block">Defect ID &amp; Road</span>
                            <strong id="vr-id-road" class="text-slate-900 text-xs sm:text-sm block mt-0.5 leading-snug">--</strong>
                            <span id="vr-coords" class="text-xs font-mono text-sky-700 block mt-0.5">--</span>
                        </div>
                        <div>
                            <span id="vr-lbl-crew" class="text-[11px] font-bold uppercase text-slate-400 block">Repaired By Crew</span>
                            <strong id="vr-crew" class="text-amber-800 text-xs sm:text-sm block mt-0.5 leading-snug">--</strong>
                            <span id="vr-repair-date" class="text-xs text-slate-500 block mt-0.5">--</span>
                        </div>
                        <div>
                            <span id="vr-lbl-loc-sev" class="text-[11px] font-bold uppercase text-slate-400 block">Location &amp; Severity</span>
                            <strong id="vr-location" class="text-slate-900 text-xs sm:text-sm block mt-0.5 leading-snug">--</strong>
                            <span id="vr-severity" class="inline-block mt-0.5 text-[11px] font-extrabold px-2 py-0.5 rounded bg-rose-50 text-rose-700">HIGH</span>
                        </div>
                        <div>
                            <span id="vr-lbl-cost" class="text-[11px] font-bold uppercase text-slate-400 block">Repair Cost (BDT)</span>
                            <strong id="vr-cost" class="text-emerald-700 text-sm sm:text-base font-black block mt-0.5">৳ 0</strong>
                        </div>
                        <div>
                            <span id="vr-lbl-materials" class="text-[11px] font-bold uppercase text-slate-400 block">Materials Used</span>
                            <span id="vr-materials" class="text-slate-700 text-xs sm:text-sm font-medium block mt-0.5 leading-snug">--</span>
                        </div>
                        <div>
                            <span id="vr-lbl-crew-notes" class="text-[11px] font-bold uppercase text-slate-400 block">Crew Notes</span>
                            <span id="vr-crew-notes" class="text-slate-600 text-xs sm:text-sm block mt-0.5 leading-snug">--</span>
                        </div>
                    </div>
                </div>

                <!-- Right: Engineering Sign-Off / Rework -->
                <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-4 shadow-2xs flex flex-col justify-between space-y-3">
                    <div class="space-y-2 flex-1 flex flex-col">
                        <div class="border-b border-slate-100 pb-2">
                            <h2 id="vr-signoff-heading" class="text-sm sm:text-base font-bold text-slate-900">Engineering Sign-off &amp; Certification</h2>
                            <p id="vr-signoff-sub" class="text-xs text-slate-500 mt-0.5">Certify the completed repair or reject and request rework from the crew.</p>
                        </div>

                        <div class="flex-1 flex flex-col">
                            <label id="vr-lbl-remarks" class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1">
                                Engineering Sign-off / Rework Remarks
                            </label>
                            <textarea id="vr-notes" rows="2"
                                      placeholder="Enter certification notes or rework feedback explaining any defect..."
                                      class="w-full flex-1 min-h-[68px] bg-slate-50 border border-slate-200 rounded-xl p-2.5 text-xs sm:text-sm text-slate-800 focus:outline-none focus:bg-white focus:border-emerald-500"></textarea>
                        </div>
                    </div>

                    <div class="flex flex-wrap sm:flex-nowrap items-center justify-end gap-2 pt-2.5 border-t border-slate-100">
                        <a id="vr-btn-cancel" href="index.php" class="px-3.5 py-2 rounded-xl text-xs sm:text-sm font-bold text-slate-600 hover:bg-slate-100 border border-slate-200 transition whitespace-nowrap">
                            Cancel
                        </a>
                        <button type="button" onclick="submitVerificationAction('request_rework')"
                                class="px-3.5 py-2 rounded-xl text-xs sm:text-sm font-bold bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition flex items-center gap-1.5 cursor-pointer whitespace-nowrap">
                            <i data-lucide="rotate-ccw" class="w-4 h-4 shrink-0"></i>
                            <span id="vr-btn-rework-text">Reject &amp; Request Rework</span>
                        </button>
                        <button type="button" id="vr-btn-certify" onclick="submitVerificationAction('certify_repair')"
                                class="px-4 py-2 rounded-xl text-xs sm:text-sm font-bold bg-emerald-600 hover:bg-emerald-700 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer whitespace-nowrap">
                            <i data-lucide="shield-check" class="w-4 h-4 shrink-0"></i>
                            <span id="vr-btn-certify-text">Certify &amp; Close Resolution</span>
                        </button>
                    </div>
                </div>
            </div>
        </div>
    </main>

    <div id="vr-toast" class="fixed bottom-5 left-1/2 -translate-x-1/2 z-[1200] hidden bg-slate-900 text-white text-xs font-semibold px-4 py-2.5 rounded-xl shadow-lg text-center"></div>

    <script>
        const TARGET_REPORT_ID = <?= json_encode($reportId) ?>;
        const CURRENT_AUTHORITY_USER = {
            id: <?= json_encode($currentUser['id'] ?? 'auth_admin') ?>,
            name: <?= json_encode($currentUser['name'] ?? 'Road Authority Engineer') ?>
        };
        let currentVerifyReport = null;

        function showVrToast(msg) {
            const t = document.getElementById('vr-toast');
            if (!t) return;
            t.textContent = msg;
            t.classList.remove('hidden');
            setTimeout(() => t.classList.add('hidden'), 3000);
        }

        function applyVerifyLanguage(lang) {
            const isBn = lang === 'bn';
            const setTxt = (id, bn, en) => {
                const el = document.getElementById(id);
                if (el) el.textContent = isBn ? bn : en;
            };

            const closeBtn = document.getElementById('vr-close-btn');
            if (closeBtn) closeBtn.title = isBn ? 'যাচাইকরণ বন্ধ করে ড্যাশবোর্ডে ফিরুন' : 'Close Verification & Return to Dashboard';

            const loadingEl = document.getElementById('vr-loading');
            if (loadingEl && !loadingEl.classList.contains('hidden')) {
                loadingEl.textContent = isBn ? 'মেরামত যাচাইকরণের বিবরণ লোড হচ্ছে...' : 'Loading repair verification details...';
            }

            setTxt('vr-title', 'মেরামত সমাপ্তির প্রমাণ ও যাচাইকরণ', 'Repair Completion Proof & Verification');
            setTxt('vr-subtitle', 'চূড়ান্ত সনদ প্রদানের আগে ঠিকাদার দলের আপলোডকৃত মাঠ পর্যায়ের ছবি যাচাই করুন।', "Inspect the contractor crew's uploaded field photo before issuing final certification.");
            setTxt('vr-lbl-before-title', '১. প্রাথমিক ক্ষতিগ্রস্ত গর্ত', '1. Initial Damaged Pothole');
            setTxt('vr-lbl-before-tag', 'মেরামতের আগে', 'Before Repair');
            setTxt('vr-lbl-after-title', '২. আপলোডকৃত মেরামতের ছবি', '2. Uploaded Repaired Photo');
            setTxt('vr-lbl-after-tag', 'মেরামতের প্রমাণ', 'Repaired Proof');
            setTxt('vr-summary-heading', 'ত্রুটি ও মেরামতের সারসংক্ষেপ', 'Defect & Repair Summary');
            setTxt('vr-btn-map', 'জিআইএস ম্যাপে দেখুন', 'View on GIS Map');
            setTxt('vr-lbl-id-road', 'ত্রুটির আইডি ও সড়ক', 'Defect ID & Road');
            setTxt('vr-lbl-crew', 'মেরামতকারী দল', 'Repaired By Crew');
            setTxt('vr-lbl-loc-sev', 'অবস্থান ও তীব্রতা', 'Location & Severity');
            setTxt('vr-lbl-cost', 'মেরামত খরচ (টাকা)', 'Repair Cost (BDT)');
            setTxt('vr-lbl-materials', 'ব্যবহৃত উপকরণ', 'Materials Used');
            setTxt('vr-lbl-crew-notes', 'দলের নোট', 'Crew Notes');
            setTxt('vr-signoff-heading', 'প্রকৌশলগত স্বাক্ষর ও সনদায়ন', 'Engineering Sign-off & Certification');
            setTxt('vr-signoff-sub', 'সম্পন্ন মেরামতটি প্রত্যয়ন করুন অথবা বাতিল করে দলকে পুনরায় কাজের নির্দেশ দিন।', 'Certify the completed repair or reject and request rework from the crew.');
            setTxt('vr-lbl-remarks', 'প্রকৌশলগত স্বাক্ষর / পুনরায় কাজের মন্তব্য', 'Engineering Sign-off / Rework Remarks');

            const notesEl = document.getElementById('vr-notes');
            if (notesEl) notesEl.placeholder = isBn ? 'সনদায়নের নোট অথবা কোনো ত্রুটি থাকলে পুনরায় মেরামতের কারণ লিখুন...' : 'Enter certification notes or rework feedback explaining any defect...';

            setTxt('vr-btn-cancel', 'বাতিল', 'Cancel');
            setTxt('vr-btn-rework-text', 'বাতিল ও পুনরায় কাজের অনুরোধ', 'Reject & Request Rework');
            setTxt('vr-btn-certify-text', 'প্রত্যয়ন ও নিষ্পত্তি করুন', 'Certify & Close Resolution');

            if (currentVerifyReport) {
                renderVerifyDynamicFields(currentVerifyReport);
            }
        }

        function renderVerifyDynamicFields(report) {
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            const fmt = (typeof formatNumber === 'function') ? formatNumber : (v => String(v));
            const fmtDate = (d) => (d && typeof formatAppDate === 'function') ? formatAppDate(d) : (d || '--');

            const stRaw = (report.status || '').toLowerCase();
            let stText = (report.status || '').toUpperCase();
            if (isBn) {
                if (stRaw === 'verified_repaired') stText = 'প্রত্যয়িত মেরামত';
                else if (stRaw === 'repair_submitted') stText = 'মেরামত জমা হয়েছে';
                else if (stRaw === 'rework_required') stText = 'পুনরায় মেরামত প্রয়োজন';
                else if (typeof translateStatus === 'function') stText = translateStatus(stRaw);
            }
            document.getElementById('vr-status-badge').textContent = stText;

            document.getElementById('vr-before-date').textContent = fmtDate(report.reported_at);
            const afterRaw = report.repair_completed_at || report.updated_at;
            document.getElementById('vr-after-date').textContent = afterRaw ? fmtDate(afterRaw) : (isBn ? 'মেরামত সম্পন্ন' : 'Repaired');

            const roadText = report.road_name || (isBn ? 'মহাসড়ক রুট' : 'Highway Route');
            document.getElementById('vr-id-road').textContent = `${report.id} - ${roadText}`;
            document.getElementById('vr-coords').textContent = `${fmt(Number(report.latitude).toFixed(5))}, ${fmt(Number(report.longitude).toFixed(5))}`;
            document.getElementById('vr-crew').textContent = report.assigned_crew || (isBn ? 'বরাদ্দহীন দল' : 'Unassigned Crew');
            document.getElementById('vr-repair-date').textContent = fmtDate(afterRaw);

            const upz = (typeof translateGeoName === 'function') ? translateGeoName(report.upazilla || '') : (report.upazilla || '');
            const dist = (typeof translateGeoName === 'function') ? translateGeoName(report.district || '') : (report.district || '');
            document.getElementById('vr-location').textContent = [upz, dist].filter(Boolean).join(', ') || '--';

            const sevRaw = (report.severity || 'HIGH').toUpperCase();
            document.getElementById('vr-severity').textContent = (typeof translateSeverity === 'function') ? translateSeverity(sevRaw) : sevRaw;

            const costStr = Number(report.repair_cost_bdt || 0).toLocaleString();
            document.getElementById('vr-cost').textContent = `৳ ${fmt(costStr)}`;
            document.getElementById('vr-materials').textContent = report.materials_used || '--';
            document.getElementById('vr-crew-notes').textContent = report.repair_notes || '--';
        }

        async function loadVerifyReport() {
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            try {
                const resp = await fetch('api/get_hazards.php');
                const json = await resp.json();
                const report = (json.data || []).find(r => r.id === TARGET_REPORT_ID);
                if (!report) {
                    document.getElementById('vr-loading').textContent = isBn ? 'মেরামতের রেকর্ড পাওয়া যায়নি।' : 'Repair record not found.';
                    return;
                }

                currentVerifyReport = report;
                document.getElementById('vr-loading').classList.add('hidden');
                document.getElementById('vr-content').classList.remove('hidden');

                document.getElementById('vr-img-before').src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                document.getElementById('vr-img-after').src = report.repair_image_url || report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                document.getElementById('vr-gmaps-link').href = `index.php?view=map&focus=${encodeURIComponent(report.id)}`;
                document.getElementById('vr-notes').value = report.verified_notes || report.rework_remarks || '';

                renderVerifyDynamicFields(report);
                lucide.createIcons();
            } catch (e) {
                console.error(e);
                document.getElementById('vr-loading').textContent = isBn ? 'মেরামত যাচাইকরণের বিবরণ লোড করতে ত্রুটি হয়েছে।' : 'Error loading repair verification details.';
            }
        }

        function goBackToPreviousPage() {
            const ref = document.referrer;
            if (ref && ref.startsWith(window.location.origin) && ref !== window.location.href) {
                window.location.href = ref;
            } else if (window.history.length > 1) {
                window.history.back();
            } else {
                window.location.href = 'index.php';
            }
        }

        async function submitVerificationAction(action) {
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            const notes = document.getElementById('vr-notes')?.value?.trim() || '';
            const fd = new FormData();
            fd.append('action', action);
            fd.append('report_id', TARGET_REPORT_ID);
            fd.append('verified_by_id', CURRENT_AUTHORITY_USER.id);
            fd.append('verified_by_name', CURRENT_AUTHORITY_USER.name);
            if (action === 'certify_repair') {
                fd.append('verified_notes', notes);
            } else {
                fd.append('rework_remarks', notes || 'Rework requested by authority engineer');
            }

            const resp = await fetch('api/update_status.php', { method: 'POST', body: fd });
            const res = await resp.json();
            if (res.success) {
                showVrToast(action === 'certify_repair'
                    ? (isBn ? '✅ মেরামত প্রত্যয়িত ও নিষ্পত্তি হয়েছে' : '✅ Repair certified & closed')
                    : (isBn ? '⚠️ পুনরায় মেরামতের অনুরোধ ও দলকে জানানো হয়েছে' : '⚠️ Rework requested & crew notified'));
                setTimeout(goBackToPreviousPage, 900);
            } else {
                alert(res.error || (isBn ? 'পদক্ষেপ ব্যর্থ হয়েছে' : 'Action failed'));
            }
        }

        window.onLanguageChanged = function(lang) {
            applyVerifyLanguage(lang);
        };

        document.addEventListener('DOMContentLoaded', () => {
            lucide.createIcons();
            applyVerifyLanguage(typeof currentAppLang !== 'undefined' ? currentAppLang : 'en');
            loadVerifyReport();
        });
    </script>
</body>
</html>
