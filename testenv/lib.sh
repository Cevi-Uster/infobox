# Gemeinsame Helfer fuer test.sh und test-features.sh (wird mit `.` eingebunden).
WP=${WP:-http://localhost:8088}
MAIL=${MAIL:-http://localhost:8025}
API=$WP/wp-json/chaeschtlizettel/v1
fail=0

ok()   { echo "ok   - $1"; }
nok()  { echo "FAIL - $1"; fail=1; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (erwartet '$3', erhalten '$2')"; fi; }
# contains NAME TEXT NEEDLE (fester String)
contains() { case "$2" in *"$3"*) ok "$1" ;; *) nok "$1 (fehlt: '$3')" ;; esac; }
# lacks NAME TEXT NEEDLE (fester String darf nicht vorkommen)
lacks() { case "$2" in *"$3"*) nok "$1 (unerwartet vorhanden: '$3')" ;; *) ok "$1" ;; esac; }
json() { python3 -c "import sys,json;d=json.load(sys.stdin);print($1)"; }

wait_ready() {
  echo "Warte auf Setup ..."
  i=0
  until curl -sf "$API/stufen" | grep -q jungschi@cevi-test.ch; do
    i=$((i+1)); [ $i -gt 120 ] && { echo "Timeout beim Warten auf Setup"; exit 1; }
    sleep 3
  done
}

# login USER PASSWORD COOKIEJAR
login() {
  curl -s -o /dev/null -c "$3" -b "wordpress_test_cookie=WP%20Cookie%20check" \
    --data-urlencode "log=$1" --data-urlencode "pwd=$2" -d "wp-submit=Log+In&testcookie=1" "$WP/wp-login.php"
}
# nonce COOKIEJAR -> REST-Nonce des eingeloggten Benutzers
nonce() { curl -s -b "$1" "$WP/wp-admin/admin-ajax.php?action=rest-nonce"; }
# rest JAR NONCE METHOD URL [JSON-BODY] -> Antwort-Body
rest() {
  if [ -n "${5:-}" ]; then
    curl -s -b "$1" -H "X-WP-Nonce: $2" -H 'Content-Type: application/json' -X "$3" -d "$5" "$4"
  else
    curl -s -b "$1" -H "X-WP-Nonce: $2" -H 'Content-Type: application/json' -X "$3" "$4"
  fi
}
# rest_status JAR NONCE METHOD URL [JSON-BODY] -> nur HTTP-Statuscode
rest_status() {
  if [ -n "${5:-}" ]; then
    curl -s -o /dev/null -w '%{http_code}' -b "$1" -H "X-WP-Nonce: $2" -H 'Content-Type: application/json' -X "$3" -d "$5" "$4"
  else
    curl -s -o /dev/null -w '%{http_code}' -b "$1" -H "X-WP-Nonce: $2" -H 'Content-Type: application/json' -X "$3" "$4"
  fi
}

# known_gap NAME ACTUAL EXPECTED: erwarteter Fehlschlag (xfail) fuer bekannte, noch nicht behobene Luecken.
# Weicht ACTUAL von EXPECTED ab -> "xfail" (kein Fehler). Stimmt es ueberein, ist die Luecke geschlossen:
# der Test schlaegt fehl und muss auf check/contains/lacks umgestellt werden (XPASS).
known_gap() {
  if [ "$2" = "$3" ]; then nok "XPASS - $1: behoben, bitte auf check umstellen"; else echo "xfail - $1 (aktuell '$2', erwartet '$3')"; fi
}
