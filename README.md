# SK-D847N-CM / SK-D849N-CM ZWRT 大分区固件（单仓双机型、双工作流完全隔离）

一个仓库同时维护 **Skyworth SK-D847N-CM** 与 **SK-D849N-CM（移动版）** 的 ZWRT 固件，采用 **196 MiB 大分区 / 清原厂单系统（`zxboot-ubi`）** 方案。

两款机型硬件同构（ZX279133 + MT7916AN + RTL8226，分区表完全一致），但**构建链路完全独立**：拆分后的两个 GitHub Actions 工作流分别只读取各自机型目录，互不引用、互不覆盖、互不参与对方的缓存与 Release。

## 文件结构（按机型隔离）

```
.github/workflows/
  build-d847n.yml                # 仅 SK-D847N-CM：04:00 CST 定时 + 手动；含专用 PCIe 修复开关
  build-d849n.yml                # 仅 SK-D849N-CM：05:00 CST 定时 + 手动；纯上游
files/
  d847n/99-zz-default-network    # 仅 d847n：board_name=skyworth,sk-d847n，IP 192.168.10.1/24
  d849n/99-zz-default-network    # 仅 d849n：board_name=skyworth,sk-d849n，IP 192.168.20.1/24
scripts/build-zwrt.sh            # 本地复现脚本，按 DEVICE 只读取对应机型目录
zwrt/
  defconfigs/d847n, d849n
  devices/
    d847n/
      overlay/                   # d847n 板级 DTS/mk/network/caldata
      patches/
        kernel-7.3/243-*.patch   # 仅 d847n 的内核驱动补丁（默认启用）
        dts/243-*.patch          # 仅 d847n 的板级 DTS 补丁
    d849n/
      overlay/                   # d849n 板级 DTS/mk/network/caldata
      patches/                   # 默认空（纯上游）
docs/
legacy/                          # 旧共享 build.yml / overlay.common / patches 归档，不参与构建
```

**隔离保证**：
- `build-d847n.yml` 的 cache key 前缀 `zwrt-d847n-`、Release tag 前缀 `d847n-v`、artifact `fw-d847n`；
- `build-d849n.yml` 的 cache key 前缀 `zwrt-d849n-`、Release tag 前缀 `d849n-v`、artifact `fw-d849n`；
- 任一工作流的修改只影响自身 `hashFiles()` 和自身 ccache，不会触发对方重编或失败。

## SK-D847N-CM 的 PCIe 初始化顺序修复（仅 d847n）

原厂 `zxboot` 引导路径下，`pcie0`（`14c3:790a` 从 HIF）先于 `pcie1`（`14c3:7906` 主 HIF）探测并训练 Gen.2，导致共享 SerDes/PHY 扰动 pcie1，LTSSM 卡在 `POLL_ACTIVE` 而无无线；内存版手动 `bootm` 因探测时机后移（1.485s → 6.54s）两口 Gen.1 稳定成功。

`build-d847n.yml` 默认应用 `zwrt/devices/d847n/patches/` 下两处补丁，复现内存版的成功时序，**不改 U-Boot / `bootcmd`**：
- `243-pci-zx279133-mt7916-init-order.patch`：新增 opt-in DT 属性 `zte,pcie-pre-link-ms`（在指定端口 `start_link()` 起始处、`LTSSM_EN`/`PERST#` 操作前延时指定毫秒数，默认 0 不影响其他板子）；
- `243-dts-d847n-pcie-init-order.patch`：保持默认 `pcie0` → `pcie1` 顺序，两口 `max-link-speed = <1>`，`pcie1` 标 `zte,pcie-pre-link-ms = <5500>; zte,pcie-retrain;` 使 `pcie1` 首次链路训练落在内核约 7.7s（实测成功的手动 `bootm` 路径 `pcie1` 在 7.19s 一次点亮；`pcie1` 早于约 6.6s 的训练及重训全部失败）。

手动触发时把 `pcie_init_order_fix` 设为 `false` 可作纯上游 A/B 对照。`build-d849n.yml` **不包含也不读取**这两个补丁，849n 保持上游原样。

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

| 工作流 | 定时任务 | 北京时间 | 机型 | 默认 IP |
|---|---|---|---|---|
| `build-d847n.yml` | `0 20 * * *` | 每天 04:00 | SK-D847N-CM | `192.168.10.1/24` |
| `build-d849n.yml` | `0 21 * * *` | 每天 05:00 | SK-D849N-CM | `192.168.20.1/24` |

手动触发 `workflow_dispatch` 时直接在对应机型的工作流上点 Run workflow，可选 `zwrt_ref`、`drop_pcie_bus_safe`、`enable_zte_oc`、`changelog`；`build-d847n.yml` 另有 `pcie_init_order_fix`（默认 `true`）。

ccache 已启用（`CONFIG_DEVEL=y` + `CONFIG_CCACHE=y`，`CCACHE_COMPILERCHECK=content`），缓存按机型完全隔离。
