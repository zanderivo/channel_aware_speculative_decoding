function th = theory_link(mod, code, EbN0dB, Nf, Ntx)
%THEORY_LINK  Closed-form BER and frame-survival predictions over AWGN.
%   th = theory_link(mod, code, EbN0dB, Nf, Ntx)
%     Nf   frame bits before channel coding (header + payload + CRC)
%     Ntx  transmitted bits after coding and padding (for symbol-level 16-QAM)
%
%   Uncoded:  Pb from berawgn (BPSK/QPSK: Q(sqrt(2 Eb/N0)); Gray 16-QAM)
%             Pok = (1 - Pb)^Nf                      (independent bit errors)
%             Pok_sym = (1 - Ps)^(Ntx/4)  for 16-QAM (errors grouped in symbols)
%   Hamming(7,4): coded-bit error rate pc at Eb/N0 + 10log10(4/7);
%             Pw  = 1 - (1-pc)^7 - 7 pc (1-pc)^6  (2 or more errors per codeword)
%             Pok = (1 - Pw)^(Nf/4)
%             post-decoding information-bit BER, EXACT for independent coded-bit
%             errors: enumerate all 2^7 error patterns e, apply the syndrome
%             decoder (syndtable), and count the residual errors in the 4
%             message positions:
%               Pb = sum_e pc^w(e) (1-pc)^(7-w(e)) * n_info(e) / 4
%             (th.PbApprox keeps the small-p approximation
%              (1/7) sum_{j=2}^{7} j C(7,j) pc^j (1-pc)^(7-j) for comparison)

switch mod
    case 'BPSK',  ber = @(e) berawgn(e, 'psk', 2, 'nondiff'); bps = 1;
    case 'QPSK',  ber = @(e) berawgn(e, 'psk', 4, 'nondiff'); bps = 2;
    case '16QAM', ber = @(e) berawgn(e, 'qam', 16);           bps = 4;
end
EbN0dB = EbN0dB(:)';
th.EbN0dB = EbN0dB;
switch code
    case 'none'
        Pb = ber(EbN0dB);
        th.pc = Pb; th.Pb = Pb; th.PbApprox = Pb;
        th.Pok = (1 - Pb).^Nf;
        if strcmp(mod, '16QAM')
            [~, Ps] = berawgn(EbN0dB, 'qam', 16);
            th.PokSym = (1 - Ps).^(Ntx/4);
        else
            th.PokSym = th.Pok;          % one bit per decision dimension: identical
        end
    case 'hamming'
        pc = ber(EbN0dB + 10*log10(4/7));
        Pw = 1 - (1-pc).^7 - 7*pc.*(1-pc).^6;
        j = (2:7)';
        th.PbApprox = sum(j .* nchoosek_vec(7, j) .* pc.^j .* (1-pc).^(7-j), 1) / 7;
        [w, nInfo] = hamming_patterns();
        Pb = sum((nInfo / 4) .* pc.^w .* (1-pc).^(7-w), 1);
        th.pc = pc; th.Pb = Pb; th.Pw = Pw;
        th.Pok = (1 - Pw).^(Nf/4);
        th.PokSym = th.Pok;
end
th.bitsPerSym = bps;
end

function c = nchoosek_vec(n, k)
c = arrayfun(@(kk) nchoosek(n, kk), k);
end

function [w, nInfo] = hamming_patterns()
%HAMMING_PATTERNS  Weight and residual message-bit errors of all 128 patterns.
%   Uses the same H, syndrome table, and message positions (4:7, G = [P | I])
%   as channel_decode, so the theory describes the decoder that was simulated.
L = link_tables();
E = int2bit(0:127, 7)';                              % 128 x 7 error patterns
s = mod(E * L.ham.H', 2) * L.ham.sw';                % syndrome of each pattern
resid = mod(E + L.ham.trt(s + 1, :), 2);             % error left after correction
w = sum(E, 2);
nInfo = sum(resid(:, 4:7), 2);
end
