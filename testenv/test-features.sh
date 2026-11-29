#!/bin/sh
# Feature-Tests gegen die laufende Testumgebung (siehe testenv/README.md):
#   1. Stufen hinzufuegen / loeschen
#   2. Personen zu Stufen hinzufuegen / loeschen
#   3. Chaeschtlizettel erstellen / aendern
#   4. Dashboard-Widgets (Chaeschtlizettel der eigenen Stufe, Uebersicht)
# Die Tests legen eigene Daten an (eindeutiger Name pro Lauf) und raeumen sie am Ende wieder auf.
. "$(dirname "$0")/lib.sh"

wait_ready

RUN=$$
SNAME="TestStufe$RUN"
UNAME="testleiter$RUN"
ADMIN=$(mktemp); LEITER=$(mktemp)
SID=""; UID_=""; MID=""

cleanup() {
  [ -n "$MID" ]  && rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$(jb '{"id":%s}' "$MID")" >/dev/null
  [ -n "$UID_" ] && rest "$ADMIN" "$AN" DELETE "$WP/wp-json/wp/v2/users/$UID_?force=true&reassign=1" >/dev/null
  [ -n "$SID" ]  && rest "$ADMIN" "$AN" POST "$API/stufen/delete/" "$(jb '{"stufen_id":%s}' "$SID")" >/dev/null
  rm -f "$ADMIN" "$LEITER"
}
trap cleanup EXIT

login admin admin "$ADMIN"
AN=$(nonce "$ADMIN")
[ -n "$AN" ] && [ "$AN" != 0 ] || { echo "Login als admin fehlgeschlagen"; exit 1; }

stufe_id()  { curl -s "$API/stufen" | json "next((s['stufen_id'] for s in d if s['name']=='$1'), '')"; }
member_id() { curl -s "$API/stufenmember" | json "next((m['id'] for m in d if m['user_name']=='$1' and m['stufen_name']=='$2'), '')"; }
zettel()    { curl -s "$API/chaeschtlizettel/$1" | json "$2"; }
# jb FORMAT ARGS... -> JSON-Body per printf (vermeidet verschachtelte Anfuehrungszeichen in $(...))
jb() { printf "$@"; }
# save_zettel JAR STUFE_ID VON-DATUM VON-ZEIT BIS-DATUM BIS-ZEIT WO INFOS MITNEHMEN
save_zettel() {
  curl -s -b "$1" "$WP/wp-admin/admin-ajax.php" -d action=SaveNewChaeschtli -d "stufe=$2" \
    --data-urlencode "von-date=$3" --data-urlencode "von-time=$4" \
    --data-urlencode "bis-date=$5" --data-urlencode "bis-time=$6" \
    --data-urlencode "wo=$7" --data-urlencode "infos=$8" --data-urlencode "mitnehmen=$9"
}

echo "== 1. Stufen hinzufuegen / loeschen =="
B=$(jb '{"name":"%s"}' "$SNAME")
check "Stufe anlegen ohne Login wird abgelehnt" \
  "$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$B" "$API/stufen/insert/")" 401
check "Stufe anlegen als Editor wird abgelehnt" \
  "$(login leiter1 leiter1 "$LEITER"; rest_status "$LEITER" "$(nonce "$LEITER")" POST "$API/stufen/insert/" "$B")" 403
B=$(jb '{"name":"%s","abteilung":"Cevi Test","jahrgang":2020,"email":"test%s@cevi-test.ch"}' "$SNAME" "$RUN")
check "Stufe '$SNAME' anlegen" "$(rest "$ADMIN" "$AN" POST "$API/stufen/insert/" "$B")" 1
SID=$(stufe_id "$SNAME")
[ -n "$SID" ] && ok "Stufe erscheint in /stufen (id $SID)" || { nok "Stufe erscheint nicht in /stufen"; exit 1; }
check "Stufe hat gespeicherte E-Mail" "$(curl -s "$API/stufen" | json "next(s['email'] for s in d if s['name']=='$SNAME')")" "test$RUN@cevi-test.ch"
check "Beim Anlegen entsteht ein leerer Chaeschtlizettel" "$(zettel "$SID" 'd["stufen_id"]')/$(zettel "$SID" 'd["wo"]')" "$SID/undefined"
B=$(jb '{"stufen_id":%s,"name":"%s","abteilung":"Cevi Test","jahrgang":2021,"email":"neu%s@cevi-test.ch"}' "$SID" "$SNAME" "$RUN")
check "Stufe aendern (Name, E-Mail)" "$(rest "$ADMIN" "$AN" POST "$API/stufen/update/" "$B")" 1
check "Geaenderte E-Mail ist sichtbar" "$(curl -s "$API/stufen" | json "next(s['email'] for s in d if s['name']=='$SNAME')")" "neu$RUN@cevi-test.ch"

