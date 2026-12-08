# 23 — The web on the handset: a browser that fits, and the 116 MiB that ruled the engine out (2026-12-07)

The owner's sentence, quoted as sent: **"diana is a mobile os install also lucinet in it"**. It is the right ask — a
phone that cannot open a link is a music player with a SIM slot — and it was done as asked. There is a browser on the
handset now: an armv7 binary in `/data/lucina/apps` that fetched a page over TLS **on the device**, laid it out, drew
it, and had the picture read back off the panel's own memory.

What is installed is **not LucinaNet**, the engine that runs the web on Juno, and that is not a preference. It is five
numbers read off the two machines in this session, which is why § 23.1 puts them before anything about the browser.
Nothing in this work writes a NAND partition: the file went into `/data`, the only thing that survives a reboot
(`docs/11-data-the-only-thing-that-survives.md`), and it went in over the ssh exec channel rather than as a bundle
member — which matters, because a bundle member has a 6 MiB ceiling (§ 23.1).

## 23.1 Why LucinaNet is not this phone's browser

Every figure in the table was read off a machine in this session, not off a spec sheet, and the two columns are the
engine on the build host against the handset as it boots.

| | the desktop engine | this handset |
| --- | --- | --- |
| the program | the host's installed `lucinanet`, 133,599,760 B (127 MiB) | `/data` is UBIFS: 156,432 KiB in total, 37,364 KiB free |
| one installed file | — | `MAX_FILE_BYTES` is 6 MiB (`lucina-appupdate/src/record.rs:44`) |
| RAM with the engine up | `engine up in 45 ms, rss 63320 KiB` | `MemTotal: 155420 kB`, `SwapTotal: 0 kB`, `armv7l` |
| RAM for one page | **118,888 kB peak, on an 890-byte local file** | the same app draws a page at 1,444 KiB resident |
| what it draws | `ready 1920x1080` | 320 x 480 at 16 bpp |
| what else it brings | a 256 MB HTTP cache and a profile tree | no room for either |

The two arguments against installing it are not equally strong, and stacking them would make the weaker one look like
the reason. **Flash is the weak one.** 37,364 KiB free reads as a verdict until `du -sk /data/lucina/update/staged`
says that 68,644 KiB of what is used is update payloads staged in earlier sessions; pruning those would give a 127 MiB
file somewhere to live. What the flash side does settle is the route, not the fit: one member of a bundle is capped at
6 MiB and one bundle at 24 MiB (`record.rs:44` and `:47`), so an engine this size could only ever be copied in by
hand, outside the update system this project documents.

**RAM is the strong one, and it is not close** — with the honest qualification, which is that the peak was not reached
on this phone's geometry. A peak resident set of 118,888 kB — 116 MiB — to draw one 890-byte
local file, against `MemTotal: 155420 kB` and `SwapTotal: 0 kB`, with the panel's own program already resident.
That run rendered `ready 1920x1080` on the build host, 13.5× the pixels of the 320×480 glass, so some of the 55 MiB
between idle (`rss 63320 KiB`) and peak belongs to a canvas this handset would never allocate: **the defensible claim
is "an engine whose own idle footprint is 62 MiB does not fit in 155,420 kB alongside everything else on this phone",
not "this page would cost 116 MiB here"** — and the first is already fatal, because idle is what a browser costs
before anybody opens a tab. What has not been measured is peak RSS at 320×480, which is the number that would settle
the size of the gap rather than the fact of it.
`docs/01-device.md` publishes the kernel's boot line, `Memory: 165MB = 165MB total`; `/proc/meminfo` on the running
handset is the number a process has to fit inside, and it is 155420 kB. No clean-up buys 116 MiB. An earlier reading of
the same workload in this session — the one quoted in the commit that lands `lucina-app-net` — was 89,772 kB; both
readings are over what a handset from 2010 has, and **the larger is the one to plan on**.

The third reason is not arithmetic: **the build on the host is not a harness build.** `lucinanet 0.1.0` answers
`lucinanet: unknown option --help`, so the doors the engine's own tests use are not in the program that could be
installed here. That is a separate objection from the two above, and it is the one this project's own method runs on:
a screen nobody can drive from a command is a screen no suite on the handset can check (`docs/19`).

