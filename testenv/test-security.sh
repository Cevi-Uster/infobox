#!/bin/sh
# Sicherheits- und Robustheitstests gegen die laufende Testumgebung (siehe testenv/README.md).
# Gesicherte Eigenschaften sind normale Checks. Neu entdeckte, noch offene Luecken koennen vorab als
# `known_gap` (xfail) eingetragen werden (siehe lib.sh) und werden nach dem Fix zu check umgestellt.
. "$(dirname "$0")/lib.sh"

wait_ready

RUN=$$
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
FORM=$WP/wp-json/contact-form-7/v1/contact-forms/1510/feedback
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then DC="docker compose"; elif command -v podman >/dev/null 2>&1; then DC="podman compose"; else DC=""; fi
ADMIN=$(mktemp); LEITER=$(mktemp)
SIDS=""; UID_=""; MID=""; TZ_SAVED=""
jb() { printf "$@"; }
wpcli() { $DC -f "$(dirname "$0")/compose.yaml" run --rm -T --no-deps --entrypoint wp wpcli "$@" 2>/dev/null; }
status() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

login admin admin "$ADMIN"
AN=$(nonce "$ADMIN")
[ -n "$AN" ] && [ "$AN" != 0 ] || { echo "Login als admin fehlgeschlagen"; exit 1; }
login leiter1 leiter1 "$LEITER"
LN=$(nonce "$LEITER")

stufe_id() { curl -s "$API/stufen" | json "next((s['stufen_id'] for s in d if s['name']=='$1'), '')"; }
cleanup() {
  [ -n "$MID" ]  && rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$(jb '{"id":%s}' "$MID")" >/dev/null
  [ -n "$UID_" ] && rest "$ADMIN" "$AN" DELETE "$WP/wp-json/wp/v2/users/$UID_?force=true&reassign=1" >/dev/null
  for s in $SIDS; do rest "$ADMIN" "$AN" POST "$API/stufen/delete/" "$(jb '{"stufen_id":%s}' "$s")" >/dev/null; done
  [ -n "$TZ_SAVED" ] && { wpcli option update timezone_string "$TZ_SAVED" >/dev/null; wpcli option update gmt_offset 0 >/dev/null; }
  rm -f "$ADMIN" "$LEITER"
}
trap cleanup EXIT

echo "== 1. Oeffentliche Leserechte =="
check "Anonym: /stufen lesbar (App)" "$(status "$API/stufen")" 200
check "Anonym: /chaeschtlizettel/1 lesbar (App)" "$(status "$API/chaeschtlizettel/1")" 200
check "Unbekannte Stufe -> 404" "$(status "$API/chaeschtlizettel/999999")" 404
check "Anonym: /stufen liefert E-Mail (App braucht sie)" "$(curl -s "$API/stufen" | json 'all(s["email"] for s in d)')" True
check "Anonym: /stufenmember ist nicht oeffentlich" "$(status "$API/stufenmember")" 401
check "Editor: /stufenmember ist nicht lesbar" "$(rest_status "$LEITER" "$LN" GET "$API/stufenmember")" 403
check "Admin: /stufenmember lesbar (Settings-Seite)" "$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json 'sorted(d[0].keys())')" "['id', 'stufen_name', 'user_name']"
check "App: /stufen/ mit Slash liefert stufen_id, name, email" "$(curl -s "$API/stufen/" | json 'all({"stufen_id","name","email"} <= set(s) for s in d)')" True
check "App: Chaeschtlizettel liefert alle Felder" "$(curl -s "$API/chaeschtlizettel/1" | json 'sorted(d)')" "['bis', 'email', 'geaendert', 'infos', 'mitnehmen', 'stufen_id', 'von', 'wo']"
check "Anonym: /wp/v2/users listet keine Benutzer ohne Beitraege" "$(curl -s "$WP/wp-json/wp/v2/users" | json "[u['slug'] for u in d if u['slug'].startswith('leiter')]")" "[]"
check "Anonym: /wp/v2/users?context=edit abgelehnt" "$(status "$WP/wp-json/wp/v2/users?context=edit")" 401
check "Admin: /wp/v2/users listet Benutzer (Settings-Seite)" "$(rest "$ADMIN" "$AN" GET "$WP/wp-json/wp/v2/users?per_page=100" | json 'len(d)>=3')" True

