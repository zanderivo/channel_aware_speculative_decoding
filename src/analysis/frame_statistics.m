function F = frame_statistics(T, P)
%FRAME_STATISTICS  Bit and symbol statistics of the REAL frames (gamma = 5, n_b = 8).
%   The AWGN channel adds noise for the nominal unit average symbol energy.
%   Real frames are not random bits: token IDs below 49152 have structured
%   leading bits and small probabilities give codes near 0. Without whitening,
%   16-QAM symbols are not equiprobable and the mean energy per symbol differs
%   from 1, which shifts the true Eb/N0 away from the axis value. BPSK and QPSK
%   have a constant envelope and are unaffected. This function measures the
%   frames before and after the scrambler (scramble.m) that the link uses.
%   F.onesRaw, F.EsRaw   fraction of 1 bits and 16-QAM mean |s|^2, unscrambled
%   F.ones,    F.Es      the same for the transmitted (scrambled) bits
%   (column 1: CRC-16 only, column 2: Hamming(7,4) + CRC-16)
%   F.dEbN0dBRaw, F.dEbN0dB   implied Eb/N0 offset 10 log10(Es)

rng(P.seed, 'twister');
D = quantize_draft(T, P.K, P.nb, P.law, P.mu);
crcCfg = crcConfig('Polynomial', P.crcPoly);
g = P.gamma; nF = 3000;
starts = randi(T.N - g, nF, 1);
starts = starts(starts + g <= T.lastOfRow(starts));
codes = {'none', 'hamming'};
for c = 1:2
    acc = zeros(2, 4);                  % rows: raw, scrambled; [ones bits sumEs nsym]
    for k = 1:numel(starts)
        rows = (starts(k):starts(k)+g-1)';
        cq = cumsum(D.qhat(rows,:), 2);
        s = min(1 + sum(rand(g,1) > cq, 2), D.K);
        f = build_frame(D, rows, s, g, P, crcCfg);
        x = channel_encode(f, codes{c}, 4);
        for v = 1:2
            xv = x; if v == 2, xv = scramble(x); end
            y = modulate(xv, '16QAM');
            acc(v,:) = acc(v,:) + [sum(xv), numel(xv), sum(abs(y).^2), numel(y)];
        end
    end
    F.onesRaw(c) = acc(1,1) / acc(1,2); F.EsRaw(c) = acc(1,3) / acc(1,4);
    F.ones(c)    = acc(2,1) / acc(2,2); F.Es(c)    = acc(2,3) / acc(2,4);
end
F.dEbN0dBRaw = 10*log10(F.EsRaw);
F.dEbN0dB = 10*log10(F.Es);
F.nFrames = numel(starts);
end
