function make_tables(R)
%MAKE_TABLES  Every number quoted in the report, written to
%   results/tables/report_numbers.txt (human-readable) and CSV files.

P = R.P; G = R.G; H = R.Sthr; s = R.Ssrc; q = R.Spcm; V = R.V;
dirT = fullfile(P.results, 'tables'); if ~exist(dirT, 'dir'), mkdir(dirT); end
fid = fopen(fullfile(dirT, 'report_numbers.txt'), 'w'); c = onCleanup(@() fclose(fid));
w = @(varargin) fprintf(fid, varargin{:});

w('== Trace and source statistics ==\n');
w('positions %d (code %d, prose %d), prompts %d\n', s.N, s.nCode, s.nProse, s.nPrompts);
w('alpha0 all %.4f code %.4f non-code %.4f\n', s.alpha0, s.alpha0Code, s.alpha0Prose);
w('alpha_K (K=4, unquantized) all %.4f code %.4f non-code %.4f; top-4 draft mass %.4f\n', ...
  s.alphaK(4), s.alphaKCode(4), s.alphaKProse(4), s.massK(4));
w('alpha_K for K=1,2,4,8,16: %s\n', mat2str(s.alphaK([1 2 4 8 16]), 4));
w('H(q) mean %.3f (code %.3f, non-code %.3f), H(p) mean %.3f bits\n', s.HqMean, s.HqCode, s.HqProse, s.HpMean);
w('corr(H(q), alpha0) %.3f; lag-1 autocorrelation of alpha0 %.3f\n', s.corrHqAlpha, s.lag1);
w('timing: Tq %.2f ms (GPU %.2f ms), Tp(gamma=%s) = %s ms\n', 1e3*s.timing.Tq, 1e3*s.timing.TqGpu, ...
  mat2str(s.timing.TpGam), mat2str(1e3*s.timing.Tp, 4));
w('timing PyTorch ref: Tq_cpu %.2f ms, Tp_gpu = %s ms\n', 1e3*s.timing.TqPtCpu, mat2str(1e3*s.timing.TpPtGpu, 4));
w('\n== Per-tier complexity ladder (sorted by ascending H(q)) ==\n');
w('tier | n_pos | H(q) | H(p) | alpha0 | alpha4 | mass4\n');
for tr = s.tierOrder
    w('%-18s | %4d | %.3f | %.3f | %.4f | %.4f | %.4f\n', s.tierNames{tr}, s.nTier(tr), ...
      s.HqTier(tr), s.HpTier(tr), s.alpha0Tier(tr), s.alphaKTier(tr, 4), s.massKTier(tr, 4));
end

w('\n== PCM (K = 4) ==\n');
w('E[x^2] of transmitted probabilities %.4f\n', q.Ex2);
w('nb | SQNR uni | th uni | SQNR mu | th mu stat | th mu classic | sine | alpha uni | alpha mu | ratio uni | ratio mu | H(code) uni | H(code) mu\n');
for i = 1:numel(q.nb)
    w('%d | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f | %.4f | %.4f | %.4f | %.4f | %.2f | %.2f\n', q.nb(i), ...
      q.sqnr(1,i), q.thUniform(i), q.sqnr(2,i), q.thMuStat(i), q.thMuClassic(i), q.thSine(i), ...
      q.alpha(1,i), q.alpha(2,i), q.alpha(1,i)/q.alphaK, q.alpha(2,i)/q.alphaK, q.codeEntropy(1,i), q.codeEntropy(2,i));
end
w('hand calc 1: q=0.05, nb=4 -> uniform %.5f, mu-law %.5f (y = %.4f)\n', q.hc1Uniform, q.hc1Mu, q.hc1MuY);
writematrix([q.nb' q.sqnr' q.thUniform' q.thMuStat' q.thSine' q.alpha'], fullfile(dirT, 'pcm.csv'));

w('\n== n_b full-link sweep (QPSK, CRC-16, gamma 5) ==\n');
n = R.Snb;
for l = 1:2
    for i = 1:numel(n.nb)
        w('%s nb=%d Nf=%d alpha=%.4f ideal gain=%.3f | tau(E=%s) sim %s th %s\n', P.laws{l}, n.nb(i), n.Nf(l,i), n.alpha(l,i), ...
          n.gainRenewal(l,i), mat2str(n.EbN0dB), mat2str(squeeze(n.tau(l,i,:))', 3), mat2str(squeeze(n.tauTh(l,i,:))', 3));
    end
