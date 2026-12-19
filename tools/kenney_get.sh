#!/bin/bash
# Download a Kenney (CC0) asset pack by its page slug into /opt/dl/kenney/<slug>/
# usage: kenney_get.sh train-kit
UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64)"
slug=$1; dir=/opt/dl/kenney/$slug; mkdir -p $dir; jar=$(mktemp)
id=$(curl -s -A "$UA" -c $jar https://kenney.nl/assets/$slug | grep -oE "data-download-id='[0-9a-f]+'" | head -1 | cut -d"'" -f2)
[ -z "$id" ] && { echo "no id for $slug"; exit 1; }
url=$(curl -s -A "$UA" -b $jar -e https://kenney.nl/assets/$slug https://kenney.nl/download-link/$id | python3 -c "import sys,json; print(json.load(sys.stdin).get('url',''))")
[ -z "$url" ] && { echo "no url for $slug"; exit 1; }
curl -s -A "$UA" -L -o $dir/pack.zip "$url" && (cd $dir && unzip -q -o pack.zip && rm pack.zip) && echo "ok $slug $(du -sh $dir | cut -f1)"
