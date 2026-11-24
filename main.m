function window = main()
% MAIN 启动呼吸节律引导 Demo，管理两个页面、播放、计时与配置。
% 输入：无。输出：可选的窗口句柄，直接输入 main 即可启动。

% 再次运行 main 时回到已有窗口，避免打开第二个播放任务。
window = findall(groot, 'Type', 'figure', 'Tag', 'BreathingDemoWindow');
if ~isempty(window)
    figure(window);
    return
end

defaults = defaultConfig();
configFolder = fullfile(fileparts(mfilename('fullpath')), 'configs');
durationLimits = [1 / defaults.sampleRate, 1800];  % 从一个采样点到 30 分钟
confirmed = [];                                   % 点击确认时保存到内存
player = [];
countdownTimer = [];
experimentStart = [];
background = [0.97 0.98 0.99];
accent = [0.12 0.35 0.54];

% uifigure 创建窗口，uigridlayout 按行列排列组件。隐藏页面同时折叠所在行。
window = uifigure('Name', '呼吸节律引导 Demo', 'Position', [100 100 820 590], ...
    'Color', background, 'Resize', 'off', 'Visible', 'off', 'Tag', 'BreathingDemoWindow');
movegui(window, 'center');
pages = uigridlayout(window, [2 1], 'Padding', [20 16 20 16], ...
    'RowHeight', {'1x', 0}, 'RowSpacing', 0, 'BackgroundColor', background);

% 第一页：调整节律、查看目标时间、试听并确认。
calibrationPage = uigridlayout(pages, [6 1], 'Padding', [0 0 0 0], ...
    'RowHeight', {29, 152, 46, '1x', 23, 34}, 'BackgroundColor', background);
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
inhaleField = uispinner(settings, 'Limits', [1 10], 'RoundFractionalValues', 'on', ...
    'Value', defaults.inhaleBeats, 'ValueChangedFcn', @(~, ~) drawRhythm());
