function [codes, xr] = pcm_quantize(x, nb, law, mu)
%PCM_QUANTIZE  n_b-bit PCM of probabilities on [0,1] (uniform or mu-law).
%   [codes, xr] = pcm_quantize(x, nb, law, mu)
%     x     probabilities in [0,1] (any shape)
%     nb    bits per sample; L = 2^nb zones of width Delta = 1/L
%     law   'uniform' or 'mulaw'
%     codes integer zone index 0..L-1 (what is transmitted)
%     xr    midpoint reconstruction (i + 1/2) Delta, mapped back through the
%           mu-law expander when law = 'mulaw'. Always strictly positive.
%
%   Uses Communications Toolbox quantiz and compand.

L = 2^nb;
part = (1:L-1) / L;                 % decision levels
book = ((0:L-1) + 0.5) / L;         % midpoint reconstruction levels
sz = size(x);
x = min(max(x(:), 0), 1);

switch law
    case 'uniform'
        y = x;
    case 'mulaw'
        y = compand(x, mu, 1, 'mu/compressor');      % y = ln(1+mu x)/ln(1+mu)
    otherwise
        error('pcm_quantize: unknown law %s', law);
end

[codes, yr] = quantiz(y, part, book);
codes = reshape(codes(:), sz);
yr = yr(:);
if strcmp(law, 'mulaw')
    xr = compand(yr, mu, 1, 'mu/expander');
else
    xr = yr;
end
xr = reshape(xr, sz);
end