end

w('\n== Ideal link (verifier validation) ==\n');
w('gamma | sim unq (SE) | cond. pred unq | renewal unq | sim nb8 (SE) | cond. pred nb8 | renewal nb8 | uniform-start gain | closed form at mean alpha %.4f | closed form at alpha0 %.4f\n', G.alphaMean, mean(R.T.alpha0));
for gi = 1:numel(G.gammas)
    g = G.gammas(gi);
    w('%d | %.3f (%.3f) | %.3f | %.3f | %.3f (%.3f) | %.3f | %.3f | %.3f | %.3f | %.3f\n', g, G.idealU.tau(gi), G.idealU.tauSE(gi), G.idealU.pred(gi), ...
      G.gainRenewalU(gi), G.ideal.tau(gi), G.ideal.tauSE(gi), G.ideal.pred(gi), G.gainRenewal(gi), G.gainTrace(gi), ...
      tau_theory('gain', G.alphaMean, g), tau_theory('gain', mean(R.T.alpha0), g));
end

w('\n== Hand calculation 2 rows (gamma = 5) ==\n');
w('case | proposal Pb, Pok, Etau (alpha 0.75) | sim channel BER | sim 1-FER | th Pok | sim Etau | Eq2 on trace (renewal) | Eq2 mean alpha\n');
rows = {'QPSK',8,'none',1.9e-4,0.907,3.08; 'QPSK',8,'hamming',3.6e-3,0.966,3.21; '16QAM',8,'none',9.3e-3,0.009,1.02; ...
        '16QAM',8,'hamming',3.4e-2,0.065,1.15; '16QAM',12,'none',1.4e-4,0.931,3.13; '16QAM',12,'hamming',2.7e-3,0.981,3.25};
gi = find(G.gammas == 5);
for k = 1:size(rows,1)
    m = find(strcmp(P.mods, rows{k,1})); ci = find(strcmp(P.codes, rows{k,3})); e = find(G.EbN0dB == rows{k,2});
    th = theory_link(rows{k,1}, rows{k,3}, rows{k,2}, G.Nf(m,ci,gi,1), G.Ntx(m,ci,gi,1));
    pk = th.Pok; if m == 3 && ci == 1, pk = th.PokSym; end
    w('%s %d dB %s | %.1e %.3f %.2f | %.2e | %.3f | %.3f (bit-level %.3f) | %.3f +- %.3f | %.3f | %.3f\n', rows{k,1}, rows{k,2}, rows{k,3}, ...
      rows{k,4}, rows{k,5}, rows{k,6}, G.chBER(m,ci,gi,e), 1 - G.FER(m,ci,gi,e), pk, th.Pok, G.tau(m,ci,gi,e), G.tauSE(m,ci,gi,e), ...
      tau_theory('renewal', G.alphaT, R.T, 5, pk), tau_theory('link', tau_theory('gain', G.alphaMean, 5), pk));
end

w('\n== Real-frame statistics and measured-BER prediction (gamma = 5) ==\n');
F = R.F;
w('UNSCRAMBLED: fraction of ones uncoded %.4f, Hamming %.4f; 16-QAM mean |s|^2 %.4f / %.4f (%.2f / %.2f dB); %d frames\n', ...
  F.onesRaw(1), F.onesRaw(2), F.EsRaw(1), F.EsRaw(2), F.dEbN0dBRaw(1), F.dEbN0dBRaw(2), F.nFrames);
w('SCRAMBLED (transmitted): fraction of ones uncoded %.4f, Hamming %.4f; 16-QAM mean |s|^2 %.4f / %.4f (%.3f / %.3f dB)\n', ...
  F.ones(1), F.ones(2), F.Es(1), F.Es(2), F.dEbN0dB(1), F.dEbN0dB(2));
