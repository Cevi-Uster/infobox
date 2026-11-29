#!/bin/sh
# Print the version for the next release.
# - No v* tag yet: use the Version header of the plugin.
# - Header version higher than latest tag (manual bump, e.g. major): use the header version.
# - Otherwise: latest tag with minor + 1.
set -eu
HEADER_FILE="${1:-chaeschtlizettel/chaeschtlizettel.php}"
HEADER=$(sed -n 's/^ *Version: *//p' "$HEADER_FILE" | head -1 | tr -d '\r ')
LATEST=$(git tag -l 'v[0-9]*' --sort=-v:refname | head -1 | sed 's/^v//')
if [ -z "$LATEST" ]; then
  echo "$HEADER"
elif [ "$HEADER" != "$LATEST" ] && [ "$(printf '%s\n%s\n' "$HEADER" "$LATEST" | sort -V | tail -1)" = "$HEADER" ]; then
  echo "$HEADER"
else
  echo "${LATEST%.*}.$(( ${LATEST##*.} + 1 ))"
fi
