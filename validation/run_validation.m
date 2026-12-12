function V = run_validation(T, P, B, G)
%RUN_VALIDATION  Block-level validation checks V1-V6 (V7 is the Simulink check).
%   V = run_validation(T, P, B, G)   B = BER sweep, G = link grid results.
%   Each check prints PASS/FAIL with the measured value.

rng(P.seed, 'twister');
crcCfg = crcConfig('Polynomial', P.crcPoly);

% ---- V1: PCM quantizer noise ----
% Gate: input uniform on [0,1], for which the quantization error is exactly
% uniform on +-Delta/2, so SQNR = 10log10(var(x) / (Delta^2/12)) = 6.02 n_b dB.
% Reported (not gated): full-scale sine vs the textbook 6.02 n_b + 1.76 dB.
xu = rand(1e6, 1);
t = (0:1e6-1)'; xs = 0.5 + 0.5*sin(2*pi*t*0.1234567);     % spans [0,1] = full scale
for i = 1:numel(P.nbSweep)
    nb = P.nbSweep(i);
    [~, xr] = pcm_quantize(xu, nb, 'uniform', P.mu);
    V.V1.sqnrU(i) = 10*log10(var(xu) / mean((xu - xr).^2));
    [~, xr] = pcm_quantize(xs, nb, 'uniform', P.mu);
    V.V1.sqnr(i) = 10*log10(var(xs) / mean((xs - xr).^2));
end
V.V1.theoryU = 10*log10(2.^(2*P.nbSweep));                 % 6.02 n_b
V.V1.theory = 6.02*P.nbSweep + 1.76;
V.V1.dev = V.V1.sqnr - V.V1.theory;
V.V1.maxDev = max(abs(V.V1.sqnrU - V.V1.theoryU));
V.V1.pass = V.V1.maxDev <= 0.1;
report('V1 PCM quantizer', V.V1.pass, sprintf('uniform input: max |SQNR - 6.02n_b| = %.3f dB; full-scale sine minus (6.02n_b+1.76) = %s dB', ...
    V.V1.maxDev, mat2str(V.V1.dev, 2)));

% ---- V2: uncoded BER vs berawgn (points with >= 100 errors) ----
inCI = []; for m = 1:numel(P.mods)
    th = theory_link(P.mods{m}, 'none', B.EbN0dB, 512, 512);
    sel = squeeze(B.errs(m,1,:))' >= 100;
    lo = squeeze(B.berLo(m,1,:))'; hi = squeeze(B.berHi(m,1,:))';
    inCI = [inCI, th.Pb(sel) >= lo(sel) & th.Pb(sel) <= hi(sel)]; %#ok<AGROW>
end
V.V2.nPoints = numel(inCI); V.V2.nInside = sum(inCI);
V.V2.pass = V.V2.nInside >= 0.9 * V.V2.nPoints;   % 95% CIs: ~5% may miss by chance
report('V2 uncoded BER vs berawgn', V.V2.pass, sprintf('%d of %d points inside the 95%% CI', V.V2.nInside, V.V2.nPoints));

% ---- V3: Hamming(7,4) single-error correction; double errors caught by CRC ----
msgs = int2bit(0:15, 4);                                  % 4 x 16
nOk = 0; nTot = 0;
for k = 1:16
    cw = encode(msgs(:,k), 7, 4, 'hamming/binary');
    for j = 1:7
        e = cw; e(j) = 1 - e(j);
        nOk = nOk + isequal(decode(e, 7, 4, 'hamming/binary'), msgs(:,k)); nTot = nTot + 1;
    end
end
V.V3.singleCorrected = nOk / nTot;
nTrials = 2e4; nDet = 0;
for k = 1:nTrials
    f = crcGenerate(randi([0 1], 496, 1), crcCfg);        % 512-bit frame
    cw = encode(f, 7, 4, 'hamming/binary');
    w = randi(numel(cw)/7) - 1; pos = 7*w + randperm(7, 2);   % two errors, one codeword
    cw(pos) = 1 - cw(pos);
    [~, err] = crcDetect(decode(cw, 7, 4, 'hamming/binary'), crcCfg);
    nDet = nDet + err;
end
V.V3.doubleDetected = nDet / nTrials;
V.V3.pass = V.V3.singleCorrected == 1 && V.V3.doubleDetected == 1;
report('V3 Hamming(7,4)', V.V3.pass, sprintf('single errors corrected %.0f%% (%d/%d); double errors detected by CRC %.2f%% of %d', ...
    100*V.V3.singleCorrected, nOk, nTot, 100*V.V3.doubleDetected, nTrials));

% ---- V4: CRC-16 undetected-error probability with random error patterns ----
% The CRC is linear (zero initial state, no final XOR), so a corrupted frame
% passes iff the error pattern itself is a codeword.
nF = 1e6; chunk = 1e5; und = 0;
for k = 1:nF/chunk
    e = randi([0 1], 512, chunk);
    [~, err] = crcDetect(e, crcCfg);
    und = und + sum(~err);