## 23.2 The split, and what it buys

So the web came to Diana as two crates sized for the device it runs on.

**`crates/lucina-net` is the arithmetic, and it owns no font and no window.**

* `fetch` — DNS, TCP, TLS, HTTP/1.1. `ureq` 3 blocking over rustls(ring) with the webpki roots **compiled in**,
  because this handset has no CA store of its own (`crates/lucina-net/Cargo.toml`). No tokio, no reqwest. The body is
  bounded by `MAX_BYTES = 512 * 1024` (`fetch.rs:17`) with a plain `Read::take`, so a cut page is a page with a note on
  it rather than an allocation that ends the session. A word with no dots is a search; `host/path` becomes https
  (`fetch.rs:53`).
* `html` — markup to blocks, a scanner over bytes and not a tree. No CSS, no script, no box model: `script`, `style`
  and their company contribute nothing, block tags end a line, `b`/`i`/`code` change the face, `a href` marks the text
  inside it as going somewhere, and a whitespace run collapses to one space that is **owed** rather than emitted
  (`html.rs:1-9`).
* `layout` — a column of runs at a width the caller supplies. It asks for widths through a `Measure` trait instead of
  owning a typeface, and every link gets **one touch area per line it appears on**, so a link that wraps is tappable on
  both rows (`layout.rs:55`).
* `doc` — the shape those three agree on: a title, blocks in reading order, the links they point at (`doc.rs:1-5`).

Because the crate owns no font and no window, **all of it is testable with a measurer that returns eight pixels a
letter**: 33 tests, no framebuffer, no handset, and nothing on the wire in the unit path — the one socket test dials a
loopback port with nothing behind it and asserts the error sentence (`fetch.rs:312`).

**`crates/lucina-app-net` is the screen**: the address field, the prose, the taps, a shelf of kept pages, the key row,
and a fetch thread that keeps the wire off the frame loop (`main.rs:22-24`, `Msg::Loaded` at `main.rs:123`). The shelf
is `/data/lucina/net/shelf.tsv`, one `title<TAB>url` per line, and because there is no keyboard (§ 23.8) a fresh
install starts with five seeded links: Example, the HTTP article, the Rust book, Hacker News, and this repository
(`main.rs:104`).

| | size | resident | first whole-screen paint |
| --- | --- | --- | --- |
| the installed armv7 build | 1,790,684 B at `sha256 9200114ef7e9980068aeedec810cea363c5f8064141ad712cc25e1ebe66394f2` | **1,444 KiB** | **34 ms** |
| the engine it is not | 133,599,760 B | 63,320 KiB with the engine up, **118,888 kB** to draw one page | — |

1,444 KiB against 118,888 kB is the whole argument of this section in two numbers. The size moved between the two
builds of this session — 1,788,756 B when the app first rendered, 1,790,684 B after the fifth key and the second door
were added — and both fit under the 6 MiB ceiling.

## 23.3 Four defects that only a screenshot of the real thing could show

The library's 33 tests passed before a single one of these was found, which is the argument for rendering the page
instead of asserting about it. Each is now pinned by a test that fails without its fix.

* **The space between two spans was eaten.** `layout::flow` splits a span into words, so a space belonging to neither
  of two differently styled runs simply vanished: *"one column of words that fit"* arrived on the glass as
  **"one column ofwords that fitthe"**. A span that is all whitespace, or that begins or ends with one, now leaves a
  `gap` flag that the next word pays for once (`layout.rs:158-226`).
  `a_space_at_the_end_of_a_span_is_a_gap_on_the_line` pins all six words by their `x` and `w`.
* **`<!DOCTYPE html>` was read aloud as the first line of every page.** A `<` followed by `!` or `?` is markup *about*
  the document; it was going into the text. `html::bang` (`html.rs:339`) now runs a comment to its `-->` and anything
  else to the next `>` — and a truncated one to the end of what was read, which is exactly what a page cut at 512 KiB
  leaves behind.
* **A list marker drew as "..".** `Ui::text_in` ellipsises anything wider than its rect, and the rect guessed for the
  bullet was narrower than the glyph. The marker's own width is measured now (`main.rs:412`); a page of lists had been
  reading as a page of dots.
