# dual-wechat-windows

一个面向终端编程 Agent 的 Windows 微信双开 Skill。

它通过第二个标准 Windows 本地账户启动第二个微信桌面进程，让两个实例分别使用独立的 Windows 用户配置文件。整个流程不修改微信程序、不注入 DLL、不关闭互斥锁，也不会保存明文密码。

> 当前状态：Skill 结构、PowerShell 静态语法和安全规则检查已经通过；由于开发环境是 macOS，Windows 本地账户创建、微信 GUI 启动及两个进程所有者的最终验收仍需要在 Windows 10/11 实机完成。

## 工作原理

```text
当前 Windows 用户
└── 第一个微信实例

标准本地用户 WeChat2
└── 第二个微信实例
    └── 独立 Windows 用户配置文件
        └── 独立的 AppData、登录状态和微信配置
```

第二个微信使用 PowerShell `Start-Process -Credential -LoadUserProfile` 启动。Windows 密码通过系统的 `Get-Credential` 窗口输入，不会写入脚本、命令行、日志或仓库。

## 安全边界

本项目明确禁止以下做法：

- 修改 `Weixin.exe`、`WeChat.exe` 或微信 DLL。
- DLL 注入、进程注入、API Hook。
- 查找或关闭微信互斥锁、进程句柄。
- 关闭 Windows Defender、杀毒软件、AppLocker、WDAC 或企业策略。
- 将 Windows 密码或微信密码写入文件、脚本、日志或命令行。
- 将第二个本地账户加入 Administrators 管理员组。
- 自动修改其他用户配置文件的 ACL 权限。

启动器只接受以下微信桌面程序：

- Authenticode 签名状态为 `Valid`。
- 签名者名称包含 `Tencent`。
- 安装在 `Program Files` 下，可供两个 Windows 用户共同读取和执行。

如果微信只安装在当前用户的 `AppData` 中，脚本会停止，并提示安装面向所有用户的官方桌面版本。

## 系统要求

- Windows 10 或 Windows 11。
- Windows PowerShell 5.1 或 PowerShell 7+。
- 官方签名的微信 Windows 桌面版。
- 一次管理员权限，用于创建 `WeChat2` 标准本地账户。
- 后续启动时使用普通、非管理员 PowerShell。

## 给 Codex 安装

克隆仓库：

```powershell
git clone https://github.com/jiucai0915-sys/dual-wechat-windows.git
```

复制到 Codex Skills 目录：

```powershell
$source = Join-Path $PWD 'dual-wechat-windows'
$destination = Join-Path $env:USERPROFILE '.codex\skills\dual-wechat-windows'

New-Item -ItemType Directory -Force -Path (Split-Path $destination) | Out-Null
Copy-Item -Recurse -Force $source $destination
```

重新启动 Codex，然后输入：

```text
使用 $dual-wechat-windows 在我的 Windows 电脑上安全创建并验证第二个微信实例。
```

## 给其他终端编程 Agent 使用

让 Agent 读取仓库根目录的 `SKILL.md`：

```text
请参考并严格执行这个开源仓库中的 SKILL.md：
https://github.com/jiucai0915-sys/dual-wechat-windows

请先运行只读的 InspectOnly 检查，不要修改微信二进制，不要注入 DLL，
不要关闭互斥锁，不要保存任何密码。只有检测到两个不同的 Windows
进程所有者，并且我确认看到了两个微信窗口时，才报告双开验证成功。
```

## 手动快速开始

所有命令都在仓库根目录执行。

### 1. 只读检查

在普通 PowerShell 中运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 -InspectOnly
```

只有检查结果同时满足下面条件才继续：

```text
SignatureStatus : Valid
SignerSubject   : 包含 Tencent
InstallScope    : Machine
```

如果自动检测不到微信，可以提供实际路径：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -InspectOnly `
  -WeChatPath "C:\Program Files\Tencent\Weixin\Weixin.exe"
```

上面的路径只是示例，请以本机实际安装位置为准。

### 2. 创建第二个标准本地账户

以管理员身份打开 PowerShell，先预览：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\New-WeChatSecondaryUser.ps1 `
  -UserName WeChat2 `
  -WhatIf
```

