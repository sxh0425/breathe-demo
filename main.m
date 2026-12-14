function window = main(defaults)
% MAIN 启动界面并返回窗口。单独运行用默认设置，电脑 A 入口可传入本次设置。
if nargin == 0
    defaults = defaultConfig();
end

% 再次运行 main 时回到已有窗口，避免打开第二个播放任务。
window = findall(groot, 'Type', 'figure', 'Tag', 'BreathingDemoWindow');
if ~isempty(window)
    figure(window);
    return
end

configFolder = fullfile(fileparts(mfilename('fullpath')), 'configs');
beatLimits = [1 Inf];                              % 吸气和呼气各从 1 拍起，无上限
confirmed = [];                                   % 点击确认时保存到内存
player = [];
running = false;
stopRequested = false;
closeRequested = false;
background = [0.97 0.98 0.99];
accent = [0.12 0.35 0.54];

% uifigure 创建窗口，uigridlayout 按行列排列组件。隐藏页面同时折叠所在行。
monitors = get(groot, 'MonitorPositions');
if ~ismember(defaults.experimenterMonitor, 1:size(monitors, 1))
    error('请在 defaultConfig.m 中指定有效的实验者显示器编号。');
end
screen = monitors(defaults.experimenterMonitor, :);
windowSize = [820 590];
window = uifigure('Name', '呼吸节律实验', 'Position', [screen(1:2) + (screen(3:4) - windowSize)/2, windowSize], ...
    'Color', background, 'Resize', 'off', 'Visible', 'off', 'Tag', 'BreathingDemoWindow');
pages = uigridlayout(window, [3 1], 'Padding', [20 16 20 16], ...
    'RowHeight', {'1x', 0, 0}, 'RowSpacing', 0, 'BackgroundColor', background);

% 第一页：调整节律、查看目标时间、试听并确认。
calibrationPage = uigridlayout(pages, [5 1], 'Padding', [0 0 0 0], ...
    'RowHeight', {29, 152, 46, '1x', 34}, 'BackgroundColor', background);
uilabel(calibrationPage, 'Text', '个性化呼吸节律校准', 'FontSize', 20, 'FontWeight', 'bold');
settings = uigridlayout(calibrationPage, [4 3], 'Padding', [0 0 0 0], ...
    'ColumnWidth', {160, 260, '1x'}, 'RowHeight', {27, 27, 27, 36}, ...
    'RowSpacing', 8, 'BackgroundColor', background);

settingLabels = {'节拍速度（BPM）', '吸气拍数（拍）', '呼气拍数（拍）', '软件播放音量'};
for row = 1:numel(settingLabels)
    label = uilabel(settings, 'Text', settingLabels{row});
    label.Layout.Row = row;
    label.Layout.Column = 1;
end
bpmField = uispinner(settings, 'Limits', [60 180], 'Step', 5, 'Value', defaults.bpm, ...
    'ValueChangedFcn', @bpmChanged);
bpmField.Layout.Row = 1;
bpmField.Layout.Column = 2;
inhaleField = uispinner(settings, 'Limits', beatLimits, 'UpperLimitInclusive', 'off', 'RoundFractionalValues', 'on', ...
    'Value', defaults.inhaleBeats, 'ValueChangedFcn', @(~, ~) drawRhythm());
inhaleField.Layout.Row = 2;
inhaleField.Layout.Column = 2;
exhaleField = uispinner(settings, 'Limits', beatLimits, 'UpperLimitInclusive', 'off', 'RoundFractionalValues', 'on', ...
    'Value', defaults.exhaleBeats, 'ValueChangedFcn', @(~, ~) drawRhythm());
exhaleField.Layout.Row = 3;
exhaleField.Layout.Column = 2;
volumeSlider = uislider(settings, 'Limits', [0 100], 'Value', 100 * defaults.volume, ...
    'MajorTicks', [], 'MinorTicks', [], 'ValueChangingFcn', @(~, event) updateVolumeLabel(event.Value), ...
    'ValueChangedFcn', @(slider, ~) updateVolumeLabel(slider.Value));
volumeSlider.Layout.Row = 4;
volumeSlider.Layout.Column = 2;
volumeLabel = uilabel(settings);
volumeLabel.Layout.Row = 4;
volumeLabel.Layout.Column = 3;

summary = uilabel(calibrationPage, 'FontSize', 14);
rhythmPlot = uiaxes(calibrationPage, 'Color', [1 1 1], 'FontSize', 12, 'YTick', [], ...
    'Box', 'on', 'YLim', [0 1]);
