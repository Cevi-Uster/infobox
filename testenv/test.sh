#!/bin/sh
# Integrationstest gegen die laufende Testumgebung (siehe testenv/README.md).
# Voraussetzung: `compose up -d` wurde ausgefuehrt. Wartet selbst auf das Setup.
. "$(dirname "$0")/lib.sh"
FORM=$WP/wp-json/contact-form-7/v1/contact-forms/1510/feedback

wait_ready

check "REST: 3 Stufen" "$(curl -s $WP/wp-json/chaeschtlizettel/v1/stufen | json 'len(d)')" 3
check "REST: Anlass enthaelt Stufen-Mail" "$(curl -s $WP/wp-json/chaeschtlizettel/v1/chaeschtlizettel/1 | json 'd["email"]')" biber@cevi-test.ch

# Guard: Zieladresse -> erwarteter Empfaenger
guard() {
  curl -s -X DELETE "$MAIL/api/v1/messages" >/dev/null
  status=$(curl -s -X POST "$FORM" -F _wpcf7=1510 -F _wpcf7_unit_tag=wpcf7-f1510-p286-o2 \
    -F "destination-email=$1" -F your-name=Test -F your-email=t@example.test \
    -F your-subject=Abmeldung -F your-message=hi -F acceptance=true | json 'd["status"]')
  to=$(curl -s "$MAIL/api/v1/messages" | json '",".join(t["Address"] for m in d["messages"] for t in m["To"])')
  check "Guard '$1' -> $2" "$status/$to" "mail_sent/$2"
}
guard biber@cevi-test.ch   biber@cevi-test.ch
guard BIBER@cevi-test.ch   BIBER@cevi-test.ch
guard evil@attacker.test   admin@example.test
guard notanemail           admin@example.test
guard ""                   admin@example.test

[ $fail -eq 0 ] && echo "Alle Tests bestanden" || echo "Tests fehlgeschlagen"
exit $fail
