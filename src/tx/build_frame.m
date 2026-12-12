function bits = build_frame(D, rows, sampled, gamma, P, crcCfg)
%BUILD_FRAME  Synchronous gamma-token frame with CRC-16 trailer (report Fig. 2).
%   bits = build_frame(D, rows, sampled, gamma, P, crcCfg)
%     D       quantized draft (quantize_draft), with pre-computed entry bits
%     rows    (gamma x 1) trace rows of the drafted positions
%     sampled (gamma x 1) index (1..K) of the sampled draft token in each row
%
%   Layout:  [ 8-b sync flag 0x7E | 8-b gamma | SB_1 ... SB_gamma | 16-b CRC ]
%   Sub-block SB_i = K entries of (16-b token ID, n_b-b PCM code), with the
%   sampled entry first so the receiver needs no index field.
%   Total N_f = 32 + gamma K (16 + n_b) bits.

K = D.K;
persistent ordTab Kc
if isempty(ordTab) || Kc ~= K                  % ordTab(s,:) = [s, the other entries]
    ordTab = zeros(K); for s = 1:K, ordTab(s,:) = [s, setdiff(1:K, s)]; end
    Kc = K;
end
hdr = [P.syncFlag(:); int2bit(gamma, 8)];
ent = D.entryRow(repmat(rows(:), 1, K), ordTab(sampled, :));   % gamma x K entry rows
ent = ent';                                                    % token-major order
payload = reshape(D.entryBits(ent(:), :)', [], 1);
bits = crcGenerate([hdr; payload], crcCfg);                    % append 16-b CRC
end