* **The key row was drawn by an accident.** `if page != shelf && ui.button("Keep") { .. } else { ui.button("Quit") }`
  reads as one key or the other, but **`&&` short-circuits only its left side**: when the left operand holds,
  `ui.button("Keep")` is called — and in an immediate-mode UI a call is a draw — so the key is on the screen before
  the result is known. When the page is not the shelf and Keep was not tapped, the condition is false, the `else` runs,
  and Quit is laid out as well. **`a && ui.button("Keep") else ui.button("Quit")` therefore draws both buttons whenever
  `a` holds**, the panel's own frame showed five keys where the code argued for four, and **Quit was live only where it
  was the single button tested**. Quit is a key of its own now, and Keep is added where there is a page to keep
  (`main.rs:390-397`).

The regression test is the part worth copying. `the_keys_are_the_page_you_are_on` (`main.rs:799`) does not read the
source and does not guess coordinates: it pulls the row out of the **accessibility tree** — the keys a finger or Lucina
actually finds, four on the shelf and five on a page, in that order — then takes the bounds the tree reports for Quit,
clicks their centre, and asserts that the app asked to leave. `lucina-ax` is a dev-dependency for exactly that, the way
`lucina-app-desk` uses it.

## 23.4 Two doors a machine can use, and the argument trap

* `--read <url-or-words> [out.ppm]` fetches, parses and prints what the page was, with no screen and no finger. It is
  how an ssh session checks the wire, the parser and the font **on the handset itself**, and with an output file it
  paints the page it read.
* `--render <out.ppm> [fixture]` paints a page on the build host, from a file, with no wire and no device.

Both go through the message route — `core.message(Msg::Loaded(..))` and then `core.paint()` — because `Core::paint`
returns early when nothing has asked for a frame. That is why the first two renders came out identical, and why the
tests nudge the core with an `Input::Move` instead (`main.rs:685`).

Adding the second door broke the first: two branches each calling `args.next()` read `argv[2]` and `argv[3]` as if they
were `argv[1]`, so the second door shadowed the first. `main()` takes the word once and branches on it now
(`main.rs:619-621`).

## 23.5 Getting a file onto this handset is a tar stream, not a file

The BusyBox on the handset has **no scp and no sftp**, so a file moves as a stream:

```sh
tar cf - net.bin | ssh root@<rndis-ip> 'tar xf - -C /data/lucina/apps'
```

