# 24 — The reading library on the memory card: pages that open from `/mnt`, and the rule about who may name a path (2026-12-07)

`docs/23` gave the handset a browser and left it with one kind of address. This is the other kind: the reader opens a
page from the memory card now, through `file://`, with the same parser, the same layout, the same screen and the same
ceiling it uses for a page off the wire.

No new program and no daemon were needed, because **the card is mounted at `/mnt` on every boot by `/init`** —
`docs/10-the-flash-write-is-a-bootloader-job.md` § 10.7 prints `sd: mmcblk0p1 mounted, log also at /mnt/lucina-boot.log`
for a boot nobody set up beforehand. A file on the card is a file the app can open. That is the same reason the app can
read `/data` at all: `docs/11-data-the-only-thing-that-survives.md` is the document about what survives a reboot, and
the card is the half of that answer a person can put in a pocket.

The feature is not the interesting part. A browser that reads local paths **can be pointed at the handset's own files
by a page that somebody else wrote**, and that is what § 24.3 is about; §§ 24.1–24.2 and 24.4 are its plumbing.
Nothing here writes a NAND partition: files were added under a directory on the card, one program was copied into
`/data/lucina/apps`, and those are the only two places a file lives in this project.

## 24.1 `fetch::get` became `fetch::open`, and the second argument is the question

The wire door and the card door are one function now, and the difference between them is a boolean the caller passes:

```rust
fetch::open(url, /* allow_file */ false)   // was: fetch::get(url)
```

`open` **takes the caller's word for whether a human chose that address.** That is an unusual thing for a fetch
function to accept, and it is the whole trust relationship of this feature stated as an argument instead of being
inferred from the shape of a string. Every call site has to answer the question "did a person pick this", and the
answer is visible in the code that calls it — which is what makes § 24.3 auditable at all.

The local side of it is three small functions in `crates/lucina-net/src/fetch.rs`:

* `file_path()` strips the scheme, **requires a leading `/`** on what is left, and percent-decodes. So
  `file:///mnt/lucina-library/index.html` is the path `/mnt/lucina-library/index.html`, and a `file:` address that
  does not read as an absolute path is refused rather than resolved against whatever the current directory happens to
  be. A card page with a `%20` in its name opens, because the card's filesystem is not the web's.
* `read_local()` bounds the read with **the same 512 KiB ceiling as the wire** — `MAX_BYTES`
  (`crates/lucina-net/src/fetch.rs:18`) — so the card cannot be a way around the limit. `docs/23` § 23.2's reason for
  the cap is the reason for using it twice: a cut page is a page with a note on it, not an allocation that ends the
  session. A local file is not trusted with more memory than a remote one simply because it arrived faster.
* `mime_of()` classifies by extension, and an unknown type is **named and refused**, not drawn as markup.

## 24.2 A folder is not a page, and a type the reader does not know is not prose

The error paths got sentences, because the thing a person does first with a local reader is point it at the wrong level
of a tree.

* A directory answers `… is a folder, not a page`. It is not drawn as an empty page and not drawn as a listing —
  the reader has nothing to draw a folder with, so it names the path and stops.
* A file that is not there answers `no page at …`, with the address in it. Same shape as the folder answer above: the
  reader names the thing it could not use, rather than painting an empty page and leaving a person to wonder whether
  the page was empty or the address was wrong.
* A file whose extension means nothing to `mime_of()` is named and refused. The reader draws text out of markup, so a
  binary handed to it would arrive as a page of fragments that *looks* like a page. A refusal that says what the file
  was called is a better outcome than a confident rendering of noise, and § 24.8 has the case from this card where a
  confident rendering would have been outright wrong.

## 24.3 The rule, and the two places it is enforced

The rule, as written down for this app: **who is allowed to name a local address. The person.** Their own shelf may;
a page that is itself on the handset may; a page that came off the wire **may not link to local storage.** The
distinction is not scheme-based politeness, it is a statement about consent: *typing an address is a choice; following
a link is not.* A card page is allowed to link within the card, because the person put both files there. A site on the
internet is not allowed to reach the card, because the person chose a URL and did not choose their files.

And the rule is enforced twice, in the pattern this repository already uses for `lucina-appupdate`'s
`Kind::Partition` refusal (`docs/13-an-app-update-system-that-never-writes-flash.md` § 13.1) and for
`lucina-apptest`'s three refusals ("enforced twice", `docs/19-a-test-suite-that-runs-on-the-phone.md` § 19.2):

1. **The app refuses synchronously, before any thread starts**, in `load()` (`crates/lucina-app-net/src/main.rs`).
   This matters because of how `docs/23` § 23.2 keeps the wire off the frame loop: the fetch runs on its own thread and
   reports back through `Msg::Loaded`. A refusal made *on that thread* is a refusal that arrives after the finger
   moved on, in some later frame. Made in `load()`, it is in the same frame as the tap, and no thread, no socket and no
   open on the card ever happened.
