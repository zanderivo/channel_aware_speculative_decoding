function make_fig_ber(R)
%MAKE_FIG_BER  Fig. 5 -- BER vs Eb/N0 per information bit, all six links.
%   Markers: MATLAB link-only simulation with 95% Clopper-Pearson intervals
%   (open: uncoded, filled: Hamming(7,4), information bits after decoding).
%   Lines: exact theory (berawgn; Hamming(7,4): enumeration of all 128 error
%   patterns through the simulated syndrome decoder). Crosses: Simulink (V7).
%   Points with zero errors in N bits are drawn as their 95% upper bound 3/N
%   (downward triangle), for the first such point of each series; every
%   higher-SNR point of that series also had zero errors.

S = fig_style(); B = R.Sber; X = R.X;
fig = S.new(S.col, 2.55);
ax = axes(fig); hold(ax, 'on');
hl = gobjects(0); lab = {};
dx = [-0.11, 0.11, 0];
msz = [4.0, 3.5, 3.5];
for m = 1:3
    col = S.modColor(m,:);
    for c = 1:2
        y = squeeze(B.ber(m,c,:))'; ne = squeeze(B.errs(m,c,:))'; nb = squeeze(B.bits(m,c,:))';
        lo = squeeze(B.berLo(m,c,:))'; hi = squeeze(B.berHi(m,c,:))';
        ok = ne > 0;
        th = squeeze(B.thPb(m,c,:))';
        ls = '-'; if c == 2, ls = '--'; end
        if m == 1                                           % BPSK and QPSK theory coincide
            plot(ax, B.Efine, th, ls, 'Color', [0.30 0.30 0.30], 'LineWidth', 0.85, 'HandleVisibility', 'off');
        elseif m == 3
            plot(ax, B.Efine, th, ls, 'Color', col, 'LineWidth', 0.85, 'HandleVisibility', 'off');
        end
        mf = 'none'; lw = 0.75; if c == 2, mf = col; lw = 0.6; end
        hl(end+1) = errorbar(ax, B.EbN0dB(ok) + dx(m), y(ok), y(ok) - lo(ok), hi(ok) - y(ok), S.modMarker{m}, ...
            'Color', col, 'MarkerFaceColor', mf, 'MarkerSize', msz(m), 'LineWidth', lw, 'CapSize', 1.5); %#ok<AGROW>
        lab{end+1} = sprintf('%s%s', S.modName{m}, repmat(' + Hamming', 1, c == 2)); %#ok<AGROW>
        k0 = find(~ok & B.EbN0dB > 0, 1);                   % first zero-error point
        if ~isempty(k0)
            plot(ax, B.EbN0dB(k0) + dx(m), 3 / nb(k0), 'v', 'Color', col, 'MarkerFaceColor', mf, ...
                'MarkerSize', msz(m), 'LineWidth', lw);
        end
    end
    hx = plot(ax, X.EbN0dB, X.ber(m,:), 'x', 'Color', 'k', 'MarkerSize', 4.5, 'LineWidth', 0.7);
end
hl(end+1) = hx; lab{end+1} = 'Simulink (uncoded)';
hl(end+1) = plot(ax, NaN, NaN, 'kv', 'MarkerSize', 3.5, 'LineWidth', 0.6);
lab{end+1} = '0 errors: 95% bound 3/N';
set(ax, 'YScale', 'log'); ylim(ax, [1e-7 0.5]); xlim(ax, [0 16]);
xlabel(ax, 'E_b/N_0 per information bit (dB)'); ylabel(ax, 'Bit error rate');
legend(ax, hl, lab, 'Location', 'southwest', 'Box', 'off', 'FontSize', 5.5, 'NumColumns', 1);
title(ax, 'Bit Error Rate over AWGN');
S.axes(ax);
S.save(fig, R, 'fig_ber');
end
