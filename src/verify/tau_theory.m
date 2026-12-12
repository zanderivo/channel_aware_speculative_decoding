function out = tau_theory(kind, varargin)
%TAU_THEORY  Closed-form predictions for tokens per block.
%
%   G = tau_theory('gain', alpha, gamma)
%       Speculative gain (1 - alpha^(gamma+1)) / (1 - alpha) of Leviathan et al.,
%       i.e. E[tau] over an error-free link with i.i.d. acceptance alpha.
%
%   E = tau_theory('link', G, Pok)
%       Eq. (2):  E[tau] = Pok * G + (1 - Pok). A lost frame still yields the
%       target's own token.
%
%   g = tau_theory('trace', alphaT, starts, gamma)
%       Trace-conditioned gain: E[tau | t] = sum_{k=0}^{gamma} prod_{j<k} alpha_{t+j}
%       for each start row t in `starts` (vector). Uses the real per-position
%       acceptance, so it keeps the position-to-position variation that the
%       i.i.d. closed form averages out.
%
%   E = tau_theory('renewal', alphaT, T, gamma, Pok)
%       Exact expected tokens per block of the sequential replay (see below).

switch kind
    case 'gain'
        a = varargin{1}; g = varargin{2};
        out = (1 - a.^(g+1)) ./ (1 - a);
    case 'link'
        G = varargin{1}; Pok = varargin{2};
        out = Pok .* G + (1 - Pok);
    case 'trace'
        aT = varargin{1}; t = varargin{2}(:); g = varargin{3};
        A = zeros(numel(t), g);
        for j = 1:g
            A(:, j) = aT(t + j - 1);
        end
        out = 1 + sum(cumprod(A, 2), 2);
    case 'renewal'
        % E = tau_theory('renewal', alphaT, T, gamma, Pok)
        % Exact long-run tokens per block of the SEQUENTIAL trace replay used by
        % run_link (each block starts where the previous one ended; a block
        % needs gamma + 1 positions left in its prompt). Backward recursion per
        % prompt over start rows t:
        %   P(k|t) = Pok * prod_{j<k-1} a_{t+j} (1 - a_{t+k-1}),  k <= gamma
        %   P(gamma+1|t) = Pok * prod_{j<gamma} a_{t+j};  P(1|t) += (1 - Pok)
        %   Blk(t) = 1 + sum_k P(k|t) Blk(t+k),   Tok(t) = sum_k P(k|t) (k + Tok(t+k))
        % Renewal-reward theorem: E[tau] = sum_prompts Tok(first) / Blk(first).
        % Pok may be a row vector (one result per value).
        aT = varargin{1}; T = varargin{2}; g = varargin{3}; Pok = varargin{4}(:)';
        nPk = numel(Pok); sumTok = zeros(1, nPk); sumBlk = zeros(1, nPk);
        for p = 1:numel(T.first)
            r0 = T.first(p); r1 = T.last(p); n = r1 - r0 + 1;
            Blk = zeros(n + g + 2, nPk); Tok = zeros(n + g + 2, nPk);   % zero past the end
            for i = n - g:-1:1                                         % local row i = t - r0 + 1
                a = aT(r0 + i - 1 : r0 + i + g - 2);                   % alpha_t .. alpha_{t+g-1}
                cp = [1; cumprod(a(:))];                               % P(first k-1 accepted)
                pk = [cp(1:g) .* (1 - a(:)); cp(g+1)];                 % k = 1 .. g+1 (ideal link)
                Pk = pk * Pok;                                         % (g+1) x nPk
                Pk(1,:) = Pk(1,:) + (1 - Pok);
                Blk(i,:) = 1 + sum(Pk .* Blk(i + (1:g+1), :), 1);
                Tok(i,:) = sum(Pk .* ((1:g+1)' + Tok(i + (1:g+1), :)), 1);
            end
            sumTok = sumTok + Tok(1,:); sumBlk = sumBlk + Blk(1,:);
        end
        out = sumTok ./ sumBlk;
    otherwise
        error('tau_theory: unknown kind %s', kind);
end
end
