function S = run_pcm_sweep(T, P)
%RUN_PCM_SWEEP  Uniform vs mu-law PCM of the top-K draft probabilities.
%   For each n_b and quantizer:
%     SQNR (dB) measured on the K transmitted probabilities of every position
%     theory: full-scale sine 6.02 n_b + 1.76 dB;
%             uniform, signal-power form 10log10( E[x^2] / (Delta^2/12) );
%             mu-law, classic large-signal form 6.02 n_b + 4.77 - 20log10(ln(1+mu));
%             mu-law, signal-statistics form
%               E[x^2] / ( Delta^2/12 * (ln(1+mu)/mu)^2 * E[(1+mu x)^2] )
%     acceptance alpha(n_b) = mean_t sum_x min(p, qhat)   (Eq. 1)
%     entropy of the transmitted code indices (bits/sample, for Huffman headroom)

K = P.K; mu = P.mu;
x = T.qTop(:, 1:K);
Dk = quantize_draft(T, K, Inf, 'uniform', mu);
S.alphaK = mean(Dk.alpha);              % top-K truncation only
S.alpha0 = mean(T.alpha0);              % full vocabulary
S.nb = P.nbSweep; S.laws = P.laws;
Ex2 = mean(x(:).^2);
for l = 1:numel(P.laws)
    for i = 1:numel(S.nb)
        nb = S.nb(i); Delta = 2^-nb;
        [codes, xr] = pcm_quantize(x, nb, P.laws{l}, mu);
        S.sqnr(l,i) = 10*log10(sum(x(:).^2) / sum((x(:) - xr(:)).^2));
        D = quantize_draft(T, K, nb, P.laws{l}, mu);
        S.alpha(l,i) = mean(D.alpha);
        S.alphaCode(l,i) = mean(D.alpha(T.isCode));
        S.alphaProse(l,i) = mean(D.alpha(~T.isCode));
        cnt = histcounts(codes(:), -0.5:1:2^nb-0.5); pr = cnt(cnt>0)/sum(cnt);
        S.codeEntropy(l,i) = -sum(pr .* log2(pr));
        if l == 1
            S.thUniform(i) = 10*log10(Ex2 / (Delta^2/12));
        else
            S.thMuClassic(i) = 6.02*nb + 4.77 - 20*log10(log(1+mu));
            S.thMuStat(i) = 10*log10(Ex2 / (Delta^2/12 * (log(1+mu)/mu)^2 * mean((1 + mu*x(:)).^2)));
        end
    end
end
S.thSine = 6.02*S.nb + 1.76;
S.Ex2 = Ex2;
% Hand calculation 1 of the proposal: q = 0.05 at n_b = 4.
[~, S.hc1Uniform] = pcm_quantize(0.05, 4, 'uniform', mu);
[~, S.hc1Mu]      = pcm_quantize(0.05, 4, 'mulaw', mu);
S.hc1MuY = compand(0.05, mu, 1, 'mu/compressor');
end
