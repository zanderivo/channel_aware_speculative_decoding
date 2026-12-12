function app = demo_app()
%DEMO_APP  Generic 2-Tab MATLAB R2026a Workbench for Channel-Aware Speculative Decoding.
%
%   Tab 1: Digital Link Workbench (Sequential Block-Diagram Config Valves,
%          Live Single-Point & Narrow 4-10 dB Paper Recreation Sweep, and
%          50-Prompt / 5-Tier Corpus Overview & Complexity Chart).
%   Tab 2: Inference Playground (Side-by-Side Compare Mode with Left Live
%          Comparison Metrics & Charts, Center Split Chat, and Right
%          Consolidated Run Settings supporting the 2 canonical modes:
%          Direct 1.7B vs. Speculative, or Speculative A vs. Speculative B).
%
%   Built directly on the submitted src/ link functions (rng(42)).
%   Usage:
%       demo_app            % launch interactive GUI
%       app = demo_app();   % launch and return handles (for testing)

root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'config'), fullfile(root, 'figures'));
addpath(genpath(fullfile(root, 'src')));

P = params();
T = load_trace(P.trace);
crcCfg = crcConfig('Polynomial', P.crcPoly);
Ssrc = analyze_source(T, P);

% Load paper caches (for comparison overlay only)
G_paper = [];
H_paper = [];
if exist(fullfile(P.results, 'grid.mat'), 'file')
    tmp = load(fullfile(P.results, 'grid.mat'), 'G'); G_paper = tmp.G;
end
if exist(fullfile(P.results, 'throughput.mat'), 'file')
    tmp = load(fullfile(P.results, 'throughput.mat'), 'Sthr'); H_paper = tmp.Sthr;
end
gensData = [];
gensFile = fullfile(root, 'data', 'generations.json');
if exist(gensFile, 'file')
    gensData = jsondecode(fileread(gensFile));
end

% Build reusable 50-prompt catalog metadata (shared by Tab 1 & Tab 2)
nPrompts = numel(T.first);
tierShortTags = {'T1 RAG', 'T2 Sum', 'T3 Code', 'T4 Math', 'T5 Reason'};
promptLabels   = cell(1, nPrompts);
promptShortTag = cell(1, nPrompts);
promptTexts    = cell(1, nPrompts);
for kk = 1:nPrompts
    r0k = T.first(kk); r1k = T.last(kk);
    nPosK = r1k - r0k + 1;
    hqK = mean(T.Hq(r0k:r1k));
    trK = T.promptTier(kk);
    tTag = tierShortTags{min(max(trK, 1), numel(tierShortTags))};
    if ~isempty(gensData) && kk <= numel(gensData)
        srcStr = char(string(gensData(kk).source));
        txtStr = char(string(gensData(kk).text));
    else
        srcStr = sprintf('Prompt/%d', kk);
        txtStr = sprintf('Prompt #%d', kk);
    end
    promptShortTag{kk} = sprintf('#%02d %s', kk, srcStr);
    promptLabels{kk}   = sprintf('#%02d [%s] %s (%d pos, H=%.2f)', kk, tTag, srcStr, nPosK, hqK);
    promptTexts{kk}    = txtStr;
end

% Palette (Burgundy Academic)
C_BURG  = [0.42 0.07 0.16];
C_WINE  = [0.56 0.11 0.23];
C_BLUSH = [0.99 0.95 0.96];
C_SLATE = [0.97 0.98 0.99];
C_INK   = [0.07 0.09 0.15];
C_TEAL  = [0.06 0.46 0.43];
C_WHITE = [1 1 1];

% ---- Main Figure ----
fig = uifigure('Name', 'DIGDACM — Channel-Aware Speculative Decoding Workbench', ...
    'Position', [40 25 1360 800], 'Color', C_WHITE);
try
    fig.Theme = 'light';
catch
end

mainGrid = uigridlayout(fig, [2 1]);
mainGrid.RowHeight = {54, '1x'};
mainGrid.Padding = [0 0 0 0];
mainGrid.RowSpacing = 0;
mainGrid.BackgroundColor = C_WHITE;

% ---- Top Header Bar (Explicit Burgundy Background on BOTH Panel & Grid!) ----
hdrPanel = uipanel(mainGrid, 'BackgroundColor', C_BURG, 'BorderType', 'none');
hdrGrid = uigridlayout(hdrPanel, [1 3]);
hdrGrid.ColumnWidth = {'1x', 390, 145};
hdrGrid.Padding = [16 8 14 8];
hdrGrid.BackgroundColor = C_BURG;

uilabel(hdrGrid, 'Text', 'Channel-Aware Speculative Decoding  |  Link Workbench & Inference Playground', ...
    'FontName', 'Segoe UI', 'FontSize', 15.5, 'FontWeight', 'bold', 'FontColor', C_WHITE);
