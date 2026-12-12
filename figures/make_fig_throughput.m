function make_fig_throughput(R)
%MAKE_FIG_THROUGHPUT  Fig. 8 -- throughput, per-tier speedup, and optimal lookahead.
%   (a) Locally measured SmolLM2-135M/1.7B throughput Theta at gamma*(Eb/N0)
%       for WAN (20 ms RTT) and cloud-only baselines.
%   (b) Per-tier throughput speedup (Theta / Theta_0) across Tiers T1..T5 at
%       clean channel (12 dB) and mid-SNR (6 dB, QPSK uncoded vs Hamming).
%   (c) Throughput-optimal lookahead gamma* vs Eb/N0 under measured WAN timing.

S = fig_style(); H = R.Sthr; E = H.EbN0dB;
fig = S.new(S.page, 2.05);
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');

% ---- Panel (a): Measured WAN throughput vs Eb/N0 ----
ax = nexttile(tl); hold(ax, 'on'); hl = gobjects(0); lab = {};
pf = 1; % WAN (Trtt = 20 ms)
dx = [-0.08, 0.08, 0];
for m = 1:3
    for c = 1:2
        col = S.modColor(m,:); ls = '-'; mf = 'none'; if c == 2, ls = '--'; mf = col; end
        plot(ax, E, squeeze(H.thetaBestTh(pf,m,c,:)), ls, 'Color', col, 'LineWidth', 0.8, 'HandleVisibility', 'off');
        hl(end+1) = plot(ax, E + dx(m), squeeze(H.thetaBest(pf,m,c,:)), S.modMarker{m}, 'Color', col, ...
            'MarkerFaceColor', mf, 'MarkerSize', 2.8); %#ok<AGROW>
        lab{end+1} = sprintf('%s%s', S.modName{m}, repmat(' + Ham.', 1, c == 2)); %#ok<AGROW>
    end
end
yline(ax, H.theta0, 'k-.', 'LineWidth', 0.8);
yline(ax, H.theta0RTT(1), 'k:', 'LineWidth', 0.8);
xlim(ax, [0 16]); ylim(ax, [8 35]);
xlabel(ax, 'E_b/N_0 (dB)'); ylabel(ax, '\Theta at \gamma^* (tokens/s)');
legend(ax, hl, lab, 'Location', 'northwest', 'Box', 'off', 'FontSize', 4.8, 'NumColumns', 2);
text(ax, 15.7, H.theta0 + 1.0, sprintf('streaming %.1f tok/s', H.theta0), 'FontSize', 5.0, 'HorizontalAlignment', 'right');
text(ax, 15.7, H.theta0RTT(1) - 1.2, sprintf('RTT/tok %.1f tok/s', H.theta0RTT(1)), 'FontSize', 5.0, 'HorizontalAlignment', 'right');
title(ax, sprintf('(a) Measured throughput (T_q=%.1f ms)', 1e3*H.Tq(1)));
S.axes(ax);

% ---- Panel (b): Per-tier throughput speedup (sorted by ascending H(q)) ----
ax = nexttile(tl); hold(ax, 'on');
ord = R.Ssrc.tierOrder;
x = 1:H.nTiers;
eClean = find(E == 12); eMid = find(E == 6);
spClean = squeeze(H.tierSpeedup(1, ord, 1, eClean));
spMidU  = squeeze(H.tierSpeedup(1, ord, 1, eMid));
spMidH  = squeeze(H.tierSpeedup(1, ord, 2, eMid));
spMec   = squeeze(H.tierSpeedup(2, ord, 1, eClean));
hb = bar(ax, x, [spMec(:), spClean(:), spMidH(:), spMidU(:)], 'grouped');
cols = [S.modColor(1,:); S.modColor(2,:); S.modColor(3,:); [0.55 0.55 0.55]];
for k = 1:numel(hb), hb(k).FaceColor = cols(k,:); hb(k).EdgeColor = 'none'; end
hline = yline(ax, 1.0, 'k--', 'LineWidth', 0.8);
xticks(ax, x);
xticklabels(ax, R.Ssrc.tierShortNames(ord));
xlabel(ax, 'Workload (lowest H(q) \rightarrow highest)');
ylabel(ax, 'Speedup \Theta / \Theta_0');
ylim(ax, [0 max(3.6, ceil(max([spMec(:); spClean(:)])*1.28*10)/10)]);
legend(ax, [hb, hline], {'MEC 5ms, 12dB', 'WAN 20ms, 12dB', 'WAN 6dB +Ham', 'WAN 6dB uncod', '1.0x break-even'}, ...
    'Location', 'northeast', 'Box', 'off', 'FontSize', 4.8);
title(ax, '(b) Speedup across complexity ladder');
S.axes(ax);

% ---- Panel (c): Optimal lookahead gamma* vs Eb/N0 (measured WAN) ----
ax = nexttile(tl); hold(ax, 'on'); hl = gobjects(0); lab = {}; k = 0;
off = [-0.27 -0.09 0.09 0.27];
for m = [2 3]
    for c = 1:2
        k = k + 1; col = S.modColor(m,:); ls = '-'; mf = 'none'; if c == 2, ls = '--'; mf = col; end
        stairs(ax, E - 0.5, squeeze(H.gammaStarTh(1,m,c,:)) + off(k), ls, 'Color', col, 'LineWidth', 0.8, 'HandleVisibility', 'off');
        hl(end+1) = plot(ax, E, squeeze(H.gammaStar(1,m,c,:)) + off(k), S.modMarker{m}, 'Color', col, ...
            'MarkerFaceColor', mf, 'MarkerSize', 2.6); %#ok<AGROW>
        lab{end+1} = sprintf('%s%s', S.modName{m}, repmat(' + Ham.', 1, c == 2)); %#ok<AGROW>
    end
end
xlim(ax, [0 16]); ylim(ax, [0 8.2]); yticks(ax, R.P.gammaSweep);
xlabel(ax, 'E_b/N_0 (dB)'); ylabel(ax, 'Optimal lookahead \gamma^*');
legend(ax, hl, lab, 'Location', 'northwest', 'Box', 'off', 'FontSize', 5.0, 'NumColumns', 2);
title(ax, '(c) Optimal \gamma^* (WAN, measured)');
S.axes(ax);

S.save(fig, R, 'fig_throughput');
end
