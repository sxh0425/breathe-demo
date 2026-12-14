function [beep, envelope] = syncBeep(config)
% SYNCBEEP 按配置生成同步短音，返回单声道 int16 列向量及淡入淡出包络。
% 只在短音两端做 2 毫秒淡入淡出，保留清楚的起点。
count = round(config.syncDurationSec * config.sampleRate);
time = (0:count-1)' / config.sampleRate;
wave = sin(2*pi*config.syncFreqHz*time);
fade = min(round(0.002 * config.sampleRate), floor(count/2));
ramp = linspace(0, 1, fade)';
envelope = ones(count, 1);
envelope(1:fade) = ramp;
envelope(end-fade+1:end) = flipud(ramp);
beep = int16(32767 * config.syncGain * (wave .* envelope));
end
