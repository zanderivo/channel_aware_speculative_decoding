function S = fig_style()
%FIG_STYLE  Shared figure settings: sizes (inches), fonts, colors, and a saver.
%   S.new(w, h)          new light-theme figure of w x h inches
%   S.axes(ax)           apply fonts and grid to an axes
%   S.save(fig, R, name) export a vector PDF to figures/out/ and, on full runs,
%                        copy it to ../TechnicalReport/ when that folder exists

S.col  = 3.45;                 % IEEE column width
S.page = 7.16;                 % IEEE text width (figure*)
S.font = 'Helvetica';
S.fs   = 7;
S.modColor = [0 0.447 0.741; 0.850 0.325 0.098; 0.466 0.674 0.188];   % BPSK, QPSK, 16-QAM
S.modMarker = {'o', 's', '^'};
S.modName = {'BPSK', 'QPSK', '16-QAM'};
S.gColor = [0 0.447 0.741; 0.850 0.325 0.098; 0.494 0.184 0.556; 0.466 0.674 0.188];
S.lawColor = [0 0.447 0.741; 0.850 0.325 0.098];
S.new = @newFig;
S.axes = @styleAxes;
S.save = @saveFig;
end

function fig = newFig(w, h)
fig = figure('Units', 'inches', 'Position', [1 1 w h], 'Visible', 'off', 'Color', 'w');
if exist('theme', 'file'), theme(fig, 'light'); end
end

function styleAxes(ax)
set(ax, 'FontSize', 7, 'FontName', 'Helvetica', 'LineWidth', 0.5, 'Box', 'on', ...
    'TickLength', [0.015 0.015]);
grid(ax, 'on'); ax.GridAlpha = 0.15; ax.MinorGridAlpha = 0.08;
ax.Title.FontWeight = 'normal'; ax.Title.FontSize = 7;
end

function saveFig(fig, R, name)
f = fullfile(R.P.figOut, [name '.pdf']);
exportgraphics(fig, f, 'ContentType', 'vector');
pngDir = fullfile(R.P.figOut, 'png'); if ~exist(pngDir, 'dir'), mkdir(pngDir); end
exportgraphics(fig, fullfile(pngDir, [name '.png']), 'Resolution', 220);   % preview copy
rep = fullfile(R.P.root, '..', 'TechnicalReport');
if ~R.P.quick && exist(rep, 'dir')
    copyfile(f, fullfile(rep, [name '.pdf']));
end
fprintf('  saved %s\n', f);
close(fig);
end
