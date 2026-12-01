# Testumgebung (Podman)

WordPress + Plugin `chaeschtlizettel` (Live-Mount, read-only) + Contact Form 7 + Mailpit. Mails werden nur in Mailpit gesammelt, nichts wird zugestellt.

    podman compose -f testenv/compose.yaml up -d      # Start (Setup läuft im Container "wpcli")
    podman compose -f testenv/compose.yaml down -v    # Stopp + kompletter Reset

| Was | URL |
|---|---|
| WordPress | http://localhost:8088 (admin / admin) |
| Mails (Mailpit UI/API) | http://localhost:8025 |
| REST Stufen | http://localhost:8088/wp-json/chaeschtlizettel/v1/stufen |
| REST Anlass | http://localhost:8088/wp-json/chaeschtlizettel/v1/chaeschtlizettel/1 |
| Formular-Seite (ID 286) | http://localhost:8088/?page_id=286 |
| Shortcode-Demo | http://localhost:8088/chaeschtli-demo/ |

Testdaten: Stufen Biber/Wolf/Jungschi (`*@cevi-test.ch`), Anlass 1+2 aktuell, 3 abgelaufen. CF7-Formular ID 1510 mit den App-Feldern (`destination-email`, `your-name`, `your-email`, `your-subject`, `your-message`, `acceptance`).

Voraussetzung: Verzeichnis `chaeschtlizettel/` muss für Container lesbar sein (`chmod 755 chaeschtlizettel`).

## Guard-Test

    curl -s -X POST http://localhost:8088/wp-json/contact-form-7/v1/contact-forms/1510/feedback \
      -F _wpcf7=1510 -F _wpcf7_unit_tag=wpcf7-f1510-p286-o2 -F destination-email=evil@attacker.test \
      -F your-name=Test -F your-email=t@example.test -F your-subject=x -F your-message=hi -F acceptance=true

Erwartung: Mail an `admin@example.test`. Mit `biber@cevi-test.ch` (Gross/Klein egal): Mail an Biber.

## App gegen Testumgebung

URLs in `ReactMobileApp/CeviUster/constants/URLs.ts` temporär ändern (nicht committen):
`INFOBOX_BASE_URL` → `http://<host>:8088/wp-json/chaeschtlizettel/v1/`, `DROP_OFF_FORM_URL` → `http://<host>:8088/wp-json/contact-form-7/v1/contact-forms/1510/feedback`.
`<host>`: Android-Emulator `10.0.2.2`, iOS-Simulator `localhost`. Klartext-HTTP muss erlaubt sein.

## Automatische Tests

Gegen die laufende Umgebung (`podman compose -f testenv/compose.yaml up -d`):

```sh
testenv/test.sh            # REST-Lesen + CF7-Guard (Mails via Mailpit-API)
testenv/test-features.sh   # Stufen, Personen, Chäschtlizettel, Dashboard-Widgets, Admin-Menü
testenv/test-security.sh   # Zugriffsschutz, Eingabevalidierung, CF7-Guard-Umgehung; offene Lücken als xfail
```

`test-security.sh` markiert bekannte, noch offene Lücken als `xfail`. Wird eine behoben, schlägt der Test als `XPASS` fehl und muss auf `check` umgestellt werden. `test-features.sh` legt eigene Testdaten an (Stufe `TestStufe<pid>`, Benutzer `testleiter<pid>`) und räumt sie wieder auf. Die Seed-Daten bleiben unverändert. Alle Skripte laufen auch in der CI (Job `integration`).
