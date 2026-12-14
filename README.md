# MATLAB 呼吸节律预实验 V0.4

先校准呼吸节律，再连续播放已确认的高低音节拍。受试者意识到走神时按一次空格，然后重新关注呼吸。

## 启动与配置

在桌面版 MATLAB 中打开项目目录，输入 `main`。校准可直接使用 MATLAB。正式实验需要在同一 MATLAB 会话安装并配置 [Psychtoolbox](https://psychtoolbox.org/docs/DownloadPsychtoolbox)，可用 `which GetSecs`、`which PsychPortAudio`、`which KbQueueCreate` 和 `which KbEventGet` 检查路径。

- 在 `defaultConfig.m` 修改 `config.durationSec` 后重新打开程序。默认 1800 秒，总时长须为 300 秒的正整数倍。每段固定 300 秒，由 `config.segmentDurationSec` 定义。
- 在 `defaultConfig.m` 设置 `config.experimenterMonitor` 和 `config.participantMonitor`。编号对应 `get(groot,'MonitorPositions')` 的行号。双屏使用扩展模式，单屏开发时使用两个窗口。
- 默认 `config.labSync = false`，保持单声道呼吸引导，不操作端口。走神按键和实验结束只记软件事件。

## 公用电脑联调（先不戴耳机、不安排被试）

1. 拷贝本项目的七个 .m 文件。在公用电脑 MATLAB 中切换到该目录，关闭呼吸程序。先运行 `testTrigger(false)`，确认录音端能看到五声短音，间隔约两秒。独立测试使用默认单声道输出。
2. 请实验室确认该机使用 Cogent、端口地址为 `3FF8`，测试码 1 至 5 可用。先检查 `which config_io` 和 `which outp`。开启脑电和音频记录，然后运行 `T = testTrigger(true)`。每次先写码，紧接着请求播放，启动后等待 50 毫秒再写 0。结束时检查保存的脑电文件中是否依次出现 1 至 5，并与录音的五个起点配对。
3. `T.estimateMs` 仅表示本机播放起点估计与调用写码间的毫秒差。若音频与 Trigger 由同一采集时钟记录，用录音中滴声起点时间减对应标记时间，检查多次差值及波动。两套独立时钟需先建立共同参照。电脑直录不能验证耳机声学延迟。

## 连续呼吸任务中的同步

仅在确认硬件能把左路分送到被试双耳、右路单独送到录音设备后，才在 `defaultConfig.m` 中启用 `config.labSync = true` 并重开主程序。普通耳机直插、左右混音或简单复制耳机输出均不能隔离同步声。先用无人短测确认被试两耳均只有呼吸节拍。可在测试副本将总长和分段设成 60 秒、10 秒。

左路保留完整呼吸节拍。右路在每段首个采样点放置 30 毫秒、2000 Hz 的同步声，默认增益 0.15，需确认采集端带宽和电平。同步声不能插入或替换被试节拍。分路时 WAV 对应这两路。

正式播放只启动一次。第一个码在启动队列前写出，后续各码按段号提前调用。默认提前 10 毫秒是给软件调度的预留量，需实测校验，与独立测试的即时启动不同。主机繁忙可能错过目标，无法保证实际电信号和录音起点顺序。已错过的码不补发。按段核对脑电记录才能确认是否收到。

## 操作

1. 在校准页调整 BPM、吸气拍数、呼气拍数和音量。两种拍数都是从 1 开始的整数，均无上限。蓝色对应吸气高音，橙色对应呼气低音。
2. 点击「循环试听」。高音期间吸气，低音期间呼气。默认高音 800 Hz、低音 400 Hz，时长均为 50 毫秒，首尾各淡入淡出 5 毫秒。每拍的时间间隔由采样点确定。
3. 可在 `configs/` 保存和加载个人的 BPM、吸气拍数、呼气拍数和音量。确认节律会停止试听，并把当前节律带到实验准备页。
4. 点击「开始实验」。受试者窗口只显示固定指导语。实验者在主窗口查看进度、分段和按键统计，可用鼠标点击「结束实验」提前保存退出。

正式实验先一次生成全长音频，再按采样点切分并预装至一个 [PsychPortAudio 播放队列](https://psychtoolbox.org/docs/BasicSoundScheduleDemo)。段间沿用同一条采样时间轴，整个队列只启动一次。键盘事件使用 [KbEventGet](https://psychtoolbox.org/docs/KbEventGet) 提供的时间戳。

## 数据

每次实验保存在 `results/<日期时间>/`，路径在 MATLAB 命令行显示。

| 文件 | 内容 |
| --- | --- |
| `experiment.mat` | 参数、计划时长、估计的实际时长、分段起始采样点、所有事件、完成状态、有效刺激样本数和音频驱动状态。 |
| `events.csv` | 分段开始、走神觉察和实验结束。段号从 1 开始。数值缺项表示该字段不适用。 |
| `stimulus.wav` | 提交给播放器的完整数字刺激。提前结束时，根据 MAT 文件中的 `playedStimulusSamples` 确定有效范围。实际声卡输出需用采集设备回录验证。 |

CSV 中，`relative_time` 以声音起点为零。对分段事件它是采样位置换算出的相对时间，对按键是原始按键秒数减声音起点。时间点均使用 GetSecs 时间基准。

- `absolute_time` 为原始按键时间戳或软件记录事件的时间。
- `scheduled_time` 为计划时间，`audio_estimated_time` 为依据声卡起止估计和采样位置得到的时间。
- `marker_call_time` 为调用打标函数前读取的时间，未调用时为 NaN。`hardware_marker_sent` 为 1 表示写码调用正常返回。分段码等于 `segment_index`，默认依次为 1 至 6。硬件接收时刻由课题组采集设备提供。

## 代码入口

| 文件 | 作用 |
| --- | --- |
| `main.m` | 节律校准、试听、个性化参数保存加载和主窗口页面切换。 |
| `defaultConfig.m` | 默认节律、声音、时长和显示器。 |
| `generateAudio.m` | 生成整条音频刺激。 |
| `runExperiment.m` | 正式播放、键盘事件、双屏运行和数据保存。 |
| `sendMarker.m` | 初始化 Cogent、写入段号及复位。 |
| `syncBeep.m` | 生成录音用短音。 |
| `testTrigger.m` | 独立检查五次短音和 Trigger。 |
