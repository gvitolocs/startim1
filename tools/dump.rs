// startim1-dump: read every MTD partition to the SD card, running as root in recovery.
// Read-only on NAND: opens the mtd char device O_RDONLY and copies it out.
use std::ffi::CString;
use std::fs::{self, File};
use std::io::{Read, Write};

const MTD_MAJOR: u32 = 90;

fn pick_dir() -> String {
    for base in ["/sdcard", "/mnt/sdcard", "/data/local/tmp"] {
        let d = format!("{}/startim-dump", base);
        if fs::create_dir_all(&d).is_ok() {
            let t = format!("{}/.probe", d);
            if File::create(&t).is_ok() {
                return d;
            }
        }
    }
    eprintln!("startim1-dump: no writable output directory");
    std::process::exit(3);
}

fn mknod_chr(path: &str, minor: u32) -> std::io::Result<()> {
    let p = CString::new(path).unwrap();
    let dev = (MTD_MAJOR << 8) | (minor & 0xff);
    let ret: i32;
    unsafe {
        core::arch::asm!(
            "svc 0",
            inlateout("r0") -100i32 => ret,
            in("r1") p.as_ptr(),
            in("r2") 0o020000u32 | 0o600, // S_IFCHR | 0600
            in("r3") dev,
            in("r7") 328u32, // __NR_mknodat
            options(nostack)
        );
    }
    if ret < 0 {
        return Err(std::io::Error::from_raw_os_error((-ret) as i32));
    }
    Ok(())
}

fn open_mtd(dev: &str, minor: u32) -> Result<File, (String, std::io::Error)> {
    let mut last = String::new();
    for path in [format!("/dev/mtd/{}", dev), format!("/dev/{}", dev), format!("/dev/block/{}block{}", dev, minor)] {
        match File::open(&path) {
            Ok(f) => return Ok(f),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                let _ = mknod_chr(&format!("/dev/mtd/{}", dev), minor);
                if let Ok(f) = File::open(&format!("/dev/mtd/{}", dev)) { return Ok(f) }
                last = path;
            }
            Err(e) => return Err((path, e)),
        }
    }
    Err((last, std::io::Error::from_raw_os_error(2)))
}

fn main() {
    let dir = pick_dir();
    eprintln!("startim1-dump: uid={} out={}", unsafe { getuid() }, dir);
    let mut man = File::create(format!("{}/MANIFEST.txt", dir)).expect("manifest");
    writeln!(man, "# name size fnv1a64").ok();
    let mtd = fs::read_to_string("/proc/mtd").unwrap_or_default();
    let mut count = 0;
    for line in mtd.lines() {
        let Some((dev, rest)) = line.split_once(':') else { continue };
        let fields: Vec<&str> = rest.split_whitespace().collect();
        if fields.len() < 3 { continue }
        let Ok(size) = usize::from_str_radix(fields[0], 16) else { continue };
        let name = fields[2].trim_matches('"');
        let minor: u32 = dev.trim().trim_start_matches("mtd").parse().unwrap_or(0);
        let mut src = match open_mtd(dev.trim(), minor) {
            Ok(f) => f,
            Err((p, e)) => { eprintln!("{name}: open {p}: {e}"); continue }
        };
        let dst_path = format!("{}/{}.bin", dir, name);
        let mut dst = match File::create(&dst_path) {
            Ok(f) => f,
            Err(e) => { eprintln!("{name}: create {dst_path}: {e}"); continue }
        };
        let mut buf = vec![0u8; 1 << 20];
        let mut total = 0usize;
        let mut fnv: u64 = 0xcbf29ce484222325;
        while total < size {
            let want = std::cmp::min(buf.len(), size - total);
            let n = match src.read(&mut buf[..want]) { Ok(0) => break, Ok(n) => n, Err(e) => { eprintln!("{name}: read {e}"); break } };
            for b in &buf[..n] { fnv ^= *b as u64; fnv = fnv.wrapping_mul(0x100000001b3); }
            if let Err(e) = dst.write_all(&buf[..n]) { eprintln!("{name}: write {e}"); break }
            total += n;
        }
        writeln!(man, "{name} {total} {fnv:016x}").ok();
        eprintln!("dumped {name}: {total} / {size} bytes");
        count += 1;
    }
    let _ = File::create(format!("{}/DONE", dir)).map(|mut f| writeln!(f, "partitions={count}"));
    eprintln!("startim1-dump: done, {count} partitions");
}

unsafe extern "C" { fn getuid() -> u32; }