The first attempt piped the tar into `cat > /data/lucina/apps/net.bin`. That is how this project moves one file over
the exec channel (`AGENTS.md`'s update recipe; `docs/13` § 13.2 for the far-side digest that makes it safe), and it is
the wrong verb for a stream: `cat` writes the **archive**, not the file. The handset ended up holding 1,802,240 bytes
where 1,790,684 had been sent, with the ELF header at offset 512 instead of 0 — `od -c` at both offsets is what says
so — and a digest that matched nothing on either machine. `tar xf -` on the far side is the step that turns the stream
back into a file.

**Both ends are compared by digest before anything is run.** The installed `net.bin` is 1,790,684 B at
`sha256 9200114ef7e9980068aeedec810cea363c5f8064141ad712cc25e1ebe66394f2`, the same bytes the build host holds, with
`net.app` beside it (`id = net`, `title = Web`, `icon = net`, `needs_network = true`). Hashing at both ends is the rule
`docs/13` § 13.2 already runs a push by, and here it caught a wrong command in one step — before a broken binary was
blamed for it.

## 23.6 What the panel holds, and what reading it means

`/dev/fb0` is 320 x 1440 at 16 bpp with a stride of 640 (`docs/08-wifi-and-panel.md` § 8.1): three pages of 307,200 B,
921,600 in all. **Page 0 is the one the panel scans** and the one both programs write. Page 2 still carried an older
frame, which is why a dump has to be scored page by page instead of read as one image. Two traps, both from believing a
dump too easily.

* **A dump can lag the mapping.** Across the first run the three pages were byte-identical before, during and after the
  app ran, which reads as an app that never painted. It had painted — the flush of the mapped writes reached the memory
  the `read(2)` path serves some seconds later. **An unchanged digest across a run means identical pixels, not no
  paint.** The control that shows the difference is to repaint something that is *not* already there: with only the
  panel's own program running, an injected touch moves page 0, so the read path is live and merely late.
* **Two programs, one panel.** The panel's program is still `lucina-app-glass`, so it answers the same injected touch
  and paints over whatever the browser just drew. The frame captured after a tap on the shelf's list shows both at
  once — the browser's address bar
  (`https://www.rust-lang.org/book/ch01-00-getting-started.html`), its prose, its five keys, with the glass clock and
  its build card sitting on top of them. That is what two programs sharing one scanout looks like, and it is the
  argument for a launcher rather than for another app.

The claim that needs no interpretation is the clean one: with the browser's shelf on the panel and nothing else
painting, **page 0 of `/dev/fb0` matched the build host's render of the same screen at 100.00 % of all 153,600 pixels,
worst channel error 0**. The device and the harness put the same bytes in the same places, which is the same
byte-identical-render result `docs/12` established for the glass UI, now on a page that came off the network.

And the wire is real, on the device: `net.bin --read https://example.com/` answered

```
1 blocks, 0 links, 156 chars: Example Domain
```

in under a second, and the PPM it wrote is byte-identical to the host's render of the same response
(`sha256 8b4e2988ec1ed024b9b6138f0e278b08778d572d09959fb6be4fd1df0a004f18`). TLS, DNS, the parser, the font and the
layout all ran on armv7.

## 23.7 What a frame costs

`LUCINA_APP_TRACE=1` on the handset, one whole screen and the passes after it:

| | draw | present | dirty | input to screen | resident |
| --- | --- | --- | --- | --- | --- |
| the first frame | 14,703 us | 19,132 us | 1 rect, 153,600 px | — | 1,436 KiB |
| a pass with nothing new | 1,980 us | 8 us | 0 rects, 0 px | 3,002 us | 1,444 KiB |
| a pass after a touch | 9,740 us | 10 us | 0 rects, 0 px | 10,541 us | 1,444 KiB |

A whole screen is 34 ms of draw and present, so a first paint costs about what one moving frame already costs this
panel — measured at 36.24, 37.96 and 44.39 ms at 22.2, 21.6 and 18.4 fps while a page turns (`docs/20` § 20.3). It is
not comparable with the per-frame figures in `docs/14`–`docs/18`, because every `fps` there is a loop-tick rate and not
a paint rate (`docs/20` § 20.2). After that first frame the app writes only what changed,
which is why the passes that follow cost microseconds and not milliseconds: 8 us and 10 us of present against
19,132 us. **1.4 MiB resident is the number that made this crate possible where the engine is not.**

## 23.8 What is proven where, and what is not

Proven on the build host: 33 tests in `lucina-net`, 10 in `lucina-app-net`, clippy silent for both,
`check-fast` 44 s and 0 failed. Proven on the handset: the installed digest, a live HTTPS fetch and parse, the panel's
memory holding the same pixels the host renders, and the frame costs above.

Not proven, plainly:

* **Nobody's eyes were on the LCD.** The frame was read back out of the panel's memory, not photographed. The lamp was
  woken by an injected touch to take the reading, and the panel was handed back to its own program afterwards. The
  digest says the bytes are right; it says nothing about the panel's timing or the glass.
* **Nothing launches it.** `net.app` and `net.bin` sit where `lucina-shell` reads its apps, but the panel's program on
  this handset is the glass concept UI, which neither reads manifests nor starts apps. Until that changes, the browser
  is reached by running the binary — which is how every number in this section was measured. A launcher is the next
  piece of work this creates, not a follow-up to it.
* **The address field cannot be typed into.** There is no on-screen keyboard, and there is no usable injection route
  either: the keypad node advertises a handful of codes (217, 158, 139, 102 — `docs/19` § 19.4) and this 2.6.38 kernel
  silently drops an injected event whose code is outside its device's own bitmask, so `lucina-sendkeys --echo` on
  `event2` reads back nothing at all. The shelf is the way into the web today; typing a URL is not.
* **Serial 25 is still not built**, and `sha-bin` with `size 3205728` still describe the glass binary on the phone.
  Nothing in this work wrote to a NAND partition.
