function [c, nPad] = channel_encode(bits, code, bitsPerSym)
%CHANNEL_ENCODE  Optional Hamming(7,4) encoding, then zero padding to whole symbols.
%   [c, nPad] = channel_encode(bits, code, bitsPerSym)
%     code 'none' or 'hamming'. The frame length is always a multiple of 4
%     (K = 4 entries per token), so Hamming codewords never straddle frames.
%     Encoding is c = m G (mod 2) with G from hammgen(3), which is exactly what
%     encode(..., 7, 4, 'hamming/binary') computes (checked in check_fast_path).
%     nPad zero bits are appended so the length is a multiple of log2(M);
%     they are removed at the receiver and counted as overhead.

switch code
    case 'none'
        c = bits;
    case 'hamming'
        T = link_tables();
        c = reshape(mod(reshape(bits, 4, [])' * T.ham.G, 2)', [], 1);
    otherwise
        error('channel_encode: unknown code %s', code);
end
nPad = mod(-numel(c), bitsPerSym);
c = [c; zeros(nPad, 1)];
end