echo "== 2. Schreibrechte =="
SB='{"name":"x"}'; MB='{"id":1}'
for r in "stufen/insert|$SB" "stufen/update|{\"stufen_id\":1,\"name\":\"x\"}" "stufen/delete|{\"stufen_id\":1}" \
         "stufenmember/insert|{\"user_id\":1,\"stufen_name\":\"Biber\"}" "stufenmember/update|{\"id\":1,\"user_name\":\"admin\",\"stufen_name\":\"Biber\"}" "stufenmember/delete|$MB"; do
  p=${r%%|*}; b=${r#*|}
  check "Anonym: $p abgelehnt" "$(status -H 'Content-Type: application/json' -d "$b" "$API/$p/")" 401
  check "Editor: $p abgelehnt" "$(rest_status "$LEITER" "$LN" POST "$API/$p/" "$b")" 403
  check "Admin ohne Nonce: $p abgelehnt (CSRF)" "$(status -b "$ADMIN" -H 'Content-Type: application/json' -d "$b" "$API/$p/")" 401
done
check "Seed unveraendert nach Angriffen (3 Stufen)" "$(curl -s "$API/stufen" | json 'len(d)')" 3

echo "== 3. Eingabevalidierung =="
check "Ungueltiges JSON wird mit 400 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/insert/" '{kaputt')" 400
check "Leerer Body wird mit 400 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/insert/")" 400
check "Fehlendes Pflichtfeld wird mit 400 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/insert/" '{"abteilung":"m"}')" 400
B=$(jb '{"username":"sec%s","password":"sec%s-Pw1!","email":"sec%s@example.test","roles":["subscriber"]}' "$RUN" "$RUN" "$RUN")
UID_=$(rest "$ADMIN" "$AN" POST "$WP/wp-json/wp/v2/users" "$B" | json 'd["id"]')
check "Mitglied mit unbekannter Stufe wird mit 400 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$(jb '{"user_id":%s,"stufen_name":"GibtEsNicht"}' "$UID_")")" 400
check "Mitglied mit unbekanntem Benutzer wird mit 400 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/insert/" '{"user_id":999999,"stufen_name":"Biber"}')" 400
ORPHANS=$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json '" ".join(str(m["id"]) for m in d if m["stufen_name"]=="<unknown>" or m["user_name"]=="<unknown>")')
check "Ungueltige Anfragen erzeugen keine Waisen-Zuordnung" "$ORPHANS" ""
for o in $ORPHANS; do rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$(jb '{"id":%s}' "$o")" >/dev/null; done
rest "$ADMIN" "$AN" DELETE "$WP/wp-json/wp/v2/users/$UID_?force=true&reassign=1" >/dev/null; UID_=""

echo "== 4. Datenintegritaet =="
DN="Dup$RUN"
B=$(jb '{"name":"%s","abteilung":"m","jahrgang":2020,"email":"dup%s@cevi-test.ch"}' "$DN" "$RUN")
check "Stufe anlegen" "$(rest "$ADMIN" "$AN" POST "$API/stufen/insert/" "$B")" 1
SIDS=$(stufe_id "$DN")
check "Doppelter Stufenname wird mit 409 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/insert/" "$B")" 409
check "Doppelter Stufenname: nur eine Stufe angelegt" "$(curl -s "$API/stufen" | json "sum(1 for s in d if s['name']=='$DN')")" 1
check "Neue Stufe hat einen Chaeschtlizettel" "$(status "$API/chaeschtlizettel/$SIDS")" 200
check "Umbenennen auf vorhandenen Namen wird mit 409 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/update/" "$(jb '{"stufen_id":%s,"name":"Biber"}' "$SIDS")")" 409
check "Unbekannte Stufe aendern -> 404" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/update/" '{"stufen_id":999999,"name":"X"}')" 404
check "Unbekannte Stufe loeschen -> 404" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/delete/" '{"stufen_id":999999}')" 404
check "stufen_id muss Ganzzahl sein (SQL-Muster)" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/delete/" '{"stufen_id":"1 OR 1=1"}')" 400
check "Ungueltige E-Mail wird abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/update/" "$(jb '{"stufen_id":%s,"name":"%s","email":"kein-mail"}' "$SIDS" "$DN")")" 400
check "Ungueltiger Jahrgang wird abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/update/" "$(jb '{"stufen_id":%s,"name":"%s","jahrgang":"abc"}' "$SIDS" "$DN")")" 400
check "Zu langer Name wird abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufen/insert/" "$(jb '{"name":"%0150d"}' 7)")" 400
# Update ohne abteilung/jahrgang/email ueberschreibt diese nicht
check "Teil-Update: Name aendern" "$(rest "$ADMIN" "$AN" POST "$API/stufen/update/" "$(jb '{"stufen_id":%s,"name":"%sX"}' "$SIDS" "$DN")")" 1
check "Teil-Update: uebrige Felder bleiben" "$(curl -s "$API/stufen" | json "next((s['abteilung'],s['jahrgang'],s['email']) for s in d if s['stufen_id']=='$SIDS')")" "('m', '2020', 'dup$RUN@cevi-test.ch')"
# Tags im Namen werden entfernt (gespeichertes XSS)
check "HTML-Tags im Stufennamen werden entfernt" "$(rest "$ADMIN" "$AN" POST "$API/stufen/update/" "$(jb '{"stufen_id":%s,"name":"<img src=x onerror=alert(1)>%s"}' "$SIDS" "$DN")")" 1
check "Gespeicherter Name ohne Tags" "$(curl -s "$API/stufen" | json "next(s['name'] for s in d if s['stufen_id']=='$SIDS')")" "$DN"
rest "$ADMIN" "$AN" POST "$API/stufen/delete/" "$(jb '{"stufen_id":%s}' "$SIDS")" >/dev/null; SIDS=""
# Zuordnung wird mit der Stufe geloescht
SN="Waise$RUN"
rest "$ADMIN" "$AN" POST "$API/stufen/insert/" "$(jb '{"name":"%s","abteilung":"m","jahrgang":2020,"email":"w%s@cevi-test.ch"}' "$SN" "$RUN")" >/dev/null
SID=$(stufe_id "$SN"); SIDS="$SID"
B=$(jb '{"username":"w%s","password":"w%s-Pw1!","email":"w%s@example.test","roles":["subscriber"]}' "$RUN" "$RUN" "$RUN")
UID_=$(rest "$ADMIN" "$AN" POST "$WP/wp-json/wp/v2/users" "$B" | json 'd["id"]')
rest "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$(jb '{"user_id":%s,"stufen_name":"%s"}' "$UID_" "$SN")" >/dev/null
rest "$ADMIN" "$AN" POST "$API/stufen/delete/" "$(jb '{"stufen_id":%s}' "$SID")" >/dev/null; SIDS=""
check "Zuordnungen werden mit der Stufe geloescht" \
  "$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json "any(m['user_name']=='w$RUN' for m in d)")" False
