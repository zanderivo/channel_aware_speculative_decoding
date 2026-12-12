function make_fig_tau(R)
%MAKE_FIG_TAU  Fig. 7 -- mean tokens per block E[tau] vs Eb/N0, gamma in {1,3,5,7}.
%   (a) QPSK + CRC-16, (b) QPSK + Hamming(7,4) + CRC-16, (c) 16-QAM + CRC-16.
%   Markers: full-link simulation (95% CI).
%   Solid:  Eq. (2) evaluated on the trace, i.e. the renewal recursion over the
%           measured per-position acceptance alpha_t with P_ok from theory.
%   Dotted: Eq. (2) with the i.i.d. closed-form gain at the mean acceptance
%           (the proposal's prediction method).

S = fig_style(); G = R.G; E = G.EbN0dB; Ef = 0:0.25:16;
cases = {2, 1, '(a) QPSK, CRC-16'; 2, 2, '(b) QPSK, Hamming(7,4) + CRC-16'; 3, 1, '(c) 16-QAM, CRC-16'};
fig = S.new(S.page, 1.95);
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
for k = 1:3
    m = cases{k,1}; c = cases{k,2};
    ax = nexttile(tl); hold(ax, 'on'); hl = gobjects(0);
    for gi = 1:numel(G.gammas)
        g = G.gammas(gi); col = S.gColor(gi,:);
        th = theory_link(R.P.mods{m}, R.P.codes{c}, Ef, G.Nf(m,c,gi,1), G.Ntx(m,c,gi,1));
        if m == 3 && c == 1, pok = th.PokSym; else, pok = th.Pok; end
        plot(ax, Ef, tau_theory('renewal', G.alphaT, R.T, g, pok), '-', 'Color', col, 'LineWidth', 0.8);
        plot(ax, Ef, tau_theory('link', tau_theory('gain', G.alphaMean, g), pok), ':', 'Color', col, 'LineWidth', 0.9);
        y = squeeze(G.tau(m,c,gi,:))'; se = squeeze(G.tauSE(m,c,gi,:))';
        hl(gi) = errorbar(ax, E, y, 1.96*se, 'o', 'Color', col, 'MarkerSize', 2.8, ...
            'MarkerFaceColor', col, 'CapSize', 1.5, 'LineWidth', 0.6);
    end
    xlim(ax, [0 16]); ylim(ax, [0.9 4.6]);
    xlabel(ax, 'E_b/N_0 (dB)');
    if k == 1
        ylabel(ax, 'E[\tau] (tokens/block)');
        legend(ax, hl, compose('\\gamma = %d', G.gammas), 'Location', 'northwest', 'Box', 'off', 'NumColumns', 2);
    end
    title(ax, cases{k,3});
    S.axes(ax);
end
S.save(fig, R, 'fig_tau');
end
