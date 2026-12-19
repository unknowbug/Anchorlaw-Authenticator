# app — AA验证器 HarmonyOS 工程（脚手架）

- Stage 模型，ArkTS；`compatibleSdkVersion` / `targetSdkVersion` = `6.0.0(20)`（HarmonyOS 6.0 / API 20）；
  编译使用本机 Command Line Tools 自带 SDK（API 26 默认）。
- 包名：`com.anchorlaw.authenticator`；应用名：AA验证器（AppScope/resources/base/element/string.json）。

## 工具链

```
T=/home/Black/Applications/harmonyos-clt/command-line-tools
```

## 构建

```bash
cd app
$T/bin/ohpm install --all
$T/bin/hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
# 产物：entry/build/default/outputs/default/entry-default-unsigned.hap
```

或直接 `bash scripts/build-app.sh`。

## 说明

- 当前产物为 **unsigned HAP**（`WARN: No signingConfig found`）。安装到 Mate 60（HarmonyOS 7.0）前需配置签名证书/Profile（DevEco 签名或 AGC 自动签名）。
- 真机与 API 兼容：HAP 的 compatible/target = API 20（已在 pack.info 验证）；HarmonyOS 7.0 设备可运行。
- 页面与业务实现待按 `.artifacts/ui-design/ui-design-v0.3.md`、`.artifacts/impl-spec/*` 推进。