w('case | sim chBER | berawgn pc | ratio | Pok from measured pc | sim 1-FER | Pok theory\n');
for k = 1:size(rows,1)
    m = find(strcmp(P.mods, rows{k,1})); ci = find(strcmp(P.codes, rows{k,3})); e = find(G.EbN0dB == rows{k,2});
    th = theory_link(rows{k,1}, rows{k,3}, rows{k,2}, G.Nf(m,ci,gi,1), G.Ntx(m,ci,gi,1));
    pc = G.chBER(m,ci,gi,e); Nf = G.Nf(m,ci,gi,1);
    if ci == 1, pm = (1 - pc)^Nf;
    else, Pw = 1 - (1-pc)^7 - 7*pc*(1-pc)^6; pm = (1 - Pw)^(Nf/4); end
    w('%s %d dB %s | %.3e | %.3e | %.3f | %.3f | %.3f | %.3f\n', rows{k,1}, rows{k,2}, rows{k,3}, pc, th.pc, pc/th.pc, pm, 1 - G.FER(m,ci,gi,e), th.Pok);
end
% Codeword failures of Hamming(7,4) on 16-QAM: the coded-bit errors inside a
% Gray 16-QAM symbol are not independent (a nearest-neighbor symbol error flips
% exactly one bit), so the fraction of 7-bit codewords with >= 2 errors differs
% from the independent-error value Pw. Random coded bits, same chain as the link.
rng(P.seed, 'twister');
w('16-QAM + Hamming codeword failures (random coded bits, 7 x 4 x 2e5 bits per point):\n');
for e = [8 10 12]
    x = randi([0 1], 7*4*2e5, 1);
    y = scramble(demodulate(awgn_ebn0(modulate(scramble(x), '16QAM'), e, 4, 4/7), '16QAM'));
    err = reshape(y ~= x, 7, []); pc = mean(err(:));
    PwEmp = mean(sum(err, 1) >= 2); PwIid = 1 - (1-pc)^7 - 7*pc*(1-pc)^6;
    Nf = G.Nf(3,2,gi,1);
    w('  %d dB: pc %.3e, Pw measured %.3e vs independent %.3e (ratio %.3f); Pok = (1-Pw)^%d: %.3f vs %.3f\n', ...
      e, pc, PwEmp, PwIid, PwEmp/PwIid, Nf/4, (1-PwEmp)^(Nf/4), (1-PwIid)^(Nf/4));
end
for e = [6 8 10 12]
    ie = G.EbN0dB == e;
    w('%d dB channel BER sim/theory: QPSK %.3f, 16-QAM %.3f, 16-QAM+Ham %.3f\n', e, ...
      G.chBER(2,1,gi,ie)/berawgn(e,'psk',4,'nondiff'), G.chBER(3,1,gi,ie)/berawgn(e,'qam',16), ...
      G.chBER(3,2,gi,ie)/berawgn(e+10*log10(4/7),'qam',16));
end

