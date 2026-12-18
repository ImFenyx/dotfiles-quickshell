#!/bin/bash
# scripts/wall-scan.sh com fixture temporaria (cache e XDG_CACHE_HOME proprios).
# Pega: arquivo oculto ou nao-midia entrar na lista, linha sem os 11 campos, video
# sem duracao, split de nome com espaco, cache reaproveitado sem rodar magick/ffprobe,
# scan de outra raiz apagar o cache da primeira, orfao nao podado/refeito, -j mudar
# o resultado, raiz inexistente devolver 0.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
script="$here/../scripts/wall-scan.sh"

for dep in magick ffmpeg ffprobe sha1sum; do
  if ! command -v "$dep" >/dev/null; then
    echo "pula - sem $dep"
    exit 77
  fi
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_CACHE_HOME=$tmp/cache
cache=$XDG_CACHE_HOME/quickshell/wallthumbs/v2
root=$tmp/root
root2=$tmp/root2
fails=0
check() { # check <descricao> <obtido> <esperado>
  if [[ $2 == "$3" ]]; then
    echo "ok - $1"
  else
    echo "not ok - $1: obtido '$2', esperado '$3'"
    fails=$((fails + 1))
  fi
}

mkdir -p "$root/sub/deep" "$root/space name" "$root/sub/empty" "$root/.hidden"
magick -size 320x180 xc:red "$root/a.jpg"
magick -size 200x100 xc:blue "$root/b.png"
ffmpeg -nostdin -v error -f lavfi -i color=c=blue:s=160x90:d=1 \
  -pix_fmt yuv420p -y "$root/sub/c.mp4"
magick -size 100x50 xc:green "$root/sub/deep/d.webp"
magick -size 50x50 xc:white "$root/.hidden/e.jpg"
magick -size 50x50 xc:black "$root/space name/f.jpg"
echo "nao e midia" >"$root/notes.txt"

out=$("$script" -j 4 "$root")
check "saida 0" "$?" "0"
check "5 midias" "$(printf '%s\n' "$out" | wc -l)" "5"
check "11 campos em toda linha" "$(printf '%s\n' "$out" | awk -F'\t' 'NF != 11' | wc -l)" "0"
check "rel sem ./" "$(printf '%s\n' "$out" | cut -f1 | sort | tr '\n' ' ')" \
  "a.jpg b.png space name/f.jpg sub/c.mp4 sub/deep/d.webp "
check "oculto e txt fora" "$(printf '%s\n' "$out" | awk -F'\t' '$1 ~ /hidden|notes/ { n++ } END { print n + 0 }')" "0"
check "dimensao da imagem" "$(printf '%s\n' "$out" | awk -F'\t' '$1 == "a.jpg" { print $6 "x" $7 }')" "320x180"
check "video com duracao e codec" \
  "$(printf '%s\n' "$out" | awk -F'\t' '$1 == "sub/c.mp4" { print ($8 + 0 > 0) ":" $9 }')" "1:h264"
check "thumb existe" "$(printf '%s\n' "$out" | awk -F'\t' '{ print $2 }' | while read -r t; do [[ -s $t ]] || echo ruim; done | wc -l)" "0"

# cache hit: nenhum binario externo e chamado e nada e reescrito
before=$(find "$cache" -type f -printf '%f %T@\n' | sort)
mkdir -p "$tmp/fake"
for dep in magick ffmpeg ffprobe; do
  printf '#!/bin/sh\necho %s >>"%s/calls"\nexit 1\n' "$dep" "$tmp" >"$tmp/fake/$dep"
  chmod +x "$tmp/fake/$dep"
done
out_hit=$(PATH="$tmp/fake:$PATH" "$script" -j 2 "$root")
check "hit devolve as mesmas linhas" "$(printf '%s\n' "$out_hit" | sort)" "$(printf '%s\n' "$out" | sort)"
check "hit nao chama magick/ffprobe/ffmpeg" "$([[ -s $tmp/calls ]] && echo chamou)" ""
after=$(find "$cache" -type f -printf '%f %T@\n' | sort)
check "hit nao reescreve o cache" "$after" "$before"

# outra raiz nao poda o cache da primeira
mkdir -p "$root2"
magick -size 40x40 xc:yellow "$root2/outra.jpg"
"$script" -j 1 "$root2" >/dev/null
check "cache da primeira raiz intacto" \
  "$(printf '%s\n' "$out" | awk -F'\t' '$2 ~ /-.*\.jpg$/ && $1 != "outra.jpg" { print $2 }' | while read -r t; do [[ -s $t ]] || echo sumiu; done | wc -l)" "0"
check "raiz 2 no cache" "$(find "$cache" -name '*.jpg' | wc -l)" "6"

# orfaos: jpg sem meta e refeito; meta sem jpg (de arquivo que sumiu) e podado
victim=$(printf '%s\n' "$out" | awk -F'\t' '$1 == "b.png" { print $2 }')
rm -f "${victim%.jpg}.meta"
touch -d '2 days ago' "$victim"
out_fix=$("$script" -j 1 "$root")
check "jpg sem meta refeito" "$([[ -s ${victim%.jpg}.meta ]] && echo ok)" "ok"
check "jpg refeito e recente" "$(find "$victim" -mmin -2 -print -quit)" "$victim"
check "linha do b.png continua" "$(printf '%s\n' "$out_fix" | awk -F'\t' '$1 == "b.png" { print $3 }')" "image"

dead="$cache/deadbeefdeadbeef-1-1.meta"
printf 'video\tN/A\tN/A\tN/A\tN/A\tN/A\tN/A\n' >"$dead"
touch -d '2 days ago' "$dead"
"$script" -j 1 "$root" >/dev/null
check "meta sem jpg podado" "$([[ -e $dead ]] && echo ficou)" ""

# -j1 e -j4 dao o mesmo conjunto
check "j1 = j4" "$("$script" -j 1 "$root" | sort)" "$("$script" -j 4 "$root" | sort)"

"$script" "$tmp/nao-existe" >/dev/null 2>&1
check "raiz inexistente sai 2" "$?" "2"

((fails == 0))
