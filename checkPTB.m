function checkPTB()
% 放在 V09 文件夹内直接运行。只测试声音，不录音、不打标。
folder = fileparts(mfilename('fullpath'));
file = fullfile(folder, 'preview_A.wav');
if ~isfile(file)
    error('请把 checkPTB.m 和 V09 的 preview_A.wav 放在同一个文件夹。');
end
if ~isempty(findall(groot, 'Tag', 'BreathingDemoWindow'))
    error('请先关闭呼吸实验窗口，再单独测试声音。');
end
[y, fs] = audioread(file);

% 电脑 A 截图中是 3 号设备。编号可能变化，按名称查找同一个 MME 输出。
InitializePsychSound;
devices = PsychPortAudio('GetDevices');
match = strcmpi({devices.HostAudioAPIName}, 'MME') & ...
    startsWith({devices.DeviceName}, 'Microsoft ') & [devices.NrOutputChannels] >= 2;
if nnz(match) ~= 1
    error('无法唯一确定 Microsoft 声音映射器的 MME 输出。请拍下此提示，暂不播放。');
end
output = devices(match);
fprintf('测试输出 %d  %s  %g Hz\n', output.DeviceIndex, output.DeviceName, fs);

% 模式 1 只播放，延迟等级 0，双声道。测试结束或报错时只关闭本次打开的设备。
handle = PsychPortAudio('Open', output.DeviceIndex, 1, 0, fs, 2);
cleanup = onCleanup(@() PsychPortAudio('Close', handle));
PsychPortAudio('FillBuffer', handle, y');
disp('开始播放 12 秒。请观察 LabChart 第 3 通道。');
PsychPortAudio('Start', handle, 1, 0, 1);
PsychPortAudio('Stop', handle, 1, 1);
disp('播放结束。请核对耳机声音和第 3 通道的波形。');
end
