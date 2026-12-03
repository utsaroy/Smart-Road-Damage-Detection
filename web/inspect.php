<?php
/**
 * Sorok Surokkha - Dedicated Hazard Inspection & Dispatch Page
 * Clean, balanced 2-column layout with top-right close (×) button.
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
    <title>Inspect Hazard <?= htmlspecialchars($reportId) ?> - Sorok Surokkha</title>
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
                <img src="assets/images/logo.png" alt="Sorok Surokkha" class="w-10 h-10 rounded-xl object-contain bg-white p-1 border border-slate-200 shrink-0">
                <div class="min-w-0">
                    <div class="flex items-center gap-2.5 flex-wrap">
                        <h1 id="inspect-title" class="text-lg sm:text-xl font-black text-slate-900 truncate">Loading Hazard...</h1>
                        <span id="inspect-id-badge" class="text-xs font-mono font-semibold px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 border border-slate-200"><?= htmlspecialchars($reportId) ?></span>
                        <span id="inspect-severity-badge" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-rose-50 text-rose-700 border border-rose-200">--</span>
                    </div>
                    <p id="inspect-subtitle" class="text-xs text-slate-500 truncate mt-0.5">Hazard Inspection &amp; Authority Dispatch</p>
                </div>
            </div>

            <!-- Cross (×) Sign to Leave Page -->
            <a href="index.php" title="Close Inspection & Return to Dashboard"
               class="w-10 h-10 rounded-xl bg-slate-100 hover:bg-rose-50 text-slate-600 hover:text-rose-600 border border-slate-200 hover:border-rose-200 flex items-center justify-center transition shrink-0 cursor-pointer">
                <i data-lucide="x" class="w-5 h-5"></i>
            </a>
        </div>
    </header>

    <!-- Main Balanced 2-Column Content -->
    <main class="max-w-7xl w-full mx-auto px-4 sm:px-6 lg:px-8 py-6 flex-1">
        <div id="inspect-loading" class="bg-white border border-slate-200 rounded-2xl p-12 text-center text-slate-500 text-sm">
            Loading hazard inspection details...
        </div>

        <div id="inspect-content" class="hidden grid grid-cols-1 lg:grid-cols-12 gap-6 items-stretch">

            <!-- LEFT COLUMN: Photo + AI Metrics -->
            <div class="lg:col-span-6 flex flex-col gap-5">
                <!-- Photo with Accurate YOLO Bounding Box Overlays -->
                <div class="bg-slate-950 rounded-2xl overflow-hidden border border-slate-200 shadow-sm p-3 flex flex-col items-center justify-center">
                    <div class="w-full flex items-center justify-between mb-2 px-1">
                        <span class="px-2.5 py-1 rounded-md bg-slate-900 text-white text-xs font-semibold border border-slate-700/80 flex items-center gap-1.5">
                            <span class="w-2 h-2 rounded-full bg-rose-500"></span>
                            Field Mobile Photo &amp; AI Detections
                        </span>
                        <span id="inspect-model-tag" class="text-[11px] font-mono text-slate-400">best.tflite</span>
                    </div>
                    <div class="relative inline-block max-h-[420px]">
                        <img id="inspect-image" src="" alt="Hazard Photo" class="max-h-[400px] w-auto max-w-full rounded-xl object-contain block">
                        <div id="inspect-boxes-overlay" class="absolute inset-0 pointer-events-none"></div>
                    </div>
                </div>

                <!-- AI Defect Assessment & Physical Metrics -->
                <div class="bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs space-y-4 flex-1 flex flex-col justify-between">
                    <h2 class="text-xs font-bold text-slate-600 uppercase tracking-wider">AI Defect Assessment &amp; Physical Metrics</h2>
                    <div class="grid grid-cols-3 gap-3">
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="inspect-conf" class="text-xl font-black text-sky-700">--%</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">Confidence</div>
                        </div>
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="inspect-sev-text" class="text-xl font-black text-rose-600">--</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">Severity</div>
                        </div>
                        <div class="bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-center">
                            <div id="inspect-defects" class="text-xl font-black text-slate-900">0</div>
                            <div class="text-xs text-slate-500 font-medium mt-0.5">Total Defects</div>
                        </div>
                    </div>

                    <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
                        <div class="bg-slate-50 p-3 rounded-xl border border-slate-200 text-center">
                            <div class="text-[10px] text-slate-500 uppercase font-bold">Type</div>
                            <div id="inspect-damage-type" class="text-xs font-bold text-slate-800 mt-0.5 truncate">Pothole</div>
                        </div>
                        <div class="bg-slate-50 p-3 rounded-xl border border-slate-200 text-center">
                            <div class="text-[10px] text-slate-500 uppercase font-bold">Est. Depth</div>
                            <div id="inspect-depth" class="text-xs font-bold text-amber-700 mt-0.5">-- cm</div>
                        </div>
                        <div class="bg-slate-50 p-3 rounded-xl border border-slate-200 text-center">
                            <div class="text-[10px] text-slate-500 uppercase font-bold">Crack Width</div>
                            <div id="inspect-crack-width" class="text-xs font-bold text-sky-700 mt-0.5">-- mm</div>
                        </div>
                        <div class="bg-slate-50 p-3 rounded-xl border border-slate-200 text-center">
                            <div class="text-[10px] text-slate-500 uppercase font-bold">Damage Area</div>
                            <div id="inspect-area" class="text-xs font-bold text-emerald-700 mt-0.5">-- m²</div>
                        </div>
                    </div>

                    <!-- Community Votes & Priority -->
                    <div class="grid grid-cols-3 gap-2.5 pt-2 border-t border-slate-100">
                        <button type="button" onclick="inspectUpvote('upvote_confirmation')"
                                class="bg-sky-50 hover:bg-sky-100 p-2.5 rounded-xl border border-sky-200 text-center transition cursor-pointer">
                            <div id="inspect-confirmations" class="text-base font-black text-sky-800">0</div>
                            <div class="text-[10px] text-sky-700 font-bold uppercase mt-0.5">👍 Confirmations</div>
                        </button>
                        <button type="button" onclick="inspectUpvote('upvote_repair')"
                                class="bg-slate-50 hover:bg-slate-100 p-2.5 rounded-xl border border-slate-200 text-center transition cursor-pointer">
                            <div id="inspect-repair-votes" class="text-base font-black text-slate-800">0</div>
                            <div class="text-[10px] text-slate-600 font-bold uppercase mt-0.5">🔧 Repair Votes</div>
                        </button>
                        <div class="bg-indigo-50 p-2.5 rounded-xl border border-indigo-200 text-center">
                            <div id="inspect-priority-score" class="text-base font-black text-indigo-700 font-mono">0</div>
                            <div class="text-[10px] text-indigo-700 font-bold uppercase mt-0.5">⚡ Priority</div>
                        </div>
                    </div>
                </div>
            </div>

            <!-- RIGHT COLUMN: Contributor + Coordinates + Authority Action & Dispatch + Defect Breakdown -->
            <div class="lg:col-span-6 flex flex-col gap-5">
                <!-- Contributor & Coordinates Row -->
                <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
                    <div class="bg-white p-4 rounded-2xl border border-slate-200 shadow-2xs flex items-center gap-3">
                        <div id="inspect-user-avatar" class="w-10 h-10 rounded-full bg-sky-600 flex items-center justify-center text-sm font-black text-white shrink-0">U</div>
                        <div class="min-w-0">
                            <div class="text-[10px] text-slate-500 uppercase font-bold">Submitted By</div>
                            <div id="inspect-user-name" class="font-bold text-slate-900 text-sm truncate">--</div>
                            <div id="inspect-user-device" class="text-[11px] text-slate-500 truncate">--</div>
                        </div>
                    </div>

                    <div class="bg-white p-4 rounded-2xl border border-slate-200 shadow-2xs space-y-1.5">
                        <span class="text-[10px] font-bold text-slate-500 uppercase block">GPS Location</span>
                        <div id="inspect-road-name" class="text-xs font-bold text-slate-900 truncate">--</div>
                        <a id="inspect-gmaps-link" href="index.php?view=map" class="text-xs text-sky-600 hover:text-sky-700 font-bold inline-flex items-center gap-1 pt-0.5">
                            <i data-lucide="map" class="w-3.5 h-3.5"></i>
                            <span>View on GIS Map</span>
                        </a>
                    </div>
                </div>

                <!-- Authority Action & Repair Workflow -->
                <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200 shadow-2xs space-y-4">
                    <div class="border-b border-slate-100 pb-3">
                        <h2 class="text-base font-bold text-slate-900 flex items-center gap-2">
                            <i data-lucide="clipboard-check" class="w-5 h-5 text-sky-600"></i>
                            <span>Authority Action &amp; Repair Workflow</span>
                        </h2>
                        <p class="text-xs text-slate-500 mt-0.5">Update maintenance status, assign repair crews, and log field notes</p>
                    </div>

                    <form id="inspect-action-form" onsubmit="submitInspectForm(event)" class="space-y-4">
                        <input type="hidden" id="inspect-form-id" name="report_id" value="<?= htmlspecialchars($reportId) ?>">

                        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Lifecycle Status</label>
                                <select id="inspect-status" name="status" class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                                    <option value="reported">⏳ Pending Inspection</option>
                                    <option value="verified">🔍 Field Verified</option>
                                    <option value="assigned">👷 Crew Assigned</option>
                                    <option value="under_repair">🛠️ Under Repair</option>
                                    <option value="repair_submitted">📸 Repair Submitted</option>
                                    <option value="verified_repaired">🛡️ Certified Repaired</option>
                                    <option value="rework_required">⚠️ Rework Required</option>
                                    <option value="resolved">✅ Repaired &amp; Resolved</option>
                                    <option value="rejected">🚫 Rejected / False</option>
                                </select>
                            </div>
                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Dispatch Priority</label>
                                <select id="inspect-priority" name="priority_level" class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                                    <option value="Urgent">🔴 Urgent</option>
                                    <option value="Normal">🟡 Normal</option>
                                    <option value="Low">🔵 Low</option>
                                </select>
                            </div>
                        </div>

                        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Assigned Repair Crew / Team</label>
                                <input type="hidden" id="inspect-crew-id" name="assigned_crew_id" value="">
                                <select id="inspect-crew" name="assigned_crew" onchange="onInspectCrewChange(this)"
                                        class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500 cursor-pointer">
                                    <option value="">-- Select Registered Crew --</option>
                                </select>
                            </div>
                            <div>
                                <label class="block text-xs font-semibold text-slate-700 mb-1">Scheduled Repair Date</label>
                                <input type="date" id="inspect-date" name="scheduled_repair_date"
                                       class="w-full bg-slate-50 border border-slate-200 rounded-xl px-3 py-2 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500">
                            </div>
                        </div>

                        <div>
                            <label class="block text-xs font-semibold text-slate-700 mb-1">Authority Notes &amp; Engineer Log</label>
                            <textarea id="inspect-notes" name="repair_notes" rows="4" placeholder="Enter inspection details, contractor directives, or repair confirmation..."
                                      class="w-full bg-slate-50 border border-slate-200 rounded-xl p-3 text-xs text-slate-800 focus:outline-none focus:bg-white focus:border-sky-500"></textarea>
                        </div>

                        <div class="flex flex-wrap items-center justify-between gap-2 pt-3 border-t border-slate-100">
                            <div class="flex flex-wrap items-center gap-2">
                                <button type="button" onclick="inspectQuickAction('save_notes')" class="px-3 py-2 rounded-xl text-xs font-semibold bg-sky-50 hover:bg-sky-100 text-sky-700 border border-sky-200 transition cursor-pointer">
                                    Save Notes
                                </button>
                                <button type="button" onclick="inspectQuickAction('false_detection')" class="px-3 py-2 rounded-xl text-xs font-semibold bg-rose-50 hover:bg-rose-100 text-rose-700 border border-rose-200 transition cursor-pointer">
                                    False Detection
                                </button>
                            </div>
                            <div class="flex items-center gap-2">
                                <a href="index.php" class="px-4 py-2 rounded-xl text-xs font-semibold bg-white hover:bg-slate-100 text-slate-700 border border-slate-200 transition">
                                    Cancel
                                </a>
                                <button type="submit" id="inspect-save-btn" class="px-5 py-2 rounded-xl text-xs font-bold bg-slate-900 hover:bg-slate-800 text-white transition shadow-sm flex items-center gap-1.5 cursor-pointer">
                                    <i data-lucide="save" class="w-4 h-4"></i>
                                    <span>Save Action</span>
                                </button>
                            </div>
                        </div>
                    </form>
                </div>

                <!-- Defect Breakdown -->
                <div class="bg-white rounded-2xl border border-slate-200 p-5 shadow-2xs space-y-3 flex-1">
                    <div class="flex items-center justify-between">
                        <h2 class="text-xs font-bold text-slate-600 uppercase tracking-wider">Defect Breakdown</h2>
                        <span id="inspect-hazard-count" class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-slate-100 text-slate-700 border border-slate-200">0 Items</span>
                    </div>
                    <div id="inspect-breakdown-list" class="space-y-2"></div>
                </div>
            </div>
        </div>
    </main>

    <div id="inspect-toast" class="fixed bottom-5 left-1/2 -translate-x-1/2 z-[1200] hidden bg-slate-900 text-white text-xs font-semibold px-4 py-2.5 rounded-xl shadow-lg text-center"></div>

    <script>
        const TARGET_REPORT_ID = <?= json_encode($reportId) ?>;

        function showInspectToast(msg) {
            const t = document.getElementById('inspect-toast');
            if (!t) return;
            t.textContent = msg;
            t.classList.remove('hidden');
            setTimeout(() => t.classList.add('hidden'), 3000);
        }

        async function loadInspectionReport() {
            try {
                const resp = await fetch('api/get_hazards.php');
                const json = await resp.json();
                const list = json.data || [];
                const report = list.find(r => r.id === TARGET_REPORT_ID);
                if (!report) {
                    document.getElementById('inspect-loading').textContent = 'Hazard report not found.';
                    return;
                }

                document.getElementById('inspect-loading').classList.add('hidden');
                document.getElementById('inspect-content').classList.remove('hidden');

                document.getElementById('inspect-title').textContent = report.title || `${report.damage_type || 'Pothole'} Cluster`;
                document.getElementById('inspect-subtitle').textContent = `${report.road_name || 'Unknown Road'} • ${report.upazilla || ''}, ${report.district || ''}`;
                document.getElementById('inspect-severity-badge').textContent = (report.severity || 'HIGH').toUpperCase();
                document.getElementById('inspect-model-tag').textContent = `${report.model_name || 'best.tflite'} (${report.inference_time_ms || 0}ms)`;

                const imgEl = document.getElementById('inspect-image');
                imgEl.src = report.image_url || 'uploads/potholes/rpt-1792217799588.jpg';
                imgEl.onerror = () => { imgEl.src = 'uploads/potholes/rpt-1792217799588.jpg'; };

                // Bounding boxes aligned directly to the image element
                const overlay = document.getElementById('inspect-boxes-overlay');
                overlay.innerHTML = '';
                const items = report.hazards_breakdown || report.detections || [];
                if (Array.isArray(items)) {
                    items.forEach((item) => {
                        let box = item.box;
                        if (!box && item.rect) {
                            const r = item.rect;
                            box = [r.top, r.left, r.top + r.height, r.left + r.width];
                        }
                        if (box && Array.isArray(box) && box.length === 4) {
                            const [ymin, xmin, ymax, xmax] = box;
                            const boxDiv = document.createElement('div');
                            boxDiv.className = 'absolute border-2 border-rose-500 bg-rose-500/15 rounded-sm';
                            boxDiv.style.top = `${(ymin * 100).toFixed(2)}%`;
                            boxDiv.style.left = `${(xmin * 100).toFixed(2)}%`;
                            boxDiv.style.width = `${((xmax - xmin) * 100).toFixed(2)}%`;
                            boxDiv.style.height = `${((ymax - ymin) * 100).toFixed(2)}%`;

                            const confVal = item.confidence <= 1 ? Math.round(item.confidence * 100) : (item.confidence || '');
                            const depthStr = item.depthCm ? ` • ${Number(item.depthCm).toFixed(1)} cm` : '';
                            const lbl = document.createElement('span');
                            lbl.className = 'absolute -top-5 left-0 px-1.5 py-0.5 rounded bg-rose-600 text-white font-mono text-[10px] font-bold whitespace-nowrap';
                            lbl.textContent = `${item.type || item.label || 'Pothole'} ${confVal}%${depthStr}`;
                            boxDiv.appendChild(lbl);
                            overlay.appendChild(boxDiv);
                        }
                    });
                }

                // Metrics
                document.getElementById('inspect-conf').textContent = `${report.confidence_pct || 0}%`;
                document.getElementById('inspect-sev-text').textContent = (report.severity || 'HIGH').toUpperCase();
                document.getElementById('inspect-defects').textContent = `${report.defects_count || items.length || 1} detected`;
                document.getElementById('inspect-damage-type').textContent = report.damage_type || 'Pothole';
                document.getElementById('inspect-depth').textContent = report.estimated_depth_cm ? `${Number(report.estimated_depth_cm).toFixed(1)} cm` : '-- cm';
                document.getElementById('inspect-crack-width').textContent = report.crack_width_mm ? `${Number(report.crack_width_mm).toFixed(1)} mm` : '-- mm';
                document.getElementById('inspect-area').textContent = report.damage_area_sq_m ? `${Number(report.damage_area_sq_m).toFixed(2)} m²` : (report.damage_area_sqm ? `${Number(report.damage_area_sqm).toFixed(2)} m²` : '-- m²');
                document.getElementById('inspect-confirmations').textContent = report.verification_count ?? 0;
                document.getElementById('inspect-repair-votes').textContent = report.resolve_votes_count ?? 0;
                document.getElementById('inspect-priority-score').textContent = Math.round(report.priority_score ?? 0);

                // Breakdown list
                document.getElementById('inspect-hazard-count').textContent = `${items.length} Items`;
                const listEl = document.getElementById('inspect-breakdown-list');
                listEl.innerHTML = items.map((item, i) => `
                    <div class="flex items-center justify-between p-2.5 rounded-xl bg-slate-50 border border-slate-200 text-xs">
                        <div class="flex items-center gap-2.5">
                            <span class="w-6 h-6 rounded-full bg-rose-100 text-rose-700 font-bold flex items-center justify-center text-[11px]">${i + 1}</span>
                            <div>
                                <div class="font-bold text-slate-900">${item.type || item.label || 'Pothole'}</div>
                                <div class="text-[11px] text-slate-500">Surface coverage: ${item.surface_coverage ?? '--'}%</div>
                            </div>
                        </div>
                        <span class="px-2 py-0.5 rounded-md bg-rose-50 text-rose-700 border border-rose-200 font-bold">${item.confidence ?? '--'}% Conf.</span>
                    </div>
                `).join('') || '<p class="text-xs text-slate-400">No individual defect breakdown available.</p>';

                // Contributor & Location
                const uname = report.user_name || 'Citizen User';
                document.getElementById('inspect-user-avatar').textContent = uname.charAt(0).toUpperCase();
                document.getElementById('inspect-user-name').textContent = uname;
                document.getElementById('inspect-user-device').textContent = report.device_model || 'Android YOLOv8 Mobile';
                document.getElementById('inspect-road-name').textContent = report.road_name || `${report.upazilla || ''}, ${report.district || ''}`;
                document.getElementById('inspect-gmaps-link').href = `index.php?view=map&focus=${encodeURIComponent(report.id)}`;

                // Load registered crews and populate dropdown
                await loadRegisteredCrewsForInspect(report);

                // Form values
                document.getElementById('inspect-status').value = report.status || 'reported';
                document.getElementById('inspect-priority').value = report.priority_level || 'Normal';
                document.getElementById('inspect-date').value = report.scheduled_repair_date || '';
                document.getElementById('inspect-notes').value = report.repair_notes || report.engineer_notes || '';

                lucide.createIcons();
            } catch (e) {
                console.error(e);
                document.getElementById('inspect-loading').textContent = 'Error loading hazard details.';
            }
        }

        async function loadRegisteredCrewsForInspect(report) {
            const sel = document.getElementById('inspect-crew');
            const idInput = document.getElementById('inspect-crew-id');
            if (!sel) return;
            try {
                const targetUpazilla = (report.upazilla || '').trim();
                const url = targetUpazilla
                    ? `api/get_crews.php?upazilla=${encodeURIComponent(targetUpazilla)}`
                    : 'api/get_crews.php';
                const resp = await fetch(url);
                const json = await resp.json();
                let crews = json.crews || json.data || [];
                if (targetUpazilla) {
                    crews = crews.filter(c => (c.upazilla || '').trim().toLowerCase() === targetUpazilla.toLowerCase());
                }
                sel.innerHTML = crews.length
                    ? `<option value="">-- Select Crew in ${targetUpazilla || 'Upazilla'} --</option>`
                    : `<option value="">-- No registered crew in ${targetUpazilla || 'this Upazilla'} --</option>`;
                let matched = false;
                crews.forEach((c) => {
                    const label = c.team_name ? `${c.name} (${c.team_name})` : c.name;
                    const opt = document.createElement('option');
                    opt.value = label;
                    opt.dataset.crewId = c.id || '';
                    opt.textContent = `${c.name}${c.upazilla ? ` — ${c.upazilla}` : ''}`;
                    if ((report.assigned_crew_id && report.assigned_crew_id === c.id) ||
                        (report.assigned_crew && report.assigned_crew.toLowerCase().includes((c.name || '').toLowerCase()))) {
                        opt.selected = true;
                        if (idInput) idInput.value = c.id || '';
                        matched = true;
                    }
                    sel.appendChild(opt);
                });
            } catch (e) {
                console.warn('Failed to load crews:', e);
            }
        }

        function onInspectCrewChange(sel) {
            const opt = sel.options[sel.selectedIndex];
            const idInput = document.getElementById('inspect-crew-id');
            if (idInput) idInput.value = opt?.dataset?.crewId || '';
        }

        async function submitInspectForm(e) {
            e.preventDefault();
            const fd = new FormData(e.target);
            const resp = await fetch('api/update_status.php', { method: 'POST', body: fd });
            const res = await resp.json();
            if (res.success) {
                showInspectToast('✓ Action saved successfully');
                loadInspectionReport();
            } else {
                alert(res.error || 'Failed to save action');
            }
        }

        async function inspectUpvote(action) {
            const fd = new FormData();
            fd.append('action', action);
            fd.append('report_id', TARGET_REPORT_ID);
            const resp = await fetch('api/update_status.php', { method: 'POST', body: fd });
            const res = await resp.json();
            if (res.success) {
                showInspectToast(action === 'upvote_confirmation' ? '👍 Confirmation vote recorded' : '🔧 Repair vote recorded');
                loadInspectionReport();
            }
        }

        async function inspectQuickAction(action) {
            if (action === 'false_detection' && !confirm('Mark this detection as a False Detection (rejected)?')) return;
            const fd = new FormData();
            fd.append('action', action);
            fd.append('report_id', TARGET_REPORT_ID);
            fd.append('engineer_notes', document.getElementById('inspect-notes').value.trim());
            fd.append('repair_notes', document.getElementById('inspect-notes').value.trim());
            const resp = await fetch('api/update_status.php', { method: 'POST', body: fd });
            const res = await resp.json();
            if (res.success) {
                showInspectToast(action === 'false_detection' ? 'Marked as False Detection' : '✓ Inspection notes saved');
                loadInspectionReport();
            } else {
                alert(res.error || 'Action failed');
            }
        }

        document.addEventListener('DOMContentLoaded', () => {
            lucide.createIcons();
            loadInspectionReport();
        });
    </script>
</body>
</html>
