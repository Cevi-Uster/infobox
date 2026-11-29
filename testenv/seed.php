<?php
// Testdaten. Wird per `wp eval-file` ausgefuehrt (WordPress und Plugin sind geladen).
global $wpdb;
$plugin = new Chaeschtlizettel_Plugin();
$tStufen = $plugin->prefixTableName('stufen');
$tMatch  = $plugin->prefixTableName('match_user_stufen');
$tInfo   = $plugin->prefixTableName('chaeschtlizettel');

// Plugin-Tabellen sicherstellen.
$plugin->installDatabaseTables();
foreach ([$tStufen, $tMatch, $tInfo] as $t) { $wpdb->query("TRUNCATE TABLE $t"); }

// Benutzer
$users = [];
foreach (['leiter1', 'leiter2'] as $login) {
  $u = get_user_by('login', $login);
  $users[$login] = $u ? $u->ID : wp_insert_user([
    'user_login' => $login, 'user_pass' => $login, 'user_email' => "$login@example.test", 'role' => 'editor',
  ]);
}

// Stufen
$stufen = [
  1 => ['Biber',    'Cevi Uster', 2018, 'biber@cevi-test.ch'],
  2 => ['Wolf',     'Cevi Uster', 2014, 'wolf@cevi-test.ch'],
  3 => ['Jungschi', 'Cevi Uster', 2011, 'jungschi@cevi-test.ch'],
];
foreach ($stufen as $id => $s) {
  $wpdb->insert($tStufen, ['stufen_id' => $id, 'name' => $s[0], 'abteilung' => $s[1], 'jahrgang' => $s[2], 'email' => $s[3]]);
}
$wpdb->insert($tMatch, ['user_id' => $users['leiter1'], 'stufen_id' => 1]);
$wpdb->insert($tMatch, ['user_id' => $users['leiter2'], 'stufen_id' => 2]);

// Anlaesse: 1+2 aktuell (naechster Samstag), 3 abgelaufen
$tz = new DateTimeZone('Europe/Zurich');
$sat = new DateTime('next saturday 14:00', $tz);
$past = new DateTime('-14 days 14:00', $tz);
$rows = [
  1 => [$sat, 'Pfadiheim Uster', 'Wir basteln und spielen.', 'Znueni, Regenjacke'],
  2 => [$sat, 'Waldhuette', 'Geländespiel im Wald.', 'Trinkflasche, feste Schuhe'],
  3 => [$past, 'Stadtpark', 'Abgelaufener Anlass.', 'Nichts'],
];
foreach ($rows as $id => $r) {
  $end = (clone $r[0])->modify('+3 hours');
  $wpdb->insert($tInfo, [
    'stufen_id' => $id, 'von' => $r[0]->format('Y-m-d H:i:s'), 'bis' => $end->format('Y-m-d H:i:s'),
    'wo' => $r[1], 'infos' => $r[2], 'mitnehmen' => $r[3],
  ]);
}

// CF7-Formular mit fester ID 1510 (Felder wie in der App: dropout.tsx)
$formTpl = <<<'TPL'
<label>Empfaenger (destination-email) [text destination-email]</label>
<label>Dein Name [text* your-name]</label>
<label>Deine E-Mail [email* your-email]</label>
<label>Betreff [text your-subject]</label>
<label>Nachricht [textarea your-message]</label>
[acceptance acceptance] Ich stimme der Datenverwendung zu [/acceptance]
[submit "Senden"]
TPL;
$mail = [
  'active' => true,
  'subject' => '[your-subject]',
  'sender' => '[your-name] <wordpress@example.test>',
  'recipient' => '[destination-email]',
  'body' => "Von: [your-name] <[your-email]>\nBetreff: [your-subject]\n\nNachricht:\n[your-message]\n\nEmpfaenger laut Formular: [destination-email]",
  'additional_headers' => 'Reply-To: [your-email]',
  'attachments' => '', 'use_html' => false, 'exclude_blank' => false,
];
wp_delete_post(1510, true);
$formId = wp_insert_post([
  'import_id' => 1510, 'post_type' => 'wpcf7_contact_form', 'post_status' => 'publish', 'post_title' => 'Abmeldung (App)',
]);
update_post_meta($formId, '_form', $formTpl);
update_post_meta($formId, '_mail', $mail);
update_post_meta($formId, '_mail_2', ['active' => false]);
update_post_meta($formId, '_messages', []);
update_post_meta($formId, '_additional_settings', '');
update_post_meta($formId, '_locale', 'de_DE');

// Seiten: 286 = Formular (passt zum unit_tag der App), plus Demo-Seite fuer [chae]
wp_delete_post(286, true);
wp_insert_post([
  'import_id' => 286, 'post_type' => 'page', 'post_status' => 'publish', 'post_title' => 'Abmeldung',
  'post_name' => 'abmeldung', 'post_content' => '[contact-form-7 id="1510" title="Abmeldung (App)"]',
]);
wp_insert_post([
  'post_type' => 'page', 'post_status' => 'publish', 'post_title' => 'Chaeschtli Demo', 'post_name' => 'chaeschtli-demo',
  'post_content' => '[chae stufenid="1"] [chae stufenid="2"]',
]);
echo "[seed] fertig: Formular ID $formId\n";
