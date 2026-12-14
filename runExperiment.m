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
% 先确认 MME 可用，整场只打开一次设备。正常返回或意外退出都会关闭。
[device, output] = openMME(sampleRate);
closePlayer = onCleanup(@() PsychPortAudio('Close', device));
config.outputDevice = output.DeviceIndex;
config.outputName = output.DeviceName;
resultsRoot = fullfile(fileparts(mfilename('fullpath')), 'results');
timestamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'));
sessionFolder = fullfile(resultsRoot, timestamp);
mkdir(sessionFolder);
prepareAudio(device, config, segmentStartSamples, fullfile(sessionFolder, 'stimulus.wav'));

events = table('Size', [0 10], ...
    'VariableTypes', {'string', 'double', 'double', 'double', 'double', ...
        'double', 'double', 'logical', 'double', 'double'}, ...
    'VariableNames', {'event_type', 'event_index', 'segment_index', 'relative_time', ...
        'absolute_time', 'scheduled_time', 'marker_call_time', 'hardware_marker_sent', ...
        'audio_estimated_time', 'segment_start_sample'});

nextSegment = 1;
keyCount = 0;
lastKeyTime = NaN;
spaceHeld = false;
KbName('UnifyKeyNames');
spaceKey = KbName('space');
keyMask = zeros(1, 256);
keyMask(spaceKey) = 1;
KbQueueCreate([], keyMask);
releaseQueue = onCleanup(@() KbQueueRelease());
participantWindow = showParticipant(participantPosition);
closeParticipant = onCleanup(@() delete(participantWindow));
drawnow;
if shouldStop()
    if isvalid(operatorWindow), monitor.status.Text = '已取消'; end
    return
end

KbQueueStart();
KbQueueFlush([], 3);
[~, ~, held] = KbCheck();
spaceHeld = held(spaceKey);
% 先发第一个码，再请求播放。记录调用前后时刻，无法由此确定耳机出声时间。
if config.labSync
    markerCalls(1) = GetSecs();
    sendMarker(1);
end
playCallTime = GetSecs();
PsychPortAudio('Start', device, 1, 0, 1);
playReturnTime = GetSecs();
if config.labSync
    WaitSecs(config.triggerWidthSec);
    sendMarker(0);
end

nextRefresh = playCallTime;
stoppedEarly = false;
while true
    audioStatus = PsychPortAudio('GetStatus', device);
    if ~audioStatus.Active
        break
    end
    if shouldStop()
        stoppedEarly = true;
        break
    end
    now = GetSecs();
    recordSegments(now, numSegments);
    readSpaceEvents(Inf);
    if config.labSync && nextSegment <= numSegments && isnan(markerCalls(nextSegment))
        % MME 的起播时间戳可能为零。用播放请求时间推算各段起点，提前写码。
        target = playCallTime + segmentOffsets(nextSegment);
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
        refreshMonitor('运行中', now - playCallTime);
        nextRefresh = now + 0.25;
    end
    drawnow limitrate
    WaitSecs('YieldSecs', 0.005);
end

% 自然结束时等到尾部播放完。提前结束时立即请求停止。
PsychPortAudio('Stop', device, double(~stoppedEarly), 1);
endTime = GetSecs();
audioStatus = PsychPortAudio('GetStatus', device);
totalSamples = round(config.durationSec * sampleRate);
playedSamples = min(totalSamples, audioStatus.ElapsedOutSamples);
KbQueueStop();
actualDuration = endTime - playCallTime;
reachedSegments = nnz(segmentStartSamples <= playedSamples);
recordSegments(endTime, reachedSegments);
readSpaceEvents(endTime);
% 停止状态返回后才知道最终时间窗口，剔除边界后的事件。
lateKey = events.event_type == "MW_AWARENESS" & events.absolute_time >= endTime;
events(lateKey, :) = [];
events(end+1, :) = {"EXP_END", 1, NaN, actualDuration, endTime, ...
    playCallTime + config.durationSec, NaN, false, NaN, NaN};

completed = ~stoppedEarly && playedSamples == totalSamples;
if config.labSync && any(isnan(markerCalls(1:reachedSegments)))
    warning('部分分段未能提前打标，请检查 events.csv 中的 hardware_marker_sent。');
end
experiment = struct('config', config, 'plannedDurationSec', config.durationSec, ...
    'actualDurationSec', actualDuration, 'segmentDurationSec', config.segmentDurationSec, ...
    'sampleRate', sampleRate, 'playbackMethod', 'PsychPortAudio MME', ...
    'finalAudioStatus', audioStatus, ...
    'playCallTime', playCallTime, 'playReturnTime', playReturnTime, ...
    'segmentStartSamples', segmentStartSamples, 'events', sortrows(events, 'absolute_time'), ...
    'endTime', endTime, 'completed', completed, 'stoppedByOperator', stoppedEarly, ...
    'playedStimulusSamples', playedSamples);

resultFolder = sessionFolder;
save(fullfile(resultFolder, 'experiment.mat'), 'experiment');
writetable(experiment.events, fullfile(resultFolder, 'events.csv'));

if isvalid(operatorWindow)
    keyEvents = events(events.event_type == "MW_AWARENESS", :);
    keyCount = height(keyEvents);
    lastKeyTime = NaN;
    if keyCount > 0, lastKeyTime = keyEvents.relative_time(end); end
    if completed
        status = '实验结束';
    elseif stoppedEarly
        status = '实验已提前结束';
    else
        status = '音频未完整播放，请检查记录';
    end
    refreshMonitor(status, actualDuration);
end

    function recordSegments(untilTime, lastSegment)
        % 只登记实际到达的段。错过的触发不补发，结束后也不能再发码。
        while nextSegment <= lastSegment && playCallTime + segmentOffsets(nextSegment) <= untilTime
            offset = segmentOffsets(nextSegment);
            recordedAt = GetSecs();
            markerAt = markerCalls(nextSegment);
            sent = ~isnan(markerAt);
            events(end+1, :) = {"SEGMENT_START", nextSegment, nextSegment, offset, recordedAt, ...
                playCallTime + offset, markerAt, sent, NaN, segmentStartSamples(nextSegment)}; %#ok<AGROW>
            nextSegment = nextSegment + 1;
        end
    end

    function readSpaceEvents(untilTime)
        % 按下到释放之间只记录一次，保留键盘队列提供的时间戳。
        keyEvent = KbEventGet([], 0);
        while ~isempty(keyEvent)
            if keyEvent.Pressed && ~spaceHeld && keyEvent.Time >= playCallTime && keyEvent.Time < untilTime
                elapsed = keyEvent.Time - playCallTime;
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

end

function prepareAudio(device, config, segmentStartSamples, filename)
% 在首次打标前完成音频生成、保存和预装，避免分段时重新启动播放。
audio = experimentAudio(config, segmentStartSamples);
if size(audio, 2) == 1
    audio = [audio audio];
end
audiowrite(filename, audio, config.sampleRate, 'BitsPerSample', 16);
% 将写入 WAV 的同一份整数样本转为「声道 × 采样点」。单精度节省长音频内存。
PsychPortAudio('FillBuffer', device, single(audio') / 32768);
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
