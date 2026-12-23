# SPDX-License-Identifier: GPL-2.0-only
#
# Skyworth SK-D847N (China Mobile GPON/XG-PON ONU + MT7916AN Wi-Fi 6, vid=2):
# ZX279133, 512 MiB DDR, 256 MiB SPI-NAND (196 MiB big-partition / zxboot-ubi:
# stock kernel0 32M @ 0x200000 + phoneapp0..awifi 164M @ 0x5c00000 reclaimed
# and concatenated into one 196M UBI; kernel1 32M @ 0x2200000 pure-FIT conf@133;
# others/tags/usercfg/middleware/wlan preserved read-only for calibration).
# Stock zxboot boots #conf@133 directly with no bootcmd modification.
# Wi-Fi uses next-branch native mt76 + WOE (zfp-woe-mtk) 0-CPU offload.
# Per-unit MT7916 calibration is extracted from read-only "wlan" partition by
# the board's own 11-mt7916-caldata hotplug (NOT zte-wlan-caldata).

define Device/skyworth_sk-d847n
  $(Device/zte-xgpon-onu-zxboot-ubi)
  DEVICE_VENDOR := Skyworth
  DEVICE_MODEL := SK-D847N
  DEVICE_DTS := zx279133-skyworth-d847n
  DEVICE_DTS_CONFIG := conf@133
  DEVICE_PACKAGES += \
\twpad-openssl iw wifi-scripts wireless-regdb \
\tkmod-mt7915e \
\tkmod-nft-tproxy kmod-nft-socket kmod-inet-diag kmod-nf-conntrack-netlink \
\tkmod-tcp-bbr \
\tkmod-fs-ext4 kmod-fs-vfat kmod-fs-exfat kmod-fs-ntfs3 \
\tkmod-nls-utf8 kmod-nls-cp437 kmod-nls-iso8859-1 \
\tkmod-usb-net-rndis kmod-usb-net-cdc-ncm kmod-usb-net-cdc-ether
  SUPPORTED_DEVICES += skyworth,sk-d847n
endef
TARGET_DEVICES += skyworth_sk-d847n
