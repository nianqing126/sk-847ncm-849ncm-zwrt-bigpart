# SK-D847N / SK-D849N-CM ZWRT 大分区固件（单仓双机型）

一个仓库同时构建 **Skyworth SK-D847N-CM** 与 **SK-D849N-CM（移动版）** 的 ZWRT 固件，采用 **196 MiB 大分区 / 清原厂单系统（zxboot-ubi）** 方案。

## 为什么合并成一个仓库

两款机型硬件同构（ZX279133 + MT7916AN + RTL8226，分区表完全一致，DTS 仅机型名与 `compatible` 不同），公共固件、补丁、驱动、package 配置全部共享。改动只需改一处，两个机型同时生效，避免双仓不同步。

## 目录结构

```
scripts/build-zwrt.sh          # 统一构建脚本，DEVICE=d847n|d849n 决定机型
zwrt/
  patches/                     # 公共内核补丁（两机型共享）
  defconfigs/
    d847n                      # 仅 DEVICE 行与机型相关，其余共享
    d849n
  overlay.common/              # 公共 overlay（Wi-Fi 固件/caldata/PCIe 驱动与补丁）
  devices/
    d847n/overlay/             # 机型专属：大分区 DTS + mk + 4 个 SMP/RPS/网络脚本
    d849n/overlay/             # 同上
.github/workflows/build.yml    # matrix 一次触发并行编两款，统一发一个 Release
```

## 分区方案（196 MiB 大分区，清原厂）

| 分区 | 偏移 / 大小 | 说明 |
|---|---|---|
| `boot` | `0x0` 2M | 原厂引导，只读保留 |
| `ubiconcat0` | `0x200000` 32M | 回收原厂 `kernel0` |
| `kernel1` | `0x2200000` 32M | 纯 FIT（`conf@133`），原厂 zxboot 自动直启 |
| `others` / `parameter tags` / `usercfg` / `middleware` / `wlan` | `0x4200000` 起 | 只读保留，MAC/SN/光模块与 Wi-Fi 校准 |
| `ubiconcat1` | `0x5c00000` 164M | 回收原厂 `phoneapp0..awifi` |
| `ubi`（concat） | `ubiconcat0`+`ubiconcat1` = 196M | 动态 UBI，overlay ~149M |

**与老的双系统仓库（`sk-d847n-cm-zwrt` / `sk-d849n-cm-zwrt`）的区别**：老仓库只读保留原厂 `kernel0` 与数据区，可 `run boot_stock` 回真原厂；本仓库把这些空间回收成大 UBI，原厂固件被清除，**单向不可逆**。

## 刷机（重要）

从老的双系统切换到本大分区固件，**不能网页直接升级**（分区布局变化会被 `platform.sh` 拒绝或写错分区）。首次必须：

1. TTL 串口 + TFTP 加载 `*-initramfs.itb` 到 `0x88000000` 并 `bootm 0x88000000#conf@133` 纯内存启动（对齐上游官方，无需 `saveenv`）；
2. 先全片备份（尤其原厂 `kernel0` 与只读校准区）；
3. 在临时系统里 `sysupgrade -n` 写入 `*-sysupgrade.bin`；
4. 重启后原厂 zxboot 自动直启 `kernel1 #conf@133`，无需改 `bootcmd`。

详见 `docs/`。常规后续升级（已在大分区布局内）可直接网页 sysupgrade。

## 构建

GitHub Actions 定时 + 手动触发，默认 `latest`（next 最新），完全跟随上游源码（无线 WOE/HW BA Reorder、PCIe、caldata、双核调优均无自定义）：

| 定时任务 | 北京时间 | UTC cron | 机型 |
|---|---|---|---|
| `0 20 * * *` | 每天 04:00 | 前一日 20:00 | SK-D847N-CM |
| `0 21 * * *` | 每天 05:00 | 前一日 21:00 | SK-D849N-CM |

手动触发 `workflow_dispatch` 可选 `device`（`d847n` / `d849n`）、`zwrt_ref`（默认 `latest`，也可填 `64bd7612a1` 等已验证 commit）、`drop_pcie_bus_safe`、`enable_zte_oc`、`changelog`。

d849n 板级 DTS/mk 在构建时由上游最新 `zx279133-skyworth-sk-d847n.dts` / `skyworth_sk-d847n.mk` 直接派生，仅改 `model` / `compatible` / 设备名（两机型硬件与 196M 分区完全一致），零 WOE/PCIe/caldata 自定义。默认 IP：847n `192.168.10.1/24`，849n `192.168.20.1/24`。

ccache 已启用（`CONFIG_DEVEL=y` + `CONFIG_CCACHE=y`，`CCACHE_COMPILERCHECK=content`），缓存按机型隔离。
