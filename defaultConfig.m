function config = defaultConfig()
% DEFAULTCONFIG 集中定义呼吸节律的初始值和固定声音参数。
% 输入：无。输出：用于界面、音频生成和文件保存的 config 结构体。

config.bpm = 120;              % 每分钟的节拍数
config.inhaleBeats = 4;        % 每次吸气的拍数
config.exhaleBeats = 6;        % 每次呼气的拍数
config.volume = 0.25;          % 数字音频增益，范围为 0 到 1
config.durationSec = 180;      % 实验默认时长，单位为秒

config.inhaleFreqHz = 800;      % 吸气阶段每拍的正弦提示音频率
config.exhaleFreqHz = 400;      % 呼气阶段每拍的正弦提示音频率
config.toneDurationSec = 0.05;  % 每个提示音持续 50 毫秒
config.sampleRate = 48000;      % 每秒采样点数
config.waveform = 'sine';       % 提示音波形固定为正弦波
config.fadeDurationSec = 0.005; % 单边淡入或淡出时长，分别为 5 毫秒

config.savedAt = '';            % 保存文件时填写
config.version = '0.2';
end
