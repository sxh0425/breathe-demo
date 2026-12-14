function beep = syncBeep(config)
% SYNCBEEP 按配置生成录音用短音，返回单声道 int16 列向量。
% 只在短音两端做 2 毫秒淡入淡出，保留清楚的起点。
count = round(config.syncDurationSec * config.sampleRate);
time = (0:count-1)' / config.sampleRate;
wave = sin(2*pi*config.syncFreqHz*time);
fade = min(round(0.002 * config.sampleRate), floor(count/2));
ramp = linspace(0, 1, fade)';
wave(1:fade) = wave(1:fade) .* ramp;
wave(end-fade+1:end) = wave(end-fade+1:end) .* flipud(ramp);
beep = int16(32767 * config.syncGain * wave);
end
