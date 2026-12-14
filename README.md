# aot_ephys：AOT 电生理实验（MATLAB / Psychtoolbox）

按保存的 run 日程呈现正向／反向视频、blank 或记忆图片，同时输出命名的模拟 WAV trigger，
并记录逐次 Flip、事件、响应和运行结束后的 QC。正式入口是 [run_aot_ephys.m](run_aot_ephys.m)。

## 1. 开始

已配置好的电脑上，只需进入项目文件夹再运行：

```matlab
cd('C:\path\to\aot_ephys');
run_aot_ephys();
```

必须先 `cd` 到项目文件夹，MATLAB 才能找到 `run_aot_ephys` 和 `+ephys`；YAML 读取库会在读取配置时自动加入 path。

只在以下情况运行 `setup_aot`：

- **新电脑**：从示例创建本机文件 `config/site.local.yml`、`config/active_site.yml` 和
  `config/subjects.local.yml`（已有文件保留，均不入 Git），然后在 site 文件中填写视频目录、
  播放副本目录、输出目录、屏幕和音频设备。
- **Psychtoolbox 不在 MATLAB path 上**：`setup_aot('PsychtoolboxPath','C:\path\to\Psychtoolbox')`
  在本次 MATLAB 会话中加入 PTB。

setup 只修改本次会话的 path，不下载软件、不打开设备、不保存全局 MATLAB path。

## 2. 运行

```matlab
out = run_aot_ephys();                      % 弹出窗口：site、被试、session、run、任务、Overwrite
out = run_aot_ephys(1,1,8);                 % sub-001_ses-01_run-08_task-video
out = run_aot_ephys(1,1,8,2);               % 同一日程的另一次记录（_record-02）
out = run_aot_ephys('patientname',1,8);     % 名称被试，日程编号见 subjects.local.yml
out = run_aot_ephys(1,1,1,'Task','memory');
out = run_aot_ephys(1,1,1,'Task','practice');  % 第一次 session 前的练习，所有被试共用同一日程
```

- Site：窗口第一行列出 `config/site.*.yml`，默认 `active_site.yml` 中的 site，并显示屏幕尺寸、分辨率、
  刷新率；Distance 栏为本次观看距离（默认 60 cm，可修改，影片按此距离缩放，下方显示影片在屏幕上的大小）；选择其他 site 并按 Start 时写入 `active_site.yml`。
- 被试：数字补零到 3 位（`3` → `sub-003`）并使用同号日程；名称（只含字母和数字）原样保留，
  其日程编号写在 `config/subjects.local.yml`。
- 输出：`<paths.output_root>/<采集日期 yyyy-mm-dd>/<输出名称>/`。当天或更早日期已有同名输出时在开始前
  停止；勾选／传入 Overwrite 时重新记录：当天的旧文件夹改名为 `_replaced-<时分秒>` 保留，更早日期的
  文件夹不变，不删除任何数据。
- 按键：Space 开始；Q 中止并保存已记录部分，命令行显示 “Run stopped with Q.”，不报错；记忆任务用 J/K。
- 视频任务（含练习）：被试判断每段视频正放还是倒放，默认右方向键 = 正放、左方向键 = 倒放（site 中
  `input.video_forward_key`／`video_backward_key` 可改，指导语自动显示所设按键）。只能在视频结束后作答：
  每个视频之后的反应阶段（注视点）即回答窗口，最长 2 秒（`protocol.video_response_s` 可改）。其中第一次按键为该视频的
  回答，反应阶段随即结束（下一次刷新），直接进入后注视，不显示反馈，因此 trial 长度随反应时变化。视频的反应阶段
  在注视点左右各显示一个黑色小箭头，提醒被试按键（`stimulus.fixation.response_arrow_*`）；blank 不显示。视频播放期间的按键只记录，
  不计分、不发送 trigger。2 秒内没有按键（超时）时，后注视（0.2 秒）期间注视点中心显示红点作为反馈（大小、颜色见
  `stimulus.fixation.no_response_dot_*`）。blank trial 不需要作答：其反应阶段总是完整的 2 秒，其中的按键记录并发送反应
  trigger，但不计分，也没有红点。run 结束后命令行显示正确率（含正放／倒放分别的
  正确率和中位反应时），保存在 manifest 的 `video_judgment` 和 `*_judgments.tsv`（每个 trial 一行）中。