end
V.V4.undetected = und; V.V4.expected = nF * 2^-16;
V.V4.ci = [poissinv(0.025, V.V4.expected), poissinv(0.975, V.V4.expected)];
nBurst = 1e5; bmiss = 0;                                  % all bursts of length <= 16
for k = 1:nBurst
    Lb = randi(16); st = randi(512 - Lb + 1); e = zeros(512,1);
    e(st) = 1; e(st+Lb-1) = 1; e(st+1:st+Lb-2) = randi([0 1], max(Lb-2,0), 1);
    [~, err] = crcDetect(e, crcCfg); bmiss = bmiss + ~err;
end
V.V4.burstMissed = bmiss;
V.V4.pass = und >= V.V4.ci(1) && und <= V.V4.ci(2) && bmiss == 0;
report('V4 CRC-16', V.V4.pass, sprintf('undetected %d of %g random patterns (expected %.1f, 95%% range %d-%d); bursts <=16 missed: %d of %g', ...
    und, nF, V.V4.expected, V.V4.ci(1), V.V4.ci(2), bmiss, nBurst));

% ---- V5: verifier on the ideal link vs trace-conditioned prediction ----
z = [(G.idealU.tau - G.idealU.pred) ./ G.idealU.tauSE, (G.ideal.tau - G.ideal.pred) ./ G.ideal.tauSE];
V.V5.z = z; V.V5.pass = all(abs(z) <= 2);
report('V5 verifier, ideal link', V.V5.pass, sprintf('|z| = %s (unquantized, then n_b = 8), limit 2', mat2str(abs(z), 2)));

% ---- V6: exactness of rejection sampling with a quantized top-K draft ----
% 20 independent toy sources (8-token vocabulary, 3-bit PCM of the top-4
% draft). The draft token is accepted by the project verifier verify_block
% (gamma = 1); on rejection a token is drawn from norm(max(0, p - qhat)).
% Under exactness the emitted tokens follow p, so each chi-square p-value is
% uniform on [0,1]; the 20 p-values are tested for uniformity (KS test).
rng(P.seed, 'twister');
Vt = 8; nS = 5e4; nSrc = 20; pvals = zeros(1, nSrc); chi = zeros(1, nSrc);
for src = 1:nSrc
    p = rand(1, Vt).^3; p = p / sum(p);
    q = rand(1, Vt).^3; q = q / sum(q);
    [qs, ord] = sort(q, 'descend'); top = ord(1:P.K);
    [~, r] = pcm_quantize(qs(1:P.K), 3, 'uniform', P.mu);
    qh = zeros(1, Vt); qh(top) = r / sum(r);              % quantized top-4 draft
    res = max(0, p - qh); res = res / sum(res);           % residual distribution
    x = randsample(Vt, nS, true, qh);
    acc = false(nS, 1);
    for k = 1:nS, acc(k) = verify_block(p(x(k)), qh(x(k))) == 2; end
    y = x; y(~acc) = randsample(Vt, sum(~acc), true, res);
    cnt = histcounts(y, 0.5:1:Vt+0.5);
    [~, pvals(src), st] = chi2gof(1:Vt, 'Ctrs', 1:Vt, 'Frequency', cnt, 'Expected', nS * p, 'NParams', 0);
    chi(src) = st.chi2stat;
end
[~, ksP] = kstest(pvals, 'CDF', makedist('Uniform'));
V.V6.pvals = pvals; V.V6.chi2 = chi; V.V6.ksP = ksP; V.V6.nReject = sum(pvals < 0.05);
V.V6.pval = ksP; V.V6.pass = ksP > 0.05;
report('V6 exactness (toy sources)', V.V6.pass, sprintf('%d sources x %g draws: %d of %d chi-square p < 0.05 (expected 1); KS uniformity p = %.3f', ...
    nSrc, nS, V.V6.nReject, nSrc, ksP));

% ---- Undetected errors in the full-link grid ----
V.undetectedGrid = sum(G.undetected(:), 'omitnan');
V.framesGrid = sum(G.nBlocks(:), 'omitnan');
V.errFramesGrid = sum(G.nFail(:), 'omitnan') + V.undetectedGrid;     % frames with any residual error
V.undetectedExpected = V.errFramesGrid * 2^-16;
fprintf('  Undetected frame errors over the whole grid: %d of %d corrupted frames (expected %.1f = N x 2^-16), %d frames in total\n', ...
    V.undetectedGrid, V.errFramesGrid, V.undetectedExpected, V.framesGrid);
end

function report(name, ok, msg)
s = 'FAIL'; if ok, s = 'PASS'; end
fprintf('  [%s] %-28s %s\n', s, name, msg);
end
