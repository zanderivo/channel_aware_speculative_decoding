function S = run_nb_link_sweep(T, P)
%RUN_NB_LINK_SWEEP  Full-link E[tau] vs PCM resolution n_b (QPSK, CRC-16, gamma = 5).
%   Fewer bits per probability shorten the frame (N_f = 32 + gamma K (16 + n_b))
%   and raise frame survival, but lower the acceptance rate. This sweep measures
%   the net effect for both quantizers at a few Eb/N0 values.

S.nb = P.nbSweep; S.laws = P.laws; S.EbN0dB = [4 6 8 10 12];
S.gamma = P.gamma; S.mod = 'QPSK'; S.code = 'none';
for l = 1:numel(P.laws)
    for i = 1:numel(S.nb)
        D = quantize_draft(T, P.K, S.nb(i), P.laws{l}, P.mu);
        S.alpha(l,i) = mean(D.alpha);
        S.gainRenewal(l,i) = tau_theory('renewal', D.alpha, T, S.gamma, 1);
        for e = 1:numel(S.EbN0dB)
            c = struct('gamma', S.gamma, 'mod', S.mod, 'code', S.code, 'EbN0dB', S.EbN0dB(e));
            R = run_link(T, D, c, P);
            S.tau(l,i,e) = R.tau; S.tauSE(l,i,e) = R.tauSE; S.FER(l,i,e) = R.FER;
            S.Nf(l,i) = R.Nf;
            th = theory_link(S.mod, S.code, S.EbN0dB(e), R.Nf, R.Ntx);
            S.tauTh(l,i,e) = tau_theory('renewal', D.alpha, T, S.gamma, th.Pok);
        end
    end
    fprintf('  n_b sweep %-7s done\n', P.laws{l});
end
end