inhaleField.Layout.Row = 2;
inhaleField.Layout.Column = 2;
exhaleField = uispinner(settings, 'Limits', [1 10], 'RoundFractionalValues', 'on', ...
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
uilabel(calibrationPage, 'Text', ...
    '圆点表示每拍一声，吸气为高音，呼气为低音。软件音量为数字增益。');
calibrationButtons = uigridlayout(calibrationPage, [1 5], 'Padding', [0 0 0 0], ...
    'BackgroundColor', background);
previewButton = uibutton(calibrationButtons, 'Text', '循环试听', 'ButtonPushedFcn', @togglePreview);
uibutton(calibrationButtons, 'Text', '确认节律', 'ButtonPushedFcn', @confirmRhythm, ...
    'BackgroundColor', accent, 'FontColor', [1 1 1]);
uibutton(calibrationButtons, 'Text', '保存参数', 'ButtonPushedFcn', @(~, ~) saveConfig(readCalibration()));
loadButton = uibutton(calibrationButtons, 'Text', '加载参数', 'ButtonPushedFcn', @loadCalibration);
resetButton = uibutton(calibrationButtons, 'Text', '恢复默认', 'ButtonPushedFcn', @resetCalibration);

% 第二页：展示已确认节律，可独立设置实验时长并控制播放。
experimentPage = uigridlayout(pages, [6 1], 'Padding', [0 0 0 0], 'Visible', 'off', ...
    'RowHeight', {29, 142, 53, 76, '1x', 34}, 'BackgroundColor', background);
uilabel(experimentPage, 'Text', '实验运行', 'FontSize', 20, 'FontWeight', 'bold');
confirmedPanel = uipanel(experimentPage, 'Title', '已确认节律', 'BackgroundColor', [1 1 1]);
confirmedLabel = uilabel(uigridlayout(confirmedPanel, [1 1], 'BackgroundColor', [1 1 1]), ...
    'FontSize', 14, 'VerticalAlignment', 'center');
durationRow = uigridlayout(experimentPage, [1 4], 'Padding', [0 0 0 0], ...
    'ColumnWidth', {150, 130, 116, '1x'}, 'RowHeight', {30}, 'BackgroundColor', background);
uilabel(durationRow, 'Text', '实验时长（秒）');
durationField = uieditfield(durationRow, 'numeric', 'Limits', durationLimits, ...
    'Value', defaults.durationSec, 'ValueChangedFcn', @durationChanged);
durationPreset = uidropdown(durationRow, 'Items', {'手动输入', '30 秒', '60 秒', '180 秒', '300 秒'}, ...
    'ItemsData', [0 30 60 180 300], 'ValueChangedFcn', @presetChanged);
uilabel(durationRow, 'Text', '可输入正数，最长 30 分钟');

statusGrid = uigridlayout(experimentPage, [2 2], 'Padding', [0 0 0 0], ...
    'RowHeight', {32, 16}, 'BackgroundColor', background);
stateLabel = uilabel(statusGrid, 'FontSize', 16, 'FontWeight', 'bold');
remainingLabel = uilabel(statusGrid, 'FontSize', 16, 'HorizontalAlignment', 'right');
progressTrack = uigridlayout(statusGrid, [1 2], 'Padding', [0 0 0 0], 'ColumnSpacing', 0, ...
    'BackgroundColor', [0.86 0.89 0.92]);
progressTrack.Layout.Row = 2;
progressTrack.Layout.Column = [1 2];
uipanel(progressTrack, 'BackgroundColor', accent, 'BorderType', 'none');
experimentButtons = uigridlayout(experimentPage, [1 4], 'Padding', [0 0 0 0], ...
    'BackgroundColor', background);
experimentButtons.Layout.Row = 6;
startButton = uibutton(experimentButtons, 'Text', '开始实验', 'ButtonPushedFcn', @startExperiment, ...
    'BackgroundColor', accent, 'FontColor', [1 1 1]);
stopButton = uibutton(experimentButtons, 'Text', '停止实验', 'ButtonPushedFcn', @stopExperiment);
uibutton(experimentButtons, 'Text', '返回校准', 'ButtonPushedFcn', @returnToCalibration);
uibutton(experimentButtons, 'Text', '保存参数', 'ButtonPushedFcn', @saveExperiment);

% DeleteFcn 在关闭窗口和通过代码删除窗口时都会运行。
window.DeleteFcn = @(~, ~) releasePlayback();
applyConfig(defaults);
window.Visible = 'on';

    function config = readCalibration()
        % 输入：无。输出：用当前界面设置更新后的完整配置。
        config = defaults;
        config.bpm = bpmField.Value;
        config.inhaleBeats = inhaleField.Value;
        config.exhaleBeats = exhaleField.Value;
        config.volume = volumeSlider.Value / 100;
        config.durationSec = durationField.Value;
    end

    function applyConfig(config)
        % 输入：已验证的配置。更新两个页面的可编辑值，无返回值。
        bpmField.Value = config.bpm;
        inhaleField.Value = config.inhaleBeats;
        exhaleField.Value = config.exhaleBeats;
        volumeSlider.Value = 100 * config.volume;
        durationField.Value = config.durationSec;
        updateVolumeLabel(volumeSlider.Value);
        durationChanged([], []);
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
        hold(rhythmPlot, 'on');
        patch(rhythmPlot, [0 inhaleSec inhaleSec 0], [0.18 0.18 0.82 0.82], ...
            [0.70 0.84 0.95], 'EdgeColor', 'none');
        patch(rhythmPlot, [inhaleSec cycleSec cycleSec inhaleSec], [0.18 0.18 0.82 0.82], ...
            [0.97 0.82 0.63], 'EdgeColor', 'none');
        inhaleTimes = (0:config.inhaleBeats-1) * beatSec;
        exhaleTimes = inhaleSec + (0:config.exhaleBeats-1) * beatSec;
        plot(rhythmPlot, inhaleTimes, 0.68 * ones(size(inhaleTimes)), '.', ...
            'Color', accent, 'MarkerSize', 18);
        plot(rhythmPlot, exhaleTimes, 0.32 * ones(size(exhaleTimes)), '.', ...
            'Color', [0.55 0.27 0.07], 'MarkerSize', 18);
        xline(rhythmPlot, inhaleSec, 'Color', [0.42 0.46 0.50]);
        text(rhythmPlot, inhaleSec / 2, 0.50, '吸气', 'HorizontalAlignment', 'center', 'FontSize', 13);
        text(rhythmPlot, inhaleSec + exhaleSec / 2, 0.50, '呼气', 'HorizontalAlignment', 'center', 'FontSize', 13);
        rhythmPlot.XLim = [-0.15 * beatSec, cycleSec + 0.15 * beatSec];  % 给第一个圆点留出边距
        rhythmPlot.XTick = [0 inhaleSec cycleSec];
        xlabel(rhythmPlot, '时间（秒）');
        hold(rhythmPlot, 'off');
    end

    function togglePreview(~, ~)
        % 输入：按钮和事件，此处不用。开始或停止循环试听，无返回值。
        if ~isempty(player)
            releasePlayback();
            setPreviewControls(false);
            return
        end

        % 拼接至少 60 秒的完整周期，减少声卡重新启动的次数。
        [cycleAudio, sampleRate] = generateAudio(readCalibration());
        repeats = ceil(60 * sampleRate / numel(cycleAudio));
        setPreviewControls(true);
        startPlayer(repmat(cycleAudio, repeats, 1), sampleRate);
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
        releasePlayback();
        setPreviewControls(false);
        confirmed = readCalibration();
        [~, inhaleSec, exhaleSec, cycleSec, breathsPerMin] = rhythmTimes(confirmed);
        confirmedLabel.Text = sprintf(['节拍速度  %g BPM     吸气  %d 拍     呼气  %d 拍\n' ...
            '吸气时间  %.3g 秒     呼气时间  %.3g 秒     呼吸周期  %.3g 秒\n' ...
            '目标呼吸频率  %.3g 次/分钟     播放音量  %.0f%%'], ...
            confirmed.bpm, confirmed.inhaleBeats, confirmed.exhaleBeats, ...
            inhaleSec, exhaleSec, cycleSec, breathsPerMin, 100 * confirmed.volume);
        showReady();
        calibrationPage.Visible = 'off';
        pages.RowHeight = {0, '1x'};
        experimentPage.Visible = 'on';
    end

    function returnToCalibration(~, ~)
        % 输入：按钮和事件，此处不用。释放播放资源并切回校准页，无返回值。
        releasePlayback();
        experimentPage.Visible = 'off';
        pages.RowHeight = {'1x', 0};
        calibrationPage.Visible = 'on';
    end

    function durationChanged(~, ~)
        % 输入：控件和事件，此处不用。按输入秒数匹配对应预设，无返回值。
        durationPreset.Value = 0;
        if ismember(durationField.Value, durationPreset.ItemsData)
            durationPreset.Value = durationField.Value;
        end
        showReady();
    end

    function presetChanged(~, ~)
        % 输入：下拉框和事件，此处不用。选了常用时长时填写输入框，无返回值。
        if durationPreset.Value > 0
            durationField.Value = durationPreset.Value;
            showReady();
        end
    end

    function showReady()
        % 输入：无。显示待开始状态并重置倒计时，无返回值。
        setExperimentControls(false);
        stateLabel.Text = '待开始';
        updateProgress(durationField.Value);
    end

    function startExperiment(~, ~)
        % 输入：按钮和事件，此处不用。用已确认节律开始定时播放，无返回值。
        if ~isempty(player)
            return
        end

        [audio, sampleRate] = generateAudio(confirmed, durationField.Value);
        setExperimentControls(true);
        stateLabel.Text = '运行中';
        updateProgress(durationField.Value);
        % 计时器每 0.2 秒刷新界面，提示音由音频采样点定时。
        countdownTimer = timer('Tag', 'BreathingDemoCountdown', 'ExecutionMode', 'fixedSpacing', ...
            'Period', 0.2, 'TimerFcn', @refreshCountdown);
        startPlayer(audio, sampleRate);
    end

    function startPlayer(audio, sampleRate)
        % 输入：音频采样和采样率。创建唯一的播放对象，非阻塞播放，无返回值。
        try
            newPlayer = audioplayer(audio, sampleRate);
            player = newPlayer;
            % 记录这次创建的对象，避免把旧播放器的结束事件用于下一次播放。
            player.StopFcn = @(~, ~) audioFinished(newPlayer);
            if ~isempty(countdownTimer)
                experimentStart = tic;
                start(countdownTimer);
            end
            play(player);
        catch err
            showPlaybackError(err);
        end
    end

    function audioFinished(source)
        % 输入：刚结束的播放器。试听续播，定时播放结束时关闭计时。
        if ~isequal(source, player)
            return
        end
        if isempty(countdownTimer)
            try
                play(source);  % 重放同一段缓冲，内部周期之间始终按采样点连续排列。
            catch err
                showPlaybackError(err);
            end
        else
            finishExperiment('已结束', 0);
        end
    end

    function refreshCountdown(~, ~)
        % 输入：计时器和事件，此处不用。刷新实验剩余时间，无返回值。
        updateProgress(durationField.Value - toc(experimentStart));
    end

    function updateProgress(remainingSec)
        % 输入：剩余秒数。更新 MM:SS 显示和进度条，无返回值。
        remainingSec = max(0, remainingSec);
        displayedSec = ceil(remainingSec);
        remainingLabel.Text = sprintf('剩余 %02d:%02d', floor(displayedSec / 60), mod(displayedSec, 60));
        fraction = 1 - remainingSec / durationField.Value;
        % 两列的宽度按完成比例分配，第一列显示蓝色填充。
        progressTrack.ColumnWidth = {sprintf('%.6fx', fraction), sprintf('%.6fx', 1 - fraction)};
    end

    function stopExperiment(~, ~)
        % 输入：按钮和事件，此处不用。主动停止并保留当时的进度，无返回值。
        if ~isempty(countdownTimer)
            finishExperiment('已停止', durationField.Value - toc(experimentStart));
        end
    end

    function finishExperiment(status, remainingSec)
        % 输入：要显示的状态和剩余秒数。清理资源并恢复按钮，无返回值。
        releasePlayback();
        stateLabel.Text = status;
        updateProgress(remainingSec);
        setExperimentControls(false);
    end

    function setExperimentControls(isRunning)
        % 输入：实验是否正在运行。同步开始、停止和时长控件，无返回值。
        if isRunning
            enable = 'off';
            stopButton.Enable = 'on';
        else
            enable = 'on';
            stopButton.Enable = 'off';
        end
        startButton.Enable = enable;
        durationField.Enable = enable;
        durationPreset.Enable = enable;
    end

    function releasePlayback()
        % 输入：无。停掉并删除计时器和播放对象；可重复调用，无返回值。
        if ~isempty(countdownTimer)
            stop(countdownTimer);
            delete(countdownTimer);
            countdownTimer = [];
        end
        if ~isempty(player)
            oldPlayer = player;
            player = [];
            % 手动停止时先移除回调，避免把主动停止误认为自然结束并触发续播。
            oldPlayer.StopFcn = [];
            stop(oldPlayer);
            delete(oldPlayer);
        end
    end

    function showPlaybackError(err)
        % 输入：MATLAB 返回的错误对象。恢复对应页面的控件并提示，无返回值。
        releasePlayback();
        if strcmp(experimentPage.Visible, 'on')
            stateLabel.Text = '已停止';
            setExperimentControls(false);
        else
            setPreviewControls(false);
        end
        uialert(window, ['声音播放失败。请检查音频输出设备。' newline err.message], '播放失败');
    end

    function resetCalibration(~, ~)
        % 输入：按钮和事件，此处不用。恢复校准页的四项设置，保留实验时长，无返回值。
        initial = defaults;
        initial.durationSec = durationField.Value;
        applyConfig(initial);
    end

    function saveExperiment(~, ~)
        % 输入：按钮和事件，此处不用。保存已确认节律以及当前实验时长，无返回值。
        config = confirmed;
        config.durationSec = durationField.Value;
        saveConfig(config);
    end

    function saveConfig(config)
        % 输入：要保存的配置。以名为 config 的变量写入 MAT 文件，无返回值。
        try
            if ~isfolder(configFolder)
                mkdir(configFolder);
            end
            saveTime = datetime('now');
            config.savedAt = char(saveTime, 'yyyy-MM-dd HH:mm:ss');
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
        % 校验从文件读入的配置，控件里的参数由控件自身限制。
        if ~isstruct(config) || ~isscalar(config) || ~all(isfield(config, fieldnames(defaults)))
            error('文件中的 config 必须是字段完整的标量结构体。');
        end
        if ~isequal(config.version, defaults.version)
            error('请选择由 V%s 保存的配置文件。', defaults.version);
        end
        fixedFields = {'inhaleFreqHz', 'exhaleFreqHz', 'toneDurationSec', 'sampleRate', 'waveform', 'fadeDurationSec'};
        for index = 1:numel(fixedFields)
            name = fixedFields{index};
            if ~isequal(config.(name), defaults.(name))
                error('固定声音参数 %s 与当前设置不同。', name);
            end
        end

        editableFields = {'bpm', 'inhaleBeats', 'exhaleBeats', 'volume', 'durationSec'};
        limits = {bpmField.Limits, inhaleField.Limits, exhaleField.Limits, volumeSlider.Limits/100, durationField.Limits};
        for index = 1:numel(editableFields)
            name = editableFields{index};
            value = config.(name);
            range = limits{index};
            if ~isa(value, 'double') || ~isscalar(value) || ~isreal(value) || issparse(value) || ...
                    ~(value >= range(1) && value <= range(2))
                error('参数 %s 应为 %g 至 %g 之间的数字。', name, range(1), range(2));
            end
        end
        if mod(config.bpm, bpmField.Step) ~= 0
            error('节拍速度应为 %g 的倍数。', bpmField.Step);
        end
        if mod(config.inhaleBeats, 1) ~= 0 || mod(config.exhaleBeats, 1) ~= 0
            error('吸气和呼气拍数应为整数。');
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

