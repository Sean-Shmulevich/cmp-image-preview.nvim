#!/bin/sh
# Generates the test images: fixtures.sh DIR. Needs ImageMagick 7 (magick) or 6 (convert).
set -e
mkdir -p "$1" && cd "$1"
m=$(command -v magick || command -v convert)
for font in /System/Library/Fonts/Helvetica.ttc /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf; do [ -f "$font" ] && break; done
n() { "$m" -font "$font" -size "$2" "gradient:$3-black" -bordercolor white -border 8 -gravity center -fill white -pointsize "${5:-90}" -annotate 0 "$4" "$1"; }
[ -f huge.png ] || {
  n img01.png 624x384 '#c33' 01; n img02.png 384x384 '#f82' 02; n img03.png 240x484 '#fd3' 03
  n img04.png 624x384 '#3a5' 04; n img05.png 384x384 '#28c' 05; n img06.png 240x484 '#83c' 06
  n fmt_jpeg.jpg 484x284 '#a40' JPEG; n fmt_webp.webp 484x284 '#04a' WebP; n fmt_bmp.bmp 484x284 '#4a0' BMP
  n fmt_tiff.tiff 484x284 '#a04' TIFF; n fmt_gif.gif 484x284 '#555' GIF
  n fmt_heic.heic 484x284 '#0a4' HEIC 2>/dev/null || rm -f fmt_heic.heic # needs libheif with an encoder
  n .f1.png 300x200 '#c33' 'frame 1' 50; n .f2.png 300x200 '#33c' 'frame 2' 50
  "$m" -delay 30 .f1.png .f2.png -loop 0 fmt_gif_animated.gif; rm -f .f1.png .f2.png
  printf '%s' '<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="#235"/><circle cx="200" cy="150" r="100" fill="#fc3"/></svg>' > fmt_svg.svg
  "$m" -size 400x300 xc:none -fill '#e48' -draw 'circle 200,150 200,30' alpha.png
  "$m" -size 3000x60 gradient:red-blue wide.png; "$m" -size 60x3000 gradient:red-blue tall.png
  "$m" -size 1x1 xc:red px_1x1.png; "$m" -size 16x16 xc:red tiny.png
  "$m" -size 17x9 xc:red px_17x9.png; "$m" -size 33x15 xc:red px_33x15.png; "$m" -size 7x50 xc:red px_7x50.png; "$m" -size 100x20 xc:red px_100x20.png
  printf 'not a png' > bad_garbage.png; : > bad_empty.png; head -c 60 img01.png > bad_cut.png
  printf 'plain text file\nsecond line\n' > readme.txt; printf '# notes\n' > notes.md
  "$m" -font "$font" -depth 8 -size 4000x3000 radial-gradient:orange-blue -gravity center -fill white -pointsize 700 -annotate 0 HUGE huge.png
}
