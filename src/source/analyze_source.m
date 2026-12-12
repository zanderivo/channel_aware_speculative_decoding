function S = analyze_source(T, P)
%ANALYZE_SOURCE  Information-theory statistics of the draft source across complexity tiers.
%   Computes alpha0 (full vocabulary), alpha_K for K = 1..16 (top-K truncation),
%   entropies H(p), H(q), per-tier breakdowns (T1..T5), and the binned relation
%   between draft entropy H(q_t) and per-position acceptance alpha_t.

S.N = T.N; S.nPrompts = max(T.prompt); S.nTiers = T.nTiers; S.tierNames = T.tierNames;
S.alpha0 = mean(T.alpha0);
S.HqMean = mean(T.Hq); S.HpMean = mean(T.Hp);
S.alpha0Code = mean(T.alpha0(T.isCode));
S.alpha0Prose = mean(T.alpha0(~T.isCode));
S.nCode = sum(T.isCode); S.nProse = sum(~T.isCode);
S.HqCode = mean(T.Hq(T.isCode)); S.HqProse = mean(T.Hq(~T.isCode));

% Per-tier baseline stats
S.nTier = zeros(1, T.nTiers);
S.alpha0Tier = zeros(1, T.nTiers); S.alpha0TierSE = zeros(1, T.nTiers);
S.HqTier = zeros(1, T.nTiers);     S.HqTierSE = zeros(1, T.nTiers);
S.HpTier = zeros(1, T.nTiers);
for tr = 1:T.nTiers
    sel = (T.tier == tr);
    S.nTier(tr) = sum(sel);
    S.alpha0Tier(tr) = mean(T.alpha0(sel));
    S.alpha0TierSE(tr) = std(T.alpha0(sel)) / sqrt(max(sum(sel), 1));
    S.HqTier(tr) = mean(T.Hq(sel));
    S.HqTierSE(tr) = std(T.Hq(sel)) / sqrt(max(sum(sel), 1));
    S.HpTier(tr) = mean(T.Hp(sel));
end
% Empirical complexity order: sort tiers by ascending mean draft entropy H(q)
[~, S.tierOrder] = sort(S.HqTier, 'ascend');
shortMap = {'RAG', 'Sum.', 'Code', 'Math', 'Reason'};
S.tierShortNames = shortMap(1:T.nTiers);

S.Ks = 1:size(T.qTop, 2);
S.alphaKTier = zeros(T.nTiers, numel(S.Ks));
S.massKTier  = zeros(T.nTiers, numel(S.Ks));
for K = S.Ks
    D = quantize_draft(T, K, Inf, 'uniform', P.mu);
    S.alphaK(K) = mean(D.alpha);
    S.alphaKCode(K) = mean(D.alpha(T.isCode));
    S.alphaKProse(K) = mean(D.alpha(~T.isCode));
    S.massK(K) = mean(sum(T.qTop(:,1:K), 2));
    for tr = 1:T.nTiers
        sel = (T.tier == tr);
        S.alphaKTier(tr, K) = mean(D.alpha(sel));
        S.massKTier(tr, K)  = mean(sum(T.qTop(sel, 1:K), 2));
    end
end

% alpha_t vs H(q_t), binned (0.5-bit bins): overall + code/prose compatibility
S.Hedges = 0:0.5:8;
S.Hcent = S.Hedges(1:end-1) + 0.25;
bin = discretize(T.Hq, S.Hedges);
for b = 1:numel(S.Hcent)
    v = T.alpha0(bin == b);
    S.aBinAll(b) = mean(v); S.nBinAll(b) = numel(v);
    S.aBinSEAll(b) = std(v) / sqrt(max(numel(v), 1));
end
for grp = 1:2
    sel = T.isCode == (grp == 1);
    for b = 1:numel(S.Hcent)
        v = T.alpha0(sel & bin == b);
        S.aBin(grp,b) = mean(v); S.nBin(grp,b) = numel(v);
        S.aBinSE(grp,b) = std(v) / sqrt(max(numel(v),1));
    end
end
S.corrHqAlpha = corr(T.Hq, T.alpha0);
% Lag-1 correlation of alpha_t inside prompts (relevant for Eq. 2 discrepancy).
same = T.prompt(1:end-1) == T.prompt(2:end);
a = T.alpha0;
S.lag1 = corr(a([same; false]), a([false; same]));
S.timing = struct('Tq', T.Tq, 'TqGpu', T.TqGpu, 'TpGam', T.TpGam, 'Tp', T.Tp, ...
                  'TqPtCpu', T.TqPtCpu, 'TpPtGpu', T.TpPtGpu);
end
