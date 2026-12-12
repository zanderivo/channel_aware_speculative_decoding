%DEMO  Live demonstration (about 1 minute): recomputes key results from scratch.
%
%   Run from the project root after `main` has been run once (it compares
%   against results/grid.mat). Nothing is loaded from cache except the model
%   trace and, for comparison only, the paper's stored grid.
%
%   1. One real frame through the link: frame bits, scrambler, QPSK and 16-QAM
%      constellations at 8 dB, CRC check.
%   2. Link-only BER of QPSK (random bits) vs the exact theory, 0-10 dB.
%   3. Full-link E[tau] (Algorithm 1) for QPSK at gamma = 3 and 5, uncoded and
%      Hamming(7,4), recomputed now. Because rng(42) is reset for every
%      configuration, the values equal the paper's (results/grid.mat) exactly.

root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'config'), fullfile(root, 'figures'));
addpath(genpath(fullfile(root, 'src')));
P = params(); T = load_trace(P.trace);
D = quantize_draft(T, P.K, P.nb, P.law, P.mu);
crcCfg = crcConfig('Polynomial', P.crcPoly);
fprintf('Trace: %d positions, 50 prompts. Draft top-%d, %d-bit %s PCM.\n', T.N, P.K, P.nb, P.law);

% ---- 1. one real frame (gamma = 5) ----
rng(P.seed, 'twister');
rows = (1:5)'; cq = cumsum(D.qhat(rows,:), 2);
s = min(1 + sum(rand(5,1) > cq, 2), P.K);
f = build_frame(D, rows, s, 5, P, crcCfg);
fprintf('\n1) Frame: %d bits (16 header + 5 x 96 payload + 16 CRC), %.1f%% ones before scrambling, %.1f%% after.\n', ...
    numel(f), 100*mean(f), 100*mean(scramble(f)));
fig = figure('Name', 'Demo: one frame at Eb/N0 = 8 dB', 'Color', 'w', 'Position', [80 80 900 420]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact');
for k = 1:2
    mods = {'QPSK', '16QAM'}; r = [2 4];
    [x, nPad] = channel_encode(f, 'none', r(k));
    tx = modulate(scramble(x), mods{k});
    rx = awgn_ebn0(tx, 8, r(k), 1);
    fh = channel_decode(scramble(demodulate(rx, mods{k})), 'none', nPad);
    [~, err] = crcDetect(fh, crcCfg);
    if ~err
        [gRx, ~, ~, ~, syncOk] = parse_frame(fh, P.K, P.nb, P.law, P.mu, P);
        assert(syncOk && gRx == 5, 'Frame parser mismatch');
    end
    ax = nexttile(tl);
    plot(ax, real(rx), imag(rx), '.', 'MarkerSize', 6); hold(ax, 'on');
    plot(ax, real(tx), imag(tx), 'r+', 'MarkerSize', 9, 'LineWidth', 1.2);
    axis(ax, 'equal'); grid(ax, 'on'); xlabel(ax, 'In-phase'); ylabel(ax, 'Quadrature');
    st = 'passed'; if err, st = 'FAILED (frame discarded)'; end
    title(ax, sprintf('%s at 8 dB: %d bit errors, CRC %s', mods{k}, sum(fh ~= f), st));
    fprintf('   %-5s 8 dB: %d bit errors in %d bits, CRC %s\n', mods{k}, sum(fh ~= f), numel(f), st);
end

% ---- 2. link-only BER, QPSK ----
fprintf('\n2) Link-only BER, QPSK, random bits, 10^6 bits per point:\n');
E = 0:2:10; ber = zeros(size(E));
for i = 1:numel(E)
    rng(P.seed, 'twister');
    u = randi([0 1], 1e6, 1);
    y = scramble(demodulate(awgn_ebn0(modulate(scramble(u), 'QPSK'), E(i), 2, 1), 'QPSK'));
    ber(i) = mean(y ~= u);
end
th = theory_link('QPSK', 'none', 0:0.1:10, 512, 512);
for i = 1:numel(E)
    fprintf('   %2d dB: simulated %.3e, theory Q(sqrt(2Eb/N0)) %.3e\n', E(i), ber(i), berawgn(E(i), 'psk', 4, 'nondiff'));
end
fig2 = figure('Name', 'Demo: QPSK BER', 'Color', 'w');
semilogy(0:0.1:10, th.Pb, 'k-', E(ber > 0), ber(ber > 0), 'rs', 'MarkerFaceColor', 'r'); grid on;
xlabel('E_b/N_0 (dB)'); ylabel('Bit error rate'); legend('Theory', 'Simulation', 'Location', 'southwest');
title('QPSK over AWGN');

% ---- 3. full-link E[tau], recomputed ----
fprintf('\n3) Full-link E[tau] (Algorithm 1), recomputed now vs the paper (results/grid.mat):\n');
G = load(fullfile(P.results, 'grid.mat'), 'G'); G = G.G;
cases = {3, 'none', 6; 5, 'none', 6; 5, 'hamming', 6; 5, 'none', 8; 5, 'none', 10};
fprintf('   %-24s %8s %8s %8s\n', 'configuration', 'now', 'paper', 'theory');
for k = 1:size(cases, 1)
    g = cases{k,1}; code = cases{k,2}; e = cases{k,3};
    c = struct('gamma', g, 'mod', 'QPSK', 'code', code, 'EbN0dB', e);
    tic; Rk = run_link(T, D, c, P); dt = toc;
    gi = G.gammas == g; ci = strcmp(G.codes, code); ei = G.EbN0dB == e;
    thk = theory_link('QPSK', code, e, Rk.Nf, Rk.Ntx);
    pred = tau_theory('renewal', D.alpha, T, g, thk.Pok);
    fprintf('   QPSK %-7s gamma=%d %2d dB %8.3f %8.3f %8.3f   (%d blocks, %.1f s)\n', code, g, e, ...
        Rk.tau, G.tau(2, ci, gi, ei), pred, Rk.nBlocks, dt);
end

% ---- 4. 5-tier complexity & speedup summary ----
fprintf('\n4) Complexity ladder (sorted by ascending H(q)) and locally measured throughput speedup:\n');
Ssrc = analyze_source(T, P);
H = load(fullfile(P.results, 'throughput.mat'), 'Sthr'); H = H.Sthr;
e12 = find(H.EbN0dB == 12);
fprintf('   %-18s %7s %7s %10s %10s\n', 'Workload', 'H(q)', 'alpha0', 'WAN 12dB', 'MEC 12dB');
for tr = Ssrc.tierOrder
    fprintf('   %-18s %7.2f %7.3f %8.2fx %9.2fx\n', Ssrc.tierNames{tr}, ...
        Ssrc.HqTier(tr), Ssrc.alpha0Tier(tr), H.tierSpeedup(1,tr,1,e12), H.tierSpeedup(2,tr,1,e12));
end
fprintf('\nDone. The "now" column equals the paper column because every configuration is seeded with rng(%d).\n', P.seed);
