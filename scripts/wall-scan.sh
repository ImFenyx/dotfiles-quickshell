#!/bin/bash
# Varre uma pasta de wallpapers recursivamente e imprime uma linha TSV por arquivo
# assim que a miniatura fica pronta (o serviço ordena depois). A linha tem 11 campos:
#   rel thumb kind mtime bytes w h duration codec fps bitrate
# rel e relativo a raiz; thumb e absoluto; imagem deixa os 4 ultimos vazios.
# Cache em $XDG_CACHE_HOME/quickshell/wallthumbs/v2, chave = sha1(caminho)-mtime-size.
# Saida: 0 ok, 2 raiz inexistente, 3 dependencia faltando.
set -uo pipefail

usage() { echo "uso: wall-scan.sh [-j N] <raiz>" >&2; }
jobs=4
while getopts ":j:" opt; do
  case $opt in
    j) jobs=$OPTARG ;;
    *) usage; exit 64 ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -eq 1 && -n $1 ]] || { usage; exit 64; }
[[ $jobs =~ ^[1-9][0-9]*$ ]] || { usage; exit 64; }

root=$(realpath -m -- "$1")
[[ -d $root ]] || exit 2

for dep in find xargs sha1sum magick ffmpeg ffprobe; do
  command -v "$dep" >/dev/null || exit 3
done

cache=${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/wallthumbs/v2
mkdir -p "$cache" || exit 1
export root cache image_exts video_exts

image_exts=" jpg jpeg png webp gif bmp avif jxl "
video_exts=" mp4 webm mkv mov m4v avi "

# Poda conservadora: nunca por troca de pasta. Par incompleto so depois de 10 min
# (evita corrida com outro scan), par completo com mais de 60 dias.
prune() {
  local f base
  find "$cache" -maxdepth 1 -name '*.tmp.*' -mmin +10 -delete 2>/dev/null
  for f in "$cache"/*.jpg; do
    [[ -e $f ]] || continue
    base=${f%.jpg}
    if [[ ! -s $base.meta ]]; then
      [[ -n $(find "$f" -mmin +10 -print -quit 2>/dev/null) ]] && rm -f "$f"
    elif [[ -n $(find "$f" -mtime +60 -print -quit 2>/dev/null) ]]; then
      rm -f "$f" "$base.meta"
    fi
  done
  for f in "$cache"/*.meta; do
    [[ -e $f ]] || continue
    base=${f%.meta}
    [[ -s $base.jpg ]] && continue
    [[ -n $(find "$f" -mmin +10 -print -quit 2>/dev/null) ]] && rm -f "$f"
  done
}

# video: um ffprobe so; valor ausente vira N/A (o JS converte em null)
probe_val() {
  printf '%s\n' "$probe" | sed -n "s/^format\.$1=//p; s/^streams\.stream\.0\.$1=//p" | head -1 | tr -d '"'
}

worker() {
  local rec=$1 mtime bytes path rel ext hash key jpg meta tmp kind w h dur codec fps rate ss dims probe
  [[ $rec == *$'\n'* ]] && return 0
  IFS=$'\t' read -r mtime bytes path <<<"$rec"
  [[ -n ${path:-} && -f $path ]] || return 0
  rel=${path#"$root"/}
  [[ $rel == "$path" ]] && return 0
  [[ $rel == *$'\t'* || $rel == *$'\n'* ]] && return 0

  ext=${path##*.}
  ext=${ext,,}
  if [[ $image_exts == *" $ext "* ]]; then
    kind=image
  elif [[ $video_exts == *" $ext "* ]]; then
    kind=video
  else
    return 0
  fi

  hash=$(printf '%s' "$path" | sha1sum | cut -c1-16)
  key="$hash-$mtime-$bytes"
  jpg=$cache/$key.jpg
  meta=$cache/$key.meta

  if [[ -s $jpg && -s $meta ]]; then
    IFS=$'\t' read -r kind w h dur codec fps rate <"$meta"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$rel" "$jpg" "$kind" "$mtime" "$bytes" "$w" "$h" "$dur" "$codec" "$fps" "$rate"
    return 0
  fi

  tmp=$cache/$key.tmp.$$.jpg
  if [[ $kind == image ]]; then
    dims=$(magick identify -ping -format '%w %h' "$path[0]" 2>/dev/null) || return 0
    read -r w h <<<"$dims"
    [[ $w =~ ^[0-9]+$ && $h =~ ^[0-9]+$ ]] || return 0
    magick "$path[0]" -auto-orient -thumbnail '320x180^' -gravity center \
      -extent 320x180 -strip -quality 82 "jpg:$tmp" 2>/dev/null || { rm -f "$tmp"; return 0; }
    dur= codec= fps= rate=
  else
    probe=$(ffprobe -v error -of flat \
      -show_entries format=duration,bit_rate:stream=codec_name,avg_frame_rate,width,height \
      "$path" 2>/dev/null) || return 0
    dur=$(probe_val duration); dur=${dur:-N/A}
    rate=$(probe_val bit_rate); rate=${rate:-N/A}
    codec=$(probe_val codec_name); codec=${codec:-N/A}
    fps=$(probe_val avg_frame_rate); fps=${fps:-N/A}
    w=$(probe_val width); w=${w:-N/A}
    h=$(probe_val height); h=${h:-N/A}
    codec=${codec//[$'\t\n']/}
    fps=${fps//[$'\t\n']/}
    ss=1
    [[ $dur =~ ^[0-9.]+$ ]] && awk -v d="$dur" 'BEGIN { exit !(d < 1.5) }' && ss=0
    ffmpeg -nostdin -v error -ss "$ss" -i "$path" -frames:v 1 \
      -vf 'scale=320:180:force_original_aspect_ratio=increase,crop=320:180' \
      -q:v 4 -y "$tmp" 2>/dev/null || { rm -f "$tmp"; return 0; }
  fi

  mv -f "$tmp" "$jpg" || { rm -f "$tmp"; return 0; }
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$kind" "$w" "$h" "$dur" "$codec" "$fps" "$rate" \
    >"$meta.tmp.$$" && mv -f "$meta.tmp.$$" "$meta" || { rm -f "$meta.tmp.$$"; return 0; }

  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$rel" "$jpg" "$kind" "$mtime" "$bytes" "$w" "$h" "$dur" "$codec" "$fps" "$rate"
  return 0
}
export -f worker probe_val

trap 'pkill -TERM -P $$ 2>/dev/null; exit 143' TERM INT

prune
find -H "$root" -mindepth 1 \( -name '.*' -prune \) -o \
  -type f -printf '%T@\t%s\t%p\0' 2>/dev/null |
  xargs -0 -r -n 1 -P "$jobs" bash -c 'worker "$1"' _
