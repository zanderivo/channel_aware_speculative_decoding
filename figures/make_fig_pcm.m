function make_fig_pcm(R)
%MAKE_FIG_PCM  Fig. 4 -- formatting of the draft probabilities (figure*).
%   (a) SQNR vs n_b: measured uniform and mu-law, with the sine reference,
%       the signal-power uniform prediction and the mu-law predictions.
%   (b) acceptance alpha(n_b) relative to the unquantized top-4 value alpha_K.
%   (c) full-link E[tau] vs n_b (QPSK, CRC-16, gamma = 5) at two Eb/N0 values,
%       simulation (markers) vs Eq. (2) (lines).

S = fig_style(); s = R.Spcm; n = R.Snb; c = S.lawColor;
fig = S.new(S.page, 1.85);
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');

ax = nexttile(tl); hold(ax, 'on');
h(1) = plot(ax, s.nb, s.sqnr(1,:), 'o', 'Color', c(1,:), 'MarkerFaceColor', c(1,:), 'MarkerSize', 3.5);
h(2) = plot(ax, s.nb, s.sqnr(2,:), 's', 'Color', c(2,:), 'MarkerFaceColor', c(2,:), 'MarkerSize', 3.5);
h(3) = plot(ax, s.nb, s.thSine, 'k-', 'LineWidth', 0.8);
h(4) = plot(ax, s.nb, s.thUniform, '--', 'Color', c(1,:), 'LineWidth', 0.8);
h(5) = plot(ax, s.nb, s.thMuStat, '--', 'Color', c(2,:), 'LineWidth', 0.8);
h(6) = plot(ax, s.nb, s.thMuClassic, ':', 'Color', c(2,:), 'LineWidth', 0.9);
xlabel(ax, 'PCM bits per probability, n_b'); ylabel(ax, 'SQNR (dB)');
legend(ax, h, {'uniform (sim.)', '\mu-law (sim.)', '6.02n_b+1.76 (sine)', ...
    'uniform, E[x^2]/(\Delta^2/12)', '\mu-law (signal stats)', '\mu-law (6.02n_b-10.1)'}, ...
    'Location', 'northwest', 'Box', 'off', 'FontSize', 4.8);
xlim(ax, [1.5 8.5]); xticks(ax, s.nb); ylim(ax, [0 92]);
title(ax, '(a) Quantizer SQNR');
S.axes(ax);

ax = nexttile(tl); hold(ax, 'on');
plot(ax, s.nb, s.alpha(1,:) / s.alphaK, '-o', 'Color', c(1,:), 'MarkerFaceColor', c(1,:), 'MarkerSize', 3.5, 'LineWidth', 0.9);
plot(ax, s.nb, s.alpha(2,:) / s.alphaK, '-s', 'Color', c(2,:), 'MarkerFaceColor', c(2,:), 'MarkerSize', 3.5, 'LineWidth', 0.9);
yline(ax, 1, 'k:'); yline(ax, 0.99, 'k--', '99%', 'FontSize', 5.5, 'LabelHorizontalAlignment', 'right', 'LabelVerticalAlignment', 'bottom');
xlabel(ax, 'PCM bits per probability, n_b'); ylabel(ax, '\alpha(n_b) / \alpha_K');
legend(ax, {'uniform', '\mu-law'}, 'Location', 'southeast', 'Box', 'off');
xlim(ax, [1.5 8.5]); xticks(ax, s.nb); ylim(ax, [0.79 1.035]); yticks(ax, [0.80 0.85 0.90 0.95 1.00]);
title(ax, sprintf('(b) Acceptance, \\alpha_K = %.3f (K = 4)', s.alphaK));
S.axes(ax);

ax = nexttile(tl); hold(ax, 'on');
eSel = find(ismember(n.EbN0dB, [6 10]));
ls = {'-', '--'}; hh = gobjects(0); lab = {};
for l = 1:2
    for k = 1:numel(eSel)
        e = eSel(k);
        hh(end+1) = errorbar(ax, n.nb, squeeze(n.tau(l,:,e)), 1.96*squeeze(n.tauSE(l,:,e)), S.modMarker{l}, ...
            'Color', c(l,:), 'MarkerSize', 3.5, 'MarkerFaceColor', c(l,:), 'CapSize', 2, 'LineWidth', 0.7); %#ok<AGROW>
        plot(ax, n.nb, squeeze(n.tauTh(l,:,e)), ls{k}, 'Color', c(l,:), 'LineWidth', 0.8);
        lab{end+1} = sprintf('%s, %d dB', strrep(strrep(R.P.laws{l}, 'mulaw', '\mu-law'), 'uniform', 'uni'), n.EbN0dB(e)); %#ok<AGROW>
    end
end
xlabel(ax, 'PCM bits per probability, n_b'); ylabel(ax, 'E[\tau] (tokens/block)');
legend(ax, hh, lab, 'Location', 'northwest', 'Box', 'off', 'FontSize', 5.0, 'NumColumns', 2);
xlim(ax, [1.5 8.5]); xticks(ax, s.nb); ylim(ax, [1.2 4.6]);
title(ax, '(c) Full-link E[\tau] (QPSK, \gamma = 5)');
S.axes(ax);
S.save(fig, R, 'fig_pcm');
end