2. **`fetch::open` refuses again**, so the rule is a property of the crate and not of one screen. A future app, a
   suite step, a shell invocation of `--read`: they all go through the same gate, and forgetting to check is not
   sufficient.

What the rule is *not* is stated in § 24.8, because it would otherwise be read as more than it is.

## 24.4 `absolutize` learned that a base can have no host

`crates/lucina-net/src/html.rs`'s `absolutize` now accepts `file` as a base scheme and keeps `file:` hrefs. This is the
case the library in § 24.5 needs and the reason the browser had to change at all: an index page on the card points at
its children with **relative** hrefs, and the only way to resolve one of those is to inherit the scheme — and the
absence of a host — from the page you are on. Until this, "resolve a relative link" quietly meant "against a host",
which is a thing a card does not have.

Two details, both of them the honest reading rather than the convenient one:

* A protocol-relative href — `//x/y` — on a `file` base returns `None`. On an https page that form is short for the
  same scheme with the page's own host in front of it; it works because such a page *has* a host to complete the
  address with. A card page has none, so completing it would mean inventing one. `None` leaves the words on the page
  and takes the link away, which says "this one I cannot resolve" instead of dialing a guess.
* Resolution carries no privilege of its own. A relative href resolved against a wire base yields a wire URL, and one
  resolved against a card base yields a card URL — so § 24.3's rule survives resolution intact. What it means is that
  the **base** of a page off the wire must never be allowed to become `file`, which is exactly what `load()` refuses.

## 24.5 `scripts/startim1-library.sh`, the reading library on the card

One repeatable script builds what the reader reads. It runs from a checkout of this repository and writes to the card.

* It converts the **published markdown documents of this repository** — from its own `docs/`, via pandoc,
  `-f gfm -t html5 --standalone` — into `/mnt/lucina-library/diana/*.html`. The card holds **25 files across
  864 KiB** in that directory (§ 24.7), counted after this document itself landed in `docs/` and was therefore carried
  by the next run; and because the script reads `docs/`, re-running it after a document lands is what puts that
  document on the card — this one included.
* It writes an index page with **relative hrefs**. That is the § 24.4 case the browser was extended for, and it is also
  the case § 24.3 exists to make impossible for anybody but the owner: a page on the handset may link into the handset.
* It generates one top page whose every figure was **measured live off the handset at the moment the script ran**: the
  kernel string, `MemTotal` / `MemFree` / `SwapTotal`, free space on the data area, per-directory sizes, the installed
  programs, the two settings from `docs/17`, the shelf count, and the card's own mount line. **Re-running it is how the
  page stays true** — a document about a handset drifts, and this one is regenerated instead of corrected.

Nothing in the script writes a flash partition. It adds or replaces files under the library directory and removes
nothing, which is the same gate `docs/19` § 19.2 holds a suite to: the tool that could destroy something is the tool
that must not be able to.

One thing this document deliberately does not reproduce: **that top page is the handset's own inventory, and it carries
the owner's file names and dates.** It lives on the card. The figures quoted in § 24.7 are the ones measured about the
reader and the install, and they are written down here precisely because they are not personal.

## 24.6 The shelf, 17 rows, three of them local

The shelf is `/data/lucina/net/shelf.tsv` — one row per line, `title<TAB>url` — introduced in `docs/23` § 23.2 with
five seeded links. It holds **17 rows** now, and the order is the argument:

* **The three card rows come first.** The library index, the document index, and this boot's kernel log at
  `file:///mnt/lucina-boot.log`.
* Then **14 web rows**, each one there because it was read on the handset, not because it looked plausible.

The shelf is the route into local storage precisely because it is the record of a choice: every row was put there by
the person, by `Keep` or by hand, which is the class § 24.3 allows to name a path. It is also the only route today,
because `docs/23` § 23.8's missing keyboard has not arrived — you cannot type `file:///mnt/…` into the address field,
so a card page is reached from a row rather than from a name.