rhythmPlot.Toolbar.Visible = 'off';
disableDefaultInteractivity(rhythmPlot);
calibrationButtons = uigridlayout(calibrationPage, [1 5], 'Padding', [0 0 0 0], ...
    'BackgroundColor', background);
previewButton = uibutton(calibrationButtons, 'Text', '循环试听', 'ButtonPushedFcn', @togglePreview);
uibutton(calibrationButtons, 'Text', '确认节律', 'ButtonPushedFcn', @confirmRhythm, ...
    'BackgroundColor', accent, 'FontColor', [1 1 1]);
uibutton(calibrationButtons, 'Text', '保存参数', 'ButtonPushedFcn', @(~, ~) saveConfig(readCalibration()));
loadButton = uibutton(calibrationButtons, 'Text', '加载参数', 'ButtonPushedFcn', @loadCalibration);
resetButton = uibutton(calibrationButtons, 'Text', '恢复默认', 'ButtonPushedFcn', @resetCalibration);

% 实验准备页只展示已确认节律和操作按钮。
experimentPage = uigridlayout(pages, [4 1], 'Padding', [0 0 0 0], 'Visible', 'off', ...
    'RowHeight', {29, 142, '1x', 34}, 'BackgroundColor', background);
heading = '实验准备';
if defaults.labSync
    heading = sprintf('实验准备　%g 秒　每 %g 秒打标', defaults.durationSec, defaults.segmentDurationSec);
end
uilabel(experimentPage, 'Text', heading, 'FontSize', 20, 'FontWeight', 'bold');
confirmedPanel = uipanel(experimentPage, 'Title', '已确认节律', 'BackgroundColor', [1 1 1]);
confirmedLabel = uilabel(uigridlayout(confirmedPanel, [1 1], 'BackgroundColor', [1 1 1]), ...
    'FontSize', 14, 'VerticalAlignment', 'center');
experimentButtons = uigridlayout(experimentPage, [1 3], 'Padding', [0 0 0 0], ...
    'BackgroundColor', background);
experimentButtons.Layout.Row = 4;
uibutton(experimentButtons, 'Text', '开始实验', 'ButtonPushedFcn', @beginExperiment, ...
    'BackgroundColor', accent, 'FontColor', [1 1 1]);
uibutton(experimentButtons, 'Text', '返回校准', 'ButtonPushedFcn', @(~, ~) showPage(1));
uibutton(experimentButtons, 'Text', '保存参数', 'ButtonPushedFcn', @(~, ~) saveConfig(confirmed));

% 监控页只在正式实验运行时向实验者显示时间和软件事件。
monitorPage = uigridlayout(pages, [5 1], 'Padding', [0 0 0 0], 'Visible', 'off', ...
    'RowHeight', {29, 32, 124, '1x', 34}, 'BackgroundColor', background);
uilabel(monitorPage, 'Text', '实验者监控', 'FontSize', 20, 'FontWeight', 'bold');
monitor.status = uilabel(monitorPage, 'FontSize', 16, 'FontWeight', 'bold');
monitor.details = uilabel(monitorPage, 'FontSize', 15, 'VerticalAlignment', 'top');
endButton = uibutton(monitorPage, 'Text', '结束实验');
endButton.Layout.Row = 5;
pageList = {calibrationPage, experimentPage, monitorPage};

