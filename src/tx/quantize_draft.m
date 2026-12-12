function D = quantize_draft(T, K, nb, law, mu)
%QUANTIZE_DRAFT  Top-K truncation + PCM of the draft distribution for every trace row.
%   D = quantize_draft(T, K, nb, law, mu)
%     nb = Inf means no quantization (top-K truncation only).
%
%   D.codes (N x K)  transmitted PCM codes (empty when nb = Inf)
%   D.qhat  (N x K)  renormalized quantized distribution over the top-K IDs.
%                    The edge samples its draft token from qhat and the cloud
%                    rebuilds the same qhat from the received codes
%                    (quantize-then-sample), so the verifier stays exact.
%   D.ids   (N x K)  token IDs of the top-K entries
%   D.alpha (N x 1)  per-position acceptance sum_x min(p(x), qhat(x))   (Eq. 1)

q = T.qTop(:, 1:K);
if isinf(nb)
    D.codes = [];
    r = q;
else
    [D.codes, r] = pcm_quantize(q, nb, law, mu);
end
D.qhat  = r ./ sum(r, 2);
D.ids   = T.qTopIds(:, 1:K);
D.pAt   = T.pAtQ(:, 1:K);
D.alpha = sum(min(D.pAt, D.qhat), 2);
D.K = K; D.nb = nb; D.law = law;

% Pre-computed bit fields for the framer (speed only): row (n-1)K + k of
% D.entryBits holds the 16-b ID and n_b-b code of entry k at trace row n.
if ~isinf(nb)
    N = size(q, 1);
    idT = D.ids'; cdT = D.codes';                                  % K x N
    ib = reshape(int2bit(idT(:), 16), 16, []);                     % 16 x (K N)
    cb = reshape(int2bit(cdT(:), nb), nb, []);                     % nb x (K N)
    D.entryBits = [ib; cb]';                                       % (K N) x (16 + nb)
    D.entryRow = @(rows, k) (rows - 1) * K + k;                    % index helper
    D.N = N;
end
end
