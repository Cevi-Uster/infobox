#!/bin/sh
# Idempotentes Setup via WP-CLI. Laeuft im Container "wpcli".
set -e
cd /var/www/html

echo "[setup] warte auf wp-config.php ..."
i=0
while [ ! -f wp-config.php ]; do
  i=$((i+1)); [ $i -gt 60 ] && { echo "wp-config.php fehlt"; exit 1; }
  sleep 2
done

echo "[setup] warte auf DB ..."
i=0
until wp db check >/dev/null 2>&1; do
  i=$((i+1)); [ $i -gt 60 ] && { echo "DB nicht erreichbar"; exit 1; }
  sleep 2
done

if ! wp core is-installed 2>/dev/null; then
  wp core install --url="http://localhost:8088" --title="Chaeschtli Test" \
    --admin_user=admin --admin_password=admin --admin_email=admin@example.test --skip-email
fi

wp option update timezone_string Europe/Zurich
wp rewrite structure '/%postname%/' --hard >/dev/null 2>&1 || wp option update permalink_structure '/%postname%/'

wp plugin is-installed contact-form-7 || wp plugin install contact-form-7
wp plugin activate contact-form-7 chaeschtlizettel

if [ "$(wp option get testenv_seeded 2>/dev/null)" != "1" ]; then
  wp eval-file /seed.php
  wp option update testenv_seeded 1
fi

wp rewrite flush --hard >/dev/null 2>&1 || true
echo "[setup] fertig: http://localhost:8088  (admin/admin)  Mails: http://localhost:8025"