- 反应 trigger：视频或 blank 反应阶段（回答窗口）内的每次判断按键在程序读到按键时（下一次刷新）发送 trigger：WAV 为 `TrigN16.wav`（正放／倒放共用），
  COM 口（`serial` 或 `both`）为字节：正放 8、倒放 9。WAV 脉冲若会与已预约的 onset 脉冲重叠，则移到其后；
  字节若线上仍有其他编码，则等其归零后再写；onset trigger 不受影响。按键时间与 trigger 时间都保存在 markers 文件中。
  视频 offset 不发送 trigger。
- 记忆任务结束后命令行显示成绩：正确率、击中率、虚报率、d′ 和中位反应时。答案按本 session 的视频日程
  自动生成（本 session 播放过的片段为“见过”），也保存在 manifest 的 `memory_performance` 中。

详细说明：[运行](docs/running.md)、[输入参数](docs/run_arguments.md)、[配置参数](docs/configuration.md)、
[输出与 QC](docs/log_format.md)。

## 3. 配置与素材

| 内容 | 位置 |
| --- | --- |
| 通用实验参数（时长、trigger、显示） | [config/experiment.yml](config/experiment.yml) |
| 本机设备与路径 | `config/site.local.yml`（模板 [site.example.yml](config/site.example.yml)） |
| 当前使用的 site | `config/active_site.yml` 的 `site_file` |
| 名称被试 → 日程编号 | `config/subjects.local.yml`（模板 [subjects.example.yml](config/subjects.example.yml)） |
| Debug 参数 | [config/debug.yml](config/debug.yml) |
| 保存的日程与答案 | [config/runs/](config/runs/README.md) |
| 原始 WAV | [assets/triggers/](assets/triggers) |

配置合并顺序：`experiment.yml → 所选 site → debug.yml（仅 Debug）`。视频、播放副本和图片放在仓库之外，
由 site 指定。运行只读取播放副本：采集电脑只需复制 MP4／JSON 播放副本，`paths.video_root`
（练习为 `paths.practice_video_root`）可以留空；准备副本和核对原视频时才需要原视频。

正式播放使用预先准备的无损播放副本，运行时不调用 FFmpeg／Python。只在准备副本的电脑上运行：

```matlab
prepare_aot_ephys_native_media();        % 所选视频目录中的全部 MP4
prepare_aot_ephys_native_media(1,1,8);   % 或只准备一个 run 用到的视频
```

运行开始时不计算视频文件的哈希。复制或准备素材之后（或采集前），可单独检查原视频和播放副本
是否仍与其 JSON 映射中记录的 SHA-256 一致；不需要 FFmpeg／Python：

```matlab
verify_aot_ephys_media(1,1,8);   % 一个 run 用到的视频（67 个，约 12 秒）
verify_aot_ephys_media();        % 所选视频目录中的全部 MP4（较慢）
```

## 4. Trigger 与时序

视频任务通过 PsychPortAudio 以 48000 Hz 在 channel 2 输出四个原始 WAV：run 开始、run 结束、
视频／blank onset，以及默认关闭的视频 offset。它们是模拟波形，不是整数 TTL 编码。音频按记录的
Flip 时间轴提前预约，与画面 onset 保持固定关系。固定注视与 blank 按首次 onset + n × IFI 刷新。

