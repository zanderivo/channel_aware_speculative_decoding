function S = run_ber_sweep(P)
%RUN_BER_SWEEP  Link-only BER of every modulation-code pair vs Eb/N0 (random bits).
%   Uses the same channel_encode / scramble / modulate / awgn_ebn0 /
%   demodulate / channel_decode functions as the full link. A point stops after
%   P.berMinErr information-bit errors or P.berMaxBits information bits.
%   Reports the channel (coded-bit) BER and the information-bit BER after
%   decoding, each with a 95% Clopper-Pearson interval (binofit).

E = P.EbN0dB; nM = numel(P.mods); nC = numel(P.codes);
S.EbN0dB = E; S.mods = P.mods; S.codes = P.codes;
[S.ber, S.berLo, S.berHi, S.chBer, S.bits, S.errs] = deal(nan(nM, nC, numel(E)));
for m = 1:nM
    mod = P.mods{m}; r = P.bitsPerSym(m);
    for c = 1:nC
        code = P.codes{c}; Rc = 1; if strcmp(code,'hamming'), Rc = 4/7; end
        for e = 1:numel(E)
            rng(P.seed, 'twister');
            nb = 0; ne = 0; nch = 0; nchb = 0;
            while ne < P.berMinErr && nb < P.berMaxBits
                u = randi([0 1], P.berChunk, 1);
                [x, nPad] = channel_encode(u, code, r);
                y = scramble(demodulate(awgn_ebn0(modulate(scramble(x), mod), E(e), r, Rc), mod));
                uh = channel_decode(y, code, nPad);
                ne = ne + sum(uh ~= u); nb = nb + numel(u);
                nch = nch + sum(y(1:end-nPad) ~= x(1:end-nPad)); nchb = nchb + numel(x) - nPad;
            end
            [ph, ci] = binofit(ne, nb);
            S.ber(m,c,e) = ph; S.berLo(m,c,e) = ci(1); S.berHi(m,c,e) = ci(2);
            S.chBer(m,c,e) = nch / nchb; S.bits(m,c,e) = nb; S.errs(m,c,e) = ne;
        end
        fprintf('  BER %-5s %-7s done\n', mod, code);
    end
end
% Theory curves on a fine grid.
S.Efine = 0:0.1:16;
for m = 1:nM
    for c = 1:nC
        th = theory_link(P.mods{m}, P.codes{c}, S.Efine, 512, 512);
        S.thPb(m,c,:) = th.Pb;              % exact (Hamming: enumeration of all 128 patterns)
        S.thPbApprox(m,c,:) = th.PbApprox;  % small-p textbook approximation
        S.thPc(m,c,:) = th.pc;
    end
    S.bercodingBPSK = bercoding(S.Efine, 'block', 'hard', 7, 4, 3);
end
end
