function logTable = testTrigger(useHardware, config)
% TESTTRIGGER 无被试联调。testTrigger(false) 只发声，testTrigger(true) 先写码再发声。
% 返回本机时间记录。第 1 至 5 码每隔约两秒出现一次，采集开始后再运行。
if nargin == 0
    useHardware = false;
end
if ~isempty(findall(groot, 'Tag', 'BreathingDemoWindow'))
    error('请先关闭呼吸实验窗口，再单独测试打标。');
end
% 直接调用时用系统默认设备，startA 会传入现场选中的播放设备。
if nargin < 2
    config = defaultConfig();
end
beep = syncBeep(config);
InitializePsychSound(1);
player = PsychPortAudio('Open', config.outputDevice, 1, 1, config.sampleRate, 2);
closePlayer = onCleanup(@() PsychPortAudio('Close', player));
PsychPortAudio('FillBuffer', player, single([beep beep].') / 32768);
if useHardware
    sendMarker();
    resetPort = onCleanup(@() sendMarker(0));
    disp('硬件联调，请在脑电采集软件中检查编码 1 至 5。');
else
    disp('仅测试声音，未调用硬件端口。');
end

trial = (1:5)';
markerCall = nan(5, 1);
audioEstimate = nan(5, 1);
firstTime = GetSecs() + 0.5;
for k = 1:5
    WaitSecs('UntilTime', firstTime + (k-1)*2);
    if useHardware
        markerCall(k) = GetSecs();
        sendMarker(k);
    end
    audioEstimate(k) = PsychPortAudio('Start', player, 1, 0, 1);
    if useHardware
        WaitSecs(config.triggerWidthSec);
        sendMarker(0);
    end
    PsychPortAudio('Stop', player, 1, 1);
end
% 该差值只描述本机调用与声卡估计，不代表脑电收到码与实录滴声的时间差。
estimateMs = (audioEstimate - markerCall) * 1000;
logTable = table(trial, markerCall, audioEstimate, estimateMs);
end
