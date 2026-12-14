function audio = experimentAudio(config, segmentStartSamples)
% EXPERIMENTAUDIO 输入确认的参数和各段起点，输出用于播放和保存的完整刺激。
% 始终先生成连续的呼吸音。每个起点只叠加同步声，不插入时间或重启节拍。
audio = generateAudio(config, config.durationSec);
if ~config.labSync
    return
end

if config.splitSync
    % 独立分路时，右路只给记录仪，左路的呼吸信号不变。
    audio(:, 2) = 0;
else
    % 方案 A 的同步声也受音量控制，避免低音量时滴声突然过响。
    config.syncGain = min(config.syncGain, config.volume);
end
[beep, envelope] = syncBeep(config);
for index = 1:numel(segmentStartSamples)
    first = segmentStartSamples(index);
    rows = first:first+numel(beep)-1;
    if config.splitSync
        audio(rows, 2) = beep;
    else
        % 用浮点数相加再转回整数。只有两种音相加可能超过满幅时，
        % 才在滴声包络内平滑降低呼吸音，保留其余采样点的原始振幅。
        breath = double(audio(rows, 1));
        if config.volume + config.syncGain > 1
            reduction = (config.volume + config.syncGain - 1) / config.volume;
            breath = breath .* (1 - reduction * envelope);
        end
        audio(rows, 1) = int16(breath + double(beep));
    end
end
end