echo "== 2. Personen zu Stufen hinzufuegen / loeschen =="
B=$(jb '{"username":"%s","password":"%s-Pw1!","email":"%s@example.test","roles":["editor"]}' "$UNAME" "$UNAME" "$UNAME")
UID_=$(rest "$ADMIN" "$AN" POST "$WP/wp-json/wp/v2/users" "$B" | json 'd["id"]')
[ -n "$UID_" ] && ok "Testbenutzer '$UNAME' angelegt (id $UID_)" || { nok "Testbenutzer konnte nicht angelegt werden"; exit 1; }
B=$(jb '{"user_id":%s,"stufen_name":"%s"}' "$UID_" "$SNAME")
check "Person zuordnen ohne Login wird abgelehnt" \
  "$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$B" "$API/stufenmember/insert/")" 401
check "Person '$UNAME' der Stufe zuordnen" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$B")" 1
MID=$(member_id "$UNAME" "$SNAME")
[ -n "$MID" ] && ok "Zuordnung erscheint in /stufenmember (id $MID)" || nok "Zuordnung erscheint nicht in /stufenmember"
B=$(jb '{"id":%s}' "${MID:-0}")
check "Person aus Stufe entfernen" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$B")" 1
check "Zuordnung ist weg" "$(member_id "$UNAME" "$SNAME")" ""
MID=""
# Fuer die Widget-Tests wieder zuordnen
B=$(jb '{"user_id":%s,"stufen_name":"%s"}' "$UID_" "$SNAME")
rest "$ADMIN" "$AN" POST "$API/stufenmember/insert/" "$B" >/dev/null
MID=$(member_id "$UNAME" "$SNAME")

echo "== 3. Chaeschtlizettel erstellen / aendern =="
login "$UNAME" "$UNAME-Pw1!" "$LEITER"
save_zettel "$LEITER" "$SID" 15.12.2030 14:00 15.12.2030 17:30 "Pfadiheim" "Wir basteln" "Znueni" >/dev/null
check "Erstellen: wo"        "$(zettel "$SID" 'd["wo"]')" "Pfadiheim"
check "Erstellen: infos"     "$(zettel "$SID" 'd["infos"]')" "Wir basteln"
check "Erstellen: mitnehmen" "$(zettel "$SID" 'd["mitnehmen"]')" "Znueni"
check "Erstellen: von"       "$(zettel "$SID" 'd["von"]')" "2030-12-15T14:00:00+01:00"
check "Erstellen: bis"       "$(zettel "$SID" 'd["bis"]')" "2030-12-15T17:30:00+01:00"
check "Erstellen: E-Mail der Stufe" "$(zettel "$SID" 'd["email"]')" "neu$RUN@cevi-test.ch"
save_zettel "$LEITER" "$SID" 22.12.2030 09:15 23.12.2030 11:00 "Waldhuette" "Gelaendespiel" "Regenjacke" >/dev/null
check "Aendern: wo"        "$(zettel "$SID" 'd["wo"]')" "Waldhuette"
check "Aendern: infos"     "$(zettel "$SID" 'd["infos"]')" "Gelaendespiel"
check "Aendern: mitnehmen" "$(zettel "$SID" 'd["mitnehmen"]')" "Regenjacke"
check "Aendern: von"       "$(zettel "$SID" 'd["von"]')" "2030-12-22T09:15:00+01:00"
check "Aendern: bis"       "$(zettel "$SID" 'd["bis"]')" "2030-12-23T11:00:00+01:00"
save_zettel "$LEITER" "$SID" 22.12.2030 09:15 22.12.2030 11:00 "Quote\"d & <b>" "Zeile1
Zeile2" "x" >/dev/null
check "Sonderzeichen in 'wo' bleiben erhalten" "$(zettel "$SID" 'd["wo"]')" 'Quote"d & <b>'
check "Mehrzeilige Infos bleiben erhalten" "$(zettel "$SID" 'd["infos"]')" "Zeile1
Zeile2"
# Normale Werte wiederherstellen (Widget-Formular gibt Werte ungeescaped aus, siehe Bericht)
save_zettel "$LEITER" "$SID" 22.12.2030 09:15 23.12.2030 11:00 "Waldhuette" "Gelaendespiel" "Regenjacke" >/dev/null

