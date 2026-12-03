<?php
/**
 * Sorok Surokkha - Field Crew Defect Details & Repair Update Page
 * Balanced 2-column layout with top-right close (×) button.
 */
require_once __DIR__ . '/includes/auth.php';

if (!Auth::check()) {
    header("Location: login.php");
    exit;
}

$currentUser = Auth::user();
$crewId = $currentUser['id'] ?? 'USR-CREW-001';
$crewName = $currentUser['name'] ?? 'Field Engineer';
$crewTeam = $currentUser['team_name'] ?? 'Highway Repair Unit';
$reportId = trim($_GET['id'] ?? '');
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Task Details <?= htmlspecialchars($reportId) ?> - Sorok Surokkha</title>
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
                <div class="w-10 h-10 rounded-xl bg-amber-50 text-amber-700 flex items-center justify-center border border-amber-200 shrink-0">
                    <i data-lucide="hard-hat" class="w-5 h-5"></i>
                </div>
                <div class="min-w-0">
                    <div class="flex items-center gap-2.5 flex-wrap">
                        <h1 id="cd-title" class="text-lg sm:text-xl font-black text-slate-900 truncate">Loading Task...</h1>
                        <span class="text-xs font-mono font-semibold px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 border border-slate-200"><?= htmlspecialchars($reportId) ?></span>
                        <span id="cd-severity-badge" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-rose-50 text-rose-700 border border-rose-200">--</span>
                    </div>
                    <p id="cd-subtitle" class="text-xs text-slate-500 truncate mt-0.5">Field Crew Repair Details &amp; Proof Submission</p>
                </div>
            </div>

            <!-- Cross (×) Sign to Leave Page -->
            <a href="crew_dashboard.php" title="Close & Return to Crew Dashboard"
               class="w-10 h-10 rounded-xl bg-slate-100 hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 flex items-center justify-center transition shrink-0 cursor-pointer">
                <i data-lucide="x" class="w-5 h-5"></i>
            </a>
        </div>
    </header>

    <main class="max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1">
        <div id="cd-loading" class="bg-white border border-slate-200 rounded-2xl p-12 text-center text-slate-500 text-sm">
            Loading road repair task details...
        </div>

        <div id="cd-content" class="hidden grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">
            <!-- LEFT COLUMN: Photo + AI Metrics -->
            <div class="lg:col-span-6 flex flex-col gap-5">
                <div class="bg-slate-950 rounded-2xl overflow-hidden border border-slate-200 shadow-sm p-3 flex flex-col items-center justify-center">
                    <div class="relative inline-block max-h-[420px]">
                        <img id="cd-image" src="" alt="Hazard Photo" class="max-h-[400px] w-auto max-w-full rounded-xl object-contain block">
                    </div>
                </div>

                <div class="bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs space-y-4 flex-1 flex flex-col justify-between">
                    <h2 class="text-xs font-bold text-slate-600 uppercase tracking-wider">Hazard Metrics &amp; Location</h2>
                    <div class="grid grid-cols-3 gap-3">
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="cd-conf" class="text-xl font-black text-sky-700">--%</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">AI Confidence</div>
                        </div>
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="cd-sev-text" class="text-xl font-black text-rose-600">--</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">Severity</div>
                        </div>
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="cd-defects" class="text-xl font-black text-slate-900">0</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">Defects</div>
                        </div>
                    </div>

                    <div class="bg-slate-50 p-4 rounded-xl border border-slate-200 flex items-center justify-between gap-3">
                        <div class="min-w-0">
                            <div class="text-[10px] font-bold uppercase text-slate-400">Location</div>
                            <div id="cd-road" class="text-xs font-bold text-slate-900 truncate mt-0.5">--</div>
                        </div>
                        <a id="cd-gmaps-nav" href="crew_dashboard.php?view=map"
                           class="px-3.5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold inline-flex items-center gap-1.5 shrink-0 transition">
                            <i data-lucide="map" class="w-3.5 h-3.5"></i>
                            <span>View on GIS Map</span>
                        </a>
                    </div>
                </div>
            </div>

            <!-- RIGHT COLUMN: Crew Repair Workflow -->
            <div class="lg:col-span-6 flex flex-col gap-5">
                <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200 shadow-2xs space-y-4 flex-1 flex flex-col justify-between">
                    <div class="space-y-4">
                        <div class="border-b border-slate-100 pb-3 flex items-center justify-between">
                            <div>
                                <h2 class="text-base font-bold text-slate-900 flex items-center gap-2">
                                    <i data-lucide="wrench" class="w-5 h-5 text-amber-600"></i>
                                    <span>Field Repair Progress &amp; Proof</span>
                                </h2>
                                <p class="text-xs text-slate-500 mt-0.5">Assigned to: <strong id="cd-assigned-crew">--</strong></p>
                            </div>
                        </div>

                        <form id="cd-repair-form" onsubmit="submitCrewDetailsForm(event)" class="space-y-4">
                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Lifecycle Status</label>
                                <select id="cd-status" class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs font-semibold text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                                    <option value="reported">⏳ Pending Review</option>
                                    <option value="assigned">👷 Assigned</option>
                                    <option value="under_repair">🔧 Start Work / Under Repair</option>
                                    <option value="repair_submitted">📸 Submit Repair Proof</option>
                                    <option value="resolved">✅ Repaired / Resolved</option>
                                    <option value="verified">🔍 Verified</option>
                                    <option value="verified_repaired">🛡️ Verified Repaired</option>
                                    <option value="rework_required">⚠️ Rework Required</option>
                                </select>
                            </div>

                            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                                <div>
                                    <label class="block text-xs font-semibold text-slate-700 mb-1">Materials Used</label>
                                    <input type="text" id="cd-materials" placeholder="e.g. Cold-mix asphalt 50kg, bitumen 10L"
                                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                                </div>
                                <div>
                                    <label class="block text-xs font-semibold text-slate-700 mb-1">Repair Cost (BDT ৳)</label>
                                    <input type="number" min="0" step="1" id="cd-cost" placeholder="e.g. 4500"
                                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                                </div>
                            </div>

                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Field Repair Notes</label>
                                <textarea id="cd-notes" rows="4" placeholder="Enter repair notes, compaction details, or obstacles..."
                                          class="w-full bg-slate-50 border border-slate-200 rounded-xl p-3 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500"></textarea>
                            </div>

                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Upload Repair Proof Photo</label>
                                <div id="cd-existing-proof" class="hidden mb-2 p-2.5 rounded-xl bg-emerald-50 border border-emerald-200 flex items-center gap-3">
                                    <img id="cd-proof-thumb" src="" alt="Uploaded Proof" class="w-16 h-16 rounded-lg object-cover border border-emerald-300 shrink-0">
                                    <div class="text-xs text-emerald-900">
                                        <div class="font-bold">✓ Repair Proof Photo Uploaded</div>
                                        <a id="cd-proof-link" href="#" target="_blank" class="text-emerald-700 underline text-[11px] font-semibold">View Full Photo</a>
                                    </div>
                                </div>
                                <input type="file" id="cd-file" accept="image/*"
                                       class="w-full text-xs text-slate-500 file:mr-3 file:py-2 file:px-3.5 file:rounded-xl file:border-0 file:text-xs file:font-bold file:bg-amber-50 file:text-amber-700 hover:file:bg-amber-100 cursor-pointer">
                            </div>

                            <div class="flex flex-wrap items-center justify-end gap-2 pt-3 border-t border-slate-100">
                                <a href="crew_dashboard.php" class="px-4 py-2 rounded-xl text-xs font-bold text-slate-600 hover:bg-slate-100 border border-slate-200 transition">
                                    Cancel
                                </a>
                                <button type="submit" id="cd-save-btn" class="px-5 py-2.5 rounded-xl text-xs font-bold bg-amber-600 hover:bg-amber-700 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer">
                                    <i data-lucide="check" class="w-4 h-4"></i>
                                    <span>Save Status Update</span>
                                </button>
                            </div>
                        </form>
                    </div>
                </div>
            </div>
        </div>
    </main>

    <div id="cd-toast" class="fixed bottom-5 left-1/2 -translate-x-1/2 z-[1200] hidden bg-slate-900 text-white text-xs font-semibold px-4 py-2.5 rounded-xl shadow-lg text-center"></div>

    <script>
        const TARGET_REPORT_ID = <?= json_encode($reportId) ?>;
        const CREW_USER = {
            id: <?= json_encode($crewId) ?>,
            name: <?= json_encode($crewName) ?>,
            team: <?= json_encode($crewTeam) ?>
        };

        function showCdToast(msg) {
            const t = document.getElementById('cd-toast');
            if (!t) return;
            t.textContent = msg;
            t.classList.remove('hidden');
            setTimeout(() => t.classList.add('hidden'), 3000);
        }

        async function loadCrewTaskDetails() {
            try {
                const resp = await fetch('api/get_hazards.php');
                const json = await resp.json();
                const report = (json.data || []).find(r => r.id === TARGET_REPORT_ID);
                if (!report) {
                    document.getElementById('cd-loading').textContent = 'Repair task not found.';
                    return;
                }

                document.getElementById('cd-loading').classList.add('hidden');
                document.getElementById('cd-content').classList.remove('hidden');

                document.getElementById('cd-title').textContent = report.title || `${report.damage_type || 'Pothole'} Repair`;
                document.getElementById('cd-subtitle').textContent = `${report.road_name || 'Survey Route'} • ${report.upazilla || ''}, ${report.district || ''}`;
                document.getElementById('cd-severity-badge').textContent = (report.severity || 'HIGH').toUpperCase();

                const imgEl = document.getElementById('cd-image');
                imgEl.src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                imgEl.onerror = () => { imgEl.src = 'uploads/potholes/rpt-1792217799588.jpg'; };

                document.getElementById('cd-conf').textContent = `${report.confidence_pct || Math.round((report.confidence || 0) * 100)}%`;
                document.getElementById('cd-sev-text').textContent = (report.severity || 'HIGH').toUpperCase();
                document.getElementById('cd-defects').textContent = `${report.defects_count || 1}`;
                document.getElementById('cd-road').textContent = report.road_name || `${report.upazilla || ''}, ${report.district || ''}`;
                document.getElementById('cd-gmaps-nav').href = `crew_dashboard.php?view=map&focus=${encodeURIComponent(report.id)}`;
                document.getElementById('cd-assigned-crew').textContent = report.assigned_crew || 'Unassigned';

                document.getElementById('cd-status').value = (report.status || 'assigned').toLowerCase();
                document.getElementById('cd-materials').value = report.materials_used || '';
                document.getElementById('cd-cost').value = report.repair_cost_bdt || '';
                document.getElementById('cd-notes').value = report.repair_notes || '';

                const proofBox = document.getElementById('cd-existing-proof');
                if (report.repair_image_url && proofBox) {
                    proofBox.classList.remove('hidden');
                    document.getElementById('cd-proof-thumb').src = report.repair_image_url;
                    document.getElementById('cd-proof-link').href = report.repair_image_url;
                } else if (proofBox) {
                    proofBox.classList.add('hidden');
                }

                lucide.createIcons();
            } catch (e) {
                console.error(e);
                document.getElementById('cd-loading').textContent = 'Error loading repair task details.';
            }
        }

        async function submitCrewDetailsForm(e) {
            e.preventDefault();
            const st = document.getElementById('cd-status').value;
            const fd = new FormData();
            fd.append('report_id', TARGET_REPORT_ID);
            fd.append('status', st);
            if (st === 'repair_submitted') fd.append('action', 'submit_proof');
            fd.append('materials_used', document.getElementById('cd-materials').value.trim());
            fd.append('repair_cost_bdt', document.getElementById('cd-cost').value.trim());
            fd.append('repair_notes', document.getElementById('cd-notes').value.trim());
            fd.append('assigned_crew', `${CREW_USER.name} (${CREW_USER.team})`);
            fd.append('assigned_crew_id', CREW_USER.id);
            const fileInput = document.getElementById('cd-file');
            if (fileInput && fileInput.files[0]) {
                fd.append('repair_image', fileInput.files[0]);
            }

            const resp = await fetch('api/update_status.php', { method: 'POST', body: fd });
            const res = await resp.json();
            if (res.success) {
                showCdToast('✓ Repair status updated');
                loadCrewTaskDetails();
            } else {
                alert(res.error || 'Could not save repair update');
            }
        }

        document.addEventListener('DOMContentLoaded', () => {
            lucide.createIcons();
            loadCrewTaskDetails();
        });
    </script>
</body>
</html>
