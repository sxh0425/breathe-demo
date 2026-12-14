function config = defaultConfig()
% DEFAULTCONFIG 定义默认呼吸节律、声音、正式实验时长和显示器。

config.bpm = 120;              % 每分钟的节拍数
config.inhaleBeats = 4;        % 每次吸气的拍数
config.exhaleBeats = 6;        % 每次呼气的拍数
config.volume = 0.25;          % 数字音频增益，范围为 0 到 1
config.durationSec = 1800;     % 正式实验总秒数，必须为分段时长的正整数倍
config.segmentDurationSec = 300; % 每段音频的秒数
config.experimenterMonitor = 1; % 实验者显示器，对应 MonitorPositions 行号
config.participantMonitor = 2;  % 受试者显示器，对应 MonitorPositions 行号

config.inhaleFreqHz = 800;      % 吸气阶段每拍的正弦提示音频率
config.exhaleFreqHz = 400;      % 呼气阶段每拍的正弦提示音频率
config.toneDurationSec = 0.05;  % 每个提示音持续 50 毫秒
config.sampleRate = 48000;      % 每秒采样点数
config.waveform = 'sine';       % 提示音波形固定为正弦波
config.fadeDurationSec = 0.005; % 单边淡入或淡出时长，分别为 5 毫秒

% 单独运行 main 时不发码。startA 联调和实验会单独开启打标。
config.labSync = false;
% 电脑 A 默认左右输出相同。只有确认左路送双耳、右路单独录音才改为 true。
config.splitSync = false;
config.syncFreqHz = 2000;       % 联调初值，需确认采集带宽足够
config.syncDurationSec = 0.030;
config.syncGain = 0.15;         % 从较低电平开始，检查录音是否清晰、削波
config.triggerWidthSec = 0.050; % 端口写入后至少保持这么久再复位
config.triggerLeadSec = 0.010;  % 连续播放时预留的发送提前量，不是实测延迟
config.version = '0.5';
end
