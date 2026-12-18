#!/bin/bash
# Conta os processos que a shell cria parada (regra "sem polling" do AGENTS.md).
# Fora do tests/run: reinicia a shell de verdade, duas vezes. Uso: tests/idle-spawn.sh [segundos]
# Como: um LD_PRELOAD (drop-in em /run, some no reboot) registra todo exec* e posix_spawn*
# feito pelo processo da shell, com o argv; filho de filho nao entra. Os primeiros 15 s
# depois de subir (carga inicial) sao descartados. Exige a tela destravada.
set -uo pipefail
secs=${1:-120}
warm=15
eco=~/eco/bin
dir=$XDG_RUNTIME_DIR/eco-idle-spawn
dropin=$XDG_RUNTIME_DIR/systemd/user/quickshell.service.d
log=$dir/exec.log
mkdir -p "$dir" "$dropin"
rm -f "$log"

cat >"$dir/hook.c" <<'EOF'
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

/* roda no filho do fork/vfork: so open/write/close, nada de malloc nem stdio */
static char path[512];
static int (*r_execve)(const char *, char *const[], char *const[]);
static int (*r_execv)(const char *, char *const[]);
static int (*r_execvp)(const char *, char *const[]);
static int (*r_execvpe)(const char *, char *const[], char *const[]);
static int (*r_spawn)(pid_t *, const char *, const posix_spawn_file_actions_t *, const posix_spawnattr_t *, char *const[], char *const[]);
static int (*r_spawnp)(pid_t *, const char *, const posix_spawn_file_actions_t *, const posix_spawnattr_t *, char *const[], char *const[]);

__attribute__((constructor)) static void init(void) {
  const char *p = getenv("ECO_SPAWN_LOG");
  if (p) strncpy(path, p, sizeof path - 1);
  unsetenv("ECO_SPAWN_LOG");
  unsetenv("LD_PRELOAD"); /* so a shell, nao os filhos */
  r_execve = dlsym(RTLD_NEXT, "execve");
  r_execv = dlsym(RTLD_NEXT, "execv");
  r_execvp = dlsym(RTLD_NEXT, "execvp");
  r_execvpe = dlsym(RTLD_NEXT, "execvpe");
  r_spawn = dlsym(RTLD_NEXT, "posix_spawn");
  r_spawnp = dlsym(RTLD_NEXT, "posix_spawnp");
}

static void put(char *b, size_t *n, const char *s) {
  while (*s && *n < 4000) b[(*n)++] = *s++;
}

static void note(char *const argv[]) {
  if (!path[0]) return;
  char b[4096];
  size_t n = 0;
  struct timespec t;
  clock_gettime(CLOCK_REALTIME, &t);
  char d[24];
  int i = 23;
  d[i] = 0;
  unsigned long v = (unsigned long)t.tv_sec;
  do d[--i] = '0' + v % 10; while (v /= 10);
  put(b, &n, d + i);
  for (int k = 0; argv && argv[k]; k++) {
    put(b, &n, k ? " " : "\t");
    put(b, &n, argv[k]);
  }
  for (size_t k = 0; k < n; k++)
    if (b[k] == '\n') b[k] = ' ';
  b[n++] = '\n';
  int fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
  if (fd >= 0) {
    (void)!write(fd, b, n);
    close(fd);
  }
}

int execve(const char *f, char *const a[], char *const e[]) { note(a); return r_execve(f, a, e); }
int execv(const char *f, char *const a[]) { note(a); return r_execv(f, a); }
int execvp(const char *f, char *const a[]) { note(a); return r_execvp(f, a); }
int execvpe(const char *f, char *const a[], char *const e[]) { note(a); return r_execvpe(f, a, e); }
int posix_spawn(pid_t *p, const char *f, const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *at, char *const a[], char *const e[]) {
  note(a);
  return r_spawn(p, f, fa, at, a, e);
}
int posix_spawnp(pid_t *p, const char *f, const posix_spawn_file_actions_t *fa, const posix_spawnattr_t *at, char *const a[], char *const e[]) {
  note(a);
  return r_spawnp(p, f, fa, at, a, e);
}
EOF
cc -shared -fPIC -O2 -o "$dir/hook.so" "$dir/hook.c" -ldl || exit 1

# shellcheck disable=SC2329 # chamada pelo trap
cleanup() {
  rm -f "$dropin/eco-idle-spawn.conf"
  systemctl --user daemon-reload
  "$eco/eco-restart-shell" >/dev/null ||
    echo "aviso: a shell segue com o LD_PRELOAD ate o proximo restart (inofensivo, so grava em $log)" >&2
}
printf '[Service]\nEnvironment=LD_PRELOAD=%s ECO_SPAWN_LOG=%s\n' "$dir/hook.so" "$log" >"$dropin/eco-idle-spawn.conf"
systemctl --user daemon-reload
trap cleanup EXIT
"$eco/eco-restart-shell" || exit 1

sleep "$warm"
start=$(command cat "$log" 2>/dev/null | wc -l)
if ((start == 0)); then
  echo "o hook nao gravou nada na subida: nao esta pegando os exec da shell" >&2
  exit 1
fi
echo "subida: $start processo(s); medindo $secs s parado (nao mexa na barra nem nos atalhos)..."
sleep "$secs"
idle=$(tail -n +"$((start + 1))" "$log")
if [[ -z $idle ]]; then
  echo "parada: 0 processos em $secs s"
  exit 0
fi
echo "parada: $(wc -l <<<"$idle") processo(s) em $secs s:"
cut -f2- <<<"$idle" | sort | uniq -c | sort -rn
exit 1