w('\n== Hand calculation 3: gamma 3 vs 5, QPSK uncoded ==\n');
for e = [6 10]
    ie = G.EbN0dB == e;
    w('%d dB: Etau sim gamma=1,3,5,7: %s\n', e, mat2str(squeeze(G.tau(2,1,:,ie))', 3));
end

w('\n== Channel-aware vs channel-oblivious speculative decoding (QPSK, n_b = 8 uniform) ==\n');
w('E[tau] = tokens per cloud verification pass. Baseline A: gamma 5, CRC only (proposal baseline).\n');
w('Baseline B: gamma 7, CRC only (best fixed choice for a clean channel).\n');
w('Channel-aware: (gamma, code) chosen per Eb/N0 by the renewal prediction (theory), value = simulation.\n');
w('Eb/N0 | A sim (+-95%%) | B sim (+-95%%) | aware choice | aware sim (+-95%%) | aware theory | gain vs A | gain vs B\n');
m = 2; thTau = nan(2, numel(G.gammas), numel(G.EbN0dB));
for ci = 1:2
    for gk = 1:numel(G.gammas)
        th = theory_link('QPSK', P.codes{ci}, G.EbN0dB, G.Nf(m,ci,gk,1), G.Ntx(m,ci,gk,1));
        thTau(ci,gk,:) = tau_theory('renewal', G.alphaT, R.T, G.gammas(gk), th.Pok);
    end
end
gA = find(G.gammas == 5); gB = find(G.gammas == 7);
for e = find(G.EbN0dB >= 3 & G.EbN0dB <= 11)
    tt = thTau(:,:,e); [~, ix] = max(tt(:)); [ci, gk] = ind2sub(size(tt), ix);
    a = G.tau(m,1,gA,e); b = G.tau(m,1,gB,e); x = G.tau(m,ci,gk,e);
    w('%d dB | %.3f (%.3f) | %.3f (%.3f) | gamma %d %s | %.3f (%.3f) | %.3f | %+.1f%% | %+.1f%%\n', G.EbN0dB(e), ...
      a, 1.96*G.tauSE(m,1,gA,e), b, 1.96*G.tauSE(m,1,gB,e), G.gammas(gk), P.codes{ci}, x, 1.96*G.tauSE(m,ci,gk,e), ...
      tt(ix), 100*(x/a - 1), 100*(x/b - 1));
end

w('\n== gamma* resolution: best vs second-best simulated E[tau], z = diff / combined SE ==\n');
for m = 1:3
    for ci = 1:2
        for e = find(G.EbN0dB >= 4 & G.EbN0dB <= 13)
            t = squeeze(G.tau(m,ci,:,e)); se = squeeze(G.tauSE(m,ci,:,e));
            [~, o] = sort(t, 'descend');
            z = (t(o(1)) - t(o(2))) / hypot(se(o(1)), se(o(2)));
            if z < 2 && t(o(1)) > 1.02
                w('%s %s %d dB: gamma %d vs %d differ by %.3f (z = %.1f), blocks %s\n', P.mods{m}, P.codes{ci}, G.EbN0dB(e), ...
                  G.gammas(o(1)), G.gammas(o(2)), t(o(1)) - t(o(2)), z, mat2str(squeeze(G.nBlocks(m,ci,:,e))'));
            end
        end
    end
end

w('\n== Throughput (Theta, tokens/s), gamma* ==\n');
w('cloud-only streaming Theta0 = 1/Tp(0) = %.2f tok/s; RTT-per-token WAN %.2f tok/s, MEC %.2f tok/s\n', ...
  H.theta0, H.theta0RTT(1), H.theta0RTT(2));
for pf = 1:2
    sp = H.speedup(pf,:,:,:); spR = H.speedupRTT(pf,:,:,:);
    w('profile %s (Trtt=%.0f ms): best speedup vs streaming %.3f, vs RTT-per-token %.3f\n', ...
      H.profiles{pf}, 1e3*H.Trtt(pf), max(sp(:)), max(spR(:)));
end
w('clean channel (ideal link, n_b = 8): target passes saved 1 - 1/E[tau] and break-even draft step vs streaming (WAN 20ms),\n');
w('  Tq* = (E[tau] Tp(0) - airtime(QPSK) - Trtt - Tp(gamma)) / gamma\n');
for gk = 1:numel(G.gammas)
    g = G.gammas(gk); Et = G.ideal.tau(gk);
    TqStar = (Et * H.Tp0 - H.airtime(2,1,gk) - H.Trtt(1) - H.TpG(gk)) / g;
    w('  gamma %d: E[tau] %.3f, passes saved %.1f%%, Tq* = %.2f ms (%.2f Tp(0))\n', g, Et, 100*(1 - 1/Et), 1e3*TqStar, TqStar/H.Tp0);
end
w('\n== Per-tier throughput & speedup (QPSK, sorted by ascending H(q)) ==\n');
e6 = find(H.EbN0dB == 6); e12 = find(H.EbN0dB == 12);
for tr = s.tierOrder
    w('%-18s | clean E[tau] g1,3,5,7 = %s | WAN 12dB Best=%.2f tok/s (%.2fx, g*=%d) | MEC 12dB Best=%.2f tok/s (%.2fx, g*=%d) | WAN 6dB uncod %.2fx vs Ham %.2fx\n', ...
      H.tierNames{tr}, mat2str(squeeze(H.tierIdealTau(tr,:)), 3), ...
      H.tierBestTheta(1,tr,1,e12), H.tierSpeedup(1,tr,1,e12), H.tierGammaStar(1,tr,1,e12), ...
      H.tierBestTheta(2,tr,1,e12), H.tierSpeedup(2,tr,1,e12), H.tierGammaStar(2,tr,1,e12), ...
      H.tierSpeedup(1,tr,1,e6), H.tierSpeedup(1,tr,2,e6));
end
for pf = 1:2
    w('-- profile %s (Tq = %.2f ms, Trtt = %.0f ms) --\n', H.profiles{pf}, 1e3*H.Tq(pf), 1e3*H.Trtt(pf));
    for m = 1:3
        for ci = 1:2
            w('%s %s: Tblk(gamma=%s) = %s ms, airtime = %s ms\n', P.mods{m}, P.codes{ci}, mat2str(G.gammas), ...
              mat2str(1e3*squeeze(H.Tblk(pf,m,ci,:))', 4), mat2str(1e3*squeeze(H.airtime(m,ci,:))', 3));
            ix = find(ismember(H.EbN0dB, [0 4 6 8 10 12 16]));
            w('   best Theta at E=%s: sim %s | th %s\n', mat2str(H.EbN0dB(ix)), mat2str(squeeze(H.thetaBest(pf,m,ci,ix))', 4), ...
              mat2str(squeeze(H.thetaBestTh(pf,m,ci,ix))', 4));
            w('   gamma* sim: %s\n   gamma* th : %s\n', mat2str(squeeze(H.gammaStar(pf,m,ci,:))'), mat2str(squeeze(H.gammaStarTh(pf,m,ci,:))'));
            w('   max speedup vs streaming %.3f, vs RTT-per-token %.3f, at %d dB\n', max(H.speedup(pf,m,ci,:)), ...
              max(H.speedupRTT(pf,m,ci,:)), H.EbN0dB(find(H.speedup(pf,m,ci,:) == max(H.speedup(pf,m,ci,:)), 1)));
        end
    end
end

w('\n== Hamming gain: Eb/N0 where E[tau] reaches 90%% of its ideal value (gamma 5) ==\n');
for m = 1:3
    for ci = 1:2
        y = squeeze(G.tau(m,ci,gi,:))'; tgt = 1 + 0.9*(G.ideal.tau(gi) - 1);
        k = find(y >= tgt, 1); e90 = NaN;
        if ~isempty(k) && k > 1, e90 = interp1(y(k-1:k), G.EbN0dB(k-1:k), tgt); elseif k == 1, e90 = G.EbN0dB(1); end
        w('%s %s: %.2f dB\n', P.mods{m}, P.codes{ci}, e90);
    end
end

w('\n== Shannon comparison (gamma 5, FER <= 1e-2) ==\n');
for m = 1:3
    for ci = 1:2
        Rc = 1; if ci == 2, Rc = 4/7; end
        Rb = P.bitsPerSym(m) * P.S * Rc;                  % information bit rate on the channel
        eta = Rb / P.B;
        f = squeeze(G.FER(m,ci,gi,:))'; k = find(f <= 1e-2, 1);
        if isempty(k), continue; end
        e = G.EbN0dB(k); snr = 10^(e/10) * eta; C = P.B * log2(1 + snr);
        w('%s %s: Rb = %.1f kbps, eta = %.3f b/s/Hz, needs %d dB; C there = %.1f kbps; Shannon min Eb/N0 = %.2f dB; gap %.2f dB\n', ...
          P.mods{m}, P.codes{ci}, Rb/1e3, eta, e, C/1e3, 10*log10((2^eta - 1)/eta), e - 10*log10((2^eta - 1)/eta));
    end
end
w('\n== Frame efficiency (nb = 8) ==\n');
for g = [1 3 5 7], Nf = 32 + 96*g; w('gamma %d: Nf %d, efficiency %.2f%%\n', g, Nf, 100*96*g/Nf); end

w('\n== Validation ==\n');
w('V0 %d | V1 maxdev(nb>=4) %.3f dB %d | V2 %d/%d %d | V3 single %.3f double %.4f %d | V4 und %d exp %.1f burst %d %d | V5 z %s %d | V6 rejections %d/20 KS p %.3f %d | V7 %d/%d %d\n', ...
  V.V0.pass, V.V1.maxDev, V.V1.pass, V.V2.nInside, V.V2.nPoints, V.V2.pass, V.V3.singleCorrected, V.V3.doubleDetected, V.V3.pass, ...
  V.V4.undetected, V.V4.expected, V.V4.burstMissed, V.V4.pass, mat2str(V.V5.z, 2), V.V5.pass, V.V6.nReject, V.V6.ksP, V.V6.pass, ...
  sum(V.V7.overlap(:)), numel(V.V7.overlap), V.V7.pass);
w('V1 uniform-input sqnr %s vs %s\n', mat2str(V.V1.sqnrU, 4), mat2str(V.V1.theoryU, 4));
w('V1 sine sqnr %s vs %s\n', mat2str(V.V1.sqnr, 4), mat2str(V.V1.theory, 4));
w('Simulink BER: %s\n MATLAB BER: %s\n', mat2str(V.V7.ber, 3), mat2str(V.V7.matlab, 3));
w('undetected frame errors in grid: %d of %d corrupted frames (expected %.1f), %d frames total\n', ...
  V.undetectedGrid, V.errFramesGrid, V.undetectedExpected, V.framesGrid);
w('total grid blocks %d, channel bits %.3g\n', sum(G.nBlocks(:)), sum(G.chBits(:)));
hwAll = 1.96 * G.tauSE(:);
w('grid blocks per point: min %d, median %d, max %d; 95%% half-width of E[tau]: median %.3f, max %.3f\n', ...
  min(G.nBlocks(:)), round(median(G.nBlocks(:))), max(G.nBlocks(:)), median(hwAll), max(hwAll));
knee = G.nFail(:) >= P.maxFrameErr & G.nFail(:) < G.nBlocks(:) & G.tau(:) > 1.05;
w('points with frame errors and E[tau] > 1.05: %d; their half-width max %.3f, blocks %d-%d\n', sum(knee), ...
  max(hwAll(knee)), min(G.nBlocks(knee)), max(G.nBlocks(knee)));

w('\n== Link-only BER sweep statistics ==\n');
B = R.Sber;
w('bits per point: min %.3g, max %.3g; errors per point with errors: min %d\n', min(B.bits(:)), max(B.bits(:)), min(B.errs(B.errs > 0)));
for m = 1:3
    for ci = 1:2
        k0 = find(squeeze(B.errs(m,ci,:)) == 0, 1);
        if ~isempty(k0)
            w('%s %s: first zero-error point %d dB in %.3g bits -> BER < %.2g (95%%)\n', P.mods{m}, P.codes{ci}, ...
              B.EbN0dB(k0), B.bits(m,ci,k0), 3 / B.bits(m,ci,k0));
        end
    end
end
w('Hamming(7,4) info-bit BER, BPSK, exact vs small-p approximation vs simulation:\n');
for e = [0 2 4 6 8]
    k = find(abs(B.Efine - e) < 1e-9, 1); ks = find(B.EbN0dB == e);
    w('  %d dB: exact %.4e, approx %.4e (ratio %.3f), sim %.4e\n', e, B.thPb(1,2,k), B.thPbApprox(1,2,k), ...
      B.thPbApprox(1,2,k) / B.thPb(1,2,k), B.ber(1,2,ks));
end
for m = 1:3
    for ci = 1:2
        y = squeeze(B.ber(m,ci,:))'; lo = squeeze(B.berLo(m,ci,:))'; hi = squeeze(B.berHi(m,ci,:))';
        th = interp1(B.Efine, squeeze(B.thPb(m,ci,:))', B.EbN0dB);
        sel = squeeze(B.errs(m,ci,:))' >= 100;
        w('%s %s: %d of %d points (>= 100 errors) with exact theory inside the 95%% CI; max |sim/theory - 1| = %.3f\n', ...
          P.mods{m}, P.codes{ci}, sum(th(sel) >= lo(sel) & th(sel) <= hi(sel)), sum(sel), max(abs(y(sel)./th(sel) - 1)));
    end
end
fprintf('  wrote %s\n', fullfile(dirT, 'report_numbers.txt'));
end
