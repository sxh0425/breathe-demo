function [device, output] = openMME(sampleRate)
% OPENMME 按 checkPTB 现场验证的方式打开双声道输出。
% 输入采样率，返回播放句柄和设备信息。调用方负责关闭本次打开的设备。
InitializePsychSound;
devices = PsychPortAudio('GetDevices');
% 设备编号会随电脑和系统状态变化，按接口和名称查找微软声音映射器。
match = strcmpi({devices.HostAudioAPIName}, 'MME') & ...
    startsWith({devices.DeviceName}, 'Microsoft ') & [devices.NrOutputChannels] >= 2;
if nnz(match) ~= 1
    error('无法唯一确定 Microsoft 声音映射器的 MME 输出，请检查电脑 A 的播放设备。');
end
output = devices(match);
fprintf('MME 输出 %d  %s  %g Hz\n', output.DeviceIndex, output.DeviceName, sampleRate);
% 模式 1 只播放，延迟等级 0，左右两个声道。
device = PsychPortAudio('Open', output.DeviceIndex, 1, 0, sampleRate, 2);
end