echo "== 4. Dashboard-Widgets =="
DASH=$(curl -s -b "$LEITER" "$WP/wp-admin/index.php")
contains "Widget 'Chaeschtlizettel' hat Titel mit Stufenname" "$DASH" "Chäschtlizäddel $SNAME"
contains "Widget-Formular ist vorhanden"        "$DASH" 'id="chae-dash-form"'
contains "Widget-Formular: Datum von"           "$DASH" 'name="von-date" id="von-date" placeholder="Datum" autocomplete="off" data-toggle="datepicker" value="22.12.2030"'
contains "Widget-Formular: Zeit von"            "$DASH" 'value="09:15"'
contains "Widget-Formular: Zeit bis"            "$DASH" 'value="11:00"'
contains "Widget-Formular: wo"                  "$DASH" 'value="Waldhuette"'
contains "Widget-Formular: Stufe (hidden)"      "$DASH" "name=\"stufe\" value=\"$SID\""
contains "Widget-Status 'noch gueltig'"         "$DASH" "Status: noch gültig"
contains "Widget 'Uebersicht' hat Titel"        "$DASH" "Chäschtlizäddel Übersicht"
row() { printf "<td style='text-align: left'>%s</td><td style='text-align: left'>%s</td>" "$1" "$2"; }
contains "Uebersicht: Biber aktuell"            "$DASH" "$(row Biber aktuell)"
contains "Uebersicht: Wolf aktuell"             "$DASH" "$(row Wolf aktuell)"
contains "Uebersicht: Jungschi abgelaufen"      "$DASH" "$(row Jungschi abgelaufen)"
contains "Uebersicht: neue Stufe aktuell"       "$DASH" "$(row "$SNAME" aktuell)"

# Ablaufen lassen: Datum in der Vergangenheit
save_zettel "$LEITER" "$SID" 01.01.2020 10:00 01.01.2020 12:00 "Alt" "Alt" "Alt" >/dev/null
DASH=$(curl -s -b "$LEITER" "$WP/wp-admin/index.php")
contains "Widget-Status 'abgelaufen' nach Ablauf"   "$DASH" "Status: abgelaufen"
contains "Uebersicht: neue Stufe abgelaufen"        "$DASH" "$(row "$SNAME" abgelaufen)"
contains "Abgelaufenes Widget setzt Zeit auf 14:00" "$DASH" 'value="14:00"'

ADASH=$(curl -s -b "$ADMIN" "$WP/wp-admin/index.php")
contains "Admin ohne Stufe: Hinweis 'Stufe nicht definiert'" "$ADASH" "Stufe nicht definiert"
contains "Admin sieht die Uebersicht"                         "$ADASH" "Chäschtlizäddel Übersicht"

echo "== Aufraeumen =="
B=$(jb '{"id":%s}' "$MID")
check "Person entfernen" "$(rest "$ADMIN" "$AN" POST "$API/stufenmember/delete/" "$B")" 1; MID=""
check "Benutzer loeschen" "$(rest "$ADMIN" "$AN" DELETE "$WP/wp-json/wp/v2/users/$UID_?force=true&reassign=1" | json 'd["deleted"]')" True; UID_=""
B=$(jb '{"stufen_id":%s}' "$SID")
check "Stufe loeschen" "$(rest "$ADMIN" "$AN" POST "$API/stufen/delete/" "$B")" 1
check "Stufe ist weg" "$(stufe_id "$SNAME")" ""
check "Chaeschtlizettel der Stufe ist mit geloescht" "$(zettel "$SID" 'd["stufen_id"]')" None
SID=""
check "Seed-Daten unveraendert (3 Stufen)" "$(curl -s "$API/stufen" | json 'len(d)')" 3

[ $fail -eq 0 ] && echo "Alle Feature-Tests bestanden" || echo "Feature-Tests fehlgeschlagen"
exit $fail