MID=$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json "next((m['id'] for m in d if m['user_name']=='w$RUN'), '')")
# Doppelte Zuordnung / unbekannte Zuordnung
B=$(jb '{"user_id":%s,"stufen_name":"Biber"}' "$UID_")
check "Person einer Stufe zuordnen" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$B")" 1
check "Doppelte Zuordnung wird mit 409 abgelehnt" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$B")" 409
MID=$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json "next((m['id'] for m in d if m['user_name']=='w$RUN'), '')")
check "Zuordnung aendern (user_name als Login)" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/update/" "$(jb '{"id":%s,"user_name":"w%s","stufen_name":"Wolf"}' "$MID" "$RUN")")" 1
check "Zuordnung ist jetzt bei Wolf" "$(rest "$ADMIN" "$AN" GET "$API/stufenmember" | json "next(m['stufen_name'] for m in d if m['id']=='$MID')")" Wolf
check "Zuordnung aendern mit unbekannter Stufe -> 400" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/update/" "$(jb '{"id":%s,"user_name":"w%s","stufen_name":"GibtEsNicht"}' "$MID" "$RUN")")" 400
check "Unbekannte Zuordnung aendern -> 404" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/update/" "$(jb '{"id":999999,"user_name":"w%s","stufen_name":"Wolf"}' "$RUN")")" 404
check "Unbekannte Zuordnung loeschen -> 404" "$(rest_status "$ADMIN" "$AN" POST "$API/stufenmember/delete/" '{"id":999999}')" 404
check "Zuordnung loeschen" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$(jb '{"id":%s}' "$MID")")" 1; MID=""

echo "== 5. Robustheit der oeffentlichen Route =="
if [ -n "$DC" ]; then
  TZ_SAVED=$(wpcli option get timezone_string)
  if [ -n "$TZ_SAVED" ]; then
    wpcli option update timezone_string "" >/dev/null; wpcli option update gmt_offset 2 >/dev/null
    check "Ohne timezone_string (UTC-Offset): /chaeschtlizettel/1 liefert 200" "$(status "$API/chaeschtlizettel/1")" 200
    wpcli option update timezone_string "$TZ_SAVED" >/dev/null; wpcli option update gmt_offset 0 >/dev/null; TZ_SAVED=""
    check "Zeitzone wiederhergestellt" "$(status "$API/chaeschtlizettel/1")" 200
  else
    echo "skip - timezone_string nicht lesbar"
  fi
  SE=$(wpcli eval 'global $wpdb; $wpdb->hide_errors(); (new Chaeschtlizettel_Plugin())->upgrade(); echo $wpdb->show_errors ? "on" : "off";')
  check "upgrade() schaltet \$wpdb->show_errors nicht global ein" "$SE" off
