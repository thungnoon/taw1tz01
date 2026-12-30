#!/usr/bin/env bash
#
# 处理 feeds 里的插件，并克隆需要覆盖/新增的第三方插件
# 必须在 openwrt 源码根目录执行（build.yml 已保证）
#
set -euo pipefail

clone() {
  local url="$1" dir="$2"
  shift 2
  echo "==> clone ${url} -> ${dir}"
  git clone --depth 1 "$@" "$url" "$dir"
}

echo "==> 删除 feeds 中要被覆盖的插件"
rm -rf feeds/packages/net/mosdns
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,v2ray-plugin,xray-plugin,geoview,shadow-tls,smartdns}
rm -rf feeds/luci/applications/{luci-app-mosdns,luci-app-passwall,luci-app-smartdns}

echo "==> 克隆依赖插件"
# passwall 的依赖包（xray-core / sing-box / hysteria / geoview ...）
clone https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git package/pwpage

# KWall（luci-app-kwall + sing-box-extended）；chinadns-ng / tcping 等依赖由上面的 pwpage 提供
clone https://github.com/kiddin9/openwrt-kwall.git package/openwrt-kwall

# sing-box-extended 的 PKG_VERSION 形如 1.14.10-extended-2.7.6，immortalwrt 25.12
# 的 apk 打包不接受这种版本号（apk mkpkg: package version is invalid），
# 编译本身能过、死在打包。把上游完整版本号挪到 PKG_UPSTREAM_VERSION 供
# 下载/解压/注入版本用，PKG_VERSION 只留数字部分给 apk。
python3 - <<'PYEOF'
import pathlib, re
mk = pathlib.Path("package/openwrt-kwall/sing-box-extended/Makefile")
text = mk.read_text()
upstream = re.search(r"^PKG_VERSION:=(.+)$", text, re.M).group(1).strip()
apk_version = re.match(r"^[0-9]+(?:\.[0-9]+)*", upstream).group(0)
if upstream != apk_version:
    text = text.replace(
        f"PKG_VERSION:={upstream}",
        f"PKG_UPSTREAM_VERSION:={upstream}\nPKG_VERSION:={apk_version}",
        1,
    )
    for key in ("PKG_SOURCE", "PKG_SOURCE_URL", "PKG_BUILD_DIR"):
        text = re.sub(
            rf"^({key}:=.*)\$\(PKG_VERSION\)",
            rf"\1$(PKG_UPSTREAM_VERSION)",
            text,
            flags=re.M,
        )
    text = text.replace(
        "constant.Version=$(PKG_VERSION)",
        "constant.Version=$(PKG_UPSTREAM_VERSION)",
    )
    mk.write_text(text)
    print(f"==> sing-box-extended 版本号已适配 apk: {upstream} -> {apk_version}")
PYEOF

mkdir -p package/small
pushd package/small > /dev/null

# clone https://github.com/eamonxg/luci-theme-aurora.git luci-theme-aurora -b master
# clone https://github.com/gaobin89/luci-app-timecontrol.git luci-app-timecontrol -b js
# clone https://github.com/gdy666/luci-app-lucky.git luci-app-lucky -b main
# smartdns
# clone https://github.com/pymumu/luci-app-smartdns.git luci-app-smartdns -b master
# clone https://github.com/VIKINGYFY/packages.git VIKINGYFY-packages -b main
# clone https://github.com/Openwrt-Passwall/openwrt-passwall.git luci-app-passwall -b main
# clone https://github.com/Openwrt-Passwall/openwrt-passwall2.git luci-app-passwall2 -b main
# clone https://github.com/sbwml/luci-app-mosdns.git luci-app-mosdns -b v5
# clone https://github.com/muink/luci-app-netspeedtest.git luci-app-netspeedtest -b master
# clone https://github.com/nikkinikki-org/OpenWrt-nikki.git luci-app-nikki -b main
# clone https://github.com/nikkinikki-org/OpenWrt-momo.git luci-app-momo -b main
# clone https://github.com/QiuSimons/luci-app-daed.git luci-app-daed -b master

clone https://github.com/sirpdboy/luci-app-partexp.git luci-app-partexp -b main
clone https://github.com/sirpdboy/luci-app-poweroffdevice.git luci-app-poweroffdevice -b master
clone https://github.com/kenzok8/openwrt-honk.git luci-app-honk -b main

# 流量监控（luci 前端 + bandix 核心包；核心是预编译二进制，按架构从 release 下载）
# clone https://github.com/timsaya/luci-app-bandix.git luci-app-bandix -b main
# clone https://github.com/timsaya/openwrt-bandix.git openwrt-bandix -b main
# 网盘（alist 的继任者，取代已失效的 aliyundrive-webdav）
# clone https://github.com/sbwml/luci-app-openlist2.git luci-app-openlist2 -b main

popd > /dev/null

echo "==> 清理悬空软链（feeds 目录已删除、又没有补回来的那些包）"
if [ -d package/feeds ]; then
  find package/feeds -xtype l -delete
fi
echo "悬空软链数量: $(find package/feeds -xtype l 2>/dev/null | wc -l)"

echo "✅ packages.sh 完成"
