<?php
/*
    Schuetzt das Abmelde-Formular (Contact Form 7) der App davor, Mails an
    beliebige Empfaenger zu versenden.

    Die App sendet die Empfaenger-Adresse im Feld "destination-email" mit. Dieser
    Filter akzeptiert nur Adressen, die in der Stufen-Tabelle hinterlegt sind.
    Alle anderen Werte werden durch die Admin-Adresse der Website ersetzt.
*/

// ID des Contact-Form-7-Formulars der App (siehe DROP_OFF_FORM_URL in der App).
if (!defined('CHAESCHTLI_APP_FORM_ID')) {
  define('CHAESCHTLI_APP_FORM_ID', 1510);
}

function chaeschtli_is_known_stufen_email($email)
{
  global $wpdb;
  $plugin = new Chaeschtlizettel_Plugin();
  $table = $plugin->prefixTableName('stufen');
  $found = $wpdb->get_var($wpdb->prepare("SELECT COUNT(*) FROM $table WHERE LOWER(email) = LOWER(%s)", $email));
  return intval($found) > 0;
}

function chaeschtli_guard_destination_email($posted_data)
{
  $submission = class_exists('WPCF7_Submission') ? WPCF7_Submission::get_instance() : null;
  if (!$submission) {
    return $posted_data;
  }
  $form = $submission->get_contact_form();
  if (!$form || intval($form->id()) !== CHAESCHTLI_APP_FORM_ID) {
    return $posted_data;
  }

  $destination = isset($posted_data['destination-email']) && is_scalar($posted_data['destination-email']) ? trim((string) $posted_data['destination-email']) : '';
  if ($destination === '' || !is_email($destination) || !chaeschtli_is_known_stufen_email($destination)) {
    $posted_data['destination-email'] = get_option('admin_email');
  }
  return $posted_data;
}
add_filter('wpcf7_posted_data', 'chaeschtli_guard_destination_email');