else
  echo "skip - Robustheitstests (weder docker noch podman verfuegbar)"
fi

echo "== 6. Admin-JS baut kein ungeschuetztes HTML =="
JS="$(dirname "$0")/../chaeschtlizettel/js/chaeschtli.settings.js"
# Zeilen, die API-Daten (item./stufe./userNames[) in HTML-Strings einsetzen, ohne esc(...)
RAW=$(grep -nE '(item|stufe)\.[a-z_]+ *\+|userNames\[key\] *\+|\+ *(item|stufe)\.[a-z_]+' "$JS" | grep -v 'esc(' | grep -c .)
check "settings.js: API-Daten nur ueber esc() in HTML (statisch)" "$RAW" 0
TRAW=$(grep -nE "\+ *(text|value|index|\$\(this\)\.text\(\)) *\+" "$(dirname "$0")/../chaeschtlizettel/js/jquery.tabledit.js" | grep -v "esc(" | grep -c .)
check "jquery.tabledit.js: Zelleninhalte nur ueber esc() in HTML (statisch)" "$TRAW" 0

echo "== 6b. Settings-Seite, Assets =="
SET=$(curl -s -b "$ADMIN" "$WP/wp-admin/admin.php?page=Chaeschtlizettel_PluginSettings")
contains "Settings: REST-Basis als relativer Pfad" "$SET" 'StufenTableFunction("'
contains "Settings: REST-Basis /wp-json" "$SET" '"\/wp-json")'
contains "Settings: Skripte geladen" "$SET" 'chaeschtli.settings.js'
contains "Settings: serializejson geladen" "$SET" 'jquery.serializejson.min.js'
contains "Settings: Options-Formular hat Nonce" "$SET" "chaeschtlizettel_options_nonce" 
DASH=$(curl -s -b "$ADMIN" "$WP/wp-admin/index.php")
lacks "Dashboard: kein serializejson" "$DASH" 'jquery.serializejson.min.js'
contains "Dashboard: Widget-Skript geladen" "$DASH" 'js/chaeschtlizettel.js'
FRONT=$(curl -s "$WP/")
lacks "Frontend: kein serializejson" "$FRONT" 'jquery.serializejson.min.js'
contains "Frontend: Plugin-CSS geladen" "$FRONT" 'chaeschtlizettel/css/chaeschtlizettel.css'

echo "== 7. CF7-Guard: Umgehungsversuche =="
guard() {
  curl -s -X DELETE "$MAIL/api/v1/messages" >/dev/null
  resp=$(curl -s -X POST "$FORM" -F _wpcf7=1510 -F _wpcf7_unit_tag=wpcf7-f1510-p286-o2 \
    --form-string "$1" -F your-name=Test -F your-email=t@example.test \
    -F your-subject=Abmeldung -F your-message=hi -F acceptance=true)
  st=$(printf '%s' "$resp" | json 'd["status"]' 2>/dev/null) || { echo "Antwort kein JSON: $(printf '%s' "$resp" | head -c 300)"; st=""; }
  to=$(curl -s "$MAIL/api/v1/messages" | json '",".join(sorted(t["Address"] for m in d["messages"] for t in m["To"]))')
  check "Guard $2 -> $3" "$st/$to" "mail_sent/$3"
}
guard 'destination-email[]=evil@attacker.test'                              "Array-Wert"        admin@example.test
guard 'destination-email=biber@cevi-test.ch,evil@attacker.test'            "Komma-Liste"       admin@example.test
guard 'destination-email=biber@cevi-test.ch;evil@attacker.test'            "Semikolon-Liste"   admin@example.test
guard 'destination-email=Biber <biber@cevi-test.ch>'                       "Display-Name"      admin@example.test
guard 'destination-email=evil@attacker.test
Bcc: biber@cevi-test.ch'                                                     "Header-Injection"  admin@example.test
guard 'destination-email= biber@cevi-test.ch '                            "Leerzeichen"       biber@cevi-test.ch

# PHP-Warnungen des Plugins im Container-Log seit Teststart
if [ -n "$DC" ]; then
  LOG=$($DC -f "$(dirname "$0")/compose.yaml" logs --no-color --since "$START" wordpress 2>&1 \
    | grep -E 'PHP (Warning|Notice|Deprecated|Fatal error).*plugins/chaeschtlizettel/' | head -5)
  if [ -z "$LOG" ]; then ok "Keine PHP-Warnungen aus dem Plugin im Container-Log"; else nok "PHP-Warnungen aus dem Plugin:
$LOG"; fi
fi

[ $fail -eq 0 ] && echo "Alle Sicherheitstests bestanden" || echo "Sicherheitstests fehlgeschlagen"
exit $fail
