function G = run_link_grid(T, P)
%RUN_LINK_GRID  Full-link Monte Carlo over Eb/N0 x gamma x modulation x code.
%   Baseline formatting (K = 4, n_b = 8, uniform PCM). Also runs the ideal
%   (error-free) link for every gamma, with and without quantization, which is
%   the verifier validation of the proposal.
%   G.tau(m,c,g,e), G.FER, G.chBER, G.postBER, G.nBlocks, G.undetected, ...

D = quantize_draft(T, P.K, P.nb, P.law, P.mu);
Du = quantize_draft(T, P.K, Inf, P.law, P.mu);          % unquantized top-K
E = P.EbN0dB; Gs = P.gammaSweep;
nM = numel(P.mods); nC = numel(P.codes); nG = numel(Gs); nE = numel(E);
f = {'tau','tauSE','FER','chBER','postBER','nBlocks','nFail','undetected', ...
     'tauPredVisited','gainVisited','Nf','Ntx','chBits','chErr','fbBits','fbErr'};
for k = 1:numel(f), G.(f{k}) = nan(nM, nC, nG, nE); end
G.EbN0dB = E; G.gammas = Gs; G.mods = P.mods; G.codes = P.codes;
G.alphaMean = mean(D.alpha); G.alphaMeanU = mean(Du.alpha);
G.alphaT = D.alpha;                                     % per-position acceptance (theory)
tStart = tic;
for gi = 1:nG
    % ---- ideal link (no channel) ----
    c = struct('gamma', Gs(gi), 'mod', 'ideal', 'code', 'none', 'EbN0dB', Inf);
    Ri = run_link(T, D, c, P);  Ru = run_link(T, Du, c, P);
    G.ideal.tau(gi) = Ri.tau; G.ideal.tauSE(gi) = Ri.tauSE;
    G.ideal.pred(gi) = Ri.tauPredVisited; G.ideal.alphaVisited(gi) = Ri.alphaVisited;
    G.idealU.tau(gi) = Ru.tau; G.idealU.tauSE(gi) = Ru.tauSE;
    G.idealU.pred(gi) = Ru.tauPredVisited; G.idealU.alphaVisited(gi) = Ru.alphaVisited;
    G.idealU.n(gi) = Ru.nBlocks; G.ideal.n(gi) = Ri.nBlocks;
    % trace-conditioned gain averaged uniformly over all valid start rows
    st = find((1:T.N)' + Gs(gi) <= T.lastOfRow);
    G.gainTrace(gi) = mean(tau_theory('trace', D.alpha, st, Gs(gi)));
    % exact ideal-link E[tau] of the sequential replay (renewal recursion)
    G.gainRenewal(gi) = tau_theory('renewal', D.alpha, T, Gs(gi), 1);
    G.gainRenewalU(gi) = tau_theory('renewal', Du.alpha, T, Gs(gi), 1);
    for m = 1:nM
        for ci = 1:nC
            for e = 1:nE
                c = struct('gamma', Gs(gi), 'mod', P.mods{m}, 'code', P.codes{ci}, 'EbN0dB', E(e));
                R = run_link(T, D, c, P);
                for k = 1:numel(f), G.(f{k})(m,ci,gi,e) = R.(f{k}); end
            end
            fprintf('  grid gamma=%d %-5s %-7s done (%.0f s)\n', Gs(gi), P.mods{m}, P.codes{ci}, toc(tStart));
        end
    end
end
end
