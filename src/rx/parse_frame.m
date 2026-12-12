function [gamma, ids, codes, qhat, syncOk] = parse_frame(bits, K, nb, law, mu, P)
%PARSE_FRAME  Deserialize a received synchronous frame into token IDs and qhat.
%   [gamma, ids, codes, qhat, syncOk] = parse_frame(bits, K, nb, law, mu, P)
%     bits   decoded frame bitstream from channel_decode (after CRC-16 check)
%     K      top-K entries per sub-block
%     nb     PCM bits per probability
%     law    'uniform' or 'mulaw'
%     mu     mu-law constant (255)
%     P      parameters struct (syncFlag, crcBits)
%
%   Inverse of build_frame.m: verifies the 8-bit sync flag 0x7E, reads the
%   8-bit gamma header, unpacks gamma x K entries of (16-b token ID, nb-b PCM
%   code), reconstructs midpoint/expanded probabilities, and renormalizes
%   each row into qhat so the cloud verifier uses the exact draft distribution.

bits = bits(:);
syncOk = isequal(bits(1:8), P.syncFlag(:));
gamma  = bit2int(bits(9:16), 8);
payload = bits(17 : end - P.crcBits);

entryBits = P.idBits + nb;
expectedLen = gamma * K * entryBits;
if numel(payload) ~= expectedLen
    error('parse_frame: payload length %d does not match gamma=%d, K=%d, nb=%d (%d bits)', ...
        numel(payload), gamma, K, nb, expectedLen);
end

M = reshape(payload, entryBits, gamma * K)';       % (gamma*K) x (16 + nb)
ids   = reshape(bit2int(M(:, 1:P.idBits)', P.idBits), K, gamma)';
codes = reshape(bit2int(M(:, P.idBits+1:end)', nb), K, gamma)';

% Reconstruct quantized probabilities from zone indices (matches pcm_quantize)
L = 2^nb;
yr = (codes + 0.5) / L;
if strcmp(law, 'mulaw')
    xr = reshape(compand(yr(:), mu, 1, 'mu/expander'), size(yr));
else
    xr = yr;
end
qhat = xr ./ sum(xr, 2);
end
