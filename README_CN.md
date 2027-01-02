# HemuLock

当系统发生锁定/解锁、睡眠/唤醒、启动、关机等事件时，发送通知或执行脚本。

![screenshots](https://s3.bmp.ovh/imgs/2022/08/15/7e2ec3c59efbf3e4.png)

This document is also available in [English](https://github.com/liopoos/HemuLock).

## 运行环境

macOS 14 或更高

## 安装

- 从 [Releases](https://github.com/liopoos/HemuLock/releases) 下载 DMG 文件
- 将 .app 文件拖入到 Application 文件夹

⚠️ 签名问题

HemuLock 是开源软件，本身是安全的，但由于苹果严格的检查机制，打开时可能会遇到警告拦截。

如果无法打开，请参考苹果使用手册 [打开来自身份不明开发者的 Mac App](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)，或者进行本地代码签名。

macOS 本地代码签名

安装 Command Line Tools：

```shell
xcode-select --install
```

打开终端并执行：

```shell
sudo codesign --force --deep --sign - /Applications/HemuLock.app/
```

出现 「replacing existing signature」 即本地签名成功。

## 蓝牙自动锁定

1. 在菜单栏或「偏好设置 → 自动锁定」中开启「自动锁定」，首次使用时允许蓝牙访问。
2. 打开「选择设备」，选择一台定期广播、标识稳定的低功耗蓝牙设备。同名设备可按标识短码和实时信号强度区分。
3. 在常用位置观察信号，按需调整阈值（默认 −80 dBm）。例如，−65 dBm 比 −80 dBm 强。若在座位上容易误锁，可调低阈值。

在「偏好设置 → 自动锁定 → 监测模式」中选择信号来源。

- **主动连接（默认）**：发现所选设备后尝试连接，连接期间继续接收广播。连接成功后通常每 2 秒读取一次信号强度。设备不支持连接、连接失败、断开、读取出错，或连接与读取任一环节超过 10 秒无响应时，自动回退到被动扫描。30 秒后再次收到设备广播时重试。
- **被动扫描**：只接收广播，不发起连接。若主动连接影响其他蓝牙设备，可选择此模式。

两种模式均取最近最多 5 次读数的平均值。设备信号达到阈值后，默认在持续弱信号 5 秒或信号丢失 60 秒时锁屏。两项时间可在「偏好设置 → 自动锁定」中分别调整（1–600 秒）。信号恢复会取消待锁定状态。Mac 蓝牙关闭时暂停监测，解锁后要再次检测到设备靠近才会重新生效。不会自动解锁。

被动扫描时，设备停止广播或更换标识也可能触发断讯锁屏。可在「偏好设置 → 通用 → 日志文件夹」中搜索 `AutoLockMonitor` 排查。导出的设置包含所选设备的名称和标识。

## 事件

HemuLock 可以监听以下系统事件：

| 事件       | 参数              |
| ---------- | ----------------- |
| 应用启动   | APP_BOOT          |
| 屏幕睡眠   | SCREEN_SLEEP      |
| 屏幕唤醒   | SCREEN_WAKE       |
| 系统睡眠   | SYSTEM_SLEEP      |
| 系统唤醒   | SYSTEM_WAKE       |
| 系统锁定   | SYSTEM_LOCK       |
| 系统解锁   | SYSTEM_UNLOCK     |
| 系统关机   | SYSTEM_SHUTDOWN   |

### 历史事件

从 2.0.0 开始，HemuLock 支持历史事件，所有的事件将存储在**本地**，你可以通过「历史事件」菜单栏查看最近的历史事件。

目前仅支持查看最近 12 条历史记录。

## 支持的通知

在「偏好设置 → 通知」或菜单栏的「通知」中选择一个渠道。选择「不使用」可关闭第三方通知。

- [Pushover](https://pushover.net/)
- [Bark](https://github.com/Finb/Bark)
- [Webhook](#webhook)

可以在偏好设置中分别配置是否为系统事件、以及保持唤醒激活时发送通知。

如果需要其他通知类型，请发起一个 issue 或者提交一个 PR。:)

### Webhook

HemuLock 支持在事件触发时向自定义 URL 发送 HTTP POST 请求。你可以：

- 配置自定义 Webhook URL
- 可选在请求体中包含系统信息
- 设置自定义请求超时时间

在「偏好设置 → 通知」中选择 Webhook。与其他通知渠道一样，Webhook 只发送「事件」中勾选的系统事件。保持唤醒和手动测试分别发送 `KEEP_AWAKE` 和 `TEST`，请求体中包含 `message`。

## 访问

可在「偏好设置 → 访问」或菜单栏「功能 → 访问」中开启或关闭 HTTP API。服务默认关闭，首次启用时自动生成访问令牌，默认仅监听本机 `127.0.0.1:8535`。如端口被占用，可在偏好设置中修改端口并点「应用」。

将面板里复制的令牌存入环境变量 `TOKEN`，即可查询两个只读接口。

```sh
curl -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8535/api/v1/status
curl -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8535/api/v1/info
```

- `/api/v1/status` 返回主机名 `hostname`、当前会话是否锁屏 `locked`、锁屏时间 `lockedAt`、HemuLock 是否正在保持唤醒 `keepAwake` 和查询时间 `timestamp`。时间采用 ISO 8601 格式。无法读取会话时 `locked` 为 `null`。未锁屏或本次运行未观察到锁屏事件时 `lockedAt` 为 `null`。
- `/api/v1/info` 返回主机名 `hostname`、系统版本 `osVersion` 和 HemuLock 版本 `appVersion`。
- 两个接口都要求 Bearer 令牌。缺少或无效时返回 `401`。重新生成令牌后，旧令牌立即失效。普通导出不含令牌，导入配置后需重新启用服务。

打开「允许局域网访问」后，同一局域网内的设备可将示例中的 `127.0.0.1` 换成面板显示的局域网 IPv4 地址。HTTP 明文传输令牌和数据，请只在可信网络使用，勿将端口暴露到公网。Mac 休眠、断网或 HemuLock 退出时可能无法查询，此时锁屏状态未知。

## 脚本

打开「执行脚本」后，所选事件触发时，HemuLock 会执行以下脚本文件。

```
~/Library/Application Scripts/com.cyberstack.HemuLock/script.sh
```

如果 `script.sh` 不存在，HemuLock 会执行同一目录下的旧版文件 `script`。两个文件同时存在时，只执行 `script.sh`。

脚本将以事件名称作为第一个参数（`$1`）被调用。

**脚本示例：**

```bash
#!/bin/bash

case $1 in
    SYSTEM_LOCK)
        echo "系统锁定"
        ;;
    SYSTEM_UNLOCK)
        echo "系统解锁"
        ;;
    SYSTEM_SLEEP)
        echo "系统进入睡眠"
        ;;
    SYSTEM_WAKE)
        echo "系统唤醒"
        ;;
    SCREEN_SLEEP)
        echo "屏幕睡眠"
        ;;
    SCREEN_WAKE)
        echo "屏幕唤醒"
        ;;
    APP_BOOT)
        echo "HemuLock 已启动"
        ;;
    SYSTEM_SHUTDOWN)
        echo "系统正在关机"
        ;;
esac
```

## 保持唤醒

HemuLock 可以通过系统的 `caffeinate` 工具阻止 Mac 进入睡眠状态。你可以在菜单栏中选择以下持续时间来激活保持唤醒：

- 30 分钟
- 1 小时
- 4 小时
- 8 小时
- 自定义分钟（在「偏好设置 → 唤醒」中最多添加 5 个不同的正整数时长）
- 直到今晚 21:00 或 23:59
- 永久（直到手动停止）

在菜单栏的「保持唤醒」中选择时长即可开始计时。删除自定义时长不会中断正在运行的任务。

保持唤醒期间，菜单栏锁形图标的右下角会显示与锁同色的圆点。你也可以在偏好设置中开启保持唤醒通知。

## 勿扰

在「偏好设置 → 勿扰」添加规则。每条规则可单独启停、编辑或删除，也可以在菜单栏的「功能」中统一开关。保存第一条规则时会自动启用勿扰。

勿扰规则生效时，菜单栏锁形图标右下角显示琥珀色圆点。保持唤醒期间只显示唤醒圆点，唤醒结束后按当前规则恢复显示。

- 例如周一至周五 01:00–10:00 暂停事件通知，周六、周日 03:00–08:00 暂停事件通知和脚本。重叠时，所有符合条件的规则同时生效。
- 以事件发生时的本地时间为准，从开始时刻起暂停，到结束时刻恢复。跨午夜按开始日计算，例如周五 22:00–次日 07:00 包含周六凌晨。全天规则覆盖所选日期一整天。
- 勿扰仅影响 HemuLock 的自动事件动作。历史记录、手动测试、保持唤醒和 macOS 专注模式不受影响。被跳过的动作不会补发。

## 从 2.x 升级

- 旧版勿扰规则不会迁移。如需使用，请在「偏好设置 → 勿扰」中添加规则。
- 首次启动自动迁移偏好和历史记录，脚本路径不变。历史记录在沙盒 Application Support 的应用目录下，菜单显示最近 12 条。
- Webhook URL 作为普通配置保存，每次导出都会包含完整地址。分享备份前请检查地址中的令牌和查询参数。
- 通知服务凭据和访问令牌单独保存在应用目录内的 `Credentials/credentials.json`，仅当前用户可读写，内容未加密。配置导出默认省略凭据。选择包含时，请妥善保管明文备份。
- 本机通知按需授权，拒绝授权不影响第三方推送。登录时启动以系统设置为准。
- 「立即锁定」和蓝牙「自动锁定」都只锁定屏幕，不会主动让 Mac 进入睡眠。

## 事件处理

开启历史记录后，全部事件都会记录。通知和脚本按事件发生时的设置独立执行。各动作无固定完成顺序，某项失败不会取消其他动作。系统休眠或关机前的网络请求可能无法完成。

开发者可在 [EventActions.swift](HemuLock/EventActions.swift) 注册动作。例如只在解锁事件被勾选时执行已有的处理方法：

```swift
EventAction("onUnlock", events: [.systemUnLock]) { context in
    try await handleUnlock(at: context.date)
}
```

## License

©MIT