site 中设 `markers.backend: serial` 并填 `markers.serial.port`（如 `COM3`）时，改为通过串口
（如 BioSemi USB trigger 接口）为每个事件写一个代码字节（默认 run 开始 1、结束 2、视频 onset 3、
blank onset 4，见 `markers.serial.codes`）。字节在该事件的 Flip 返回后、等到 WAV 脉冲本应开始的
时间再写出，与 WAV trigger 标记同一时刻；10 ms 后 trigger 线清零。USB 串口适配器的延迟定时器
（FTDI 默认 16 ms）请在设备管理器中设为 1 ms；剩余的固定延迟用光电二极管测量。
见 [docs/trigger_timing.md](docs/trigger_timing.md) 第 11 节。

**Windows 笔记本注意事项**

- 显示缩放设为 100%（150% 时 PTB 同步检查经常失败）；接通电源；运行前关闭其他程序。
- Intel 集成显卡在 Windows 上通常强制三缓冲（PTB 启动画面左右抖动即为迹象），实际显示可能比
  Flip 时间戳晚约一帧。正式采集前须用光电二极管与 trigger 在同一采集时钟上记录，确认延迟恒定，
  见 [硬件验证](docs/hardware_validation.md)。
- 记录好两路信号后，运行 `analyze_aot_ephys_photodiode(录音文件, 被试, session, run[, 记录编号])`
  （与 `run_aot_ephys` 相同的编号，按名称在输出目录中找到该 run，最近日期优先；也可直接给输出文件夹）：自动把实测
  trigger 脉冲与光电二极管亮起配对，在命令行给出 trigger − 光电边沿的中位数、SD、范围和漂移，
  并把逐 trial 的 TSV、JSON 和 PDF 写入该 run 的输出文件夹（见 [docs/trigger_timing.md](docs/trigger_timing.md) 第 9 节）。
  BioSemi 的 `.bdf` 文件可直接使用：默认读取 `Photo` 通道（光电二极管）和 `Status` 通道（COM 口发送的
  trigger 字节），每个字节与记录的发送时间配对并核对编码；通道名不同时用 `'PhotodiodeChannel'`、`'TriggerChannel'` 指定。

每次运行生成的 `*_trigger_offsets.pdf` 比较的是两个软件估计时间（音频开始 − 画面 Flip），
不是物理延迟；如何读这份 PDF 见 [docs/trigger_timing.md](docs/trigger_timing.md)。
默认 `display.steady_flip: true`：每个 onset 前逐帧刷新画面；site 中设为 `false` 可改回首帧提前绘制并保持的方式。两种模式的光电二极管比较方法见同一文档。
软件日志和测试通过都不能代替物理光电／电信号测量。

## 5. 测试

```matlab
results = run_tests();               % 单元测试：不需要本机 site、视频、PTB 或设备
results = run_tests('integration');  % 合成视频测试，需要 FFmpeg／ffprobe
```

可选的真实素材与设备检查见 [docs/testing.md](docs/testing.md)。

## 6. 目录

```text
run_aot_ephys.m        正式入口
verify_aot_ephys_media.m  实验外核对原视频／播放副本与映射的 SHA-256
analyze_aot_ephys_photodiode.m  实验外配对实测 trigger 脉冲与光电二极管亮起
+ephys/                会话、播放、trigger、日志、QC 和工具函数
config/                通用配置、模板和保存的日程
assets/triggers/       原始 WAV
tools/                 离线视频副本准备（Python）
tests/                 单元、合成媒体、真实媒体测试与设备检查说明
docs/                  运行、配置、输出、架构、测试和硬件验证文档
third_party/           YAML 依赖及其许可
```

开发约定见 [CONTRIBUTING.md](CONTRIBUTING.md)，架构见 [docs/architecture.md](docs/architecture.md)，
依赖见 [docs/dependencies.md](docs/dependencies.md)，更新记录见 [CHANGELOG.md](CHANGELOG.md)。
更新已加载的 MATLAB 类后，在下次运行前执行 `clear classes; rehash`。
