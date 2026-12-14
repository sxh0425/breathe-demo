function resultFolder = runExperiment(config, operatorWindow, monitor, shouldStop)
% RUNEXPERIMENT 播放连续刺激，记录事件，结束后保存本次实验。
% monitor 包含实验者界面的两个标签，shouldStop 读取鼠标结束请求。

numSegments = config.durationSec / config.segmentDurationSec;
if ~isfinite(numSegments) || config.segmentDurationSec <= 0 || numSegments < 1 || numSegments ~= fix(numSegments)
    error('breathe:InvalidDuration', '正式实验时长必须为 %g 秒的正整数倍。', config.segmentDurationSec);
end
required = {'InitializePsychSound', 'PsychPortAudio', 'GetSecs', 'WaitSecs', 'KbName', 'KbCheck', ...
    'KbQueueCreate', 'KbQueueStart', 'KbQueueFlush', 'KbEventGet', 'KbQueueStop', 'KbQueueRelease'};
missing = required(cellfun(@(name) isempty(which(name)), required));
if ~isempty(missing)
    error('breathe:MissingPsychtoolbox', 'MATLAB 找不到 Psychtoolbox 函数：%s。', strjoin(missing, '、'));
end

screens = get(groot, 'MonitorPositions');
if size(screens, 1) > 1
    if config.participantMonitor > size(screens, 1) || ...
            config.participantMonitor < 1 || config.participantMonitor ~= fix(config.participantMonitor) || ...
            config.participantMonitor == config.experimenterMonitor
        error('请在 defaultConfig.m 中为受试者指定与实验者不同的有效显示器。');
    end
    screen = screens(config.participantMonitor, :);
    participantPosition = screen + [10 45 -20 -95];
else
    % 单屏开发时将受试者窗口放到右侧，保留主窗口左侧可操作区域。
    screen = screens(1, :);
    operatorWindow.Position(1) = screen(1) + 20;
    participantPosition = [screen(1)+0.53*screen(3), screen(2)+80, 0.44*screen(3), screen(4)-160];
end

resultFolder = '';
sampleRate = config.sampleRate;
segmentSamples = config.segmentDurationSec * sampleRate;
segmentStartSamples = (0:numSegments-1)' * segmentSamples + 1;  % MATLAB 从 1 开始索引
segmentOffsets = (segmentStartSamples - 1) / sampleRate;
markerCalls = nan(numSegments, 1);
if config.labSync
    if numSegments > 255 || segmentSamples ~= round(segmentSamples) || ...
            config.segmentDurationSec <= config.triggerLeadSec + max(config.triggerWidthSec, config.syncDurationSec)
        error('请检查分段设置。段号须在 1 至 255 之间，每段须容纳完整同步声和触发脉冲。');
    end
    sendMarker();  % 在播放前确认端口可用，不允许硬件失败后静默运行
    resetPort = onCleanup(@() sendMarker(0));
end
audio = generateAudio(config, config.durationSec);
if config.labSync && config.splitSync
    % 分路输出。左路完整保留原始呼吸刺激，右路每段起点写入一次短音。
    % 只增加通道，不增加时间，也不重新计算段首的吸呼相位。
    beep = syncBeep(config);
    audio(:, 2) = 0;
    for index = 1:numSegments
        first = segmentStartSamples(index);
        audio(first:first+numel(beep)-1, 2) = beep;
    end
end
events = table('Size', [0 10], ...
    'VariableTypes', {'string', 'double', 'double', 'double', 'double', ...
        'double', 'double', 'logical', 'double', 'double'}, ...
    'VariableNames', {'event_type', 'event_index', 'segment_index', 'relative_time', ...
        'absolute_time', 'scheduled_time', 'marker_call_time', 'hardware_marker_sent', ...
        'audio_estimated_time', 'segment_start_sample'});

audioHandle = [];
buffers = nan(numSegments, 1);
participantWindow = [];
queueCreated = false;
queueRunning = false;
nextSegment = 1;
keyCount = 0;
lastKeyTime = NaN;
spaceHeld = false;
audioStart = NaN;
plannedStart = NaN;

