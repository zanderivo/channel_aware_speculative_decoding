function S = run_throughput(T, P, G)
%RUN_THROUGHPUT  Token throughput (Eq. 3), optimal lookahead, speedup, and per-tier breakdown.
%   Theta = E[tau] / T_blk,  T_blk = gamma T_q + N_tx / (r S) + T_RTT + T_p(gamma)
%   Cloud-only references:
%     theta0     streaming server: Theta_0 = 1 / T_p(0)       (main baseline)
%     theta0RTT  edge in the loop: 1 / (T_p(0) + T_RTT)       (per-token RTT)
%
%   Two RTT timing profiles using the locally measured SmolLM2-135M / 1.7B timings:
%     'wan'  T_RTT = P.Trtt (20 ms WAN edge-cloud budget)
%     'mec'  T_RTT = 5 ms   (local multi-access edge computing budget)

E = P.EbN0dB; Gs = P.gammaSweep; nM = numel(P.mods); nC = numel(P.codes);
S.EbN0dB = E; S.gammas = Gs; S.mods = P.mods; S.codes = P.codes;
TpG = interp1(T.TpGam, T.Tp, Gs);                    % T_p at each gamma (measured points)
S.TpG = TpG; S.Tp0 = T.Tp(T.TpGam == 0);
S.profiles = {'wan', 'mec'};
S.Trtt = [P.Trtt, 5e-3];
S.Tq = [T.Tq, T.Tq];
S.theta0 = 1 / S.Tp0;                                % streaming cloud-only
S.theta0RTT = 1 ./ (S.Tp0 + S.Trtt);                 % one round trip per token
for pf = 1:2
    for m = 1:nM
        r = P.bitsPerSym(m);
        for c = 1:nC
            for gi = 1:numel(Gs)
                Ntx = G.Ntx(m,c,gi,1);
                Tblk = Gs(gi)*S.Tq(pf) + Ntx/(r*P.S) + S.Trtt(pf) + TpG(gi);
                S.Tblk(pf,m,c,gi) = Tblk;
                S.airtime(m,c,gi) = Ntx/(r*P.S);
                S.theta(pf,m,c,gi,:) = squeeze(G.tau(m,c,gi,:)) / Tblk;
                th = theory_link(P.mods{m}, P.codes{c}, E, G.Nf(m,c,gi,1), Ntx);
                pok = th.Pok; if m == 3 && c == 1, pok = th.PokSym; end
                S.thetaTh(pf,m,c,gi,:) = tau_theory('renewal', G.alphaT, T, Gs(gi), pok) / Tblk;
            end
            [best, gidx] = max(squeeze(S.theta(pf,m,c,:,:)), [], 1);
            S.thetaBest(pf,m,c,:) = best; S.gammaStar(pf,m,c,:) = Gs(gidx);
            [bestTh, gidxTh] = max(squeeze(S.thetaTh(pf,m,c,:,:)), [], 1);
            S.thetaBestTh(pf,m,c,:) = bestTh; S.gammaStarTh(pf,m,c,:) = Gs(gidxTh);
        end
    end
end
S.speedup = S.thetaBest / S.theta0;                  % vs streaming cloud-only
S.speedupRTT = zeros(size(S.thetaBest));
for pf = 1:2
    S.speedupRTT(pf,:,:,:) = S.thetaBest(pf,:,:,:) / S.theta0RTT(pf);
end

% ---- Per-tier complexity breakdown (T1..T5) ----
% Exact renewal E[tau] on each tier's prompts for QPSK (uncoded & Hamming) across Eb/N0
S.nTiers = T.nTiers; S.tierNames = T.tierNames;
S.tierTau = zeros(T.nTiers, nC, numel(Gs), numel(E));
S.tierTheta = zeros(2, T.nTiers, nC, numel(Gs), numel(E));
S.tierBestTheta = zeros(2, T.nTiers, nC, numel(E));
S.tierGammaStar = zeros(2, T.nTiers, nC, numel(E));
S.tierIdealTau = zeros(T.nTiers, numel(Gs));
S.tierIdealTheta = zeros(2, T.nTiers, numel(Gs));
mQ = find(strcmp(P.mods, 'QPSK')); rQ = P.bitsPerSym(mQ);
for tr = 1:T.nTiers
    Tsub = subset_tier(T, tr);
    aSub = G.alphaT(T.tier == tr);
    for gi = 1:numel(Gs)
        S.tierIdealTau(tr, gi) = tau_theory('renewal', aSub, Tsub, Gs(gi), 1);
        for pf = 1:2
            NtxClean = G.Ntx(mQ, 1, gi, 1);
            TblkClean = Gs(gi)*S.Tq(pf) + NtxClean/(rQ*P.S) + S.Trtt(pf) + TpG(gi);
            S.tierIdealTheta(pf, tr, gi) = S.tierIdealTau(tr, gi) / TblkClean;
        end
        for c = 1:nC
            Nf = G.Nf(mQ, c, gi, 1); Ntx = G.Ntx(mQ, c, gi, 1);
            th = theory_link('QPSK', P.codes{c}, E, Nf, Ntx);
            tauVec = tau_theory('renewal', aSub, Tsub, Gs(gi), th.Pok);
            S.tierTau(tr, c, gi, :) = tauVec;
            for pf = 1:2
                Tblk = Gs(gi)*S.Tq(pf) + Ntx/(rQ*P.S) + S.Trtt(pf) + TpG(gi);
                S.tierTheta(pf, tr, c, gi, :) = tauVec / Tblk;
            end
        end
    end
    for pf = 1:2
        for c = 1:nC
            [bt, gx] = max(squeeze(S.tierTheta(pf, tr, c, :, :)), [], 1);
            S.tierBestTheta(pf, tr, c, :) = bt;
            S.tierGammaStar(pf, tr, c, :) = Gs(gx);
        end
    end
end
S.tierSpeedup = S.tierBestTheta / S.theta0;
S.tierIdealSpeedup = S.tierIdealTheta / S.theta0;
end

function Ts = subset_tier(T, tr)
% Build a sub-trace struct with local 1-based first/last row indices for tier tr.
pIdx = find(T.promptTier == tr);
rowMask = (T.tier == tr);
first = zeros(numel(pIdx), 1); last = zeros(numel(pIdx), 1);
offset = 0;
for k = 1:numel(pIdx)
    len = T.last(pIdx(k)) - T.first(pIdx(k)) + 1;
    first(k) = offset + 1;
    last(k) = offset + len;
    offset = offset + len;
end
assert(offset == sum(rowMask));
Ts.first = first; Ts.last = last;
end
