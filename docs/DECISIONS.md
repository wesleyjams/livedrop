# Decisions (public record)

Newest first.

- 2026-12-02 Comms grows: five kinds of post (note, need, offer, event,
  notice) with filters, a "coming up" list of dated events, one level of
  replies, auto-refresh, "I'm OK" check-ins that expire after 3 days, and map
  pins. Check-ins never overwrite each other, since with no accounts anyone
  could type someone else's name. Posts travelling between nodes by USB
  stick: not now.
- 2026-12-02 "Take it home" renamed **kiwix download** and moved to the top
  of media.
- 2026-12-02 The official Kiwix Android app (standalone build) and its
  source code can ride on a node, in a read-only folder apart from uploads,
  so Android visitors without Kiwix can still take collections home.
- 2026-12-02 Take it home: visitors can save any library collection (.zim)
  to read in the Kiwix app, and any shared file to their device. Risk
  accepted: large downloads slow the node for others.
- 2026-12-02 License: AGPL-3.0. Anyone can use, change and share livedrop;
  anyone running a changed version for others shares their changes too.
- 2026-12-02 One entry point: `./setup` replaces separate scripts for users.
  Docs live in the repository and on every node at `/docs`.
- 2026-12-02 Service versions are pinned in `core/docker-compose.yml`.
- 2026-12-02 A node's address and name live in `.env` beside the services,
  so USB updates never reset them.
- 2026-12-02 Content is chosen by name and fetched newest-first from the
  Kiwix catalog; ready-made sets are starter, reference and everything.
- 2026-11-16 Router as plain Wi-Fi: the node runs DHCP and DNS, so almost any
  router works on stock firmware. The Belkin F9K1113 v4 (Realtek RTL8197D)
  isn't known to run OpenWrt.
- 2026-11-16 Openness: anyone can use, change and copy livedrop.
- 2026-11-16 Moderation: open and keyless. Visitors flag; 3 flags fold a post
  (still readable) or withdraw a file (moved to /srv/drop/folded, not served).
  Every action is in the public log on the board page. Options considered
  first: report-and-hide, rate limits, pre-moderation, community moderators.
- 2026-11-16 Uploads publish themselves about a minute after finishing,
  replacing review. Risk accepted: anything can appear until flagged.
- 2026-11-16 Admin is physical: updates by USB stick (label LDUPDATE),
  announced in the log. No steward codes.

## Open questions

- How folded posts and withdrawn files are restored, and by whom
- A cooldown against fold-and-unfold fights
- Where nodes are placed: watched spots only, or anywhere
- Whether to keep both MedlinePlus and WikiProjectMed (they overlap)
