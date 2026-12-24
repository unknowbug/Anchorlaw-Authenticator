#!/usr/bin/env bash
# 构建可用于 AGC 上传的发布版 .app（App Pack）：
#   1) hvigor assembleApp（release，产出未签名的 .app，内含未签名的 entry-default.hap）
#   2) 用发布证书/Profile 给内部的 entry-default.hap 签名（设备安装校验这一层）
#   3) 重新打包 .app 并对整个 .app 容器签名（AGC 上传校验这一层）
#   4) 两级验签
#
# 用法：
#   KEY_PWD='<keystore/key 密码>' \
#   CERT='/home/Black/Downloads/AA验证器.cer' \
#   PROFILE='/home/Black/Downloads/AA验证器发布Release.p7b' \
#   KEYSTORE='/home/Black/.aa-signing/aa-release.p12' \
#   KEYALIAS='aa-release' \
#   OUT='/home/Black/Downloads/AA验证器-1.0.0-release-signed.app' \
#   tools/build-release-app.sh
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=${HARMONY_TOOLS:-/home/Black/Applications/harmonyos-clt/command-line-tools}
JAVA=$T/tool/jre/bin/java
SIGN=$T/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar
HVIGOR=$T/bin/hvigorw

KEY_PWD=${KEY_PWD:?需要设置 KEY_PWD（keystore 与 key 的密码）}
CERT=${CERT:?需要设置 CERT（发布证书 .cer）}
PROFILE=${PROFILE:?需要设置 PROFILE（发布 Profile .p7b）}
KEYSTORE=${KEYSTORE:-/home/Black/.aa-signing/aa-release.p12}
KEYALIAS=${KEYALIAS:-aa-release}
OUT=${OUT:-/home/Black/Downloads/AA验证器-1.0.0-release-signed.app}
COMPAT=${COMPAT:-20}

cd "$ROOT/app"
"$HVIGOR" assembleApp --mode project -p product=default -p buildMode=release --no-daemon 2>&1 | tail -2
APP_UNSIGNED="$ROOT/app/build/outputs/default/app-default-unsigned.app"
[ -f "$APP_UNSIGNED" ] || { echo "找不到 $APP_UNSIGNED"; exit 1; }

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/pkg"
( cd "$W/pkg" && unzip -q "$APP_UNSIGNED" )
[ -f "$W/pkg/entry-default.hap" ] || { echo ".app 里没有 entry-default.hap"; exit 1; }

# 1) 签内部 HAP
"$JAVA" -jar "$SIGN" sign-app -mode localSign -keyAlias "$KEYALIAS" -keyPwd "$KEY_PWD" \
  -appCertFile "$CERT" -profileFile "$PROFILE" -inFile "$W/pkg/entry-default.hap" \
  -signAlg SHA256withECDSA -keystoreFile "$KEYSTORE" -keystorePwd "$KEY_PWD" \
  -outFile "$W/pkg/entry-default-signed.hap" -compatibleVersion "$COMPAT" -signCode 1 2>&1 | tail -1
mv "$W/pkg/entry-default-signed.hap" "$W/pkg/entry-default.hap"

# 2) 重新打包 .app（只含 entry-default.hap / pack.info / pac.json）
( cd "$W/pkg" && rm -f "$W/app-unsigned.app" && zip -q -r "$W/app-unsigned.app" entry-default.hap pack.info pac.json )

# 3) 签 .app 容器
"$JAVA" -jar "$SIGN" sign-app -mode localSign -keyAlias "$KEYALIAS" -keyPwd "$KEY_PWD" \
  -appCertFile "$CERT" -profileFile "$PROFILE" -inFile "$W/app-unsigned.app" \
  -signAlg SHA256withECDSA -keystoreFile "$KEYSTORE" -keystorePwd "$KEY_PWD" \
  -outFile "$OUT" -compatibleVersion "$COMPAT" 2>&1 | tail -2

# 4) 验签（.app 外层）
"$JAVA" -jar "$SIGN" verify-app -inFile "$OUT" -outCertChain "$W/chain.cer" -outProfile "$W/profile.p7b" 2>&1 | tail -1
# 4b) 验签（内部 HAP）
mkdir -p "$W/check" && ( cd "$W/check" && unzip -q "$OUT" )
"$JAVA" -jar "$SIGN" verify-app -inFile "$W/check/entry-default.hap" -outCertChain "$W/inner-chain.cer" -outProfile "$W/inner-profile.p7b" 2>&1 | tail -1
ls -la "$OUT"
