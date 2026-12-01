#!/bin/bash
# 本地 theos 产物后处理：对齐 GitHub Actions 流程
# 用法: postbuild.sh <原始deb> <输出deb> <scheme>
set -e
TC=/home/user/theos/toolchain/linux/iphone/bin
export PATH="$TC:$PATH"
SRC=/tmp/wca/WeatherClockTweak
ENT="$SRC/WeatherClock/WeatherClock.entitlements"
IN="$1"
OUT="$2"
SCHEME="$3"

WORK=$(mktemp -d)
ROOT="$WORK/root"
mkdir -p "$ROOT/DEBIAN"
dpkg-deb -x "$IN" "$ROOT"
dpkg-deb -e "$IN" "$ROOT/DEBIAN"

# 0.5) arm64e 片补 0x80000002（PAC ABI v1）标记：ld64-609 会丢这一位，2.2.4 的产物是 v1
patch_abi() {
python3 - "$1" <<'PYEOF'
import struct, sys
p = sys.argv[1]
d = bytearray(open(p, 'rb').read())
CPU_ARM64 = 0x0100000c
def fix(off):
    ct, cs = struct.unpack('<II', d[off+4:off+12])
    if ct == CPU_ARM64 and (cs & 0x00ffffff) == 2 and not (cs & 0x80000000):
        struct.pack_into('<I', d, off+8, 0x80000002)
        return True
    return False
changed = False
if struct.unpack('>I', d[:4])[0] == 0xcafebabe:
    n = struct.unpack('>I', d[4:8])[0]
    q = 8
    for _ in range(n):
        ct, cs, off, sz, al = struct.unpack('>IIIII', d[q:q+20])
        if ct == CPU_ARM64 and (cs & 0x00ffffff) == 2 and not (cs & 0x80000000):
            struct.pack_into('>I', d, q+4, 0x80000002)
            changed = True
        if fix(off):
            changed = True
        q += 20
else:
    changed = fix(0)
if changed:
    open(p, 'wb').write(d)
    print("== abi v1 -> " + p)
PYEOF
}
for BIN in $(find "$ROOT" \( -path '*DynamicLibraries*' -name '*.dylib' \) -o -path '*PreferenceBundles*' -type f -name 'WeatherClockPrefs'); do
  patch_abi "$BIN"
done

# 1) dylib 空签（不嵌 entitlement）；主包 + 全局点按监听各一份
for DYLIB in $(find "$ROOT" -path '*DynamicLibraries*' -name '*.dylib'); do
  echo "== resign dylib: $DYLIB"
  "$TC/ldid" -s "$DYLIB"
done

# 2) bundle 控制器二进制重签（嵌 entitlements）
PREFBIN=$(find "$ROOT" -path '*PreferenceBundles*' -type f -name 'WeatherClockPrefs')
if [ -n "$PREFBIN" ]; then
  echo "== resign prefs bin: $PREFBIN"
  "$TC/ldid" -S"$ENT" "$PREFBIN"
fi

# 3) 注入配置 plist 转 binary1（主包 + 全局点按监听）
for INJPLIST in $(find "$ROOT" -path '*DynamicLibraries*' -name '*.plist'); do
  echo "== bplist: $INJPLIST"
  python3 - "$INJPLIST" <<'PY'
import sys, plistlib
p = sys.argv[1]
with open(p, 'rb') as f:
    d = plistlib.load(f)
with open(p, 'wb') as f:
    plistlib.dump(d, f, fmt=plistlib.FMT_BINARY)
PY
done

# 4) 剔除 macOS 隐藏文件
find "$ROOT" -name '.DS_Store' -delete

# 5) control：版本号纯数字；保留架构与源信息
CTRL="$ROOT/DEBIAN/control"
perl -i -pe 's/^Version: .*/Version: 2.2.6/' "$CTRL"

# 6) 属主 root:wheel（本地非 root 时跳过，安装时 dpkg 会重置属主）
chown -R 0:0 "$ROOT" || true

# 7) 重打包
rm -f "$OUT"
dpkg-deb -b "$ROOT" "$OUT"
echo "== done: $OUT"
rm -rf "$WORK"
