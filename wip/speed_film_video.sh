#!/bin/bash
# Puts the speed feel moments side by side, this morning's build on the left
# and the new build on the right, from the frames and sound
# wip/speed_film_probe.gd saves in /tmp/film/<moment>[_before]/, and joins
# them into one video. Each moment plays twice: first with this morning's
# sound, then with the new build's. The frame-rate corner is blanked on both
# sides: the filming machine draws about one frame a second, so it would say
# "slow motion"; the film itself runs at 60 frames a second of sim time.
#   bash wip/speed_film_video.sh [output.mp4]
set -e
OUT="${1:-/home/claude/ace_wombat_speed_before_after.mp4}"
FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
DIR=/tmp/film
RATE=22050
declare -A TITLE=(
	[deck]="About 90 m over the fields"
	[canyon]="Down the canyon"
	[afterburner]="Afterburner from the new Air start"
	[cloud]="Through a cloud"
	[break]="Hard break turn over the fields"
)
# How long each clip runs (s): the break turn stops at 6.5 s, as the roll-out
# leaves the nose low and the jet heading for the ground in the last half
# second, which reads as a crash about to happen rather than a turn.
declare -A SECONDS_OF=(
	[deck]=6 [canyon]=5 [afterburner]=7 [cloud]=7.5 [break]=6.5
)
: > "$DIR/clips.txt"
for m in deck canyon afterburner cloud break; do
	for pass in before new; do
		if [ "$pass" = before ]; then SOUND="$DIR/${m}_before/sound.f32"; WHICH="Sound\\: this morning’s build"; else SOUND="$DIR/$m/sound.f32"; WHICH="Sound\\: new build"; fi
		ffmpeg -v error -y -framerate 60 -i "$DIR/${m}_before/frame_%03d.jpg" -framerate 60 -i "$DIR/$m/frame_%03d.jpg" \
			-f f32le -ar $RATE -ac 2 -i "$SOUND" \
			-filter_complex "[0:v]drawbox=x=iw-600:y=0:w=600:h=90:color=black:t=fill,scale=960:540[a];\
[1:v]drawbox=x=iw-600:y=0:w=600:h=90:color=black:t=fill,scale=960:540[b];\
[a][b]hstack=inputs=2,pad=1920:636:0:52:black,\
drawtext=fontfile=$FONT:text='${TITLE[$m]}':fontcolor=0xF8D470:fontsize=30:x=(w-text_w)/2:y=12,\
drawtext=fontfile=$FONT:text='This morning':fontcolor=0xF8F8F8:fontsize=28:x=480-text_w/2:y=600,\
drawtext=fontfile=$FONT:text='New build':fontcolor=0xA4DCBC:fontsize=28:x=1440-text_w/2:y=600,\
drawtext=fontfile=$FONT:text='$WHICH':fontcolor=0xC8C8C8:fontsize=20:x=(w-text_w)/2:y=606[v];\
[2:a]volume=-4dB,aresample=48000[s]" \
			-map "[v]" -map "[s]" -t ${SECONDS_OF[$m]} -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k -shortest \
			"$DIR/clip_${m}_$pass.mp4"
		echo "file 'clip_${m}_$pass.mp4'" >> "$DIR/clips.txt"
	done
done
ffmpeg -v error -y -f concat -safe 0 -i "$DIR/clips.txt" -c copy -movflags +faststart "$OUT"
echo "$OUT"
