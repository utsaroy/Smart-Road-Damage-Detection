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

    <script src="assets/js/i18n.js?v=<?= time() ?>"></script>
    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Tiro+Bangla:ital@0;1&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
    <script src="https://unpkg.com/lucide@latest"></script>
    <link rel="stylesheet" href="assets/css/style.css?v=<?= time() ?>">
</head>
<body class="bg-slate-50 text-slate-800 min-h-screen lg:h-screen lg:overflow-hidden flex flex-col font-sans antialiased">

    <!-- Top Navigation Bar with Cross (×) Exit Button -->
    <header class="sticky top-0 z-40 bg-white/95 backdrop-blur-md border-b border-slate-200 shadow-2xs shrink-0">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 min-h-[64px] py-2.5 flex items-center justify-between gap-4">
            <div class="flex items-center gap-3.5 min-w-0">
                <div class="w-10 h-10 rounded-xl bg-amber-50 text-amber-700 flex items-center justify-center border border-amber-200 shrink-0">
                    <i data-lucide="hard-hat" class="w-5 h-5"></i>
                </div>
                <div class="min-w-0">
                    <div class="flex items-center gap-2.5 flex-wrap">
                        <h1 id="cd-title" class="text-lg sm:text-xl font-black text-slate-900 leading-relaxed py-0.5 px-1">Loading Task...</h1>
                        <span class="text-xs font-mono font-semibold px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 border border-slate-200"><?= htmlspecialchars($reportId) ?></span>
                        <span id="cd-severity-badge" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-rose-50 text-rose-700 border border-rose-200">--</span>
                    </div>
                    <p id="cd-subtitle" class="text-xs text-slate-500 leading-normal py-0.5 px-1 mt-0.5">Field Crew Repair Details &amp; Proof Submission</p>
                </div>
            </div>

            <!-- Cross (×) Sign to Leave Page -->
            <a id="cd-close-btn" href="crew_dashboard.php" title="Close & Return to Crew Dashboard"
               class="w-10 h-10 rounded-xl bg-slate-100 hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 flex items-center justify-center transition shrink-0 cursor-pointer">
                <i data-lucide="x" class="w-5 h-5"></i>
            </a>
        </div>
    </header>

    <main class="max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-4 sm:py-5 flex-1 min-h-0 flex flex-col">
        <div id="cd-loading" class="bg-white border border-slate-200 rounded-2xl p-12 text-center text-slate-500 text-sm">
            Loading road repair task details...
        </div>

        <div id="cd-content" class="hidden grid grid-cols-1 lg:grid-cols-12 gap-5 items-stretch flex-1 min-h-0">
            <!-- LEFT COLUMN: Photo + AI Metrics -->
            <div class="lg:col-span-6 flex flex-col gap-4 min-h-0">
                <div class="bg-slate-950 rounded-2xl overflow-hidden border border-slate-200 shadow-sm p-4 flex-1 min-h-0 flex items-center justify-center">
                    <img id="cd-image" src="" alt="Hazard Photo" class="max-h-full w-auto max-w-full rounded-xl object-contain block">
                </div>

                <div class="bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs space-y-3 shrink-0">
                    <h2 id="cd-metrics-heading" class="text-xs font-bold text-slate-600 uppercase tracking-wider">Hazard Metrics</h2>
                    <div class="grid grid-cols-3 gap-3">
                        <div class="bg-slate-50 p-4 rounded-xl border border-slate-200 text-center">
                            <div id="cd-conf" class="text-xl font-black text-sky-700">--%</div>
                            <div id="cd-lbl-conf" class="text-xs text-slate-500 font-medium mt-0.5">AI Confidence</div>
                        </div>
                        <div class="bg-slate-50 p-4 rounded-xl border border-slate-200 text-center">
                            <div id="cd-sev-text" class="text-xl font-black text-rose-600">--</div>
                            <div id="cd-lbl-sev" class="text-xs text-slate-500 font-medium mt-0.5">Severity</div>
                        </div>
                        <div class="bg-slate-50 p-4 rounded-xl border border-slate-200 text-center">
                            <div id="cd-defects" class="text-xl font-black text-slate-900">0</div>
                            <div id="cd-lbl-defects" class="text-xs text-slate-500 font-medium mt-0.5">Defects</div>
                        </div>
                    </div>
                </div>
            </div>

            <!-- RIGHT COLUMN: Crew Repair Workflow -->
            <div class="lg:col-span-6 flex flex-col min-h-0">
                <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200 shadow-2xs flex-1 min-h-0 flex flex-col">
                    <div class="border-b border-slate-100 pb-3 mb-4 flex items-center justify-between shrink-0">
                        <div>
                            <h2 class="text-base font-bold text-slate-900 flex items-center gap-2">
                                <i data-lucide="wrench" class="w-5 h-5 text-amber-600"></i>
                                <span id="cd-repair-heading">Field Repair Progress &amp; Proof</span>
                            </h2>
                            <p class="text-xs text-slate-500 mt-0.5"><span id="cd-lbl-assigned">Assigned to:</span> <strong id="cd-assigned-crew">--</strong></p>
                        </div>
                    </div>

                    <form id="cd-repair-form" onsubmit="submitCrewDetailsForm(event)" class="flex-1 min-h-0 flex flex-col justify-between gap-4">
                        <div class="space-y-4 flex-1 min-h-0 flex flex-col">
                            <div class="shrink-0">
                                <label id="cd-lbl-status" class="block text-xs font-semibold text-slate-700 mb-1.5">Lifecycle Status</label>
                                <select id="cd-status" class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2.5 text-xs font-semibold text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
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

                            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5 shrink-0">
                                <div>
                                    <label id="cd-lbl-materials" class="block text-xs font-semibold text-slate-700 mb-1.5">Materials Used</label>
                                    <input type="text" id="cd-materials" placeholder="e.g. Cold-mix asphalt 50kg, bitumen 10L"
                                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2.5 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                                </div>
                                <div>
                                    <label id="cd-lbl-cost" class="block text-xs font-semibold text-slate-700 mb-1.5">Repair Cost (BDT ৳)</label>
                                    <input type="number" min="0" step="1" id="cd-cost" placeholder="e.g. 4500"
                                           class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-2.5 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500">
                                </div>
                            </div>

                            <div class="flex-1 min-h-0 flex flex-col">
                                <label id="cd-lbl-notes" class="block text-xs font-semibold text-slate-700 mb-1.5 shrink-0">Field Repair Notes</label>
                                <textarea id="cd-notes" rows="4" placeholder="Enter repair notes, compaction details, or obstacles..."
                                          class="w-full flex-1 min-h-[90px] bg-slate-50 border border-slate-200 rounded-xl p-3 text-xs text-slate-900 focus:outline-none focus:bg-white focus:border-amber-500 resize-none"></textarea>
                            </div>

                            <div class="shrink-0">
                                <label id="cd-lbl-photo" class="block text-xs font-semibold text-slate-700 mb-1.5">Upload Repair Proof Photo</label>
                                <div id="cd-existing-proof" class="hidden mb-2 p-2.5 rounded-xl bg-emerald-50 border border-emerald-200 flex items-center gap-3">
                                    <img id="cd-proof-thumb" src="" alt="Uploaded Proof" class="w-14 h-14 rounded-lg object-cover border border-emerald-300 shrink-0">
                                    <div class="text-xs text-emerald-900">
                                        <div id="cd-proof-uploaded-text" class="font-bold">✓ Repair Proof Photo Uploaded</div>
                                        <a id="cd-proof-link" href="#" target="_blank" class="text-emerald-700 underline text-[11px] font-semibold">View Full Photo</a>
                                    </div>
                                </div>
                                <div class="flex items-center gap-3">
                                    <button type="button" id="cd-file-btn" onclick="document.getElementById('cd-file').click()"
                                            class="py-2 px-3.5 rounded-xl border-0 text-xs font-bold bg-amber-50 text-amber-700 hover:bg-amber-100 cursor-pointer transition shrink-0">
                                        Choose File
                                    </button>
                                    <span id="cd-file-name" class="text-xs text-slate-500 truncate">No file chosen</span>
                                    <input type="file" id="cd-file" accept="image/*" class="hidden" onchange="updateCdFileName()">
                                </div>
                            </div>
                        </div>

                        <div class="flex flex-wrap items-center justify-end gap-2 pt-3 border-t border-slate-100 shrink-0">
                            <a id="cd-cancel-btn" href="crew_dashboard.php" class="px-4 py-2.5 rounded-xl text-xs font-bold text-slate-600 hover:bg-slate-100 border border-slate-200 transition">
                                Cancel
                            </a>
                            <button type="submit" id="cd-save-btn" class="px-5 py-2.5 rounded-xl text-xs font-bold bg-amber-600 hover:bg-amber-700 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer">
                                <i data-lucide="check" class="w-4 h-4"></i>
                                <span id="cd-save-btn-text">Save Status Update</span>
                            </button>
                        </div>
                    </form>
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

        let currentLoadedReport = null;

        function updateCdFileName() {
            const fileInput = document.getElementById('cd-file');
            const nameEl = document.getElementById('cd-file-name');
            if (!nameEl) return;
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            if (fileInput && fileInput.files && fileInput.files[0]) {
                nameEl.textContent = fileInput.files[0].name;
            } else {
                nameEl.textContent = isBn ? 'কোনো ছবি নির্বাচিত হয়নি' : 'No file chosen';
            }
        }

        function applyCrewDetailsLanguage(lang) {
            const isBn = lang === 'bn';

            const closeBtn = document.getElementById('cd-close-btn');
            if (closeBtn) closeBtn.title = isBn ? 'বন্ধ করুন এবং ক্রু ড্যাশবোর্ডে ফিরুন' : 'Close & Return to Crew Dashboard';

            const loadingEl = document.getElementById('cd-loading');
            if (loadingEl && !loadingEl.classList.contains('hidden')) {
                loadingEl.textContent = isBn ? 'সড়ক মেরামতের কাজের বিবরণ লোড হচ্ছে...' : 'Loading road repair task details...';
            }

            const metricsHeading = document.getElementById('cd-metrics-heading');
            if (metricsHeading) metricsHeading.textContent = isBn ? 'ঝুঁকির পরিমাপ' : 'Hazard Metrics';

            const lblConf = document.getElementById('cd-lbl-conf');
            if (lblConf) lblConf.textContent = isBn ? 'এআই নির্ভুলতা' : 'AI Confidence';

            const lblSev = document.getElementById('cd-lbl-sev');
            if (lblSev) lblSev.textContent = isBn ? 'তীব্রতা' : 'Severity';

            const lblDefects = document.getElementById('cd-lbl-defects');
            if (lblDefects) lblDefects.textContent = isBn ? 'ত্রুটি' : 'Defects';

            const repairHeading = document.getElementById('cd-repair-heading');
            if (repairHeading) repairHeading.textContent = isBn ? 'মাঠ পর্যায়ের মেরামত অগ্রগতি ও প্রমাণ' : 'Field Repair Progress & Proof';

            const lblAssigned = document.getElementById('cd-lbl-assigned');
            if (lblAssigned) lblAssigned.textContent = isBn ? 'দায়িত্বপ্রাপ্ত:' : 'Assigned to:';

            const lblStatus = document.getElementById('cd-lbl-status');
            if (lblStatus) lblStatus.textContent = isBn ? 'লাইফসাইকেল স্ট্যাটাস' : 'Lifecycle Status';

            const statusSelect = document.getElementById('cd-status');
            if (statusSelect) {
                const statusLabels = {
                    reported: isBn ? '⏳ পরিদর্শন বাকি' : '⏳ Pending Review',
                    assigned: isBn ? '👷 দল বরাদ্দকৃত' : '👷 Assigned',
                    under_repair: isBn ? '🔧 কাজ শুরু / মেরামত চলছে' : '🔧 Start Work / Under Repair',
                    repair_submitted: isBn ? '📸 মেরামতের প্রমাণ জমা দিন' : '📸 Submit Repair Proof',
                    resolved: isBn ? '✅ মেরামত সম্পন্ন' : '✅ Repaired / Resolved',
                    verified: isBn ? '🔍 যাচাইকৃত' : '🔍 Verified',
                    verified_repaired: isBn ? '🛡️ প্রত্যয়িত মেরামত সম্পন্ন' : '🛡️ Verified Repaired',
                    rework_required: isBn ? '⚠️ পুনরায় মেরামত প্রয়োজন' : '⚠️ Rework Required'
                };
                Array.from(statusSelect.options).forEach(opt => {
                    if (statusLabels[opt.value]) opt.textContent = statusLabels[opt.value];
                });
            }

            const lblMaterials = document.getElementById('cd-lbl-materials');
            if (lblMaterials) lblMaterials.textContent = isBn ? 'ব্যবহৃত উপকরণ' : 'Materials Used';
            const matInput = document.getElementById('cd-materials');
            if (matInput) matInput.placeholder = isBn ? 'যেমন: কোল্ড-মিক্স অ্যাসফল্ট ৫০ কেজি, বিটুমিন ১০ লিটার' : 'e.g. Cold-mix asphalt 50kg, bitumen 10L';

            const lblCost = document.getElementById('cd-lbl-cost');
            if (lblCost) lblCost.textContent = isBn ? 'মেরামত খরচ (টাকা ৳)' : 'Repair Cost (BDT ৳)';
            const costInput = document.getElementById('cd-cost');
            if (costInput) costInput.placeholder = isBn ? 'যেমন: ৪৫০০' : 'e.g. 4500';

            const lblNotes = document.getElementById('cd-lbl-notes');
            if (lblNotes) lblNotes.textContent = isBn ? 'মাঠ পর্যায়ের মেরামত নোট' : 'Field Repair Notes';
            const notesInput = document.getElementById('cd-notes');
            if (notesInput) notesInput.placeholder = isBn ? 'মেরামতের বিবরণ, কম্প্যাকশন তথ্য বা প্রতিবন্ধকতা লিখুন...' : 'Enter repair notes, compaction details, or obstacles...';

            const lblPhoto = document.getElementById('cd-lbl-photo');
            if (lblPhoto) lblPhoto.textContent = isBn ? 'মেরামতের প্রমাণ ছবি আপলোড করুন' : 'Upload Repair Proof Photo';

            const proofUploadedText = document.getElementById('cd-proof-uploaded-text');
            if (proofUploadedText) proofUploadedText.textContent = isBn ? '✓ মেরামতের প্রমাণ ছবি আপলোড হয়েছে' : '✓ Repair Proof Photo Uploaded';

            const proofLink = document.getElementById('cd-proof-link');
            if (proofLink) proofLink.textContent = isBn ? 'পূর্ণ ছবি দেখুন' : 'View Full Photo';

            const fileBtn = document.getElementById('cd-file-btn');
            if (fileBtn) fileBtn.textContent = isBn ? 'ছবি নির্বাচন করুন' : 'Choose File';
            updateCdFileName();

            const cancelBtn = document.getElementById('cd-cancel-btn');
            if (cancelBtn) cancelBtn.textContent = isBn ? 'বাতিল' : 'Cancel';

            const saveBtnText = document.getElementById('cd-save-btn-text');
            if (saveBtnText) saveBtnText.textContent = isBn ? 'স্ট্যাটাস আপডেট সংরক্ষণ করুন' : 'Save Status Update';

            if (currentLoadedReport) {
                renderReportDynamicFields(currentLoadedReport);
            } else {
                const titleEl = document.getElementById('cd-title');
                if (titleEl) titleEl.textContent = isBn ? 'কাজের বিবরণ লোড হচ্ছে...' : 'Loading Task...';
                const subEl = document.getElementById('cd-subtitle');
                if (subEl) subEl.textContent = isBn ? 'ফিল্ড ক্রু মেরামতের বিবরণ ও প্রমাণ জমা' : 'Field Crew Repair Details & Proof Submission';
            }
        }

        function renderReportDynamicFields(report) {
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            const rawTitle = report.title || `${report.damage_type || 'Pothole'} Repair`;
            const localizedTitle = (typeof translateDefectType === 'function') ? translateDefectType(rawTitle) : rawTitle;
            document.getElementById('cd-title').textContent = localizedTitle;

            const upz = (typeof translateGeoName === 'function') ? translateGeoName(report.upazilla || '') : (report.upazilla || '');
            const dist = (typeof translateGeoName === 'function') ? translateGeoName(report.district || '') : (report.district || '');
            const locSuffix = [upz, dist].filter(Boolean).join(', ');
            const routeText = report.road_name || (isBn ? 'জরিপ রুট' : 'Survey Route');
            document.getElementById('cd-subtitle').textContent = locSuffix ? `${routeText} • ${locSuffix}` : routeText;

            const sevRaw = (report.severity || 'HIGH').toUpperCase();
            const sevText = (typeof translateSeverity === 'function') ? translateSeverity(sevRaw) : sevRaw;
            document.getElementById('cd-severity-badge').textContent = sevText;
            document.getElementById('cd-sev-text').textContent = sevText;

            const confPct = report.confidence_pct || Math.round((report.confidence || 0) * 100);
            const fmt = (typeof formatNumber === 'function') ? formatNumber : (v => String(v));
            document.getElementById('cd-conf').textContent = `${fmt(confPct)}%`;
            document.getElementById('cd-defects').textContent = `${fmt(report.defects_count || 1)}`;
            document.getElementById('cd-assigned-crew').textContent = report.assigned_crew || (isBn ? 'বরাদ্দহীন' : 'Unassigned');
        }

        async function loadCrewTaskDetails() {
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
            try {
                const resp = await fetch('api/get_hazards.php');
                const json = await resp.json();
                const report = (json.data || []).find(r => r.id === TARGET_REPORT_ID);
                if (!report) {
                    document.getElementById('cd-loading').textContent = isBn ? 'মেরামতের কাজটি পাওয়া যায়নি।' : 'Repair task not found.';
                    return;
                }

                currentLoadedReport = report;
                document.getElementById('cd-loading').classList.add('hidden');
                document.getElementById('cd-content').classList.remove('hidden');

                renderReportDynamicFields(report);

                const imgEl = document.getElementById('cd-image');
                imgEl.src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                imgEl.onerror = () => { imgEl.src = 'uploads/potholes/rpt-1792217799588.jpg'; };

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
                document.getElementById('cd-loading').textContent = isBn ? 'মেরামতের কাজের বিবরণ লোড করতে ত্রুটি হয়েছে।' : 'Error loading repair task details.';
            }
        }

        async function submitCrewDetailsForm(e) {
            e.preventDefault();
            const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn');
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
                showCdToast(isBn ? '✓ মেরামত স্ট্যাটাস হালনাগাদ হয়েছে' : '✓ Repair status updated');
                loadCrewTaskDetails();
            } else {
                alert(res.error || (isBn ? 'মেরামত আপডেট সংরক্ষণ করা যায়নি' : 'Could not save repair update'));
            }
        }

        window.onLanguageChanged = function(lang) {
            applyCrewDetailsLanguage(lang);
        };

        document.addEventListener('DOMContentLoaded', () => {
            lucide.createIcons();
            applyCrewDetailsLanguage(typeof currentAppLang !== 'undefined' ? currentAppLang : 'en');
            loadCrewTaskDetails();
        });
    </script>
</body>
</html>
