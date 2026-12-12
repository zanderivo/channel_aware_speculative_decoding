function T = load_trace(file)
%LOAD_TRACE  Load the model probability trace written by python/export_trace.py.
%
%   T has one row per generated position (N rows in total):
%     T.qTopIds (N x 16)  draft top-16 token IDs (0-based, fit in 16 bits)
%     T.qTop    (N x 16)  draft probabilities of those IDs (descending)
%     T.pAtQ    (N x 16)  target probability of the same IDs
%     T.pTop    (N x 256) target top-256 probabilities (statistics only)
%     T.Hp, T.Hq (N x 1)  entropies of the full distributions (bits)
%     T.alpha0  (N x 1)   exact full-vocabulary acceptance sum min(p,q)
%     T.prompt  (N x 1)   prompt index 1..50
%     T.tier    (N x 1)   complexity tier 1..5 per row (T.promptTier per prompt)
%     T.isCode  (N x 1)   logical (tier == 3, kept for compatibility)
%   plus per-prompt start/end rows (T.first, T.last) and measured timing.

S = load(file);
T.qTopIds = double(S.q_top_ids);
T.qTop    = double(S.q_top);
T.pAtQ    = double(S.p_at_q);
T.pTop    = double(S.p_top);
T.Hp      = double(S.Hp(:));
T.Hq      = double(S.Hq(:));
T.alpha0  = double(S.alpha0(:));
T.pGen    = double(S.p_gen(:));
T.prompt  = double(S.prompt_id(:));
T.N       = numel(T.alpha0);

nP = max(T.prompt);
cat = cellstr(S.prompt_category);
T.promptCat = strtrim(cat(:));
if isfield(S, 'prompt_tier')
    T.promptTier = double(S.prompt_tier(:));
else
    T.promptTier = ones(nP, 1);
    T.promptTier(~strcmp(T.promptCat, 'code')) = 2;
end
T.tier = T.promptTier(T.prompt);
T.nTiers = max(T.promptTier);
if isfield(S, 'prompt_tier_label')
    lbl = strtrim(cellstr(S.prompt_tier_label));
    T.tierNames = cell(1, T.nTiers);
    for k = 1:T.nTiers
        idx = find(T.promptTier == k, 1);
        if ~isempty(idx), T.tierNames{k} = lbl{idx}; else, T.tierNames{k} = sprintf('Tier %d', k); end
    end
else
    T.tierNames = {'T1: RAG QA', 'T2: Summarization', 'T3: Code', 'T4: Math', 'T5: Open Reasoning'};
end
T.promptIsCode = strcmp(T.promptCat, 'code');
T.isCode  = T.promptIsCode(T.prompt);

% Row ranges of each prompt (rows are stored prompt by prompt).
T.first = zeros(nP,1); T.last = zeros(nP,1);
for k = 1:nP
    r = find(T.prompt == k);
    T.first(k) = r(1); T.last(k) = r(end);
end
T.lastOfRow = T.last(T.prompt);            % last row of the same prompt, per row

% Measured pass times (s): draft step on edge CPU, target pass over g+1 tokens on GPU.
tm = S.timing;
T.Tq     = double(tm.Tq_cpu);
T.TqGpu  = double(tm.Tq_gpu);
T.TpGam  = double(tm.gammas(:))';          % [0 1 3 5 7]
T.Tp     = double(tm.Tp_gpu(:))';
if isfield(tm, 'Tq_pt_cpu'), T.TqPtCpu = double(tm.Tq_pt_cpu); else, T.TqPtCpu = T.Tq; end
if isfield(tm, 'Tp_pt_gpu'), T.TpPtGpu = double(tm.Tp_pt_gpu(:))'; else, T.TpPtGpu = T.Tp; end
T.meta   = S.meta;
end
