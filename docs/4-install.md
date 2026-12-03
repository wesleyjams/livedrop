# 4. Installing a node

Every install is the same three moves: put Ubuntu Server on the machine, run
`./setup install`, then set up the Wi-Fi. Only the first move differs
between a Raspberry Pi and a PC.

**Needed:** the machine, a boot drive, the livedrop folder (with content, if
chosen already), a Wi-Fi router and an Ethernet cable (or a Wi-Fi card that
supports access-point mode), a phone for testing, and internet during the
install, unless an [offline bundle](#no-internet-during-install) is on the kit.

## 1. Install Ubuntu Server 24.04 LTS

| Machine | How |
| --- | --- |
| Raspberry Pi | [Raspberry Pi Imager](https://www.raspberrypi.com/software/) → Other general-purpose OS → Ubuntu → **Ubuntu Server 24.04 LTS (64-bit)** → the SD card or USB drive. The Imager's settings set the user name, password, SSH and home Wi-Fi. |
| Laptop or mini PC | The [Ubuntu Server ISO](https://ubuntu.com/download/server) written to a USB stick (balenaEtcher, Ventoy or `dd`). Boot from the stick and follow the installer. This wipes the machine. |

## 2. Copy livedrop onto the machine

Any of: a USB drive made with `./setup drive` (then
`cp -r /media/.../livedrop-kit ~/`), `git clone`, or `scp -r` from another
computer. A home Wi-Fi or Ethernet connection is needed for the next step
unless the kit carries an offline bundle.

## 3. Run the installer

```
cd livedrop-kit          # or wherever the folder is
./setup install --dry-run    # optional: lists every change, makes none
./setup install
```

It asks up to five questions; the defaults are safe on an unknown network.

| Question | Answer when |
| --- | --- |
| Mode: `wired` or `ap` | `wired` with a router; `ap` when this machine's Wi-Fi is the network |
| Which port or Wi-Fi card | The default is the first one found (`eth0` on a Pi, names like `enp3s0` on PCs) |
| Allow SSH? | `y` keeps remote login. `n` means updates come by USB stick only |
| Separate drives labelled `library` and `drop`? | `y` only if two such drives are attached |
| Does the port go **only** to a router with its DHCP off? | `y` switches the welcome page (captive portal) on. `n` is safe anywhere else |

The answers can be written ahead in `node.conf` (copied from
`node.conf.example`), which also sets the address range, network name and
country. What the installer does, in order:

1. Creates `/srv/library` and `/srv/drop` (mounting labelled drives if chosen).
2. Installs Docker, dnsmasq, a firewall and the Wi-Fi tools.
3. Sets a fixed address (`192.168.2.250` unless changed), or the access point.
4. Opens the firewall: port 80, plus 53 and 67 on the livedrop port, plus 22 if SSH is on.
5. Copies the services to `/opt/livedrop`, copies the kit's content, and starts everything.
6. Installs the USB updater.

## 4. Set up the Wi-Fi

**With a router**, in its admin page (often `http://192.168.2.1` or the address
on its label):

- DHCP server **off**; its own address `192.168.2.1`
- Wi-Fi network open (no password), with the name visitors should see
- The node plugged into a **LAN** port, not WAN or Internet

Then, on the node, `sudo netplan try` applies the fixed address (it undoes
itself if the connection drops). Details and other address ranges:
[Network and joining](5-network.md).

**Without a router** (`ap` mode), `sudo livedrop-ap on` starts the network;
it also starts at every boot.

## 5. Test

```
./setup check
```

Then, on a phone with mobile data off:

- [ ] Joining the Wi-Fi opens the welcome page by itself
- [ ] library, media, map, comms and uploads all open
- [ ] A test post appears on the board
- [ ] A small upload appears in media about a minute later
- [ ] After unplugging the power and plugging it back in, everything returns

---

## Other ways to install

### No internet during install

On a fresh Ubuntu Server of the same kind (Pi or PC), with internet:

```
./setup offline
```

This fills `offline/arm64/` (Pi) or `offline/amd64/` (PC) with the packages
and the four service images; the installer then uses them and needs no
internet. Packages must come from a fresh machine of the same type, because
Ubuntu downloads only what that machine lacks. The images alone can be
fetched for either type from any machine with Docker:
`IMAGES_ONLY=1 ARCH=amd64 ./scripts/prepare-offline.sh`.

### Hands-off install (untested)

A stick that sets up a machine with nobody at the keyboard:

1. `cp node.conf.example node.conf` and edit it.
2. **PC:** a [Ventoy](https://www.ventoy.net) stick holding the Ubuntu Server
   24.04 ISO, then `./setup handsoff /Volumes/Ventoy`. Booting the stick and
   choosing the ISO, then the livedrop template, installs everything; Ubuntu
   asks one confirmation before wiping the disk.
3. **Pi:** a stick labelled `LIVEDROP`, then `./setup handsoff /Volumes/LIVEDROP`,
   then the generated `pi-user-data` copied over `user-data` on the Pi card's
   boot partition. The stick stays plugged in for the first boot.

The progress log is `/var/log/livedrop-install.log`. If Ventoy doesn't pass
the template on, a second stick labelled `CIDATA` holding `user-data` and an
empty `meta-data` is Ubuntu's documented fallback.

### Other operating systems

The installer warns and carries on outside Ubuntu, untested. A node can also
be assembled by hand on any system: [How it works](8-how-it-works.md) lists
exactly what each part needs.
