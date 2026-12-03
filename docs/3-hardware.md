# 3. Hardware

A node is one computer running Ubuntu Server 24.04 LTS, plus a Wi-Fi network:
either a router, or the computer's own Wi-Fi card. Any 64-bit machine with
2 GB of memory or more is a reasonable candidate.

## Computers

| Hardware | livedrop status | Notes |
| --- | --- | --- |
| Raspberry Pi 5 (4 or 8 GB) | **Tested** (8 GB) | Needs its official 27 W supply, or USB drives can fail to appear |
| Raspberry Pi 4 or 400 (4 GB+) | Should work, untested | Ubuntu 24.04 is certified on the Pi 4 |
| Raspberry Pi 3, Zero 2 W | Not recommended | 1 GB or less of memory, too little for four services |
| 64-bit laptop or desktop | Installer dry runs only | The most common spare machine; laptops bring their own battery backup |
| Mini PC (Dell OptiPlex Micro, Intel NUC, similar) | Installer dry runs only | Small, quiet, low power, and usually has a wired port |
| 32-bit PCs | Not possible | Ubuntu Server 24.04 has no 32-bit PC version |
| Apple-silicon Macs | Not as a node | Fine for preparing content and drives |

**Requirements, from Ubuntu:** Ubuntu Server 24.04 runs on 64-bit Intel/AMD
and 64-bit Arm, and needs at least 1.5 GB of memory to install from the ISO
([Ubuntu system requirements](https://documentation.ubuntu.com/server/reference/installation/system-requirements)).
Raspberry Pi support, and the minimum Pi firmware dates, are listed on
[Ubuntu's Raspberry Pi page](https://ubuntu.com/hardware/docs/boards/how-to/ubuntu_supported/raspberry-pi/).

**Ubuntu 26.04 LTS** is newer but hasn't been tried with livedrop; 24.04 is
supported for years yet.

## Storage

| Content | Room needed, beyond the system |
| --- | --- |
| starter set + a town map | about 3 GB |
| reference set | about 12 GB |
| everything | about 30 GB |
| Uploads | Whatever is left; uploads stop when under 2 GB is free |

A 32 GB SD card covers the system plus the starter set. For more, a USB drive
or SSD works: either as the boot drive, or as two drives labelled `library`
and `drop` (the installer's "separate drives" question).

## Wi-Fi without a router

The no-router mode makes the computer's own Wi-Fi card the network. The card
must support access-point mode:

```
iw list | grep -A10 "Supported interface modes"     # look for: * AP
```

Built-in Wi-Fi reaches fewer phones than a router, roughly a room's worth.
The Pi 5's onboard Wi-Fi hasn't been tried in this mode yet.

## Routers

Almost any router works, because the node hands out addresses and the router
only broadcasts Wi-Fi. The router needs just two settings: **DHCP server
off**, and **an open network** (no password). Notes on routers that have been
tried are in [routers/README.md](../routers/README.md).

| Router | Status |
| --- | --- |
| Belkin AC1200 DB (F9K1113 v4) | **Tested** on stock firmware; can't run OpenWrt |
| GL.iNet GL-SFT1200 (Opal) travel router | Untried |
| Any router with a "DHCP off" setting | Expected to work |

## Power

A Pi 5 node draws a few watts at idle, so a USB power bank or a small solar setup can
run one; how long depends on the bank and the load, and hasn't been measured
for livedrop yet.
