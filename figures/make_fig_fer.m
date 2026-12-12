function make_fig_fer(R)
%MAKE_FIG_FER  Fig. 6 -- frame error rate (CRC-16 discards) at gamma = 5.
%   Markers: full-link simulation with 95% Clopper-Pearson intervals.
%   Lines: 1 - Pok from the exact frame-survival formulas for independent bit
%   errors (solid uncoded, dashed Hamming); dotted: symbol-level 16-QAM
%   prediction 1 - (1 - Ps)^(N/4), exact for the uncoded 16-QAM frame.
%   The first point of each series with zero frame errors in N frames is drawn
%   as its 95% upper bound 3/N (downward triangle).

S = fig_style(); G = R.G; gi = find(G.gammas == R.P.gamma);
E = G.EbN0dB; Ef = 0:0.1:16;
fig = S.new(S.col, 2.4);
ax = axes(fig); hold(ax, 'on');
hl = gobjects(0); lab = {};
dx = [-0.11, 0.11, 0];
msz = [4.0, 3.5, 3.5];
for m = 1:3
    col = S.modColor(m,:);
    for c = 1:2
        nb = squeeze(G.nBlocks(m,c,gi,:))'; nf = squeeze(G.nFail(m,c,gi,:))';
        [ph, ci] = binofit(nf, nb);
        ok = nf > 0;
        th = theory_link(R.P.mods{m}, R.P.codes{c}, Ef, G.Nf(m,c,gi,1), G.Ntx(m,c,gi,1));
        ls = '-'; mf = 'none'; lw = 0.75; if c == 2, ls = '--'; mf = col; lw = 0.6; end
        if m == 1                                           % BPSK and QPSK share one curve
            plot(ax, Ef, 1 - th.Pok, ls, 'Color', [0.30 0.30 0.30], 'LineWidth', 0.85, 'HandleVisibility', 'off');
        elseif m == 3 && c == 1
            plot(ax, Ef, 1 - th.Pok, '-', 'Color', [col 0.45], 'LineWidth', 0.6, 'HandleVisibility', 'off');
            plot(ax, Ef, 1 - th.PokSym, ':', 'Color', col, 'LineWidth', 1.0, 'HandleVisibility', 'off');
        elseif m == 3
            plot(ax, Ef, 1 - th.Pok, ls, 'Color', col, 'LineWidth', 0.85, 'HandleVisibility', 'off');
        end
        hl(end+1) = errorbar(ax, E(ok) + dx(m), ph(ok), ph(ok) - ci(ok,1)', ci(ok,2)' - ph(ok), ...
            S.modMarker{m}, 'Color', col, 'MarkerFaceColor', mf, 'MarkerSize', msz(m), ...
            'CapSize', 2, 'LineWidth', lw); %#ok<AGROW>
        lab{end+1} = sprintf('%s%s', S.modName{m}, repmat(' + Hamming', 1, c == 2)); %#ok<AGROW>
        k0 = find(~ok, 1);
        if ~isempty(k0)
            plot(ax, E(k0) + dx(m), 3 / nb(k0), 'v', 'Color', col, 'MarkerFaceColor', mf, 'MarkerSize', msz(m), 'LineWidth', lw);
        end
    end
end
hl(end+1) = plot(ax, NaN, NaN, 'kv', 'MarkerSize', 3.5, 'LineWidth', 0.6);
lab{end+1} = '0 errors: 95% bound 3/N';
set(ax, 'YScale', 'log'); ylim(ax, [1e-4 1.2]); xlim(ax, [0 16]);
xlabel(ax, 'E_b/N_0 per information bit (dB)'); ylabel(ax, 'Frame error rate (1 - P_{ok})');
legend(ax, hl, lab, 'Location', 'southwest', 'Box', 'off', 'FontSize', 5.5);
title(ax, sprintf('Frame Error Rate (\\gamma = %d, N_f = %d b)', R.P.gamma, G.Nf(1,1,gi,1)));
S.axes(ax);
S.save(fig, R, 'fig_fer');
end
