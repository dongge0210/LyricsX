#!/bin/bash
#
# Fetch a song's syllable (TTML) lyrics from Apple Music and print the
# localized TTML document, so the parser's input can be read directly instead
# of guessed at from what the panel shows.
#
# Usage: ./fetch-toned-lyrics.sh [song id] [language]
#
# Needs two tokens, prompted for and never written anywhere:
#   - a developer token: the `Bearer` value the web player uses, visible in the
#     music.apple.com requests in a browser's network tab
#   - a media user token: `music-user-token`, same place, from a loaded song's
#     `amp-api` requests
#
# With no arguments it fetches song 1725417539 in zh-Hans.

if ! command -v jq >/dev/null; then
  echo "jq is required" >&2
  exit 1
fi

SONG_ID="${1:-1725417539}"
LANGUAGE="${2:-zh-Hans}"

printf "DEV_TOKEN: "
read -rs DEV_TOKEN
printf "\nMEDIA_USER_TOKEN: "
read -rs MEDIA_USER_TOKEN
printf "\n"

curl --silent --show-error --get \
  "https://amp-api.music.apple.com/v1/catalog/cn/songs/${SONG_ID}/syllable-lyrics" \
  -H "Authorization: Bearer $DEV_TOKEN" \
  -H "media-user-token: $MEDIA_USER_TOKEN" \
  -H 'Origin: https://music.apple.com' \
  -H 'Referer: https://music.apple.com/' \
  -H 'User-Agent: Mozilla/5.0' \
  --data-urlencode "l=${LANGUAGE}" \
  --data-urlencode 'extend=ttmlLocalizations' \
  | jq -r '.data[0].attributes.ttmlLocalizations // .'

unset DEV_TOKEN MEDIA_USER_TOKEN
