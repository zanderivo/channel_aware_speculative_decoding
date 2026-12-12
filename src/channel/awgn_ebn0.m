function r = awgn_ebn0(s, EbN0dB, bitsPerSym, Rc)
%AWGN_EBN0  Add complex white Gaussian noise at a given Eb/N0 per information bit.
%   r = awgn_ebn0(s, EbN0dB, bitsPerSym, Rc)
%     s           unit-average-power complex symbols (1 sample per symbol)
%     bitsPerSym  r = log2(M);  Rc = code rate (1 uncoded, 4/7 Hamming)
%
%   Es/N0 = Eb/N0 + 10 log10(r Rc). A coded scheme therefore pays for its
%   redundancy with less energy per transmitted bit (fair comparison).
%   awgn() with signal power 0 dBW sets the complex noise variance N0 = 1/(Es/N0).

EsN0dB = EbN0dB + 10*log10(bitsPerSym * Rc);
r = awgn(s, EsN0dB, 0);
end
