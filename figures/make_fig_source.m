function make_fig_source(R)
%MAKE_FIG_SOURCE  Fig. 3 -- draft-source statistics across the 5 complexity tiers.
%   (a) Per-tier complexity ladder (T1 RAG QA -> T5 Open Reasoning):
%       acceptance alpha_0 / alpha_K (K=4) and mean draft entropy H(q) (bits).
%   (b) Per-position acceptance alpha_t vs draft entropy H(q_t), 0.5-bit bins.

S = fig_style(); s = R.Ssrc;
fig = S.new(S.page, 1.95);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% ---- Panel (a): 5-tier complexity & predictability ladder (sorted by H(q)) ----
ax = nexttile(tl); hold(ax, 'on');
ord = s.tierOrder;
x = 1:s.nTiers;
yyaxis(ax, 'left');
h1 = plot(ax, x, s.alpha0Tier(ord), '-o', 'Color', S.modColor(1,:), 'MarkerFaceColor', S.modColor(1,:), 'MarkerSize', 4, 'LineWidth', 1.0);
h2 = plot(ax, x, s.alphaKTier(ord, R.P.K)', '--s', 'Color', S.modColor(2,:), 'MarkerFaceColor', 'none', 'MarkerSize', 4, 'LineWidth', 0.9);
ylabel(ax, 'Acceptance rate \alpha');
ylim(ax, [0.35 1.0]);
ax.YAxis(1).Color = S.modColor(1,:);

yyaxis(ax, 'right');
h3 = plot(ax, x, s.HqTier(ord), '-^', 'Color', S.modColor(3,:), 'MarkerFaceColor', S.modColor(3,:), 'MarkerSize', 4, 'LineWidth', 1.0);
ylabel(ax, 'Draft entropy H(q) (bits)');
ylim(ax, [0 max(5.0, ceil(max(s.HqTier)*1.4))]);
ax.YAxis(2).Color = S.modColor(3,:);

xticks(ax, x);
xticklabels(ax, s.tierShortNames(ord));
xlim(ax, [0.7 s.nTiers + 0.3]);
legend(ax, [h1 h2 h3], {'\alpha_0 (full vocab)', sprintf('\\alpha_K (top-%d)', R.P.K), 'Draft H(q)'}, ...
    'Location', 'northeast', 'Box', 'off', 'FontSize', 5.6);
title(ax, '(a) Complexity ladder (sorted by H(q))');
S.axes(ax);

% ---- Panel (b): alpha_t vs H(q_t) + top-K truncation ----
ax = nexttile(tl); hold(ax, 'on');
ok = s.nBinAll >= 20;
errorbar(ax, s.Hcent(ok), s.aBinAll(ok), 1.96*s.aBinSEAll(ok), '-o', ...
    'Color', S.modColor(1,:), 'MarkerFaceColor', S.modColor(1,:), 'MarkerSize', 3, 'LineWidth', 0.8, 'CapSize', 2);
xlim(ax, [0 6.5]); ylim(ax, [0.15 1.0]);
xlabel(ax, 'Draft entropy H(q_t) (bits)'); ylabel(ax, 'Mean acceptance \alpha_t');
title(ax, sprintf('(b) Acceptance vs draft entropy (r = %.2f)', s.corrHqAlpha));
S.axes(ax);

S.save(fig, R, 'fig_source');
end
