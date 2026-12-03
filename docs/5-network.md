# 5. Network and joining

The node, not the router, hands out addresses and answers name lookups. That
is why almost any router works, and why the welcome page opens by itself.

| Item | Default | Set by |
| --- | --- | --- |
| Node address | `192.168.2.250` | `NODE_IP` in `node.conf` |
| Phone addresses | `192.168.2.10` to `.200`, 2-hour leases | `POOL` |
| Router's own address | `192.168.2.1` | The router's admin page |
| Names | `livedrop.lan` and the node's address are home (and `HOSTNAME.local` where Avahi is installed); every other name points at the node | `net/dnsmasq-livedrop.conf`, `core/Caddyfile` |

## How the welcome page opens

1. A phone joins and asks for an address; dnsmasq on the node answers.
2. The phone checks a test address to see whether there's internet. Every
   name points at the node, so the check reaches the node.
3. The node answers with a redirect to `http://livedrop.lan/`.
4. The phone expected a specific reply, got a redirect, and shows the welcome
   page as a sign-in screen (a captive portal).

On a network with real internet, the check would pass and nothing would
open. The missing internet is what makes it work.

**The one rule:** one DHCP server per network. The installer turns the portal
on only when told the node's port goes to a router with its DHCP off. A node
with the portal on, plugged into a home network, would hand out conflicting
addresses there.

## What phones do

- **iPhone** shows the welcome page in a small sign-in window, which can't
  save files or reliably upload them. Safari at `http://livedrop.lan` can.
- **Some Android phones** ask whether to stay on a network with no internet;
  "stay connected" keeps them on.
- **With mobile data on**, a phone can quietly use cellular instead. Turning it
  off helps when testing.

## Joining without the portal

| Way | What it holds | Works on |
| --- | --- | --- |
| Wi-Fi QR code | `WIFI:T:nopass;S:livedrop;;` (the network name after `S:`) | iPhone and Android cameras |
| Address QR code | `http://192.168.2.250/` | Any phone, once joined, even with the portal off |
| NFC tag | The address as a link | Both. Tags that join Wi-Fi need an app on iPhone |

## Another router or address range

- **Simplest:** set the new router's own address to `192.168.2.1`, turn its
  DHCP off, make its Wi-Fi open, and plug the node into a LAN port.
- **Keeping the router's own range:** re-running the installer with matching
  values updates every setting together:

  ```
  NODE_IP=10.42.0.1 POOL=10.42.0.10,10.42.0.200 ./setup install
  ```

## Reaching a node whose DHCP is down

A laptop given an address by hand (`192.168.2.20`, mask `255.255.255.0`) can
still open `http://192.168.2.250` and, if SSH is on, log in with
`ssh USER@192.168.2.250`.
