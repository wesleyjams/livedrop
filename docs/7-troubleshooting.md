# 7. Troubleshooting

`./setup check` is the first step on a node: it names what's wrong and the
next command to try. Every row below happened on a real build.

## Setting up

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `./setup: Permission denied` | The file lost its "executable" mark in a ZIP or on a drive | `bash setup` works the same |
| "File too large" copying to a USB drive | The drive is FAT32, which stops at 4 GB per file | Reformat as exFAT |
| `./setup content` can't reach the catalog | No internet, or a network blocking it | Try another connection; collections can also be downloaded in a browser from library.kiwix.org and dropped into `content/zim/` |
| Docker image downloads fail during install | A router hijacks name lookups on a network without internet | Install over a connection with real internet, or use the offline bundle |
| SSH warns the host key changed | The machine was reinstalled | `ssh-keygen -R ADDRESS` |
| SSH can't find `NAME.local` | Nothing on the node publishes `.local` names | Use the IP address, or install Avahi (`sudo apt install avahi-daemon`) |
| The terminal shows `>` and waits | An unclosed quote, such as a folder named `80's` | Ctrl-C, then put the path in double quotes |

## Visitors can't connect

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| The Wi-Fi network doesn't appear | The router is off or still starting | Check its lights; some take about 2 minutes |
| A phone joins, but nothing loads | dnsmasq is down, so phones get no address | `systemctl status dnsmasq`; `sudo systemctl restart dnsmasq` |
| `http://192.168.2.250` works but the welcome page never pops up | The router's DHCP is still on, or the install answered "no" to the isolated-port question | Router DHCP off, then `sudo systemctl enable --now dnsmasq` |
| Saving or uploading does nothing inside the iPhone sign-in window | That window is a limited browser that can't download files | Open `http://livedrop.lan` in Safari |
| Android won't install the Kiwix app | Installs from the browser aren't allowed yet | Allow "Install unknown apps" for the browser when Android asks, then open the file from Downloads again |
| A file opens instead of saving | The file's name was tapped, not **save** | The **save** button beside it downloads it (to Files on iPhone, Downloads on Android) |

## Something's missing

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| The library shows an error (502) | Kiwix stopped, often on a damaged `.zim` | `cd /opt/livedrop && sudo docker compose logs kiwix`; move the damaged file out of `/srv/library/zim` |
| The library or media is empty | A drive didn't mount, or a Pi is short on power | `lsblk -f`, `sudo mount -a`; a Pi 5 needs its 27 W supply |
| The same collection appears twice | An old and a new version are both present | `./setup content remove OLD-FILE.zim` |
| Music won't play; `._` files clutter media | macOS hidden files copied along | `find /srv/drop/media -name '._*' -delete` |
| A check-in has disappeared | Check-ins expire after 3 days | Working as designed; a new check-in puts it back |
| "Events need a date" when posting | An event was chosen without a date | Pick a date (the time is optional), or choose another kind of post |
| Post times look wrong ("3 d ago" for something new) | The node's clock jumped after a restart without internet | Times correct themselves as the clock runs; setting it once with internet fixes it for good |
| The map page asks for a map file | No `area.pmtiles` yet | `./setup content map "PLACE"` |

## Emergency fallback for an event

If the welcome page can't be fixed in time: `sudo systemctl stop dnsmasq`,
turn the router's DHCP back on, and give visitors a QR code for
`http://192.168.2.250`. Everything except the automatic welcome page keeps
working.
