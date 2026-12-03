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

    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Tiro+Bangla:ital@0;1&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
    <script src="https://unpkg.com/lucide@latest"></script>
    <link rel="stylesheet" href="assets/css/style.css?v=<?= time() ?>">
    <script src="assets/js/i18n.js?v=<?= time() ?>"></script>
</head>
<body class="bg-slate-50 text-slate-800 min-h-screen flex flex-col font-sans antialiased">

    <!-- Top Navigation Bar with Cross (×) Exit Button -->
    <header class="sticky top-0 z-40 bg-white/95 backdrop-blur-md border-b border-slate-200 shadow-2xs">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 min-h-[76px] py-3 flex items-center justify-between gap-4">
            <div class="flex items-center gap-3.5 min-w-0">
                <div class="w-10 h-10 rounded-xl bg-emerald-50 text-emerald-700 flex items-center justify-center border border-emerald-200 shrink-0">
                    <i data-lucide="check-circle-2" class="w-6 h-6"></i>
                </div>
                <div class="min-w-0">
                    <div class="flex items-center gap-2.5 flex-wrap">
                        <h1 id="vr-title" class="text-lg sm:text-xl font-black text-slate-900 truncate">Repair Completion Proof &amp; Verification</h1>
                        <span class="text-xs font-mono font-semibold px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 border border-slate-200"><?= htmlspecialchars($reportId) ?></span>
                        <span id="vr-status-badge" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200">--</span>
                    </div>
                    <p class="text-xs text-slate-500 truncate mt-0.5">Inspect the contractor crew's uploaded field photo before issuing final certification.</p>
                </div>
            </div>

            <!-- Cross (×) Sign to Leave Page -->
            <a href="index.php" title="Close Verification & Return to Dashboard"
               class="w-10 h-10 rounded-xl bg-slate-100 hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 flex items-center justify-center transition shrink-0 cursor-pointer">
                <i data-lucide="x" class="w-5 h-5"></i>
            </a>
        </div>
    </header>

    <main class="max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1 space-y-6">
        <div id="vr-loading" class="bg-white border border-slate-200 rounded-2xl p-12 text-center text-slate-500 text-sm">
            Loading repair verification details...
        </div>

        <div id="vr-content" class="hidden space-y-6">
            <!-- Side-by-Side Before & After Photos -->
            <div class="grid grid-cols-1 md:grid-cols-2 gap-6">
                <div class="bg-white rounded-2xl border border-slate-200 p-4 shadow-2xs space-y-2.5">
                    <div class="flex items-center justify-between text-xs font-bold text-rose-700">
                        <span class="flex items-center gap-1.5"><i data-lucide="alert-triangle" class="w-4 h-4"></i> 1. Initial Damaged Pothole</span>
                        <span id="vr-before-date" class="text-[11px] text-slate-400 font-normal">--</span>
                    </div>
                    <div class="relative h-72 sm:h-80 rounded-xl overflow-hidden bg-slate-950 border border-slate-200">
                        <img id="vr-img-before" src="" alt="Before Repair" class="w-full h-full object-contain">
                        <span class="absolute bottom-2.5 left-2.5 bg-slate-950/85 text-white text-[11px] px-2.5 py-0.5 rounded-md font-mono">Before Repair</span>
                    </div>
                </div>

                <div class="bg-white rounded-2xl border border-slate-200 p-4 shadow-2xs space-y-2.5">
                    <div class="flex items-center justify-between text-xs font-bold text-emerald-700">
                        <span class="flex items-center gap-1.5"><i data-lucide="check-check" class="w-4 h-4"></i> 2. Uploaded Repaired Photo</span>
                        <span id="vr-after-date" class="text-[11px] text-emerald-600 font-semibold">--</span>
                    </div>
                    <div class="relative h-72 sm:h-80 rounded-xl overflow-hidden bg-slate-950 border-2 border-emerald-500">
                        <img id="vr-img-after" src="" alt="Repaired Proof" class="w-full h-full object-contain">
                        <span class="absolute bottom-2.5 left-2.5 bg-emerald-700 text-white text-[11px] px-2.5 py-0.5 rounded-md font-bold">Repaired Proof</span>
                    </div>
                </div>
            </div>

            <!-- Balanced 2-Column Details + Engineering Sign-Off -->
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">
                <!-- Left: Defect & Crew Metadata -->
                <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs flex flex-col justify-between space-y-4">
                    <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                        <h2 class="text-sm font-bold text-slate-900">Defect &amp; Repair Summary</h2>
                        <a id="vr-gmaps-link" href="index.php?view=map" class="text-xs font-bold text-sky-600 hover:text-sky-700 inline-flex items-center gap-1">
                            <i data-lucide="map" class="w-3.5 h-3.5"></i>
                            <span>View on GIS Map</span>
                        </a>
                    </div>

                    <div class="grid grid-cols-1 sm:grid-cols-2 gap-4 text-xs">
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Defect ID &amp; Road</span>
                            <strong id="vr-id-road" class="text-slate-900 block mt-0.5">--</strong>
                            <span id="vr-coords" class="text-[11px] font-mono text-sky-700 block mt-0.5">--</span>
                        </div>
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Repaired By Crew</span>
                            <strong id="vr-crew" class="text-amber-800 block mt-0.5">--</strong>
                            <span id="vr-repair-date" class="text-[11px] text-slate-500 block mt-0.5">--</span>
                        </div>
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Location &amp; Severity</span>
                            <strong id="vr-location" class="text-slate-900 block mt-0.5">--</strong>
                            <span id="vr-severity" class="inline-block mt-1 text-[10px] font-extrabold px-2 py-0.5 rounded bg-rose-50 text-rose-700">HIGH</span>
                        </div>
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Repair Cost (BDT)</span>
                            <strong id="vr-cost" class="text-emerald-700 text-sm font-black block mt-0.5">৳ 0</strong>
                        </div>
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Materials Used</span>
                            <span id="vr-materials" class="text-slate-700 font-medium block mt-0.5">--</span>
                        </div>
                        <div>
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Crew Notes</span>
                            <span id="vr-crew-notes" class="text-slate-600 block mt-0.5">--</span>
                        </div>
                    </div>
                </div>

                <!-- Right: Engineering Sign-Off / Rework -->
                <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs flex flex-col justify-between space-y-4">
                    <div class="space-y-3">
                        <div class="border-b border-slate-100 pb-3">
                            <h2 class="text-sm font-bold text-slate-900">Engineering Sign-off &amp; Certification</h2>
                            <p class="text-xs text-slate-500 mt-0.5">Certify the completed repair or reject and request rework from the crew.</p>
                        </div>

                        <div>
                            <label class="block text-xs font-bold uppercase tracking-wider text-slate-700 mb-1.5">
                                Engineering Sign-off / Rework Remarks
                            </label>
                            <textarea id="vr-notes" rows="4"
                                      placeholder="Enter certification notes or rework feedback explaining any defect..."
                                      class="w-full bg-slate-50 border border-slate-200 rounded-xl p-3 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-emerald-500"></textarea>
                        </div>
                    </div>

                    <div class="flex flex-wrap items-center justify-end gap-2.5 pt-3 border-t border-slate-100">
                        <a href="index.php" class="px-4 py-2 rounded-xl text-xs font-bold text-slate-600 hover:bg-slate-100 border border-slate-200 transition">
                            Cancel
                        </a>
                        <button type="button" onclick="submitVerificationAction('request_rework')"
                                class="px-4 py-2 rounded-xl text-xs font-bold bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition flex items-center gap-1.5 cursor-pointer">
                            <i data-lucide="rotate-ccw" class="w-4 h-4"></i>
                            <span>Reject &amp; Request Rework</span>
                        </button>
                        <button type="button" id="vr-btn-certify" onclick="submitVerificationAction('certify_repair')"
                                class="px-5 py-2 rounded-xl text-xs font-bold bg-emerald-600 hover:bg-emerald-700 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer">
                            <i data-lucide="shield-check" class="w-4 h-4"></i>
                            <span>Certify &amp; Close Resolution</span>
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

        function showVrToast(msg) {
            const t = document.getElementById('vr-toast');
            if (!t) return;
            t.textContent = msg;
            t.classList.remove('hidden');
            setTimeout(() => t.classList.add('hidden'), 3000);
        }

        async function loadVerifyReport() {
            try {
                const resp = await fetch('api/get_hazards.php');
                const json = await resp.json();
                const report = (json.data || []).find(r => r.id === TARGET_REPORT_ID);
                if (!report) {
                    document.getElementById('vr-loading').textContent = 'Repair record not found.';
                    return;
                }

                document.getElementById('vr-loading').classList.add('hidden');
                document.getElementById('vr-content').classList.remove('hidden');

                document.getElementById('vr-status-badge').textContent = (report.status || '').toUpperCase();
                document.getElementById('vr-img-before').src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                document.getElementById('vr-img-after').src = report.repair_image_url || report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                document.getElementById('vr-before-date').textContent = report.reported_at || '--';
                document.getElementById('vr-after-date').textContent = report.repair_completed_at || report.updated_at || 'Repaired';

                document.getElementById('vr-id-road').textContent = `${report.id} - ${report.road_name || 'Highway Route'}`;
                document.getElementById('vr-coords').textContent = `${Number(report.latitude).toFixed(5)}, ${Number(report.longitude).toFixed(5)}`;
                document.getElementById('vr-gmaps-link').href = `index.php?view=map&focus=${encodeURIComponent(report.id)}`;
                document.getElementById('vr-crew').textContent = report.assigned_crew || 'Unassigned Crew';
                document.getElementById('vr-repair-date').textContent = report.repair_completed_at || report.updated_at || '--';
                document.getElementById('vr-location').textContent = `${report.upazilla || ''}, ${report.district || ''}`;
                document.getElementById('vr-severity').textContent = (report.severity || 'HIGH').toUpperCase();
                document.getElementById('vr-cost').textContent = `৳ ${Number(report.repair_cost_bdt || 0).toLocaleString()}`;
                document.getElementById('vr-materials').textContent = report.materials_used || '--';
                document.getElementById('vr-crew-notes').textContent = report.repair_notes || '--';
                document.getElementById('vr-notes').value = report.verified_notes || report.rework_remarks || '';

                lucide.createIcons();
            } catch (e) {
                console.error(e);
                document.getElementById('vr-loading').textContent = 'Error loading repair verification details.';
            }
        }

        async function submitVerificationAction(action) {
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
                showVrToast(action === 'certify_repair' ? '✅ Repair certified & closed' : '⚠️ Rework requested & crew notified');
                loadVerifyReport();
            } else {
                alert(res.error || 'Action failed');
            }
        }

        document.addEventListener('DOMContentLoaded', () => {
            lucide.createIcons();
            loadVerifyReport();
        });
    </script>
</body>
</html>