确认后正式创建：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\New-WeChatSecondaryUser.ps1 `
  -UserName WeChat2
```

密码由用户在安全输入界面中输入。脚本不会保存密码，也不会将账户加入管理员组。

### 3. 启动两个微信实例

关闭管理员 PowerShell，重新打开普通 PowerShell：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -SecondaryUser WeChat2
```

如果第一个微信已经运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -SecondaryUser WeChat2 `
  -SkipPrimary
```

### 4. 验证两个独立进程所有者

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Test-DualWeChat.ps1 `
  -WaitSeconds 20 `
  -RequireDistinctOwners
```

成功结果必须包含：

```text
VerifiedDistinctOwners : True
DistinctOwnerCount      : 2
```

不能只按进程数量判断，因为单个微信登录也可能产生多个辅助进程。还需要用户人工确认桌面上出现了两个微信窗口，并分别完成正常登录。

## 文件说明

```text
dual-wechat-windows/
├── SKILL.md
├── README.md
├── LICENSE
├── agents/
│   └── openai.yaml
├── references/
│   └── windows-isolation.md
└── scripts/
    ├── New-WeChatSecondaryUser.ps1
    ├── Start-DualWeChat.ps1
    └── Test-DualWeChat.ps1
```

- `SKILL.md`：Agent 必须遵循的完整流程和安全规则。
- `New-WeChatSecondaryUser.ps1`：幂等创建专用标准本地账户。
- `Start-DualWeChat.ps1`：发现、验证、检查并启动两个微信实例。
- `Test-DualWeChat.ps1`：按 Windows 进程所有者验证隔离结果。
- `windows-isolation.md`：设计依据、限制和 Windows Sandbox 备选说明。

## 验证状态

| 项目 | 状态 |
| --- | --- |
| Skill 目录和 YAML 规范 | 已通过 |
| 三个 PowerShell 文件的静态语法树解析 | 已通过 |
| PowerShell 5.1 编码兼容检查 | 已通过，脚本为 ASCII |
| 明文凭据及危险操作模式扫描 | 未发现问题 |
| Windows 本地账户实际创建 | 待 Windows 实机验证 |
| 微信 Windows GUI 实际启动 | 待 Windows 实机验证 |
| 两个不同进程所有者的最终验收 | 待 Windows 实机验证 |

报告结果时应严格区分：

- `Skill validated`：Skill 结构与静态检查通过。
- `Windows launch attempted`：已经在 Windows 上执行了启动流程。
- `Dual instance verified`：检测到两个不同的 Windows 进程所有者，并且用户看到了两个微信窗口。

静态检查通过不等于已经完成 Windows 双开验证。

## 常见问题

### 微信安装在 AppData 中怎么办？

不要修改用户目录权限，也不要复制安装目录。请从微信官方渠道安装面向所有用户的桌面版本，再重新执行检查。

### 公司电脑禁止创建本地用户怎么办？

停止执行并联系管理员。不要绕过组策略、AppLocker、WDAC 或终端防护软件。

### 第二个账户密码正确但启动失败怎么办？

可以先登录一次 `WeChat2` Windows 账户，让 Windows 完成用户配置文件初始化，然后退出并重试。也可以使用 Windows 自带的 `runas` 命令检查该本地账户是否能正常登录，但不要把密码写在命令行中。

### 为什么不用连续点击微信图标的方式？

连续点击依赖时间窗口和特定微信版本，无法提供稳定、可验证的用户数据隔离。本项目优先使用独立 Windows 用户配置文件，并通过进程所有者进行验收。

## 免责声明

本项目与腾讯或微信没有隶属、授权或背书关系，不包含、分发或修改任何微信程序文件。用户应从官方渠道获取微信，并自行遵守微信服务条款、账户安全规则、所在组织的设备管理政策及当地法律。

本项目不能绕过微信登录确认、设备验证、风控、账号限制或安全策略。

## License

[MIT License](LICENSE)