try
    InitializePsychSound(1);
    % 联调和正式任务都打开同一默认双声道设备，避免只给单侧送声。
    channels = 1 + double(config.labSync);
    audioHandle = PsychPortAudio('Open', [], 1, 1, sampleRate, channels);
    PsychPortAudio('UseSchedule', audioHandle, 1, numSegments);
    for index = 1:numSegments
        first = segmentStartSamples(index);
        % 只转换当前段。音量已在生成时应用，PTB 要求「通道 × 采样点」。
        segment = single(audio(first:first+segmentSamples-1, :).') / 32768;
        if config.labSync && ~config.splitSync
            % 共享音频线路时给两侧同样的呼吸音。仅复制当前段，节省内存。
            segment = repmat(segment, 2, 1);
        end
        buffers(index) = PsychPortAudio('CreateBuffer', audioHandle, segment);
        if ~PsychPortAudio('AddToSchedule', audioHandle, buffers(index), 1)
            error('无法将第 %d 段音频加入播放队列。', index);
        end
    end
    clear segment

    KbName('UnifyKeyNames');
    spaceKey = KbName('space');
    keyMask = zeros(1, 256);
    keyMask(spaceKey) = 1;
    KbQueueCreate([], keyMask);
    queueCreated = true;
    participantWindow = showParticipant(participantPosition);
    drawnow;
    if shouldStop()
        releaseResources();
        if isvalid(operatorWindow), monitor.status.Text = '已取消'; end
        return
    end

    KbQueueStart();
    queueRunning = true;
    KbQueueFlush([], 3);
    [~, ~, held] = KbCheck();
    spaceHeld = held(spaceKey);
    plannedStart = GetSecs() + 0.15;
    if config.labSync
        % 首段先写码，再启动整个队列。后续各段不重启声卡。
        WaitSecs('UntilTime', plannedStart - config.triggerLeadSec);
        markerCalls(1) = GetSecs();
        sendMarker(1);
    end
    audioStart = PsychPortAudio('Start', audioHandle, [], plannedStart, 1);
    if config.labSync
        WaitSecs(config.triggerWidthSec);
        sendMarker(0);
    end
    if ~isfinite(audioStart) || audioStart <= 0
        error('PsychPortAudio 未返回有效的声音开始时间。');
    end

    nextRefresh = audioStart;
    stoppedEarly = false;
    while true
        audioStatus = PsychPortAudio('GetStatus', audioHandle);
        now = GetSecs();
        if ~audioStatus.Active && now >= max(audioStart, audioStatus.EstimatedStopTime)
            break
        end
        if audioStatus.Active && shouldStop()
            stoppedEarly = true;
            break
        end
        recordSegments(now, numSegments);
        readSpaceEvents(Inf);
        if config.labSync && nextSegment <= numSegments && isnan(markerCalls(nextSegment))
            % 声音由队列按采样点输出。临近下一段时先写码，避免界面刷新占用这段时间。
            target = audioStart + segmentOffsets(nextSegment);
            writeAt = target - config.triggerLeadSec;
            if GetSecs() >= writeAt - 0.025
                WaitSecs('UntilTime', writeAt);
                if GetSecs() < target && ~shouldStop()
                    markerCalls(nextSegment) = GetSecs();
                    sendMarker(nextSegment);
                    WaitSecs(config.triggerWidthSec);
                    sendMarker(0);
                end
                continue
            end
        end
        if now >= nextRefresh && isvalid(operatorWindow)
            refreshMonitor('运行中', now - audioStart);
            nextRefresh = now + 0.25;
        end
        drawnow limitrate
        WaitSecs('YieldSecs', 0.005);
    end

    % 队列自然耗尽时读取最终状态，鼠标请求时提前停止。
    stopMode = 3;
    if stoppedEarly, stopMode = 0; end
    [~, finalBufferPosition, xruns, audioStopEstimate] = PsychPortAudio('Stop', audioHandle, stopMode, 1);
    audioStatus = PsychPortAudio('GetStatus', audioHandle);
    % Stop 返回当前缓冲内的位置，ElapsedOutSamples 才是整个队列的累计采样数。
    playedSamples = min(size(audio, 1), audioStatus.ElapsedOutSamples);
    endTime = audioStopEstimate;
    if ~isfinite(endTime) || endTime < audioStart
        audioStopEstimate = NaN;
        endTime = audioStart + playedSamples / sampleRate;
    end
    WaitSecs('UntilTime', endTime);
    KbQueueStop();
    queueRunning = false;
    actualDuration = endTime - audioStart;
    reachedSegments = nnz(segmentStartSamples <= playedSamples);
    recordSegments(endTime, reachedSegments);
    readSpaceEvents(endTime);
    % 停止状态返回后才知道最终时间窗口，剔除边界后的事件。
    lateKey = events.event_type == "MW_AWARENESS" & events.absolute_time >= endTime;
    events(lateKey, :) = [];
    events(end+1, :) = {"EXP_END", 1, NaN, actualDuration, GetSecs(), ...
        plannedStart + config.durationSec, NaN, false, audioStopEstimate, NaN};
catch err
    releaseResources();
    rethrow(err)
end
releaseResources();

completed = ~stoppedEarly && playedSamples == size(audio, 1);
if config.labSync && any(isnan(markerCalls(1:reachedSegments)))
    warning('部分分段未能提前打标，请检查 events.csv 中的 hardware_marker_sent。');
end
experiment = struct('config', config, 'plannedDurationSec', config.durationSec, ...
    'actualDurationSec', actualDuration, 'segmentDurationSec', config.segmentDurationSec, ...
    'sampleRate', sampleRate, 'scheduledAudioStartTime', plannedStart, ...
    'audioStartEstimate', audioStart, 'segmentStartSamples', segmentStartSamples, ...
    'events', sortrows(events, 'absolute_time'), 'audioStopEstimate', audioStopEstimate, ...
    'endTime', endTime, 'completed', completed, 'stoppedByOperator', stoppedEarly, ...
    'playedStimulusSamples', playedSamples, 'audioFinalBufferPositionSec', finalBufferPosition, ...
    'audioXRuns', xruns, 'finalAudioStatus', audioStatus);

% 数据包含完整预定刺激，提前结束时由 playedStimulusSamples 标识有效范围。
resultsRoot = fullfile(fileparts(mfilename('fullpath')), 'results');
timestamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'));
resultFolder = fullfile(resultsRoot, timestamp);
mkdir(resultFolder);
save(fullfile(resultFolder, 'experiment.mat'), 'experiment');
writetable(experiment.events, fullfile(resultFolder, 'events.csv'));
audiowrite(fullfile(resultFolder, 'stimulus.wav'), audio, sampleRate, 'BitsPerSample', 16);

if isvalid(operatorWindow)
    keyEvents = events(events.event_type == "MW_AWARENESS", :);
    keyCount = height(keyEvents);
    lastKeyTime = NaN;
    if keyCount > 0, lastKeyTime = keyEvents.relative_time(end); end
    status = '播放提前结束';
    if completed
        status = '实验结束';
    elseif stoppedEarly
        status = '实验已提前结束';
    end
    refreshMonitor(status, actualDuration);
end

    function recordSegments(untilTime, lastSegment)
        % 只登记实际到达的段。错过的触发不补发，结束后也不能再发码。
        while nextSegment <= lastSegment && audioStart + segmentOffsets(nextSegment) <= untilTime
            offset = segmentOffsets(nextSegment);
            recordedAt = GetSecs();
            markerAt = markerCalls(nextSegment);
            sent = ~isnan(markerAt);
            events(end+1, :) = {"SEGMENT_START", nextSegment, nextSegment, offset, recordedAt, ...
                plannedStart + offset, markerAt, sent, audioStart + offset, segmentStartSamples(nextSegment)}; %#ok<AGROW>
            nextSegment = nextSegment + 1;
        end
    end

    function readSpaceEvents(untilTime)
        % 按下到释放之间只记录一次，保留键盘队列提供的时间戳。
        keyEvent = KbEventGet([], 0);
        while ~isempty(keyEvent)
            if keyEvent.Pressed && ~spaceHeld && keyEvent.Time >= audioStart && keyEvent.Time < untilTime
                elapsed = keyEvent.Time - audioStart;
                keySegment = min(numSegments, floor(elapsed / config.segmentDurationSec) + 1);
                keyCount = keyCount + 1;
                lastKeyTime = elapsed;
                events(end+1, :) = {"MW_AWARENESS", keyCount, keySegment, elapsed, keyEvent.Time, ...
                    NaN, NaN, false, NaN, NaN}; %#ok<AGROW>
            end
            spaceHeld = logical(keyEvent.Pressed);
            keyEvent = KbEventGet([], 0);
        end
    end

    function refreshMonitor(status, elapsed)
        % 显示刷新只读实验状态，时间和事件来自 PTB。
        elapsed = max(0, elapsed);
        segmentIndex = min(numSegments, floor(elapsed / config.segmentDurationSec) + 1);
        recent = '—';
        if ~isnan(lastKeyTime), recent = sprintf('%.3f 秒', lastKeyTime); end
        monitor.status.Text = status;
        monitor.details.Text = sprintf(['已运行 %.1f 秒     剩余 %.1f 秒\n\n' ...
            '当前音频段 %d / %d\n\n走神觉察 %d 次     最近一次 %s'], ...
            elapsed, max(0, config.durationSec - elapsed), segmentIndex, numSegments, keyCount, recent);
    end

    function releaseResources()
        % 停止并解除队列对缓冲区的引用，先删缓冲再关闭设备。
        if ~isempty(audioHandle)
            status = PsychPortAudio('GetStatus', audioHandle);
            if status.State > 0
                PsychPortAudio('Stop', audioHandle, 0, 1);
            end
            PsychPortAudio('UseSchedule', audioHandle, 0);
            for buffer = buffers(isfinite(buffers))'
                PsychPortAudio('DeleteBuffer', buffer);
            end
            PsychPortAudio('Close', audioHandle);
        end
        if queueRunning, KbQueueStop(); end
        if queueCreated, KbQueueRelease(); end
        if ~isempty(participantWindow) && isvalid(participantWindow), delete(participantWindow); end
    end
end

function window = showParticipant(position)
% 受试者窗口只有固定指导语，实验期间由实验者控制关闭。
window = uifigure('Name', '呼吸任务', 'Position', position, 'Resize', 'off', ...
    'Color', [0.97 0.98 0.99], 'CloseRequestFcn', @(~, ~) [], 'Tag', 'BreathingParticipant');
layout = uigridlayout(window, [1 1], 'Padding', [25 25 25 25], 'BackgroundColor', window.Color);
uilabel(layout, 'Text', sprintf(['请跟随声音节律呼吸，并将注意力集中于自身呼吸。\n\n' ...
    '当意识到自己走神时，请按一下空格键，然后重新关注呼吸。']), ...
    'HorizontalAlignment', 'center', 'WordWrap', 'on', 'FontSize', 24);
end
