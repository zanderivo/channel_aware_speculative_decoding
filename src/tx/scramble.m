function y = scramble(x)
%SCRAMBLE  Additive (synchronous) scrambler; the same call descrambles.
%   y = scramble(x)   x a column of 0/1 bits (one frame, or one BER chunk)
%
%   y = x XOR pn, where pn is the maximal-length sequence of the IEEE 802.11
%   generator z^7 + z^4 + 1 (period 127), restarted from the all-ones state at
%   the start of every frame (params: P.scrPoly, P.scrInit). Applying it twice
%   returns x. Because it is additive, each channel bit error stays exactly one
%   bit error after descrambling, so BER, Hamming decoding, and the CRC see
%   the same error pattern as without the scrambler. Its only effect is to
%   whiten the transmitted bits: the frame fields are mostly 0s (34% ones), and
%   without whitening the 16-QAM mean symbol energy would be 1.21 instead of
%   the nominal 1 used to set the noise level.

T = link_tables();
n = numel(x);
idx = mod(0:n-1, numel(T.pn)) + 1;
y = double(xor(x(:) ~= 0, T.pn(idx)));
end