lblStatus = uilabel(hdrGrid, 'Text', sprintf('Ready  |  50 Prompts (%d pos)  |  Seed: %d', T.N, P.seed), ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontColor', [0.98 0.90 0.92], 'HorizontalAlignment', 'right');
btnReset = uibutton(hdrGrid, 'push', 'Text', 'Reset Defaults', ...
    'FontName', 'Segoe UI', 'FontSize', 11.5, 'FontWeight', 'bold', ...
    'BackgroundColor', C_WHITE, 'FontColor', C_BURG);

% ---- Tab Group ----
tg = uitabgroup(mainGrid);

% =========================================================================
% TAB 1: DIGITAL LINK WORKBENCH (Sequential Block-Diagram Valves + Corpus)
% =========================================================================
tab1 = uitab(tg, 'Title', '  1. Digital Link Workbench (Block Diagram & 50-Prompt Corpus)  ', 'BackgroundColor', C_WHITE);
g1 = uigridlayout(tab1, [3 1]);
g1.RowHeight = {122, '1.22x', '0.78x'};
g1.Padding = [10 8 10 8];
g1.RowSpacing = 8;
g1.BackgroundColor = C_WHITE;

% ---- Row 1: 5 Sequential Block-Diagram Valve Panels (mirrors Fig. 1) ----
valveRow = uigridlayout(g1, [1 5]);
valveRow.ColumnWidth = {'1.42x', '0.82x', '1.00x', '1.00x', '0.96x'};
valveRow.Padding = [0 0 0 0]; valveRow.ColumnSpacing = 8;
valveRow.BackgroundColor = C_WHITE;

% Stage 1: Source Corpus
pV1 = uipanel(valveRow, 'Title', '1. Source Corpus  ->', 'FontName', 'Segoe UI', 'FontSize', 10.5, ...
    'FontWeight', 'bold', 'BackgroundColor', C_SLATE, 'ForegroundColor', C_BURG);
gV1 = uigridlayout(pV1, [3 2]); gV1.ColumnWidth = {54, '1x'}; gV1.RowHeight = {26, 26, 20};
gV1.Padding = [6 4 6 4]; gV1.RowSpacing = 4; gV1.BackgroundColor = C_SLATE;
uilabel(gV1, 'Text', 'Tier:', 'FontWeight', 'bold', 'FontSize', 10);
tierItems = {'All 50 Prompts (5,402 pos)', 'T3: Code (10)', 'T4: Math (10)', ...
    'T5: Open Reasoning (10)', 'T2: Summarization (10)', 'T1: RAG QA (10)'};
tierData  = [0, 3, 4, 5, 2, 1];
ddT1Tier = uidropdown(gV1, 'Items', tierItems, 'ItemsData', tierData, 'Value', 0, 'FontSize', 9.8);
uilabel(gV1, 'Text', 'Prompt:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Prompt = uidropdown(gV1, 'Items', [{'All 50 Prompts (Pooled)'}, promptLabels], ...
    'ItemsData', [0, 1:nPrompts], 'Value', 0, 'FontSize', 9.5);
lblT1SubInfo = uilabel(gV1, 'Text', '', 'FontName', 'Consolas', 'FontSize', 9.2, 'FontColor', C_WINE);
lblT1SubInfo.Layout.Row = 3; lblT1SubInfo.Layout.Column = [1 2];

% Stage 2: Formatting (PCM)
pV2 = uipanel(valveRow, 'Title', '2. Formatting (PCM)  ->', 'FontName', 'Segoe UI', 'FontSize', 10.5, ...
    'FontWeight', 'bold', 'BackgroundColor', C_SLATE, 'ForegroundColor', C_BURG);
gV2 = uigridlayout(pV2, [2 2]); gV2.ColumnWidth = {52, '1x'}; gV2.RowHeight = {28, 28};
gV2.Padding = [6 5 6 5]; gV2.RowSpacing = 5; gV2.BackgroundColor = C_SLATE;
uilabel(gV2, 'Text', 'Law:', 'FontWeight', 'bold', 'FontSize', 10.5);
ddT1Law = uidropdown(gV2, 'Items', {'Uniform', 'mu-Law (255)'}, 'ItemsData', {'uniform', 'mulaw'}, 'Value', 'uniform', 'FontSize', 10);
uilabel(gV2, 'Text', 'Bits nb:', 'FontWeight', 'bold', 'FontSize', 10.5);
ddT1Nb = uidropdown(gV2, 'Items', {'2 b','3 b','4 b','6 b','8 b'}, 'ItemsData', [2 3 4 6 8], 'Value', 8, 'FontSize', 10);

% Stage 3: Framing, FEC & Scrambler
pV3 = uipanel(valveRow, 'Title', '3. Frame, FEC & Scr.  ->', 'FontName', 'Segoe UI', 'FontSize', 10.5, ...
    'FontWeight', 'bold', 'BackgroundColor', C_SLATE, 'ForegroundColor', C_BURG);
gV3 = uigridlayout(pV3, [2 4]); gV3.ColumnWidth = {42, '0.75x', 44, '1x'}; gV3.RowHeight = {28, 28};
gV3.Padding = [6 5 6 5]; gV3.RowSpacing = 5; gV3.ColumnSpacing = 4; gV3.BackgroundColor = C_SLATE;
uilabel(gV3, 'Text', 'gamma:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Gam = uidropdown(gV3, 'Items', {'1','3','5','7'}, 'ItemsData', [1 3 5 7], 'Value', 5, 'FontSize', 10);
uilabel(gV3, 'Text', 'Scr.:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Scr = uidropdown(gV3, 'Items', {'ON','OFF'}, 'ItemsData', [1 0], 'Value', 1, 'FontSize', 10);
uilabel(gV3, 'Text', 'FEC:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Code = uidropdown(gV3, 'Items', {'CRC-16 only', 'Hamming(7,4) + CRC-16'}, ...
    'ItemsData', {'none', 'hamming'}, 'Value', 'none', 'FontSize', 10);
ddT1Code.Layout.Row = 2; ddT1Code.Layout.Column = [2 4];

% Stage 4: Modem & AWGN Channel
pV4 = uipanel(valveRow, 'Title', '4. Modem & AWGN  ->', 'FontName', 'Segoe UI', 'FontSize', 10.5, ...
    'FontWeight', 'bold', 'BackgroundColor', C_SLATE, 'ForegroundColor', C_BURG);
gV4 = uigridlayout(pV4, [2 4]); gV4.ColumnWidth = {46, '1x', 38, '0.85x'}; gV4.RowHeight = {28, 28};
gV4.Padding = [6 5 6 5]; gV4.RowSpacing = 5; gV4.ColumnSpacing = 4; gV4.BackgroundColor = C_SLATE;
uilabel(gV4, 'Text', 'Mod:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Mod = uidropdown(gV4, 'Items', {'BPSK','QPSK','16QAM'}, 'Value', 'QPSK', 'FontSize', 10);
uilabel(gV4, 'Text', 'RTT:', 'FontWeight', 'bold', 'FontSize', 10);
ddT1Prof = uidropdown(gV4, 'Items', {'WAN','MEC'}, 'ItemsData', {'wan','mec'}, 'Value', 'wan', 'FontSize', 10);
uilabel(gV4, 'Text', 'Eb/N0:', 'FontWeight', 'bold', 'FontSize', 10);
spT1Eb = uispinner(gV4, 'Limits', [0 16], 'Value', 8, 'Step', 1, 'ValueDisplayFormat', '%d dB', 'FontSize', 10.5);
spT1Eb.Layout.Row = 2; spT1Eb.Layout.Column = [2 4];

% Stage 5: Execute Actions
pV5 = uipanel(valveRow, 'Title', '5. Run Evaluation', 'FontName', 'Segoe UI', 'FontSize', 10.5, ...
    'FontWeight', 'bold', 'BackgroundColor', C_BLUSH, 'ForegroundColor', C_BURG);
gV5 = uigridlayout(pV5, [2 1]); gV5.RowHeight = {30, 30}; gV5.Padding = [6 5 6 5]; gV5.RowSpacing = 5;
gV5.BackgroundColor = C_BLUSH;
btnT1Point = uibutton(gV5, 'push', 'Text', 'Run Single Eb/N0 (Live)', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', ...
    'BackgroundColor', C_BURG, 'FontColor', C_WHITE);
btnT1Sweep = uibutton(gV5, 'push', 'Text', 'Narrow Paper Sweep (4-10 dB)', ...
    'FontName', 'Segoe UI', 'FontSize', 10.5, 'FontWeight', 'bold', ...
    'BackgroundColor', C_WHITE, 'FontColor', C_BURG);

% ---- Row 2: 3 Visual Panels (Constellation | Renewal + Live Curve | 50-Prompt Corpus & Chart) ----
visRow = uigridlayout(g1, [1 3]);
visRow.ColumnWidth = {'0.92x', '1.12x', '1.18x'};
visRow.Padding = [0 0 0 0]; visRow.ColumnSpacing = 8; visRow.BackgroundColor = C_WHITE;

pConst = uipanel(visRow, 'Title', 'Received Frame Constellation (Live AWGN)', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gConst = uigridlayout(pConst, [1 1]); gConst.Padding = [4 4 4 4]; gConst.BackgroundColor = C_WHITE;
axT1Const = uiaxes(gConst); styleAxes(axT1Const, 'Click "Run Single Eb/N0 (Live)" to transmit a frame', 'In-phase (I)', 'Quadrature (Q)');

pCurve = uipanel(visRow, 'Title', 'E[tau] vs. Eb/N0 — Renewal Eq. (4), Paper Grid & Live Run', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gCurve = uigridlayout(pCurve, [1 1]); gCurve.Padding = [4 4 4 4]; gCurve.BackgroundColor = C_WHITE;
axT1Curve = uiaxes(gCurve); styleAxes(axT1Curve, 'Mean Tokens per Block', 'E_b/N_0 (dB)', 'E[\tau] (tokens/block)');

pCorp = uipanel(visRow, 'Title', '50-Prompt / 5-Tier Complexity Overview (10 Prompts Each)', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gCorp = uigridlayout(pCorp, [2 1]); gCorp.RowHeight = {148, '1x'}; gCorp.Padding = [5 5 5 5]; gCorp.RowSpacing = 4;
gCorp.BackgroundColor = C_WHITE;
tblT1Tiers = uitable(gCorp, ...
    'ColumnName', {'Tier (10 each)', 'Pos', 'H(q)', 'alpha0', 'WAN 12dB'}, ...
    'ColumnWidth', {155, 52, 58, 66, '1x'}, 'FontName', 'Consolas', 'FontSize', 10, 'RowName', {});
axT1Corpus = uiaxes(gCorp); styleAxes(axT1Corpus, '', '', '\alpha_0');

% ---- Row 3: Bottom Telemetry Table ----
pT1Met = uipanel(g1, 'Title', 'Link Telemetry — Live Simulation vs. Exact Theory & Paper Cache (grid.mat)', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gT1Met = uigridlayout(pT1Met, [1 1]); gT1Met.Padding = [5 5 5 5]; gT1Met.BackgroundColor = C_WHITE;
tblT1Met = uitable(gT1Met, ...
    'ColumnName', {'Metric', 'Live Simulated', 'Exact Theory / Renewal', 'Paper Reference (grid.mat)', 'Details'}, ...
    'ColumnWidth', {205, 170, 185, 185, '1x'}, 'FontName', 'Consolas', 'FontSize', 11, 'RowName', {});

% =========================================================================
% TAB 2: INFERENCE PLAYGROUND (Left Metrics | Center Chat | Right Settings)
% =========================================================================
tab2 = uitab(tg, 'Title', '  2. Inference Playground (Compare Mode)  ', 'BackgroundColor', C_WHITE);
g2 = uigridlayout(tab2, [1 3]);
g2.ColumnWidth = {295, '1x', 270};
g2.Padding = [8 8 8 8];
g2.ColumnSpacing = 8;
g2.BackgroundColor = C_WHITE;

% ---- Far-Left Panel: Live Comparison Metrics & Bar Chart ----
pT2Left = uipanel(g2, 'Title', 'Live Comparison Metrics (Left vs. Right)', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', ...
    'BackgroundColor', C_WHITE, 'ForegroundColor', C_BURG);
gT2Left = uigridlayout(pT2Left, [2 1]);
gT2Left.RowHeight = {'1.25x', '0.85x'};
gT2Left.Padding = [6 6 6 6]; gT2Left.RowSpacing = 6;
gT2Left.BackgroundColor = C_WHITE;

tblT2Met = uitable(gT2Left, ...
    'ColumnName', {'Metric', 'Left', 'Right'}, ...
    'ColumnWidth', {108, 82, '1x'}, 'FontName', 'Consolas', 'FontSize', 10, 'RowName', {});
axT2Bar = uiaxes(gT2Left);
styleAxes(axT2Bar, 'Throughput & Cloud Passes', '', 'Value');

% ---- Center Split Compare Workspace ----
centerG = uigridlayout(g2, [3 1]);
centerG.RowHeight = {32, '1x', 102};
centerG.Padding = [0 0 0 0]; centerG.RowSpacing = 6;
centerG.BackgroundColor = C_WHITE;

barG = uigridlayout(centerG, [1 2]);
barG.ColumnWidth = {255, '1x'}; barG.Padding = [2 0 2 0]; barG.BackgroundColor = C_WHITE;
lblEngine = uilabel(barG, 'Text', 'Engine: Checking...', ...
    'FontName', 'Consolas', 'FontSize', 10.5, 'FontWeight', 'bold', 'FontColor', C_WINE);
uilabel(barG, 'Text', 'Tokens: [GREEN] Accepted  [BLUE] Bonus  [AMBER] Replaced  [RED] CRC Drop  [GRAY] Direct', ...
    'FontName', 'Segoe UI', 'FontSize', 9.5, 'FontWeight', 'bold', 'FontColor', C_INK, 'HorizontalAlignment', 'right');

splitG = uigridlayout(centerG, [1 2]);
splitG.ColumnWidth = {'1x', '1x'}; splitG.Padding = [0 0 0 0]; splitG.ColumnSpacing = 8;
splitG.BackgroundColor = C_WHITE;

pOutA = uipanel(splitG, 'Title', 'Left Output', 'FontName', 'Segoe UI', 'FontSize', 11, ...
    'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gOutA = uigridlayout(pOutA, [1 1]); gOutA.Padding = [4 4 4 4]; gOutA.BackgroundColor = C_WHITE;
htmlOutA = uihtml(gOutA, 'HTMLSource', makeComparePlaceholder('Left pane ready. Adjust Run Settings on the right and enter a prompt below.'));

pOutB = uipanel(splitG, 'Title', 'Right Output', 'FontName', 'Segoe UI', 'FontSize', 11, ...
    'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gOutB = uigridlayout(pOutB, [1 1]); gOutB.Padding = [4 4 4 4]; gOutB.BackgroundColor = C_WHITE;
htmlOutB = uihtml(gOutB, 'HTMLSource', makeComparePlaceholder('Right pane ready. Adjust Run Settings on the right and enter a prompt below.'));

% Bottom Shared Prompt Composer
pComp = uipanel(centerG, 'BackgroundColor', C_BLUSH, 'BorderType', 'line');
compG = uigridlayout(pComp, [2 2]);
compG.ColumnWidth = {'1x', 142}; compG.RowHeight = {44, 34};
compG.Padding = [8 6 8 6]; compG.RowSpacing = 5; compG.ColumnSpacing = 8;
compG.BackgroundColor = C_BLUSH;

txtPrompt = uitextarea(compG, 'Value', {''}, 'Placeholder', 'Type or paste a prompt to run on both Left and Right panes...', ...
    'FontName', 'Segoe UI', 'FontSize', 11);
txtPrompt.Layout.Row = [1 2]; txtPrompt.Layout.Column = 1;

btnRunCompare = uibutton(compG, 'push', 'Text', 'Run Compare', ...
    'FontName', 'Segoe UI', 'FontSize', 12, 'FontWeight', 'bold', ...
    'BackgroundColor', C_BURG, 'FontColor', C_WHITE);
btnRunCompare.Layout.Row = 1; btnRunCompare.Layout.Column = 2;
btnClearChat = uibutton(compG, 'push', 'Text', 'Clear Output', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', ...
    'BackgroundColor', C_WHITE, 'FontColor', C_INK);
btnClearChat.Layout.Row = 2; btnClearChat.Layout.Column = 2;

% ---- Far-Right Panel: Consolidated Run Settings (2 Canonical Modes!) ----
pRight = uipanel(g2, 'Title', 'Run Settings', ...
    'FontName', 'Segoe UI', 'FontSize', 11, 'FontWeight', 'bold', ...
    'BackgroundColor', C_SLATE, 'ForegroundColor', C_BURG);
gRight = uigridlayout(pRight, [6 1]);
gRight.RowHeight = {52, 148, 26, 0, 196, '1x'}; % Row 4 = Config A uplink (collapsed in Mode 1!)
gRight.Padding = [7 5 7 5]; gRight.RowSpacing = 5;
gRight.BackgroundColor = C_SLATE;

% 1. Canonical Compare Mode selector
pModeBox = uipanel(gRight, 'BorderType', 'none', 'BackgroundColor', C_BLUSH);
gModeBox = uigridlayout(pModeBox, [2 1]); gModeBox.RowHeight = {17, 26};
gModeBox.Padding = [6 4 6 4]; gModeBox.RowSpacing = 3; gModeBox.BackgroundColor = C_BLUSH;
uilabel(gModeBox, 'Text', 'Compare Mode:', 'FontWeight', 'bold', 'FontSize', 10, 'FontColor', C_BURG);
ddCmpMode = uidropdown(gModeBox, ...
    'Items', {'Direct (1.7B) vs. Speculative', 'Speculative A vs. Speculative B'}, ...
    'ItemsData', {'dir_vs_spec', 'spec_vs_spec'}, 'Value', 'dir_vs_spec', 'FontSize', 9.8);

% 2. Shared Parameters (apply to both Left & Right)
pShared = uipanel(gRight, 'Title', 'Shared Generation Settings', 'FontSize', 10, ...
    'FontWeight', 'bold', 'BackgroundColor', C_WHITE);
gSh = uigridlayout(pShared, [5 2]); gSh.ColumnWidth = {88, '1x'}; gSh.RowHeight = {21, 21, 21, 21, 21};
gSh.Padding = [6 4 6 4]; gSh.RowSpacing = 3; gSh.BackgroundColor = C_WHITE;
uilabel(gSh, 'Text', 'Prompt Input:', 'FontWeight', 'bold', 'FontSize', 9.8);
ddT2PromptSrc = uidropdown(gSh, 'Items', {'Custom Prompt', 'Corpus Preset (#1-#50)'}, ...
    'ItemsData', {'custom', 'preset'}, 'Value', 'custom', 'FontSize', 9.3);
uilabel(gSh, 'Text', 'Corpus Prompt:', 'FontWeight', 'bold', 'FontSize', 9.8);
ddT2PresetPrompt = uidropdown(gSh, 'Items', promptLabels, ...
    'ItemsData', 1:nPrompts, 'Value', min(21, nPrompts), 'Enable', 'off', 'FontSize', 9.2);
uilabel(gSh, 'Text', 'RTT Profile:', 'FontWeight', 'bold', 'FontSize', 9.8);
ddT2Prof = uidropdown(gSh, 'Items', {'WAN (20 ms)','MEC (5 ms)'}, 'ItemsData', {'wan','mec'}, 'Value', 'wan', 'FontSize', 9.3);
uilabel(gSh, 'Text', 'Max Tokens:', 'FontWeight', 'bold', 'FontSize', 9.8);
spT2Tok = uispinner(gSh, 'Limits', [16 128], 'Value', 48, 'Step', 8, 'FontSize', 9.8);
uilabel(gSh, 'Text', 'Seed:', 'FontWeight', 'bold', 'FontSize', 9.8);
spT2Seed = uispinner(gSh, 'Limits', [1 9999], 'Value', P.seed, 'Step', 1, 'FontSize', 9.8);

% 3. Note shown only in Mode 1 (Direct 1.7B on Left)
lblLeftDirectNote = uilabel(gRight, 'Text', 'Left: Direct SmolLM2-1.7B (no uplink valves)', ...
    'FontSize', 9.6, 'FontWeight', 'bold', 'FontColor', [0.30 0.36 0.44], 'WordWrap', 'on');

% 4. Config A Uplink Panel (ONLY visible in Mode 2: Speculative A vs. Speculative B)
pUplinkA = uipanel(gRight, 'Title', 'Left Uplink (Speculative A)', 'FontSize', 10, ...
    'FontWeight', 'bold', 'BackgroundColor', C_WHITE, 'ForegroundColor', C_WINE, 'Visible', 'off');
uplA = buildUplinkValves(pUplinkA, 'QPSK', 'none', 'uniform', 8, 5, 6);

% 5. Config B Uplink Panel (Always visible — drives Right Speculative pane)
pUplinkB = uipanel(gRight, 'Title', 'Right Uplink (Speculative)', 'FontSize', 10, ...
    'FontWeight', 'bold', 'BackgroundColor', C_WHITE, 'ForegroundColor', C_BURG);
uplB = buildUplinkValves(pUplinkB, 'QPSK', 'none', 'uniform', 8, 5, 12);

% ---- Wire Callbacks ----
ddT1Tier.ValueChangedFcn         = @(~,~) onTierChanged();
ddT1Prompt.ValueChangedFcn       = @(~,~) onPromptChanged();
btnT1Point.ButtonPushedFcn       = @(~,~) runTab1SinglePoint();
btnT1Sweep.ButtonPushedFcn       = @(~,~) runTab1NarrowSweep();
ddCmpMode.ValueChangedFcn        = @(~,~) onCompareModeChanged();
ddT2PromptSrc.ValueChangedFcn    = @(~,~) onT2PromptSourceChanged(true);
ddT2PresetPrompt.ValueChangedFcn = @(~,~) onT2PromptSourceChanged(false);
btnRunCompare.ButtonPushedFcn    = @(~,~) runTab2Compare();
btnClearChat.ButtonPushedFcn     = @(~,~) clearCompareOutputs();
btnReset.ButtonPushedFcn         = @(~,~) resetAllDefaults();

% Initial populate
populateCorpusTable();
onTierChanged();
onCompareModeChanged();
checkEngineStatus();

% Return handles for automated testing
app = struct( ...
    'fig', fig, 'tg', tg, ...
    'runT1Point', @runTab1SinglePoint, ...
    'runT1Sweep', @runTab1NarrowSweep, ...
    'runT2Compare', @runTab2Compare, ...
    'reset', @resetAllDefaults, ...
    'tblT1Met', tblT1Met, 'tblT1Tiers', tblT1Tiers, ...
    'tblT2Met', tblT2Met, 'txtPrompt', txtPrompt, ...
    'ddCmpMode', ddCmpMode, 'uplA', uplA, 'uplB', uplB, ...
    'ddT1Tier', ddT1Tier, 'ddT1Prompt', ddT1Prompt, ...
    'ddT1Code', ddT1Code, 'spT1Eb', spT1Eb, ...
    'ddT2PromptSrc', ddT2PromptSrc, 'ddT2PresetPrompt', ddT2PresetPrompt, ...
    'axT1Const', axT1Const, 'axT1Curve', axT1Curve, 'axT2Bar', axT2Bar);

% =========================================================================
% NESTED HELPERS
% =========================================================================

    function uv = buildUplinkValves(parent, defMod, defCode, defLaw, defNb, defGam, defEb)
        gg = uigridlayout(parent, [6 2]);
        gg.ColumnWidth = {80, '1x'};
        gg.RowHeight = {22, 22, 22, 22, 22, 22};
        gg.Padding = [6 3 6 3]; gg.RowSpacing = 3; gg.ColumnSpacing = 5;
        gg.BackgroundColor = C_WHITE;

        uilabel(gg, 'Text', 'Modulation:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.ddMod = uidropdown(gg, 'Items', {'BPSK','QPSK','16QAM'}, 'Value', defMod, 'FontSize', 9.3);

        uilabel(gg, 'Text', 'FEC:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.ddCode = uidropdown(gg, 'Items', {'CRC-16 only','Hamming(7,4)'}, ...
            'ItemsData', {'none','hamming'}, 'Value', defCode, 'FontSize', 9.3);

        uilabel(gg, 'Text', 'PCM Law:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.ddLaw = uidropdown(gg, 'Items', {'Uniform','mu-Law (255)'}, ...
            'ItemsData', {'uniform','mulaw'}, 'Value', defLaw, 'FontSize', 9.3);

        uilabel(gg, 'Text', 'PCM Bits:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.ddNb = uidropdown(gg, 'Items', {'2 b','3 b','4 b','6 b','8 b'}, ...
            'ItemsData', [2 3 4 6 8], 'Value', defNb, 'FontSize', 9.3);

        uilabel(gg, 'Text', 'Lookahead:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.ddGam = uidropdown(gg, 'Items', {'gamma = 1','gamma = 3','gamma = 5','gamma = 7'}, ...
            'ItemsData', [1 3 5 7], 'Value', defGam, 'FontSize', 9.3);

        uilabel(gg, 'Text', 'Eb/N0:', 'FontWeight', 'bold', 'FontSize', 9.6);
        uv.spEb = uispinner(gg, 'Limits', [0 16], 'Value', defEb, 'Step', 1, ...
            'ValueDisplayFormat', '%d dB', 'FontSize', 9.6);
    end

    function onCompareModeChanged()
        isDualSpec = strcmp(ddCmpMode.Value, 'spec_vs_spec');
        if isDualSpec
            lblLeftDirectNote.Visible = 'off';
            pUplinkA.Visible = 'on';
            pUplinkB.Title = 'Right Uplink (Speculative B)';
            gRight.RowHeight = {52, 148, 0, 192, 192, '1x'};
        else
            lblLeftDirectNote.Visible = 'on';
            pUplinkA.Visible = 'off';
            pUplinkB.Title = 'Right Uplink (Speculative)';
            gRight.RowHeight = {52, 148, 26, 0, 196, '1x'};
        end
        updateComparePaneTitles();
    end

    function onT2PromptSourceChanged(isSrcToggle)
        if strcmp(ddT2PromptSrc.Value, 'custom')
            ddT2PresetPrompt.Enable = 'off';
            setBusy('Tab 2: Custom Prompt mode (type or paste any prompt below).');
        else
            ddT2PresetPrompt.Enable = 'on';
            if isSrcToggle && ddT1Prompt.Value > 0
                ddT2PresetPrompt.Value = ddT1Prompt.Value;
            end
            pid = ddT2PresetPrompt.Value;
            txtPrompt.Value = cellstr(splitlines(string(promptTexts{pid})));
            r0k = T.first(pid); r1k = T.last(pid);
            setBusy(sprintf('Loaded %s (Tab 1 Trace: %d pos, H=%.2f b, a0=%.3f).', ...
                promptShortTag{pid}, r1k - r0k + 1, mean(T.Hq(r0k:r1k)), mean(T.alpha0(r0k:r1k))));
        end
    end

    function updateComparePaneTitles()
        if strcmp(ddCmpMode.Value, 'dir_vs_spec')
            pOutA.Title = 'Left — Direct Cloud (SmolLM2-1.7B)';
            pOutB.Title = ['Right — ' describeUplink(uplB)];
        else
            pOutA.Title = ['Left (A) — ' describeUplink(uplA)];
            pOutB.Title = ['Right (B) — ' describeUplink(uplB)];
        end
    end

    function s = describeUplink(uv)
        cTag = 'CRC-16'; if strcmp(uv.ddCode.Value, 'hamming'), cTag = 'Hamming+CRC'; end
        lTag = 'uni'; if strcmp(uv.ddLaw.Value, 'mulaw'), lTag = 'mu-law'; end
        s = sprintf('Speculative (%s | %s | %d dB | g=%d | %db %s)', ...
            uv.ddMod.Value, cTag, round(uv.spEb.Value), uv.ddGam.Value, uv.ddNb.Value, lTag);
    end

    function setBusy(msg)
        lblStatus.Text = msg;
        drawnow;
    end

    function populateCorpusTable()
        e12 = [];
        if ~isempty(H_paper), e12 = find(H_paper.EbN0dB == 12); end
        rows = cell(numel(Ssrc.tierOrder), 5);
        for ii = 1:numel(Ssrc.tierOrder)
            tr = Ssrc.tierOrder(ii);
            rows{ii,1} = Ssrc.tierNames{tr};
            rows{ii,2} = sprintf('%d', Ssrc.nTier(tr));
            rows{ii,3} = sprintf('%.2f', Ssrc.HqTier(tr));
            rows{ii,4} = sprintf('%.3f', Ssrc.alpha0Tier(tr));
            if ~isempty(e12)
                rows{ii,5} = sprintf('%.2fx', H_paper.tierSpeedup(1, tr, 1, e12));
            else
                rows{ii,5} = '-';
            end
        end
        tblT1Tiers.Data = rows;
    end

    function onTierChanged()
        tr = ddT1Tier.Value;
        prevPid = ddT1Prompt.Value;
        if tr == 0
            newItems = [{'All 50 Prompts (Pooled)'}, promptLabels];
            newData  = [0, 1:nPrompts];
        else
            pIds = find(T.promptTier == tr);
            newItems = [{sprintf('All %d in %s (Pooled)', numel(pIds), Ssrc.tierNames{tr})}, promptLabels(pIds)];
            newData  = [0, pIds(:)'];
        end
        ddT1Prompt.Items = newItems;
        ddT1Prompt.ItemsData = newData;
        if ismember(prevPid, newData)
            ddT1Prompt.Value = prevPid;
        else
            ddT1Prompt.Value = 0;
        end
        onPromptChanged();
    end

    function onPromptChanged()
        tr  = ddT1Tier.Value;
        pid = ddT1Prompt.Value;
        if pid > 0
            r0k = T.first(pid); r1k = T.last(pid);
            lblT1SubInfo.Text = sprintf('%s | %d pos | H=%.2fb | a0=%.3f', ...
                promptShortTag{pid}, r1k - r0k + 1, mean(T.Hq(r0k:r1k)), mean(T.alpha0(r0k:r1k)));
            drawCorpusComplexityChart(T.promptTier(pid));
        elseif tr == 0
            lblT1SubInfo.Text = sprintf('Pool: 50 prompts (%d pos) | H=%.2fb | a0=%.3f', T.N, Ssrc.HqMean, Ssrc.alpha0);
            drawCorpusComplexityChart(0);
        else
            lblT1SubInfo.Text = sprintf('Pool: 10 prompts (%d pos) | H=%.2fb | a0=%.3f', Ssrc.nTier(tr), Ssrc.HqTier(tr), Ssrc.alpha0Tier(tr));
            drawCorpusComplexityChart(tr);
        end
    end

    function drawCorpusComplexityChart(selTier)
        ord = Ssrc.tierOrder;
        shortLbl = {'Code', 'Math', 'Reason', 'Sum.', 'RAG'};
        aVals = Ssrc.alpha0Tier(ord);
        hVals = Ssrc.HqTier(ord);

        cla(axT1Corpus);
        yyaxis(axT1Corpus, 'left');
        b = bar(axT1Corpus, 1:5, aVals, 0.55, 'FaceColor', 'flat');
        for ii = 1:5
            if selTier == 0 || ord(ii) == selTier
                b.CData(ii, :) = C_BURG;
            else
                b.CData(ii, :) = [0.78 0.81 0.85];
            end
        end
        ylim(axT1Corpus, [0.55 1.02]);
        ylabel(axT1Corpus, '\alpha_0');
        axT1Corpus.YColor = C_BURG;

        yyaxis(axT1Corpus, 'right');
        plot(axT1Corpus, 1:5, hVals, '-o', 'Color', C_TEAL, 'LineWidth', 1.8, 'MarkerFaceColor', C_TEAL, 'MarkerSize', 5.5);
        ylim(axT1Corpus, [0 2.8]);
        ylabel(axT1Corpus, 'H(q) [b]');
        axT1Corpus.YColor = C_TEAL;

        xticks(axT1Corpus, 1:5); xticklabels(axT1Corpus, shortLbl);
        grid(axT1Corpus, 'on'); box(axT1Corpus, 'on');
        title(axT1Corpus, 'Acceptance \alpha_0 (bars) vs. Draft Entropy H(q) (line)', 'FontSize', 9.5, 'FontWeight', 'bold', 'Color', C_INK);
    end

    function [Tsub, alphaSub, scopeInfo] = getActiveTraceSlice(Dfull)
        tr  = ddT1Tier.Value;
        pid = ddT1Prompt.Value;
        if pid > 0
            pIdx = pid;
            rowMask = (T.prompt == pid);
            scopeInfo = struct('isFullPaper', false, 'isSinglePrompt', true, ...
                'label', promptShortTag{pid}, 'framePromptId', pid, 'frameLabel', promptShortTag{pid});
        elseif tr > 0
            pIdx = find(T.promptTier == tr);
            rowMask = (T.tier == tr);
            scopeInfo = struct('isFullPaper', false, 'isSinglePrompt', false, ...
                'label', Ssrc.tierNames{tr}, 'framePromptId', pIdx(1), ...
                'frameLabel', [promptShortTag{pIdx(1)} ' (1st in tier)']);
        else
            Tsub = T; alphaSub = Dfull.alpha;
            scopeInfo = struct('isFullPaper', true, 'isSinglePrompt', false, ...
                'label', 'All 50 Prompts', 'framePromptId', 1, ...
                'frameLabel', [promptShortTag{1} ' (1st of 50)']);
            return;
        end
        Tsub = struct();
        Tsub.N = sum(rowMask);
        Tsub.qTop = T.qTop(rowMask, :);
        Tsub.qTopIds = T.qTopIds(rowMask, :);
        Tsub.pAtQ = T.pAtQ(rowMask, :);
        Tsub.Hq = T.Hq(rowMask); Tsub.Hp = T.Hp(rowMask); Tsub.alpha0 = T.alpha0(rowMask);
        Tsub.Tq = T.Tq; Tsub.Tp = T.Tp; Tsub.TpGam = T.TpGam;
        first = zeros(numel(pIdx), 1); last = zeros(numel(pIdx), 1);
        promptVec = zeros(Tsub.N, 1); lastOfRow = zeros(Tsub.N, 1);
        off = 0;
        for kk = 1:numel(pIdx)
            len = T.last(pIdx(kk)) - T.first(pIdx(kk)) + 1;
            first(kk) = off + 1; last(kk) = off + len;
            promptVec(first(kk):last(kk)) = kk;
            lastOfRow(first(kk):last(kk)) = last(kk);
            off = off + len;
        end
        Tsub.first = first; Tsub.last = last;
        Tsub.prompt = promptVec; Tsub.lastOfRow = lastOfRow;
        alphaSub = Dfull.alpha(rowMask);
    end

    function runTab1SinglePoint()
        btnT1Point.Enable = 'off'; btnT1Sweep.Enable = 'off';
        modN = ddT1Mod.Value; code = ddT1Code.Value; law = ddT1Law.Value;
        nb = ddT1Nb.Value; g = ddT1Gam.Value; eb = round(spT1Eb.Value);
        prof = ddT1Prof.Value; useScr = logical(ddT1Scr.Value);
        r = P.bitsPerSym(strcmp(P.mods, modN));
        Rc = 1; if strcmp(code, 'hamming'), Rc = 4/7; end

        try
            Dfull = quantize_draft(T, P.K, nb, law, P.mu);
            [Tsub, alphaSub, scopeInfo] = getActiveTraceSlice(Dfull);
            Dsub = quantize_draft(Tsub, P.K, nb, law, P.mu);

            % Short-prompt safety (#23 has 5 pos, #44 has 6 pos)
            gEff = g;
            capNote = '';
            if scopeInfo.isSinglePrompt && Tsub.N <= g
                gEff = max(1, Tsub.N - 1);
                capNote = sprintf(' (g capped to %d for %d-pos prompt)', gEff, Tsub.N);
            end

            setBusy(sprintf('Tab 1: Running %s | %s | %d-b %s | g=%d | %d dB | %s...', ...
                modN, code, nb, law, gEff, eb, scopeInfo.label));

            % 1. Single real frame constellation (explicitly named prompt!)
            rng(P.seed, 'twister');
            rows = (1:gEff)'; cq = cumsum(Dsub.qhat(rows,:), 2);
            s = min(1 + sum(rand(gEff,1) > cq, 2), P.K);
            f = build_frame(Dsub, rows, s, gEff, P, crcCfg);
            [x, nPad] = channel_encode(f, code, r);
            if useScr, xs = scramble(x); else, xs = x; end
            tx = modulate(xs, modN);
            rx = awgn_ebn0(tx, eb, r, Rc);
            yd = demodulate(rx, modN);
            if useScr, y = scramble(yd); else, y = yd; end
            fh = channel_decode(y, code, nPad);
            [~, crcErr] = crcDetect(fh, crcCfg);
            bitErrs = sum(fh ~= f);

            cla(axT1Const);
            plot(axT1Const, real(rx), imag(rx), '.', 'Color', [0.00 0.45 0.74], 'MarkerSize', 8.5); hold(axT1Const, 'on');
            plot(axT1Const, real(tx), imag(tx), '+', 'Color', C_BURG, 'MarkerSize', 10, 'LineWidth', 1.6);
            hold(axT1Const, 'off'); axis(axT1Const, 'equal'); grid(axT1Const, 'on'); box(axT1Const, 'on');
            stStr = 'CRC PASS'; if crcErr, stStr = 'CRC FAIL'; end
            title(axT1Const, sprintf('%s (pos 1..%d) | %s %d dB: %d err — %s', ...
                scopeInfo.frameLabel, gEff, modN, eb, bitErrs, stStr), ...
                'FontSize', 9.2, 'FontWeight', 'bold');
            xlabel(axT1Const, 'In-phase (I)'); ylabel(axT1Const, 'Quadrature (Q)');

            % 2. Live Monte Carlo via src/analysis/run_link.m
            c = struct('gamma', gEff, 'mod', modN, 'code', code, 'EbN0dB', eb);
            isPaperDefault = scopeInfo.isFullPaper && nb == 8 && strcmp(law, 'uniform') && useScr && (gEff == g);
            if isPaperDefault
                Rk = run_link(Tsub, Dsub, c, P);
            else
                Pfast = P;
                if scopeInfo.isSinglePrompt
                    Pfast.maxBlocks = 1500; Pfast.maxFrameErr = 40; Pfast.tauHalfWidth = 0.08;
                else
                    Pfast.maxBlocks = 2500; Pfast.maxFrameErr = 50; Pfast.tauHalfWidth = 0.08;
                end
                Rk = run_link(Tsub, Dsub, c, Pfast);
            end

            % 3. Renewal curve + paper grid overlay + live point
            Evec = 0:0.5:16;
            thVec = theory_link(modN, code, Evec, Rk.Nf, Rk.Ntx);
            pokVec = thVec.Pok;
            if strcmp(modN, '16QAM') && strcmp(code, 'none'), pokVec = thVec.PokSym; end
            tauCurve = tau_theory('renewal', alphaSub, Tsub, gEff, pokVec);

            thPt = theory_link(modN, code, eb, Rk.Nf, Rk.Ntx);
            pokPt = thPt.Pok;
            if strcmp(modN, '16QAM') && strcmp(code, 'none'), pokPt = thPt.PokSym; end
            tauRenPt = tau_theory('renewal', alphaSub, Tsub, gEff, pokPt);

            paperTauStr = 'N/A (custom valves)'; paperFerStr = 'N/A';
            cla(axT1Curve);
            plot(axT1Curve, Evec, tauCurve, '-', 'Color', [0.15 0.18 0.24], 'LineWidth', 1.8); hold(axT1Curve, 'on');
            legEntries = {'Renewal Theory Eq. (4)'};

            if ~isempty(G_paper) && isPaperDefault
                mi = find(strcmp(G_paper.mods, modN)); ci = find(strcmp(G_paper.codes, code));
                gi = find(G_paper.gammas == gEff); ei = find(G_paper.EbN0dB == eb);
                plot(axT1Curve, G_paper.EbN0dB, squeeze(G_paper.tau(mi, ci, gi, :)), 'o', ...
                    'Color', [0.45 0.50 0.58], 'MarkerSize', 5.5, 'LineWidth', 1.1);
                legEntries{end+1} = 'Paper Cache (grid.mat)';
                pTau = G_paper.tau(mi, ci, gi, ei); pFer = G_paper.FER(mi, ci, gi, ei);
                if abs(Rk.tau - pTau) < 1e-9, paperTauStr = sprintf('%.3f (EXACT MATCH)', pTau);
                else, paperTauStr = sprintf('%.3f (d=%.4f)', pTau, Rk.tau - pTau); end
                paperFerStr = sprintf('%.4f', pFer);
            end

            errorbar(axT1Curve, eb, Rk.tau, 1.96*Rk.tauSE, 's', 'Color', C_BURG, ...
                'MarkerFaceColor', C_BURG, 'MarkerSize', 9, 'LineWidth', 1.6);
            legEntries{end+1} = sprintf('Live @ %d dB (%d blks)', eb, Rk.nBlocks);
            hold(axT1Curve, 'off'); grid(axT1Curve, 'on'); box(axT1Curve, 'on');
            xlim(axT1Curve, [0 16]); ylim(axT1Curve, [0.9, max(tauCurve) + 0.4]);
            xlabel(axT1Curve, 'E_b/N_0 (dB)'); ylabel(axT1Curve, 'E[\tau] (tokens/block)');
            title(axT1Curve, sprintf('%s %s | g=%d | %d-b %s | %s', modN, code, gEff, nb, law, scopeInfo.label), ...
                'FontSize', 9.5, 'FontWeight', 'bold');
            legend(axT1Curve, legEntries, 'Location', 'southeast', 'FontSize', 9);

            % 4. Throughput & Telemetry table (with subset-exact alphaKSub!)
            Trtt = P.Trtt; if strcmp(prof, 'mec'), Trtt = 5e-3; end
            TpG = interp1(T.TpGam, T.Tp, gEff); Tp0 = T.Tp(T.TpGam == 0);
            theta0 = 1 / Tp0; airtime = Rk.Ntx / (r * P.S);
            Tblk = gEff * T.Tq + airtime + Trtt + TpG;
            thetaSim = Rk.tau / Tblk; thetaTh = tauRenPt / Tblk;

            qTopK = Tsub.qTop(:, 1:P.K);
            qKnorm = qTopK ./ max(sum(qTopK, 2), eps);
            alphaKSub = mean(sum(min(Tsub.pAtQ(:, 1:P.K), qKnorm), 2));

            pT1Met.Title = sprintf('Link Telemetry — %s | %s | %d dB | Scope: %s', modN, code, eb, scopeInfo.label);
            tblT1Met.Data = { ...
                'Frame / Transmitted Bits', sprintf('Nf=%d, Ntx=%d b', Rk.Nf, Rk.Ntx), sprintf('Eff=%.1f%%', 100*(Rk.Nf-32)/Rk.Nf), '-', sprintf('Airtime = %.2f ms at %d kbps (Rc=%.2f)%s', 1e3*airtime, r*P.S/1e3, Rc, capNote); ...
                'Scrambler Bit Balance',    sprintf('%.1f%% -> %.1f%% ones', 100*mean(f), 100*mean(xs)), '50.0% ideal', '50.3% (scrambled)', sprintf('Mean |tx|^2 = %.3f | Scrambler %s', mean(abs(tx).^2), ternary(useScr,'ON','OFF')); ...
                'Acceptance alpha(n_b)',    sprintf('%.4f', mean(alphaSub)), sprintf('%.2f%% of alpha_K', 100*mean(alphaSub)/max(alphaKSub, eps)), '0.7519 (all, 8b)', sprintf('%d-bit %s PCM over %d positions (%s)', nb, law, Tsub.N, scopeInfo.label); ...
                'Frame Error Rate (FER)',   sprintf('%.4f', Rk.FER), sprintf('%.4f', 1 - pokPt), paperFerStr, sprintf('%d discarded / %d frames (CRC-16)', Rk.nFail, Rk.nBlocks); ...
                'Mean Tokens/Block E[tau]', sprintf('%.3f +- %.3f', Rk.tau, 1.96*Rk.tauSE), sprintf('%.3f (Renewal)', tauRenPt), paperTauStr, sprintf('Cloud passes saved: %.1f%%', 100*(1 - 1/Rk.tau)); ...
                'Throughput Theta (Eq. 3)', sprintf('%.2f tok/s (%.2fx)', thetaSim, thetaSim/theta0), sprintf('%.2f tok/s (%.2fx)', thetaTh, thetaTh/theta0), '-', sprintf('T_blk = %.2f ms (%s RTT) vs 17.69 tok/s', 1e3*Tblk, upper(prof)) ...
            };
            setBusy(sprintf('Tab 1 done [%s]: E[tau]=%.3f (Renewal %.3f) | %.2f tok/s.%s', scopeInfo.label, Rk.tau, tauRenPt, thetaSim, capNote));
        catch ME
            setBusy(['Tab 1 error: ' ME.message]);
        end
        btnT1Point.Enable = 'on'; btnT1Sweep.Enable = 'on';
    end

    function runTab1NarrowSweep()
        btnT1Point.Enable = 'off'; btnT1Sweep.Enable = 'off';
        modN = ddT1Mod.Value; code = ddT1Code.Value; law = ddT1Law.Value;
        nb = ddT1Nb.Value; g = ddT1Gam.Value; prof = ddT1Prof.Value;
        useScr = logical(ddT1Scr.Value);
        r = P.bitsPerSym(strcmp(P.mods, modN));
        Epts = [4 6 8 10];
        if strcmp(modN, '16QAM'), Epts = [8 10 12 14]; end

        try
            Dfull = quantize_draft(T, P.K, nb, law, P.mu);
            [Tsub, alphaSub, scopeInfo] = getActiveTraceSlice(Dfull);
            Dsub = quantize_draft(Tsub, P.K, nb, law, P.mu);
            gEff = g;
            if scopeInfo.isSinglePrompt && Tsub.N <= g
                gEff = max(1, Tsub.N - 1);
            end
            isPaperDefault = scopeInfo.isFullPaper && nb == 8 && strcmp(law, 'uniform') && useScr && (gEff == g);
            t0 = tic;

            simTau = nan(size(Epts)); simSE = nan(size(Epts));
            Nf = 32 + gEff * P.K * (16 + nb); Ntx = Nf;
            for ii = 1:numel(Epts)
                eb = Epts(ii);
                setBusy(sprintf('Narrow Sweep (%d/%d): %s %s g=%d at %d dB [%s]...', ii, numel(Epts), modN, code, gEff, eb, scopeInfo.label));
                c = struct('gamma', gEff, 'mod', modN, 'code', code, 'EbN0dB', eb);
                if isPaperDefault
                    Rk = run_link(Tsub, Dsub, c, P);
                else
                    Pfast = P;
                    if scopeInfo.isSinglePrompt
                        Pfast.maxBlocks = 1500; Pfast.maxFrameErr = 40; Pfast.tauHalfWidth = 0.08;
                    else
                        Pfast.maxBlocks = 2500; Pfast.maxFrameErr = 50; Pfast.tauHalfWidth = 0.08;
                    end
                    Rk = run_link(Tsub, Dsub, c, Pfast);
                end
                simTau(ii) = Rk.tau; simSE(ii) = Rk.tauSE; Nf = Rk.Nf; Ntx = Rk.Ntx;

                Evec = 0:0.5:16;
                thVec = theory_link(modN, code, Evec, Nf, Ntx);
                pokVec = thVec.Pok; if strcmp(modN, '16QAM') && strcmp(code, 'none'), pokVec = thVec.PokSym; end
                tauCurve = tau_theory('renewal', alphaSub, Tsub, gEff, pokVec);

                cla(axT1Curve);
                plot(axT1Curve, Evec, tauCurve, '-', 'Color', [0.15 0.18 0.24], 'LineWidth', 1.8); hold(axT1Curve, 'on');
                legEntries = {'Renewal Theory Eq. (4)'};
                if ~isempty(G_paper) && isPaperDefault
                    mi = find(strcmp(G_paper.mods, modN)); ci = find(strcmp(G_paper.codes, code)); gi = find(G_paper.gammas == gEff);
                    plot(axT1Curve, G_paper.EbN0dB, squeeze(G_paper.tau(mi, ci, gi, :)), 'o', ...
                        'Color', [0.45 0.50 0.58], 'MarkerSize', 5.5, 'LineWidth', 1.1);
                    legEntries{end+1} = 'Paper Cache (grid.mat)';
                end
                errorbar(axT1Curve, Epts(1:ii), simTau(1:ii), 1.96*simSE(1:ii), 's', 'Color', C_BURG, ...
                    'MarkerFaceColor', C_BURG, 'MarkerSize', 8.5, 'LineWidth', 1.5);
                legEntries{end+1} = 'Live Narrow Sweep (\pm95% CI)';
                hold(axT1Curve, 'off'); grid(axT1Curve, 'on'); box(axT1Curve, 'on');
                xlim(axT1Curve, [0 16]); ylim(axT1Curve, [0.9, max(tauCurve) + 0.4]);
                xlabel(axT1Curve, 'E_b/N_0 (dB)'); ylabel(axT1Curve, 'E[\tau] (tokens/block)');
                title(axT1Curve, sprintf('Sweep: %s %s g=%d (%d/%d) | %s', modN, code, gEff, ii, numel(Epts), scopeInfo.label), ...
                    'FontSize', 9.5, 'FontWeight', 'bold');
                legend(axT1Curve, legEntries, 'Location', 'southeast', 'FontSize', 9);
                drawnow;
            end

            rowsOut = cell(numel(Epts), 5);
            Trtt = P.Trtt; if strcmp(prof, 'mec'), Trtt = 5e-3; end
            TpG = interp1(T.TpGam, T.Tp, gEff); Tp0 = T.Tp(T.TpGam == 0);
            Tblk = gEff * T.Tq + Ntx/(r*P.S) + Trtt + TpG;
            for ii = 1:numel(Epts)
                eb = Epts(ii);
                thk = theory_link(modN, code, eb, Nf, Ntx);
                pk = thk.Pok; if strcmp(modN, '16QAM') && strcmp(code, 'none'), pk = thk.PokSym; end
                ren = tau_theory('renewal', alphaSub, Tsub, gEff, pk);
                pStr = 'N/A';
                if ~isempty(G_paper) && isPaperDefault
                    mi = find(strcmp(G_paper.mods, modN)); ci = find(strcmp(G_paper.codes, code));
                    gi = find(G_paper.gammas == gEff); ei = find(G_paper.EbN0dB == eb);
                    pv = G_paper.tau(mi, ci, gi, ei);
                    if abs(simTau(ii) - pv) < 1e-9, pStr = sprintf('%.3f (EXACT)', pv); else, pStr = sprintf('%.3f', pv); end
                end
                thp = simTau(ii) / Tblk;
                rowsOut{ii,1} = sprintf('E[tau] @ %d dB (%s %s)', eb, modN, code);
                rowsOut{ii,2} = sprintf('%.3f +- %.3f', simTau(ii), 1.96*simSE(ii));
                rowsOut{ii,3} = sprintf('%.3f (Renewal)', ren);
                rowsOut{ii,4} = pStr;
                rowsOut{ii,5} = sprintf('Theta = %.2f tok/s (%.2fx vs 17.69)', thp, thp * Tp0);
            end
            pT1Met.Title = sprintf('Link Telemetry — Narrow Sweep (%d-%d dB) | %s | %s | Scope: %s', ...
                Epts(1), Epts(end), modN, code, scopeInfo.label);
            tblT1Met.Data = rowsOut;
            setBusy(sprintf('Narrow sweep complete in %.1f s (%s %s g=%d, %s, rng=%d).', toc(t0), modN, code, gEff, scopeInfo.label, P.seed));
        catch ME
            setBusy(['Sweep error: ' ME.message]);
        end
        btnT1Point.Enable = 'on'; btnT1Sweep.Enable = 'on';
    end

    function mode = checkEngineStatus()
        mode = 'trace';
        try
            opts = weboptions('Timeout', 1.0, 'ContentType', 'json');
            h = webread('http://127.0.0.1:8765/health', opts);
            if isstruct(h) && isfield(h, 'status') && strcmp(h.status, 'ok')
                mode = 'server';
                lblEngine.Text = 'Engine: LIVE LLM (Warm Server :8765)';
                lblEngine.FontColor = C_TEAL;
                return;
            end
        catch
        end
        pyExe = fullfile(root, '.venv', 'Scripts', 'python.exe');
        mdlDir = fullfile(root, 'models', 'SmolLM2-1.7B-Instruct');
        if exist(pyExe, 'file') && exist(mdlDir, 'dir')
            mode = 'cli';
            lblEngine.Text = 'Engine: LIVE LLM (CLI Mode)';
            lblEngine.FontColor = [0.70 0.33 0.04];
        else
            mode = 'trace';
            lblEngine.Text = 'Engine: Trace Replay (Offline MATLAB)';
            lblEngine.FontColor = C_WINE;
        end
    end

    function runTab2Compare()
        promptStr = strtrim(strjoin(txtPrompt.Value, newline));
        if isempty(promptStr)
            setBusy('Tab 2: Enter or paste a prompt in the composer box first.');
            return;
        end
        btnRunCompare.Enable = 'off'; btnClearChat.Enable = 'off';
        engMode = checkEngineStatus();
        updateComparePaneTitles();

        try
            isDualSpec = strcmp(ddCmpMode.Value, 'spec_vs_spec');
            setBusy('Tab 2: Running Left pane...');
            htmlOutA.HTMLSource = makeComparePlaceholder('Running Left configuration...');
            drawnow;
            if isDualSpec
                resA = executeUplinkRun('speculative', uplA, promptStr, engMode, 1);
                lblA = ['Speculative A — ' describeUplink(uplA)];
            else
                resA = executeUplinkRun('direct', uplB, promptStr, engMode, 1);
                lblA = 'Direct Cloud (SmolLM2-1.7B, No Uplink)';
            end
            htmlOutA.HTMLSource = renderComparePaneHtml(resA, promptStr, lblA);
            drawnow;

            setBusy('Tab 2: Running Right pane...');
            htmlOutB.HTMLSource = makeComparePlaceholder('Running Right configuration...');
            drawnow;
            resB = executeUplinkRun('speculative', uplB, promptStr, engMode, 2);
            lblB = describeUplink(uplB);
            htmlOutB.HTMLSource = renderComparePaneHtml(resB, promptStr, lblB);
            drawnow;

            updateLeftMetricsPanel(resA, resB);
            setBusy(sprintf('Compare done | Left: %.2f tok/s (%.2fx)  vs.  Right: %.2f tok/s (%.2fx).', ...
                resA.spec_tok_s, resA.speedup, resB.spec_tok_s, resB.speedup));
        catch ME
            setBusy(['Tab 2 error: ' ME.message]);
        end
        btnRunCompare.Enable = 'on'; btnClearChat.Enable = 'on';
    end

    function updateLeftMetricsPanel(resA, resB)
        isDirA = contains(string(resA.mode), 'direct');
        hqA = sprintf('%.2f b', resA.mean_Hq); if isDirA, hqA = sprintf('Hp=%.2f', resA.mean_Hq); end
        alA = sprintf('%.3f', resA.mean_alpha); if isDirA, alA = 'N/A'; end
        nfA = sprintf('%d b', resA.Nf); if isDirA, nfA = 'None'; end
        pkA = sprintf('%.3f', resA.Pok_theory); if isDirA, pkA = '1.000'; end

        metRows = { ...
            'Throughput',   sprintf('%.2f tok/s', resA.spec_tok_s), sprintf('%.2f tok/s', resB.spec_tok_s); ...
            'Speedup',      sprintf('%.2fx', resA.speedup),         sprintf('%.2fx', resB.speedup); ...
            'Cloud Passes', sprintf('%d', resA.spec_passes),        sprintf('%d', resB.spec_passes); ...
            'Passes Saved', sprintf('%.1f%%', resA.passes_saved_pct), sprintf('%.1f%%', resB.passes_saved_pct); ...
            'Entropy H',    hqA,                                    sprintf('%.2f b', resB.mean_Hq); ...
            'Accept alpha', alA,                                    sprintf('%.3f', resB.mean_alpha); ...
            'E[tau]',       sprintf('%.2f', resA.mean_tau),         sprintf('%.2f', resB.mean_tau); ...
            'CRC Drops',    sprintf('%d', resA.n_crc_drops),        sprintf('%d', resB.n_crc_drops); ...
            'Frame / Pok',  sprintf('%s / %s', nfA, pkA),           sprintf('%db / %.3f', resB.Nf, resB.Pok_theory); ...
            'T_blk (ms)',   sprintf('%.1f ms', resA.Tblk_ms),       sprintf('%.1f ms', resB.Tblk_ms); ...
            'Wall Time',    sprintf('%.2f s', resA.wall_s),         sprintf('%.2f s', resB.wall_s) ...
        };
        if strcmp(ddT2PromptSrc.Value, 'preset')
            pid = ddT2PresetPrompt.Value;
            r0k = T.first(pid); r1k = T.last(pid);
            metRows(end+1, :) = { ...
                'Trace Ref (T1)', ...
                sprintf('H=%.2fb', mean(T.Hq(r0k:r1k))), ...
                sprintf('a0=%.3f', mean(T.alpha0(r0k:r1k))) ...
            };
        end
        tblT2Met.Data = metRows;

        cla(axT2Bar);
        cats = categorical({'Throughput', 'Cloud Passes'});
        cats = reordercats(cats, {'Throughput', 'Cloud Passes'});
        vals = [resA.spec_tok_s, resB.spec_tok_s; resA.spec_passes, resB.spec_passes];
        b = bar(axT2Bar, cats, vals);
        b(1).FaceColor = [0.47 0.53 0.62];
        b(2).FaceColor = C_BURG;
        yMax = max(1, max(vals(:)) * 1.24);
        ylim(axT2Bar, [0 yMax]);
        try
            for jj = 1:2
                xPts = b(jj).XEndPoints;
                yPts = b(jj).YEndPoints;
                lbls = {sprintf('%.1f', yPts(1)), sprintf('%d', round(yPts(2)))};
                text(axT2Bar, xPts, yPts, lbls, 'HorizontalAlignment', 'center', ...
                    'VerticalAlignment', 'bottom', 'FontSize', 8.5, 'FontWeight', 'bold', 'Color', C_INK);
            end
        catch
        end
        grid(axT2Bar, 'on'); box(axT2Bar, 'on');
        legend(axT2Bar, 'Left', 'Right', 'Location', 'northoutside', 'Orientation', 'horizontal', 'FontSize', 8.8);
        title(axT2Bar, 'Throughput (tok/s) & Cloud Passes', 'FontSize', 9.2, 'FontWeight', 'bold');
        drawnow;
    end

    function res = executeUplinkRun(pipe, uv, promptStr, engMode, sideId)
        modN = uv.ddMod.Value; code = uv.ddCode.Value; law = uv.ddLaw.Value;
        nb   = uv.ddNb.Value;  g    = uv.ddGam.Value;  eb  = round(uv.spEb.Value);
        prof = ddT2Prof.Value; maxT = round(spT2Tok.Value); sd = round(spT2Seed.Value);
        activePid = 21;
        if strcmp(ddT2PromptSrc.Value, 'preset'), activePid = ddT2PresetPrompt.Value; end

        if strcmp(engMode, 'server')
            payload = struct('mode', pipe, 'prompt', promptStr, 'gamma', g, ...
                'mod', modN, 'code', code, 'ebn0', eb, 'nb', nb, 'law', law, ...
                'profile', prof, 'max_tokens', maxT, 'seed', sd);
            opts = weboptions('MediaType', 'application/json', 'Timeout', 90, 'ContentType', 'json');
            res = webwrite('http://127.0.0.1:8765/compare', payload, opts);
        elseif strcmp(engMode, 'cli')
            tmpPr  = fullfile(tempdir, sprintf('digdacm_p_%d.txt', sideId));
            tmpOut = fullfile(tempdir, sprintf('digdacm_out_%d.json', sideId));
            fid = fopen(tmpPr, 'w', 'n', 'UTF-8'); fwrite(fid, promptStr, 'char'); fclose(fid);
            pyExe = fullfile(root, '.venv', 'Scripts', 'python.exe');
            script = fullfile(root, 'python', 'live_compare.py');
            cmd = sprintf('"%s" "%s" --mode %s --prompt-file "%s" --gamma %d --mod %s --code %s --ebn0 %g --nb %d --law %s --profile %s --max_tokens %d --seed %d --out "%s"', ...
                pyExe, script, pipe, tmpPr, g, modN, code, eb, nb, law, prof, maxT, sd, tmpOut);
            [st, ~] = system(cmd);
            if st == 0 && exist(tmpOut, 'file')
                res = jsondecode(fileread(tmpOut));
            else
                res = runOfflineTraceSide(pipe, g, modN, code, eb, nb, law, prof, maxT, sd, activePid);
            end
        else
            res = runOfflineTraceSide(pipe, g, modN, code, eb, nb, law, prof, maxT, sd, activePid);
        end
    end

    function res = runOfflineTraceSide(pipe, g, modN, code, eb, nb, law, prof, maxT, sd, pid)
        if nargin < 11 || isempty(pid), pid = 21; end
        r0 = T.first(pid); r1 = T.last(pid);
        D = quantize_draft(T, P.K, nb, law, P.mu);
        rBits = P.bitsPerSym(strcmp(P.mods, modN));
        Rc = 1; if strcmp(code, 'hamming'), Rc = 4/7; end
        rng(sd, 'twister');

        words = {};
        if ~isempty(gensData) && pid <= numel(gensData)
            words = regexp(gensData(pid).generation, '\S+\s*', 'match');
        end
        if isempty(words), words = arrayfun(@(k) sprintf('tok%d ', k), 1:maxT, 'UniformOutput', false); end
        nLim = min(maxT, min(numel(words), r1 - r0));
        Tp0 = T.Tp(T.TpGam == 0); dirTokS = 1 / Tp0;

        if strcmp(pipe, 'direct')
            toks = struct('text', words(1:nLim), 'status', repmat({'direct'}, 1, nLim));
            res = struct('mode', 'direct_trace', 'text', strjoin(words(1:nLim), ''), ...
                'tokens', toks, 'n_tokens', nLim, 'direct_passes', nLim, 'spec_passes', nLim, ...
                'n_accepted', 0, 'n_replaced', 0, 'n_bonus', 0, 'n_crc_drops', 0, ...
                'passes_saved_pct', 0.0, 'mean_Hq', round(mean(T.Hp(r0:r0+nLim-1)), 3), ...
                'mean_alpha', 1.0, 'mean_tau', 1.0, 'Pok_theory', 1.0, 'Nf', 0, 'Ntx', 0, ...
                'airtime_ms', 0.0, 'Tblk_ms', round(1e3*Tp0, 2), ...
                'direct_tok_s', round(dirTokS, 2), 'spec_tok_s', round(dirTokS, 2), ...
                'speedup', 1.0, 'wall_s', 0.1);
            return;
        end

        t = r0; nBlk = 0; nDrop = 0; nAcc = 0; nRep = 0; nBon = 0;
        toks = struct('text', {}, 'status', {}); idxTok = 0;
        Nf = 32 + g * P.K * (16 + nb); Ntx = Nf;
        while idxTok < nLim && t + g <= r1
            nBlk = nBlk + 1;
            rows = (t:t+g-1)'; cq = cumsum(D.qhat(rows,:), 2);
            s = min(1 + sum(rand(g,1) > cq, 2), P.K);
            lin = sub2ind(size(D.qhat), rows, s);
            f = build_frame(D, rows, s, g, P, crcCfg);
            [x, nPad] = channel_encode(f, code, rBits);
            y = scramble(demodulate(awgn_ebn0(modulate(scramble(x), modN), eb, rBits, Rc), modN));
            fh = channel_decode(y, code, nPad);
            [~, crcErr] = crcDetect(fh, crcCfg);
            Nf = numel(f); Ntx = numel(x);
            if crcErr
                nDrop = nDrop + 1; idxTok = idxTok + 1;
                toks(idxTok).text = words{idxTok}; toks(idxTok).status = 'crc_drop';
                t = t + 1;
            else
                tau = verify_block(D.pAt(lin), D.qhat(lin));
                for j = 1:tau
                    if idxTok >= nLim, break; end
                    idxTok = idxTok + 1; toks(idxTok).text = words{idxTok};
                    if j < tau, toks(idxTok).status = 'accepted'; nAcc = nAcc + 1;
                    elseif tau == g + 1, toks(idxTok).status = 'bonus'; nBon = nBon + 1;
                    else, toks(idxTok).status = 'replaced'; nRep = nRep + 1;
                    end
                end
                t = t + tau;
            end
        end
        nTok = max(idxTok, 1); meanTau = nTok / max(nBlk, 1);
        Trtt = P.Trtt; if strcmp(prof, 'mec'), Trtt = 5e-3; end
        airtime = Ntx / (rBits * P.S); TpG = interp1(T.TpGam, T.Tp, g);
        Tblk = g * T.Tq + airtime + Trtt + TpG; specTokS = meanTau / Tblk;
        th = theory_link(modN, code, eb, Nf, Ntx);
        res = struct('mode', 'spec_trace', 'text', strjoin({toks.text}, ''), ...
            'tokens', toks, 'n_tokens', nTok, 'direct_passes', nTok, 'spec_passes', nBlk, ...
            'n_accepted', nAcc, 'n_replaced', nRep, 'n_bonus', nBon, 'n_crc_drops', nDrop, ...
            'passes_saved_pct', round(100*(1 - nBlk/nTok), 1), ...
            'mean_Hq', round(mean(T.Hq(r0:min(r0+nTok-1,r1))), 3), ...
            'mean_alpha', round(mean(D.alpha(r0:min(r0+nTok-1,r1))), 3), ...
            'mean_tau', round(meanTau, 3), 'Pok_theory', round(th.Pok, 4), ...
            'Nf', Nf, 'Ntx', Ntx, 'airtime_ms', round(1e3*airtime, 3), ...
            'Tblk_ms', round(1e3*Tblk, 2), 'direct_tok_s', round(dirTokS, 2), ...
            'spec_tok_s', round(specTokS, 2), 'speedup', round(specTokS/dirTokS, 2), 'wall_s', 0.1);
    end

    function clearCompareOutputs()
        htmlOutA.HTMLSource = makeComparePlaceholder('Left pane cleared. Ready for next prompt.');
        htmlOutB.HTMLSource = makeComparePlaceholder('Right pane cleared. Ready for next prompt.');
        tblT2Met.Data = {};
        cla(axT2Bar); styleAxes(axT2Bar, 'Throughput & Cloud Passes', '', 'Value');
        setBusy('Tab 2 outputs cleared.');
    end

    function resetAllDefaults()
        % Tab 1 reset
        ddT1Tier.Value = 0; ddT1Prompt.Value = 0;
        ddT1Law.Value = 'uniform'; ddT1Nb.Value = 8;
        ddT1Gam.Value = 5; ddT1Scr.Value = 1; ddT1Code.Value = 'none';
        ddT1Mod.Value = 'QPSK'; ddT1Prof.Value = 'wan'; spT1Eb.Value = 8;
        cla(axT1Const); styleAxes(axT1Const, 'Click "Run Single Eb/N0 (Live)" to transmit a frame', 'In-phase (I)', 'Quadrature (Q)');
        cla(axT1Curve); styleAxes(axT1Curve, 'Mean Tokens per Block', 'E_b/N_0 (dB)', 'E[\tau] (tokens/block)');
        pT1Met.Title = 'Link Telemetry — Live Simulation vs. Exact Theory & Paper Cache (grid.mat)';
        tblT1Met.Data = {};
        populateCorpusTable(); onTierChanged();

        % Tab 2 reset
        ddCmpMode.Value = 'dir_vs_spec';
        ddT2PromptSrc.Value = 'custom';
        ddT2PresetPrompt.Value = min(21, nPrompts);
        ddT2PresetPrompt.Enable = 'off';
        ddT2Prof.Value = 'wan'; spT2Tok.Value = 48; spT2Seed.Value = P.seed;
        setUplinkDefaults(uplA, 'QPSK', 'none', 'uniform', 8, 5, 6);
        setUplinkDefaults(uplB, 'QPSK', 'none', 'uniform', 8, 5, 12);
        onCompareModeChanged();
        txtPrompt.Value = {''};
        clearCompareOutputs();
        checkEngineStatus();
        setBusy(sprintf('Ready  |  50 Prompts (%d pos)  |  Seed: %d', T.N, P.seed));
    end

    function setUplinkDefaults(uv, md, cd, lw, nbv, gm, ebv)
        uv.ddMod.Value = md; uv.ddCode.Value = cd; uv.ddLaw.Value = lw;
        uv.ddNb.Value = nbv; uv.ddGam.Value = gm; uv.spEb.Value = ebv;
    end
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end

function styleAxes(ax, ttl, xl, yl)
ax.Color = [1 1 1];
ax.XColor = [0.10 0.12 0.16];
ax.YColor = [0.10 0.12 0.16];
ax.FontName = 'Segoe UI';
ax.FontSize = 9.8;
grid(ax, 'on'); box(ax, 'on');
if ~isempty(ttl), title(ax, ttl, 'FontWeight', 'bold', 'Color', [0.10 0.12 0.16]); end
if ~isempty(xl), xlabel(ax, xl); end
if ~isempty(yl), ylabel(ax, yl); end
end

function s = makeComparePlaceholder(msg)
s = sprintf('<html><body style="font-family:Segoe UI,sans-serif;color:#6B7280;padding:18px;font-size:12.5px;">%s</body></html>', msg);
end

function html = renderComparePaneHtml(res, promptStr, labelStr)
isDir = contains(string(res.mode), 'direct');
toks = res.tokens;
spans = strings(numel(toks), 1);
for ii = 1:numel(toks)
    if iscell(toks), tk = toks{ii}; else, tk = toks(ii); end
    st = string(tk.status);
    txt = replace(escapeHtml(string(tk.text)), newline, '<br>');
    if st == "accepted"
        bg = '#DCFCE7'; fg = '#166534'; bd = '#86EFAC';
    elseif st == "bonus"
        bg = '#DBEAFE'; fg = '#1E40AF'; bd = '#93C5FD';
    elseif st == "crc_drop"
        bg = '#FEE2E2'; fg = '#991B1B'; bd = '#FCA5A5';
    elseif st == "replaced"
        bg = '#FEF3C7'; fg = '#92400E'; bd = '#FCD34D';
    else
        bg = '#F1F5F9'; fg = '#1E293B'; bd = '#CBD5E1';
    end
    spans(ii) = sprintf('<span style="background:%s;color:%s;border-bottom:2px solid %s;padding:1px 2px;border-radius:2px;">%s</span>', bg, fg, bd, txt);
end

hdrBg = '#FDF2F4'; hdrBd = '#6B1228';
if isDir, hdrBg = '#F8FAFC'; hdrBd = '#475569'; end
pStrChar = char(string(promptStr));
if numel(pStrChar) > 260
    pHead = escapeHtml(pStrChar(1:110));
    pTail = escapeHtml(pStrChar(end-129:end));
    pFull = replace(escapeHtml(pStrChar), newline, '<br>');
    promptBlockHtml = sprintf( ...
        '<details style="background:#F8FAFC;border:1px solid #E2E8F0;border-radius:6px;padding:6px 9px;margin-bottom:8px;font-size:11.5px;color:#334155;"><summary style="cursor:pointer;"><b>Prompt (click to expand):</b> %s &hellip; %s</summary><div style="margin-top:6px;padding-top:6px;border-top:1px dashed #CBD5E1;font-size:11px;">%s</div></details>', ...
        replace(pHead, newline, ' '), replace(pTail, newline, ' '), pFull);
else
    pEsc = replace(escapeHtml(pStrChar), newline, '<br>');
    promptBlockHtml = sprintf( ...
        '<div style="background:#F8FAFC;border:1px solid #E2E8F0;border-radius:6px;padding:6px 9px;margin-bottom:8px;font-size:11.5px;color:#334155;"><b>Prompt:</b> %s</div>', pEsc);
end

html = sprintf([ ...
    '<html><body style="font-family:Segoe UI,sans-serif;font-size:12.5px;color:#111827;margin:6px;line-height:1.55;">' ...
    '<div style="background:%s;border:1px solid #E2E8F0;border-left:4px solid %s;padding:5px 9px;border-radius:4px;margin-bottom:8px;font-size:11.5px;font-weight:600;">%s</div>' ...
    '%s' ...
    '<div style="padding:4px 2px;margin-bottom:10px;line-height:1.7;">%s</div>' ...
    '<div style="background:#F8FAFC;border-top:1px solid #CBD5E1;padding:6px 8px;font-family:Consolas,monospace;font-size:11px;color:#334155;">' ...
    '<b>%.2f tok/s (%.2fx)</b> &nbsp;|&nbsp; %d passes (%.1f%% saved) &nbsp;|&nbsp; E[tau]=%.2f &nbsp;|&nbsp; %d CRC drops</div>' ...
    '</body></html>'], ...
    hdrBg, hdrBd, escapeHtml(labelStr), promptBlockHtml, strjoin(spans, ''), ...
    res.spec_tok_s, res.speedup, res.spec_passes, res.passes_saved_pct, res.mean_tau, res.n_crc_drops);
end

function out = escapeHtml(in)
out = char(in);
out = strrep(out, '&', '&amp;');
out = strrep(out, '<', '&lt;');
out = strrep(out, '>', '&gt;');
out = strrep(out, '"', '&quot;');
end
