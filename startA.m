function startA()
% STARTA 电脑 A 的现场入口。无参数，选择一次检查或打开实验窗口。
% 请在解压目录运行，避免 MATLAB 调用其他版本的同名文件。
folder = fileparts(mfilename('fullpath'));
if ~strcmpi(pwd, folder)
    error('请将 MATLAB 当前文件夹切换到 %s，再运行 startA。', folder);
end
if ~isempty(findall(groot, 'Tag', 'BreathingDemoWindow'))
    error('请先关闭上一次的呼吸实验窗口，再运行 startA。');
end
items = {'1   声音对照　22 秒　不发码', ...
         '2   五声滴与五个触发码　无被试', ...
         '3   联调　60 秒　每 10 秒打标', ...
         '4   实验　1800 秒　每 300 秒打标'};
[choice, ok] = listdlg('Name', '呼吸实验 · 电脑 A', ...
    'PromptString', '先开启采集，再选择任务。首次请选第 1 项。', ...
    'ListString', items, 'SelectionMode', 'single', 'ListSize', [380 112], ...
    'OKString', '继续', 'CancelString', '取消');
if ~ok
    return
end

% 13 是 Windows WASAPI。只列出可以播放双声道的端点，排除录音及回环输入。
InitializePsychSound(1);
devices = PsychPortAudio('GetDevices', 13);
devices = devices([devices.NrOutputChannels] >= 2);
if isempty(devices)
    error('没有找到双声道 WASAPI 播放设备，请检查电脑 A 的音频设备。');
end
labels = cell(1, numel(devices));
for k = 1:numel(devices)
    labels{k} = sprintf('%d   %s   (%g Hz)', devices(k).DeviceIndex, ...
        devices(k).DeviceName, devices(k).DefaultSampleRate);
end
[selected, ok] = listdlg('Name', '选择电脑 A 的播放输出', ...
    'PromptString', {'先低音量测试，确认耳机和第 3 通道都有信号。', ...
                     '每次按设备名称选择同一输出，编号可能变化。'}, ...
    'ListString', labels, 'SelectionMode', 'single', 'ListSize', [630 135], ...
    'OKString', '使用此输出', 'CancelString', '取消');
if ~ok
    return
end
config = defaultConfig();
config.outputDevice = devices(selected).DeviceIndex;
config.outputName = devices(selected).DeviceName;
% 先确定采样率，再计算节拍、同步声和分段位置，避免直接改变播放速度。
config.sampleRate = devices(selected).DefaultSampleRate;
fprintf('本次播放输出为 %s\n', labels{selected});

if choice == 1
    % 设备默认采样率与对照文件不同时，按相同的节奏重新合成。
    [samples, fs] = audioread(fullfile(folder, 'checkAudio.wav'), 'native');
    if fs ~= config.sampleRate
        fs = config.sampleRate;
        config.inhaleBeats = 5;  % 与现场对照文件一致，仅影响第 1 项
        config.exhaleBeats = 6;
        track = zeros(22*fs, 1, 'int16');
        track(1:10*fs) = generateAudio(config, 10);
        beep = syncBeep(config);
        for second = 12:2:20
            track(second*fs + (1:numel(beep))) = beep;
        end
        samples = [track track];
    end
    device = PsychPortAudio('Open', config.outputDevice, 1, 1, fs, 2);
    closeAudio = onCleanup(@() PsychPortAudio('Close', device));
    PsychPortAudio('FillBuffer', device, single(samples.') / 32768);
    disp('开始录音对照。前 10 秒为呼吸节拍，安静 2 秒后每 2 秒一声滴，共 5 声。');
    PsychPortAudio('Start', device, 1, 0, 1);
    PsychPortAudio('Stop', device, 1, 1);
    disp('播放结束。请回看第 3 通道的完整 22 秒，检查两组声音。');
    return
end

% 开启硬件前显式显示端口和码值，避免误向未知端口写入。
if isempty(which('config_io')) || isempty(which('outp'))
    error('当前 MATLAB 找不到 config_io 或 outp，请在实验室打标电脑上运行。');
end
if choice == 2
    description = '将立即播放 5 声滴并发送码 1 至 5。请勿安排被试。';
elseif config.splitSync
    description = '左路呼吸音，右路同步声。仅限已确认独立分路的设备。分段码 1 至 6。';
else
    description = '方案 A：双耳均能听到呼吸节拍和每段开头的滴声。分段码 1 至 6。';
end
answer = questdlg({description, '已确认本机使用 Cogent 端口 3FF8，且上述编码可用？'}, ...
    '确认实验室接口', '已确认', '取消', '取消');
if ~strcmp(answer, '已确认')
    return
end
if choice == 2
    disp(testTrigger(true, config));
    return
end

% 只修改当次配置，关闭窗口后可重新选时长，不需要手改源文件。
config.labSync = true;
if choice == 3
    config.durationSec = 60;
    config.segmentDurationSec = 10;
else
    config.durationSec = 1800;
    config.segmentDurationSec = 300;
end
window = main(config);
window.Name = [items{choice} '  |  ' labels{selected}];
end
