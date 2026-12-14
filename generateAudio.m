function [audio, sampleRate] = generateAudio(config, durationSec, firstBeat)
% GENERATEAUDIO 生成连续节拍，吸气每拍为高音，呼气每拍为低音。
% 输入：config 为节律参数，durationSec 为播放秒数，firstBeat 为起始拍号。
% 输出：单声道 int16 音频列向量，以及采样率 sampleRate。
% 省略时长时生成一个完整周期。正式实验从拍号 0 一次生成，firstBeat 仅供试听续播。

sampleRate = config.sampleRate;
samplesPerBeat = round(sampleRate * 60 / config.bpm);
beatsPerCycle = config.inhaleBeats + config.exhaleBeats;
if nargin < 2
    totalSamples = beatsPerCycle * samplesPerBeat;
else
    totalSamples = round(durationSec * sampleRate);
end
if nargin < 3
    firstBeat = 0;
end

% 在同一时间轴上生成高音和低音。每个采样点相隔 1/sampleRate 秒。
toneSamples = round(config.toneDurationSec * sampleRate);
fadeSamples = min(round(config.fadeDurationSec * sampleRate), floor(toneSamples / 2));
time = (0:toneSamples - 1)' / sampleRate;
tones = [sin(2*pi*config.inhaleFreqHz*time), sin(2*pi*config.exhaleFreqHz*time)];
if fadeSamples > 0
    % 用线性斜坡把提示音首尾过渡到零，减少爆裂声。
    ramp = (0:fadeSamples - 1)' / max(fadeSamples - 1, 1);
    tones(1:fadeSamples, :) = tones(1:fadeSamples, :) .* ramp;
    tones(end - fadeSamples + 1:end, :) = tones(end - fadeSamples + 1:end, :) .* flipud(ramp);
end
% 音量在这里应用一次。int16 减少长音频的内存占用，并可直接写入 WAV。
tones = int16(tones * (config.volume * double(intmax('int16'))));

% 先分配整段静音，再按相同的采样间隔写入提示音。
audio = zeros(totalSamples, 1, 'int16');
lastBeat = floor((totalSamples - 1) / samplesPerBeat);
for beat = 0:lastBeat
    % mod 给出本周期内从零开始的拍号，用它区分吸气与呼气。
    if mod(firstBeat + beat, beatsPerCycle) < config.inhaleBeats
        toneColumn = 1;
    else
        toneColumn = 2;
    end
    firstSample = 1 + beat * samplesPerBeat;
    lastSample = min(firstSample + toneSamples - 1, totalSamples);
    audio(firstSample:lastSample) = tones(1:lastSample-firstSample+1, toneColumn);
end

% 实验可能在最后一个提示音中途结束，对这个提示音的尾部重新淡出。
if totalSamples > 0 && lastSample - firstSample + 1 < toneSamples
    tailSamples = max(1, min(fadeSamples, lastSample - firstSample + 1));
    tailRamp = (tailSamples - 1:-1:0)' / max(tailSamples - 1, 1);
    tail = totalSamples - tailSamples + 1:totalSamples;
    audio(tail) = int16(double(audio(tail)) .* tailRamp);
end
end