window.CloseRequestFcn = @closeWindow;
window.DeleteFcn = @(~, ~) releasePreview();
window.WindowButtonDownFcn = @monitorClick;
applyConfig(defaults);
window.Visible = 'on';

    function config = readCalibration()
        % 输入：无。输出：用当前界面设置更新后的完整配置。
        config = defaults;
        config.bpm = bpmField.Value;
        config.inhaleBeats = inhaleField.Value;
        config.exhaleBeats = exhaleField.Value;
        config.volume = volumeSlider.Value / 100;
    end

    function applyConfig(config)
        % 只应用个性化节律，正式实验设置始终来自 defaultConfig。
        bpmField.Value = config.bpm;
        inhaleField.Value = config.inhaleBeats;
        exhaleField.Value = config.exhaleBeats;
        volumeSlider.Value = 100 * config.volume;
        updateVolumeLabel(volumeSlider.Value);
        drawRhythm();
    end

    function bpmChanged(field, ~)
        % 手动输入的 BPM 也按控件的步长对齐，方便和箭头调整保持一致。
        field.Value = field.Step * round(field.Value / field.Step);
        drawRhythm();
    end

    function updateVolumeLabel(percent)
        % 用同一种格式显示拖动中或已经设定的软件音量。
        volumeLabel.Text = sprintf('%.0f%%', percent);
    end

    function drawRhythm()
        % 输入：无。输出：无。按当前参数绘制一个完整的目标呼吸周期。
        config = readCalibration();
        [beatSec, inhaleSec, exhaleSec, cycleSec, breathsPerMin] = rhythmTimes(config);
        summary.Text = sprintf(['单拍 %.3g 秒     吸气 %.3g 秒     呼气 %.3g 秒\n' ...
            '呼吸周期 %.3g 秒     目标呼吸频率 %.3g 次/分钟'], ...
            beatSec, inhaleSec, exhaleSec, cycleSec, breathsPerMin);

        % 色带区分吸呼。高音点画在上方，低音点画在下方，横轴标出分界。
        cla(rhythmPlot);
        if ~isfinite(cycleSec)
            text(rhythmPlot, 0.5, 0.5, '周期时长超出绘图范围', ...
                'Units', 'normalized', 'HorizontalAlignment', 'center');
            return
        end
        hold(rhythmPlot, 'on');
        patch(rhythmPlot, [0 inhaleSec inhaleSec 0], [0.18 0.18 0.82 0.82], ...
            [0.70 0.84 0.95], 'EdgeColor', 'none');
        patch(rhythmPlot, [inhaleSec cycleSec cycleSec inhaleSec], [0.18 0.18 0.82 0.82], ...
            [0.97 0.82 0.63], 'EdgeColor', 'none');
        % 周期很长时只画均匀选取的拍点，避免绘制大量挤在一起的圆点。
        maxDots = 150;
        inhaleTimes = round(linspace(0, config.inhaleBeats-1, min(maxDots, config.inhaleBeats))) * beatSec;
        exhaleTimes = inhaleSec + round(linspace(0, config.exhaleBeats-1, min(maxDots, config.exhaleBeats))) * beatSec;
        plot(rhythmPlot, inhaleTimes, 0.68 * ones(size(inhaleTimes)), '.', ...
            'Color', accent, 'MarkerSize', 18);
        plot(rhythmPlot, exhaleTimes, 0.32 * ones(size(exhaleTimes)), '.', ...
            'Color', [0.55 0.27 0.07], 'MarkerSize', 18);
        xline(rhythmPlot, inhaleSec, 'Color', [0.42 0.46 0.50]);
        text(rhythmPlot, inhaleSec / 2, 0.50, '吸气', 'HorizontalAlignment', 'center', 'FontSize', 13);
        text(rhythmPlot, inhaleSec + exhaleSec / 2, 0.50, '呼气', 'HorizontalAlignment', 'center', 'FontSize', 13);
        rhythmPlot.XLim = [-0.15 * beatSec, cycleSec + 0.15 * beatSec];  % 给第一个圆点留出边距
        rhythmPlot.XTick = unique([0 inhaleSec cycleSec]);
        xlabel(rhythmPlot, '时间（秒）');
        hold(rhythmPlot, 'off');
    end

    function togglePreview(~, ~)
        % 输入：按钮和事件，此处不用。开始或停止循环试听，无返回值。
        if ~isempty(player)
            releasePreview();
            setPreviewControls(false);
            return
        end

        setPreviewControls(true);
        try
            if isempty(defaults.outputDevice)
                playPreview(readCalibration(), 0);
            else
                previewOnDevice(readCalibration());
            end
        catch err
            showPreviewError(err);
        end
    end

    function previewOnDevice(config)
        % 电脑 A 试听固定使用选中的输出。队列只存一拍高音和一拍低音，
        % 按吸呼拍数分别重复，再自动循环，长周期也不用整段分配内存。
        fs = config.sampleRate;
        n = round(fs * 60 / config.bpm);
        high = generateAudio(config, n/fs, 0);
        low = generateAudio(config, n/fs, config.inhaleBeats);
        pair = single([high; low].') / 32768;
        player = PsychPortAudio('Open', config.outputDevice, 1, 1, fs, 2);
        PsychPortAudio('FillBuffer', player, [pair; pair]);
        PsychPortAudio('UseSchedule', player, 1, 2);
        % 采样位置从 0 开始，末尾参数 1 表示保留该段供下一周期重用。
        PsychPortAudio('AddToSchedule', player, 0, config.inhaleBeats, 0, n-1, 0, 1);
        PsychPortAudio('AddToSchedule', player, 0, config.exhaleBeats, n, 2*n-1, 0, 1);
        PsychPortAudio('Start', player, [], 0, 0);
    end

    function playPreview(config, firstBeat)
        % 从指定拍开始试听。周期很长时分段生成，下一段接着当前拍号播放。
        releasePreview();
        samplesPerBeat = round(config.sampleRate * 60 / config.bpm);
        cycleBeats = config.inhaleBeats + config.exhaleBeats;
        targetBeats = ceil(60 * config.sampleRate / samplesPerBeat);
        bufferBeats = targetBeats;
        if cycleBeats <= 2 * targetBeats
            % 短周期优先生成整周期的缓冲，播完后直接重放。
            bufferBeats = ceil(targetBeats / cycleBeats) * cycleBeats;
        end
        duration = bufferBeats * samplesPerBeat / config.sampleRate;
        [audio, sampleRate] = generateAudio(config, duration, firstBeat);
        nextBeat = mod(firstBeat + bufferBeats, cycleBeats);
        onFinished = @play;
        if nextBeat ~= firstBeat
            onFinished = @(~) playPreview(config, nextBeat);
        end
        thisPlayer = audioplayer(audio, sampleRate);
        player = thisPlayer;
        player.StopFcn = @(~, ~) previewFinished(thisPlayer, onFinished);
        play(player);
    end

    function setPreviewControls(isPreviewing)
        % 输入：是否正在试听。同步按钮和可修改参数的控件，无返回值。
        if isPreviewing
            enable = 'off';
            previewButton.Text = '停止试听';
        else
            enable = 'on';
            previewButton.Text = '循环试听';
        end
        controls = {bpmField, inhaleField, exhaleField, volumeSlider, loadButton, resetButton};
        for index = 1:numel(controls)
            controls{index}.Enable = enable;
        end
    end

    function confirmRhythm(~, ~)
        % 输入：按钮和事件，此处不用。停止试听，把节律复制到第二页，无返回值。
        releasePreview();
        setPreviewControls(false);
        confirmed = readCalibration();
        [~, inhaleSec, exhaleSec, cycleSec, breathsPerMin] = rhythmTimes(confirmed);
        confirmedLabel.Text = sprintf(['节拍速度  %g BPM     吸气  %d 拍     呼气  %d 拍\n' ...
            '吸气时间  %.3g 秒     呼气时间  %.3g 秒     呼吸周期  %.3g 秒\n' ...
            '目标呼吸频率  %.3g 次/分钟     播放音量  %.0f%%'], ...
            confirmed.bpm, confirmed.inhaleBeats, confirmed.exhaleBeats, ...
            inhaleSec, exhaleSec, cycleSec, breathsPerMin, 100 * confirmed.volume);
        showPage(2);
    end

    function showPage(page)
        % 同一个主窗口仅展示当前页。
        rows = {0, 0, 0};
        rows{page} = '1x';
        pages.RowHeight = rows;
        for index = 1:numel(pageList)
            pageList{index}.Visible = index == page;
        end
    end

    function beginExperiment(~, ~)
        % 完全释放试听后交给正式实验流程。drawnow 期间允许鼠标结束实验。
        if running
            return
        end
        releasePreview();
        running = true;
        stopRequested = false;
        monitor.status.Text = '准备音频…';
        monitor.details.Text = '';
        endButton.Text = '结束实验';
        endButton.Enable = 'on';
        showPage(3);
        failure = [];
        try
            folder = runExperiment(confirmed, window, monitor, @experimentShouldStop);
            if ~isempty(folder)
                fprintf('实验数据已保存至 %s\n', folder);
            end
        catch err
            failure = err;
        end
        running = false;
        if ~isvalid(window)
            return
        end
        if closeRequested
            delete(window);
            if ~isempty(failure), warning('breathe:ExperimentFailed', '%s', failure.message); end
        elseif ~isempty(failure)
            showPage(2);
            uialert(window, failure.message, '实验未完成');
        else
            endButton.Text = '返回实验准备';
            endButton.Enable = 'on';
        end
    end

    function requested = experimentShouldStop()
        % 每次轮询都读取当前标志，响应运行期间的鼠标请求。
        requested = stopRequested || ~isvalid(window);
    end

    function monitorClick(source, ~)
        % 只处理鼠标点按，空格键不会触发结束按钮。
        if ~isequal(source.CurrentObject, endButton) || ~strcmp(source.SelectionType, 'normal') || ...
                ~strcmp(endButton.Enable, 'on')
            return
        end
        if running
            stopRequested = true;
            endButton.Enable = 'off';
        else
            showPage(2);
        end
    end

    function closeWindow(~, ~)
        % 关窗时先结束正式实验，保存完毕后再关闭主窗口。
        if running
            closeRequested = true;
            stopRequested = true;
        else
            delete(window);
        end
    end

    function previewFinished(source, onFinished)
        % 当前试听段结束后续播，忽略已释放播放器的回调。
        if isequal(source, player)
            try
                onFinished(source);
            catch err
                showPreviewError(err);
            end
        end
    end

    function releasePreview()
        % 先解绑结束回调，再停止并释放试听播放器。
        if ~isempty(player)
            oldPlayer = player;
            player = [];
            if ~isempty(defaults.outputDevice)
                PsychPortAudio('Close', oldPlayer);
                return
            end
            % 手动停止时先移除回调，避免把主动停止误认为自然结束并触发续播。
            oldPlayer.StopFcn = [];
            stop(oldPlayer);
            delete(oldPlayer);
        end
    end

    function showPreviewError(err)
        % 试听失败后恢复校准控件。
        releasePreview();
        setPreviewControls(false);
        uialert(window, ['声音播放失败。请检查音频输出设备。' newline err.message], '播放失败');
    end

    function resetCalibration(~, ~)
        % 恢复校准页的四项设置。
        applyConfig(defaults);
    end

    function saveConfig(config)
        % 个性化文件只保存四个节律参数。
        config = struct('bpm', config.bpm, 'inhaleBeats', config.inhaleBeats, ...
            'exhaleBeats', config.exhaleBeats, 'volume', config.volume);
        try
            if ~isfolder(configFolder)
                mkdir(configFolder);
            end
            saveTime = datetime('now');
            suggestedName = ['config_' char(saveTime, 'yyyyMMdd_HHmmss') '.mat'];
            [file, folder] = uiputfile('*.mat', '保存节律参数', fullfile(configFolder, suggestedName));
            if isequal(file, 0)
                return  % 取消时，MATLAB 返回数字 0。
            end
            save(fullfile(folder, file), 'config');
        catch err
            uialert(window, ['保存参数失败。' newline err.message], '保存失败');
        end
    end

    function loadCalibration(~, ~)
        % 输入：按钮和事件，此处不用。检查文件后才更新界面，失败则保留当前设置。
        [file, folder] = uigetfile('*.mat', '加载节律参数', fullfile(configFolder, '*.mat'));
        if isequal(file, 0)
            return
        end
        try
            data = load(fullfile(folder, file), 'config');
            if ~isfield(data, 'config')
                error('文件缺少 config 结构体。');
            end
            validateConfig(data.config);
        catch err
            uialert(window, ['无法加载参数。' newline err.message], '加载失败');
            return
        end
        applyConfig(data.config);
    end

    function validateConfig(config)
        % 只检查会实际应用的四项值。正式实验时长和声音参数来自默认配置。
        if ~isstruct(config) || ~isscalar(config) || ...
                ~all(isfield(config, {'bpm', 'inhaleBeats', 'exhaleBeats', 'volume'}))
            error('文件中的 config 必须包含 BPM、吸气拍数、呼气拍数和音量。');
        end

        isFiniteNumber = @(value) isa(value, 'double') && isscalar(value) && ...
            isreal(value) && ~issparse(value) && isfinite(value);
        beatFields = {'inhaleBeats', 'exhaleBeats'};
        for index = 1:numel(beatFields)
            value = config.(beatFields{index});
            if ~isFiniteNumber(value) || value < beatLimits(1) || value ~= fix(value)
                error('吸气和呼气拍数必须为至少 %g 拍的整数。', beatLimits(1));
            end
        end

        editableFields = {'bpm', 'volume'};
        limits = {bpmField.Limits, volumeSlider.Limits/100};
        for index = 1:numel(editableFields)
            name = editableFields{index};
            value = config.(name);
            range = limits{index};
            if ~isFiniteNumber(value) || value < range(1) || value > range(2)
                error('参数 %s 应为 %g 至 %g 之间的数字。', name, range(1), range(2));
            end
        end
        if mod(config.bpm, bpmField.Step) ~= 0
            error('节拍速度应为 %g 的倍数。', bpmField.Step);
        end
    end
end

function [beatSec, inhaleSec, exhaleSec, cycleSec, breathsPerMin] = rhythmTimes(config)
% 输入：节律配置。输出：单拍、吸气、呼气、周期秒数以及每分钟呼吸次数。
beatSec = 60 / config.bpm;
inhaleSec = config.inhaleBeats * beatSec;
exhaleSec = config.exhaleBeats * beatSec;
cycleSec = inhaleSec + exhaleSec;
breathsPerMin = 60 / cycleSec;
end

