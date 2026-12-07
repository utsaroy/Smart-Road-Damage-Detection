/**
 * Shared Upazilla Pothole Records vs Repaired Potholes Chart (X/Y Axis Line Graph)
 * - X-axis: Date (DD/MM/YYYY) arranged vertically
 * - Y-axis: Number of pothole records (Reported vs Repaired per day)
 * - Dynamic across data changes and filters for both Authority and Crew dashboards
 */

(function () {
    function toIsoDate(val) {
        if (!val) return null;
        const s = String(val).trim();
        const m = s.match(/^(\d{4}-\d{2}-\d{2})/);
        if (m) return m[1];
        const d = new Date(s);
        if (isNaN(d.getTime())) return null;
        return d.toISOString().slice(0, 10);
    }

    function formatDisplayDate(iso) {
        if (!iso || !/^\d{4}-\d{2}-\d{2}$/.test(iso)) return iso || '';
        const [y, m, d] = iso.split('-');
        return `${d}/${m}/${y}`;
    }

    function buildDailySeries(reports) {
        const dayMap = {};
        const repairedStatuses = new Set(['resolved', 'verified', 'verified_repaired', 'repair_submitted']);

        (reports || []).forEach((r) => {
            const repIso = toIsoDate(r.reported_at || r.created_at);
            if (repIso) {
                if (!dayMap[repIso]) dayMap[repIso] = { reported: 0, repaired: 0 };
                dayMap[repIso].reported += 1;
            }

            const st = (r.status || '').toLowerCase();
            if (repairedStatuses.has(st)) {
                const doneIso = toIsoDate(r.repair_completed_at || r.verified_at || r.updated_at || r.reported_at);
                if (doneIso) {
                    if (!dayMap[doneIso]) dayMap[doneIso] = { reported: 0, repaired: 0 };
                    dayMap[doneIso].repaired += 1;
                }
            }
        });

        const sortedDates = Object.keys(dayMap).sort();
        return sortedDates.map((iso) => ({
            iso,
            label: formatDisplayDate(iso),
            reported: dayMap[iso].reported,
            repaired: dayMap[iso].repaired
        }));
    }

    window.renderUpazillaDensityWaveChart = function (containerId, reports, upazillaName, totalAllCount) {
        const container = document.getElementById(containerId);
        if (!container) return;

        const isBn = (typeof currentAppLang !== 'undefined' && currentAppLang === 'bn')
            || localStorage.getItem('sorok_lang') === 'bn'
            || document.documentElement.lang === 'bn';
        const fmtNum = (n) => (isBn && typeof formatNumber === 'function' ? formatNumber(n) : String(n));
        const fmtDate = (d) => (isBn && typeof formatNumber === 'function' ? formatNumber(d) : String(d));

        const upzText = upazillaName && upazillaName !== 'all'
            ? (typeof translateGeoName === 'function' ? translateGeoName(upazillaName) : upazillaName)
            : (isBn ? 'সমগ্র অঞ্চল' : 'All Upazillas');

        const series = buildDailySeries(reports);

        const titleText = isBn
            ? `${upzText} — দৈনিক গর্তের রেকর্ড বনাম মেরামত`
            : `${upzText} — Daily Pothole Records vs Repaired`;
        const legendReported = isBn ? 'নতুন গর্তের রেকর্ড (প্রতিদিন)' : 'Pothole Records / Day';
        const legendRepaired = isBn ? 'মেরামত সম্পন্ন (প্রতিদিন)' : 'Repaired Potholes / Day';
        const yAxisLabel = isBn ? 'রেকর্ড সংখ্যা' : 'No. of Potholes';

        if (series.length === 0) {
            container.innerHTML = `
                <div class="bg-white rounded-2xl border border-slate-200/90 p-5 shadow-2xs text-center">
                    <div class="text-sm font-bold text-slate-800 mb-1">${titleText}</div>
                    <div class="text-xs text-slate-400 py-8">${isBn ? 'এই ফিল্টারে কোন দৈনিক রেকর্ড পাওয়া যায়নি।' : 'No daily pothole records available for this selection.'}</div>
                </div>
            `;
            return;
        }

        const totalReported = series.reduce((s, d) => s + d.reported, 0);
        const totalRepaired = series.reduce((s, d) => s + d.repaired, 0);
        const repairRate = totalReported > 0 ? Math.round((totalRepaired / totalReported) * 100) : 0;
        const countryTotal = (typeof totalAllCount === 'number' && totalAllCount > 0) ? totalAllCount : totalReported;
        const densityRatio = countryTotal > 0 ? Math.round((totalReported / countryTotal) * 1000) / 10 : 0;

        // SVG dimensions with generous bottom margin for vertical DD/MM/YYYY labels
        const isAuthChart = containerId === 'auth-upazilla-density-wave';
        const width = isAuthChart ? 980 : 860;
        const height = 285;
        const padLeft = 54;
        const padRight = 28;
        const padTop = 20;
        const padBottom = 82;
        const plotW = width - padLeft - padRight;
        const plotH = height - padTop - padBottom;

        const rawMax = Math.max(1, ...series.map((d) => Math.max(d.reported, d.repaired)));
        const tickCount = 5;
        const step = Math.max(1, Math.ceil(rawMax / tickCount));
        const yMax = step * tickCount;

        const n = series.length;
        const getX = (idx) => (n === 1 ? padLeft + plotW / 2 : padLeft + (idx / (n - 1)) * plotW);
        const getY = (val) => padTop + (1 - val / yMax) * plotH;

        const repPts = series.map((d, i) => ({ x: getX(i), y: getY(d.reported), val: d.reported, label: d.label }));
        const donePts = series.map((d, i) => ({ x: getX(i), y: getY(d.repaired), val: d.repaired, label: d.label }));

        const repLine = repPts.map((p) => `${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ');
        const doneLine = donePts.map((p) => `${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ');

        // Horizontal grid lines + Y-axis labels
        const yTicks = [];
        for (let v = 0; v <= yMax; v += step) {
            yTicks.push(v);
        }

        const gridSvg = yTicks.map((v) => {
            const y = getY(v).toFixed(1);
            return `
                <line x1="${padLeft}" y1="${y}" x2="${width - padRight}" y2="${y}" stroke="#e2e8f0" stroke-width="1" />
                <text x="${padLeft - 10}" y="${Number(y) + 4}" text-anchor="end" fill="#64748b" font-size="11" font-weight="600">${fmtNum(v)}</text>
            `;
        }).join('');

        // Vertical X-axis date labels (DD/MM/YYYY rotated -90deg)
        const xTicksSvg = series.map((d, i) => {
            const x = getX(i).toFixed(1);
            const yBase = padTop + plotH;
            return `
                <line x1="${x}" y1="${yBase}" x2="${x}" y2="${yBase + 5}" stroke="#cbd5e1" stroke-width="1" />
                <text x="${x}" y="${yBase + 14}" transform="rotate(-90 ${x} ${yBase + 14})"
                      text-anchor="end" dominant-baseline="middle" fill="#475569" font-size="11" font-weight="600" font-family="monospace">${fmtDate(d.label)}</text>
            `;
        }).join('');

        // Markers: Pink squares for Reported, Purple circles for Repaired
        const repMarkers = repPts.map((p, i) => `
            <rect x="${(p.x - 4.5).toFixed(1)}" y="${(p.y - 4.5).toFixed(1)}" width="9" height="9" rx="1.5"
                  fill="#ec4899" stroke="#ffffff" stroke-width="1.5" class="cursor-pointer" data-xy-idx="${i}" />
        `).join('');

        const doneMarkers = donePts.map((p, i) => `
            <circle cx="${p.x.toFixed(1)}" cy="${p.y.toFixed(1)}" r="5"
                    fill="#7c3aed" stroke="#ffffff" stroke-width="1.5" class="cursor-pointer" data-xy-idx="${i}" />
        `).join('');

        const hoverColumns = series.map((d, i) => {
            const x = getX(i);
            return `
                <rect x="${(x - 16).toFixed(1)}" y="${padTop}" width="32" height="${plotH}" fill="transparent"
                      class="cursor-pointer" data-xy-idx="${i}" />
            `;
        }).join('');

        container.innerHTML = `
            <div class="relative bg-white rounded-2xl border border-slate-200/90 p-3.5 sm:p-4 shadow-2xs select-none">
                <div class="flex flex-wrap items-center justify-between gap-2 mb-2">
                    <div>
                        <h4 class="text-sm sm:text-base font-bold text-slate-900">${titleText}</h4>
                        <p class="text-xs text-slate-500">${isBn ? 'তারিখ অনুযায়ী গর্ত শনাক্তকরণ ও মেরামতের তুলনামূলক চিত্র' : 'Daily reported pothole records vs completed repairs'}</p>
                    </div>
                    <div id="${containerId}-tooltip" class="hidden bg-slate-900 text-white text-xs rounded-xl px-3 py-1.5 font-medium shadow-md"></div>
                </div>

                <div class="relative w-full overflow-x-auto">
                    <svg viewBox="0 0 ${width} ${height}" class="w-full min-w-[520px] ${isAuthChart ? 'h-56 sm:h-64' : 'h-52 sm:h-60'}">
                        <!-- Y-axis title -->
                        <text x="16" y="${padTop + plotH / 2}" transform="rotate(-90 16 ${padTop + plotH / 2})"
                              text-anchor="middle" fill="#64748b" font-size="11" font-weight="700">${yAxisLabel}</text>

                        <!-- Grid + Y-axis labels -->
                        ${gridSvg}

                        <!-- Axes -->
                        <line x1="${padLeft}" y1="${padTop}" x2="${padLeft}" y2="${padTop + plotH}" stroke="#94a3b8" stroke-width="1.5" />
                        <line x1="${padLeft}" y1="${padTop + plotH}" x2="${width - padRight}" y2="${padTop + plotH}" stroke="#94a3b8" stroke-width="1.5" />

                        <!-- Vertical Date Labels -->
                        ${xTicksSvg}

                        <!-- Lines -->
                        ${n > 1 ? `
                            <polyline fill="none" stroke="#ec4899" stroke-width="2.75" stroke-linejoin="round" stroke-linecap="round" points="${repLine}" />
                            <polyline fill="none" stroke="#7c3aed" stroke-width="2.75" stroke-linejoin="round" stroke-linecap="round" points="${doneLine}" />
                        ` : ''}

                        <!-- Data Point Markers -->
                        ${doneMarkers}
                        ${repMarkers}

                        <!-- Hover Hit Areas -->
                        ${hoverColumns}
                    </svg>
                </div>

                <!-- Bottom Bar: Legend (Left) + Summary Stats (Right) -->
                <div class="flex flex-wrap items-center justify-between gap-4 pt-3 mt-1 border-t border-slate-100">
                    <div class="flex flex-wrap items-center gap-5 text-xs sm:text-sm text-slate-700 font-medium">
                        <span class="inline-flex items-center gap-2">
                            <span class="w-3 h-3 rounded-xs bg-[#ec4899] inline-block"></span>
                            <span>${legendReported}: <strong>${fmtNum(totalReported)}</strong></span>
                        </span>
                        <span class="inline-flex items-center gap-2">
                            <span class="w-3 h-3 rounded-full bg-[#7c3aed] inline-block"></span>
                            <span>${legendRepaired}: <strong>${fmtNum(totalRepaired)}</strong></span>
                        </span>
                    </div>

                    <div class="flex items-center gap-5 text-right">
                        <div>
                            <span class="text-xl sm:text-2xl font-black text-rose-600">${fmtNum(densityRatio)}%</span>
                            <span class="text-xs text-slate-500 font-medium ml-1">${isBn ? 'ঘনত্বের হার' : 'Density Ratio'}</span>
                        </div>
                        <div class="h-5 w-px bg-slate-200"></div>
                        <div>
                            <span class="text-xl sm:text-2xl font-black text-slate-900">${fmtNum(repairRate)}%</span>
                            <span class="text-xs text-slate-500 font-medium ml-1">${isBn ? 'মেরামত হার' : 'Repair Rate'}</span>
                        </div>
                    </div>
                </div>
            </div>
        `;

        const tooltip = document.getElementById(`${containerId}-tooltip`);
        container.querySelectorAll('[data-xy-idx]').forEach((el) => {
            el.addEventListener('mouseenter', () => {
                const idx = parseInt(el.getAttribute('data-xy-idx'), 10);
                const item = series[idx];
                if (!item || !tooltip) return;
                tooltip.classList.remove('hidden');
                tooltip.innerHTML = isBn
                    ? `📅 ${fmtDate(item.label)} &bull; শনাক্ত: <strong>${fmtNum(item.reported)}</strong> &bull; মেরামত: <strong>${fmtNum(item.repaired)}</strong>`
                    : `📅 ${item.label} &bull; Reported: <strong>${item.reported}</strong> &bull; Repaired: <strong>${item.repaired}</strong>`;
            });
            el.addEventListener('mouseleave', () => {
                if (tooltip) tooltip.classList.add('hidden');
            });
        });
    };
})();
