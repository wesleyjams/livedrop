# Routers

livedrop needs two settings from a router: **DHCP server off** and an
**open Wi-Fi network**. The node does the rest, so stock firmware is fine.
Results from more routers are welcome (see [CONTRIBUTING.md](../CONTRIBUTING.md)).

| Router | Firmware | Result | Notes |
| --- | --- | --- | --- |
| Belkin AC1200 DB, F9K1113 v4 | Stock | Works | Admin page at `192.168.2.1`. With no internet it shows its own setup wizard on its admin page; visitors aren't affected once its DHCP is off. Realtek RTL8197D chip: not known to run OpenWrt. |
| GL.iNet GL-SFT1200 (Opal) | Stock | Untried | Travel router |

## Setting one up

1. Open its admin page (the address is usually on its label).
2. Turn the **DHCP server off**.
3. Set its own **LAN address** to `192.168.2.1` (or match the node's range
   instead; see [docs/5-network.md](../docs/5-network.md)).
4. Make the Wi-Fi **open** (no password) and give it the name visitors
   should see.
5. Plug the node into a **LAN** port, not WAN or Internet.

Changing the router's admin password is worth doing; the first node left it
at its default on purpose, for a planned security exercise.
