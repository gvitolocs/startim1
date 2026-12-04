#include <unistd.h>
#include <stdio.h>
#include <fcntl.h>
#include <sys/stat.h>
int main(void)
{
	const char *t = "/data/local/tmp/trig";
	int f = open(t, O_WRONLY | O_CREAT | O_TRUNC, 0755);
	unsigned char junk[4] = { 0xff, 0xff, 0xff, 0xff };
	write(f, junk, 4); close(f); chmod(t, 0755);
	execl(t, t, (char *)0);
	perror("execl");
	return 1;
}
