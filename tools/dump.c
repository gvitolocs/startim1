/* startim1-dump: read every MTD partition to the SD card, from recovery, as root.
 * Read-only: opens /dev/mtd/mtdN O_RDONLY and writes copies; writes nothing to NAND. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/sysmacros.h>

#define MTD_MAJOR 90
#define CHUNK (1u << 20)

static const char *outdir(void)
{
	static const char *cands[] = { "/sdcard", "/mnt/sdcard", "/data/local/tmp", NULL };
	for (int i = 0; cands[i]; i++) {
		char p[256];
		snprintf(p, sizeof p, "%s/startim-dump", cands[i]);
		if (mkdir(p, 0755) == 0 || errno == EEXIST) {
			int fd = open(p, O_WRONLY | O_CREAT, 0644);
			if (fd >= 0) { close(fd); return cands[i]; }
		}
	}
	return NULL;
}

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	fprintf(stderr, "startim1-dump: uid=%d\n", getuid());
	const char *base = outdir();
	if (!base) { fprintf(stderr, "no writable output dir\n"); return 3; }
	char dir[256];
	snprintf(dir, sizeof dir, "%s/startim-dump", base);
	fprintf(stderr, "output: %s\n", dir);

	FILE *mf = fopen("/proc/mtd", "r");
	if (!mf) { perror("/proc/mtd"); return 3; }
	char out[256];
	snprintf(out, sizeof out, "%s/MANIFEST.txt", dir);
	FILE *man = fopen(out, "w");
	fprintf(man, "# name size fnv1a64\n");

	char line[256];
	while (fgets(line, sizeof line, mf)) {
		unsigned long size, erasesize; char name[64] = {0}; char dev[32] = {0};
		if (sscanf(line, "%31[^:]: %lx %lx \"%63[^\"]\"", dev, &size, &erasesize, name) < 3) continue;
		int n = -1;
		if (sscanf(dev, "mtd%d", &n) != 1) continue;
		char node[64], dst[300];
		snprintf(node, sizeof node, "/dev/mtd/mtd%d", n);
		if (access(node, R_OK) != 0) {
			if (mknod(node, S_IFCHR | 0600, makedev(MTD_MAJOR, n)) != 0 && errno != EEXIST)
				mknod(node, S_IFCHR | 0600, makedev(MTD_MAJOR, n + 100));
		}
		int fd = open(node, O_RDONLY);
		if (fd < 0) { fprintf(stderr, "%s: open %s: %s\n", name, node, strerror(errno)); continue; }
		snprintf(dst, sizeof dst, "%s/%s.bin", dir, name);
		int of = open(dst, O_WRONLY | O_CREAT | O_TRUNC, 0644);
		if (of < 0) { fprintf(stderr, "%s: open %s: %s\n", name, dst, strerror(errno)); close(fd); continue; }
		unsigned long long fnv = 1469598103934665603ULL, total = 0;
		unsigned char *buf = malloc(CHUNK);
		if (!buf) { fprintf(stderr, "malloc failed\n"); close(fd); close(of); continue; }
		while (total < size) {
			unsigned long want = (size - total) > CHUNK ? CHUNK : (unsigned long)(size - total);
			ssize_t r = read(fd, buf, want);
			if (r <= 0) break;
			for (ssize_t i = 0; i < r; i++) { fnv ^= buf[i]; fnv *= 1099511628211ULL; }
			ssize_t w = write(of, buf, r);
			if (w != r) { fprintf(stderr, "%s: short write\n", name); break; }
			total += r;
		}
		free(buf);
		close(fd); close(of);
		fprintf(man, "%s %llu %016llx\n", name, total, fnv);
		fflush(man);
		fprintf(stderr, "dumped %s: %llu / %lu bytes\n", name, total, size);
	}
	fclose(mf); fclose(man);
	snprintf(out, sizeof out, "%s/DONE", dir);
	FILE *d = fopen(out, "w"); if (d) { fprintf(d, "ok\n"); fclose(d); }
	return 0;
}