The log row is the one worth reading twice. `docs/11` § 11.7 records that the boot log lives on a tmpfs and dies with
the boot; what makes it readable in a browser is `/init` mirroring it to the card (§ 10.7's `log also at
/mnt/lucina-boot.log`). A shelf row pointing at the card copy is a row about *this* boot that will still mean something
after the next one.

## 24.7 What is proven, and by which number

These are the measurements of the day the card went on — 2026-12-07, the reader at 1,796,092 B — and they age with the
next release: `docs/19` § 19.5 is where the suite's current tally lives, and `startim1-net.suite`'s header carries
each run it made.

| what | measured |
|---|---|
| the installed program | **1,796,092 B**, mode **755**, `sha256 e8b2f1fead769a3767d84504eb2ab759cd0d4ee0987e20afa54e315073430071` |
| the library on the card | **25 files / 864 KiB** in `diana/`, plus a **5,148 B** index in a **32 KiB** cluster — **928 KiB** for all of `/mnt/lucina-library` |
| a card page, read on the handset | `--read file:///mnt/lucina-library/index.html` → `10 blocks, 3 links, 4404 chars: What this handset holds` |
| the suite, on the handset | `crates/lucina-apptest/suites/startim1-net.suite` — **6 cases, 47 steps, 6 pass** |
| the host tests | **40** in `lucina-net`, **12** in `lucina-app-net` |

Four readings out of that table deserve the sentence each.

**The `--read` line is § 24.4 proving itself.** It is `docs/23` § 23.4's first door aimed at a card instead of a wire,
and it answers in the same form as the first live reading in `docs/23` § 23.6 did: 10 blocks of prose and **3 links** —
the three the index page carries in relative hrefs, resolved against a `file` base with no host anywhere in sight, and
tappable.

**The binary grew and stayed installable.** 1,796,092 B against `docs/23` § 23.2's 1,790,684 B is 5,408 B more
(arithmetic on the two published sizes, not a new measurement), still far under the 6 MiB single-member ceiling
`docs/23` § 23.1 quotes. It went in as a file under `/data/lucina/apps`, at mode 755, and the digest above is
**identical at both ends of the transfer** — the rule `docs/23` § 23.5 runs every copy by. **No NAND partition was
written.**

**The library's two size figures answer two questions.** 864 KiB is `du -sk /mnt/lucina-library/diana`; 928 KiB is
`du -sk /mnt/lucina-library`, and the 64 KiB between them is not a directory somebody forgot — it is vfat rounding
every allocation to its cluster size, so the 5,148-byte index occupies 32 KiB and the library's own entry another
32 KiB. Allocated and counted bytes are different measurements, and this document first printed the parent's figure
under the child's name. Re-reading the handset the next day caught it: the command was right the whole time, and what
was wrong was which path its argument had.

**The suite pins a digest, and one edit explains why.** The last source change before the build was a clippy fix — a
`collapsible_if` rewritten as a let-chain, with no behaviour in it at all. It left the length identical and moved the
digest. A case that checks `size` alone would have passed over a rebuild of different bytes, and a case that checks
only that the app runs would not have noticed either; `startim1-net.suite` pins the digest, so 47 steps on the handset
are evidence about *these* bytes — the same reason `docs/13` § 13.2 hashes a push at both ends before anything is run.

**The index page shipped with holes, and a semantic check is what found them.** The first two versions of the generated
page read *"Diana, read off herself on ."* and *" documents, read off the memory card"* — the figures were missing. The
script builds a paragraph out of one `printf` per source line and had hung each argument on the **last** line while the
`%s` sat in the first; POSIX `printf` fills a missing operand with an empty string and ignores an unused argument, so
the page came out grammatical and hollow. `sh -n` cannot see it, because the script is syntactically perfect, and the
card looked fine until it was read. That is the fast-check's shellcheck step (`SC2182`/`SC2183`) earning its place in a
gate that is otherwise about Rust.

## 24.8 What does not work, stated plainly

* **This handset has no audio path in the running kernel.** `/dev/snd` is absent, `/proc/asound/cards` is empty,
  `/dev/lucina-audio-ctl` is absent. So the music player and the voice recorder — the two apps whose storage contract
  is the friendliest, since a track and a recording are each one file with no schema — **cannot work at all here**, and
  a card full of them would not change that. The card's value as a *media* shelf is unproven on this handset; § 24.5
  installs its value as a text shelf, which is the one that is measured.
* **There was 8,968 kB free and no swap**, so the photographs on the card were never attempted. `docs/23` § 23.1's
  arithmetic is the reason to stop there: 1,444 KiB is the whole reader, `MemTotal` is 155420 kB, and a full-size
  decode of a phone photograph needs an order of magnitude more buffer than this machine had free with the panel
  already resident. No image was opened, and none is claimed. The bytes a person keeps on a card are their own and are
  not reproduced here, which is also why this document quotes no filenames from it.
* **The note exports on the card are tablet handwriting, not text.** Their text layer is the fragments of ink strokes:
  there is no prose in them to extract. So the § 24.2 type refusal is not hypothetical, and neither is the
  disappointment after it — a reader that accepted those files would have drawn a page of splinters and called it a
  chapter.
* **That is why the real data installed here is text.** Text is what fits, what the parser handles, and what can be
  measured by a suite that reads the answer back off a command line.
* **`allow_file` is the caller's word, so this is a wall and not a sandbox** — `docs/19` § 19.7's sentence about the
  suite's own refusals applies here unchanged. Anything on this handset that can open a path under `/mnt` can read the
  card without asking the reader, and this is a rooted device whose shells are root shells. What the rule buys is
  narrower and is the point: *a page* cannot reach those files. The threat this feature created is a document somebody
  else wrote carrying a link into someone's storage, and that route is closed twice.
* Carried over from `docs/23` and still true: **nothing launches the app** — the numbers above were measured by running
  the binary — and **there is no keyboard**, which is why § 24.6's shelf is the interface rather than the address field.
