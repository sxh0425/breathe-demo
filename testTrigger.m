function logTable = testTrigger(useHardware, config)
% TESTTRIGGER 无被试联调。testTrigger(false) 只发声，testTrigger(true) 先写码再发声。
% 返回本机时间记录。第 1 至 5 码每隔约两秒出现一次，采集开始后再运行。
if nargin == 0
    useHardware = false;
end
if ~isempty(findall(groot, 'Tag', 'BreathingDemoWindow'))
    error('请先关闭呼吸实验窗口，再单独测试打标。');
end
if nargin < 2
    config = defaultConfig();
end
% 与正式任务共用 MME 输出，短音结束后留出静音。
beep = syncBeep(config);
track = zeros(round(0.5 * config.sampleRate), 2);
track(1:numel(beep), :) = double([beep beep]) / 32768;
device = openMME(config.sampleRate);
closePlayer = onCleanup(@() PsychPortAudio('Close', device));
PsychPortAudio('FillBuffer', device, track');
if useHardware
    sendMarker();
    resetPort = onCleanup(@() sendMarker(0));
    disp('硬件联调，请在脑电采集软件中检查编码 1 至 5。');
else
    disp('仅测试声音，未调用硬件端口。');
end

trial = (1:5)';
markerCall = nan(5, 1);
playCall = nan(5, 1);
firstTime = GetSecs() + 0.5;
for k = 1:5
    WaitSecs('UntilTime', firstTime + (k-1)*2);
    if useHardware
        markerCall(k) = GetSecs();
        sendMarker(k);
    end
    playCall(k) = GetSecs();
    PsychPortAudio('Start', device, 1, 0, 1);
    if useHardware
        WaitSecs(config.triggerWidthSec);
        sendMarker(0);
    end
    PsychPortAudio('Stop', device, 1, 1);
end
% 两列均为电脑 A 上的函数调用时刻。实际延迟需要采集设备测量。
logTable = table(trial, markerCall, playCall);
end
