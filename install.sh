#!/bin/bash
# MenuBarManager 설치 스크립트
#   curl -fsSL https://raw.githubusercontent.com/jisub-dev/menubar-manager-releases/main/install.sh | bash
#
# - 최신 릴리스의 MenuBarManager.zip을 받아 SHA-256을 검증하고 응용 프로그램 폴더에 설치한 뒤 실행해요.
# - curl로 받은 파일에는 "인터넷에서 받은 파일" 표시가 붙지 않아 Gatekeeper 경고 없이 열려요.
# - 이미 설치돼 있으면 같은 자리에 덮어써서 업데이트해요 (설정·권한은 그대로).
set -euo pipefail

REPO="jisub-dev/menubar-manager-releases"
BASE="https://github.com/$REPO/releases/latest/download"
APP_NAME="MenuBarManager.app"
BUNDLE_ID="com.jskim.menubarmanager"

say()  { printf "\033[1;34m==>\033[0m %s\n" "$*"; }
fail() { printf "\033[1;31m오류:\033[0m %s\n" "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "macOS에서만 설치할 수 있어요."
MAJOR=$(sw_vers -productVersion | cut -d. -f1)
[ "$MAJOR" -ge 14 ] || fail "macOS 14(Sonoma) 이상이 필요해요. 지금: $(sw_vers -productVersion)"

# 설치 위치: 이미 설치된 곳 > /Applications(쓰기 가능하면) > ~/Applications
DEST=""
for d in "/Applications" "$HOME/Applications"; do
    [ -d "$d/$APP_NAME" ] && { DEST="$d"; break; }
done
if [ -z "$DEST" ]; then
    if [ -w "/Applications" ]; then DEST="/Applications"; else DEST="$HOME/Applications"; fi
fi
mkdir -p "$DEST"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "최신 버전 내려받는 중…"
curl -fsSL "$BASE/MenuBarManager.zip" -o "$TMP/MenuBarManager.zip" || fail "내려받기 실패 (인터넷 연결 확인)"
curl -fsSL "$BASE/SHA256SUMS.txt" -o "$TMP/SHA256SUMS.txt" || fail "검증값 파일 내려받기 실패"

say "파일 검증 중…"
EXPECTED=$(grep "MenuBarManager.zip" "$TMP/SHA256SUMS.txt" | awk '{print $1}')
ACTUAL=$(shasum -a 256 "$TMP/MenuBarManager.zip" | awk '{print $1}')
[ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || fail "검증값이 맞지 않아요. 설치를 멈췄어요."

ditto -x -k "$TMP/MenuBarManager.zip" "$TMP/unzip"
[ -d "$TMP/unzip/$APP_NAME" ] || fail "압축 안에 앱이 없어요."
codesign --verify --deep --strict "$TMP/unzip/$APP_NAME" 2>/dev/null || fail "앱 서명이 올바르지 않아요."
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$TMP/unzip/$APP_NAME/Contents/Info.plist")

# 실행 중이면 정상 종료 (자동 실행 관리 중이면 종료 후 새 버전으로 다시 켜짐)
if pgrep -x MenuBarManager >/dev/null; then
    say "실행 중인 앱 종료 중…"
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
    for _ in $(seq 1 20); do pgrep -x MenuBarManager >/dev/null || break; sleep 0.3; done
fi

say "$DEST 에 설치 중… (버전 $VERSION)"
rm -rf "$DEST/$APP_NAME"
ditto "$TMP/unzip/$APP_NAME" "$DEST/$APP_NAME"
xattr -dr com.apple.quarantine "$DEST/$APP_NAME" 2>/dev/null || true

say "실행합니다"
open "$DEST/$APP_NAME"

cat <<MSG

✅ MenuBarManager $VERSION 설치 완료 ($DEST/$APP_NAME)

처음 실행하면:
  1) "자동 실행 등록하고 켜기"를 고르면 맥을 켤 때마다 자동으로 실행돼요.
  2) 시스템 설정 › 개인정보 보호 및 보안 › 손쉬운 사용 에서 MenuBarManager를 켜 주세요.
  3) 메뉴바의 화살표(⌄)를 눌러 숨긴 아이콘을 격자로 꺼내 쓰세요.

MSG
