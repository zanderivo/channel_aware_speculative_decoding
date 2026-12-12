function tau = verify_block(pX, qX)
%VERIFY_BLOCK  Rejection-sampling verifier of speculative decoding (Leviathan et al.).
%   tau = verify_block(pX, qX)
%     pX (gamma x 1)  target probability p(x_i) of each draft token
%     qX (gamma x 1)  quantized draft probability qhat(x_i) of the same token
%   Draft i is accepted with probability min(1, p/qhat); the first rejection
%   ends the block and the target draws a replacement from norm(max(0,p-qhat)).
%   If all gamma drafts pass, the target adds a bonus token.
%   tau = accepted drafts + 1 (tokens emitted by this block).
%
%   In trace replay only the NUMBER of emitted tokens is needed, so the
%   replacement/bonus token itself is not drawn (its identity does not affect
%   tau); the emitted text follows the target distribution exactly.

gamma = numel(pX);
u = rand(gamma, 1);
acc = u < min(1, pX ./ qX);
k = find(~acc, 1);
if isempty(k)
    tau = gamma + 1;
else
    tau = k;            % k-1 accepted drafts + 1 replacement token
end
end
