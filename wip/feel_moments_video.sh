#!/bin/bash
# Puts the four flight feel moments side by side, today's flight on the left
# and the test build on the right, from the frames wip/feel_moments_probe.gd
# saves in /tmp/moments/<moment>[_today]/, and joins them into one video.
#   bash wip/feel_moments_video.sh [output.mp4]
set -e
OUT="${1:-/home/claude/ace_wombat_four_moments.mp4}"
FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
DIR=/tmp/moments
declare -A TITLE=(
	[afterburner]="Hitting afterburner"
	[break]="Hard break turn"
	[let_go]="Letting go of the stick"
	[dive]="Dive and pull-out"
)
: > "$DIR/clips.txt"
for m in afterburner break let_go dive; do
	ffmpeg -v error -y -framerate 60 -i "$DIR/${m}_today/frame_%03d.jpg" -framerate 60 -i "$DIR/$m/frame_%03d.jpg" \
		-filter_complex "[0:v]scale=960:540[a];[1:v]scale=960:540[b];[a][b]hstack=inputs=2,pad=1920:636:0:52:black,\
drawtext=fontfile=$FONT:text='${TITLE[$m]}':fontcolor=0xF8D470:fontsize=30:x=(w-text_w)/2:y=12,\
drawtext=fontfile=$FONT:text='Today':fontcolor=0xF8F8F8:fontsize=30:x=480-text_w/2:y=598,\
drawtext=fontfile=$FONT:text='Test build':fontcolor=0xA4DCBC:fontsize=30:x=1440-text_w/2:y=598" \
		-c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p "$DIR/clip_$m.mp4"
	echo "file 'clip_$m.mp4'" >> "$DIR/clips.txt"
done
ffmpeg -v error -y -f concat -safe 0 -i "$DIR/clips.txt" -c copy -movflags +faststart "$OUT"
echo "$OUT"
