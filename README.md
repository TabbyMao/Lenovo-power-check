# Lenovo Power Check · 游戏本省电自检

A small Windows tool for Lenovo gaming laptops (Legion / LOQ with an NVIDIA GPU) that run hot and drain the battery fast even when you only browse the web. It checks the usual culprits, shows how close you are to an optimal battery setup, and lets you fix each item one at a time — with a confirmation dialog and a one-click restore for every change.

一个给联想游戏本（Legion / LOQ，带 NVIDIA 独显）用的 Windows 小工具：只上网却又烫又掉电时，检查常见原因，用进度条显示离"最优省电状态"还差多少，并且可以逐项调整。每项调整前都会弹窗确认，原设置自动备份，可单独恢复。

## 使用方法

1. 点右上角 **Code → Download ZIP**，下载后**右键 → 全部解压（Extract All）**。不要在压缩包里直接双击。
2. 打开解压出来的文件夹，双击 **`双击运行.bat`**。
3. 安全提示点 **Run**，管理员权限提示点 **Yes**。
4. 几秒后出现窗口：
   - 绿色 ✓ 已最优　橙色 ! 可改进　蓝色 ? 需手动（做完勾"我已做好"）　灰色 不适用
   - 点 **调整** → 确认框写明要改什么 → 点 Yes 才会改
   - 调整过的项目会出现 **恢复** 按钮；底部有 **全部恢复原设置**

## 检查哪些项目

| 项目 | 最优状态 | 能否一键调整 |
|---|---|---|
| 显卡模式 | 混合模式 Hybrid | 手动（需重启） |
| 唤醒独显的程序 | 上网时没有程序占用 RTX | 手动（列出程序） |
| Lenovo 性能模式 | 上网用安静模式，游戏用性能模式 | ✓ |
| 浏览器显卡 | Chrome / Edge 用 Intel 核显 | ✓ |
| 屏幕刷新率 | 用电池时 60 Hz | ✓ |
| 屏幕亮度 | 40–60% | ✓ |
| 用电池时 CPU 睿频 | 关闭 | ✓ |
| 节能模式 | 一拔电就开启 | ✓ |
| 用电池时关屏 / 睡眠 | 关屏 ≤ 5 分钟，睡眠 ≤ 15 分钟 | ✓ |
| 用电池时合盖 | 休眠 | ✓（需系统已开启休眠） |
| 用电池时 PCIe 链路节能 | 最大节能 | ✓ |
| 用电池时 USB 选择性暂停 | 开启 | ✓ |
| 搜索索引遵守电源模式 | 开启 | ✓ |
| 后台小程序（Phone Link、小组件） | 不用就关 | 手动 |
| 游戏 / 灯光软件开机自启 | Steam、G HUB 等不自启 | ✓ |
| 内存与重启 | 内存 < 85%，几天重启一次 | 手动 |
| 根据内容调节亮度、浏览器节能选项、键盘背光、外设、电池养护 | — | 手动勾选 |

## 它会改什么、不会改什么

- **只改 Windows 设置**：当前电源计划里"用电池时"的选项、显示刷新率和亮度、`HKCU\Software\Microsoft\DirectX\UserGpuPreferences` 里的浏览器显卡偏好、搜索索引的「遵守电源模式」开关、开机自启的"已批准"开关（和任务管理器里点"禁用"一样），以及 Lenovo 的性能模式（和 Fn+Q 一样）。
- **不删除、不修改任何文件**，不卸载、不关闭程序，不改驱动或 BIOS。
- 每项修改前把原值写入同文件夹的 `backup.json`；读不到原值的项目不会自动修改。
- 为了读取"睿频"和"节能模式"，会让这两项在"高级电源设置"里显示出来（只是可见性，不影响行为）。
- 想更保险，可先在开始菜单搜索 **Create a restore point** 建一个系统还原点。

## 文件

- `双击运行.bat`：以管理员身份启动（窗口隐藏，无黑色命令行）
- `launch.ps1`：启动器，出错时弹窗并写入 `error.txt`
- `power-check.ps1`：主程序（PowerShell 5.1 + WPF，无需安装任何东西）

## 要求

Windows 10 / 11，Lenovo Legion / LOQ 等游戏本。其他品牌也能运行，但"性能模式"一项会显示"不适用"。

## 免责声明

非联想官方工具。脚本改动均为可恢复的系统设置，但使用风险自负。
